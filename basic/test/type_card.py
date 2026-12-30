#!/usr/bin/env python3
"""Put the files of BASIC's test type on two cards (issue #272).

Usage: test/type_card.py IMG0 IMG1

IMG0 and IMG1 are copies of ../monitor/build/fat/super.img, a FAT32
image with the folder NICE. The script writes these into NICE of IMG0
with mtools, as a PC writes them:
- PAGE.TXT: 70 lines, L1 to L70, ended by LF.
- P31.TXT and P32.TXT: 31 lines, which fill a page, and 32.
- ENDS.TXT: lines ended by CR LF, LF, and CR, with an empty line of
  each, and a last line with no end.
- WIDE.TXT: lines of 79, 80, 81, and 200 characters, each with END
  after it, an empty line after one of 80, and one of 80 with no end.
- TABS.TXT: a TAB at the start, after 1, 7, and 8 characters, and after
  79 and 80.
- WRAP.TXT: a line of 40 rows.
- BYTES.BIN: the bytes 0 to 255.
- PROG.BAS: a program.
- EMPTY.TXT: no bytes.
- SUB/IN.TXT: a line, in a folder.
and ONE.TXT, a line, into NICE of IMG1.
Only the Python standard library is used.
"""

import os
import subprocess
import sys
import tempfile


def lines(count: int) -> bytes:
    return b"".join(b"L%d\n" % n for n in range(1, count + 1))


FILES0 = {
    "PAGE.TXT": lines(70),
    "P31.TXT": lines(31),
    "P32.TXT": lines(32),
    "ENDS.TXT": b"CRLF\r\n\r\nLF\n\nCR\r\rLAST",
    "WIDE.TXT": (b"A" * 79 + b"\nEND\n" + b"B" * 80 + b"\r\nEND\n" + b"C" * 81 + b"\nEND\n"
                 + b"D" * 200 + b"\nEND\n" + b"E" * 80 + b"\n\nEND\n" + b"F" * 80),
    "TABS.TXT": (b"\tA\nB\tB\n1234567\tC\n12345678\tD\n"
                 + b"E" * 79 + b"\tE\n" + b"F" * 80 + b"\tF\n"),
    "WRAP.TXT": b"0123456789" * 320 + b"\n",
    "BYTES.BIN": bytes(range(256)),
    "PROG.BAS": b'10 PRINT "NOT LOADED"\n',
    "EMPTY.TXT": b"",
    "SUB/IN.TXT": b"IN SUB\n",
}
FILES1 = {"ONE.TXT": b"SLOT 1\n"}


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(str(__doc__).split("\n\n")[1])
    subprocess.run(["mmd", "-i", sys.argv[1], "::NICE/SUB"], check=True)
    with tempfile.TemporaryDirectory() as tmp:
        for img, files in ((sys.argv[1], FILES0), (sys.argv[2], FILES1)):
            for name, data in files.items():
                path = os.path.join(tmp, os.path.basename(name))
                with open(path, "wb") as f:
                    f.write(data)
                subprocess.run(["mcopy", "-i", img, path, "::NICE/" + name], check=True)


if __name__ == "__main__":
    main()
