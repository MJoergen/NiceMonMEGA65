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
`doc/README.md` lists the documents, and the Contents of
`CONTRIBUTING.md` describes every path.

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
- The READMEs of the folders: `monitor/README.md` and
  `monitor/INTERNALS.md`, `basic/README.md` and `basic/INTERNALS.md`,
  `tls/README.md`, `tools/README.md` and `tools/lib/README.md`,
  `synth/README.md` with `synth/HISTORY.md`, `src/README.md` and
  `src/eth/README.md`, `demo/README.md`, and those of the three folders
  of examples.

The design notes each keep their decisions and their stages. Every
stage of each is written, but for those of `doc/VIEW.md`; the notes keep
their history, so read the code and the READMEs for what is current.

- `doc/DEBUGGER.md`: the on-board debugger, with the link's side port
  (#52, #53) and the settings page (#75).
- `doc/BASIC_SURVEY.md` (#54) and `doc/BASIC.md`: BASIC's design and
  its stages 1 to 10 (#112 to #121). Later statements came by issues of
  their own, which `basic/README.md` and the release notes list.
- `doc/BASIC_ROM.md`: BASIC's image from a card's `BASIC*.ROM` (#153).
- `doc/SDCARD.md`: the SD cards' storage, from the controller to FAT32
  and the current folder (#62, #168, #217, #218).
- `doc/TLS.md`: HTTPS, the TLS 1.3 client in the ROM's third image
  (#235, #246, #248).
- `doc/HTTP.md`: the monitor's HTTP client (#247).
- `doc/VIEW.md`: the screen in a browser, `nicemon.py view` (#249), of
  which #261 to #263 are to come.
- `doc/SSH.md`: the SSH server (#245) and the SSH client (#250, #271).

## Commands

    make                  # lists the targets
    make -j test          # GHDL: synth checks, tb_hello, tb_nicemon, tb_kbd, tb_ps2, tb_ps2_nicemon, tb_sprite, tb_hires, tb_text, tb_dbg, tb_dbg_host, tb_dbg_decode, tb_board_io, tb_snd, tb_rmii_rx, tb_rx_fcs, tb_eth_rx_fifo, tb_eth_tx_fifo, tb_rmii_tx, tb_eth, tb_eth_tcp, tb_eth_tcp_random, tb_sd, tb_i2c, tb_basload, check-steps, check-font, check-fmt (NICE=multi for the multi-cycle core); then the demo, the monitor, BASIC, and the TLS image in niceemu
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

One test alone: `make -C sim tb_kbd`, `make -C basic test-dbg`, `make -C
monitor test-fatw`, `make -C examples_basic test-chess`, `make -C tls
test-tls_c`, or a unit, `make -C tls unit-p256`; each suite takes `-j`.
Test programs are assembled with `python3 nice_cpu/assembler/niceasm.py
-o x.bin x.nasm` and run with `nice_cpu/emulator/zig-out/bin/niceemu
x.bin`.

CI (`.github/workflows/ci.yml`, on Ubuntu 24.04) builds niceemu and runs
`make -C sim -j4 test` and `make cosimtest` on both cores, `make
examples`, `make -C demo test`, `make -C monitor -j4 test`, `make -C basic
-j4 test`, `make -C tls test`, `make linktest`, `make tftptest`, `make
tcptest`, `make httptest`, `make tlstest`, `make sshtest`, `make tcpsoak`, `make -j4 weathertest`, `make
sdtest`, `make screenshottest`, `make viewtest`, `make -j4 formal`, `make
lint`, and `make typecheck`.

## Layout

The files of each folder, with the pitfalls of the work there, are in
the rules of `.claude/rules/`. Claude Code loads a rule when a session
reads a file of its folders, so read the rule itself to find a file
before that. Keep the rules in step with the code, as this file.

- `src/`: the RTL. `nicemon.vhd` is the whole system, and `system.vhd`
  is what every board instantiates. Its folders are `core/`, the
  wrapper's architectures, `snd/`, the sound's outputs, `dbg/`, the
  on-board debugger, `eth/`, the Ethernet station, `sd/`, the SD card
  controller, and `video/`, the display. `sim/` has the GHDL
  testbenches, with `sim/cosim/` for `make cosim`, and `formal/` the
  SymbiYosys wrappers. Rule: `src.md`.
- `synth/`: the Vivado builds, with `common/`, `mega65/` for what the
  R3 and R6 share, and `r3/`, `r6/`, and `nexys4ddr/`, the boards.
  Rule: `synth.md`.
- `tools/`: `nicemon.py`, the one command that users run, with its
  subcommands and the other modules in `tools/lib/`, the tests, such
  as `hwtest.py` and `linktest.py`, the release, `bump.py` and
  `release.py`, and the scripts of the build. Rule: `tools.md`, with
  the link's versions and the tools' `--eth`, `--tcp`, and `--cosim`.
- `monitor/`, `basic/`, and `tls/`: the ROM's three images, all in NICE
  assembly, each with its tests in `test/`, which `rom.mk` joins into
  `build/rom.bin`. Rule: `rom.md`.
- `demo/`, `examples_c/`, `examples_nasm/`, and `examples_basic/`: the
  programs, each folder with a Makefile and a README. Rule:
  `programs.md`.
- `font/`: `gen_font_pkg.py`, which writes `src/video/font_pkg.vhd`
  from niceemu's font.
- `nice_cpu/`: the submodule, with a `CLAUDE.md` and tests of its own.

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
  `FFFFFFD0`–`FF`, and a hold of a running core leaves R0–R15
  undefined; a pause reaches everything, with R0–R15 defined.
  `doc/DEBUG_LINK.md` has the link.
- `make hwtest` tests the Ethernet station last. Without `ETH`, or when
  no frame reaches the board, it prints NOT COVERED and still exits 0,
  so read the summary after an Ethernet change.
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
- VHDL follows `doc/CODING_STYLE.md`, and `make lint` runs before a
  commit; `.claude/rules/src.md` has the pitfalls of the VHDL.
- `.bin` files are text, one `address word` hex pair per line (ISA.md
  §10.4).
