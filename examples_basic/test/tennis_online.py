#!/usr/bin/env python3
"""Play the online game of tennis.bas on two niceemus, and check it (#260).

    tennis_online.py ROM_TEST

Each board is a "niceemu --link" as in tennis.py, with a MAC and an IP
address of its own. Their Ethernet frames go through this script, which is
the wire: it stops both boards once a frame, with a watchpoint on the
position of sprite 2, and passes the game's datagrams on only then, so
that it can drop them, and hold them back for some frames. It answers
ARP itself, at once, as a board's station does without its program.

The checks: a board alone looks for the other, and says so. Once O is
pressed on both, the one with the lower MAC address is the host, and each
shows the names and the keys of its player. The guest shows what the host
showed a few frames before. Each player's keys move that player on both.
P and N of the guest work. With a tenth of the datagrams lost, and the others late by up to 3 frames, so that some overtake others,
a game of 7 to 0 ends the same on both, and no P and no N is lost. A
silence of 2 seconds stops the game, which then goes on, and one of 10
seconds ends it on both, as does a board that no longer answers ARP. A
player who leaves ends it for the other at once, and both find each other
again. Two boards of the same MAC address, or of the same IP address, and
a board with none, say so. A board without sprites, as the Nexys4DDR, plays
as the host and as the guest of one with them. Each part of this has two boards of its own, and
the parts run side by side.

Two boards in two homes, each behind a router of its own that this script
plays: both have the MAC address after reset, and the same address, from
the router's DHCP. The router of the host's home passes the port 6510 on.
The other lets in only what answers its board, and sends that board's
datagrams from another port, which it changes in the middle of a game. The
second board presses J and types the address of the first home, or its
name, and they play. Last, the second router passes the port on too, and
both boards call each other: each says so, and O on the first starts the
game. A failure prints what it got, and the status is 1.
"""

import os
import random
import re
import select
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ProcessPoolExecutor
from multiprocessing import get_context
from typing import Callable, Optional

import tennis
from tennis import (FONT_STEP_RATE, KEY_1, KEY_A, KEY_D, KEY_W, KEYS_0, NICEEMU, P1_L, P1_R, SPRITES,
                    STEP_RATE, picture, positions, row, typed_game)
# After tennis, which puts tools/ and nice_cpu's debugger/ on the path
from lib.boardlink import HOLD, PAUSE, RAM, Link, Tcp
from nicelink import WCH_WRITE

sys.path.insert(0, os.path.join(tennis.REPO, "monitor", "test"))
import dhcp  # noqa: E402
import dns  # noqa: E402

KEY_J, KEY_N, KEY_O, KEY_P = 1 << 13, 1 << 17, 1 << 18, 1 << 19
PORT = 6510
LATE = 4                    # the frames within which the guest shows what the host did
# A frame of the host's whose work takes too long, as with a sweep of the
# strings, is sent, but never shown there: so many of the 300 at most
UNSHOWN = 6
MAC_A, MAC_B = "02:4E:49:43:45:01", "02:4E:49:43:45:02"
IP_A, IP_B = "10.0.0.1", "10.0.0.2"
# Two homes: what each router gives its board, and its own addresses
HOME_IP, HOME_GW = "192.168.1.50", "192.168.1.1"
GW_MAC = bytes.fromhex("0A0000000001")
PUBLIC = ("203.0.113.1", "198.51.100.2")
HOST_NAME = "tennis.example.com"
# With --link and --input, niceemu drops the console bytes of the host, so
# the prompt of the address takes its characters, in place of GET, from a
# word of the keys held down that the game does not read, IDs 0x60 to 0x7F
TYPED = KEYS_0 + 3
TYPED_LINES = b"""\
5765 TYPED = 0
5790 K = PEEK(0xFFFC0003): IF K = TYPED THEN K = 0 ELSE TYPED = K
"""

wrong: list[str] = []


def check(name: str, ok: bool, detail: object = "") -> None:
    if not ok:
        wrong.append(f"{name}: {detail}" if detail != "" else name)


class Wire:
    """The cable between the two boards: a socket for each."""

    def __init__(self) -> None:
        self.socks = [socket.socket(socket.AF_INET, socket.SOCK_DGRAM) for _ in range(2)]
        for s in self.socks:
            s.bind(("127.0.0.1", 0))
            s.setblocking(False)
        # niceemu wants its port as a number, so it is one that was free
        self.ports: list[int] = []
        spare = [socket.socket(socket.AF_INET, socket.SOCK_DGRAM) for _ in range(2)]
        for s in spare:
            s.bind(("127.0.0.1", 0))
            self.ports.append(s.getsockname()[1])
        for s in spare:
            s.close()
        self.lock = threading.Lock()
        self.held: list[tuple[int, int, bytes]] = []    # due at this frame, for this board
        self.frame = 0
        self.arp = True
        self.cut = False
        self.loss = 0.0
        self.late = 0
        self.random = random.Random(260)
        self.sent = [0, 0]
        self.stop = False
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()

    def run(self) -> None:
        while not self.stop:
            select.select(self.socks, [], [], 0.05)
            self.take()

    def take(self) -> None:
        """Takes the frames that the boards have sent."""
        with self.lock:
            for i, s in enumerate(self.socks):
                while True:
                    try:
                        f = s.recv(2048)
                    except BlockingIOError:
                        break
                    self.one(i, f)

    def one(self, i: int, f: bytes) -> None:
        if f[12:14] == b"\x08\x06" and f[20:22] == b"\x00\x01":
            # Who has the other board's address? Its MAC address is that
            # with its last byte, as this script gives them
            if self.arp and f[38:42] == bytes([10, 0, 0, 2 - i]):
                mac = bytes([2, 0x4E, 0x49, 0x43, 0x45, 2 - i])
                self.socks[i].sendto(f[6:12] + mac + f[12:20] + b"\x00\x02" + mac + f[38:42]
                                     + f[22:32] + bytes(18), ("127.0.0.1", self.ports[i]))
        elif f[12:14] == b"\x08\x00" and f[23] == 17 and f[36:38] == struct.pack(">H", PORT):
            self.sent[i] += 1
            if not self.cut and self.random.random() >= self.loss:
                self.held.append((self.frame + self.random.randint(0, self.late), 1 - i, f))

    def deliver(self) -> None:
        """A frame later: the datagrams that are due go to the boards."""
        self.take()
        with self.lock:
            for due, i, f in self.held:
                if due <= self.frame:
                    self.socks[i].sendto(f, ("127.0.0.1", self.ports[i]))
            self.held = [h for h in self.held if h[0] > self.frame]
            self.frame += 1

    def close(self) -> None:
        self.stop = True
        self.thread.join()
        for s in self.socks:
            s.close()


def udp_frame(mac: bytes, src: str, sport: int, dst: str, dport: int, data: bytes) -> bytes:
    """A datagram from the router to its board"""
    udp = struct.pack(">HHHH", sport, dport, 8 + len(data), 0) + data
    hdr = struct.pack(">BBHHHBBH4s4s", 0x45, 0, 20 + len(udp), 0, 0, 60, 17, 0, dhcp.ip(src), dhcp.ip(dst))
    hdr = hdr[:10] + struct.pack(">H", dhcp.checksum(hdr)) + hdr[12:]
    return (mac + GW_MAC + b"\x08\x00" + hdr + udp).ljust(60, b"\0")


class Homes(Wire):
    """The Internet between two homes, with the router of each."""

    def __init__(self) -> None:
        self.nat_port = 40001           # what the second router makes of its board's port
        self.asked: set[tuple[str, int]] = set()    # where that board sent to, from this port
        self.forward = False            # the second router passes the port 6510 on too
        self.leaks: list[str] = []      # frames that no router would pass on
        super().__init__()

    def new_port(self) -> None:
        """The second router forgets its board's port, and takes another."""
        with self.lock:
            self.nat_port += 1
            self.asked.clear()

    def reply(self, i: int, f: bytes) -> None:
        self.socks[i].sendto(f, ("127.0.0.1", self.ports[i]))

    def one(self, i: int, f: bytes) -> None:
        if f[12:14] == b"\x08\x06":
            if f[20:22] == b"\x00\x01" and f[38:42] == dhcp.ip(HOME_GW):
                self.reply(i, f[6:12] + GW_MAC + f[12:20] + b"\x00\x02" + GW_MAC + f[38:42] + f[22:32] + bytes(18))
            return
        if f[12:14] != b"\x08\x00" or f[23] != 17:
            return
        dst = ".".join(str(b) for b in f[30:34])
        sport, dport, size = struct.unpack(">HHH", f[34:40])
        data = f[42:34 + size]
        if dport == 67:
            xid = struct.unpack(">I", data[4:8])[0]
            kind = data[data.index(b"\x35\x01", 240) + 2]
            opts = b"".join(bytes([code, 4]) + dhcp.ip(a) for code, a in (
                (1, "255.255.255.0"), (3, HOME_GW), (6, HOME_GW))) + bytes([51, 4, 0, 1, 0, 0])
            self.reply(i, bytes.fromhex(dhcp.reply(xid, 2 if kind == 1 else 5, HOME_IP, HOME_GW, extra=opts)))
        elif dport == 53:
            answers = [dns.record(dns.PTR, dns.A, dns.IN, dhcp.ip(PUBLIC[0]))]
            known = data[12:].startswith(dns.name(HOST_NAME))
            self.reply(i, udp_frame(f[6:12], HOME_GW, 53, HOME_IP, sport, data[:2] + struct.pack(
                ">HHHHH", 0x8180 if known else 0x8183, 1, known, 0, 0) + data[12:] + b"".join(answers * known)))
        elif dst != "255.255.255.255":
            self.sent[i] += 1
            if sport != PORT or f[:6] != GW_MAC:
                self.leaks.append(f"board {i} from port {sport} to {f[:6].hex()}")
            if i == 1:
                sport = self.nat_port
                self.asked.add((dst, dport))
            if self.cut or dst != PUBLIC[1 - i]:
                return
            # Into the first home by the port it passes on, and into the
            # second as an answer alone, unless it passes the port on too
            if dport == PORT if i == 1 else (
                    dport == self.nat_port and (PUBLIC[0], sport) in self.asked
                    or self.forward and dport == PORT):
                self.held.append((self.frame, 1 - i, udp_frame(
                    dhcp.MAC, PUBLIC[i], sport, HOME_IP, PORT, data)))


class Board:
    """A niceemu with the game, stopped at its first frame."""

    def __init__(self, rom: str, wire: Wire, i: int, setup: list[str], font: bool) -> None:
        self.font = font            # a board without sprites
        text = "\n".join(setup).encode() + b"\n" + typed_game(font) + TYPED_LINES + b"RUN\n"
        with tempfile.NamedTemporaryFile(suffix=".in") as typed:
            typed.write(text.replace(b"\n", b"\r"))
            typed.flush()
            self.emu = subprocess.Popen(
                [NICEEMU, "--link", "0", "--step-rate", FONT_STEP_RATE if font else STEP_RATE, "--input", typed.name,
                 "--eth-udp", f"127.0.0.1:{wire.ports[i]}",
                 "--eth-peer", f"127.0.0.1:{wire.socks[i].getsockname()[1]}", rom],
                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            assert self.emu.stderr is not None
            m = re.search(rb"link: port (\d+)", self.emu.stderr.readline())
            if not m:
                sys.exit("FAIL tennis_online: niceemu --link did not name its port")
            self.link = Link(Tcp(int(m.group(1))))
            self.link.control(HOLD | RAM)
            self.link.set_watches([(SPRITES + 4, WCH_WRITE)])
            self.go()
            self.wait()
        self.keys = 0

    def go(self) -> None:
        self.stops = len(self.link.watches)
        self.link.control(RAM)

    def wait(self) -> None:
        while len(self.link.watches) == self.stops:
            if not self.link.poll(10.0) and len(self.link.watches) == self.stops:
                self.link.control(PAUSE | RAM)
                rows = [row(self.link, n).rstrip(" .") for n in range(32)]
                sys.exit("no frame in 10 seconds\n" + "\n".join(r for r in rows if r))

    def hold(self, keys: int) -> None:
        if keys != self.keys:
            self.link.write(KEYS_0, [keys])
            self.keys = keys

    def top(self) -> str:
        return row(self.link, 0)

    def close(self) -> None:
        self.link.close()
        self.emu.terminate()
        self.emu.wait()


class Pair:
    """Two boards on a wire, which go on a frame at a time together."""

    def __init__(self, rom: str, setup_a: list[str], setup_b: list[str], font: str,
                 wire: Optional[Wire] = None) -> None:
        self.wire = wire or Wire()
        self.a = Board(rom, self.wire, 0, setup_a, font == "A")
        self.b = Board(rom, self.wire, 1, setup_b, font == "B")

    def frames(self, n: int, keys_a: int = 0, keys_b: int = 0) -> None:
        self.a.hold(keys_a)
        self.b.hold(keys_b)
        for _ in range(n):
            self.wire.deliver()
            self.a.go()
            self.b.go()
            self.a.wait()
            self.b.wait()

    def press(self, keys_a: int, keys_b: int) -> None:
        self.frames(3, keys_a, keys_b)
        self.frames(8)

    def until(self, done: Callable[[], bool], most: int) -> Optional[int]:
        """The frames until done, or None after most of them"""
        for n in range(most):
            if done():
                return n
            self.frames(1)
        return None

    def says(self, name: str, a: Optional[str], b: Optional[str], most: int = 0) -> None:
        """Checks the texts in the top rows, which must come within most frames."""
        ok = self.until(lambda: all(w is None or w in x.top() for w, x in ((a, self.a), (b, self.b))),
                        most + 1)
        check(name, ok is not None, f"{self.a.top()!r} and {self.b.top()!r}")

    def find(self, name: str) -> None:
        """O on both boards, and the start of a game"""
        self.press(KEY_O, 0)
        self.says(f"{name}, looking", "LOOKING FOR THE OTHER BOARD", None)
        self.press(0, KEY_O)
        self.says(name, " NICE TENNIS ", " NICE TENNIS ", 60)
        a, b = self.a.top(), self.b.top()
        check(f"{name}, the host's names", a.startswith(" YOU 0 ") and a.rstrip().endswith(" 0 P2"), a)
        check(f"{name}, the guest's names", b.startswith(" P1 0 ") and b.rstrip().endswith(" 0 YOU"), b)

    def join(self, name: str, text: str, first: bool = False) -> None:
        """J on the second board, or on the first, and an address typed"""
        self.press(KEY_J * first, KEY_J * (not first))
        prompt = "JOIN ADDRESS: _"
        self.says(f"{name}, the prompt", prompt if first else None, None if first else prompt, 5)
        self.type(text, first)

    def type(self, text: str, first: bool = False) -> None:
        """Types on the second board, or on the first, at the prompt of
        the address"""
        board = self.a if first else self.b
        for c in text:
            for word in (ord(c), 0):
                board.link.write(TYPED, [word])
                self.frames(1)
        self.frames(3)

    def close(self) -> None:
        self.a.close()
        self.b.close()
        self.wire.close()


def lone(board: Board) -> bool:
    """The game against the computer again"""
    top = board.top()
    return top.startswith(" YOU 0 ") and top.rstrip().endswith(" 0 CPU")


def same_picture(p: Pair) -> None:
    """The guest shows in each frame what the host showed a few frames before."""
    shown: list[object] = []
    lags = set()
    unshown: list[str] = []
    keys = random.Random(1)
    a = b = 0
    for n in range(300):
        if n % 15 == 0:
            a, b = (keys.choice((0, KEY_A, KEY_D, KEY_W, KEY_W | KEY_D)) for _ in range(2))
        p.frames(1, a, b)
        shown.insert(0, positions(p.a.link))
        got = positions(p.b.link)
        for x in (p.a, p.b):
            if x.font and n % 10 == 0:
                for w in picture(x.link):
                    check(f"frame {n} in the font RAM", False, w)
        if n >= LATE:
            lag = next((k for k in range(LATE) if shown[k] == got), None)
            if lag is None:
                unshown.append(f"frame {n}: {got}, not one of {shown[:LATE]}")
            else:
                lags.add(lag)
    check("the guest's pictures", len(unshown) <= UNSHOWN, unshown)
    print(f"tennis_online: the guest shows the host's frames {min(lags, default=-1)} to "
          f"{max(lags, default=-1)} frames later")


def moves(p: Pair) -> None:
    """Each player's keys move that player, on both boards."""
    for name, a, b, want in (("the host's A", KEY_A, 0, (-1, 0, 0, 0)), ("the host's W", KEY_W, 0, (0, -1, 0, 0)),
                             ("the guest's D", 0, KEY_D, (0, 0, 1, 0)), ("the guest's W", 0, KEY_W, (0, 0, 0, -1)),
                             ("the guest's A", 0, KEY_A, (0, 0, -1, 0))):
        p.frames(60)
        was = [positions(x.link)[1:] for x in (p.a, p.b)]
        p.frames(10, a, b)
        for x, (p1, p2), who in zip((p.a, p.b), was, ("host", "guest")):
            _, q1, q2 = positions(x.link)
            got = tuple((n > m) - (n < m) for m, n in zip(p1 + p2, q1 + q2))
            check(f"{name} at the {who}", got == want, f"{got}, not {want}")


def lossy_game(p: Pair) -> None:
    """The host's player runs away from each ball, over a bad network."""
    p.find("the game with losses")
    p.wire.loss, p.wire.late = 0.1, 3
    p.press(0, KEY_N)
    for frame in range(tennis.MAX_FRAMES):
        ball, (x, _), _ = positions(p.a.link)
        if ball is None and "WINS" in p.a.top():
            break
        aim = (P1_L + P1_R) // 2 if ball is None else P1_R if ball[0] < 160 else P1_L
        p.frames(1, KEY_A if x - aim > 2 else KEY_D if aim - x > 2 else 0, 0)
    print(f"tennis_online: 7 to 0 after {frame} frames, with datagrams lost and late")
    p.says("the end of the game", "P2 WINS 7-0", "YOU WIN 7-0", 20)
    for k in range(10):
        p.press(0, KEY_N)
        p.says(f"the guest's N {k}", " NICE TENNIS ", " NICE TENNIS ", 10)
        p.press(0, KEY_P)
        p.says(f"the guest's P {k}", " PAUSED ", " PAUSED ", 10)


def pictures(p: Pair) -> None:
    """The rows, the pictures, the keys, and the pause"""
    p.find("the first game")
    for x in (p.a, p.b):
        keys = row(x.link, 31)
        check("the row of the keys", re.match(
            r" ... A D W: MOVE  1 2: LEAVE  N: NEW  P: PAUSE  M: MUSIC  Q: QUIT", keys) is not None, keys)
    same_picture(p)
    moves(p)
    p.press(0, KEY_N)
    p.press(0, KEY_P)
    p.says("the guest's P", " PAUSED ", " PAUSED ")
    still = positions(p.a.link)
    p.frames(20)
    check("the pause", positions(p.a.link) == still == positions(p.b.link), still)
    p.press(KEY_P, 0)
    p.says("the host's P", " NICE TENNIS ", " NICE TENNIS ")


def silences(p: Pair) -> None:
    """One of 2 seconds, after which the game goes on, and one of 10, which
    ends it"""
    p.find("the game before the silence")
    p.wire.cut = True
    p.frames(120)
    p.says("2 seconds of silence", "WAITING FOR THE OTHER BOARD", "WAITING FOR THE OTHER BOARD")
    still = positions(p.a.link)
    p.frames(20)
    check("no game in the silence", positions(p.a.link) == still, still)
    p.wire.cut = False
    p.says("after the silence", " NICE TENNIS ", " NICE TENNIS ", 5)
    p.frames(5)
    check("the game after the silence", positions(p.a.link) != still, still)
    p.wire.cut = True
    p.frames(610)
    p.says("10 seconds of silence", "THE OTHER BOARD IS GONE", "THE OTHER BOARD IS GONE", 10)
    check("one player after it", lone(p.a) and lone(p.b), p.a.top() + p.b.top())
    p.wire.cut = False
    n = p.wire.sent[:]
    p.press(KEY_P, KEY_P)
    p.says("P after it", " NICE TENNIS ", " NICE TENNIS ")
    check("no datagrams after it", p.wire.sent == n, p.wire.sent)


def leaves(p: Pair) -> None:
    """A player leaves, and is found again."""
    p.find("the game that the host leaves")
    p.press(KEY_1, 0)
    p.says("the host left", " NICE TENNIS ", "THE OTHER PLAYER LEFT")
    check("one player after the host left", lone(p.a) and lone(p.b), p.a.top() + p.b.top())
    p.find("the game that the guest leaves")
    p.press(0, KEY_1)
    p.says("the guest left", "THE OTHER PLAYER LEFT", " NICE TENNIS ")
    # The guest leaves while its datagrams are lost, and looks again: the
    # host goes on with it after its silence
    p.find("the game that the guest comes back to")
    p.wire.cut = True
    p.press(0, KEY_1)
    p.wire.cut = False
    p.press(0, KEY_O)
    p.frames(120)
    p.says("the guest is back", " NICE TENNIS ", " NICE TENNIS ", 120)
    b = p.b.top()
    check("the guest is the guest again", b.startswith(" P1 ") and b.rstrip().endswith(" YOU"), b)
    p.press(0, KEY_N)
    x = positions(p.a.link)[2][0]
    p.frames(10, 0, KEY_D)
    check("its keys work", positions(p.a.link)[2][0] > x, x)


def no_arp(p: Pair) -> None:
    """The other board answers no ARP: an error when the entry of the cache
    is a minute old"""
    p.find("the game before no ARP")
    p.wire.arp = False
    for _ in range(100):
        p.frames(50)
        if "IS GONE" in p.a.top() + p.b.top():
            break
    else:
        check("a board without ARP", False, p.a.top())
    p.says("both ended", " IS GONE ", " IS GONE ", 700)


def same_mac(p: Pair) -> None:
    refused(p, r'SAME MAC ADDRESS: QUIT, MAC "02:4E:49(:[0-9A-F]{2}){3}", DHCP ', 2)


def same_ip(p: Pair) -> None:
    refused(p, "SAME IP ADDRESS ON BOTH BOARDS: QUIT, AND TYPE DHCP ", 2)


def no_ip(p: Pair) -> None:
    refused(p, "NO IP ADDRESS: QUIT, AND TYPE DHCP ", 1)


def playing(p: Pair, name: str) -> None:
    """A new game, whose host is the first board, with the keys of both"""
    p.says(name, " NICE TENNIS ", " NICE TENNIS ", 90)
    a, b = p.a.top(), p.b.top()
    check(f"{name}, the names", a.startswith(" YOU ") and a.rstrip().endswith(" P2")
          and b.startswith(" P1 ") and b.rstrip().endswith(" YOU"), a + b)
    p.press(0, KEY_N)
    p.frames(60)
    was = positions(p.a.link)[2][0]
    p.frames(10, 0, KEY_D)
    p.frames(LATE)
    for x in (p.a, p.b):
        check(f"{name}, the guest's D", positions(x.link)[2][0] > was, positions(x.link))


def internet(p: Pair) -> None:
    """Two homes, each with a router"""
    assert isinstance(p.wire, Homes)
    p.press(KEY_O, KEY_O)
    p.says("O in two homes", "LOOKING FOR THE OTHER BOARD", "LOOKING FOR THE OTHER BOARD", 90)
    p.press(KEY_1, KEY_1)
    # Typed and given up, with a DEL, and the digits, which are keys too
    p.join("ESC", "12\x7f3")
    p.says("the text typed", None, "JOIN ADDRESS: 13_")
    p.type("\x1b")
    p.says("after ESC", None, " NICE TENNIS ")
    check("one player after ESC", lone(p.b), p.b.top())
    p.join("no such name", "nobody.example.com\r")
    p.says("no such name", None, "CANNOT REACH nobody.example.com", 90)
    # The call before O there, and an O there alone
    p.join("the address", PUBLIC[0] + "\r")
    p.says("the call", None, f"CALLING {PUBLIC[0]}")
    p.frames(60)
    p.says("the call goes on", None, f"CALLING {PUBLIC[0]}")
    p.press(KEY_O, 0)
    playing(p, "the game by address")
    p.wire.new_port()
    p.frames(90)
    playing(p, "the game after the router's new port")
    p.press(0, KEY_1)
    p.says("the guest left", "THE OTHER PLAYER LEFT", " NICE TENNIS ", 5)
    p.press(KEY_O, 0)
    p.join("the name", HOST_NAME + "\r")
    playing(p, "the game by name")
    p.press(KEY_1, 0)
    p.says("the host left", " NICE TENNIS ", "THE OTHER PLAYER LEFT", 5)
    # Both call, with the port passed on in both homes: neither answers,
    # each says so, and O on one of them waits for the other's call
    p.wire.forward = True
    p.join("the second board's call", PUBLIC[0] + "\r")
    p.says("the second board calls", None, f"CALLING {PUBLIC[0]}")
    p.join("the first board's call", PUBLIC[1] + "\r", True)
    both = "THE OTHER PLAYER CALLS TOO: ONE OF YOU MUST PRESS O"
    p.says("both call", both, both, 90)
    p.frames(60)
    p.says("both call still", both, both)
    p.press(KEY_O, 0)
    playing(p, "the game after both called")
    check("the routers", not p.wire.leaks, p.wire.leaks[:3])


def refused(p: Pair, want: str, boards: int) -> None:
    """O on both, and what the second board, or both, say then"""
    p.press(KEY_O, 0)
    p.press(0, KEY_O)
    p.frames(40)
    for x in (p.b, p.a)[:boards]:
        check("the message", re.search(want, x.top()) is not None, x.top())


# The parts of the test, each on two boards of its own, with the MAC and
# the IP address of the second, and the board that has no sprites, as the
# Nexys4DDR, if one has not: the host, A, or the guest, B
PARTS: list[tuple[Callable[[Pair], None], str, str, str]] = [
    (lossy_game, MAC_B, IP_B, ""), (no_arp, MAC_B, IP_B, ""), (pictures, MAC_B, IP_B, ""),
    (pictures, MAC_B, IP_B, "A"), (pictures, MAC_B, IP_B, "B"), (leaves, MAC_B, IP_B, ""),
    (silences, MAC_B, IP_B, ""), (same_mac, MAC_A, IP_A, ""), (same_ip, MAC_B, IP_A, ""),
    (no_ip, MAC_B, "", ""), (internet, "", "", "")]


def run_part(rom: str, n: int) -> list[str]:
    """Runs a part, in a process of its own, and returns what is wrong."""
    part, mac, ip, font = PARTS[n]
    name = part.__name__ + (f", {font} without sprites" if font else "")
    began = time.time()
    try:
        homes = part is internet
        p = Pair(rom, ["DHCP"], ["DHCP"], font, Homes()) if homes else Pair(
            rom, [f'MAC "{MAC_A}"', f'IP "{IP_A}"'], [f'MAC "{mac}"'] + ([f'IP "{ip}"'] if ip else []), font)
        try:
            part(p)
        finally:
            p.close()
    except SystemExit as stopped:
        wrong.append(str(stopped))
    print(f"tennis_online: {name} took {time.time() - began:.0f} s", flush=True)
    return [f"{name}: {w}" for w in wrong[:10]]


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(f"usage: {sys.argv[0]} ROM_TEST")
    # Two emulators to a part, each on a processor of its own
    jobs = max(1, min(len(PARTS), (os.cpu_count() or 2) // 2))
    with ProcessPoolExecutor(jobs, max_tasks_per_child=1, mp_context=get_context("spawn")) as pool:
        bad = [w for part in pool.map(run_part, [sys.argv[1]] * len(PARTS), range(len(PARTS))) for w in part]
    for line in bad:
        print(f"FAIL tennis_online: {line}")
    if bad:
        sys.exit(1)
    print("PASS tennis_online")


if __name__ == "__main__":
    main()
