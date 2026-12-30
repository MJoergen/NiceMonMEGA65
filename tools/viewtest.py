#!/usr/bin/env python3
"""Check nicemon.py view on niceemu --link, without a board (issue #249).

It has three parts:

- **The pictures.** nice_cpu's emulator/test/snap.nasm leaves a screen
  that every mode can show, with sprites over it, as for
  screenshottest.py. "nicemon.py view --tcp" loads it, and a WebSocket
  client here types the bytes that choose the case, and takes the words
  that the page gets. screenshot.py's picture() of them must be the frame
  of niceemu --snap in every pixel, and so must the page's own drawing,
  tools/view/draw.mjs, which runs in Node.js (viewdraw.mjs). In the text,
  its picture in the other half of the blink is compared too, with that
  of the same words without what is hidden then. Without Node.js its
  checks are left out, with a line that says so, but not in CI.
- **A program that runs.** tools/viewtest.nasm shows the keys held down
  and the bytes that it reads, so the test sees in the picture what the
  keys did. It checks the font that a program selects, one that changes
  later, the display offset, a change of the mode, a hidden page, a
  second page, the share of the pauses, and the output on stdout.
- **The bridge's own parts.** The bytes and the IDs of the keys, a press
  and a release that come together, the handshake, which refuses other
  websites, the frames of the WebSocket, and the pages served.

It prints one line for each check, and last how many passed, and exits
with status 1 when one fails. niceemu must be built first, with make -C
nice_cpu/emulator build.
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import os
import random
import re
import select
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
from collections import defaultdict
from collections.abc import Callable
from concurrent.futures import ThreadPoolExecutor
from typing import Any

import screenshot
from hwtest import (NICEEMU, NICEMON, REPO, assemble, check, results,
                    start_emu)
from lib import view, websock
from lib.boardlink import Link, Tcp
from lib.screen import (CHUNK, FONT_BASE, FONT_RAM, FONT_WORDS,
                        HIRES_WORDS, MODE, MODE_CHUNKY, MODE_HIRES,
                        PIC_WORDS, SCR_OFFS, SCR_REGS, SCREEN, UNDERLINE, WIDTH, LinkSource, QuickLink, mode_of)
from nicelink import packet
from screenshottest import CASES, SNAP_NASM, diff, pixels

WAIT = 20.0         # for what must happen, on a slow computer
TEST_SHARE = 40     # percent, for viewtest.nasm
QUIET = 0.7         # with no update, the picture is complete
CURSOR_SHOWN, CURSOR_BLINKS, BLINK = 0x40, 0x20, 1 << 20

Words = dict[int, int]


class Buffered:
    """The bytes from a socket, and whether any is there within a time,
    which a file of the socket cannot tell."""

    def __init__(self, sock: socket.socket) -> None:
        self.sock = sock
        self.buf = b""

    def ready(self, timeout: float) -> bool:
        return bool(self.buf or
                    select.select([self.sock], [], [], timeout)[0])

    def ended(self) -> bool:
        """Whether the connection has ended, once ready() is true."""
        if not self.buf:
            try:
                self.buf = self.sock.recv(65536)
            except ConnectionError:
                pass
        return not self.buf

    def read(self, n: int) -> bytes:
        while len(self.buf) < n:
            data = self.sock.recv(65536)
            if not data:
                break
            self.buf += data
        data, self.buf = self.buf[:n], self.buf[n:]
        return data

    def readline(self) -> bytes:
        line = b""
        while not line.endswith(b"\n") and (byte := self.read(1)):
            line += byte
        return line


class Client:
    """A page of the test: a WebSocket client of the bridge, which keeps
    the words that it is sent."""

    def __init__(self, port: int, origin: str | None = None,
                 host: str | None = None) -> None:
        host = host or f"localhost:{port}"
        self.sock = socket.create_connection(("127.0.0.1", port), WAIT)
        self.file = Buffered(self.sock)
        key = base64.b64encode(os.urandom(16)).decode()
        lines = ["GET /socket HTTP/1.1", f"Host: {host}",
                 "Upgrade: websocket", "Connection: Upgrade",
                 f"Sec-WebSocket-Key: {key}", "Sec-WebSocket-Version: 13"]
        if origin != "":
            lines.append(f"Origin: {origin or f'http://{host}'}")
        self.sock.sendall("\r\n".join(lines + ["", ""]).encode())
        self.answer = int(self.file.readline().split()[1])
        self.headers: dict[str, str] = {}
        while line := self.file.readline().decode().strip():
            name, _, value = line.partition(": ")
            self.headers[name.lower()] = value
        self.accepted = (self.headers.get("sec-websocket-accept") ==
                         websock.accept_key(key))
        self.mem: Words = defaultdict(int)
        self.updates: list[bytes] = []
        self.status: dict[str, Any] = {}
        self.closed: int | None = None      # the code of the close
        # Called after each update
        self.on_update: Callable[[], None] = lambda: None

    def send(self, message: dict[str, Any]) -> None:
        self.sock.sendall(websock.frame(websock.TEXT,
                                        json.dumps(message).encode(),
                                        os.urandom(4)))

    def key(self, code: str, key: str, down: bool, **modifiers: bool) -> None:
        self.send({"type": "key", "code": code, "key": key, "down": down,
                   **modifiers})

    def text(self, text: str) -> None:
        self.send({"type": "text", "text": text})

    def take(self, timeout: float) -> bool:
        """Takes one message, and returns whether it was an update."""
        if not self.file.ready(timeout):
            return False
        if self.file.ended():
            self.closed = self.closed or 0
            return False
        opcode, data = websock.read_message(self.file, False, 1 << 24)
        if opcode == websock.TEXT:
            self.status = json.loads(data)
        elif opcode == websock.CLOSE:
            (self.closed,) = struct.unpack(">H", data)
        elif opcode == websock.BINARY:
            self.updates.append(data)
            words = struct.unpack(f"<{len(data) // 4}I", data)
            at = 0
            while at < len(words):
                addr, n = words[at:at + 2]
                for i, word in enumerate(words[at + 2:at + 2 + n]):
                    self.mem[addr + i] = word
                at += 2 + n
            self.on_update()
            self.send({"type": "taken"})
            return True
        return False

    def until(self, done: Callable[[], bool], timeout: float = WAIT) -> bool:
        """Takes messages until done() is true, or the time is up."""
        end = time.monotonic() + timeout
        while not done():
            left = end - time.monotonic()
            if left <= 0 or self.closed is not None:
                return False
            self.take(min(left, 0.1))
        return True

    def settle(self) -> None:
        """Takes messages until no update has come for QUIET."""
        last = time.monotonic()
        while time.monotonic() - last < QUIET and self.closed is None:
            if self.take(0.1):
                last = time.monotonic()

    def close(self) -> None:
        self.sock.close()


class View:
    """nicemon.py view on a niceemu --link of its own."""

    def __init__(self, tmp: str, *args: str) -> None:
        self.emu, port = start_emu()
        # niceemu prints its report of each run on stderr: read it away
        self.drain = subprocess.Popen(["cat"], stdin=self.emu.stderr,
                                      stdout=subprocess.DEVNULL)
        self.out = open(f"{tmp}/stdout", "w+b")
        self.proc = subprocess.Popen(
            [*NICEMON, "view", "--tcp", port, "--listen", "0", *args],
            stdout=self.out, stderr=subprocess.PIPE, text=True)
        assert self.proc.stderr is not None
        self.port = 0
        for line in self.proc.stderr:
            if m := re.search(r"open http://localhost:(\d+)", line):
                self.port = int(m.group(1))
                break
        if not self.port:
            self.end()
            sys.exit("viewtest.py: nicemon.py view did not start")

    def stdout(self) -> bytes:
        self.out.seek(0)
        return self.out.read()

    def stop(self, signum: int) -> tuple[int, str]:
        """Ends the bridge; its exit status and the rest of its stderr."""
        self.proc.send_signal(signum)
        _, err = self.proc.communicate(timeout=WAIT)
        return self.proc.returncode, err

    def end(self) -> None:
        for proc in (self.proc, self.emu):
            if proc.poll() is None:
                proc.kill()
            proc.wait()
        self.drain.wait()
        self.out.close()


def without_blink(mem: Words) -> Words:
    """The words whose picture is that of mem in the half of the blink that
    hides the cursor and the characters that blink."""
    mem = defaultdict(int, mem)
    if mem[SCR_REGS] & CURSOR_BLINKS:
        mem[SCR_REGS] &= ~CURSOR_SHOWN
    if mode_of(mem[MODE])[2]:
        for addr in range(SCREEN, SCREEN + PIC_WORDS):
            if mem[addr] & BLINK:
                # Code 0 is blank in the character ROM
                mem[addr] &= ~(0xFF | UNDERLINE)
    return mem


def draw_page(node: str, updates: list[bytes], tmp: str
              ) -> list[list[bytes]] | None:
    """The page's drawing of the updates, in both halves of the blink."""
    with open(f"{tmp}/updates", "wb") as f:
        for data in updates:
            f.write(struct.pack("<I", len(data)) + data)
    r = subprocess.run([node, f"{REPO}/tools/viewdraw.mjs", f"{tmp}/updates",
                        f"{tmp}/on", f"{tmp}/off"], capture_output=True,
                       text=True)
    if r.returncode:
        check("viewdraw.mjs", False, r.stderr.strip())
        return None
    pictures = []
    for name in ("on", "off"):
        with open(f"{tmp}/{name}", "rb") as f:
            rgba = f.read()
        rgb = bytearray(len(rgba) // 4 * 3)
        for i in range(3):
            rgb[i::3] = rgba[i::4]
        size = 3 * WIDTH
        pictures.append([bytes(rgb[i:i + size])
                         for i in range(0, len(rgb), size)])
    return pictures


def test_pictures(tmp: str, node: str | None) -> None:
    """Each case of screenshottest.py in the page, a few side by side, as
    each has a niceemu and a bridge of its own."""
    prog = assemble(SNAP_NASM, tmp)

    def run(case: tuple[int, str]) -> None:
        i, name = case
        folder = f"{tmp}/case{i}"
        os.mkdir(folder)
        test_picture(name, prog, folder, node)
    with ThreadPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        list(pool.map(run, enumerate(CASES)))


def test_picture(name: str, prog: str, tmp: str, node: str | None) -> None:
    """The case name of screenshottest.py, with its files in tmp."""
    keys = CASES[name]
    with open(f"{tmp}/keys", "w") as f:
        f.write(keys)
    subprocess.run([NICEEMU, "--step-time", "-i", f"{tmp}/keys", "--snap",
                    f"{tmp}/snap.png", prog], check=True, capture_output=True)
    want = pixels(f"{tmp}/snap.png")
    bridge = View(tmp, prog)
    try:
        page = Client(bridge.port)
        page.text(keys)
        halted = page.until(lambda: page.status.get("core") == "halted")
        page.settle()
        page.close()
    finally:
        bridge.end()
    if not check(f"{name}: the program halts", halted):
        return
    got = [bytes(row) for row in screenshot.picture(page.mem, None)]
    d = diff(got, want)
    check(f"{name}: the words that the page gets", not d, d)
    drawn = draw_page(node, page.updates, tmp) if node else None
    if drawn is None:
        return
    d = diff(drawn[0], want)
    check(f"{name}: the page's drawing", not d, d)
    off = [bytes(row) for row in
           screenshot.picture(without_blink(page.mem), None)]
    d = diff(drawn[1], off)
    check(f"{name}: the page's drawing, the other half of the blink",
          not d, d)


def held(page: Client) -> int:
    """The keys held down that viewtest.nasm put on the screen."""
    return sum(page.mem[SCREEN + i] << 32 * i for i in range(8))


def bits(*codes: str) -> int:
    return sum(1 << view.KEY_IDS[code] for code in codes)


def test_program(tmp: str) -> None:
    """viewtest.nasm in the page, from its start to the end of the
    bridge."""
    # niceemu answers more slowly than a board, so a larger share than the
    # default keeps the test short
    bridge = View(tmp, "--share", f"{TEST_SHARE}",
                  assemble(f"{REPO}/tools/viewtest.nasm", tmp))
    try:
        run_program(bridge)
    finally:
        bridge.end()


def run_program(bridge: View) -> None:
    page = Client(bridge.port)
    check("the handshake", page.answer == 101 and page.accepted)
    typed = b""

    def shows(data: bytes, keys: int, offset: int = 0) -> bool:
        """Whether the program has read data, after all before it, and the
        picture shows it and these keys."""
        nonlocal typed
        typed += data
        cells = [0x000FFF00 | b for b in typed]
        return page.until(lambda: held(page) == keys and [
            page.mem[SCREEN + 80 - offset + i]
            for i in range(len(cells))] == cells)

    page.key("KeyA", "a", True)
    check("a key types, and is held", shows(b"a", bits("KeyA")))
    page.key("ShiftLeft", "Shift", True)
    page.key("ArrowUp", "ArrowUp", True)
    check("a second key and SHIFT are held too",
          shows(b"\x1b[A", bits("KeyA", "ShiftLeft", "ArrowUp")))
    page.key("KeyA", "a", False)
    page.key("ArrowUp", "ArrowUp", False)
    page.key("ShiftLeft", "Shift", False)
    page.text("b\u00e6\u20ac\n")
    check("the keys are released, and text is typed, a letter of ISO "
          "8859-1 as its byte", shows(b"b\xe6\r", 0))
    page.key("Space", " ", True)
    down = shows(b" ", bits("Space"))
    page.send({"type": "release"})
    page.text("c")
    check("a loss of the focus releases the keys", down and shows(b"c", 0))

    # The font comes with its base, not after it
    fonts: list[bool] = []

    def look() -> None:
        if page.mem[FONT_BASE] == FONT_RAM:
            fonts.append(all(page.mem[FONT_RAM + i] == i
                             for i in range(FONT_WORDS)))
    page.on_update = look
    page.text("F")
    check("a font that the program selects",
          shows(b"F", 0) and page.until(lambda: bool(fonts)) and fonts[0])
    page.on_update = lambda: None
    page.text("G")
    check("a change of the font later", shows(b"G", 0) and page.until(
        lambda: page.mem[FONT_RAM + FONT_WORDS - 1] == 0x1234))

    # The share of a program that only waits
    page.status = {}
    page.until(lambda: bool(page.status))
    page.status = {}
    page.until(lambda: bool(page.status))
    share, rate = page.status["paused"], page.status["pictures"]
    check("the core runs, and is paused for its share",
          page.status["core"] == "running" and 0 < share < 1.5 * TEST_SHARE and rate > 0,
          f"{share:.1f}%, {rate:.1f} pictures a second")

    # A hidden page gets nothing, and the whole picture when it shows
    page.send({"type": "visible", "visible": False})
    page.text("d")
    page.settle()
    n = len(page.updates)
    typed += b"d"
    page.text("e")
    page.settle()
    check("a hidden page gets no update", len(page.updates) == n)
    page.mem.clear()
    page.send({"type": "visible", "visible": True})
    check("a page that shows again gets the picture", shows(b"e", 0))

    # A second page takes over, and releases the keys of the first
    page.key("KeyQ", "q", True)
    check("a key is held in the first page", shows(b"q", bits("KeyQ")))
    first, page = page, Client(bridge.port)
    first.until(lambda: first.closed is not None)
    check("a second page takes over from the first",
          first.closed == websock.TAKEN_OVER, f"{first.closed}")
    first.close()
    page.text("r")
    check("the second page has the picture, and no key is held",
          shows(b"r", 0) and page.mem[FONT_BASE] == FONT_RAM)
    page.key("KeyS", "s", True)
    check("a key is held in the second page", shows(b"s", bits("KeyS")))
    page.close()
    page = Client(bridge.port)
    page.text("t")
    check("a page that goes away releases its keys", shows(b"t", 0))

    page.text("O")
    typed += b"O"
    check("the display offset moves the picture", page.until(
        lambda: [page.mem[SCREEN + i] & 0xFF
                 for i in range(len(typed))] == list(typed)))
    page.text("C")
    typed += b"C"
    check("the chunky mode is read whole",
          page.until(lambda: page.mem[MODE] == MODE_CHUNKY) and
          page.mem[SCREEN] & 0xFF == typed[0])
    page.text("H")
    typed += b"H"
    check("the page sees the halt",
          page.until(lambda: page.status.get("core") == "halted"))
    status, err = bridge.stop(signal.SIGINT)
    page.until(lambda: page.closed is not None)
    check("Ctrl-C ends the bridge with status 130",
          status == 130 and "Traceback" not in err, f"{status} {err!r}")
    check("the page hears of the end", page.closed == websock.GOING_AWAY,
          f"{page.closed}")
    page.close()
    out = bridge.stdout()
    check("stdout has what the program printed", out == typed, f"{out!r}")


def fetch(port: int, path: str) -> tuple[int, str, bytes]:
    """The status, the head, and the body of a file of the bridge."""
    with socket.create_connection(("127.0.0.1", port), WAIT) as sock:
        sock.sendall(f"GET {path} HTTP/1.1\r\nHost: localhost\r\n"
                     f"Connection: close\r\n\r\n".encode())
        data = b"".join(iter(lambda: sock.recv(65536), b""))
    head, _, body = data.partition(b"\r\n\r\n")
    return int(head.split()[1]), head.decode(), body


def test_server(tmp: str) -> None:
    """The files, the handshakes, and the end by SIGTERM, with no program
    loaded."""
    bridge = View(tmp)
    try:
        for path, (name, kind) in view.FILES.items():
            with open(f"{view.PAGE_DIR}/{name}", "rb") as f:
                want = f.read()
            status, head, body = fetch(bridge.port, path)
            check(f"GET {path}", status == 200 and body == want and
                  kind in head and "frame-ancestors 'none'" in head)
        check("GET of another file is refused",
              fetch(bridge.port, "/../view.py")[0] == 404)
        port = bridge.port
        for name, origin, host in (
                ("another website", "http://example.com", None),
                ("another port", "http://localhost:1", None),
                ("no page", "", None),
                ("a website whose name leads here", None,
                 f"example.com:{port}")):
            page = Client(port, origin, host)
            check(f"a WebSocket of {name} is refused", page.answer == 403,
                  f"{page.answer}")
            page.close()
        page = Client(port)
        page.sock.sendall(websock.frame(websock.TEXT, b"no JSON", b"abcd"))
        page.until(lambda: page.closed is not None)
        check("a message that is no JSON ends the connection",
              page.closed == websock.PROTOCOL_ERROR, f"{page.closed}")
        page.close()
        status, err = bridge.stop(signal.SIGTERM)
        check("SIGTERM ends the bridge with status 0",
              status == 0 and "Traceback" not in err, f"{status} {err!r}")
    finally:
        bridge.end()


def test_keys() -> None:
    """The tables of the keys, and Keys on niceemu --link."""
    ids = view.KEY_IDS
    check("the IDs of the keys", len(set(ids.values())) == len(ids) and [
        ids[name] for name in (
            "KeyA", "KeyZ", "Digit1", "Digit0", "Enter", "Space", "Slash",
            "F12", "Pause", "Home", "ArrowRight", "ArrowUp", "Numpad1",
            "Numpad0", "F13", "Help", "ControlLeft", "MetaRight")] == [
        0x04, 0x1D, 0x1E, 0x27, 0x28, 0x2C, 0x38, 0x45, 0x48, 0x4A, 0x4F,
        0x52, 0x59, 0x62, 0x68, 0x75, 0xE0, 0xE7])
    cases = [("a", "", b"a"), ("A", "", b"A"), ("c", "c", b"\x03"),
             ("Z", "c", b"\x1a"), ("1", "c", b""), ("@", "ca", b"@"),
             ("a", "a", b"a"), ("r", "m", b""), ("\u00e9", "", b"\xe9"),
             ("\u00e6", "", b"\xe6"), ("\u00d8", "", b"\xd8"),
             ("\u00b5", "ca", b"\xb5"), ("\u00e6", "c", b""),
             ("\u20ac", "ca", b""), ("\u0142", "", b""),
             ("\u00df", "c", b""), ("\u01f0", "c", b""), ("\u0131", "c", b""),
             ("Enter", "", b"\r"), ("F5", "", b"\x1b[15~"),
             ("Pause", "", b"\x03"), ("Help", "", b""), ("Shift", "", b"")]
    bad = [(key, mods) for key, mods, want in cases
           if view.key_bytes(key, "c" in mods, "a" in mods, "m" in mods)
           != want]
    check("the bytes of the keys", not bad, f"{bad or ''}")
    text = view.text_bytes("A\u00e6e\u0301\u20ac\u0080\r\nb\n\x7f")
    check("typed text is ASCII and the letters of ISO 8859-1, a byte each, "
          "with an accent that came apart joined to its letter",
          text == b"A\xe6\xe9\rb\r", f"{text!r}")

    emu, port = start_emu()
    link = Link(Tcp(int(port)))
    try:
        keys = view.Keys(link)
        keys.press(0x04, True)
        keys.press(0xE1, True)
        keys.press(0x04, False)
        seen = []
        while keys.events:
            keys.write()
            seen.append(link.read(view.KEYS, 8))
        check("a press and its release that come together both show", seen == [
            [0x10, 0, 0, 0, 0, 0, 0, 2], [0, 0, 0, 0, 0, 0, 0, 2]], f"{seen}")
        keys.end()
        check("the end releases the keys",
              link.read(view.KEYS, 8) == [0] * 8)
        link.write(view.KEYS, [1] * 8)
        view.Keys(link)
        check("the start releases the keys that were left",
              link.read(view.KEYS, 8) == [0] * 8)
        test_source(link)
    finally:
        link.close()
        emu.terminate()
        emu.communicate()


def test_source(link: Link) -> None:
    """LinkSource in small visits, as on the serial port."""
    want = [(i * 0x9E3779B1) & 0xFFFFFFFF for i in range(PIC_WORDS)]
    link.write(SCREEN, want)
    link.write(MODE, [MODE_CHUNKY])
    source = LinkSource(link, CHUNK)
    visits = 0
    mem: Words = {}
    while not (records := source.changes()) and visits < 1000:
        source.visit()
        visits += 1
    for addr, words in records:
        mem.update(enumerate(words, addr))
    check("small visits read the picture whole before it shows",
          visits == PIC_WORDS // CHUNK and
          [mem.get(SCREEN + i) for i in range(PIC_WORDS)] == want,
          f"{visits} visits")
    link.write(SCREEN + 1000, [7, want[1001], 8])
    records = []
    for _ in range(PIC_WORDS // CHUNK):
        source.visit()
        records += source.changes()
    check("a later change comes as the words that changed",
          records == [(SCREEN + 1000, [7, want[1001], 8])], f"{records}")
    # The largest picture, which the display offset does not move
    want = [(i * 0x9E3779B1) & 0xFFFFFFFF for i in range(HIRES_WORDS)]
    link.write(SCREEN, want)
    link.write(SCR_OFFS, [80])
    link.write(SCR_REGS, [0x400])
    link.write(MODE, [MODE_HIRES])
    source = LinkSource(link)
    mem = {}
    for _ in range(1000):
        if records := source.changes():
            break
        source.visit()
    for addr, words in records:
        mem.update(enumerate(words, addr))
    check("the high-resolution mode is read whole, without the offset",
          [mem.get(SCREEN + i) for i in range(HIRES_WORDS)] == want)


def test_quick_link() -> None:
    """QuickLink against nicelink.py's own receiver, on streams of packets,
    whole and cut, and other bytes, that arrive in pieces."""
    def state(link: Link) -> tuple[object, ...]:
        return (bytes(link.console), link.halts, link.boots, link.overflows,
                link.pauses, link.breaks, link.bad, list(link._answers),
                link._state, bytes(link._packet))

    rnd = random.Random(1)
    whole = [packet(t, b) for t, b in (("p", ""), ("r", "0123"), ("h", "1"),
                                       ("x", "2"), ("w", "1"))]
    same = True
    for _ in range(1000):
        data = b"".join(rnd.choice([
            b"\xff", b"#", b"\xff\xff", b"abc", rnd.choice(whole),
            rnd.choice(whole)[:rnd.randrange(6)],
            bytes([rnd.randrange(128)])]) for _ in range(12))
        # Neither reads or writes, so one line without a peer does
        transport = Tcp.__new__(Tcp)
        links = [Link(transport), QuickLink(Link(transport))]
        at = 0
        while at < len(data):
            n = rnd.randrange(1, 9)
            for link in links:
                link._feed(data[at:at + n])
            at += n
        same = same and state(links[0]) == state(links[1])
    check("the quick receiver takes what nicelink.py's takes", same)


def test_websock() -> None:
    """The frames, and the example of RFC 6455, section 1.3."""
    check("the answer to a handshake's key",
          websock.accept_key("dGhlIHNhbXBsZSBub25jZQ==") ==
          "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    data = [os.urandom(n) for n in (0, 1, 125, 126, 65535, 65536)]
    f = io.BytesIO(b"".join(websock.frame(websock.BINARY, d, os.urandom(4))
                            for d in data))
    check("frames of every length", all(
        websock.read_message(f, True, 1 << 20) == (websock.BINARY, d)
        for d in data))
    parts = io.BytesIO(b"\x01\x03Hel" + websock.frame(websock.PING, b"x") +
                       b"\x80\x02lo")
    check("a message in two frames, with a ping between them",
          websock.read_message(parts, False, 100) == (websock.TEXT, b"Hello"))
    for name, raw, client in (
            ("no mask", websock.frame(websock.TEXT, b"a"), True),
            ("too many bytes", websock.frame(websock.TEXT, b"a" * 101,
                                             b"abcd"), True),
            ("a part of no message", b"\x80\x01a", False)):
        try:
            websock.read_message(io.BytesIO(raw), client, 100)
            refused = False
        except websock.ProtocolError:
            refused = True
        check(f"a frame with {name} is refused", refused)
    ok = websock.origin_ok
    check("the origins that may connect",
          ok("http://localhost:8080", "localhost:8080", "127.0.0.1") and
          ok("http://192.168.1.3:80", "192.168.1.3:80", "0.0.0.0") and
          ok("http://[::1]:8080", "[::1]:8080", "127.0.0.1") and
          ok("http://mypc:8080", "mypc:8080", "MyPC") and
          not ok("http://mypc:8080", "mypc:8080", "0.0.0.0") and
          not ok("https://localhost:8080", "localhost:8080", "localhost") and
          not ok("null", "localhost:8080", "localhost"))


def main() -> None:
    argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    ).parse_args()
    if not os.path.exists(NICEEMU):
        sys.exit(f"viewtest.py: {NICEEMU} is missing; run "
                 "'make -C nice_cpu/emulator build'")
    node = shutil.which("node") or shutil.which("nodejs")
    test_websock()
    test_quick_link()
    test_keys()
    with tempfile.TemporaryDirectory() as tmp:
        # Side by side, each with a niceemu and a folder of its own
        parts: list[Callable[[str], None]] = [
            test_server, test_program, lambda d: test_pictures(d, node)]
        with ThreadPoolExecutor(len(parts)) as pool:
            done = []
            for i, part in enumerate(parts):
                os.mkdir(f"{tmp}/{i}")
                done.append(pool.submit(part, f"{tmp}/{i}"))
            for d in done:
                d.result()
    if node is None:
        print("NOT COVERED: the page's drawing, as there is no Node.js")
        if os.environ.get("CI"):
            check("Node.js is there", False)
    passed = sum(results)
    print(f"{passed}/{len(results)} passed")
    sys.exit(0 if passed == len(results) else 1)


if __name__ == "__main__":
    main()
