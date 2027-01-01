#!/usr/bin/env python3
"""Run BASIC's SSH client (issue #250, doc/SSH.md): TCP OPEN with SSH, the
TCP statements on its channel, and TCPKEY$, in niceemu, against the hosts
of tools/lib/sshpeer.py and against BASIC's own server.

Usage: test/sshcl.py NICEEMU ROM.bin ROM_32K.bin SSH.bin

Each part runs with both ROMs of the tests, the MEGA65's and the
Nexys4DDR's, ROM_32K.bin, which has no TLS image and loads the client from
the card, SSH.BIN, at 0x4C400. They run side by side.

- PROGRAM, typed before its RUN, opens channels to the hosts of raw
  packets, 10.0.0.2: two that send bytes, which it sends back, one with a
  key exchange again, and those that fail, whose errors its TRAP keeps.
  It also tries names that are none, an SSH.BIN that is not loaded, one
  with a word changed, and one that HIMEM no longer keeps, which with the
  TLS image in the ROM are no errors, and it checks that the heap has all
  its words again.
- SERVER and CLIENT run in two niceemus on one wire: the client sends
  bytes to our own server, which sends them back, and ends the session.
  The key that TCPKEY$ shows must be SSHKEY$ of the other board.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. It needs what test/ssh.py needs.
"""

import base64
import hashlib
import os
import random
import select
import socket
import subprocess
import sys
import tempfile
import threading
from typing import Dict, List

# The tools in place of this folder, whose dis.py would hide Python's
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[0] = os.path.join(HERE, "..", "..", "tools")
sys.path.append(HERE)
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey  # noqa: E402

import ssh  # noqa: E402
from lib.sshpeer import SshHost, host_card, string  # noqa: E402
from lib.tcppeer import Script  # noqa: E402

LOAD = 'HIMEM = 0x4C400: LOAD "SSH.BIN"'
LONG = "u" * 64
# Line 500 echoes on the channels 1 to 4 until each is closed, and prints
# for each the bytes that came and the key once the channel was open, then
# whether TCPSTATE was 6, the login, and the terminal, or the error, which
# line 900 keeps. Line 600 opens channel 1, and prints the error, or OK.
PROGRAM = [
    '10 TRAP 900: DIM E$(4), H(4), T(4), K$(4): N = 0',
    '20 A$ = "anna@10.0.0.2": P = 2210: GOSUB 600',
    '30 ' + LOAD,
    '40 TRAP 900: DIM E$(4), H(4), T(4), K$(4): N = 0',
    '50 F = FRE(0)',
    '60 TCP OPEN#1, "anna@10.0.0.2", 2200, SSH',
    '70 S = TCPSTATE(1): PRINT S = 1 OR S = 6; " ["; TCPKEY$(1); "] ["; TCPKEY$(2); "] "; TCPCOLS(1); " "; TCPROWS(1)',
    f'80 A$ = "x@" + STRING$(62, "u") + "@10.0.0.2": TCP OPEN#2, A$, 2201, 2048, 1024, SSH',
    '90 TCP OPEN#3, "u@10.0.0.2", 2202, SSH: TCP OPEN#4, "u@10.0.0.2", 2203, SSH: GOSUB 500',
    '100 TCP OPEN#1, "u@10.0.0.2", 2204, SSH: TCP OPEN#2, "u@10.0.0.2", 2205, SSH',
    '110 TCP OPEN#3, "u@10.0.0.2", 2206, SSH: TCP OPEN#4, "u@10.0.0.2", 2207, SSH: GOSUB 500',
    '120 N = 0: P = 2208: A$ = "10.0.0.2": GOSUB 600: A$ = "@10.0.0.2": GOSUB 600',
    '130 A$ = STRING$(65, "u") + "@10.0.0.2": GOSUB 600',
    '140 TCP OPEN#1, "10.0.0.2", 2208: PRINT "["; TCPKEY$(1); "]": TCP CLOSE#1, 1',
    '150 A$ = "": FOR N = 1 TO 4: E$(N) = "": K$(N) = "": NEXT: E$(0) = "": PRINT FRE(0) - F',
    '160 N = 0: A$ = "u@10.0.0.2": P = 2209',
    '170 W = PEEK(0x4D000): POKE 0x4D000, W + 1: GOSUB 600: POKE 0x4D000, W: GOSUB 600',
    '180 HIMEM = 0x4D800: TRAP 900: DIM E$(4): N = 0: A$ = "u@10.0.0.2": P = 2209: GOSUB 600',
    '190 PRINT "END": END',
    '500 FOR N = 1 TO 4: E$(N) = "": H(N) = 0: T(N) = 0: K$(N) = "": NEXT',
    '510 DO: O = 0: FOR N = 1 TO 4',
    '520 S = 1: S = TCPSTATE(N): IF S <> 0 THEN O = 1',
    '530 IF S = 6 THEN H(N) = 1',
    '535 IF S = 2 AND K$(N) = "" THEN K$(N) = TCPKEY$(N)',
    '540 A$ = TCP$(N): T(N) = T(N) + LEN(A$): IF A$ <> "" THEN TCP SEND#N, A$',
    '550 IF S <> 3 OR A$ <> "" THEN 570',
    '560 E$(N) = STR$(H(N)) + " " + TCPUSER$(N) + " " + STR$(TCPCOLS(N)) + " " + STR$(TCPROWS(N)): TCP CLOSE#N',
    '570 NEXT: LOOP UNTIL O = 0',
    '580 FOR N = 1 TO 4: PRINT N; " "; T(N); " "; K$(N): PRINT E$(N): NEXT: RETURN',
    '600 E$(0) = "": TCP OPEN#1, A$, P, SSH: IF E$(0) = "" THEN PRINT "OK": TCP CLOSE#1, 1: RETURN',
    '610 PRINT E$(0): RETURN',
    '900 E$(N) = STR$(ER): IF ER = 113 THEN E$(N) = E$(N) + " " + STR$(DS) + " " + DS$',
    '910 RESUME NEXT',
]
MODES = ["", "rekey", "badsig", "noauth", "noalg", "flip", "badver", "nostrict", "", "", ""]
SIZES = [3000, 6000]                    # the bytes that the first two send

SERVER = [
    '10 PRINT SSHKEY$: TCP LISTEN#1, 2222, SSH',
    '20 DO: S = TCPSTATE(1): A$ = TCP$(1): TCP SEND#1, A$',
    '30 IF A$ <> "" THEN U$ = TCPUSER$(1) + " " + STR$(TCPCOLS(1)) + " " + STR$(TCPROWS(1))',
    '40 LOOP UNTIL S < 5 AND S <> 1 AND S <> 2 AND A$ = "": TCP CLOSE#1: PRINT U$',
]
CLIENT = [
    '10 ' + LOAD,
    '20 TCP OPEN#1, "bo@10.0.0.1", 2222, SSH: DO: S = TCPSTATE(1): LOOP UNTIL S <> 1 AND S <> 6',
    '30 PRINT TCPKEY$(1): PRINT S: B$ = "": N = 0: A$ = STRING$(200, "Q")',
    '40 FOR I = 1 TO 20: TCP SEND#1, A$',
    '50 DO: B$ = TCP$(1): N = N + LEN(B$): LOOP UNTIL N >= 200 * I OR TCPSTATE(1) <> 2: NEXT',
    '60 PRINT N: TCP CLOSE#1: DO: LOOP UNTIL TCPSTATE(1) = 0: PRINT "CLOSED"',
]


def fingerprint(raw: bytes) -> str:
    digest = hashlib.sha256(string(b"ssh-ed25519") + string(raw)).digest()
    return "SHA256:" + base64.b64encode(digest).decode().rstrip("=")


def loaded(image: str) -> str:
    """What LOAD prints of the image"""
    with open(image) as f:
        n = len(f.readlines())
    return f"Words loaded: {n}, 0004C400 to {0x4C400 + n - 1:08X}"


def card(tmp: str, name: str, key: str, image: str) -> str:
    """A card with the host key, and SSH.BIN in NICE."""
    img = os.path.join(tmp, name)
    host_card(img, key)
    subprocess.run(["mcopy", "-i", img, image, "::NICE/SSH.BIN"], check=True)
    return img


def hosts_part(emu: str, rom: str, image: str, key: str, tmp: str) -> None:
    name = os.path.basename(rom)
    img = card(tmp, "hosts.img", key, image)
    hosts: Dict[int, SshHost] = {}
    peer = ssh.new_peer()
    for k, mode in enumerate(MODES):
        data = random.Random(k).randbytes(SIZES[k]) if k < len(SIZES) else b""
        hosts[k] = SshHost(Ed25519PrivateKey.generate(), mode, data)

        def script(host: Script = hosts[k]) -> Script:
            return host
        peer.listen(2200 + k, script)
    got = ssh.run(emu, rom, PROGRAM, peer, img, tmp, ["LIST 60"])
    keys = [fingerprint(host.public(host.key)) for host in hosts.values()]
    no_tls = "113 70 No TLS or SSH on this board"
    small = "32k" in name
    user = "x@" + "u" * 62
    ssh.compare(f"{name}, the hosts", got, [
        no_tls if small else "OK", loaded(image),
        "-1 [] [] 80 32",
        f"1 {SIZES[0]} {keys[0]}", "1 anna 80 32",
        f"2 {SIZES[1]} {keys[1]}", f"1 {user} 80 32",
        "3 0 ", "113 86 Bad SSH host signature",
        "4 0 ", "113 87 SSH login refused",
        "1 0 ", "113 83 No SSH algorithm in common",
        "2 0 ", "113 84 Bad SSH packet",
        "3 0 ", "113 82 SSH protocol error",
        "4 0 ", "113 88 No strict SSH key exchange",
        "14", "14", "14",
        "[]", "0",
        no_tls if small else "OK", "OK", no_tls if small else "OK", "END"])
    ssh.check(f"{name}: LIST shows SSH", ' 60 TCP OPEN#1, "anna@10.0.0.2", 2200, SSH' in got,
              "\n".join(got[-5:]))
    for k, login in ((0, b"anna"), (1, user.encode())):
        host = hosts[k]
        ssh.check(f"{name}: the host {k + 1}: the login, its bytes, and the channel's end",
                  host.error is None and host.login_name == login and host.echo == host.data
                  and host.done, f"{host.error} {host.login_name!r} {len(host.echo)}")
    ssh.check(f"{name}: the host 2: new keys", hosts[1].rekeys == 1)


class Wire(threading.Thread):
    """The wire between two niceemus: the frames of each go to the other,
    and it answers the ARP requests, as niceemu's station answers none."""

    def __init__(self) -> None:
        super().__init__(daemon=True)
        self.socks = [socket.socket(socket.AF_INET, socket.SOCK_DGRAM) for _ in range(2)]
        for s in self.socks:
            s.bind(("127.0.0.1", 0))
        self.emu = [ssh.free_port() for _ in range(2)]
        self.stop = False

    def run(self) -> None:
        while not self.stop:
            for s in select.select(self.socks, [], [], 0.1)[0]:
                i = self.socks.index(s)
                try:
                    f = s.recv(2048)
                except ConnectionError:         # the other has not begun, or has ended
                    continue
                if f[12:14] == b"\x08\x06" and f[20:22] == b"\x00\x01":
                    mac = bytes([2, 0, 0, 0, 0, f[41]])
                    self.socks[i].sendto(f[6:12] + mac + f[12:20] + b"\x00\x02" + mac + f[38:42]
                                         + f[22:32] + bytes(18), ("127.0.0.1", self.emu[i]))
                else:
                    self.socks[1 - i].sendto(f, ("127.0.0.1", self.emu[1 - i]))


def pair_part(emu: str, server_rom: str, rom: str, image: str, key: str, tmp: str) -> None:
    """The server in one niceemu, and the client, with the ROM rom, in the other"""
    name = f"{os.path.basename(rom)}, our own server"
    wire = Wire()
    procs = []
    for i, (board, program) in enumerate(((server_rom, SERVER), (rom, CLIENT))):
        img = card(tmp, f"pair{i}.img", key, image)
        inp = os.path.join(tmp, f"input{i}")
        with open(inp, "w") as f:
            f.write("\r".join([f"POKE 0xFFFFFFB1, 0x200: POKE 0xFFFFFFB2, {i + 1}",
                               f'IP "10.0.0.{i + 1}"', "NEW"] + program + ["RUN", "HALT", ""]))
        cmd = [emu, "-i", inp, "--eth-udp", f"127.0.0.1:{wire.emu[i]}", "--eth-peer",
               f"127.0.0.1:{wire.socks[i].getsockname()[1]}", "--sd0", img, board]
        procs.append(subprocess.Popen(cmd, stdout=subprocess.PIPE))
        if i == 0:
            wire.start()
    said = []
    for proc in reversed(procs):                # the client's end ends the server's session
        try:
            out = proc.communicate(timeout=40)[0]
        except subprocess.TimeoutExpired:
            proc.kill()
            out = proc.communicate()[0]
        lines = out.decode("latin-1").replace("\r", "").split("\n")
        said.append(lines[lines.index("RUN") + 1:] if "RUN" in lines else lines)
    wire.stop = True
    wire.join()
    client, server = said
    fp = server[0]
    ssh.check(f"{name}: SSHKEY$", fp.startswith("SHA256:") and len(fp) == 50, fp)
    ssh.compare(name, client, [loaded(image), fp, "2", "4000", "CLOSED"])
    ssh.compare(f"{name}, the server", server, [fp, "bo 80 32"])


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    emu, rom, rom_32k, image = sys.argv[1:]
    with tempfile.TemporaryDirectory() as tmp:
        key = os.path.join(tmp, "hostkey")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", key], check=True)
        parts: List[threading.Thread] = []
        for k, board in enumerate((rom, rom_32k)):
            dirs = [os.path.join(tmp, f"{part}{k}") for part in ("hosts", "pair")]
            for d in dirs:
                os.mkdir(d)
            parts.append(threading.Thread(target=hosts_part, args=(emu, board, image, key, dirs[0])))
            parts.append(threading.Thread(target=pair_part,
                                          args=(emu, rom, board, image, key, dirs[1])))
        for part in parts:
            part.start()
        for part in parts:
            part.join()
    want = 2 * (31 + 10)
    ssh.check("every part ran to its end", ssh.passed + ssh.failed == want,
              f"{ssh.passed + ssh.failed} checks, not {want}")
    print(f"{ssh.passed} of {ssh.passed + ssh.failed} checks passed")
    sys.exit(1 if ssh.failed else 0)


if __name__ == "__main__":
    main()
