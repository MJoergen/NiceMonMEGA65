"""The board's screen and keyboard in a web browser of the host.

A bridge between the debug link and a page, which it serves itself
(issue #249, doc/VIEW.md):

    tools/nicemon.py view --eth 192.168.1.65
    # then open http://localhost:8080 in a browser

The page, tools/view/, opens a WebSocket back to the bridge. The bridge
sends it the words of the screen that changed, not pixels, and the page
draws them. The page sends the keys. What the program prints goes to
stdout.

The picture:
    The link reaches the screen only while the core is paused, so the
    bridge pauses it for each read, for about 10 ms over Ethernet
    (LinkSource of screen.py). --share PERCENT is how much of the time
    the core may be paused so, 5 by default, and 50 over the serial port,
    which is far slower. The pictures a second follow from it: about 6
    for the text, and one in 2 seconds for a picture of pixels, over
    Ethernet. Nothing is read while no page shows the screen. The page and, at the end, a
    line on stderr say how much it was.

The keys:
    Each key of the PC does two things, as a key of the board does. Its
    place on the keyboard gives the bit of the keys held down at
    0xFFFC0000 (doc/SYSTEM.md), which the bridge writes in a pause of its
    own of about 0.4 ms. What it types goes to the console, as the bytes
    of nice_cpu's DEVICES.md section 1.5, and a held key repeats as the
    PC repeats it. All keys are released when the page loses the focus,
    is hidden, or goes away, and when the bridge starts and ends.

With FILE, the program is loaded and started first, as nicemon.py load
does it, with --monitor, --bas, and --rom, but what it prints from its
start on goes to stdout.

One page at a time shows the screen: a new one takes over from the old
one. The bridge listens on localhost alone unless --listen names another
address, and takes no WebSocket from another website's page. It has no
password, so listen on another address only in a network you trust.

Ctrl-C ends it with status 130, and SIGTERM with 0. The program runs on.
Only the Python standard library is used.

Usage: tools/nicemon.py view (--eth HOST[:PORT] | --port DEVICE [--baud 230400]
                             | --tcp [HOST:]PORT | --cosim PORT)
                             [--share PERCENT] [--listen [HOST:]PORT]
                             [(--monitor | --bas) [--rom FILE]] [FILE]
"""

from __future__ import annotations

import argparse
import json
import os
import queue
import select
import signal
import socket
import socketserver
import struct
import sys
import threading
import time
import unicodedata
from collections import deque
from http.server import BaseHTTPRequestHandler
from types import FrameType
from typing import Any, cast

from lib import cli, websock
from lib.boardlink import (HALTED, HOLD, PAUSE, Cosim, Link, LinkError, Serial,
                           add_arguments, open_link)
from lib.load import (add_monitor_arguments, load_words, program_words,
                      refuse_rom_on_board, start)
from lib.screen import (CHUNK, VISIT_WORDS, LinkSource, QuickLink, Records,
                        paused)

VIEW_PORT = 8080
PAGE_DIR = os.path.join(os.path.dirname(os.path.dirname(
    os.path.abspath(__file__))), "view")
FILES = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/page.mjs": ("page.mjs", "text/javascript; charset=utf-8"),
    "/draw.mjs": ("draw.mjs", "text/javascript; charset=utf-8"),
}
SOCKET_PATH = "/socket"

# The share of the time that the core may be paused, in percent
SHARE = 5.0
SHARE_SERIAL = 50.0
# The shortest time for a whole picture, of a core that runs, and of one
# that is held, halted, or paused by another, which costs no program time
PICTURE_TIME = 1 / 60
PICTURE_TIME_STOPPED = 1 / 10
# The updates that may be on their way to the page, which answers each, so
# that a slow connection to the browser gets fewer of them
IN_FLIGHT = 4
STATUS_TIME = 1.0       # between two lines of the page's status
MAX_MESSAGE = 65536     # the longest message of the page, in bytes
# The most console bytes of the page that wait for room in the program's
# input buffer. A key whose bytes do not fit is dropped, as in niceemu.
MAX_TYPED = 2048
FULL_RETRY = 0.01       # until the full input buffer is looked at again

# The keys held down (DEVICES.md section 14)
KEYS = 0xFFFC0000
KEYS_SIGNATURE = 0xFFFC0008
KEYS_MAGIC = 0x4B455953


def key_ids() -> dict[str, int]:
    """The USB HID usage ID of each key of a PC, by the name that a browser
    gives its place on the keyboard, KeyboardEvent.code."""
    ids = {f"Key{chr(ord('A') + i)}": 0x04 + i for i in range(26)}
    ids |= {f"Digit{(i + 1) % 10}": 0x1E + i for i in range(10)}
    ids |= {f"F{i + 1}": 0x3A + i for i in range(12)}
    ids |= {f"F{i + 13}": 0x68 + i for i in range(12)}
    ids |= {f"Numpad{(i + 1) % 10}": 0x59 + i for i in range(10)}
    for first, names in (
            (0x28, "Enter Escape Backspace Tab Space Minus Equal BracketLeft "
                   "BracketRight Backslash"),
            (0x33, "Semicolon Quote Backquote Comma Period Slash CapsLock"),
            (0x46, "PrintScreen ScrollLock Pause Insert Home PageUp Delete "
                   "End PageDown ArrowRight ArrowLeft ArrowDown ArrowUp "
                   "NumLock NumpadDivide NumpadMultiply NumpadSubtract "
                   "NumpadAdd NumpadEnter"),
            (0x63, "NumpadDecimal IntlBackslash ContextMenu"),
            (0x67, "NumpadEqual"),
            (0x75, "Help"),
            (0x87, "IntlRo KanaMode IntlYen Convert NonConvert"),
            (0xE0, "ControlLeft ShiftLeft AltLeft MetaLeft ControlRight "
                   "ShiftRight AltRight MetaRight")):
        ids |= {name: first + i for i, name in enumerate(names.split())}
    return ids


KEY_IDS = key_ids()

# The bytes of the keys that type no character, by KeyboardEvent.key:
# DEVICES.md section 1.5, and the MEGA65's others (doc/SYSTEM.md). Pause is
# RUN/STOP, whose place it has.
KEY_BYTES = {
    "Enter": b"\r", "Backspace": b"\x7f", "Delete": b"\x7f", "Tab": b"\t",
    "Escape": b"\x1b", "Pause": b"\x03",
    "ArrowUp": b"\x1b[A", "ArrowDown": b"\x1b[B", "ArrowRight": b"\x1b[C",
    "ArrowLeft": b"\x1b[D", "Home": b"\x1b[H", "PageUp": b"\x1b[5~",
    "PageDown": b"\x1b[6~",
    "F1": b"\x1bOP", "F2": b"\x1bOQ", "F3": b"\x1bOR", "F4": b"\x1bOS",
    "F5": b"\x1b[15~", "F6": b"\x1b[17~", "F7": b"\x1b[18~",
    "F8": b"\x1b[19~", "F9": b"\x1b[20~", "F10": b"\x1b[21~",
    "F11": b"\x1b[23~", "F12": b"\x1b[24~",
}


def key_bytes(key: str, ctrl: bool, alt: bool, meta: bool) -> bytes:
    """The console bytes of a key that is pressed or repeats, by its
    KeyboardEvent.key and the modifiers. CTRL with ALT is AltGr, which
    types the characters of many keyboards. CTRL with a letter of ASCII
    is its control character, and with any other key nothing: the letter
    itself is tested, as the capital of one such as ß is two characters."""
    if meta:
        return b""          # a shortcut of the PC
    if len(key) != 1:
        return KEY_BYTES.get(key, b"")
    if ctrl and not alt:
        return (bytes([ord(key) & 0x1F])
                if key.isascii() and key.isalpha() else b"")
    return text_bytes(key)


def text_bytes(text: str) -> bytes:
    """Typed text as console bytes: printable ASCII, the characters of ISO
    8859-1 from 0xA0, a byte each, as the boards' keyboards give them and
    BASIC and the font take them, and CR for the end of a line. A letter
    that comes with its accent apart, as two characters, is joined first.
    The other characters give nothing."""
    text = unicodedata.normalize("NFC", text)
    text = text.replace("\r\n", "\r").replace("\n", "\r")
    return bytes(ord(c) for c in text
                 if " " <= c <= "~" or "\xa0" <= c <= "\xff" or c == "\r")


def update(records: Records) -> bytes:
    """The words that changed, as the page takes them: for each run its
    address, its number of words, and the words, all in 32 bits, the low
    byte first."""
    words: list[int] = []
    for addr, run in records:
        words += [addr, len(run), *run]
    return struct.pack(f"<{len(words)}I", *words)


class Page:
    """A browser's page on its WebSocket. A thread of its own sends, so
    that a slow browser does not hold up the link."""

    def __init__(self, sock: socket.socket) -> None:
        self.sock = sock
        self.visible = True
        self.in_flight = 0      # updates that the page has not answered
        self.out: queue.SimpleQueue[bytes | None] = queue.SimpleQueue()
        self.sender = threading.Thread(target=self._send, daemon=True)
        self.sender.start()

    def _send(self) -> None:
        try:
            while (data := self.out.get()) is not None:
                self.sock.sendall(data)
        except OSError:
            pass
        try:
            # Ends the read of the thread that serves the connection
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass

    def send_update(self, records: Records) -> None:
        self.in_flight += 1
        self.out.put(websock.frame(websock.BINARY, update(records)))

    def send(self, message: dict[str, Any]) -> None:
        self.out.put(websock.frame(websock.TEXT,
                                   json.dumps(message).encode()))

    def close(self, code: int) -> None:
        """Sends a close with the code, and ends the connection."""
        self.out.put(websock.frame(websock.CLOSE, struct.pack(">H", code)))
        self.out.put(None)


# What a page's thread tells the bridge: a page that has connected, None,
# or its message, or False when it is gone
Event = tuple[Page, dict[str, Any] | None | bool]


class Server(socketserver.ThreadingTCPServer):
    """Serves the page, each connection in a thread of its own, and queues
    the events of the WebSockets for the bridge, which wakes up on the
    socket wake."""

    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, where: tuple[str, int]) -> None:
        self.events: queue.SimpleQueue[Event] = queue.SimpleQueue()
        self.wake, self._waker = socket.socketpair()
        self.wake.setblocking(False)
        self._waker.setblocking(False)
        self.name = where[0]
        super().__init__(where, Handler)

    def event(self, page: Page, message: dict[str, Any] | None | bool) -> None:
        self.events.put((page, message))
        try:
            self._waker.send(b"!")
        except BlockingIOError:
            pass                # it has many to wake up on already

    def take_events(self) -> list[Event]:
        try:
            while self.wake.recv(4096):
                pass
        except BlockingIOError:
            pass
        events = []
        while not self.events.empty():
            events.append(self.events.get())
        return events

    def handle_error(self, request: Any, client_address: Any) -> None:
        """A browser that goes away in the middle of a request."""
        if not isinstance(sys.exc_info()[1], OSError):
            super().handle_error(request, client_address)


class Handler(BaseHTTPRequestHandler):
    """The files of the page, and its WebSocket."""

    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True

    def log_message(self, format: str, *args: Any) -> None:
        pass

    def do_GET(self) -> None:
        path = self.path.partition("?")[0]
        if path == SOCKET_PATH:
            self.serve_socket()
            return
        if path not in FILES:
            self.send_error(404)
            return
        name, kind = FILES[path]
        with open(os.path.join(PAGE_DIR, name), "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        # No other website may show the page inside its own, and so have
        # the user's keys typed into it
        self.send_header("Content-Security-Policy", "frame-ancestors 'none'")
        self.end_headers()
        self.wfile.write(data)

    def serve_socket(self) -> None:
        """The handshake, and then the messages until the end."""
        server = cast(Server, self.server)
        key = self.headers.get("Sec-WebSocket-Key")
        self.close_connection = True
        if not websock.origin_ok(self.headers.get("Origin"),
                                 self.headers.get("Host"), server.name):
            self.send_error(403, "Not the page of nicemon.py view")
            return
        if (self.headers.get("Upgrade", "").lower() != "websocket" or
                self.headers.get("Sec-WebSocket-Version") != "13" or not key):
            self.send_error(400, "Not a WebSocket")
            return
        self.send_response(101)
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", websock.accept_key(key))
        self.end_headers()
        page = Page(self.connection)
        server.event(page, None)
        try:
            while self.message(server, page):
                pass
        except (EOFError, OSError):
            pass
        except (websock.ProtocolError, ValueError):
            page.close(websock.PROTOCOL_ERROR)
            page.sender.join(1.0)
        finally:
            page.out.put(None)
            server.event(page, False)

    def message(self, server: Server, page: Page) -> bool:
        """Takes one message. Returns False after a close."""
        opcode, data = websock.read_message(self.rfile, True, MAX_MESSAGE)
        if opcode == websock.CLOSE:
            page.out.put(websock.frame(websock.CLOSE, data[:2]))
            page.out.put(None)
            page.sender.join(1.0)
            return False
        if opcode == websock.PING:
            page.out.put(websock.frame(websock.PONG, data))
        elif opcode == websock.TEXT:
            message = json.loads(data)
            if not isinstance(message, dict):
                raise ValueError("not an object")
            server.event(page, message)
        return True


class Keys:
    """The keys that the host holds, and the presses and releases that are
    not written yet."""

    def __init__(self, link: Link) -> None:
        self.link = link
        with paused(link) as pause:
            # Without the signature, the words may be the program's RAM
            self.there = link.read_word(KEYS_SIGNATURE) == KEYS_MAGIC
            if self.there:
                link.write(KEYS, [0] * 8)
        self.start_pause = pause.seconds
        self.held = 0                   # a bit for each ID
        self.events: deque[tuple[int, bool]] = deque()

    def press(self, key: int, down: bool) -> None:
        if self.there:
            self.events.append((key, down))

    def release(self) -> None:
        """Releases every key, after the presses that wait."""
        self.events.extend((key, False) for key in range(256)
                           if self.held >> key & 1 or
                           (key, True) in self.events)

    def write(self) -> float:
        """Writes the next changes, each key at most once, so that a press
        and its release that came together both show. Returns how long the
        core was paused."""
        held = self.held
        done: set[int] = set()
        while self.events and self.events[0][0] not in done:
            key, down = self.events.popleft()
            if bool(held >> key & 1) != down:
                held ^= 1 << key
                done.add(key)
        if held == self.held:
            return 0.0
        with paused(self.link) as pause:
            self.link.write(KEYS, [held >> 32 * i & 0xFFFFFFFF
                                   for i in range(8)])
        self.held = held
        return pause.seconds

    def end(self) -> None:
        """Releases every key at the end of the bridge."""
        if self.held:
            with paused(self.link):
                self.link.write(KEYS, [0] * 8)
            self.held = 0


class Bridge:
    """The loop between the link and the page. It alone uses the link."""

    def __init__(self, link: Link, server: Server, share: float,
                 typed: bytes = b"") -> None:
        self.link = link
        self.server = server
        self.share = share / 100
        # The serial port is slow, so a visit there reads less
        slow = isinstance(link.transport, (Serial, Cosim))
        self.source = LinkSource(link, CHUNK if slow else VISIT_WORDS)
        self.typed = typed              # for the program's input
        self.full_until = 0.0           # its input buffer was full
        self.page: Page | None = None
        self.due = 0.0                  # the next visit
        self.state = ""
        self.overflows = link.overflows
        self.begin = self.status_at = time.monotonic()
        self.keys = Keys(link)
        # How long the core was paused, in all and since the last status,
        # and the pictures since then
        self.paused = self.paused_now = self.keys.start_pause
        self.pictures = 0.0

    def run(self) -> None:
        while True:
            wait = self.wait_time()
            self.output()
            line = self.link.fileno()
            ready, _, _ = select.select([line, self.server.wake.fileno()],
                                        [], [], wait)
            if line in ready:
                self.link.poll()
            for page, message in self.server.take_events():
                self.event(page, message)
            self.spend(self.keys.write())
            self.type()
            now = time.monotonic()
            if self.watched() and now >= self.due:
                self.visit(now)
            if self.page and now - self.status_at >= STATUS_TIME:
                self.status(now)

    def watched(self) -> bool:
        """Whether a page shows the screen, and takes more of it."""
        return (self.page is not None and self.page.visible and
                self.page.in_flight < IN_FLIGHT)

    def wait_time(self) -> float | None:
        """How long the loop may wait for the link or the page."""
        at = []
        if self.keys.events:
            return 0.0
        if self.typed:
            at.append(self.full_until)
        if self.watched():
            at.append(self.due)
        if self.page:
            at.append(self.status_at + STATUS_TIME)
        return max(0.0, min(at) - time.monotonic()) if at else None

    def output(self) -> None:
        """What the program printed, to stdout."""
        data = self.link.take_console()
        if data:
            sys.stdout.buffer.write(data)
            sys.stdout.buffer.flush()
        if self.link.overflows > self.overflows:
            self.overflows = self.link.overflows
            cli.warn("the program's input buffer overflowed")

    def spend(self, seconds: float) -> None:
        """Counts a pause, and puts the next visit off for it."""
        self.paused += seconds
        self.paused_now += seconds
        self.due += seconds / self.share

    def visit(self, now: float) -> None:
        """Reads a part of the screen, and sends the page what changed."""
        assert self.page is not None
        pause, part = self.source.visit()
        shortest = PICTURE_TIME if pause.here else PICTURE_TIME_STOPPED
        self.due = now
        self.spend(pause.seconds)
        self.due = max(self.due, now + part * shortest)
        self.pictures += part
        self.state = ("held" if pause.ctl & HOLD else
                      "halted" if pause.ctl & HALTED else
                      "paused" if pause.ctl & PAUSE else "running")
        records = self.source.changes()
        if records:
            self.page.send_update(records)

    def status(self, now: float) -> None:
        """Tells the page the state of the core, the share of the time that
        it was paused, and the pictures a second."""
        assert self.page is not None
        seconds = now - self.status_at
        if self.page.visible:
            self.page.send({"type": "status", "core": self.state,
                            "paused": 100 * self.paused_now / seconds,
                            "pictures": self.pictures / seconds,
                            "keys": self.keys.there})
        self.status_at = now
        self.paused_now = self.pictures = 0.0

    def type(self) -> None:
        """Sends the console bytes that wait, as far as the program's input
        buffer has room for them."""
        if self.typed and time.monotonic() >= self.full_until:
            self.typed = self.link.send_console(self.typed, timeout=0)
            self.full_until = time.monotonic() + FULL_RETRY

    def event(self, page: Page, message: dict[str, Any] | None | bool) -> None:
        """What a page did."""
        if message is None:
            if self.page is not None:
                self.page.close(websock.TAKEN_OVER)
                self.keys.release()
            self.page = page
            self.watch()
        elif page is not self.page:
            return              # an old page
        elif isinstance(message, bool):
            self.page = None
            self.keys.release()
        else:
            self.message(page, message)

    def watch(self) -> None:
        """A page starts to show the screen."""
        self.source.restart()
        self.due = self.status_at = time.monotonic()
        self.paused_now = self.pictures = 0.0

    def message(self, page: Page, message: dict[str, Any]) -> None:
        """A message of the page: an update taken, the page hidden or
        shown, a key down or up, text typed in another way, or the focus
        lost."""
        kind = message.get("type")
        if kind == "taken":
            page.in_flight = max(0, page.in_flight - 1)
        elif kind == "visible":
            visible = bool(message.get("visible"))
            if visible and not page.visible:
                self.watch()
            page.visible = visible
        elif kind == "key":
            key = KEY_IDS.get(str(message.get("code")))
            down = bool(message.get("down"))
            if key is not None:
                self.keys.press(key, down)
            if down:
                self.add_typed(key_bytes(str(message.get("key", "")),
                                         bool(message.get("ctrl")),
                                         bool(message.get("alt")),
                                         bool(message.get("meta"))))
        elif kind == "text":
            self.add_typed(text_bytes(str(message.get("text", ""))))
        elif kind == "release":
            self.keys.release()

    def add_typed(self, data: bytes) -> None:
        if len(self.typed) + len(data) <= MAX_TYPED:
            self.typed += data

    def end(self) -> None:
        """Releases the keys, and tells the page."""
        if self.page is not None:
            self.page.close(websock.GOING_AWAY)
            self.page.sender.join(0.5)
        try:
            self.keys.end()
        except (LinkError, OSError) as e:
            cli.warn(f"the keys that the page held stay held: {e}")
        share = 100 * self.paused / (time.monotonic() - self.begin)
        cli.note(f"the core was paused for {share:.1f}% of the time")


class Stopped(Exception):
    """SIGTERM, which stops the bridge as Ctrl-C does, but exits 0."""


def stop(signum: int, frame: FrameType | None) -> None:
    raise Stopped()


def share_type(text: str) -> float:
    try:
        share = float(text)
    except ValueError:
        share = 0.0
    if not 0.1 <= share <= 90:
        raise argparse.ArgumentTypeError(f"{text} is not 0.1 to 90 percent")
    return share


DESCRIPTION = ("Show the board's screen in a web browser, and type on the "
               "board from there.")


def add_options(parser: argparse.ArgumentParser) -> None:
    """The options of nicemon.py view."""
    add_arguments(parser)
    parser.add_argument("--share", type=share_type, metavar="PERCENT",
                        help="how much of the time the core may be paused "
                        f"for the picture (default {SHARE:g}, or "
                        f"{SHARE_SERIAL:g} with --port or --cosim); more "
                        "gives more pictures a second")
    parser.add_argument("--listen", default=f"127.0.0.1:{VIEW_PORT}",
                        type=cli.listen_type("127.0.0.1"),
                        metavar="[HOST:]PORT",
                        help="where the page is served (default "
                        "%(default)s; port 0 picks a free one); it has no "
                        "password, so another address only in a network you "
                        "trust")
    add_monitor_arguments(parser)
    parser.add_argument("file", nargs="?",
                        help="a program to load and start first, as "
                        "nicemon.py load takes it")


def command(parser: argparse.ArgumentParser, args: argparse.Namespace) -> None:
    """nicemon.py view, on the options of add_options."""
    if not args.file and (args.monitor or args.bas or args.rom):
        parser.error("--monitor, --bas, and --rom need a FILE")
    words, typed = program_words(parser, args) if args.file else ([], b"")
    under = args.monitor or args.bas
    in_rom = under and not args.rom
    try:
        server = Server(args.listen)
    except OSError as e:
        cli.fail(f"{args.listen[0]}:{args.listen[1]}: {e.strerror or e}; "
                 f"--listen PORT names another port")
    link = QuickLink(open_link(args))
    interrupted = False
    bridge = None
    try:
        signal.signal(signal.SIGTERM, stop)
        if args.file:
            refuse_rom_on_board(link, args.rom)
            load_words(link, words, rom=in_rom, monitor=under)
            start(link, rom=in_rom)
            cli.note(f"loaded and started {args.file}")
        serial = args.port is not None or args.cosim is not None
        bridge = Bridge(link, server,
                        args.share or (SHARE_SERIAL if serial else SHARE),
                        typed)
        if not bridge.keys.there:
            cli.warn("this core does not show programs which keys are held "
                     "down; the keys only type")
        threading.Thread(target=server.serve_forever, daemon=True).start()
        host, port = args.listen[0], server.server_address[1]
        if host in ("127.0.0.1", "0.0.0.0"):
            host = "localhost"
        cli.note(f"open http://{host}:{port} in a browser; Ctrl-C ends this")
        bridge.run()
    except KeyboardInterrupt:
        interrupted = True
        print(file=sys.stderr)
    except Stopped:
        pass
    except LinkError as e:
        cli.fail(str(e))
    finally:
        if bridge is not None:
            bridge.end()
        link.close()
    if interrupted:
        cli.note("interrupted")
        sys.exit(cli.EXIT_INTERRUPT)
