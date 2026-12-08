#!/usr/bin/env python3
"""Draw a program's screen in niceemu, or a board's, as a PNG picture.

The program runs in niceemu until it halts, with --step-time, so that
its microseconds are the same each time, and the 80x32 words of the
screen at 0xFFFF0000 and the cursor's registers at 0xFFFFFF80-82 are drawn
as the text display (src/video/text.vhd) shows them: 1280x1024 pixels, each
character in 16x32 pixels, and the colors of 4 bits, each component n as
the byte n * 0x11. The glyphs are those of the font that the font base at
0xFFFFFF86 selects, the font RAM at 0xFFFE0000 or the character ROM at
0xFFFE2000, Spleen, as niceemu holds them at the halt (nice_cpu's
DEVICES.md section 1.8), so a program's own glyphs show. A cursor that is
shown is drawn on, in the inverted colors, as large as its character or,
when small, its bottom 4 lines.

With --debugger, the strip of the on-board debugger (doc/DEBUGGER.md) is
drawn over the screen's last 4 rows, where it is after reset, and hides
the cursor there, as MEGA+HELP shows it at the stop:
R0-R15; the state, PAUSED at the step limit of -n, as after F3, or HALTED
with its reason; the PC, the instruction word there, and the flags of
R14; the instruction decoded, as nicedis writes it; and the keys. The
rows are laid out as src/dbg/dbg.vhd writes them, in the character ROM,
as the display draws them. niceemu runs the
program twice, the second time to read the words at the PC. On a board,
the link cannot read the strip's own memory, so the strip is drawn the
same way from what the link reads: R0-R15 and the words at the PC, at
the pause of the reads, as after F3, or at a halt.

With --eth, --port, --tcp, or --cosim, and no program, the screen is
read from a board over the debug link instead, as the program there has
drawn it: the tool pauses a running processor, reads the screen, the
cursor's registers, the font base, and the fonts, and lets it go on.

The pictures of doc/images/ are made from the ROM of the release, the
monitor and BASIC, with its tag. doc/images/basic.png, the picture at
the top of the README, is BASIC after the board starts, with this
program typed and RUN:

    10 START = TI
    20 FOR I = 1 TO 1000000
    30 NEXT I
    40 PRINT (TI - START) / 1000000; " SECONDS"

On the R6, with its true time, the program in loop.bas, it is drawn
after the loop's 3 seconds with:

    tools/nicemon.py load --eth 192.168.1.67 --bas loop.bas
    tools/screenshot.py --eth 192.168.1.67 -o doc/images/basic.png

and in niceemu, where TI counts the steps, with:

    make rom VERSION=V3.2
    printf '%s\\r' '10 START = TI' '20 FOR I = 1 TO 1000000' \\
        '30 NEXT I' '40 PRINT (TI - START) / 1000000; " SECONDS"' RUN > in.txt
    tools/screenshot.py -i in.txt -n 110000000 -o doc/images/basic.png \\
        build/rom.bin

doc/images/debugger.png is BASIC in that loop, paused with the strip,
drawn on the R6 at once, while the loop runs, with:

    tools/nicemon.py load --eth 192.168.1.67 --bas loop.bas
    tools/screenshot.py --eth 192.168.1.67 --debugger \\
        -o doc/images/debugger.png

and in niceemu with:

    tools/screenshot.py -i in.txt -n 50000000 --debugger \\
        -o doc/images/debugger.png build/rom.bin

Usage:
    tools/screenshot.py [-i FILE] [-n N] [--debugger] [-o FILE.png] FILE.bin
    tools/screenshot.py (--eth HOST | --port DEV | --tcp PORT | --cosim PORT)
        [--debugger] [-o FILE.png]

    -i FILE is the console input, as niceemu's -i, and -n N stops the
    program after N steps, as niceemu's --max-steps. The picture goes to
    screen.png, or the file of -o.
"""

import argparse
import os
import re
import struct
import subprocess
import sys
import zlib

REPO    = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = f"{REPO}/nice_cpu/emulator/zig-out/bin/niceemu"

sys.path.insert(0, f"{REPO}/nice_cpu/assembler")
import nicedis  # noqa: E402
from lib.boardlink import (CONTROL, HALT_REASON, HALTED, HOLD,  # noqa: E402
                           PAUSE, RAM, REGS, LinkError, add_arguments, fail,
                           open_link)

COLS = 80
ROWS = 32
STRIP_ROWS = 4  # the debugger's, over the screen's last rows
W    = 16
H    = 32

# The fonts (DEVICES.md section 1.8): the font RAM, the character ROM, each
# 256 glyphs of H rows, and the font base, whose value FONT_RAM selects the
# RAM
FONT_RAM   = 0xFFFE0000
FONT_ROM   = 0xFFFE2000
FONT_WORDS = 256 * H
FONT_BASE  = 0xFFFFFF86

# The strip: its colors and the layout of its rows, dbg.vhd's C_COLOR,
# C_COL_*, and C_STATE_LEN. The flags are bits 25 to 31 of R14.
STRIP_COLOR = 0x004FFF
COL_STATE, COL_PC, COL_INSTR, COL_FLAGS, COL_DEC = 1, 10, 20, 30, 46
STATE_LEN  = 9
DEC_LEN    = COLS - COL_DEC
FLAG_CHARS = "XCZNV01"  # F0 and F1 as 0 and 1, as dbg.vhd shows them
KEYS_ROW   = (" F1 step F3 pause/go F4 restart F5 link F8 top F11 page"
              " F12 keep strip: off")
# niceemu's halt reasons, and their numbers in DEBUG.md section 6
# A stop: ("PAUSED", 0) at the step limit, or ("HALTED", reason)
Stop = tuple[str, int]
HALT_REASONS = {"HALT": 1, "reserved control instruction": 2}


def font_at(mem: dict[int, int], base: int) -> list[int]:
    """Returns the rows of the glyphs of the font at base, by 32 * code +
    row, from the words that niceemu dumps."""
    return [mem[base + i] & 0xFFFF for i in range(FONT_WORDS)]


def run(args: argparse.Namespace, dumps: tuple[str, ...] | list[str] = ()
        ) -> tuple[dict[int, int], list[int], Stop | None]:
    """Runs the program; returns the words that niceemu dumps, R0-R15, and
    the stop: ("PAUSED", 0) at the step limit, or ("HALTED", reason)."""
    cmd = [NICEEMU, "--step-time", "-d", f"0x{FONT_BASE - 6:X}:7",
           "-d", f"0xFFFF0000:{COLS * ROWS}", "-d", f"0x{FONT_RAM:X}:{2 * FONT_WORDS}"]
    for d in dumps:
        cmd += ["-d", d]
    if args.input:
        cmd += ["-i", args.input]
    if args.max_steps:
        cmd += ["-n", str(args.max_steps)]
    r = subprocess.run(cmd + [args.file], stdin=subprocess.DEVNULL,
                       capture_output=True, text=True)
    if r.returncode not in (0, 3):
        sys.exit(f"screenshot.py: niceemu failed:\n{r.stderr}")
    mem: dict[int, int] = {}
    regs: dict[int, int] = {}
    stop: Stop | None = None
    for line in r.stdout.splitlines():
        m = re.match(r"([0-9a-f]{8}):((?: [0-9a-f]{8})+)$", line.strip())
        if m:
            addr = int(m.group(1), 16)
            for i, word in enumerate(m.group(2).split()):
                mem[addr + i] = int(word, 16)
        for m in re.finditer(r"\bR(\d+) +([0-9a-f]{8})\b", line):
            regs[int(m.group(1))] = int(m.group(2), 16)
        m = re.match(r"Halted \((.*)\) after", line)
        if m:
            if m.group(1) not in HALT_REASONS:
                sys.exit(f"screenshot.py: unknown halt reason {m.group(1)!r}")
            stop = ("HALTED", HALT_REASONS[m.group(1)])
        if line.startswith("Stopped at the step limit"):
            stop = ("PAUSED", 0)
    return mem, [regs.get(i, 0) for i in range(16)], stop


def read_board(args: argparse.Namespace
               ) -> tuple[dict[int, int], list[int], Stop | None]:
    """Reads the words that run() dumps from a board over the link: the
    screen, the cursor's registers, the font base, and the fonts. A
    running processor is paused for the reads, and goes on after them.
    With args.debugger, it also returns R0-R15, the words at the PC in
    mem, and the stop: ("PAUSED", 0) for a running or paused processor,
    or ("HALTED", reason)."""
    link = open_link(args)
    regs: list[int] = []
    stop: Stop | None = None
    try:
        ctl = link.read_word(CONTROL)
        if args.debugger and ctl & HOLD:
            fail("the processor is held, so it has no registers to show")
        running = not ctl & (HOLD | HALTED | PAUSE)
        if running:
            link.control(PAUSE | (ctl & RAM))
        mem: dict[int, int] = {}
        for addr, n in ((FONT_BASE - 6, 7), (0xFFFF0000, COLS * ROWS),
                        (FONT_RAM, 2 * FONT_WORDS)):
            for i, word in enumerate(link.read(addr, n)):
                mem[addr + i] = word
        if args.debugger:
            regs = link.read(REGS, 16)
            for i, word in enumerate(link.read(regs[15], 4)):
                mem[(regs[15] + i) & 0xFFFFFFFF] = word
            stop = (("HALTED", link.read_word(HALT_REASON))
                    if ctl & HALTED else ("PAUSED", 0))
        if running:
            link.control(ctl & RAM)
    except LinkError as e:
        fail(str(e))
    finally:
        link.close()
    return mem, regs, stop


def screen_rows(mem: dict[int, int]) -> list[list[int]]:
    """The 32 rows of the screen, each the 80 words of its characters."""
    return [[mem[0xFFFF0000 + row * COLS + col] for col in range(COLS)]
            for row in range(ROWS)]


def strip_rows(regs: list[int], stop: Stop | None,
               mem: dict[int, int]) -> list[list[int]]:
    """The 4 rows of the strip at a stop, as dbg.vhd writes them: R0-R15,
    the state, the PC, the word there, the flags, the decode, and the keys."""
    if stop is None:
        sys.exit("screenshot.py: the program did not stop; give -n N")
    rows = [[" "] * COLS for _ in range(4)]

    def put(row: int, col: int, text: str) -> None:
        for i, ch in enumerate(text):
            rows[row][col + i] = ch

    put(0, 0, " R0-7")
    put(1, 0, " R8-15")
    for i in range(16):
        put(i // 8, 8 + 9 * (i % 8), f"{regs[i]:08X}")
    state, code = stop
    name = state.ljust(STATE_LEN)
    if state == "HALTED":
        name = name[:7] + f"{code:X}" + name[8:]
    put(2, COL_STATE, name)
    pc = regs[15]
    put(2, COL_PC, f"{pc:08X}")
    put(2, COL_INSTR, f"{mem[pc]:08X}")
    for i, ch in enumerate(FLAG_CHARS):
        put(2, COL_FLAGS + 2 * i, ch if regs[14] >> (25 + i) & 1 else ".")
    insn = nicedis.decode(pc, mem.get)
    text = "reserved" if insn.reserved else nicedis.statement(insn, lambda v: None)
    if len(text) > DEC_LEN:
        text = text[:DEC_LEN - 1] + ">"
    put(2, COL_DEC, text)
    put(3, 0, KEYS_ROW)
    return [[STRIP_COLOR << 8 | ord(ch) for ch in row] for row in rows]


def color(c: int) -> bytes:
    return bytes(((c >> s) & 15) * 0x11 for s in (8, 4, 0))


def draw(rows: list[list[int]], cursor: tuple[int, int, int],
         font: list[int], rom: list[int], strip: int) -> list[bytes]:
    """Returns the rows of pixels, 3 bytes each, of the rows of words, with
    the cursor (state, x, y) of the screen's registers drawn on. The
    screen's rows are drawn in font, and the last strip rows, the
    debugger's, in rom, with no cursor."""
    state, cx, cy = cursor
    lines: list[bytes] = []
    for y in range(len(rows) * H):
        row, r = divmod(y, H)
        line = bytearray()
        for col in range(COLS):
            word   = rows[row][col]
            fg, bg = color(word >> 8), color(word >> 20)
            over   = row >= len(rows) - strip
            if (state & 0x40 and (col, row) == (cx, cy) and not over
                    and (not state & 0x10 or r >= H - 4)):
                fg, bg = bg, fg
            glyph = (rom if over else font)[(word & 0xFF) * H + r]
            for x in range(W):
                line += fg if glyph >> (W - 1 - x) & 1 else bg
        lines.append(bytes(line))
    return lines


def write_png(path: str, lines: list[bytes]) -> None:
    def chunk(kind: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))
    raw = b"".join(b"\0" + line for line in lines)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", COLS * W, len(lines),
                                           8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def main() -> None:
    p = argparse.ArgumentParser(
        description="Draw a program's screen in niceemu, or a board's "
        "screen over the debug link, as a PNG picture.")
    p.add_argument("-i", "--input", help="the console input, as niceemu's -i")
    p.add_argument("-n", "--max-steps", type=int,
                   help="stop after N steps, as niceemu's --max-steps")
    p.add_argument("--debugger", action="store_true",
                   help="draw the on-board debugger's strip over the screen's last rows")
    p.add_argument("-o", "--output", default="screen.png",
                   help="the picture (default: screen.png)")
    p.add_argument("file", nargs="?",
                   help="the program, a .bin file, unless the screen is a board's")
    # The link to a board, in place of the program
    add_arguments(p).required = False
    args = p.parse_args()
    board = any(getattr(args, k, None) is not None
                for k in ("eth", "port", "tcp", "cosim"))
    if board:
        if args.file or args.input or args.max_steps:
            p.error("a board's screen takes no program, -i, or -n")
        mem, regs, stop = read_board(args)
        rows = screen_rows(mem)
        strip = 0
        if args.debugger:
            strip = STRIP_ROWS
            rows = rows[:ROWS - strip] + strip_rows(regs, stop, mem)
        rom = font_at(mem, FONT_ROM)
        font = font_at(mem, FONT_RAM) if mem[FONT_BASE] == FONT_RAM else rom
        write_png(args.output, draw(rows, (mem[0xFFFFFF80], mem[0xFFFFFF81],
                  mem[0xFFFFFF82]), font, rom, strip))
        return
    if not args.file:
        p.error("give a program, or a board's link")
    if not os.path.exists(NICEEMU):
        sys.exit(f"screenshot.py: {NICEEMU} is missing; run "
                 "make -C nice_cpu/emulator build")
    mem, regs, stop = run(args)
    rows = screen_rows(mem)
    strip = 0
    if args.debugger:
        # The instruction at the PC and its constant words, in a second run
        mem, regs, stop = run(args, [f"0x{regs[15]:X}:4"])
        strip = STRIP_ROWS
        rows = rows[:ROWS - strip] + strip_rows(regs, stop, mem)
    cursor = (mem[0xFFFFFF80], mem[0xFFFFFF81], mem[0xFFFFFF82])
    rom    = font_at(mem, FONT_ROM)
    font   = font_at(mem, FONT_RAM) if mem[FONT_BASE] == FONT_RAM else rom
    write_png(args.output, draw(rows, cursor, font, rom, strip))


if __name__ == "__main__":
    main()
