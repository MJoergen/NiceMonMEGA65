#!/usr/bin/env python3
"""Check the table of BASIC's RAM in INTERNALS.md against the sources.

Usage: test/ram_map.py INTERNALS.md COMMON.nasm SOURCES...

The table of "BASIC's RAM" in basic/INTERNALS.md lists the words of
BASIC's RAM, BASIC_WORDS words from STACK, which COMMON.nasm, the
monitor's common.nasm, defines. The words are the .EQUs of SOURCES,
BASIC's own sources, whose names start with V_. A row is a range, the
first word and the last, its word, or - for words not used, the file of
the word, and what it holds. The checks:

- Each V_ word of the sources has a row, with its address, which may be
  a name or a name plus a number, and its file, and each row's word is
  one of the sources'.
- The rows go up in the order of their addresses. Those whose text
  starts with "In `" or "Over `" share the words of another, and lie in
  BASIC's RAM; the others, - among them, follow one another with no gap
  and no overlap, from STACK to its last word.

Exits with status 1 when a check fails. Only the Python standard
library is used.
"""

import os
import re
import sys

EQU = re.compile(r"^(\w+)\s+\.EQU\s+([^\s;]+)")
ROW = re.compile(r"^\| `0x([0-9A-F]{8})`(?:–`([0-9A-F]{4})`)? \| ([^|]*)\| ([^|]*)\| ([^|]*)\|$")
SHARED = ("In `", "Over `")


def equs(path: str) -> dict[str, str]:
    """The .EQUs of the file at path: their names and their values."""
    found: dict[str, str] = {}
    with open(path) as f:
        for line in f:
            m = EQU.match(line)
            if m:
                found[m[1]] = m[2]
    return found


def value(text: str, names: dict[str, str]) -> int:
    """The number of a value: a number, a name, or a name plus a number."""
    total = 0
    for term in text.split("+"):
        if re.fullmatch(r"0x[0-9A-Fa-f]+|\d+", term):
            total += int(term, 0)
        else:
            total += value(names[term], names)
    return total


def main() -> None:
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    doc, common, sources = sys.argv[1], sys.argv[2], sys.argv[3:]
    names = equs(common)
    where: dict[str, str] = {}
    for path in sources:
        file = os.path.splitext(os.path.basename(path))[0]
        for name, text in equs(path).items():
            names[name] = text
            if name.startswith("V_"):
                where[name] = file
    stack = value("STACK", names)
    last = stack + value("BASIC_WORDS", names) - 1

    errors: list[str] = []
    with open(doc) as f:
        lines = f.read().splitlines()
    start = lines.index("### BASIC's RAM")
    rows: list[tuple[int, int, str, str, str]] = []
    for line in lines[start + 1:]:
        if line.startswith("#"):
            break
        m = ROW.match(line)
        if m:
            first = int(m[1], 16)
            end = (first & ~0xFFFF) | int(m[2], 16) if m[2] else first
            rows.append((first, end, m[3].strip().strip("`"),
                         m[4].strip().strip("`"), m[5].strip()))
        elif line.startswith("| `0x"):
            errors.append(f"a row that is not read: {line}")
    if not rows:
        errors.append(f"no table after ### BASIC's RAM in {doc}")

    seen: set[str] = set()
    nxt = stack
    prev = stack
    for first, end, word, file, what in rows:
        at = f"0x{first:08X} {word}"
        if end < first:
            errors.append(f"{at}: its range ends before it starts")
        if first < prev:
            errors.append(f"{at}: after a row of a higher address")
        prev = first
        if word != "—":
            if word not in where:
                errors.append(f"{at}: no such word in the sources")
            else:
                seen.add(word)
                if value(word, names) != first:
                    errors.append(f"{at}: the sources have 0x{value(word, names):08X}")
                if file != where[word]:
                    errors.append(f"{at}: in {where[word]}, not {file}")
        if what.startswith(SHARED):
            if first < stack or end > last:
                errors.append(f"{at}: outside BASIC's RAM")
            continue
        if first != nxt:
            errors.append(f"{at}: a {'gap' if first > nxt else 'overlap'} after 0x{nxt - 1:08X}")
        nxt = max(nxt, end + 1)
    if rows and nxt != last + 1:
        errors.append(f"the rows end at 0x{nxt - 1:08X}, not 0x{last:08X}")
    for word in sorted(set(where) - seen, key=lambda w: value(w, names)):
        errors.append(f"0x{value(word, names):08X} {word} ({where[word]}): no row")

    for e in errors:
        print(f"FAIL basic ram map: {e}")
    if errors:
        sys.exit(1)
    print(f"PASS basic ram map, {len(seen)} words")


if __name__ == "__main__":
    main()
