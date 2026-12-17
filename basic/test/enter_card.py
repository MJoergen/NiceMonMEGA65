#!/usr/bin/env python3
"""Put the files of BASIC's test enter on its two cards (issue #218).

Usage: test/enter_card.py HELLO.bin IMG0 IMG1

IMG0 is a copy of ../monitor/build/fat/path.img, a FAT32 image with the
folder NICE and GAMES in it, and IMG1 one of super.img, which has NICE
alone. The script writes with mtools:
- on IMG0, the program X.BAS in NICE and another X.BAS in GAMES, and
  beside that BAD.BAS, whose second line has no number, R.BIN, a word at
  0x41000, and P.BIN, a copy of HELLO.bin, a program at 0x40000; and X.BAS
  and P.BIN in a folder of 130 Bs in one of 130 As, whose path is longer
  than the current folder's may be.
- on IMG1, X.BAS in GAMES, and the empty folder ONLY1, which IMG0 does
  not have.
Only the Python standard library is used.
"""

import os
import subprocess
import sys
import tempfile

LONG = "A" * 130
DEEP = LONG + "/" + "B" * 130


def program(where: str) -> bytes:
    return f'10 PRINT "X OF {where}"\n'.encode()


def put(img: str, tmp: str, folders: list[str], files: dict[str, bytes]) -> None:
    for folder in folders:
        subprocess.run(["mmd", "-i", img, "::NICE/" + folder], check=True)
    path = os.path.join(tmp, "file")
    for name, data in files.items():
        with open(path, "wb") as f:
            f.write(data)
        subprocess.run(["mcopy", "-i", img, path, "::NICE/" + name], check=True)


def main() -> None:
    if len(sys.argv) != 4:
        sys.exit(str(__doc__).split("\n\n")[1])
    with open(sys.argv[1], "rb") as f:
        hello = f.read()
    with tempfile.TemporaryDirectory() as tmp:
        put(sys.argv[2], tmp, [LONG, DEEP], {
            "X.BAS": program("NICE"),
            "GAMES/X.BAS": program("GAMES"),
            "GAMES/BAD.BAS": b'10 PRINT "BEFORE"\nPRINT "NO NUMBER"\n',
            "GAMES/R.BIN": b"00041000 0000C0DE\n",
            "GAMES/P.BIN": hello,
            DEEP + "/X.BAS": program("THE LONG PATH"),
            DEEP + "/P.BIN": hello,
        })
        put(sys.argv[3], tmp, ["GAMES", "ONLY1"], {"GAMES/X.BAS": program("SLOT 1")})


if __name__ == "__main__":
    main()
