#!/usr/bin/env python3
"""Check tools/screenshot.py against niceemu --snap, without a board.

nice_cpu's emulator/test/snap.nasm leaves a screen that every mode can
show, and sprites over it, some partly off an edge and some behind
others. Three bytes of its console choose the mode, the sprites and the
attributes of the text, and the cursor's state. For each choice here, screenshot.py draws the
program's picture from niceemu's memory, and niceemu --snap writes the
frame of the same run, and the two must be the same in every pixel.
With --debugger, the picture must be the same above the strip's 4 rows.

Then the program runs on "niceemu --link 0" with nicemon.py run --tcp,
and screenshot.py --tcp draws it as on a board, from the words that the
link reads, with and without --debugger. Each picture must be the one
that screenshot.py drew from niceemu alone (issue #199). Last, on the
same niceemu --link, the display offset is set near the end of the
screen's memory, in the text and in the chunky mode, and the picture
that screenshot.py draws from the offset, wrapped, must be the one of
the same words at 0 (hwtest.py's test_screen_offset, issue #201).

It prints one line for each check, and last how many passed, and exits
with status 1 when one fails. niceemu must be built first, with make -C
nice_cpu/emulator build. Only the Python standard library is used.
"""

import argparse
import os
import struct
import subprocess
import sys
import tempfile
import zlib

from hwtest import (NICEEMU, NICEMON, REPO, assemble, check, results,
                    start_emu, test_screen_offset)
from lib.boardlink import Link, Tcp

SCREENSHOT = [sys.executable, f"{REPO}/tools/screenshot.py"]
SNAP_NASM = f"{REPO}/nice_cpu/emulator/test/snap.nasm"
STRIP_LINES = 4 * 32

# The console bytes of snap.nasm: the mode, '0' to '3', '1' for the
# sprites, '2' for the attributes of the text, or '3' for both, with 4
# more for the palettes of the rows, and the
# cursor's state, '`' shown and blinking, 'p' small too,
# and '@' shown
CASES = {
    "text": "00`",
    "text with the sprites, a small cursor": "01p",
    "text with its attributes": "02`",
    "text with its attributes and the sprites": "03p",
    "chunky mode": "10@",
    "chunky mode with the sprites": "11@",
    "chunky mode with the attributes on": "12@",
    "bitmap mode": "20@",
    "bitmap mode with the sprites": "21p",
    "high-resolution mode": "30@",
    "high-resolution mode with the sprites": "31p",
    "high-resolution mode with the attributes on": "32@",
    "bitmap mode with the palettes of the rows on": "24@",
    "high-resolution mode with the palettes of its rows": "34@",
    "high-resolution mode with the palettes of its rows and the sprites":
        "35p",
}
# The cases drawn with --debugger too, and on niceemu --link
DEBUGGER = ("text with the sprites, a small cursor",
            "text with its attributes and the sprites",
            "bitmap mode with the sprites",
            "high-resolution mode with the sprites",
            "high-resolution mode with the palettes of its rows and the sprites")


def pixels(path: str) -> list[bytes]:
    """The rows of an RGB PNG of 8 bits a sample, in one IDAT chunk or
    more, every row with filter 0, as screenshot.py and niceemu write it."""
    with open(path, "rb") as f:
        data = f.read()
    pos, idat = 8, b""
    width = height = 0
    while pos < len(data):
        (n,) = struct.unpack(">I", data[pos:pos + 4])
        kind, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        if kind == b"IHDR":
            width, height = struct.unpack(">II", body[:8])
            if body[8:] != b"\x08\x02\x00\x00\x00":
                raise ValueError(f"{path}: not RGB of 8 bits, plain")
        elif kind == b"IDAT":
            idat += body
        pos += 12 + n
    raw = zlib.decompress(idat)
    stride = 1 + 3 * width
    rows = [raw[i * stride:(i + 1) * stride] for i in range(height)]
    if any(r[0] != 0 for r in rows):
        raise ValueError(f"{path}: a row has a filter other than 0")
    return [r[1:] for r in rows]


def diff(a: list[bytes], b: list[bytes]) -> str:
    """'' when the pictures are the same, else where they first differ."""
    if len(a) != len(b) or len(a[0]) != len(b[0]):
        return f"sizes {len(a[0]) // 3}x{len(a)} and {len(b[0]) // 3}x{len(b)}"
    for y, (ra, rb) in enumerate(zip(a, b)):
        if ra != rb:
            x = next(i for i in range(len(ra)) if ra[i] != rb[i]) // 3
            return (f"first at ({x}, {y}): {ra[3 * x:3 * x + 3].hex()} and "
                    f"{rb[3 * x:3 * x + 3].hex()}")
    return ""


def shoot(args: list[str], out: str) -> list[bytes] | None:
    """screenshot.py with args, writing out; its picture, or None when it
    failed, which is a failed check."""
    r = subprocess.run(SCREENSHOT + args + ["-o", out],
                       capture_output=True, text=True)
    if r.returncode:
        check(f"screenshot.py {' '.join(args)}", False, r.stderr.strip())
        return None
    return pixels(out)


Pictures = dict[str, list[bytes]]


def test_emu(prog: str, tmp: str) -> tuple[Pictures, Pictures]:
    """screenshot.py on niceemu against --snap, for each case; returns the
    pictures of the cases of DEBUGGER, without and with --debugger."""
    plains: Pictures = {}
    shots: Pictures = {}
    for i, (name, keys) in enumerate(CASES.items()):
        keyfile = f"{tmp}/keys{i}.txt"
        with open(keyfile, "w") as f:
            f.write(keys)
        snap = f"{tmp}/snap{i}.png"
        r = subprocess.run([NICEEMU, "--step-time", "-i", keyfile,
                            "--snap", snap, prog],
                           capture_output=True, text=True)
        if r.returncode:
            check(f"niceemu --snap: {name}", False, r.stderr.strip())
            continue
        want = pixels(snap)
        got = shoot(["-i", keyfile, prog], f"{tmp}/shot{i}.png")
        if got is not None:
            d = diff(got, want)
            check(f"niceemu: {name}", not d, d)
            plains[name] = got
        if name in DEBUGGER:
            got = shoot(["-i", keyfile, "--debugger", prog],
                        f"{tmp}/dbg{i}.png")
            if got is not None:
                d = diff(got[:-STRIP_LINES], want[:-STRIP_LINES])
                check(f"niceemu: {name}, with --debugger above the strip",
                      not d, d)
                shots[name] = got
    return plains, shots


def test_link(prog: str, tmp: str, plains: Pictures, shots: Pictures
              ) -> None:
    """The cases of DEBUGGER on niceemu --link, drawn over the link as on
    a board, against the pictures of niceemu alone."""
    emu, port = start_emu()
    # niceemu prints its report of each run on stderr: read it away
    drain = subprocess.Popen(["cat"], stdin=emu.stderr,
                             stdout=subprocess.DEVNULL)
    try:
        for i, name in enumerate(DEBUGGER):
            keyfile = f"{tmp}/link{i}.txt"
            with open(keyfile, "w") as f:
                f.write(CASES[name])
            r = subprocess.run([*NICEMON, "run", "--tcp", port,
                                "--input", keyfile, prog],
                               capture_output=True, text=True, timeout=60)
            if r.returncode:
                check(f"nicemon.py run --tcp: {name}", False,
                      r.stderr.strip())
                continue
            plain = shoot(["--tcp", port], f"{tmp}/link{i}.png")
            if plain is not None and name in plains:
                d = diff(plain, plains[name])
                check(f"link: {name}", not d, d)
            got = shoot(["--tcp", port, "--debugger"], f"{tmp}/linkd{i}.png")
            if got is not None and name in shots:
                d = diff(got, shots[name])
                check(f"link: {name}, with --debugger", not d, d)
        link = Link(Tcp(int(port)))
        try:
            test_screen_offset(link, "emu")
        finally:
            link.close()
    finally:
        emu.terminate()
        emu.wait()
        drain.wait()


def main() -> None:
    argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    ).parse_args()
    if not os.path.exists(NICEEMU):
        sys.exit(f"screenshottest.py: {NICEEMU} is missing; run "
                 "'make -C nice_cpu/emulator build'")
    with tempfile.TemporaryDirectory() as tmp:
        prog = assemble(SNAP_NASM, tmp)
        test_link(prog, tmp, *test_emu(prog, tmp))
    passed = sum(results)
    print(f"{passed}/{len(results)} passed")
    sys.exit(0 if passed == len(results) else 1)


if __name__ == "__main__":
    main()
