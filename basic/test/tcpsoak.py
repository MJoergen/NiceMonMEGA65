#!/usr/bin/env python3
"""A soak test of BASIC's TCP channels whose lifetimes overlap (issue
#244), in niceemu, against the peer of tools/lib/tcppeer.py.

Usage: test/tcpsoak.py NICEEMU ROM.bin [CONNECTIONS [SEED]]

The program is an echo server on three channels, which all listen on
port 6600. Each line that comes on a channel goes back on it, and into
one of 40 strings, with up to 100 characters more, so that the strings
in the heap change between the listens. A channel that the peer closed
is closed with TCP CLOSE, so that it waits in LAST-ACK for the peer's
ACK. A line Q makes the board close first. A channel that was reset is
closed, and a closed channel listens again.

After each TCP LISTEN the program prints its count, FRE(0), and the
words of the holes in the heap after that sweep, the room above the
pinned blocks that no string has, which it walks with PEEK. Then it
checks with PEEK the rules that #243 broke, or that a bug of its kind
would, and prints a line that starts with E when one fails:

- no two open channels have one handle (#243);
- each handle that the monitor has in use, at V_TCB, has its control
  block in the block of one open channel, which has that handle, so
  that the monitor writes into no string;
- that control block's check word is TCP_CHECK.

A channel whose handle the monitor freed in the background keeps its
block until TCPSTATE finds it so, so these are the rules, and not that
every channel's check word is TCP_CHECK.

The peer makes CONNECTIONS connections, 2000 by default, in phases: of
20 to 60 connections one at a time, which leave the other channels in
LISTEN, high in the heap, while the strings change below them, and of
5 to 15 with up to 4 at once, one more than the channels, which give
them callers (#239). Each sends from 1 to 4 lines of its own, waiting
for each one's echo, and then ends in one of three ways, chosen with
SEED: its FIN, the line Q, or a RST. The run stops at the fifth
connection that took longer than TIMEOUT seconds, or at the first line
of the program that is not a count. The checks:

- every connection got back exactly its own bytes, within the time;
- the program printed no E line, and no error;
- FRE(0) has no downward trend: its median over the last quarter of
  the listens is within SLACK words of that of the first quarter,
  after the first tenth (#237);
- the median of the holes is at most HOLES words (#239);
- the most that the holes are is at most HOLES_MOST words (#257). They
  may be more than their median for a while, when no block below a
  pinned block fits the hole above it, and when channels wait with no
  string below them. On the ROMs before #257's fix a short hole kept
  the strings out of a longer one, and the most was 3700 to 5300
  words, with the seeds 1 to 6; after it, it is 850 to 1550.

The run takes about half a minute, as the peer's times are the host's.
It is not one of the tests of make test. make tcpsoak runs it, and so
does tools/release.py; run it too after a change to TCP, to the heap,
or to the sweep, with other seeds. It prints a line
for each check, and exits with status 1 when one fails. Only the Python
standard library is used.
"""

import os
import random
import socket
import statistics
import subprocess
import sys
import tempfile
import threading
import time
from typing import List, Optional

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools"))
from lib.tcppeer import Conn, Peer, Script  # noqa: E402

PORT = 6600
AT_ONCE = 4                             # the connections at once, one more than the channels
TIMEOUT = 60.0                          # the seconds a connection may take
SLACK = 1500                            # the words that FRE(0)'s median may fall
HOLES = 1500                            # the words of the holes' median at most,
HOLES_MOST = 2500                       # and of the most that they are
V_TCH = 0xFFFFE914 - 0x100000000        # BASIC's word of each channel, as PEEK takes it
V_TCB = 0xFFFFF3A0 - 0x100000000        # the monitor's control block of each handle
V_SBOT = 0xFFFFE849 - 0x100000000       # the heap's bottom,
V_STOP = 0xFFFFE84A - 0x100000000       # and its top
TCP_CHECK = 0x54435042
PROGRAM = [
    '10 DIM S$(39), B(3), H(3): N = 0: FOR I = 0 TO 39: S$(I) = STRING$(130, "X"): NEXT',
    '20 FOR C = 1 TO 3: GOSUB 600: NEXT',
    '30 FOR C = 1 TO 3: S = TCPSTATE(C)',
    '40 IF S = 2 OR S = 3 THEN GOSUB 500',
    '50 IF S = 0 THEN GOSUB 600',
    '60 IF S < 0 THEN TCP CLOSE#C',
    '70 NEXT C: GOTO 30',
    '500 A$ = TCP$(C): IF A$ = "" THEN IF S = 3 THEN TCP CLOSE#C: RETURN',
    '510 IF A$ = "" THEN RETURN',
    '520 IF A$ = "Q" THEN TCP CLOSE#C: RETURN',
    '530 TCP SEND#C, A$: S$(INT(RND(1) * 40)) = A$ + STRING$(INT(RND(1) * 100), "X"): RETURN',
    f'600 TCP LISTEN#C, {PORT}: N = N + 1: F = FRE(0): GOSUB 800',
    '610 PRINT "F "; N; " "; F; " "; HW: GOSUB 700: RETURN',
    f'700 FOR I = 1 TO 3: B(I) = PEEK({V_TCH - 1} + I): H(I) = -I: IF B(I) THEN H(I) = PEEK(B(I))',
    '710 NEXT I: IF H(1) = H(2) OR H(1) = H(3) OR H(2) = H(3) THEN PRINT "E DUP "; H(1); " "; H(2); " "; H(3)',
    f'720 FOR J = 0 TO 3: T = PEEK({V_TCB} + J): K = 0',
    '730 FOR I = 1 TO 3: IF B(I) THEN IF T = B(I) + 1 THEN K = I',
    '740 NEXT I: IF T THEN IF K = 0 THEN PRINT "E ORPHAN "; J; " "; T',
    '750 IF K THEN IF H(K) <> J THEN PRINT "E HANDLE "; J; " "; K; " "; H(K)',
    f'760 IF K THEN IF PEEK(T) <> {TCP_CHECK} THEN PRINT "E CHECK "; J; " "; PEEK(T)',
    '770 NEXT J: RETURN',
    f'800 HW = 0: A = PEEK({V_STOP}): BOT = PEEK({V_SBOT})',
    '810 IF A <= BOT THEN RETURN',
    '820 L = PEEK(A - 2): IF PEEK(A - 1) = -1 THEN HW = HW + L + 2',
    '830 A = A - L - 2: GOTO 810',
]
INPUT = "\r".join(['IP "10.0.0.9"'] + PROGRAM + ["RUN", ""])

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail}"))
    if ok:
        passed += 1
    else:
        failed += 1


class Caller(Script):
    """A connection that sends its lines one at a time, each when the
    echo of the one before has come, and then ends as it was told."""

    def __init__(self, n: int, rng: random.Random) -> None:
        self.n = n
        self.lines = [f"C{n}L{k}" + "".join(rng.choice("abcdefghij")
                                            for _ in range(rng.randint(1, 140)))
                      for k in range(rng.randint(1, 4))]
        self.end = rng.choice(("fin", "q", "rst"))
        self.sent = b""
        self.next = 0
        self.started = time.monotonic()
        self.done = False               # every echo back, and the end begun

    def on_open(self, c: Conn) -> None:
        self.send_next(c)

    def on_data(self, c: Conn, data: bytes) -> None:
        if c.received == self.sent:
            self.send_next(c)

    def send_next(self, c: Conn) -> None:
        if self.next < len(self.lines):
            line = self.lines[self.next].encode()
            self.next += 1
            self.sent += line
            c.send(line)
            return
        if self.done:
            return
        self.done = True
        if self.end == "fin":
            c.close()
        elif self.end == "q":
            c.send(b"Q")
        else:
            c.rst()

    def on_fin(self, c: Conn) -> None:
        if not c.fin_queued:
            c.close()


def free_port() -> int:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))
    port: int = s.getsockname()[1]
    s.close()
    return port


def finished(c: Conn) -> bool:
    """A connection whose end has come: closed by a RST, or by the FINs
    of both."""
    s = c.script
    assert isinstance(s, Caller)
    if not s.done:
        return False
    if s.end == "rst":
        return True
    return c.got_fin and c.fin_sent and c.snd_una == c.snd_nxt


def main() -> None:
    if len(sys.argv) not in (3, 4, 5):
        sys.exit(__doc__)
    emu, rom = sys.argv[1:3]
    total = int(sys.argv[3]) if len(sys.argv) > 3 else 2000
    seed = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    rng = random.Random(seed)
    peer = Peer()
    peer.emu_port = free_port()
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    calls: List[Conn] = []
    late: List[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        inp = os.path.join(tmp, "input")
        out_path = os.path.join(tmp, "output")
        with open(inp, "w") as f:
            f.write(INPUT)
        cmd = [emu, "-i", inp, "--eth-udp", f"127.0.0.1:{peer.emu_port}",
               "--eth-peer", f"127.0.0.1:{peer.port}", rom]
        with open(out_path, "wb") as out:
            proc = subprocess.Popen(cmd, stdout=out, stderr=subprocess.STDOUT)
            start = time.monotonic()
            # The program listens once it prints its first count
            while time.monotonic() - start < 60:
                with open(out_path, "rb") as f:
                    if b"F 3 " in f.read():
                        break
                time.sleep(0.1)
            made = 0
            phase = 0                   # the connections left in this phase
            at_once = 1
            open_now: List[Conn] = []
            looked = 0.0
            while (made < total or open_now) and len(late) < 5:
                with peer.lock:
                    now = time.monotonic()
                    for c in list(open_now):
                        s = c.script
                        assert isinstance(s, Caller)
                        if finished(c):
                            open_now.remove(c)
                        elif now - s.started > TIMEOUT:
                            late.append(f"connection {s.n}, {c.state}, sent {len(s.sent)}, "
                                        f"got {len(c.received)}, ending {s.end}")
                            open_now.remove(c)
                    if phase == 0:
                        if rng.random() < 0.7:
                            phase, at_once = rng.randint(20, 60), 1
                        else:
                            phase, at_once = rng.randint(5, 15), AT_ONCE
                    while made < total and phase and len(open_now) < at_once:
                        c = peer.connect(PORT, Caller(made, rng))
                        calls.append(c)
                        open_now.append(c)
                        made += 1
                        phase -= 1
                if proc.poll() is not None:
                    break
                if now - looked > 0.5:
                    looked = now
                    with open(out_path, "rb") as f:
                        text = f.read().decode("latin-1").replace("\r", "").split("\n")
                    if "RUN" in text and any(line and not line.startswith("F ")
                                             for line in text[text.index("RUN") + 1:-1]):
                        break           # an error, or a rule broken
                time.sleep(0.01)
            time.sleep(1)
            proc.kill()
            proc.wait()
        peer.stop = True
        thread.join()
        with open(out_path, "rb") as f:
            output = f.read().decode("latin-1").replace("\r", "")
    lines = output.split("\n")
    run = lines[lines.index("RUN") + 1:] if "RUN" in lines else []
    errors = [line for line in run if line and not line.startswith("F ")]
    frees: List[int] = []
    holes: List[int] = []
    for line in run:
        words = line.split()
        if len(words) == 4 and words[0] == "F":
            frees.append(int(words[2]))
            holes.append(int(words[3]))

    check(f"the peer made {total} connections, seed {seed}", len(calls) == total,
          f"{len(calls)}")
    check("each connection ended within the time", not late, "; ".join(late[:5]))
    wrong = []
    for c in calls:
        s = c.script
        assert isinstance(s, Caller)
        if s.done and c.received != s.sent:
            wrong.append(f"connection {s.n}: sent {s.sent[:40]!r}, got {c.received[:40]!r}")
    check("each connection got back exactly its own bytes", not wrong, "; ".join(wrong[:5]))
    check("the program broke no rule, and made no error", not errors, "; ".join(errors[:5]))
    check("the program listened again for each connection", len(frees) >= total,
          f"{len(frees)} listens")
    if len(frees) >= 40:
        tail = frees[len(frees) // 10:]
        q = len(tail) // 4
        first = statistics.median(tail[:q])
        last = statistics.median(tail[-q:])
        check(f"FRE(0) has no downward trend: median {first} then {last}, min {min(frees)}",
              last >= first - SLACK, f"fell {first - last} words")
    else:
        check("FRE(0) has enough samples", False, f"{len(frees)}")
    if holes:
        mid = statistics.median(holes)
        check(f"the holes after a sweep: median {mid}", mid <= HOLES,
              f"more than {HOLES} words")
        check(f"the holes after a sweep: {max(holes)} at most", max(holes) <= HOLES_MOST,
              f"more than {HOLES_MOST} words")
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
