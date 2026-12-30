#!/usr/bin/env python3
"""Put the files of BASIC's test dir on a card, for the colors of DIR.

Usage: test/dir_card.py IMG

IMG is a copy of ../monitor/build/fat/super.img, a FAT32 image with the
folder NICE. The script makes the folder NICE/KINDS with mtools, with a
file of each extension that has a color, in either case, files with
none, one whose name of more than 24 characters has a row of its own,
and a folder whose name ends in .BAS. The folder NICE/MANY has more
names than DIR sorts in one pass, in no order: 60 short ones, in either
case, two of 200 characters that differ in the last, two that DIR shows
alike, and a folder.
Only the Python standard library is used.
"""

import os
import subprocess
import sys
import tempfile

FILES = ["GAME.BAS", "prog.bin", "BASIC9.ROM", "Song.Wav", "NOTES.TXT", "BAS",
         "A name longer than 24 characters.bas", "X.BASE"]
FOLDERS = ["KINDS", "KINDS/OLD.BAS", "MANY", "MANY/File 30a"]
MANY = ["x" * 199 + "b", "caf\u00e9.txt", "caf\u00e8.txt"] + [
    f"{'File' if n % 2 else 'fILE'} {n:02}.txt" for n in
    (i * 37 % 60 for i in range(60))] + ["X" * 199 + "A"]


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(str(__doc__).split("\n\n")[1])
    img = sys.argv[1]
    for folder in FOLDERS:
        subprocess.run(["mmd", "-i", img, "::NICE/" + folder], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        for folder, names in (("KINDS", FILES), ("MANY", MANY)):
            for n, name in enumerate(names):
                path = os.path.join(tmp, "file")
                with open(path, "wb") as f:
                    f.write(bytes(n + 1))
                subprocess.run(["mcopy", "-i", img, path, f"::NICE/{folder}/{name}"],
                               check=True, env={**os.environ, "LC_ALL": "C.UTF-8"})


if __name__ == "__main__":
    main()
