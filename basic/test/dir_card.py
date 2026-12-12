#!/usr/bin/env python3
"""Put the files of BASIC's test dir on a card, for the colors of DIR.

Usage: test/dir_card.py IMG

IMG is a copy of ../monitor/build/fat/super.img, a FAT32 image with the
folder NICE. The script makes the folder NICE/KINDS with mtools, with a
file of each extension that has a color, in either case, files with
none, one whose name of more than 24 characters has a row of its own,
and a folder whose name ends in .BAS.
Only the Python standard library is used.
"""

import os
import subprocess
import sys
import tempfile

FILES = ["GAME.BAS", "prog.bin", "BASIC9.ROM", "Song.Wav", "NOTES.TXT", "BAS",
         "A name longer than 24 characters.bas", "X.BASE"]
FOLDERS = ["KINDS", "KINDS/OLD.BAS"]


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(str(__doc__).split("\n\n")[1])
    img = sys.argv[1]
    for folder in FOLDERS:
        subprocess.run(["mmd", "-i", img, "::NICE/" + folder], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        for n, name in enumerate(FILES):
            path = os.path.join(tmp, name)
            with open(path, "wb") as f:
                f.write(bytes(n + 1))
            subprocess.run(["mcopy", "-i", img, path, "::NICE/KINDS/" + name], check=True)


if __name__ == "__main__":
    main()
