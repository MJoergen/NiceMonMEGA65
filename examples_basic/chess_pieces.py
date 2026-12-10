#!/usr/bin/env python3
"""Draw the pieces of chess.bas from the chess symbols of DejaVu Sans.

chess.bas draws its board with pieces of a font of its own, which it
writes into the font RAM: a piece is 64x64 pixels, 4 by 2 glyphs of
16x32. This script draws the six black chess symbols of DejaVu Sans,
U+265F to U+265A, pawn to king, each scaled to a height of its own and
standing on the same row, and writes them as the DATA lines at the end
of chess.bas, after the REM lines that begin with
"REM THE PIECES, PAWN TO KING, FROM DEJAVU SANS".

The DATA of each piece is: 1 when its right half is the mirror image of
its left half, as for all but the knight, and then only the left 32
pixels of each row are given, else 0; the top row; and then the rows,
from the top, as strings. A run of N pixels is the character
CHR$(48 + N), and the runs are off and on in turn from the left, so a
row that starts with a pixel on starts with a run of 0. A / ends a row,
and a row with no runs repeats the row before. The string "." ends the
piece. A symmetric piece is made so by mirroring its left half.

DejaVu Sans is free, under the Bitstream Vera license with changes in
the public domain (https://dejavu-fonts.github.io/License.html).

Needs Pillow and the font, as on Debian and Ubuntu the packages
python3-pil and fonts-dejavu-core.

Usage (in examples_basic/):
    python3 chess_pieces.py              # prints the DATA lines
    python3 chess_pieces.py --write      # puts them into chess.bas
    python3 chess_pieces.py --check      # exits 1 when chess.bas differs
"""

import argparse
import re
import sys

from PIL import Image, ImageDraw, ImageFont

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'
# pawn to king: the symbol and its height in pixels
PIECES = [(0x265F, 40), (0x265E, 50), (0x265D, 52),
          (0x265C, 46), (0x265B, 52), (0x265A, 54)]
KNIGHT = 0x265E
SIZE = 64        # the pixels of a square, across and down
BOTTOM = 59      # the row below each piece
WIDTH = 120      # the most characters of a string of DATA
HEADER = 'REM THE PIECES, PAWN TO KING, FROM DEJAVU SANS'


def draw(font: ImageFont.FreeTypeFont, symbol: int,
         height: int) -> tuple[list[list[bool]], int]:
    """The rows of the piece, from its top row, and that row."""
    big = Image.new('L', (400, 400), 0)
    ImageDraw.Draw(big).text((100, 100), chr(symbol), font=font, fill=255)
    box = big.getbbox()
    assert box is not None
    big = big.crop(box)
    width = round(big.width * height / big.height)
    small = big.resize((width, height), Image.Resampling.LANCZOS)
    left, top = (SIZE - width) // 2, BOTTOM - height
    rows = []
    for y in range(height):
        row = [False] * SIZE
        for x in range(width):
            value = small.getpixel((x, y))
            assert isinstance(value, int)
            row[left + x] = value >= 128
        rows.append(row)
    return rows, top


def runs(row: list[bool]) -> str:
    """The row as runs of pixels, off first, with a run of 0 for a blank
    row, so that it is not taken as a repeat."""
    lengths, lit, count = [], False, 0
    for pixel in row:
        if pixel == lit:
            count += 1
        else:
            lengths.append(count)
            lit, count = pixel, 1
    if lit:
        lengths.append(count)
    return ''.join(chr(48 + n) for n in lengths or [0])


def data(font_file: str) -> list[str]:
    """The DATA statements of the six pieces, without line numbers."""
    font = ImageFont.truetype(font_file, 140)
    statements = []
    for symbol, height in PIECES:
        rows, top = draw(font, symbol, height)
        mirror = symbol != KNIGHT
        if mirror:
            rows = [row[:SIZE // 2] for row in rows]
        codes = ['/' if i and row == rows[i - 1] else runs(row) + '/'
                 for i, row in enumerate(rows)]
        strings, string = [], ''
        for code in codes:
            if len(string) + len(code) > WIDTH:
                strings.append(string)
                string = ''
            string += code
        strings.append(string)
        for i, string in enumerate(strings):
            assert '"' not in string and ',' not in string
            head = f'{int(mirror)}, {top}, ' if i == 0 else ''
            tail = ', "."' if i == len(strings) - 1 else ''
            statements.append(f'DATA {head}"{string}"{tail}')
    return statements


def with_data(program: str, statements: list[str]) -> str:
    """The program with its DATA of the pieces replaced, the lines
    numbered on by 10 from the REM lines before them."""
    lines = program.splitlines()
    start = next((i for i, line in enumerate(lines) if HEADER in line), None)
    if start is None:
        sys.exit(f'chess_pieces.py: no line with "{HEADER}"')
    end = start
    while end < len(lines) and re.match(r'\s*\d+ REM ', lines[end]):
        end += 1
    number = int(lines[end - 1].split()[0])
    numbered = [f'{number + 10 * (i + 1):4d} {statement}'
                for i, statement in enumerate(statements)]
    return '\n'.join(lines[:end] + numbered) + '\n'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--font', default=FONT, help='DejaVu Sans, a .ttf')
    parser.add_argument('--program', default='chess.bas')
    group = parser.add_mutually_exclusive_group()
    group.add_argument('--write', action='store_true',
                       help='put the DATA lines into the program')
    group.add_argument('--check', action='store_true',
                       help='exit 1 when the program has other DATA lines')
    args = parser.parse_args()
    statements = data(args.font)
    if not (args.write or args.check):
        print('\n'.join(statements))
        return
    with open(args.program, encoding='ascii') as file:
        program = file.read()
    new = with_data(program, statements)
    if args.check:
        if new != program:
            sys.exit(f'chess_pieces.py: the pieces of {args.program} differ')
        print(f'{args.program} has these pieces')
        return
    with open(args.program, 'w', encoding='ascii') as file:
        file.write(new)


if __name__ == '__main__':
    main()
