# Simulation of NiceMonMEGA65 with GHDL.
#
# make test   assembles the test programs, analyzes the NICE core from the
#             nice_cpu submodule, the sources in ../src, and the testbenches,
#             and runs them:
#             tb_hello    the core alone. The console output must equal
#                         hello.expected.
#             tb_nicemon  the whole system, driven through its UART, as a
#                         host on the debug link would drive it, and
#                         its keyboard input, with rom.nasm as its ROM. It
#                         also runs reserved.nasm of the emulator's tests,
#                         and bytewin.nasm, the byte windows. Its six
#                         parts are the targets tb_nicemon-1 to
#                         tb_nicemon-6, which run side by side.
#             tb_kbd      the keyboard driver, its ASCII mapping, and the
#                         MEGA+HELP detector.
#             tb_ps2      the PS/2 keyboard receiver, its ASCII mapping, and
#                         the Scroll Lock detector.
#             tb_ps2_nicemon  the PS/2 keyboard into the system, as the
#                         Nexys4DDR has it, with fifo.nasm and switch.nasm.
#             tb_sprite   the sprites, a row of the grid at a time: every
#                         width and height, the longest row, and random
#                         sprites, against the rules of DEVICES.md §13. Its
#                         three parts are the targets tb_sprite-1 to
#                         tb_sprite-3, which run side by side.
#             tb_hires    the palettes of the rows of the high-resolution
#                         mode: one frame, every pixel checked.
#             tb_text     the text display: frames of 1280x1024, every
#                         pixel checked, with the debugger's strip shown in
#                         the first, and its page over the third, and the
#                         fonts: the first in the font RAM, the second in
#                         the character ROM; then the chunky mode, the
#                         bitmap mode, and the sprites, and the sprites
#                         moved right after the frame's toggle.
#             tb_dbg      the on-board debugger on the system, with
#                         dbg.nasm in its ROM: the strip it draws, the
#                         toggle, the core's keys, the page, and the
#                         settings page.
#             tb_dbg_host the debugger's adapter to the debug link's side
#                         port, on the system, with host.nasm and a host
#                         on the UART beside it.
#             tb_dbg_decode the decode of the debugger's row 30, against
#                         nicedis on the cases of gen_decode.py.
#             tb_board_io the Nexys4DDR's display and RGB LED drivers.
#             tb_snd      the sound's mixer and its interpolation, the
#                         1-bit modulator of the R3 and the Nexys4DDR,
#                         and the R6's I2S driver.
#             tb_rmii_rx  the RMII receiver of the Ethernet PHY.
#             tb_rx_fcs   the check of a frame's frame check sequence.
#             tb_eth_rx_fifo  the FIFO of received frames, between the clocks.
#             tb_eth_tx_fifo  the FIFO of frames to send, between the clocks.
#             tb_rmii_tx  the RMII transmitter of the Ethernet PHY.
#             tb_eth      the Ethernet station at its pins: the MAC address
#                         filter and the answers to ARP requests and pings.
#             tb_eth_tcp  the TCP server of the debug link, with a host
#                         modeled in VHDL.
#             tb_eth_tcp_random  the same, with random actions instead
#                         of its steps; SEED=n picks another run.
#             tb_sd       the SD card controller on two card models, an
#                         SDHC card and an SDSC card of version 1.
#             tb_i2c      the I2C master on three chip models: the two
#                         real-time clocks of the MEGA65 and the
#                         Nexys4DDR's temperature sensor.
#             tb_basload  the load of BASIC's image from a card at the
#                         cold start (#153): the monitor of the tests'
#                         ROM, a card of FAT32 with basload.nasm as
#                         NICE/BASIC-T.ROM, the load, and the lock that
#                         the second cold start finds.
#             check-font  that src/video/font_pkg.vhd is what
#                         font/gen_font_pkg.py makes of niceemu's font,
#                         so that the board's glyphs are niceemu's.
#             It also checks that GHDL can synthesize the system, the
#             keyboards and their toggle detectors, the debugger and its host, the text display (through text_synth.vhd, in
#             the boards' mode, with 15 and 13 screen address bits), and system.vhd as the Nexys4DDR has it, and the display and RGB LED drivers.
#             With -j these all run side by side, and the test takes as
#             long as tb_text alone. Each one is also a target: make
#             tb_kbd runs just that one.
# make cosim  runs the system with its debug UART on a TCP port of
#             127.0.0.1, cosim/tb_cosim.vhd, until it is stopped, for the
#             tools: tools/nicemon.py run --cosim N. It prints "cosim: port N".
#             COSIM_PORT=N picks the port, any free one by default, and
#             ROM=f.bin gives the system a ROM.
# make clean  removes build/.
#
# NICE=pipeline (the default) or NICE=multi picks the core, and the files
# are built in build/$(NICE).

GHDL   ?= ghdl
PYTHON ?= python3
NICE_DIR = ../nice_cpu
ASM     = $(PYTHON) $(NICE_DIR)/assembler/niceasm.py
ASM_PY  = $(wildcard $(NICE_DIR)/assembler/*.py)
BUILD   = build/$(NICE)
# GHDL runs in $(BUILD), so paths given to it start with ../../.
GHDLFLAGS = --std=08 --workdir=.

# NICE_SOURCES, the core and what it needs from nice_cpu, as NICE selects
NICE_HDL = $(NICE_DIR)/hdl/src
REPO     = ..
include ../core.mk
NICE_SIM = $(NICE_DIR)/hdl/sim/wb_mem.vhd $(NICE_DIR)/hdl/sim/eth_sim.vhd

SRC_SOURCES  = ../src/uart_serdes.vhd ../src/rx_fifo.vhd ../src/ram.vhd ../src/rom.vhd \
               ../src/uart_pkg.vhd ../src/bus_pkg.vhd ../src/i2c.vhd ../src/board_io.vhd ../src/scr_regs.vhd ../src/sd/sd_spi_byte.vhd ../src/sd/sd_spi.vhd ../src/sd/sd.vhd ../src/snd/snd_interp.vhd ../src/snd/snd_mix.vhd ../src/snd/snd_pdm.vhd ../src/snd/snd_i2s.vhd ../src/devices.vhd ../src/mem.vhd ../src/nicemon.vhd \
               ../src/kbd_m65.vhd ../src/kbd_m65_ascii.vhd ../src/kbd_ps2.vhd ../src/kbd_ps2_ascii.vhd ../src/seg7.vhd ../src/rgb_pwm.vhd \
               ../src/kbd_m65_toggle.vhd ../src/kbd_ps2_toggle.vhd ../src/kbd_m65_keys.vhd ../src/kbd_ps2_keys.vhd ../src/dbg/dbg_host.vhd ../src/dbg/dbg_decode.vhd ../src/dbg/dbg_set.vhd ../src/dbg/dbg.vhd \
               ../src/video/video_pkg.vhd ../src/video/font_pkg.vhd ../src/video/pix.vhd ../src/video/scr_ram.vhd ../src/video/font_ram.vhd ../src/video/vid_ram.vhd ../src/video/vid_mem.vhd ../src/video/sprite.vhd ../src/video/font_rom.vhd ../src/video/font.vhd ../src/video/text.vhd \
               ../src/eth/eth_pkg.vhd ../src/eth/rmii_rx.vhd ../src/eth/rx_fcs.vhd ../src/eth/eth_ram.vhd ../src/eth/eth_rx_fifo.vhd \
               ../src/eth/eth_arp.vhd ../src/eth/eth_icmp.vhd ../src/eth/eth_tcp_rx.vhd ../src/eth/eth_tcp_tx.vhd ../src/eth/eth_tcp_timer.vhd ../src/eth/eth_tcp_buf.vhd ../src/eth/eth_tcp_pick.vhd ../src/eth/eth_tcp.vhd ../src/eth/eth_frames.vhd ../src/eth/eth_tx_fifo.vhd ../src/eth/eth_arb.vhd ../src/eth/rmii_tx.vhd ../src/eth/eth.vhd \
               ../src/system.vhd
SOURCES      = $(SRC_SOURCES) text_synth.vhd sd_card_model.vhd i2c_chip_model.vhd ps2_kbd_model.vhd tb_hello.vhd tb_nicemon.vhd tb_kbd.vhd tb_ps2.vhd tb_ps2_nicemon.vhd tb_sprite.vhd tb_hires.vhd tb_text.vhd tb_dbg.vhd tb_dbg_host.vhd tb_dbg_decode.vhd tb_board_io.vhd tb_snd.vhd tb_rmii_rx.vhd tb_rx_fcs.vhd tb_eth_rx_fifo.vhd \
               tb_eth_tx_fifo.vhd tb_rmii_tx.vhd tb_eth.vhd tb_eth_tcp.vhd tb_sd.vhd tb_i2c.vhd tb_basload.vhd

.PHONY: test cosim check-steps check-fmt check-font analyze synth clean tb_hello tb_nicemon tb_kbd tb_ps2 tb_ps2_nicemon tb_sprite tb_hires tb_text tb_dbg tb_dbg_host tb_dbg_decode tb_board_io tb_snd tb_rmii_rx tb_rx_fcs tb_eth_rx_fifo tb_eth_tx_fifo tb_rmii_tx tb_eth tb_eth_tcp tb_eth_tcp_random tb_sd tb_i2c tb_basload \
        synth-nicemon synth-nicemon-norom synth-kbd_m65 synth-kbd_m65_ascii synth-kbd_ps2 \
        synth-kbd_ps2_ascii synth-kbd_m65_toggle synth-kbd_ps2_toggle synth-kbd_m65_keys synth-kbd_ps2_keys synth-dbg synth-dbg_host synth-dbg_decode synth-dbg_set synth-text \
        synth-system synth-seg7 synth-rgb_pwm synth-snd_pdm synth-snd_i2s

# Each testbench and each synthesis check is a target of its own, so that
# "make -j test" runs them side by side. They share the work library of
# $(BUILD), which "analyze" writes first and they only read.
test: synth tb_hello tb_nicemon tb_kbd tb_ps2 tb_ps2_nicemon tb_sprite tb_hires tb_text tb_dbg tb_dbg_host tb_dbg_decode tb_board_io tb_snd tb_rmii_rx tb_rx_fcs tb_eth_rx_fifo tb_eth_tx_fifo tb_rmii_tx tb_eth tb_eth_tcp tb_eth_tcp_random tb_sd tb_i2c tb_basload check-steps check-fmt check-font

# The column layout of nice_cpu's NICE assembly; nicefmt.py --write fixes it
check-fmt:
	@$(PYTHON) $(NICE_DIR)/assembler/nicefmt.py $(wildcard *.nasm) && echo "PASS check-fmt"

# The character ROM, src/video/font_pkg.vhd, made again from niceemu's
# font, word for word the same as the file
check-font:
	@$(PYTHON) ../font/gen_font_pkg.py $(NICE_DIR)/emulator/src/font.zig | cmp -s - ../src/video/font_pkg.vhd && \
	  echo "PASS check-font" || { echo "FAIL check-font: src/video/font_pkg.vhd is not font/gen_font_pkg.py's"; exit 1; }

check-steps: $(addprefix $(BUILD)/,hello.bin emu.bin reserved.bin bytewin.bin sd.bin sd.img eth.bin)
	@if [ ! -x $(EMU) ]; then echo "SKIP check-steps: $(EMU) is not built"; exit 0; fi; \
	for p in hello:$(STEPS_HELLO) emu:$(STEPS_EMU) reserved:$(STEPS_RESERVED) bytewin:$(STEPS_BYTEWIN); do \
	  n=$${p%%:*}; want=$${p##*:}; \
	  got=$$($(EMU) $(BUILD)/$$n.bin </dev/null | sed -n 's/.* after \([0-9]*\) steps.*/\1/p'); \
	  [ "$$got" = "$$want" ] || { echo "FAIL check-steps: niceemu runs $$n in $$got steps, STEPS_$$n is $$want"; exit 1; }; \
	done; \
	cp $(BUILD)/sd.img $(BUILD)/sd_emu.img; \
	got=$$($(EMU) --sd0 $(BUILD)/sd_emu.img $(BUILD)/sd.bin </dev/null | sed -n 's/.* after \([0-9]*\) steps.*/\1/p'); \
	[ "$$got" = "$(STEPS_SD)" ] || { echo "FAIL check-steps: niceemu runs sd in $$got steps, STEPS_SD is $(STEPS_SD)"; exit 1; }; \
	got=$$($(EMU) --eth-in $(ETH_IN) $(BUILD)/eth.bin </dev/null | sed -n 's/.* after \([0-9]*\) steps.*/\1/p'); \
	[ "$$got" = "$(STEPS_ETH)" ] || { echo "FAIL check-steps: niceemu runs eth in $$got steps, STEPS_ETH is $(STEPS_ETH)"; exit 1; }; \
	got=$$($(EMU) -d 0xffffff4a:8 $(BUILD)/hello.bin </dev/null | \
	  awk '/^ffffff4a:/ { e = $$2 $$4 $$6 $$8 } END { print toupper(e) }'); \
	[ "$$got" = "$(EVENTS_HELLO)" ] || { echo "FAIL check-steps: niceemu counts the events of hello as $$got, EVENTS_HELLO is $(EVENTS_HELLO)"; exit 1; }; \
	echo "PASS check-steps"

# The steps niceemu counts for the programs whose instruction counter
# tb_nicemon checks, and the events it counts for hello. They are kept here, so that the tests run without
# niceemu, and "make check-steps" compares them with a niceemu that is
# built, as CI builds it.
STEPS_HELLO    = 55
STEPS_EMU      = 12
STEPS_RESERVED = 6
STEPS_BYTEWIN  = 17
STEPS_SD       = 85
STEPS_ETH      = 178
# The low words of the event counters at 0xFFFFFF4A, 4C, 4E, and 50
# after hello, in hex: its data reads, stores, skips, and jumps
EVENTS_HELLO   = 0000000E0000000E0000000C0000000E
EMU            = $(NICE_DIR)/emulator/zig-out/bin/niceemu

BINS = hello rom echo fifo devices emu count reserved bytewin eof counters break sd eth

# nice_cpu's test of the port for Ethernet frames, which tb_nicemon runs:
# its frames, and the frames it must send
ETH_TEST = $(abspath $(NICE_DIR)/emulator/test)
ETH_IN   = $(ETH_TEST)/eth.in

# The image of the card in slot 0 of tb_sd and tb_nicemon, and of
# niceemu's --sd0 for the same program: 1024 sectors, in which byte o is
# o mod 251 for o < 1024, as in nice_cpu's emulator/test/sd.nasm, and 0
# after. niceemu writes to its image, so check-steps gives it a copy.
$(BUILD)/sd.img: | $(BUILD)
	@$(PYTHON) -c 'import sys; sys.stdout.buffer.write(bytes(o % 251 if o < 1024 else 0 for o in range(1024 * 512)))' > $@

tb_sd: analyze $(BUILD)/sd.img
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_sd -gG_IMAGE_FILE=sd.img > tb_sd.log 2>&1) && \
	  echo "PASS tb_sd" || (echo "FAIL tb_sd"; cat $(BUILD)/tb_sd.log; exit 1)

# tb_basload's card: FAT32 of BASLOAD_SECTORS sectors of one cluster
# each, the fewest of a multiple of 1024 that FAT32 takes, with
# basload.nasm, filled in by basic_rom.py, as NICE/BASIC-T.ROM. The file
# keeps only the sectors up to the last that is not 0, as the card model
# reads the rest as 0. Its ROM is the monitor's image of the tests alone.
BASLOAD_SECTORS = 67584
BAS_ROM_PY      = $(PYTHON) ../tools/basic_rom.py
$(BUILD)/basload.img: basload.nasm ../tools/basic_rom.py $(ASM_PY) | $(BUILD)
	@$(ASM) -o $(BUILD)/basload_asm.bin $<
	@$(BAS_ROM_PY) fill $(BUILD)/basload_asm.bin $(BUILD)/basload.rom --version V10.0
	@rm -f $@.new; truncate -s $$(($(BASLOAD_SECTORS) * 512)) $@.new
	@mkfs.fat -F 32 -s 1 -i 4E494345 $@.new > /dev/null
	@mmd -i $@.new ::NICE
	@mcopy -i $@.new $(BUILD)/basload.rom ::NICE/BASIC-T.ROM
	@$(PYTHON) -c 'import sys; d = open(sys.argv[1], "rb").read(); 	  n = max(i for i in range(len(d) // 512) if any(d[i * 512:i * 512 + 512])) + 1; 	  open(sys.argv[1], "r+b").truncate(n * 512)' $@.new
	@mv $@.new $@

tb_basload: analyze $(BUILD)/basload.img
	@$(MAKE) -s --no-print-directory -C ../monitor build/monitor_image_test.bin
	@cp ../monitor/build/monitor_image_test.bin $(BUILD)/basload_rom.bin
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_basload -gG_ROM_FILE=basload_rom.bin \
	  -gG_IMAGE_FILE=basload.img -gG_SECTORS=$(BASLOAD_SECTORS) > tb_basload.log 2>&1) && \
	  echo "PASS tb_basload" || (echo "FAIL tb_basload"; cat $(BUILD)/tb_basload.log; exit 1)

tb_hello: analyze $(BUILD)/hello.bin
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_hello \
	  -gG_BIN_FILE=hello.bin -gG_OUT_FILE=hello.out > tb_hello.log 2>&1) || \
	  (echo "FAIL tb_hello"; cat $(BUILD)/tb_hello.log; exit 1)
	@if cmp -s hello.expected $(BUILD)/hello.out; then echo "PASS tb_hello"; \
	else echo "FAIL tb_hello"; diff hello.expected $(BUILD)/hello.out; exit 1; fi

# tb_nicemon's six parts (its PARTS), each a target of its own, so that
# "make -j test" runs them side by side; tb_nicemon passes when they all
# do. Each writes the Ethernet frames that its program sends to a file of
# its own, and part 5, which runs eth.bin, compares them.
NICEMON_PARTS    = 1 2 3 4 5 6
.PHONY: $(NICEMON_PARTS:%=tb_nicemon-%)
NICEMON_GENERICS = -gG_HELLO_FILE=hello.bin -gG_ROM_FILE=rom.bin -gG_ECHO_FILE=echo.bin -gG_FIFO_FILE=fifo.bin \
  -gG_DEVICES_FILE=devices.bin -gG_EMU_FILE=emu.bin -gG_COUNT_FILE=count.bin -gG_RESERVED_FILE=reserved.bin \
  -gG_BYTEWIN_FILE=bytewin.bin -gG_EOF_FILE=eof.bin -gG_COUNTERS_FILE=counters.bin -gG_BREAK_FILE=break.bin \
  -gG_SD_FILE=sd.bin -gG_SD_IMAGE=sd.img -gG_NICE=$(NICE) -gG_ETH_FILE=eth.bin -gG_ETH_IN_FILE=$(ETH_IN) \
  -gG_HELLO_STEPS=$(STEPS_HELLO) -gG_EMU_STEPS=$(STEPS_EMU) -gG_RESERVED_STEPS=$(STEPS_RESERVED) \
  -gG_BYTEWIN_STEPS=$(STEPS_BYTEWIN) -gG_SD_STEPS=$(STEPS_SD) -gG_ETH_STEPS=$(STEPS_ETH) -gG_HELLO_EVENTS=$(EVENTS_HELLO)

tb_nicemon: $(NICEMON_PARTS:%=tb_nicemon-%)
	@echo "PASS tb_nicemon"

$(NICEMON_PARTS:%=tb_nicemon-%): tb_nicemon-%: analyze $(addprefix $(BUILD)/,$(addsuffix .bin,$(BINS))) $(BUILD)/sd.img
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_nicemon $(NICEMON_GENERICS) \
	  -gG_PART=$* -gG_ETH_OUT_FILE=eth_frames_$*.out > tb_nicemon_$*.log 2>&1) && \
	  { [ $* != 5 ] || diff $(ETH_TEST)/eth.frames.expected $(BUILD)/eth_frames_5.out >> $(BUILD)/tb_nicemon_$*.log 2>&1; } && \
	  echo "PASS tb_nicemon part $*" || (echo "FAIL tb_nicemon part $*"; cat $(BUILD)/tb_nicemon_$*.log; exit 1)

# The core is held from reset and never boots from a ROM there, so its data
# address is undefined until its first access, and the memory warns of it
# in every cycle before; --ieee-asserts=disable keeps that out of the log.
tb_ps2_nicemon: analyze $(BUILD)/fifo.bin $(BUILD)/switch.bin
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_ps2_nicemon \
	  -gG_FIFO_FILE=fifo.bin -gG_SWITCH_FILE=switch.bin --ieee-asserts=disable > tb_ps2_nicemon.log 2>&1) && \
	  echo "PASS tb_ps2_nicemon" || (echo "FAIL tb_ps2_nicemon"; cat $(BUILD)/tb_ps2_nicemon.log; exit 1)

tb_dbg: analyze $(BUILD)/dbg.bin $(BUILD)/dbg_watch.bin
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_dbg -gG_ROM_FILE=dbg.bin --ieee-asserts=disable \
	  > tb_dbg.log 2>&1 && \
	  $(GHDL) --elab-run $(GHDLFLAGS) tb_dbg -gG_ROM_FILE=dbg_watch.bin -gG_WATCH=true --ieee-asserts=disable \
	  >> tb_dbg.log 2>&1) && \
	  echo "PASS tb_dbg" || (echo "FAIL tb_dbg"; cat $(BUILD)/tb_dbg.log; exit 1)

tb_dbg_host: analyze $(BUILD)/host.bin
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_dbg_host -gG_HOST_FILE=host.bin \
	  --ieee-asserts=disable > tb_dbg_host.log 2>&1) && \
	  echo "PASS tb_dbg_host" || (echo "FAIL tb_dbg_host"; cat $(BUILD)/tb_dbg_host.log; exit 1)

tb_dbg_decode: analyze
	@(cd $(BUILD) && python3 ../../gen_decode.py > decode.txt && \
	  $(GHDL) --elab-run $(GHDLFLAGS) tb_dbg_decode -gG_FILE=decode.txt > tb_dbg_decode.log 2>&1) && \
	  echo "PASS tb_dbg_decode" || (echo "FAIL tb_dbg_decode"; cat $(BUILD)/tb_dbg_decode.log; exit 1)

# tb_sprite's three parts (its G_PART), likewise side by side
SPRITE_PARTS = 1 2 3
.PHONY: $(SPRITE_PARTS:%=tb_sprite-%)
tb_sprite: $(SPRITE_PARTS:%=tb_sprite-%)
	@echo "PASS tb_sprite"

$(SPRITE_PARTS:%=tb_sprite-%): tb_sprite-%: analyze
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_sprite -gG_PART=$* > tb_sprite_$*.log 2>&1) && \
	  echo "PASS tb_sprite part $*" || (echo "FAIL tb_sprite part $*"; cat $(BUILD)/tb_sprite_$*.log; exit 1)

tb_kbd tb_ps2 tb_hires tb_text tb_board_io tb_snd tb_rmii_rx tb_rx_fcs tb_eth_rx_fifo tb_eth_tx_fifo tb_rmii_tx tb_eth tb_eth_tcp tb_i2c: analyze
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) $@ > $@.log 2>&1) && \
	  echo "PASS $@" || (echo "FAIL $@"; cat $(BUILD)/$@.log; exit 1)

# tb_eth_tcp's random stage, a target of its own so that it runs beside
# the steps; SEED=n picks another run.
SEED ?= 1
tb_eth_tcp_random: analyze
	@(cd $(BUILD) && $(GHDL) --elab-run $(GHDLFLAGS) tb_eth_tcp -gG_RANDOM=true -gG_SEED=$(SEED) \
	  > $@.log 2>&1) && \
	  echo "PASS $@" || (echo "FAIL $@"; cat $(BUILD)/$@.log; exit 1)

# Checks that GHDL can synthesize the system, with rom.bin as its ROM and
# without a ROM, and the keyboards, as nice_cpu does for its core, the text
# display, and system.vhd with the screen of the Nexys4DDR.
synth: synth-nicemon synth-nicemon-norom synth-kbd_m65 synth-kbd_m65_ascii synth-kbd_ps2 synth-kbd_ps2_ascii \
       synth-kbd_m65_toggle synth-kbd_ps2_toggle synth-kbd_m65_keys synth-kbd_ps2_keys synth-dbg synth-dbg_host synth-dbg_decode synth-dbg_set synth-text synth-system synth-seg7 synth-rgb_pwm synth-snd_pdm synth-snd_i2s

synth-nicemon: analyze $(BUILD)/rom.bin
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_CLOCK_HZ=50000000 -gG_ROM_FILE=rom.bin -gG_SD_SLOTS=2 -gG_SOUND=2 -gG_SOUND_INTERP=true nicemon > nicemon_synth.vhd 2> nicemon_synth.log) && \
	  echo "PASS synth nicemon" || (echo "FAIL synth nicemon"; cat $(BUILD)/nicemon_synth.log; exit 1)

synth-nicemon-norom: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_CLOCK_HZ=50000000 nicemon > nicemon_norom_synth.vhd 2> nicemon_norom_synth.log) && \
	  echo "PASS synth nicemon without a ROM" || (echo "FAIL synth nicemon without a ROM"; cat $(BUILD)/nicemon_norom_synth.log; exit 1)

synth-kbd_m65 synth-kbd_m65_ascii synth-kbd_ps2 synth-kbd_m65_toggle: synth-%: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_CLOCK_HZ=50000000 $* > $*_synth.vhd 2> $*_synth.log) && \
	  echo "PASS synth $*" || (echo "FAIL synth $*"; cat $(BUILD)/$*_synth.log; exit 1)

synth-seg7: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_CLOCK_HZ=90000000 seg7 > seg7_synth.vhd 2> seg7_synth.log) && \
	  echo "PASS synth seg7" || (echo "FAIL synth seg7"; cat $(BUILD)/seg7_synth.log; exit 1)

synth-rgb_pwm synth-snd_pdm synth-snd_i2s: synth-%: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) $* > $*_synth.vhd 2> $*_synth.log) && \
	  echo "PASS synth $*" || (echo "FAIL synth $*"; cat $(BUILD)/$*_synth.log; exit 1)

synth-kbd_ps2_ascii synth-kbd_ps2_toggle synth-kbd_m65_keys synth-kbd_ps2_keys synth-dbg synth-dbg_host synth-dbg_decode synth-dbg_set: synth-%: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) $* > $*_synth.vhd 2> $*_synth.log) && \
	  echo "PASS synth $*" || (echo "FAIL synth $*"; cat $(BUILD)/$*_synth.log; exit 1)

synth-text: analyze
	@for b in 15 13; do \
	  (cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_SCR_ADDR_BITS=$$b text_synth > text_synth_$$b.vhd 2> text_synth_$$b.log) && \
	    echo "PASS synth text ($$b screen address bits)" || \
	    (echo "FAIL synth text ($$b screen address bits)"; cat $(BUILD)/text_synth_$$b.log; exit 1) || exit 1; \
	done

synth-system: analyze
	@(cd $(BUILD) && $(GHDL) --synth $(GHDLFLAGS) -gG_CLOCK_HZ=90000000 -gG_SCR_ADDR_BITS=13 -gG_BOARD_IO=true -gG_SD_SLOTS=1 -gG_SD_POWER=true -gG_I2C=true system > system_synth.vhd 2> system_synth.log) && \
	  echo "PASS synth system" || (echo "FAIL synth system"; cat $(BUILD)/system_synth.log; exit 1)

COSIM_PORT ?= 0

cosim: analyze
	@gcc -shared -fPIC -Wall -o $(BUILD)/libcosim.so cosim/cosim.c
	@cd $(BUILD) && $(GHDL) -a $(GHDLFLAGS) ../../cosim/tb_cosim.vhd && \
	  $(GHDL) --elab-run $(GHDLFLAGS) tb_cosim -gG_PORT=$(COSIM_PORT) $(if $(ROM),-gG_ROM_FILE=$(abspath $(ROM)))

analyze: | $(BUILD)
	@cd $(BUILD) && $(GHDL) -a $(GHDLFLAGS) $(addprefix ../../,$(NICE_SOURCES) $(NICE_SIM) $(SOURCES))

# The testbenches count the words of these programs by hand, with one for
# each constant, as nice_cpu's probes are written, reserved.nasm among
# them: niceasm writes them without the quick instructions of nice_cpu's
# ISA.md §5.4, with --long. The other programs have them.
LONG_BINS = emu reserved break dbg dbg_watch host
long      = $(if $(filter $(1),$(LONG_BINS)),--long)

$(BUILD)/hello.bin: $(NICE_DIR)/doc/intro/examples/hello.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/rom.bin: rom.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/echo.bin: echo.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/fifo.bin: fifo.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/emu.bin: emu.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,emu) -o $@ $<

$(BUILD)/count.bin: count.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/reserved.bin: $(NICE_DIR)/emulator/test/reserved.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,reserved) -o $@ $<

$(BUILD)/bytewin.bin: bytewin.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/eof.bin: eof.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/devices.bin: devices.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/counters.bin: counters.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/break.bin: break.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,break) -o $@ $<

$(BUILD)/sd.bin: sd.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/eth.bin: $(ETH_TEST)/eth.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD)/dbg.bin: dbg.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,dbg) -o $@ $<

$(BUILD)/dbg_watch.bin: dbg_watch.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,dbg_watch) -o $@ $<

$(BUILD)/host.bin: host.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) $(call long,host) -o $@ $<

$(BUILD)/switch.bin: switch.nasm $(ASM_PY) | $(BUILD)
	@$(ASM) -o $@ $<

$(BUILD):
	@mkdir -p $@

clean:
	rm -rf build
