#!/usr/bin/env python3
"""Run BASIC's SSH (issue #245, doc/SSH.md): TCP LISTEN with SSH, the TCP
statements on its channel, TCPUSER$, TCPCOLS, TCPROWS, and SSHKEY$, in
niceemu, against the clients of tools/lib/sshpeer.py and OpenSSH's ssh.

Usage: test/ssh.py NICEEMU ROM.bin ROM_32K.bin

niceemu runs the ROM of the tests with --eth-udp and --eth-peer, whose
frames go to tcppeer's peer, the host 10.0.0.2, and with a card whose
NICE/SSH/HOSTKEY is a key that ssh-keygen makes. PROGRAM, typed before
its RUN, prints SSHKEY$, which must be what ssh-keygen -l prints. Then it
serves an echo on all 4 channels at once, first to three clients of raw
packets, one with a long name and a key exchange again, and to ssh, then
to four that fail, whose errors its TRAP keeps. It closes a session of
its own with TCP CLOSE, and goes round until the channel is closed. A
client that fails and keeps its side of TCP open does not make TCPSTATE
wait (issue #271). It listens again while an ended session has not been
closed, whose TCP handle the new channel takes, resets a channel that
still closes, as its client keeps its side of TCP open, after a TCP CLOSE
that did not wait for it, checks that the heap has all its words again,
and ends with a session open, which END resets. The checks read what RUN
prints, a line each, and what the clients saw.

PROGRAM_END has the waits for the closes that TCP CLOSE started, with
three lines typed after its RUN. It stops with two sessions open, which a
typed TCP CLOSE closes: the end of that line goes on with the closes, so
one client ends as it should, and the other, which keeps its side of TCP
open, is reset after 3 seconds, which the CONT after it shows. Then it
closes three sessions at once, which does not wait, and ends with END: a
client of raw packets and ssh end as they should, ssh with the status 0,
and the third, which keeps its side open, is reset after 3 seconds, which
the next CONT shows. Last it closes a session at the program's end. A
channel's state right after a TCP CLOSE is not checked: the close of a
client that answers takes less than a millisecond here, so it is 4 or 0.

PROGRAM_HALF has two channels whose peers send a SYN, and no ACK of the
board's SYN-ACK (issue #282). One never answers, and the board gives up
after some seconds; the other resets. TCPSTATE goes from 5 to 1 and back to 5
on both, and not to 6, as no client has connected. Then a client comes
through on the channel that was reset.

Then PROGRAM_NONE runs with a card that has no key, and with
ROM_32K.bin, the ROM without the TLS image, as the Nexys4DDR's, where
SSHKEY$ and TCP LISTEN with SSH fail.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. It needs Python's cryptography package, ssh and
ssh-keygen, mkfs.fat, and mtools.
"""

import os
import random
import socket
import subprocess
import sys
import tempfile
import threading
import time
from typing import Dict, List

# The tools in place of this folder, whose dis.py would hide Python's
sys.path[0] = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools")
from lib.sshpeer import OpenSsh, Ssh, host_card, public_raw  # noqa: E402
from lib.tcppeer import RST, Conn, Peer, Script, Segment  # noqa: E402

# The program. Line 500 echoes on the channels 1 to 4 until each is
# closed, and prints for each whether TCPSTATE was 6, the bytes that
# came, and the user and the terminal, or the error, which line 900 keeps.
PROGRAM = [
    '10 TRAP 900: DIM E$(4), H(4), T(4): N = 0',
    '20 PRINT SSHKEY$: PRINT LEN(SSHKEY$)',
    '30 TCP LISTEN#1, 2200, SSH: TCP LISTEN#2, 2201, 2048, 1024, SSH',
    '40 TCP LISTEN#3, 2202, SSH: TCP LISTEN#4, 2203, SSH',
    '50 PRINT TCPSTATE(2); " ["; TCPUSER$(2); "] "; TCPCOLS(2); " "; TCPROWS(2); " "; TCPIP$(2)',
    '60 GOSUB 500',
    '70 TCP LISTEN#1, 2210, SSH: TCP LISTEN#2, 2211, SSH',
    '80 TCP LISTEN#3, 2212, SSH: TCP LISTEN#4, 2213, SSH: GOSUB 500',
    '90 A$ = "": T = 0: W = 0: F = FRE(0)',
    '200 TCP LISTEN#1, 2220, SSH: C = 1: GOSUB 600',
    '210 PRINT TCPSTATE(1); " "; A$; " "; TCPIP$(1)',
    '220 TCP SEND#1, "BYE", K: TCP CLOSE#1: PRINT K',
    '230 DO: LOOP UNTIL TCPSTATE(1) = 0: PRINT "CLOSED"',
    '240 TCP LISTEN#1, 2224, SSH: N = 0',
    '250 DO: T = TI: S = TCPSTATE(1): LOOP UNTIL E$(0) <> ""',
    '260 PRINT INT((TI - T) / 1000000); " "; TCPSTATE(1); " "; E$(0): TCP CLOSE#1, 1: E$(0) = ""',
    '300 TCP LISTEN#1, 2221, SSH',
    '310 DO: A$ = TCP$(1): TCP SEND#1, A$: LOOP UNTIL TCPSTATE(1) = 3',
    '320 X = TI + 60000000',
    '325 DO: S = TCPSTATE(1): LOOP UNTIL PEEK(PEEK(PEEK(0xFFFFE914)) + 1) = -1 OR TI > X',
    '330 TCP LISTEN#2, 2222, SSH: C = 2: GOSUB 600',
    '340 PRINT TCPSTATE(1); " "; TCPSTATE(2); " "; PEEK(PEEK(PEEK(0xFFFFE915)) + 1)',
    '350 TCP CLOSE#1: PRINT TCPSTATE(1); " "; TCPSTATE(2)',
    '360 T = TI: TCP CLOSE#2: W = TI - T: PRINT TCPSTATE(2); " "; INT(W / 1000000)',
    '365 TCP CLOSE#2, 1: PRINT TCPSTATE(2)',
    '370 A$ = "": PRINT FRE(0) - F',
    '380 N = 0: TCP OPEN#1, "10.0.0.2", 80, SSH',
    '385 PRINT LEFT$(E$(0), 3); "|": E$(0) = ""',
    '390 TCP LISTEN#1, 2230, TLS',
    '395 PRINT LEFT$(E$(0), 3); "|"; TCPSTATE(1); TCPCOLS(1); "["; TCPUSER$(1); "]"',
    '400 TCP LISTEN#1, 2230: PRINT TCPSTATE(1); TCPROWS(1); "["; TCPUSER$(1); "]"',
    '410 TCP CLOSE#1: TCP LISTEN#1, 2223, SSH: C = 1: GOSUB 600: PRINT "END": END',
    '500 FOR N = 1 TO 4: E$(N) = "": H(N) = 0: T(N) = 0: NEXT',
    '510 DO: O = 0: FOR N = 1 TO 4',
    '520 S = 1: S = TCPSTATE(N): IF S <> 0 THEN O = 1',
    '530 IF S = 6 THEN H(N) = 1',
    '540 A$ = TCP$(N): T(N) = T(N) + LEN(A$): IF A$ <> "" THEN TCP SEND#N, A$',
    '550 IF S <> 3 OR A$ <> "" THEN 570',
    '560 E$(N) = TCPUSER$(N) + " " + STR$(TCPCOLS(N)) + " " + STR$(TCPROWS(N)): TCP CLOSE#N',
    '570 NEXT: LOOP UNTIL O = 0',
    '580 FOR N = 1 TO 4: PRINT N; " "; H(N); " "; T(N); " "; E$(N): NEXT: RETURN',
    '600 A$ = "": DO: A$ = A$ + TCP$(C): LOOP UNTIL LEN(A$) = 4: RETURN',
    '900 E$(N) = STR$(ER) + " " + STR$(DS) + " " + DS$: RESUME NEXT',
]
SIZES = [3000, 6000, 2000, 5000]        # the bytes echoed on each channel
LONG = b"long-name-" * 8
# What RUN prints after the fingerprint, a line each
WANT = [
    "50",
    "5 [] 0 0 0.0.0.0",
    f"1 1 {SIZES[0]} test 80 24",
    f"2 1 {SIZES[1]} {LONG[:64].decode()} 132 50",
    f"3 1 {SIZES[2]} test 80 24",
    f"4 1 {SIZES[3]} test 0 0",
    "1 1 0 113 83 No SSH algorithm in common",
    "2 1 0 113 84 Bad SSH packet",
    "3 1 0 113 82 SSH protocol error",
    "4 1 0 113 85 SSH handshake too slow",
    "2 QUIT 10.0.0.2",
    "3",
    "CLOSED",
    "0 4 113 84 Bad SSH packet",
    "3 2 0",
    "0 2",
    "4 0",
    "0",
    "0",
    "14 |",
    "11 |00[]",
    "50[]",
    "END",
]
# The waits for the closes of SSH. Line 2 takes 4 bytes from channel C.
PROGRAM_END = [
    '1 GOTO 10',
    '2 A$ = "": DO: A$ = A$ + TCP$(C): LOOP UNTIL LEN(A$) = 4: RETURN',
    '10 TCP LISTEN#1, 2240, SSH: TCP LISTEN#2, 2245, SSH',
    '15 FOR C = 1 TO 2: GOSUB 2: TCP SEND#C, A$: NEXT: T = TI: STOP',
    '20 PRINT "A "; INT((TI - T) / 1000000); TCPSTATE(1); TCPSTATE(2)',
    '30 TCP LISTEN#1, 2241, SSH: TCP LISTEN#2, 2242, SSH: TCP LISTEN#3, 2243, SSH',
    '40 FOR C = 1 TO 3: GOSUB 2: TCP SEND#C, A$: NEXT',
    '50 T = TI: TCP CLOSE: PRINT "B "; INT((TI - T) / 1000000): END',
    '60 PRINT "C "; INT((TI - T) / 1000000); TCPSTATE(1); TCPSTATE(2); TCPSTATE(3)',
    '70 TCP LISTEN#1, 2244, SSH: C = 1: GOSUB 2: TCP SEND#1, A$: PRINT "D": TCP CLOSE#1',
]
# The lines typed after its RUN, within the 31 keys typed ahead
TYPED_END = ["TCP CLOSE", "CONT", "CONT"]
WANT_END = ["A 300", "B 0", "C 3000", "D"]
# Each new state of two channels, until both listen again, or 60 seconds
PROGRAM_HALF = [
    '10 TCP LISTEN#1, 2250, SSH: TCP LISTEN#2, 2251, SSH: DIM S$(2), L(2)',
    '20 T = TI: DO: FOR N = 1 TO 2: S = TCPSTATE(N)',
    '30 IF S <> L(N) THEN L(N) = S: S$(N) = S$(N) + STR$(S)',
    '40 NEXT: LOOP UNTIL LEN(S$(1)) > 2 AND LEN(S$(2)) > 2 OR TI - T > 60000000',
    '50 PRINT "H "; S$(1); " "; S$(2)',
    '60 UDP OPEN 6600: UDP SEND "10.0.0.2", 99, "GO"',
    '70 A$ = "": DO: A$ = A$ + TCP$(2): LOOP UNTIL LEN(A$) = 4: PRINT "H "; A$; TCPSTATE(2)',
]
WANT_HALF = ["H 515 515", "H QUIT2"]
PROGRAM_NONE = [
    '10 TRAP 900',
    '20 PRINT SSHKEY$',
    '30 TCP LISTEN#1, 2200, SSH',
    '40 PRINT TCPSTATE(1)',
    '50 PRINT "END"',
    '60 END',
    '900 PRINT "E "; ER; " "; DS; " "; DS$: RESUME NEXT',
]
NO_KEY = ["E 113 81 No SSH host key"] * 2 + ["0", "END"]
NO_TLS = ["E 113 70 No TLS or SSH on this board"] * 2 + ["0", "END"]

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail!r}"))
    if ok:
        passed += 1
    else:
        failed += 1


class HalfOpen(Script):
    """A peer that sends its SYN, and no ACK once the board answers: with
    resets a RST after 0.3 seconds, and nothing without."""

    def __init__(self, resets: bool) -> None:
        self.resets = resets
        self.answered = 0.0                     # when the first SYN-ACK came

    def on_synack(self, c: Conn, s: Segment) -> bool:
        if not self.answered:
            self.answered = time.monotonic()
            self.syn_retry = 1e9                # no SYN again
        return False

    def on_tick(self, c: Conn, now: float) -> None:
        if self.resets and self.answered and now - self.answered > 0.3:
            self.resets = False
            c.segment(RST, c.iss + 1)


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        port: int = s.getsockname()[1]
        return port


def run(emu: str, rom: str, program: List[str], peer: Peer, card: str, tmp: str,
        after: List[str]) -> List[str]:
    """The program run in niceemu against the peer: the lines from RUN's
    on, with those of the statements after it."""
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    inp = os.path.join(tmp, "input")
    with open(inp, "w") as f:
        f.write("\r".join(['IP "10.0.0.9"'] + program + ["RUN"] + after + ["HALT", ""]))
    cmd = [emu, "-i", inp, "--eth-udp", f"127.0.0.1:{peer.emu_port}",
           "--eth-peer", f"127.0.0.1:{peer.port}", "--sd0", card, rom]
    try:
        out = subprocess.run(cmd, capture_output=True, timeout=300).stdout
    except subprocess.TimeoutExpired as e:
        out = e.stdout or b""
    peer.stop = True
    thread.join()
    text = out.decode("latin-1").replace("\r", "")
    check(f"{os.path.basename(rom)}: the run halts", "Halted (HALT)" in text, text[-600:])
    lines = text.split("\n")
    return lines[lines.index("RUN") + 1:] if "RUN" in lines else []


def compare(name: str, got: List[str], want: List[str]) -> None:
    for k, line in enumerate(want):
        have = got[k] if k < len(got) else "(none)"
        check(f"{name}: line {k + 1} of RUN: {line!r}", have == line, have)


def new_peer() -> Peer:
    peer = Peer()
    peer.emu_port = free_port()
    return peer


def half_open(emu: str, rom: str, card: str, tmp: str, host: bytes) -> None:
    """The checks of PROGRAM_HALF."""
    peer = new_peer()
    halves = {2250: HalfOpen(False), 2251: HalfOpen(True)}
    late = Ssh(host, "", b"QUIT")

    def on_udp(port: int, data: bytes) -> None:
        peer.connect(2251, late)
    peer.on_udp = on_udp
    with peer.lock:
        for port, half in halves.items():
            peer.connect(port, half)
    got = run(emu, rom, PROGRAM_HALF, peer, card, tmp, [])
    shown = [line for line in got if line[:2] == "H "]
    compare(f"{os.path.basename(rom)}, half-open connections", shown, WANT_HALF)
    for port, half in halves.items():
        check(f"the port {port}: the board answered the SYN", half.answered > 0)
    check("a client after the reset of a half-open connection", late.shell and late.error is None,
          f"{late.error}")


def main() -> None:
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    emu, rom, rom_32k = sys.argv[1:]
    with tempfile.TemporaryDirectory() as tmp:
        key = os.path.join(tmp, "hostkey")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "test", "-f", key],
                       check=True)
        fp = subprocess.run(["ssh-keygen", "-l", "-E", "sha256", "-f", key], check=True,
                            capture_output=True, text=True).stdout.split()[1]
        card = os.path.join(tmp, "card.img")
        host_card(card, key)
        host = public_raw(key + ".pub")

        def data(k: int) -> bytes:
            return random.Random(k).randbytes(SIZES[k])
        clients: Dict[int, Ssh] = {
            2200: Ssh(host, "", data(0)),
            2201: Ssh(host, "rekey", data(1), LONG, (132, 50)),
            2202: Ssh(host, "window", data(2)),
            2210: Ssh(host, "noalg"),
            2211: Ssh(host, "flip"),
            2212: Ssh(host, "early"),
            2213: Ssh(host, "slow"),
            2220: Ssh(host, "", b"QUIT"),
            2224: Ssh(host, "flip", closes=False),
            2221: Ssh(host, "close", b"x" * 100),
            2222: Ssh(host, "", b"QUIT", closes=False),
            2223: Ssh(host, "", b"QUIT"),
        }
        peer = new_peer()
        with peer.lock:
            for port, client in clients.items():
                peer.connect(port, client)
        openssh = OpenSsh(tmp, peer, 2203, key + ".pub", data(3))
        got = run(emu, rom, PROGRAM, peer, card, tmp, ["LIST 30"])
        log = openssh.stop()
        name = os.path.basename(rom)
        compare(name, got, [fp] + WANT)
        check("LIST shows SSH", " 30 TCP LISTEN#1, 2200, SSH: TCP LISTEN#2, 2201, 2048, 1024, SSH"
              in got, "\n".join(got[-8:]))
        for k in range(3):
            client = clients[2200 + k]
            check(f"the client of channel {k + 1}: its bytes echoed, and the channel's end",
                  client.error is None and client.echo == client.data and client.done,
                  f"{client.error} {len(client.echo)} {client.closing}")
        check("the client of channel 2: new keys", clients[2201].rekeys == 1)
        check("ssh: exit status 0", openssh.proc.returncode == 0,
              f"{openssh.proc.returncode} {log[-600:]}")
        echo = open(openssh.out, "rb").read()
        check(f"ssh: {len(openssh.data)} bytes echoed", echo == openssh.data, f"{len(echo)}")
        for port in range(2210, 2214):
            check(f"the port {port}: the server closed the connection", clients[port].got_fin)
        client = clients[2220]
        check("TCP CLOSE: the bytes before it, then exit-status 0, EOF, and the close",
              client.error is None and client.echo == b"BYE" and client.done,
              f"{client.error} {client.echo!r} {client.closing}")
        for port, what in ((2222, "TCP CLOSE#2, 1 of a channel that closes"),
                           (2223, "END with a session open")):
            check(f"{what} resets the connection", clients[port].shell
                  and any(c.reset and c.bport == port for c in peer.conns))

        ends: Dict[int, Ssh] = {
            2240: Ssh(host, "", b"QUIT"),
            2241: Ssh(host, "", b"QUIT"),
            2243: Ssh(host, "", b"QUIT", closes=False),
            2244: Ssh(host, "", b"QUIT"),
            2245: Ssh(host, "", b"QUIT", closes=False),
        }
        peer = new_peer()
        with peer.lock:
            for port, client in ends.items():
                peer.connect(port, client)
        again = os.path.join(tmp, "end")
        os.mkdir(again)
        openssh = OpenSsh(again, peer, 2242, key + ".pub", b"QUIT")
        got = run(emu, rom, PROGRAM_END, peer, card, tmp, TYPED_END)
        log = openssh.stop()
        shown = [line for line in got if line[:2] in ("A ", "B ", "C ", "D")]
        check(f"{name}, the closes: {WANT_END!r}", shown == WANT_END, "\n".join(got))
        for port, what in ((2240, "a typed TCP CLOSE"), (2241, "END"), (2244, "the program's end")):
            client = ends[port]
            check(f"{what} goes on with the close: the client's end, and no reset",
                  client.error is None and client.echo == b"QUIT" and client.done
                  and not any(c.reset and c.bport == port for c in peer.conns),
                  f"{client.error} {client.echo!r} {client.closing}")
        check("END goes on with the close: ssh's exit status 0", openssh.proc.returncode == 0,
              f"{openssh.proc.returncode} {log[-600:]}")
        echo = open(openssh.out, "rb").read()
        check("END goes on with the close: ssh's bytes echoed", echo == b"QUIT", f"{echo!r}")
        for port, what in ((2245, "A typed TCP CLOSE"), (2243, "END")):
            check(f"{what} resets the client that keeps its side of TCP open", ends[port].done
                  and any(c.reset and c.bport == port for c in peer.conns))

        half_open(emu, rom, card, tmp, host)

        none = os.path.join(tmp, "none.img")
        host_card(none, key)
        subprocess.run(["mdel", "-i", none, "::NICE/SSH/HOSTKEY"], check=True)
        got = run(emu, rom, PROGRAM_NONE, new_peer(), none, tmp, [])
        compare(name + ", no key", got, NO_KEY)
        got = run(emu, rom_32k, PROGRAM_NONE, new_peer(), card, tmp, [])
        compare(os.path.basename(rom_32k), got, NO_TLS)
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
