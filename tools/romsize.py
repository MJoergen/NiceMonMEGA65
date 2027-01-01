#!/usr/bin/env python3
"""Measure the ROM's words, and keep their tables in monitor/INTERNALS.md.

The tables of "The ROM's words" in monitor/INTERNALS.md, and of "Its
words" in basic/README.md and tls/README.md, are this script's output, between the comments <!-- romsize NAME --> and
<!-- /romsize NAME -->. The ROM is three images, assembled apart, the
monitor's, BASIC's (issue #152), and the TLS image (doc/TLS.md), and each
has a table. The script
joins the sources of each as the Makefile does, with a label in front of each part and of each run of .ASCII
strings, with the .DAT 0 that ends a packed one, assembles them with
niceasm.py --symbols, and takes each part's words from the labels'
addresses. The encoded lines of HELP, build/basic_help.nasm, are text
though they are .DAT words. The words it assembles must
be those of the build's .bin, or it fails, so a label never moves a
word.

  romsize.py rom --doc D --basic-doc E --tls-doc F [--write]
          --monitor B SOURCES... --basic B SOURCES... --tls B SOURCES...
      the table of the ROM and the monitor's, in D, monitor/INTERNALS.md,
      BASIC's, in E, basic/README.md, and the TLS image's, in F,
      tls/README.md; after --monitor, --basic, and --tls,
      the image's .bin, then the files that its Makefile joins into it,
      in that order
  romsize.py demo --bin B --doc D [--write] SOURCES...
      the demo's table, of demo.bin, which is not in the ROM (#129), in
      demo/README.md

Without --write, it compares the tables with those in D, and exits with
1 when they differ: make -C monitor test and make -C demo test run it
so. With --write, it writes them into D: make romsize. Only the Python
standard library is used.
"""

import argparse
import difflib
import os
import re
import subprocess
import sys
import tempfile
from typing import NamedTuple

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEASM = os.path.join(REPO, "nice_cpu", "assembler", "niceasm.py")

# The sources of the two images, by their names, and what each one is
ROM_PARTS = {
    "monitor.nasm": "The dispatch table, the HAL, and the cold start",
    "basic.nasm": "The vectors, the header, the main loop, the scanner, the keywords, the messages, "
                  "and the decoder of `HELP`'s lines",
    "basic_expr.nasm": "The numbers: the tokenizer, the expressions, the functions, the "
                       "variables, the errors, `PRINT`, `LET`, and `POKE`",
    "basic_prog.nasm": "The programs: the lines, `LIST`, `RUN`, the jumps, the loops, the "
                       "break key, `INPUT`, `GET`, the arrays, and `HIMEM`",
    "basic_cmd.nasm": "The routines of the statements that were the commands",
    "basic_net.nasm": "`DHCP`, `NTP`, TFTP, `HTTP$`, `URL$`, UDP, and TCP",
    "basic_time.nasm": "`TIME`, and the clock's side of `NTP`",
    "basic_dis.nasm": "The disassembler of `DIS`",
    "basic_edit.nasm": "The screen editor, `AUTO`, `RENUMBER`, `FIND`, and `CHANGE`",
    "basic_str.nasm": "The strings: the heap, its sweep, the functions of strings, `DATA`, "
                      "`READ`, and `TIME$`",
    "basic_struct.nasm": "The structure: `ON ... GOTO`, `ON ... GOSUB`, `DEF FN`, `DEF PROC`, `LOCAL`, `DO`, `LOOP`, `EXIT`, and the block `IF`",
    "basic_mach.nasm": "The machine: `TI`, `SLEEP`, `FOREGROUND`, `BACKGROUND`, `CURSOR`, `RCURSOR`, `CHAR`, `USR`, and the sprites",
    "basic_trap.nasm": "The errors in a program: `TRAP`, `RESUME`, `ER`, `EL`, and `ERR$`, and the failures, with `DS` and `DS$`",
    "basic_snd.nasm": (
        "The sound: `OPM`, `SOUND`, `VOL`, `ENVELOPE`, `INSTRUMENT`, "
        "`PLAY`, `TEMPO`, `RPLAY`, `SAMPLE`, `RSAMPLE`, and the tick"
    ),
    "basic_file.nasm": (
        "The data files: `DOPEN#`, `APPEND#`, `DCLOSE`, `PRINT#`, `INPUT#`, "
        "`LINE INPUT#`, `GET#`, `BPUT#`, `SEEK#`, `BGET`, `EOF`, `LOF`, and `DIR$`"
    ),
    "basic_dbg.nasm": "The debugger: `TRACE`, `STEP`, the line shown at a stop, `BREAK`, `VARS`, `WHERE`, and `PROFILE`",
    "basic_comp.nasm": "The compiler, `COMPILE`, the image's second part, in the MEGA65's ROM alone",
    "monitor_sd.nasm": "The sector routines",
    "monitor_fat.nasm": "FAT32, the file entries, and TAB",
    "monitor_eth.nasm": "The network, and its entries",
    "monitor_tcp.nasm": "TCP",
    "monitor_clock.nasm": "The clock: `clock_set`, the dates of files, and the real-time clock",
    "monitor_basic.nasm": "The loader of BASIC's image from a card",
    "monitor_tls.nasm": "The entries of TLS, which go to the TLS image",
    "monitor_http.nasm": "The HTTP client",
    "tls.nasm": "The header, the vectors, and the TLS area",
    "tls_lib.nasm": "The MPU's names and the word addresses of the entries",
    "tls_sha.nasm": "SHA-256",
    "tls_sha512.nasm": "SHA-384 and SHA-512",
    "tls_hmac.nasm": "HMAC-SHA256 and HKDF",
    "tls_aead.nasm": "ChaCha20, Poly1305, and their AEAD",
    "tls_bn.nasm": "The products of numbers of many words",
    "tls_x25519.nasm": "X25519 and its field",
    "tls_ed25519.nasm": "Ed25519's signature and its check, in slices",
    "tls_rsa.nasm": "RSA's check of a signature, PKCS#1 v1.5 and PSS",
    "tls_ec.nasm": "ECDSA's check of a signature, on P-256 and P-384",
    "tls_rand.nasm": "`random_fill`",
    "tls_x509.nasm": "The certificates of X.509: their fields, their dates, and the host's name",
    "ssh_names.nasm": "SSH's names, and a key's fingerprint",
    "ssh_key.nasm": "SSH's host key: OpenSSH's key file",
    "ssh_common.nasm": "What SSH's two sides share: `ssh_state` to `ssh_hostkey`, the transport, and the channel",
    "ssh_cipher.nasm": "SSH's cipher, `chacha20-poly1305@openssh.com`",
    "ssh_server.nasm": "The SSH server, `ssh_listen`",
    "ssh_client.nasm": "The SSH client, `ssh_connect`",
    "tls_client.nasm": "The client of TLS 1.3, `tls_open` to `tls_close`, and the check of the certificates",
    "tls_roots.nasm": "The anchors, which `roots.py` writes from `roots/*.der`",
    "tls_end.nasm": "The label of the image's end",
    "common.nasm": "What the images share: texts, IP addresses, and dates",
    "monlib.nasm": "The routines that programs join, in BASIC's image without `_io_gets`",
    "mon.nasm": "Of the stubs of the entries, that of `mon_putc` alone",
    "folder.nasm": "The folder's name",
    "basic_help.nasm": "The lines of `HELP`, encoded by pairs from `help.txt`",
    "basic_folder.nasm": "The texts with the folder's name: `DIR`'s, and the error of a "
                         "card without it",
    "version_test.nasm": "The version in the banner, the tests' `V9.9`",
}
# The sources whose .DAT words are text: the lines of HELP, encoded
# (tools/basic_help.py)
TEXT_PARTS = {"basic_help.nasm"}
# The second part of BASIC's image, the compiler (monitor/common.nasm)
COMP_BASE = 0xE000
# The sources that are nice_cpu's
NICE_CPU_SOURCES = {"demo.nasm"}
# The demo's parts: the label that starts each, what it is, and whether
# it is code. The words before the first label are the entry's.
DEMO_PARTS = [
    ("TYPEW", "F1, the typewriter, with `CELL`, `FILL`, and `PRINT`, "
     "which the other demos call too", True),
    ("KCODES", "F3, the key codes", True),
    ("CHARS", "F5, the characters and the colors", True),
    ("COUNTS", "F7, the counters and the prime sieve, with `DEC64`, "
     "which F9 and F11 call too", True),
    ("GAME", "F9, the comet", True),
    ("BOARD", "F11, the self-tests and the network's addresses", True),
    ("MONITOR", "F12, the return to the monitor", True),
    ("POLL", "The keys and their escape sequences, the frame of the "
     "screen, and the scroll", True),
    ("FKEYS", "The function keys, the menu, the title bar, and the welcome", False),
    ("K_TEXTS", "The texts of F3", False),
    ("C_TEXTS", "The texts and the colors of F5", False),
    ("P_TEXTS", "The texts of F7", False),
    ("G_TEXTS", "The texts and the steps of F9, and the shifts of F11's "
     "MAC address", False),
    ("S_TEXTS", "The texts of F11", False),
    ("MATH", "The script of F11's test of the math unit", False),
]
DEMO_FILES = {
    "colors.nasm": "The names of the colors, which take no words",
    "text.nasm": "The board's texts: the name, the welcome, the keys, and "
                 "the note on the clock",
    "version.nasm": "The version in the title bar, the tests' `V9.9`",
}


class Part(NamedTuple):
    """A part of an image: its source, what it is, its words, and how
    many of them are .ASCII text."""
    source: str
    what: str
    words: int
    text: int


class Marker:
    """Joins sources with labels in front of the parts and the runs of
    .ASCII strings, and gives each part's words and text once the joined
    file is assembled."""

    def __init__(self) -> None:
        self.lines: list[str] = []
        self.parts: list[tuple[str, str]] = []
        self.runs = 0
        self.in_run = False
        self.dat_text = False

    def part(self, source: str, what: str, text: bool = False) -> None:
        """A new part, whose .DAT words are text too with text."""
        self.end_run()
        self.lines.append(f"ZZP_{len(self.parts)}\n")
        self.parts.append((source, what))
        self.dat_text = text

    def restart(self) -> None:
        """The last part starts here, after an .ORG, and the one before it
        ended before that."""
        name = f"ZZP_{len(self.parts) - 1}\n"
        self.lines[self.lines.index(name)] = f"ZZO_{len(self.parts) - 1}\n"
        self.lines.append(name)

    def end_run(self) -> None:
        if self.in_run:
            self.lines.append(f"ZZE_{self.runs}\n")
            self.runs += 1
            self.in_run = False

    def line(self, line: str) -> None:
        # A .DAT 0 right after a text is its end, the 0 byte of a packed
        # text whose length is a multiple of 4 (monitor/monitor.nasm)
        is_text = re.match(r"^\S*\s+\.ASCII", line) is not None or (
            self.in_run and re.match(r"^\s+\.DAT\s+0\s*(;.*)?$", line) is not None) or (
            self.dat_text and re.match(r"^\S*\s+\.DAT\b", line) is not None)
        if is_text and not self.in_run:
            self.lines.append(f"ZZT_{self.runs}_{len(self.parts) - 1}\n")
            self.in_run = True
        elif not is_text and self.in_run and line.strip() \
                and not line.lstrip().startswith(";"):
            self.end_run()
        self.lines.append(line if line.endswith("\n") else line + "\n")

    def measure(self, bin_path: str) -> list[Part]:
        """Assemble, check the words against bin_path, and give the parts."""
        self.end_run()
        self.lines.append("ZZP_END\n")
        with tempfile.TemporaryDirectory() as tmp:
            src = os.path.join(tmp, "all.nasm")
            out = os.path.join(tmp, "all.bin")
            sym = os.path.join(tmp, "all.sym")
            with open(src, "w") as f:
                f.writelines(self.lines)
            subprocess.run([sys.executable, NICEASM, "--symbols", sym, "-o", out, src],
                           check=True)
            if words(out) != words(bin_path):
                sys.exit(f"romsize.py: the measured words differ from {bin_path}")
            labels: dict[str, int] = {}
            with open(sym) as f:
                for entry in f:
                    hex_addr, name = entry.split()
                    if name.startswith("ZZ"):
                        labels[name] = int(hex_addr, 16)
        text = [0] * len(self.parts)
        for name, start in labels.items():
            if name.startswith("ZZT_"):
                _, run, part = name.split("_")
                text[int(part)] += labels[f"ZZE_{run}"] - start
        ends = [labels.get(f"ZZO_{i}", labels[f"ZZP_{i}"]) for i in range(1, len(self.parts))] \
            + [labels["ZZP_END"]]
        return [Part(source, what, ends[i] - labels[f"ZZP_{i}"], text[i])
                for i, (source, what) in enumerate(self.parts)]


def words(path: str) -> list[tuple[int, int]]:
    """The address and word pairs of a .bin file."""
    with open(path) as f:
        return [(int(a, 16), int(w, 16)) for a, w in (line.split() for line in f if line.strip())]


def source_name(path: str) -> str:
    """The name of a source in the tables: nice_cpu's as such, the
    build's with build/, and the others as they are."""
    base = os.path.basename(path)
    if base in NICE_CPU_SOURCES:
        return f"nice_cpu's `{base}`"
    if os.path.basename(os.path.dirname(os.path.abspath(path))) in ("build", "test"):
        return f"`build/{base}`"
    return f"`{base}`"


def table(parts: list[Part]) -> list[str]:
    rows = ["| Source | What it is | Words | Text |", "|---|---|---:|---:|"]
    for p in parts:
        rows.append(f"| {p.source} | {p.what} | {p.words} | {p.text} |")
    rows.append(f"| In all | | {sum(p.words for p in parts)} | "
                f"{sum(p.text for p in parts)} |")
    return rows


def image_table(bin_path: str, sources: list[str]) -> tuple[list[str], int, int]:
    """The table of an image, and its first address and its end."""
    marker = Marker()
    for path in sources:
        base = os.path.basename(path)
        marker.part(source_name(path), ROM_PARTS[base], base in TEXT_PARTS)
        for line in open(path):
            marker.line(line)
            # The second part of BASIC's image, at an address of its own
            if re.match(r"^\s+\.ORG\s+COMP_BASE\b", line):
                marker.restart()
    parts = marker.measure(bin_path)
    # The image, and apart from it the second part of BASIC's
    addrs = [a for a, _ in words(bin_path)]
    second = [a for a in addrs if a >= COMP_BASE]
    first, end = min(addrs), max(a for a in addrs if a < COMP_BASE) + 1
    size = end - first + (max(second) + 1 - COMP_BASE if second else 0)
    # The first part starts at 0, before its .ORG, BASIC's at BASIC_BASE
    parts[0] = parts[0]._replace(words=parts[0].words - first)
    if sum(p.words for p in parts) != size:
        sys.exit(f"romsize.py: the parts of {bin_path} do not add up to its words")
    return table(parts), first, end


def rom_tables(args: argparse.Namespace) -> dict[str, list[str]]:
    monitor, mon_first, mon_end = image_table(args.monitor[0], args.monitor[1:])
    basic, bas_first, bas_end = image_table(args.basic[0], args.basic[1:])
    tls, tls_first, tls_end = image_table(args.tls[0], args.tls[1:])
    comp_end = max(a for a, _ in words(args.basic[0])) + 1
    rom = 0x8000
    if mon_first != 0 or mon_end > bas_first or bas_end > rom or tls_first != rom \
            or tls_end > COMP_BASE:
        sys.exit("romsize.py: the images overlap, or pass the ROM")
    layout = [
        "| Part | Address | Words |",
        "|---|---|---:|",
        f"| The monitor | `0x0000`–`0x{mon_end - 1:04X}` | {mon_end} |",
        f"| Free | `0x{mon_end:04X}`–`0x{bas_first - 1:04X}` | {bas_first - mon_end} |",
        f"| BASIC | `0x{bas_first:04X}`–`0x{bas_end - 1:04X}` | {bas_end - bas_first} |",
        f"| Free | `0x{bas_end:04X}`–`0x{rom - 1:04X}` | {rom - bas_end} |",
        f"| TLS, the MEGA65's alone | `0x{tls_first:04X}`–`0x{tls_end - 1:04X}` | "
        f"{tls_end - tls_first} |",
        f"| Free | `0x{tls_end:04X}`–`0x{COMP_BASE - 1:04X}` | {COMP_BASE - tls_end} |",
        f"| BASIC's compiler, the MEGA65's alone | `0x{COMP_BASE:04X}`–`0x{comp_end - 1:04X}` | "
        f"{comp_end - COMP_BASE} |",
        f"| Free | `0x{comp_end:04X}`–`0xFFFF` | {0x10000 - comp_end} |",
    ]
    return {"layout": layout, "monitor": monitor, "basic": basic, "tls": tls}


def demo_tables(args: argparse.Namespace) -> dict[str, list[str]]:
    marker = Marker()
    code = {label for label, _, is_code in DEMO_PARTS if is_code}
    whats = {label: what for label, what, _ in DEMO_PARTS}
    seen: list[str] = []
    for path in args.sources:
        base = os.path.basename(path)
        if base == "demo.nasm":
            for line in open(path):
                m = re.match(r"^([A-Z_][A-Z0-9_]*)\b", line)
                if m and m[1] in whats and ".EQU" not in line:
                    marker.part(f"`demo.nasm`, `{m[1]}`", whats[m[1]])
                    seen.append(m[1])
                marker.line(line)
                # The image starts here; the .ORG and .RES before it are
                # the variables, which are not in it
                if re.match(r"^\s+\.ORG\s+0x40000\b", line):
                    marker.part("`demo.nasm`, from `0x40000`",
                                "The entry, which jumps to the typewriter")
        else:
            marker.part(f"`demo/{base}`" if base == "text.nasm" else source_name(path),
                        DEMO_FILES[base])
            for line in open(path):
                marker.line(line)
    missing = [label for label in whats if label not in seen]
    if missing:
        sys.exit(f"romsize.py: no label {', '.join(missing)} in demo.nasm; "
                 "update DEMO_PARTS")
    parts = marker.measure(args.bin)
    demo = words(args.bin)
    first = min(a for a, _ in demo)
    span = max(a for a, _ in demo) + 1 - first
    if sum(p.words for p in parts) != span:
        sys.exit("romsize.py: the demo's parts do not add up to its words")
    n_code = parts[0].words + sum(
        p.words for p in parts if any(p.source.endswith(f"`{c}`") for c in code))
    demo_rows = table(parts) + [
        "",
        f"The code is {n_code} words, and the texts and tables {span - n_code}. "
        f"They are at `0x{first:04X}`–`0x{first + span - 1:04X}`, in {len(demo)} "
        "lines of `demo.bin`, one for each word but the unused ones, which "
        "the assembler skips.",
    ]
    return {"demo": demo_rows}


def update(doc: str, tables: dict[str, list[str]], write: bool) -> bool:
    """Compare the tables with those of doc, or write them into it.
    True when they were the same."""
    with open(doc) as f:
        old = f.read()
    new = old
    for name, rows in tables.items():
        pattern = re.compile(rf"(<!-- romsize {name} -->\n).*?(<!-- /romsize {name} -->)",
                             re.S)
        if not pattern.search(new):
            sys.exit(f"romsize.py: no <!-- romsize {name} --> in {doc}")
        new = pattern.sub(lambda m: m[1] + "\n".join(rows) + "\n" + m[2], new)
    if new == old:
        return True
    if write:
        with open(doc, "w") as f:
            f.write(new)
        print(f"romsize.py: wrote the tables of {', '.join(tables)} into {doc}")
        return True
    sys.stdout.writelines(difflib.unified_diff(old.splitlines(True), new.splitlines(True),
                                               doc, "measured"))
    print(f"FAIL romsize: the tables of {doc} differ from the build; run make romsize")
    return False


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("image", choices=["rom", "demo"])
    parser.add_argument("--bin", help="the demo's .bin, which must match")
    parser.add_argument("--monitor", nargs="+", metavar="FILE",
                        help="the monitor's .bin, which must match, and its sources")
    parser.add_argument("--basic", nargs="+", metavar="FILE",
                        help="BASIC's .bin, which must match, and its sources")
    parser.add_argument("--doc", required=True, help="the Markdown file with the tables")
    parser.add_argument("--basic-doc", help="for rom, the Markdown file with BASIC's table")
    parser.add_argument("--tls", nargs="+", metavar="FILE",
                        help="the TLS image's .bin, which must match, and its sources")
    parser.add_argument("--tls-doc", help="for rom, the Markdown file with the TLS image's table")
    parser.add_argument("--write", action="store_true", help="write the tables into it")
    parser.add_argument("sources", nargs="*")
    # The demo's sources follow its options
    args = parser.parse_intermixed_args()
    if args.image == "rom":
        if not args.monitor or len(args.monitor) < 2 or not args.basic or len(args.basic) < 2 \
                or not args.tls or len(args.tls) < 2 or not args.basic_doc or not args.tls_doc:
            parser.error("rom needs --basic-doc and --tls-doc, and --monitor, --basic, and "
                         "--tls, each with a .bin and its sources")
        tables = rom_tables(args)
        basic = {"basic": tables.pop("basic")}
        tls = {"tls": tables.pop("tls")}
        # All are compared, so that a failure shows every table that differs
        ok_rom = update(args.doc, tables, args.write)
        ok_bas = update(args.basic_doc, basic, args.write)
        ok = update(args.tls_doc, tls, args.write) and ok_rom and ok_bas
    else:
        if not args.bin or not args.sources:
            parser.error("demo needs --bin and its sources")
        ok = update(args.doc, demo_tables(args), args.write)
    if ok and not args.write:
        print(f"PASS romsize {args.image}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
