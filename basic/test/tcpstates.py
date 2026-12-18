#!/usr/bin/env python3
"""The states of a TCP connection that the other tests do not reach,
with BASIC's channels, in niceemu, against the peer of
tools/lib/tcppeer.py (issue #244).

Usage: test/tcpstates.py NICEEMU ROM.bin

monitor/test/tcp.nasm and tools/tcptest.py test the monitor's TCP, case
by case. These cases fill the cells of its table of states and events
that they leave empty:

- S: both ends close at once. The peer holds the board's FIN, and sends
  its own, which does not acknowledge it, so that the board goes from
  FIN-WAIT-1 to CLOSING. Then the peer takes the board's FIN, and
  acknowledges it, which frees the handle.
- L: a RST in LAST-ACK. The peer closes first, and the program then
  closes too; the peer holds the board's FIN, and resets.
- F: a RST in FIN-WAIT-2. The program closes first; the peer
  acknowledges the FIN, sends no FIN of its own, and resets.
- C: a RST in CLOSE-WAIT. The peer closes, and then resets, before the
  program closes.
- Y: a SYN on a connection that is open, from the same port, with
  another sequence number: the board answers with an ACK, and keeps the
  connection, whose next bytes come through.

The board keeps no TIME-WAIT, so after S the peer's ACK of the FIN
that the board sent again gets a RST, which the test allows.

The program asks the peer for each case with a datagram from its UDP
port 6600 to the peer's port 99, as test/tcp.py does, and prints the
states of TCPSTATE that it sees, each new one, until the one that ends
the case, or 5 seconds. The checks read those lines, and what the peer
got from the board.

It prints a line for each check, and last how many passed, and exits
with status 1 when one fails. Only the Python standard library is used.
"""

import os
import socket
import subprocess
import sys
import tempfile
import threading
import time
from typing import Dict, List, Optional

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from lib.tcppeer import ACK, FIN, RST, SYN, Conn, Peer, Script, Segment  # noqa: E402

STEPS = 4_000_000_000
CTRL = 99                               # the peer's port of the datagrams that drive it
HOLD = 0.3                              # the seconds that the peer waits before its next move
# Line 800 prints each new state of channel 1 until W, or 5 seconds,
# and 820 sends C$ to the peer
PROGRAM = [
    '10 UDP OPEN 6600: N = 1',
    '20 TCP LISTEN#1, 6620: C$ = "S 6620": GOSUB 820: W = 2: GOSUB 800',
    '30 TCP CLOSE#1: PRINT "S "; : W = 0: GOSUB 800',
    '40 TCP LISTEN#1, 6621: C$ = "L 6621": GOSUB 820: W = 3: GOSUB 800',
    '50 TCP CLOSE#1: PRINT "L "; : W = 0: GOSUB 800',
    '60 TCP LISTEN#1, 6622: C$ = "F 6622": GOSUB 820: W = 2: GOSUB 800',
    '70 TCP CLOSE#1: PRINT "F "; : W = 0: GOSUB 800',
    '80 TCP LISTEN#1, 6623: C$ = "C 6623": GOSUB 820: PRINT "C "; : W = -54: GOSUB 800',
    '90 TCP CLOSE#1: PRINT TCPSTATE(1)',
    '100 TCP LISTEN#1, 6624: C$ = "Y 6624": GOSUB 820: W = 2: GOSUB 800',
    '110 M$ = "": T = TI: DO: M$ = M$ + TCP$(1): LOOP UNTIL LEN(M$) >= 2 OR TI - T > 5000000',
    '120 PRINT "Y "; M$; " "; TCPSTATE(1): TCP CLOSE#1, 1: END',
    '800 T = TI: P = 99',
    '810 S = TCPSTATE(N): IF S <> P THEN PRINT S; " "; : P = S',
    '815 IF S <> W AND TI - T < 5000000 THEN 810',
    '818 PRINT: RETURN',
    '820 UDP SEND "10.0.0.2", 99, C$: RETURN',
]
INPUT = "\r".join(['IP "10.0.0.9"'] + PROGRAM + ["RUN", "HALT", ""])

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail!r}"))
    if ok:
        passed += 1
    else:
        failed += 1


class Case(Script):
    """The peer of one case: what it does at the open, at the board's
    FIN, and HOLD seconds after its last move."""

    def __init__(self, kind: str) -> None:
        self.kind = kind
        self.held: Optional[Segment] = None
        self.due = 0.0                  # when the next move is due, or 0
        self.step = 0
        self.rst_at = 0.0               # when the peer reset

    def later(self) -> None:
        self.due = time.monotonic() + HOLD

    def on_open(self, c: Conn) -> None:
        if self.kind in "LC":
            c.close()                   # the peer closes first
            if self.kind == "C":
                self.later()
        elif self.kind == "Y":
            self.later()

    def on_segment(self, c: Conn, s: Segment) -> bool:
        if s.flags & FIN and self.held is None and self.kind in "SL":
            self.held = s               # the board's FIN, held
            if self.kind == "S":
                c.close()               # a FIN that does not acknowledge it
            self.later()
            return False
        return True

    def on_fin(self, c: Conn) -> None:
        if self.kind == "F":
            self.later()                # no FIN of its own, but a RST
        elif not c.fin_queued:
            c.close()

    def on_tick(self, c: Conn, now: float) -> None:
        if not self.due or now < self.due:
            return
        self.due = 0.0
        if self.kind == "S" and self.held is not None:
            c.take(self.held)
        elif self.kind in "LFC":
            c.rst()
            self.rst_at = now
        elif self.kind == "Y" and self.step == 0:
            # A SYN from the same port, with a new sequence number
            c.segment(SYN, (c.snd_nxt + 100000) & 0xFFFFFFFF, ack=0, options=b"")
            self.step = 1
            self.later()
        elif self.kind == "Y" and self.step == 1:
            c.send(b"OK")
            self.step = 2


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
    conns: Dict[str, Conn] = {}

    def on_udp(port: int, data: bytes) -> None:
        if port != CTRL or not data:
            return
        kind, bport = data.decode("latin-1").split()
        conns[kind] = peer.connect(int(bport), Case(kind))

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
    run = lines[lines.index("RUN") + 1:] if "RUN" in lines else []

    def shown(tag: str) -> List[str]:
        for line in run:
            if line.startswith(tag + " "):
                return line[len(tag) + 1:].split()
        return []

    check("the run halts", "Halted (HALT)" in out, out[-300:])
    for tag, want in (("S", ["4", "0"]), ("L", ["4", "0"]), ("F", ["4", "0"]),
                      ("C", ["3", "-54"])):
        got = shown(tag)
        check(f"{tag}: the states end {' '.join(want)}", got[-2:] == want, " ".join(got))
    check("Y: the bytes after the SYN came, and the connection is open", shown("Y") == ["OK", "2"],
          " ".join(shown("Y")))

    def board(kind: str) -> List[Segment]:
        return conns[kind].log if kind in conns else []

    s = board("S")
    c = conns.get("S")
    check("S: the board acknowledged the peer's FIN, in CLOSING", c is not None and c.fin_sent
          and c.snd_una == c.snd_nxt, repr(s[-4:]))
    # The board keeps no TIME-WAIT: once the peer has acknowledged its
    # FIN, the handle is free, and an ACK after it, to the FIN sent
    # again, gets a RST with the ACK's number, as one to no connection
    fins = [x for x in s if x.flags & FIN]
    rsts = [i for i, x in enumerate(s) if x.flags & RST]
    check("S: no RST, but one to an ACK after the handle was freed",
          not rsts or (rsts == [len(s) - 1] and bool(fins)
                       and s[-1].seq == (fins[0].seq + 1) & 0xFFFFFFFF), repr(s[-4:]))
    for kind in "LFC":
        k = conns.get(kind)
        script = k.script if k is not None else None
        late = [x for x in board(kind) if isinstance(script, Case) and script.rst_at
                and x.when > script.rst_at + 0.1]
        check(f"{kind}: the peer reset, and the board sent nothing after it",
              isinstance(script, Case) and script.rst_at > 0 and not late, repr(late[:3]))
    y = board("Y")
    # The last segment is the RST of the program's TCP CLOSE#1, 1
    check("Y: the board answered the SYN with an ACK, and sent no RST before the close",
          any(x.flags == ACK for x in y) and not any(x.flags & RST for x in y[:-1]),
          repr(y[-4:]))
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
