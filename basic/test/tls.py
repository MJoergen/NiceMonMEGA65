#!/usr/bin/env python3
"""Run BASIC's TLS (issue #235, doc/TLS.md): TCP OPEN with TLS, the TCP
statements on its channel, and HTTP$ with https:// and port 443, in
niceemu, against the TLS servers of tools/lib/tlspeer.py.

Usage: test/tls.py NICEEMU ROM.bin [ROM_32K.bin]

niceemu runs the ROM of the tests with --eth-udp and --eth-peer, whose
frames go to tcppeer's peer, the host 10.0.0.2, and with the card of
make_certs, whose NICE/ROOTS has the root of the test's certificates,
which the client then trusts. Each port of the peer has a
server of tlspeer.py: an HTTP server on 443 and 4437, an echo on 4433,
one with no group in common on 4432, a page that ends with close_notify
on 4435, and Raw servers of their own records, which change a byte of a
record on 4434, and send an alert for the first data after the
handshake on 4436. BASIC's IP "10.0.0.9" gives the address, and
PROGRAM, typed before its RUN, fetches pages with HTTP$, echoes on a
channel with TLS, with rings of its own too, reads the page up to the
state 3 of TCPSTATE, opens a second connection with TLS while one is
open, which fails, as does HTTP$ then, and fetches with https:// on
port 4437. Its TRAP prints each error's ER, DS, and DS$, and goes on
after it, and a channel whose TLS failed is closed after it. The checks
read what RUN prints, a line each, and what the servers got.

With ROM_32K.bin, the ROM without the TLS image, as the Nexys4DDR's,
TCP OPEN with TLS and HTTP$ with https:// fail with No TLS or SSH on this board.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. It needs Python's cryptography package.
"""

import os
import socket
import subprocess
import sys
import tempfile
import threading
from typing import Callable, Dict, List

# The tools in place of this folder, whose dis.py would hide Python's
sys.path[0] = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools")
from lib.tcppeer import Peer, Script  # noqa: E402
from lib.tlspeer import Echo, Http, Page, Raw, Tls, make_certs, server_context  # noqa: E402

STEPS = 2_000_000_000
OK = b"HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\n"
ANSWERS: Dict[str, bytes] = {
    "/ok": OK + "Copenhagen: +8°C\n".encode(),
    "/404": b"HTTP/1.0 404 Not Found\r\n\r\nNo such page\n",
}
PAGE = bytes(0x41 + i % 26 for i in range(3000))
# The program, whose lines are typed before RUN. Line 800 reads channel N
# up to the end, into T bytes, and 900 prints each error, and goes on
# after it.
PROGRAM = [
    '10 TRAP 900',
    '20 PRINT "["; HTTP$("https://10.0.0.2", "/ok"); "]"',
    '30 PRINT "["; HTTP$("10.0.0.2:443", "/x"); "]"',
    '40 PRINT "["; HTTP$("HTTPS://10.0.0.2:443", "/y"); "]"',
    '50 PRINT HTTP$("https://10.0.0.2", "/404")',
    '60 TCP OPEN#1, "10.0.0.2", 4433, TLS: PRINT TCPSTATE(1)',
    '70 TCP SEND#1, "HELLO, TLS": A$ = ""',
    '80 DO: A$ = A$ + TCP$(1): LOOP UNTIL LEN(A$) >= 10: PRINT A$',
    '90 TCP OPEN#2, "10.0.0.2", 4433, TLS',
    '100 PRINT TCPSTATE(2)',
    '110 PRINT HTTP$("https://10.0.0.2", "/ok")',
    '120 TCP CLOSE#1',
    '130 TCP OPEN#2, "10.0.0.2", 4433, 1024, 256, TLS: TCP SEND#2, "AGAIN"',
    '140 A$ = "": DO: A$ = A$ + TCP$(2): LOOP UNTIL LEN(A$) >= 5: PRINT A$; " "; TCPIP$(2)',
    '150 TCP CLOSE#2, 1',
    '160 TCP OPEN#3, "10.0.0.2", 4432, TLS',
    '170 PRINT TCPSTATE(3)',
    '180 TCP OPEN#3, "10.0.0.2", 4434, TLS',
    '190 TCP OPEN#4, "10.0.0.2", 4436, TLS: TCP SEND#4, "X"',
    '200 DO: A$ = TCP$(4): LOOP UNTIL TCPSTATE(4) <> 2',
    '210 PRINT TCPSTATE(4)',
    '220 N = 1: TCP OPEN#1, "10.0.0.2", 4435, TLS',
    '230 TCP SEND#1, "GET / HTTP/1.0" + CHR$(13) + CHR$(10) + CHR$(13) + CHR$(10)',
    '240 GOSUB 800: PRINT T; " "; TCPSTATE(1): TCP CLOSE#1',
    '250 PRINT "["; HTTP$("https://10.0.0.2", "/ok"); "]"',
    '255 PRINT "["; HTTP$("https://10.0.0.2:4437", "/x"); "]"',
    '260 PRINT "END"',
    '270 END',
    '800 T = 0: DO: A$ = TCP$(N): T = T + LEN(A$): LOOP UNTIL A$ = "" AND TCPSTATE(N) <> 2: RETURN',
    '900 PRINT "E "; ER; " "; DS; " "; DS$: RESUME NEXT',
]
# What RUN prints, a line each
WANT = [
    "[Copenhagen: +8\xb0C]",
    "[/x]",
    "[/y]",
    "E 4 69 HTTP status 404, No such page",
    "2",
    "HELLO, TLS",
    "E 113 71 TLS is in use",
    "0",
    "E 113 71 TLS is in use",
    "AGAIN 10.0.0.2",
    "E 113 74 TLS alert 40",
    "0",
    "E 113 75 Bad TLS record",
    "E 113 74 TLS alert 80",
    "0",
    "3000 3",
    "[Copenhagen: +8\xb0C]",
    "[/x]",
    "END",
]
# Without the TLS image
PROGRAM_32K = [
    '10 TRAP 900',
    '20 TCP OPEN#1, "10.0.0.2", 4433, TLS',
    '30 PRINT TCPSTATE(1)',
    '40 PRINT HTTP$("https://10.0.0.2", "/ok")',
    '50 PRINT "END"',
    '60 END',
    '900 PRINT "E "; ER; " "; DS; " "; DS$: RESUME NEXT',
]
WANT_32K = [
    "E 113 70 No TLS or SSH on this board",
    "0",
    "E 113 70 No TLS or SSH on this board",
    "END",
]

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail!r}"))
    if ok:
        passed += 1
    else:
        failed += 1


def free_port() -> int:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))
    port: int = s.getsockname()[1]
    s.close()
    return port


def run(emu: str, rom: str, program: List[str], scripts: Dict[int, Callable[[], Script]],
        tmp: str) -> List[str]:
    """The program run in niceemu against the servers: the lines that RUN
    prints."""
    peer = Peer()
    for port, script in scripts.items():
        peer.listen(port, script)
    peer.emu_port = free_port()
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    inp = os.path.join(tmp, "input")
    with open(inp, "w") as f:
        f.write("\r".join(['IP "10.0.0.9"'] + program + ["RUN", "HALT", ""]))
    cmd = [emu, "-i", inp, "-n", str(STEPS), "--eth-udp", f"127.0.0.1:{peer.emu_port}",
           "--eth-peer", f"127.0.0.1:{peer.port}", "--sd0", os.path.join(tmp, "card.img"), rom]
    res = subprocess.run(cmd, capture_output=True, timeout=600)
    peer.stop = True
    thread.join()
    out = res.stdout.decode("latin-1").replace("\r", "")
    check(f"{os.path.basename(rom)}: the run halts", "Halted (HALT)" in out, out[-300:])
    lines = out.split("\n")
    return lines[lines.index("RUN") + 1:] if "RUN" in lines else []


def lines(name: str, got: List[str], want: List[str]) -> None:
    for k, line in enumerate(want):
        have = got[k] if k < len(got) else "(none)"
        check(f"{name}: line {k + 1} of RUN: {line!r}", have == line, have)


def main() -> None:
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    emu, rom = sys.argv[1:3]
    with tempfile.TemporaryDirectory() as tmp:
        certs = make_certs(tmp, "tls.test")
        ctx = server_context(certs["leaf.pem"], certs["key.pem"])
        p256 = server_context(certs["leaf.pem"], certs["key.pem"], group="prime256v1")
        from cryptography import x509
        from cryptography.hazmat.primitives import serialization
        leaf = x509.load_pem_x509_certificate(open(certs["leaf.pem"], "rb").read())
        leaf_der = leaf.public_bytes(serialization.Encoding.DER)
        key = serialization.load_pem_private_key(open(certs["key.pem"], "rb").read(), None)
        requests: List[bytes] = []
        servers: Dict[int, List[Script]] = {}

        def keep(port: int, make: Callable[[], Script]) -> Callable[[], Script]:
            def script() -> Script:
                s = make()
                servers.setdefault(port, []).append(s)
                return s
            return script
        scripts: Dict[int, Callable[[], Script]] = {
            443: keep(443, lambda: Tls(ctx, Http(ANSWERS, requests))),
            4433: keep(4433, lambda: Tls(ctx, Echo([16384], 0))),
            4432: keep(4432, lambda: Tls(p256, Echo([1], 1))),
            4434: keep(4434, lambda: Raw([leaf_der], key, "flip")),
            4435: keep(4435, lambda: Tls(ctx, Page(PAGE, 1000))),
            4436: keep(4436, lambda: Raw([leaf_der], key, "appalert")),
            4437: keep(4437, lambda: Tls(ctx, Http(ANSWERS, requests))),
        }
        lines(os.path.basename(rom), run(emu, rom, PROGRAM, scripts, tmp), WANT)
        ok = [r for r in requests if r.startswith(b"GET /ok ")]
        request = (b"GET /ok HTTP/1.0\r\nHost: 10.0.0.2\r\nUser-Agent: NiceMon/V9.9\r\n"
                   b"Connection: close\r\n\r\n")
        check("the request of /ok, its Host without https://", bool(ok) and ok[0] == request,
              repr(ok[:1]))
        y = [r for r in requests if r.startswith(b"GET /y ")]
        check("the Host of /y has the port", len(y) == 1
              and b"\r\nHost: 10.0.0.2:443\r\n" in y[0], repr(y))
        echoes = [s for s in servers.get(4433, []) if isinstance(s, Tls)]
        check("the echo got the bytes of channel 1, and its close_notify",
              len(echoes) >= 1 and bytes(echoes[0].text) == b"HELLO, TLS" and echoes[0].notified,
              repr([(bytes(e.text), e.notified) for e in echoes]))
        check("the echo of channel 2 got its bytes, after the one that TLS refused",
              [bytes(e.text) for e in echoes[1:]] == [b"", b"AGAIN"],
              repr([bytes(e.text) for e in echoes]))
        flips = [s for s in servers.get(4434, []) if isinstance(s, Raw)]
        check("the client sent bad_record_mac to the flipped record",
              len(flips) == 1 and flips[0].alerts[-1:] == [20],
              repr([f.alerts for f in flips]))
        if len(sys.argv) == 4:
            got = run(emu, sys.argv[3], PROGRAM_32K, {}, tmp)
            lines(os.path.basename(sys.argv[3]), got, WANT_32K)
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
