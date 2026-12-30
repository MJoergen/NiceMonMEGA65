# The top-level Makefile. It runs the Makefiles of the subdirectories.
# "make" lists the targets.

# The core: pipeline (the default) or multi, for test, r3, r6, and nexys4ddr (core.mk)
NICE   ?= pipeline
export NICE
PYTHON ?= python3
PORT   ?=
ETH    ?=
ARGS   ?=
# The line of load, run, and mon: the Ethernet port with ETH=IP, or the
# serial device PORT; ARGS may pick --tcp or --cosim instead
LINK    = $(if $(ETH),--eth $(ETH)) $(if $(PORT),--port $(PORT))
EMU     = nice_cpu/emulator/zig-out/bin/niceemu
# The ROM, build/rom.bin, and the tests', build/rom_test.bin, from the
# images of monitor/ and basic/ (rom.mk)
ROOT    = .
include rom.mk

.PHONY: help test formal lint typecheck diagrams romsize examples demo rom r3 r6 nexys4ddr cor bump release load run mon view sdcard sdnbd flash hwtest linktest sdtest ecma55 tcpsoak tftpd tftptest tcptest httptest tlstest sshtest weathertest screenshottest viewtest cosim cosimtest clean

# Every target but these needs the nice_cpu submodule
ifeq ($(wildcard nice_cpu/hdl/src/nice_pkg.vhd),)
ifneq ($(filter-out help lint clean,$(or $(MAKECMDGOALS),help)),)
$(error nice_cpu is not checked out; run "git submodule update --init")
endif
endif

help:
	@echo "Targets:"
	@echo "  make test       run the GHDL simulation tests (needs GHDL), and the tests of"
	@echo "                  the demo, the monitor, BASIC, and the TLS image in niceemu"
	@echo "  make [-j4] formal"
	@echo "                  run the formal checks (needs Yosys, its GHDL plugin,"
	@echo "                  SymbiYosys, and Yices)"
	@echo "  make lint       check the VHDL against doc/CODING_STYLE.md (needs vsg)"
	@echo "  make typecheck  mypy --strict on the Python tools and scripts (needs mypy)"
	@echo "  make diagrams   render the block diagrams, src/*.tex and src/eth/*.tex, to PNG"
	@echo "                  (needs pdflatex and pdftoppm)"
	@echo "  make romsize    write the tables of the ROM's and the demo's words into"
	@echo "                  monitor/INTERNALS.md, basic/README.md, tls/README.md, and"
	@echo "                  demo/README.md, which make test checks"
	@echo "  make examples   build the examples of examples_c, examples_nasm, and"
	@echo "                  examples_basic, and gather them in build/examples"
	@echo "                  (needs clang)"
	@echo "  make demo       build the demo, demo/build/demo.bin, a program at 0x40000"
	@echo "                  under the monitor"
	@echo "  make rom [FOLDER=NICE]"
	@echo "                  build the ROM, the monitor, BASIC, and the TLS image, to"
	@echo "                  build/rom.bin, the default ROM of the boards' targets; its"
	@echo "                  files are in the SD card's folder FOLDER, which a board's"
	@echo "                  target takes too"
	@echo "  make r3 [ROM=prog.bin]"
	@echo "                  build the bitstream for the MEGA65 R3 (needs Vivado)"
	@echo "  make r6 [ROM=prog.bin]"
	@echo "                  build the bitstream for the MEGA65 R6; the core boots"
	@echo "                  at reset from the .bin file, the monitor by default,"
	@echo "                  and ROM= (empty) leaves it held for the link"
	@echo "  make nexys4ddr [ROM=prog.bin]"
	@echo "                  build the bitstream for the Digilent Nexys4DDR, with"
	@echo "                  the ROM as for r6"
	@echo "  make r6 ROMPATCH=prog.bin"
	@echo "                  put prog.bin into the ROM of the last r6 build, in about"
	@echo "                  a minute, without synthesis, placement, or routing;"
	@echo "                  likewise r3, nexys4ddr, and cor"
	@echo "  make cor [ROM=prog.bin]"
	@echo "                  build the MEGA65 core files, synth/r3/build/NiceMonMEGA65-r3.cor"
	@echo "                  and synth/r6/build/NiceMonMEGA65-r6.cor, for MEGAFLASH"
	@echo "                  (needs Vivado and coretool, from mega65-tools)"
	@echo "  make bump TAG=V1.0 [ARGS=--push]"
	@echo "                  move nice_cpu to the tag, build the R6 and Nexys4DDR bitstreams,"
	@echo "                  and commit badge-mega65.json, badge-nexys4ddr.json, and"
	@echo "                  verified.json (needs Vivado)"
	@echo "  make release TAG=V1.0[.1] (PORT=/dev/ttyUSB1 | ARGS=--publish)"
	@echo "                  build, test, and stage a release in build/release (V1.0.1"
	@echo "                  keeps nice_cpu at V1.0); with"
	@echo "                  --publish, tag it and create the GitHub Release (doc/RELEASE.md)"
	@echo "  make load FILE=prog.bin (ETH=IP | PORT=/dev/ttyUSB1) [ARGS=--hold]"
	@echo "                  load a program into the board (MEGA65 or Nexys4DDR) and"
	@echo "                  start it; ARGS=--monitor runs one at 0x40000 under the"
	@echo "                  monitor in the ROM, ARGS=--bas types a BASIC program's"
	@echo "                  text, prog.bas, into the ROM's BASIC and runs it, and"
	@echo "                  ARGS=--basic puts an image of"
	@echo "                  BASIC, such as basic/build/basic.rom, into the ROM"
	@echo "  make run FILE=prog.bin (ETH=IP | PORT=/dev/ttyUSB1) [ARGS='--input in.txt --dump 0x100:16 --screen --timeout 5']"
	@echo "                  run a program on the board, and print what niceemu prints"
	@echo "  make mon [FILE=prog.bin] (ETH=IP | PORT=/dev/ttyUSB1)"
	@echo "                  an interactive shell on the debug link: read and write"
	@echo "                  memory, pause, step, breakpoints, and the console"
	@echo "  make view [FILE=prog.bin] (ETH=IP | PORT=/dev/ttyUSB1) [ARGS='--share 20']"
	@echo "                  show the board's screen in a web browser, at"
	@echo "                  http://localhost:8080, and type on the board from there"
	@echo "  make sdcard CMD='ls [PATH] | get NAME [DEST] | put SRC [NAME] | del NAME | mkdir [PATH] | rmdir PATH | --slot N format' (ETH=IP | PORT=/dev/ttyUSB1)"
	@echo "                  list, copy, write, or delete the files of the folder NICE"
	@echo "                  of the board's SD card, over the debug link"
	@echo "  make sdnbd (ETH=IP | PORT=/dev/ttyUSB1) [ARGS='--read-only --slot 1']"
	@echo "                  serve the board's SD card over NBD, for nbd-client and a"
	@echo "                  mount of its files on the host; holds the core until Ctrl-C"
	@echo "  make hwtest PORT=/dev/ttyUSB1 [BIT=synth/r6/build/top.bit] [ETH=IP]"
	@echo "                  check that the FPGA on PORT's board is the part BIT was"
	@echo "                  built for, and a MEGA65's flash chip that of BIT's board"
	@echo "                  (ARGS=--no-board-check skips that), program it with BIT,"
	@echo "                  and run the tests (needs openFPGALoader); for the"
	@echo "                  Nexys4DDR, give BIT=synth/nexys4ddr/build/top.bit; ETH=IP"
	@echo "                  also tests the Ethernet station, which gets that address"
	@echo "  make flash PORT=/dev/ttyUSB1 [BIT=synth/nexys4ddr/build/top.bit] [ARGS=--erase]"
	@echo "                  write BIT into the Nexys4DDR's flash, from which the board"
	@echo "                  starts with jumper JP1 on QSPI (needs openFPGALoader)"
	@echo "  make flash PORT=/dev/ttyUSB1 COR=synth/r6/build/NiceMonMEGA65-r6.cor SLOT=1"
	@echo "                  write the core file COR into slot SLOT, 1 to 7, of the"
	@echo "                  MEGA65's flash over JTAG, with no key held at power on,"
	@echo "                  and start it"
	@echo "  make linktest   compare tools/nicemon.py run on niceemu --link with niceemu,"
	@echo "                  and check mon's check of the memory, without a board"
	@echo "  make screenshottest  check tools/screenshot.py against niceemu --snap, in"
	@echo "                  every mode and with the sprites, and over niceemu --link,"
	@echo "                  without a board"
	@echo "  make viewtest   check tools/nicemon.py view, and its page's drawing in"
	@echo "                  Node.js, on niceemu --link, without a board"
	@echo "  make sdtest     check tools/nicemon.py sd and tools/nicemon.py nbd on niceemu --link"
	@echo "                  with images of a card, without a board"
	@echo "  make ecma55     run the ECMA-55 conformance suite on BASIC in niceemu, and"
	@echo "                  compare each program's outcome with basic/test/ecma55.expected;"
	@echo "                  fetches bas55 2.0's programs the first time"
	@echo "  make tftpd [TFTP_DIR=build/examples] [TFTP_PORT=69] [ARGS=--write]"
	@echo "                  serve the files of TFTP_DIR to BASIC's LOAD and DIR, with"
	@echo "                  listings for DIR \"IP\", \"*.BIN\" (port 69 needs root);"
	@echo "                  ARGS=--write takes SAVE's and BSAVE's files too"
	@echo "  make tftptest   check tools/nicemon.py tftpd, and BASIC's TFTP in niceemu"
	@echo "                  against it, without a board"
	@echo "  make tcptest    check the monitor's TCP in niceemu against tools/lib/tcppeer.py,"
	@echo "                  and its timers with --step-time, without a board"
	@echo "  make httptest   check the monitor's HTTP client in niceemu against"
	@echo "                  tools/lib/tcppeer.py and tlspeer.py, without a board"
	@echo "                  (needs cryptography)"
	@echo "  make tlstest    check the ROM's TLS client, and BASIC's TLS, in niceemu against"
	@echo "                  the TLS servers of tools/lib/tlspeer.py, without a board"
	@echo "                  (needs cryptography)"
	@echo "  make sshtest    check the ROM's SSH server and client in niceemu against those of"
	@echo "                  tools/lib/sshpeer.py and OpenSSH's ssh and sshd, without a board"
	@echo "                  (needs cryptography, ssh, sshd, ssh-keygen, and mtools)"
	@echo "  make tcpsoak [CONNS=2000] [SEED=1]"
	@echo "                  a soak test of BASIC's TCP channels in niceemu: CONNS"
	@echo "                  connections against tools/lib/tcppeer.py, up to 4 at once,"
	@echo "                  with the rules of the channels and the heap checked,"
	@echo "                  without a board; tools/release.py runs it"
	@echo "  make weathertest  check examples_c/weather.c, its parse on the host and the"
	@echo "                  program in niceemu against tools/lib/tcppeer.py, and so"
	@echo "                  examples_basic/weather.bas, and run the tests of"
	@echo "                  examples_basic and examples_nasm in niceemu,"
	@echo "                  without a board"
	@echo "  make cosim [COSIM_PORT=4000] [ROM=prog.bin]"
	@echo "                  run the system in GHDL with its debug UART on a TCP port,"
	@echo "                  for the tools' --cosim PORT, until it is stopped"
	@echo "  make cosimtest  compare tools/nicemon.py run on the simulated system with niceemu,"
	@echo "                  without a board (under an hour)"
	@echo "  FLOW=default|timing  with a board's target picks Vivado's directives"
	@echo "                  (synth/Makefile.inc)"
	@echo "  NICE=pipeline|multi  with test, cosim, or a board's target picks nice_cpu's"
	@echo "                  pipelined core (the default) or its multi-cycle core"
	@echo "  make clean      remove the build output"

test:
	$(MAKE) -C sim test
	$(MAKE) -C demo test
	$(MAKE) -C monitor test
	$(MAKE) -C basic test
	$(MAKE) -C tls test

# The tables of the ROM's words in monitor/INTERNALS.md,
# basic/README.md, and tls/README.md, and of the demo's in demo/README.md
romsize:
	$(MAKE) -C monitor romsize
	$(MAKE) -C demo romsize

# The formal checks of formal/: each task of each .sby file must pass, as
# a target of its own, so that "make -j4 formal" runs them side by side. Each
# task has a work directory of its own in formal/build, for a recent SymbiYosys
# keeps a status database in each one.
SBY ?= sby
FORMAL_TASKS = rx_fifo-prove rx_fifo-cover board_io-prove board_io-none board_io-i2c board_io-cover \
               scr_regs-prove scr_regs-cover devices-prove devices-cover \
               devices-prove_sd devices-cover_sd \
               mem-prove mem-model mem-cover \
               nicemon-run nicemon-link nicemon-cover \
               nicemon-rom nicemon-rom_cover nicemon-sd nicemon-sd_cover \
               eth_tcp_timer-prove eth_tcp_timer-cover \
               eth_tcp_buf-prove eth_tcp_buf-model eth_tcp_buf-cover \
               eth_tcp_pick-prove eth_tcp_pick-cover \
               eth_tcp_rx-prove eth_tcp_rx-cover eth_tcp_tx-prove eth_tcp_tx-cover \
               rx_fcs-prove rx_fcs-cover eth_arb-prove eth_arb-cover \
               eth_tcp-prove eth_tcp-cover \
               eth_rx_fifo-prove eth_rx_fifo-cover eth_tx_fifo-prove eth_tx_fifo-cover \
               dbg_host-prove dbg_host-cover sd_spi-prove sd_spi-cover \
               i2c-prove i2c-cover fpu_port-bmc fpu_port-cover

formal: $(addprefix formal-,$(FORMAL_TASKS))

formal-%:
	@mkdir -p formal/build
	@job=$(word 1,$(subst -, ,$*)); task=$(word 2,$(subst -, ,$*)); \
	cd formal && $(SBY) -f -d build/$${job}_$$task $$job.sby $$task > build/$${job}_$$task.log 2>&1; \
	if [ $$? -eq 0 ]; then echo "PASS formal $$job $$task"; else echo "FAIL formal $$job $$task"; \
	  grep -aE "Assert failed|Unreached|ERROR|DONE \((FAIL|UNKNOWN|ERROR)|summary: +(failed|counterexample|unreached)" \
	    build/$${job}_$$task.log || tail -n 5 build/$${job}_$$task.log; exit 1; fi

# The VHDL of this repository, but not the nice_cpu submodule, which has its
# own, nor the third-party files that keep their own style
# (doc/CODING_STYLE.md): synth/r3/max10.vhd and synth/mega65/hdmi/.
VSG         ?= vsg
VHDL_SOURCES = $(filter-out synth/r3/max10.vhd,$(wildcard src/*.vhd src/core/*.vhd src/video/*.vhd src/dbg/*.vhd src/eth/*.vhd src/sd/*.vhd src/snd/*.vhd sim/*.vhd sim/cosim/*.vhd formal/*.vhd \
                                                          synth/common/*.vhd synth/mega65/*.vhd synth/r3/*.vhd synth/r6/*.vhd \
                                                          synth/nexys4ddr/*.vhd))

lint:
	$(VSG) -c vsg.yml -of syntastic -f $(VHDL_SOURCES)

# mypy --strict on the files of mypy.ini, as nice_cpu checks its own
typecheck:
	$(PYTHON) -m mypy

# The block diagrams of src/README.md and src/eth/README.md, as nice_cpu
# renders its own: each .tex to a .png beside it
DIAGRAMS = src/system src/eth/eth

diagrams: $(addsuffix .png,$(DIAGRAMS))

%.png: %.tex
	pdflatex -interaction=nonstopmode -halt-on-error -output-directory=$(dir $@) $<
	pdftoppm -r 150 -png -singlefile $*.pdf $*
	rm -f $*.pdf $*.aux $*.log

# The examples, each folder with a Makefile of its own, and their files
# gathered in build/examples, which make tftpd serves and the release
# zips: the .bin files of each, and the .bas files of examples_basic,
# which need no build, beside sieve.bin and mandelc.bin, the routines
# of sieve.bas and mandelc.bas; and ssh.bin, the SSH client for the
# Nexys4DDR's BASIC (issue #250).
examples:
	$(MAKE) -C examples_c
	$(MAKE) -C examples_nasm
	$(MAKE) -C examples_basic
	$(MAKE) -C tls build/ssh.bin
	rm -rf build/examples
	mkdir -p build/examples
	cp examples_c/build/*.bin examples_nasm/build/*.bin examples_basic/build/*.bin \
	  examples_basic/*.bas tls/build/ssh.bin build/examples

demo:
	$(MAKE) -C demo

rom: build/rom.bin

# The boards' ROM: the monitor and BASIC, build/rom.bin, built first,
# unless ROM is given; ROM= (empty) builds the bitstream without a ROM,
# whose core waits, held, for the link. The path is made absolute here,
# for the board's Makefile runs in its own directory. A given
# ROM=build/rom.bin is not built again, so that the release's
# ROM keeps its tag (tools/release.py).
# ROMPATCH=file.bin puts file.bin into the ROM of the board's last build
# instead, in about a minute (rompatch in synth/Makefile.inc, issue 122).
ifneq ($(ROMPATCH),)
BOARD_ROM  = $(abspath $(ROMPATCH))
BUILD_ROM  = @true
BOARD_GOAL = rompatch
else ifeq ($(origin ROM),undefined)
BOARD_ROM  = $(abspath build/rom.bin)
BUILD_ROM  = $(MAKE) build/rom.bin
else
BOARD_ROM  = $(if $(ROM),$(abspath $(ROM)))
BUILD_ROM  = @true
endif

r3:
	$(BUILD_ROM)
	$(MAKE) -C synth/r3 $(BOARD_GOAL) ROM=$(BOARD_ROM)

r6:
	$(BUILD_ROM)
	$(MAKE) -C synth/r6 $(BOARD_GOAL) ROM=$(BOARD_ROM)

nexys4ddr:
	$(BUILD_ROM)
	$(MAKE) -C synth/nexys4ddr $(BOARD_GOAL) ROM=$(BOARD_ROM)

# The core files of the MEGA65 boards, from their bitstreams (synth/Makefile.inc)
cor:
	$(BUILD_ROM)
	$(MAKE) -C synth/r3 $(BOARD_GOAL) cor ROM=$(BOARD_ROM)
	$(MAKE) -C synth/r6 $(BOARD_GOAL) cor ROM=$(BOARD_ROM)

# nice_cpu's badges of timing met on the MEGA65 and the Nexys4DDR (tools/bump.py)
bump:
	@test -n "$(TAG)" || (echo "Give the nice_cpu tag with TAG=V1.0"; exit 1)
	$(PYTHON) tools/bump.py $(ARGS) $(TAG)

# A release after a bump: staged first, then published (doc/RELEASE.md)
release:
	@test -n "$(TAG)" || (echo "Give the tag with TAG=V1.0, or TAG=V1.0.1 to keep nice_cpu"; exit 1)
	$(PYTHON) tools/release.py $(if $(PORT),--port $(PORT)) $(ARGS) $(TAG)

load:
	@test -n "$(FILE)" || (echo "Give the program with FILE=prog.bin"; exit 1)
	$(PYTHON) tools/nicemon.py load $(LINK) $(ARGS) $(FILE)

run:
	@test -n "$(FILE)" || (echo "Give the program with FILE=prog.bin"; exit 1)
	$(PYTHON) tools/nicemon.py run $(LINK) $(ARGS) $(FILE)

mon:
	$(PYTHON) tools/nicemon.py mon $(LINK) $(ARGS) $(FILE)

# The board's screen and keyboard in a web browser (tools/nicemon.py
# view), until Ctrl-C
view:
	$(PYTHON) tools/nicemon.py view $(LINK) $(ARGS) $(FILE)

# The files of the board's SD card over the link (tools/nicemon.py sd)
sdcard:
	@test -n "$(CMD)" || (echo "Give the command with CMD='ls [PATH]', CMD='get NAME', CMD='put SRC', CMD='del NAME', CMD='mkdir [PATH]', CMD='rmdir PATH', or CMD='--slot N format'"; exit 1)
	$(PYTHON) tools/nicemon.py sd $(LINK) $(ARGS) $(CMD)

# The board's SD card as a block device of the host, for nbd-client and a
# mount (tools/nicemon.py nbd), until Ctrl-C
sdnbd:
	$(PYTHON) tools/nicemon.py nbd $(LINK) $(ARGS)

# The flash of the Nexys4DDR, or with COR and SLOT a slot of the MEGA65's
# (tools/nicemon.py flash); BIT on the command line overrides the default.
flash:
	@test -n "$(PORT)" || (echo "Give the board's serial port with PORT=/dev/ttyUSB1"; exit 1)
	$(PYTHON) tools/nicemon.py flash --port $(PORT) $(if $(COR),--cor $(COR) $(if $(SLOT),--flash-slot $(SLOT)),--bit $(if $(filter command line,$(origin BIT)),$(BIT),synth/nexys4ddr/build/top.bit)) $(ARGS)

BIT ?= synth/r6/build/top.bit

# hwtest compares the board with niceemu, so niceemu is rebuilt when its
# sources are newer than the binary.
$(EMU): $(shell find nice_cpu/emulator/src nice_cpu/emulator/build.zig -type f 2>/dev/null)
	$(MAKE) -C nice_cpu/emulator build

# ETH=IP tests the Ethernet station too, giving the board that address.
hwtest: examples $(EMU)
	@test -n "$(PORT)" || (echo "Give the board's serial port with PORT=/dev/ttyUSB1"; exit 1)
	$(PYTHON) tools/hwtest.py --port $(PORT) --bit $(BIT) $(if $(ETH),--eth $(ETH)) $(ARGS)

# The comparison of hwtest on niceemu --link, which needs no board; it
# runs the benchmark only when make examples has built it.
linktest: $(EMU)
	$(PYTHON) tools/linktest.py

# tools/screenshot.py against niceemu --snap, and over niceemu --link,
# which needs no board (issue #199)
screenshottest: $(EMU)
	$(PYTHON) tools/screenshottest.py

# nicemon.py view on niceemu --link, with its page's drawing in Node.js,
# which needs no board (issue #249)
viewtest: $(EMU)
	$(PYTHON) tools/viewtest.py

# nicemon.py sd and nbd on niceemu --link with images of a card, which needs no board
sdtest: $(EMU) build/rom_test.bin
	$(PYTHON) tools/sdtest.py

# The TFTP server for BASIC's LOAD and DIR, and with ARGS=--write for its
# SAVE and BSAVE (tools/nicemon.py tftpd), and its check, which runs the
# monitor in niceemu against it
TFTP_DIR ?= build/examples
TFTP_PORT ?= 69
tftpd:
	$(PYTHON) tools/nicemon.py tftpd --dir $(TFTP_DIR) --listen $(TFTP_PORT) $(ARGS)

tftptest: $(EMU) build/rom_test.bin
	$(PYTHON) tools/tftptest.py

tcptest: $(EMU) build/rom_test.bin
	$(MAKE) -C monitor build/tcp.bin build/tcpt.bin build/tcp_c.bin \
	  build/tcphw.bin
	$(PYTHON) tools/tcptest.py

# The monitor's HTTP client in niceemu against tools/lib/tcppeer.py and
# tools/lib/tlspeer.py (doc/HTTP.md, issue #247)
httptest: $(EMU) build/rom_test.bin build/rom_test_32k.bin
	$(MAKE) -C monitor build/http_c.bin
	$(PYTHON) tools/httptest.py

tlstest: $(EMU) build/rom_test.bin build/rom_test_32k.bin
	$(MAKE) -C tls build/tlsnet.bin
	$(PYTHON) tools/tlstest.py
	$(PYTHON) basic/test/tls.py $(EMU) build/rom_test.bin build/rom_test_32k.bin

# The SSH server in niceemu against tools/lib/sshpeer.py and OpenSSH's ssh
# (doc/SSH.md, issue #245)
sshtest: $(EMU) build/rom_test.bin build/rom_test_32k.bin
	$(MAKE) -C tls build/sshnet.bin build/sshcl.bin build/ssh.bin
	$(PYTHON) tools/sshtest.py
	$(PYTHON) tools/sshcltest.py
	$(PYTHON) basic/test/ssh.py $(EMU) build/rom_test.bin build/rom_test_32k.bin
	$(PYTHON) basic/test/sshcl.py $(EMU) build/rom_test.bin build/rom_test_32k.bin tls/build/ssh.bin

# The ECMA-55 conformance suite on BASIC in niceemu (basic/Makefile)
ecma55: $(EMU) build/rom_test.bin
	$(MAKE) -C basic ecma55

# The soak test of BASIC's TCP channels (basic/Makefile, issue #244)
tcpsoak: $(EMU) build/rom_test.bin
	$(MAKE) -C basic tcpsoak

weathertest: $(EMU) build/rom_test.bin build/rom_test_32k.bin
	$(MAKE) -C examples_c build/weather.bin test
	$(MAKE) -C examples_nasm test
	$(MAKE) -C examples_basic test
	$(PYTHON) tools/weathertest.py

# The system in GHDL, its debug UART on a TCP port of 127.0.0.1, for the
# tools' --cosim (sim/Makefile). A ROM's path is made absolute here, as
# the boards' targets do, so that ROM=build/rom.bin is not looked for in
# sim/
cosim:
	$(MAKE) -C sim cosim $(if $(ROM),ROM=$(abspath $(ROM)))

# The comparison of hwtest on the simulated system, which needs no board
cosimtest: $(EMU)
	$(PYTHON) tools/cosimtest.py

clean:
	rm -rf formal/build build/release build/examples build/rom.bin build/rom_test.bin \
	  build/rom_32k.bin build/rom_test_32k.bin
	$(MAKE) -C monitor clean
	$(MAKE) -C basic clean
	$(MAKE) -C tls clean
	$(MAKE) -C demo clean
	$(MAKE) -C sim clean
	$(MAKE) -C examples_c clean
	$(MAKE) -C examples_nasm clean
	$(MAKE) -C examples_basic clean
	$(MAKE) -C synth/r3 clean
	$(MAKE) -C synth/r6 clean
	$(MAKE) -C synth/nexys4ddr clean
