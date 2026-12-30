#!/usr/bin/env python3
"""Check BASIC's DIS of a file of the SD card (issue #273).

Usage: test/disfile.py NICEEMU ROM.bin PROGRAM.bin CARD.img

PROGRAM.bin is test/dis.nasm, assembled at 0x40000, and CARD.img a FAT32
image with the folder NICE, of which a copy gets the files. The rows of
DIS "PROG" must be those that dis.py computes with nicedis.py for the
program in memory: all of them, from an address, and a number of them.
GAPS.BIN has two blocks of addresses, of which the first ends in the
middle of an instruction, lines that are no ADDR WORD, blank lines, and
CR LF, and LOW.BIN a block with addresses below the program's RAM, a jump
back, and words of four digits. A program's DIS waits for no key. Typed,
it waits after each page, whose rows must fit the screen with the row of
the pager, and the pages must have every row, with the space bar and with
RETURN; Q, CTRL-C, and N end it, and close the file. Nothing is loaded: the
program in memory stays, and so does the address where DIS alone goes on.
Then the errors. Exits with status 1 when a check fails. Only the Python
standard library, nice_cpu's assembler, and mtools are used.
"""

import os
import shutil
import subprocess
import sys
import tempfile
from typing import Dict, List

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dis as board_dis  # noqa: E402

STEPS = 60_000_000
PROMPT = "SPACE page, RETURN line, Q quit"
SCREEN_ROWS = 32
COLUMNS = 80
CUT = 0x02200030            # SUB[M] R0, R0, c, whose c is missing in GAPS.BIN
GAPS = (";a comment\r\n\r\n00040010 0cc00122\r\n  00040011\t0003f680  \r\n"
        "00040012 022000b0\r\n00040013 00000020\r\n"
        f"00040014 {CUT:08x}\r\n"
        "00050000 0d220020\r\n00050001 3c9ffffe\r\n12345678 123456789\r\n00050002 0")
LOW = "0000 0d220020\n0001 0CC00122\n0002 3c9ffffd\n"


def words_of(text: str) -> Dict[int, int]:
    """The words of a .bin file's lines."""
    return {int(a, 16): int(w, 16) for a, w in (line.split() for line in text.splitlines())}


def texts(words: Dict[int, int], start: int) -> List[str]:
    """The rows of DIS of the words from start."""
    return [board_dis.row_text(r, words) for r in board_dis.rows(words, start)]


class Board:
    """BASIC in niceemu, with a card."""

    def __init__(self, emu: str, rom: str, card: str, tmp: str) -> None:
        self.emu, self.rom, self.card, self.tmp = emu, rom, card, tmp
        self.failed = 0

    def run(self, keys: str) -> List[str]:
        """The lines that BASIC prints for the keys, a pager's prompt as a
        line of its own, PROMPT."""
        path = os.path.join(self.tmp, "keys.txt")
        with open(path, "w", encoding="latin-1", newline="") as f:
            f.write(keys)
        run = subprocess.run([self.emu, "-n", str(STEPS), "-i", path, "--sd0", self.card,
                              self.rom], capture_output=True, check=False)
        out = run.stdout.decode("latin-1")
        out = out.replace(PROMPT + "\r" + " " * len(PROMPT) + "\r", PROMPT + "\r\n")
        return out.replace("\r\n", "\n").split("\n")

    def rows(self, cmd: str, keys: str = "") -> List[str]:
        """The lines between the statement cmd, typed, and READY."""
        lines = self.run(f"{cmd}\r{keys}HALT\r")
        at = lines.index(cmd) + 1
        return lines[at:lines.index("READY.", at)]

    def check(self, what: str, got: object, want: object) -> None:
        if got != want:
            self.failed += 1
            print(f"FAIL basic disfile: {what}\n  want {want!r}\n  got  {got!r}")


def pages(rows: List[str]) -> List[List[str]]:
    """The rows of each page, up to a prompt."""
    out: List[List[str]] = [[]]
    for row in rows:
        if row == PROMPT:
            out.append([])
        else:
            out[-1].append(row)
    return out


def height(rows: List[str]) -> int:
    """The rows of the screen that the rows take."""
    return sum(len(row) // COLUMNS + 1 for row in rows)


def main() -> None:
    emu, rom, program, base = sys.argv[1:5]
    with open(program) as f:
        words = words_of(f.read())
    full = texts(words, board_dis.START)
    with tempfile.TemporaryDirectory() as tmp:
        card = os.path.join(tmp, "card.img")
        shutil.copyfile(base, card)
        files = {"GAPS.BIN": GAPS, "LOW.BIN": LOW, "EMPTY.BIN": "", "TEXT.BAS": '10 PRINT "A"\n20 END\n'}
        for name, text in files.items():
            path = os.path.join(tmp, name)
            with open(path, "w", newline="") as f:
                f.write(text)
            subprocess.run(["mcopy", "-i", card, path, "::NICE/" + name], check=True)
        subprocess.run(["mcopy", "-i", card, program, "::NICE/PROG.BIN"], check=True)
        b = Board(emu, rom, card, tmp)

        # In a program, with no key
        def in_program(cmd: str) -> List[str]:
            lines = b.run(f"10 {cmd}\rRUN\rHALT\r")
            at = lines.index("RUN") + 1
            return lines[at:lines.index("READY.", at)]
        b.check("the whole program", in_program('DIS "PROG"'), full)
        some = board_dis.rows(words)[40:52]
        b.check("from an address, 12 of them",
                in_program(f'DIS "PROG.BIN", 0x{some[0][0]:x}, 12'),
                [board_dis.row_text(r, words) for r in some])
        gaps = {0x40010: 0x0cc00122, 0x40011: 0x0003f680, 0x40012: 0x022000b0, 0x40013: 0x20}
        block2 = {0x50000: 0x0d220020, 0x50001: 0x3c9ffffe, 0x50002: 0}
        cut = f"00040014 {CUT:08x}{' ' * 27}  .DAT 0x{CUT:08x} ; cut off"
        first, second = texts(gaps, 0x40010) + [cut], texts(block2, 0x50000)
        skipped = ["Lines skipped: 2, first line 1"]
        b.check("two blocks", in_program('DIS "GAPS"'), first + [""] + second + skipped)
        b.check("the second block", in_program('DIS "GAPS", 0x40015'), second + skipped)
        b.check("N at a block's end", in_program('DIS "GAPS", 0, 4'), first)
        b.check("an address after the file", in_program('DIS "GAPS", 0x60000'), skipped)
        b.check("low addresses", in_program('A$ = "LOW": DIS A$ + ".BIN"'),
                texts(words_of(LOW), 0))
        b.check("an empty file", in_program('DIS "EMPTY": PRINT "ON"'), ["ON"])
        b.check("a text", in_program('DIS "TEXT.BAS"'), ["Lines skipped: 2, first line 1"])

        # Typed, with the pager
        rows = pages(b.rows('DIS "PROG"', " " * 20))
        b.check("the pages' rows", sum(rows, []), full)
        b.check("a page fits the screen", [height(p) < SCREEN_ROWS for p in rows], [True] * len(rows))
        b.check("the pages are full", [height(p) >= SCREEN_ROWS - 4 for p in rows[:-1]],
                [True] * (len(rows) - 1))
        rows = pages(b.rows('DIS "PROG"', "\rx\rQ"))
        k = len(rows[0])
        b.check("RETURN, twice, and Q", rows, [full[:k], full[k:k + 1], full[k + 1:k + 2], []])
        n = len(rows[0]) + 3
        b.check("N on the second page", pages(b.rows(f'DIS "PROG", 0, {n}', " ")),
                [full[:k], full[k:n]])
        b.check("N of a page", pages(b.rows(f'DIS "PROG", 0, {k}')), [full[:k]])
        b.check("N = 0", b.rows('DIS "PROG", 0, 0'), [])

        # What stays, and the file closed after each end. The poll of the
        # break key takes a key at each read before the first page is
        # full, so that the x before it let CTRL-C come at the pager.
        lines = b.run('10 PRINT "KEPT"\rDIS 0x40000, 1\rDIS "PROG"\rqDIS "PROG", 0, 1\r'
                      'DIS "PROG"\r' + "x" * 20 + '\003DIS "PROG"\rq'
                      'DOPEN#1, "PROG.BIN": DOPEN#2, "PROG.BIN": PRINT "BOTH OPEN"\r'
                      'DCLOSE\rLIST\rDIS , 1\rHALT\r')
        b.check("the files closed", "BOTH OPEN" in lines, True)
        b.check("CTRL-C", lines[lines.index("Break") - 1], PROMPT)
        b.check("the program kept", '10 PRINT "KEPT"' in lines[lines.index("LIST"):], True)
        at = lines.index("DIS , 1") + 1
        b.check("DIS alone goes on in memory", lines[at][:8] in ("00040001", "00040002", "00040003",
                                                                 "00040004"), True)

        # The errors, and the memory's DIS
        usage = [line for line in b.rows("DIS 1 2") if line]
        b.check("the lines of HELP", [usage[0], len(usage)], ["Syntax error", 3])
        for cmd in ('DIS "PROG" 5', 'DIS "PROG",', 'DIS 5 "PROG"', 'DIS "PROG", 1, 2, 3', "DIS 1, 2, 3",
                    'DIS "PROG", , 2', "DIS 5,", "DIS = 5"):
            b.check(cmd, b.rows(cmd), usage)
        b.check("an IP address", b.rows('DIS "PROG", "1.2.3.4"'), usage)
        b.check("no file", b.rows('DIS "NOPE"'), ["File error 21, no such file"])
        b.check("no name", b.rows('DIS ""'), ["File error 20, not a valid name"])
        failed = b.failed
    if failed:
        sys.exit(1)
    print(f"PASS basic disfile: {len(full)} rows")


if __name__ == "__main__":
    main()
