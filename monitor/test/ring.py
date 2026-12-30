#!/usr/bin/env python3
"""Check the monitor's scrollback ring in niceemu at the sizes of the
screen's memory of the boards.

Usage: test/ring.py NICEEMU MONITOR.bin:WORDS ...

Each MONITOR.bin is the monitor of the tests, built to take WORDS as the
size of the screen's memory (Makefile): 32768, as niceemu and the MEGA65
have it, with 153 rows of history after the 20480 words of a picture,
8192, as the Nexys4DDR has, with 70 after the screen's rows, and 4096,
the fewest that a board can have, which leaves room for 19 rows. For each, the
monitor runs with DUMP 0x40000, N, for an N whose rows fill part of the
history and one whose rows go round its ring, and
with Page Up more times than there are rows back, then the same and
three Page Downs, then the same and one Page Up more, then the same and
VER, which shows the screen again. The cursor keys up and down are
BASIC's screen editor's, as vim's (issue #187): up at the top line
scrolls the history back a row, with the cursor on the display's top
row, and while the history is shown the cursor moves a row, and the
view scrolls with it. The monitor runs with DUMP 0x40000, N, HOME, and
five ups, then more ups than there are rows back, which stop at the
history's first row, then the same and three downs, which move the
cursor alone, then the same and as many downs as take it to the
screen's last row, which shows the screen again, then the same and a
Page Up, with the cursor on the view's last row, or its first when the
history has fewer rows, and then the same and a Page Down, back to the
screen, with the cursor where it was.
niceemu has no display offset, so the rows that a board would show are
read from the dump of the screen's memory, at the offset the monitor
set, modulo WORDS. They must be the rows of the console output, which
the screen shows too, as many rows back as V_BACK says. V_HSIZE, V_HCAP,
V_HCOUNT, and V_BACK are checked against WORDS and the number of rows.
Last come BASIC's pictures, of which those of the high-resolution mode
discard the history, and the others leave it.
The runs end at niceemu's step limit, as the monitor waits for a key.
Exits with status 1 when a check fails. Only the Python standard library
is used.
"""

import re
import subprocess
import sys
import tempfile

SCREEN = 0xFFFF0000
VARS = 0xFFFFF000
SCR_CTL = 0xFFFFFF80
SCR_Y = 0xFFFFFF82
SCR_OFFS = 0xFFFFFF85
CURSOR_ON = 0x40            # SCR_CTL's bit that shows the cursor
ROWS, COLS = 32, 80
PICTURE = 20480             # the words of a picture, after which the history starts
PAGE = ROWS - 2             # the rows of a Page Up (basic_edit.nasm, PAGE)
HIST_SHOWN = 0x400          # SCR_CTL while the history is shown
PAGE_UP, PAGE_DOWN = b"\x1b[5~", b"\x1b[6~"
UP, DOWN, HOME = b"\x1b[A", b"\x1b[B", b"\x1b[H"
STEPS = 20_000_000
# The d counts for each size: one whose rows leave part of the history
# empty, and one whose rows go round the ring
COUNTS = {32768: [0x100, 0x800], 8192: [0x100, 0x200], 4096: [0x100]}

failed = False


def check(name: str, ok: bool, detail: str = "") -> None:
    global failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}"
          + (f": {detail}" if not ok else ""))
    failed = failed or not ok


def run(emu: str, monitor: str, words: int, keys: bytes,
        tmp: str) -> tuple[list[str], dict[int, int]]:
    """Runs the monitor with the keys, and returns the rows of the console
    output, the last the line being typed, and the dumped words: the
    variables, the screen's registers, and the screen's memory."""
    path = f"{tmp}/keys.txt"
    with open(path, "wb") as f:
        f.write(keys)
    out = subprocess.run([emu, "-n", str(STEPS), "-i", path,
                          "-d", f"0x{VARS:X}:12", "-d", f"0x{SCR_CTL:X}:6",
                          "-d", f"0x{SCREEN:X}:{words}", monitor],
                         capture_output=True).stdout.decode()
    # Lines end at a LF alone: a CR, as BASIC sends before a line that it
    # sends again after a move, is no row of the screen
    # niceemu's report of the step limit follows the line being typed,
    # and the registers follow it; the dumps come last
    text, mem, ended = [], {}, False
    for line in out.split("\n"):
        m = re.match(r"^([0-9a-f]{8}):((?: [0-9a-f]{8})+)$", line)
        if m:
            addr = int(m.group(1), 16)
            for i, w in enumerate(m.group(2).split()):
                mem[addr + i] = int(w, 16)
        elif not ended:
            line = line.replace("\r", "")
            end = line.find("Stopped at the step limit")
            if end >= 0:
                line, ended = line[:end], True
            text.append(line)
    return text, mem


def history(words: int) -> int:
    """The rows of the history: after the words of a picture, when the
    memory has room for them (issue #204), else after the screen's."""
    if words >= PICTURE:
        return (words - PICTURE) // COLS
    return max(0, (words - ROWS * COLS) // COLS)


def shown(mem: dict[int, int], words: int) -> list[str]:
    """The rows a board shows: the 2560 words from the display offset, if
    it is on, modulo the size of the memory, with a blank for a word that
    is no printable character."""
    offset = mem[SCR_OFFS] if mem[SCR_CTL] & HIST_SHOWN else 0
    rows = []
    for r in range(ROWS):
        chars = (mem.get(SCREEN + (offset + COLS * r + c) % words, 0) & 0xFF
                 for c in range(COLS))
        rows.append("".join(chr(ch) if 0x20 <= ch < 0x7F else " "
                            for ch in chars).rstrip())
    return rows


def expected(text: list[str], back: int) -> list[str]:
    """The rows of the console output that the screen shows, back rows
    back from its last ROWS."""
    first = len(text) - ROWS - back
    return [text[i].rstrip() if i >= 0 else ""
            for i in range(first, first + ROWS)]


def test(emu: str, monitor: str, words: int, tmp: str) -> None:
    hcap = history(words)
    for count in COUNTS[words]:
        base = f"dump 0x40000, 0x{count:X}\r".encode()
        ups = PAGE_UP * 20
        downs = ups + PAGE_DOWN * 3
        rows = downs + PAGE_UP
        stages = [("20 Page Ups", base + ups),
                  ("20 Page Ups and 3 Page Downs", base + downs),
                  ("then a Page Up", base + rows),
                  ("then VER", base + rows + b"ver\r")]
        want_back = 0
        for i, (name, keys) in enumerate(stages):
            text, mem = run(emu, monitor, words, keys, tmp)
            v = [mem.get(VARS + j, -1) for j in range(12)]
            hsize, hcap_got, hcount, back = v[5], v[6], v[8], v[9]
            scrolled = max(0, len(text) - ROWS)
            if i == 0:
                want_back = min(20 * PAGE, min(scrolled, hcap))
            elif i == 1:
                want_back = max(0, want_back - 3 * PAGE)
            elif i == 2:
                want_back = min(want_back + PAGE, min(scrolled, hcap))
            else:
                want_back = 0
            what = f"{words} words, DUMP 0x40000, 0x{count:X}, {name}"
            check(f"{what}: V_HSIZE {words}, V_HCAP {hcap}",
                  (hsize, hcap_got) == (words, hcap),
                  f"got {hsize}, {hcap_got}")
            check(f"{what}: V_HCOUNT {min(scrolled, hcap)} of {scrolled} rows "
                  f"scrolled", hcount == min(scrolled, hcap), f"got {hcount}")
            check(f"{what}: V_BACK {want_back}", back == want_back,
                  f"got {back}")
            on = bool(mem[SCR_CTL] & HIST_SHOWN)
            check(f"{what}: the history {'shown' if want_back else 'left'}",
                  on == (want_back > 0),
                  f"SCR_CTL {mem[SCR_CTL]:08X}, SCR_OFFS {mem[SCR_OFFS]}")
            got, want = shown(mem, words), expected(text, back)
            diff = [f"row {r}: {g!r}, not {w!r}"
                    for r, (g, w) in enumerate(zip(got, want)) if g != w]
            check(f"{what}: the rows shown", not diff, "; ".join(diff[:3]))


def test_rows(emu: str, monitor: str, words: int, tmp: str) -> None:
    """The cursor keys up and down, a row of the history at a time."""
    hcap = history(words)
    count = COUNTS[words][0]
    base = f"dump 0x40000, 0x{count:X}\r".encode() + HOME
    text, _ = run(emu, monitor, words, base, tmp)
    most = min(max(0, len(text) - ROWS), hcap)
    ups = base + UP * (most + 5)
    downs = ups + DOWN * 3
    screen = downs + DOWN * (most + ROWS - 4)
    page = screen + PAGE_UP
    back = min(PAGE, most)
    # The keys, the rows back, and the cursor's row on the display
    stages = [("HOME and 5 ups", base + UP * 5, min(5, most), 0),
              (f"HOME and {most + 5} ups", ups, most, 0),
              ("then 3 downs", downs, most, 3),
              (f"then {most + ROWS - 4} downs", screen, 0, ROWS - 1),
              ("then a Page Up", page, back,
               ROWS - 1 if back == PAGE else 0),
              ("then a Page Down", page + PAGE_DOWN, 0, ROWS - 1)]
    for name, keys, want_back, y in stages:
        text, mem = run(emu, monitor, words, keys, tmp)
        got_back = mem.get(VARS + 9, -1)
        what = f"{words} words, DUMP 0x40000, 0x{count:X}, {name}"
        check(f"{what}: V_BACK {want_back}", got_back == want_back,
              f"got {got_back}")
        on = bool(mem[SCR_CTL] & HIST_SHOWN)
        check(f"{what}: the history {'shown' if want_back else 'left'}",
              on == (want_back > 0),
              f"SCR_CTL {mem[SCR_CTL]:08X}, SCR_OFFS {mem[SCR_OFFS]}")
        got, want = shown(mem, words), expected(text, got_back)
        diff = [f"row {r}: {g!r}, not {w!r}"
                for r, (g, w) in enumerate(zip(got, want)) if g != w]
        check(f"{what}: the rows shown", not diff, "; ".join(diff[:3]))
        cursor = bool(mem[SCR_CTL] & CURSOR_ON)
        check(f"{what}: the cursor at row {y} of the display",
              cursor and mem[SCR_Y] == y,
              f"SCR_CTL {mem[SCR_CTL]:08X}, SCR_Y {mem[SCR_Y]}")


def test_pictures(emu: str, monitor: str, words: int, tmp: str) -> None:
    """A picture of the chunky or the bitmap mode leaves the history, and
    one of the high-resolution mode, which overwrites it, discards it, as
    does a program that shows and hides such a picture itself, which the
    monitor sees by the word after a picture's words (issue #255)."""
    base = f"dump 0x40000, 0x{COUNTS[words][0]:X}\r".encode()
    mark = SCREEN + PICTURE
    gone = f"POKE 0x{mark:X}, 0: "
    cases = [("CLS", True), (gone + "CLS", words < PICTURE),
             (gone + "POKE 0x40000, 0x0003f680: SYS 0x40000", words < PICTURE)]
    if words >= PICTURE:
        cases += [("GRAPHIC 1, CLR", True), ("GRAPHIC 2, CLR", True),
                  ("GRAPHIC 3, CLR", False), ("GRAPHIC 3", False),
                  ("GRAPHIC 3: DOT 0, 511, 1: GRAPHIC 1", False),
                  ("GRAPHIC 3: GRAPHIC 0", False)]
    _, mem = run(emu, monitor, words, base, tmp)
    before = mem.get(VARS + 8, -1)
    for line, kept in cases:
        _, mem = run(emu, monitor, words, base + line.encode() + b"\r", tmp)
        got = mem.get(VARS + 8, -1)
        # The line typed, and what SYS prints, may scroll a few rows
        ok = before <= got if kept else got < 6
        check(f"{words} words, {line}: the history {'kept' if kept else 'gone'}",
              before >= 6 and ok, f"V_HCOUNT {before}, then {got}")


def main() -> None:
    if len(sys.argv) < 3:
        sys.exit(__doc__.split("\n\n")[1])
    emu = sys.argv[1]
    with tempfile.TemporaryDirectory() as tmp:
        for arg in sys.argv[2:]:
            monitor, words = arg.rsplit(":", 1)
            test(emu, monitor, int(words), tmp)
            test_rows(emu, monitor, int(words), tmp)
            test_pictures(emu, monitor, int(words), tmp)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
