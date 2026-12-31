#!/usr/bin/env python3
"""Encode the lines of BASIC's HELP for the ROM.

HELP's lines are the largest text of BASIC's image, about 11000
characters. basic/help.txt has them as they are shown, a line each, in
HELP's order, and this script writes them encoded, in little more than
half the bytes, as assembly that basic/Makefile joins into the image:

  basic_help.py HELP.TXT OUT.nasm

A line of HELP.TXT that starts with a ; is a comment. Every other line
is a line of HELP, of printable ASCII characters, with its blanks as
they are. The ROM shows the text after a line's syntax from column 20,
and the line may have at most 79 columns there: a character in the last
of the 80 moves the cursor to the next row, and the line's end would
then leave an empty one.

The encoding is by pairs. A line is bytes, its codes, up to a 0 byte:

  1 to PAIR - 1    a character, less CHAR, so 1 is a blank and 0x5F a ~
  PAIR to 0xFF     a pair of codes, each a character or a pair again

The pairs are found one at a time: the two codes that most often stand
side by side in the lines so far become a new code, which replaces them
everywhere, until the codes run out or a pair no longer saves a byte.
A pair never spans two lines. The lines follow each other with no gap,
and a 0 byte after the last one's ends the list.

OUT.nasm has three constants, HELP_CHAR, HELP_PAIR, and HELP_WORDS, the
words of the longest line with its 0; the pairs at HELP_PAIRS, two
bytes each, the second code first, as help_code of basic/basic.nasm
reads them; and the lines at HELP. Its bytes are packed as .ASCII_B
packs a text, the first in bits 7..0 of a word, for the byte window.

The script decodes what it wrote, as the ROM does, and fails unless the
lines come back. Only the Python standard library is used.
"""

import collections
import sys

CHAR = 0x1F             # a character's code is its ASCII code less this
PAIR = 0x7F - CHAR      # the first code that is a pair
LINE_MAX = 79           # the columns of a line as shown, one less than the screen's
TEXT_COL = 20           # the column of the texts, HELP_COL of basic.nasm
DEPTH_MAX = 16          # how deep the pairs may nest: help_code takes 2 words of stack a level
PER_LINE = 4            # the words of a .DAT line


def shown_width(line: str) -> int:
    """The columns of the line as help_line of basic.nasm shows it."""
    syntax, blanks, text = line.partition("  ")
    if not blanks:
        return len(line)
    return max(TEXT_COL, len(syntax) + 2) + len(text.lstrip(" "))


def read_lines(path: str) -> list[str]:
    """The lines of HELP in the file, checked."""
    lines = []
    with open(path) as f:
        for number, line in enumerate(f, 1):
            line = line.rstrip("\n")
            if line.startswith(";"):
                continue
            if not line:
                sys.exit(f"{path}:{number}: an empty line")
            if shown_width(line) > LINE_MAX:
                sys.exit(f"{path}:{number}: the line is shown in {shown_width(line)} columns,"
                         f" more than {LINE_MAX}")
            if line != line.rstrip():
                sys.exit(f"{path}:{number}: blanks at the end of the line")
            for c in line:
                if not 0x20 <= ord(c) <= 0x7E:
                    sys.exit(f"{path}:{number}: {c!r} is no printable ASCII character")
            lines.append(line)
    if not lines:
        sys.exit(f"{path}: no lines")
    return lines


def replace(codes: list[int], first: int, second: int, code: int) -> list[int]:
    """The codes with each first and second side by side replaced by code."""
    out = []
    i = 0
    while i < len(codes):
        if i + 1 < len(codes) and codes[i] == first and codes[i + 1] == second:
            out.append(code)
            i += 2
        else:
            out.append(codes[i])
            i += 1
    return out


def encode(lines: list[str]) -> tuple[list[list[int]], list[tuple[int, int]]]:
    """The codes of each line, and the pairs, the first of which is the
    code PAIR."""
    coded = [[ord(c) - CHAR for c in line] for line in lines]
    pairs: list[tuple[int, int]] = []
    for code in range(PAIR, 0x100):
        count: collections.Counter[tuple[int, int]] = collections.Counter()
        for codes in coded:
            count.update(zip(codes, codes[1:]))
        if not count:
            break
        # The most frequent pair, and of several the lowest, so that the
        # same lines always give the same bytes
        (first, second), n = min(count.items(), key=lambda item: (-item[1], item[0]))
        if n < 3:               # a pair costs 2 bytes, and saves one for each use
            break
        pairs.append((first, second))
        coded = [replace(codes, first, second, code) for codes in coded]
    return coded, pairs


def expand(code: int, pairs: list[tuple[int, int]], depth: int = 1) -> tuple[str, int]:
    """The characters of a code, as help_code expands it, and how deep
    its pairs nest."""
    if code < PAIR:
        return chr(code + CHAR), depth - 1
    first, second = pairs[code - PAIR]
    a, deep_a = expand(first, pairs, depth + 1)
    b, deep_b = expand(second, pairs, depth + 1)
    return a + b, max(deep_a, deep_b)


def pack(data: list[int]) -> list[int]:
    """The bytes as words, the first byte in bits 7..0, with 0 bytes up
    to a whole word."""
    data = data + [0] * (-len(data) % 4)
    return [data[i] | data[i + 1] << 8 | data[i + 2] << 16 | data[i + 3] << 24
            for i in range(0, len(data), 4)]


def dat(label: str, words: list[int]) -> list[str]:
    """The words as .DAT lines after their label."""
    rows = [label]
    for i in range(0, len(words), PER_LINE):
        rows.append(" " * 16 + ".DAT    " + ", ".join(f"0x{w:08X}" for w in words[i:i + PER_LINE]))
    return rows


def equ(name: str, value: str, comment: str) -> str:
    return f"{name:<16}.EQU    {value:<16}; {comment}"


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(str(__doc__).split("\n\n")[1])
    source, out = sys.argv[1:]
    lines = read_lines(source)
    coded, pairs = encode(lines)

    # What the ROM reads: the lines back from their bytes
    stream = [code for codes in coded for code in codes + [0]] + [0]
    back = []
    deepest = 0
    line = ""
    for code in stream[:-1]:
        if code == 0:
            back.append(line)
            line = ""
        else:
            text, depth = expand(code, pairs)
            line += text
            deepest = max(deepest, depth)
    if back != lines:
        sys.exit("basic_help.py: the encoded lines do not decode to the lines")
    if deepest > DEPTH_MAX:
        sys.exit(f"basic_help.py: the pairs nest {deepest} deep, more than {DEPTH_MAX}")

    pair_bytes = [code for first, second in pairs for code in (second, first)]
    rows = [
        "; The lines of HELP, encoded by pairs, as tools/basic_help.py wrote them from",
        f"; help.txt, which has the lines and is the file to edit: {len(lines)} lines of",
        f"; {sum(map(len, lines))} characters in {len(stream)} bytes, with {len(pairs)} pairs "
        f"that nest {deepest} deep.",
        "; help_lines and help_code of basic.nasm read them.",
        equ("HELP_CHAR", f"0x{CHAR:02X}", "a code below HELP_PAIR is a character less HELP_CHAR,"),
        equ("HELP_PAIR", f"0x{PAIR:02X}", "and one from HELP_PAIR up is a pair of codes"),
        equ("HELP_WORDS", str(max(map(len, lines)) + 1),
            "the characters of the longest line, and its 0"),
        "; The pairs, two bytes each, the second code first",
        *dat("HELP_PAIRS", pack(pair_bytes)),
        "; The lines, each up to a 0 byte, and a 0 byte after the last",
        *dat("HELP", pack(stream)),
    ]
    with open(out, "w") as f:
        f.write("\n".join(rows) + "\n")


if __name__ == "__main__":
    main()
