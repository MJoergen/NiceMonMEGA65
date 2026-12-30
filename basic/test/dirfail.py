#!/usr/bin/env python3
"""DIR of a folder that it reads in several passes, with one read that
fails in the first pass alone: the error must be raised.

Usage: test/dirfail.py NICEEMU ROM.bin SUPER.img BUILD

DIR sorts about 40 names at a time, and reads a larger folder once for
each part of its listing. A read that fails ends its pass. Before the
fix, the error was kept in a word that the next pass wrote again, so
after a failure that did not come back, the listing ended with its
counts and no error, without the names that the failed pass had not
read and that sorted before the last one shown.

The card is a copy of SUPER.img in BUILD with the files of
test/dir_card.py, whose folder MANY has more names than a pass takes.
The ROM of the tests runs in niceemu with --link, so that the test can
stop the processor, and types DIR "MANY". A watchpoint on DIR_REC stops
it at each write of BASIC's, one for an entry read. After entry FAIL_AT
of the first pass, when the pass has left names out, the test closes
the folder's handle in the monitor's RAM, the word F_KIND of its file,
so that the next read fails with File error 24. The later passes open
the folder again, and read all of it.

The checks: the listing has a name that the failed pass did not read,
so the later passes ran; it lacks another of them, so it is not whole;
and it ends with File error 24 and not with the counts. The addresses
are those of the .EQUs of the sources.

It prints a line for each check, and last how many passed, and exits
with status 1 when one fails. Only the Python standard library is used.
"""

import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..", "..")
sys.path.insert(0, os.path.join(REPO, "tools"))
sys.path.insert(0, os.path.join(REPO, "nice_cpu", "debugger"))
sys.path.insert(0, HERE)
import dir_card  # noqa: E402
from nicelink import RAM, REGS, WCH_PC, WCH_WRITE, Link, Tcp, wait_boot  # noqa: E402

FAIL_AT = 55                            # the entry of MANY after which the read fails
WAIT = 20.0                             # the seconds that a pass may take
HEADER = "Directory of NICE/MANY in slot 0"

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail!r}"))
    if ok:
        passed += 1
    else:
        failed += 1


def equ(path: str, name: str) -> int:
    """The value of the .EQU name of the source at path, a number."""
    with open(os.path.join(REPO, path)) as f:
        m = re.search(rf"^{name}\s+\.EQU\s+(\w+)", f.read(), re.MULTILINE)
    if not m:
        sys.exit(f"dirfail: no .EQU {name} in {path}")
    return int(m.group(1), 0)


def shown(name: str) -> str:
    """The name as DIR shows it, with ? for a character outside ASCII."""
    return "".join(c if " " <= c < "\x7f" else "?" for c in name)


def listing(emu: str, rom: str, img: str) -> tuple[int, str]:
    """DIR "MANY" with the read after entry FAIL_AT failed: the entry at
    which it was, or 0, and what the console printed."""
    dir_rec = equ("basic/basic.nasm", "V_ENT") + 2
    basic = equ("monitor/common.nasm", "BASIC_BASE")
    tls = equ("monitor/common.nasm", "TLS_BASE")
    files = [equ("monitor/monitor.nasm", "FILE0"), equ("monitor/monitor.nasm", "FILE1")]
    f_kind = equ("monitor/monitor_fat.nasm", "F_KIND")
    out = bytearray()
    entry = 0
    with tempfile.NamedTemporaryFile(suffix=".in") as typed:
        typed.write(b'DIR "MANY"\rHALT\r')
        typed.flush()
        proc = subprocess.Popen([emu, "--link", "0", "-i", typed.name, "--sd0", img, rom],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        try:
            assert proc.stderr is not None
            port = int(re.findall(rb"\d+", proc.stderr.readline())[-1])
            threading.Thread(target=proc.stderr.read, daemon=True).start()
            link = Link(Tcp(port))
            wait_boot(link, f"niceemu on {port}")
            link.set_watches([(dir_rec, WCH_WRITE)])
            reads = 0
            while True:
                stops, halts = len(link.watches), len(link.halts)
                link.control(RAM)
                end = time.monotonic() + WAIT
                while (len(link.watches) == stops and len(link.halts) == halts
                       and time.monotonic() < end):
                    link.poll(0.05)
                    out += link.take_console()
                if len(link.watches) == stops:
                    break               # the HALT, or no stop in time
                # The monitor writes the word too, as part of the entry
                if not basic <= link.read_word(WCH_PC) < tls:
                    continue
                reads += 1
                if reads == FAIL_AT:
                    regs = link.read(REGS, 16)
                    entry = regs[12] // 2
                    link.write(files[regs[8] & 1] + f_kind, [0])
                    link.set_watches([])
            link.poll(0.2)
            out += link.take_console()
            link.close()
        finally:
            proc.terminate()
            proc.wait()
    return entry, out.decode("latin-1").replace("\r", "")


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(str(__doc__).split("\n\n")[1])
    emu, rom, base, build = sys.argv[1:]
    img = os.path.join(build, "dirfail0.img")
    shutil.copyfile(base, img)
    subprocess.run([sys.executable, os.path.join(HERE, "dir_card.py"), img], check=True)
    entry, text = listing(emu, rom, img)
    rows = text.split("\n")
    check("the read after an entry of the first pass fails", entry == FAIL_AT, str(entry))
    if HEADER not in rows:
        check("DIR lists the folder", False, text[-300:])
    else:
        rows = rows[rows.index(HEADER) + 1:]
        # The folder's entries are the folder File 30a, and then MANY in
        # its order: those from FAIL_AT on, the failed pass did not read
        unread = [shown(n) for n in dir_card.MANY[FAIL_AT - 1:]]
        got = [n for n in unread if any(r.startswith(n) for r in rows)]
        check("a later pass lists a name that the failed pass did not read",
              bool(got), "\n".join(rows[-8:]))
        check("the listing lacks a name that the failed pass did not read",
              len(got) < len(unread), " ".join(got))
        check("DIR ends with the error",
              "File error 24, not an open file" in rows
              and not any(r.startswith("Files:") for r in rows), "\n".join(rows[-6:]))
    print(f"dirfail: {passed} passed, {failed} failed")
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
