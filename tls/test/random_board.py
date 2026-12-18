#!/usr/bin/env python3
"""random_fill on a board, and the statistics of its bytes (doc/TLS.md,
stage 1, step 6).

Usage:
    tls/test/random_board.py (--eth HOST[:PORT] | --port DEVICE)
                             [--rom FILE] [--runs N] [--out FILE]
    tls/test/random_board.py --read FILE

    It writes the ROM, build/rom.bin by default, into the board's ROM over
    the link, with test/random_board.nasm at 0x40000, starts the monitor,
    and types SYS 0x40000. The program fills 65536 words with random_fill,
    256K bytes, and stops at a breakpoint while the script reads them,
    then fills them again: N runs (--runs, default 4, so 1 MB). --out FILE
    writes the bytes, as NIST's ea_non_iid and ent read them; --read FILE
    reads such a file instead of a board.

    It prints ent's statistics of the bytes: their entropy in bits a byte,
    the chi-square of their counts, with its 1% and 99% points for 255
    degrees of freedom, their mean, the estimate of pi from pairs of 3
    bytes, and the serial correlation of each byte with the next. Only the
    MEGA65's ROM takes the TLS image and the writes.
"""

import argparse
import math
import os
import subprocess
import sys
import tempfile
import time

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "tools"))

from lib.boardlink import Link, LinkError, add_arguments, fail, open_link  # noqa: E402
from lib.load import load_words, read_bin, start, wait_ready  # noqa: E402

PROGRAM = os.path.join(REPO, "tls", "test", "random_board.nasm")
RUNTIME = os.path.join(REPO, "nice_cpu", "runtime", "start_mon.nasm")
MON = os.path.join(REPO, "monitor", "mon.nasm")
LIB = os.path.join(REPO, "nice_cpu", "runtime", "lib.nasm")
MULDIV = os.path.join(REPO, "nice_cpu", "runtime", "muldiv_mpu.nasm")
NICEASM = os.path.join(REPO, "nice_cpu", "assembler", "niceasm.py")
BUF = 0x41000
WORDS = 0x10000
RUN_TIMEOUT = 60.0      # 65536 words take some 270M instructions, 3 s


def build() -> tuple[list[tuple[int, int]], int]:
    """The program's words, and the address of rb.done."""
    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "rb.nasm")
        with open(src, "w") as f:
            for name in (RUNTIME, PROGRAM, MON, LIB, MULDIV):
                with open(name) as g:
                    f.write(g.read())
        out, sym = os.path.join(tmp, "rb.bin"), os.path.join(tmp, "rb.sym")
        subprocess.run([sys.executable, NICEASM, "-o", out, "--symbols", sym, src],
                       check=True)
        words = read_bin(out)
        with open(sym) as g:
            syms = {name: int(addr, 16) for addr, name in
                    (line.split() for line in g if line.strip())}
    return words, syms["rb.done"]


def record(link: Link, rom: str, runs: int) -> bytes:
    words, done = build()
    load_words(link, read_bin(rom) + words, rom=True, monitor=True)
    link.set_breaks([done])
    start(link, rom=True)
    wait_ready(link)
    link.send_console(b"SYS 0x40000\r")
    data = bytearray()
    for run in range(runs):
        pauses = link.pauses
        end = time.monotonic() + RUN_TIMEOUT
        begin = time.monotonic()
        while link.pauses == pauses:
            if time.monotonic() > end:
                fail("random_fill did not end: no TLS image in the ROM?")
            link.poll(0.1)
        took = time.monotonic() - begin
        for a in range(BUF, BUF + WORDS, 1024):
            for w in link.read(a, 1024):
                data += w.to_bytes(4, "little")
        print(f"run {run + 1}: {WORDS} words in {took:.1f} s", file=sys.stderr)
        link.step(0x10)                 # over the breakpoint, the ROM shown
        link.control(0)
    link.set_breaks([])
    return bytes(data)


def stats(data: bytes) -> None:
    n = len(data)
    counts = [0] * 256
    for b in data:
        counts[b] += 1
    entropy = -sum(c / n * math.log2(c / n) for c in counts if c)
    chi = sum((c - n / 256) ** 2 / (n / 256) for c in counts)
    mean = sum(i * c for i, c in enumerate(counts)) / n
    inside = total = 0
    for i in range(0, n - 5, 6):
        x = int.from_bytes(data[i:i + 3], "big") / 2**24
        y = int.from_bytes(data[i + 3:i + 6], "big") / 2**24
        inside += x * x + y * y <= 1
        total += 1
    pi = 4 * inside / total
    s1 = sum(data)
    s2 = sum(b * b for b in data)
    s12 = sum(data[i] * data[i + 1] for i in range(n - 1)) + data[-1] * data[0]
    corr = (n * s12 - s1 * s1) / (n * s2 - s1 * s1)
    print(f"{n} bytes")
    print(f"entropy {entropy:.6f} bits a byte (8 at best)")
    print(f"chi-square {chi:.1f}, for 255 degrees of freedom 205.9 to 310.5 "
          f"between its 1% and 99% points")
    print(f"mean {mean:.4f} (127.5 at best)")
    print(f"pi {pi:.6f}, {100 * abs(pi - math.pi) / math.pi:.3f}% off")
    print(f"serial correlation {corr:.6f} (0 at best)")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0],
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    line = add_arguments(parser)
    line.required = False
    parser.add_argument("--rom", default=os.path.join(REPO, "build", "rom.bin"),
                        help="the ROM to write, with the TLS image (default build/rom.bin)")
    parser.add_argument("--runs", type=int, default=4, metavar="N",
                        help="N runs of 256K bytes (default 4)")
    parser.add_argument("--out", metavar="FILE", help="write the bytes")
    parser.add_argument("--read", metavar="FILE", help="read the bytes of FILE, not a board")
    args = parser.parse_args()
    if args.read:
        with open(args.read, "rb") as f:
            data = f.read()
    else:
        link = open_link(args)
        try:
            data = record(link, args.rom, args.runs)
        except LinkError as e:
            fail(str(e))
        link.close()
    if args.out:
        with open(args.out, "wb") as f:
            f.write(data)
    stats(data)


if __name__ == "__main__":
    main()
