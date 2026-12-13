#!/usr/bin/env python3
"""Check COMPILE's code against BASIC's evaluator, bit for bit.

Usage: test/compile.py NICEEMU ROM.bin

The ROM runs in niceemu with programs of PER_PROGRAM functions, each a
DEF FN on one line with a random expression (issue #219, stage 1), from
a fixed seed: the constants in each form, the parameters X and Y, the
variables A, B, and I%, and now and then U, which has no value, the
operators, the signs, NOT, the parentheses, and the functions that
COMPILE takes. For each function, a typed line calls it with random
arguments and prints the two words of the value with PEEK, so that -0
and the last bit count. It is typed CALLS times with other arguments,
then COMPILE, and then the same lines again. Each pair must print the
same, the words or the error. VARS at the end of each program must
list every function as compiled.

Exits with status 1 when a pair differs. Only the Python standard
library is used.
"""

import random
import subprocess
import sys
import tempfile
from typing import List

SEED = 219
PROGRAMS = 5
PER_PROGRAM = 100
CALLS = 2
STEPS = 400_000_000
MAX_LINE = 240                          # the characters of a DEF, below BASIC's 254

BINARY = ["+", "-", "*", "/"] * 4 + ["^", " DIV ", " MOD ", " AND ", " OR ", " XOR ", "<<", ">>",
                                     "=", "<>", "<", ">", "<=", ">="]
ONE = ["SIN", "COS", "TAN", "ASIN", "ACOS", "ATAN", "LOG", "LOG2", "LOG10", "EXP", "SQR", "ABS",
       "SGN", "INT", "FRAC"]
TWO = ["MIN", "MAX", "HYPOT", "ATAN2"]


def number(r: random.Random) -> str:
    """A constant, in one of the forms that the tokenizer has."""
    kind = r.randrange(8)
    if kind < 3:
        return str(r.randint(0, 9))
    if kind == 3:
        return str(r.randint(0, 0x7FFFFFFF))
    if kind == 4:
        return f"0x{r.getrandbits(32):X}"
    if kind == 5:
        return f"0b{r.getrandbits(6):b}"
    if kind == 6:
        return f"{r.uniform(0, 10):.{r.randint(1, 12)}f}"
    return f"{r.uniform(1, 10):.5f}E{r.randint(-20, 20)}"


def operand(r: random.Random) -> str:
    if r.random() < 0.003:
        return "U"
    if r.random() < 0.03:
        return "PI"
    return r.choice(["X", "Y", "A", "B", "I%", "X", "Y"]) if r.random() < 0.65 else number(r)


def expression(r: random.Random, depth: int) -> str:
    """A random expression. An operator's operands have no parentheses of
    their own, so that the precedences decide."""
    if depth == 0:
        return operand(r)
    kind = r.random()
    if kind < 0.55:
        return expression(r, depth - 1) + r.choice(BINARY) + expression(r, depth - 1)
    if kind < 0.70:
        return f"({expression(r, depth - 1)})"
    if kind < 0.78:
        return r.choice("-+") + expression(r, depth - 1)
    if kind < 0.81:
        return f"NOT {expression(r, depth - 1)}"
    if kind < 0.93:
        return f"{r.choice(ONE)}({expression(r, depth - 1)})"
    return f"{r.choice(TWO)}({expression(r, depth - 1)},{expression(r, depth - 1)})"


def argument(r: random.Random) -> str:
    return r.choice([str(r.randint(-9, 9)), f"{r.uniform(-10, 10):.6f}",
                     f"{r.uniform(-1, 1):.15f}", f"{r.uniform(-9, 9):.4f}E{r.randint(-9, 9)}"])


def definition(r: random.Random, k: int) -> str:
    while True:
        line = f"{k + 1} DEF FNF{k}(X,Y)={expression(r, r.randint(1, 5))}"
        if len(line) <= MAX_LINE:
            return line


def run(emu: str, rom: str, typed: List[str]) -> List[str]:
    with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
        f.write("".join(f"{line}\r" for line in typed))
        f.flush()
        return subprocess.run([emu, "-n", str(STEPS), "-i", f.name, rom],
                              capture_output=True, text=True).stdout.splitlines()


def answers(typed: List[str], out: List[str]) -> List[List[str]]:
    """What each typed line printed, up to its READY., in their order."""
    shown: List[List[str]] = []
    i = 0
    for line in typed:
        j = i
        while j < len(out) and out[j] != line:
            j += 1
        if j == len(out):
            shown.append(["no answer"])
            continue
        i = j + 1
        if line[0].isdigit():           # a line of the program, with no READY.
            shown.append([])
            continue
        while i < len(out) and out[i] != "READY.":
            i += 1
        shown.append(out[j + 1:i])
    return shown


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(str(__doc__).split("\n\n")[1])
    emu, rom = sys.argv[1:]
    r = random.Random(SEED)
    bad = values = 0
    for _ in range(PROGRAMS):
        program = [definition(r, k) for k in range(PER_PROGRAM)]
        typed = program + ["R=0:A=2.5:B=-3:I%=12"]
        first = len(typed)
        for k in range(PER_PROGRAM):
            calls = [f"R=FNF{k}({argument(r)},{argument(r)}):"
                     '?"=";PEEK(POINTER(R));" ";PEEK(POINTER(R)+1)' for _ in range(CALLS)]
            typed += calls + [f"COMPILE FNF{k}"] + calls
        # HALT comes last, as the keys typed while VARS lists wait in a ring of 31
        shown = answers(typed + ["VARS"], run(emu, rom, typed + ["VARS", "HALT"]))
        step = 2 * CALLS + 1
        for k, text in enumerate(program):
            got = shown[first + k * step:first + (k + 1) * step]
            before, compiled, after = got[:CALLS], got[CALLS], got[CALLS + 1:]
            values += sum(len(a) == 1 and a[0].startswith("=") for a in before)
            if compiled or before != after or not all(before) or ["no answer"] in before:
                print(f"FAIL compile: {text}: {before}, {compiled}, and {after}")
                bad += 1
        listed = sum(text.startswith("COMPILE FNF") for text in shown[-1])
        if listed != PER_PROGRAM:
            print(f"FAIL compile: VARS lists {listed} of {PER_PROGRAM} compiled functions")
            bad += 1
    total = PROGRAMS * PER_PROGRAM
    if not total * CALLS // 4 < values < total * CALLS:
        print(f"FAIL compile: {values} of {total * CALLS} calls have a value")
        bad += 1
    print(f"{'FAIL' if bad else 'PASS'} basic compile_random: {total} functions, {values} values and "
          f"{total * CALLS - values} errors" + ("" if bad else ", each the same compiled"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
