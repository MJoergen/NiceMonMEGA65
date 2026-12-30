#!/usr/bin/env python3
"""Check the weather display, examples_c/weather.c, and its BASIC version,
examples_basic/weather.bas, without a board (issue #128).

It runs the monitor of the tests with examples_c/build/weather.bin in
niceemu, with --eth-udp and --eth-peer, whose frames go to
lib/tcppeer.py, the host 10.0.0.2, which serves HTTP on port 80 with
an answer of examples_c/test/ (the answers of the host's test,
weather_test.c). The card in slot 0 has NICE/WEATHER.CFG with the server
10.0.0.2, so no DNS server is needed, and BASIC's IP "10.0.0.9" gives
the address. Each case runs to a step limit, then reads the screen's
words with --dump, as --screen shows no code above 0x7E, and checks its
rows, and the request that the peer got. It checks first that the program fits
in the Nexys4DDR's memory. The case without a DHCP server runs with
--step-time, as it waits for a timeout, and not for the peer (issue #220).

Then it runs weather.bas the same way, with WEATHER.BAS on the card
instead, and the monitor of the tests alone: the keys load the program,
type its line of the server, 10.0.0.2, and RUN it. The screen is that
of weather.c, but for the row of the keys and the settings, which the
program's lines hold, and the texts of the errors, which are BASIC's
DS$. Its news come
from a server of TLS of lib/tlspeer.py on port 443, with a feed of RSS
made up in the form of the BBC's, and with the ROM of the tests without
its TLS image, build/rom_test_32k.bin, which has no TLS. The headlines
scroll by in sprites, so that case dumps the sprites' words and the
character ROM too, and reads the text of the ticker back from them.

It prints a line for each check, and the screen of a run at its first check
that fails, and last how many passed, and exits with status 1 when one
fails. niceemu must be built, with make -C nice_cpu/emulator build, and so
must the program, with make -C examples_c, and the ROMs of the tests, with
make build/rom_test.bin build/rom_test_32k.bin.
mkfs.fat and mtools make the card. The news need Python's cryptography,
for the certificates of lib/tlspeer.py.
"""

import os
import re
import subprocess
import sys
import tempfile
import threading
from typing import Callable, Dict, List, Optional

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tcppeer import Conn, Peer, Script  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
MONITOR = os.path.join(REPO, "build", "rom_test.bin")
MONITOR_32K = os.path.join(REPO, "build", "rom_test_32k.bin")
PROGRAM = os.path.join(REPO, "examples_c", "build", "weather.bin")
BASIC = os.path.join(REPO, "examples_basic", "weather.bas")
ANSWERS = os.path.join(REPO, "examples_c", "test")
SCREEN = 0xFFFF0000
ROWS = 32  # the screen's, as nice.h's NICE_SCREEN_ROWS
FONT_RAM = 0xFFFE0000
CHAR_ROM = 0xFFFE2000  # right after the font RAM
FONT_WORDS = 256 * 32  # of each
FONT_BASE = 0xFFFFFF86  # 0 shows the character ROM
# The steps of a case: about 3 seconds of the host, far more than a fetch
# from the peer takes, and less than the 60 s before a fetch again. The
# host's speed sets how long they last, so a case that waits for a timeout
# of the ROM runs with --step-time instead, where both clocks are the steps.
STEPS = 100_000_000
# The steps of the case without a DHCP server, with --step-time: its error
# is there after about 20 million, 8 million of them DHCP's timeout, and the
# fetch again, 60 million later, clears it. The countdown redraws the row
# once a second, a million steps, so the limit is half of one away from the
# redraws, or the dump may catch the row half drawn
DHCP_STEPS = 40_500_000
# The codes of weather_parse.h's glyphs, those of the character ROM, are
# the low byte of their code points, U+2580 to U+258F and U+2190 to U+2199

REQUEST = ("GET /Copenhagen?format=%l|%C|%t|%w|%h&m&M HTTP/1.0\r\nHost: 10.0.0.2\r\n"
           "User-Agent: NiceMon/V9.9\r\nConnection: close\r\n\r\n").encode()

passed = 0
failed = 0
last: Optional["Run"] = None  # the run whose screen a failed check prints, once


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed, last
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail}"))
    if ok:
        passed += 1
        return
    failed += 1
    if last is not None:
        print("  The screen at the end of the run, its rows that are not blank:")
        for n, row in enumerate(last.rows):
            if row:
                print(f"  {n:2}: {row}")
        last = None


class Http(Script):
    """A server of HTTP/1.0: the answer once the request's headers are in,
    then its FIN."""

    def __init__(self, answer: bytes) -> None:
        self.answer = answer
        self.request = b""

    def on_data(self, c: Conn, data: bytes) -> None:
        self.request += data
        if b"\r\n\r\n" in self.request and not c.fin_queued:
            c.send(self.answer)
            c.close()


def card(tmp: str, cfg: Optional[str], basic: bool = False, root: Optional[str] = None) -> str:
    """A card of FAT32 with the folder NICE, and WEATHER.CFG in it when cfg
    is not None, WEATHER.BAS when basic is set, and the root of TLS, a
    DER file, as ROOTS/TEST.DER when root is not None."""
    img = os.path.join(tmp, "card.img")
    if os.path.exists(img):
        os.remove(img)
    with open(img, "wb") as f:
        f.truncate(64 * 1024 * 1024)
    quiet = {"check": True, "stdout": subprocess.DEVNULL, "stderr": subprocess.PIPE}
    subprocess.run(["mkfs.fat", "-F", "32", "-s", "1", img], **quiet)  # type: ignore[call-overload]
    subprocess.run(["mmd", "-i", img, "::NICE"], **quiet)  # type: ignore[call-overload]
    if cfg is not None:
        src = os.path.join(tmp, "weather.cfg")
        with open(src, "w") as f:
            f.write(cfg)
        subprocess.run(["mcopy", "-i", img, src, "::NICE/WEATHER.CFG"],
                       **quiet)  # type: ignore[call-overload]
    if basic:
        subprocess.run(["mcopy", "-i", img, BASIC, "::NICE/WEATHER.BAS"],
                       **quiet)  # type: ignore[call-overload]
    if root is not None:
        from lib.tlspeer import root_card
        root_card(img, root)
    return img


class Run:
    """A run of the program: the screen's rows as text, where the glyphs of
    weather_parse.h are the arrows and the blocks, the
    output of niceemu, and the peer. With basic, the monitor of the tests
    runs alone, with weather.bas on the card."""

    def __init__(self, tmp: str, keys: str, cfg: Optional[str], answer: Optional[bytes],
                 steps: int = STEPS, basic: bool = False,
                 opts: Optional[List[str]] = None,
                 news: Optional[Callable[[], Script]] = None, rom: str = MONITOR,
                 root: Optional[str] = None) -> None:
        self.peer = Peer()
        self.script: Optional[Http] = None
        if answer is not None:
            script = Http(answer)
            self.script = script
            self.peer.listen(80, lambda: script)
        if news is not None:
            self.peer.listen(443, news)
        self.peer.emu_port = free_port()
        thread = threading.Thread(target=self.peer.run, daemon=True)
        thread.start()
        image = os.path.join(tmp, "weather.full.bin")
        with open(image, "w") as f:
            f.write(open(rom).read() + ("" if basic else open(PROGRAM).read()))
        inp = os.path.join(tmp, "input")
        with open(inp, "w") as f:
            f.write(keys)
        cmd = [NICEEMU, "-i", inp, "-n", str(steps), "-d", f"{SCREEN:#x}:{80 * ROWS}",
               "-d", f"{FONT_BASE:#x}:1", "-d", f"{FONT_RAM:#x}:{2 * FONT_WORDS}",
               "--sd0", card(tmp, cfg, basic, root), "--eth-udp", f"127.0.0.1:{self.peer.emu_port}",
               "--eth-peer", f"127.0.0.1:{self.peer.port}"] + (opts or []) + [image]
        try:
            res = subprocess.run(cmd, capture_output=True, timeout=120)
            self.out = res.stdout.decode("latin-1").replace("\r", "")
        except subprocess.TimeoutExpired as e:
            self.out = (e.stdout or b"").decode("latin-1").replace("\r", "")
        self.peer.stop = True
        thread.join()
        words: Dict[int, int] = {}
        for m in re.finditer(r"^([0-9A-Fa-f]{8}):((?: [0-9A-Fa-f]{8})+)", self.out, re.M):
            a = int(m[1], 16)
            for k, w in enumerate(m[2].split()):
                words[a + k] = int(w, 16)
        self.mem = words
        self.words = [words.get(SCREEN + i, 0) for i in range(80 * ROWS)]
        self.font_base = words.get(FONT_BASE, -1)
        self.rows = ["".join(char(w) for w in self.words[80 * r:80 * r + 80]).rstrip()
                     for r in range(ROWS)]
        global last
        last = self

    def row(self, r: int) -> str:
        return self.rows[r].strip()

    def color(self, r: int, text: str) -> int:
        """The color of the first character of text in row r, bits 31..8."""
        i = self.rows[r].find(text)
        return self.words[80 * r + i] >> 8 if i >= 0 else -1


# The rows of dots of the large clock's digits, 5 cells of 2 dots by 14, from
# the DATA of weather.bas, whose lines 610 to 655 are 0 to 9
DIGITS = [[int(v, 16) for v in line.split("DATA")[1].split(",")]
          for line in open(BASIC) if re.match(r" 6[1-5][05] DATA", line)]


def big_clock(r: Run) -> str:
    """The time that the large clock shows, read back from the pixels of its
    characters in the font RAM, and ? for a digit or a colon that is not one
    of DIGITS or two squares, each dot 8 by 8 pixels."""
    def pixels(col: int, cells: int) -> List[int]:
        return [sum(r.mem.get(FONT_RAM + 32 * (r.words[80 * (ROW_CLOCK + y // 32) + col + x] & 0xFF)
                              + y % 32, 0) << 16 * (cells - 1 - x) for x in range(cells))
                for y in range(128)]

    def drawn(rows: List[int], dots: int) -> List[int]:
        wide = [sum(0xFF << 8 * x for x in range(dots) if row >> x & 1) for row in rows]
        return [w for w in wide + [0, 0] for _ in range(8)]

    digits = [drawn(d, 10) for d in DIGITS]
    text = ""
    col = 20
    for i in range(6):
        p = pixels(col, 5)
        text += str(digits.index(p)) if p in digits else "?"
        col += 6
        if i in (1, 3):
            text += ":" if pixels(col, 1) == drawn([0, 0, 0, 0, 3, 3, 0, 0, 3, 3, 0, 0, 0, 0],
                                                   2) else "?"
            col += 2
    return text


def own_font(name: str, r: Run) -> None:
    """The font RAM is shown, with the ROM's glyphs but for the codes 1 to 31,
    which are blank in the ROM and hold the cells of the clock."""
    check(f"{name}: the font RAM is shown, with the ROM's characters",
          r.font_base == FONT_RAM
          and all(r.mem.get(FONT_RAM + i, -1) == r.mem.get(CHAR_ROM + i, -2)
                  for i in range(FONT_WORDS) if not 32 <= i < 32 * 32), f"{r.font_base:#x}")


def warm(name: str, r: Run) -> None:
    """Every color seen on the screen has little blue, and none looks green."""
    shades = {w >> 20 for w in r.words}
    shades |= {w >> 8 & 0xFFF for w in r.words if w & 0xFF not in (0, 32)}
    check(f"{name}, ok.http: no color with much blue, and none more green than red",
          all(c & 15 <= 9 and c & 15 <= c >> 8 >= c >> 4 & 15 for c in shades),
          repr([hex(c) for c in sorted(shades)]))


def char(w: int) -> str:
    c = w & 0xFF
    if 0x80 <= c < 0x90:
        return chr(0x2500 + c)
    if 0x90 <= c < 0x9A:
        return chr(0x2100 + c)
    if c < 0x20 or 0x7F <= c < 0xA0:
        return " "
    return chr(c)


def free_port() -> int:
    import socket
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        port: int = s.getsockname()[1]
        return port


def answer(name: str) -> bytes:
    with open(os.path.join(ANSWERS, name), "rb") as f:
        return f.read()


# The redirects of the tests, redirect.http with other addresses: one that
# the monitor's client does not follow, and one to the peer's port 443
NOT_FOLLOWED = answer("redirect.http").replace(b"https://", b"ftp://")
FOLLOWED = answer("redirect.http").replace(b"wttr.in/", b"10.0.0.2/")

CFG = "# the peer of the test\nplace Copenhagen\nserver 10.0.0.2\nunits m\n"
KEYS = 'IP "10.0.0.9"\rSYS 0x40000\r'
ROW_CLOCK, ROW_DATE, ROW_PLACE, ROW_COND, ROW_VALUES = 3, 8, 11, 13, 15
ROW_STATUS, ROW_ERROR, ROW_CFG, ROW_KEYS = 18, 19, 21, ROWS - 1
C_ERR = 0x000F42


def again(r: Run, text: str) -> bool:
    """Whether the error row is text and the seconds to the next fetch, which
    count down in the host's time."""
    return re.fullmatch(re.escape(text) + r", again in [1-6]?\d s", r.row(ROW_ERROR)) is not None


def size() -> None:
    """The program and its wasm memory must end below the variables of
    the Nexys4DDR, the top 8K words of its 64K from 0x40000, the
    monitor's and BASIC's, with room for the stack under them
    (doc/PROGRAMMING.md, "The memory")."""
    end = max(int(line.split()[0], 16) for line in open(PROGRAM) if line.strip())
    check(f"the program ends at {end:#07x}, 1K words below 0x4E000 for the Nexys4DDR",
          end < 0x4E000 - 1024)


def cases(tmp: str) -> None:
    # The font RAM is shown at the start, as a POKE of the font base leaves it
    r = Run(tmp, f'POKE {FONT_BASE:#x}, {FONT_RAM:#x}\r' + KEYS, CFG, answer("ok.http"))
    script = r.script
    assert script is not None
    check("ok.http: the request, with the place, the units, and the server as Host",
          script.request == REQUEST, repr(script.request))
    own_font("ok.http", r)
    check("ok.http: the bar shows the IP address", r.rows[0].endswith("IP 10.0.0.9"), r.rows[0])
    check("ok.http: the place", r.row(ROW_PLACE) == "Copenhagen", r.row(ROW_PLACE))
    check("ok.http: the condition", r.row(ROW_COND) == "Patchy rain nearby", r.row(ROW_COND))
    want = "Temperature +8°C    Wind →5m/s    Humidity 77%"
    check("ok.http: the values, with the degree sign and the arrow of the ROM",
          r.row(ROW_VALUES) == want, r.row(ROW_VALUES))
    check("ok.http: the status", r.row(ROW_STATUS) == "Fetched less than a minute ago",
          r.row(ROW_STATUS))
    check("ok.http: no error", r.row(ROW_ERROR) == "", r.row(ROW_ERROR))
    warm("weather.bin", r)
    check("ok.http: the keys", r.row(ROW_KEYS) == "R fetch now    Q back to the monitor",
          r.row(ROW_KEYS))
    check("ok.http: the large clock shows a time, in glyphs of the font RAM",
          re.fullmatch(r"[0-2]\d:[0-5]\d:[0-5]\d", big_clock(r)) is not None, big_clock(r))
    check("ok.http: a date under it", re.fullmatch(
        r"(Sun|Mon|Tues|Wednes|Thurs|Fri|Satur)day \d{1,2} [A-Z][a-z]+ \d{4}",
        r.row(ROW_DATE)) is not None, r.row(ROW_DATE))

    r = Run(tmp, KEYS, CFG, NOT_FOLLOWED)
    want = "HTTP status 301 ftp://wttr.in/Copenhagen?format=%l|%C|%"
    check("a redirect to ftp://: the status and the Location, in red",
          again(r, want) and r.color(ROW_ERROR, "HTTP") == C_ERR, r.row(ROW_ERROR))
    check("a redirect to ftp://: no weather", r.row(ROW_STATUS) == "No weather yet",
          r.row(ROW_STATUS))

    for name in ("short.http", "cut.http"):
        r = Run(tmp, KEYS, CFG, answer(name))
        check(f"{name}: the answer cut short", again(r, "Error -76, the answer was cut short"),
              r.row(ROW_ERROR))
    r = Run(tmp, KEYS, CFG, answer("nohttp.http"))
    check("nohttp.http: not HTTP", again(r, "Error -75, the answer is not HTTP"),
          r.row(ROW_ERROR))

    r = Run(tmp, KEYS, CFG, answer("unknown.http"))
    want = "HTTP status 500 location not found: location not found"
    check("unknown.http: the status and the body's first line", again(r, want),
          r.row(ROW_ERROR))

    r = Run(tmp, KEYS, CFG, answer("fields.http"))
    want = "Not the weather: Sorry, we are running out of queries"
    check("fields.http: an answer of another format", again(r, want),
          r.row(ROW_ERROR))

    r = Run(tmp, KEYS, CFG, None)
    want = "Error -53, the server refused the connection"
    check("no server on port 80: the refusal", again(r, want), r.row(ROW_ERROR))

    r = Run(tmp, KEYS, CFG + "wind strong\n", answer("ok.http"))
    check("a line not understood is shown, and the rest is kept",
          r.row(ROW_CFG) == "WEATHER.CFG: line 5 is not understood"
          and r.row(ROW_PLACE) == "Copenhagen", f"{r.row(ROW_CFG)!r} {r.row(ROW_PLACE)!r}")

    # The program reads 1024 bytes of the file: here the line "place Oslo"
    # is cut after "place Os", and left out.
    r = Run(tmp, KEYS, CFG + "#" * (1015 - len(CFG)) + "\nplace Oslo\n", answer("ok.http"))
    script = r.script
    assert script is not None
    check("a file of more than 1024 bytes is said to be cut, and the cut line is left out",
          r.row(ROW_CFG) == "WEATHER.CFG: only its first 1024 bytes are read"
          and script.request == REQUEST, f"{r.row(ROW_CFG)!r} {script.request!r}")

    r = Run(tmp, KEYS, "#" * (1023 - len(CFG)) + "\n" + CFG, answer("ok.http"))
    script = r.script
    assert script is not None
    check("a file of 1024 bytes is read whole, to its last line",
          r.row(ROW_CFG) == "" and script.request == REQUEST,
          f"{r.row(ROW_CFG)!r} {script.request!r}")

    r = Run(tmp, "SYS 0x40000\rOsx\x7flo", None, None, steps=20_000_000)
    check("no WEATHER.CFG: the place is asked for, and typed with a DEL",
          "Type the place" in r.row(ROW_PLACE - 1) and r.row(ROW_PLACE + 1) == "Oslo_",
          f"{r.row(ROW_PLACE - 1)!r} {r.row(ROW_PLACE + 1)!r}")

    r = Run(tmp, "SYS 0x40000\r\x1bHALT\r", None, None)
    check("no WEATHER.CFG: ESC returns to the monitor", "Returned 00000000" in r.out,
          r.out[-400:])
    r = Run(tmp, KEYS + "qHALT\r", CFG, answer("ok.http"))
    check("Q returns to the monitor", "Returned 00000000" in r.out, r.out[-400:])

    # niceemu --no-font has plain memory for the character ROM, so no
    # blocks and arrows, as the core before V2.6
    r = Run(tmp, "SYS 0x40000\rHALT\r", None, None, opts=["--no-font"])
    check("no blocks in the character ROM: the core of V2.6 is asked for",
          "The weather needs the core of V2.6 or later\nReturned 00000001" in r.out,
          r.out[-400:])


# The keys that load weather.bas and point it to the peer, with the place
# of REQUEST, and with its own settings for the units
BAS_KEYS = ('IP "10.0.0.9"\rLOAD "WEATHER"\r90 PLACE$ = "Copenhagen"\r'
            '100 SERVER$ = "10.0.0.2": PORT = 80\r')
BAS_RUN = BAS_KEYS + "RUN\r"


def basic_cases(tmp: str) -> None:
    r = Run(tmp, BAS_RUN, None, answer("ok.http"), basic=True)
    script = r.script
    assert script is not None
    check("weather.bas, ok.http: the request of HTTP$, as weather.c's",
          script.request == REQUEST, repr(script.request))
    check("weather.bas, ok.http: the bar shows the IP address",
          r.rows[0].endswith("IP 10.0.0.9"), r.rows[0])
    check("weather.bas, ok.http: the place", r.row(ROW_PLACE) == "Copenhagen", r.row(ROW_PLACE))
    check("weather.bas, ok.http: the condition", r.row(ROW_COND) == "Patchy rain nearby",
          r.row(ROW_COND))
    want = "Temperature +8°C    Wind →5m/s    Humidity 77%"
    check("weather.bas, ok.http: the values, with the degree sign and the arrow of the ROM",
          r.row(ROW_VALUES) == want, r.row(ROW_VALUES))
    check("weather.bas, ok.http: the status",
          r.row(ROW_STATUS) == "Fetched less than a minute ago", r.row(ROW_STATUS))
    check("weather.bas, ok.http: no error", r.row(ROW_ERROR) == "", r.row(ROW_ERROR))
    own_font("weather.bas, ok.http", r)
    warm("weather.bas", r)
    check("weather.bas, ok.http: the keys",
          r.row(ROW_KEYS) == "R fetch now    Q back to BASIC", r.row(ROW_KEYS))
    check("weather.bas, ok.http: the large clock shows a time, in glyphs of the font RAM",
          re.fullmatch(r"[0-2]\d:[0-5]\d:[0-5]\d", big_clock(r)) is not None, big_clock(r))
    check("weather.bas, ok.http: a date under it", re.fullmatch(
        r"(Sun|Mon|Tues|Wednes|Thurs|Fri|Satur)day \d{1,2} [A-Z][a-z]+ \d{4}",
        r.row(ROW_DATE)) is not None, r.row(ROW_DATE))

    for name, want in (
            ("a redirect to ftp://",
             "HTTP status 301, ftp://wttr.in/Copenhagen?format=%l|%C|%t|%w|%h"),
            ("unknown.http", "HTTP status 500, location not found: location not found"),
            ("fields.http", "Not the weather: Sorry, we are running out of queries"),
            ("short.http", "The answer of the server was cut short"),
            ("cut.http", "The answer of the server was cut short"),
            ("nohttp.http", "Not an HTTP server")):
        r = Run(tmp, BAS_RUN, None, answer(name) if name.endswith(".http") else NOT_FOLLOWED,
                basic=True)
        check(f"weather.bas, {name}: the error, in red, and no weather",
              again(r, want) and r.color(ROW_ERROR, want[:4]) == C_ERR
              and r.row(ROW_STATUS) == "No weather yet",
              f"{r.row(ROW_ERROR)!r} {r.row(ROW_STATUS)!r}")

    # A body past a string's 255 characters is BASIC's String too long,
    # whose text comes from ERR$, not DS$
    r = Run(tmp, BAS_RUN, None, b"HTTP/1.0 200 OK\r\n\r\n" + b"x" * 300, basic=True)
    check("weather.bas, a body of 300 characters: String too long",
          again(r, "String too long"), r.row(ROW_ERROR))

    # A name with an IP address but no DNS server, as after IP: the
    # program types DHCP, which the peer, with no DHCP server, leaves
    # unanswered. DHCP gives up after 8 seconds, the steps' with --step-time,
    # so that the host's speed does not matter (#220)
    r = Run(tmp, BAS_KEYS + '100 SERVER$ = "wttr.in": PORT = 80\rRUN\r', None, None,
            steps=DHCP_STEPS, basic=True, opts=["--step-time"])
    check("weather.bas, no DNS server: DHCP, for one",
          again(r, "No answer from a DHCP server"), r.row(ROW_ERROR))

    r = Run(tmp, BAS_RUN, None, None, basic=True)
    want = "The server refused the connection"
    check("weather.bas, no server on port 80: the refusal", again(r, want), r.row(ROW_ERROR))

    for name, place, values in (
            ("lf.http", "Oslo", "Temperature -3°C    Wind ↖ 7km/h    Humidity 93%"),
            ("zurich.http", "Zürich", "Temperature +4°C    Wind ↙5km/h    Humidity 71%")):
        r = Run(tmp, BAS_RUN, None, answer(name), basic=True)
        check(f"weather.bas, {name}: the place and the values",
              r.row(ROW_PLACE) == place and r.row(ROW_VALUES) == values,
              f"{r.row(ROW_PLACE)!r} {r.row(ROW_VALUES)!r}")

    keys = (BAS_KEYS + '90 PLACE$ = "St. Z" + CHR$(252) + "rich/a~b" + CHR$(9) + "c"\r'
            '110 UNITS$ = "u"\r100 SERVER$ = "10.0.0.2": PORT = 8080\rRUN\r')
    r = Run(tmp, keys, None, answer("ok.http"), basic=True)
    check("weather.bas: the port 8080, where the peer, on 80, refuses",
          again(r, "The server refused the connection"), r.row(ROW_ERROR))
    r = Run(tmp, keys.replace("8080", "80"), None, answer("ok.http"), basic=True)
    script = r.script
    assert script is not None
    want_req = ("GET /St.%20Z%C3%BCrich%2Fa~b%09c?format=%l|%C|%t|%w|%h&u HTTP/1.0\r\n"
                "Host: 10.0.0.2\r\nUser-Agent: NiceMon/V9.9\r\n"
                "Connection: close\r\n\r\n").encode()
    check("weather.bas: a place with a blank, a slash, a u with umlaut, in UTF-8, and a "
          "TAB, as %09, and the units u, without &M", script.request == want_req,
          repr(script.request))

    r = Run(tmp, BAS_RUN + "qPRINT 42\rHALT\r", None, answer("ok.http"), basic=True)
    check("weather.bas: Q ends it, back to BASIC", re.search(
        r"PRINT 42\n42\nREADY\.", r.out) is not None, r.out[-400:])
    check("weather.bas: Q gives BASIC its color back", r.color(0, "READY.") == 0x000FFC,
          f"{r.color(0, 'READY.'):#x} {r.rows[:4]}")
    news_cases(tmp)


# A feed of RSS in the form of the BBC's, made up: the channel's title and
# its image's before the items, a title in CDATA with UTF-8's quotes and
# dash, one with entities, one with Latin-1, one too long for a row, and
# more items than the 9 kept
FEED_TITLES = [
    "<![CDATA[Ferry service to resume after the storm]]>",
    "<![CDATA[Minister\u2019s \u2018plan\u2019 \u2013 what we know]]>",
    "Fish &amp; chips prices rise &quot;sharply&quot;",
    "<![CDATA[Caf\u00e9 owners in Z\u00fcrich celebrate]]>",
    "<![CDATA[" + "A very long headline " * 6 + "]]>",
] + [f"<![CDATA[Headline number {n}]]>" for n in range(6, 12)]
FEED = ("HTTP/1.1 200 OK\r\nContent-Type: application/xml\r\n\r\n"
        '<?xml version="1.0" encoding="UTF-8"?><rss version="2.0"><channel>'
        "<title><![CDATA[Test News]]></title><image><title>Test News</title></image>"
        + "".join(f"<item><title>{t}</title><description><![CDATA[About it.]]>"
                  f"</description><link>https://example.com/{n}</link></item>\n"
                  for n, t in enumerate(FEED_TITLES))
        + "</channel></rss>\n").encode()
ROW_NEWS = 22
ROW_TICKER = ROW_NEWS + 2
SPRITES = 0xFFFD0000
PALETTES = 0xFFFD1000
BITMAPS = 0xFFFD4000
# The sprites' positions and control words, the palettes of the ticker's
# sprites, 2 to 23, and their bitmaps
TICKER_DUMPS = ["-d", f"{SPRITES:#x}:48", "-d", f"{PALETTES:#x}:384",
                "-d", f"{BITMAPS:#x}:3072"]
NEWS_SET = BAS_KEYS + '120 NEWS$ = "10.0.0.2": NPATH$ = "/news/rss.xml": NPORT = 443\r'
NEWS_KEYS = NEWS_SET + "RUN\r"
# The same, ended by HALT in the handler of the frames, line 5150, right
# after the ticker's 301st move, as a dump at any other time may catch the
# sprites half moved. The ticker has then gone on by 301 pixels, no multiple
# of 8, so 77 of its characters are whole inside the box, and not 78, and
# the handler has written 9 sprites anew. Line 490 draws the clock all the
# time, so that the handler mostly runs inside its procedures, whose LOCAL
# variables must not have the names of the ticker's. The steps are only the
# limit of a run whose ticker does not move.
TICKER_KEYS = (NEWS_SET + "125 TT = 0\r490 PROCCLOCK(T$)\r"
               "5150 PROCTMOVE: TT += 1: IF TT = 301 THEN HALT: ELSE RETURN\rRUN\r")
TICKER_STEPS = 10 * STEPS


def cell(rows: List[int]) -> int:
    """The 16 rows of 8 pixels of a character of the ticker, 4 bits a
    pixel, as one number of the pixels that are set."""
    n = 0
    for w in rows:
        for x in range(8):
            n = n << 1 | (1 if (w >> (28 - 4 * x)) & 15 else 0)
    return n


def glyph(r: Run, c: int) -> int:
    """Character c of the ROM as the ticker draws it: rows 1, 3, and so on
    of its 32, and of each row the pixels of the bits 14, 12, and so on."""
    n = 0
    for k in range(16):
        w = r.mem.get(CHAR_ROM + 32 * c + 2 * k + 1, 0)
        for x in range(8):
            n = n << 1 | (w >> (14 - 2 * x)) & 1
    return n


def ticker(r: Run, text: str) -> List[tuple[str, int]]:
    """The characters that the ticker's sprites show inside the box, from
    the left, each with the color of its pixels, read with the glyphs of
    the characters in text."""
    names = {glyph(r, ord(c)): c for c in sorted(set(text))}
    cells = []
    for s in range(2, 24):
        pos, ctl = r.mem.get(SPRITES + 2 * s, 0), r.mem.get(SPRITES + 2 * s + 1, 0)
        x = (pos & 0xFFFF) - ((pos & 0x8000) << 1)
        if not ctl >> 31 or pos >> 16 != 16 * ROW_TICKER:
            continue
        for j in range(4):
            if 8 <= x + 8 * j <= 624:
                words = [r.mem.get(BITMAPS + 128 * (ctl & 0x7F) + 4 * k + j, 0) for k in range(16)]
                color = max((w >> (4 * i)) & 15 for w in words for i in range(8))
                cells.append((x + 8 * j, names.get(cell(words), "?"), color))
    return [(c, k) for _, c, k in sorted(cells)]


def https_cases(tmp: str) -> None:
    """The weather over TLS, from a server of tlspeer.py on port 443: after
    a redirect from port 80, as a server that moves to https:// sends, for
    both programs, and with https:// in the settings of weather.c, and on
    the ROM without the TLS image (issue #247)."""
    from lib.tlspeer import Http as TlsHttp, Tls, make_certs, server_context
    certs = make_certs(tmp, "weather.test")
    ctx = server_context(certs["leaf.pem"], certs["key.pem"])
    path = REQUEST.split()[1].decode()
    # redirect.http's Location has no units
    pages = {path: answer("ok.http"), path.replace("&m&M", ""): answer("ok.http")}
    want = "Temperature +8°C    Wind →5m/s    Humidity 77%"
    for name, keys, cfg, basic in (("weather.c", KEYS, CFG, False),
                                   ("weather.bas", BAS_RUN, None, True)):
        r = Run(tmp, keys, cfg, FOLLOWED, basic=basic, root=certs["root.der"],
                news=lambda: Tls(ctx, TlsHttp(pages, [])))
        check(f"{name}: a redirect to https:// is followed", r.row(ROW_VALUES) == want,
              f"{r.row(ROW_VALUES)!r} {r.row(ROW_ERROR)!r}")
    https = CFG.replace("server ", "server https://")
    requests: List[bytes] = []
    r = Run(tmp, KEYS, https, None, root=certs["root.der"],
            news=lambda: Tls(ctx, TlsHttp(pages, requests)))
    check("weather.c: a server with https:// in the settings",
          r.row(ROW_VALUES) == want and requests == [REQUEST],
          f"{r.row(ROW_VALUES)!r} {r.row(ROW_ERROR)!r} {requests!r}")
    r = Run(tmp, KEYS, https, None, news=lambda: Tls(ctx, TlsHttp(pages, [])))
    check("weather.c: https:// with no root of the server's on the card",
          again(r, "Error -64, no trusted root, for https://"), r.row(ROW_ERROR))
    r = Run(tmp, KEYS, https, None, rom=MONITOR_32K)
    check("weather.c: https:// without the TLS image",
          again(r, "Error -58, no TLS on this board, for https://"), r.row(ROW_ERROR))
    r = Run(tmp, KEYS, CFG, answer("ok.http"), rom=MONITOR_32K)
    check("weather.c: http:// without the TLS image", r.row(ROW_VALUES) == want,
          f"{r.row(ROW_VALUES)!r} {r.row(ROW_ERROR)!r}")


def news_cases(tmp: str) -> None:
    """weather.bas's news, over TLS, from a server of tlspeer.py on port
    443, and on the ROM without the TLS image."""
    from lib.tlspeer import Http as TlsHttp, Tls, make_certs, server_context
    certs = make_certs(tmp, "news.test")
    ctx = server_context(certs["leaf.pem"], certs["key.pem"])
    requests: List[bytes] = []
    r = Run(tmp, TICKER_KEYS, None, answer("ok.http"), TICKER_STEPS, basic=True,
            news=lambda: Tls(ctx, TlsHttp({"/news/rss.xml": FEED}, requests)),
            root=certs["root.der"], opts=TICKER_DUMPS)
    check("weather.bas, the news: the ticker moves", "Halted (HALT)" in r.out, r.out[:200])
    check("weather.bas, the news: the weather too", r.row(ROW_PLACE) == "Copenhagen",
          r.row(ROW_PLACE))
    check("weather.bas, the news: the request over TLS",
          requests[:1] == [b"GET /news/rss.xml HTTP/1.0\r\nHost: 10.0.0.2\r\n"
                           b"User-Agent: NiceMon-BASIC\r\nConnection: close\r\n\r\n"],
          repr(requests[:1]))
    check("weather.bas, the news: the box's top, with the host",
          r.row(ROW_NEWS) == "News from 10.0.0.2", r.row(ROW_NEWS))
    check("weather.bas, the news: the ticker's row, in the box's color, has no text",
          r.row(ROW_TICKER) == "" and r.words[80 * ROW_TICKER + 1] >> 8 == 0x211DB8,
          f"{r.row(ROW_TICKER)!r} {r.words[80 * ROW_TICKER + 1] >> 8:#x}")
    # The 9 headlines kept, one after the other, from a blank at the left
    # edge, and around again
    heads = ["Ferry service to resume after the storm", "Minister's 'plan' - what we know",
             'Fish & chips prices rise "sharply"', "Caf\u00e9 owners in Z\u00fcrich celebrate",
             "A very long headline " * 6] + [f"Headline number {n}" for n in range(6, 10)]
    run = " " + "".join(h + "   +++   " for h in heads)
    colors = "1" + "".join("1" * len(h) + "2" * 9 for h in heads)
    shown = ticker(r, run)
    text = "".join(c for c, _ in shown)
    at = (run + run).find(text)
    check("weather.bas, the news: the ticker shows the headlines in its sprites, inside the box",
          len(shown) == 77 and at >= 0, f"{len(shown)} {text!r}")
    check("weather.bas, the news: the headlines in the color 1, the +++ between them in 2",
          at >= 0 and all(k == int((colors + colors)[at + i]) or c == " "
                          for i, (c, k) in enumerate(shown)), repr(shown))
    check("weather.bas, the news: the ticker's colors, those of the box's text and its top",
          [r.mem.get(PALETTES + 16 * 2 + i, 0) for i in (1, 2)] == [0xDDBB88, 0xFFCC55],
          repr([hex(r.mem.get(PALETTES + 16 * 2 + i, 0)) for i in (1, 2)]))
    r = Run(tmp, NEWS_KEYS, None, answer("ok.http"), basic=True,
            news=lambda: Tls(ctx, TlsHttp({"/news/rss.xml": FEED}, [])))
    check("weather.bas, the news with no root of the server's on the card: why no news",
          r.row(ROW_PLACE) == "Copenhagen" and r.row(ROW_NEWS + 2) == "No news: No trusted root",
          f"{r.row(ROW_PLACE)!r} {r.row(ROW_NEWS + 2)!r}")
    r = Run(tmp, NEWS_KEYS, None, answer("ok.http"), basic=True, rom=MONITOR_32K)
    check("weather.bas, the news without the TLS image: the weather, and why no news",
          r.row(ROW_PLACE) == "Copenhagen"
          and r.row(ROW_NEWS + 2) == "No news: No TLS or SSH on this board",
          f"{r.row(ROW_PLACE)!r} {r.row(ROW_NEWS + 2)!r}")


def main() -> None:
    for path, how in ((NICEEMU, "make -C nice_cpu/emulator build"),
                      (MONITOR, "make build/rom_test.bin"),
                      (MONITOR_32K, "make build/rom_test_32k.bin"),
                      (PROGRAM, "make -C examples_c")):
        if not os.path.exists(path):
            sys.exit(f"weathertest.py: no {path}; {how} builds it")
    size()
    with tempfile.TemporaryDirectory() as tmp:
        cases(tmp)
        basic_cases(tmp)
        https_cases(tmp)
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
