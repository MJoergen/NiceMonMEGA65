# CLAUDE.md

NiceMonMEGA65 runs the NICE CPU (the `nice_cpu` submodule) on the MEGA65 R3
and R6 boards, the main target; the Digilent Nexys4DDR also builds, with
UART, VGA, a PS/2 keyboard, and its LEDs, seven-segment display, buttons,
and switches as registers. It has nice_cpu's debug link
(`nice_cpu/doc/DEBUG.md`, `hdl/src/debug_link.vhd`) on the debug UART, a
text display on VGA and HDMI, a ROM at address 0 with the monitor, a
QMON-like hardware abstraction layer for programs at 0x40000
(`monitor/README.md`), and BASIC at 0x2800, an image of its own on the
monitor's entries alone (`basic/README.md`, #152), and host
tools that load and run programs. The goal is that a program runs on the
board exactly as `niceemu`, the emulator in `nice_cpu/emulator`, runs it.
`README.md` is for users of the core files: on its own, over Ethernet,
and over the serial port, in that order, the order of their numbers of
users. `doc/SYSTEM.md` has the address map, the screen,
the keyboard, the Nexys4DDR's devices, the SD card slots, and the I2C
bus with the MEGA65's real-time clock, which the ROM reads and `TIME`
writes (#105);
`doc/DEBUG_LINK.md` the link, its control register, the UART's baud
rate, and the link over TCP; `CONTRIBUTING.md` the tests, the
formal checks, `make hwtest`, and the badge; `doc/EMULATOR.md` the known
differences from the emulator; `doc/PROGRAMMING.md` how to write and
build programs, on the three levels of the hardware, the ROM's dispatch
table, and the libraries that a program joins; `doc/DEBUGGER.md` is the design note of the on-board
debugger, mon.py in the FPGA with the MEGA65's keyboard and a strip on
the screen, of which stages 1 to 10 are written, the overlay, its host
of the link, the live strip with the core's keys, Strip with the
catch, the page of memory, the breakpoints, the Nexys4DDR's buttons
and display, the decode of row 30, the link's side port with the
registers live (issues #52 and #53), and the settings page of the
link with the UART's baud rate at `0xFFFFFF9F` (issue #75). `doc/BASIC_SURVEY.md` is
the survey of the BASIC dialects behind the interpreter in the ROM of
issue #54 (milestone V2.2), and `doc/BASIC.md` its design note, with
the decisions, the room in the ROM, and the stages, of which stage 1,
the shell (#112), is written, and ported to assembly (#115), and
split from the monitor into an image of its own (#152), stage 2,
the numbers (#113), is written, and so are stage 3, the programs
(#114), with its benchmarks, stage 4, the files (#60), stage 5, the
strings (#116), stage 6, the functions (#117), and stage 7, the
screen editor (#118), with vim's cursor keys (#187), and `FIND`
and `CHANGE` (#162), and stage 8, the structure (#119), with `ON`,
`DEF FN`, `DEF PROC`, `LOCAL`, `DO` and `LOOP`, and the block `IF`,
stage 9, the errors (#120), with `TRAP`, `RESUME`, `ER`, `EL`, and
`ERR$`, and the failures of the files and the network as errors, with
`DS` and `DS$` (#158), and stage 10, the machine (#121), with `TI`,
`SLEEP`, the colors, and the cursor, and `USR` (#179), and `KEY`
(#191), and the sprites' statements (#192), and `ON FRAME GOSUB`
and `FRAME` (#193), and `FRAMELINE` (#228), and `CHAR`, `SCRCHR`,
and `SCRCOL` (#196),
and the graphics modes' `GRAPHIC`, `DOT`, `RDOT`, and `PALETTE`
(#204), and the sound
(#178), whose stage 1, `OPM`, `SOUND`, `VOL`, and the tick, stage
2, the instruments, `ENVELOPE`, and `INSTRUMENT`, stage 3, the
music, `PLAY`, `TEMPO`, and `RPLAY`, stage 4, the samples from
memory, `SAMPLE` and `RSAMPLE`, and stage 5, `SAMPLE` of a WAV file of
the card, are written, with `PLAY`'s loops, `RPLAY`'s count, and the
effects 16 to 19 (#195), and so is the first version of the data
files (#180), `DOPEN#`, `DCLOSE`, `PRINT#`, `LINE INPUT#`, `SEEK#`,
`BGET`, `EOF`, `LOF`, and `DIR$`, and their rest (#186), `INPUT#`,
`GET#`, `BPUT#`, `APPEND#` on `fs_open`'s mode 3, `PRINT#`'s columns,
`DIR$`'s patterns, and the slots, and UDP for programs, `UDP OPEN`,
`UDP SEND`, `UDP CLOSE`, `UDP$`, `UDPIP$`, and `UDPPORT` (#194),
and the debugger (#200), whose stage 1, `TRACE`, `STEP`, and the
line shown at a stop, stage 2, `VARS`, stage 3, `WHERE`, with the
frames kept after an error, and stage 4, `BREAK`, are written, and so
are the small additions of #206, `MIN`, `MAX`, `FRAC`, `FRE`,
`STRING$`, `UPPER$`, `LOWER$`, `TRIM$`, `STR$(X, W, D)`, `GETKEY`,
`SWAP`, `+=` and `-=`, `0b` and `BIN$`, and `POINTER`, and TCP for
programs (#207), `TCP LISTEN`, `TCP OPEN`, `TCP SEND`, `TCP CLOSE`,
`TCP$`, `TCPSTATE`, and `TCPIP$`, and the sections of `LIST` and
`RENUMBER` (#221), `LISTO`'s bit 2 and lines marked `REM ##`, as those
of `examples_basic/`, and `WADD` and `ROR` (#224), and `SCROLL` and
`RINSTR` (#226), and `PACK` and `UNPACK$` (#225), and `WINDOW` (#227),
and `PROFILE` (#229), the time of each line, with the README's section
"Measuring performance".
`doc/BASIC_ROM.md` is the design of BASIC's image from a card's
`BASIC*.ROM`, which replaces BASIC's part of the ROM at the first
cold start (#153), of which all five stages are written.
`doc/SDCARD.md` is the design of the SD cards' storage, issue #62 and
its subtasks, of which the controller, the slots, the ROM's sector
routines, FAT32's
reading with `DIR` and `LOAD`, and its writing with `SAVE` and `DELETE`
(#55, #56, #57, #58, and #59) are written, and paths to the folders
inside `NICE`, `LOAD "GAMES/CHESS.BIN"`, in the ROM and the tools
(#168), and the current folder of the card, which the monitor keeps
as text, with its entries `fs_chdir` and `fs_cwd`, table 1.11, and
BASIC's `CD` (#217), and which `LOAD` and `RUN` of a program by a path
set to its folder (#218).
`doc/TLS.md` is the design and the plan of HTTPS (#235), a TLS 1.3
client in a third image of the ROM, `tls/`, at `0x8000`, `TLS_BASE`,
on the MEGA65 alone, with the monitor's entries 46 to 62, table 1.13,
which fail with `MON_E_NOTLS` without it, and its TLS area of 5K words
below the stack's room, which lowers `HIMEM` to `0x5C800`; of its
stages, stage 0, the frame, and stage 1, the pieces, SHA-256, HMAC and
HKDF, ChaCha20-Poly1305, X25519, RSA's check, and `random_fill`, tested
with the standards' vectors and a subset of Wycheproof's, are written,
and so is stage 2, the client, encrypted but with no check of the
certificates, tested by `make tlstest` against `tools/lib/tlspeer.py`,
and stage 3, BASIC's `TCP OPEN`'s `TLS` and `HTTP$`'s `https://`, with
the `DS` values 70 to 80, tested by `basic/test/tls.py` in `make
tlstest`, and the BBC's news in `weather.bas`, and stage 4, the check
of the certificates, the chain to the anchors of the image, which
`tls/roots.py` writes from `tls/roots/*.der`, or to the DER files of
the card's `NICE/ROOTS`, the host's name, the dates, which need the
clock, and CertificateVerify, tested by the units `x509` and `chain`
with the hosts' chains of `tls/test/certs/`, and by the bad chains of
`tlspeer.py` in `make tlstest`, and in `make hwtest` by a fetch of
wttr.in; and ECDSA (#246), whose plan is its section "ECDSA and
SHA-384", with SHA-384, `tls_sha512.nasm`, entries 59 to 61, ECDSA's
check on P-256 and P-384, `tls_ec.nasm`, entry 62, on the Montgomery
products of `tls_rsa.nasm`, tested by the units `sha384`, `p256`, and
`p384`, and the certificates of ECDSA and of RSA with SHA-384, with
five anchors more of P-384, tested by the four hosts' chains of ECDSA
in the units `x509` and `chain`, and by `tlspeer.py`'s chains of ECDSA.
`build/rom_32k.bin` and
`build/rom_test_32k.bin` are the ROMs without it, for the Nexys4DDR's
tests in niceemu and `make cosim`, and `ROM_CUT` of
`synth/nexys4ddr/Makefile` cuts a bitstream's ROM to its 32K words.
`doc/` also has `CODING_STYLE.md`,
`RELEASE.md`, and `RELEASE_NOTES.md`; the root keeps only `README.md`,
`CONTRIBUTING.md`, and this file.
`src/nicemon.vhd` is the whole system and the file to read first; its
header is the authoritative address map.

## Commands

    make                  # lists the targets
    make -j test          # GHDL: synth checks, tb_hello, tb_nicemon, tb_kbd, tb_ps2, tb_ps2_nicemon, tb_text, tb_dbg, tb_dbg_host, tb_dbg_decode, tb_board_io, tb_snd, tb_rmii_rx, tb_rx_fcs, tb_eth_rx_fifo, tb_eth_tx_fifo, tb_rmii_tx, tb_eth, tb_eth_tcp, tb_eth_tcp_random, tb_sd, tb_i2c, tb_basload, check-steps, check-font, check-fmt (NICE=multi for the multi-cycle core); then the demo, the monitor, and BASIC in niceemu
    make -j formal        # SymbiYosys jobs in formal/, each task in a work directory of its own
    make lint             # vsg against doc/CODING_STYLE.md; line-length warnings are tolerated
    make typecheck        # mypy --strict on the Python files that mypy.ini lists
    make romsize          # the tables of the ROM's words in monitor/INTERNALS.md and basic/README.md and the demo's in demo/README.md, which make -C monitor test and make -C demo test check
    make diagrams         # src/system.tex and src/eth/eth.tex -> the PNGs of their READMEs (pdflatex)
    make examples         # examples_c (clang wasm32, lld, llvm), examples_nasm, and examples_basic's sieve.nasm and mandelc.c -> their build/*.bin, gathered with examples_basic/*.bas in build/examples, which make tftpd serves and the release zips
    make demo             # nice_cpu's demo at 0x40000 -> demo/build/demo.bin, a release asset, not in the ROM (#129); make -C demo test runs it under the monitor in niceemu
    make rom [FOLDER=NICE] # the ROM -> build/rom.bin (rom.mk), the monitor's image and BASIC's joined, and BASIC's as a card's file, basic/build/basic.rom, with its header (tools/basic_rom.py, #153), its files in the card's folder FOLDER; make -C monitor test and make -C basic test run build/rom_test.bin in niceemu
    make r6 [ROM=f.bin]   # Vivado bitstream, synth/r6/build/top.bit, the ROM (build/rom.bin) in the ROM unless ROM= (none) or ROM=f.bin; make r3 and make nexys4ddr likewise
    make r6 ROMPATCH=f.bin # the ROM alone into the last build's checkpoint, about a minute (synth/rompatch.tcl, #122); r3, nexys4ddr, and cor likewise
    make cor [ROM=f.bin]  # MEGA65 core files for MEGAFLASH, synth/r{3,6}/build/NiceMonMEGA65-r{3,6}.cor (coretool)
    make load FILE=p.bin  # load and start a program on the board (ETH=IP or PORT=/dev/ttyUSB1, one needed); ARGS=--monitor for one at 0x40000 under the ROM's monitor, ARGS=--bas for a BASIC program's text, typed and RUN (#167), ARGS=--basic for an image of BASIC into the ROM (#153)
    make run FILE=p.bin   # run it and print what niceemu prints, for diffing
    make mon [FILE=p.bin] # interactive shell on the link: memory, pause, step, breakpoints, disassembly, --symbols
    make bump TAG=V1.0    # nice_cpu to the tag, R6 and Nexys4DDR bitstreams, badge-mega65.json, badge-nexys4ddr.json, and verified.json, committed (--push with ARGS)
    make release TAG=V1.0 # after the bump: gates, three bitstreams, two .cor, hwtest, staged with BASIC-TAG.ROM (#153), demo.bin, weather.bin, and the examples' zip; ARGS=--publish tags and releases (doc/RELEASE.md); TAG=V1.0.1 keeps nice_cpu at V1.0
    make hwtest [ETH=IP]  # check the FPGA, program it with openFPGALoader, and test the board (ETH: its Ethernet too)
    make flash [BIT=f.bit] # write the Nexys4DDR's flash (default its top.bit), verify, wait for the start; ARGS=--erase
    make flash COR=f.cor SLOT=1 # write a slot (1-7, --flash-slot) of the MEGA65's flash over JTAG, no MEGAFLASH; checks slot 0's revision
    make linktest         # nicemon.py run --tcp on niceemu --link against plain niceemu, and mon's memory check, no board
    make tftpd [TFTP_DIR=d] [TFTP_PORT=69] # tools/nicemon.py tftpd for BASIC's LOAD and DIR, with listings for DIR "IP", "*.BIN"; ARGS=--write for SAVE and BSAVE (#155)
    make tftptest         # nicemon.py tftpd, and BASIC's TFTP in niceemu --eth-udp against it, no board
    make tcptest          # the monitor's TCP in niceemu against tools/lib/tcppeer.py, and its timers with --step-time, no board
    make tlstest          # the TLS client in niceemu against tools/lib/tlspeer.py, no board (needs cryptography)
    make tcpsoak [CONNS=2000] [SEED=1] # BASIC's TCP channels, overlapping, with the channels' and the heap's rules checked (#244), no board
    make weathertest      # examples_c/weather.c (#128): its parse on the host, and the program in niceemu against tools/lib/tcppeer.py, and so examples_basic/weather.bas, and make -C examples_nasm test and make -C examples_basic test (sieve.bas, chess.bas, connect4.bas, gomoku.bas, twinkle.bas, tunes.bas, mandelbrot.bas, mandelfn.bas, mandelc.bas, tennis.bas, maze.bas) in niceemu, no board
    make sdcard CMD=ls    # the board's SD card over the link: ls [PATH], get NAME [DEST], put SRC [NAME], del NAME, mkdir [PATH], --slot N format (ETH= or PORT=); a NAME may be a path, GAMES/CHESS.BIN (#168)
    make sdnbd            # the board's SD card as a disk over NBD, for nbd-client and a mount on Linux; holds the core until Ctrl-C (ETH= or PORT=)
    make sdtest           # nicemon.py sd and nbd on niceemu --link with images that mtools made, no board
    make screenshottest   # tools/screenshot.py against niceemu --snap in every mode with the sprites, and over niceemu --link, no board (#199)
    make ecma55           # the ECMA-55 suite (bas55 2.0's programs, fetched once) on BASIC in niceemu, against basic/test/ecma55.expected
    make cosim            # the RTL in GHDL, its debug UART on TCP, for the tools' --cosim PORT
    make cosimtest        # nicemon.py run --cosim on make cosim against plain niceemu, no board (under an hour on each core)

One testbench: `make -C sim tb_kbd` (likewise `tb_hello`, `tb_nicemon`,
`tb_ps2`, `tb_text`, `tb_board_io`, `synth-nicemon`, ...); `tb_nicemon`
is six parts, `tb_nicemon-1` to `tb_nicemon-6`, which `-j` runs side
by side, and its `G_PART = 0` runs them as one. One test of BASIC: `make -C basic
test-dbg` (`TESTS` in `basic/Makefile`). `make -C sim
check-steps` compares the step counts that `tb_nicemon` checks with
niceemu's. By hand: `make -C sim analyze` then, in
`sim/build/pipeline`, `ghdl --elab-run --std=08 --workdir=. tb_kbd`;
`tb_nicemon` and `tb_hello` take `-gG_*_FILE=` generics as `sim/Makefile`
shows, and `tb_text` with `-gG_PPM_FILE=frame.ppm` writes the frame as a
picture. Test programs are assembled with `python3
nice_cpu/assembler/niceasm.py -o x.bin x.nasm` and run with
`nice_cpu/emulator/zig-out/bin/niceemu x.bin`. CI
(`.github/workflows/ci.yml`, on Ubuntu 24.04) builds niceemu and runs
`make -C sim -j4 test` and `make cosimtest` on both cores, `make examples`,
`make -C demo test`, `make -C monitor test`, `make -C basic -j4 test`, `make -C tls test`, `make linktest`, `make tftptest`, `make tcptest`, `make tlstest`, `make tcpsoak`, `make weathertest`, `make sdtest`, `make screenshottest`, `make -j4 formal`, `make lint`, and `make typecheck`.

## Layout

- `src/`: `README.md` and `eth/README.md` are block diagrams, drawn by
  the `.tex` beside them (`make diagrams`). The system (`nicemon.vhd`),
  its memory (`mem.vhd`, with
  `ram.vhd` and `rom.vhd`), the UART (`uart_serdes.vhd`, from cmod-s7),
  which carries the link,
  the core's input FIFO (`rx_fifo.vhd`), nice_cpu's devices at
  `FFFFFF20`–`7F`, its FPU at `88`–`8F`, and its sound at `08`–`0F`,
  the synthesizer and, but on the Nexys4DDR, the sample player
  (`devices.vhd`, `G_SOUND`, #176), with their mixer, `snd/snd_mix.vhd`,
  which on the MEGA65 interpolates each source (`G_SOUND_INTERP`,
  `snd/snd_interp.vhd`, #181),
  and the boards' outputs, the 1-bit modulator of the R3's jack and the
  Nexys4DDR's, `snd/snd_pdm.vhd`, and the R6's DAC over I2S,
  `snd/snd_i2s.vhd`, and on both MEGA65 boards HDMI's audio packets
  at 48 kHz (`synth/mega65/mega65.vhd`, `G_HDMI_AUDIO`, #182), the board's
  registers at `FFFFFF90`–`9F` (`board_io.vhd`) and the screen's at
  `FFFFFF80`–`87` (`scr_regs.vhd`), the gate of their read data (`bus_pkg.vhd`), the
  UART's baud rates (`uart_pkg.vhd`, which
  `board_io.vhd` and the debugger share), the keyboards (`kbd_m65.vhd` and
  `kbd_m65_ascii.vhd` for the MEGA65, `kbd_ps2.vhd` and `kbd_ps2_ascii.vhd` for
  the Nexys4DDR's PS/2, and the debugger's toggle keys, `kbd_m65_toggle.vhd`
  and `kbd_ps2_toggle.vhd`, and the keys held down, the bitmap of USB HID
  IDs at `0xFFFC0000` (#191), `kbd_m65_keys.vhd` and `kbd_ps2_keys.vhd`,
  which `nicemon.vhd` ORs with those that the link holds, #216), the on-board debugger (`dbg/dbg.vhd`,
  `dbg/dbg_host.vhd`, its adapter to the link's side port, `nicemon`'s
  `dbg_*` ports, `dbg/dbg_decode.vhd`, the decode of an instruction, and
  `dbg/dbg_set.vhd`, the text and the parse of the settings page), the
  Nexys4DDR's display and RGB LED drivers (`seg7.vhd`, `rgb_pwm.vhd`), the Ethernet station (`eth/eth.vhd`: the
  RMII receiver and transmitter, the check of the frames, their FIFOs
  between the clocks, the MAC filter and ARP responder,
  `eth/eth_arp.vhd`, the ping responder, `eth/eth_icmp.vhd`, and the
  TCP server of the debug link, `eth/eth_tcp.vhd`, with its parser of
  segments, `eth/eth_tcp_rx.vhd`, its choice of the segments to send,
  `eth/eth_tcp_pick.vhd`, their sender, `eth/eth_tcp_tx.vhd`, its
  buffers, `eth/eth_tcp_buf.vhd`, and its retransmission timer,
  `eth/eth_tcp_timer.vhd`, the station's side of the port for Ethernet
  frames at `FFFFFFC0`–`CF`, `eth/eth_frames.vhd`, with nice_cpu's
  `eth_regs.vhd` in `devices.vhd`, and the arbiter of the frames to
  send, `eth/eth_arb.vhd`), the SD card controller at `FFFFFFA0`–`AF` (`sd/sd.vhd`,
  with nice_cpu's `sd_regs.vhd`, the engine in SPI mode, `sd/sd_spi.vhd`, and
  its byte shifter, `sd/sd_spi_byte.vhd`), the I2C master at
  `FFFFFF97`–`9C` (`i2c.vhd`, in `board_io.vhd`, #105), which does a
  whole transaction with a chip of the board's bus, the MEGA65's
  real-time clock or the Nexys4DDR's temperature sensor, and
  `system.vhd`, which every board instantiates.
  `nice_core.vhd` with one architecture from `src/core/` wraps whichever
  nice_cpu core `core.mk` selects (`NICE=pipeline`, the default, or `multi`).
- `src/video/`: `text.vhd` shows the screen with a cursor and a display
  offset, and the debugger's overlay; `scr_ram.vhd` is its dual-clock copy,
  and the overlay's memory; `font.vhd` the fonts at `0xFFFE0000`–`3FFF`
  (issue #71), the font RAM (`font_ram.vhd`) and the character ROM
  (`font_rom.vhd`), which `nicemon`'s `fnt_*` ports reach and the font
  base at `0xFFFFFF86` selects; `vid_mem.vhd` the block for video at
  `0xFFFD0000`–`7FFF` on the MEGA65, the palette of the bitmap mode
  (#189) and the sprites' memories (#190), each a `vid_ram.vhd`, which
  `nicemon`'s `vid_*` ports reach, and `sprite.vhd` the sprites, drawn
  into line buffers; `font_pkg.vhd`, Spleen with blocks and arrows, is generated by
  `font/gen_font_pkg.py` from niceemu's `font.zig` (check-font, #171); `video_pkg.vhd` has the video modes and
  `pix.vhd` the pixel coordinates, both from MandelbrotMEGA65.
- `synth/`: `Makefile.inc` is the Vivado build, `rompatch.tcl` its patch of the ROM alone, `common/` the clocks,
  `mega65/` what the R3 and R6 share (keyboard, DAC, HDMI), `r3/`, `r6/`,
  and `nexys4ddr/` the boards. See `synth/README.md`, with the history of its
  numbers in `synth/HISTORY.md`, and
  `.claude/rules/synth.md` when working there.
- `sim/`: the GHDL testbenches and their `.nasm` programs, a model of
  an SD card, `sd_card_model.vhd`, of an I2C chip with registers,
  `i2c_chip_model.vhd`, and of a PS/2 keyboard, `ps2_kbd_model.vhd`;
  `sim/cosim/` is
  the system with its UART on TCP (`tb_cosim.vhd`, `cosim.c`), with a
  model of the R6's real-time clock on its I2C bus. `formal/`: the
  SymbiYosys wrappers; the checks themselves are `G_FORMAL` blocks in the
  sources. `tools/`: `nicemon.py`, the one command of the tools that
  users run, with the subcommands `load`, `run`, `mon`, `sd`, `nbd`,
  `flash`, and `tftpd`, each a module of `tools/lib/` that it imports
  when it runs (#156; V3.1 removed the old names, `load.py` and the
  others, #159). `tools/lib/` is a package
  of the modules that are not commands (#166), which its `README.md`
  lists, imported as
  `from lib.boardlink import ...` and `from lib import cli`: `cli.py`
  (the messages on stderr and the exit codes that the subcommands
  share), `boardlink.py` (the link: nice_cpu's
  `debugger/nicelink.py`, on the UART or over TCP to `niceemu --link`,
  with the board's Ethernet port and `make cosim`; the tools import it
  first, as it puts nice_cpu's `debugger/` on the path), `load.py`
  (around nice_cpu's `nicebin.py`, with the board's memory), `run.py`,
  `mon.py` (nice_cpu's `nicedbg.py` with the board's hooks), `flash.py`
  (with `jtag.py`, the JTAG cable of the board's UART, which hwtest
  shares, and `spiflash.py`, the MEGA65's flash through
  openFPGALoader's bridge with pyftdi, which clears the sectors' DYB
  protection), `sdcard.py` (the SD card's files over the link, with
  FAT32 read and written on the host in the ROM's order, which hwtest
  shares, #61), `sdnbd.py` (the whole card as a block device over NBD,
  for a mount on Linux, with sdcard.py's sectors), `tftpd.py` (the
  TFTP server for BASIC's `LOAD` and `DIR`, with listings, #95, and
  with `--write` for its `SAVE` and `BSAVE`, #155), `tlspeer.py` (TLS
  servers on tcppeer.py, of Python's ssl and of raw records, #235), and `tcppeer.py`
  (a scripted peer on niceemu's frames, #111). The commands in `tools/`
  are `hwtest.py`, `sdtest.py`, `bump.py`, `release.py`, `linktest.py`,
  `tftptest.py`,
  `tcptest.py` (the monitor's TCP, against `tcppeer.py`), `tlstest.py`
  (the TLS client, against `tlspeer.py`), `weathertest.py` (the weather
  display against it, #128),
  `cosimtest.py`, `romsize.py` (the tables of the ROM's words in
  `monitor/INTERNALS.md` and `basic/README.md` and the demo's in
  `demo/README.md`, which the tests of the monitor and the demo
  check), `basic_rom.py` (the header of BASIC's image, filled in and
  checked, for the ROM and for a card's file, #153), `basic_help.py`
  (the lines of BASIC's `HELP`, `basic/help.txt`, encoded by pairs
  for its image), `ram_map.py`
  (the tables of the monitor's RAM and BASIC's in their
  `INTERNALS.md`, checked against the `.EQU`s), `screenshot.py`
  (a program's screen in niceemu, or a board's over the link, as a PNG,
  in its mode and with its sprites, #199), `screenshottest.py` (its
  check against niceemu's `--snap`), and `noise.py` (the raw samples of
  the board's source of noise, the XADC at `0xFFFFFF53`,
  `synth/common/xadc_noise.vhd`, recorded by `noise.nasm`, and their
  min-entropy, #230). The examples are in three
  folders, each with a Makefile and a README on its tools, how to build
  and run the programs: `examples_c/`, C programs built through
  nice_cpu's wasm translator, with the weather display of #128,
  `weather.c`, for the monitor, a release asset of its own as
  `weather.bin`, whose text, `weather_parse.c`, is tested on the host
  with the answers of `examples_c/test/`; `examples_nasm/`, programs in
  NICE assembly, the tests of the sound by ear, `sound.nasm` and
  `hightone.nasm`, run in niceemu; and `examples_basic/`, BASIC
  programs, `sieve.bas`, the example of BASIC with assembly, which
  loads its routine of machine code, `sieve.nasm` beside it, above its
  `HIMEM` and calls it with `USR`, `weather.bas`, the weather
  display in BASIC, which fetches with BASIC's `HTTP$` (#170), with
  the news of the BBC's feed under it, over `TCP OPEN`'s `TLS` (#235),
  `chess.bas`, a very simple chess program in BASIC alone, after
  nice_chess, with its board drawn in pieces of the font RAM and as
  text with `GRAPHIC = 0`, tested both ways, the drawn one under the
  Nexys4DDR's size of the RAM, its pieces drawn from DejaVu Sans by
  `chess_pieces.py` (Pillow), `connect4.bas`, Connect Four for two
  players or against the computer, with its board drawn with a disc of
  the font RAM and as text, tested both ways, and a search that keeps
  the open fours up to date, `gomoku.bas`, Gomoku on a board of 15 by
  15, for two players or against the computer, which scores each free
  cell by the fives through it and searches the best of them ahead,
  with its board drawn with stones and
  lines of the font RAM and as text, tested both ways,
  `twinkle.bas`, a tune on two voices with `PLAY`,
  `tunes.bas`, two more, The Wellerman and Ievan Polkka,
  `mandelbrot.bas`, the Mandelbrot set in the chunky mode,
  `mandelfn.bas`, the same with its inner loop a function of `COMPILE`,
  and `mandelc.bas`, with it in C, `mandelc.c`, which
  nice_cpu's `nicebuild.py --entries` builds into a routine
  that it calls with `USR`, and `tennis.bas`, a tennis game against
  the computer with sprites, from nice_tennis, which the test's bot,
  `test/tennis.py`, plays over the link (#216), and `maze.bas`, a
  game in a maze, after QNICE-FPGA's `maze2d.c`, carved and drawn by
  compiled functions, with a sprite for the player, all tested in
  niceemu.
  `demo/`: nice_cpu's demo (`nice_cpu/demo`,
  since V1.7), built by its Makefile with the board's `text.nasm`, a
  program at 0x40000, `demo.bin`, which the release ships as an asset of
  its own and BASIC's `LOAD "DEMO.BIN"` and `SYS 0x40000` run; it left the ROM
  in V2.1 (#129).
  The ROM is three images, assembled apart (#152), which `rom.mk` joins
  into `build/rom.bin`, and the tests' into `build/rom_test.bin`: the
  monitor's at 0, BASIC's at `0x2800`, `BASIC_BASE`, whose two
  vectors, the cold start and the warm start, are all the monitor knows
  of it, and the TLS image's at `0x8000` (`tls/`, doc/TLS.md), whose
  header and vectors are all the monitor knows of it, with its pieces,
  `tls_sha.nasm`, `tls_hmac.nasm`, `tls_aead.nasm`, `tls_bn.nasm`,
  `tls_sha512.nasm`, `tls_x25519.nasm`, `tls_rsa.nasm`, `tls_ec.nasm`,
  `tls_rand.nasm`, and
  `tls_x509.nasm`, the certificates' fields, its client,
  `tls_client.nasm`, its anchors, `build/tls_roots.nasm`, which
  `roots.py` writes with `x509.py`, the same parse in Python, and its
  tests in `tls/test/`, whose units `vectors.py` writes. `basic/`: BASIC
  (`basic.nasm`, the vectors, the main loop (#54, stage 1 #112), its
  scanner of a line (#115), its keywords and messages, the decoder of
  `HELP`'s lines, which are `help.txt`, a line each, and the
  map of its RAM, `basic_expr.nasm`, the numbers of stage 2 (#113):
  the tokenizer of a line, the expressions on the FPU, the variables,
  the errors, and `PRINT`, `LET`, and `POKE`, with the functions of
  stage 6 (#117), `basic_prog.nasm`, the
  programs of stage 3 (#114): the lines from `V_PBEG`,
  `0x40000` (#238), `LIST`, `RUN`,
  the jumps, the loops, BASIC's line input, the break key, the keys
  typed ahead, `INPUT`, `GET`, the arrays, `HIMEM`, and the indent and
  the colors of `LISTO` (#174), `basic_cmd.nasm`, the routines of the statements
  that were the monitor's commands, and `SAVE` and `LOAD` of a
  program's text (#60), and `CD` (#217), `DHCP`, `NTP`, TFTP, `HTTP$` and `URL$` (#170),
  UDP's statements (#194), and TCP's (#207), with TLS (#235), in
  `basic_net.nasm`, `TIME` in `basic_time.nasm`, `DIS` in
  `basic_dis.nasm`, and the screen editor of stage 7 (#118), with
  `FIND` and `CHANGE` (#162), in `basic_edit.nasm`, and the strings of stage 5 (#116), with
  `DATA`, `READ`, and `TIME$`, in `basic_str.nasm`, and `ON`,
  `DEF FN`, `DEF PROC`, `LOCAL`, `DO` and `LOOP`, and the block `IF`
  of stage 8 (#119) in `basic_struct.nasm`, and `TRAP`, `RESUME`,
  `ER`, `EL`, and `ERR$` of stage 9 (#120), with `DS`, `DS$`, and the
  failures as errors (#158), in `basic_trap.nasm`, and
  `TI`, `SLEEP`, `FOREGROUND`, `BACKGROUND`, `CURSOR`, and `RCURSOR`
  of stage 10 (#121), `USR` (#179), and `SPRITE`, `MOVSPR`,
  `SPRCOLOR`, and `SPRDEF` (#192), and `CHAR`, `SCRCHR`, and `SCRCOL`
  (#196), and `GRAPHIC`, `DOT`, `RDOT`, and `PALETTE` (#204), in
  `basic_mach.nasm`, and
  `ON FRAME GOSUB`'s handler (#193), called by `run` in
  `basic_prog.nasm`, and
  `OPM`, `SOUND`, `VOL`, `ENVELOPE`, `INSTRUMENT`, `PLAY`, `TEMPO`,
  `RPLAY`, `SAMPLE`, `RSAMPLE`, and the tick of the sound (#178), in `basic_snd.nasm`,
  and the data files of #180 and #186, `DOPEN#`, `APPEND#`, `DCLOSE`,
  `PRINT#`, `INPUT#`, `LINE INPUT#`, `GET#`, `BPUT#`, `SEEK#`, `BGET`,
  `EOF`, `LOF`, and `DIR$`, in
  `basic_file.nasm`, and the debugger of #200, `TRACE`, `STEP`,
  the line shown at a stop, `VARS`, `WHERE`, and `BREAK`, and `PROFILE`
  (#229), in `basic_dbg.nasm`, and
  `COMPILE` (#219), whose three stages are written, the functions on one
  line, those over lines, and `FOR`, `GOTO`, `POKE`, and the elements of
  arrays (#222), and the procedures of `DEF PROC`, with `LOCAL` (#231),
  in `basic_comp.nasm`), on the entries of the dispatch table alone, as a
  program is, with its tests of the statements in `basic/test/`, its
  benchmarks in `basic/bench/`, the ECMA-55 suite's runner,
  `basic/test/ecma55.py`, and
  `basic/README.md`, its build and its tests.
  `monitor/`: the monitor for the ROM in NICE assembly (`monitor.nasm`,
  the dispatch table, the HAL, and the map of its RAM, the sector
  routines in `monitor_sd.nasm`, FAT32 in `monitor_fat.nasm` (#149),
  with the current folder (#217),
  the network in `monitor_eth.nasm`, TCP in `monitor_tcp.nasm`, #111,
  the clock in `monitor_clock.nasm` (#148): `clock_set`, the dates of
  files (#109), and the clock from the real-time clock at the cold
  start (#105), the loader of BASIC's image from a card's `BASIC*.ROM`
  in `monitor_basic.nasm` (#153), and in `common.nasm` what both images share, each with
  a copy of its own, with `BASIC_BASE` and the vectors, and of
  `monlib.nasm` and `mon.nasm` the part that it calls, `rom.mk`), all of
  it assembly, with no C in the ROM (#149; its tests need clang for
  their programs in C, and mtools, `mkfs.fat`, and `sfdisk`), the
  routines that
  programs join (`monlib.nasm`), the stubs and the header through which
  a program calls the entries (`mon.nasm`, `mon.h`, and `mon_c.nasm`,
  the stubs that turn a C pointer into an address), and its tests in
  niceemu (`test/`, with `cat rom_test.bin prog.bin`), those of FAT32
  among them, though they type BASIC's statements. `monitor/README.md`
  is the monitor for those who use it and write programs for it, and
  `monitor/INTERNALS.md` the routines with no entries, the scrollback,
  FAT32, the ROM's words, and the build and the tests.
  `basic/README.md` is BASIC for those who use it: its statements,
  `DIS`, and `LOAD`'s lines, and its build, its tests, and its words,
  and `basic/INTERNALS.md` how it keeps a program in memory: the
  lines, the kinds of token and their bits, the variables, the heap,
  and a worked example.

## Rules and pitfalls

- Behavior starts in nice_cpu: its `doc/ISA.md` for the CPU, its
  `doc/DEVICES.md` for the devices, the emulator for the rest. This repository follows them,
  never the reverse. The submodule has its own `CLAUDE.md` and tests.
- Tags follow nice_cpu's (doc/RELEASE.md): `V1.0` here pins nice_cpu's
  `V1.0`, and `V1.0.1`, `V1.0.2`, and so on are releases that keep the
  submodule. The submodule pins only nice_cpu tags. `RC02` and `RC04` to
  `RC06` came before. CI takes its Zig version from nice_cpu's own CI.
  A release's notes start with its dated section of `doc/RELEASE_NOTES.md`.
- After a submodule bump: `make -C nice_cpu/emulator build` (the tools and
  `hwtest` use `nice_cpu/emulator/zig-out/bin/niceemu`, and a stale binary
  checks old behavior), `python3 font/gen_font_pkg.py
  nice_cpu/emulator/src/font.zig > src/video/font_pkg.vhd` when the tag
  changed niceemu's font, as check-font fails until then, `make -j
  test`, a look at the "Compared with the emulator" table, and a new
  bitstream, as the core's timing margin at 100 MHz is small.
- A bitstream with a ROM boots from it. The tools hide it with bit 3 of the
  control register (a link write of `0000000D` to `FFFFFFF0` to hold,
  clear, and hide, then `00000008` to run), so a program loads at 0 as in
  the emulator.
- While the core runs, the link reaches only its debug registers at
  `FFFFFFD0`–`FF`, and the link reads the console and the read counter as
  0. A hold of a running core leaves R0–R15 undefined. Bit 4 pauses the
  core (link version 2): the link sends `p`, and reaches everything while
  paused, with R0–R15 defined and the counters stopped. Bits 4 and 5 step
  a paused core (version 3): one step, then `p` again, or `h`. Version 4
  has `G_BREAKS` breakpoints, 4 on every board, at `FFFFFFF4`–`FF`: the
  core pauses on its own before one, and the link sends `x` instead of
  `p`. In version 5 a clear ends the halt: bit 1 of the control register,
  the halt reason, and the stop register become 0. Version 6 writes
  R1–R15 while paused, and over Ethernet a console byte waits up to
  50 ms for room in the full FIFO before it is lost. Version 7 starts
  the registers at `FFFFFFD0`, and has `G_WATCHES` watchpoints, 4 on
  every board, at `FFFFFFD4`–`DB`: the core pauses after a step that hit
  one, and the link sends `w`. Version 8 had the NMI request at
  `FFFFFFD7`. Version `0x10`, major 1, from nice_cpu V3.0, drops the
  hidden state, the wait, and the NMI request: `FFFFFFD0`–`D3` and
  `D7` are reserved and read 0, bits 6 to 10 of the control register
  read 0, and the halt reasons 3 and 4 do not occur. The tools stop on
  a board of major 0.
- The tools take `--eth HOST[:PORT]` for the board's link over TCP on
  its Ethernet port, 4510 by default, once 0xFFFFFFB0 gives it an IP
  address. It is the line, as the UART is: no `b` notice at connect, and
  a half-close is a break. While a host is connected, the UART's link
  bytes are dropped. `make hwtest` tests the station last, setting its
  address by typing BASIC's `IP` over the UART. Without `ETH`,
  or when no frame reaches the board, it prints NOT COVERED and still
  exits 0, so read the summary after an Ethernet change.
- The tools take `--tcp PORT` for `niceemu --link PORT` (PORT 0 prints the
  port it picked on stderr). `make linktest` runs `nicemon.py run --tcp` against
  plain `niceemu`, which checks the tools without a board.
- The tools take `--cosim PORT` for `make cosim`, the RTL in GHDL at
  about 250 UART bytes a second. That connection is a UART line: no `b`
  notice, and a half-close is a break. hwtest.py's `QUIET` and
  `RUN_TIMEOUT` and boardlink's `COSIM_WAIT` are the waits it needs.
- American spelling everywhere, in comments, documentation, and identifiers
  (color, analyze, synchronize, behavior). The third-party files that are
  copied unchanged keep theirs, and so do the names they define, such as
  the entity `serialiser_10to1_selectio`.
- Every README, `doc/SYSTEM.md`, `doc/DEBUG_LINK.md`, and `CONTRIBUTING.md` is kept in step with
  the code it describes, in plain short sentences with the Oxford comma.
  Commit messages follow the 50/72 style: the subject is a short sentence
  of at most 50 characters, and the body, after a blank line, has lines
  of at most 72 characters and says what was wrong and what changed.
- VHDL follows `doc/CODING_STYLE.md` (3-space indent, `_i`/`_o` ports, `C_`/`G_`
  names, `synthesis`/`simulation` architectures, long headers with THEORY OF
  OPERATION and RESET). `synth/r3/max10.vhd` and `synth/mega65/hdmi/` are
  third-party, unlinted, and copied unchanged.
- CI's GHDL (Ubuntu 24.04) cannot synthesize `to_slv` from
  `numeric_std_unsigned` (`unhandled dyn operation`), though a newer
  local GHDL can. In synthesized code, write
  `std_logic_vector(to_unsigned(n, w))` with `numeric_std`. Run `make
  lint` before a commit: vsg reports its errors in phases, so fixing
  one can bring up others, which `vsg -c vsg.yml -f FILE --fix` sorts.
- A dual-clock memory must be an entity of its own, or Vivado makes LUTRAM
  of it; grep the Vivado log for `Synth 8-6849` after changing one.
- Every registered board pin carries `IOB TRUE` in the board's XDC, with a
  plain register in front of the pin and no logic between them.
- `tb_nicemon` uses small sizes (RAM 4K, ROM 2K, screen 4K words, FIFO 16
  bytes) and a fast UART, so addresses and limits there differ from the board.
  The fonts live in the display, so a testbench of `nicemon` without
  `text.vhd` instantiates `font.vhd` itself (`tb_nicemon`, `tb_cosim`), or
  its fonts read 0.
- `.bin` files are text, one `address word` hex pair per line (ISA.md §10.4).
