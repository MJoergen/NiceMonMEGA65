# Builds the TLS image of the ROM (doc/TLS.md, issue #235), and tests it
# in niceemu.
#
# make          builds build/tls_image.bin. make build/rom.bin at the top
#               joins it with the monitor's and BASIC's.
# make test     checks the layout of the sources, and runs the tests of
#               the entries in niceemu
# make clean    removes build/
#
# ../rom.mk has the ROM: its three images, assembled apart, and their
# sources. This image is the cat of TLS_SOURCES (tls.nasm, the files
# that its header lists, its copies of the monitor's common.nasm, and of
# its parts of monlib.nasm and mon.nasm, and tls_end.nasm). It starts at
# TLS_BASE, 0x8000, with the header and the vectors that the monitor's
# entries 46 to 58 go to. The image is the same in the ROM and in the
# ROM of the tests, as it has no version text.

PYTHON  ?= python3
ROOT     = ..
include $(ROOT)/rom.mk
NICE_CPU = ../nice_cpu
ASM      = $(ROM_ASM)
FMT      = $(PYTHON) $(NICE_CPU)/assembler/nicefmt.py
EMU      = $(NICE_CPU)/emulator/zig-out/bin/niceemu
BUILD    = build
ROM_TEST = $(ROOT)/build/rom_test.bin
ROM_TEST_32K = $(ROOT)/build/rom_test_32k.bin
MON      = $(ROOT)/monitor
RUNTIME  = $(NICE_CPU)/runtime
MAX_STEPS = 50000000
# The lines of niceemu's output up to the halt, and its status
TRIM = sed -e '/^Halted (HALT)/,$$d' $(1)

.PHONY: all test fmt clean

all: $(BUILD)/tls_image.bin

$(BUILD)/tls_image.bin: $(TLS_SOURCES) $(ROM_TOOLS) | $(BUILD)
	@$(CHECK_TEXTS) $(filter-out $(SHARED),$(TLS_SOURCES))
	@cat $(TLS_SOURCES) > $(BUILD)/tls_all.nasm
	@$(ASM) -o $@ $(BUILD)/tls_all.nasm
	@$(CHECK_END) $@ $(TLS_END)

# A program of test/ at 0x40000, built as the monitor's test programs
# are: nice_cpu's start_mon.nasm before it, and monlib.nasm, mon.nasm, and
# nice_cpu's lib.nasm after it
$(BUILD)/%.bin: test/%.nasm $(MON)/monlib.nasm $(MON)/mon.nasm $(RUNTIME)/start_mon.nasm \
                $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm $(ROM_TOOLS) | $(BUILD)
	@cat $(RUNTIME)/start_mon.nasm $< $(MON)/monlib.nasm $(MON)/mon.nasm $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm \
	  > $(BUILD)/$*_all.nasm
	@$(ASM) -o $@ $(BUILD)/$*_all.nasm

# The layout of the sources, as nice_cpu's nicefmt checks it
fmt:
	@$(FMT) $(filter-out $(SHARED),$(TLS_SOURCES)) $(wildcard test/*.nasm)

# A test: the program build/T.bin under the ROM ROM_T, which SYS runs, and
# its output compared with test/T.expected. gate runs test/gate.nasm with
# the image, and gate_32k without it, as on the Nexys4DDR.
TESTS   = gate gate_32k
ROM_gate     = $(ROM_TEST)
PROG_gate    = $(BUILD)/gate.bin
ROM_gate_32k  = $(ROM_TEST_32K)
PROG_gate_32k = $(BUILD)/gate.bin

test: fmt $(TESTS:%=test-%)

.PHONY: $(TESTS:%=test-%)
$(foreach t,$(TESTS),$(eval test-$(t): $(ROM_$(t)) $(PROG_$(t))))
$(TESTS:%=test-%): test-%: | $(BUILD)
	@printf 'sys 0x40000\rhalt\r' > $(BUILD)/$*.txt
	@cat $(ROM_$*) $(PROG_$*) > $(BUILD)/$*.full.bin
	@$(EMU) -s -n $(MAX_STEPS) -i $(BUILD)/$*.txt $(BUILD)/$*.full.bin > $(BUILD)/$*.raw; \
	  { $(call TRIM,$(BUILD)/$*.raw); echo "exit $$?"; } > $(BUILD)/$*.out
	@if cmp -s test/$*.expected $(BUILD)/$*.out; then echo "PASS tls $*"; \
	else echo "FAIL tls $*"; diff test/$*.expected $(BUILD)/$*.out; exit 1; fi

$(BUILD):
	@mkdir -p $@

clean:
	rm -rf $(BUILD)
