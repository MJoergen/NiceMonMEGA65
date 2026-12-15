#!/usr/bin/env python3
"""Record the raw samples of the board's source of noise, and estimate
how random they are (issue #230).

Usage:
    tools/noise.py (--eth HOST[:PORT] | --port DEVICE [--baud 230400])
                   [--runs N] [--bits K] [--out FILE] [--nist FILE]
    tools/noise.py --read FILE [--bits K] [--nist FILE]

    The source is the FPGA's XADC, which converts its temperature about a
    million times a second (synth/common/xadc_noise.vhd). 0xFFFFFF53 reads
    a count of its conversions in bits 31..16 and the last conversion in
    bits 15..0, whose top 12 bits are the ADC's.

    The script loads tools/noise.nasm at 0, with the ROM hidden, and runs
    it N times (--runs, default 1). Each run records 65536 conversions in
    a row, and the script reads them back over the link. --out FILE
    writes all of them, two bytes each, little-endian. --read FILE reads
    such a file instead of a board.

    It prints how the 12 bits are spread, how often each of the 16 bits
    is 1, and two estimates of the min-entropy of the low 8 bits of the
    word, which the generator takes, and of the low K bits of the ADC's
    conversion (--bits, default 4), from NIST SP 800-90B: that of
    the most common value (section 6.3.1), and that of a guess from the
    sample before. Each is in bits a sample, at the upper bound of its
    99% confidence. The full set of SP 800-90B's estimates is NIST's tool,
    ea_non_iid, on the file of --nist FILE: one byte a sample, bits 7..1
    of the word, those that the generator takes but bit 0, which is
    always 0, and which ea_non_iid reads with -v FILE 7.

    The first samples after a load of the bitstream are what the cold
    start mixes in, so a check that they differ from load to load is to
    load it again (make hwtest, or openFPGALoader) between two recordings,
    and compare their first lines.
"""

import argparse
import math
import os
import struct
import subprocess
import sys
import tempfile
import time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEASM = f"{REPO}/nice_cpu/assembler/niceasm.py"
PROGRAM = f"{REPO}/tools/noise.nasm"

from lib.boardlink import (Link, LinkError, add_arguments, fail,  # noqa: E402
                           open_link)
from lib.load import load_words, read_bin, start  # noqa: E402

# The addresses of tools/noise.nasm
MISSED  = 0x0FFF
BUF     = 0x1000
SAMPLES = 0x10000
RUN_TIMEOUT = 10.0  # 65536 conversions take about 70 ms


def record(link: Link, words: list[tuple[int, int]]) -> tuple[list[int], int]:
    """One run of the program: its samples and the conversions missed."""
    load_words(link, words)
    start(link)
    end = time.monotonic() + RUN_TIMEOUT
    while not link.halts:
        if time.monotonic() > end:
            fail("tools/noise.nasm did not halt: no conversions at "
                 "0xFFFFFF53, as in a bitstream without a source of noise")
        link.poll(0.1)
    link.halts.clear()
    missed = link.read_word(MISSED)
    data: list[int] = []
    for a in range(BUF, BUF + SAMPLES // 2, 1024):
        data += link.read(a, 1024)
    samples = []
    for w in data:
        samples += [w & 0xFFFF, w >> 16]
    return samples, missed


def upper(p: float, n: int) -> float:
    """The upper bound of the 99% confidence of a proportion p of n."""
    return min(1.0, p + 2.576 * math.sqrt(p * (1 - p) / max(1, n - 1)))


def mcv(symbols: list[int]) -> float:
    """The most-common-value estimate of SP 800-90B section 6.3.1."""
    counts: dict[int, int] = {}
    for s in symbols:
        counts[s] = counts.get(s, 0) + 1
    return -math.log2(upper(max(counts.values()) / len(symbols), len(symbols)))


def lag1(symbols: list[int]) -> float:
    """The min-entropy that a guess of each symbol from the one before
    leaves: the most common symbol after each, as a predictor would guess
    it."""
    pairs: dict[tuple[int, int], int] = {}
    for a, b in zip(symbols, symbols[1:]):
        pairs[(a, b)] = pairs.get((a, b), 0) + 1
    best: dict[int, int] = {}
    for (a, _), n in pairs.items():
        best[a] = max(best.get(a, 0), n)
    n = len(symbols) - 1
    return -math.log2(upper(sum(best.values()) / n, n))


def report(samples: list[int], bits: int) -> None:
    """The lines on the samples, as the docstring says."""
    adc = [s >> 4 for s in samples]
    print(f"{len(samples)} samples, the first: "
          + " ".join(f"{s:04X}" for s in samples[:8]))
    temp = sum(adc) / len(adc) * 503.975 / 4096 - 273.15
    print(f"ADC: {min(adc):03X} to {max(adc):03X}, {len(set(adc))} values, "
          f"{temp:.2f} C on average")
    ones = [sum(s >> b & 1 for s in samples) / len(samples) for b in range(16)]
    print("ones: " + " ".join(f"{b}:{p:.3f}" for b, p in reversed(list(enumerate(ones)))))
    byte = [s & 0xFF for s in samples]
    print(f"bits 7..0, which the generator takes: most common value "
          f"{mcv(byte):.3f}, after the one before {lag1(byte):.3f} bits a "
          f"sample of 8")
    low = [a & ((1 << bits) - 1) for a in adc]
    print(f"low {bits} bits of the ADC: most common value {mcv(low):.3f}, "
          f"after the one before {lag1(low):.3f} bits a sample of {bits}")
    for b in range(min(bits, 4)):
        bit = [a >> b & 1 for a in adc]
        print(f"  bit {b + 4}: {mcv(bit):.3f}, after the one before {lag1(bit):.3f}")


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        formatter_class=argparse.RawDescriptionHelpFormatter)
    line = add_arguments(parser)
    line.required = False
    parser.add_argument("--read", metavar="FILE",
                        help="read the samples of FILE, of --out, not a board")
    parser.add_argument("--runs", type=int, default=1, metavar="N",
                        help="record N runs of 65536 samples (default 1)")
    parser.add_argument("--bits", type=int, default=4, choices=range(1, 9),
                        metavar="K", help="estimate the low K bits of the "
                        "ADC's conversion (1 to 8, default 4)")
    parser.add_argument("--out", metavar="FILE",
                        help="write the samples, 16 bits each")
    parser.add_argument("--nist", metavar="FILE",
                        help="write bits 7..1 of each, a byte each, for "
                        "NIST's ea_non_iid -v FILE 7")
    args = parser.parse_args()
    if args.read:
        with open(args.read, "rb") as f:
            raw = f.read()
        samples = list(struct.unpack(f"<{len(raw) // 2}H", raw[:len(raw) // 2 * 2]))
        if not samples:
            fail(f"{args.read} has no samples")
    else:
        if args.port is None and args.eth is None and args.tcp is None \
                and args.cosim is None:
            fail("one of --eth, --port, --tcp, and --cosim, or --read, is needed")
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run([sys.executable, NICEASM, "-o", f"{tmp}/noise.bin",
                            PROGRAM], check=True)
            words = read_bin(f"{tmp}/noise.bin")
        link = open_link(args)
        samples = []
        try:
            for run in range(args.runs):
                got, missed = record(link, words)
                print(f"run {run + 1}: {missed} conversions missed", flush=True)
                samples += got
        except LinkError as e:
            fail(str(e))
        link.close()
    if args.out:
        with open(args.out, "wb") as f:
            f.write(struct.pack(f"<{len(samples)}H", *samples))
    if args.nist:
        with open(args.nist, "wb") as f:
            f.write(bytes(s >> 1 & 0x7F for s in samples))
    report(samples, args.bits)


if __name__ == "__main__":
    main()
