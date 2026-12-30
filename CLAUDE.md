# CLAUDE.md

NiceMonMEGA65 runs the NICE CPU (the `nice_cpu` submodule) on the MEGA65
R3 and R6 boards, the main target. The Digilent Nexys4DDR also builds,
with UART, VGA, a PS/2 keyboard, and its LEDs, seven-segment display,
buttons, and switches as registers. The system has:

- nice_cpu's debug link (`nice_cpu/doc/DEBUG.md`,
  `hdl/src/debug_link.vhd`) on the debug UART, and over TCP on the
  boards' Ethernet ports.
- A text display on VGA and HDMI, with the graphics modes and the
  sprites on the MEGA65.
- A ROM at address 0 of three images: the monitor, a QMON-like hardware
  abstraction layer for programs at `0x40000`; BASIC at `0x2800`; and,
  on the MEGA65 alone, a TLS 1.3 client at `0x8000`.
- Host tools that load, run, and debug programs.

The goal is that a program runs on the board exactly as `niceemu`, the
emulator in `nice_cpu/emulator`, runs it. `src/nicemon.vhd` is the whole
system and the file to read first; its header is the authoritative
address map.

## Documents

The root keeps only `README.md`, `CONTRIBUTING.md`, and this file.

- `README.md`: for users of the core files, on its own, over Ethernet,
  and over the serial port, in that order, the order of their numbers
  of users.
- `CONTRIBUTING.md`: the tests, the formal checks, `make hwtest`, and
  the timing badges.
- `doc/SYSTEM.md`: the address map, the screen, the keyboard, the
  Nexys4DDR's devices, the SD card slots, and the I2C bus with the
  MEGA65's real-time clock (#105).
- `doc/DEBUG_LINK.md`: the link, its control register, the UART's baud
  rate, and the link over TCP.
- `doc/EMULATOR.md`: the known differences from the emulator.
- `doc/PROGRAMMING.md`: how to write and build programs, on the three
  levels of the hardware, the ROM's dispatch table, the errors, and the
  libraries that a program joins.
- `doc/CODING_STYLE.md`, `doc/RELEASE.md`, and `doc/RELEASE_NOTES.md`.
- The READMEs of the folders, listed under Layout below:
  `monitor/README.md` and `monitor/INTERNALS.md`, `basic/README.md` and
  `basic/INTERNALS.md`, `tls/README.md`, `tools/README.md` and
  `tools/lib/README.md`, `synth/README.md` with `synth/HISTORY.md`,
  `src/README.md` and `src/eth/README.md`, `demo/README.md`, and those
  of the three folders of examples.

The design notes each keep their decisions and their stages. Every
stage of each is written, but for those of `doc/VIEW.md`; the notes keep
their history, so read the code and the READMEs for what is current.

- `doc/DEBUGGER.md`: the on-board debugger, mon.py in the FPGA with the
  MEGA65's keyboard and a strip on the screen, stages 1 to 10, with the
  link's side port (#52, #53) and the settings page with the UART's
  baud rate at `0xFFFFFF9F` (#75).
- `doc/BASIC_SURVEY.md`: the survey of the BASIC dialects behind the
  interpreter (#54).
- `doc/BASIC.md`: BASIC's design, its decisions, its room in the ROM,
  and its stages 1 to 10 (#112 to #121), from the shell to the
  machine. Later statements came by issues of their own, such as the
  sound (#178), the data files (#180, #186), UDP (#194), the debugger
  (#200), TCP (#207), `COMPILE` (#219, #222, #231), and `PROFILE`
  (#229). `basic/README.md` and the release notes list them all.
- `doc/BASIC_ROM.md`: BASIC's image from a card's `BASIC*.ROM`, which
  replaces BASIC's part of the ROM at the cold start (#153).
- `doc/SDCARD.md`: the SD cards' storage (#62, with #55 to #59): the
  controller, the slots, the sector routines, FAT32's reading and
  writing, paths inside `NICE` (#168), and the current folder, as text,
  with `fs_chdir`, `fs_cwd`, and BASIC's `CD` (#217), which `LOAD` and
  `RUN` of a path set (#218).
- `doc/TLS.md`: HTTPS (#235), the TLS 1.3 client in the ROM's third
  image, with ECDSA and SHA-384 in its section of #246, and the
  `extendedKeyUsage` of #248.
- `doc/HTTP.md`: the monitor's HTTP client (#247), with redirects,
  chunks, and a session block, which `HTTP$` and `weather.c` call.
- `doc/VIEW.md`: the screen in a browser, `nicemon.py view` (#249), with
  its decisions, its messages, and its stages, of which #261 to #263 are
  to come.
- `doc/SSH.md`: the SSH server for the BBS (#245), on the TLS image's
  pieces, with Ed25519, and the SSH client (#250), in RAM on the
  Nexys4DDR, their decisions, and their stages, and the close in
  BASIC, which does not wait (#271).

## Commands

    make                  # lists the targets
    make -j test          # GHDL: synth checks, tb_hello, tb_nicemon, tb_kbd, tb_ps2, tb_ps2_nicemon, tb_text, tb_dbg, tb_dbg_host, tb_dbg_decode, tb_board_io, tb_snd, tb_rmii_rx, tb_rx_fcs, tb_eth_rx_fifo, tb_eth_tx_fifo, tb_rmii_tx, tb_eth, tb_eth_tcp, tb_eth_tcp_random, tb_sd, tb_i2c, tb_basload, check-steps, check-font, check-fmt (NICE=multi for the multi-cycle core); then the demo, the monitor, BASIC, and the TLS image in niceemu
    make -j formal        # SymbiYosys jobs in formal/, each task in a work directory of its own
    make lint             # vsg against doc/CODING_STYLE.md; line-length warnings are tolerated
    make typecheck        # mypy --strict on the Python files that mypy.ini lists
    make romsize          # the tables of the ROM's words in monitor/INTERNALS.md, basic/README.md, and tls/README.md and the demo's in demo/README.md, which make -C monitor test and make -C demo test check
    make diagrams         # src/system.tex and src/eth/eth.tex -> the PNGs of their READMEs (pdflatex)
    make examples         # examples_c (clang wasm32, lld, llvm), examples_nasm, and examples_basic's sieve.nasm and mandelc.c -> their build/*.bin, gathered with examples_basic/*.bas and tls/build/ssh.bin in build/examples, which make tftpd serves and the release zips
    make demo             # nice_cpu's demo at 0x40000 -> demo/build/demo.bin, a release asset, not in the ROM (#129); make -C demo test runs it under the monitor in niceemu
    make rom [FOLDER=NICE] # the ROM -> build/rom.bin (rom.mk), the three images joined, and BASIC's as a card's file, basic/build/basic.rom, with its header (tools/basic_rom.py, #153), its files in the card's folder FOLDER; make -C monitor test, make -C basic test, and make -C tls test run build/rom_test.bin in niceemu
    make r6 [ROM=f.bin]   # Vivado bitstream, synth/r6/build/top.bit, the ROM (build/rom.bin) in the ROM unless ROM= (none) or ROM=f.bin; make r3 and make nexys4ddr likewise
    make r6 ROMPATCH=f.bin # the ROM alone into the last build's checkpoint, about a minute (synth/rompatch.tcl, #122); r3, nexys4ddr, and cor likewise
    make cor [ROM=f.bin]  # MEGA65 core files for MEGAFLASH, synth/r{3,6}/build/NiceMonMEGA65-r{3,6}.cor (coretool)
    make load FILE=p.bin  # load and start a program on the board (ETH=IP or PORT=/dev/ttyUSB1, one needed); ARGS=--monitor for one at 0x40000 under the ROM's monitor, ARGS=--bas for a BASIC program's text, typed and RUN (#167), ARGS=--basic for an image of BASIC into the ROM (#153)
    make run FILE=p.bin   # run it and print what niceemu prints, for diffing
    make mon [FILE=p.bin] # interactive shell on the link: memory, pause, step, breakpoints, disassembly, --symbols
    make view [FILE=p.bin] # the board's screen and keyboard in a web browser, http://localhost:8080 (#249); ARGS='--share 20' for more pictures a second and more pauses
    make bump TAG=V1.0    # nice_cpu to the tag, R6 and Nexys4DDR bitstreams, badge-mega65.json, badge-nexys4ddr.json, and verified.json, committed (--push with ARGS)
    make release TAG=V1.0 # after the bump: gates, tcpsoak, nice_bbs's tests, three bitstreams, two .cor, hwtest, staged with BASIC-TAG.ROM (#153), SSH-TAG.BIN (#250), rom_test-TAG.bin (#252), demo.bin, weather.bin, and the examples' zip; ARGS=--publish tags and releases (doc/RELEASE.md); TAG=V1.0.1 keeps nice_cpu at V1.0
    make hwtest [ETH=IP]  # check the FPGA, program it with openFPGALoader, and test the board (ETH: its Ethernet too)
    make flash [BIT=f.bit] # write the Nexys4DDR's flash (default its top.bit), verify, wait for the start; ARGS=--erase
    make flash COR=f.cor SLOT=1 # write a slot (1-7, --flash-slot) of the MEGA65's flash over JTAG, no MEGAFLASH; checks slot 0's revision
    make linktest         # nicemon.py run --tcp on niceemu --link against plain niceemu, and mon's memory check, no board
    make tftpd [TFTP_DIR=d] [TFTP_PORT=69] # tools/nicemon.py tftpd for BASIC's LOAD and DIR, with listings for DIR "IP", "*.BIN"; ARGS=--write for SAVE and BSAVE (#155)
    make tftptest         # nicemon.py tftpd, and BASIC's TFTP in niceemu --eth-udp against it, no board
    make tcptest          # the monitor's TCP in niceemu against tools/lib/tcppeer.py, and its timers with --step-time, no board
    make httptest         # the monitor's HTTP client in niceemu against tools/lib/tcppeer.py and tlspeer.py, no board (needs cryptography)
    make tlstest          # the TLS client and BASIC's TLS in niceemu against tools/lib/tlspeer.py, no board (needs cryptography)
    make sshtest          # the SSH server and client in niceemu against tools/lib/sshpeer.py and OpenSSH's ssh and sshd, no board (needs cryptography, ssh, sshd, ssh-keygen, mtools)
    make tcpsoak [CONNS=2000] [SEED=1] # BASIC's TCP channels, overlapping, with the channels' and the heap's rules checked (#244), no board
    make weathertest      # examples_c/weather.c (#128) on the host and in niceemu against tools/lib/tcppeer.py, weather.bas likewise, and make -C examples_nasm test and make -C examples_basic test, no board
    make sdcard CMD=ls    # the board's SD card over the link: ls [PATH], get NAME [DEST], put SRC [NAME], del NAME, mkdir [PATH], rmdir PATH, --slot N format (ETH= or PORT=); a NAME may be a path, GAMES/CHESS.BIN (#168)
    make sdnbd            # the board's SD card as a disk over NBD, for nbd-client and a mount on Linux; holds the core until Ctrl-C (ETH= or PORT=)
    make sdtest           # nicemon.py sd and nbd on niceemu --link with images that mtools made, no board
    make screenshottest   # tools/screenshot.py against niceemu --snap in every mode with the sprites, and over niceemu --link, no board (#199)
    make viewtest         # nicemon.py view on niceemu --link with a WebSocket client, its page's drawing in Node.js against niceemu --snap, no board (#249)
    make ecma55           # the ECMA-55 suite (bas55 2.0's programs, fetched once) on BASIC in niceemu, against basic/test/ecma55.expected
    make cosim            # the RTL in GHDL, its debug UART on TCP, for the tools' --cosim PORT
    make cosimtest        # nicemon.py run --cosim on make cosim against plain niceemu, no board (under an hour on each core)
    make clean            # removes the builds, those of the boards too

One testbench: `make -C sim tb_kbd` (likewise `tb_hello`, `tb_nicemon`,
`tb_ps2`, `tb_text`, `tb_board_io`, `synth-nicemon`, ...); `tb_nicemon`
is six parts, `tb_nicemon-1` to `tb_nicemon-6`, which `-j` runs side by
side, and its `G_PART = 0` runs them as one. One test of BASIC: `make -C
basic test-dbg` (`TESTS` in `basic/Makefile`); likewise `make -C monitor test-fatw` and
`make -C examples_basic test-chess`, and each suite takes `-j`; of TLS: `make -C tls
test-tls_c`, or a unit, `make -C tls unit-p256`. `make -C sim
check-steps` compares the step counts that `tb_nicemon` checks with
niceemu's. By hand: `make -C sim analyze` then, in
`sim/build/pipeline`, `ghdl --elab-run --std=08 --workdir=. tb_kbd`;
`tb_nicemon` and `tb_hello` take `-gG_*_FILE=` generics as
`sim/Makefile` shows, and `tb_text` with `-gG_PPM_FILE=frame.ppm` writes
the frame as a picture. Test programs are assembled with `python3
nice_cpu/assembler/niceasm.py -o x.bin x.nasm` and run with
`nice_cpu/emulator/zig-out/bin/niceemu x.bin`.

CI (`.github/workflows/ci.yml`, on Ubuntu 24.04) builds niceemu and runs
`make -C sim -j4 test` and `make cosimtest` on both cores, `make
examples`, `make -C demo test`, `make -C monitor -j4 test`, `make -C basic
-j4 test`, `make -C tls test`, `make linktest`, `make tftptest`, `make
tcptest`, `make httptest`, `make tlstest`, `make sshtest`, `make tcpsoak`, `make -j4 weathertest`, `make
sdtest`, `make screenshottest`, `make viewtest`, `make -j4 formal`, `make
lint`, and `make typecheck`.

## Layout

### `src/`, the RTL

`src/README.md` and `src/eth/README.md` are block diagrams, drawn by the
`.tex` beside them (`make diagrams`).

- **The system**: `nicemon.vhd`, the whole system, and `system.vhd`,
  which every board instantiates. `mem.vhd` is the memory, with
  `ram.vhd` and `rom.vhd`. `nice_core.vhd`, with one architecture from
  `src/core/`, wraps whichever nice_cpu core `core.mk` selects
  (`NICE=pipeline`, the default, or `multi`).
- **The link and the UART**: `uart_serdes.vhd` (from cmod-s7), the
  core's input FIFO, `rx_fifo.vhd`, and the baud rates, `uart_pkg.vhd`,
  which `board_io.vhd` and the debugger share.
- **nice_cpu's devices**, `devices.vhd`: those at `FFFFFF20`–`7F`, the
  FPU at `88`–`8F`, and the sound at `08`–`0F`, the synthesizer and,
  but on the Nexys4DDR, the sample player (`G_SOUND`, #176).
- **The sound's outputs** in `snd/`: the mixer, `snd_mix.vhd`, which on
  the MEGA65 interpolates each source (`G_SOUND_INTERP`,
  `snd_interp.vhd`, #181), the 1-bit modulator of the R3's jack and
  the Nexys4DDR's, `snd_pdm.vhd`, and the R6's DAC over I2S,
  `snd_i2s.vhd`. HDMI's audio packets at 48 kHz are in
  `synth/mega65/mega65.vhd` (`G_HDMI_AUDIO`, #182).
- **The board's registers**: `board_io.vhd` at `FFFFFF90`–`9F`, with
  the I2C master at `FFFFFF97`–`9C`, `i2c.vhd` (#105), which does a
  whole transaction with the MEGA65's real-time clock or the
  Nexys4DDR's temperature sensor. The screen's registers are
  `scr_regs.vhd` at `FFFFFF80`–`87`, and the gate of their read data
  is in `bus_pkg.vhd`. The Nexys4DDR's display and RGB LED drivers are
  `seg7.vhd` and `rgb_pwm.vhd`.
- **The keyboards**: `kbd_m65.vhd` and `kbd_m65_ascii.vhd` for the
  MEGA65, `kbd_ps2.vhd` and `kbd_ps2_ascii.vhd` for the Nexys4DDR's
  PS/2, the debugger's toggle keys, `kbd_m65_toggle.vhd` and
  `kbd_ps2_toggle.vhd`, and the keys held down, a bitmap of USB HID IDs
  at `0xFFFC0000` (#191), `kbd_m65_keys.vhd` and `kbd_ps2_keys.vhd`,
  which `nicemon.vhd` ORs with those that the link holds (#216).
- **The on-board debugger** in `dbg/`: `dbg.vhd`, `dbg_host.vhd`, its
  adapter to the link's side port, `nicemon`'s `dbg_*` ports,
  `dbg_decode.vhd`, the decode of an instruction, and `dbg_set.vhd`,
  the text and the parse of the settings page.
- **The Ethernet station** in `eth/`, `eth.vhd`: the RMII receiver and
  transmitter, the check of the frames, their FIFOs between the
  clocks, the MAC filter and ARP responder, `eth_arp.vhd`, the ping
  responder, `eth_icmp.vhd`, the TCP server of the debug link,
  `eth_tcp.vhd`, with its parser of segments, `eth_tcp_rx.vhd`, its
  choice of the segments to send, `eth_tcp_pick.vhd`, their sender,
  `eth_tcp_tx.vhd`, its buffers, `eth_tcp_buf.vhd`, and its
  retransmission timer, `eth_tcp_timer.vhd`. The port for Ethernet
  frames at `FFFFFFC0`–`CF` is `eth_frames.vhd`, with nice_cpu's
  `eth_regs.vhd` in `devices.vhd`, and `eth_arb.vhd` is the arbiter of
  the frames to send.
- **The SD card controller** in `sd/` at `FFFFFFA0`–`AF`: `sd.vhd`,
  with nice_cpu's `sd_regs.vhd`, the engine in SPI mode,
  `sd_spi.vhd`, and its byte shifter, `sd_spi_byte.vhd`.
- **The video** in `video/`: `text.vhd` shows the screen with a cursor
  and a display offset, and the debugger's overlay; `scr_ram.vhd` is
  its dual-clock copy, and the overlay's memory. `font.vhd` has the
  fonts at `0xFFFE0000`–`3FFF` (#71), the font RAM (`font_ram.vhd`)
  and the character ROM (`font_rom.vhd`), which `nicemon`'s `fnt_*`
  ports reach and the font base at `0xFFFFFF86` selects.
  `vid_mem.vhd` is the block for video at `0xFFFD0000`–`7FFF` on the
  MEGA65, the palette of the bitmap mode (#189), the sprites'
  memories (#190), and the last 8192 words of the high-resolution
  mode's picture, at `0xFFFF8000`–`9FFF` (#255), each a
  `vid_ram.vhd`, which `nicemon`'s `vid_*` ports reach, and
  `sprite.vhd` draws the sprites into line buffers.
  `font_pkg.vhd`, Spleen with blocks and arrows, is generated by
  `font/gen_font_pkg.py` from niceemu's `font.zig` (check-font, #171).
  `video_pkg.vhd` has the video modes and `pix.vhd` the pixel
  coordinates, both from MandelbrotMEGA65.

### `synth/`, `sim/`, and `formal/`

- `synth/`: `Makefile.inc` is the Vivado build, `rompatch.tcl` its
  patch of the ROM alone, `common/` the clocks and the XADC's noise
  (`xadc_noise.vhd`, #230), `mega65/` what the R3 and R6 share
  (keyboard, DAC, HDMI), and `r3/`, `r6/`, and `nexys4ddr/` the boards.
  `ROM_CUT` of `synth/nexys4ddr/Makefile` cuts a bitstream's ROM to the
  Nexys4DDR's 32K words. See `synth/README.md`, with the history of its
  numbers in `synth/HISTORY.md`, and `.claude/rules/synth.md` when
  working there.
- `sim/`: the GHDL testbenches and their `.nasm` programs, and models
  of an SD card, `sd_card_model.vhd`, of an I2C chip with registers,
  `i2c_chip_model.vhd`, and of a PS/2 keyboard, `ps2_kbd_model.vhd`.
  `sim/cosim/` is the system with its UART on TCP (`tb_cosim.vhd`,
  `cosim.c`), with a model of the R6's real-time clock on its I2C bus.
- `formal/`: the SymbiYosys wrappers; the checks themselves are
  `G_FORMAL` blocks in the sources.

### `tools/`

`tools/README.md` describes every tool. `nicemon.py` is the one command
that users run, with the subcommands `load`, `run`, `mon`, `view`, `sd`, `nbd`,
`flash`, and `tftpd`, each a module of `tools/lib/` that it imports when
it runs (#156; V3.1 removed the old names, `load.py` and the others,
#159).

`tools/lib/` is a package of the modules that are not commands (#166),
which its `README.md` lists, imported as `from lib.boardlink import ...`
and `from lib import cli`:

- `cli.py`: the messages on stderr and the exit codes that the
  subcommands share.
- `boardlink.py`: the link, nice_cpu's `debugger/nicelink.py`, on the
  UART or over TCP to `niceemu --link`, the board's Ethernet port, and
  `make cosim`. The tools import it first, as it puts nice_cpu's
  `debugger/` on the path.
- `load.py` (around nice_cpu's `nicebin.py`, with the board's memory),
  `run.py`, and `mon.py` (nice_cpu's `nicedbg.py` with the board's
  hooks).
- `view.py`, the bridge between the link and a web browser, with its
  page in `tools/view/` (`draw.mjs` the drawing, `page.mjs` the rest),
  `websock.py`, its WebSocket, and `screen.py`, the screen's words and
  their reads over the link, which `screenshot.py` shares (#249).
- `flash.py`, with `jtag.py`, the JTAG cable of the board's UART, which
  hwtest shares, and `spiflash.py`, the MEGA65's flash through
  openFPGALoader's bridge with pyftdi, which clears the sectors' DYB
  protection.
- `sdcard.py`: the SD card's files over the link, with FAT32 read and
  written on the host in the ROM's order, which hwtest shares (#61).
  `sdnbd.py`: the whole card as a block device over NBD, with
  sdcard.py's sectors.
- `tftpd.py`: the TFTP server for BASIC's `LOAD` and `DIR`, with
  listings (#95), and with `--write` for its `SAVE` and `BSAVE` (#155).
- `tcppeer.py`: a scripted peer on niceemu's frames (#111),
  `tlspeer.py`, TLS servers on it, of Python's `ssl` and of raw records
  (#235), and `sshpeer.py`, SSH clients and hosts on it, and a bridge
  for OpenSSH's `ssh` and `sshd` (#245, #250).

The other commands in `tools/`:

- The tests: `hwtest.py`, `linktest.py`, `sdtest.py`, `tftptest.py`,
  `tcptest.py` (the monitor's TCP, against `tcppeer.py`), `httptest.py`
  (the monitor's HTTP client), `tlstest.py`
  (the TLS client, against `tlspeer.py`), `sshtest.py` (the SSH server,
  against `sshpeer.py`) and `sshcltest.py` (the SSH client, #250), `weathertest.py` (the weather
  display against `tcppeer.py`, #128), `cosimtest.py`,
  `screenshottest.py` (`screenshot.py` against niceemu's `--snap`), and
  `viewtest.py` (`nicemon.py view`, with `viewtest.nasm` and
  `viewdraw.mjs`).
- The release: `bump.py` and `release.py`.
- The build: `romsize.py` (the tables of the ROM's words in
  `monitor/INTERNALS.md`, `basic/README.md`, and `tls/README.md` and
  the demo's in
  `demo/README.md`, which the tests of the monitor and the demo check),
  `basic_rom.py` (the header of BASIC's image, filled in and checked,
  for the ROM and for a card's file, #153), `basic_help.py` (the lines
  of BASIC's `HELP`, `basic/help.txt`, encoded by pairs for its image),
  and `ram_map.py` (the tables of the monitor's RAM and BASIC's in
  their `INTERNALS.md`, checked against the `.EQU`s).
- `ssh_image.py`: the checksum of `SSH.BIN` (#250).
- `screenshot.py`: a program's screen in niceemu, or a board's over the
  link, as a PNG, in its mode and with its sprites (#199).
- `noise.py`: the raw samples of the board's source of noise, the XADC
  at `0xFFFFFF53`, recorded by `noise.nasm`, and their min-entropy
  (#230).

### The ROM: `monitor/`, `basic/`, and `tls/`

The ROM is three images, assembled apart (#152), which `rom.mk` joins
into `build/rom.bin`, and the tests' into `build/rom_test.bin`. All of
it is assembly, with no C in the ROM (#149); its tests need clang for
their programs in C, and mtools, `mkfs.fat`, and `sfdisk`.

- The monitor's image at 0.
- BASIC's at `0x2800`, `BASIC_BASE`, whose two vectors, the cold start
  and the warm start, are all the monitor knows of it. BASIC uses the
  entries of the dispatch table alone, as a program does.
- The TLS image at `0x8000`, `TLS_BASE`, on the MEGA65 alone, whose
  header and vectors are all the monitor knows of it. Its entries, 46
  to 58 of table 1.12, 59 to 62 of table 1.13, SSH's 63 to 72 of
  table 1.14, and 77 and 79 of table 1.16, fail with `MON_E_NOTLS` without it. Its TLS area of 5K words below the stack's
  room lowers BASIC's `HIMEM` to `0x5C800`. `build/rom_32k.bin` and
  `build/rom_test_32k.bin` are the ROMs without it, for the
  Nexys4DDR's tests in niceemu and `make cosim`.

`monitor/`: `monitor/README.md` is the monitor for those who use it and
write programs for it, and `monitor/INTERNALS.md` the routines with no
entries, the scrollback, FAT32, the ROM's words, and the build and the
tests.

- `monitor.nasm`: the dispatch table, the HAL, and the map of its RAM.
- `monitor_sd.nasm`, the sector routines; `monitor_fat.nasm`, FAT32
  (#149), with the current folder (#217).
- `monitor_eth.nasm`, the network; `monitor_tcp.nasm`, TCP (#111);
  `monitor_tls.nasm`, the entries of TLS, which go to the TLS image's
  vectors.
- `monitor_http.nasm`, the HTTP client (#247), the entries 73 to 76 of
  table 1.15.
- `monitor_clock.nasm` (#148): `clock_set`, the dates of files (#109),
  and the clock from the real-time clock at the cold start (#105).
- `monitor_basic.nasm`, the loader of BASIC's image from a card's
  `BASIC*.ROM` (#153).
- `common.nasm`, what the images share, each with a copy of its own,
  with `BASIC_BASE`, `TLS_BASE`, and the vectors.
- For programs: `monlib.nasm`, the routines that programs join, and
  `mon.nasm`, `mon.h`, and `mon_c.nasm`, the stubs and the header
  through which a program calls the entries; `mon_c.nasm` has the stubs
  that turn a C pointer into an address. Each image has a copy of the
  part of `monlib.nasm` and `mon.nasm` that it calls (`rom.mk`).
- `test/`: its tests in niceemu, with `cat rom_test.bin prog.bin`,
  those of FAT32 among them, though they type BASIC's statements.

`basic/`: `basic/README.md` is BASIC for those who use it, its
statements, `DIS`, and `LOAD`'s lines, and its build, its tests, and
its words. `basic/INTERNALS.md` is how it keeps a program in memory:
the lines, the kinds of token and their bits, the variables, the heap,
and a worked example.

- `basic.nasm`: the vectors, the main loop, its scanner of a line, its
  keywords and messages, the decoder of `HELP`'s lines (`help.txt`, a
  line each), and the map of its RAM.
- `basic_expr.nasm`: the tokenizer of a line, the expressions on the
  FPU, the variables, the errors, `PRINT`, `LET`, and `POKE`, and the
  functions (#113, #117).
- `basic_prog.nasm`: the programs, the lines from `V_PBEG`, `0x40000`
  (#238), `LIST`, `RUN`, the jumps, the loops, BASIC's line input, the
  break key, the keys typed ahead, `INPUT`, `GET`, the arrays, `HIMEM`,
  the indent and the colors of `LISTO` (#174), and the call of
  `ON FRAME GOSUB`'s handler (#193).
- `basic_cmd.nasm`: the statements that were the monitor's commands,
  `SAVE` and `LOAD` of a program's text (#60), `CD` (#217), `MAC$`
  (#265), and `TYPE` (#272).
- `basic_net.nasm`: `DHCP`, `NTP`, TFTP, `HTTP$` and `URL$` (#170), UDP
  (#194), TCP (#207), with TLS (#235) and SSH (#245, #250), and `IP$`
  (#265).
- `basic_time.nasm`, `TIME`; `basic_dis.nasm`, `DIS`, also of a file (#273);
  `basic_edit.nasm`, the screen editor (#118), with `FIND` and `CHANGE`
  (#162); `basic_str.nasm`, the strings (#116), with `DATA`, `READ`,
  and `TIME$`.
- `basic_struct.nasm`: `ON`, `DEF FN`, `DEF PROC`, `LOCAL`, `DO` and
  `LOOP`, and the block `IF` (#119).
- `basic_trap.nasm`: `TRAP`, `RESUME`, `ER`, `EL`, and `ERR$` (#120),
  with `DS`, `DS$`, and the failures as errors (#158).
- `basic_mach.nasm`: `TI`, `SLEEP`, the colors, and the cursor (#121),
  `USR` (#179), the sprites (#192), with `SPRCHAR` (#265), `CHAR`,
  `SCRCHR`, and `SCRCOL` (#196), and `GRAPHIC`, `DOT`, `RDOT`, and
  `PALETTE` (#204), and `FONT` and `CHARDEF` (#270).
- `basic_snd.nasm`: the sound (#178), `OPM` to `RSAMPLE`, and its tick.
- `basic_file.nasm`: the data files (#180, #186), `DOPEN#` to `DIR$`.
- `basic_dbg.nasm`: `TRACE`, `STEP`, `VARS`, `WHERE`, and `BREAK`
  (#200), and `PROFILE` (#229).
- `basic_comp.nasm`: `COMPILE` (#219, #222, #231), the functions, `FOR`,
  `GOTO`, `POKE`, the elements of arrays, and the procedures, with
  `LOCAL`.
- `nicebasic.vim`: the Vim syntax file for `.bas` files, whose lists of
  keywords follow `OPS` of `basic.nasm`, so a new keyword goes there too.
- `test/`: the tests of the statements, with the ECMA-55 suite's
  runner, `ecma55.py`, and those of the network against
  `tools/lib/tcppeer.py` and `tlspeer.py`, `tcp.py`, `tls.py`, `ssh.py`,
  `sshcl.py`, `tcpsoak.py`, `tcprace.py`, and `tcpstates.py`. `bench/`: the
  benchmarks.

`tls/`: `tls/README.md` is its build, its pieces with their words, and
its tests, and `doc/TLS.md` its design.

- `tls.nasm`: the image's header and vectors; `tls_lib.nasm`, what its
  parts share; `tls_end.nasm`, its end.
- The pieces: `tls_sha.nasm`, `tls_hmac.nasm`, `tls_aead.nasm`,
  `tls_bn.nasm`, `tls_sha512.nasm`, `tls_x25519.nasm`, `tls_rsa.nasm`,
  `tls_ec.nasm` (ECDSA on the Montgomery products of `tls_rsa.nasm`),
  and `tls_rand.nasm`.
- `tls_x509.nasm`, the certificates' fields, and `tls_client.nasm`, the
  client, with the check of the chain, the name, the dates, the keys'
  uses, and CertificateVerify.
- SSH's (#245, `doc/SSH.md`): `tls_ed25519.nasm`, Ed25519's signature and
  its check in slices, `ssh_names.nasm`, a key's fingerprint,
  `ssh_key.nasm`, OpenSSH's key file, `ssh_cipher.nasm`,
  `chacha20-poly1305@openssh.com`, `ssh_common.nasm`, what the server and
  the client (#250) share, `ssh_client.nasm`, the client, and `ssh_server.nasm`, the server,
  whose handshake goes on by a step at each call of `ssh_state`, in a
  session block of the program's.
- `ssh_ram.nasm`: the header of `SSH.BIN`, the SSH client for a
  program's RAM at `0x4C400` (#250), built of the pieces above into
  `build/ssh.bin`, for the Nexys4DDR; `ssh_image`, entry 78, checks it.
- The anchors: `build/tls_roots.nasm`, which `roots.py` writes from
  `roots/*.der` with `x509.py`, the same parse in Python.
- `test/`: the units, which `vectors.py` writes, with the hosts'
  chains of `test/certs/` and a subset of Wycheproof's vectors,
  `tls_c.c`, the entries from C, `tlsnet.nasm`, which `make tlstest`
  runs, `sshcard.nasm` and `sshcard.py`, the host key on a card,
  `sshnet.nasm`, which `make sshtest` runs, and `fetch.nasm`, for a
  board by hand.

### The programs: `demo/` and the examples

- `demo/`: nice_cpu's demo (`nice_cpu/demo`, since V1.7), built by its
  Makefile with the board's `text.nasm`, a program at `0x40000`,
  `demo.bin`, which the release ships as an asset of its own and
  BASIC's `LOAD "DEMO.BIN"` and `SYS 0x40000` run. It left the ROM in
  V2.1 (#129).
- The examples are in three folders, each with a Makefile and a README
  on its tools, how to build and run the programs:
  - `examples_c/`: C programs built through nice_cpu's wasm translator,
    with the weather display of #128, `weather.c`, for the monitor, a
    release asset of its own as `weather.bin`, whose text,
    `weather_parse.c`, is tested on the host with the answers of
    `examples_c/test/`.
  - `examples_nasm/`: programs in NICE assembly, with the tests of the
    sound by ear, `sound.nasm` and `hightone.nasm`, run in niceemu.
  - `examples_basic/`: BASIC programs, all tested in niceemu, the games
    with their boards both drawn and as text with `GRAPHIC = 0`:
    - `sieve.bas`, BASIC with machine code: it loads its routine,
      `sieve.nasm`, above its `HIMEM` and calls it with `USR`.
    - `weather.bas`, the weather display with `HTTP$` (#170), and the
      BBC's news under it in a ticker of sprites, over `TCP OPEN`'s
      `TLS` (#235), with no `PEEK` and no `POKE` (#265).
    - `chess.bas`, a very simple chess program after nice_chess, its
      pieces drawn from DejaVu Sans by `chess_pieces.py` (Pillow), and
      its drawn board tested under the Nexys4DDR's size of the RAM;
      `connect4.bas`, Connect Four; `gomoku.bas`, Gomoku on a
      board of 15 by 15; and `hex.bas`, Hex on a board of 11 by 11, with
      a search over the shortest paths. Each plays a player or itself,
      with compiled searches; all but chess also two players.
    - `twinkle.bas`, a tune with `PLAY`, and `tunes.bas`, two more, each
      on two voices and a bass drum, with instruments of their own.
    - `mandelbrot.bas`, the Mandelbrot set in the chunky mode;
      `mandelfn.bas`, its inner loop a function of `COMPILE`; and
      `mandelc.bas`, with it in C, `mandelc.c`, which nice_cpu's
      `nicebuild.py --entries` builds into a routine for `USR`.
    - `tennis.bas`, tennis against the computer with sprites, from
      nice_tennis, which the test's bot, `test/tennis.py`, plays over
      the link (#216), and online between two boards over UDP, on one
      network or across the Internet, which `test/tennis_online.py` plays
      on two niceemus (#260). On the Nexys4DDR it draws with glyphs of
      the font RAM (#264).
    - `maze.bas`, a game in a maze after QNICE-FPGA's `maze2d.c`,
      carved and drawn by compiled functions, with a sprite for the
      player.
    - `billiard.bas`, a billiard table with physics alone, a port of
      Billiard of the ruby repository (#259): sprites on a table in the
      bitmap mode, with the physics compiled, which the test's bot,
      `test/billiard.py`, checks against its own model in every frame.
      `PROCINPUT` alone reads the controls of the cue.

## Rules and pitfalls

- Behavior starts in nice_cpu: its `doc/ISA.md` for the CPU, its
  `doc/DEVICES.md` for the devices, the emulator for the rest. This
  repository follows them, never the reverse. The submodule has its own
  `CLAUDE.md` and tests.
- Tags follow nice_cpu's (doc/RELEASE.md): `V1.0` here pins nice_cpu's
  `V1.0`, and `V1.0.1`, `V1.0.2`, and so on are releases that keep the
  submodule. The submodule pins only nice_cpu tags. `RC02` and `RC04`
  to `RC06` came before. CI takes its Zig version from nice_cpu's own
  CI. A release's notes start with its dated section of
  `doc/RELEASE_NOTES.md`.
- After a submodule bump: `make -C nice_cpu/emulator build` (the tools
  and `hwtest` use `nice_cpu/emulator/zig-out/bin/niceemu`, and a stale
  binary checks old behavior), `python3 font/gen_font_pkg.py
  nice_cpu/emulator/src/font.zig > src/video/font_pkg.vhd` when the tag
  changed niceemu's font, as check-font fails until then, `make -j
  test`, a look at the "Compared with the emulator" table, and a new
  bitstream, as the core's timing margin at 100 MHz is small.
- A bitstream with a ROM boots from it. The tools hide it with bit 3 of
  the control register (a link write of `0000000D` to `FFFFFFF0` to
  hold, clear, and hide, then `00000008` to run), so a program loads at
  0 as in the emulator.
- While the core runs, the link reaches only its debug registers at
  `FFFFFFD0`–`FF`, and the link reads the console and the read counter
  as 0. A hold of a running core leaves R0–R15 undefined. Bit 4 pauses
  the core (link version 2): the link sends `p`, and reaches everything
  while paused, with R0–R15 defined and the counters stopped. Bits 4
  and 5 step a paused core (version 3): one step, then `p` again, or
  `h`. Version 4 has `G_BREAKS` breakpoints, 4 on every board, at
  `FFFFFFF4`–`FF`: the core pauses on its own before one, and the link
  sends `x` instead of `p`. In version 5 a clear ends the halt: bit 1
  of the control register, the halt reason, and the stop register
  become 0. Version 6 writes R1–R15 while paused, and over Ethernet a
  console byte waits up to 50 ms for room in the full FIFO before it is
  lost. Version 7 starts the registers at `FFFFFFD0`, and has
  `G_WATCHES` watchpoints, 4 on every board, at `FFFFFFD4`–`DB`: the
  core pauses after a step that hit one, and the link sends `w`.
  Version 8 had the NMI request at `FFFFFFD7`. Version `0x10`, major 1,
  from nice_cpu V3.0, drops the hidden state, the wait, and the NMI
  request: `FFFFFFD0`–`D3` and `D7` are reserved and read 0, bits 6 to
  10 of the control register read 0, and the halt reasons 3 and 4 do
  not occur. The tools stop on a board of major 0.
- The tools take `--eth HOST[:PORT]` for the board's link over TCP on
  its Ethernet port, 4510 by default, once 0xFFFFFFB0 gives it an IP
  address. It is the line, as the UART is: no `b` notice at connect,
  and a half-close is a break. While a host is connected, the UART's
  link bytes are dropped. `make hwtest` tests the station last, setting
  its address by typing BASIC's `IP` over the UART. Without `ETH`, or
  when no frame reaches the board, it prints NOT COVERED and still
  exits 0, so read the summary after an Ethernet change.
- The tools take `--tcp PORT` for `niceemu --link PORT` (PORT 0 prints
  the port it picked on stderr). `make linktest` runs `nicemon.py run
  --tcp` against plain `niceemu`, which checks the tools without a
  board.
- The tools take `--cosim PORT` for `make cosim`, the RTL in GHDL at
  about 250 UART bytes a second. That connection is a UART line: no `b`
  notice, and a half-close is a break. hwtest.py's `QUIET` and
  `RUN_TIMEOUT` and boardlink's `COSIM_WAIT` are the waits it needs.
- American spelling everywhere, in comments, documentation, and
  identifiers (color, analyze, synchronize, behavior). The third-party
  files that are copied unchanged keep theirs, and so do the names they
  define, such as the entity `serialiser_10to1_selectio`.
- Every README, `doc/SYSTEM.md`, `doc/DEBUG_LINK.md`, and
  `CONTRIBUTING.md` is kept in step with the code it describes, in
  plain short sentences with the Oxford comma. Commit messages follow
  the 50/72 style: the subject is a short sentence of at most 50
  characters, and the body, after a blank line, has lines of at most 72
  characters and says what was wrong and what changed.
- VHDL follows `doc/CODING_STYLE.md` (3-space indent, `_i`/`_o` ports,
  `C_`/`G_` names, `synthesis`/`simulation` architectures, long headers
  with THEORY OF OPERATION and RESET). `synth/r3/max10.vhd` and
  `synth/mega65/hdmi/` are third-party, unlinted, and copied unchanged.
- CI's GHDL (Ubuntu 24.04) cannot synthesize `to_slv` from
  `numeric_std_unsigned` (`unhandled dyn operation`), though a newer
  local GHDL can. In synthesized code, write
  `std_logic_vector(to_unsigned(n, w))` with `numeric_std`. Run `make
  lint` before a commit: vsg reports its errors in phases, so fixing
  one can bring up others, which `vsg -c vsg.yml -f FILE --fix` sorts.
- A dual-clock memory must be an entity of its own, or Vivado makes
  LUTRAM of it; grep the Vivado log for `Synth 8-6849` after changing
  one.
- Every registered board pin carries `IOB TRUE` in the board's XDC,
  with a plain register in front of the pin and no logic between them.
- `tb_nicemon` uses small sizes (RAM 4K, ROM 2K, screen 4K words, FIFO
  16 bytes) and a fast UART, so addresses and limits there differ from
  the board. The fonts live in the display, so a testbench of
  `nicemon` without `text.vhd` instantiates `font.vhd` itself
  (`tb_nicemon`, `tb_cosim`), or its fonts read 0.
- `.bin` files are text, one `address word` hex pair per line (ISA.md
  §10.4).
