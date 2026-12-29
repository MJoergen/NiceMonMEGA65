#!/usr/bin/env python3
"""Fill in and check SSH.BIN, the SSH client for a program's RAM (issue #250).

The image is a .bin file at 0x4C400 (tls/ssh_ram.nasm; doc/SSH.md, "The
image in RAM"), with the header of the TLS image: the magic word, the
interface, the length in words, and the number of its vectors. Its last
word, which the length counts, is the checksum: the sum of its words and
of its address is 0, as the monitor's ssh_image checks it.

  ssh_image.py fill IN OUT
      IN, as the assembler wrote it, with the checksum after its last
      word, written to OUT
  ssh_image.py check FILE
      checks the image's addresses, header, and checksum, and prints its
      length and its interface

Exits with status 1 when a check fails. Only the Python standard library
is used.
"""

import sys
from typing import Dict

BASE = 0x4C400                          # as SSH_RAM of monitor/common.nasm
END = 0x4DC00                           # the end of a program's RAM on the Nexys4DDR
MAGIC = 0x534C544E


def read(path: str) -> Dict[int, int]:
    with open(path) as f:
        return {int(a, 16): int(w, 16) for a, w in (line.split() for line in f if line.strip())}


def check(words: Dict[int, int], extra: int = 0) -> None:
    """The header and the addresses of an image that lacks extra words."""
    if sorted(words) != list(range(BASE, BASE + len(words))):
        raise SystemExit(f"ssh_image.py: the words are not from {BASE:#x} on with no gap")
    if words[BASE] != MAGIC or words[BASE + 2] != len(words) + extra:
        raise SystemExit("ssh_image.py: no header, or another length")
    if BASE + len(words) + extra > END:
        raise SystemExit(f"ssh_image.py: {len(words) + extra} words, past {END:#x}")


def main() -> None:
    if len(sys.argv) == 4 and sys.argv[1] == "fill":
        words = read(sys.argv[2])
        check(words, 1)
        last = -(BASE + sum(words.values())) & 0xFFFFFFFF
        with open(sys.argv[2]) as f, open(sys.argv[3], "w") as g:
            g.write(f.read().rstrip("\n") + f"\n{BASE + len(words):08X} {last:08X}\n")
    elif len(sys.argv) == 3 and sys.argv[1] == "check":
        words = read(sys.argv[2])
        check(words)
        if (BASE + sum(words.values())) & 0xFFFFFFFF:
            raise SystemExit("ssh_image.py: the checksum does not fit")
        iface = words[BASE + 1]
        print(f"{sys.argv[2]}: {len(words)} words, layout {iface >> 16}, {iface & 0xFFFF} entries")
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
