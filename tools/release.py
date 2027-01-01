#!/usr/bin/env python3
"""Build, test, and publish a release: tag this repository V1.0, which pins nice_cpu's tag V1.0.

A release Vmajor.minor follows make bump (tools/bump.py), which moves
nice_cpu to the tag of the same name and records the timing of the MEGA65
and the Nexys4DDR in verified.json. A release Vmajor.minor.patch keeps the
submodule at the nice_cpu tag Vmajor.minor, and follows the release
Vmajor.minor here; it leaves verified.json and the badges as the bump left
them, for they are
nice_cpu's claim, and its notes give its own timing. So the first two numbers
of a tag here always name the nice_cpu tag it pins (doc/RELEASE.md). A release
has two steps, so that what is published can be looked at first.

The first step, tools/release.py V1.0, changes nothing in git. In this order
it checks that the tree is clean, is on main, and is pushed, that the tag is
not taken here, that a point release's Vmajor.minor is, that doc/RELEASE_NOTES.md has a
dated section for the tag, that the notes name the oldest core that takes
this BASIC's file, BASIC_CORE, and SSH's version line the tag, that verified.json
is for the nice_cpu tag and the submodule's commit and says met, that the
submodule is at that tag, and that CI passed for the commit. It then
builds the examples, and the monitor and the demo of demo/ with the tag
in the monitor's banner and the demo's title bar. It runs make tcpsoak,
the soak test of BASIC's TCP channels, and the tests of nice_bbs, a BBS
in BASIC, from its checkout --bbs DIR, ../nice_bbs by default, unless
--no-bbs, both on the ROM of the tests (issue #244). Then it builds
the bitstreams of the
R6, the R3, and the Nexys4DDR, with the monitor in the ROM and from nothing,
each with FLOW=timing alone, as their Makefiles have it. The three build
at once, each with its output in build/logs/BOARD.log, and a Vivado
crash is built once more. Each must meet timing, and a board that fails
or misses timing ends the others' builds. It makes the core files of the R3 and the R6, with the tag as
their version, which MEGAFLASH shows. Last it runs make hwtest on the R6
bitstream, or on the R3's with --board r3, so that MEGA65 must be on PORT, and with --eth IP its Ethernet port on this computer's network. It copies the bitstreams, the core files, BASIC's image for a card,
BASIC-V1.0.ROM, the SSH client for the Nexys4DDR, SSH-V1.0.BIN (issue #250), the ROM of the tests, rom_test-V1.0.bin (issue #252), the
demo, demo.bin, the weather display, weather.bin, a zip of the examples, and
verified.json to build/release/V1.0, with notes.md, the release notes, and
release.json, the commit they were built from. The notes start with the
tag's section of doc/RELEASE_NOTES.md, whose heading must have the date,
"## V1.0 (2026-11-02)", and add each board's timing and the files. A
relative link of the section, such as (SYSTEM.md#the-sprites), which
leads nowhere from the release's page, becomes a link to the file at
the tag on GitHub.

The second step, tools/release.py V1.0 --publish, builds nothing. It checks
that HEAD is still the commit of release.json, makes the annotated tag,
pushes it, and creates the GitHub Release with gh, from the files of
build/release/V1.0.

Usage: tools/release.py Vmajor.minor[.patch] --port DEVICE [--eth IP] [--bbs DIR | --no-bbs]
       tools/release.py Vmajor.minor[.patch] --publish

Needs Vivado, coretool (mega65-tools), openFPGALoader, gh (logged in), and what make test needs.
"""

import argparse
import json
import os
import posixpath
import re
import shutil
import subprocess
import sys
from typing import Optional

import basic_rom
from bump import (TAG, VERIFIED, Failed, Record, badge, parallel, read_reports, retried,
                  run, run_logged, check_tree, tag_commit)

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STAGE = os.path.join(REPO, "build", "release")
STAMP = "release.json"
NOTES = "notes.md"
RELEASE_NOTES = os.path.join("doc", "RELEASE_NOTES.md")
# A file of this repository at a tag, on GitHub, for the links of the notes
FILE_URL = "https://github.com/MJoergen/NiceMonMEGA65/blob/%s/%s"

# The boards, in the order they are built; the R6 is the one tested
BOARDS = (
    ("r6", "MEGA65 R6"),
    ("r3", "MEGA65 R3"),
    ("nexys4ddr", "Nexys4DDR"),
)

# The boards with a core file (synth/Makefile.inc)
COR_BOARDS = ("r3", "r6")

# The flow of every board, the one its Makefile sets
FLOW = "timing"

# The ROM of every board: the monitor, which the core boots from at
# power-up. The demo is an asset of its own, DEMO (#129), and so is the
# weather display of the examples, WEATHER (#128).
ROM = os.path.join(REPO, "build", "rom.bin")
DEMO = os.path.join(REPO, "demo", "build", "demo.bin")
WEATHER = os.path.join(REPO, "examples_c", "build", "weather.bin")
# The examples of examples_c, examples_nasm, and examples_basic, as make
# examples gathers them, the zip of examples-<tag>.zip
EXAMPLES = os.path.join(REPO, "build", "examples")
# BASIC's image as a card's file (#153), an asset as BASIC-<tag>.ROM, which
# the monitor of V2.5 and later loads from the folder NICE at power-up
BASIC = os.path.join(REPO, "basic", "build", "basic.rom")
# The oldest core that takes that file, which the notes name, and the
# interface of that core's BASIC, as its header has it (doc/BASIC_ROM.md):
# MON_LAYOUT, the version of the layout of the monitor's RAM, and
# MON_ENTRIES, the entries of the dispatch table. A core takes a file of
# its own layout that calls no more entries than it has, so a release
# whose interface is another is the oldest core for its own file:
# check_names stops it until both name it. A change of the file's own form,
# as the second part of V4.1.1 (#279), does not show in the interface, so
# BASIC_CORE is then set by hand
BASIC_CORE = "V4.1.1"
BASIC_IFACE = (5, 80)
IFACE_FILES = (("MON_LAYOUT", os.path.join("monitor", "common.nasm")),
               ("MON_ENTRIES", os.path.join("monitor", "mon.nasm")))
# SSH's version line, sv_vs, which names the release. It is typed in its
# source, with its length, as the TLS image has no version text of the
# build, and so is the same in the ROM and in the ROM of the tests
SSH_SOURCE = os.path.join("tls", "ssh_common.nasm")
SSH_LINE = "SSH-2.0-NiceMon_"
# The SSH client for a program's RAM (#250), an asset as SSH-<tag>.BIN,
# which the Nexys4DDR's BASIC loads as SSH.BIN
SSH = os.path.join(REPO, "tls", "build", "ssh.bin")
# The ROM of the tests, an asset as rom_test-<tag>.bin, on which the tests of
# other repositories run their programs in niceemu (#252)
ROM_TEST = os.path.join(REPO, "build", "rom_test.bin")


def met(r: Record) -> bool:
    return bool(badge("x", r)["color"] == "brightgreen")


def check_pushed() -> str:
    run(["git", "fetch", "--quiet", "origin", "main"])
    head = run(["git", "rev-parse", "HEAD"], capture=True)
    if head != run(["git", "rev-parse", "origin/main"], capture=True):
        raise Failed("HEAD is not origin/main; push it, and let CI run")
    return head


def nice_tag(tag: str) -> str:
    """The nice_cpu tag that a tag here pins: its first two numbers."""
    m = TAG.match(tag)
    if not m:
        raise Failed("%s is not Vmajor.minor or Vmajor.minor.patch, such as V1.0 or V1.0.1" % tag)
    return m.group(1)


def tag_exists(tag: str) -> bool:
    return bool(run(["git", "tag", "--list", tag], capture=True)
                or run(["git", "ls-remote", "--tags", "origin", "refs/tags/" + tag], capture=True))


def check_base(tag: str, nice: str) -> None:
    """A point release follows the release of its nice_cpu tag here."""
    if tag != nice and not tag_exists(nice):
        raise Failed("%s keeps the submodule at %s, but there is no release %s here; "
                     "run make bump TAG=%s and release it first" % (tag, nice, nice, nice))


def check_tag_free(tag: str) -> None:
    if run(["git", "tag", "--list", tag], capture=True):
        raise Failed("the tag %s exists here" % tag)
    if run(["git", "ls-remote", "--tags", "origin", "refs/tags/" + tag], capture=True):
        raise Failed("the tag %s exists on origin" % tag)


def check_verified(tag: str, nice: str) -> Record:
    """verified.json must be for the nice_cpu tag, which the submodule must
    be at, and met; returns it."""
    with open(os.path.join(REPO, VERIFIED)) as f:
        v: Record = json.load(f)
    if v["nice_cpu_tag"] != nice:
        if tag == nice:
            raise Failed("%s is for %s, not %s; run make bump TAG=%s"
                         % (VERIFIED, v["nice_cpu_tag"], nice, nice))
        raise Failed("%s is for nice_cpu %s, but %s must keep it at %s"
                     % (VERIFIED, v["nice_cpu_tag"], tag, nice))
    sub = run(["git", "rev-parse", "HEAD:nice_cpu"], capture=True)
    if v["nice_cpu_commit"] != sub:
        raise Failed("%s is for nice_cpu %s, but the submodule is at %s"
                     % (VERIFIED, v["nice_cpu_commit"][:7], sub[:7]))
    if tag_commit(nice) != sub:
        raise Failed("the submodule is at %s, not at nice_cpu's tag %s" % (sub[:7], nice))
    if not v["met"]:
        raise Failed("%s says %s missed timing; there is no release" % (VERIFIED, nice))
    return v


def absolute_links(body: str, tag: str) -> str:
    """The body with each relative link, which RELEASE_NOTES.md has from
    doc/, such as (SYSTEM.md#the-sprites) or (../basic/README.md), as a
    link to the file at the tag on GitHub: the release's page is not in
    doc/, so a relative link leads nowhere there. A link with a scheme,
    such as https:, and one to an anchor alone stay as they are."""
    def link(m: re.Match[str]) -> str:
        target = m.group(1)
        if re.match(r"[A-Za-z][A-Za-z0-9+.-]*:|#", target):
            return m.group(0)
        path, sep, anchor = target.partition("#")
        folder = posixpath.dirname(RELEASE_NOTES.replace(os.sep, "/"))
        path = posixpath.normpath(posixpath.join(folder, path))
        return "](%s%s%s)" % (FILE_URL % (tag, path), sep, anchor)
    return re.sub(r"\]\(([^()\s]+)\)", link, body)


def section(tag: str) -> str:
    """The body of the tag's section of RELEASE_NOTES.md, which must be
    dated, with its relative links as links to the files at the tag."""
    with open(os.path.join(REPO, RELEASE_NOTES)) as f:
        text = f.read()
    m = re.search(r"^## %s \((.*?)\)\n(.*?)(?=^## |\Z)" % re.escape(tag), text, re.M | re.S)
    if not m:
        raise Failed("%s has no section ## %s (YYYY-MM-DD)" % (RELEASE_NOTES, tag))
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", m.group(1)):
        raise Failed("the heading of %s in %s says (%s), not the date of the release"
                     % (tag, RELEASE_NOTES, m.group(1)))
    body = m.group(2).strip()
    if not body:
        raise Failed("the section %s of %s is empty" % (tag, RELEASE_NOTES))
    return absolute_links(body, tag)


def check_names(tag: str) -> None:
    """What the sources say of the release, which nothing builds from the
    tag: the interface of BASIC is that of BASIC_CORE, the oldest core
    that the notes name for BASIC's file, and SSH's version line names
    the tag, with SV_VSLEN its length, a multiple of 4 with its CR LF, as
    the packets after it start on a word."""
    iface = []
    for name, file in IFACE_FILES:
        with open(os.path.join(REPO, file)) as f:
            m = re.search(r"^%s\s+\.EQU\s+(\d+)" % name, f.read(), re.M)
        if not m:
            raise Failed("%s has no %s" % (file, name))
        iface.append(int(m.group(1)))
    if tuple(iface) != BASIC_IFACE:
        raise Failed("BASIC's interface is the layout %d with %d entries, not %d with %d as in "
                     "%s, so an older core passes over BASIC-%s.ROM: set BASIC_CORE of "
                     "tools/release.py to %s, and BASIC_IFACE, and name that core in "
                     "doc/RELEASE.md and in the README's \"A new BASIC\""
                     % (iface[0], iface[1], BASIC_IFACE[0], BASIC_IFACE[1], BASIC_CORE, tag, tag))
    with open(os.path.join(REPO, SSH_SOURCE)) as f:
        m = re.search(r"^sv_vs\s+\.ASCII_B\s+'([^']*)'\nSV_VSLEN\s+\.EQU\s+(\d+)", f.read(), re.M)
    if not m:
        raise Failed("%s has no sv_vs with SV_VSLEN after it" % SSH_SOURCE)
    line, length = m.group(1), int(m.group(2))
    if line != SSH_LINE + tag and not line.startswith(SSH_LINE + tag + " "):
        raise Failed("SSH's version line in %s is %s, which does not name %s: change sv_vs "
                     "and SV_VSLEN there, SERVER_VERSION of tools/lib/sshpeer.py, and "
                     "doc/SSH.md" % (SSH_SOURCE, line, tag))
    if length != len(line) or (length + 2) % 4:
        raise Failed("SSH's version line in %s has %d bytes, and SV_VSLEN is %d: they must be "
                     "the same, and with CR LF a multiple of 4, which a comment after a "
                     "space may fill" % (SSH_SOURCE, len(line), length))


def check_ci(commit: str) -> None:
    out = run(["gh", "run", "list", "--workflow", "ci.yml", "--commit", commit,
               "--json", "status,conclusion"], capture=True)
    runs = json.loads(out or "[]")
    if not any(r["status"] == "completed" and r["conclusion"] == "success" for r in runs):
        state = ", ".join("%s/%s" % (r["status"], r["conclusion"] or "-") for r in runs) or "no run"
        raise Failed("CI has not passed for %s (%s)" % (commit[:7], state))


def build(board: str) -> Record:
    """The board's bitstream, from nothing and with the monitor in the
    ROM, its output in build/logs/BOARD.log, and once more if Vivado
    crashed; returns the reports, which must meet timing."""
    def once(board: str) -> None:
        run_logged(["make", "-C", os.path.join("synth", board), "clean"], board)
        run_logged(["make", board, "NICE=pipeline", "FLOW=" + FLOW, "ROM=" + ROM], board)
    retried(board, once)
    r = read_reports(os.path.join(REPO, "synth", board, "build"), FLOW)
    if not met(r):
        raise Failed("%s misses timing (WNS %.3f ns with FLOW=%s); see synth/%s/build/timing.rpt"
                     % (board, r["wns_ns"], FLOW, board))
    return r


def notes(tag: str, v: Record, results: dict[str, Record], body: str,
          tested: str = "r6") -> str:
    lines = [
        body,
        "",
        "## Builds",
        "",
        "NiceMonMEGA65 %s with nice_cpu %s (%s)." % (tag, v["nice_cpu_tag"], v["nice_cpu_commit"][:7]),
        "",
        "| Board | Clock | Flow | WNS |",
        "|---|---|---|---|",
    ]
    for board, name in BOARDS:
        r = results[board]
        lines.append("| %s | %.0f MHz | %s | %.3f ns |"
                     % (name, r["clock_mhz"], r["flow"], r["wns_ns"]))
    lines += [
        "",
        "Built with %s, tested on the %s with `make hwtest`."
        % (v["vivado"], dict(BOARDS)[tested]),
    ]
    lines += [
        "",
        "## Files",
        "",
        "`nicemon-%s-r3.cor` and `nicemon-%s-r6.cor` are the core files," % (tag, tag),
        "for a slot of the MEGA65's flash with MEGAFLASH; each is for its",
        "board revision alone.",
        "",
        "The core files and the bitstreams have the monitor of `monitor/` in",
        "the ROM, whose BASIC shows `READY.` at power-up. `BASIC-%s.ROM` is" % tag,
        "that BASIC alone, for a MEGA65 with the core of `%s` or later:" % BASIC_CORE,
        "copied into the folder `NICE` of an SD card, it runs at power-up in",
        "place of the core's own BASIC (README.md, \"A new BASIC\"). An",
        "older core refuses it and runs its own. `SSH-%s.BIN` is the SSH" % tag,
        "client for the Nexys4DDR: copied into `NICE` as `SSH.BIN`, a BASIC",
        "program loads it before `TCP OPEN` with `SSH` (basic/README.md,",
        "\"Calling a host\"). It needs the core of the same release.",
        "`rom_test-%s.bin` is for" % tag,
        "the tests of programs in `niceemu`, not for a board: the monitor,",
        "BASIC, and the TLS client, with the version `V9.9` in every release",
        "(doc/PROGRAMMING.md, \"Tests in the emulator\"). `demo.bin` is the",
        "demo of `demo/`, a program for the monitor: copied into the folder",
        "`NICE` of an SD card, `LOAD \"DEMO.BIN\"` and `SYS 0x40000` run it, which",
        "shows a welcome screen, and then what is typed on the keyboard; F12",
        "goes back to BASIC. `weather.bin` is the weather display of",
        "`examples_c/`, a program for the monitor too, with the settings of",
        "`examples_c/README.md`: `LOAD \"WEATHER.BIN\"` and `SYS 0x40000` run it.",
        "The debug link still loads and starts a program",
        "(`make load FILE=prog.bin`, see README.md), and hides the ROM to",
        "do so. `examples-%s.zip` has the C examples of `examples_c/` and" % tag,
        "the assembly examples of `examples_nasm/` as `.bin` files, with the",
        "tests of the sound by ear, `sound.bin` and `hightone.bin`, and the",
        "BASIC programs of `examples_basic/`: `sieve.bas` with its routine of",
        "machine code, `sieve.bin`, the weather display in BASIC,",
        "`weather.bas`, which fetches with `HTTP$`, a very simple chess",
        "program in BASIC, `chess.bas`, Connect Four, `connect4.bas`,",
        "Gomoku, `gomoku.bas`, Hex, `hex.bas`,",
        "tunes on two voices and a bass drum,",
        "`twinkle.bas` and `tunes.bas`, and the Mandelbrot set in the chunky mode,",
        "`mandelbrot.bas`, with its inner loop compiled by BASIC,",
        "`mandelfn.bas`, and with it in C, `mandelc.bas` with",
        "`mandelc.bin`, a tennis game, `tennis.bas`, a",
        "game in a maze, `maze.bas`, and a billiard table,",
        "`billiard.bas`. Each",
        "folder's README says how to run them.",
        "`doc/EMULATOR.md` lists the known differences from `niceemu`.",
        "",
        "The R3 bitstream contains GPL v3 code (`synth/r3/max10.vhd`), and",
        "the MEGA65 bitstreams LGPL v3 code (`synth/mega65/hdmi/`); their",
        "source is this tag.",
    ]
    return "\n".join(lines) + "\n"


def check_basic(tag: str) -> None:
    """BASIC's image for a card passes its checks, has the tag as its
    version, and has no flag "keep", which only the tools set."""
    try:
        image = basic_rom.read_image(BASIC)
        basic_rom.check(image)
    except (OSError, basic_rom.ImageError) as e:
        raise Failed("%s: %s" % (BASIC, e))
    if basic_rom.text(image) != tag or \
            image.get(basic_rom.H_VERSION) != basic_rom.version_number(tag):
        raise Failed("%s has the version %s, not %s" % (BASIC, basic_rom.text(image), tag))
    if image.get(basic_rom.H_FLAGS, 0) != basic_rom.FLAG_TWO:
        raise Failed("%s has the flags %d, not 2" % (BASIC, image[basic_rom.H_FLAGS]))


def check_downstream(bbs: Optional[str]) -> None:
    """The soak test of BASIC's TCP channels, and the tests of nice_bbs,
    a program that uses them hard, on the ROM of the tests (issue #244).
    They run before the bitstreams, which take the longest."""
    # ARGS= keeps release's own ARGS, which make passes down in
    # MAKEFLAGS, from the tests: nice_bbs's make test takes them as names
    run(["make", "tcpsoak", "ARGS="])
    if bbs is None:
        print("release: nice_bbs's tests skipped (--no-bbs)")
        return
    if not os.path.isfile(os.path.join(bbs, "Makefile")):
        raise Failed("no nice_bbs checkout at %s: give --bbs DIR, or --no-bbs to skip its tests"
                     % bbs)
    run(["make", "-C", bbs, "test", "NICEMON=" + REPO, "ARGS="])


def stage(tag: str, bbs: Optional[str]) -> tuple[Record, str, dict[str, Record], str]:
    nice = nice_tag(tag)
    check_tree()
    head = check_pushed()
    check_tag_free(tag)
    check_base(tag, nice)
    body = section(tag)
    check_names(tag)
    v = check_verified(tag, nice)
    check_ci(head)

    run(["make", "-C", "nice_cpu/emulator", "build"])
    run(["make", "examples"])
    run(["make", "rom", "VERSION=" + tag])
    run(["make", "build/rom_test.bin"])
    check_basic(tag)
    run(["make", "-C", "tls", "build/ssh.bin"])
    run([sys.executable, "tools/ssh_image.py", "check", SSH])
    run(["make", "-C", "demo", "VERSION=" + tag])
    check_downstream(bbs)
    # The three at once, as they share nothing (#175)
    results = parallel([board for board, _ in BOARDS], build)
    # The same options as the build, or make would build the bitstream again
    for board in COR_BOARDS:
        run(["make", "-C", os.path.join("synth", board), "cor", "NICE=pipeline",
             "FLOW=" + results[board]["flow"], "ROM=" + ROM, "COR_VERSION=" + tag])
    return v, head, results, body


def write_stage(tag: str, v: Record, head: str, results: dict[str, Record],
                body: str, tested: str = "r6") -> str:
    out = os.path.join(STAGE, tag)
    shutil.rmtree(out, ignore_errors=True)
    os.makedirs(out)
    files: list[str] = []
    for board, _ in BOARDS:
        name = "nicemon-%s-%s.bit" % (tag, board)
        shutil.copy(os.path.join(REPO, "synth", board, "build", "top.bit"), os.path.join(out, name))
        files.append(name)
    for board in COR_BOARDS:
        name = "nicemon-%s-%s.cor" % (tag, board)
        shutil.copy(os.path.join(REPO, "synth", board, "build", "NiceMonMEGA65-%s.cor" % board),
                    os.path.join(out, name))
        files.append(name)
    name = "BASIC-%s.ROM" % tag
    shutil.copy(BASIC, os.path.join(out, name))
    files.append(name)
    name = "SSH-%s.BIN" % tag
    shutil.copy(SSH, os.path.join(out, name))
    files.append(name)
    name = "rom_test-%s.bin" % tag
    shutil.copy(ROM_TEST, os.path.join(out, name))
    files.append(name)
    for path in (DEMO, WEATHER):
        shutil.copy(path, out)
        files.append(os.path.basename(path))
    zipped = shutil.make_archive(os.path.join(out, "examples-" + tag), "zip", EXAMPLES)
    files.append(os.path.basename(zipped))
    shutil.copy(os.path.join(REPO, VERIFIED), out)
    files.append(VERIFIED)
    with open(os.path.join(out, NOTES), "w") as f:
        f.write(notes(tag, v, results, body, tested))
    with open(os.path.join(out, STAMP), "w") as f:
        json.dump({"tag": tag, "repo_commit": head, "nice_cpu_tag": v["nice_cpu_tag"],
                   "nice_cpu_commit": v["nice_cpu_commit"], "files": files}, f, indent=2)
        f.write("\n")
    return out


def publish(tag: str) -> None:
    nice_tag(tag)
    out = os.path.join(STAGE, tag)
    try:
        with open(os.path.join(out, STAMP)) as f:
            s: Record = json.load(f)
    except OSError:
        raise Failed("nothing is staged in %s; run tools/release.py %s first" % (out, tag))
    check_tree()
    head = check_pushed()
    if head != s["repo_commit"]:
        raise Failed("HEAD is %s, but %s was built from %s; stage it again"
                     % (head[:7], tag, s["repo_commit"][:7]))
    check_tag_free(tag)
    msg = "%s: NiceMonMEGA65 with nice_cpu %s (%s)" % (tag, s["nice_cpu_tag"], s["nice_cpu_commit"][:7])
    run(["git", "tag", "-a", tag, "-m", msg])
    run(["git", "push", "origin", "refs/tags/" + tag])
    run(["gh", "release", "create", tag, "--verify-tag", "--title", tag,
         "--notes-file", os.path.join(out, NOTES)]
        + [os.path.join(out, name) for name in s["files"]])


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("tag", help="the tag, such as V1.0, or V1.0.1 to keep nice_cpu at V1.0")
    ap.add_argument("--board", choices=COR_BOARDS, default="r6",
                    help="the MEGA65 that make hwtest tests, r6 by default")
    ap.add_argument("--port", metavar="DEVICE", help="the MEGA65's serial port, such as /dev/ttyUSB1, "
                    "passed to make hwtest; needed unless --publish")
    ap.add_argument("--eth", metavar="IP", help="also test the MEGA65's Ethernet station, "
                    "with the IP address IP on this computer's network")
    ap.add_argument("--bbs", metavar="DIR", default=os.path.join(os.path.dirname(REPO), "nice_bbs"),
                    help="the checkout of nice_bbs, whose make test runs on the ROM of the tests, "
                    "../nice_bbs by default")
    ap.add_argument("--no-bbs", action="store_true", help="skip nice_bbs's tests")
    ap.add_argument("--publish", action="store_true",
                    help="tag, push, and create the GitHub Release from what is staged")
    args = ap.parse_args()
    if not args.publish and not args.port:
        ap.error("--port is needed to test the MEGA65, unless --publish")
    tag = args.tag

    try:
        if args.publish:
            publish(tag)
            print("release: %s is published" % tag)
            return
        v, head, results, body = stage(tag, None if args.no_bbs else os.path.abspath(args.bbs))
        # ARGS= keeps release's own ARGS, such as --board r3, from make hwtest
        run(["make", "hwtest", "BIT=synth/%s/build/top.bit" % args.board, "PORT=" + args.port,
             "ARGS="]
            + (["ETH=" + args.eth] if args.eth else []))
        out = write_stage(tag, v, head, results, body, args.board)
    except Failed as e:
        sys.exit("release: %s" % e)
    print("release: %s is staged in %s" % (tag, os.path.relpath(out, REPO)))
    print("Look at %s, then run make release TAG=%s ARGS=--publish" % (NOTES, tag))


if __name__ == "__main__":
    main()
