#!/usr/bin/env python3
"""The cases of tb_dbg_decode: instruction words, their constant words, and
the text that src/dbg/dbg_decode.vhd must write for them, which nicedis
writes (nice_cpu/assembler/nicedis.py).

Usage: gen_decode.py [--seed N] [--count N] > decode.txt

A line is the instruction's address, its word, and three constant words
in hex, then the text, padded with spaces to LEN characters. A text
longer than LEN ends in > at the last place. A reserved control word is
"reserved". A quick instruction is the instruction that it stands for,
also where nicedis writes a .DAT for it."""

import argparse
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "nice_cpu", "assembler"))

import nicedis  # noqa: E402

LEN = 34


def text(addr: int, word: int, consts: list[int]) -> str:
    mem = {addr: word, addr + 1: consts[0], addr + 2: consts[1], addr + 3: consts[2]}
    insn = nicedis.decode(addr, mem.get)
    if insn.reserved:
        s = "reserved"
    else:
        s = nicedis.statement(insn, lambda v: None)
    if len(s) > LEN:
        s = s[:LEN - 1] + ">"
    return s.ljust(LEN)


def const() -> int:
    """A constant word: small, an address, or any."""
    k = random.randrange(4)
    if k == 0:
        return random.randrange(16)
    if k == 1:
        return random.randrange(0x10000)
    if k == 2:
        return 0
    return random.randrange(1 << 32)


def field() -> int:
    """An operand field, with the modes and R0, R10, and R15 often."""
    reg = random.choice([0, 0, 1, 9, 10, 14, 15, random.randrange(16)])
    return random.randrange(8) << 4 | reg


QUICK = list(range(8, 14)) + list(range(16, 21))  # ISA.md §5.4


def word() -> int:
    k = random.randrange(6)
    cond = random.randrange(16) << 28 if random.randrange(2) else 0
    if k == 0:
        return random.randrange(1 << 32)
    if k == 5:  # a quick instruction, with R0 and R15 often
        rx = random.choice([0, 15, random.randrange(16)]) << 17
        ry = random.choice([0, 15, random.randrange(16)]) << 13
        return (cond | 3 << 26 | random.choice(QUICK) << 21 | rx | ry |
                random.randrange(1 << 13))
    if k == 1:  # a valid control word: HALT, or JMP, JMPR, or CALL
        cmd = random.choice([0, 4, 5, 6])
        dist = random.randrange(1 << 21) if cmd else 0
        return cond | 3 << 26 | cmd << 21 | dist
    # ALU or SHIFT, with fields of every mode
    cls = random.choice([0, 0, 2])
    mods = random.randrange(4)
    if cls == 2:
        mods &= 1
    return (cond | cls << 26 | mods << 25 | random.randrange(16) << 21 |
            field() << 14 | field() << 7 | field())


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--count", type=int, default=3000)
    args = ap.parse_args()
    random.seed(args.seed)
    # HALT, the former RTI, INT, and WAIT, HALT with a bit of 20..0, a
    # command past CALL, JMP, JMPR, and CALL to the next word, to
    # themselves, as far as they reach both ways, and with conditions,
    # ?F0 and ?!F1 among them
    fixed = [0x00000000, 0x0C000000, 0x0C200000, 0x0C4000FF, 0x0C600000,
             0x8C000000, 0x0C000001, 0x0FE00000, 0x0CE00000, 0x9C600000,
             0x0C800000, 0x0CA00000, 0x0CC00000, 0x0C9FFFFF, 0x0C8FFFFF,
             0x0CB00000, 0x6CC00010, 0xFC9FFFF0, 0x60000000, 0xF0000000]
    # The longest: three constants of 8 digits with R10 to R15
    fixed.append(0x01 << 25 | 0x3 << 21 | 0x7F << 14 | 0x7E << 7 | 0x7D)
    # The quick instructions of ISA.md §5.4, each command with the least
    # and the greatest constant, and the reserved commands 14, 15, and 21
    for cmd in QUICK:
        if cmd < 16:  # Rx and a constant of 17 bits
            low, high = 1 << 17 | 0x10000, 15 << 17 | 0xFFFF
        elif cmd < 20:  # Rx, Ry, and a constant of 13 bits
            low, high = 1 << 17 | 2 << 13 | 0x1000, 15 << 17 | 15 << 13 | 0x0FFF
        else:  # a shift: Rx, Ry, the opcode, M, and the count
            low, high = 1 << 17 | 2 << 13, 15 << 17 | 15 << 13 | 0x1FFF
        fixed += [0x0C000000 | cmd << 21 | low, 0x4C000000 | cmd << 21 | high]
    fixed += [0x0DC00000, 0x0DE00000, 0x0EA00000]
    for i in range(len(fixed) + args.count):
        w = fixed[i] if i < len(fixed) else word()
        c = [const() for _ in range(3)]
        a = random.choice([0, 0x8000, 0xFFFFFFF0, random.randrange(1 << 32)])
        print(f"{a:08X} {w:08X} {c[0]:08X} {c[1]:08X} {c[2]:08X} {text(a, w, c)}")


if __name__ == "__main__":
    main()
