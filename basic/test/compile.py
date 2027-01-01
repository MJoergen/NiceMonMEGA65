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

Then come programs of LINED functions over lines (stage 2), with random
assignments, also to the parameters and to I%, with += and -=, IFs on
one line and as blocks, and DO loops of a few rounds, with EXITs and an
= in their middle. After each call a line prints the words of every
variable, also when the call ended with an error, whose line must be the
same too.

Last come LOOPED functions over lines (stage 3, issue #222), which also
have FOR loops, each with a variable of its own, with a step of either
sign, a fraction, or an expression, elements of the arrays P and Q%, read
and written, PEEK, RND, and KEY, and GOTOs: over statements, back a few
times, out of every loop, and from an inner FOR to the NEXT of the one
around it. The arrays and RND's seed are set before each call, and the
arrays' sums are compared after it too.

After them come functions on whole numbers (issue #223), whose variables
with % are words while the code runs: sums, comparisons, WADD, ROR, and
the word operators (issue #224), MULH, SAR, shifts by a variable, and
sums inside an expression, which may pass a word on the way to a value
that fits (issue #279), subscripts of
W%, Q%, and P, constant, with a variable, and with one plus or minus 1, and FOR and DO loops, near the ends of a word too, and
with a variable that has no value yet. As the first call gives it one,
the same program runs in two machines, of which one compiles. After each
call the variables and the arrays must be the same too.

Last of all, the same as procedures of DEF PROC (issue #231), with a
LOCAL of some of the variables at the start, ENDPROC in the place of
each =, and R set before the last, compared in the same two machines,
PER_PROC to a program. After a call that ends with an error, the code
has set its LOCALs back, as the error is the call's, and the lines have
not, so these are not compared then. The LOCALs are among the variables
that each call sets first, so that this does not reach the next call.

The programs are made one after another, as they come from one random
sequence, and their runs of niceemu go side by side, JOBS at a time.

Exits with status 1 when a pair differs. Only the Python standard
library is used.
"""

import os
import random
import re
import subprocess
import sys
import tempfile
from concurrent.futures import Future, ThreadPoolExecutor
from typing import Dict, Iterator, List, Tuple

SEED = 219
PROGRAMS = 5
PER_PROGRAM = 100
CALLS = 2
LINED_PROGRAMS = 10
LINED = 20
LOOPED_PROGRAMS = 8
WORD_PROGRAMS = 8
PROC_PROGRAMS = 20
PER_PROC = 20
STEPS = 1_000_000_000
# The runs at a time: half the CPUs, as make -j runs other tests beside this one
JOBS = max(1, min(8, (os.cpu_count() or 1) // 2))
POOL = ThreadPoolExecutor(JOBS)
MAX_LINE = 240                          # the characters of a DEF, below BASIC's 254

BINARY = ["+", "-", "*", "/"] * 4 + ["^", " DIV ", " MOD ", " AND ", " OR ", " XOR ", "<<", ">>",
                                     "=", "<>", "<", ">", "<=", ">="]
ONE = ["SIN", "COS", "TAN", "ASIN", "ACOS", "ATAN", "LOG", "LOG2", "LOG10", "EXP", "SQR", "ABS",
       "SGN", "INT", "FRAC"]
TWO = ["MIN", "MAX", "HYPOT", "ATAN2", "WADD", "ROR", "MULH", "SAR"]


# Typed before the first COMPILE: the names that the typed lines have, as
# one that makes a name drops the code with an array's place (issue #279).
# They get no value here, as that is tested too
NAMES = "IF 0 THEN K=0:R=0:Z=0:A=0:B=0:C=0:L1=0:L2=0:X=0:Y=0:A%=0:B%=0:C%=0:D%=0:I%=0:G%=0"
ARRAYS: List[str] = []                  # the names of the arrays, for the functions with them


def subscript(r: random.Random, size: int) -> str:
    """A subscript of 0 to SIZE, but now and then one that may be outside."""
    if r.random() < 0.02:
        return operand(r)
    if r.random() < 0.4:
        return f"{r.randint(0, size)}{r.choice(['', '', '.75'])}"
    return f"{r.choice(['L1', 'L2', 'I%', 'INT(ABS(X))', 'INT(A)'])} AND {size}"


def element(r: random.Random) -> str:
    """An element of an array, or a function that is a call in the code.
    RND(0) would not be the same twice."""
    k = r.random()
    if k < 0.45:
        return f"{ARRAYS[0]}({subscript(r, 3)})"
    if k < 0.8:
        return f"{ARRAYS[1]}({subscript(r, 3)}, {subscript(r, 1)})"
    return r.choice(["PEEK(L1)", f"PEEK({r.randint(0, 0x2000)})", "RND(1)", "RND(-1 - ABS(X))",
                     "KEY(L2)", "(TI > 0)"])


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
    if ARRAYS and r.random() < 0.2:
        return element(r)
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


class Lines:
    """The lines of a random function over lines."""

    def __init__(self, r: random.Random, number_: int) -> None:
        self.r = r
        self.number = number_
        self.text: List[str] = []
        self.depth = 0                  # of the loops, each with a counter of its own
        self.stage3 = bool(ARRAYS)
        self.fors = 0                   # the FORs, each with a variable of its own
        self.labels = 0                 # the targets of GOTOs, @N@ until the end
        self.lines: Dict[int, int] = {}
        self.tail = 0                   # the label of the NEXT of the FOR that it is in, or 0,
        self.named = False              # which must name its variable, after a GOTO there
        self.out = 0                    # the label after every loop, and whether a GOTO has it
        self.used = False

    def put(self, text: str) -> None:
        self.text.append(f"{self.number} {text}")
        self.number += 1

    def x(self) -> str:
        return expression(self.r, self.r.randint(0, 2))

    def assignment(self) -> str:
        name = self.r.choice(["A", "B", "I%", "X", "Y", "C"])
        if self.stage3 and self.r.random() < 0.3:
            name = self.r.choice([f"P({subscript(self.r, 3)})",
                                  f"Q%({subscript(self.r, 3)}, {subscript(self.r, 1)})"])
        let = "LET " if self.r.random() < 0.1 else ""
        return f"{let}{name} {self.r.choice(['=', '=', '=', '+=', '-='])} {self.x()}"

    def simple(self, in_do: bool) -> str:
        """Statements that go on one line."""
        k = self.r.random()
        if k < 0.06:
            return f"IF {self.x()} THEN = {self.x()}" if self.stage3 else f"= {self.x()}"
        if k < 0.12 and in_do:
            return "EXIT"
        if k < 0.3:
            other = f" ELSE {self.simple(in_do)}" if self.r.random() < 0.6 else ""
            return f"IF {self.x()} THEN {self.simple(in_do)}{other}"
        if k < 0.5:
            return f"{self.assignment()}: {self.assignment()}"
        return self.assignment()

    def label(self) -> int:
        self.labels += 1
        return self.labels

    def here(self, label: int) -> None:
        self.lines[label] = self.number

    def jump(self, label: int) -> str:
        """A GOTO to the label, with a condition."""
        return self.r.choice([f"IF {self.x()} THEN @{label}@",
                              f"IF {self.x()} GOTO @{label}@",
                              f"IF {self.x()} THEN {self.assignment()} ELSE @{label}@",
                              f"IF {self.x()} THEN {self.assignment()}: GOTO @{label}@"])

    def for_loop(self, in_do: bool) -> None:
        self.fors += 1
        v = f"J{self.fors}"
        first, last, step = self.r.choice([
            ("1", "3", ""), ("3", "1", " STEP -1"), ("0", "1", " STEP 0.3"), ("5", "2", ""),
            ("-1", "1", " STEP 0.5 + 0.25"), ("X AND 7", "(X AND 7) + 2", ""), ("2", "0", " STEP L1 - 1.5"),
            (self.x(), "1E308", " STEP 1E308")])
        head = f"FOR {v} = {first} TO {last}{step}"
        if self.r.random() < 0.2:       # on one line
            self.put(f"{head}: C = C + {v}: {self.assignment()}: NEXT{self.r.choice(['', ' ' + v])}")
            return
        self.put(f"{head}: C = C + {v}")
        self.depth += 1
        tail = self.label()
        outer, self.tail = self.tail, tail
        named = self.named
        self.named = False
        self.block(self.r.randint(1, 3), in_do)
        self.here(tail)
        self.put(f"NEXT {v}" if self.named or self.r.random() < 0.5 else "NEXT")
        self.tail, self.named = outer, named
        self.depth -= 1

    def jumps(self, in_do: bool) -> None:
        """Statements with a GOTO."""
        k = self.r.random()
        label = self.label()
        if k < 0.25 and self.depth:     # out of every loop
            self.put(self.jump(self.out))
            self.used = True
        elif k < 0.45 and self.tail:    # to the NEXT of the FOR that it is in,
            inner = f"J{self.fors + 1}"  # out of one more
            self.fors += 1
            self.put(f"FOR {inner} = 1 TO 3: {self.assignment()}")
            self.put(self.jump(self.tail))
            self.put("NEXT")
            self.named = True
        elif k < 0.7 and self.depth < 2:  # back, a few times
            self.depth += 1
            count = f"L{self.depth}"
            self.put(f"{count} = 0")
            self.here(label)
            self.put(f"{count} += 1")
            self.block(self.r.randint(1, 2), in_do)
            self.put(f"IF {count} < {self.r.randint(1, 4)} THEN @{label}@")
            self.depth -= 1
        else:                           # on
            self.put(self.jump(label))
            self.block(self.r.randint(0, 2), in_do)
            self.here(label)
            self.put(self.simple(in_do))

    def done(self) -> List[str]:
        """The lines, with the targets' numbers."""
        return [re.sub(r"@(\d+)@", lambda m: str(self.lines[int(m[1])]), text)
                for text in self.text]

    def block(self, n: int, in_do: bool) -> None:
        """N statements, or blocks of them, with the line that the GOTOs
        out of every loop go to after each one that is in no loop."""
        for _ in range(n):
            if not self.stage3 or self.depth:
                self.item(in_do)
                continue
            out, used = self.out, self.used
            self.out, self.used = self.label(), False
            self.item(in_do)
            if self.used:
                self.here(self.out)
                self.put(self.assignment())
            self.out, self.used = out, used

    def item(self, in_do: bool) -> None:
        if self.stage3 and self.r.random() < 0.4:
            if self.r.random() < 0.5 and self.depth < 2:
                self.for_loop(in_do)
            else:
                self.jumps(in_do)
            return
        k = self.r.random()
        if k < 0.2:
            self.put(f"IF {self.x()} THEN")
            self.block(self.r.randint(0, 2), in_do)
            if self.r.random() < 0.5:
                self.put("ELSE " + self.simple(in_do) if self.r.random() < 0.5 else "ELSE")
                self.block(self.r.randint(0, 2), in_do)
            self.put("ENDIF")
        elif k < 0.4 and self.depth < 2:
            self.depth += 1
            count = f"L{self.depth}"
            self.put(f"{count} = 0")
            top = f" {self.r.choice(['WHILE', 'UNTIL'])} {self.x()}" if self.r.random() < 0.3 \
                else ""
            self.put(f"DO{top}: {count} = {count} + 1")
            tail, self.tail = self.tail, 0  # a GOTO out of the DO, but in a loop, is refused
            self.block(self.r.randint(1, 3), True)
            self.tail = tail
            more = self.r.randint(1, 5)
            self.put(self.r.choice([f"LOOP UNTIL {count} >= {more}",
                                    f"LOOP WHILE {count} < {more}: {self.assignment()}"]))
            self.depth -= 1
        else:
            self.put(self.simple(in_do))


def lined(r: random.Random, k: int) -> List[str]:
    """DEF FNFk(X, Y) over lines, whose numbers start at 100 * k + 100."""
    while True:
        f = Lines(r, 100 * k + 100)
        f.put(f"DEF FNF{k}(X,Y)" + (f": {f.assignment()}" if r.random() < 0.3 else ""))
        f.block(r.randint(1, 6), False)
        f.put(f"= {f.x()}")
        if len(f.text) < 100 and all(len(line) <= MAX_LINE for line in f.done()):
            return f.done()


def run(emu: str, rom: str, typed: List[str]) -> List[str]:
    with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
        f.write("".join(f"{line}\r" for line in typed))
        f.flush()
        return subprocess.run([emu, "-n", str(STEPS), "-i", f.name, rom],
                              capture_output=True, text=True).stdout.splitlines()


def start(emu: str, rom: str, typed: List[str]) -> "Future[List[str]]":
    """run, in the background, once fewer than JOBS others run."""
    return POOL.submit(run, emu, rom, typed)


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


def check_lined(emu: str, rom: str, r: random.Random, programs: int) -> Iterator[int]:
    """The functions over lines, with loops, arrays, and GOTOs when ARRAYS
    has names: 0 once their runs are started, then the pairs that differ."""
    what = "looped" if ARRAYS else "lines"
    fill = ("Z=RND(-1):FOR K=0 TO 3:P(K)=K*1.5-1:Q%(K,0)=K-2:Q%(K,1)=3-K:NEXT" if ARRAYS
            else "Z=0")
    sums = ("FOR K=0 TO 3:?P(K);\" \";Q%(K,0);\" \";Q%(K,1);\" \";:NEXT:?RND(1)" if ARRAYS
            else "?Z")
    names = ["R", "A", "B", "I%", "C", "L1", "L2", "X", "Y"]
    show = "?" + ';" ";'.join(f"PEEK(POINTER({n}));PEEK(POINTER({n})+1)" for n in names[:5])
    show2 = "?" + ';" ";'.join(f"PEEK(POINTER({n}));PEEK(POINTER({n})+1)" for n in names[5:])
    bad = values = calls = 0
    runs: List[Tuple[List[List[str]], List[str], int, "Future[List[str]]"]] = []
    for _ in range(programs):
        functions = [lined(r, k) for k in range(LINED)]
        typed = [line for f in functions for line in f] + ["DIM P(3), Q%(3,1)", NAMES]
        first = len(typed)
        for k in range(LINED):
            lines = []
            for _ in range(CALLS):
                lines += ["A=2.5:B=-3:I%=12:C=1:L1=0:L2=0:X=8:Y=9:R=0", fill,
                          f"R=FNF{k}({argument(r)},{argument(r)})", show, show2, sums]
            typed += lines + [f"COMPILE FNF{k}"] + lines
        runs.append((functions, typed, first, start(emu, rom, typed + ["VARS", "HALT"])))
    yield 0
    for functions, typed, first, out in runs:
        shown = answers(typed + ["VARS"], out.result())
        n = 6 * CALLS
        for k, f in enumerate(functions):
            got = shown[first + k * (2 * n + 1):first + (k + 1) * (2 * n + 1)]
            before, compiled, after = got[:n], got[n], got[n + 1:]
            calls += CALLS
            values += sum(not a for a in before[2::6])
            if compiled or before != after or ["no answer"] in before or not all(before[3::6]):
                print("FAIL compile:", "\n".join(f), before, compiled, after, sep="\n")
                bad += 1
        listed = sum(text.startswith("COMPILE FNF") for text in shown[-1])
        if listed != LINED:
            print(f"FAIL compile: VARS lists {listed} of {LINED} functions over lines")
            bad += 1
    if not calls // 4 < values < calls:
        print(f"FAIL compile: {values} of {calls} calls over lines have a value")
        bad += 1
    print(f"{'FAIL' if bad else 'PASS'} basic compile_{what}: {programs * LINED} functions over "
          f"lines, {values} values and {calls - values} errors"
          + ("" if bad else ", each the same compiled"))
    yield bad


WORDS = ["0", "1", "2", "3", "7", "-1", "-2", "0x10", "100000"] * 4 + [
    "0xFFFFFFFE", "2147483647", "2147483646", "-2147483647", "0x80000000", "2147483648", "1.5", "-0.5"]


class Words:
    """The lines of a random function on whole numbers (issue #223), whose
    variables with % are words while its code runs: some have no value
    before the call, and the numbers come near the ends of a word."""

    def __init__(self, r: random.Random, k: int, proc: bool = False) -> None:
        self.r = r
        self.number = 100 * k + 100
        self.text: List[str] = []
        self.fors = 0
        self.own = f"U{k}%"             # a variable of this function alone, with no value yet
        self.ret = "ENDPROC" if proc else "= G%"  # how it returns
        self.ports = r.random() < 0.4   # PEEK and POKE of the I/O page
        self.jumps = r.random() < 0.5   # a GOTO makes the code forget at each line what it knew

    def put(self, text: str) -> None:
        self.text.append(f"{self.number} {text}")
        self.number += 1

    def name(self) -> str:
        return self.own if self.r.random() < 0.02 else self.r.choice(
            ["A%", "B%", "C%", "D%", "X%", "A%", "B%", "Y"])

    def cell(self) -> str:
        index = self.r.choice(["A% AND 3", "I%", "3 - I%", "I%", "2", "1", "0", "B% AND 3",
                               "W%(I%) AND 3", "I%", "3 - I%", "I% + 1", "I% - 1", "W%(2)"])
        if self.r.random() < 0.04:
            index = self.r.choice([self.word(), "I% + 1", self.whole(2, False)])
        elif self.r.random() < 0.1:
            index = f"{self.whole(2, False)} AND 3"
        if self.r.random() < 0.3:
            return self.near()
        return self.r.choice([f"W%({index})", f"W%({index})", f"Q%({index}, {self.r.choice('01')})",
                              f"Q%({self.r.choice('0123')}, {index})", f"P({index})"])

    def near(self) -> str:
        """An element of V%, which is longer than W%, or of W%, at a
        variable plus or minus a constant. The code knows the bounds of a
        variable from one check to the next, until it may have changed
        (issue #279)."""
        v = self.r.choice(["I%", "I%", "I%", "A%", "C%", "D%"])
        if v == "D%" or self.r.random() < 0.1:
            return f"V%({v} + {self.r.choice([4, 5, 8, 12])})"
        k = self.r.choice([0, 1, 2, 3, 5, 6])
        if self.r.random() < 0.3:
            return f"W%({v})" if k < 3 else f"W%({v} - {k - 3})"
        return self.r.choice([f"V%({v} + {k})", f"V%({v} + {k})", f"V%({v})", f"V%({v} - 1)"])

    def word(self) -> str:
        k = self.r.random()
        if k < 0.6:
            return self.name()
        return self.r.choice(WORDS)

    def port(self) -> str:
        """PEEK of a word of the I/O page: 0xFFFFFF01 counts its own reads,
        so an expression that the code computes twice would differ, and
        the others are memory (issue #279)."""
        return f"PEEK(0xFFFFFF0{self.r.choice('1123')})"

    def start(self) -> None:
        """Lines with ports at the start of the function, as most end with an
        error before they get far. Some sums pass a word after a read, and
        come back."""
        for _ in range(self.r.randint(1, 3)):
            a, b = self.port(), self.port()
            x = self.r.choice([f"{a} + 0x7FFFFFFF - 0x7FFFFFF0", f"{a} - {b}", f"{a} + 0x7FFFFFF0 + {b} - 0x7FFFFFF0",
                               f"({a} << 16) OR ({b} AND 0xFFFF)", f"{a} + {b} * 2", f"MULH({a}, {b} << 28)",
                               f"D% - ({a} + 0x7FFFFFFF) + 0x7FFFFFFF", f"{a} + 0x7FFFFFFF"])
            target = self.r.choice(["C% =", "D% =", "D% +=", "POKE 0xFFFFFF02,", "POKE 0xFFFFFF03,", "IF 20 <"])
            self.put(f"{target} {x}" + (" THEN D% = 7" if target[0] == "I" else ""))

    def operand(self) -> str:
        if self.ports and self.r.random() < 0.15:
            return self.port()
        return self.cell() if self.r.random() < 0.2 else self.word()

    def whole(self, depth: int, cells: bool = True) -> str:
        """An expression of whole numbers alone, which the code computes in
        the processor's registers (issue #279), with sums that pass a word,
        counts below 0, and, unless it is a subscript, elements."""
        k = self.r.random()
        if depth == 0 or k < 0.1:
            if self.ports and self.r.random() < 0.15:
                return self.port()
            if cells and self.r.random() < 0.25:
                index = self.r.choice(["I%", "I%", "I% + 1", "I% - 1", "3", "0", "A% AND 3", "3 - I%",
                                       f"{self.whole(2, False)} AND 3"])
                return self.r.choice([f"W%({index})", f"W%({index})", f"Q%({index}, 1)", f"Q%(1, {index})"])
            if self.r.random() < 0.7:
                return self.own if self.r.random() < 0.01 else self.r.choice(["A%", "B%", "C%", "D%", "X%"])
            return self.r.choice(["1", "2", "5", "-1", "-7"] * 2 + [
                "0x7FFFFFFF", "0x80000000", "2147483000", "0x55555555"])
        left, right = self.whole(depth - 1, cells), self.whole(depth - 1, cells)
        if k < 0.5:
            return f"{left} {self.r.choice('+-')} {right}"
        if k < 0.6:
            return f"({left})"
        if k < 0.68:
            return f"MULH({left}, {right})"
        if k < 0.84:
            count = self.r.choice([str(self.r.randint(0, 33)), f"({right} AND 31)", "C%", "I% + 1", right])
            return self.r.choice([f"SAR({left}, {count})", f"{left} << {count}", f"{left} >> {count}"])
        if k < 0.88:
            return f"-{self.whole(0, cells)}" if self.r.random() < 0.5 else f"-({left})"
        if k < 0.92:
            return f"NOT {left}"
        if k < 0.95:
            return f"WADD({left}, {right})"
        return f"{left} {self.r.choice(['AND', 'OR', 'XOR'])} {right}"

    def bits(self, depth: int) -> str:
        """An expression that stays in the processor's registers, of WADD,
        ROR, the word operators, and shifts (issue #224), but now and then
        with something in it that does not."""
        k = self.r.random()
        if depth == 0 or k < 0.15:
            return self.operand()
        if k < 0.3:
            return f"WADD({self.bits(depth - 1)}, {self.bits(depth - 1)})"
        if k < 0.45:
            count = str(self.r.randint(-1, 33)) if self.r.random() < 0.6 else self.bits(depth - 1)
            return f"ROR({self.bits(depth - 1)}, {count})"
        if k < 0.55:
            return f"NOT {self.bits(depth - 1)}"
        if k < 0.65:
            return f"({self.bits(depth - 1)})"
        if k < 0.75:
            return f"{self.bits(depth - 1)} {self.r.choice(['<<', '>>'])} {self.r.randint(0, 33)}"
        op = self.r.choice(["AND", "OR", "XOR"]) if k < 0.98 else self.r.choice(BINARY)
        return f"{self.bits(depth - 1)} {op} {self.bits(depth - 1)}"

    def x(self) -> str:
        k = self.r.random()
        if k < 0.15:
            return self.bits(self.r.randint(1, 4))
        if k < 0.4:
            return self.whole(self.r.randint(1, 4))
        if k < 0.5:
            return self.operand()
        if k < 0.85:
            return f"{self.operand()} {self.r.choice('++-*')} {self.operand()}"
        return (f"{self.operand()} {self.r.choice(BINARY)} {self.operand()} "
                f"{self.r.choice(BINARY)} {self.operand()}")

    def condition(self) -> str:
        test = f"{self.operand()} {self.r.choice(['=', '<>', '<', '>', '<=', '>='])} {self.operand()}"
        k = self.r.random()
        if k < 0.1:
            return f"{test} AND {self.operand()} > 0"
        return self.x() if k < 0.2 else test

    def statement(self) -> str:
        if self.ports and self.r.random() < 0.15:
            return f"POKE 0xFFFFFF0{self.r.choice('23')}, {self.x()}"
        target = self.cell() if self.r.random() < 0.3 else self.name()
        return f"{target} {self.r.choice(['=', '=', '=', '+=', '-='])} {self.x()}"

    def simple(self) -> str:
        k = self.r.random()
        if k < 0.35:
            other = f" ELSE {self.statement()}" if self.r.random() < 0.5 else ""
            return f"IF {self.condition()} THEN {self.statement()}{other}"
        return self.statement()

    def guard(self) -> None:
        self.put(f"G% += 1: IF G% > 25 THEN {self.ret}")

    def block(self, n: int, depth: int) -> None:
        for _ in range(n):
            k = self.r.random()
            if k < 0.3 and depth < 2:
                self.fors += 1
                v = f"J{self.fors}%" if self.r.random() < 0.8 else f"J{self.fors}"
                first, last, step = self.r.choice([
                    ("0", "3", ""), ("3", "0", " STEP -1"), ("2147483645", "2147483647", ""),
                    ("-2147483646", "0x80000000", " STEP -1"), ("A%", "B%", ""), ("A%", "B% - 1", ""),
                    ("0", "7", " STEP 3"), ("0", "3", " STEP 0.75"), ("0", "3", " STEP C%"),
                    ("1", "3.5", ""), ("5", "1", ""), ("X%", "X% + 2", " STEP 1"),
                    ("0", "2147483647", " STEP 0x7FFFFFFF"), ("0", "W%(1)", ""), ("A%", "A% + D% - B% + C%", ""), (self.x(), self.x(), "")])
                self.put(f"FOR {v} = {first} TO {last}{step}: I% = {v} AND 3")
                self.guard()
                self.block(self.r.randint(1, 3), depth + 1)
                self.put(self.r.choice(["NEXT", f"NEXT {v}"]))
            elif k < 0.45 and depth < 2:
                top, end = self.r.choice([(" WHILE ", ""), (" UNTIL ", ""), ("", " WHILE "), ("", " UNTIL ")])
                self.put(f"DO{top}{self.condition() if top else ''}")
                self.guard()
                self.block(self.r.randint(1, 2), depth + 1)
                if self.r.random() < 0.5:
                    self.put(f"IF {self.condition()} THEN EXIT")
                self.put(f"LOOP{end}{self.condition() if end else ''}")
            elif k < 0.55 and self.jumps:
                back = self.number if depth == 0 else 0
                if back:
                    self.guard()
                    self.put(self.statement())
                    self.put(f"IF {self.condition()} THEN {back}")
                self.put(f"IF {self.condition()} THEN {self.number + 2}")
                self.put(self.statement())
                self.put(self.simple())
            elif k < 0.65:
                self.put(f"IF {self.condition()} THEN")
                self.block(self.r.randint(1, 2), depth)
                if self.r.random() < 0.5:
                    self.put("ELSE")
                    self.put(self.simple())
                self.put("ENDIF")
            else:
                self.put(self.simple())


class Bounds(Words):
    """The same with subscripts that are mostly in their arrays, so that a
    call gets far: I%, A%, and B% are subscripts of V% and W%, plus or
    minus constants, and change in between, in the IFs and the loops too.
    Code that keeps what it knew of one for too long passes over an error
    (issue #279)."""

    def near(self) -> str:
        v = self.r.choice(["I%", "A%", "A%", "B%"])
        k = self.r.choice([0, 0, 1, 1, 2, 3, 4, 5, -1])
        at = f"{v} + {k}" if k > 0 else f"{v} - {-k}" if k else v
        return f"{'W%' if k <= 0 and self.r.random() < 0.3 else 'V%'}({at})"

    def cell(self) -> str:
        return self.near()

    def change(self) -> str:
        v = self.r.choice(["A%", "B%", "I%"])
        return self.r.choice([f"{v} += 1", f"{v} -= 1", f"{v} = {v} + {self.r.randint(-6, 6)}",
                              f"{v} = {self.r.randint(-1, 10)}", f"{v} = {self.r.randint(0, 4)}",
                              f"{v} = {self.r.choice(['A%', 'B%', 'I%'])} XOR {self.r.randint(0, 9)}",
                              f"{v} = V%({self.r.randint(0, 9)})"])

    def condition(self) -> str:
        v = self.r.choice(["A%", "B%", "I%", "D%", self.near()])
        return f"{v} {self.r.choice(['=', '<>', '<', '>', '<=', '>='])} {self.r.randint(-1, 7)}"

    def statement(self) -> str:
        if self.r.random() < 0.3:
            return self.change()
        if self.r.random() < 0.3:       # the same subscript before and after a change
            at = self.near()
            return f"D% = {at}: {self.change()}: D% = {at}"
        k = self.r.random()
        if k < 0.3:
            return f"{self.near()} = {self.near()} {self.r.choice(['+', '-', 'XOR'])} {self.r.randint(0, 3)}"
        if k < 0.6:
            return f"D% = {self.near()} + {self.near()}"
        if k < 0.7:
            return f"D% = {self.near()} + 0x7FFFFFFF - {self.near()}"  # the FPU's code, now and then
        if k < 0.8:
            return f"{self.near()} += {self.near()}"
        if k < 0.9:
            return f"Y = {self.near()} * 1.5"
        return f"D% = {self.near()}"


LOCALS: Dict[int, List[str]] = {}       # the LOCALs of each procedure


def worded(r: random.Random, k: int, proc: bool = False) -> List[str]:
    """DEF FNFk(X%, Y) on whole numbers, with a loop, or DEF PROCFk(X%, Y)
    with LOCALs, which sets R."""
    while True:
        f = Words(r, k, proc) if r.random() < 0.5 else Bounds(r, k, proc)
        if proc:
            f.put(f"DEF PROCF{k}(X%,Y): G% = 0")
            LOCALS[k] = r.sample(["A%", "B%", "C%", "D%", "Y", "X%", "I%"], r.randint(0, 3))
            if LOCALS[k]:
                f.put("LOCAL " + ", ".join(LOCALS[k]))
        else:
            f.put(f"DEF FNF{k}(X%,Y): G% = 0")
        if isinstance(f, Bounds):
            f.put("A% = A% AND 3: B% = B% AND 5: I% = I% AND 3")
        if f.ports:
            f.start()
        f.block(r.randint(2, 6), 0)
        f.put(f"R = {f.x()}: ENDPROC" if proc else f"= {f.x()}")
        if len(f.text) < 100 and max(map(len, f.text)) <= MAX_LINE:
            return f.text


def unset(names_local: List[str], one: List[str], got: List[List[str]]) -> List[List[str]]:
    """The answers of a procedure, with its LOCALs blank after each call
    that ended with an error."""
    names = ["A%", "B%", "C%", "D%", "I%", "G%"]
    out = [list(a) for a in got]
    for i, line in enumerate(one):
        if not line.startswith("PROC") or (len(got[i]) == 1 and got[i][0][:1] in "-.0123456789"):
            continue
        if i + 1 < len(out) and len(out[i + 1]) == 1:
            values = out[i + 1][0].split(" ")
            out[i + 1] = [" ".join("-" if n in names_local else v for n, v in zip(names, values))]
    return out


def check_words(emu: str, rom: str, r: random.Random, programs: int,
                proc: bool = False) -> Iterator[int]:
    """The functions on whole numbers, or the procedures, in a machine
    that compiles them and in one that does not, as a variable with no
    value gets one in the first call: 0 once their runs are started, then
    the functions that differ."""
    bad = values = calls = compiled = 0
    name, what = ("PROCF", "procedures") if proc else ("FNF", "functions")
    count = PER_PROC if proc else LINED
    runs = []
    for _ in range(programs):
        functions = [worded(r, k, proc) for k in range(count)]
        program = [line for f in functions for line in f] + ["DIM P(3), W%(3), Q%(3,3), V%(9)", NAMES]
        early = [r.random() < 0.5 for _ in functions]
        typed = []
        for k in range(count):
            one = [f"COMPILE {name}{k}"] if early[k] else []
            for c in range(CALLS):
                args = f"({r.choice(['2', '0', '-3', '2147483646', '1.9'])},{r.randint(0, 3)}.5)"
                one += [f"A%={r.randint(-3, 5)}:B%={r.choice(['2', '3', '-1', '2147483647'])}:C%=1:"
                        "D%=-4:I%=2:G%=0:R=0",
                        "FOR K=0 TO 3:P(K)=K*1.5-1:W%(K)=K-1:Q%(K,0)=K-2:Q%(K,1)=3-K:NEXT",
                        "FOR K=0 TO 9:V%(K)=K-2:NEXT:POKE 0xFFFFFF01,K:POKE 0xFFFFFF02,K-9:POKE 0xFFFFFF03,-1",
                        f"PROCF{k}{args}:?R" if proc else f"?FNF{k}{args}",
                        '?A%;" ";B%;" ";C%;" ";D%;" ";I%;" ";G%',
                        'FOR K=0 TO 3:?P(K);" ";W%(K);" ";Q%(K,0);" ";Q%(K,1);" ";:NEXT:?',
                        'FOR K=0 TO 9:?V%(K);" ";:NEXT:FOR K=1 TO 3:?PEEK(0xFFFFFF00+K);" ";:NEXT:?',
                        f"?U{k}%"]
                if c == 0 and not early[k]:
                    one.append(f"COMPILE {name}{k}")
            typed.append(one)
        pair = []
        for compile_ in (False, True):
            lines = program + [line if compile_ or line[:2] != "CO" else "REM" + line[7:]
                               for one in typed for line in one]
            pair.append((lines, start(emu, rom, lines + ["VARS", "HALT"])))
        local = [list(LOCALS[k]) if proc else [] for k in range(count)]
        runs.append((functions, typed, len(program), pair, local))
    yield 0
    for functions, typed, at, pair, local in runs:
        both = [answers(lines + ["VARS"], out.result()) for lines, out in pair]
        for k, (f, one) in enumerate(zip(functions, typed)):
            before, after = (b[at:at + len(one)] for b in both)
            if proc:
                before, after = unset(local[k], one, before), unset(local[k], one, after)
            calls += CALLS
            values += sum(len(a) == 1 and a[0][:1] in "-.0123456789" for line, a in zip(one, before)
                          if line.startswith(("?FN", "PROC")))
            if before != after or ["no answer"] in before:
                print("FAIL compile:", "\n".join(f), sep="\n")
                for line, a, b in zip(one, before, after):
                    print("  " if a == b else "* ", line, a, b)
                bad += 1
            at += len(one)
        compiled += sum(text.startswith(f"COMPILE {name}") for text in both[1][-1])
    if compiled != programs * count or not calls // 4 < values < calls:
        print(f"FAIL compile: {compiled} {what} compiled, {values} of {calls} calls have a value")
        bad += 1
    print(f"{'FAIL' if bad else 'PASS'} basic compile_{'procs' if proc else 'words'}: "
          f"{programs * count} {what} on whole numbers, {values} values and {calls - values} errors"
          + ("" if bad else ", each the same compiled"))
    yield bad


def check_random(emu: str, rom: str, r: random.Random) -> Iterator[int]:
    """The functions on one line: 0 once their runs are started, then the
    pairs that differ."""
    bad = values = 0
    runs = []
    for _ in range(PROGRAMS):
        program = [definition(r, k) for k in range(PER_PROGRAM)]
        typed = program + ["R=0:A=2.5:B=-3:I%=12"]
        first = len(typed)
        for k in range(PER_PROGRAM):
            calls = [f"R=FNF{k}({argument(r)},{argument(r)}):"
                     '?"=";PEEK(POINTER(R));" ";PEEK(POINTER(R)+1)' for _ in range(CALLS)]
            typed += calls + [f"COMPILE FNF{k}"] + calls
        # HALT comes last, as the keys typed while VARS lists wait in a ring of 31
        runs.append((program, typed, first, start(emu, rom, typed + ["VARS", "HALT"])))
    yield 0
    step = 2 * CALLS + 1
    for program, typed, first, out in runs:
        shown = answers(typed + ["VARS"], out.result())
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
    yield bad


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(str(__doc__).split("\n\n")[1])
    emu, rom = sys.argv[1:]
    r = random.Random(SEED)
    checks = [check_random(emu, rom, r), check_lined(emu, rom, r, LINED_PROGRAMS)]
    for check in checks:
        next(check)
    ARRAYS.extend(["P", "Q%"])
    more = [check_lined(emu, rom, r, LOOPED_PROGRAMS), check_words(emu, rom, r, WORD_PROGRAMS),
            check_words(emu, rom, r, PROC_PROGRAMS, True)]
    for check in more:
        next(check)
    sys.exit(1 if sum([next(check) for check in checks + more]) else 0)


if __name__ == "__main__":
    main()
