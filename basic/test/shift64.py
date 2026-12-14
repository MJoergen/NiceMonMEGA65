#!/usr/bin/env python3
"""Move the addresses of a test's input for a board with 64K words of RAM.

Usage: shift64.py < INPUT > OUTPUT

BASIC's program starts at 0x10000 on a board with 64K words of RAM, and
at 0x8000 on any other (issue #212). So each address of the input from
0x8000 to 0xDFFF, written with 4 digits after 0x, moves up by 0x8000, and
so does 0x10000. A line that LOAD reads, an address of 4 digits and a
word, moves too. The rest of the input stays. Only the Python standard
library is used.
"""

import re
import sys

ADDRESS = re.compile(rb"0x([89A-Da-d][0-9A-Fa-f]{3}|10000)(?![0-9A-Fa-f])")
LOADED = re.compile(rb"(^|\r)([89A-D][0-9A-F]{3})(?= [0-9A-F]+\r)")

text = sys.stdin.buffer.read()
text = ADDRESS.sub(lambda m: b"0x%X" % (int(m[1], 16) + 0x8000), text)
text = LOADED.sub(lambda m: m[1] + b"%X" % (int(m[2], 16) + 0x8000), text)
sys.stdout.buffer.write(text)
