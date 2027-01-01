# Releasing NiceMonMEGA65

A release of this repository follows a release of nice_cpu. When nice_cpu
has a new tag, such as `V1.0`, this repository gets a tag `V1.0` too, and
a GitHub Release with the bitstreams. A nice_cpu tag that misses timing
on the MEGA65 gets no release here.

## Version names

nice_cpu's releases are named `Vmajor.minor`: `V1.0`, `V1.1`, and so on
(nice_cpu's `release/RELEASE.md`, "Version names"). The tags here follow:

- Every nice_cpu release gets a release here with the same name, which
  moves the `nice_cpu` submodule to the tag.
- A release here that leaves the submodule alone adds a third number:
  `V1.0.1`, `V1.0.2`, and so on.
- So the first two numbers of a tag here always name the nice_cpu tag it
  pins.
- The submodule pins only nice_cpu tags, never a commit between them. If
  a fix is needed from nice_cpu, nice_cpu releases first.

| NiceMonMEGA65 | `nice_cpu` | What it is |
|---|---|---|
| `V1.0` | `V1.0` | the submodule moved to `V1.0` |
| `V1.0.1` | `V1.0` | a change here only |
| `V1.0.2` | `V1.0` | another one |
| `V1.1` | `V1.1` | the submodule moved to `V1.1` |

The release candidates `RC02` and `RC04` to `RC06` came before `V1.0`,
and keep their names.

## What a release has

- An annotated tag `V1.0`: `V1.0: NiceMonMEGA65 with nice_cpu V1.0 (abc1234)`.
- A GitHub Release `V1.0` with these files:
  - `nicemon-V1.0-r6.bit`, `nicemon-V1.0-r3.bit`, and
    `nicemon-V1.0-nexys4ddr.bit`, the bitstreams, all with the monitor
    of `monitor/` in the ROM, which shows the tag in its banner.
  - `nicemon-V1.0-r3.cor` and `nicemon-V1.0-r6.cor`, the MEGA65 core
    files for MEGAFLASH, with the version `V1.0`, and the same ROM.
  - `BASIC-V1.0.ROM`, BASIC's image alone, as a file for a card: in
    the folder `NICE`, a MEGA65 with a core of `V4.1.1` or later
    loads it at power-up, in place of its own BASIC
    ([BASIC_ROM.md](BASIC_ROM.md)). An older core refuses it, as
    it cannot load the file's second part, the compiler, and runs its
    own BASIC.
    Its version is the tag, and it has no flag "keep".
  - `SSH-V1.0.BIN`, the SSH client for the Nexys4DDR, `tls/build/ssh.bin`,
    which its BASIC loads from the card as `SSH.BIN`
    ([basic/README.md](../basic/README.md#calling-a-host)). It works with
    the core of the same release.
  - `rom_test-V1.0.bin`, the ROM of the tests, `build/rom_test.bin`,
    on which other repositories test their programs in `niceemu`
    ([PROGRAMMING.md](PROGRAMMING.md#programs-under-the-monitor)). Its version is
    `V9.9` in every release, so only its name has the tag. It is not
    for a board.
  - `demo.bin`, the demo of `demo/`, a program under the monitor,
    with the tag in its title bar.
  - `weather.bin`, the weather display of `examples_c/`, a program
    under the monitor ([examples_c/README.md](../examples_c/README.md)).
  - `examples-V1.0.zip`, the examples as `make examples` gathers them
    in `build/examples/`: the C examples and the examples in assembly
    as `.bin` files, `ssh.bin` again, and the BASIC programs as `.bas`
    files, among them
    `sieve.bas` with its routine of machine code, `sieve.bin`, and the
    weather display in BASIC, `weather.bas`
    ([examples_c/README.md](../examples_c/README.md),
    [examples_nasm/README.md](../examples_nasm/README.md), and
    [examples_basic/README.md](../examples_basic/README.md)).
  - `verified.json`, the timing record of the MEGA65 R6 and the
    Nexys4DDR from `make bump`.
- The release notes: the tag's section of
  [RELEASE_NOTES.md](RELEASE_NOTES.md), with its relative links as
  links to the files at the tag, then the nice_cpu commit, each
  board's clock, flow, and WNS, the Vivado version, and the files.

## What you need

- Vivado 2025.1 (see [synth/](../synth/README.md)), for the three
  bitstreams.
- `coretool` of [mega65-tools](https://github.com/MEGA65/mega65-tools)
  on the PATH, for the core files.
- [openFPGALoader](https://github.com/trabucayre/openFPGALoader), and a
  MEGA65 R6 or R3 on its USB cable, for `make hwtest`.
- `gh`, GitHub's command line tool, logged in to an account that may
  push to this repository and create its releases.
- What `make test` and `make examples` need (see
  [CONTRIBUTING.md](../CONTRIBUTING.md)).
- For the test of the Ethernet station, the MEGA65's Ethernet port on this
  computer's network, and a free IP address there.
- A checkout of [nice_bbs](https://github.com/MJoergen/nice_bbs) beside
  this one, `../nice_bbs`, whose tests run on the release's ROM, with
  what they need (its README says what).

## What must pass

- The working tree is clean, on `main`, and pushed: `HEAD` is
  `origin/main`.
- The tag is free, here and on `origin`.

- CI is green for the commit on `main` that gets the tag.
- `verified.json` is for the nice_cpu tag, the first two numbers of the
  tag, and says met.
- The submodule is at that nice_cpu tag.
- A point release, such as `V1.0.1`, needs the release `V1.0` here to
  exist first.
- `RELEASE_NOTES.md` has a section for the tag, whose heading has the
  date: `## V1.0 (2026-10-28)`.
- The notes name the oldest core that takes this release's BASIC file,
  `BASIC_CORE` of `tools/release.py`. That is this release when the
  interface of BASIC's header changed
  ([BASIC_ROM.md](BASIC_ROM.md)): the layout of the monitor's RAM, or
  the number of the dispatch table's entries. So `BASIC_IFACE` there
  must be the interface of the sources, and a release with another sets
  both, and names the core above, under "What a release has", and in the
  README's "A new BASIC".
  A change of the file's own form, as the second part of `V4.1.1`, does
  not show in the interface, so then `BASIC_CORE` is set by hand.
- SSH's version line, `sv_vs` of `tls/ssh_common.nasm`, names the tag,
  `SSH-2.0-NiceMon_V1.0 NICE-FPGA`. It is typed there, as the TLS image
  has no version text of the build, with its length, `SV_VSLEN`. With
  its CR LF it must have a multiple of 4 bytes, which the comment
  `NICE-FPGA` after a space fills for a tag of two numbers; a tag of
  three, `SSH-2.0-NiceMon_V1.0.1`, has none. `SERVER_VERSION` of
  `tools/lib/sshpeer.py` and [SSH.md](SSH.md) name it too.
- `make tcpsoak` passes, and nice_bbs's `make test`, on the ROM of the
  tests. nice_bbs uses BASIC's TCP channels and its heap harder than
  this repository's tests do, and found #237, #239, and #243.
- All three bitstreams meet timing.
- `make hwtest` passes on a MEGA65 R6, or an R3, with its Ethernet station when
  `--eth` is given.

## The steps

1. Bump nice_cpu, and push:

       make bump TAG=V1.0 ARGS=--push

   It builds the R6 and the Nexys4DDR at once, each with its output in
   `build/logs/`, and writes a badge for each. If
   a badge is red (timing missed), stop. The red badge is still pushed,
   as the honest result, but no release is made.

   The bump runs `make test` with nice_cpu at the tag. A tag that needs
   a change here fails it, such as one with a new font, whose
   `check-font` fails until `font/gen_font_pkg.py` has made
   `src/video/font_pkg.vhd` again, and the bump puts the submodule back.
   Then move the submodule to the tag by hand, make the change, and
   commit the two together. `make bump` then finds the submodule at the
   tag, and commits only the record of the timing.

2. Write the tag's section of `RELEASE_NOTES.md`: what a user of the
   bitstreams, the boards, or the tools can see changed since the release
   before, with upgrade notes first. Add the date to its heading, such
   as `## V1.0 (2026-10-28)`. Draw the
   README's pictures, `doc/images/basic.png` and `debugger.png`, on
   the R6 again with the tag, as the docstring of
   `tools/screenshot.py` says. Commit and push.

3. Wait for CI to pass on the pushed commit.

4. Connect a MEGA65 R6, with its Ethernet port on the network, then
   build, test, and stage the release:

       make release TAG=V1.0 PORT=/dev/ttyUSB1 ARGS="--eth 192.168.1.65"

   With an R3 on the cable instead, add `--board r3` to `ARGS`, and
   the R3's bitstream is the one tested.

   This changes nothing in git. It checks the conditions above, builds
   the examples, and runs `make tcpsoak` and nice_bbs's `make test`,
   which take about 5 minutes. `--bbs DIR` in `ARGS` names another
   checkout of nice_bbs, and `--no-bbs` skips its tests, for a release
   whose ROM it cannot run yet, which its notes should then say. Then
   it builds the three bitstreams from nothing, each with the
   directives for timing, `FLOW=timing`, as the boards' Makefiles have
   it. The three build at once, each with its output in a log of its
   own, `build/logs/r6.log`, `r3.log`, and `nexys4ddr.log`. A Vivado
   crash is built once more. A board that fails, or misses timing,
   ends the others' builds and stops the release, which names the
   board and its log. Then it makes
   the two core files with `coretool`, runs `make hwtest` on the R6, with
   `ETH=` when `--eth` is given, and puts the files in
   `build/release/V1.0/`, with
   `release.json`, which records the tag, the commit, and the files that
   step 6 publishes. It takes as long as the slowest of the three builds, a little
   longer than that board alone, as they share the cores. `make clean`
   deletes `build/release/`, so do not run it between steps 4 and 6.

   Then check by hand what hwtest does not, as it writes nothing to
   a card: `nicemon.py sd mkdir` on a card with FAT32 and no folder `NICE`
   (issue #147). With such a card in a slot of the R6 (the
   bitstream that step 4 left on it):

       make sdcard CMD=mkdir PORT=/dev/ttyUSB1 ARGS="--slot 1"

   It must make the folder, and a second `mkdir` must say that it is
   there already. Then a `put` to the folder, and BASIC's `DIR 1` on the
   board must show `DEMO.BIN`:

       make sdcard CMD="put demo/build/demo.bin" PORT=/dev/ttyUSB1 ARGS="--slot 1"

5. Look at `build/release/V1.0/notes.md`. A change to the section goes
   into `RELEASE_NOTES.md`, which means a new commit, so steps 3 and 4 again.
   Only a note for this release alone, such as a known problem of the
   build, goes into `notes.md` itself.

6. Publish:

       make release TAG=V1.0 ARGS=--publish

   This builds nothing. It reads `release.json`, checks that `main` has
   not moved since step 4,
   makes the tag, pushes it, and creates the GitHub Release from the staged
   files. If `main` has moved, do step 4 again.

## A release that keeps the submodule

A change here alone, after the release `V1.0`, is released as `V1.0.1`:
steps 2 to 6 with `TAG=V1.0.1`, without a bump. It builds and checks the
three bitstreams as a bump's release does, for a change here can cost
timing.
`verified.json` and the badge stay as the bump left them, for they are
the claim of nice_cpu's tag; the release notes give this build's timing.
The core files have the version `V1.0.1`, which MEGAFLASH shows.

## When something goes wrong

- A failed check in step 4 changes nothing. Fix the cause, and run step 4
  again.
- The ROM can cost a board the margin of the bump's build. If a board
  misses timing in step 4, there is no release: the fix belongs in
  nice_cpu, and a new nice_cpu tag and bump follow.
- If step 6 fails after the tag is pushed, create the release by hand:

      gh release create V1.0 --verify-tag --title V1.0 \
         --notes-file build/release/V1.0/notes.md build/release/V1.0/*.bit \
         build/release/V1.0/*.cor build/release/V1.0/BASIC-V1.0.ROM \
         build/release/V1.0/SSH-V1.0.BIN \
         build/release/V1.0/rom_test-V1.0.bin build/release/V1.0/demo.bin \
         build/release/V1.0/weather.bin build/release/V1.0/examples-V1.0.zip \
         build/release/V1.0/verified.json

- A release with a bug is not deleted. The fix is a point release here,
  or, if it is in nice_cpu, the next nice_cpu tag, or the release notes
  say what is wrong.
