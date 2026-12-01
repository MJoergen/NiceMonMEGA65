#!/usr/bin/env python3
"""Put the files of BASIC's test data on a card (issue #180).

Usage: test/data_card.py IMG

IMG is a copy of ../monitor/build/fat/super.img, a FAT32 image with the
folder NICE. The script writes these into NICE with mtools, as a PC
writes them:
- CRLF.TXT: lines ended by CR LF, an empty line, and a last line with
  no end.
- LF.TXT: lines ended by LF.
- CR.TXT: lines ended by CR.
- LONG.TXT: a line of 300 characters, and a line after it.
- L255.TXT: a line of 80 characters, one of 256, whose last character
  is the first byte of a buffer of 112, and lines of 255 characters
  ended by LF, by CR LF, by CR, and by the end of the file.
- BYTES.BIN: the bytes 0 to 255.
- WORDS.BIN: FF FF FF FF, then 01 to 07, for BGET of 4, 1, 2, and 3
  bytes, and one too many.
- EMPTY.TXT: no bytes.
- MUSIC: a folder with two files, one of them with a long name, and the
  folder SUB.
- NOTHING: an empty folder.
Only the Python standard library is used.
"""

import os
import subprocess
import sys
import tempfile

FILES = {
    "CRLF.TXT": b"ONE\r\nTWO\r\n\r\nFOUR",
    "LF.TXT": b"A\nB\n",
    "CR.TXT": b"X\rY\r",
    "LONG.TXT": b"A" * 300 + b"\nEND\n",
    "L255.TXT": (b"P" * 80 + b"\n" + b"Q" * 256 + b"\n" + b"B" * 255 + b"\n"
                 + b"C" * 255 + b"\r\n" + b"D" * 255 + b"\r" + b"E" * 255),
    "BYTES.BIN": bytes(range(256)),
    "WORDS.BIN": b"\xff\xff\xff\xff\x01\x02\x03\x04\x05\x06\x07",
    "EMPTY.TXT": b"",
    "MUSIC/A Long Name Song.mp3": b"I" * 1234,
    "MUSIC/B.MP3": b"ID3" + bytes(97),
}
FOLDERS = ["MUSIC", "MUSIC/SUB", "NOTHING"]


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(str(__doc__).split("\n\n")[1])
    img = sys.argv[1]
    for folder in FOLDERS:
        subprocess.run(["mmd", "-i", img, "::NICE/" + folder], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name, data in FILES.items():
            path = os.path.join(tmp, os.path.basename(name))
            with open(path, "wb") as f:
                f.write(data)
            subprocess.run(["mcopy", "-i", img, path, "::NICE/" + name], check=True)


if __name__ == "__main__":
    main()
