# Working on NiceMonMEGA65

This is for those who change this repository: the VHDL, the tools, the
tests, and the releases. Those who flash a core file and write programs
for it need only the [README](README.md).

## Getting started

Clone with the submodule:

    git clone --recurse-submodules https://github.com/MJoergen/NiceMonMEGA65.git

or, in an existing clone:

    git submodule update --init

`make` in the top directory lists the targets:

- `make test` runs the simulation tests, and the tests of the demo, the
  monitor, BASIC, and the TLS image in `niceemu`. These also check that
  the tables of
  the ROM's words in [monitor/INTERNALS.md](monitor/INTERNALS.md#the-roms-words),
  [basic/README.md](basic/README.md#its-words), and
  [tls/README.md](tls/README.md#its-words), and of the demo's in
  [demo/README.md](demo/README.md#its-words), match the build.
- `make romsize` writes those tables anew, after a change to the
  monitor, BASIC, the TLS image, or the demo changes their words.
- `make formal` runs the formal checks (see [The formal
  checks](#the-formal-checks)).
- `make lint` checks the VHDL style.
- `make typecheck` checks the Python tools and scripts with `mypy
  --strict`, as nice_cpu checks its own. `mypy.ini` lists the files.
- `make examples` builds the C examples of `examples_c/`, the
  examples in assembly of `examples_nasm/`, and the routines of
  `examples_basic/sieve.bas`, `sieve.nasm`, and of
  `examples_basic/mandelc.bas`, `mandelc.c`, and gathers them with the
  BASIC programs of `examples_basic/` and the SSH client for the
  Nexys4DDR, `tls/build/ssh.bin`, in `build/examples/`.
- `make demo` builds nice_cpu's demo with the board's text,
  `demo/build/demo.bin`, a program at `0x40000` under the monitor, which
  the release ships as a file of its own. BASIC's `LOAD "DEMO.BIN"`
  and `SYS 0x40000` run it.
- `make rom` builds the ROM, `build/rom.bin`, which joins the images
  of the monitor, BASIC, and TLS (`rom.mk`, #152), and which the boards'
  targets and the release put in the ROM of the bitstreams and core
  files. `FOLDER=NAME`
  puts its files in another folder of the SD card than `NICE`, which a
  board's target takes too (see
  [monitor/INTERNALS.md](monitor/INTERNALS.md#building-and-testing)).
- `make diagrams` renders the block diagrams of `src/README.md` and
  `src/eth/README.md` from the `.tex` files beside them (needs pdflatex
  and pdftoppm).
- `make r3`, `make r6`, and `make nexys4ddr` build the bitstreams, with
  the monitor in the ROM, which they build first. With `ROM=file.bin`, the
  core boots from the file instead, and with `ROM=` the bitstream has no
  ROM, and the core waits, held, for the link (see [Programs in the
  ROM](doc/PROGRAMMING.md#programs-in-the-rom)).
- `make r6 ROMPATCH=file.bin` puts another ROM into the last build's
  bitstream in about a minute, with no synthesis, placement, or routing,
  likewise for `r3`, `nexys4ddr`, and `cor`. It is for the builds between
  releases (see [A change of the ROM
  alone](synth/README.md#a-change-of-the-rom-alone)).
- `make cor` builds the MEGA65 core files for MEGAFLASH (see
  [synth/README.md](synth/README.md)).
- `make load FILE=prog.bin` loads a program into the board and starts it.
- `make run FILE=prog.bin` runs one as `niceemu` runs it (see [Comparing
  with the emulator](tools/README.md#comparing-with-the-emulator)).
- `make mon` opens an interactive shell on the link (see [Using the
  interactive shell](README.md#using-the-interactive-shell)).
- `make view` shows the board's screen in a web browser, and types on
  the board from there (see
  [nicemon.py view](tools/README.md#nicemonpy-view)).
- `make sdcard CMD=ls` lists, copies, writes, and deletes the files of
  the board's SD card over the link, and `make sdnbd` serves the card
  as a disk for a mount on Linux (see
  [nicemon.py sd](tools/README.md#nicemonpy-sd) and
  [nicemon.py nbd](tools/README.md#nicemonpy-nbd)).
- `make tftpd` serves the files of `build/examples`, or of `TFTP_DIR=`,
  to BASIC's `LOAD` and `DIR`, and with `ARGS=--write` takes those of
  its `SAVE` and `BSAVE` (see
  [monitor/README.md](monitor/README.md#the-network)).
- `make hwtest` tests the board (see [Testing the
  board](#testing-the-board)).
- `make flash` writes a bitstream into the Nexys4DDR's flash, or with
  `COR=` and `SLOT=` a core file into a slot of the MEGA65's, from which
  the board then starts (see [synth/README.md](synth/README.md)).
- `make bump TAG=V1.0` moves nice_cpu to a tag and records the timing
  of the MEGA65 and the Nexys4DDR (see [The timing badges](#the-timing-badges)).
- `make release TAG=V1.0` builds, tests, and stages a release, which
  `ARGS=--publish` then publishes, and
  `TAG=V1.0.1` one that keeps nice_cpu at `V1.0` (see
  [RELEASE.md](doc/RELEASE.md)).
- `make linktest` checks the tools on `niceemu --link`, without a board
  (see [The tools and niceemu](#the-tools-and-niceemu)).
- `make tftptest` checks `tools/nicemon.py tftpd`, and BASIC's TFTP
  against it, without a board (see [The tools and
  niceemu](#the-tools-and-niceemu)).
- `make tcptest` checks the monitor's TCP, and its timers, without a
  board (see [The tools and niceemu](#the-tools-and-niceemu)).
- `make httptest` checks the monitor's HTTP client, without a board (see
  [The tools and niceemu](#the-tools-and-niceemu)).
- `make tlstest` checks the ROM's TLS client, and BASIC's TLS, without a
  board (see [The tools and niceemu](#the-tools-and-niceemu)).
- `make sshtest` checks the ROM's SSH server and client, without a
  board. It needs OpenSSH's `ssh`, `sshd`, and `ssh-keygen` (see [The
  tools and niceemu](#the-tools-and-niceemu)).
- `make tcpsoak` runs 2000 connections against BASIC's TCP channels in
  `niceemu`, with up to four at once, and checks the channels' rules
  and the heap's, without a board (see
  [basic/README.md](basic/README.md#testing)).
- `make weathertest` checks the weather display, `examples_c/weather.c`,
  on the host and in `niceemu`, and its BASIC version,
  `examples_basic/weather.bas`, and runs the tests of `examples_basic/`
  and `examples_nasm/` in `niceemu`, without a board (see
  [The examples](#the-examples)).
- `make screenshottest` checks `tools/screenshot.py` against `niceemu
  --snap`, without a board (see [The tools and
  niceemu](#the-tools-and-niceemu)).
- `make viewtest` checks `tools/nicemon.py view` and the drawing of its
  page, without a board. The drawing needs Node.js (see [The tools and
  niceemu](#the-tools-and-niceemu)).
- `make sdtest` checks `tools/nicemon.py sd` and `tools/nicemon.py nbd` on
  `niceemu --link` with images of a card, without a board (see [The
  tools and niceemu](#the-tools-and-niceemu)).
- `make ecma55` runs the ECMA-55 conformance suite on BASIC in
  `niceemu`, and compares each program's outcome with
  `basic/test/ecma55.expected`. It fetches bas55's programs the first
  time, so CI does not run it (see
  [basic/README.md](basic/README.md#testing)).
- `make cosim` runs the system in GHDL for the tools, and `make cosimtest`
  checks the tools and the RTL on it, without a board (see [The simulated
  board](#the-simulated-board)).
- `make clean` removes the build output of the simulations, the formal
  checks, the ROM's three images, the demo, the examples, and the
  boards. BASIC's holds the ECMA-55 suite, which `make ecma55` then
  fetches again.

`make load`, `make run`, and `make mon` use the board's Ethernet port
with `ETH=192.168.1.65`, or the serial device with `PORT=/dev/ttyUSB1`,
and need one of the two, unless `ARGS=` picks the line, as below. They
pass `ARGS=` on to the tool, for example `ARGS=--hold` or
`ARGS="--input in.txt --dump 0:10 --screen --timeout 5"`.
`ARGS="--tcp 4000"` drives `niceemu --link 4000` instead of the board, and
`ARGS="--cosim 4000"` the simulated system of `make cosim COSIM_PORT=4000`.
The bitstream targets take `FLOW=default` or `FLOW=timing`, the directives
of Vivado's steps; every board's Makefile sets `FLOW=timing` (see
[synth/](synth/README.md)). `make hwtest` rebuilds
`niceemu` first, if its sources have changed.

`make test` and the boards' targets use nice_cpu's pipelined core. Add
`NICE=multi` to use its multi-cycle core instead (`NICE=pipeline` is the
default). The simulation of each core is built in `sim/build/pipeline` or
`sim/build/multi`, and both cores run the same tests. The bitstream goes to
`top.bit` in either case, so build one core at a time. The system clock is
set for the pipelined core, so the multi-cycle core has room to spare.

The rules that every change follows are in [CLAUDE.md](CLAUDE.md), under
"Rules and pitfalls", with those of one folder in
[.claude/rules/](.claude/rules/), and the VHDL style is in
[CODING_STYLE.md](doc/CODING_STYLE.md). For the boards' builds, see
[synth/](synth/README.md).

## Contents

| Path | What it is |
|---|---|
| [nice_cpu/](https://github.com/MJoergen/nice_cpu) | The NICE CPU, its assembler, its emulator, and `nicewasm`, a [translator](https://github.com/MJoergen/nice_cpu/tree/main/translator) from WebAssembly to NICE assembly, as a git submodule. |
| [src/](src/) | The synthesizable VHDL, shared by the boards (see [What is in src/](#what-is-in-src)). |
| [src/core/](src/core/) | `nice_core_pipeline.vhd` and `nice_core_multi.vhd`, the two architectures of `nice_core`. `src/nice_core.vhd` is the entity that wraps whichever of nice_cpu's cores `core.mk` selects with `NICE=pipeline` (the default) or `NICE=multi`. |
| [src/video/](src/video/) | The text display: `text.vhd` shows the screen at `0xFFFF0000` as 80×32 characters on a video output, with a cursor and a display offset for scrolling. `pix.vhd` and `video_pkg.vhd` are from [MandelbrotMEGA65](https://github.com/MJoergen/MandelbrotMEGA65). `scr_ram.vhd` is the screen's dual-clock memory. `font.vhd` holds the fonts at `0xFFFE0000`–`3FFF`, the font RAM (`font_ram.vhd`) and the character ROM (`font_rom.vhd`), each a memory of two clocks. On the MEGA65, `vid_mem.vhd` is the block for video at `0xFFFD0000`–`7FFF`, the bitmap mode's palette and the sprites' memories, and the last 8192 words of the high-resolution mode's picture, at `0xFFFF8000`–`9FFF`, each a `vid_ram.vhd`, and `sprite.vhd` draws the sprites. `font_pkg.vhd` is the [Spleen](https://github.com/fcambus/spleen) 16×32 font of the ROM, with blocks and arrows at `0x80`–`0x99`, made by `font/gen_font_pkg.py` from niceemu's font, which `make -C sim check-font` checks. |
| [font/](font/) | The script that makes `src/video/font_pkg.vhd` from niceemu's font, `nice_cpu/emulator/src/font.zig`, and Spleen's license (BSD 2-Clause). |
| [sim/](sim/) | The GHDL testbenches. `text_synth.vhd` is the wrapper with which GHDL checks that the display synthesizes. |
| [formal/](formal/) | The formal checks, for SymbiYosys. |
| [synth/](synth/README.md) | The Vivado builds for the MEGA65 R3 and R6 boards, and the Nexys4DDR. |
| [monitor/](monitor/README.md) | The monitor, the ROM's image at `0x0000`, in NICE assembly: a hardware abstraction layer for programs at `0x40000`, called through a dispatch table, the file of routines that programs join, the stubs and the header for programs, and its tests in `niceemu`. Its README has the decisions, [INTERNALS.md](monitor/INTERNALS.md) the routines with no entries, FAT32, the ROM's words, and the build and the tests. |
| [basic/](basic/README.md) | BASIC, the ROM's image at `0x2800`, in NICE assembly, on the monitor's entries alone: its statements, its tests in `niceemu`, and its README, with the statements, the build, the tests, and its words, and [INTERNALS.md](basic/INTERNALS.md), with the lines, the tokens, and the variables in memory. |
| [tls/](tls/README.md) | The TLS image, the ROM's image at `0x8000` on the MEGA65 alone, in NICE assembly: the TLS 1.3 client, the SSH server and client, and the pieces that they are built of, with the anchors, `SSH.BIN` for the Nexys4DDR, and its tests in `niceemu`. Its README has the pieces, the build, the tests, and its words. `rom.mk`, at the top, joins the three images into the ROM, `build/rom.bin`. |
| [demo/](demo/README.md) | The demo, `demo.bin`, a program under the monitor that the release ships as a file of its own: nice_cpu's demo (`nice_cpu/demo`), whose function keys switch between a welcome screen that turns into a typewriter, the key codes, the characters and colors, the counters, a game, and the board, a self-test and the network station's addresses. Here are the board's text, `text.nasm`, and the test under the monitor. |
| [examples_c/](examples_c/README.md) | Example C programs, with the weather display, `weather.c`, its test on the host, and the Makefile that builds them, nice_cpu's benchmark among them. |
| [examples_nasm/](examples_nasm/README.md) | Example programs in NICE assembly, the tests of the sound by ear, `sound.nasm` and `hightone.nasm`, with the Makefile that assembles and tests them. |
| [examples_basic/](examples_basic/README.md) | Example BASIC programs, `sieve.bas`, with its routine of machine code, `sieve.nasm`, the example of BASIC with assembly, `weather.bas`, `chess.bas`, `connect4.bas`, `gomoku.bas`, `hex.bas`, `twinkle.bas`, `tunes.bas`, `mandelbrot.bas`, `mandelc.bas`, with its routine in C, `mandelc.c`, `tennis.bas`, `maze.bas`, and `billiard.bas`, with the Makefile that assembles `sieve.nasm`, builds `mandelc.c`, and tests them in `niceemu`. |
| [tools/](tools/) | The commands, and in `lib/` the modules that are not commands, which [tools/lib/README.md](tools/lib/README.md) lists (issue #166): `lib/boardlink.py`, the debug link of nice_cpu's `debugger/nicelink.py`, over the board's UART or TCP to `niceemu --link`, with the board's Ethernet port and the simulated system of `make cosim`, `lib/cli.py`, the messages and exit codes that they share, and the tools that use it, which `nicemon.py` runs as its subcommands, with one name and the options after the subcommand (issue #156): `lib/load.py`, `nicemon.py load`, which loads a program into the MEGA65 or Nexys4DDR, `lib/run.py`, `nicemon.py run`, which runs a program on the board as `niceemu` runs it, `lib/mon.py`, `nicemon.py mon`, an interactive shell on the link, nice_cpu's `nicedbg.py` with the board's links, `lib/view.py`, `nicemon.py view`, which shows the board's screen in a web browser, with its page in `view/`, `lib/websock.py`, its WebSocket, and `lib/screen.py`, the reads of the screen, which `screenshot.py` shares, `lib/sdcard.py`, `nicemon.py sd`, which lists the files of the board's SD card, copies them to and from the host, deletes them, makes folders, deletes empty ones, and formats a card, `lib/sdnbd.py`, `nicemon.py nbd`, which serves the card as a block device for a mount on the host, `hwtest.py`, which tests the system on the board, `lib/flash.py`, `nicemon.py flash`, which writes the Nexys4DDR's flash or a slot of the MEGA65's, with `lib/jtag.py`, which finds the JTAG cable of the board's UART and checks the board, for `hwtest.py` too, and `lib/spiflash.py`, which clears the protection of the sectors of the MEGA65's flash, `bump.py`, which records the timing of the MEGA65 and the Nexys4DDR for a nice_cpu tag, `release.py`, which builds and publishes a release, `linktest.py`, which checks `nicemon.py run` and `mon` on `niceemu --link`, `lib/tftpd.py`, `nicemon.py tftpd`, a TFTP server for BASIC's `LOAD` and `DIR`, with listings, and with `--write` for its `SAVE` and `BSAVE`, `tftptest.py`, which checks it, `tcptest.py`, which checks the monitor's TCP against `lib/tcppeer.py`, a scripted peer, `httptest.py`, which checks the monitor's HTTP client, `tlstest.py`, which checks the TLS client against `lib/tlspeer.py`, TLS servers on it, `sshtest.py`, which checks the SSH server against `lib/sshpeer.py`, SSH clients and hosts on it, and OpenSSH's `ssh`, `sshcltest.py`, which checks the SSH client against its hosts and OpenSSH's `sshd`, `ssh_image.py`, which adds the checksum to `SSH.BIN`, `weathertest.py`, which checks the weather display, in C and in BASIC, against it, `sdtest.py`, which checks `lib/sdcard.py` and `lib/sdnbd.py`, `cosimtest.py`, which checks `nicemon.py run` on the simulated system, `romsize.py`, which measures the ROM's words and the demo's for the tables of `monitor/INTERNALS.md`, `basic/README.md`, `tls/README.md`, and `demo/README.md`, `basic_rom.py`, which fills in and checks the header of BASIC's image, for the ROM and for a card's file, `basic_help.py`, which encodes the lines of BASIC's `HELP`, `ram_map.py`, which checks the tables of the monitor's RAM and BASIC's in their `INTERNALS.md` against the sources, `screenshot.py`, which draws a program's screen in `niceemu`, or a board's over the link, as a PNG picture, `screenshottest.py`, which checks it against `niceemu --snap`, `viewtest.py`, which checks `nicemon.py view`, with `viewtest.nasm` and `viewdraw.mjs`, and `noise.py`, which records the raw samples of the board's source of noise with `noise.nasm`, and estimates their min-entropy. |
| [README.md](README.md) | For those who use the core files and write programs for them: on its own, over Ethernet, and over the serial port. |
| [SYSTEM.md](doc/SYSTEM.md) | The system that programs and the link see: the address map, the screen and the font, the keyboard, the Nexys4DDR's devices, the Ethernet station, the SD card slots, and the I2C bus with the MEGA65's real-time clock. |
| [DEBUG_LINK.md](doc/DEBUG_LINK.md) | The debug link: its words, how a host loads, pauses, steps, and stops a program, its version, the control register, the UART's baud rate, and the link over TCP. |
| [EMULATOR.md](doc/EMULATOR.md) | The table of the known differences from the emulator. |
| [PROGRAMMING.md](doc/PROGRAMMING.md) | How to write and build programs, in NICE assembly and in C, and how they use the screen, the keyboard, the monitor, and the ROM. |
| [VIEW.md](doc/VIEW.md) | The design note of `nicemon.py view`, the board's screen in a web browser: its decisions, its messages, and its stages. |
| [DEBUGGER.md](doc/DEBUGGER.md) | The design note of the on-board debugger: its stages, its tests, and its decisions. |
| [SDCARD.md](doc/SDCARD.md) | The design of the storage on the SD cards, from the controller to the files and BASIC, with its issues. |
| [BASIC_SURVEY.md](doc/BASIC_SURVEY.md) | The survey of the BASIC dialects behind the interpreter in the ROM. |
| [BASIC.md](doc/BASIC.md) | The design note of the BASIC interpreter in the ROM: its decisions, its internals, the room in the ROM, and its ten stages, which are all written. |
| [BASIC_ROM.md](doc/BASIC_ROM.md) | The design of BASIC's image from a card's `BASIC*.ROM`, which replaces BASIC's part of the ROM at the first cold start. |
| [TLS.md](doc/TLS.md) | The design of HTTPS, the TLS 1.3 client in the ROM's third image: its decisions, its pieces, and its stages. |
| [HTTP.md](doc/HTTP.md) | The design of the monitor's HTTP client, with redirects, chunks, and a session block. |
| [SSH.md](doc/SSH.md) | The design of the SSH server and the SSH client, on the TLS image's pieces: their decisions and their stages. |
| [CODING_STYLE.md](doc/CODING_STYLE.md) | The style of the VHDL, which `make lint` checks as far as vsg can. |
| [RELEASE_NOTES.md](doc/RELEASE_NOTES.md) | The releases, newest first, with what changed in each. [RELEASE.md](doc/RELEASE.md) is how to make one. |
| [core.mk](core.mk) | Picks the source files of the core, from `NICE`, for the Makefiles of `sim/` and `synth/`. |
| [.claude/rules/](.claude/rules/) | Notes for Claude Code on the work in a folder, each with the folder's files and its pitfalls, which Claude Code reads when it opens a file there: `src.md` for `src/`, `sim/`, and `formal/`, `synth.md` for the Vivado builds, with where Vivado is, how to build, and what to check after a build, `tools.md` for `tools/` and the debug link, `rom.md` for `monitor/`, `basic/`, and `tls/`, and `programs.md` for the demo and the examples. |
| [vsg.yml](vsg.yml) | The configuration of `make lint`, which checks the VHDL against [CODING_STYLE.md](doc/CODING_STYLE.md). |
| [mypy.ini](mypy.ini) | The configuration of `make typecheck`, `mypy --strict` on the Python files that it lists: `tools/`, `font/`, `sim/gen_decode.py`, `tls/x509.py`, `tls/roots.py`, and scripts of `examples_basic/`, `monitor/test/`, `basic/test/`, and `tls/test/`. |
| [CLAUDE.md](CLAUDE.md) | Instructions for Claude Code: the documents, the commands, a map of the folders, and the rules of every change. |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | The CI: `make -C sim test` and `make cosimtest` on both cores, with niceemu built for its step counts, `make examples`, the tests of the demo, the monitor, BASIC, and the TLS image, `make linktest`, `make tftptest`, `make tcptest`, `make httptest`, `make tlstest`, `make sshtest`, `make tcpsoak`, `make weathertest`, `make sdtest`, `make screenshottest`, `make viewtest`, `make formal`, `make lint`, and `make typecheck`. It cannot run `make hwtest` or build a bitstream. |

### What is in src/

- `nicemon.vhd` is the system: the NICE core, the memory, the UART, the
  core's input FIFO, nice_cpu's devices, the screen's and the board's
  registers, and the debug link.
- `mem.vhd`, with `ram.vhd` and `rom.vhd`, is the memory.
- `rx_fifo.vhd` is the core's input FIFO.
- `devices.vhd` has nice_cpu's devices at `0xFFFFFF20`–`7F`, its
  floating-point unit, the FPU, at `0xFFFFFF88`–`8F`, its sound at
  `0xFFFFFF08`–`0F`, with `snd/snd_mix.vhd`, which sums the synthesizer's
  samples and the player's, and the SD card
  controller, the network station, and the port for Ethernet frames at
  `0xFFFFFFA0`–`CF`.
- `bus_pkg.vhd` has `gate()`, with which `devices.vhd` and `nicemon.vhd`
  pick their read data.
- `scr_regs.vhd` has the screen's registers at `0xFFFFFF80`–`87`.
- `board_io.vhd` has the board's registers at `0xFFFFFF90`–`9F`, and
  `uart_pkg.vhd` the UART's baud rates, which it shares with the
  debugger's settings page. `i2c.vhd` is the I2C master at
  `0xFFFFFF97`–`9C` in it, which does a whole transaction of up to 16
  bytes with a chip on the board's I2C bus.
- `sd/sd.vhd` is the SD card controller at `0xFFFFFFA0`–`AF`: nice_cpu's
  `sd_regs.vhd` with the boards' slots, `sd/sd_spi.vhd`, the engine in
  SPI mode, and `sd/sd_spi_byte.vhd`, its byte shifter.
- `eth/eth.vhd` is the Ethernet station. `eth/rmii_rx.vhd` receives the
  PHY's frames, `eth/rx_fcs.vhd` checks their frame check sequence, and
  `eth/eth_rx_fifo.vhd` takes the good ones to the system clock.
  `eth/eth_arp.vhd` filters them by their MAC address and answers ARP
  requests, `eth/eth_icmp.vhd` answers pings, `eth/eth_tcp.vhd` serves
  the debug link on a TCP port, with `eth/eth_tcp_rx.vhd` parsing its
  segments, `eth/eth_tcp_pick.vhd` choosing the ones to send and
  `eth/eth_tcp_tx.vhd` sending them, `eth/eth_tcp_buf.vhd` keeping the
  bytes of the link, and `eth/eth_tcp_timer.vhd` timing the
  retransmissions, `eth/eth_frames.vhd` passes the other frames to the
  port for Ethernet frames and sends the port's, `eth/eth_arb.vhd`
  merges the frames to send a whole frame at a time, `eth/eth_tx_fifo.vhd` takes them back to the PHY's
  clock, and `eth/rmii_tx.vhd` sends them. The FIFOs and the TCP server keep their bytes in
  `eth/eth_ram.vhd`, and `eth/eth_pkg.vhd` has the CRC, the Gray code,
  and the checksum sum.
- The debug link is nice_cpu's `hdl/src/debug_link.vhd`.
- `uart_serdes.vhd` is copied from
  [cmod-s7](https://github.com/MJoergen/cmod-s7), with fixes to its
  receiver, and break detection.
- `kbd_m65.vhd` drives the MEGA65 keyboard, and `kbd_m65_ascii.vhd` turns
  its keys into ASCII.
- `kbd_ps2.vhd` receives the PS/2 keyboard of the Nexys4DDR, and
  `kbd_ps2_ascii.vhd` turns its scan codes into ASCII.
- `kbd_m65_keys.vhd` and `kbd_ps2_keys.vhd` keep the keys held down,
  a bit for each USB HID ID, which the system shows at `0xFFFC0000`.
- `seg7.vhd` scans the Nexys4DDR's seven-segment display, and
  `rgb_pwm.vhd` dims its RGB LEDs.
- `dbg/dbg.vhd` is the on-board debugger (doc/DEBUGGER.md), and
  `dbg/dbg_host.vhd` its adapter to the debug link's side port, which
  turns a request of a word or more into the port's single words, and
  gives the words read back one at a time. `dbg/dbg_decode.vhd` decodes
  the instruction of the strip's row 30, and `dbg/dbg_set.vhd` has the
  text and the parse of the settings page. `kbd_m65_toggle.vhd` and
  `kbd_ps2_toggle.vhd` detect the boards' toggle keys.
- `system.vhd` is what every board has: the system, the text display of
  its screen, and the UART's pins.

## Running the tests

You need GHDL (tested with 4.1.0) and Python 3, gcc for `make cosim`,
and `mkfs.fat` and mtools for the card of `tb_basload`. The tests of the
demo, the monitor, and BASIC need niceemu, `make -C nice_cpu/emulator
build`, which needs Zig. The monitor's tests need clang with the wasm32
target, lld, and llvm, as `make examples` does (see
[The examples](#the-examples)), and they and BASIC's need mtools,
`mkfs.fat`, and `sfdisk` for their cards. `make linktest`,
`make sdtest`, and `make weathertest` make cards with them too, and so
does `make -C tls test`, whose card of SSH's host keys needs
`ssh-keygen`. `make sshtest` needs OpenSSH's `ssh` and `sshd` too.
`make lint` needs vsg, 3.35.0 in CI, and `make typecheck` mypy.
`make httptest`, `make tlstest`, `make sshtest`, `make weathertest`,
and `make typecheck` need Python's `cryptography`.
`.github/workflows/ci.yml` installs them all.

    make -j test

It prints a `PASS` line for each testbench, and a `FAIL` line with the log
for one that fails. If one fails, run it alone with `make -C sim <name>`,
such as `make -C sim tb_kbd`. `make -j test` runs all the testbenches
side by side, in the time of `tb_text`, the longest, and then runs
the demo under the monitor, the monitor, BASIC, and the TLS image in
`niceemu`. The monitor's and BASIC's
tests run side by side too, and `make -C monitor test-NAME` or
`make -C basic test-NAME` runs one of
them ([basic/README.md](basic/README.md#testing)). `make
-C sim test` runs the testbenches in turn. `make lint` checks the VHDL against
[CODING_STYLE.md](doc/CODING_STYLE.md) with vsg.

The testbenches are these:

- `sim/tb_hello.vhd` runs a "Hello" program on the NICE core from the
  submodule, and checks its console output.
- `sim/tb_nicemon.vhd` drives the whole system through its UART, as a host
  of the debug link, and in one step through its TCP ports, as the
  Ethernet station does, with `sim/rom.nasm`, a greeting, as the ROM
  (see below). In one step, nice_cpu's `emulator/test/eth.nasm` runs
  with nice_cpu's `hdl/sim/eth_sim.vhd` as the station, which gives it
  the frames of `eth.in`, and the words it leaves and the frames it
  sends must be niceemu's.
- `sim/tb_kbd.vhd` tests the keyboard driver and its ASCII, with a model of
  the keyboard, CLR/HOME and MEGA, with CTRL and without, with the
  cursor keys among the keys,
  and the debugger's MEGA+HELP detector, which pulses once while the
  keys are held. It checks the keys held down by their HID IDs
  (`src/kbd_m65_keys.vhd`): one key alone, three at once, CRSR← and
  CRSR↑ as Left and Up alone, and a release that clears its bit alone.
- `sim/tb_ps2.vhd` tests the PS/2 receiver and its ASCII, with a model of a
  PS/2 keyboard, `sim/ps2_kbd_model.vhd`, and checks that bad and broken
  frames are dropped, and
  that Home, Page Up, and Page Down differ from the keypad's keys with
  the same codes, which follow Num Lock, as the cursor keys of the
  Nexys4DDR's PIC24 do. It checks the commands that set the keyboard's
  LEDs, at reset, after CAPS LOCK, Num Lock, and the keyboard's AA, that
  a keyboard that answers late still gets the LED byte, that one that
  hangs after the LED byte, as the PIC24 does, does not clock ED in, or
  answers FE gets ED again, that one that hangs in every try is asked
  until it answers, that one that has not answered since its AA gets three
  tries a change, and that the commands wait
  until no keys have come for 100 ms. It also tests the
  debugger's Scroll Lock detector: one pulse for a held key, and none in
  Ctrl+Break. It checks the keys held down by their HID IDs
  (`src/kbd_ps2_keys.vhd`): a key and its repeat, a key of E0 and its
  release, the same codes without E0, which are Down, Up, and Left as
  the Nexys4DDR's PIC24 sends them, and the keyboard's AA,
  which clears them. It types the keys of the Danish layout alone, with
  SHIFT, with AltGr, with CAPS LOCK, and with CTRL.
- `sim/tb_ps2_nicemon.vhd` types on that model into the system, wired as
  the Nexys4DDR wires it. Keys typed while the core is held in reset are
  dropped, `sim/fifo.nasm` echoes the keys typed, and `sim/switch.nasm`,
  which reads no input until switch 0 is on, lets the UART fill the
  core's input. Then one key waits, the keys typed after it are lost,
  and the keyboard works again once the program reads.
- `sim/tb_sprite.vhd` shows the sprites alone, a row of the grid at a
  time, and checks every pixel of it against the rules of DEVICES.md
  §13: every width and height from 1 to 127, mirrored and not, with 4
  and 8 bits a pixel, random sprites, and the longest row, with the
  clocks that its drawing takes.
- `sim/tb_hires.vhd` checks every pixel of one frame of the
  high-resolution mode with a palette for each row, with sprites in front
  of the picture and behind it, and in parts of the frame the mode
  without the bit, and the bitmap mode with it.
- `sim/tb_text.vhd` fills the screen of the text display, the
  debugger's overlay, and the font RAM, with boxes for the codes that
  ISO 8859-1 has no glyph for, reads the fonts back, and checks every pixel of one
  1280×1024 frame in the font RAM with the strip shown, in Spleen, and
  the sync pulses; then it hides the strip, scrolls the display one row,
  shows the cursor, selects the character ROM, and checks every pixel of
  the next frame; then it shows the page over the font RAM, which is in
  the character ROM,
  and checks the first five rows of the third. Then it checks a whole
  frame of the chunky mode, one of the bitmap mode with its palette,
  and one with the sprites over the bitmap, 40 of them, past the edges
  of the grid, in front of each other, and under the strip, three of
  them of 8 bits a pixel, in the colors of the bitmap mode's palette. Last it
  moves two sprites right after the toggle of the vertical blank, as a
  program does that waits for the frame counter, and checks that the
  first lines of the next frame show them moved. Then come the bits of
  the sprites' control words: 128 magnified and mirrored sprites on the
  same rows, half of them of 8 bits a pixel, the most that the drawing
  has to do in two lines, over the
  bitmap, and each combination of the bits, of 4 bits a pixel and of 8, with magnified sprites past
  each edge and sprites behind the foreground, over a whole frame of the
  chunky mode, one of the high-resolution mode, from the start of the
  screen though the display offset is set, with its last rows in the
  words at `0xFFFF8000`–`9FFF`, and one of the text. Last come two frames of the text with
  its attributes, one in each half of the blink, with a steady cursor on
  a cell that blinks. It takes about half an hour.
- `sim/tb_dbg.vhd` tests the on-board debugger on the system, with
  `sim/dbg.nasm` in the ROM, a count to 0x800 and a halt. The strip
  after reset has no registers and NO LINK, and the debugger is Off,
  asking the link nothing. The toggle enters Focus, where it takes the
  keyboard's bytes and reads the core through the link's side port, and
  the core is RUNNING, with R0–R15 live and white, R1 counting, the PC
  in the program, and the display showing it. F3 pauses,
  with R0–R15 in white, R15 as the PC, the word at the PC as the ROM
  has it, and its decode as nicedis writes it; s steps to the next instruction; F3 goes on, with the
  registers live; and the halt shows HALTED 1, R1 at 0x800, and Z.
  r restarts, F7 and F9 do nothing, h holds, with the registers
  dimmed, and g, p, and F3 then leave the core held. F12 and F4, the
  restart, come next, and F12 makes
  the toggle leave Focus for Strip, where the debugger keeps reading the
  core but not the keyboard, and a step of its own does not bring it
  back; a
  halt in Strip does, the catch. F12 again makes the toggle leave for
  Off, where it asks nothing more. A reset in Focus leaves the debugger
  Off with the strip drawn again, and the halt that follows leaves it
  Off: Off is not caught from. F11 then shows the page, the ROM's words
  with the cursor on the first; the cursor keys, Home, Page Down, and
  Page Up move the cursor and the window, also during a read of it; `a`
  moves the window to the screen's memory, where a word is written and
  read back; DEL and ESC edit the field, and ESC leaves the page; and
  while the core runs the words are dimmed and a write gets `e02`. Last,
  `b` sets breakpoint 0 at the cursor, which the header lists and the
  page colors, and a restart stops there with BRK 0; `b` sets breakpoint
  1 and clears breakpoint 0, and `g` goes on to BRK 1; `b` then takes
  the lowest free breakpoint, says `none free` when all four are in use,
  and after a digit is a digit. With the Nexys4DDR's buttons and
  display, the display shows dashes while the core runs and the PC at a
  stop; BTND and BTNU move the cursor, a bouncing BTNL steps once, BTNR
  goes on, BTNC leaves Focus, and in Off the buttons do nothing. Then
  `n` shows the settings page, with the IP and MAC addresses, the TCP
  port, and the baud rate live from the system: a typed IP address, MAC
  address, and rate, chosen with CRSR down and stepped with CRSR left
  and right, are written, and the registers take them; a short address,
  a byte over 255, and a rate not on the list say `bad value`; F10 does
  nothing; and F5 and `m` switch between the two pages. A second run, with
  `sim/dbg_watch.nasm`, which reads one word for good, writes a
  watchpoint on its reads from the page, and shows WCH 1 after `g`, with
  the PC after the read, PAUSED after `s`, and WCH 1 after `g` again.
- `sim/tb_dbg_decode.vhd` tests the decode of the debugger's row 30
  (`src/dbg/dbg_decode.vhd`) against nicedis: `sim/gen_decode.py`
  writes about 3000 instruction words of every class, condition,
  modifier, and mode, the quick instructions among them, with constant
  words, each at an address, as the
  target of a jump or a call depends on it, and the text nicedis writes
  for each, which the decode must write too, also after a start in the
  middle of another decode.
- `sim/tb_dbg_host.vhd` tests the debugger's adapter against the debug
  link itself, on the system's side port, with a host on the UART and
  `sim/host.nasm`, which writes 0x00 to 0xFF to the console again and
  again. It reads the version, loads the program and reads it back in
  one request, and starts it; the console bytes come in order on the
  UART, 0xFF among them, while it reads the control register, and a read
  of the memory gets `e02`. A pause sends `p` to the UART, stops the
  console, and lets it read R0–R15 in one request, and a step sends `p`
  again and moves R15. A packet on the UART is answered while the
  adapter reads, and a go on from the UART ends a long read of the
  adapter's with `e02` after the words it got while the core was paused.
  A read of no words ends at once.
- `sim/tb_board_io.vhd` tests the Nexys4DDR's drivers of its seven-segment
  display and RGB LEDs: every digit of the display lit in turn with its own
  segments, and the duty of an RGB output at its level.
- `sim/tb_snd.vhd` tests the sound's mixer, `src/snd/snd_mix.vhd`, which
  must saturate a sum and hold a sample until its next strobe, the 1-bit
  modulator of the R3 and the Nexys4DDR, `snd_pdm.vhd`, whose 1s must
  match the sample's level, and the R6's I2S driver, `snd_i2s.vhd`,
  whose frames the test reads as the DAC does (issue #176). A mixer
  with `G_INTERP`, as on the MEGA65 (`snd_interp.vhd`, issue #181),
  gets two ramps at different periods, and its output must lie on the
  sum of their lines, a period late, within 2; it must hold the last
  samples once the strobes stop, also after its counters stop, and
  step to the sample of a strobe after that.
- `sim/tb_rmii_rx.vhd` tests the RMII receiver with a model of the PHY:
  frames of 1 to 100 bytes, frames whose CRS_DV toggles at the end as the
  carrier goes, one that ends half a byte late, and a false carrier.
- `sim/tb_rx_fcs.vhd` tests the check of the frame check sequence: an ARP
  request whose sequence comes from Python's `zlib.crc32`, the same with
  a bit flipped in its data and in its sequence, and frames of 3 to 1518
  bytes, of which those under 64 are bad. It first checks its own CRC-32
  against that of `123456789`.
- `sim/tb_eth_rx_fifo.vhd` tests the FIFO of received frames between its
  two clocks, with good and bad frames, a reader that is not always
  ready, and a stall that makes frames find the FIFO full: every good
  frame comes, whole and without its check sequence, or is counted as
  dropped. A second FIFO of 64 bytes checks the capacity to the byte: a
  frame that fills it fits and one byte more is dropped, many drops give
  back all their space, and the room beside a waiting frame is used to
  its last byte.
- `sim/tb_eth_tx_fifo.vhd` tests the FIFO of frames to send between its
  two clocks, with a writer and a reader that are not always ready: the
  frames come in order and whole, none before it is written whole, and,
  with the reader always ready, a byte every two cycles. A second FIFO of
  64 bytes checks the capacity to the byte: it takes 64 bytes and no more,
  a frame that fills it goes in and out again and again, and the room
  beside a waiting frame is used to its last byte.
- `sim/tb_rmii_tx.vhd` tests the RMII transmitter with a model of the
  PHY: frames of 1 to 1514 bytes, with their preamble, padding, frame
  check sequence, which it checks with its own CRC, and gap of 12 bytes.
- `sim/tb_eth.vhd` tests the Ethernet station at its pins, against
  answers it makes itself, byte for byte. ARP requests to everyone and to
  the station get a reply, and so do pings of 0, 56, and 1472 bytes of
  data, and pings whose checksums carry, or not, when the type changes.
  No answer comes to ARP requests for another address, to another
  station, or to a mix of the two; to an ARP reply or an IPv4 frame; to
  pings to everyone or to another address, with a wrong header checksum,
  a fragment, IP options, another ICMP type or protocol, or a total
  length longer than the frame; to a frame with a wrong check sequence;
  or to anything while the IP address is 0. A host also opens a TCP
  connection to port 4510 through the pins, and twice the link side sends
  bytes, the host sends data, and the host sends ARP requests and pings,
  all at once, so that the replies and the TCP segments compete for the
  transmit FIFO. Every frame sent must be whole, with right checksums, the
  next sequence number, and the link's bytes, or the next reply expected;
  the link side must get the host's bytes; an RST ends the connection; and
  the counts of frames are checked too. Before that, the port for
  Ethernet frames, nice_cpu's `eth_regs.vhd`, takes the frames that the
  station does not serve, such as pings and ARP requests for another
  address and TCP to another port, but not the pings and ARP requests
  that it serves, frames to another station, or frames with a wrong
  check sequence, and drops a fifth while its queue is full. The port
  sends frames of 20 bytes, padded, and of 1514, and while the IP address
  is 0, it takes every frame.
- `sim/tb_eth_tcp.vhd` tests the TCP server of the debug link at its
  ports, against a host modeled in VHDL that checks both checksums of
  every segment, and sends SYNs with the options of Linux, data with
  options, and gaps in its frames: the handshake, and the SYN-ACK sent
  again; data each way, data again, out of order, with a wrong checksum,
  and too much for the buffer, and a frame longer than the server reads;
  a keepalive probe; the host's window, a window of 0, an older window,
  data sent again after the timeout, and an ACK that comes while it is;
  the host's FIN as a break after its data; a new connection after it,
  which closes the old one first with a FIN that comes again until it is
  acknowledged, and starts the line's input anew once the break has
  gone, and one before it, as when the FIN was lost, or after a
  crash; data in the ACK of the SYN-ACK; an RST, after which the link
  still takes the input, and one while data is out; a break that waits
  for its input while a new connection's comes, and the new connection's
  resume after the break; an RST before the ACK of
  the SYN-ACK; a SYN-ACK that is never acknowledged; the parser's bad
  headers; a SYN with ACK, a FIN, or data; a partial ACK, an old one,
  and one of what was not sent; a segment with old bytes and new ones,
  one without ACK, and a FIN ahead of its data; an RST from another IP
  address; a SYN from the connection's own port; and both sides'
  sequence numbers across 2^32. In every cycle, the retransmission timer
  must run only while there is a connection, an ACK of the FIN must free
  the data before it, also when it covers both at once, and the server
  must keep the contracts that the formal jobs of its timer, buffers,
  and chooser assume, and the link's output must not overwrite a
  segment while it is sent.
- `make -C sim tb_eth_tcp_random`, part of `make test`, runs the same
  testbench with `G_RANDOM`: 2500 random actions on one connection
  whose sequence numbers cross 2^32. The host sends data at random
  offsets, old, overlapping, ahead, with options, and with a wrong
  checksum, and ACKs and windows that never move its right edge back,
  while the link side sends at random, stops taking input, and the host
  stops taking frames or waits for a timeout. Every segment is checked,
  and at the end everything sent each way must have come, in order,
  once. `SEED=n` picks another run.
- `make test` also checks that GHDL can synthesize the system, with
  `sim/rom.nasm` as its ROM and without a ROM, the keyboards, the
  debugger and its host, the text display, and `src/system.vhd` with the screen and the devices of the
  Nexys4DDR, and the drivers of its display and RGB LEDs.
- `sim/tb_sd.vhd` tests the SD card controller, `src/sd/`, at 100 MHz on
  two models of a card, `sim/sd_card_model.vhd`: an SDHC card of 1024
  sectors in slot 0, on `sim/Makefile`'s image, and an SDSC card of
  version 1 with 2048 sectors in slot 1. It runs Init, reads and writes
  sectors and checks their bytes, and checks a CRC error, write protect,
  a start of the core during a Read, which aborts it, a card that
  answers nothing, and a card taken out and put back. In every cycle at
  most one slot is selected and clocked.
- `sim/tb_i2c.vhd` tests the I2C master, `src/i2c.vhd`, at 10 MHz on
  three models of a chip, `sim/i2c_chip_model.vhd`: the R6's real-time
  clock, which a reset left holding SDA low, the R3's, which stretches
  the clock, and the Nexys4DDR's temperature sensor. It checks the
  recovery of the bus after reset, reads of each chip, a write and its
  read back, a read with no register, a count over 16, a NACK, a
  command and data written while busy, which are dropped, and a
  timeout, with SCL held low.
- `sim/tb_basload.vhd` tests the load of BASIC's image from a card at
  the cold start (#153) at 100 MHz: the monitor's image of the tests in
  the ROM, with nothing in BASIC's part, and a card of FAT32 with
  `sim/basload.nasm` as `NICE/BASIC-T.ROM`, a small image with a valid
  header. The monitor loads it, and runs it, and it starts the monitor
  again, which must find BASIC's part locked and load nothing. The card
  model keeps only the sectors that its file or a write fills, so a
  card of 65525 clusters fits. It takes about 13 ms of simulated time,
  some 12 minutes.
- `make -C sim check-steps`, part of `make test`, compares the step counts
  that `tb_nicemon` checks with those of niceemu. It is skipped when niceemu
  is not built.
- `make -C sim check-font`, part of `make test`, makes
  `src/video/font_pkg.vhd` again from niceemu's font,
  `nice_cpu/emulator/src/font.zig`, with `font/gen_font_pkg.py`, and
  checks that it is the same file, so that the board's glyphs are
  niceemu's. After a bump that changes the font, run the script and
  build new bitstreams, as the font is in the FPGA.
- `make -C sim check-fmt`, part of `make test`, checks that the `.nasm`
  files of `sim/` are laid out in nice_cpu's columns, with
  `nice_cpu/assembler/nicefmt.py`. Its `--write` fixes a file.

### tb_nicemon

`tb_nicemon` boots the core from the ROM, and checks that the ROM is read
only with the RAM above it, and that bit 3 of the control register hides
it and shows it again. Its ROM, `sim/rom.nasm`, runs a routine from
BASIC's part, `0x300`–`0x7FF` of its 2K words, writes a word there and reads
it back, writes the monitor's part, which locks BASIC's, and writes
BASIC's part again, which is dropped. The testbench checks both, that
the link's writes still reach BASIC's part, also through a byte window,
that the first word of BASIC's part takes the link's write and the
last of the monitor's drops it,
and that the lock holds through a start and a reset (#153). While the
ROM is shown, the RAM under it is read and written at its other
addresses, also through a byte window, and `sim/rom.nasm` runs a routine
from there (#210). It checks its checksums against the examples of
DEBUG.md, and the board's `b` notice. With the ROM hidden, it loads the
"Hello" program over the link and runs it. It checks the halt notice, the
halt reason, and the step count, which must equal niceemu's, and that the
microsecond counter matches the cycle counter at its clock of 90 MHz.
Then it loads and runs these programs. Those whose words the testbench
counts by hand, `emu.nasm`, `reserved.nasm`, and `break.nasm`, are
assembled with `niceasm --long`, with a constant word for each constant,
and the others with the quick instructions of nice_cpu's ISA.md §5.4
(`LONG_BINS` in `sim/Makefile`):

| Program | What it checks |
|---|---|
| `sim/echo.nasm` | Echoes what it receives. The testbench pauses it: the `p` notice, the memory, R15, and the stopped cycle counter while paused, a write of R5 that the core keeps until its halt, and a byte that waits until it goes on. A write of R5 while it runs gets `e04`. |
| `sim/fifo.nasm` | The input FIFO, which has 16 bytes there, so that the test of a full FIFO is short. |
| `sim/devices.nasm` | The math unit, the performance counters, the FPU, with a `DIV` whose result the program reads while the command runs, so that the reads wait. The testbench also uses the math unit over the link, and reads the FPU's top value and its status. |
| `sim/emu.nasm` | The screen, the read counter, memory in the I/O range, and the registers after a halt. The testbench writes and reads the screen's registers. |
| `reserved.nasm` of the emulator's tests | A halt on a reserved control word, after the testbench has cleared the memory. |
| `sim/bytewin.nasm` | The byte windows: reads of bytes and halfwords, zero- and sign-extended, writes that change only their byte or halfword, and an indexed operand, as nice_cpu's `bytewin.nasm` checks them, without its words beyond the RAM and its fetch from a window, which alias the RAM here. The testbench reads and writes through the windows over the link. |
| `sim/counters.nasm` | The fetch statistics, the microsecond counter, and the board's registers through the core's data bus. A start clears the fetch statistics, whose causes sum to their cycles, and with the multi-cycle core every cycle is of cause OTHER. |
| `sim/break.nasm` | The breakpoints, and the `x` notice, and the watchpoints on the word that it reads and writes, and the `w` notice. |
| `sim/eof.nasm` | Echoes its input until a break ends it. |
| `sim/count.nasm` | The read counter, which a start keeps. |
| `sim/sd.nasm` | nice_cpu's test of the SD card controller, for a card of 1024 sectors (`sim/sd_card_model.vhd`) in slot 0 and none in slot 1: Init, Read, Write, and the errors. The controller holds the end of a command, as nice_cpu's simulation does, so the step count and the 32 result words equal niceemu's with `--sd0` and `sim/Makefile`'s image. The testbench then reads the buffer over the link. |

It also checks the error answers while the core runs, the `o` notice
when the FIFO overflows, and that the link reads the console and the
read counter as 0 and does not write them. Between the programs, the
testbench writes and reads the board's registers, and checks that a
clear of the memory and a start keep them. It reads the keys held down
that it gives the system, the signature `KEYS`, and the block's other
words as 0, and checks that a write over the link holds keys, beside
the keyboard's, until a reset, that the block drops any other write, and
that it leaves the RAM under it. It checks the two joysticks and their
signature, `JOYS`, the same way. Then it types on the keyboard
input, which is dropped while the core is held in reset, and input for
`sim/fifo.nasm` while it runs, and after a break on the UART, which ends
the line's input and not the keyboard's. Then it drives the link over
the TCP ports as the Ethernet station does: a host's half-close is a
break, and the next connection starts the line's input anew. A flood
over TCP to `sim/fifo.nasm` is held back while the FIFO is full and
loses nothing; to the paused program, the byte that waits is lost with
one `o` after the link's wait, 1500 µs there, and a host that leaves
during the wait ends it at once. It sets the baud rate at `0xFFFFFF9F`
to 2 Mbaud, which the UART takes only after 1 ms with nothing sent since the
write, also when the line was quiet before it, and
reads the link at it. Last it resets the system while a program runs,
and checks that the core boots from the ROM again, that its `b` comes at
the first rate, and that the screen's and the board's registers and the
rate are cleared. The header of
`sim/tb_nicemon.vhd` lists the steps in order. `tb_nicemon` and
`tb_hello` take `-gG_*_FILE=` generics, as `sim/Makefile` shows.

The steps are six parts, which the generic `G_PART` selects, and
`make -C sim tb_nicemon` runs them as the targets `tb_nicemon-1` to
`tb_nicemon-6`, side by side with `-j`, each with a log of its own,
`tb_nicemon_N.log`. Each part starts from a reset, and the link writes
what the earlier parts leave that it needs. They take about 10 minutes
together, where the steps one after another took over an hour. The SD
card's part is the slowest for its simulated time, as the card's model
runs its SPI clock. `G_PART = 0`, the default, runs all the steps in
order, as one test.

### The simulated board

`make cosim` runs the system in GHDL, with its debug UART on a TCP port of
127.0.0.1, until you stop it with Ctrl-C. The tools reach it with
`--cosim PORT` as they reach the board, so they drive the RTL without a
board:

    make cosim COSIM_PORT=4000 &
    tools/nicemon.py run --cosim 4000 prog.bin

It prints `cosim: port N`, and without `COSIM_PORT` it takes any free
port. `ROM=file.bin` gives it a ROM, and `NICE=multi` the multi-cycle core.
It has the board's memory, screen, and input buffer, a clock of 10 MHz,
and its UART runs at 1 Mbaud. `sim/cosim/cosim.c` serves the port, and
`sim/cosim/tb_cosim.vhd` drives the UART.

The connection is the UART line, as a USB serial adapter is. It sends no
`b` notice, and a new connection resets nothing. A half-close or a close
of the connection is a break, which ends the line's input. One host is
served at a time. Another host waits until the first has half-closed or
closed.

The simulation is far slower than real time, 50 to 250 bytes a second
on the UART, by the computer. A short request takes a fraction of a
second, a clear of the memory about 4 s, and a load of 1000 words 40 to
150 s. So `boardlink.py` waits longer for an answer there: 20 s, and
50 ms more for each byte of the request. Only small programs are practical.

`make cosimtest` starts `make cosim` on a free port, with
`build/rom_test_32k.bin`, the ROM of the tests without the TLS image, in
its ROM. It runs hwtest's
checks of bad packets on it, but for the gap of 300 ms, which is far
shorter in simulated time, and its checks of the pause, the step, the
breakpoints, the watchpoints, the writes of the registers, the RAM
under the shown ROM, and the FPU.
Then it runs the programs that `make hwtest` compares, and under the
monitor in the ROM, with `--monitor` and no `--rom`, the monitor's test
program, a short program pasted into `LOAD`, and the demo, with
`nicemon.py run --cosim` and with `niceemu`, whose output and exit status must
be the same, and checks that BASIC in the ROM starts its program at
`0x40000` there, with the `HIMEM` of 64K words of RAM, as the simulated
system has, and that `nicemon.py load` refuses a word beyond them. The simulated system's I2C bus has
a model of the R6's real-time clock, and the monitor's cold start must
set the clock of the time of day to its time. Then the monitor starts
again, gets `TIME` with a date and a time, and must write them to the
model and clear its status (#105).
It leaves out nice_cpu's benchmark and the demo's self-test, which would
take too long. It takes under an hour on each core, most of it in the
load of the demo and in the monitor's runs, and CI runs it on both.

## The formal checks

`make formal` runs the SymbiYosys jobs in `formal/`, and CI runs it too.
It needs the tools of nice_cpu's formal checks: Yosys with the GHDL plugin,
SymbiYosys, and the Yices 2 and Boolector solvers. CI installs them as nice_cpu's CI
does, from the OSS CAD Suite of 2026-09-30 (Yosys 0.69, GHDL 7.0.0-dev
with its plugin, and Yices 2.7.0): download
`oss-cad-suite-linux-x64-20260930.tgz` from the suite's releases, unpack
it, and put its `bin/` first on the PATH. Every input of each job is free, so the solver tries every input at
every time, not only the ones a testbench sends.

- `rx_fifo.sby` proves the core's input FIFO, `src/rx_fifo.vhd`, with 4
  bytes: the bytes come out in the order they went in, a byte is lost only
  when the FIFO is full, and no byte is written to the word being read.
- `board_io.sby` proves the board's registers at `0xFFFFFF90`–`9F`,
  `src/board_io.vhd`, with them and without them: a write sets the
  register of its word, nothing else changes one but reset, each word
  reads its register, its input, or 0, and the buttons reach their
  register two cycles after their pins. `0xFFFFFF97`–`9C` read 0
  without the I2C master, and its words with it. `0xFFFFFF9D` reads 0.
  `0xFFFFFF9E` reads the
  words of the RAM on every board. `0xFFFFFF9F` holds the UART's baud
  rate: a write of a rate it takes sets it, any other leaves it, reset
  sets the generic's, and the bit's cycles that go out are always those
  of the rate it holds. Without the other registers, every word but
  those reads 0.
- `scr_regs.sby` proves the screen's registers at `0xFFFFFF80`–`87`,
  `src/scr_regs.vhd`: a write sets the register of its word, nothing else
  changes one but a clear or reset, each word reads its register, or 0,
  the display hears of each write, clear, and reset, and the display
  offset goes out only while bit 10 of the state enables it.
- `devices.sby` proves `src/devices.vhd`, with nice_cpu's real devices,
  for the requests that nicemon makes: each ACK answers a request, and
  goes to the master that made it, the core or the link, with the word of
  the device that takes it, and each request reaches its device, and no
  other, the link's from its latch until the device takes it. The devices
  are reset when the core starts, but for the network station at
  `0xFFFFFFB0`–`BF`, nice_cpu's `net_regs.vhd`, whose addresses only a
  reset of the system changes, and which never stalls; nice_cpu's own
  `net_regs.sby` proves its registers. The port for Ethernet frames at
  `0xFFFFFFC0`–`CF`, nice_cpu's `eth_regs.vhd`, never stalls without
  `G_ETH_HOLD_ACK`. The `prove_sd` and `cover_sd` tasks are
  `prove` and `cover` with the SD card controller at `0xFFFFFFA0`–`AF`, in
  the boards' configuration, two slots without `G_SD_HOLD_ACK`, where it
  never stalls. The FPU there is `fpu_free.vhd`, a stand-in that does
  on its port anything that its header says the FPU may do. The covers
  reach a request of the core and one of the link at the FPU, each with
  and without a wait.
- `fpu_port.sby` checks nice_cpu's real FPU, `fpu.vhd` with `G_FORMAL`,
  against the stand-in's rules (`formal_fpu_port.vhd`, issue #146): each
  acknowledge answers a request owed, at most three are owed, STALL is
  high only while one or more are, and none is acknowledged after a
  reset. So a bump of nice_cpu whose FPU breaks a rule fails here. Its
  `bmc` task checks from the reset to 24 cycles; a proof by induction
  would need the FPU's own count, which is inside `fpu.vhd`. Its `cover`
  reaches three requests owed, and an acknowledge after STALL.
- `mem.sby` proves the memory, `src/mem.vhd`, with 16 words of RAM, a ROM
  of 4 words, `formal/rom.bin`, and a screen of 8: a write reaches the
  memory of its address, or of the word its byte window reaches, in the
  bytes of its window, and no other, a write to the shown ROM reaches
  the RAM under it too, the ROM is at the first words alone and never
  while the link hides it, a write reaches the ROM a cycle late when it is to the
  part of BASIC, word 3, and is the link's or comes before the lock, and no
  write reaches the monitor's part, words 0 to 2, the lock closes with the core's write to
  the monitor's part only, and never opens, a clear writes 0 to every word of
  the RAM and the screen, a read
  returns the word of the memory of its address, or its window's byte or
  halfword, a fetch in the I/O page returns 0, and each fetch gets one
  ACK. Its `model` task proves, with PDR, that a read of a word of the RAM
  or the screen returns the word last written there, or 0 after a clear,
  on both ports, through the byte windows too, where a write changes only
  its byte or halfword and a read extends it, and a read of the shown ROM
  returns its word, of `rom.bin` or the word last written to BASIC's
  part, and a clear ends.
- `nicemon.sby` checks the whole system, with 16 words of RAM and
  a free core, `formal/nice_core_formal.vhd`. The free core does anything
  that either of nice_cpu's cores may do on its ports, as nice_cpu's own
  formal checks state it, so the system is checked against both cores,
  and the solver spends no time on a real core. The debug link is free
  too, `formal/debug_link_formal.vhd`: it does anything that nice_cpu's
  `debug_link.vhd` may do on its ports, as the header of that file
  promises and nice_cpu's `hdl/formal/debug_link.sby` proves, and makes a
  request in any cycle. The job is too large to
  prove, so it checks every cycle up to a depth: 30 cycles with the core
  running from reset, and 40 with the core held for the link first. These
  have no ROM and no board registers. The `rom` and `rom_cover` tasks are
  `run` and `cover` with both: a ROM of 4 words, `formal/rom.bin`, and the
  Nexys4DDR's registers at `0xFFFFFF90`–`9F`. The `sd` and `sd_cover`
  tasks are `run` and `cover` with the SD card controller at
  `0xFFFFFFA0`–`AF`, as the boards have it. It checks these properties:
  - The core's two buses get an ACK only for a request that waits, which
    is what nice_cpu's proofs of the cores assume of them, also when the
    link holds a running core.
  - The link's requests are taken only while the core is held or has
    halted, and each gets one ACK. A request is served only for the
    master that owns port B.
  - A link access to the console or the read counter returns 0 and changes
    nothing.
  - A clear of the memory is answered once, and meets no request.
  - The core gets one ACK at a time, from nicemon or from a device.
  - What a read of the console returns.
  - A read of memory returns the word of `mem.vhd`, one of
    `0xFFFFFF90`–`9F` that of `board_io.vhd`, and one of
    `0xFFFFFF80`–`87` that of `scr_regs.vhd`. A read through the byte
    windows `0x2…`–`0x5…` returns `mem.vhd`'s byte or halfword a cycle
    later, and the link's is answered also while the core is in
    reset.

  The FPU there is `fpu_free.vhd`, as in `devices.sby`. The `link` task
  takes about 15 minutes, `run`, `rom`, and `sd` 6 to 10 each, and the
  covers a few seconds;
  `make -j formal` runs all the tasks side by side. CI runs `make -j4
  formal` on its four processors.

- `eth_tcp_timer.sby` proves the TCP server's retransmission timer,
  `src/eth/eth_tcp_timer.vhd`, with a millisecond of 3 cycles, a timeout
  of 2, and 3 tries: the counts stay in their ranges, the register of
  the millisecond's last cycle is '1' in that cycle and no other, the
  timer runs out only at a tick while it is armed, never in the cycle after it was held
  or ran out, and not before its time, each timeout counts a try but the
  last, and what the connection tells it lands in the cycle after.

- `eth_tcp_buf.sby` proves the TCP server's buffers,
  `src/eth/eth_tcp_buf.vhd`, with 4 bytes each: the link's output is
  taken only into room below the first byte not acknowledged, and dropped
  without a connection; the data written and the data committed stay in
  order, within a buffer of what the link has taken, and a commit or a
  discard moves the one to the other; a byte read goes to the link in
  the cycle after, and stays until it is taken; the break waits, after
  the data committed, until the bytes before it are taken, and comes
  alone; the renewal of the line's input, by a connection that opens,
  waits before the data committed with it until the bytes and the break
  before it are taken, and comes alone, after a break set before it and
  before one set after it; and the link is on while a byte, the break,
  or the renewal is offered, and from the cycle after a connection
  opens. Its
  `model` task proves, with PDR, that the link takes the bytes of the
  receive buffer in the order of their pointers, each as it was last
  written, and that a byte the link writes into the send buffer is read
  back until the buffer wraps around to its word.

- `eth_tcp_pick.sby` proves the choice of the TCP server's segments,
  `src/eth/eth_tcp_pick.vhd`, with the sender under it, a buffer of 4
  bytes, and segments of 2: a segment is chosen only in the cycle meant
  for it, not while one is sent, and acknowledges, unless it is a reset;
  the SYN-ACK, data, the FIN, an ACK alone, and the reset are chosen only
  as its header says, and data never beyond the data there is or the
  host's window, but for the probe; and the sender is offered the connection's fields, the
  sequence number, and the length chosen, or the reset's host and
  numbers, which stay until it takes them, in the cycle after the choice.
- `eth_tcp_rx.sby` proves the parser of the TCP server's frames,
  `src/eth/eth_tcp_rx.vhd`, for every frame, with the longest frame read
  60 bytes: the stream is held from the cycle after a last byte until the
  segment, offered from the second, is taken; data is written only while
  the stream moves, from the end of the TCP header to the IP total
  length, of a segment that was the next of the connection at byte 47,
  with data that fitted; a good segment whose data was written has had
  all of it written, and no more; a longer frame is not good; and the
  verdict and the fields stand from the last byte until the segment is
  taken. Its `cover` reaches a good segment, checksums and all.
- `eth_tcp_tx.sby` proves the sender of the TCP server's segments,
  `src/eth/eth_tcp_tx.vhd`, with a buffer of 4 bytes and segments of 2:
  it takes a segment offered only while idle, keeps its fields, and is
  busy from the take until the last byte has gone; a byte offered
  stays until it is taken; the frame has 54 bytes and the data's, in
  order, with the last marked; its header is the one built, checksums and
  all; and its data is read from the segment's address on. The sums of
  the checksums are not proved, as the solver does not get through
  ones' complement sums of free words; `tb_eth_tcp` checks both
  checksums of every segment.
- `rx_fcs.sby` proves the check of the frame check sequence of a
  received frame, `src/eth/rx_fcs.vhd`, with every input free: each end
  of a frame gives exactly one of good and bad, in the cycle after, and
  nothing else gives either; good comes only for a frame of 64 bytes or
  more with the CRC's residue and no error, and always for one; and the
  CRC and the count start again after each frame and reset.
- `eth_arb.sby` proves the arbiter of the frames to send,
  `src/eth/eth_arb.vhd`, with the two responders never valid together:
  a source's byte is taken only when the output takes it, and it is that
  byte that goes out; each byte that goes out is one source's, which is
  taken; the bytes of a frame, from its first to its last, all come from
  the responders, all from the TCP server, or all from the port for
  Ethernet frames; and the responders come first, then the TCP server,
  when they start in the same cycle.
- `eth_rx_fifo.sby` and `eth_tx_fifo.sby` prove the two FIFOs of
  frames, `src/eth/eth_rx_fifo.vhd` and `src/eth/eth_tx_fifo.vhd`,
  across their two clocks, with SymbiYosys's `multiclock on`: each step
  of the solver is a moment in which either clock may rise. The system
  clock rises every other step, and the PHY's clock as the solver
  likes, but never faster than the system clock and, for the FIFO of
  frames to send, no more than three times slower. Both sides are reset
  together at the start, and the FIFOs have 8 and 4 bytes. The read
  pointer that the write side decodes from Gray code is a past value of
  the real one, which stays at or before the committed one, which stays
  at or before the write pointer, all within the FIFO's size of the
  read pointer that the write side sees, and the write side is full
  exactly when it sees the FIFO full; a write never lands on a byte not
  yet read; the read
  side takes the committed pointer only after it has stood still for two
  of its cycles, and then has it exactly; a byte offered stays until it
  is taken; and a byte that the solver picks stays in the memory until
  its turn, and is then the byte read, with its mark. In the FIFO of
  received frames, a bad frame, or one that found the FIFO full, gives
  back all of its space, and a good one commits all but its check
  sequence, with the mark on its last byte. In the FIFO of frames to
  send, a frame is committed only with its last byte, and commits are
  14 cycles apart, whatever the frames' lengths. The solver has no
  metastability, so a synchronizer of one register instead of two would
  pass.
- `eth_tcp.sby` proves the TCP server's connection, `src/eth/eth_tcp.vhd`,
  with the real buffers and timer, and a free parser and chooser,
  `formal/eth_tcp_rx_free.vhd` and `formal/eth_tcp_pick_free.vhd`, which
  do anything that the real ones may do, as their own jobs prove. GHDL
  binds the architecture analyzed last, so these replace the real ones.
  The buffers have 4 bytes, a segment 2, the timeout 6 cycles, and the
  tries 3, and the station's addresses stay as they are from reset. It
  proves: the pointers of the send buffer stay in order, within the
  buffer, and not past the FIN while closing; the connection opens, and
  the link goes to it, only by the ACK of its SYN-ACK; the next number
  expected from the host is the one past the data committed and its
  FIN, and data is committed only from the peer, at that number; every
  segment with data, a FIN, or another sequence number gets an ACK,
  which stays asked for until it is sent; the first byte not
  acknowledged has the right sequence number, and moves only to what an
  ACK covers; the host's window is taken only as RFC 9293 3.10.7.4 says;
  the connection ends only by a reset in the window, the last try, or
  the ACK of this side's FIN; the host's half-close comes once per
  connection; with the IP address 0, nothing opens and nothing is sent;
  and the server keeps the contracts that the jobs of the timer, the
  buffers, and the chooser assume. It assumes the parser's promise, that
  a good segment whose data was written has had all of it written, which
  `eth_tcp_rx.sby` proves. Its `cover` reaches each state, the end by the
  last try, by a reset, and by the ACK of the FIN, the probe, and a new
  connection replacing an open one.
- `sd_spi.sby` proves the SD card controller's engine,
  `src/sd/sd_spi.vhd`, with a millisecond of 1 cycle and a card that
  answers anything: a command runs from its start to its one `done_o`,
  the buffer is written only with the bytes of a Read's block, chip
  select is high while no command runs, and an abort or a reset ends a
  command at once, with no `done_o` and no write of the buffer. Its
  `cover` reaches a Read's first command, the start-up's clocks after
  the power cycle of an Init, an abort, and an end.
- `i2c.sby` proves the I2C master, `src/i2c.vhd`, with a quarter of
  the bus's clock of 1 cycle and chips that drive the lines as they
  please: SDA changes while SCL is high only in START and STOP, or when
  a timeout or reset releases the lines; no line is pulled low after a
  transaction; a command or data written while busy is dropped, and one
  written while idle is taken; and a byte of the data is always one of
  the command's. Its `cover` reaches the recovery after reset, a NACK, a
  timeout, and a read of a byte that ends with neither.
- `dbg_host.sby` proves the debugger's adapter to the debug link's side
  port, `src/dbg/dbg_host.vhd`, with every input free, the link's
  answers too: a word out stays, with its fields, until the link is done
  with it; a word is out only for an open request, at the request's
  address plus the words done before it; a read without a refusal ends
  after its count of words; and a request ends once. Its `cover` reaches
  a read of three words, a write, a refusal, and a read of no words.

The checks in `rx_fifo.vhd`, `board_io.vhd`, `scr_regs.vhd`,
`devices.vhd`, `mem.vhd`, `nicemon.vhd`, `eth/eth_tcp_timer.vhd`,
`eth/eth_tcp_buf.vhd`, `eth/eth_tcp_pick.vhd`, `eth/eth_tcp_rx.vhd`,
`eth/eth_tcp_tx.vhd`, `eth/rx_fcs.vhd`, `eth/eth_arb.vhd`,
`eth/eth_rx_fifo.vhd`, `eth/eth_tx_fifo.vhd`, `eth/eth_tcp.vhd`,
`dbg/dbg_host.vhd`, `sd/sd_spi.vhd`, and `i2c.vhd` are in `G_FORMAL` blocks, which are off in
simulation and synthesis.

## Testing the board

`tools/hwtest.py` tests the system on the board itself.

### What you need

- A board, attached by its USB cable, with the bitstream built for it.
  Build that first (see [synth/](synth/README.md)).
- [openFPGALoader](https://github.com/trabucayre/openFPGALoader), which
  programs the FPGA through the same USB cable. Programming needs Linux,
  as the JTAG cable is found through `/sys`; with `--no-program` the
  script runs wherever `nicemon.py load` does.
- niceemu, built with `make -C nice_cpu/emulator build`, which `make
  hwtest` does first. Without it, `tools/hwtest.py` skips the checks that
  need it, and its last line names them after a `SKIPPED`.
- The C examples, `examples_c/build/primes.bin`, `bench.bin`, and
  `bench_win.bin`, which
  `make hwtest` builds first with `make examples`. That needs clang, lld,
  and llvm (see [The examples](#the-examples)).

### Running it

    make hwtest PORT=/dev/ttyUSB1

First it finds the board from its UART: the JTAG cable on the same USB
device as the port. It reads the FPGA's IDCODE through that cable, and
stops unless the FPGA is the part the bitstream was built for. So with a
MEGA65 and a Nexys4DDR both attached, it never programs the wrong one.
The IDCODE also tells it which board it tests, an xc7a100t being the
Nexys4DDR; with `--no-program`, the path of the bitstream tells, or
`--board`.

The R3 and R6 have the same FPGA, so on a MEGA65 it also checks the
flash chip, which openFPGALoader names when it loads its bridge, a
bitstream that reads the flash, into the FPGA. The R3 and R3A have an
S25FL256S, and the R4, R5, and R6 an S25FL512S. It stops unless the chip
is that of the bitstream's board. The bitstream names its board by its
UserID, which `r3.xdc` and `r6.xdc` set, or else by its path (`synth/r3/`,
`nicemon-V4.1.1-r3.bit`). A bitstream that names neither is programmed
with a note. `ARGS=--no-board-check` skips the check, for a board whose
flash is not the usual one. When the check fails, the FPGA keeps the
bridge, and the screen stays blank until the board is programmed.
The bridge holds the UART's TX pin low, and programming over it
sometimes sends the host a stray byte before the `b` notice (#135). So
after the check, `hwtest` programs the board once before it opens the
port, and the boot test programs it again over itself.

For the R3, give `BIT=synth/r3/build/top.bit`. For the Nexys4DDR, give
`BIT=synth/nexys4ddr/build/top.bit`. Its UART is usually `/dev/ttyUSB1`
too. With both boards attached, the `ttyUSB` numbers depend on the order
they were plugged in, so name the port by the cable's serial number, as in
`PORT=/dev/serial/by-id/usb-Digilent_Digilent_USB_Device_<serial>-if01-port0`.

A board that is already programmed can be tested with `tools/hwtest.py
--no-program`, which skips the programming and the whole boot test, the
`b` notice and the checks of the ROM. A bitstream with a ROM, such as
the one of `make r6`, is tested with the monitor in it: the test holds
the core and hides the ROM, as `nicemon.py load` does, for the
programs at 0, and starts the board's own ROM for the programs under
the monitor and for BASIC. It reads that ROM over the link, and runs
`niceemu` on the copy, so that the two run the same monitor and BASIC.
A bitstream without a ROM leaves those tests NOT COVERED.

On Linux, the tools set the serial port's low latency mode when they
open it, which makes the latency timer of the cable's FTDI chip 1 ms,
where it is 16 ms. Each request of the link waits for its answer, so
this halves the run. `hwtest` checks the timer, and where the system
does not show it, as on macOS, the summary names it after NOT COVERED.
After its
checks on the link and the registers, `hwtest` sets the UART to 2000000
baud, the fastest rate of `0xFFFFFF9F`, for the rest of the run, and sets
`--baud` again at its end, so that the board ends as it began. With
`--baud 2000000`, or on a host that lacks the rate, the run stays at
`--baud`. The R6's run takes about two minutes.

### What it prints

It prints one line for each check, and last how many passed. With the
pipelined core, all checks pass on both boards. Each board has checks
of its own: the Nexys4DDR for its LEDs, display, buttons, switches, and
temperature sensor, and the MEGA65 for its real-time clock, its second
SD card slot, and another BASIC in its ROM, which takes writes. A check
that
leaves the board in a state in which every later check would fail stops
the run. Even then the script starts the core from the ROM again, so
that the board is left with BASIC at `READY.`, as the reset
button leaves it, and prints how many passed. A bitstream without a ROM
is left with its core held. If the link does not answer then, it says
so: press the reset button.

### What it checks

It programs the FPGA through the cable alone, with openFPGALoader too, on
every board, and checks the link's `b` notice, and the ROM when the
bitstream has one. Then it hides the ROM and uses the link:

- It writes and reads memory.
- It checks the I2C master: an address with no chip gets a NACK. On the
  Nexys4DDR the temperature sensor's ID reads `0xCB`, and the ROM's
  start left the clock not set. On the MEGA65 the real-time clock
  answers, and the script prints its time and its flags. After the
  ROM's start the clock must be set, unless the real-time clock says
  that it lost its time, which the summary names after NOT COVERED. A
  clock more than five minutes from the host's local time gets a
  WARNING, but does not fail. Then the script sets the real-time clock
  to the host's local time, as BASIC's `TIME` does, and reads it
  back, with the flags that say that it lost its time cleared, so the
  next run covers the clock at the ROM's start.
- It reads 64 words of random numbers at `0xFFFFFF52`, none 0 and no
  two alike, and 64 raw samples of the XADC, the source of noise, at
  `0xFFFFFF53`: each must have a new count, and the low 4 bits of the
  ADC's conversion must change. A dead source shows only there, as the
  words at `0xFFFFFF52` look random whatever is fed in.
  `tools/noise.py` records the samples in a row, with a program on the
  board, and estimates their min-entropy (issue #230).
- It checks that the link drops a packet with a bad checksum, one cut
  short by an ESC, and one with a gap of 300 ms, that the link sends
  a dropped `R` or `W` again, and that an unknown tag gets `e01` and a bad
  payload `e03`.
- It runs `sim/echo.nasm`, checks that the link reaches only its debug
  registers while the core runs, and holds and restarts the core.
- It pauses `sim/pause.nasm`: the `p` notice, the registers and the memory
  while paused, the stopped cycle counter, a console byte kept, going on,
  a write of R1 while paused that the count goes on from, one while
  running that gets `e04`, a hold, and a start paused. While it is
  paused, a write to the shown ROM writes the RAM under it, and the ROM
  keeps its word. That RAM is at `0x40000` plus the address, a
  program's, and at the RAM's size plus the address, also through a
  byte window, and on the Nexys4DDR at `0xFFFF2800` too.
- It writes R0–R15 of `sim/step.nasm`, paused after four steps, with
  one `W` and one at a time: R0 takes none, R14 keeps bit 24, and R15
  is where the core goes on, at a breakpoint, which runs its
  instruction first and stops there on the next pass. It steps to the
  halt, and then gets `e04` for a write while halted and while held.
  The same sequence runs on `niceemu --link`, and every result must be
  the same.
- It uses the FPU at `0xFFFFFF88`–`8F` over the link, with the core
  held: it clears it, divides 1000 by 7, reads the quotient through
  each register, takes the square root, and leaves two values and the
  four flags. Then it runs `sim/fpusum.nasm`, which sums a series
  without end: the status that the program stored at its start is that
  of an empty stack, as a start resets the FPU. It pauses the program
  three times, and steps it to the top of its loop, across its accesses
  of the FPU, where the FPU must hold the sum of the terms that R1
  counts, and nothing else. A hold while the program runs keeps the
  FPU's values, and the link clears them. The expected bits are
  Python's, whose floats are binary64 too, not `niceemu`'s.
- It uses the sound at `0xFFFFFF08`–`0F` over the link, with the core
  held: the synthesizer's status and its FIFO, and on the MEGA65 the
  sample player's rate, its FIFO, its underrun flag, and its reset, and
  on the Nexys4DDR that the player's words read 0 (issue #176). What the
  board plays is checked by ear with `examples_nasm/build/sound.bin`.
- It steps `sim/step.nasm` to its halt and compares the registers after
  each step with `niceemu --trace`.
- It runs `sim/break.nasm` to its breakpoints: in a loop, two at one
  address, one disabled, a step that ends at one, the second word of a
  two-word instruction, a `CALL` of a routine, and a `HALT`, each with the
  `x` notice, R15, and the stop register. Then to its watchpoints: one
  on the reads of the word that `READ` reads, and one on its writes in
  the routine, each with the `w` notice, R15 after the step,
  the address of the step at `0xFFFFFFD6`, and the stop register.
- It checks the size of the RAM at `0xFFFFFF9E`,
  128K words on the MEGA65 and 64K on the Nexys4DDR, and the top word of
  the RAM, sets each baud rate at `0xFFFFFF9F` and reads the link back
  at it, and returns to `--baud`, reads back what `sim/emu.nasm` leaves
  after its halt, with the instruction and event counters as `niceemu`
  counts them, and checks that the cycle counter stops at the halt,
  that the frame counter at `0xFFFFFF10` counts about 60 a second and
  drops a write, and that `0xFFFFFF11` is memory, as in niceemu. It
  checks that the block for input at `0xFFFC0000` holds no key, as no
  one types at the board meanwhile, has the signature `KEYS` at
  `0xFFFC0008`, reads 0 in its reserved words, and drops a write there.
  It holds keys over the link, which a program reads and cannot write,
  and which a clear and a start keep, and releases them.
  It sets the clock of the time of day to the host's time, and checks
  that it is set, and counts as the host's clock does over a start,
  which keeps it.
- It reads and writes bytes and halfwords through the byte windows over
  the link, at a low word and at the top word of the RAM, and runs
  `sim/bytewin.nasm`, whose registers, words, and steps must be
  `niceemu`'s.
- It writes and reads the screen's registers, and checks the mode word
  at `0xFFFFFF87`, which keeps 1, 2, 3, and `0x100` to `0x103` on the
  MEGA65 and 0 on the Nexys4DDR, and bit 9 with each of them, and is 0
  after a clear and for any other mode. On the MEGA65 the palette at
  `0xFFFD2000` and the sprites' words keep the bits of DEVICES.md, the
  reserved words of their block read 0, the words of the high-resolution
  mode at `0xFFFF8000`–`9FFF` keep all their bits and are not the RAM's,
  and a clear makes the block and those words 0.
  It sets the display offset near the end of the screen's memory, in
  the text and, on the MEGA65, in the chunky mode, and the picture that
  `tools/screenshot.py` draws from it, wrapped, must be the one of the
  same words at the offset 0, with the offset kept (issue #201).
  It checks the fonts: the character ROM holds Spleen's `A`, has the
  blocks, as row 0 of `0x80` reads `0xFFFF`, and drops a write, the font
  RAM keeps bits 15..0 of a glyph's words, the font base is kept, and a
  clear makes the font RAM and the base 0.
- It writes and reads the board's registers:
  on the Nexys4DDR the LEDs, RGB LEDs, and display, and that the buttons
  and switches take no write, and on the MEGA65 that they read 0 and take
  no write.
- It checks `FS_CTRL` of the fetch statistics, and runs
  `examples_c/build/primes.bin`, and checks that the microsecond counter is
  the cycles over the clock's MHz.
- Last, it runs programs with `nicemon.py run` and with `niceemu`, whose output
  and exit status must be the same: among them `sim/eof.nasm`, with no
  input and with 1536 bytes of input, which checks the larger FIFO and the
  end of the input, the intro's `hello.nasm` with 100 lines of input that
  it halts without reading, the emulator's `reserved.nasm`, which halts
  on a reserved control word, its `trapsym.nasm` with `--symbols`, its `fpustack.nasm`, the FPU's stack and flags, with the FPU's registers read over the link after the halt, and its `fpudec.nasm`, which prints numbers through the FPU's decimal commands, and
  `examples_c/build/bench.bin` and `bench_win.bin`, but for their cycles,
  whose tables it prints.
  Under the monitor in the board's ROM, it runs the monitor's
  `test/hello.nasm` with `nicemon.py run --monitor` against `niceemu` on
  the copy of the ROM with the program joined, pastes the 600 lines of
  `hello.bin` into BASIC's `LOAD` at the UART's full rate and runs them
  with `SYS 0x40000`, which must return its status, 42, and runs the demo,
  `demo/build/test/demo_test.bin`, with a few keys and its screen. It
  runs a BASIC program's text with `nicemon.py run --bas` against
  `niceemu` on the copy, with the lines and `RUN` in its input, and with
  `load --bas`. The program has a letter in UTF-8, which must reach
  BASIC as its byte of ISO 8859-1. `load --bas` must refuse a line
  without its number, a character that ISO 8859-1 lacks, and a byte
  that is no character, type a text of ISO 8859-1 as it is, and drop the
  blanks before a line's number, and
  all but one after it, as BASIC's `LOAD` does, so that they do not
  count toward its 254 characters. `nicemon.py load` must refuse a
  word beyond the RAM that `0xFFFFFF9E` gives, under the monitor and
  without it.
- Then it runs the demo's self-test, F11, with `nicemon.py run`, and checks that
  its three tests pass. The counters' test checks
  counts of the core's pipeline, not of the ISA, so a core whose timing
  changes fails them. The rest of that screen, the Ethernet station's
  addresses and counts, differs from board to board and is not compared.

With the core held, after the board's registers, it tests the SD card
controller at `0xFFFFFFA0`.
It checks the number of slots, `SD_BUFFER`, `SD_CHUNK`, and all 128
words of the buffer, through the chunks and as the block at
`0xFFFB0000`, and that a slot the board does not have shows
no card. Then for each slot with a card, it starts the card with Init,
and checks its type and last sector. It reads sector 0 twice and the
last sector, and checks that the sector after the last is out of range.
Sector 0 must end in `55 AA`, and be a FAT boot sector, or an MBR whose
first partition starts with one. A write-protected card must refuse a
Write with error 6, which writes nothing; nothing is ever written to a
card. A slot without a card, a card without `55 AA` in sector 0, which
is not formatted, and a card with another file system, exFAT or NTFS,
or a GPT, which the check does not know, are named after NOT COVERED.
For a card with a FAT32 file system, as the monitor finds it, the script
also lists the folder `NICE` itself from the sectors it reads, or finds
that the root has none, and, after the primes, starts the monitor in
the board's ROM and types `DIR SLOT`, whose rows, or error 29, must be
the same;
a card with no FAT32 is NOT COVERED there. On a card with `NICE`, TAB
then completes a name of it: the script types `LOAD "`, the shortest
start of a file's name that no other name has, of a file or of a
directory, and TAB, and the monitor must type the rest of the name, the
closing quote, and a blank, before Ctrl-C ends the line. It does the
same with a directory's name, which the monitor must end with a `/`
(issue #168). A folder with no name of a start of its own is
NOT COVERED. When `NICE` has a folder inside it, the host walks to it
by its path and reads the smallest file in it, as the monitor's paths
do (issue #168), unless that file has more than 1 MiB, which is NOT
COVERED, and `DIR "NAME"` must list it as the host does; then
`CD "NAME"` makes it the current folder, which `CD` alone must name
and `DIR` with no path must list the same, and after `CD "/"`, `DIR`
must list `NICE` again (issue #217). A card with none
is NOT COVERED there. On a card with `NICE`, `nicemon.py sd mkdir` must also say that
the folder is there already, and write nothing, which a write function
that only counts shows. A card without `NICE` is NOT COVERED there, as
`mkdir` would write to it; that write is a check by hand of a release
(`doc/RELEASE.md`, step 4).
On the R3, slot 1 has no card detect, so it is always tried, and fails
without a card.

Then it tests BASIC's part of the ROM's image, `0x2800`–`0x7FFF`
([doc/BASIC_ROM.md](doc/BASIC_ROM.md)): a link's write must stick at
its first word and its last, and not at the monitor's last, `0x27FF`. When the monitor loaded a card's
`BASIC*.ROM` after the configuration, which its line before the banner
says, the ROM must hold that file's words, as the script reads the file
from the card, and the banner must show its version. Without such a
file, or with `--no-program`, that is NOT COVERED. Then it puts the
BASIC that it found into the ROM again, with the version text `HWT` and
"keep", as `nicemon.py load --basic` does, and the banner must show `HWT`; then
the BASIC found goes back as it was. To cover the load from a card,
copy `basic/build/basic.rom` to the card as `BASIC-T.ROM` with
`make sdcard CMD="put basic/build/basic.rom BASIC-T.ROM"` first.
On the Nexys4DDR, whose ROM takes no writes, BASIC's part must drop the
link's write, and the configuration must load no card's BASIC; the rest
is NOT COVERED.

Then it tests BASIC's programs (#114) on the monitor in the board's ROM: it
types each benchmark of `basic/bench/` after a `NEW`, with a line that
keeps the cycle counter and one that prints the cycles since, and
`LIST` and `RUN` must print what niceemu prints, but for the cycles. It
prints each one's seconds, less those of an empty program, as the rows
of the table in [doc/BASIC.md](doc/BASIC.md#the-benchmarks). Then it
types a line with BASIC's `SOUND`, `ENVELOPE`, `VOL`, `SLEEP`, and
`OPM` (#178), which must print no error, and whose note BASIC must have
ended in real time. A last line plays 12000 silent samples with
`SAMPLE`, more than the player holds, and on the MEGA65 BASIC must feed
them in real time with no underrun, while the Nexys4DDR must answer
`No sample player`. A line with `MOVSPR`, `SPRITE`, and `SPRITE OFF`
(#192) must leave the sprites' words and bit 8 of the mode word as
they say on the MEGA65, and answer `No sprites` on the Nexys4DDR.
A line with `SPRCHAR` (#265) must write a full block and a blank of the
character ROM into a bitmap on the MEGA65, and answer `No sprites` on
the Nexys4DDR.
A program with `ON FRAME GOSUB` (#193) must have its handler called 29
or 30 times while `FRAME` counts 30, and 29 to 31 times in a `SLEEP` of
half a second.
A line with `CHAR`, `SCRCHR`, and `SCRCOL` (#196) must write the
screen's words and read them back, one with `SCROLL` (#226) must move a
rectangle of the screen up a row with its colors, and one with `WADD`
and `ROR` (#224) must print a sum that wraps and a word turned.
A line with `GRAPHIC`, `DOT`, `RDOT`, and `PALETTE` (#204) must read
back a pixel of each mode and the palette's color on the MEGA65, one
with `GRAPHIC 3` (#255) a pixel of the picture's last row, where
`GRAPHIC 1` and `PALETTE` must answer `No graphics` on the Nexys4DDR,
and the mode word must read 0 after `READY.` on both.
A line with `FONT` and `CHARDEF` (#270) must read back a glyph of the
character ROM and two rows of its own from the font RAM, with the font
base of each font.
A line with `STR$` and decimals must print 0.05 with one decimal as
0.1, as C does, the number just below it as 0.0, and 0.5 with none as
0: BASIC tells them apart with the FPU's `XMUL`, which no other check
runs on the board.
A line with `IP$` and `MAC$` (#265) must print the addresses of the
station's registers, which it prints in hex beside them.
A program with loops in `PLAY` (#195) must have `RPLAY` count the notes
and the rests of two voices, a third voice that still loops after a
second, and the note after a loop at its time.
A program with `COMPILE` (#219) must print the same from a function
over lines before and after it, at least 4 times as fast after it, and
the line of an error in the code. A sieve with `FOR`, an array, and
`THEN N` (#222) must find 95 primes both ways, and be at least 3 times
as fast compiled. On the Nexys4DDR, whose ROM has no compiler (#279), both
must print the same and be no faster. And CTRL-C must break the code of a
loop without end.
A program with `APPEND#`, `BPUT#`, and `GET#` (#186) must lengthen a
file of 500 bytes on the card in slot 0 to 530, and read back its last
bytes; a card that takes no write, or has no folder, is NOT COVERED.
The cursor keys typed as vim's (#187) must stop at the ends of a line.
Last, with the board's own ROM started, BASIC's program must start at
`0x40000`, with `HIMEM` at the RAM's top below the stack's room, and
below the TLS area on the MEGA65 (#238).

With `ETH=IP`, as in `make hwtest PORT=/dev/ttyUSB1 ETH=192.168.1.65`, and the board's
Ethernet port on this computer's network, it tests the Ethernet station
after all the other checks, which its failures do not stop. It loads
the monitor with the station's address cleared, and the monitor must
get an address from the network's DHCP server on its own, show it after
`READY.`, and answer a ping there. Then it loads
the monitor again, and types BASIC's `IP "A.B.C.D"`
and CR as console bytes over the UART, as a terminal would, and reads
the address back in a pause. It pings the address and checks the
station's counts. Then it starts `nicemon.py tftpd --write` on this
computer, and types BASIC's `SAVE "HWTEST", "IP:PORT"` of a program of
10 lines, whose file must be the program's text as `LIST` shows it,
690 bytes with the numbers right-aligned, and `LOAD`
reads it back, which `LIST` must show. `BSAVE` writes 300 words that a
pause wrote at `0x9000`, whose file must be their lines, and `LOAD`
reads them back over the words cleared, which a pause reads (#155).
BASIC's `UDP SEND` sends a datagram to a socket of this computer, which
answers, and `UDP$` must take the answer (#194). A program of `TCP
LISTEN` that it types must echo 3000 bytes that a socket of this
computer sends to port 6511, and `TCP OPEN` must connect to a socket
that listens on this computer, send to it, and take its answer (#207).
On the MEGA65, `SSHKEY$` must give the fingerprint of the card's
`NICE/SSH/HOSTKEY`, and a program of `TCP LISTEN` with `SSH` must serve
OpenSSH's `ssh` of this computer on port 6512, on a terminal of 80 by
24: `ssh` must see the same fingerprint, log in, get its keys back, and
end with the status 0, and `TCPCOLS` and `TCPROWS` must give the size.
A card with no key must give `No SSH host key`, and the summary names
the login after NOT COVERED; the Nexys4DDR must say that it has no TLS
(#245). BASIC's `TCP OPEN` with `SSH` then connects to OpenSSH's `sshd`,
which this computer runs with a key of its own: `TCPKEY$` must give the
key's fingerprint, and `DS$` that `sshd` refused the login. The Nexys4DDR
loads the client, `SSH.BIN`, from `nicemon.py tftpd` first (#250). A
computer with no `sshd` names it after NOT COVERED. A firewall of this computer that blocks UDP or TCP from the board fails
these checks. It pauses the monitor over the link on TCP and reads the address again.
`sim/udp.nasm`, loaded over TCP, must answer a UDP datagram to port 4511
through the port for Ethernet frames. Then it runs the programs above,
the monitor's, and the BASIC program, with `nicemon.py run --eth`.
Then `monitor/test/tcphw.nasm`, under the monitor, connects to a socket
of this computer, which echoes 16 KB; then it listens on port 4600,
where this computer connects, and the same echo runs. Last, it types
BASIC's `DHCP`, which must give the station an address that a
ping answers, and `NTP` with the offset of the host's local time,
which must set the clock to the host's time within 2 seconds, and
then `HTTP$` of `https://wttr.in`, whose certificates the TLS client
must pass with the anchors of the ROM, where the Nexys4DDR must say
that it has no TLS. The address must be
free on the network. If no frame at all reaches the station during the
ping, the board has no Ethernet connection, or the address is not on
this computer's network: the rest is not run, and the summary names it
after NOT COVERED, which does not fail the run. A network with no DHCP
server, or with no time server that answers, is named there too, and
so are a host of HTTPS that cannot be reached, and a BASIC of a card's
`BASIC*.ROM` that knows no HTTPS.
Without `ETH`, the summary names the Ethernet station there.

The reset button is not tested: press it with a terminal open, and the
`b10` notice comes again. Nor is card detect: take a card out, and the
present bit of `SD_CSR` falls.

## The tools and niceemu

`make tftptest` runs `tools/tftptest.py`. It checks `tools/nicemon.py tftpd`
with a client of its own: files of 0 to 140,000 bytes, a name in
another case, listings, the errors, a symbolic link out of the folder,
a lost and a duplicate ACK, a packet of another port, and an ERROR from
the client, which ends the transfer. A second server, with `--write`,
takes files of 0 to 140,000 bytes, replaces one, refuses names and a
mode, and gets a lost DATA, a DATA twice, a lost last ACK, a packet of
another port, an ERROR from the client, and a client that stops,
after which no file is there; `curl -T` writes a file too, when curl
has TFTP. Then it runs the monitor of the tests in `niceemu` with
`--eth-udp`, whose frames go to a bridge in the script that answers
ARP for 10.0.0.2 and passes its datagrams to the server with
`--write`, and checks that `DIR` lists the folder, `LOAD` loads a
program, and shows an ERROR, and that `LOAD` skips the lines of a file
with a byte that is not printable ASCII or with text after 76
characters. `SAVE` and `BSAVE` then write files that the script finds
on the host, and `SAVE` to the server without `--write` gets its
ERROR. It takes about four seconds.

`make tcptest` runs `tools/tcptest.py`, the test of TCP, its clients
and its servers, the entries 26 to 31 (issue #111). It has two parts.

- The first runs `monitor/test/tcp.nasm` under the monitor of the
  tests in `niceemu` with `--eth-udp`. Its frames go to
  `tools/lib/tcppeer.py`, a small TCP stack of its own at 10.0.0.2.
  Each port of the peer has a script, which does what a real stack cannot be
  made to do. The cases are an echo; a close by either side; a refusal;
  a RST and a FIN in the middle; a read of no bytes while the peer's
  wait after its FIN; a RST, a SYN, and an old ACK during
  the handshake; a close with bytes not read; an abort during a close;
  no MSS option, and a small MSS and window; a zero window, from either
  side; segments out of order, twice, lost, with a bad checksum, and in
  a burst that the queue cannot hold; four connections and a fifth;
  the budget of the windows; the wrap of the clock; a new IP address;
  and the errors of each entry. Then the program listens, and sends
  the peer a datagram that names the case, so that the peer connects:
  a close of a handle that listens; data in the ACK that opens, and
  bytes sent while listening; an ACK to the port, and a SYN to a port
  where nothing listens; a close by the board first, with the peer's
  FIN again; two handles on a port, with a third peer passed over until
  one listens again; and a RST, the SYN again, and a wrong ACK in
  SYN-RECEIVED. It checks what the program stores, and every segment
  that the peer saw. Then it runs `monitor/test/tcp_c.c`, which calls
  the entries from C through `mon_c.nasm`, and
  `monitor/test/tcphw.nasm`, the program of `make hwtest`, as a client
  and as a server. This part takes about 15 seconds, in real time.
- The second runs `monitor/test/tcpt.nasm` with `--step-time`, one
  case a run, and with `--eth-in` and `--eth-out`. A frame of
  `--eth-in` arrives right after the frame it answers, so the script
  runs a case again with the answers to the frames that the last run
  sent, until it needs no new one. Between its polls the program writes
  the time to the next one to `TIME_SKIP`, `0xFFFFFF5F`, which `niceemu`
  with `--step-time` counts at once, so minutes take a second. It
  checks the SYN's 15 seconds, the 120 seconds of giving up, the 60
  seconds after our FIN, the probes of a zero window out to 60 seconds,
  a connection idle for 4300 seconds, past a wrap of the microseconds,
  and the SYN-ACK's 15 seconds, after which a handle listens again. The
  last case sends segments whose IP length is too short for their
  headers, which the monitor must pass over at once: the case has a
  step limit of its own, which a sum over a wrong length runs into.

`make httptest` runs `tools/httptest.py`, the test of the monitor's HTTP
client, the entries 73 to 76 (issue #247, [doc/HTTP.md](doc/HTTP.md)). It
runs `monitor/test/http_c.c` under the ROM of the tests in `niceemu` with
`--eth-udp`, against the peer of `tools/lib/tcppeer.py`, with servers of
HTTP on two ports, and of `tools/lib/tlspeer.py`, with HTTP over TLS on
two. The program reads some 80 URLs, fetches each, and prints the
result, the status, the length, the redirects, the alert, the URL at the
end, the `Location`, and the body with a sum of its bytes, which must be
what the case says. The cases are pages up to the close and up to
`Content-Length`, 20000 bytes read 700 and 7 at a time, long headers, a
status of 100 before the answer, chunks of many sizes, and damaged or
cut short, answers that are not HTTP, each form of a `Location`, from
`//HOST` to `../`, five redirects and a sixth, those that are not
followed, among them one from `https://` to `http://`, and URLs that
cannot be used. Then it runs some of them on `build/rom_test_32k.bin`,
where `https://` fails, as on the Nexys4DDR. It needs Python's
`cryptography`, and takes about five seconds.

`make tlstest` runs `tools/tlstest.py`, the test of the TLS client, the
entries 46 to 50 (issue #235). It runs `tls/test/tlsnet.nasm` under the
ROM of the tests in `niceemu` with `--eth-udp`, as `make tcptest` does,
against `tools/lib/tlspeer.py`, whose TLS servers run on the ports of
`tcppeer.py`. Python's `ssl` serves the cases of a real server: the
client's traffic secrets against the server's key log, 64 KB echoed in
records of every size up to 16 KB, a page up to the server's
`close_notify`, a second `tls_open` while one is open, and a server with
no group in common, whose alert ends `tls_open`. `Raw`, a server of its
own records, breaks the protocol in 15 ways, among them a
CertificateVerify that does not fit, and sends 10 chains whose
certificates do not pass, a wrong name, none, an expired leaf, an
unknown root, a changed signature, a critical extension, a chain too
deep, a leaf and a CA whose `extendedKeyUsage` has `clientAuth` alone,
and a Certificate message of 17000 bytes, over two records, more than
the client has room for, each of which must end `tls_open` with its
error and its alert. It sends good flights in records of 50 bytes, with
padding, with a KeyUpdate after them, under two CAs, with a cross-signed
root, and with a critical `extendedKeyUsage` of `serverAuth`, and
`tls_open` with no clock fails before a byte is sent. The test's root is
`NICE/ROOTS/TEST.DER` of a card image that `tlspeer.py` makes with
`mkfs.fat` and mtools, in slot 0. It needs Python's `cryptography` for
the certificates, and takes about a minute. Then it runs
`basic/test/tls.py`, BASIC's statements with TLS, `TCP OPEN`'s `TLS` and
`HTTP$` with `https://` and port 443, against servers of `tlspeer.py` on
both ROMs of the tests, with the card of the test's root: pages, an echo
on a channel, with rings of its own too, a page read up to the state 3
of `TCPSTATE`, a second connection while one is open, the errors of a
server with no group in common, a changed record, and an alert after the
handshake, each with its `DS`, and on `build/rom_test_32k.bin` `DS` 70,
as on the Nexys4DDR.

`make sshtest` runs `tools/sshtest.py`, the test of the SSH server
(issue #245, [doc/SSH.md](doc/SSH.md)). It runs `tls/test/sshnet.nasm`
under the ROM of the tests in `niceemu` with `--eth-udp`, with a card
whose `NICE/SSH/HOSTKEY` is a key that `ssh-keygen` makes. The program
serves 31 sessions, a port for each, 4 at once, and echoes what comes
until the client's EOF. The clients of `tools/lib/sshpeer.py`, on the
ports of `tcppeer.py`, check the server's signature and its keys, which
must be theirs, log in with `none`, open a shell, get their bytes back,
and see the exit status and the channel's close: 64 KB in one piece, in
pieces of 7 bytes, with a guessed packet that the server drops, as the
client's first exchange is another, or the same by its other name, with
one that the server takes, as the guess is right, a
version line that ends in LF alone, a window of 1000 bytes, a key
exchange again, requests that the server refuses, a password first, and
a name too long. The last has TCP rings of 512 bytes, as BASIC's are,
and its client closes its TCP window, as a board whose ring is full: the
echo then waits in the session's packets to send, and the server must
still read the client's data, and answer its request once they went, or
two boards that both send would wait for each other for ever. Others
break the protocol: an algorithm missing, no
strict KEX, no `ssh-ed25519`, a changed byte, a packet too long, a
message out of place, a version line of SSH 1, a drop in the middle, a
point of a small order, a disconnect, data past the window, on another
channel, or before there is one, and two key exchanges at once. Two
stop, before the key exchange and before the shell, which ends the
handshake after 30 seconds. Each must end with its error, the connection
closed, and the secrets cleared. OpenSSH's `ssh`, through a bridge from a
port of the PC, must get 64 KB back with `RekeyLimit=16K`, and end with
the exit status 0. Each call of an entry
must take at most 1.2M steps of the CPU. It needs Python's
`cryptography`, `ssh`, `ssh-keygen`, `mkfs.fat`, and mtools, and takes
about 40 seconds. Then it runs `basic/test/ssh.py`, BASIC's `TCP LISTEN`
with `SSH` and `SSHKEY$`, for some 40 seconds more: a program that echoes
on 4 channels at once, one of them to OpenSSH's `ssh`, clients that fail,
each with its `DS`, a close, resets, and the heap's words after them, a
`TCP CLOSE` and a failure that do not wait for a client that keeps its
side of TCP open, the closes that a typed line's end, `END`, and a
program's end go on with (#271), a card with no key, and
`build/rom_test_32k.bin`, whose `DS` is 70.

It also runs `tools/sshcltest.py`, the test of the SSH client (issue
#250), some 40 seconds: `sshnet.nasm` built as `sshcl.bin`, whose 36
sessions connect to the hosts of `sshpeer.py`. They echo as above, with a
banner, lines before the version, a key exchange again, and a TCP window
that closes, and break the
protocol: a signature that does not fit, another key in a later exchange,
a login, a channel, or a shell refused, a changed byte, a packet too long,
and a stop in each phase. OpenSSH's `sshd` must get through the exchange,
with its key's fingerprint, up to its refusal of the login.
Last, `basic/test/sshcl.py` tests BASIC's `TCP OPEN` with `SSH` and
`TCPKEY$` in some 5 seconds, on both ROMs, with `SSH.BIN` from a card on
`build/rom_test_32k.bin`: against the hosts of `sshpeer.py`, each failure
with its `DS`, with `SSH.BIN` not loaded, with a word changed, and with
`HIMEM` above it, and between two `niceemu`s, the client in one, and
BASIC's own server in the other.

`make sdtest` runs `tools/sdtest.py`. It makes images of a card with
`mkfs.fat`, `sfdisk`, and `mtools`: FAT32 on the whole card, with a
short file, an empty one, a long name, a file of 40 clusters, a
fragmented one, and a subdirectory in `NICE`; FAT32 in a partition of
an MBR; one with no `NICE`; FAT16; a boot sector without its signature;
and a long name that is a path, `../evil.dat`. On a held core in
`niceemu --link`, `nicemon.py sd ls` must list `NICE` with its sizes and
long names, `get` must give each file's bytes, by either name, and
under the 8.3 name when the long name is a path, and the errors must be
the monitor's. On a running core, `sim/sdhold.nasm`, which has read
a sector, the tool must leave the core running and `SD_LBA`,
`SD_CHUNK`, and the buffer as they were, and refuse a card that the
program has not started up, and another slot, which `--hold` reads, with
the program started again. After a `put` on a running core, `ls` and
`get` start the card up, and leave it not ready for the program. Then `put` and `del` write copies of the
images, each checked with `fsck.fat -n`, `mdir`, and `mtype`: new files,
an empty one, one of 60 clusters, a file truncated shorter and longer,
deletions with long names, 20 files that grow the folder by a cluster,
freed clusters taken again, a full card, and a write-protected one, and
the errors of names and of read-only files. `mkdir` makes `NICE` on the
card without it, and says that it is there the next time. `format`
writes one FAT32 partition with the folder and the label on a blank
image, which `fsck.fat` checks, and is refused on a card that has a
file system unless `--force` is given. It refuses, and leaves as it
was, a card with the MEGA65's system partition unless `--system` is
given, one that is too small, and a write-protected one. On a running
core, `put` must leave it running, with `SD_LBA`, `SD_CHUNK`, and its
slot as they were and the card not ready, twice in a row, also when the
card is in another slot than the program's, and `put --hold` must start
it again from reset. Last, the monitor of the tests lists the card, a
BASIC line is typed, and the tool puts two `.bin` files, after which the
line is still there, and the monitor lists them and loads one; the tool
deletes it, and a program with a file open gets error 28 from it after
a `put`. With `--hold`, the `put` starts the monitor again, and the
line is gone. Then come the paths to the folders
inside `NICE`: `ls` of a folder, `get`, `put`, and `del` through a
path, `mkdir` of a folder inside `NICE`, `rmdir` of empty ones, which
is refused for one with a file in it, the errors of each kind of bad
path, and the monitor of the tests, which lists the folder that the
tool made, and loads and saves files in it, and, after `CD` into it,
loads by its plain name a file that the tool put there (issue #217).
Then `nicemon.py nbd` serves a card while
`sim/sdhold.nasm` runs, to a client of NBD in the script: an
`NBD_OPT_GO` whose list of requests is cut short, which is refused, the
handshake with `NBD_OPT_GO` and with `NBD_OPT_EXPORT_NAME`, reads of
whole sectors and of parts, a read past the end, and the writes that
`mtools` made on a copy, in parts of sectors. A write longer than the
server takes is refused with no wait for its data, and ends the
connection, and the next one is served. After them the card must be
that copy and pass `fsck.fat -n`, and the core must start again from
reset. With
`--read-only`, a write is refused, and the held core stays held. It
takes about 40 seconds, and CI runs it.

`make linktest` runs `nicemon.py run --tcp` on `niceemu --link` against plain
`niceemu`, without a board, for the programs that `make hwtest` compares,
the monitor's with `--monitor --rom`, a BASIC program's text with
`--bas --rom`, the demo with `--monitor --rom`, its self-test, and nice_cpu's benchmark when `make examples` has
built `examples_c/build/bench.bin` and `bench_win.bin`, with `tools/linktest.py`. It runs hwtest's
checks of bad packets, of the pause, of the step, of the breakpoints,
of the writes of the registers, and of the FPU on `niceemu --link` first, and then
what `nicemon.py mon` adds to nice_cpu's debugger: a load, the check of the
board's memory, at a load and before the link opens, its `help`, which
must have a line for each command, and the Enter key
of its console, which must run the monitor's line; that check runs
`nicemon.py mon` in a pseudo-terminal. nice_cpu's `make
-C debugger test` checks the debugger's commands, and the parsing of
`--tcp [HOST:]PORT`.
Last, it runs `hello.nasm` with `nicemon.py run --tcp 127.0.0.2:PORT` on
`niceemu --link 127.0.0.2:0`, the form for a `niceemu` on another
computer; 127.0.0.2 is loopback on Linux, and elsewhere the check is
skipped. Then it checks the flag "keep" of BASIC's image
([doc/BASIC_ROM.md](doc/BASIC_ROM.md#the-tools)), with a card in
`niceemu`'s slot 0 that holds BASIC's image of `build/rom.bin` as
`NICE/BASIC-T.ROM`: `niceemu` alone loads the card's BASIC at the cold
start, a run with `--tcp` loads `build/rom.bin` with "keep" set, so
that its monitor loads none, and `load --basic` refuses `niceemu`, which
has no ROM. `nicemon.py run` must also refuse `-i`, the old name of
`--input`, which V3.1 removed. CI runs it.

`make screenshottest` runs `tools/screenshottest.py`, the test of
`tools/screenshot.py` (issue #199). nice_cpu's `emulator/test/snap.nasm`
leaves a screen that every mode can show, with sprites over it, some
partly off an edge and some behind others, and three bytes of its
console choose the mode, the sprites, the attributes of the text, and
the cursor. For the text and each of the three modes of pixels, each
with and without the sprites, and for the text with its attributes, the
picture of `screenshot.py` must be the frame of `niceemu --snap` in
every pixel, and with `--debugger` above the strip's 4 rows. Then the
program runs on `niceemu --link` with `nicemon.py run --tcp`, and
`screenshot.py --tcp` must draw the same pictures from the words that
the link reads, as on a board, with and without `--debugger`. Last,
on the same `niceemu --link`, `hwtest.py`'s `test_screen_offset` sets
the display offset near the end of the screen's memory, in the text
and in the chunky mode, and the picture that `screenshot.py` draws from
it, wrapped, must be the one of the same words at the offset 0 (issue
#201). It takes about three seconds, and CI runs it.

`make viewtest` runs `tools/viewtest.py`, the test of `nicemon.py view`
(issue #249, [doc/VIEW.md](doc/VIEW.md)). It has a WebSocket client of
its own in the place of the browser. The program and the cases of `make
screenshottest` run on `niceemu --link` under the bridge, and for each
case the picture of the words that the page gets, and the page's own
drawing in Node.js, must be the frame of `niceemu --snap` in every pixel.
Then `tools/viewtest.nasm` shows the bytes and the keys that it gets, and
the test checks the keys and their release, typed text with a letter of
ISO 8859-1, a font that a program
selects, the display offset, a hidden page, a second page, the share of
the pauses, and the end by a signal. Last come the tables of the keys,
the frames of the WebSocket, and the handshakes, of which those of other
websites are refused. Without Node.js the drawing is left out, with a
line that says so, but not in CI. No test runs the page in a browser: do
that by hand after a change of `tools/view/page.mjs`. It takes about ten
seconds, and CI runs it.

`nicemon.py run` matches `niceemu` in the details too. It accepts
`--no-cycle-counter` and ignores it, as the cycle counter always runs. A
missing or unreadable input file, `.bin` file, or serial device stops
`nicemon.py run` with a message before it touches the core, and so does an input
file that is a directory. A usage error, such as an unknown option, exits
with status 1, as in `niceemu`. Each option must stand alone, with its value
as the next argument, so `--sym` and `--dump=1:2` are errors in both.
Its options are niceemu's long ones, and niceemu's `-2004` is
`--ide2004`, so `-i`, `-d`, and `-s` are errors in `nicemon.py run`. When stdout closes early, as with `nicemon.py run ... | head`,
`nicemon.py run` exits quietly with status 141, as `niceemu` does.

## The examples

The examples are in three folders, each with a Makefile and a README
that says how to build and run them: [examples_c/](examples_c/README.md),
[examples_nasm/](examples_nasm/README.md), and
[examples_basic/](examples_basic/README.md). `make examples` builds
them, and gathers their `.bin` files with the `.bas` files of the
third, and with the SSH client for the Nexys4DDR, `ssh.bin`, in
`build/examples/`, which `make tftpd` serves and
`tools/release.py` zips as the release's `examples-TAG.zip`.

`examples_c/Makefile` builds the C examples with the steps of
`nice_cpu/runtime/README.md`, for `examples_c/primes.c`:

    make -C nice_cpu/runtime/libc libc.a
    clang --target=wasm32 -mbulk-memory -O2 -ffreestanding -nostdlibinc \
        -isystem nice_cpu/runtime/libc/include -nostdlib \
        -Wl,--no-entry -Wl,--export=main -Wl,--stack-first \
        -Wl,-z,stack-size=4096 -Wl,--initial-memory=65536 \
        -o primes.wasm examples_c/primes.c nice_cpu/runtime/libc/libc.a
    nice_cpu/translator/nicewasm.py --byte-windows --trust-alignment \
        -o primes.nasm primes.wasm
    cat nice_cpu/runtime/start_wasm.nasm primes.nasm nice_cpu/runtime/lib.nasm \
        nice_cpu/runtime/muldiv_mpu.nasm nice_cpu/runtime/float_fpu.nasm \
        > primes_full.nasm
    nice_cpu/assembler/niceasm.py -o primes.bin primes_full.nasm

`--byte-windows` makes each byte or halfword load and store one `MOVE`
through the byte windows of [nice_cpu's DEVICES.md §9](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#9-byte-windows), which the board and
`niceemu` have, and `--trust-alignment` takes an access to be aligned as
its hint says (nice_cpu's translator README). `float_fpu.nasm` is the float
library, which computes on the FPU, and which a program that calls `scanf`
needs, as `primes.c` does, and `bench.c` does not. With plain `start_wasm.nasm`, a wasm trap, such as an access outside the
linear memory, halts the core without a word, and only `nicemon.py run --symbols`
shows the trap. `nice_cpu/translator/nicebuild.py -o primes.bin
examples_c/primes.c` does all of these steps in one command, and by default
it joins the trap report instead: `start_wasm_trap.nasm` at the start and
`trapmsg.nasm` at the end. Then a trap prints a line such as `trap 2:
memory access out of bounds at 00003dc9` before the core halts. The Makefile
keeps the plain start, so that `bench.bin` is laid out as in nice_cpu's
testbench, and its cycles compare with those below.

`make examples` also builds `examples_c/build/weather.bin`, the weather
display of [examples_c/README.md](examples_c/README.md), with `nicebuild.py
--monitor`, as a program for the monitor at `0x40000` that calls the
network's entries from C. `make weathertest` checks it, and the other
examples that run in `niceemu`:

- `make -C examples_c test` builds `examples_c/test/weather_test.c` with the
  host's `cc`, and checks the parse of `weather_parse.c` with the
  answers of `examples_c/test/*.http`, two of which wttr.in gave (a good
  one, and a place it does not know), and the others written by hand:
  a place with a `ü`, a redirect, lines that end in LF alone, and a text
  that is not the weather. It checks the settings, the URL, and the UTF-8
  too. The other answers there, cut short or not HTTP, are for
  `tools/weathertest.py`.
- `make -C examples_nasm test` runs `examples_nasm/sound.nasm` and
  `hightone.nasm` under the monitor of the tests in `niceemu`, with
  `--step-time` and `--pcm-wav`, and checks that each returns, and that
  the sample player's WAV file has the length that it should.
- `make -C examples_basic test` runs `examples_basic/sieve.bas`, which
  loads `sieve.bin`, assembled from `sieve.nasm` beside it, above its
  `HIMEM`, under the
  monitor of the tests in `niceemu`, with a card that holds both, and
  compares its output with `examples_basic/test/sieve.expected`. Then
  it types `examples_basic/chess.bas` into BASIC in `niceemu`, plays
  three moves of white against it with the board as text, and compares
  its output with `examples_basic/test/chess.expected`, and again with
  the board drawn, with the Nexys4DDR's size of the RAM, and compares the
  screen and the pieces in the font RAM with
  `examples_basic/test/chess_board.expected`. It types
  `examples_basic/connect4.bas` as well, plays a game of red against
  it with the board as text, a move of another, and `Q`, and compares
  its output with `examples_basic/test/connect4.expected`, and plays
  the first game again with the board drawn, with the Nexys4DDR's size
  of the RAM, and compares the screen and the disc in the font RAM with
  `examples_basic/test/connect4_board.expected`. It types
  `examples_basic/gomoku.bas` too, plays a game of black against it
  with the board as text, with moves that it refuses, `Q` in another
  game, and `N`, and compares its output with
  `examples_basic/test/gomoku.expected`, and plays the first game
  again with the board drawn and the cursor keys, with the Nexys4DDR's
  size of the RAM, and compares the screen and the stone and the
  lines in the font RAM with `examples_basic/test/gomoku_board.expected`.
  It types `examples_basic/hex.bas` three times: it plays red against it
  as text, with a swap and moves that it refuses, lets it play itself to
  the end, and plays a game with the board drawn, with the Nexys4DDR's
  size of the RAM, and compares them with `hex.expected`,
  `hex_self.expected`, and `hex_board.expected` in `examples_basic/test/`.
  Then it plays
  `examples_basic/twinkle.bas` in `niceemu` with `--wav`, compares the
  verse that it prints with `examples_basic/test/twinkle.expected`, and
  checks that its sound lasts 21 to 23 seconds, and
  `examples_basic/tunes.bas` as well, with
  `examples_basic/test/tunes.expected` and 48 to 52 seconds. Last, it
  runs `examples_basic/mandelbrot.bas` in `niceemu` with `--step-time`,
  presses a key when the picture is done, and compares the time that it
  prints, and a sum of the picture's pixels, with
  `examples_basic/test/mandelbrot.expected`, `examples_basic/mandelfn.bas`
  as well, with `examples_basic/test/mandelfn.expected`, which has the
  same sum, and
  `examples_basic/mandelc.bas` as `sieve.bas`, with `mandelc.bin`,
  built from `mandelc.c`, on a card, and
  `examples_basic/test/mandelc.expected`. Then it types
  `examples_basic/tennis.bas` into BASIC in `niceemu` with
  `--link`, and `examples_basic/test/tennis.py` plays a whole game
  against the computer, which it must win: it stops the game once a
  frame with a watchpoint on a sprite's position, reads the sprites, and
  holds the keys down over the link. Then it plays a game of two
  players, and checks that the keys of each move that player alone.
  At the same time, `tennis.py --font` plays both games as a board
  without sprites draws them, with the Nexys4DDR's size of the RAM, and
  checks each pixel of the ball and the players in the font RAM.
  `examples_basic/test/tennis_online.py` plays the online game on two
  `niceemu`s with `--eth-udp`, and is the wire between them: it steps
  both a frame at a time, and passes the datagrams on, or drops or delays
  them. Its parts, on boards of their own, run side by side, one for two
  processors: that the guest shows the host's pictures, that each
  player's keys, P, and N work, for a board without sprites as the host
  and as the guest too, also with a tenth of the datagrams lost,
  that a silence of 2 seconds stops the game and one of 10 ends it, that
  a player leaves and comes back, a board that answers no ARP, and the
  messages for the same MAC address, the same IP address, and none.
  `examples_basic/test/billiard.py`
  shoots at the balls of `examples_basic/billiard.bas` the same way, and
  compares where they are in each frame with its own model of the
  physics, and the lines of the aim too. Last, it types
  `examples_basic/maze.bas` with the exit next to the start, plays
  level 2 with a hint until it escapes, with the Nexys4DDR's size of
  the RAM, and compares the screen, the bricks in the font RAM, and the
  player's sprite with `examples_basic/test/maze.expected`.
- `tools/weathertest.py` checks first that the program ends 1K words
  below `0x4E000`, the variables of the Nexys4DDR, so that it fits in the Nexys4DDR's memory with its
  page of wasm memory. Then it runs the program under the monitor of the
  tests in `niceemu`, with a card that holds `NICE/WEATHER.CFG` and
  `tools/lib/tcppeer.py` as the HTTP server at 10.0.0.2. Each case runs
  to a step limit, and the script reads the screen's words, so that the
  codes of the arrows are checked too: the weather, with
  the font RAM shown and empty before the start, into which the program
  copies the character ROM, the time of the large clock, read back from
  the pixels of its glyphs in the font RAM, a redirect to `ftp://`, a status of 500, an answer of
  another format, cut short, or not HTTP, a refused connection, a line of the settings not understood,
  a settings file of more than 1024 bytes, and one of 1024, the place
  typed when there is no file, ESC and Q back to the monitor, and a
  character ROM with no blocks, `niceemu --no-font`, where the program
  asks for the core of V2.6. Then it runs
  `examples_basic/weather.bas` the same way, with `WEATHER.BAS` on the
  card, under the monitor of the tests alone: the keys load the
  program, type its line of the server, and `RUN` it. It checks the
  same screens as for `weather.bin`, with `DS$` as the error's text,
  and `HTTP$`'s request, the answers cut short and not HTTP too, a body
  too long for a string, a server's name with no DNS server, for which
  the program runs `DHCP`, the answers with lines that end in LF alone
  and with a `ü` in the place, a place in UTF-8 with the units `u`,
  another port, and Q back to BASIC. Then come the news, from a TLS
  server of `tools/lib/tlspeer.py` on port 443 with a feed of RSS in
  the form of the BBC's: the request, and the ticker's text, which it
  reads back from the sprites' words, the headlines out of `CDATA`,
  with entities, and with UTF-8's quotes and dash, one after the
  other, and its colors, and on `build/rom_test_32k.bin`, with no TLS image,
  the weather with `No TLS or SSH on this board` in the box. Last, both
  programs follow a redirect to `https://`, and `weather.bin` has
  `https://` in its settings, also with no root on the card, and with no
  TLS image. It needs
  Python's `cryptography`, and takes about 150 seconds, in real time.

`make examples` also builds `examples_c/build/bench.bin` from nice_cpu's
benchmark, `nice_cpu/bench/bench.c`. It runs six phases, each a known
kernel, and prints the instructions and cycles of each, its result, and
whether that is the expected one. It reads no input, so `tools/nicemon.py run`
runs it:

    tools/nicemon.py run --eth 192.168.1.65 examples_c/build/bench.bin

The instructions are the same as on the emulator. The cycles were
measured on the R6 with the pipelined core at nice_cpu V3.3, and `make
hwtest` prints them for the core it tests. They are beside those of
nice_cpu's own testbench for the pipelined core (`bench/README.md`):

| Phase | Instructions | Cycles on the board | In nice_cpu's testbench |
|---|---|---|---|
| `rng64` | 51745 | 78473 | 78473 |
| `crc32` | 63513 | 80760 | 80760 |
| `bst` | 297821 | 399301 | 400325 |
| `heapsort` | 299418 | 371155 | 371155 |
| `vm` | 840047 | 1224162 | 1224162 |
| `strings` | 101282 | 160510 | 160510 |
| total | 1653826 | 2314361 | 2315385 |

The board takes the same cycles, or 1024 fewer in `bst`, and at 100 MHz
the benchmark runs for about 23 ms.

`bench.bin` is built without the byte windows, so that it compares with
nice_cpu's testbench, and `examples_c/build/bench_win.bin` is the same
benchmark built with them, as `primes.bin` is. On the R6 with the
pipelined core at nice_cpu V2.0, the two options save 14.7% of the
instructions and 10.2% of the cycles, as a read of a byte or a halfword
through the windows takes a cycle more than one of a word:

| Phase | Instructions | With the windows | Cycles | With the windows |
|---|---|---|---|---|
| `rng64` | 51746 | 50202 | 82060 | 80503 |
| `crc32` | 63514 | 50966 | 80762 | 68211 |
| `bst` | 297825 | 273040 | 401861 | 378101 |
| `heapsort` | 298396 | 297372 | 378646 | 369976 |
| `vm` | 840049 | 664042 | 1232167 | 1068147 |
| `strings` | 101281 | 74417 | 163090 | 133988 |
| total | 1652811 | 1410039 | 2338586 | 2098926 |

## The timing badges

The badges claim that nice_cpu's core meets timing at 100 MHz in a MEGA65
build, the R6 bitstream, and at 90 MHz in a Nexys4DDR build, here, built
with Vivado. nice_cpu shows the badges, and this repository is the proof.
`make bump TAG=V1.0`, which runs `tools/bump.py`, checks that the tree is
clean and on `main`, moves the `nice_cpu` submodule to the tag, builds
`niceemu`, runs `make test`, and builds the R6 and Nexys4DDR bitstreams
at once, each with its output in `build/logs/r6.log` or
`build/logs/nexys4ddr.log`. A Vivado crash, as the Nexys4DDR's build
has now and then, is built once more, and a failed build ends the
other. The R6 is built with `FLOW=timing`, as its Makefile has it,
for it misses 100 MHz with Vivado's default directives since nice_cpu
V2.0. The Nexys4DDR is built with the default directives, and if it
misses timing, again with `FLOW=timing`. A badge of `FLOW=timing` says
so.

It writes three files at the top level and commits them, after a commit
of the submodule bump. `badge-mega65.json` and `badge-nexys4ddr.json` are
the badges in the shields.io endpoint format, labeled `MEGA65 100 MHz`
and `Nexys4DDR 90 MHz`: `V1.0 met` in green, `V1.0 met (timing flow)`,
or `V1.0 failed (WNS -0.12 ns)` in red. `verified.json` is the full
record: the nice_cpu tag and commit, the Vivado version, WNS, TNS, and
the hold and pulse width slacks, the worst paths into and out of the
core, the clock, the board, the flow, and the date, for the R6 at the
top level and for the Nexys4DDR under `nexys4ddr`. The paths into and out of the core
come from `build/core_in.rpt` and `build/core_out.rpt`, which every build
writes, and nice_cpu sets its budget for the core's ports from them.

A timing miss is a result, and the red badge is committed, beside the
other board's. A failed build
or test is not: the submodule goes back to where it was, and nothing is
written. A board built before the failure keeps its measurement in its
`build/bump.json`, with the tag and the commits, and the next run of the
same bump reads it instead of building that board again, so a failure of
the Nexys4DDR's build does not cost the R6's. The script pushes only with
`ARGS=--push`, for a push publishes
the badges. `tools/bump.py V1.0 --reports synth/r6/build
--nexys-reports synth/nexys4ddr/build` prints the files for the reports
of earlier builds, and changes nothing. Vivado
does not run in CI, so neither does this.

## Releases

[RELEASE.md](doc/RELEASE.md) is how to make a release, with `make release`,
and [RELEASE_NOTES.md](doc/RELEASE_NOTES.md) has what changed in each.
