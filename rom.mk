# The ROM, for the top Makefile, monitor/Makefile, and basic/Makefile,
# which set ROOT to this directory, as seen from where they run, and
# PYTHON.
#
# The ROM is three images, assembled apart (issue #152): the monitor's at
# 0, which monitor/Makefile builds into monitor/build/monitor_image.bin,
# BASIC's at BASIC_BASE, 0x2800 (monitor/common.nasm), which
# basic/Makefile builds into basic/build/basic_image.bin, and the TLS
# image at TLS_BASE, 0x8000, in the MEGA65's ROM alone, which tls/Makefile
# builds into tls/build/tls_image.bin (TLS_SOURCES below). build/rom.bin
# joins them, and is the ROM of the boards and the tools. The tests take
# build/rom_test.bin, which joins the images of the tests,
# monitor_image_test.bin and basic_image_test.bin, with the version V9.9,
# so that their output does not change with every commit. BASIC's image
# has a header after its vectors, which tools/basic_rom.py fills in after
# assembly (issue #153), and make rom writes it as a file for a card too,
# basic/build/basic.rom. Neither image
# has a label of the other: BASIC calls the monitor through the entries
# of the dispatch table alone, their .EQUs in mon.nasm, as a program does,
# and the monitor jumps to BASIC through its two vectors alone, BAS_COLD
# and BAS_WARM of common.nasm.
#
# The assembler has no include, so each image is the cat of its sources,
# MON_SOURCES or BAS_SOURCES, with its copies of the files that both
# share, SHARED, or its part of one, then its build/version.nasm, which defines VERSION, the
# string of the banner, and the folder FOLDER's name: the monitor's
# build/folder.nasm, its 8.3 name, and BASIC's build/basic_folder.nasm,
# its texts.

ROM_ASM  = $(PYTHON) $(ROOT)/nice_cpu/assembler/niceasm.py
ROM_TOOLS = $(wildcard $(ROOT)/nice_cpu/assembler/*.py)
# Fills in and checks the header of BASIC's image (issue #153)
BAS_ROM_TOOL = $(ROOT)/tools/basic_rom.py
BAS_ROM  = $(PYTHON) $(BAS_ROM_TOOL)
# Checks the table of an image's RAM in its INTERNALS.md against the .EQUs
RAM_MAP  = $(PYTHON) $(ROOT)/tools/ram_map.py
# Programs join monlib.nasm and mon.nasm whole. An image joins the part
# that it calls, the lines of the file up to the one that starts with
# ROM_PART_END: of mon.nasm the .EQUs and the stub _mon_putc, which
# monlib.nasm calls, and none of the other stubs, and BASIC, which reads
# no line with _io_gets, monlib.nasm without it. The monitor joins
# monlib.nasm whole, for con_getline. The parts are files of each
# image's build, build/rom/mon.nasm and build/rom/monlib.nasm, with the
# names of the files they are of.
ROM_PART_END = ^; The ROM.s part ends here
MON_PARTS = $(ROOT)/monitor/build/rom/mon.nasm
BAS_PARTS = $(addprefix $(ROOT)/basic/build/rom/,monlib.nasm mon.nasm)
TLS_PARTS = $(addprefix $(ROOT)/tls/build/rom/,monlib.nasm mon.nasm)
SHARED   = $(addprefix $(ROOT)/monitor/,common.nasm monlib.nasm mon.nasm) $(MON_PARTS) $(BAS_PARTS) $(TLS_PARTS) \
           $(ROOT)/tls/build/tls_roots.nasm
MON_SOURCES = $(addprefix $(ROOT)/monitor/,monitor.nasm monitor_sd.nasm monitor_fat.nasm \
                monitor_eth.nasm monitor_tcp.nasm monitor_clock.nasm monitor_basic.nasm \
                monitor_tls.nasm monitor_http.nasm common.nasm monlib.nasm) $(MON_PARTS)
BAS_SOURCES = $(addprefix $(ROOT)/basic/,basic.nasm basic_expr.nasm basic_prog.nasm basic_cmd.nasm basic_net.nasm \
                basic_time.nasm basic_dis.nasm basic_edit.nasm basic_str.nasm basic_struct.nasm basic_mach.nasm \
                basic_trap.nasm basic_snd.nasm basic_file.nasm basic_dbg.nasm) \
                $(ROOT)/monitor/common.nasm $(BAS_PARTS)
# The compiler, the second part of BASIC's image, at COMP_BASE, 0xE000, in
# the MEGA65's ROM alone (issue #279), which is joined last, after its .ORG
BAS_COMP = $(ROOT)/basic/basic_comp.nasm
# The TLS image (doc/TLS.md, issue #235, and doc/SSH.md, issue #245), at TLS_BASE, 0x8000, in the
# MEGA65's ROM alone
TLS_LIB  = $(addprefix $(ROOT)/tls/,tls_lib.nasm tls_sha.nasm tls_sha512.nasm tls_hmac.nasm tls_aead.nasm tls_bn.nasm \
                tls_x25519.nasm tls_ed25519.nasm tls_rsa.nasm tls_ec.nasm tls_rand.nasm tls_x509.nasm ssh_names.nasm ssh_key.nasm \
                ssh_cipher.nasm)
# The anchors, which tls/roots.py writes from tls/roots/*.der
TLS_ROOTS = $(ROOT)/tls/build/tls_roots.nasm
TLS_SOURCES = $(ROOT)/tls/tls.nasm $(TLS_LIB) $(ROOT)/tls/tls_client.nasm $(ROOT)/tls/ssh_common.nasm $(ROOT)/tls/ssh_server.nasm \
              $(ROOT)/tls/ssh_client.nasm $(TLS_ROOTS) \
              $(ROOT)/monitor/common.nasm $(TLS_PARTS) $(ROOT)/tls/tls_end.nasm
# The SSH client for a program's RAM (doc/SSH.md, issue #250)
SSH_SOURCES = $(addprefix $(ROOT)/tls/,ssh_ram.nasm tls_lib.nasm tls_sha.nasm tls_sha512.nasm tls_aead.nasm tls_bn.nasm \
                tls_x25519.nasm tls_ed25519.nasm tls_rand.nasm ssh_names.nasm ssh_cipher.nasm ssh_common.nasm \
                ssh_client.nasm) $(ROOT)/monitor/common.nasm $(TLS_PARTS) $(ROOT)/tls/tls_end.nasm

VERSION ?= $(shell git -C $(ROOT) describe --tags --always --dirty 2>/dev/null || echo unknown)
# The folder of the card's root directory that holds NiceMon's files
# (monitor_fat.nasm, monitor/README.md, "Files"): NICE, or with make
# FOLDER=NAME another 8.3 name of 1 to 8 letters, digits, _, and -, in
# either case. A FOLDER of the environment is passed over, as a shell may
# well export one of that common name for something else; the name counts
# on the command line, make FOLDER=NAME, alone, which make passes on to
# the Makefiles that it runs.
ifeq ($(origin FOLDER),environment)
FOLDER  := NICE
endif
FOLDER  ?= NICE
FOLDER_UC := $(shell echo '$(FOLDER)' | tr a-z A-Z)
ifneq ($(shell echo '$(FOLDER_UC)' | grep -Ex '[A-Z0-9_-]{1,8}'),$(FOLDER_UC))
$(error FOLDER=$(FOLDER) is not a folder name of 1 to 8 letters, digits, _, and -)
endif

# A packed text of the ROM, the label $(1) and the text $(2), and a 0 word
# after it, which ends the text when its length is a multiple of 4
# (monitor.nasm). The text must not hold a '.
PACKED = printf "%s .ASCII_B '%s'\n                .DAT    0\n" '$(1)' '$(2)'
# The version of the release, and that of the tests
VERSION_TEXT = $(call PACKED,VERSION,$(VERSION))
VERSION_TEST = $(call PACKED,VERSION,V9.9)
# $(1) is written to the file $(2) only when it changes, so that an image,
# and a bitstream with it, is not built again for nothing
WRITE_NEW = $(1) | cmp -s - $(2) || $(1) > $(2)

# Each packed text of the ROM must end with a 0 byte (monitor/test/texts.py)
CHECK_TEXTS = $(PYTHON) $(ROOT)/monitor/test/texts.py
# An image must end below $(2): the monitor below BASIC_BASE, and BASIC
# below ROM_END, 0x8000, the end of the ROM's image (common.nasm). niceasm writes
# the words in the order of their addresses, so the last line has the
# last.
EQU_OF   = $(shell sed -n 's/^$(1) *\.EQU *\(0x[0-9A-Fa-f]*\).*/\1/p' $(ROOT)/monitor/common.nasm)
BAS_BASE = $(call EQU_OF,BASIC_BASE)
ROM_END  = $(call EQU_OF,ROM_END)
TLS_END  = $(call EQU_OF,TLS_END)
TLS_BASE_N = $(shell printf '%08x' $(call EQU_OF,TLS_BASE))
CHECK_END = $(PYTHON) -c 'import sys; top = int(open(sys.argv[1]).read().split()[-2], 16); \
  end = int(sys.argv[2], 16); top < end or sys.exit(f"{sys.argv[1]} reaches {top:08X}, past its end, {end:08X}")'

# The ROM, and that of the tests: each image from its Makefile, then the
# three joined, written only when they change. Each make writes a file of
# its own first, named by its shell's PID, so two that run at once do not
# race. The default goal stays the includer's: an empty .DEFAULT_GOAL
# makes it the next target.
ROM_GOAL := $(.DEFAULT_GOAL)
$(ROOT)/build/rom.bin $(ROOT)/build/rom_test.bin: $(ROOT)/build/rom%.bin: FORCE
	@$(MAKE) -s --no-print-directory -C $(ROOT)/monitor build/monitor_image$*.bin
	@$(MAKE) -s --no-print-directory -C $(ROOT)/basic build/basic_image$*.bin $(if $*,,build/basic.rom)
	@$(MAKE) -s --no-print-directory -C $(ROOT)/tls build/tls_image.bin
	@mkdir -p $(ROOT)/build
	@LC_ALL=C sort $(ROOT)/monitor/build/monitor_image$*.bin $(ROOT)/basic/build/basic_image$*.bin \
	  $(ROOT)/tls/build/tls_image.bin > $@.$$$$.new; \
	  if cmp -s $@.$$$$.new $@; then rm $@.$$$$.new; else mv $@.$$$$.new $@; fi

# The ROM of a board whose ROM has 32K words, the Nexys4DDR, and that of
# its tests: the words below TLS_BASE, without the TLS image. The tests
# in niceemu of 64K words of RAM, and make cosim, which has the
# Nexys4DDR's sizes, take it. A board's build cuts its ROM itself
# (ROM_CUT of synth/Makefile.inc).
# The addresses have 8 hex digits, so their order is that of the text.
CUT_ROM = awk '$$1 "" < "$(1)"' $(2)
$(ROOT)/build/rom_32k.bin $(ROOT)/build/rom_test_32k.bin: $(ROOT)/build/rom%_32k.bin: $(ROOT)/build/rom%.bin
	@$(call CUT_ROM,$(TLS_BASE_N),$<) > $@.$$$$.new; \
	  if cmp -s $@.$$$$.new $@; then rm $@.$$$$.new; else mv $@.$$$$.new $@; fi

# An image's part of monlib.nasm or mon.nasm: its lines up to ROM_PART_END,
# which the file must have
ROM_PART = mkdir -p $(@D) && \
  { grep -q '$(ROM_PART_END)' $< || { echo "$<: no line $(ROM_PART_END)"; exit 1; }; } && \
  sed -n '/$(ROM_PART_END)/q;p' $< > $@
# The rest of such a file, from that line on, on stdout
ROM_REST = sed -n '/$(ROM_PART_END)/,$$p'
$(ROOT)/monitor/build/rom/%.nasm: $(ROOT)/monitor/%.nasm
	@$(ROM_PART)
$(ROOT)/basic/build/rom/%.nasm: $(ROOT)/monitor/%.nasm
	@$(ROM_PART)
$(ROOT)/tls/build/rom/%.nasm: $(ROOT)/monitor/%.nasm
	@$(ROM_PART)
$(TLS_ROOTS): $(ROOT)/tls/roots.py $(ROOT)/tls/x509.py $(sort $(wildcard $(ROOT)/tls/roots/*.der))
	@mkdir -p $(dir $@)
	@$(PYTHON) $(ROOT)/tls/roots.py $@ $(sort $(wildcard $(ROOT)/tls/roots/*.der))

.PHONY: FORCE
.DEFAULT_GOAL := $(ROM_GOAL)
