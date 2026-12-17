# Assembles the examples in NICE assembly into .bin files, with niceasm.
# sieve.nasm, the routine of machine code of a BASIC program, is in
# ../examples_basic beside it.
#
# sound.bin is a test of the sound by ear, a program at 0x40000 for the
# monitor: a scale on the synthesizer, and a tone of the sample player.
# The test runs it under the monitor in niceemu, with --step-time, and
# checks that it returns, and that the player's WAV file has its second
# of 8000 samples, 32044 bytes with the header. hightone.bin is another,
# of the player at 48000 samples a second near the outputs' rates
# (issue #181): its test checks that it returns, and that the WAV file
# has its 288000 samples, 1152044 bytes.
#
# Each file has its .ORG, and needs nothing joined, so niceasm assembles
# it alone.
#
# make          builds build/sound.bin and build/hightone.bin
# make test     runs sound.bin and hightone.bin under the monitor of the
#               tests, ../build/rom_test.bin, in niceemu
# make clean    removes build/ and test/build/
#
# Needs Python 3. The test needs niceemu, built with make -C
# ../nice_cpu/emulator build.

PYTHON ?= python3
NICE_CPU = ../nice_cpu
BUILD    = build
EMU      = $(NICE_CPU)/emulator/zig-out/bin/niceemu
ROM_TEST = ../build/rom_test.bin
# The assembler is a prerequisite, so a bump of the submodule rebuilds the files.
NICEASM  = $(wildcard $(NICE_CPU)/assembler/*.py)

PROGRAMS = sound hightone

all: $(PROGRAMS:%=$(BUILD)/%.bin)

$(BUILD)/%.bin: %.nasm $(NICEASM) | $(BUILD)
	$(PYTHON) $(NICE_CPU)/assembler/niceasm.py -o $@ $<

test: $(BUILD)/sound.bin $(BUILD)/hightone.bin $(ROM_TEST)
	mkdir -p test/build
	cat $(ROM_TEST) $(BUILD)/sound.bin > test/build/sound.full.bin
	printf 'SYS 0x40000\rHALT\r' > test/build/sound.in
	$(EMU) -s -n 100000000 --step-time --pcm-wav test/build/sound.wav -i test/build/sound.in \
	  test/build/sound.full.bin > test/build/sound.out
	@if grep -q '^|Returned 00000000' test/build/sound.out && \
	  [ "$$(wc -c < test/build/sound.wav)" = 32044 ]; then echo "PASS sound"; \
	else echo "FAIL sound"; cat test/build/sound.out; ls -l test/build/sound.wav; exit 1; fi
	cat $(ROM_TEST) $(BUILD)/hightone.bin > test/build/hightone.full.bin
	printf 'SYS 0x40000\rHALT\r' > test/build/hightone.in
	$(EMU) -s -n 100000000 --step-time --pcm-wav test/build/hightone.wav -i test/build/hightone.in \
	  test/build/hightone.full.bin > test/build/hightone.out
	@if grep -q '^|Returned 00000000' test/build/hightone.out && \
	  [ "$$(wc -c < test/build/hightone.wav)" = 1152044 ]; then echo "PASS hightone"; \
	else echo "FAIL hightone"; cat test/build/hightone.out; ls -l test/build/hightone.wav; exit 1; fi

$(ROM_TEST): FORCE
	$(MAKE) -C .. build/rom_test.bin

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD) test/build

.PHONY: all test clean FORCE
