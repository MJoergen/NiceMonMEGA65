"""The board's screen over the debug link: its words, and how they are read.

screenshot.py and nicemon.py view (view.py) share it. The words of a
picture are kept by the addresses that niceemu has them at, with the
screen from 0xFFFF0000 as the display shows it, so that the display
offset of a board does not matter to whoever draws them:

- the screen's registers, 0xFFFFFF80-87: the cursor, the font base, and
  the mode word;
- the screen, 2560 words of text, or 20480 of pixels, or 40960 in the
  high-resolution mode, from 0xFFFF0000;
- the fonts, at 0xFFFE0000 and 0xFFFE2000;
- the palette of the bitmap and the high-resolution mode at 0xFFFD2000,
  and the palettes of the rows of the latter at 0xFFFD3000;
- the sprites' positions and control words, palettes, and bitmaps, at
  0xFFFD0000, 0xFFFD1000, and 0xFFFD4000.

The link reaches them only while the core is paused, held, or halted
(nice_cpu's DEBUG.md section 3), so each read of a running core pauses it.

read_link() reads one picture in one pause, for screenshot.py. LinkSource
reads the same words again and again for a page that shows the screen as
it changes, and keeps each pause short (doc/VIEW.md):

- A visit is one pause of at most visit_words words, and a few more. The
  text screen fits one, and a picture of pixels takes 8, or 16 in the
  high-resolution mode.
- What is not known, or is newly shown, is read first: the whole screen
  when the mode changes, the font RAM when the font base selects it, and
  a sprite's palette and bitmap when it is first shown. Meanwhile the
  picture is held back, so that it comes complete, but for no more than
  HOLD_WORDS words, so that a program that keeps showing new sprites is
  seen.
- After that the screen is read in turn, and with it EXTRA_WORDS of the
  fonts, the palettes, and the bitmaps that show, in turn, as the link
  cannot tell whether they changed. The character ROM is read once.

changes() gives what changed since it was called last, as runs of words.
"""

from __future__ import annotations

import time
from collections.abc import Iterator
from contextlib import contextmanager

from lib.boardlink import (CONTROL, HALT_REASON, HALTED, HOLD, PAUSE, RAM,
                           REGS, Link, LinkError, fail)
# After boardlink, which puts nice_cpu's debugger/ on the path
from nicelink import ESC

COLS = 80
ROWS = 32
W    = 16
H    = 32
WIDTH  = COLS * W
HEIGHT = ROWS * H

# The screen, and its registers from the cursor's state at 0xFFFFFF80 to
# the mode word: the cursor at REGS_BASE to + 2, the font base, and the
# mode word (DEVICES.md sections 1.4, 1.8, and 1.10)
SCREEN      = 0xFFFF0000
PIC_WORDS   = 20480  # the words of a picture of the chunky or bitmap mode
HIRES_WORDS = 40960  # and of the high-resolution mode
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
# 1.13, and 13), and the bit of a word that underlines, in two rows of
# its cell
MODE_TEXT, MODE_CHUNKY, MODE_BITMAP, MODE_HIRES = 0, 1, 2, 3
MODE_SPRITES = 0x100
MODE_ATTRS   = 0x200
# Bit 10 gives each row of the high-resolution mode 16 colors of its own
MODE_ROW_PALS = 0x400
UNDERLINE    = 0x100
UNDER_ROWS   = (28, 29)
CHUNKY_COLS  = 160  # each pixel 8x8 of the picture
BITMAP_COLS  = 320  # each pixel 4x4, 4 a word, the leftmost in bits 7-0
HIRES_COLS   = 640  # each pixel 2x2, 8 a word, the leftmost in bits 3-0

# The block for video (DEVICES.md sections 1.12 and 13): the bitmap mode's
# palette, and the sprites' positions and control words, their palettes
# of 16 colors, and the 128 bitmaps of 32 rows of 4 words. A sprite's
# pixel is 2x2 pixels of the picture. A sprite with BIT8 has 8 bits a
# pixel, in the colors of the bitmap mode's palette: its image is the two
# bitmaps from its own with bit 0 cleared, 8 words a row, the leftmost
# pixel of a word in bits 7-0.
PALETTE      = 0xFFFD2000
PALETTE_WORDS = 256
# Word y is the palette p of row y of the high-resolution mode, in bits
# 3-0: the 16 colors from 16 * p (section 1.13)
ROW_PALS      = 0xFFFD3000
ROW_PALS_WORDS = 512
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
# The width and the height of a sprite, 7 bits each, 0 for none
WIDTH_SHIFT  = 14
HEIGHT_SHIFT = 21

# The words of a visit of LinkSource, those of the text screen, of the
# slices that the screen is read in, and of the fonts, palettes, and
# bitmaps that each visit reads after the screen
VISIT_WORDS = COLS * ROWS
CHUNK       = 256
EXTRA_WORDS = 256
# How long new words hold the picture back, in words read: a picture of
# pixels, the font RAM, and some sprites, or the largest picture and
# some sprites
HOLD_WORDS  = 49152

# A stop: ("PAUSED", 0) at the step limit, or ("HALTED", reason)
Stop = tuple[str, int]
Block = tuple[int, int]                 # an address and a number of words
Records = list[tuple[int, list[int]]]   # runs of words, each at an address


def mode_of(word: int) -> tuple[int, bool, bool]:
    """The mode of the mode word, whether it shows the sprites, and whether
    the text has its attributes, which the other modes have not. A word
    that is no mode shows the text, as in niceemu; a board keeps none."""
    if word & ~(MODE_SPRITES | MODE_ATTRS | MODE_ROW_PALS) > MODE_HIRES:
        return MODE_TEXT, False, False
    mode = word & 0xFF
    return (mode, bool(word & MODE_SPRITES),
            mode == MODE_TEXT and bool(word & MODE_ATTRS))


def row_pals_shown(word: int) -> bool:
    """Whether the mode word gives each row a palette of its own, which
    the high-resolution mode alone has."""
    return bool(word & MODE_ROW_PALS) and mode_of(word)[0] == MODE_HIRES


def sprite_lines(size: int, magnify: bool, mirror: bool) -> list[int]:
    """The column of a sprite's image that each column of the grid that the
    sprite covers shows, or the row for each row: size of them, its width
    or its height, or with size 0 as many as the image has, or twice as
    many when magnified (DEVICES.md section 13.2)."""
    n = size or SPRITE_SIZE * (2 if magnify else 1)
    lines = [k * SPRITE_SIZE // n for k in range(n)]
    return lines[::-1] if mirror else lines


def shown_words(mode: int) -> int:
    """The words of the screen that the display shows in the mode."""
    if mode == MODE_TEXT:
        return COLS * ROWS
    return HIRES_WORDS if mode == MODE_HIRES else PIC_WORDS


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
    return read_wrapped(link, offs, n, screen_size(link, offs))


def read_wrapped(link: Link, first: int, n: int, size: int) -> list[int]:
    """The n words of the screen from word first, mod its size."""
    words: list[int] = []
    while len(words) < n:
        addr = (first + len(words)) % size
        words += link.read(SCREEN + addr, min(n - len(words), size - addr))
    return words


def read_link(link: Link, debugger: bool = False
              ) -> tuple[dict[int, int], list[int], Stop | None,
                         dict[int, int]]:
    """Reads the words that picture() draws from a board over the link:
    the screen's registers, then the screen that the display shows, from
    the display offset when it is on, which the high-resolution mode
    ignores, and the fonts, the palette, or the sprites that they show. A running processor is paused for the reads,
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
        shown = shown_words(mode)
        if mem[SCR_REGS] & OFFSET_ON and mode != MODE_HIRES:
            for i, word in enumerate(read_shown(link, mem[SCR_OFFS], shown)):
                mem[SCREEN + i] = word
        else:
            get(SCREEN, shown)
        if mode == MODE_TEXT and mem[FONT_BASE] == FONT_RAM:
            get(FONT_RAM, FONT_WORDS)
        if mode == MODE_TEXT or debugger:
            get(FONT_ROM, FONT_WORDS)
        if mode in (MODE_BITMAP, MODE_HIRES):
            get(PALETTE, PALETTE_WORDS)
        if row_pals_shown(mem[MODE]):
            get(ROW_PALS, ROW_PALS_WORDS)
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


class QuickLink(Link):
    """link, with its receiver taking runs of bytes at a time, where that
    of nicelink.py takes one byte after another. The core is paused while
    the PC takes an answer apart, and a PC that is mostly idle runs
    slowly, so this makes the pauses shorter. It takes link's place."""

    def __init__(self, link: Link) -> None:
        super().__init__(link.transport)
        self.__dict__.update(link.__dict__)

    def _feed(self, data: bytes) -> None:
        at = 0
        while at < len(data):
            if self._state == 0:
                # Console bytes up to an ESC, or the end
                end = data.find(ESC, at)
                end = len(data) if end < 0 else end
                self.console += data[at:end]
            elif self._state == 2:
                # A packet up to its '#' or to an ESC that cuts it off
                end = data.find(b"#", at)
                end = len(data) if end < 0 else end
                cut = data.find(ESC, at, end)
                end = end if cut < 0 else cut
                self._packet += data[at:end]
            else:
                end = at
            # The byte that ends the run, and the others, one by one
            super()._feed(data[end:end + 1])
            at = end + 1


class Pause:
    """What paused() gives: the control register before it, whether the
    core ran and so was paused here, and after it, for how long."""

    def __init__(self, ctl: int) -> None:
        self.ctl = ctl
        self.here = not ctl & (HOLD | HALTED | PAUSE)
        self.seconds = 0.0


@contextmanager
def paused(link: Link) -> Iterator[Pause]:
    """Pauses a running core, and lets it go on at the end, also after an
    error of the link or Ctrl-C. A core that is held, halted, or paused
    already stays as it is, and so does one that stops at a breakpoint or
    halts just then."""
    pause = Pause(link.read_word(CONTROL))
    begin = time.monotonic()
    go_on = pause.here
    try:
        if pause.here:
            stops = len(link.breaks) + len(link.watches)
            pauses, halts = link.pauses, len(link.halts)
            link.control(PAUSE | (pause.ctl & RAM))
            wait_pause(link, pauses, halts)
            go_on = (len(link.halts) == halts and
                     len(link.breaks) + len(link.watches) == stops)
        yield pause
        if go_on:
            link.control(pause.ctl & RAM)
            go_on = False
    finally:
        try:
            if go_on:
                link.control(pause.ctl & RAM)
        except (LinkError, OSError):
            pass
        if pause.here:
            pause.seconds = time.monotonic() - begin


def wait_pause(link: Link, pauses: int, halts: int) -> None:
    """Waits for the notice that a requested pause ends in (DEBUG.md
    section 6), after pauses and halts of them. If the notice was lost,
    the control register tells."""
    end = time.monotonic() + link.transport.answer_wait(0)
    while link.pauses == pauses and len(link.halts) == halts:
        if time.monotonic() >= end:
            if link.read_word(CONTROL) & (PAUSE | HALTED | HOLD):
                return
            raise LinkError("the core does not pause")
        link.poll(end - time.monotonic())


def merge(blocks: list[Block]) -> list[Block]:
    """The runs of words that the blocks make, in the order of their
    addresses."""
    runs: list[Block] = []
    for addr, n in sorted(blocks):
        if runs and sum(runs[-1]) == addr:
            runs[-1] = (runs[-1][0], runs[-1][1] + n)
        else:
            runs.append((addr, n))
    return runs


def chunks(addr: int, n: int) -> list[Block]:
    """The n words from addr in blocks of CHUNK."""
    return [(a, CHUNK) for a in range(addr, addr + n, CHUNK)]


FONT_ROM_BLOCKS = chunks(FONT_ROM, FONT_WORDS)


class LinkSource:
    """The words of the screen that the display shows, read over the link a
    part at a time, and what changed of them."""

    def __init__(self, link: Link, visit_words: int = VISIT_WORDS) -> None:
        self.link = link
        self.visit_words = visit_words
        self.size = 0                       # of the screen, once it is known
        self.blocks: dict[Block, list[int]] = {}
        self.restart()

    def restart(self) -> None:
        """Starts anew, for a page that has nothing yet: every word that
        shows is read again, but the character ROM, and the next changes()
        gives them all."""
        self.wanted: set[tuple[Block, int]] = set()
        self.pending: list[Block] = []
        self.records: Records = []
        self.whole = True
        self.held_back = 0
        self.screen_turn: list[Block] = []
        self.extra_turn: list[Block] = []

    def visit(self) -> tuple[Pause, float]:
        """Reads a part of the screen in one pause. Returns the pause, and
        how much of a whole picture was read, 0 to 1."""
        with paused(self.link) as pause:
            screen, extras = self._shown()
            left = self.visit_words
            part: list[Block] = []
            # What is new, those never read first
            self.pending.sort(key=lambda b: b in self.blocks)
            while self.pending and left > 0:
                part.append(self.pending.pop(0))
                left -= part[-1][1]
            fresh = set(part)
            read = sum(b in screen for b in part)
            if not self.pending:
                # Then the screen and the rest, each in turn
                turn = self._turn(self.screen_turn, list(screen), left, fresh)
                read += len(turn)
                part += turn
                part += self._turn(self.extra_turn, extras, EXTRA_WORDS, fresh)
            self._read(part)
        self.held_back += sum(n for _, n in part)
        return pause, read / len(screen)

    def changes(self) -> Records:
        """What changed since the last call, or everything that shows after
        a restart(), or nothing while the picture is held back."""
        if self.pending and (self.held_back < HOLD_WORDS or
                             any(b not in self.blocks for b in self.pending)):
            return []
        self.held_back = 0
        if self.whole:
            self.whole = False
            self.records = [(b[0], self.blocks[b]) for b in sorted(self.blocks)]
        records, self.records = self.records, []
        return records

    def word(self, addr: int) -> int:
        """A word of the screen's registers, as last read."""
        return self.blocks[(SCR_REGS, 8)][addr - SCR_REGS]

    def _shown(self) -> tuple[dict[Block, None], list[Block]]:
        """Reads the screen's registers and the sprites' positions and
        control words, and returns the blocks that they show: those of the
        screen, and the others. Those that did not show at the last visit
        are pending from here on."""
        self._read([(SCR_REGS, 8)])
        mode, sprites, _ = mode_of(self.word(MODE))
        text = mode == MODE_TEXT
        screen = chunks(SCREEN, shown_words(mode))
        extras: dict[Block, None] = {}
        fixed: list[Block] = []
        if text and self.word(FONT_BASE) == FONT_RAM:
            extras.update(dict.fromkeys(chunks(FONT_RAM, FONT_WORDS)))
        elif text:
            # Read once, as it never changes
            fixed = [b for b in FONT_ROM_BLOCKS if b not in self.blocks]
        if mode in (MODE_BITMAP, MODE_HIRES):
            extras[(PALETTE, PALETTE_WORDS)] = None
        if row_pals_shown(self.word(MODE)):
            extras.update(dict.fromkeys(chunks(ROW_PALS, ROW_PALS_WORDS)))
        if sprites:
            regs = (SPRITES, 2 * SPRITE_COUNT)
            self._read([regs])
            for n in range(SPRITE_COUNT):
                ctl = self.blocks[regs][2 * n + 1]
                if ctl & SHOW and ctl & BIT8:
                    extras[(PALETTE, PALETTE_WORDS)] = None
                    first = SPR_BMP + 128 * (ctl & 0x7E)
                    extras[(first, 128)] = extras[(first + 128, 128)] = None
                elif ctl & SHOW:
                    extras[(SPR_PAL + 16 * n, 16)] = None
                    extras[(SPR_BMP + 128 * (ctl & 0x7F), 128)] = None
        # The screen's words are new in another mode, the others when they
        # did not show before
        wanted = {(b, mode) for b in screen} | {(b, 0) for b in extras}
        wanted |= {(b, 0) for b in fixed}
        showing = {b for b, _ in wanted}
        new = {b for b, _ in wanted - self.wanted}
        self.pending = [b for b in self.pending
                        if b in showing and b not in new]
        self.pending += sorted(new)
        self.wanted = wanted
        return dict.fromkeys(screen), list(extras)

    @staticmethod
    def _turn(turn: list[Block], blocks: list[Block], words: int,
              done: set[Block]) -> list[Block]:
        """The next blocks for some words, of blocks in turn, without
        those done. turn has the blocks that are still to come in this
        round, and starts a new round when none is left."""
        shows = set(blocks)
        turn[:] = [b for b in turn if b in shows and b not in done]
        part: list[Block] = []
        started = False
        while words > 0:
            if not turn:
                if started:
                    break
                started = True
                turn[:] = [b for b in blocks
                           if b not in done and b not in part]
                continue
            part.append(turn.pop(0))
            words -= part[-1][1]
        return part

    def _read(self, blocks: list[Block]) -> None:
        """Reads the blocks, and records what changed of each, from the
        first to the last word of it that did."""
        for addr, n in merge(blocks):
            words = (self._screen(addr - SCREEN, n)
                     if SCREEN <= addr < SCREEN + HIRES_WORDS
                     else self.link.read(addr, n))
            for block in blocks:
                if not addr <= block[0] < addr + n:
                    continue
                new = words[block[0] - addr:block[0] - addr + block[1]]
                old = self.blocks.get(block)
                if new == old:
                    continue
                self.blocks[block] = new
                if old is None:
                    self.records.append((block[0], new))
                    continue
                diff = [i for i, w in enumerate(new) if w != old[i]]
                self.records.append((block[0] + diff[0],
                                     new[diff[0]:diff[-1] + 1]))

    def _screen(self, first: int, n: int) -> list[int]:
        """The n words of the picture from word first, from the display
        offset when it is on, but in the high-resolution mode, which
        ignores it. The size of the screen's memory, where the offset
        wraps, is found once."""
        if (not self.word(SCR_REGS) & OFFSET_ON
                or mode_of(self.word(MODE))[0] == MODE_HIRES):
            return self.link.read(SCREEN + first, n)
        offs = self.word(SCR_OFFS)
        if not self.size:
            self.size = screen_size(self.link, offs)
        return read_wrapped(self.link, offs + first, n, self.size)
