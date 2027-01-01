#!/usr/bin/env python3
"""The test of the loader of BASIC's image from a card (issue #153,
monitor_basic.nasm, doc/BASIC_ROM.md, "The cold start").

It takes the ROM of the tests, build/rom_test.bin, whose BASIC has the
flag "keep", and makes the ROM of this test from it, the same BASIC
with "keep" clear, as a release's ROM has it. It makes variants of that
BASIC, as files BASIC*.ROM, each with a version of its own, and with
the text of its version, a word at the address of the header's
BAS_H_TEXT, changed, so that the banner shows which BASIC runs. Some
are broken on purpose. Each run puts them on cards of their own,
FAT32 images that mkfs.fat and mtools make, in the folder NICE, and
runs the ROM in niceemu with the run's input. Its console output, with
the Halted line and the registers left out, and the words that the run
dumps, are compared with test/basload.expected, and written to
BUILD/basload.out.

The ROM in niceemu is RAM, so the loader finds BASIC's part open at
every cold start: SYS 0 loads again, where a board finds it locked.

Some runs have words in the staging area, 0x40000 to 0x4FFFF, at the
start, as a program that a host loaded while the ROM was open, which
the loader leaves alone, or, with the loader's BL_BUSY set, as what a
load leaves that a reset broke off, which it does again.

Before the runs, the host's check of an image, tools/basic_rom.py, which
nicemon.py load --basic, hwtest, and release.py share, gets the same
files, whole and broken: it must take what the loader takes, and refuse
each break, so that a file that passes on the host is not refused on the
board.

Usage: test/basload.py NICEEMU ROM_TEST.bin BUILD
"""

import os
import shutil
import subprocess
import sys
from typing import Callable, NamedTuple, Optional

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(REPO, "tools"))
import basic_rom  # noqa: E402

ASM = os.path.join(REPO, "nice_cpu", "assembler", "niceasm.py")
STEPS = 120_000_000
Image = dict[int, int]
Break = Callable[[list[str]], list[str]]


def text_word(text: str) -> int:
    """Up to 3 characters, packed as .ASCII_B packs them, with a 0 byte."""
    assert len(text) <= 3
    return sum(ord(c) << (8 * i) for i, c in enumerate(text))


def variant(base: Image, version: int, text: str, keep: bool = False,
            ram: Optional[int] = None, entries: Optional[int] = None,
            layout: Optional[int] = None) -> Image:
    """BASIC with another version, text, flags, RAM, or interface, and
    its checksum right."""
    image = dict(base)
    image[basic_rom.H_VERSION] = version
    image[image[basic_rom.H_TEXT]] = text_word(text)
    image[basic_rom.H_FLAGS] = basic_rom.FLAG_TWO | (basic_rom.FLAG_KEEP if keep else 0)
    if ram is not None:
        image[basic_rom.H_RAM] = ram
    iface = image[basic_rom.H_IFACE]
    if entries is not None:
        iface = iface & 0xFFFF0000 | entries
    if layout is not None:
        iface = layout << 16 | iface & 0xFFFF
    image[basic_rom.H_IFACE] = iface
    image[basic_rom.H_SUM] = 0
    image[basic_rom.H_SUM] = -basic_rom.checksum_of(image, image[basic_rom.H_LENGTH]) \
        & basic_rom.MASK
    return image


def one_part(image: Image) -> Image:
    """The image without its second part, the compiler (#279), as those
    of the cores before it."""
    image = {a: w for a, w in image.items() if a < basic_rom.BASE2}
    image[basic_rom.H_FLAGS] &= ~basic_rom.FLAG_TWO
    image[basic_rom.H_SUM] = 0
    image[basic_rom.H_SUM] = -basic_rom.checksum_of(image, image[basic_rom.H_LENGTH]) \
        & basic_rom.MASK
    return image


def other_key(image: Image) -> Image:
    """The image with the compiler of another BASIC, whose checksum holds."""
    image = dict(image)
    image[basic_rom.C_KEY] ^= 1
    image[basic_rom.C_SUM] = 0
    image[basic_rom.C_SUM] = -basic_rom.checksum_of(
        image, image[basic_rom.C_LENGTH], basic_rom.BASE2) & basic_rom.MASK
    return image


def lines(image: Image) -> list[str]:
    return [f"{a:08x} {w:08x}\n" for a, w in sorted(image.items())]


# The breaks of a file, each on the lines of a valid one
def bad_sum(ls: list[str]) -> list[str]:
    a, w = ls[100].split()
    return ls[:100] + [f"{a} {int(w, 16) ^ 1:08x}\n"] + ls[101:]


def bad_magic(ls: list[str]) -> list[str]:
    return ls[:4] + [f"{basic_rom.H_MAGIC:08x} 12345678\n"] + ls[5:]


def out_of_place(ls: list[str]) -> list[str]:
    return ls[:6] + ls[7:]          # no line for the length, BASE+6


def no_flags(ls: list[str]) -> list[str]:
    """No line for BASE+10, the flags, whose word is 0, so the checksum
    holds."""
    assert ls[10] == f"{basic_rom.H_FLAGS:08x} 00000000\n"
    return ls[:10] + ls[11:]


def outside(ls: list[str]) -> list[str]:
    """A word at 0x8000, past the first part and below the second."""
    first = [line for line in ls if line < f"{basic_rom.END:08x}"]
    return first + ["00008000 00000001\n"] + ls[len(first):]


def no_compiler(ls: list[str]) -> list[str]:
    """Cut short after the first part."""
    return [line for line in ls if line < f"{basic_rom.END:08x}"]


def bad_compiler(ls: list[str]) -> list[str]:
    a, w = ls[-100].split()
    return ls[:-100] + [f"{a} {int(w, 16) ^ 1:08x}\n"] + ls[-99:]


def falling(ls: list[str]) -> list[str]:
    return ls[:200] + [ls[201], ls[200]] + ls[202:]


def cut_short(ls: list[str]) -> list[str]:
    return ls[:-100]


def at_base(base: int) -> Break:
    """The layout of an older ROM, with BASIC at base."""
    def brk(ls: list[str]) -> list[str]:
        out = []
        for line in ls:
            addr, word = line.split()
            out.append(f"{int(addr, 16) + base - basic_rom.BASE:08x} {word}\n")
        return out
    return brk


# The ROM before V2.4, with BASIC at 0x4000, and from V2.4 to V3.1, at 0x3000
old_base = at_base(0x4000)
v31_base = at_base(0x3000)


def bad_line(ls: list[str]) -> list[str]:
    return ls[:300] + ["zz\n"] + ls[300:]


def respell(spell: Callable[[str], str]) -> Break:
    """A break that writes the word of line 300 another way, with its
    value kept, so that the checksum holds."""
    def brk(ls: list[str]) -> list[str]:
        a, w = ls[300].split()
        return ls[:300] + [f"{a} {spell(w)}\n"] + ls[301:]
    return brk


# Spellings of a word that Python's int() takes, and the loader does not,
# and a line of 77 characters, one more than the loader takes
prefixed = respell(lambda w: "0x" + w)
signed = respell(lambda w: "+" + w)
underscored = respell(lambda w: w[:4] + "_" + w[4:])
nine_digits = respell(lambda w: "0" + w)
too_long = respell(lambda w: w + " " * 60)
longest = respell(lambda w: w + " " * 59)


def crlf_blank(ls: list[str]) -> list[str]:
    """CR LF line ends, blank lines, TABs, and a line of 76 characters,
    the most, which the loader takes."""
    return ["\r\n"] + [line.replace(" ", "\t").replace("\n", "\r\n\r\n")
                       for line in longest(ls)]


class File(NamedTuple):
    name: str
    image: Image
    brk: Optional[Break] = None


class Run(NamedTuple):
    title: str
    sd0: Optional[list[File]]
    sd1: Optional[list[File]] = None
    keys: str = "halt\r"
    rom_keep: bool = False      # the ROM's BASIC keeps "keep"
    prog: Optional[str] = None  # an assembly program, after the ROM
    dump: str = ""
    rom_break: bool = False     # the ROM's BASIC has a wrong checksum
    extra: str = ""             # lines of the .bin file, after the ROM


# A program at 0x50000, above the staging area, 0x40000-0x4FFFF, which mon_exit, entry 1,
# leaves with R1 a word that it pushes at the top of its stack, below
# BASIC's RAM: at 0xFFFFCFFF for 8K words of it, and 0xFFFFE7FF for 2K.
EXIT = """                .ORG    0x50000
                MOVE    R1, 0x1234ABCD
                JMP     2
"""
# The RAM's words for bin_line, 128K as on the MEGA65
RAM128K = "FFFFFF9E 00020000\n"
# The same program at 0x40000, in the staging area, as a host loads one
STAY = EXIT.replace("0x50000", "0x40000")
# The last word of the staging area alone
LAST = "0004FFFF 00000001\n"
# What a load leaves that a reset broke off: words of a file in the
# staging area, and the loader's BL_BUSY, 0xFFFFF70D, not 0
BROKEN_OFF = "00040000 DEADBEEF\n00042000 00000001\nFFFFF70D 00000001\n"
BUSY_DUMP = "-d 0x40000:1 -d 0x42000:1 -d 0xFFFFF70D:1"


# A function compiled, which VARS lists then, and called
COMPILES = "10 def fna(x)=x+1\r20 compile fna\r30 print fna(2)\rrun\rvars\rhalt\r"


def card(path: str, files: list[File]) -> None:
    with open(path, "wb") as img:
        img.truncate(40 * 1024 * 1024)
    subprocess.run(["mkfs.fat", "-F", "32", "-s", "1", "-i", "4E494345", path],
                   check=True, stdout=subprocess.DEVNULL)
    subprocess.run(["mmd", "-i", path, "::NICE"], check=True)
    for i, f in enumerate(files):
        src = f"{path}.{i}"
        ls = lines(f.image)
        if f.brk:
            ls = f.brk(ls)
        with open(src, "w", newline="") as out:
            out.writelines(ls)
        subprocess.run(["mcopy", "-i", path, src, f"::NICE/{f.name}"], check=True)


def host(work: str, image: Image) -> None:
    """The host's check of the files: None for one that it must take, or
    a part of the reason that it must give."""
    cases: list[tuple[str, Optional[Break], Optional[str]]] = [
        ("the whole file", None, None),
        ("CR LF, TABs, blank lines, and a line of 76 characters", crlf_blank, None),
        ("a bad checksum", bad_sum, "bad checksum"),
        ("no magic word", bad_magic, "no magic word"),
        ("no line for BASE+6", out_of_place, f"no line for the header's word at {basic_rom.H_LENGTH:04X}"),
        ("no compiler", no_compiler, "no magic word NCMP"),
        ("a bad checksum of the compiler", bad_compiler, "bad checksum of the compiler"),
        ("no line for BASE+10, whose word is 0", no_flags,
         f"no line for the header's word at {basic_rom.H_FLAGS:04X}"),
        ("an address past BASIC's part", outside, "outside"),
        ("addresses that fall", falling, "does not rise"),
        ("a file cut short", cut_short, "bad checksum of the compiler"),
        ("a line that is no address and word", bad_line, "not an address and a word"),
        ("a word with 0x before it", prefixed, "not an address and a word"),
        ("a word with a sign", signed, "not an address and a word"),
        ("a word with an underscore", underscored, "not an address and a word"),
        ("a word of 9 digits", nine_digits, "not an address and a word"),
        ("a line of 77 characters", too_long, "more than 76 characters"),
    ]
    for n, (title, brk, want) in enumerate(cases):
        path = os.path.join(work, f"host{n}.rom")
        ls = lines(one_part(image) if brk is no_flags else image)
        with open(path, "w", newline="") as f:
            f.writelines(brk(ls) if brk else ls)
        got: Optional[str] = None
        try:
            basic_rom.check(basic_rom.read_image(path))
        except (basic_rom.ImageError, ValueError) as e:
            got = str(e)
        if (got is None) != (want is None) or (want and got and want not in got):
            print(f"FAIL monitor basload: basic_rom.py's check of {title}: "
                  f"{got or 'taken'}, want {want or 'taken'}")
            sys.exit(1)


def main() -> None:
    emu, rom_test, build = sys.argv[1:4]
    work = os.path.join(build, "basload")
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    words: Image = {}
    with open(rom_test) as f:
        for line in f:
            if line.strip():
                a, w = line.split()
                words[int(a, 16)] = int(w, 16)
    monitor = {a: w for a, w in words.items() if a < basic_rom.BASE}
    base = {a: w for a, w in words.items() if basic_rom.in_parts(a)}
    # The ROM's BASIC: the tests' V9.9, with "keep" clear, its text kept
    rom_bas = dict(base)
    rom_bas[basic_rom.H_FLAGS] = basic_rom.FLAG_TWO
    rom_bas[basic_rom.H_SUM] = 0
    rom_bas[basic_rom.H_SUM] = -basic_rom.checksum_of(rom_bas, rom_bas[basic_rom.H_LENGTH]) \
        & basic_rom.MASK

    def v(major: int, minor: int, text: str, keep: bool = False,
          ram: Optional[int] = None, entries: Optional[int] = None,
          layout: Optional[int] = None) -> Image:
        return variant(base, major << 24 | minor << 16, text, keep, ram, entries, layout)

    host(work, v(10, 0, "A"))
    runs = [
        Run("no card: the ROM's BASIC", None, keys="ver\rhalt\r"),
        Run("a card with no BASIC*.ROM", [File("BASIC.BIN", v(10, 0, "A")),
                                          File("NOTBASIC.ROM", v(10, 0, "B"))]),
        Run("a newer BASIC: taken", [File("BASIC-V10.ROM", v(10, 0, "A"))], keys="ver\rhalt\r"),
        Run("its name in lower case, with CR LF, TABs, and blank lines",
            [File("basic-x.rom", v(10, 0, "A"), crlf_blank)]),
        Run("an older BASIC: taken, with a notice", [File("BASIC-V9.8.ROM", v(9, 8, "9.8"))]),
        Run("the ROM's BASIC with keep: no load", [File("BASIC-V10.ROM", v(10, 0, "A"))],
            rom_keep=True),
        Run("a bad checksum", [File("BASIC-1.ROM", v(10, 0, "A"), bad_sum)]),
        Run("no magic word", [File("BASIC-2.ROM", v(10, 0, "A"), bad_magic)]),
        Run("a header line out of place", [File("BASIC-3.ROM", v(10, 0, "A"), out_of_place)]),
        Run("more entries than the table has",
            [File("BASIC-4.ROM", v(10, 0, "A", entries=0xFFFF))]),
        Run("another layout of the monitor's RAM, the 25 rows of layout 1",
            [File("BASIC-5.ROM", v(10, 0, "A", layout=1))]),
        Run("a BASIC of the cores before V3.0, with jumps of two words, layout 2",
            [File("BASIC-11.ROM", v(10, 0, "A", layout=2))]),
        Run("too much RAM", [File("BASIC-6.ROM", v(10, 0, "A", ram=0x4000))]),
        Run("an address past BASIC's part", [File("BASIC-7.ROM", v(10, 0, "A"), outside)]),
        Run("addresses that fall", [File("BASIC-8.ROM", v(10, 0, "A"), falling)]),
        Run("a file cut short", [File("BASIC-9.ROM", v(10, 0, "A"), cut_short)]),
        Run("a BASIC of one part, as of the cores before the compiler's: taken, and COMPILE does nothing",
            [File("BASIC-12.ROM", one_part(v(10, 0, "A")))], keys=COMPILES),
        Run("a BASIC of two parts: taken, and COMPILE compiles",
            [File("BASIC-13.ROM", v(10, 0, "A"))], keys=COMPILES),
        Run("no compiler, with the flag for one",
            [File("BASIC-14.ROM", v(10, 0, "A"), no_compiler)], keys=COMPILES),
        Run("the compiler of another BASIC", [File("BASIC-15.ROM", other_key(v(10, 0, "A")))]),
        Run("a bad checksum of the compiler", [File("BASIC-16.ROM", v(10, 0, "A"), bad_compiler)]),
        Run("a bad line", [File("BASIC-10.ROM", v(10, 0, "A"), bad_line)]),
        Run("a file of the cores before V2.4, at 0x4000",
            [File("BASIC-OLD.ROM", one_part(v(10, 0, "A")), old_base)]),
        Run("a file of the cores from V2.4 to V3.1, at 0x3000",
            [File("BASIC-V31.ROM", one_part(v(10, 0, "A")), v31_base)]),
        Run("no line for a word of the header that is 0",
            [File("BASIC-11.ROM", one_part(v(10, 0, "A")), no_flags)]),
        Run("words that Python takes, and a line of 77 characters: the ROM's",
            [File("BASIC-P.ROM", v(10, 5, "P"), prefixed),
             File("BASIC-S.ROM", v(10, 4, "S"), signed),
             File("BASIC-U.ROM", v(10, 3, "U"), underscored),
             File("BASIC-N.ROM", v(10, 2, "N"), nine_digits),
             File("BASIC-L.ROM", v(10, 1, "L"), too_long)]),
        Run("three versions: the newest", [File("BASIC-A.ROM", v(10, 1, "A1")),
                                           File("BASIC-B.ROM", v(10, 2, "A2")),
                                           File("BASIC-C.ROM", v(10, 0, "A0"))]),
        Run("the newest broken: the next", [File("BASIC-A.ROM", v(10, 1, "A1")),
                                            File("BASIC-B.ROM", v(10, 2, "A2"), bad_sum),
                                            File("BASIC-C.ROM", v(10, 0, "A0"))]),
        Run("all broken: the ROM's", [File("BASIC-A.ROM", v(10, 1, "A1"), cut_short),
                                      File("BASIC-B.ROM", v(10, 2, "A2"), bad_sum)]),
        Run("the same version on both slots: slot 0's",
            [File("BASIC-S.ROM", v(10, 0, "S0"))], [File("BASIC-S.ROM", v(10, 0, "S1"))]),
        Run("a newer one on slot 1", [File("BASIC-S.ROM", v(10, 0, "S0"))],
            [File("BASIC-S.ROM", v(10, 1, "S1"))]),
        Run("slot 1 only", [], [File("BASIC-S.ROM", v(10, 0, "S1"))]),
        Run("SYS 0 loads again in niceemu", [File("BASIC-V10.ROM", v(10, 0, "A"))],
            keys="sys 0\rhalt\r"),
        Run("a file with keep: taken, and SYS 0 keeps it",
            [File("BASIC-V10.ROM", v(10, 0, "A", keep=True))], keys="sys 0\rhalt\r"),
        Run("8K words of BASIC's RAM: mon_exit's stack, and LOAD's end",
            [File("BASIC-V10.ROM", v(10, 0, "A", ram=0x2000))],
            keys="sys 0x50000\rload\r5CBFF 5\r5CC00 6\r\rhalt\r",
            prog=EXIT, dump="-d 0xFFFFCFFF:1 -d 0x5CBFF:2"),
        Run("2K words: the same", [File("BASIC-V10.ROM", v(10, 0, "A", ram=0x800))],
            keys="sys 0x50000\rload\r5E3FF 5\r5E400 6\r\rhalt\r",
            prog=EXIT, dump="-d 0xFFFFDFFF:1 -d 0xFFFFE7FF:1 -d 0x5E3FF:2"),
        Run("a program at 0x40000: it stays, and the ROM's BASIC runs it",
            [File("BASIC-V10.ROM", v(10, 0, "A"))], keys="sys 0x40000\rhalt\r",
            prog=STAY, dump="-d 0x40000:3"),
        Run("a word at the end of the staging area: no load either",
            [File("BASIC-V10.ROM", v(10, 0, "A"))], extra=LAST, dump="-d 0x4FFFF:1"),
        Run("a program, and the ROM's BASIC not whole: the card's, and no program",
            [File("BASIC-V10.ROM", v(10, 0, "A"))], prog=STAY, dump="-d 0x40000:3",
            rom_break=True),
        Run("the same with no card: the program stays", None, keys="sys 0x40000\rhalt\r",
            prog=STAY, dump="-d 0x40000:3", rom_break=True),
        Run("a load that a reset broke off: again",
            [File("BASIC-V10.ROM", v(10, 0, "A"))], extra=BROKEN_OFF, dump=BUSY_DUMP),
        Run("the same with no card: the staging area zeroed", None,
            extra=BROKEN_OFF, dump=BUSY_DUMP),
    ]

    out: list[str] = []
    for n, run in enumerate(runs):
        rom = os.path.join(work, f"rom{n}.bin")
        bas = dict(base if run.rom_keep else rom_bas)
        if run.rom_break:
            bas[basic_rom.H_SUM] ^= 1
        with open(rom, "w") as f:
            f.writelines(lines(monitor))
            f.writelines(lines(bas))
            if run.prog:
                src = os.path.join(work, f"prog{n}.nasm")
                with open(src, "w") as p:
                    p.write(run.prog)
                subprocess.run([sys.executable, ASM, "-o", src + ".bin", src], check=True)
                with open(src + ".bin") as p:
                    f.write(p.read())
                f.write(RAM128K)
            f.write(run.extra)
        args = [emu, "-s", "-n", str(STEPS), "-i", os.path.join(work, f"in{n}.txt")]
        with open(args[-1], "w") as f:
            f.write(run.keys)
        for slot, files in ((0, run.sd0), (1, run.sd1)):
            if files is not None:
                img = os.path.join(work, f"card{n}_{slot}.img")
                card(img, files)
                args += [f"--sd{slot}", img]
        args += run.dump.split()
        args.append(rom)
        res = subprocess.run(args, capture_output=True)
        out.append(f"== {run.title}\n")
        skip = False
        for line in res.stdout.decode("latin-1").replace("\r\n", "\n").splitlines():
            if line.startswith("Halted (HALT)"):
                skip = True
            elif skip and line.startswith("R12 "):
                skip = False
                continue
            if not skip:
                out.append(line + "\n")
        out.append(f"exit {res.returncode}\n")

    got = os.path.join(build, "basload.out")
    with open(got, "w") as f:
        f.writelines(out)
    want = os.path.join(HERE, "basload.expected")
    if not os.path.exists(want) or open(want).read() != "".join(out):
        subprocess.run(["diff", want, got])
        print("FAIL monitor basload")
        sys.exit(1)
    print("PASS monitor basload")


if __name__ == "__main__":
    main()
