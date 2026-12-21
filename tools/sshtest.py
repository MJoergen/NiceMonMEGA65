#!/usr/bin/env python3
"""Check the ROM's SSH server without a board (doc/SSH.md, issue #245).

It runs the ROM of the tests with tls/build/sshnet.bin, the program of
tls/test/sshnet.nasm, in niceemu with --eth-udp and --eth-peer, whose
frames go to lib/tcppeer.py, the host 10.0.0.2, and with a card whose
NICE/SSH/HOSTKEY is a key that ssh-keygen makes. The program serves an
echo on a port for each case, 4 of them at once, and the peer connects to
each: the clients of lib/sshpeer.py, and OpenSSH's ssh through a bridge
from a port of the PC. It checks the results that the program stores and
what the clients saw: the handshake, the login, the channel, the bytes
echoed, a key exchange again, the end of the session, the server's
signature, its keys against the client's, at most SV_STEPS steps of the
CPU in a call, and the faults, each with its error, the connection
closed, and the secrets cleared.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. niceemu must be built, with make -C
nice_cpu/emulator build, and so must the ROM of the tests, with make
build/rom_test.bin, and the program, with make -C tls build/sshnet.bin.
It needs Python's cryptography package, ssh and ssh-keygen, mkfs.fat,
and mtools.
"""

import os
import random
import re
import socket
import subprocess
import sys
import tempfile
import threading
from typing import Dict, List, Optional, Tuple

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tcppeer import Peer  # noqa: E402
from lib.sshpeer import Bridge, Ssh, host_card, public_raw, u32  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
MONITOR = os.path.join(REPO, "build", "rom_test.bin")
PROGRAM = os.path.join(REPO, "tls", "build", "sshnet.bin")
RESULTS = 0x41000
CASE_WORDS = 70                         # as sshnet.nasm's R_ names lay them out
SV_STEPS = 1200000                      # the most steps of a call
PEER_CLOSED, ABORTED = 3, 33
E_THANDLE = -50
E_SSHPROTO, E_SSHALG, E_SSHTAG, E_SSHTIME = -70, -71, -72, -73
PH_VERSION, PH_KEXINIT, PH_ECDH, PH_X2, PH_SERVICE, PH_OPEN = 1, 2, 3, 5, 8, 10
OPENSSH = "openssh"
# The cases, from the port 2200 on, as many as sshnet.nasm's SN_CASES: the
# mode of the client, or OPENSSH, what ends the session, the phase then, or
# None for any, and the bytes that the client sends to its shell. Those
# that end with PEER_CLOSED in PH_OPEN went the whole way.
CASES: List[Tuple[str, int, Optional[int], int]] = [
    ("", PEER_CLOSED, PH_OPEN, 65536),
    (OPENSSH, PEER_CLOSED, PH_OPEN, 65536),
    ("slow", E_SSHTIME, PH_KEXINIT, 0),
    ("noshell", E_SSHTIME, PH_OPEN, 0),
    ("split", PEER_CLOSED, PH_OPEN, 2000),
    ("guess", PEER_CLOSED, PH_OPEN, 1000),
    ("lf", PEER_CLOSED, PH_OPEN, 1000),
    ("window", PEER_CLOSED, PH_OPEN, 16384),
    ("rekey", PEER_CLOSED, PH_OPEN, 32768),
    ("requests", PEER_CLOSED, PH_OPEN, 100),
    ("password", PEER_CLOSED, PH_OPEN, 100),
    ("longname", PEER_CLOSED, PH_OPEN, 100),
    ("close", PEER_CLOSED, PH_OPEN, 1500),
    ("abort", ABORTED, PH_OPEN, 100),
    ("noalg", E_SSHALG, PH_KEXINIT, 0),
    ("nostrict", E_SSHALG, PH_KEXINIT, 0),
    ("flip", E_SSHTAG, PH_SERVICE, 0),
    ("long", E_SSHPROTO, PH_ECDH, 0),
    ("early", E_SSHPROTO, PH_ECDH, 0),
    ("badver", E_SSHPROTO, PH_VERSION, 0),
    ("drop", PEER_CLOSED, None, 0),
    ("zero", E_SSHPROTO, PH_X2, 0),
    ("disconnect", PEER_CLOSED, PH_SERVICE, 0),
    ("nohostkey", E_SSHALG, PH_KEXINIT, 0),
    ("overwin", E_SSHPROTO, PH_OPEN, 10),
    ("badchan", E_SSHPROTO, PH_OPEN, 10),
    ("nochan", E_SSHPROTO, PH_OPEN, 0),
    ("rekey2", E_SSHPROTO, PH_ECDH, 4000),
]

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail}"))
    if ok:
        passed += 1
    else:
        failed += 1


def signed(w: int) -> int:
    return w - (1 << 32) if w & 0x80000000 else w


def free_port(kind: int = socket.SOCK_DGRAM) -> int:
    with socket.socket(socket.AF_INET, kind) as s:
        s.bind(("127.0.0.1", 0))
        port: int = s.getsockname()[1]
        return port


def as_bytes(words: List[int]) -> bytes:
    return b"".join(w.to_bytes(4, "little") for w in words)


class OpenSsh:
    """OpenSSH's ssh, run on a port of the PC whose connection a Bridge
    takes to the board's port."""

    def __init__(self, tmp: str, peer: Peer, board_port: int, pub: str, data: bytes) -> None:
        self.listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.listener.bind(("127.0.0.1", 0))
        self.listener.listen(1)
        port = self.listener.getsockname()[1]
        known = os.path.join(tmp, "known_hosts")
        with open(known, "w") as f:
            f.write(f"[127.0.0.1]:{port} " + " ".join(open(pub).read().split()[:2]) + "\n")
        self.port = port
        self.log = os.path.join(tmp, "ssh.log")
        self.data = data
        self.out = os.path.join(tmp, "ssh.out")
        stdin = os.path.join(tmp, "ssh.in")
        with open(stdin, "wb") as g:
            g.write(data)
        self.proc = subprocess.Popen(
            ["ssh", "-F", "/dev/null", "-T", "-vvv", "-p", str(port), "-o", "BatchMode=yes",
             "-o", "StrictHostKeyChecking=yes", "-o", f"UserKnownHostsFile={known}",
             "-o", "GlobalKnownHostsFile=/dev/null", "-o", "IdentitiesOnly=yes",
             "-o", "IdentityFile=/dev/null", "-o", "RekeyLimit=16K", "test@127.0.0.1"],
            stdin=open(stdin, "rb"), stdout=open(self.out, "wb"), stderr=open(self.log, "w"))

        def accept() -> None:
            sock, _ = self.listener.accept()
            with peer.lock:
                peer.connect(board_port, Bridge(sock))
        threading.Thread(target=accept, daemon=True).start()

    def stop(self) -> str:
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
        self.proc.wait()
        self.listener.close()
        return open(self.log, errors="replace").read()


def run(tmp: str, peer: Peer, card: str) -> Tuple[Dict[int, int], int]:
    """sshnet.bin run against the peer: the words it stores from RESULTS
    on, and the number it returns."""
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    image = os.path.join(tmp, "sshnet.full.bin")
    with open(image, "w") as f:
        f.write(open(MONITOR).read() + open(PROGRAM).read())
    inp = os.path.join(tmp, "input")
    with open(inp, "w") as f:
        f.write("SYS 0x40000\rHALT\r")
    out = ""
    try:
        res = subprocess.run(
            [NICEEMU, "-i", inp, "-d", f"{RESULTS:#x}:{CASE_WORDS * len(CASES)}", "--eth-udp",
             f"127.0.0.1:{peer.emu_port}", "--eth-peer", f"127.0.0.1:{peer.port}",
             "--sd0", card, image],
            capture_output=True, timeout=400)
        out = res.stdout.decode("latin-1").replace("\r", "")
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode("latin-1").replace("\r", "")
        check("sshnet.bin: niceemu halts", False, "timeout")
    peer.stop = True
    thread.join()
    words: Dict[int, int] = {}
    for m in re.finditer(r"^([0-9A-Fa-f]{8}):((?: [0-9A-Fa-f]{8})+)", out, re.M):
        a = int(m[1], 16)
        for k, w in enumerate(m[2].split()):
            words[a + k] = int(w, 16)
    n = re.search(r"Returned ([0-9A-F]{8})", out)
    check("sshnet.bin: the program returns", n is not None, out[-800:])
    return words, signed(int(n[1], 16)) if n else -1


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        key = os.path.join(tmp, "hostkey")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "sshtest", "-f", key],
                       check=True)
        fp = subprocess.run(["ssh-keygen", "-l", "-E", "sha256", "-f", key], check=True,
                            capture_output=True, text=True).stdout.split()[1]
        card = os.path.join(tmp, "card.img")
        host_card(card, key)
        host = public_raw(key + ".pub")
        peer = Peer()
        peer.emu_port = free_port()
        clients: Dict[int, Ssh] = {}
        openssh: Optional[OpenSsh] = None
        with peer.lock:
            for k, (mode, _, _, size) in enumerate(CASES):
                if mode == OPENSSH:
                    continue
                data = random.Random(k).randbytes(size)
                if mode == "abort":
                    data = b"!" + data
                clients[k] = Ssh(host, mode, data.replace(b"!", b"?") if mode != "abort" else data,
                                 (b"long-name-" * 8 if mode == "longname" else b"test"),
                                 (132, 50) if mode == "longname" else (80, 24))
                peer.connect(2200 + k, clients[k])
        for k, (mode, _, _, size) in enumerate(CASES):
            if mode == OPENSSH:
                openssh = OpenSsh(tmp, peer, 2200 + k, key + ".pub",
                                  random.Random(k).randbytes(size).replace(b"!", b"?"))
        words, value = run(tmp, peer, card)
        log = openssh.stop() if openssh is not None else ""
        check("the program stores the words of every case", value == CASE_WORDS * len(CASES),
              f"{value}")
        for k, (mode, want, phase, _) in enumerate(CASES):
            name = mode or "plain"
            w = [words.get(RESULTS + CASE_WORDS * k + i, 0) for i in range(CASE_WORDS)]
            client = clients.get(k)
            good = want == PEER_CLOSED and phase == PH_OPEN
            check(f"{name}: ssh_listen", signed(w[0]) == 0, f"{signed(w[0])}")
            check(f"{name}: the session ends with {want}", signed(w[1]) == want,
                  f"{signed(w[1])}" + (f", {client.error}" if client is not None else ""))
            if phase is not None:
                check(f"{name}: in the phase {phase}", w[2] == phase, f"{w[2]}")
            check(f"{name}: at most {SV_STEPS} steps in a call ({w[3]}, {w[4]} in all)",
                  w[3] <= SV_STEPS)
            check(f"{name}: MON_TCP_FREE after the close", w[6] == 0, f"{signed(w[6])}")
            check(f"{name}: the secrets cleared", w[68] == 0)
            check(f"{name}: ssh_send on the free block", signed(w[69]) == E_THANDLE,
                  f"{signed(w[69])}")
            end = 0 if want == ABORTED or good and mode != "close" else want
            user = as_bytes(w[8:25]).split(b"\0")[0]
            check(f"{name}: ssh_info's result and end", w[7] == 0 and signed(w[27]) == end,
                  f"{signed(w[7])} {signed(w[27])}")
            if client is not None and want not in (ABORTED, PEER_CLOSED) or mode in (
                    "drop", "disconnect"):
                check(f"{name}: the server closed the connection",
                      client is not None and client.got_fin)
            if mode == "abort":
                check(f"{name}: the server reset the connection",
                      client is not None and any(c.reset and c.bport == 2200 + k for c in peer.conns))
            if not good and want != ABORTED:
                continue
            check(f"{name}: the user's name", user == (client.user[:64] if client else b"test"),
                  f"{user!r}")
            if client is None:
                continue
            check(f"{name}: the terminal's size", (w[25], w[26]) == client.size,
                  f"{w[25]} {w[26]}")
            check(f"{name}: the client's checks", client.error is None, f"{client.error}")
            keys = client.first_keys or (b"", b"")
            check(f"{name}: the keys and the session's identifier are the client's",
                  as_bytes(w[28:44]) == keys[0] and as_bytes(w[44:60]) == keys[1]
                  and as_bytes(w[60:68]) == client.sid, f"{as_bytes(w[28:32]).hex()}")
            if want == ABORTED:
                continue
            check(f"{name}: {len(client.data)} bytes echoed", client.echo == client.data
                  and w[5] == len(client.data), f"{len(client.echo)} {w[5]}")
            check(f"{name}: the channel's end", client.done, f"{client.closing}")
            if mode == "rekey":
                check(f"{name}: new keys", client.rekeys == 1 and client.next_keys != keys)
            if mode == "requests":
                kinds = [r[0] for r in client.replies]
                check(f"{name}: the replies", kinds == [82, 99, 100, 100, 92, 92, 3, 99, 99]
                      and client.replies[4][1:9] == u32(8, 1)
                      and client.replies[5][1:9] == u32(9, 3), f"{client.replies}")
            if mode == "password":
                check(f"{name}: the method refused once", len(client.replies) == 3,
                      f"{client.replies}")
        lines = [
            ("ssh: the exchange", "kex: algorithm: curve25519-sha256"),
            ("ssh: the host key", "Server host key: ssh-ed25519 " + fp),
            ("ssh: the known host", "is known and matches the ED25519 host key"),
            ("ssh: the cipher", "kex: server->client cipher: chacha20-poly1305@openssh.com"),
            ("ssh: strict KEX", "will use strict KEX ordering"),
            ("ssh: SERVICE_ACCEPT", "SSH2_MSG_SERVICE_ACCEPT received"),
        ]
        assert openssh is not None
        check("ssh: exit status 0", openssh.proc.returncode == 0, f"{openssh.proc.returncode}")
        echo = open(openssh.out, "rb").read()
        check(f"ssh: {len(openssh.data)} bytes echoed", echo == openssh.data, f"{len(echo)}")
        rekeys = log.count("SSH2_MSG_NEWKEYS received") - 1
        check(f"ssh: key exchanges again ({rekeys})", rekeys >= 2)
        for name, text in lines:
            check(name, text in log, log[-1500:] if name == lines[-1][0] else "")
    print(f"{passed}/{passed + failed} passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
