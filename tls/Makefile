# Builds the TLS image of the ROM (doc/TLS.md, issue #235), and tests it
# in niceemu.
#
# make          builds build/tls_image.bin. make build/rom.bin at the top
#               joins it with the monitor's and BASIC's.
# make test     checks the layout of the sources, runs the tests of the
#               entries in niceemu, and the units of the pieces
# make slow     X25519's 1000 iterations of RFC 7748 §5.2, some 3 billion
#               steps
# make clean    removes build/
#
# ../rom.mk has the ROM: its three images, assembled apart, and their
# sources. This image is the cat of TLS_SOURCES (tls.nasm, the files
# that its header lists, its copies of the monitor's common.nasm, and of
# its parts of monlib.nasm and mon.nasm, and tls_end.nasm). It starts at
# TLS_BASE, 0x8000, with the header and the vectors that the monitor's
# entries 46 to 72, 77, and 79 go to. The image is the same in the ROM and in the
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

.PHONY: all test slow fmt clean

all: $(BUILD)/tls_image.bin $(BUILD)/ssh.bin

$(BUILD)/tls_image.bin: $(TLS_SOURCES) $(ROM_TOOLS) | $(BUILD)
	@$(CHECK_TEXTS) $(filter-out $(SHARED),$(TLS_SOURCES))
	@cat $(TLS_SOURCES) > $(BUILD)/tls_all.nasm
	@$(ASM) -o $@ $(BUILD)/tls_all.nasm
	@$(CHECK_END) $@ $(TLS_END)

# SSH.BIN, the SSH client for a program's RAM, with its checksum
$(BUILD)/ssh.bin: $(SSH_SOURCES) $(ROOT)/tools/ssh_image.py $(ROM_TOOLS) | $(BUILD)
	@$(CHECK_TEXTS) $(ROOT)/tls/ssh_ram.nasm
	@cat $(SSH_SOURCES) > $(BUILD)/ssh_all.nasm
	@$(ASM) -o $(BUILD)/ssh_asm.bin $(BUILD)/ssh_all.nasm
	@$(PYTHON) $(ROOT)/tools/ssh_image.py fill $(BUILD)/ssh_asm.bin $@

# A program of test/ at 0x40000, built as the monitor's test programs
# are: nice_cpu's start_mon.nasm before it, and monlib.nasm, mon.nasm, and
# nice_cpu's lib.nasm after it
$(BUILD)/%.bin: test/%.nasm $(MON)/monlib.nasm $(MON)/mon.nasm $(RUNTIME)/start_mon.nasm \
                $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm $(ROM_TOOLS) | $(BUILD)
	@cat $(RUNTIME)/start_mon.nasm $< $(MON)/monlib.nasm $(MON)/mon.nasm $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm \
	  > $(BUILD)/$*_all.nasm
	@$(ASM) -o $@ $(BUILD)/$*_all.nasm

# The test of the SSH client, for tools/sshcltest.py: test/sshnet.nasm,
# the server's, with its cases as clients
SSHCL_CASES = 34
$(BUILD)/sshcl.bin: $(BUILD)/sshnet.bin
	@sed -E 's/^(SN_CLIENT +\.EQU +)0/\11/; s/^(SN_CASES +\.EQU +)[0-9]+/\1$(SSHCL_CASES)/' \
	  $(BUILD)/sshnet_all.nasm > $(BUILD)/sshcl_all.nasm
	@$(ASM) -o $@ $(BUILD)/sshcl_all.nasm

# test/tls_c.c, the entries from C, with mon.h and the stubs of
# mon_c.nasm, through nice_cpu's wasm translator: it needs clang
$(BUILD)/tls_c.bin: test/tls_c.c $(MON)/mon.h $(MON)/mon.nasm $(MON)/mon_c.nasm | $(BUILD)
	@$(PYTHON) $(NICE_CPU)/translator/nicebuild.py --monitor --asm $(MON)/mon.nasm \
	  --asm $(MON)/mon_c.nasm -I $(MON) -o $@ $<

# The layout of the sources, as nice_cpu's nicefmt checks it
fmt:
	@$(FMT) $(filter-out $(SHARED),$(TLS_SOURCES)) ssh_ram.nasm $(wildcard test/*.nasm)

# A test: the program build/T.bin under the ROM ROM_T, which SYS runs, and
# its output compared with test/T.expected. entries runs test/entries.nasm
# with the image, tls_c test/tls_c.c, and gate_32k test/gate.nasm without
# the image, as on the Nexys4DDR. sshimg_32k is test/sshimg.nasm there,
# with SSH.BIN in RAM.
TESTS   = entries gate_32k tls_c sshimg_32k
UNITS   = sha sha384 sha512 ed25519 edverify sshkey sshcipher hmac aead bn x25519 random rsa2048 rsa4096 x509 p256 p384
ROM_entries  = $(ROM_TEST)
PROG_entries = $(BUILD)/entries.bin
ROM_tls_c    = $(ROM_TEST)
PROG_tls_c   = $(BUILD)/tls_c.bin
ROM_gate_32k  = $(ROM_TEST_32K)
PROG_gate_32k = $(BUILD)/gate.bin
ROM_sshimg_32k  = $(ROM_TEST_32K)
PROG_sshimg_32k = $(BUILD)/sshimg.bin $(BUILD)/ssh.bin

test: fmt $(TESTS:%=test-%) $(UNITS:%=unit-%) test-chain test-sshcard

.PHONY: $(TESTS:%=test-%)
$(foreach t,$(TESTS),$(eval test-$(t): $(ROM_$(t)) $(PROG_$(t))))
$(TESTS:%=test-%): test-%: | $(BUILD)
	@printf 'sys 0x40000\rhalt\r' > $(BUILD)/$*.txt
	@cat $(ROM_$*) $(PROG_$*) > $(BUILD)/$*.full.bin
	@$(EMU) -s -n $(MAX_STEPS) -i $(BUILD)/$*.txt $(BUILD)/$*.full.bin > $(BUILD)/$*.raw; \
	  status=$$?; { $(call TRIM,$(BUILD)/$*.raw); echo "exit $$status"; } > $(BUILD)/$*.out
	@if cmp -s test/$*.expected $(BUILD)/$*.out; then echo "PASS tls $*"; \
	else echo "FAIL tls $*"; diff test/$*.expected $(BUILD)/$*.out; exit 1; fi

# The units of the pieces (doc/TLS.md, stage 1): programs that
# test/vectors.py writes with the lines that they must print, from the
# standards' vectors and test/vectors/*.json, a subset of Wycheproof's.
# Each is joined with the pieces, TLS_LIB, and the files that they need,
# and runs in niceemu with no ROM, from nice_cpu's start.nasm.
UNIT_STEPS = 4000000000
UNIT_LIB = $(TLS_LIB) $(ROOT)/monitor/common.nasm $(MON)/monlib.nasm $(MON)/mon.nasm \
           $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm
$(BUILD)/units.stamp: test/vectors.py x509.py $(wildcard test/vectors/*.json) $(wildcard test/certs/*.der) $(wildcard roots/*.der) | $(BUILD)
	@$(PYTHON) test/vectors.py $(BUILD)
	@touch $@
$(BUILD)/unit_%.bin: $(BUILD)/units.stamp $(UNIT_LIB) $(RUNTIME)/start.nasm $(ROM_TOOLS)
	@cat $(RUNTIME)/start.nasm $(BUILD)/unit_$*.nasm $(UNIT_LIB) > $(BUILD)/unit_$*_all.nasm
	@$(ASM) -o $@ $(BUILD)/unit_$*_all.nasm
.PHONY: $(UNITS:%=unit-%)
$(UNITS:%=unit-%): unit-%: $(BUILD)/unit_%.bin
	@$(EMU) -s -n $(UNIT_STEPS) $< | $(call TRIM,) > $(BUILD)/unit_$*.out
	@if cmp -s $(BUILD)/unit_$*.expected $(BUILD)/unit_$*.out; then \
	  echo "PASS tls unit $* ($$(wc -l < $(BUILD)/unit_$*.out) checks)"; \
	else echo "FAIL tls unit $*"; diff $(BUILD)/unit_$*.expected $(BUILD)/unit_$*.out | head -20; exit 1; fi

# The chains: test/vectors.py's unit_chain.nasm, a program at 0x40000
# under the ROM of the tests, with the client and the anchors, and the
# pieces, but its own tls_area, and the lines that it prints compared
# with unit_chain.expected
CHAIN_SRC = $(RUNTIME)/start_mon.nasm $(BUILD)/unit_chain.nasm $(TLS_LIB) $(ROOT)/tls/tls_client.nasm \
            $(TLS_ROOTS) $(ROOT)/monitor/common.nasm $(MON)/monlib.nasm $(MON)/mon.nasm \
            $(RUNTIME)/lib.nasm $(RUNTIME)/muldiv_mpu.nasm
$(BUILD)/chain.bin: $(BUILD)/units.stamp $(filter-out $(BUILD)/unit_chain.nasm,$(CHAIN_SRC)) $(ROM_TOOLS)
	@cat $(CHAIN_SRC) > $(BUILD)/chain_all.nasm
	@$(ASM) -o $@ $(BUILD)/chain_all.nasm
.PHONY: test-chain
test-chain: $(ROM_TEST) $(BUILD)/chain.bin
	@printf 'sys 0x40000\rhalt\r' > $(BUILD)/chain.txt
	@cat $(ROM_TEST) $(BUILD)/chain.bin > $(BUILD)/chain.full.bin
	@$(EMU) -s -n $(UNIT_STEPS) -i $(BUILD)/chain.txt $(BUILD)/chain.full.bin \
	  | tr -d '\r' | grep -E '^[0-9A-F]{4} ' > $(BUILD)/chain.out || true
	@if cmp -s $(BUILD)/unit_chain.expected $(BUILD)/chain.out; then \
	  echo "PASS tls chain ($$(wc -l < $(BUILD)/chain.out) checks)"; \
	else echo "FAIL tls chain"; diff $(BUILD)/unit_chain.expected $(BUILD)/chain.out | head -20; exit 1; fi

# SSH's host key on a card (doc/SSH.md, stage 2): test/sshcard.py makes
# keys with ssh-keygen and a card with them, and runs test/sshcard.nasm
# under the ROM with it (it needs ssh-keygen, mkfs.fat, and mtools)
.PHONY: test-sshcard
test-sshcard: $(ROM_TEST) $(BUILD)/sshcard.bin
	@$(PYTHON) test/sshcard.py $(EMU) $(ROM_TEST) $(BUILD)/sshcard.bin > $(BUILD)/sshcard.out; \
	  status=$$?; tail -1 $(BUILD)/sshcard.out | sed 's/^/tls sshcard: /'; \
	  [ $$status = 0 ] || { cat $(BUILD)/sshcard.out; exit 1; }

# X25519's 1000 iterations: k and u start at 9, and each turn k becomes
# X25519(k, u) and u the old k
slow: $(BUILD)/x25519_1000.bin
	@$(EMU) -s -n 4000000000 $< | $(call TRIM,) > $(BUILD)/x25519_1000.out
	@if cmp -s test/x25519_1000.expected $(BUILD)/x25519_1000.out; then echo "PASS tls x25519_1000"; \
	else echo "FAIL tls x25519_1000"; diff test/x25519_1000.expected $(BUILD)/x25519_1000.out; exit 1; fi
$(BUILD)/x25519_1000.bin: test/x25519_1000.nasm $(UNIT_LIB) $(RUNTIME)/start.nasm $(ROM_TOOLS) | $(BUILD)
	@cat $(RUNTIME)/start.nasm $< $(UNIT_LIB) > $(BUILD)/x25519_1000_all.nasm
	@$(ASM) -o $@ $(BUILD)/x25519_1000_all.nasm

$(BUILD):
	@mkdir -p $@

clean:
	rm -rf $(BUILD)
