#!/usr/bin/env python3
"""The test of SSH's host key on a card (doc/SSH.md, stage 2).

It makes keys with ssh-keygen, an Ed25519 key with no passphrase, one with
a passphrase, and an RSA key, puts them on a card of FAT32 in NICE/SSH,
with the first also with CR LF and a file too long, runs
build/sshcard.bin under the ROM in niceemu with the card, and checks
each line it prints against what ssh_listen and ssh_hostkey must give:
0 and the fingerprint that ssh-keygen -l prints, or MON_E_SSHKEY, -69,
or MON_E_TSIZE, -52. It needs ssh-keygen, mkfs.fat, and mtools.

    sshcard.py NICEEMU ROM PROGRAM
"""

import base64
import os
import subprocess
import sys
import tempfile
from typing import List

E_SSHKEY = 0xFFFFFFBB
E_TSIZE = 0xFFFFFFCC


def keygen(path: str, kind: str, passphrase: str) -> None:
    subprocess.run(["ssh-keygen", "-q", "-t", kind, "-N", passphrase, "-C", "sshcard",
                    "-f", path], check=True)


def quiet(args: List[str]) -> None:
    subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def fingerprint(path: str) -> List[int]:
    """The words of the fingerprint that ssh-keygen -l prints, 4 bytes a word."""
    out = subprocess.run(["ssh-keygen", "-l", "-E", "sha256", "-f", path], check=True,
                         capture_output=True, text=True).stdout
    b64 = out.split()[1].split(":", 1)[1]
    raw = base64.b64decode(b64 + "=" * (-len(b64) % 4))
    return [int.from_bytes(raw[i:i + 4], "little") for i in range(0, 32, 4)]


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__.strip().split("\n\n")[-1], file=sys.stderr)
        return 2
    emu, rom, prog = sys.argv[1:]
    with tempfile.TemporaryDirectory() as tmp:
        key = os.path.join(tmp, "hostkey")
        keygen(key, "ed25519", "")
        keygen(os.path.join(tmp, "pass"), "ed25519", "secret")
        keygen(os.path.join(tmp, "rsa"), "rsa", "")
        with open(os.path.join(tmp, "crlf"), "wb") as f:
            f.write(open(key, "rb").read().replace(b"\n", b"\r\n"))
        with open(os.path.join(tmp, "big"), "wb") as f:
            f.write(open(key, "rb").read() + b"\n" * 4096)
        img = os.path.join(tmp, "card.img")
        with open(img, "wb") as f:
            f.truncate(64 << 20)
        quiet(["mkfs.fat", "-F", "32", "-s", "1", img])
        for d in ("::NICE", "::NICE/SSH"):
            quiet(["mmd", "-i", img, d])
        for src, name in (("hostkey", "HOSTKEY"), ("crlf", "CRLF"), ("rsa", "RSA"),
                          ("big", "BIG"), ("pass", "PASS")):
            quiet(["mcopy", "-i", img, os.path.join(tmp, src), "::NICE/SSH/" + name])
        full = os.path.join(tmp, "full.bin")
        with open(full, "w") as f:
            f.write(open(rom).read() + open(prog).read())
        inp = os.path.join(tmp, "input")
        with open(inp, "w") as f:
            f.write("SYS 0x40000\rHALT\r")
        out = subprocess.run([emu, "-n", "200000000", "-i", inp, "--sd0", img, full],
                             capture_output=True, timeout=600).stdout.decode("latin-1")
        fp = fingerprint(key)
    got = {}
    for line in out.replace("\r", "").splitlines():
        w = line.split()
        if len(w) == 11 and all(len(x) == 8 for x in w):
            got[int(w[0], 16)] = [int(x, 16) for x in w[1:]]
    none = [0] * 8
    want = {1: [0, 0] + fp, 2: [0, 0] + fp, 3: [E_SSHKEY, E_SSHKEY] + none,
            4: [E_SSHKEY, E_SSHKEY] + none, 5: [E_SSHKEY, E_SSHKEY] + none,
            6: [E_SSHKEY, E_SSHKEY] + none, 7: [E_TSIZE, E_TSIZE] + none, 8: [0, 0] + fp}
    names = {1: "/SSH/HOSTKEY by default", 2: "the key with CR LF", 3: "an RSA key",
             4: "no file", 5: "a file too long", 6: "a key with a passphrase",
             7: "a block below 0x40000", 8: "SSH/HOSTKEY, relative"}
    fails = 0
    for n in sorted(want):
        ok = got.get(n) == want[n]
        fails += not ok
        print("[%s] sshcard %d: %s" % ("PASS" if ok else "FAIL", n, names[n]))
        if not ok:
            print("  want %s\n  got  %s" % (" ".join("%08X" % x for x in want[n]),
                                         " ".join("%08X" % x for x in got.get(n, []))))
    print("%d of %d checks passed" % (len(want) - fails, len(want)))
    if fails:
        print(out)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
