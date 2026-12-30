#!/usr/bin/env python3
"""Check nicemon.py sd on niceemu --link with images of a card, without
a board.

The images are made with mkfs.fat, sfdisk, and mtools, as the monitor's
tests make theirs (monitor/test/fat_image.py), so that the tool's FAT32
is checked against them:

- super.img: FAT32 on the whole card, with clusters of one sector, and in
  its folder NICE a short file, an empty one, a file with a long name, a
  file of 20,000 bytes, which takes 40 clusters, a fragmented one, whose
  chain the script checks is not contiguous, and a subdirectory. The root
  has a file of its own, which the tool does not reach.
- mbr.img: an MBR with one FAT32 partition, with the same NICE/HELLO.TXT.
- nonice.img: FAT32 with no folder NICE, which the tool rejects with the
  monitor's error 29, as --folder OTHER does on super.img.
- fat16.img: an MBR with a FAT16 partition, error 18.
- nosig.img: super.img without the boot sector's 55 AA signature, which
  the monitor refuses with error 16, so the tool must too.
- evil.img: super.img with the long name of ALONGF~1.DAT rewritten as
  ../evil.dat, a path, as a card from elsewhere may spell one: get must
  write the file under its 8.3 name, here or in the directory given,
  and nowhere else; by the long name, a path with .., it is error 20,
  as the monitor has it (#168).

On a held core, ls must list what is in NICE as BASIC's DIR does,
with its long names and sizes, the 8.3 names after them, and the
counts, and get must give each file's bytes, by its 8.3 name and by its
long name, in either case, to a file and to stdout. A
missing file, a directory, and --slot of a slot with no card are errors,
with status 1. With the image in slot 1 only, the tool takes slot 1.

The buffer, written and read as the block at 0xFFFB0000, which the tools
use where SD_BUFFER has its address, and in chunks, as on a board without
the block.

On a running core, sim/sdhold.nasm, which has read sector 5 and left
SD_CHUNK at 3: ls must work, the core must run on afterwards, and SD_LBA,
SD_CHUNK, and the buffer must be as they were. --slot 1 is refused
there, and so is a card that the program has not started up, with the
core left running. --hold reads both, and starts the program again from
reset, and leaves a held core held.

The writes, on copies of super.img, each checked afterwards with
fsck.fat -n, which may report only FSInfo's free count as unknown, and
with mtype: put of a new file, of an empty one, and of one of 60
clusters; put over a file, shorter and longer; del of a file with a long
name, whose long-name entries must go too, and of the fragmented one;
put of long names: one with blanks, one in mixed case that fits 8.3, one
in lower case, which needs none, two that share their first 6 letters,
for the tails ~1 and ~2, one with characters that an 8.3 name may not
have, and one of 255 characters, and put over one by its 8.3 name, with
the 8.3 names and the rows that ls shows, and the files that mdir and
mtype see; put of 20 files, which the folder grows by a cluster for; and
put into the clusters that del freed. The errors: names that are not
valid, put
over and del of a directory and of a read-only file, and del of a
missing one. A card that fills up keeps what fitted, with error 30, and
a write-protected card is left as it was, with the controller's error 6.

mkdir, on a copy of nonice.img, after ls has given error 29 with its
hint: it makes NICE, says so, and says it is there already the next
time; ls lists it empty, and put writes into it. A file of the root of
the folder's name, and a name with an extension, are errors; a name in
lower case makes the folder in upper case. On a card whose root
cluster of one sector is full, the root grows by a cluster. fsck.fat
and mdir check both cards afterwards.

format, on a blank image, after the wrong slot typed and none, which
leave it as it was: one partition of type 0x0C from sector 8192 that
fsck.fat finds nothing in, with the folder NICE and the label that
mdir sees, which ls lists and put writes into; then again, refused
without --force, and with it, which loses the file. With --force, it
formats an image with FAT16 in a partition and one with FAT32 on the
whole card, and while the monitor runs, which lists the new card with
DIR after its start from reset. It refuses, and leaves the image as it
was, a card with the MEGA65's system partition of type 0x41 unless
--system is given, one too small for 65525 clusters, and a
write-protected one, and a label that is not valid before the link.

On a running core, put pauses it, and lets it go on (#185): SD_LBA,
SD_CHUNK, and its slot as they were, and the card not ready, as if
taken out and put back, also after a second put, which starts the card
up again, and when the card is in slot 1 while the program has slot 0.
ls and get after a put start the card up, and leave it not ready.
put --hold starts it again from reset, which sim/sdhold.nasm shows by
reading sector 5 again. Last, the ROM of the tests, build/rom_test.bin,
lists the card with DIR, a line of BASIC is typed, and the tool puts a
.bin file with a long name, my prog.bin, and two.bin right after it:
the line is still there, and the monitor lists both and loads the
first by its name; then the tool deletes it, and DIR no longer lists
it. A program that has HELLO.TXT open gets error 28 at its next read
after a put. With --hold, put starts the monitor again, and the line
of BASIC is gone.

Paths to the folders inside NICE (#168), on a copy of super.img with
NICE/SUB/INNER.TXT: ls of a folder, get through paths in either case,
and the errors 20, 21, and 22 of each kind of bad path; mkdir of
folders inside NICE, one with a long name, and of one that is there or
is a file; put into them, with SRC's name for a path that ends in /,
and del through a path, which fsck.fat, mdir, and mtype check; rmdir of
an empty folder, by its 8.3 name, by a long name, whose long-name
entries must go too, and of one that has grown by a cluster, with its
clusters freed, and refused for one with a file, a hidden file, or a
folder in it, a read-only one, a file, one that is not there, and the
folder itself, with the card left as it was. Then the
ROM of the tests lists the folder that the tool made, loads the file
that the tool put, and saves one into the folder of a long name, which
the tool reads back. Then CD goes into the folder (#217), the tool puts
a file there, by its path from NICE, and LOAD of its plain name finds
it, and DIR lists it, as the current folder stands when the monitor
mounts the card again.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. niceemu must be built first, with make -C
nice_cpu/emulator build, and so must the ROM of the tests, with make
build/rom_test.bin. Only the Python standard library is used, and
the tools of dosfstools, util-linux, and mtools.
"""

from __future__ import annotations

import os
import re
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time

from lib.boardlink import CONTROL, HOLD, PAUSE, RAM, Link, Tcp
from lib.load import load_words, read_bin
import nicelink
from lib import sdcard
from lib.sdcard import (PRESENT as SD_PRESENT, READY as SD_READY, SD_CHUNK,
                        SD_CSR, SD_LBA, SD_SELECT, Volume, lfn_sum,
                        buffer_block, read_buffer, read_chunks, to_bytes,
                        write_buffer)

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin",
                       "niceemu")
NICEMON = os.path.join(REPO, "tools", "nicemon.py")
SDCARD = [sys.executable, NICEMON, "sd"]
SDNBD = [sys.executable, NICEMON, "nbd"]
HOLD_PROG = os.path.join(REPO, "sim", "sdhold.nasm")
MONITOR = os.path.join(REPO, "build", "rom_test.bin")
MB = 1024 * 1024

passed = 0
failed = 0


def row(name: str, size: int | str) -> str:
    """A row of BASIC's DIR: the name in 24 columns, and the size
    or <DIR> in 12."""
    return f"{name:<24}{size:>12}"


def check(name: str, ok: bool, detail: str = "") -> bool:
    global passed, failed
    if ok:
        passed += 1
        print(f"  ok    {name}")
    else:
        failed += 1
        print(f"  FAIL  {name}" + (f": {detail}" if detail else ""))
    return ok


def run(*cmd: str) -> None:
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL,
                   stderr=subprocess.PIPE)


def put(img: str, data: bytes, name: str, tmp: str,
        offset: int = 0) -> None:
    """Copies data to the file name of the FAT at the byte offset of
    img."""
    src = os.path.join(tmp, "src")
    with open(src, "wb") as f:
        f.write(data)
    run("mcopy", "-i", f"{img}@@{offset}", "-D", "o", src, f"::{name}")


def unhint(img: str) -> None:
    """Sets FSInfo's next-free hint of the FAT32 at the start of img to
    unknown, so that mtools takes the first free cluster next."""
    with open(img, "r+b") as f:
        boot = f.read(512)
        f.seek(512 * int.from_bytes(boot[48:50], "little") + 492)
        f.write(b"\xff\xff\xff\xff")


def blank(path: str, size: int) -> None:
    with open(path, "wb") as f:
        f.truncate(size)


# The files of super.img's NICE: the name that mtools is given, and the
# bytes
FILES = {
    "HELLO.TXT": b"hello, card\n",
    "EMPTY.TXT": b"",
    "A long file name.dat": bytes(range(256)) * 3,
    "BIG.BIN": bytes((i * 7 + i // 512) & 0xFF for i in range(20000)),
    "FRAG.BIN": bytes((i * 13) & 0xFF for i in range(3000)),
}


def lfn_entry(seq: int, chars: list[int], csum: int) -> bytes:
    """A long-name entry: its sequence number, its 13 characters, and
    the checksum of the 8.3 name."""
    e = bytearray(32)
    e[0], e[11], e[13] = seq, 0x0F, csum
    text = b"".join(c.to_bytes(2, "little") for c in chars)
    e[1:11], e[14:26], e[28:32] = text[:10], text[10:22], text[22:26]
    return bytes(e)


def rename_long(img: str, short: str, long: str) -> None:
    """The long name of the file short of NICE in img set to long, of up
    to 13 characters, in the long-name entry right before the file's;
    its other long-name entries are marked deleted."""
    assert len(long) <= 13
    with open(img, "r+b") as f:
        def read(lba: int) -> bytes:
            f.seek(512 * lba)
            return f.read(512)
        e = Volume(read).find(short)
        assert e.lfn, f"{short} has no long name"
        chars = ([ord(c) for c in long] + [0] + [0xFFFF] * 12)[:13]
        for i, (lba, at) in enumerate(e.lfn):
            f.seek(512 * lba + at)
            if i == len(e.lfn) - 1:
                f.write(lfn_entry(0x41, chars, lfn_sum(e.raw)))
            else:
                f.write(b"\xe5")


def make_images(tmp: str) -> dict[str, str]:
    """The images of the header, by name."""
    imgs = {n: os.path.join(tmp, n + ".img")
            for n in ("super", "mbr", "nonice", "fat16", "nosig", "evil")}
    img = imgs["super"]
    blank(img, 64 * MB)
    run("mkfs.fat", "-F", "32", "-s", "1", "-n", "SDTEST", img)
    run("mmd", "-i", img, "::NICE", "::NICE/SUB")
    put(img, b"not NiceMon's\n", "ROOT.TXT", tmp)
    for name in ("HELLO.TXT", "EMPTY.TXT", "A long file name.dat", "BIG.BIN"):
        put(img, FILES[name], "NICE/" + name, tmp)
    # FRAG.BIN takes the clusters of two deleted files first, and then
    # the free ones after BIG.BIN.
    put(img, b"x" * 512, "NICE/GAP1.TXT", tmp)
    put(img, b"x" * 512, "NICE/KEEP.TXT", tmp)
    put(img, b"x" * 512, "NICE/GAP2.TXT", tmp)
    run("mdel", "-i", img, "::NICE/GAP1.TXT", "::NICE/GAP2.TXT")
    unhint(img)
    put(img, FILES["FRAG.BIN"], "NICE/FRAG.BIN", tmp)
    run("mdel", "-i", img, "::NICE/KEEP.TXT")
    img = imgs["mbr"]
    blank(img, 40 * MB)
    sfdisk(img, "2048,,c")
    run("mkfs.fat", "-F", "32", "--offset", "2048", img,
        str((40 * MB - MB) // 1024))
    run("mmd", "-i", f"{img}@@{MB}", "::NICE")
    put(img, FILES["HELLO.TXT"], "NICE/HELLO.TXT", tmp, MB)
    img = imgs["nonice"]
    blank(img, 40 * MB)
    run("mkfs.fat", "-F", "32", img)
    run("mmd", "-i", img, "::C64")
    img = imgs["fat16"]
    blank(img, 20 * MB)
    sfdisk(img, "2048,,6")
    run("mkfs.fat", "-F", "16", "--offset", "2048", img,
        str((20 * MB - MB) // 1024))
    img = copy(imgs["super"], imgs["nosig"])
    with open(img, "r+b") as f:
        f.seek(510)
        f.write(b"\0\0")
    rename_long(copy(imgs["super"], imgs["evil"]), "ALONGF~1.DAT",
                "../evil.dat")
    return imgs


def sfdisk(img: str, part: str) -> None:
    subprocess.run(["sfdisk", "-q", img], input=f"label: dos\n{part}\n",
                   text=True, check=True, stdout=subprocess.DEVNULL)


class Emu:
    """niceemu --link on a free port, with images in its slots."""

    def __init__(self, sd0: str | None, sd1: str | None = None,
                 prog: str | None = None) -> None:
        cmd = [NICEEMU]
        if sd0:
            cmd += ["--sd0", sd0]
        if sd1:
            cmd += ["--sd1", sd1]
        self.proc = subprocess.Popen(cmd + ["--link", "0"] +
                                     ([prog] if prog else []),
                                     stdout=subprocess.DEVNULL,
                                     stderr=subprocess.PIPE)
        assert self.proc.stderr is not None
        first = self.proc.stderr.readline().decode(errors="replace")
        m = re.search(r"link: port (\d+)", first)
        if not m:
            self.close()
            sys.exit(f"sdtest.py: niceemu --link printed {first!r}")
        self.port = m.group(1)

    def tool(self, *args: str, cwd: str | None = None,
             typed: bytes = b"") -> subprocess.CompletedProcess[bytes]:
        """nicemon.py sd --tcp on the port with args, in cwd if given. niceemu
        refuses a new host until it has seen the last one close, so a run
        that got no connection is tried again for a while. typed is its
        stdin."""
        end = time.monotonic() + 2
        while True:
            r = subprocess.run([*SDCARD, "--tcp", self.port,
                                *args], capture_output=True, timeout=60,
                               cwd=cwd, input=typed)
            err = r.stderr.decode(errors="replace")
            if (r.returncode == 0 or "no b notice" not in err and
                    "closed the connection" not in err or
                    time.monotonic() > end):
                return r
            time.sleep(0.05)

    def link(self) -> Link:
        end = time.monotonic() + 2
        while True:
            link = Link(Tcp(int(self.port)))
            try:
                deadline = time.monotonic() + 1
                while not link.boots and time.monotonic() < deadline:
                    link.poll(deadline - time.monotonic())
                if link.boots:
                    return link
            except nicelink.LinkError:
                pass
            link.close()
            if time.monotonic() > end:
                sys.exit("sdtest.py: no connection to niceemu --link")
            time.sleep(0.05)

    def close(self) -> None:
        self.proc.terminate()
        self.proc.wait()


def text(r: subprocess.CompletedProcess[bytes]) -> str:
    return r.stdout.decode(errors="replace") + r.stderr.decode(
        errors="replace")


def test_fragmented(img: str) -> None:
    """FRAG.BIN's chain is not contiguous, so that get follows the FAT."""
    with open(img, "rb") as f:
        def read(lba: int) -> bytes:
            f.seek(512 * lba)
            return f.read(512)
        vol = Volume(read)
        chain = list(vol.clusters(vol.find("FRAG.BIN").first))
    check(f"FRAG.BIN is fragmented: clusters {chain}",
          any(b != a + 1 for a, b in zip(chain, chain[1:])))


def test_held(imgs: dict[str, str], tmp: str) -> None:
    print("A held core, the card of super.img in slot 0")
    emu = Emu(imgs["super"])
    try:
        r = emu.tool("ls")
        out = r.stdout.decode()
        rows = out.splitlines()
        check("ls", r.returncode == 0, text(r))
        check("ls: the folder", rows[:1] == ["Directory of NICE"], out)
        check("ls: the counts", rows[-1:] == ["Files: 5, directories: 1"],
              out)
        for want in (row("HELLO.TXT", 12), row("EMPTY.TXT", 0),
                     row("BIG.BIN", 20000), row("FRAG.BIN", 3000),
                     row("SUB", "<DIR>"),
                     row("A long file name.dat", 768) + "  ALONGF~1.DAT"):
            check(f"ls: {want!r}", want in rows, out)
        check("ls: nothing of the root", "ROOT" not in out, out)
        for name, data in FILES.items():
            dest = os.path.join(tmp, "got")
            r = emu.tool("get", name, dest)
            with open(dest, "rb") as f:
                got = f.read()
            check(f"get {name!r}: {len(data)} bytes",
                  r.returncode == 0 and got == data, text(r))
        r = emu.tool("get", "alongf~1.dat", "-")
        check("get by the 8.3 name, in lower case, to stdout",
              r.returncode == 0 and r.stdout == FILES["A long file name.dat"],
              text(r))
        r = emu.tool("get", "A LONG FILE NAME.DAT", "-")
        check("get by the long name, in upper case",
              r.returncode == 0 and r.stdout == FILES["A long file name.dat"],
              text(r))
        os.makedirs(os.path.join(tmp, "dir"), exist_ok=True)
        r = emu.tool("get", "hello.txt", os.path.join(tmp, "dir"))
        check("get to a directory, under the file's name",
              r.returncode == 0 and
              os.path.exists(os.path.join(tmp, "dir", "HELLO.TXT")), text(r))
        cases = [
            (("get", "NOPE.TXT", "-"), "File error 21, no such file"),
            (("get", "SUB", "-"), "File error 22, a directory"),
            (("get", "ROOT.TXT", "-"), "File error 21, no such file"),
            (("--folder", "OTHER", "ls"),
             "File error 29, no folder OTHER on the card"),
            (("--slot", "1", "ls"), "slot 1 has no card"),
            (("--slot", "2", "ls"), "File error 27, no such slot"),
        ]
        for args, want in cases:
            r = emu.tool(*args)
            check(f"{' '.join(args)}: {want}",
                  r.returncode == 1 and want in r.stderr.decode(), text(r))
    finally:
        emu.close()
    for name, want in (("mbr", row("HELLO.TXT", 12)),
                       ("nonice", "File error 29, no folder NICE on the card"),
                       ("fat16", "File error 18, FAT16, which is not "
                        "supported"),
                       ("nosig", "File error 16, no FAT32 file system")):
        emu = Emu(imgs[name])
        try:
            r = emu.tool("ls")
            check(f"{name}.img: {want}", want in text(r), text(r))
            if name == "mbr":
                r = emu.tool("get", "HELLO.TXT", "-")
                check("mbr.img: get HELLO.TXT",
                      r.stdout == FILES["HELLO.TXT"], text(r))
        finally:
            emu.close()
    emu = Emu(None, imgs["mbr"])
    try:
        r = emu.tool("ls")
        check("the card in slot 1 only: ls takes slot 1",
              row("HELLO.TXT", 12) in text(r), text(r))
    finally:
        emu.close()
    # A long name that is a path: the file is written under its 8.3 name
    here = os.path.join(tmp, "here")
    os.makedirs(here, exist_ok=True)
    safe = os.path.join(here, "ALONGF~1.DAT")
    evil = os.path.join(tmp, "evil.dat")
    emu = Emu(imgs["evil"])
    try:
        r = emu.tool("ls")
        check("evil.img: ls shows the long name ../evil.dat",
              row("../evil.dat", 768) + "  ALONGF~1.DAT" in text(r), text(r))
        r = emu.tool("get", "ALONGF~1.DAT", cwd=here)
        check("evil.img: get writes ALONGF~1.DAT here, not ../evil.dat",
              r.returncode == 0 and os.path.exists(safe) and
              not os.path.exists(evil), text(r))
        os.remove(safe)
        r = emu.tool("get", "ALONGF~1.DAT", here)
        check("evil.img: get to a directory, as ALONGF~1.DAT there",
              r.returncode == 0 and os.path.exists(safe) and
              not os.path.exists(evil), text(r))
        os.remove(safe)
        r = emu.tool("get", "../evil.dat", here)
        check("evil.img: get by the long name, a path with .., is error "
              "20 (#168)", r.returncode == 1 and
              "File error 20," in r.stderr.decode() and
              not os.path.exists(safe) and not os.path.exists(evil), text(r))
    finally:
        emu.close()


def start_hold(emu: Emu, tmp: str, init: bool) -> None:
    """Loads sim/sdhold.nasm, with INIT as init, and starts it."""
    with open(HOLD_PROG) as f:
        src = f.read()
    src = src.replace("INIT            .EQU    1",
                      f"INIT            .EQU    {int(init)}")
    path = os.path.join(tmp, "sdhold.nasm")
    with open(path, "w") as f:
        f.write(src)
    binary = os.path.join(tmp, "sdhold.bin")
    subprocess.run([sys.executable,
                    os.path.join(REPO, "nice_cpu", "assembler", "niceasm.py"),
                    "-o", binary, path], check=True)
    link = emu.link()
    try:
        load_words(link, read_bin(binary))
        link.control(RAM)
        time.sleep(0.2)
    finally:
        link.close()


def paused_state(emu: Emu) -> tuple[int, int, int, bytes]:
    """The control register, then SD_LBA, SD_CHUNK, and the buffer read
    with the core paused, and the core let go on."""
    link = emu.link()
    try:
        ctl = link.read_word(CONTROL)
        pauses = link.pauses
        link.control(PAUSE | RAM)
        end = time.monotonic() + 2
        while link.pauses == pauses and time.monotonic() < end:
            link.poll(end - time.monotonic())
        lba = link.read_word(SD_LBA)
        chunk = link.read_word(SD_CHUNK)
        buf = to_bytes(read_buffer(link))
        link.write(SD_CHUNK, [chunk])
        link.control(ctl & RAM)
        return ctl, lba, chunk, buf
    finally:
        link.close()


def test_chunks(imgs: dict[str, str]) -> None:
    print("The buffer as a block, and in chunks for a board without it")
    emu = Emu(imgs["super"])
    try:
        link = emu.link()
        try:
            ones = [0x01020304 * (n % 61) + n for n in range(128)]
            twos = [w ^ 0xFFFFFFFF for w in ones]
            link.write(SD_CHUNK, [3])
            write_buffer(link, ones)
            check("a block written and read leaves SD_CHUNK alone, and the "
                  "chunks have its words",
                  buffer_block(link) == 0xFFFB0000
                  and read_buffer(link) == ones
                  and link.read_word(SD_CHUNK) == 3
                  and read_chunks(link) == ones)
            # As on a board whose SD_BUFFER reads 0
            sdcard._blocks[link] = 0
            write_buffer(link, twos)
            check("without the block, the chunks written and read",
                  read_buffer(link) == twos
                  and link.read_word(SD_CHUNK) == 15
                  and link.read(0xFFFB0000, 128) == twos)
        finally:
            link.close()
    finally:
        emu.close()


def test_running(imgs: dict[str, str], tmp: str) -> None:
    print("A running core, sim/sdhold.nasm, with super.img in slot 0")
    with open(imgs["super"], "rb") as f:
        f.seek(5 * 512)
        sector5 = f.read(512)
    emu = Emu(imgs["super"])
    try:
        start_hold(emu, tmp, True)
        ctl, lba, chunk, buf = paused_state(emu)
        check("the program runs, with sector 5 in the buffer",
              ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3 and
              buf == sector5, f"control {ctl:08X}, LBA {lba}, chunk {chunk}")
        r = emu.tool("ls")
        check("ls while it runs", r.returncode == 0 and
              "Files: 5, directories: 1" in r.stdout.decode(), text(r))
        r = emu.tool("get", "BIG.BIN", "-")
        check("get BIG.BIN while it runs",
              r.returncode == 0 and r.stdout == FILES["BIG.BIN"], text(r))
        ctl, lba, chunk, buf = paused_state(emu)
        check("the program runs on, with SD_LBA, SD_CHUNK, and the buffer "
              "as they were",
              ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3 and
              buf == sector5, f"control {ctl:08X}, LBA {lba}, chunk {chunk}")
        r = emu.tool("--slot", "1", "ls")
        check("--slot 1 while the program uses slot 0 is refused",
              r.returncode == 1 and "hold the core" in r.stderr.decode(),
              text(r))
        ctl = paused_state(emu)[0]
        check("and the program runs on", ctl & (HOLD | PAUSE) == 0,
              f"control {ctl:08X}")
    finally:
        emu.close()
    emu = Emu(imgs["super"])
    try:
        start_hold(emu, tmp, False)
        r = emu.tool("ls")
        check("a card that the program has not started up is refused",
              r.returncode == 1 and "does no Init" in r.stderr.decode(),
              text(r))
        ctl, lba, chunk, _ = paused_state(emu)
        check("and the program runs on, with SD_LBA and SD_CHUNK as they "
              "were", ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3,
              f"control {ctl:08X}, LBA {lba}, chunk {chunk}")
        r = emu.tool("--hold", "ls")
        check("ls --hold reads it, and starts the core again",
              r.returncode == 0 and "Files: 5, directories: 1" in
              r.stdout.decode() and "started again from reset" in
              r.stderr.decode(), text(r))
        ctl, lba, chunk, _ = paused_state(emu)
        check("and the program ran again from the start",
              ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3,
              f"control {ctl:08X}, LBA {lba}, chunk {chunk}")
    finally:
        emu.close()
    emu = Emu(None, imgs["super"])
    try:
        start_hold(emu, tmp, True)
        r = emu.tool("--slot", "1", "get", "HELLO.TXT", "-")
        check("get --slot 1 while the program has slot 0 is refused",
              r.returncode == 1 and "hold the core" in r.stderr.decode(),
              text(r))
        r = emu.tool("--hold", "--slot", "1", "get", "HELLO.TXT", "-")
        check("get --hold --slot 1 reads it",
              r.returncode == 0 and r.stdout == FILES["HELLO.TXT"], text(r))
        ctl = paused_state(emu)[0]
        check("and the core runs again", ctl & (HOLD | PAUSE) == 0,
              f"control {ctl:08X}")
    finally:
        emu.close()
    emu = Emu(imgs["super"])
    try:
        r = emu.tool("--hold", "ls")
        check("ls --hold on a held core leaves it held",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        link = emu.link()
        try:
            ctl = link.read_word(CONTROL)
        finally:
            link.close()
        check("the core is still held", bool(ctl & HOLD), f"{ctl:08X}")
    finally:
        emu.close()


def fsck(img: str) -> list[str]:
    """What fsck.fat -n says of the FAT32 of img but its version, its
    summary, and FSInfo's free count left unknown, which the monitor's
    writes leave so too."""
    r = subprocess.run(["fsck.fat", "-n", img], capture_output=True,
                       text=True)
    return [line for line in (r.stdout + r.stderr).splitlines()[1:]
            if line and not line.startswith(img + ":")
            and not line.startswith("Free cluster summary uninitialized")]


def mtype(img: str, name: str) -> bytes | None:
    r = subprocess.run(["mtype", "-i", img, f"::NICE/{name}"],
                       capture_output=True)
    return r.stdout if r.returncode == 0 else None


def mnames(img: str) -> list[str]:
    r = subprocess.run(["mdir", "-b", "-i", img, "::NICE"],
                       capture_output=True, text=True)
    return [n.replace("::/NICE/", "") for n in r.stdout.split()]


def copy(src: str, dst: str) -> str:
    with open(src, "rb") as f, open(dst, "wb") as g:
        g.write(f.read())
    return dst


def check_card(img: str, what: str) -> None:
    errors = fsck(img)
    check(f"{what}: fsck.fat -n finds nothing", not errors,
          "; ".join(errors))


def test_writes(imgs: dict[str, str], tmp: str) -> None:
    print("put and del on a held core, a copy of super.img")
    img = copy(imgs["super"], os.path.join(tmp, "w.img"))
    data = {
        "NEW.TXT": b"a new file\n",
        "NEW0.TXT": b"",
        "NEW60.BIN": bytes((i * 31 + i // 300) & 0xFF for i in range(30000)),
        "BIG.BIN": b"shorter now\n",
        "HELLO.TXT": bytes((i * 5) & 0xFF for i in range(5000)),
    }
    src = os.path.join(tmp, "src.dat")
    emu = Emu(img)
    try:
        for name, body in data.items():
            with open(src, "wb") as f:
                f.write(body)
            r = emu.tool("put", src, name)
            check(f"put {name}: {len(body)} bytes",
                  r.returncode == 0 and
                  f"{name}: {len(body)} bytes written" in r.stderr.decode(),
                  text(r))
        r = emu.tool("del", "a long FILE name.dat")
        check("del by the long name", r.returncode == 0 and
              "deleted A long file name.dat" in r.stderr.decode(), text(r))
        r = emu.tool("del", "frag.bin")
        check("del FRAG.BIN", r.returncode == 0, text(r))
    finally:
        emu.close()
    check_card(img, "after put and del")
    for name, body in data.items():
        check(f"mtype {name}", mtype(img, name) == body)
    names = mnames(img)
    check("mdir: the deleted files and their long names are gone",
          not any(n.lower().startswith(("a long", "alongf", "frag"))
                  for n in names), " ".join(names))
    print("long names written")
    longs = {
        "a long name.bin": b"long\n",
        "mixed.Bin": b"mixed\n",
        "lower.txt": b"lower\n",
        "mandelbrot1.txt": b"one\n",
        "mandelbrot2.txt": b"two\n",
        "a+b;c.txt": b"plus\n",
        "n" * 251 + ".txt": b"n\n",
    }
    emu = Emu(img)
    try:
        for name, body in longs.items():
            with open(src, "wb") as f:
                f.write(body)
            r = emu.tool("put", src, name)
            check(f"put {name[:20]!r}", r.returncode == 0, text(r))
        r = emu.tool("get", "A LONG NAME.BIN", "-")
        check("get by the long name in upper case",
              r.returncode == 0 and r.stdout == b"long\n", text(r))
        with open(src, "wb") as f:
            f.write(b"over\n")
        r = emu.tool("put", src, "MIXED.BIN")
        check("put over mixed.Bin by its 8.3 name", r.returncode == 0,
              text(r))
        longs["mixed.Bin"] = b"over\n"
        r = emu.tool("ls")
        for want in (row("a long name.bin", 5) + "  ALONGN~1.BIN",
                     row("mixed.Bin", 5) + "  MIXED.BIN",
                     row("lower.txt", 6),
                     row("mandelbrot1.txt", 4) + "  MANDEL~1.TXT",
                     row("mandelbrot2.txt", 4) + "  MANDEL~2.TXT",
                     row("a+b;c.txt", 5) + "  A_B_C~1.TXT"):
            check(f"ls: {want!r}", want in r.stdout.decode(), text(r))
    finally:
        emu.close()
    check_card(img, "after the long names")
    for name, body in longs.items():
        check(f"mtype {name[:20]!r}", mtype(img, name) == body)
    names = mnames(img)
    check("mdir: the long names", all(n in names for n in longs if " " not in n),
          " ".join(names))
    print("20 files, which grow the folder, and the freed clusters taken")
    emu = Emu(img)
    try:
        ok = True
        for i in range(1, 21):
            with open(src, "wb") as f:
                f.write(f"file {i}\n".encode() * i)
            r = emu.tool("put", src, f"F{i:02d}.TXT")
            ok = ok and r.returncode == 0
        check("put F01.TXT to F20.TXT", ok)
        body = bytes((i * 3) & 0xFF for i in range(8000))
        with open(src, "wb") as f:
            f.write(body)
        r = emu.tool("put", src, "REUSE.BIN")
        check("put REUSE.BIN, 16 clusters", r.returncode == 0, text(r))
        r = emu.tool("get", "f20.txt", "-")
        check("get F20.TXT back", r.stdout == b"file 20\n" * 20, text(r))
        r = emu.tool("ls")
        check("ls lists 34 files", "Files: 34, directories: 1" in
              r.stdout.decode(), text(r))
    finally:
        emu.close()
    check_card(img, "after 21 more files")
    with open(img, "rb") as g:
        def read(lba: int) -> bytes:
            g.seek(512 * lba)
            return g.read(512)
        vol = Volume(read)
        grown = len(list(vol.clusters(vol.dir)))
        chain = list(vol.clusters(vol.find("REUSE.BIN").first))
    check(f"the folder has grown to {grown} clusters", grown >= 2)
    check("REUSE.BIN takes the clusters that del freed, below BIG.BIN's "
          f"old ones: {chain[:4]}...", chain[0] < 60, str(chain))
    check("mtype F20.TXT and REUSE.BIN",
          mtype(img, "F20.TXT") == b"file 20\n" * 20 and
          mtype(img, "REUSE.BIN") == body)
    print("the errors of put and del")
    run("mattrib", "-i", img, "+r", "::NICE/NEW.TXT")
    with open(img, "rb") as g:
        before = g.read()
    emu = Emu(img)
    try:
        r = emu.tool("put", os.path.join(tmp, "a:b.txt"))
        check("put of a host file whose name is not valid",
              r.returncode == 1 and "File error 20, not a valid name" in
              r.stderr.decode(), text(r))
        for bad in ("a*b", "end.", "end "):
            r = emu.tool("put", src, bad)
            check(f"put as {bad!r}: File error 20", r.returncode == 1 and
                  "File error 20" in r.stderr.decode(), text(r))
        for args, want in ((("put", src, "SUB"), "File error 22"),
                           (("del", "SUB"), "File error 22"),
                           (("put", src, "NEW.TXT"), "File error 32"),
                           (("del", "NEW.TXT"), "File error 32"),
                           (("del", "NOPE.TXT"), "File error 21")):
            r = emu.tool(*args)
            check(f"{' '.join(args[:1] + args[-1:])}: {want}",
                  r.returncode == 1 and want in r.stderr.decode(), text(r))
    finally:
        emu.close()
    with open(img, "rb") as g:
        check("the errors change nothing on the card", g.read() == before)


def free_clusters(img: str) -> int:
    with open(img, "rb") as f:
        def read(lba: int) -> bytes:
            f.seek(512 * lba)
            return f.read(512)
        vol = Volume(read)
        return sum(vol.next(c) == 0 for c in range(2, vol.top))


def test_full(tmp: str) -> None:
    print("a card that fills up")
    img = os.path.join(tmp, "full.img")
    blank(img, 34 * MB)
    run("mkfs.fat", "-F", "32", "-s", "1", img)
    run("mmd", "-i", img, "::NICE")
    put(img, b"\0" * 512 * (free_clusters(img) - 4), "FILL.BIN", tmp)
    left = free_clusters(img)
    emu = Emu(img)
    try:
        src = os.path.join(tmp, "src.dat")
        body = bytes(range(256)) * 20
        with open(src, "wb") as f:
            f.write(body)
        r = emu.tool("put", src, "OVER.BIN")
        check(f"put of 10 clusters on {left} free: File error 30",
              r.returncode == 1 and "File error 30" in r.stderr.decode(),
              text(r))
    finally:
        emu.close()
    check_card(img, "the full card")
    got = mtype(img, "OVER.BIN")
    check(f"OVER.BIN keeps what fitted, {512 * left} bytes",
          got == body[:512 * left], f"{len(got or b'')} bytes")


def root_clusters(img: str) -> int:
    with open(img, "rb") as f:
        def read(lba: int) -> bytes:
            f.seek(512 * lba)
            return f.read(512)
        vol = Volume(read, need=False)
        return len(list(vol.clusters(vol.root)))


def test_mkdir(imgs: dict[str, str], tmp: str) -> None:
    print("mkdir on a held core, a copy of nonice.img")
    img = copy(imgs["nonice"], os.path.join(tmp, "mk.img"))
    put(img, b"a file\n", "FILE", tmp)
    emu = Emu(img)
    try:
        r = emu.tool("ls")
        check("ls: error 29 with the hint of mkdir", r.returncode == 1 and
              "File error 29, no folder NICE on the card; make it with "
              "the command mkdir" in r.stderr.decode(), text(r))
        r = emu.tool("mkdir")
        check("mkdir", r.returncode == 0 and
              "made the folder NICE" in r.stderr.decode(), text(r))
        r = emu.tool("mkdir")
        check("mkdir again: there already", r.returncode == 0 and
              "the folder NICE is there already" in r.stderr.decode(),
              text(r))
        r = emu.tool("ls")
        check("ls of the new folder", r.returncode == 0 and
              r.stdout.decode().splitlines() ==
              ["Directory of NICE", "Files: 0, directories: 0"], text(r))
        src = os.path.join(tmp, "src.dat")
        with open(src, "wb") as f:
            f.write(FILES["BIG.BIN"])
        r = emu.tool("put", src, "BIG.BIN")
        check("put into it", r.returncode == 0, text(r))
        for args, want in (
                (("--folder", "FILE", "mkdir"),
                 "a file of the root has the name FILE"),
                (("--folder", "A.B", "mkdir"),
                 "File error 20, not a valid name"),
                (("--folder", "lower", "ls"),
                 "File error 29, no folder lower on the card")):
            r = emu.tool(*args)
            check(f"{' '.join(args)}: {want}",
                  r.returncode == 1 and want in r.stderr.decode(), text(r))
        r = emu.tool("--folder", "lower", "mkdir")
        check("--folder lower mkdir: the folder LOWER", r.returncode == 0 and
              "made the folder LOWER" in r.stderr.decode(), text(r))
    finally:
        emu.close()
    check_card(img, "after mkdir")
    check("mtype sees NICE/BIG.BIN", mtype(img, "BIG.BIN") == FILES["BIG.BIN"])
    m = subprocess.run(["mdir", "-b", "-i", img, "::LOWER"],
                       capture_output=True, text=True)
    check("mdir sees LOWER, empty", m.returncode == 0 and not m.stdout,
          m.stdout + m.stderr)
    print("mkdir in a full root, which grows by a cluster")
    img = os.path.join(tmp, "root.img")
    blank(img, 40 * MB)
    run("mkfs.fat", "-F", "32", "-s", "1", img)
    run("mmd", "-i", img, *(f"::D{i:02}" for i in range(16)))
    before = root_clusters(img)
    emu = Emu(img)
    try:
        r = emu.tool("mkdir")
        check("mkdir", r.returncode == 0, text(r))
        r = emu.tool("ls")
        check("ls of the new folder", r.returncode == 0, text(r))
    finally:
        emu.close()
    check_card(img, "after mkdir in a full root")
    check(f"the root grew from {before} cluster",
          root_clusters(img) == before + 1, str(root_clusters(img)))
    m = subprocess.run(["mdir", "-b", "-i", img, "::"], capture_output=True,
                       text=True)
    check("mdir sees NICE and the 16 others",
          len(m.stdout.split()) == 17 and "::/NICE/" in m.stdout.split(),
          m.stdout)


def test_protected(imgs: dict[str, str], tmp: str) -> None:
    img = copy(imgs["super"], os.path.join(tmp, "ro.img"))
    os.chmod(img, 0o444)
    with open(img, "rb") as f:
        before = f.read()
    emu = Emu(img)
    try:
        r = emu.tool("put", HOLD_PROG, "X.TXT")
        check("put on a write-protected card: the controller's error 6",
              r.returncode == 1 and "error 6, write-protected" in
              r.stderr.decode(), text(r))
    finally:
        emu.close()
    with open(img, "rb") as f:
        check("and the card is as it was", f.read() == before)


def partition(img: str, tmp: str) -> str:
    """The first partition of img, from sector 8192, as a file of its
    own, for fsck.fat, which takes no offset."""
    part = os.path.join(tmp, "part.img")
    with open(img, "rb") as f, open(part, "wb") as g:
        f.seek(8192 * 512)
        g.write(f.read())
    return part


def check_format(img: str, tmp: str, what: str, files: int = 0) -> None:
    """A card that format wrote: the MBR's one partition, FAT32 that
    fsck.fat finds nothing in, and the folder NICE, with files files,
    that mdir sees, with the label."""
    r = subprocess.run(["sfdisk", "-d", img], capture_output=True,
                       text=True)
    parts = [line for line in r.stdout.splitlines() if "start=" in line]
    size = os.path.getsize(img) // 512 - 8192
    check(f"{what}: one partition of type 0x0C from sector 8192",
          len(parts) == 1 and re.search(
              rf"start=\s*8192, size=\s*{size}, type=c\b", parts[0])
          is not None, r.stdout)
    check_card(partition(img, tmp), what)
    m = subprocess.run(["mdir", "-i", f"{img}@@4M", "::NICE"],
                       capture_output=True, text=True)
    check(f"{what}: mdir sees NICE, with {files} files, and the label",
          m.returncode == 0 and "Volume in drive : is NICE" in m.stdout
          and f"{2 + files} files" in m.stdout, m.stdout + m.stderr)


def unchanged(img: str, before: bytes, what: str) -> None:
    with open(img, "rb") as f:
        check(f"{what}: the card is as it was", f.read() == before)


def test_format(imgs: dict[str, str], tmp: str) -> None:
    print("format of a blank card")
    img = os.path.join(tmp, "fmt.img")
    blank(img, 40 * MB)
    before = bytes(40 * MB)
    emu = Emu(img)
    try:
        r = emu.tool("format", "--yes")
        check("format without --slot: an error of the command line",
              r.returncode == 2 and
              "format needs --slot" in r.stderr.decode(), text(r))
        r = emu.tool("--slot", "0", "format", typed=b"1\n")
        check("format with the wrong slot typed: not confirmed",
              r.returncode == 1 and "not confirmed" in r.stderr.decode() and
              "nothing: sector 0 is blank" in r.stderr.decode(), text(r))
        r = emu.tool("--slot", "0", "format")
        check("format with nothing typed: not confirmed",
              r.returncode == 1 and "not confirmed" in r.stderr.decode(),
              text(r))
        unchanged(img, before, "after no confirmation")
        r = emu.tool("--slot", "0", "format", typed=b"0\n")
        check("format with the slot typed", r.returncode == 0 and
              "formatted: FAT32 with the folder NICE" in r.stderr.decode(),
              text(r))
        r = emu.tool("ls")
        check("ls of the new card", r.returncode == 0 and
              r.stdout.decode().splitlines() ==
              ["Directory of NICE", "Files: 0, directories: 0"], text(r))
        r = emu.tool("put", HOLD_PROG, "HOLD.NASM")
        check("put on the new card", r.returncode == 0, text(r))
    finally:
        emu.close()
    check_format(img, tmp, "the blank card, after put", 1)
    print("format of a card that has been formatted")
    with open(img, "rb") as f:
        before = f.read()
    emu = Emu(img)
    try:
        r = emu.tool("--slot", "0", "format", "--yes")
        check("format without --force: refused", r.returncode == 1 and
              "give --force" in r.stderr.decode() and
              "partition 1: type 0x0c, FAT32" in r.stderr.decode() and
              "label NICE" in r.stderr.decode(), text(r))
        unchanged(img, before, "after the refusal")
        r = emu.tool("--slot", "0", "format", "--force", "--yes")
        check("format --force", r.returncode == 0, text(r))
    finally:
        emu.close()
    check_format(img, tmp, "the card formatted again")
    check("the file put before is gone", mtype(img, "HOLD.NASM") is None)
    print("format of cards with other file systems, and of the monitor's")
    for name, setup, show in (
            ("FAT16", ("sfdisk", "2048,,6"), "type 0x06, FAT16"),
            ("FAT32 on the whole card", ("mkfs", ""),
             "FAT32 on the whole card, label FMTTEST")):
        img = os.path.join(tmp, "other.img")
        blank(img, 64 * MB)
        if setup[0] == "sfdisk":
            sfdisk(img, setup[1])
            run("mkfs.fat", "-F", "16", "--offset", "2048", img,
                str((64 * MB - MB) // 1024))
        else:
            run("mkfs.fat", "-F", "32", "-n", "FMTTEST", img)
        emu = Emu(img)
        try:
            r = emu.tool("--slot", "0", "format", "--force", "--yes")
            check(f"format --force of {name}", r.returncode == 0 and
                  show in r.stderr.decode(), text(r))
        finally:
            emu.close()
        check_format(img, tmp, f"the card that had {name}")
    img = os.path.join(tmp, "mon.img")
    blank(img, 64 * MB)
    emu = Emu(img, prog=MONITOR)
    try:
        link = emu.link()
        try:
            link.control(RAM)
            prompt(link)
        finally:
            link.close()
        r = emu.tool("--slot", "0", "format", "--yes")
        check("format while the monitor runs", r.returncode == 0 and
              "started again" in r.stderr.decode(), text(r))
        link = emu.link()
        try:
            prompt(link)
            out = console(link, "DIR")
            check("the monitor's DIR of the new card",
                  "Files: 0, directories: 0" in out, repr(out))
        finally:
            link.close()
    finally:
        emu.close()
    print("format refused")
    img = os.path.join(tmp, "m65.img")
    blank(img, 64 * MB)
    sfdisk(img, "2048,32768,c\n34816,,41")
    with open(img, "rb") as f:
        before = f.read()
    emu = Emu(img)
    try:
        r = emu.tool("--slot", "0", "format", "--force", "--yes")
        check("a card with the MEGA65's system partition",
              r.returncode == 1 and "MEGA65's SD card utility" in
              r.stderr.decode() and "type 0x41, the MEGA65's system "
              "partition" in r.stderr.decode(), text(r))
        unchanged(img, before, "after the refusal")
        r = emu.tool("--slot", "0", "format", "--force", "--system", "--yes")
        check("and with --system", r.returncode == 0, text(r))
    finally:
        emu.close()
    check_format(img, tmp, "the MEGA65's card")
    img = os.path.join(tmp, "small.img")
    blank(img, 36 * MB)
    emu = Emu(img)
    try:
        r = emu.tool("--slot", "0", "format", "--yes")
        check("a card too small for 65525 clusters", r.returncode == 1 and
              "too small for FAT32" in r.stderr.decode(), text(r))
    finally:
        emu.close()
    unchanged(img, bytes(36 * MB), "after the refusal")
    img = os.path.join(tmp, "wp.img")
    blank(img, 40 * MB)
    os.chmod(img, 0o444)
    emu = Emu(img)
    try:
        r = emu.tool("--slot", "0", "format", "--yes")
        check("a write-protected card", r.returncode == 1 and
              "write-protected" in r.stderr.decode(), text(r))
    finally:
        emu.close()
    unchanged(img, bytes(40 * MB), "after the refusal")
    r = subprocess.run([*SDCARD, "--tcp", "1", "--slot", "0",
                        "format", "--label", "A:B"], capture_output=True)
    check("a label that is not valid",
          r.returncode == 1 and b"not valid" in r.stderr, text(r))


def test_write_running(imgs: dict[str, str], tmp: str) -> None:
    print("put on a running core, sim/sdhold.nasm")
    img = copy(imgs["super"], os.path.join(tmp, "run.img"))
    emu = Emu(img)
    try:
        start_hold(emu, tmp, True)
        link = emu.link()
        try:
            link.control(PAUSE | RAM)
            time.sleep(0.1)
            link.write(SD_LBA, [9])
            link.control(RAM)
        finally:
            link.close()
        r = emu.tool("put", HOLD_PROG, "HOLD.TXT")
        check("put while it runs, with no reset (#185)",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        ctl, lba, chunk, _ = paused_state(emu)
        csr, select = sd_state(emu)
        check("the program runs on, with SD_LBA 9, SD_CHUNK 3, and slot 0, "
              "and the card not ready, as if put back",
              ctl & (HOLD | PAUSE) == 0 and lba == 9 and chunk == 3 and
              select == 0 and bool(csr & SD_PRESENT) and not csr & SD_READY,
              f"control {ctl:08X}, LBA {lba}, chunk {chunk}, "
              f"CSR {csr:08X}, slot {select}")
        r = emu.tool("put", HOLD_PROG, "HOLD2.TXT")
        check("a second put, which starts the card up again",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        csr, select = sd_state(emu)
        check("and leaves it not ready again", select == 0 and
              not csr & SD_READY, f"CSR {csr:08X}, slot {select}")
        r = emu.tool("ls")
        check("ls after it starts the card up, and lists HOLD2.TXT",
              r.returncode == 0 and "HOLD2.TXT" in r.stdout.decode(),
              text(r))
        r = emu.tool("get", "HOLD2.TXT", "-")
        with open(HOLD_PROG, "rb") as f:
            want = f.read()
        check("get HOLD2.TXT after it", r.returncode == 0 and
              r.stdout == want, text(r))
        ctl, lba, chunk, _ = paused_state(emu)
        csr, select = sd_state(emu)
        check("the program runs on, with SD_LBA 9, SD_CHUNK 3, and slot 0, "
              "and the card still not ready",
              ctl & (HOLD | PAUSE) == 0 and lba == 9 and chunk == 3 and
              select == 0 and bool(csr & SD_PRESENT) and not csr & SD_READY,
              f"control {ctl:08X}, LBA {lba}, chunk {chunk}, "
              f"CSR {csr:08X}, slot {select}")
        r = emu.tool("--hold", "put", HOLD_PROG, "HOLD3.TXT")
        check("put --hold, and the core started again",
              r.returncode == 0 and "started again from reset" in
              r.stderr.decode(), text(r))
        time.sleep(0.2)
        ctl, lba, chunk, _ = paused_state(emu)
        check("the program ran again from the start: SD_LBA 5, not 9",
              ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3,
              f"control {ctl:08X}, LBA {lba}, chunk {chunk}")
    finally:
        emu.close()
    with open(HOLD_PROG, "rb") as f:
        hold = f.read()
    for name in ("HOLD.TXT", "HOLD2.TXT", "HOLD3.TXT"):
        check(f"mtype {name}", mtype(img, name) == hold)
    check_card(img, "after put on a running core")
    img = copy(imgs["super"], os.path.join(tmp, "run1.img"))
    emu = Emu(None, img)
    try:
        start_hold(emu, tmp, True)
        r = emu.tool("put", HOLD_PROG, "HOLD.TXT")
        check("put while the program has slot 0, which has no card: slot 1",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        ctl, lba, chunk, _ = paused_state(emu)
        _, select = sd_state(emu)
        check("and the program runs on, with its slot 0 selected",
              ctl & (HOLD | PAUSE) == 0 and lba == 5 and chunk == 3 and
              select == 0, f"control {ctl:08X}, LBA {lba}, chunk {chunk}, "
              f"slot {select}")
    finally:
        emu.close()
    check("mtype HOLD.TXT on slot 1", mtype(img, "HOLD.TXT") == hold)


def sd_state(emu: Emu) -> tuple[int, int]:
    """SD_CSR and SD_SELECT, read with the core paused, and the core let
    go on."""
    link = emu.link()
    try:
        ctl = link.read_word(CONTROL)
        pauses = link.pauses
        link.control(PAUSE | RAM)
        end = time.monotonic() + 2
        while link.pauses == pauses and time.monotonic() < end:
            link.poll(end - time.monotonic())
        csr = link.read_word(SD_CSR)
        select = link.read_word(SD_SELECT)
        link.control(ctl & RAM)
        return csr, select
    finally:
        link.close()


class NbdClient:
    """A client of sdnbd.py's NBD server, as nbd-client and the kernel
    speak to it: the fixed newstyle handshake, with NBD_OPT_GO, or the
    old NBD_OPT_EXPORT_NAME, and then the requests, with simple replies.
    With first, an NBD_OPT_GO of that data comes before them, and first
    is then the type of its reply."""

    def __init__(self, port: int, go: bool = True,
                 first: bytes | None = None) -> None:
        self.sock = socket.create_connection(("127.0.0.1", port), timeout=60)
        hello = self.recv(18)
        assert hello[:8] == b"NBDMAGIC", hello
        self.sock.sendall(struct.pack(">I", 3))
        self.block: tuple[int, int, int] | None = None
        self.first = 0
        if first is not None:
            self.sock.sendall(struct.pack(">QII", 0x49484156454F5054, 7,
                                          len(first)) + first)
            _, _, self.first, n = struct.unpack(">QIII", self.recv(20))
            self.recv(n)
        if go:
            data = struct.pack(">I", 2) + b"sd" + struct.pack(">HH", 1, 3)
            self.sock.sendall(struct.pack(">QII", 0x49484156454F5054, 7,
                                          len(data)) + data)
            while True:
                _, _, kind, n = struct.unpack(">QIII", self.recv(20))
                reply = self.recv(n)
                if kind == 1:
                    break
                assert kind == 3, f"reply {kind:#x}"
                (info,) = struct.unpack(">H", reply[:2])
                if info == 0:
                    self.size, self.flags = struct.unpack(">QH", reply[2:])
                elif info == 3:
                    self.block = struct.unpack(">III", reply[2:])
        else:
            self.sock.sendall(struct.pack(">QII", 0x49484156454F5054, 1, 0))
            self.size, self.flags = struct.unpack(">QH", self.recv(10))
        self.cookie = 0

    def recv(self, n: int) -> bytes:
        data = b""
        while len(data) < n:
            got = self.sock.recv(n - len(data))
            if not got:
                raise ConnectionError("nicemon.py nbd closed the connection")
            data += got
        return data

    def request(self, kind: int, offset: int, length: int,
                data: bytes = b"") -> tuple[int, bytes]:
        """The error of the reply, and the bytes of a read."""
        self.cookie += 1
        self.sock.sendall(struct.pack(">IHHQQI", 0x25609513, 0, kind,
                                      self.cookie, offset, length) + data)
        magic, error, cookie = struct.unpack(">IIQ", self.recv(16))
        assert magic == 0x67446698 and cookie == self.cookie
        return error, (self.recv(length) if kind == 0 and not error
                       else b"")

    def read(self, offset: int, length: int) -> bytes:
        error, data = self.request(0, offset, length)
        assert not error, f"read error {error}"
        return data

    def close(self) -> None:
        self.sock.sendall(struct.pack(">IHHQQI", 0x25609513, 0, 2, 0, 0, 0))
        self.sock.close()

    def closed(self) -> bool:
        """Whether sdnbd.py has closed the connection, which is then
        closed here too."""
        try:
            return self.sock.recv(1) == b""
        except ConnectionError:
            return True
        finally:
            self.sock.close()


def start_nbd(emu: Emu, *args: str) -> tuple[subprocess.Popen[bytes], int]:
    """sdnbd.py on the link of emu, on a free port: the process, and the
    port. niceemu takes a new host only after it has seen the last one
    close, so a start that got no connection is tried again for a while."""
    end = time.monotonic() + 2
    while True:
        proc = subprocess.Popen([*SDNBD, "--tcp", emu.port,
                                 "--listen", "127.0.0.1:0", *args],
                                stderr=subprocess.PIPE)
        assert proc.stderr is not None
        line = proc.stderr.readline().decode(errors="replace")
        m = re.search(r" on 127\.0\.0\.1:(\d+)", line)
        if m:
            proc.stderr.readline()
            return proc, int(m.group(1))
        proc.wait()
        if time.monotonic() > end:
            sys.exit(f"sdtest.py: nicemon.py nbd printed {line!r}")
        time.sleep(0.05)


def stop_nbd(proc: subprocess.Popen[bytes]) -> str:
    """Stops sdnbd.py, as Ctrl-C does: what it printed after its start,
    or a note that it did not stop within 10 seconds."""
    proc.send_signal(signal.SIGTERM)
    try:
        _, err = proc.communicate(timeout=10)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.communicate()
        return "nicemon.py nbd did not stop within 10 seconds of SIGTERM"
    return err.decode(errors="replace")


def test_nbd(imgs: dict[str, str], tmp: str) -> None:
    print("nicemon.py nbd, the card as a block device, on a running core, "
          "sim/sdhold.nasm")
    img = copy(imgs["super"], os.path.join(tmp, "nbd.img"))
    # What a host's mount would write: a new folder and file, made with
    # mtools on a copy, whose sectors that differ are written over NBD
    want = copy(img, os.path.join(tmp, "nbdwant.img"))
    run("mmd", "-i", want, "::NICE/HOSTDIR")
    put(want, bytes((i * 11) & 0xFF for i in range(5000)),
        "NICE/HOSTDIR/From the host.bin", tmp)
    with open(img, "rb") as f:
        old = f.read()
    with open(want, "rb") as f:
        new = f.read()
    changed = [lba for lba in range(len(new) // 512)
               if old[512 * lba:512 * lba + 512] !=
               new[512 * lba:512 * lba + 512]]
    emu = Emu(img)
    start_hold(emu, tmp, True)
    proc, port = start_nbd(emu)
    try:
        # First an NBD_OPT_GO with no name, whose 5 requests are missing
        c = NbdClient(port, first=struct.pack(">IH", 0, 5))
        check("NBD_OPT_GO with its list cut short: NBD_REP_ERR_INVALID",
              c.first == 0x80000003, f"{c.first:#x}")
        check("NBD_OPT_GO: the card's size, writable",
              c.size == len(old) and c.flags & 2 == 0,
              f"{c.size} bytes, flags {c.flags:#x}")
        check("NBD_OPT_GO: block sizes of 512, 4096, and 32 MB",
              c.block == (512, 4096, 32 * MB), str(c.block))
        check("read sector 0", c.read(0, 512) == old[:512])
        check("read 3000 bytes from byte 1000",
              c.read(1000, 3000) == old[1000:4000])
        check("read the last sector",
              c.read(len(old) - 512, 512) == old[-512:])
        error, _ = c.request(0, len(old) - 512, 1024)
        check("read past the end: EINVAL", error == 22, str(error))
        ok = True
        for lba in changed:
            # Each sector in two writes, split off its boundaries
            at = 512 * lba
            for a, b in ((at, at + 100), (at + 100, at + 512)):
                error, _ = c.request(1, a, b - a, new[a:b])
                ok = ok and error == 0
        check(f"write {len(changed)} sectors, in parts", ok)
        ok = all(c.read(512 * lba, 512) == new[512 * lba:512 * lba + 512]
                 for lba in changed)
        check("and read them back", ok)
        error, _ = c.request(3, 0, 0)
        check("flush", error == 0, str(error))
        # A write longer than the server takes, of which no data is sent
        error, _ = c.request(1, 0, 32 * MB + 512)
        check("a write of more than 32 MB: EINVAL, with no wait for its "
              "data", error == 22, str(error))
        check("and the connection closed", c.closed())
        c = NbdClient(port, go=False)
        check("a second connection, with NBD_OPT_EXPORT_NAME",
              c.size == len(old) and c.read(0, 512) == new[:512])
        c.close()
    finally:
        err = stop_nbd(proc)
        emu.close()
    check("stopped, and the core started again from reset",
          proc.returncode == 0 and "started again from reset" in err, err)
    with open(img, "rb") as f:
        check("the card is as mtools made the copy", f.read() == new)
    check("mtype what the host wrote",
          mtype(img, "HOSTDIR/From the host.bin") ==
          bytes((i * 11) & 0xFF for i in range(5000)))
    check_card(img, "after the writes over NBD")
    print("nicemon.py nbd --read-only")
    emu = Emu(imgs["mbr"])
    proc, port = start_nbd(emu, "--read-only")
    try:
        c = NbdClient(port)
        check("read-only", c.flags & 2 == 2, f"flags {c.flags:#x}")
        with open(imgs["mbr"], "rb") as f:
            mbr = f.read(MB + 512)
        check("read the MBR and the partition's boot sector",
              c.read(0, 512) == mbr[:512] and
              c.read(MB, 512) == mbr[MB:])
        error, _ = c.request(1, 0, 512, bytes(512))
        check("a write: EPERM", error == 1, str(error))
        c.close()
    finally:
        err = stop_nbd(proc)
        emu.close()
    check("stopped, the held core left held",
          proc.returncode == 0 and "started again" not in err, err)
    with open(imgs["mbr"], "rb") as f:
        check("and the card is as it was", f.read(MB + 512) == mbr)


def prompt(emu_link: Link, wait: float = 2.0) -> None:
    """Waits for BASIC's first READY., after its start."""
    out = b""
    end = time.monotonic() + wait
    while time.monotonic() < end and not out.endswith(b"READY.\r\n"):
        emu_link.poll(0.05)
        out += emu_link.take_console()


def console(emu_link: Link, line: str, wait: float = 2.0) -> str:
    """Types a line into BASIC, and what it printed until its next
    READY."""
    emu_link.take_console()
    emu_link.send_console(line.encode() + b"\r")
    out = b""
    end = time.monotonic() + wait
    while time.monotonic() < end and not out.endswith(b"READY.\r\n"):
        emu_link.poll(0.05)
        out += emu_link.take_console()
    return out.decode(errors="replace")


def mdir(img: str, folder: str) -> list[str]:
    """The names that mdir -b lists in the folder of img, without it."""
    r = subprocess.run(["mdir", "-b", "-i", img, f"::{folder}"],
                       capture_output=True, text=True)
    return [n.replace(f"::/{folder}/", "") for n in r.stdout.split()]


def test_paths(imgs: dict[str, str], tmp: str) -> None:
    """Paths to the folders inside NICE (#168): the tool's ls, get, put,
    del, and mkdir on a held core, and a card that the ROM wrote, read by
    the tool, and the reverse."""
    print("paths to the folders inside NICE, a copy of super.img")
    img = copy(imgs["super"], os.path.join(tmp, "p.img"))
    put(img, b"inner\n", "NICE/SUB/INNER.TXT", tmp)
    src = os.path.join(tmp, "x.bin")
    with open(src, "w") as f:
        f.write("40000 12345678\n40001 9ABCDEF0\n")
    emu = Emu(img)
    try:
        r = emu.tool("ls", "SUB")
        check("ls SUB", r.returncode == 0 and
              "Directory of NICE/SUB" in r.stdout.decode() and
              row("INNER.TXT", 6) in r.stdout.decode(), text(r))
        r = emu.tool("ls", "/sub/")
        check("ls /sub/, in either case and with a / at each end",
              r.returncode == 0 and row("INNER.TXT", 6) in r.stdout.decode(),
              text(r))
        for name in ("SUB/INNER.TXT", "/sub/inner.txt"):
            r = emu.tool("get", name, "-")
            check(f"get {name}", r.returncode == 0 and r.stdout == b"inner\n",
                  text(r))
        for args, code in ((("get", "SUB/../HELLO.TXT"), 20),
                           (("get", "./HELLO.TXT"), 20),
                           (("get", "SUB//INNER.TXT"), 20),
                           (("get", "SUB/"), 20),
                           (("get", "NOPE/X"), 21),
                           (("ls", "NOPE"), 21),
                           (("get", "HELLO.TXT/X"), 22),
                           (("ls", "HELLO.TXT"), 22),
                           (("get", "SUB"), 22),
                           (("mkdir", "NOPE/X"), 21),
                           (("del", "SUB/NOPE"), 21)):
            r = emu.tool(*args)
            check(f"{' '.join(args)}: File error {code}", r.returncode == 1
                  and f"File error {code}," in r.stderr.decode(), text(r))
        r = emu.tool("mkdir", "HELLO.TXT")
        check("mkdir of a file's name is refused", r.returncode == 1 and
              "a file has the name HELLO.TXT" in r.stderr.decode(), text(r))
        r = emu.tool("mkdir", "SUB/DEEP")
        check("mkdir SUB/DEEP", r.returncode == 0 and
              "made the folder NICE/SUB/DEEP" in r.stderr.decode(), text(r))
        r = emu.tool("mkdir", "sub/deep")
        check("mkdir sub/deep: there already", r.returncode == 0 and
              "is there already" in r.stderr.decode(), text(r))
        r = emu.tool("mkdir", "SUB/A long folder")
        check("mkdir of a long name", r.returncode == 0, text(r))
        r = emu.tool("put", src, "SUB/DEEP/")
        check("put SRC SUB/DEEP/ takes SRC's name", r.returncode == 0 and
              "SUB/DEEP/x.bin: 30 bytes written" in r.stderr.decode(), text(r))
        r = emu.tool("put", src, "sub/a long folder/a long new name.bin")
        check("put of a long name into a folder of a long name",
              r.returncode == 0, text(r))
        r = emu.tool("put", src, "SUB/NEW.TXT")
        check("put SUB/NEW.TXT", r.returncode == 0, text(r))
        r = emu.tool("del", "sub/new.txt")
        check("del sub/new.txt", r.returncode == 0 and
              "deleted NEW.TXT" in r.stderr.decode(), text(r))
        r = emu.tool("ls", "SUB")
        out = r.stdout.decode()
        check("ls SUB lists the folders and no NEW.TXT", r.returncode == 0 and
              row("DEEP", "<DIR>") in out and
              row("A long folder", "<DIR>") in out and "NEW.TXT" not in out
              and "Files: 1, directories: 2" in out, text(r))
    finally:
        emu.close()
    check_card(img, "after the writes through paths")
    check("mdir sees NICE/SUB/DEEP/X.BIN",
          mdir(img, "NICE/SUB/DEEP") == ["x.bin"],
          " ".join(mdir(img, "NICE/SUB/DEEP")))
    r = subprocess.run(["mtype", "-i", img,
                        "::NICE/SUB/A long folder/a long new name.bin"],
                       capture_output=True)
    check("mtype reads the long name in the long folder",
          r.returncode == 0 and r.stdout.startswith(b"40000 12345678"))
    if not os.path.exists(MONITOR):
        check(f"{MONITOR} is built", False, "make build/rom_test.bin")
        return
    print("the monitor through paths, on the same card")
    emu = Emu(img, prog=MONITOR)
    try:
        link = emu.link()
        try:
            link.control(RAM)
            prompt(link)
            out = console(link, 'DIR "SUB/DEEP"')
            check("BASIC's DIR of the folder that the tool made",
                  "Directory of NICE/SUB/DEEP" in out and
                  row("x.bin", 30) in out, repr(out))
            out = console(link, 'LOAD "sub/deep/x.bin"')
            check("LOAD of the file that the tool put",
                  "Words loaded: 2, 00040000 to 00040001" in out, repr(out))
            out = console(link, 'BSAVE "SUB/A LONG FOLDER/R", 0x40000, 2')
            check("BSAVE into the folder of a long name",
                  "Words saved: 2" in out, repr(out))
            out = console(link, 'CD "SUB/DEEP"') + console(link, "CD")
            check("CD into the folder that the tool made (#217)",
                  "NICE/SUB/DEEP\r\n" in out and "rror" not in out,
                  repr(out))
        finally:
            link.close()
        r = emu.tool("get", "SUB/A long folder/R.BIN", "-")
        check("the tool reads the file that the ROM wrote",
              r.returncode == 0 and
              r.stdout.upper().startswith(b"00040000 12345678"), text(r))
        # The tool's paths start in NICE, whatever the current folder is,
        # and its put leaves the card not ready, so the monitor mounts
        # again: the current folder, which is text, stands (#217)
        cur = os.path.join(tmp, "cur.bin")
        with open(cur, "w") as f:
            f.write("40000 0BADCAFE\n")
        r = emu.tool("put", cur, "SUB/DEEP/CUR.BIN")
        check("put into the monitor's current folder, by its path from NICE",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        link = emu.link()
        try:
            out = console(link, 'LOAD "CUR.BIN"')
            check("LOAD by the plain name after the put: the current folder "
                  "stands", "Words loaded: 1, 00040000 to 00040000" in out,
                  repr(out))
            out = console(link, "DIR")
            check("and DIR lists it", "Directory of NICE/SUB/DEEP in" in out
                  and row("CUR.BIN", 15) in out and row("x.bin", 30) in out,
                  repr(out))
        finally:
            link.close()
    finally:
        emu.close()
    check_card(img, "after the monitor's writes through paths")


def test_rmdir(imgs: dict[str, str], tmp: str) -> None:
    """rmdir on a held core, of folders that mtools and the tool made."""
    print("rmdir of the folders inside NICE, a copy of super.img")
    img = copy(imgs["super"], os.path.join(tmp, "rd.img"))
    free = free_clusters(img)
    run("mmd", "-i", img, "::NICE/OLD", "::NICE/OLD/IN", "::NICE/HID",
        "::NICE/RO", "::NICE/A long folder")
    put(img, b"hidden\n", "NICE/HID/H.TXT", tmp)
    run("mattrib", "+h", "-i", img, "::NICE/HID/H.TXT")
    run("mattrib", "+r", "-i", img, "::NICE/RO")
    put(img, b"file\n", "NICE/OLD/IN/F.TXT", tmp)
    with open(img, "rb") as f:
        before = f.read()
    emu = Emu(img)
    try:
        for path, said in (("OLD", "the folder OLD is not empty"),
                           ("OLD/IN", "the folder IN is not empty"),
                           ("HID", "the folder HID is not empty"),
                           ("RO", "File error 32,"),
                           ("HELLO.TXT", "File error 22,"),
                           ("NOPE", "File error 21,"),
                           ("/", "File error 20,"),
                           ("", "File error 20,"),
                           (".", "File error 20,"),
                           ("OLD/..", "File error 20,")):
            r = emu.tool("rmdir", path)
            check(f"rmdir {path!r} is refused: {said}", r.returncode == 1 and
                  said in r.stderr.decode(), text(r))
    finally:
        emu.close()
    unchanged(img, before, "after the refused rmdirs")
    run("mattrib", "-r", "-i", img, "::NICE/RO")
    emu = Emu(img)
    try:
        # 20 files of 8.3 names take 22 entries, two clusters of 16
        src = os.path.join(tmp, "rd.txt")
        with open(src, "w") as t:
            t.write("x\n")
        ok = all(emu.tool("put", src, f"RO/F{i}.TXT").returncode == 0
                 for i in range(20))
        ok = ok and all(emu.tool("del", f"RO/F{i}.TXT").returncode == 0
                        for i in range(20))
        check("20 files put into RO and deleted", ok)
        for args in (("del", "HID/H.TXT"), ("del", "OLD/IN/F.TXT")):
            r = emu.tool(*args)
            check(" ".join(args), r.returncode == 0, text(r))
        for path in ("/old/in", "OLD", "HID", "RO", "a LONG folder"):
            r = emu.tool("rmdir", path)
            check(f"rmdir {path}", r.returncode == 0 and
                  f"deleted the folder NICE/{path.lstrip('/')}" in
                  r.stderr.decode(), text(r))
        r = emu.tool("ls")
        out = r.stdout.decode()
        check("ls lists SUB alone of the folders", r.returncode == 0 and
              row("SUB", "<DIR>") in out and "directories: 1" in out, text(r))
    finally:
        emu.close()
    check_card(img, "after rmdir")
    check("every cluster of the folders is free again",
          free_clusters(img) == free, f"{free_clusters(img)}, was {free}")


# A program for the monitor that opens HELLO.TXT, and reads from it when
# the test sets the word at 0x41002: the result goes to 0x41003, and 1 to
# 0x41004 (#185)
OPEN_PROG = """
                .ORG    0x40000
                MOVE    R1, NAME
                CLR     R2
                CALL    _mon_fs_open
                MOVE    @0x41000, R1
POLL            TST     @0x41002
        ?Z      JMP     POLL
                MOVE    R1, @0x41000
                MOVE    R2, 0x41100
                MOVE    R3, 4
                CALL    _mon_fs_read
                MOVE    @0x41003, R1
                MOVE    @0x41004, 1
DONE            JMP     DONE
NAME            .DAT    0x48, 0x45, 0x4C, 0x4C, 0x4F, 0x2E, 0x54, 0x58, 0x54, 0
"""


def listing(link: Link) -> str:
    """What BASIC's LIST prints. Its output comes over niceemu's link only
    with the next typed line, so a PRINT follows it, whose output ends
    the wait."""
    link.take_console()
    link.send_console(b'LIST\rPRINT "END"\r')
    out = b""
    end = time.monotonic() + 2
    while time.monotonic() < end and not out.endswith(b"END\r\nREADY.\r\n"):
        link.poll(0.05)
        out += link.take_console()
    return out.decode(errors="replace")


def paused(link: Link) -> None:
    """Pauses the running core, and waits for the notice."""
    pauses = link.pauses
    link.control(PAUSE | RAM)
    end = time.monotonic() + 2
    while link.pauses == pauses and time.monotonic() < end:
        link.poll(0.1)


def test_monitor(imgs: dict[str, str], tmp: str) -> None:
    print("the monitor of the tests, and put and del (#185)")
    if not os.path.exists(MONITOR):
        check(f"{MONITOR} is built", False,
              "make build/rom_test.bin")
        return
    img = copy(imgs["super"], os.path.join(tmp, "mon.img"))
    emu = Emu(img, prog=MONITOR)
    prog = os.path.join(tmp, "my prog.bin")
    with open(prog, "w") as f:
        f.write("40000 12345678\n40001 9ABCDEF0\n")
    try:
        link = emu.link()
        try:
            link.control(RAM)
            prompt(link)
            out = console(link, "DIR")
            check("BASIC's DIR", "Files: 5, directories: 1" in out,
                  repr(out))
            console(link, '10 PRINT "KEPT"')
        finally:
            link.close()
        r = emu.tool("put", prog)
        check("put my prog.bin while the monitor runs, with no reset",
              r.returncode == 0 and "started again" not in
              r.stderr.decode(), text(r))
        r = emu.tool("put", prog, "two.bin")
        check("and two.bin right after it", r.returncode == 0 and
              "started again" not in r.stderr.decode(), text(r))
        link = emu.link()
        try:
            out = listing(link)
            check("BASIC's program is still in memory",
                  '10 PRINT "KEPT"' in out, repr(out))
            out = console(link, "DIR")
            check("the monitor mounts the card again, and lists both",
                  row("my prog.bin", 30) in out and row("two.bin", 30) in out
                  and "Files: 7, directories: 1" in out, repr(out))
            out = console(link, 'LOAD "my prog.bin"')
            check("and loads my prog.bin", "Words loaded: 2, 00040000 to "
                  "00040001" in out, repr(out))
            paused(link)
            words = link.read(0x40000, 2)
            check("the words loaded", words == [0x12345678, 0x9ABCDEF0],
                  str(words))
            link.control(RAM)
        finally:
            link.close()
        r = emu.tool("del", "MY PROG.BIN")
        check("del my prog.bin, with no reset", r.returncode == 0 and
              "started again" not in r.stderr.decode(), text(r))
        link = emu.link()
        try:
            out = console(link, "DIR")
            check("dir no longer lists it", "prog" not in out and
                  "Files: 6, directories: 1" in out, repr(out))
            # The program of OPEN_PROG, with a file open across a put
            src = os.path.join(tmp, "open.nasm")
            with open(src, "w") as f:
                f.write(OPEN_PROG)
                with open(os.path.join(REPO, "monitor", "mon.nasm")) as g:
                    f.write(g.read())
            binary = os.path.join(tmp, "open.bin")
            subprocess.run([sys.executable, os.path.join(
                REPO, "nice_cpu", "assembler", "niceasm.py"), "-o", binary,
                src], check=True)
            paused(link)
            for addr, word in read_bin(binary):
                link.write(addr, [word])
            link.write(0x41000, [0xFFFF, 0, 0, 0, 0])
            link.control(RAM)
            link.send_console(b"SYS 0x40000\r")
            time.sleep(0.5)
            paused(link)
            handle = link.read_word(0x41000)
            link.control(RAM)
            check("the program opened HELLO.TXT", handle == 0,
                  f"{handle:08X}")
        finally:
            link.close()
        r = emu.tool("put", prog, "three.bin")
        check("put while the program has a file open", r.returncode == 0,
              text(r))
        link = emu.link()
        try:
            paused(link)
            link.write(0x41002, [1])
            link.control(RAM)
            time.sleep(0.5)
            paused(link)
            done, got = link.read_word(0x41004), link.read_word(0x41003)
            link.control(RAM)
            check("its next read of the file is error 28",
                  done == 1 and got == (-28) & 0xFFFFFFFF,
                  f"done {done}, result {got:08X}")
        finally:
            link.close()
    finally:
        emu.close()
    check_card(img, "after the monitor's test")
    img = copy(imgs["super"], os.path.join(tmp, "monh.img"))
    emu = Emu(img, prog=MONITOR)
    try:
        link = emu.link()
        try:
            link.control(RAM)
            prompt(link)
            console(link, '10 PRINT "LOST"')
        finally:
            link.close()
        r = emu.tool("--hold", "put", prog)
        check("put --hold while the monitor runs starts it again",
              r.returncode == 0 and "started again from reset" in
              r.stderr.decode(), text(r))
        link = emu.link()
        try:
            prompt(link)
            out = listing(link)
            check("and BASIC's program is gone", "LOST" not in out,
                  repr(out))
        finally:
            link.close()
    finally:
        emu.close()


def main() -> None:
    if not os.path.exists(NICEEMU):
        sys.exit(f"sdtest.py: no {NICEEMU}; make -C nice_cpu/emulator build")
    with tempfile.TemporaryDirectory() as tmp:
        imgs = make_images(tmp)
        test_fragmented(imgs["super"])
        test_held(imgs, tmp)
        test_chunks(imgs)
        test_running(imgs, tmp)
        test_writes(imgs, tmp)
        test_full(tmp)
        test_mkdir(imgs, tmp)
        test_protected(imgs, tmp)
        test_format(imgs, tmp)
        test_write_running(imgs, tmp)
        test_monitor(imgs, tmp)
        test_paths(imgs, tmp)
        test_rmdir(imgs, tmp)
        test_nbd(imgs, tmp)
    print(f"{passed} passed, {failed} failed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
