#!/usr/bin/env python3
"""The race of issue #243, made to happen each time (issue #244): a TCP
channel's handle freed by the poll of the entry that gives a new one.

Usage: test/tcprace.py NICEEMU ROM.bin

BASIC's TCP LISTEN and TCP OPEN close each channel whose handle is free
(tch_all), and then call the monitor's entry, which polls the network
before it takes the first free handle. A segment taken in that poll
may free the handle of a channel that tch_all left open, and the entry
gives it out again. Before 3fc3626, two channels then had one handle.
HTTP$ takes a handle the same way, without tch_all, for itself alone.

Each case runs the ROM of the tests in niceemu with --link, so that the
test can stop the processor at the entry, and --eth-udp, whose frames
go to the peer of tools/lib/tcppeer.py. The program listens on channels
1 and 2, which take the handles 0 and 1. The peer connects to channel 1
and closes, and the program closes it too: channel 1 is in LAST-ACK,
and the peer holds the board's FIN, without its ACK. The program waits
for a key. The test sets a breakpoint at the entry, TCP_LISTEN,
TCP_OPEN, or HTTP_OPEN of the dispatch table, and types the key. At the breakpoint,
after tch_all, the peer sends its ACK of the FIN, and the processor
goes on, so that the entry's poll frees handle 0, and gives it out.
Then the program prints channel 1's word of V_TCH, which must be 0
after TCP LISTEN and TCP OPEN, as they closed the channel, TCPSTATE of
channel 1, which must be 0, and that of channel 3, or what HTTP$ gave.
On the ROM from before 3fc3626, channel 1 has channel 3's handle, and
TCPSTATE gives channel 3's state for both.

It prints a line for each check, and last how many passed, and exits
with status 1 when one fails. Only the Python standard library is used.
"""

import os
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
from typing import List, Optional

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "nice_cpu", "debugger"))
from lib.tcppeer import FIN, Conn, Peer, Script, Segment  # noqa: E402
from nicelink import RAM, Link, Tcp, wait_boot  # noqa: E402

TCP_OPEN = 0x34                         # the entries of the dispatch table (monitor/mon.nasm)
TCP_LISTEN = 0x3E
HTTP_OPEN = 0x92
V_TCH = 0xFFFFE914 - 0x100000000        # BASIC's word of channel 1, as PEEK takes it
WAIT = 20.0                             # the seconds that a step of a case may take
# The cases: the statement of line 50, the entry of its breakpoint, the
# calls of the entry before it, and what the program must print after it,
# with * for a field that may be anything. HTTP$ does not close the
# channels whose handles are free, so channel 1 keeps its block until
# TCPSTATE finds its handle free, after the PEEK.
CASES = [
    ("TCP LISTEN", "TCP LISTEN#3, 6603: R$ = STR$(TCPSTATE(3))", TCP_LISTEN, 2, "0 0 5"),
    ("TCP OPEN", 'TCP OPEN#3, "10.0.0.2", 7: R$ = STR$(TCPSTATE(3))', TCP_OPEN, 0, "0 0 1"),
    ("HTTP$", 'R$ = HTTP$("10.0.0.2", "/")', HTTP_OPEN, 0, "* 0 OK"),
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


class Caller(Script):
    """The peer of channel 1: it closes once the connection is open, and
    holds the board's FIN, without its ACK, until release."""

    def __init__(self) -> None:
        self.held: Optional[Segment] = None
        self.takes_fin = False

    def on_open(self, c: Conn) -> None:
        c.close()

    def on_segment(self, c: Conn, s: Segment) -> bool:
        if s.flags & FIN and not self.takes_fin:
            self.held = s
            return False
        return True

    def release(self, c: Conn) -> None:
        self.takes_fin = True
        if self.held is not None:
            c.take(self.held)


class Web(Script):
    """A server of HTTP on port 80, whose answer is OK, and of the echo
    on port 7."""

    def on_data(self, c: Conn, data: bytes) -> None:
        if c.pport == 80 and b"\r\n\r\n" in c.received:
            c.send(b"HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nOK")
            c.close()


def free_port() -> int:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))
    port: int = s.getsockname()[1]
    s.close()
    return port


def until(link: Link, text: str, out: bytearray) -> bool:
    """The console's bytes into out, until text comes, or WAIT passed."""
    end = time.monotonic() + WAIT
    while text.encode() not in out and time.monotonic() < end:
        link.poll(0.05)
        out += link.take_console()
    return text.encode() in out


def run_case(emu: str, rom: str, name: str, stmt: str, entry: int, skip: int, want: str) -> None:
    peer = Peer()
    peer.emu_port = free_port()
    peer.listen(7, Web)
    peer.listen(80, Web)
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    lines = [
        'IP "10.0.0.9"',
        '10 TCP LISTEN#1, 6601: TCP LISTEN#2, 6602: PRINT "LISTENING"',
        '20 DO: LOOP UNTIL TCPSTATE(1) = 3',
        '30 TCP CLOSE#1: PRINT "WAIT "; TCPSTATE(1)',
        f'50 {stmt}',
        f'60 PRINT "GOT "; PEEK({V_TCH}); " "; TCPSTATE(1); " "; R$: PRINT "END"',
        'RUN',
        '',
    ]
    out = bytearray()
    with tempfile.TemporaryDirectory() as tmp:
        inp = os.path.join(tmp, "input")
        with open(inp, "w") as f:
            f.write("\r".join(lines))
        proc = subprocess.Popen([emu, "--link", "0", "-i", inp,
                                 "--eth-udp", f"127.0.0.1:{peer.emu_port}",
                                 "--eth-peer", f"127.0.0.1:{peer.port}", rom],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        try:
            assert proc.stderr is not None
            port = int(re.findall(rb"\d+", proc.stderr.readline())[-1])
            threading.Thread(target=proc.stderr.read, daemon=True).start()
            link = Link(Tcp(port))
            wait_boot(link, f"niceemu on {port}")
            link.set_breaks([entry])
            link.control(RAM)
            if not until(link, "LISTENING", out):
                check(f"{name}: the program listens", False, out.decode("latin-1")[-200:])
                return
            caller = Caller()
            with peer.lock:
                conn = peer.connect(6601, caller)
            # The breakpoints before that of line 50, of line 10's listens,
            # go on at once
            hits = 0
            end = time.monotonic() + WAIT
            while hits <= skip and time.monotonic() < end:
                link.poll(0.05)
                out += link.take_console()
                if len(link.breaks) > hits:
                    hits = len(link.breaks)
                    if hits <= skip:
                        link.control(RAM)
            if hits <= skip:
                check(f"{name}: the processor stops at the entry", False,
                      out.decode("latin-1")[-200:])
                return
            if b"WAIT 4" not in out:
                check(f"{name}: channel 1 waits in LAST-ACK", False, out.decode("latin-1")[-200:])
                return
            end = time.monotonic() + WAIT
            while caller.held is None and time.monotonic() < end:
                time.sleep(0.05)
            with peer.lock:
                caller.release(conn)
            time.sleep(0.5)             # for the ACK to reach niceemu
            check(f"{name}: the peer acknowledged the board's FIN at the breakpoint",
                  caller.held is not None)
            link.set_breaks([])
            link.control(RAM)           # on
            if not until(link, "\nEND", out):
                check(f"{name}: the program goes on", False, out.decode("latin-1")[-200:])
                return
            text = out.decode("latin-1").replace("\r", "")
            got = " ".join(text[text.rindex("\nGOT ") + 5:].split("\n")[0].split())
            fields = got.split(" ", 2)
            ok = len(fields) == 3 and all(w in ("*", g) for w, g in zip(want.split(" ", 2), fields))
            check(f"{name}: channel 1 is closed, after the ACK in the entry's poll ({want})",
                  ok, got)
        finally:
            proc.terminate()
            proc.wait()
            peer.stop = True
            thread.join()


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    emu, rom = sys.argv[1:]
    for case in CASES:
        run_case(emu, rom, *case)
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
