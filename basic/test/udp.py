#!/usr/bin/env python3
"""Run BASIC's UDP OPEN, UDP SEND, UDP CLOSE, UDP$, UDPIP$, and UDPPORT
(issue #194) in niceemu, against the peer of tools/lib/tcppeer.py.

Usage: test/udp.py NICEEMU ROM.bin

niceemu runs the ROM of the tests with --eth-udp and --eth-peer, whose
frames go to tcppeer's peer, the host 10.0.0.2. Its datagrams come back
from the port they went to: to port 7 with ECHO and a blank before
them, to port 8 as they are, and to port 9 as 300 bytes, which UDP$ cuts
to 255; a TFTP request to port 69 gets an ERROR. BASIC's IP "10.0.0.9"
gives the address, and PROGRAM, typed before its RUN, opens the
endpoint on port 6510, shows it, finds no datagram, and sends and takes
back a text, every byte from 0 to 254, an empty datagram, and one too
long, with UDPIP$ and UDPPORT. It sends to a host that does not answer
ARP, to port 0, and to a name with no DNS server, opens port 70000, and
loads a file over TFTP, whose ERROR closes the endpoint and opens it
again on 6510. Then it opens a free port, closes the endpoint, takes and
sends with it closed, and opens it once more before END, which closes
it. Its TRAP prints each error's ER, DS, and DS$, and goes on after it.
Last, NEW closes an endpoint opened in a direct line. The checks read
what RUN and the lines after it print, a line each, and the ports that
the peer's datagrams came from.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. Only the Python standard library is used.
"""

import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
from typing import List, Tuple

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from lib.tcppeer import BOARD_IP, Peer  # noqa: E402

# A guard only, as the program halts: it waits about 3 seconds of the host's
# time for an ARP that no one answers, so a fast host needs more steps (#220)
STEPS = 4_000_000_000
# The program, whose lines are typed before RUN, so that no key is typed
# while UDP$ polls, which would take them into the ring of the keys typed
# ahead. Line 800 waits for a datagram, and line 900 prints each error,
# and goes on after it.
PROGRAM = [
    '10 TRAP 900',
    '20 UDP OPEN 6510: UDP',
    '30 PRINT "["; UDP$; "]"',
    '40 UDP SEND "10.0.0.2", 7, "HELLO": GOSUB 800',
    '50 PRINT M$; " "; UDPIP$; " "; UDPPORT',
    '60 A$ = "": FOR I = 0 TO 254: A$ = A$ + CHR$(I): NEXT I',
    '70 UDP SEND "10.0.0.2", 8, A$: GOSUB 800',
    '80 IF M$ = A$ THEN PRINT "SAME "; LEN(M$)',
    '90 UDP SEND "10.0.0.2", 7, "": GOSUB 800: PRINT "["; M$; "]"',
    '100 UDP SEND "10.0.0.2", 9, "X": GOSUB 800: PRINT LEN(M$); " "; UDPPORT',
    '110 UDP SEND "10.0.0.3", 7, "X"',
    '120 UDP SEND "10.0.0.2", 0, "X"',
    '130 UDP SEND "example.com", 7, "X"',
    '140 UDP OPEN 70000: UDP',
    '150 LOAD "NONE.BIN", "10.0.0.2"',
    '160 UDP: UDP SEND "10.0.0.2", 7, "AGAIN": GOSUB 800: PRINT M$',
    '170 UDP OPEN: UDP SEND "10.0.0.2", 7, "FREE": GOSUB 800: PRINT M$',
    '180 UDP CLOSE: UDP',
    '190 PRINT UDP$',
    '200 UDP SEND "10.0.0.2", 7, "X"',
    '210 UDP OPEN 6511: UDP',
    '220 END',
    '800 DO: M$ = UDP$: LOOP UNTIL M$ <> "": RETURN',
    '900 PRINT "E "; ER; " "; DS; " "; DS$: RESUME NEXT',
]
AFTER = ["UDP", "UDP OPEN 6512", "UDP", "NEW", "UDP"]
INPUT = "\r".join(['IP "10.0.0.9"'] + PROGRAM + ["RUN"] + AFTER + ["HALT", ""])
# What RUN prints, a line each
WANT = [
    "6510",
    "[]",
    "ECHO HELLO 10.0.0.2 7",
    "SAME 255",
    "[ECHO ]",
    "255 9",
    "E 5 44 No answer to ARP from the server, or from the gateway",
    "E 113 41 Not a port: 1 to 65535",
    "E 5 46 No DNS server; DHCP gets one",
    "E 113 41 Not a port: 1 to 65535",
    "6510",
    "E 4 64 TFTP error 1, File not found",
    "6510",
    "ECHO AGAIN",
    "ECHO FREE",
    "0",
    "E 113 42 UDP is not open; UDP OPEN opens it",
    "E 113 42 UDP is not open; UDP OPEN opens it",
    "6511",
    "READY.",
]
# What the lines after the program print
WANT_AFTER = ["0", "6512", "0"]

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


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    emu, rom = sys.argv[1:]
    peer = Peer()
    got: List[Tuple[int, int, bytes]] = []  # the datagrams: the board's port, the peer's, the data

    def on_udp(port: int, data: bytes) -> None:
        f = peer.frames[-1][1]          # the frame of the datagram, which from_emu kept
        ihl = (f[14] & 15) * 4
        bport = struct.unpack(">H", f[14 + ihl:16 + ihl])[0]
        got.append((bport, port, data))
        if port == 7:
            answer = b"ECHO " + data
        elif port == 8:
            answer = data
        elif port == 9:
            answer = bytes(i & 0xFF for i in range(300))
        elif port == 69:
            answer = b"\x00\x05\x00\x01File not found\x00"
        else:
            return
        udp = struct.pack(">HHHH", port, bport, 8 + len(answer), 0) + answer
        peer.send_ip(f[6:12], BOARD_IP, 17, udp)

    peer.on_udp = on_udp
    peer.emu_port = free_port()
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    with tempfile.TemporaryDirectory() as tmp:
        inp = os.path.join(tmp, "input")
        with open(inp, "w") as f:
            f.write(INPUT)
        cmd = [emu, "-i", inp, "-n", str(STEPS), "--eth-udp", f"127.0.0.1:{peer.emu_port}",
               "--eth-peer", f"127.0.0.1:{peer.port}", rom]
        res = subprocess.run(cmd, capture_output=True, timeout=300)
    peer.stop = True
    thread.join()
    out = res.stdout.decode("latin-1").replace("\r", "")
    lines = out.split("\n")

    check("the run halts", "Halted (HALT)" in out, out[-300:])
    run: List[str] = []
    if "RUN" in lines:
        run = lines[lines.index("RUN") + 1:]
    for k, want in enumerate(WANT):
        line = run[k] if k < len(run) else "(none)"
        check(f"line {k + 1} of RUN: {want!r}", line == want, line)
    tail = run[len(WANT):]
    after = [tail[k + 1] for k, typed in enumerate(tail[:-1]) if typed == "UDP"]
    check(f"the lines after RUN: {WANT_AFTER}", after == WANT_AFTER, repr(after))
    ports = [(b, p) for b, p, _ in got]
    check("the datagrams to 7, 8, 7, and 9 came from port 6510",
          ports[:4] == [(6510, 7), (6510, 8), (6510, 7), (6510, 9)], repr(ports[:4]))
    check("the 255 bytes went as they were", len(got) > 1 and got[1][2] == bytes(range(255)),
          repr(got[1][2][:16]) if len(got) > 1 else "")
    check("the empty datagram went empty", len(got) > 2 and got[2][2] == b"",
          repr(got[2]) if len(got) > 2 else "")
    tftp = [b for b, p, _ in got if p == 69]
    check("the request of TFTP came from a port of its own", len(tftp) == 1 and tftp[0] != 6510,
          repr(tftp))
    again = [b for b, p, d in got if d == b"AGAIN"]
    check("after TFTP, the endpoint is on port 6510 again", again == [6510], repr(again))
    free = [b for b, p, d in got if d == b"FREE"]
    check("UDP OPEN alone takes a port from 49152", len(free) == 1 and free[0] >= 49152,
          repr(free))
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
