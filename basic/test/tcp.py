#!/usr/bin/env python3
"""Run BASIC's TCP LISTEN, TCP OPEN, TCP SEND, TCP CLOSE, TCP$, TCPSTATE,
and TCPIP$ (issue #207) in niceemu, against the peer of
tools/lib/tcppeer.py.

Usage: test/tcp.py NICEEMU ROM.bin

niceemu runs the ROM of the tests with --eth-udp and --eth-peer, whose
frames go to tcppeer's peer, the host 10.0.0.2. BASIC's IP "10.0.0.9"
gives the address, and PROGRAM, typed before its RUN, tells the peer
what to do with datagrams to its port 99, from UDP's endpoint on port
6600: C, a connection to a port where BASIC listens, whose peer sends
P and its name once it is open; S, bytes to send on it; F, its FIN; R,
its RST; and A, to take the board's FIN, which a peer that closed first
holds until then, so that the program sees the state 4 of its TCP CLOSE
however slow niceemu is. It then acknowledges the FIN, and answers with
the datagram D and its name. The peer also echoes on port 7, where it
answers no SYN before the datagram O, so that the program sees the
state 1 of its TCP OPEN however slow niceemu is, and refuses port 81.

The program listens on channel 1, sends a banner while it listens,
and reads the peer's bytes with TCP$ and its M, 0 too; it listens with
two channels on one port, which two peers take, sends to each, and
then one peer closes, whose channel BASIC closes, and the other resets.
The handle that the close frees is the one that TCP LISTEN takes next,
for another channel, so TCPSTATE of the closed one is 0, and TCP$ is
"". It opens a connection to the echo, and to the refused port, and
makes the errors of a mistake and of the network, which its TRAP
prints with ER, DS, and DS$. It listens with rings of 64 bytes, which
FRE measures before any channel is open, for a peer whose window stays
0: TCP SEND with K takes 64 bytes, and without K waits 10 seconds and
resets. It sweeps the heap while a channel is open, with a hole above
the block and a string below it, which the bytes after it show unmoved,
and which the sweep moves up into the hole (issue #239), so that FRE
falls by the block's 291 words alone, and again after the channel
closed, with the code of a function of COMPILE (issue #219) above the
block and of another below it, whose values are right after it. The
second is pinned too, so the room of the closed channel stays a hole
above it, which FRE does not count, 307 words with the code's own 16
(issue #257), and which the next channel takes. Two channels
that close and listen again by turns take the room that the other left
(issue #237), and so do a block with a smaller ring, and one of the old
size after it, so that FRE stays the same. With all four channels open HTTP$ fails, and TCP CLOSE alone
closes them. Last, END, CLR, and HIMEM close a channel, which lines
typed keep from line to line. The checks read what RUN and the lines
after it print, a line each, and what each of the peer's connections
got.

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
from typing import Dict, List, Optional

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from lib.tcppeer import BOARD_IP, FIN, Conn, Peer, Script, Segment  # noqa: E402

STEPS = 4_000_000_000
CTRL = 99                               # the peer's port of the datagrams that drive it
BOARD_UDP = 6600                        # the program's port of UDP
# The program, whose lines are typed before RUN, so that no key is typed
# while it polls. Line 800 waits for the state W of channel N, 810 for L
# bytes of channel N in M$, 820 sends C$ to the peer, 830 waits for its
# datagram D$, and 900 prints each error, and goes on after it.
PROGRAM = [
    '10 TRAP 900: UDP OPEN 6600',
    '15 F = FRE(0): TCP LISTEN#4, 6514, 64, 64: PRINT F - FRE(0): TCP CLOSE#4, 1',
    '20 TCP LISTEN#1, 6510: PRINT TCPSTATE(1); " "; TCPIP$(1)',
    '30 TCP SEND#1, "BANNER", K: PRINT K',
    '40 C$ = "CA 6510": GOSUB 820: N = 1: W = 2: GOSUB 800',
    '50 PRINT TCPSTATE(1); " "; TCPIP$(1)',
    '60 L = 2: GOSUB 810: PRINT M$; " ["; TCP$(1, 0); "]"',
    '70 C$ = "SA WORLD": GOSUB 820: DO: A$ = TCP$(1, 2): LOOP UNTIL A$ <> ""',
    '80 PRINT A$; " "; TCP$(1): TCP SEND#1, "AFTER"',
    '100 TCP LISTEN#2, 6511: TCP LISTEN#3, 6511',
    '110 C$ = "CB 6511": GOSUB 820: C$ = "CC 6511": GOSUB 820',
    '120 W = 2: N = 2: GOSUB 800: N = 3: GOSUB 800',
    '130 L = 2: N = 2: GOSUB 810: X$ = M$: N = 3: GOSUB 810: Y$ = M$',
    '140 IF X$ < Y$ THEN PRINT X$; Y$ ELSE PRINT Y$; X$',
    '150 TCP SEND#2, "TO" + X$: TCP SEND#3, "TO" + Y$',
    '160 IF X$ = "PB" THEN NB = 2: NC = 3 ELSE NB = 3: NC = 2',
    '170 C$ = "FB": GOSUB 820: N = NB: W = 3: GOSUB 800: PRINT "["; TCP$(NB); "] "; TCPSTATE(NB)',
    '180 TCP CLOSE#NB: PRINT TCPSTATE(NB): C$ = "AB": GOSUB 820: GOSUB 830',
    '190 TCP LISTEN#4, 6512: PRINT D$; " "; TCPSTATE(NB); " "; TCPSTATE(4); " ["; TCP$(NB); "]"',
    '200 C$ = "RC": GOSUB 820: DO: S = TCPSTATE(NC): LOOP UNTIL S < 0: PRINT S',
    '210 TCP SEND#NC, "X", K: PRINT K; " ["; TCP$(NC); "] "; TCPIP$(NC)',
    '220 TCP CLOSE#NC: PRINT TCPSTATE(NC); " "; TCPIP$(NC)',
    '230 TCP OPEN#NC, "10.0.0.2", 7: PRINT TCPSTATE(NC); " "; TCPIP$(NC)',
    '240 C$ = "O": GOSUB 820: N = NC: W = 2: GOSUB 800: TCP SEND#NC, "PING": L = 4: GOSUB 810: PRINT M$',
    '250 TCP CLOSE#NC: W = 0: GOSUB 800: PRINT "CLOSED"',
    '260 TCP OPEN#NC, "10.0.0.2", 81: DO: S = TCPSTATE(NC): LOOP UNTIL S < 0: PRINT S',
    '270 TCP CLOSE#NC: PRINT TCPSTATE(NC)',
    '300 TCP LISTEN#5, 6513',
    '310 TCP LISTEN#1, 6513',
    '320 PRINT TCP$(1, 256)',
    '330 TCP LISTEN#NC, 6513, 63, 512',
    '340 TCP LISTEN#NC, 6513, 512, 65536',
    '350 TCP LISTEN#NC, 4510',
    '360 TCP OPEN#NC, "example.com", 80',
    '370 TCP CLOSE#NC: TCP CLOSE#NC, 1: TCP SEND#NC, "X", K: PRINT K; " "; TCPSTATE(NC)',
    '380 TCP CLOSE#NC, 2',
    '390 TCP CLOSE#0',
    '400 TCP LISTEN#NC, 6514, 64, 64',
    '410 C$ = "CZ 6514 0": GOSUB 820: N = NC: W = 2: GOSUB 800: L = 2: GOSUB 810',
    '420 TCP SEND#NC, STRING$(100, "Z"), K: PRINT K',
    '430 T = TI: TCP SEND#NC, "Y": PRINT TCPSTATE(NC); " "; INT((TI - T) / 1000000)',
    '440 A$ = STRING$(40, "A"): X$ = STRING$(20, "X"): B$ = "": COMPILE FNC: F = FRE(0)',
    '450 TCP LISTEN#NC, 6515: X$ = "": B$ = STRING$(20, "B")',
    '460 G = FRE(0): PRINT F - G; " "; A$ = STRING$(40, "A"); " "; B$ = STRING$(20, "B")',
    '465 COMPILE FND',
    '470 C$ = "CQ 6515 1": GOSUB 820: N = NC: W = 2: GOSUB 800: L = 2: GOSUB 810',
    '480 TCP SEND#NC, M$ + "!": PRINT M$; " "; TCPIP$(NC)',
    '490 TCP CLOSE#NC, 1: B$ = "": PRINT TCPSTATE(NC); " "; F - FRE(0)',
    '495 PRINT FNC(5); " "; FND(5)',
    '496 TCP LISTEN#NB, 6519: TCP LISTEN#NC, 6519: F2 = FRE(0)',
    '497 FOR I = 1 TO 8: TCP CLOSE#NB, 1: TCP LISTEN#NB, 6519: TCP CLOSE#NC, 1: TCP LISTEN#NC, 6519: NEXT',
    '498 TCP CLOSE#NB, 1: TCP LISTEN#NB, 6519, 512, 256: G2 = FRE(0)',
    '499 TCP CLOSE#NB, 1: TCP LISTEN#NB, 6519: PRINT F2 - G2; " "; F2 - FRE(0)',
    '500 FOR I = 1 TO 4: TCP CLOSE#I, 1: TCP LISTEN#I, 6516: NEXT',
    '510 PRINT HTTP$("10.0.0.2", "/")',
    '520 TCP CLOSE: PRINT TCPSTATE(1); " "; TCPSTATE(4)',
    '530 TCP LISTEN#1, 6517: END',
    '600 DEF FNC(X) = X * 2',
    '610 DEF FND(X) = X * 3',
    '800 DO: S = TCPSTATE(N): LOOP UNTIL S = W: RETURN',
    '810 M$ = "": DO: M$ = M$ + TCP$(N): LOOP UNTIL LEN(M$) >= L: RETURN',
    '820 UDP SEND "10.0.0.2", 99, C$: RETURN',
    '830 DO: D$ = UDP$: LOOP UNTIL D$ <> "": RETURN',
    '900 PRINT "E "; ER; " "; DS; " "; DS$: RESUME NEXT',
]
# The lines typed before the program: a channel stays open from line to
# line, K9 is made by its comma, and CLR, HIMEM, and an edit close it
BEFORE = [
    'TCP LISTEN#1, 6518',
    'TCP SEND#1, "HI", K9: PRINT K9',
    'PRINT TCPSTATE(1)',
    'CLR',
    'PRINT TCPSTATE(1)',
    'TCP LISTEN#1, 6518',
    'HIMEM = HIMEM',
    'PRINT TCPSTATE(1)',
    'TCP LISTEN#1, 6518',
    '1 REM',
    'PRINT TCPSTATE(1)',
]
# The line typed after RUN, whose keys wait in the ring of the keys typed
# ahead, 31 at most: END closed the channel
AFTER = ['PRINT TCPSTATE(1)']
INPUT = "\r".join(['IP "10.0.0.9"'] + BEFORE + PROGRAM + ["RUN"] + AFTER + ["HALT", ""])
# What RUN prints, a line each
WANT = [
    "67",
    "5 0.0.0.0",
    "6",
    "2 10.0.0.2",
    "PA []",
    "WO RLD",
    "PBPC",
    "[] 3",
    "4",
    "DB 0 5 []",
    "-54",
    "0 [] 10.0.0.2",
    "0 0.0.0.0",
    "1 10.0.0.2",
    "PING",
    "CLOSED",
    "-53",
    "0",
    "E 14 0 ",
    "E 2 0 ",
    "E 14 0 ",
    "E 14 0 ",
    "E 14 0 ",
    "E 113 41 Not a port: 1 to 65535",
    "E 5 46 No DNS server; DHCP gets one",
    "0 0",
    "E 14 46 No DNS server; DHCP gets one",
    "E 14 46 No DNS server; DHCP gets one",
    "64",
    "0 10",
    "291 -1 -1",
    "PQ 10.0.0.2",
    "0 307",
    "10 15",
    "0 0",
    "E 113 51 Network error 51",
    "0 0",
    "READY.",
]
# What the lines typed before the program print, and that after it, each
# after its line
WANT_BEFORE = ["2", "5", "0", "0", "0"]
WANT_AFTER = ["0"]

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail!r}"))
    if ok:
        passed += 1
    else:
        failed += 1


class Board:
    """The board's address for the peer's datagrams, from its first."""
    mac: Optional[bytes] = None


def to_board(peer: Peer, data: bytes) -> None:
    """A datagram from the peer's port CTRL to the program's port."""
    if Board.mac is None:
        return
    udp = struct.pack(">HHHH", CTRL, BOARD_UDP, 8 + len(data), 0) + data
    peer.send_ip(Board.mac, BOARD_IP, 17, udp)


class Client(Script):
    """A peer that connects to a port where BASIC listens: it sends P and
    its name once the connection is open, and the datagram D and its name
    once the board's FIN came after its own. With deaf, it announces a
    window of 0, and passes over every segment with data, so that the
    board's ring to send stays full. After its own FIN it holds the
    board's, until the datagram A."""

    def __init__(self, peer: Peer, name: str, deaf: bool) -> None:
        self.peer = peer
        self.name = name
        self.deaf = deaf
        self.window = 0 if deaf else 8192
        self.takes_fin = False
        self.held: Optional[Segment] = None

    def on_open(self, c: Conn) -> None:
        c.send(b"P" + self.name.encode())

    def on_fin(self, c: Conn) -> None:
        c.close()
        to_board(self.peer, b"D" + self.name.encode())

    def on_segment(self, c: Conn, s: Segment) -> bool:
        if s.flags & FIN and c.fin_sent and not self.takes_fin:
            self.held = s
            return False
        return not (self.deaf and s.data)

    def take_fin(self, c: Conn) -> None:
        self.takes_fin = True
        if self.held is not None:
            c.take(self.held)


class Echo(Script):
    """A server that sends back what it gets, and that answers a SYN once
    the datagram O has come."""
    whole = True                        # sends as Linux does
    answers = False

    def on_syn(self, c: Conn, s: Segment) -> bool:
        return Echo.answers

    def on_data(self, c: Conn, data: bytes) -> None:
        c.send(data)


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
    peer.listen(7, Echo)
    clients: Dict[str, Conn] = {}

    def on_udp(port: int, data: bytes) -> None:
        if port != CTRL or not data:
            return
        Board.mac = peer.frames[-1][1][6:12]
        words = data.decode("latin-1").split(" ", 1)
        op, name = words[0][0], words[0][1:]
        arg = words[1] if len(words) > 1 else ""
        if op == "C":
            ports = arg.split()
            script = Client(peer, name, len(ports) > 1 and ports[1] == "0")
            clients[name] = peer.connect(int(ports[0]), script)
        elif op == "S":
            clients[name].send(arg.encode("latin-1"))
        elif op == "F":
            clients[name].close()
        elif op == "R":
            clients[name].rst()
        elif op == "A":
            client = clients[name].script
            assert isinstance(client, Client)
            client.take_fin(clients[name])
        elif op == "O":
            Echo.answers = True
            for c in peer.conns_on(7):
                c.syn_ack()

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
        res = subprocess.run(cmd, capture_output=True, timeout=600)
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
    before = lines[:lines.index("RUN")] if "RUN" in lines else []
    shown = [before[k + 1] for k, typed in enumerate(before[:-1])
             if typed.startswith("PRINT") or typed.startswith("TCP SEND")]
    check(f"the lines before the program: {WANT_BEFORE}", shown == WANT_BEFORE, repr(shown))
    tail = run[len(WANT):]
    after = [tail[k + 1] for k, typed in enumerate(tail[:-1]) if typed in AFTER]
    check(f"the line after RUN: {WANT_AFTER}", after == WANT_AFTER, repr(after))

    def got(name: str) -> bytes:
        return clients[name].received if name in clients else b"?"

    check("peer A got the banner, then AFTER", got("A") == b"BANNERAFTER", repr(got("A")))
    check("the reset of channel 1 reached peer A", "A" in clients and clients["A"].reset)
    check("peers B and C got their own bytes", (got("B"), got("C")) == (b"TOPB", b"TOPC"),
          repr((got("B"), got("C"))))
    check("peer Z, with a window of 0, got the reset after the wait",
          "Z" in clients and clients["Z"].reset)
    check("peer Q got its bytes back after the sweep", got("Q") == b"PQ!", repr(got("Q")))
    echo = peer.conns_on(7)
    check("the echo got PING, and the board's FIN",
          len(echo) == 1 and echo[0].received == b"PING" and echo[0].got_fin,
          repr([(c.received, c.got_fin) for c in echo]))
    refused = [s for s in peer.no_conn if s.dport == 81]
    check("the SYN to port 81 was refused", len(refused) >= 1, repr(refused))
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
