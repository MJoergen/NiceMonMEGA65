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

The mode word at 0xFFFFFF87 (DEVICES.md sections 1.10, 1.12, and 13)
chooses what is drawn instead of the text: mode 1, the chunky mode, the
first 20480 words of the screen as 160x128 pixels in their background
colors, or mode 2, the bitmap mode, those words as 320x256 pixels of a
byte each, in the colors of the palette at 0xFFFD2000. With bit 8 set,
the sprites at 0xFFFD0000 are drawn over the picture, as niceemu's
frame.zig draws them: sprite 127 first, so that a lower number is in
front, each pixel a square of 2x2 pixels, and color 0 transparent,
mirrored, magnified, and behind the foreground by their bits. The
picture is the one that niceemu --snap writes, which make
screenshottest checks (tools/screenshottest.py). niceemu has no
display offset, so a program's picture there starts at 0xFFFF0000.

With bit 9 of the mode word set, the text has the attributes of
DEVICES.md section 1.1: bit 8 of a word underlines its character, and a
character that blinks, with bit 20, is drawn as in the half of the
blink that shows it, as a blinking cursor is.

With --debugger, the strip of the on-board debugger (doc/DEBUGGER.md) is
drawn over the screen's last 4 rows, where it is after reset, in front
of the sprites, and hides the cursor there, as MEGA+HELP shows it at the
stop:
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
drawn it: the tool pauses a running processor, reads the screen's
registers, then the screen and the fonts, the palette, or the sprites
that they show, and lets it go on. Of the sprites, it reads the
palettes and bitmaps of those shown alone. When bit 10 of the cursor's
state at 0xFFFFFF80 turns the display offset at 0xFFFFFF85 on, the
screen is read from the offset, as the display shows it: word i of the
picture is word (offset + i) mod size of the screen, which wraps at the
end of the screen's memory. The cursor and the sprites do not move with
the offset. The size is found as the monitor finds it, from the bits of
the offset that the board keeps: the tool writes 0xFFFFFFFF to the
offset and the old offset back, so the display shows another offset
for a moment. The words of niceemu --link are plain memory, so the
size there is 32768 words.

The pictures of doc/images/ are made from the ROM of the release, the
monitor and BASIC, with its tag. doc/images/basic.png, the picture at
the top of the README, is BASIC after the board starts, with this
program typed and RUN:

    10 START = TI
    20 FOR I = 1 TO 1000000
    30 NEXT I
    40 PRINT (TI - START) / 1000000; " SECONDS"

On the R6, with its true time, and those four lines saved in a file
loop.bas, which is not in the repository, it is drawn after the loop's
3 seconds with:

    tools/nicemon.py load --eth 192.168.1.67 --bas loop.bas
    tools/screenshot.py --eth 192.168.1.67 -o doc/images/basic.png

and in niceemu, where TI counts the steps, with the release's tag for
TAG:

    make rom VERSION=TAG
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
from collections.abc import Callable

REPO    = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = f"{REPO}/nice_cpu/emulator/zig-out/bin/niceemu"

sys.path.insert(0, f"{REPO}/nice_cpu/assembler")
import nicedis  # noqa: E402
from lib.boardlink import (CONTROL, HALT_REASON, HALTED, HOLD,  # noqa: E402
                           PAUSE, RAM, REGS, Link, LinkError, add_arguments,
                           fail, open_link)

COLS = 80
ROWS = 32
STRIP_ROWS = 4  # the debugger's, over the screen's last rows
W    = 16
H    = 32
WIDTH  = COLS * W
HEIGHT = ROWS * H

# The screen, and its registers from the cursor's state at 0xFFFFFF80 to
# the mode word: the cursor at REGS_BASE to + 2, the font base, and the
# mode word (DEVICES.md sections 1.4, 1.8, and 1.10)
SCREEN      = 0xFFFF0000
PIC_WORDS   = 20480  # the words of a picture of the chunky or bitmap mode
SCR_REGS    = 0xFFFFFF80
SCR_OFFS    = 0xFFFFFF85
MODE        = 0xFFFFFF87
# Bit 10 of the cursor's state turns the display offset on, and the
# offset keeps 15 bits at most, those of a screen of 32768 words
OFFSET_ON   = 0x400
OFFSET_MASK = 0x7FFF

# The fonts (DEVICES.md section 1.8): the font RAM, the character ROM, each
# 256 glyphs of H rows, and the font base, whose value FONT_RAM selects the
# RAM
FONT_RAM   = 0xFFFE0000
FONT_ROM   = 0xFFFE2000
FONT_WORDS = 256 * H
FONT_BASE  = 0xFFFFFF86

# The modes of the mode word's bits 7-0, its bit 8, the sprites, and its
# bit 9, the attributes of the text (DEVICES.md sections 1.1, 1.10, 1.12,
# and 13), and the bit of a word that underlines, in two rows of its cell
MODE_TEXT, MODE_CHUNKY, MODE_BITMAP = 0, 1, 2
MODE_SPRITES = 0x100
MODE_ATTRS   = 0x200
UNDERLINE    = 0x100
UNDER_ROWS   = (28, 29)
CHUNKY_COLS  = 160  # each pixel 8x8 of the picture
BITMAP_COLS  = 320  # each pixel 4x4, 4 a word, the leftmost in bits 7-0

# The block for video (DEVICES.md sections 1.12 and 13): the bitmap mode's
# palette, and the sprites' positions and control words, their palettes
# of 16 colors, and the 128 bitmaps of 32 rows of 4 words. A sprite's
# pixel is 2x2 pixels of the picture. A sprite with BIT8 has 8 bits a
# pixel, in the colors of the bitmap mode's palette: its image is the two
# bitmaps from its own with bit 0 cleared, 8 words a row, the leftmost
# pixel of a word in bits 7-0.
PALETTE      = 0xFFFD2000
PALETTE_WORDS = 256
SPRITES      = 0xFFFD0000
SPRITE_COUNT = 128
SPR_PAL      = 0xFFFD1000
SPR_BMP      = 0xFFFD4000
SPRITE_SIZE  = 32
SPRITE_BLOCK = 2
SHOW         = 1 << 31
BIT8         = 1 << 13
BEHIND       = 1 << 12
MAGNIFY_Y    = 1 << 11
MAGNIFY_X    = 1 << 10
MIRROR_Y     = 1 << 9
MIRROR_X     = 1 << 8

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


def mode_of(word: int) -> tuple[int, bool, bool]:
    """The mode of the mode word, whether it shows the sprites, and whether
    the text has its attributes, which the other modes have not. A word
    that is no mode shows the text, as in niceemu; a board keeps none."""
    if word & ~(MODE_SPRITES | MODE_ATTRS) > MODE_BITMAP:
        return MODE_TEXT, False, False
    mode = word & 0xFF
    return (mode, bool(word & MODE_SPRITES),
            mode == MODE_TEXT and bool(word & MODE_ATTRS))


def font_at(mem: dict[int, int], base: int) -> list[int]:
    """Returns the rows of the glyphs of the font at base, by 32 * code +
    row, from the words that niceemu dumps."""
    return [mem[base + i] & 0xFFFF for i in range(FONT_WORDS)]


def run(args: argparse.Namespace, dumps: tuple[str, ...] | list[str] = ()
        ) -> tuple[dict[int, int], list[int], Stop | None]:
    """Runs the program; returns the words that niceemu dumps, R0-R15, and
    the stop: ("PAUSED", 0) at the step limit, or ("HALTED", reason)."""
    cmd = [NICEEMU, "--step-time"]
    for addr, n in ((SCR_REGS, 8), (SCREEN, PIC_WORDS),
                    (FONT_RAM, 2 * FONT_WORDS), (PALETTE, PALETTE_WORDS),
                    (SPRITES, 2 * SPRITE_COUNT), (SPR_PAL, 16 * SPRITE_COUNT),
                    (SPR_BMP, 128 * SPRITE_COUNT)):
        cmd += ["-d", f"0x{addr:X}:{n}"]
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


def screen_size(link: Link, offs: int) -> int:
    """The words of the screen's memory, from the bits of the display
    offset that the board keeps, as the monitor finds them: 0xFFFFFFFF
    is written to the offset, and offs, the offset, back after the
    read."""
    try:
        link.write(SCR_OFFS, [0xFFFFFFFF])
        kept = link.read_word(SCR_OFFS)
    finally:
        link.write(SCR_OFFS, [offs])
    return (kept & OFFSET_MASK) + 1


def read_shown(link: Link, offs: int, n: int) -> list[int]:
    """The n words of the screen that the display shows from the offset
    offs: word i is word (offs + i) mod size of the screen."""
    size = screen_size(link, offs)
    words: list[int] = []
    while len(words) < n:
        addr = (offs + len(words)) % size
        words += link.read(SCREEN + addr, min(n - len(words), size - addr))
    return words


def read_board(args: argparse.Namespace
               ) -> tuple[dict[int, int], list[int], Stop | None,
                          dict[int, int]]:
    """Reads the words that picture() draws from a board over the link,
    with read_link(), and lets the link go."""
    link = open_link(args)
    try:
        return read_link(link, args.debugger)
    except LinkError as e:
        fail(str(e))
    finally:
        link.close()


def read_link(link: Link, debugger: bool = False
              ) -> tuple[dict[int, int], list[int], Stop | None,
                         dict[int, int]]:
    """Reads the words that picture() draws from a board over the link:
    the screen's registers, then the screen that the display shows, from
    the display offset when it is on, and the fonts, the palette, or the
    sprites that they show. A running processor is paused for the reads,
    and goes on after them, also when they fail or CTRL-C ends them.
    With debugger, it also returns R0-R15, the stop: ("PAUSED", 0) for a
    running or paused processor, or ("HALTED", reason), and the words at
    the PC, apart from the screen's, which the offset moves."""
    regs: list[int] = []
    code: dict[int, int] = {}
    stop: Stop | None = None
    ctl = 0
    paused_here = False
    try:
        ctl = link.read_word(CONTROL)
        if debugger and ctl & HOLD:
            fail("the processor is held, so it has no registers to show")
        if not ctl & (HOLD | HALTED | PAUSE):
            paused_here = True
            link.control(PAUSE | (ctl & RAM))
        mem: dict[int, int] = {}

        def get(addr: int, n: int) -> None:
            for i, word in enumerate(link.read(addr, n)):
                mem[(addr + i) & 0xFFFFFFFF] = word

        get(SCR_REGS, 8)
        mode, sprites, _ = mode_of(mem[MODE])
        shown = COLS * ROWS if mode == MODE_TEXT else PIC_WORDS
        if mem[SCR_REGS] & OFFSET_ON:
            for i, word in enumerate(read_shown(link, mem[SCR_OFFS], shown)):
                mem[SCREEN + i] = word
        else:
            get(SCREEN, shown)
        if mode == MODE_TEXT and mem[FONT_BASE] == FONT_RAM:
            get(FONT_RAM, FONT_WORDS)
        if mode == MODE_TEXT or debugger:
            get(FONT_ROM, FONT_WORDS)
        if mode == MODE_BITMAP:
            get(PALETTE, PALETTE_WORDS)
        if sprites:
            # The palettes and bitmaps of the sprites shown alone
            get(SPRITES, 2 * SPRITE_COUNT)
            for n in range(SPRITE_COUNT):
                ctl_n = mem[SPRITES + 2 * n + 1]
                if ctl_n & SHOW and ctl_n & BIT8:
                    if PALETTE not in mem:
                        get(PALETTE, PALETTE_WORDS)
                    if SPR_BMP + 128 * (ctl_n & 0x7E) not in mem:
                        get(SPR_BMP + 128 * (ctl_n & 0x7E), 256)
                elif ctl_n & SHOW:
                    get(SPR_PAL + 16 * n, 16)
                    if SPR_BMP + 128 * (ctl_n & 0x7F) not in mem:
                        get(SPR_BMP + 128 * (ctl_n & 0x7F), 128)
        if debugger:
            regs = link.read(REGS, 16)
            code = {(regs[15] + i) & 0xFFFFFFFF: word
                    for i, word in enumerate(link.read(regs[15], 4))}
            stop = (("HALTED", link.read_word(HALT_REASON))
                    if ctl & HALTED else ("PAUSED", 0))
        if paused_here:
            link.control(ctl & RAM)
            paused_here = False
    finally:
        # After an error of the link or CTRL-C, the processor goes on too,
        # when the link still takes the write
        try:
            if paused_here:
                link.control(ctl & RAM)
        except (LinkError, OSError):
            pass
    return mem, regs, stop, code


def screen_rows(mem: dict[int, int]) -> list[list[int]]:
    """The 32 rows of the screen, each the 80 words of its characters."""
    return [[mem[SCREEN + row * COLS + col] for col in range(COLS)]
            for row in range(ROWS)]


def strip_rows(regs: list[int], stop: Stop | None,
               mem: dict[int, int]) -> list[list[int]]:
    """The 4 rows of the strip at a stop, as dbg.vhd writes them: R0-R15,
    the state, the PC, the word there, the flags, the decode, and the keys.
    mem has the words at the PC."""
    if stop is None:
        sys.exit("screenshot.py: the program did not stop; give -n N")
    rows = [[" "] * COLS for _ in range(STRIP_ROWS)]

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
    """The color of the 12 bits of c, each component n as the byte n * 0x11."""
    return bytes(((c >> s) & 15) * 0x11 for s in (8, 4, 0))


def blue3(c: int) -> int:
    """The 12 bits of a color of the text with its attributes, which have
    the lowest bit of the blue: the other three, with the top one again."""
    return c & 0xFFE | c >> 3 & 1


def rgb24(w: int) -> bytes:
    """The color of a word 0x00RRGGBB of a palette."""
    return bytes(((w >> 16) & 255, (w >> 8) & 255, w & 255))


Lines = list[bytearray]  # the rows of pixels, 3 bytes each


def draw(rows: list[list[int]], cursor: tuple[int, int, int],
         font: list[int], attrs: bool = False) -> Lines:
    """Returns the rows of pixels of the rows of words in font, with the
    cursor (state, x, y) of the screen's registers drawn on, and with the
    attributes of the words when attrs is true."""
    state, cx, cy = cursor
    lines: Lines = []
    for y in range(len(rows) * H):
        row, r = divmod(y, H)
        line = bytearray()
        for col in range(COLS):
            word   = rows[row][col]
            fg, bg = color(word >> 8), color(word >> 20)
            if attrs:
                fg, bg = color(blue3(word >> 8)), color(blue3(word >> 20))
            if (state & 0x40 and (col, row) == (cx, cy)
                    and (not state & 0x10 or r >= H - 4)):
                fg, bg = bg, fg
            glyph = font[(word & 0xFF) * H + r]
            if attrs and word & UNDERLINE and r in UNDER_ROWS:
                glyph = 0xFFFF
            for x in range(W):
                line += fg if glyph >> (W - 1 - x) & 1 else bg
        lines.append(line)
    return lines


def draw_blocks(cols: int, pixel: list[bytes]) -> Lines:
    """Returns the rows of pixels of a picture of cols columns, whose
    pixels, by row, have the colors of pixel, each a square of the
    picture's pixels."""
    size = WIDTH // cols
    lines: Lines = []
    for y in range(len(pixel) // cols):
        line = bytearray(b"".join(p * size for p in pixel[y * cols:(y + 1) * cols]))
        lines += [bytearray(line) for _ in range(size)]
    return lines


def draw_chunky(mem: dict[int, int]) -> Lines:
    """The chunky mode: each word a pixel in its background color."""
    return draw_blocks(CHUNKY_COLS, [color(mem[SCREEN + i] >> 20)
                                     for i in range(PIC_WORDS)])


def draw_bitmap(mem: dict[int, int]) -> Lines:
    """The bitmap mode: each byte of a word a pixel, the leftmost in bits
    7-0, in the color of its entry of the palette."""
    pal = [rgb24(mem[PALETTE + i]) for i in range(PALETTE_WORDS)]
    return draw_blocks(BITMAP_COLS, [pal[mem[SCREEN + i] >> 8 * b & 255]
                                     for i in range(PIC_WORDS)
                                     for b in range(4)])


def foreground(mem: dict[int, int]) -> Callable[[int, int], bool]:
    """Whether the pixel at x and y of the picture is the foreground that
    hides a sprite behind it: of a glyph in the text or its underline, of
    a color that is not 0 in the chunky mode, or of a byte that is not 0
    in the bitmap mode. A cursor does not change which pixels are the
    glyph's."""
    mode, _, attrs = mode_of(mem[MODE])
    if mode == MODE_CHUNKY:
        size = WIDTH // CHUNKY_COLS
        return lambda x, y: mem[SCREEN + y // size * CHUNKY_COLS + x // size] >> 20 != 0
    if mode == MODE_BITMAP:
        dot = WIDTH // BITMAP_COLS

        def byte(x: int, y: int) -> bool:
            n = y // dot * BITMAP_COLS + x // dot
            return mem[SCREEN + n // 4] >> 8 * (n % 4) & 255 != 0
        return byte
    font = font_at(mem, FONT_RAM if mem[FONT_BASE] == FONT_RAM else FONT_ROM)

    def glyph(x: int, y: int) -> bool:
        word = mem[SCREEN + y // H * COLS + x // W]
        if attrs and word & UNDERLINE and y % H in UNDER_ROWS:
            return True
        return bool(font[(word & 0xFF) * H + y % H] >> (W - 1 - x % W) & 1)
    return glyph


def draw_sprites(lines: Lines, mem: dict[int, int]) -> None:
    """Draws the sprites over lines, as niceemu's frame.zig does: sprite
    127 first, so that a lower number is in front, each pixel 2x2 of the
    picture at the signed x and y of its position, color 0 transparent.
    A sprite with BIT8 has 8 bits a pixel, in the bitmap mode's palette.
    The bits of the control word mirror and magnify a sprite, and put it
    behind the foreground, where the pixel of the screen hides the
    sprites under it too."""
    grid_rows, grid_cols = HEIGHT // SPRITE_BLOCK, WIDTH // SPRITE_BLOCK
    below = [bytes(line) for line in lines]
    is_fore = foreground(mem)
    for n in reversed(range(SPRITE_COUNT)):
        ctl = mem[SPRITES + 2 * n + 1]
        if not ctl & SHOW:
            continue
        pos = mem[SPRITES + 2 * n]
        x0 = (pos & 0xFFFF) - ((pos & 0x8000) << 1)
        y0 = (pos >> 16) - ((pos >> 16 & 0x8000) << 1)
        bit8 = bool(ctl & BIT8)
        if bit8:
            bmp = SPR_BMP + 128 * (ctl & 0x7E)
            pal = [rgb24(mem[PALETTE + i]) for i in range(PALETTE_WORDS)]
        else:
            bmp = SPR_BMP + 128 * (ctl & 0x7F)
            pal = [rgb24(mem[SPR_PAL + 16 * n + i]) for i in range(16)]
        mx = 2 if ctl & MAGNIFY_X else 1
        my = 2 if ctl & MAGNIFY_Y else 1
        for h in range(SPRITE_SIZE * my):
            gy = y0 + h
            if not 0 <= gy < grid_rows:
                continue
            r = SPRITE_SIZE - 1 - h // my if ctl & MIRROR_Y else h // my
            for g in range(SPRITE_SIZE * mx):
                c = SPRITE_SIZE - 1 - g // mx if ctl & MIRROR_X else g // mx
                if bit8:
                    idx = mem[bmp + 8 * r + c // 4] >> (8 * (c % 4)) & 0xFF
                else:
                    idx = mem[bmp + 4 * r + c // 8] >> (28 - 4 * (c % 8)) & 15
                gx = x0 + g
                if idx == 0 or not 0 <= gx < grid_cols:
                    continue
                for y in range(SPRITE_BLOCK * gy, SPRITE_BLOCK * (gy + 1)):
                    for x in range(SPRITE_BLOCK * gx, SPRITE_BLOCK * (gx + 1)):
                        hidden = ctl & BEHIND and is_fore(x, y)
                        lines[y][3 * x:3 * x + 3] = (
                            below[y][3 * x:3 * x + 3] if hidden else pal[idx])


def picture(mem: dict[int, int], strip: list[list[int]] | None) -> Lines:
    """The picture that the display shows of mem: the text, or the
    pixels of the mode of the mode word, the sprites over them when it
    shows them, and the rows of the debugger's strip over the screen's
    last rows, in the character ROM."""
    mode, sprites, attrs = mode_of(mem[MODE])
    if mode == MODE_CHUNKY:
        lines = draw_chunky(mem)
    elif mode == MODE_BITMAP:
        lines = draw_bitmap(mem)
    else:
        rom = font_at(mem, FONT_ROM)
        font = font_at(mem, FONT_RAM) if mem[FONT_BASE] == FONT_RAM else rom
        lines = draw(screen_rows(mem), (mem[SCR_REGS], mem[SCR_REGS + 1],
                                        mem[SCR_REGS + 2]), font, attrs)
    if sprites:
        draw_sprites(lines, mem)
    if strip is not None:
        lines[HEIGHT - len(strip) * H:] = draw(strip, (0, 0, 0),
                                               font_at(mem, FONT_ROM))
    return lines


def write_png(path: str, lines: Lines) -> None:
    def chunk(kind: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))
    raw = b"".join(b"\0" + line for line in lines)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", WIDTH, len(lines),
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
        mem, regs, stop, code = read_board(args)
    else:
        if not args.file:
            p.error("give a program, or a board's link")
        if not os.path.exists(NICEEMU):
            sys.exit(f"screenshot.py: {NICEEMU} is missing; run "
                     "make -C nice_cpu/emulator build")
        mem, regs, stop = run(args)
        if args.debugger:
            # The instruction at the PC and its constant words, in a second run
            mem, regs, stop = run(args, [f"0x{regs[15]:X}:4"])
        code = mem
    strip = strip_rows(regs, stop, code) if args.debugger else None
    write_png(args.output, picture(mem, strip))

if __name__ == "__main__":
    main()
