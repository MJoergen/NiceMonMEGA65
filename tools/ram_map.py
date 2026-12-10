#!/usr/bin/env python3
"""Check a table of the ROM's RAM in a Markdown file against the sources.

Usage: ram_map.py DOC HEADING FROM TO COMMON.nasm SOURCES...

basic/INTERNALS.md, "BASIC's RAM", and monitor/INTERNALS.md, "The
monitor's RAM", each have a table of the words of an image's RAM, the
words from FROM up to below TO. FROM and TO are values as an .EQU has
them, of the names of COMMON.nasm, monitor/common.nasm, and of SOURCES,
the image's own files. The table is the one after the line HEADING, up
to the next heading. A row is a range, the first word and the last, its
word, or - for words not used, the file of the word, and what it holds.
The checks:

- Each .EQU of SOURCES whose value is an address of the RAM has a row,
  with its address and its file, and each row's word is one of those.
  A value with a name that is no .EQU of these files, a label or a name
  of another file, is passed over, and named after PASS. Any other
  value that the tool cannot evaluate fails, as do FROM and TO.
- The rows go up in the order of their addresses. Those whose text
  starts with "In `" or "Over `" share the words of another, and lie in
  the RAM; the others, - among them, follow one another with no gap and
  no overlap, from FROM to below TO.

make -C basic test and make -C monitor test run it. Exits with status 1
when a check fails. Only the Python standard library is used.
"""

import ast
import operator
import os
import re
import sys
from typing import Callable

EQU = re.compile(r"^(\w+)\s+\.EQU\s+([^;]+?)\s*(?:;.*)?$")
ROW = re.compile(r"^\| `0x([0-9A-F]{8})`(?:–`([0-9A-F]{4})`)? \| ([^|]*)\| ([^|]*)\| ([^|]*)\|$")
SHARED = ("In `", "Over `")
OPS: dict[type, Callable[[int, int], int]] = {
    ast.Add: operator.add, ast.Sub: operator.sub, ast.Mult: operator.mul,
    ast.LShift: operator.lshift, ast.RShift: operator.rshift,
    ast.BitOr: operator.or_, ast.BitAnd: operator.and_}


def equs(path: str) -> dict[str, str]:
    """The .EQUs of the file at path: their names and their values."""
    found: dict[str, str] = {}
    with open(path) as f:
        for line in f:
            m = EQU.match(line)
            if m:
                found[m[1]] = m[2]
    return found


class UnknownName(ValueError):
    """A value with a name that is no .EQU of the files."""


def value(text: str, names: dict[str, str], depth: int = 0) -> int:
    """The number of a value of an .EQU: numbers, names, and operators.

    Raises UnknownName for a value with a name that is no .EQU, and
    ValueError for any other that it cannot evaluate."""
    if depth > 20:
        raise ValueError(text)

    def ev(node: ast.expr) -> int:
        if isinstance(node, ast.Constant) and isinstance(node.value, int):
            return node.value
        if isinstance(node, ast.Name):
            if node.id not in names:
                raise UnknownName(text)
            return value(names[node.id], names, depth + 1)
        if isinstance(node, ast.BinOp) and type(node.op) in OPS:
            return OPS[type(node.op)](ev(node.left), ev(node.right))
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, ast.USub):
            return -ev(node.operand)
        raise ValueError(text)

    try:
        return ev(ast.parse(text.strip(), mode="eval").body)
    except SyntaxError:
        raise ValueError(text) from None


def main() -> None:
    if len(sys.argv) < 7:
        sys.exit(__doc__)
    doc, heading, low, high, common = sys.argv[1:6]
    sources = sys.argv[6:]
    names = equs(common)
    where: dict[str, str] = {}
    for path in sources:
        file = os.path.splitext(os.path.basename(path))[0]
        for name, text in equs(path).items():
            names[name] = text
            where[name] = file
    title = heading.lstrip("# ")
    try:
        ram, top = value(low, names), value(high, names)
    except ValueError as bad:
        sys.exit(f"FAIL {title}: FROM or TO has a value that is not "
                 f"evaluated, {bad}")
    errors: list[str] = []
    addr: dict[str, int] = {}
    unknown: list[str] = []
    for name in where:
        try:
            v = value(name, names)
        except UnknownName:
            unknown.append(name)
            continue
        except ValueError:
            errors.append(f"{name} ({where[name]}): its value, "
                          f"{names[name]}, is not evaluated")
            continue
        if ram <= v < top:
            addr[name] = v

    with open(doc) as f:
        lines = f.read().splitlines()
    rows: list[tuple[int, int, str, str, str]] = []
    if heading not in lines:
        errors.append(f"no line {heading} in {doc}")
    else:
        for line in lines[lines.index(heading) + 1:]:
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
            errors.append(f"no table after {heading} in {doc}")

    seen: set[str] = set()
    nxt = prev = ram
    for first, end, word, file, what in rows:
        at = f"0x{first:08X} {word}"
        if end < first:
            errors.append(f"{at}: its range ends before it starts")
        if first < prev:
            errors.append(f"{at}: after a row of a higher address")
        prev = first
        if word != "—":
            if word not in addr:
                errors.append(f"{at}: no such word of the RAM in the sources")
            else:
                seen.add(word)
                if addr[word] != first:
                    errors.append(f"{at}: the sources have 0x{addr[word]:08X}")
                if file != where[word]:
                    errors.append(f"{at}: in {where[word]}, not {file}")
        if what.startswith(SHARED):
            if first < ram or end >= top:
                errors.append(f"{at}: outside the RAM")
            continue
        if first != nxt:
            errors.append(f"{at}: {'a gap' if first > nxt else 'an overlap'} after 0x{nxt - 1:08X}")
        nxt = max(nxt, end + 1)
    if rows and nxt != top:
        errors.append(f"the rows end at 0x{nxt - 1:08X}, not 0x{top - 1:08X}")
    for word in sorted(set(addr) - seen, key=lambda w: addr[w]):
        errors.append(f"0x{addr[word]:08X} {word} ({where[word]}): no row")

    for e in errors:
        print(f"FAIL {title}: {e}")
    if errors:
        sys.exit(1)
    over = (f"; passed over, with names of other files: {', '.join(unknown)}"
            if unknown else "")
    print(f"PASS {title}, {len(seen)} words{over}")


if __name__ == "__main__":
    main()
