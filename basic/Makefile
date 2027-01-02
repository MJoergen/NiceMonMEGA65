# Builds BASIC's image of the ROM (basic.nasm's header, issue #152), and
# tests BASIC's statements in niceemu.
#
# make          builds build/basic_image.bin, with VERSION in its banner,
#               git describe of the tree by default; the release gives its
#               tag. make build/rom.bin at the top joins it with the
#               monitor's.
# make test     checks the layout of the sources and the table of BASIC's
#               RAM in INTERNALS.md, and runs the ROM of the tests,
#               ../build/rom_test.bin, in niceemu with the inputs below,
#               and compares the output with test/*.expected; with -j
#               it runs the tests side by side
# make test-dbg runs one test, here dbg, of those that TESTS below lists
# make clean    removes build/
#
# ../rom.mk has the ROM: its three images, assembled apart, their sources,
# VERSION, and FOLDER. This image is the cat of BAS_SOURCES (basic.nasm,
# the files that its header lists, and its copies of the monitor's
# common.nasm, and of its parts of monlib.nasm and mon.nasm),
# build/basic_help.nasm, the lines of HELP, which ../tools/basic_help.py
# encodes from help.txt, build/version.nasm, and
# build/basic_folder.nasm, its texts with the folder FOLDER's name. It
# starts at BASIC_BASE, 0x2800, with the two vectors that the monitor
# jumps to. The tests here are those of BASIC's statements, their
# scanner, LOAD's lines, TIME, DIS, NTP, and TFTP; ../monitor/Makefile
# has those of the monitor's code, and builds what these tests share
# with it: hello.bin, the cards' images, and the scripts of
# ../monitor/test.

PYTHON  ?= python3
ROOT     = ..
include $(ROOT)/rom.mk
NICE_CPU = ../nice_cpu
ASM      = $(ROM_ASM)
FMT      = $(PYTHON) $(NICE_CPU)/assembler/nicefmt.py
EMU      = $(NICE_CPU)/emulator/zig-out/bin/niceemu
TOOLS    = $(ROM_TOOLS)
BUILD    = build
ROM_TEST = $(ROOT)/build/rom_test.bin
# The Nexys4DDR's ROM of the tests, of 32K words, without the TLS image
ROM_TEST_32K = $(ROOT)/build/rom_test_32k.bin
MON      = $(ROOT)/monitor
MON_TEST = $(MON)/test
FOLDER_TEXTS = ($(call PACKED,E_FS29,no folder $(FOLDER_UC) on the card); \
  $(call PACKED,S_DIROF,Directory of $(FOLDER_UC)))

.PHONY: all test check-folder bench ecma55 tcpsoak fmt clean

all: $(BUILD)/basic.rom

# The image, and that of the tests, with the version V9.9. The assembler
# writes build/basic_asm*.bin, and ../tools/basic_rom.py fills in its
# header (issue #153): the length, the version as a number, the flags,
# and the checksum. The tests' image has "keep", so that the monitor of
# the tests, which runs from RAM, keeps it.
BAS_FILL      = --version '$(VERSION)'
BAS_FILL_test = --version V9.9 --keep
$(BUILD)/basic_image.bin $(BUILD)/basic_image_test.bin: $(BUILD)/basic_image%.bin: \
    $(BAS_SOURCES) $(BAS_COMP) $(BUILD)/version%.nasm $(BUILD)/basic_folder.nasm $(BUILD)/basic_help.nasm $(ROM_TOOLS) \
    $(BAS_ROM_TOOL) | $(BUILD)
	@$(CHECK_TEXTS) $(filter-out $(SHARED),$(BAS_SOURCES)) $(BAS_COMP)
	@cat $(BAS_SOURCES) $(BUILD)/basic_help.nasm $(BUILD)/basic_folder.nasm $(BUILD)/version$*.nasm $(BAS_COMP) > $(BUILD)/basic$*_all.nasm
	@$(ASM) -o $(BUILD)/basic_asm$*.bin $(BUILD)/basic$*_all.nasm
	@$(BAS_ROM) fill $(BUILD)/basic_asm$*.bin $@ $(BAS_FILL$*)

# The image as a file for a card, BASIC*.ROM, which a release names after
# its tag (doc/BASIC_ROM.md)
$(BUILD)/basic.rom: $(BUILD)/basic_image.bin
	@cp $< $@

$(BUILD)/version.nasm: FORCE | $(BUILD)
	@$(call WRITE_NEW,$(VERSION_TEXT),$@)

$(BUILD)/version_test.nasm: FORCE | $(BUILD)
	@$(call WRITE_NEW,$(VERSION_TEST),$@)

$(BUILD)/basic_folder.nasm: FORCE | $(BUILD)
	@$(call WRITE_NEW,$(FOLDER_TEXTS),$@)

# The lines of HELP, help.txt, encoded by pairs for the image, which
# help_lines of basic.nasm decodes
BAS_HELP_TOOL = $(ROOT)/tools/basic_help.py
$(BUILD)/basic_help.nasm: help.txt $(BAS_HELP_TOOL) | $(BUILD)
	@$(PYTHON) $(BAS_HELP_TOOL) help.txt $@

# What the tests share with the monitor's: hello.bin, which load loads,
# and the cards that time, files, and data write, super.img and full.img
# of ../monitor/test/fat_image.py, and those of cd, path.img and cwd.img.
# One make builds them all, after the ROM's, as two that run at once in
# the monitor's folder would write the same files.
MON_SHARED = $(addprefix $(MON)/build/,hello.bin fat/super.img fat/full.img \
               fat/path.img fat/cwd.img)
$(MON_SHARED) &: FORCE | $(ROM_TEST)
	@$(MAKE) -s --no-print-directory -C $(MON) $(MON_SHARED:$(MON)/%=%)

# The words that u disassembles in test/dis.py, at 0x40000, which never run
$(BUILD)/dis.bin: test/dis.nasm $(TOOLS) | $(BUILD)
	@$(ASM) -o $@ test/dis.nasm

$(BUILD)/usr.bin: test/usr.nasm $(TOOLS) | $(BUILD)
	@$(ASM) -o $@ test/usr.nasm

# The inputs, each a line of BASIC's statements (doc/BASIC.md, issue
# #112). cmds types each statement, and its bad arguments, with the edits
# of a line: three DELs that take back abc, a CTRL-C that empties junk,
# the cursor keys up and down, ESC [ A and ESC [ B, which move the
# cursor to READY. and back, so the line is sent again at its RETURN,
# and the function key ESC O P, which is dropped. An empty line and one of blanks run nothing and print no
# READY. DUMP is dump, in either case, q is no statement, and loadx no
# LOAD. sys finds no program at 0x40000, nor at 0x41000, dump 0x40000, 0
# only moves the next dump to 0x40000, and dump 0, 256 shows 256 words,
# which scrolls the screen. ip shows the IP address, 0.0.0.0, and writes
# 192.168.1.65; four addresses are rejected, with too few numbers, one
# past 255, an empty one, and a letter after them; and the last, with
# blanks around it and a leading zero, is written, which the dump of
# 0xFFFFFFB0 shows. mac shows the MAC address, 02:4E:49:43:45:00 after
# niceemu's reset, and writes 02:4E:49:43:45:01; five addresses are
# rejected, with too few bytes, a byte of three digits, a group address,
# a blank inside, and a letter after them; and the last, with blanks
# around it and bytes of one digit in lower case, is written, which the
# dump of 0xFFFFFFB1-B2 shows. baud shows the rate, 0 in niceemu, and
# writes 921600; 9600 is not in the list, and the last, in upper case
# with blanks around it, is written, which the dump of 0xFFFFFF9F shows.
# Then the lines that are no statements, each a Syntax error with the
# lines of HELP of its statement: an address without its quotes, sys
# alone, 0x without digits, a number with a letter after it, dump with a
# comma and no count, two numbers without a comma, a word after ver, and
# a string after load's that is no IP address. A number of 33 bits, in
# decimal and in hex, is an Illegal quantity. LOAD takes a .BIN name
# only, and SAVE and BSAVE a TFTP server that is no IP address, which
# needs no card nor network; a keyword in mixed case, the closing quote
# left out, and dump , 2, which goes on from the last. halt ends each
# input. dash's printf, the shell of make on Ubuntu, has no \x.
CMDS = help\r     ver\rdump 0, 6\rdump\rDUMP 0x10, 1\rq\rloadx\r\r  cls\rabc\177\177\177ver\rjunk\003ver\r\033[A\033[B\033OPver\rsys 0x40000\rsys 0x41000\rdump 0x40000, 0\rdump 0x40000\rdump 0, 256\rip\rip "192.168.1.65"\rip "1.2.3"\rip "256.0.0.1"\rip "1..2.3"\rip "1.2.3.4x"\rip "  010.0.0.1 "\rmac\rmac "02:4E:49:43:45:01"\rmac "2:4e:49:43:45"\rmac "2:4e:49:43:45:123"\rmac "3:0:0:0:0:0"\rmac "2:4e: 49:43:45:1"\rmac "2:4e:49:43:45:1x"\rmac "  a:b:c:d:e:f "\rbaud\rbaud 921600\rbaud 9600\rBAUD  115200 \rip 1.2.3.4\rsys\rsys 0x\rdump 12ab\rdump 1,\rbaud 1 2\rver x\rload "a.bin" "1.2.3.4"\rdump 4294967296\rdump 0x100000000\rload "x.txt"\rload "x"\rsave "x", "1.2.3"\rbsave "x", 0, 1, "1.2.3:"\rHeLp x\rload "x.bin\rdump , 2\rhalt\r
# basic: the scanner of a statement, with no card and no IP address, so
# that the statements that need them stop at once. A keyword in mixed
# case and with blanks around it runs; a comma, a character of 0xE9, or
# another word after it, or an _ glued to it, makes it no statement, or a
# Syntax error with its lines of HELP, which each statement shows; with a
# letter or a digit glued to it, it is a name, and no statement. Numbers,
# which are expressions that must fit a signed word: in decimal and hex,
# with 0X, leading zeros, and the 76 characters of a full line;
# 0xFFFFFFFF, which is -1, the largest decimal one, 2147483647, and a
# number of 32 bits and more, which are an Illegal quantity; a letter
# after a number; and the numbers that are not. 0x without digits is no
# number, so dump 0x, 1, dis 0x, 1, baud 0x, and dir 0x"1.2.3.4" are a
# Syntax error, as is dir 99999999999"1.2.3.4", with no comma (issue
# #151, S1 and S2). save "x", "y", 99999999999 is a Syntax error at its
# second comma, before its number (S3), and mac "" is no MAC address, as
# ip "" is no IP address (S5). A name in a number's place, x, is an
# Undefined variable. Strings: an empty one, a name glued to load, a
# server without a comma, or with no closing quote, and the arguments
# that are too few or too many for each statement, and four that fail
# with no card or no IP address, whose tokens test/trap.bas dumps.
# dir "bad" is no TFTP server but the path of a folder, which fails with
# no card (issue #168).
# ip "1.2.3.4, with no closing quote, writes the IP address, which the
# dump of 0xFFFFFFB0 shows. Last, 9 ver is no statement but line 9 of a
# program, which list shows.
ZEROS72  = $(shell printf '%072d' 262144)
BASIC = vEr\r   ver   \rver,\rver\351\r\351ver\rsys0x40000\rdumpx\rdum\rdis1\ri\rsys_\r"ver"\rsave x\rdelete x\rdhcp x\rmac x\rtime x\rntp x\rdis x\rcls x\rhalt x\rdir x\rsys 262144\rsys $(ZEROS72)\rSYS 0X40000\rsys 0x040000\rsys 4294967295\rsys 2147483647\rsys 2147483648\rsys 0xFFFFFFFF\rsys 0x0000000ffffffff\rsys 4294967296\rsys 0x100000000\rsys 99999999999x\rsys 0x40000x\rsys 0x0x40000\rsys 1e3x\rsys 262144.\rsys -1\rsys "x"\rsys 0xg\rsys 0x40000,\rdump 0x40000, 0\rdump 0x, 1\rdump 0x , 2\rdump 0x 1\rdump 1, 4294967296\rdump 1, 0x\rdis 0x40000, 1\rdis 0x, 1\rdis ,1\rdis 0x40000,\rbaud 0x\rbaud 0x 1\rbaud 4294967296\rbaud 1,\rbaud 0x1C200\rload ""\rload ".bin"\rload"a.BiN"\rload "a.bin",\rload "a.bin" ,"1.2.3.4"\rload "a.bin", "1.2.3.4" x\rload "a.bin", "bad"\rload x\rload "a.bin", "1.2.3.4\rLOAD  \r\rsave "x", "y" z\rsave "x" "y"\rsave "x",\rsave "x", 1\rbsave "x", 0x, 1\rbsave "x", 1, 99999999999\rsave "x", "y", 99999999999\rbsave "x", 1, 2, "1.2.3.4"\rbsave "x", 1, 2, "y" z\rbsave "x", 1, 2, "y",\rsave "abc\rbsave "a.b", 0x40000, 1\rdelete "x"\rdelete "x", "y"\rdelete ""\rdir\rdir 0x\rdir 0x"1.2.3.4"\rdir 99999999999"1.2.3.4"\rdir 99999999999\rdir "1.2.3.4", "*.bin"\rdir "bad"\rdir "1.2.3.4",\rdir 1,\rdir 1 "x"\rdir 5\rip ""\rip "1.2.3.4" x\rmac ""\rmac "02:4E:49:43:45:00" x\rtime "bad"\rtime "1" x\rntp "1.2.3.4" x\rntp "1.2.3.4",\rntp "", "bad"\rntp ""\rntp "1.2.3.4", "+01:00"\rbsave "abc",1,2\rsave "x", "1.2.3.4"\rbsave "a.b", 1, 2\rdir "1.2.3.4", "*"\rip "1.2.3.4\r9 ver\rlist\rhalt\r
# expr: the numbers of stage 2 (issue #113): the operators and their
# order, the word operators, the comparisons, the functions, the
# constants in hex, with a point, and with an exponent, and PRINT's
# format, with fixed notation from 1E-4 to 1E14 and E notation else, -0
# as 0, the smallest double, half of it, which goes to 0, and the
# largest. PRINT's items: ;, which joins them, a comma,
# to the next column of 8, the CR LF that ; or a comma at the end leaves
# out, before which READY. starts a row of its own, TAB and SPC, and
# their counts of 0 to 255. Variables: names in either case, of 16
# characters, not 17, no % in a function's name, and A$, a string, LET and the assignment without it, a
# keyword that is no name, an undefined one, made by its = alone, and
# colons. The errors: division by zero by /, DIV, and MOD, an overflow
# in a computation and in a constant, the Illegal quantity of SQR, of a
# word operator's operand, and of a shift by -1, and the Syntax errors
# of expressions and constants, and the Type mismatch of a string in an expression. A line of 74 signs is too deep for the processor's stack,
# and 17 operands pending for the FPU's stack, where 16 are not. PEEK
# and POKE, with a value rounded toward zero and an address of 2^32 -
# 256, which is no word. DUMP takes expressions. A LOAD that writes no
# word, here with no card, ends the line, and keeps the variables. After
# a NEW, a table with a length of 99 at its start is cut there. Last, RAM_WORDS is set so that there
# is room for four variables, B, E, F, and G, from 0x40000 up, and H is
# Out of memory.
EXPR = ? 1+2*3, (1+2)*3, 2*3+1, 10-2-3, 100/10/5\r? -2*3, - 3 + 4, +5, --5, 2*-3\r? 7 DIV 2, -7 DIV 2, 7 MOD -2, -7 MOD 2, 1 << 4, -1 >> 28, 1 << 32\r? 5 AND 3, 5 OR 3, 5 XOR 3, NOT 0, NOT 5 AND 3\r? 1 = 1, 1 <> 1, 1 < 2, 2 <= 1, 3 > 2, 2 >= 3\r? NOT 1 = 2, 1 + 1 = 2 AND 3 < 4, 1 OR 2 XOR 3, 1 << 2 + 1, 2 + 3 < 6\r? ABS(-2.5), SGN(0), SGN(-0.1), INT(2.9), INT(-2.1), SQR(16)\r? 0x1F, 0xFFFFFFFF, 0X7fffffff, 1E3, 1.5E-3, .5, 5., 1e+2\r? 1/3; 2/3; 1E15; 1E14; 123456789012345678; 0.0001; 0.00001; -1E-100\r? -0, 0.1 + 0.2, 4.9E-324, 4.9E-324 / 2, 1.79769313486231E308\r? "A";1;"B", "C"; ""\r? "X";\r? 1,\r? "AB";TAB(5);"C";SPC(3);"D"\r? TAB(0);"E";TAB(1);"F";SPC(0);"G"\r? SPC(256)\r? TAB(-1)\rTotalSum = 5: totalsum = totalsum + 1: ? TOTALSUM\ra1b2c3d4e5f6g7h8 = 16: ? A1B2C3D4E5F6G7H8\ra1b2c3d4e5f6g7h8i = 1\rFNA%% = 1\rA$$ = "X"\rLET B = 2: ? B\rLET 5 = 2\rLET\rC\rPRINTX\rprint = 1\rand = 1\r? D\rD =\r? D\rX=1:Y=X+1:?Y\r: : ? 1 : : ? 2 :\r? 1/0\r? 0/0\r? 5 MOD 0\r? 5 DIV 0\r? 1E308*10\r? SQR(-1)\r? 1E400\r? 2147483648 AND 1\r? 1 << -1\r? (1\r? 1)\r? 1 +\r? 1..2\r? 1.2.3\r? 1E\r? 0x\r? 0x123456789\r? 12ab\r? 1 + "A"\r? 1;2;3;4;5;6 / 0\r?--------------------------------------------------------------------------1\r?1+(2+(3+(4+(5+(6+(7+(8+(9+(1+(2+(3+(4+(5+(6+(7+(8+(9)))))))))))))))))\r?1+(2+(3+(4+(5+(6+(7+(8+(9+(1+(2+(3+(4+(5+(6+(7)))))))))))))))\rPOKE 0x41000, -1: ? PEEK(0x41000), PEEK(0x41000) AND 0xFF\rPOKE 0x41001, 3.9: ? PEEK(0x41001), PEEK(0x41000 + 1)\rPOKE 4294967040, 0\r? PEEK(0xFFFFFF9E)\rDUMP 0x41000 + 0, 1 + 1\rQ = 0x41000: DUMP Q, 2\rA = 1: LOAD "X.BIN": ? A\r? A\rNEW\rPOKE 0x40002, 99: ? B\rB = 7: ? B\rPOKE 0xFFFFFF9E, 0x3A10\rE = 1: F = 2: G = 3\rH = 4\r? B; E; F; G\rhalt\r
# funcs: the functions of stage 6 (issue #117), whose values
# test/functions.py checks bit for bit. Each function, in upper and in
# lower case, and PI. ^ binds more than the signs and groups to the
# left, so -2 ^ 2 is -4 and 2 ^ 3 ^ 2 is 64, and 0 ^ 0 is 1. RND is
# from 0 to below 1, RND of the same negative number gives the same
# numbers after it, and the sum of 1000 is about 500. Names that start
# as LOG2 does, or that end in digits, are variables. LIST of a line
# with each function, and of the keywords after LOG10 in the table,
# which a byte below A ends only before a letter. The errors: the Illegal
# quantity of an argument that a function does not take, SIN of more than
# 2^20 * PI / 2, and a negative number to a fraction; the Division by
# zero of LOG(0) and of 0 ^ -1; the Overflow of EXP and ^; EXP(-1000),
# which is 0; and the Syntax errors of a function without (, PI with
# one, RND alone, ^ without its operand, and a function's name as a
# variable. HYPOT and ATAN2 (issue #197), Y first, in each quadrant and
# at 0, and their Syntax errors without a comma or a second argument.
# MIN, MAX, FRAC, and FRE (issue #206): MIN and MAX of either order
# and nested, FRAC of either sign, of a whole number, and of a huge one,
# and FRE's words, those of an array of 100 words with %, and those of
# the strings that the sweep frees.
FUNCS = ? SIN(0), COS(0), TAN(0), ATAN(1) * 4, PI\r? ASIN(1), ACOS(-1), LOG(EXP(2)), LOG2(1024), LOG10(0.001), EXP(0)\r? log10(100), Log2(0.5), sin(pi), cos(Pi / 3), atan(-1E300)\r? HYPOT(3, 4), hypot(-5, 12), HYPOT(1E300, 1E300), HYPOT(0, 0)\r? ATAN2(1, 1) * 4, ATAN2(1, -1), ATAN2(-1, -1), Atan2(-1, 1), ATAN2(0, 0), ATAN2(1, 0)\r? ATAN2(HYPOT(3, 4) - 5, -1), HYPOT(2 + 1, 2 * 2) * 2\r? MIN(3, 4), MAX(3, 4), min(-2, 7), Max(-2, -7), MAX(1, MIN(5, 7)), MIN(-0, 0)\r? FRAC(2.75), FRAC(-2.75), FRAC(5), frac(-0.5), FRAC(1E300), FRAC(-1E-300)\rF = FRE(0): DIM Z%%(99): ? F - FRE(1), F > 1000\rS$$ = "": F = FRE(0): FOR I = 1 TO 20: S$$ = S$$ + "AB": NEXT: ? F - FRE(0): S$$ = "": ? F - FRE(0)\r? 2 ^ 10, -2 ^ 2, (-2) ^ 3, 2 ^ 3 ^ 2, 2 ^ -1, 2 * 3 ^ 2, 4 ^ 0.5, 0 ^ 0\r? RND(1) >= 0 AND RND(1) < 1, RND(0) < 1, RND(5) >= 0\rA = RND(-7): B = RND(1): C = RND(-7): D = RND(1): ? A = C AND B = D, A <> B\rS = 0: FOR I = 1 TO 1000: S = S + RND(1): NEXT: ? INT(S)\rLOG2X = 3: LOG1 = 4: SIN1 = 5: ? LOG2X + LOG1 + SIN1\r10 A = SIN(PI / 2) + COS(1) * TAN(1) - ATAN(1) ^ 2 + ASIN(0.5) / ACOS(0.5)\r20 B = LOG(2) + LOG2(2) + LOG10(2) - EXP(2) * RND(1) - PI -1 + 2 ^ -A\r30 PRINT TAB(2); SPC(1): IF A THEN 40 ELSE 40\r40 FOR I = 1 TO 2 STEP 1: NEXT\r50 C = HYPOT(A, B) + ATAN2(-B, A)\r60 D = MIN(A, B) - MAX(A, B) * FRAC(A) + FRE(0)\rLIST\rRUN\r? LOG(-1)\r? ASIN(1.5)\r? ACOS(-2)\r? SIN(1E7)\r? TAN(-2E6)\r? (-8) ^ (1 / 3)\r? LOG(0)\r? 0 ^ -1\r? EXP(710)\r? 10 ^ 400\r? EXP(-1000)\r? SIN 1\rA = PI(1)\r? RND\r? 2 ^\r? HYPOT(1)\r? ATAN2(1, )\r? HYPOT 1, 2\r? MIN(1)\r? FRAC(1, 2)\r? FRE\rSIN = 1\rATAN2 = 1\rFRE = 1\rMAX = 1\rLOG10 = 1\rPI = 3\rhalt\r
# prog: the programs of stage 3 (issue #114), test/prog.bas typed line
# by line, each line ended with CR. Lines entered out of order, replaced,
# and deleted, a number glued to its statement, lines 0 and 65535, and
# 65536, which is a Syntax error. An edit keeps the variables, which a
# line's names get unassigned, and RUN clears. LIST of a range, and of
# each kind of token: the constants as they were typed, the strings, one
# without its closing quote, the operators and their blanks, the signs,
# and REM's text as it is. The format of a line in the dump. FOR with a
# negative step, one of 0.5, a loop past its limit that runs once, and
# nested loops, with NEXT J, I, NEXT I that drops J's frame, a FOR that
# drops the frames after its variable's, GOSUB in a loop, and a RETURN
# that drops a loop's frame. IF with THEN and ELSE, nested on one line,
# with line numbers, and with GOTO. STOP, END, and CONT, which an edit
# and an error end. The errors in a program, with the line's number:
# Division by zero, Undefined variable, Undefined line, the Out of memory
# of a GOSUB without end, and a Syntax error, which shows its lines of
# HELP; and the line numbers that are none: an expression, a fraction,
# and a number in hex.
# files: the programs' texts on a card (issue #60), test/files.in typed
# line by line, on a copy of super.img with the files of
# test/files_card.py. A program with each kind of token is saved as
# PROG.BAS, loaded after NEW, listed, and run, and run with RUN "PROG",
# which clears X. PC.BAS, as a PC writes it, loads and runs. BAD.BAS,
# LONG.BAS, WIDE.BAS, and HIGH.BAS each end the load at a line, which is
# shown, with the lines before it kept; NONE.BAS is not there, so LOAD
# and RUN keep the program. SAVE and LOAD of a name with a dot, T.TXT,
# and of an empty program, and of IND.BAS, whose lines LIST indents and
# right-aligns, one of them to 257 characters, which LOAD takes, as the
# blanks around a line's number do not count (issue #174), RUN
# "HELLO.BIN", which calls it at 0x40000,
# RUN with a number or a word after its name, a program that runs the
# next, SAVE to TFTP, and a CTRL-C that breaks a SAVE, whose file is
# closed, and empty, which LOAD then passes over. The failures of
# issue #158: a program whose TRAP takes BSAVE to slot 1, which has no
# card, Device not present, and LOAD, with slot 0 mounted again, and
# DELETE of a file that is not there, File not found, and whose handler
# prints ER, EL, DS, ERR$(ER), and DS$; LOAD of a file that is not there with no TRAP, which stops the
# program; LOAD and RUN of a program's text that is not there, which a
# TRAP takes, with the program kept; LOAD of NONUM.BAS, whose first line
# that is not blank has no number, which it takes too, as the NEW has
# not come; and LOAD of BAD.BAS, which fails after its first line, and
# which it does not take. LATIN.BAS, with letters of ISO 8859-1, loads,
# runs, and is saved and loaded again (issue #268). DIR lists the files.
# dir: the colors of DIR, test/dir.bas typed line by line, on a copy of
# super.img with the files of test/dir_card.py. A program lists the
# folder KINDS and reads with PEEK the colors on the screen of each row's
# name and size, or <DIR>, with LISTO 3 and LISTO 1, and with BACKGROUND
# 14, light blue as the folders, which are then in the color of
# FOREGROUND; then a DIR of MANY, a folder with more names than DIR sorts
# in one pass, and of a folder that is not there. Last, a DIR of MANY
# with CTRL-C typed ahead, which ends it after its first pass.
# data: the data files of issues #180 and #186, test/data.in typed line by line,
# on a copy of super.img with the files of test/data_card.py in slot 0,
# and a copy of full.img, a card with 3 clusters free, in slot 1. A file
# written with PRINT#, with ; and its LF left out, and read back with
# LINE INPUT# and EOF up to Input past end; the lines of files with CR
# LF, LF, and CR ends, and a line of 300 characters, which is 255 and
# then 45, one of 256, whose last character is put back as the first
# byte of a buffer, and lines of 255, each one line, whatever ends it;
# the bytes 0 to 255 written with PRINT# and CHR$, and read with
# BGET, and those of a file of the host; BGET of 4, 1, 2, and 3 bytes,
# 4 of FF FF FF FF being -1, K 0 and 5, and BGET and LINE INPUT# past
# the end. DIR$ of a folder with a folder, a long name, LOF(0) of each,
# and DIR$ after its end, of an empty folder, of NICE, of a path with a
# / at its end, and of a folder that is not there. A program whose TRAP
# takes the errors: with both handles held, LOAD, DIR, and DIR$, File
# error 23, and DELETE of an open file, 31; File open, Not output file,
# Not input file of LINE INPUT#, BGET, and EOF, the channels 3, 0, and
# -1, LOF(1), File not open after DCLOSE#2, which closes nothing again,
# and DCLOSE, and DOPEN of a file that is not there, with DS and DS$.
# The Syntax errors of DOPEN, DCLOSE, PRINT# with no comma, and LINE
# INPUT#; PRINT# with a comma, TAB, and SPC, into P.TXT; W as a
# variable; DIR$ with no listing; and LIST of the tokens. Then #186:
# PRINT#'s columns past 80, APPEND# with LOF, to COL.TXT and to the new
# NEWAPP.TXT, BPUT# of 1 to 4 bytes, GET# to its "", INPUT# into
# IN.TXT's variables with File data and Input past end, DIR$'s
# patterns, the slots of DOPEN# and DIR$, and their errors. The closes: an error in direct mode, END, CLR,
# NEW, RUN, the break key, and DIR 1, a mount, each a File not open
# after it, and STOP, after which a direct PRINT# and CONT go on. Last,
# a program that fills the card in slot 1, error 30, which closes the
# channel. The output has fat_check.py of both cards, and the bytes of
# the files written.
# cd: the current folder of issue #217, test/cd.in typed line by line,
# on a copy of path.img, with GAMES, GAMES/OLD, My Games, and V2.0, in
# slot 0, and a copy of cwd.img, whose GAMES is a file, in slot 1. CD
# alone, NICE; CD "GAMES", and CD, DIR, DIR "OLD", DIR "/", and DIR
# "/V2.0" with their headers; LOAD of a file of the folder, and of one
# of NICE, which is not there; SAVE, LOAD, RUN "P", and BSAVE by plain
# names; CD "old", as typed in the header; SAVE and DELETE of "/TOP";
# a .. in a path, File error 20; CD ".." up to NICE, and one more, 20;
# a path with a / at its end, a long name, CD "", the Syntax errors,
# a string expression, and CD as a name. A program with DOPEN#,
# APPEND#, and DIR$ in the folder, which stays after END, NEW, CLR, and
# RUN. A program whose TRAP takes File error 21, 22, and 20, each with
# the folder kept, and, after a POKE of V_SLOT, with which the ROM
# mounts slot 1's card on its own, File error 33 of DIR, LOAD, and CD
# "X", with DIR "/" and CD "/" working. Then typed: DIR and SAVE, 33;
# DIR 0, which sets NICE; LOAD "CHESS.BIN", 0 in GAMES, which looks in
# NICE; DIR 5, File error 27, which keeps the folder; LOAD "HELLO.BIN",
# 0, which leaves NICE; and SYS 0, the cold start, after which CD is
# NICE. The output has fat_check.py of slot 0's card, what it holds
# that path.img did not, and that slot 1's card is as it was.
# enter: LOAD and RUN of a path, which enter its folder (issue #218),
# test/enter.in typed line by line, on a copy of path.img in slot 0 and
# one of super.img in slot 1, both with the files of test/enter_card.py.
# LOAD "GAMES/X", after which CD is NICE/GAMES and SAVE "X" writes the
# file of GAMES; LOAD "/X", which enters NICE; RUN "GAMES/X" twice, the
# second File error 21, and RUN "/GAMES/X" twice; a file that is not
# there, and LOAD "GAMES/R.BIN", which keep the folder, in a program
# too; RUN "GAMES/P.BIN", and a LOAD that ends at a line that cannot be
# stored, which enter it; SAVE, BSAVE, DIR, DOPEN#, DIR$, and DELETE of a
# path, which keep it; a folder whose path would pass 255 characters,
# File error 20 of RUN "PATH/P.BIN", trapped in a program, whose line
# LIST shows whole after it, and of LOAD "PATH/X", with the folder and
# the program as they were; a SLOT; and, after a POKE of V_SLOT, with
# which the ROM mounts slot 0's card on its own, File error 33 of LOAD
# "X", and LOAD "/GAMES/X", which enters GAMES there. The output has
# fat_check.py of slot 0's card, and its two files X.BAS.
# type: TYPE (issue #272), test/type.in typed line by line, on two copies
# of super.img with the files of test/type_card.py. The keys of the pager
# are typed ahead, at the starts of the lines. A file of a page, which
# waits for no key, and of a row more; a page at a time, with keys that
# are passed over; a line at a time, and Q, in either case; CR LF, LF, and
# CR; lines of 79, 80, 81, and 200 characters, none with a row too many;
# TABs; a line of 40 rows; the bytes 0 to 255; an empty file; NAME.BAS,
# with the program kept; a path, with the folder kept; a string
# expression; the slots, and one that is not there; a file that is not,
# no name, and a folder; the Syntax errors, and TYPE as a name. A
# program, in which it waits for no key, with an error that TRAP takes,
# and a WINDOW. With one channel open, which stays, and with both, File
# error 23, and after DCLOSE. HELP in the same pager, with RETURN, a key
# that is passed over, the space bar, and Q, the line of HELP of a Syntax
# error after it, and HELP in a program, which waits for no key. Then
# TYPE_TAIL: an x, which the poll takes before the first row, and CTRL-C,
# which so comes at the pager, and closes the file, as both handles open
# again; and CTRL-C in a program, which CONT goes on with after TYPE.
TYPE_TAIL = x\003DOPEN\#1, "ENDS.TXT": DOPEN\#2, "ENDS.TXT": DCLOSE\rRUN\r\003CONT\rHALT\r
# keys: INPUT, GET, the break key, and the keys typed ahead (issue
# #114). INPUT of two numbers, with too few, which ask for the rest with
# ??, too many, which are Extra ignored, a line that is no number, two
# that the tokenizer refuses or that have no comma between them, each
# Redo from start, signs, and constants in hex and with an exponent.
# INPUT with a prompt, and three that are a Syntax error: a prompt with
# no ;, and a comma with no variable after it. CTRL-C at INPUT is a
# break, after which CONT runs INPUT again. INPUT and GET in direct mode,
# which make their variables, and GET, which takes the next byte, here R.
# A GOTO without end, which the CTRL-C after RUN breaks, and again after
# CONT. A loop, during which the poll takes the bytes after RUN into the
# ring, from which GET takes X and Y, and the line after them comes. A
# CTRL-C breaks LIST. Last, a loop of 3000 statements whose poll takes
# the 36 bytes after RUN, of which the ring keeps 31 and drops 5; GET
# shows those kept, until the input ends, and the program halts itself.
KEYS_ABC = ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789
KEYS = 10 INPUT A, B: PRINT A + B\rRUN\r1, 2\rRUN\r1\r2\rRUN\r1, 2, 3\rRUN\rx\r1..2\r1 2\r3, 4\rRUN\r-1, +2.5\rRUN\r0x10, 1E2\r10 INPUT "SUM"; A: ? A\rRUN\r5\r10 INPUT "A" A\rRUN\r10 INPUT A,\rRUN\r10 INPUT A: ? A\rRUN\r\003CONT\r7\rINPUT Z: ? Z\r8\rINPUT Y, W: ? Y; W\r9,10\rGET Q: ? Q\rR10 GOTO 10\rRUN\r\003CONT\r\003? 1\r10 FOR I = 1 TO 300: NEXT: GET A: GET B: PRINT A; B\rRUN\rXY?1\rLIST\r\003? 2\r10 FOR I = 1 TO 3000: NEXT\r20 GET A: IF A THEN PRINT A;: GOTO 20\r30 HALT\rRUN\r$(KEYS_ABC)
# edit: the screen editor (issue #118). Two lines, LIST, and the cursor
# keys up to the first and right into its text, where AB is inserted;
# RETURN stores it, and RETURN again the next, whose line is unchanged;
# down to an empty row, and RUN. Then 70 Y typed into the first line,
# which grows into a second row, so the rows below move down; LIST and
# RUN. INPUT takes the answer after its prompt: 21; 13 with a DEL left
# of the 3; and 5, two DELs, of which the second is at the prompt and
# does nothing, and 6. A DEL in the middle of PRINT 12345. A line of
# two rows, entered again with RETURN, three lines up: READY., the
# output's two rows, and the line. CTRL-C, and the cursor key down at
# the screen's last line, which does nothing (issue #187). Before all that,
# an X that POKE leaves on the row of the next line, at its column 10,
# is no part of PRINT 1, which the row after READY. takes blank; nor is
# one after INPUT's prompt of its answer, nor one after AUTO's number of
# its line, which LIST shows. A program whose 80 characters fill a row
# leaves the cursor at the next row's start, where READY. is a line of
# its own: the word of scr_links, which DUMP shows, is 0.
UP = \033[A
DN = \033[B
RT = \033[C
LT = \033[D
X10 = XXXXXXXXXX
Y10 = YYYYYYYYYY
EDIT = cls\rPOKE 0xFFFF00FA, 88\rPRINT 1\rPOKE 0xFFFF0235, 88: INPUT A: PRINT A\r7\rPOKE 0xFFFF0384, 88: AUTO\rREM\r\rLIST\r10 FOR I = 1 TO 80: PRINT "X";: NEXT\rRUN\rDUMP 0xFFFFF004, 1\rNEW\rcls\r10 PRINT "HELLO"\r20 PRINT "WORLD"\rLIST\r$(UP)$(UP)$(UP)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)AB\r\r$(DN)RUN\r$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(Y10)$(Y10)$(Y10)$(Y10)$(Y10)$(Y10)$(Y10)\r$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)LIST\rRUN\rINPUT A: PRINT A * 2\r21\rINPUT B: PRINT B\r13$(LT)\177\rINPUT C: PRINT C\r5\177\1776\rPRINT 12345$(LT)$(LT)\177\rPRINT "$(X10)$(X10)$(X10)$(X10)$(X10)$(X10)$(X10)$(X10)$(X10)"\r$(UP)$(UP)$(UP)\rjunk\003$(DN)$(DN)$(DN)HALT\r
# lines: DELETE of lines, RENUMBER, and AUTO (issue #118, step 4). A
# program whose GOTO, GOSUB, THEN, and GOTO after : jump forward and
# back, RENUMBER 100, 5 of it, which RUN shows unchanged; DELETE of a
# range, of one line, and of all up to a number; RENUMBER with no
# numbers, 10 and 10; RENUMBER past 65535 and with a step of 0, each an
# Illegal quantity that changes nothing; DELETE with no range, a Syntax
# error, and DELETE 50-10, which deletes nothing. AUTO 200, 20 types 200
# and 220, and the line of 240 alone ends it; AUTO, 10 and 10, ends at
# CTRL-C. A GOTO to a line that is not there keeps its number.
LINES = 10 PRINT "A"\r20 GOTO 40\r30 PRINT "C"\r40 GOSUB 60: IF 1 THEN 70\r50 END\r60 RETURN\r70 PRINT "Z": GOTO 50\rRENUMBER 100, 5\rLIST\rRUN\rDELETE 105-110\rLIST\rDELETE 130\rDELETE -100\rLIST\rRENUMBER\rLIST\rRENUMBER 65535\rRENUMBER 1, 0\rDELETE\rDELETE 50-10\rLIST\rAUTO 200, 20\rPRINT 1\rPRINT 2\r\rLIST\rNEW\rAUTO\rREM X\r\003LIST\r5 GOTO 999\rRENUMBER 1000\rLIST\rHALT\r
# sect: the sections of LIST and RENUMBER (issue #221), test/sect.bas
# typed line by line, on a card. The empty lines of LISTO's bit 2, alone
# and with the others, after a jump of 11 and not of 10, and not at the
# start or the end of a range, and LISTO 8, an Illegal quantity. LIST
# of lines marked with 1 to 4 hashtags, and of those that are no marker,
# 5 and more, REM #195:, and a REM that is not first. RENUMBER of them,
# with the jumps forward and back, a target that is no line, a marked
# first line, and breakpoints; again, which changes no number; with N
# and S; and past 65535 only by the rounding, which changes nothing.
# FIND, which shows no empty lines; SAVE, whose file has them, and LOAD
# of it, the same program; and RENUMBER with no program.
# long: the editor's limit of 254 characters. Lines 100 and 1000, each
# 28 times ?1, which LIST writes as PRINT 1, so that line 100 lists with
# 254 characters and line 1000 with 255. Line 100 takes 255 columns, as
# LISTO's bit 0 right-aligns its number, and the blank before it does
# not count. LIST 100, the cursor up to its start, two lines up, and
# right to the end of its text, which it stops at, a DEL, and 2 for the
# last 1: RETURN stores the line, all 254 characters of it. LIST 1000,
# the cursor up into it, and RETURN: a Line too long, which stores
# nothing, as the last LIST shows.
Q28 = ?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1
RT15 = $(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)
RT60 = $(RT15)$(RT15)$(RT15)$(RT15)
LONG = cls\r100 $(Q28)\r1000 $(Q28)\rLIST 100\r$(UP)$(UP)$(RT60)$(RT60)$(RT60)$(RT60)$(RT60)\1772\r$(DN)LIST 1000\r$(UP)$(UP)\r$(DN)LIST\rHALT\r
# move: the cursor keys as vim's (issue #187). CRSR left stops at the
# line's start, where PRINT goes before 34, and CRSR right at the end of
# its text, where 6 goes after PRINT 5; at INPUT, left stops at the
# answer, before its 7. Line 10, 18 times ?1, lists in three rows, 20 is
# short, and 30 a row: from 30's position 39, up to the end of 20's
# text, up to 10's position 39, in its first row, down to 20, and up
# again, where ?2: goes, before the fifth PRINT; RETURN stores it, and
# the cursor goes down three lines, past 30 and READY. LIST 10, up to
# its line, right to position 85, in its second row, and up, to
# the end of LIST 10's text, where - goes: LIST 10-. The cursor key down
# at the screen's last line does nothing, and RETURN makes the next row.
A60 = AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
Q18 = ?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1:?1
RT39 = $(RT15)$(RT15)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)
DN33 = $(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)
MOVE = cls\r34$(LT)$(LT)$(LT)PRINT \rPRINT 5$(LT)$(LT)$(RT15)6\rINPUT A: PRINT A\r7$(LT)$(LT)$(LT)1\rNEW\r10 $(Q18)\r20 REM SHORT\r30 PRINT "$(A60)"\rLIST\r$(UP)$(UP)$(RT39)$(UP)$(UP)$(DN)$(UP)?2:\r$(DN)$(DN)$(DN)LIST 10\r$(UP)$(UP)$(RT60)$(RT15)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(UP)-\r$(DN33)PRINT 2\rHALT\r
# view: the scrollback as vim's buffer (issue #187), after 60 rows of
# PRINT. PRINT 7 typed, Page Up twice, Page Down twice, which goes back
# to the screen with the cursor where it was, and 8: PRINT 78. PRINT 9,
# Page Up, up twice, and 1, which goes back: PRINT 91. PRINT 5, Page
# Up, and RETURN, which goes back too, and takes the line of the screen:
# 5. PRINT 6, up 40 times, 31 lines of the screen and 9 rows into the
# scrollback, and down 40 times, back to the screen's last row, where
# RETURN takes it: 6. Then Page Up 20 times, to the scrollback's first
# row, at the view's top, up, which does nothing, down twice, and right
# 9 times, which stops at the end of the row's text, ROW1. The input
# ends there, and BASIC waits at the step limit: the dump is the
# cursor's state, shown, with the display offset on, its column, 4, its
# row on the display, 2, and the display offset of the scrollback's
# first row.
VIEW = cls\rFOR I = 1 TO 60: PRINT "ROW"; I: NEXT\rPRINT 7\033[5~\033[5~\033[6~\033[6~8\rPRINT 9\033[5~$(UP)$(UP)1\rPRINT 5\033[5~\rPRINT 6$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(UP)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)$(DN)\r\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~\033[5~$(UP)$(DN)$(DN)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)$(RT)
DUMP_view = -d 0xFFFFFF80:3 -d 0xFFFFFF85:1
# redo: the check at entry (issue #118, step 3). A line of two rows
# that the tokenizer refuses at its @ is not stored, and after READY. it
# is shown again with the cursor at the @, as no key waits: the input
# ends there, and BASIC waits for a key until the step limit. The dump
# is the cursor's column and row.
REDO = 10 PRINT 1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1+1 @ 2\r
DUMP_redo = -d 0xFFFFFF81:2
# load: LOAD with lines typed and pasted. The LOAD line ends with CR LF,
# as a terminal may end it, which is no empty line. The first line is typed
# with edits: a DEL that takes back 2, the cursor key ESC [ A, which is
# dropped, so it writes 134 at 41000. The RAM has 0x20000 words, as on the
# MEGA65, which build/ram128k.bin writes to 0xFFFFFF9E, and the ROM has
# the TLS image, so 5C7FF takes a word and 5C800, the TLS area below the
# stack's room, does not. A line
# with TABs for blanks writes 7 at 41002, a line of blanks only is passed
# over, and a second line for 41002 writes 8 over the 7. Six lines are
# skipped: zz, an address in the ROM, one of the monitor's variables, a
# third number, 5C800, and a line of 78 characters, 41003, 65 blanks, and
# 12345678, which is longer than the 76 of a line, so it writes nothing,
# not 123456. Pasted lines after it: one of 100 blanks, which is passed
# over; 5C7FF A and 90 blanks, which writes A over the 9, as the blanks
# after the 76 characters are dropped; and 41001, 70 blanks, 3, and z,
# whose z past the 76 is taken back by a DEL, so it writes 3 at 41001.
# Then build/hello.bin,
# its first 3 lines ended by CR LF and the rest by LF, and CR, an empty
# line, ends the load. A second LOAD is ended by CTRL-C in the middle of
# a line, which writes nothing. sys 0x40000 runs hello, and dump shows
# 41000 to 41003.
BLANKS65  = $(shell printf '%65s' '')
BLANKS70  = $(shell printf '%70s' '')
BLANKS90  = $(shell printf '%90s' '')
BLANKS100 = $(shell printf '%100s' '')
LOAD_HEAD = load\r\n41000 12\177\033[A34\rzz\r100 5\rFFFFF000 1\r41001 5 6\r5C7FF 9\r5C800 1\r\t41002\t7 \r   \r41002 8\r41003$(BLANKS65)12345678\r$(BLANKS100)\r5C7FF A$(BLANKS90)\r41001$(BLANKS70)3z\177\r
LOAD_TAIL = \rload\r41001 7\003sys 0x40000\rdump 0x41000, 4\rdump 0x5C7FF, 1\rhalt\r
# arr: the arrays and HIMEM of stage 3 (issue #114), test/arr.bas typed
# line by line. An array that no DIM made, DIM of one and of two
# dimensions, each element 0, assignments, and the Bad subscripts of an
# index outside, below 0, and of one too many and too few. A second DIM,
# a variable of an array's name, a subscript of 1.5, which is 1, a
# negative size, a size of a variable, LET, INPUT, and GET of an
# element, and INPUT of an element outside, a Bad subscript and no Redo
# from start. A program with an array, which CLR drops and an edit keeps.
# HIMEM, read in expressions and set, which does a CLR, and too low,
# too high, and the arrays that fit below it. The layout of an entry of
# an array, its data, and a variable after it. Last, LOAD of lines above
# HIMEM, which keeps the program, and below, which does NEW, then the
# same in a running program, which goes on, and ends at READY.
# int: the names with % (issue #161), test/int.bas typed line by line.
# A variable with %, beside one of the same name without, rounded toward
# zero, -0.5 to 0, the largest and smallest word, and the Illegal
# quantity of a value past them, and of an overflow; % in a function's
# and a procedure's name, and $ after %, Syntax errors; an array with %
# before DIM; arrays with % of one and of two dimensions, a value
# rounded, -1 from hex, a value past a word, a subscript outside and of
# 1.5, and a second DIM; INPUT, with a value past a word, a Redo from
# start, and then a subscript outside, a Bad subscript after the
# variable before it took its value, GET, FOR with a step of -1.5, and
# RCURSOR into them. A program with % in a function's and a procedure's
# parameters, LOCAL, READ, and three variables of one name, LIST and RUN,
# CLR. Last the layout: an array of doubles and one with %, whose data
# is a word an element.
# spr: the sprites' statements (issue #192), test/spr.bas typed line by
# line, each followed by PEEK or DUMP of the words of the block for video
# that it writes: MOVSPR at the limits of a position, which leaves the
# mode word, SPRITE N, ON with a bitmap and without, which sets bit 8 of
# the mode word, SPRITE N, OFF, which keeps the bitmap, SPRCOLOR,
# SPRDEF with hex digits in both cases and dots, of a string expression
# too, SPRCHAR (issue #265), and SPRITE OFF, which hides all and clears
# bit 8. SPRCHAR writes an A, and a g, a full block, and an X from
# column 2, whose X is dropped, in the color 15, which the dump of the 16
# rows shows; a blank, which erases, an empty string, which writes
# nothing, and CHR$(0); a character in the last column and row of the
# last bitmap; and two of a glyph in the font RAM, shown meanwhile, whose
# even rows and odd bits are left out. Then the
# errors: numbers past their limits, a missing ON, a missing number, a
# string of 31, of 33, and with a G, which leave the row as it was,
# SPRCHAR's numbers past their limits, a number for its string, and a
# sixth argument, and a number for SPRDEF's string; and LIST and RUN of
# a program whose END leaves its sprite shown. No sprites cannot happen
# in niceemu.
# kw: a keyword where a variable's name goes (issue #164), test/kw.bas
# typed line by line: the Syntax error that names it, at the start of a
# statement, in a direct line and in a program, and in FOR, NEXT's
# list, READ, INPUT, DIM, GET, LET, RCURSOR, a DEF's parameters, and
# LOCAL, with AND, PRINT, and TIME$ among them; a number, a +, and an
# item of DATA that does not fit, whose Syntax error names none; and
# one trapped, as error 11, whose line LIST shows as it was typed.
# sfn: the functions of strings of issue #206, test/sfn.bas typed line
# by line: STRING$ of a string of one character and of more, of none,
# and of an empty one, and its errors; UPPER$ and LOWER$ of the letters
# of ISO 8859-1, but x and /, and of an empty string; TRIM$ of blanks,
# TAB, CR, and LF, and of a string of them alone; STR$ with a width and
# decimals, rounded as C's printf, with a carry, ties to even, 0.05 to
# one decimal, above the half in binary, and a number just below, a result
# of 0 with no sign, and E notation past 15 digits, and its errors; LIST
# of them; and a loop under a low HIMEM, whose sweeps come while
# STRING$, UPPER$, and LOWER$ make their blocks.
# swap: the statements of issue #206, test/swap.bas typed line by line,
# with --step-time. += and -= of a number, of an element with % and
# without, whose subscripts are evaluated once, and of a string; their
# errors: -= of a string, a variable with no value, an Overflow, the
# wrong type, and a % that does not fit. SWAP of numbers, of a number
# and a %, which is cut, of strings, and of elements, and its errors;
# a sweep after it, which finds each block's owner, and a loop of SWAP
# and += under a low HIMEM; LIST of them. GETKEY of a string and of a
# number, which take the keys typed ahead, its errors, and its wait, in
# which ON FRAME's handler runs, and CTRL-C breaks, after which CONT
# waits again, until the handler's HALT.
# compile: COMPILE of a function on one line (issue #219, stage 1),
# test/compile.bas typed line by line, with --step-time. Each kind of
# constant, operator, and function, none, one, two, and four parameters,
# one with %, and one with the name of a variable, as its line and then
# compiled; the words that the code takes, that it takes fewer steps,
# and that a second COMPILE takes none; each error, both ways, under a
# TRAP, with the parameter set back; what does not compile, each Can't
# compile, with the function still running as its line; the errors of
# COMPILE, typed; VARS, which lists the compiled functions, after a new
# variable, an edit, RENUMBER, CLR, HIMEM, RUN, and NEW; the words that
# an edit gives back; Out of memory, with the function as it was; and a
# loop of strings under a low HIMEM, whose sweeps leave the code of two
# functions in its place. It is last, as a program that runs that long
# takes only 31 keys typed ahead.
# compile2: COMPILE of functions over lines (stage 2), test/compile2.bas
# typed line by line, with --step-time and --wav, whose samples
# test/wav.py checks. Each statement, every form of IF, and every form of
# DO, as lines and compiled, with the variables that they set; each error
# in the middle of a function, both ways, with its line in the function,
# the variables, and the parameter set back; RESUME and RESUME NEXT; what
# does not compile, with its line; calls from a FN, a FOR, a PROC, an
# argument, and with 12 numbers pending; a LOCAL that has a value only
# while COMPILE runs; ON FRAME's handler, which waits for the function; a
# note that ends while the code runs; and CTRL-C in a loop without end,
# after which CONT is refused, and the parameter is set back.
# compile4: COMPILE of functions whose variables with % are words (issue
# #223), test/compile4.bas typed line by line, with --step-time. Limits,
# steps, sums, and comparisons at the ends of a word, as lines and
# compiled; a FOR whose STEP is a variable with %, above 0, below, and
# 0, read once, and past a word up and down, and one whose STEP has no %
# (issue #241); each error, trapped, with the variables that it leaves, RESUME
# and RESUME NEXT; a LOCAL around the call, and PEEK and POKE, with which
# a function keeps the doubles; the sieve, which must take less than an
# eighth of the steps; and CTRL-C in a loop without end, after which the
# variables have the loop's values, and the parameter its own.
# compile5: COMPILE of procedures of DEF PROC, with LOCAL (issue #231),
# test/compile5.bas typed line by line, with --step-time. ENDPROC in an
# IF, a DO, and a FOR, and LOCAL with and without %, after an assignment
# too, as lines and compiled; an error, trapped, with RESUME and RESUME
# NEXT, which after the code go on at the call, with the parameter and
# the LOCAL set back; calls from a function, a FOR, and an expression,
# which is ENDPROC without PROC; what does not compile, with its line; a
# procedure in fewer than a third of the steps; and CTRL-C in a loop
# without end, after which CONT is refused, and the parameter and the
# LOCAL are set back.
# heap: the room above a pinned block (issue #239), test/heap.bas typed
# line by line. 41 strings of 200 characters, then a channel of TCP
# below them, and the strings assigned again four times; then the
# channel closed, a function compiled below them, and the strings again.
# FRE stays the same after each round, as the sweep moves the new
# strings up past the block, into the room that the old ones left.
# Then a second program (issue #257), which prints how FRE changed and
# the words of the holes, which it finds with PEEK, in four parts. Two
# channels with a string above each, of 200 and of 41 characters, and
# four strings of 48 below them: with the two gone, the sweep moves the
# four into the longer hole, so FRE rises by 200, and 45 words stay in
# holes. A channel above another, with a string below them, that closes
# and listens again takes its room again, once, and five times more with
# a new string each time: FRE changes by 0 and by -50, with no holes. A
# third channel that fits no hole goes below the strings, which the
# sweep moved into the hole first: -191, and no holes. And a third
# channel fits a hole of 245 words only after the sweep moved the string
# above it into a hole higher up: 0, and 14 words in holes.
# wadd: WADD and ROR (issue #224), test/wadd.bas typed line by line, with
# --step-time. Sums past a word, counts of 0, 32, 64, and below 0,
# numbers rounded toward zero, and their errors; PACK and UNPACK$
# (issue #225) of 0 to 5 characters, a position at and past the end,
# the characters 0, 128, and 255, the largest and the smallest word,
# the round trip both ways, and their errors; SHA-256 of "abc", as
# lines and compiled, which must take less than a tenth of the steps;
# and expressions with AND, OR, XOR, NOT, and shifts, whose operands wait
# on the stack, or which go through the FPU, and errors, both ways.
# fixed: the elements of arrays at their place (issue #279),
# test/fixed.bas typed line by line, with --step-time. Constant
# subscripts, a variable plus or minus one, doubles, two dimensions, a
# subscript that changes in its loop, and each error in a loop under a
# TRAP, which reads the variables after it, as lines and compiled, which
# must be the same. Then a name that a typed line makes, which drops the
# code with an array's place and no other, a DIM after the COMPILE, and
# an edit, which drops all.
#
# regs: the variables in registers (issue #279), test/regs.bas typed line
# by line, with --step-time. More variables than registers, what a check
# of a subscript tells before and after the variable changes, and after an
# IF, a LOCAL before a loop, a limit and a step of variables, products of
# products, RDOT, and each error in a loop, with its line and the
# variables after it, as lines and compiled, which must be the same.
#
# ports: PEEK and POKE of the I/O page (issue #279), test/ports.bas typed
# line by line, with --step-time. 0xFFFFFF01 counts its reads, so each
# PEEK must read once, also where a sum passes a word after it; errors,
# PEEK in doubles and in a limit, addresses that are no constant, and the
# loop that plays sound, in less than 30 steps a sample.
#
# page: LIST's pages, test/page.bas typed line by line, with
# --step-time: a page with lines of one and two rows, one of exactly 80
# characters, and an empty line before a section, which goes to the next
# page with its line; the space bar, RETURN, Q, and another key; a list
# that fits, LISTO 0, statements after LIST, and LIST in a program,
# which does not wait.
# joy: JOY (issue #277), test/joy.bas typed line by line, with
# --step-time and the joysticks' switches of test/joy.keys: no switch
# held, each switch of both joysticks, two at once, a program that moves
# with them, lines and compiled, a listing, and the errors.
# mulh: MULH and SAR (issue #279), test/mulh.bas typed line by line, with
# --step-time. Products at the ends of a word, counts of 0, 31, and more,
# numbers rounded toward zero, and their errors; sums inside an
# expression that pass a word and come back, in a subscript and in the
# limit of a FOR too, the sign of the smallest word, shifts by a
# variable, a count below 0, and which error comes first, as lines and
# compiled; and a loop of an MP3 decoder, which must take less than a
# twelfth of the steps, as it does in words alone.
# compile3: COMPILE of FOR, arrays, GOTO, PEEK, POKE, TI, KEY, and RND
# (stage 3, issue #222), test/compile3.bas typed line by line, with
# --step-time. FOR with each sign of the step, a fraction, and a limit
# that it has passed, nested, with NEXT K, J, I, in a DO that EXIT
# leaves, and its variable after it; elements of one and two dimensions,
# with and without %, also after a typed line's new variable moved them;
# GOTO, THEN N, ELSE N, and IF X GOTO N, back, on, out of loops, to the
# NEXT of the loop around, and into an IF, and a variable that a GOTO
# passes over; RND from a seed; each error, both ways, with its line;
# what does not compile, with its line; the sieve, which must take less
# than a third of the steps; no room for the code, and for the table of
# the lines; and CTRL-C in a FOR and in a GOTO without end.
# listo: LIST's indent and colors (issue #174), test/listo.bas typed line
# by line. LISTO 1, 2, 0, and 3, and 4, -1, and none, its errors; a
# program with FOR, NEXT J, I, a block IF with ELSE, DO, LOOP, a FOR
# with two NEXTs, PROCs, one with an ENDPROC after an IF on its line,
# which closes no level, and FNs on one line and over lines, listed
# whole and from lines in the middle, and run; and a program that reads
# with PEEK the colors that LIST, DUMP, DIS, and HELP left on the
# screen: of a line number, REM, a keyword, a name, a number, a string,
# and the text after it, also with BACKGROUND 14, light blue as the
# names, which are then in the color of FOREGROUND, and with LISTO 1,
# and of LEN, HEX$, and SIN, which are keywords, not names.
# usr: USR (issue #179), test/usr.bas typed line by line, with the
# routines of test/usr.nasm at 0x50000, above its HIMEM. Two words and
# their sum, with the words not given 0, and rounded toward zero; a
# routine on all 16 values of the FPU's stack in an expression whose
# numbers pend, also with a USR in its argument; -1 and the least word;
# a routine that writes over the registers, the SR, and the FPU's stack
# and flags, after which the expression, PRINT, and a FOR loop go on;
# the cursor that CURSOR OFF hid, which USR leaves hidden. Then the
# errors: No program at a word of 0, an argument that is no word, five,
# a string, and USR with no parentheses. A program that sums 100 calls,
# which print nothing, with USR in a DEF FN, and No program, which its
# TRAP takes as error 114; its LIST, and ERR$(114).
# INPUT's answer 12   AB keeps its blanks, which BASIC's line drops.
# str: the strings of stage 5 (issue #116), test/str.bas typed line by
# line, with --step-time, so that TIME$ is the same in each run. String
# variables, +, and each function, with the edges of their arguments:
# a part of 0 characters, past the end, VAL of a text with no number, of
# hex, and with a blank after its sign, and INSTR of an empty string.
# The comparisons, alone and in IF with AND, NOT of one, and one in ( )
# as a number. A string in ( ) at the start of an expression is a
# number's (, so a Type mismatch. The Type mismatches of a number where
# a string goes and of a string where a number goes, the Undefined
# variable of a string never assigned, the Illegal quantities of the
# functions, and String too long past 255 characters. Arrays of strings,
# empty after DIM. IP with a string expression and with a variable,
# IP$ and MAC$ (issue #265), with their lengths, a MAC address written
# and read back, which is more than the one after reset, IP$ of no
# address, 0.0.0.0, each as a variable, a Syntax error that names the
# keyword, and as a number, a Type mismatch, and a program's line with
# both, which LIST shows with blanks around its +.
# TIME$ set and read, and set to no time, GET of a key, and an edit,
# which keeps a string, and CLR, which drops it. READ of numbers and
# strings from DATA, with a quoted comma, blanks around the items, a
# colon after a DATA, and empty items; RESTORE of a line and of the
# first; a string read into a number, and one in quotes, a Syntax
# error; Out of data; and LIST of each new token. INPUT of strings,
# with blanks around them, one in quotes with a comma, and text after a
# quote and a number in quotes, which are Redo from start. Last, a
# program that fills a heap made small by HIMEM again and again, so
# that the sweep runs, with an array of strings, and with strings that
# grow to 201 characters, joined with parts of themselves.
# struct: the structure of stage 8 that is written (issue #119),
# test/struct.bas typed line by line. DEF FN with a parameter, with none,
# with two, of a string, and one that calls others, one of them defined
# after it, the parameters set again after the call and the other
# variables kept, functions in the arguments of others, in IF, and with
# the operators of strings. ON ... GOTO with each line, 0, and past the
# list, and in a subroutine; ON ... GOSUB, back after the statement; a
# number with a fraction, rounded toward zero; and ON after THEN. Then
# the errors: an Undefined function, too many and too few arguments, a
# string for a number, a string's function where a number goes and a
# number where a string goes, an assignment to a function, ON below 0,
# ON with no line, with a variable for a line, without GOTO, and of a
# line that is not; a comma that is no ON's list, which keeps its
# numbers; DEF without FN; and DEFs that are not right: a string's
# parameter with no argument, a function that calls itself with no end, a number for a
# string, no expression, and a statement after one, of which the line's
# second statement does not run. CLR and an edit, after which a call
# finds its DEF again, LIST of the tokens, and RENUMBER of ON's lists.
# Then DO and LOOP with WHILE and UNTIL at either end, on one line and
# over lines, nested, with FOR inside, EXIT, a GOTO back to a DO, and a
# RETURN out of one; block IFs nested, with and without ELSE, after a
# number like THEN's token; their errors, LIST, and RENUMBER.
# proc: PROC, FN over lines, and LOCAL (issue #119), test/proc.bas typed
# line by line. A PROC with a number's and a string's parameter and
# LOCALs, the program's variables of their names kept; FNs over lines
# that call themselves, with LOCALs and a FOR loop, and one on one line
# with IF and ELSE; FNs in expressions with numbers and strings that
# pend; a PROC that calls itself, ENDPROC in IF, and a GOSUB in a PROC;
# strings that frames keep over sweeps of a heap that HIMEM makes small.
# Then the errors: ENDPROC, =, and LOCAL with no PROC or FN, an
# Undefined procedure and function, too few arguments, and a string for
# a number; a FN with no =, after which CONT cannot go on; ENDPROC in a
# GOSUB of a PROC, and = in a PROC; a PROC and a GOSUB in a FN, and = in
# its GOSUB; and a FN that calls itself 30 deep, and 31.
# mach: the machine of stage 10 (issue #121), test/mach.bas typed line
# by line, with --step-time, so that TI counts a microsecond a step. TI,
# which grows; FOREGROUND and BACKGROUND by BASIC 65's numbers and by red,
# green, and blue, which PEEK reads in the screen's word of a character;
# CURSOR to a column of the row, past the last column and the last row,
# which stop there; and the state of the cursor that CURSOR ON and OFF and
# a style write, which READY. shows and blinks again. RCURSOR, which makes
# its variables in a direct line, to an array's elements too. Then the
# errors: CURSOR with no place, a negative column and row, a style past
# 3, ON without its comma, and no row; colors past 15, below 0, two
# numbers, a string, and none; RCURSOR with one variable and a string's;
# SLEEP below 0, with none, and two; KEY (issue #191), which is 0 for
# each key, as niceemu holds none here, beside the signature, and its
# Illegal quantity past 255 and below 0; and OFF, TI, and KEY, which are
# no variables. LIST of the tokens. A program of SLEEP 100, which the CTRL-C
# of MACH_TAIL breaks, and CONT goes on after it. Last a program of
# SLEEPs, timed with TI, of 0, -0, and fractions, whose run takes the
# line after it into the ring of the keys typed ahead, so that it is
# short; it shows the cursor, which the program hid, again.
MACH_TAIL = \003CONT\rNEW\r10 A = TI: SLEEP 0.25: B = TI: PRINT B - A >= 250000, B - A < 251000\r20 A = TI: SLEEP 0: SLEEP -0: B = TI: PRINT B - A < 1000\r30 A = TI: SLEEP 1.5: B = TI: PRINT B - A >= 1.5E6, B - A < 1501000\r40 CURSOR OFF: SLEEP 0.01: PRINT PEEK(-128)\rRUN\r? PEEK(-128)\rHALT\r
# char: CHAR, SCRCHR, and SCRCOL (issue #196), test/char.bas typed line
# by line after a CLS. CHAR of a string with CHR$(0) and CHR$(13), which
# leaves the cursor where it was, in the colors of scr_color; CHAR past
# column 79, which drops the rest, and before column 0, which drops the
# start, with colors F and B; rows past the screen, which write nothing;
# the colors of FOREGROUND and BACKGROUND by red, green, and blue; CHAR
# on the last row up to column 79, which does not scroll. Then the
# errors: SCRCHR and SCRCOL off the screen, colors past 15 and below 0,
# a number for A$, a string for C, none, and SCRCHR as a variable; and
# LIST of the tokens.
# window: WINDOW (issue #227), test/window.bas typed line by line. The
# errors of the corners and of the arguments first; then a program that
# prints past the window's right edge and its last row, with commas,
# TAB, SPC, CHR$(9), and CHR$(8), outside it after CURSOR and INPUT, CLS of a
# window in a color, WINDOW alone, and STOP, after which CONT has no
# window. The screen at the end is compared too.
# dbg: the debugger's TRACE and STEP (issue #200), test/dbg.bas typed
# line by line, with --step-time, for ON FRAME. TRACE ON over FOR,
# GOSUB, and STOP, with CONT; STEP after STOP at a line's end, into a
# GOSUB, up to an error, and Can't continue after it, and after an
# edit; STEP in a line after PRINT, TRACE alone, with a number, as a
# variable, and STEP in a program; TRACE with STEP, whose [N] comes as
# the line's first statement runs; the mark of the statement that runs
# next, read with PEEK on the screen, reversed in LIST's colors, and
# with LISTO 1 in the user's, and at the screen's last row, up to the
# line's end and over a wrap, where the cells after it are not
# reversed; a PROC, which STEP goes into, a FN over
# lines, which it passes over, and a TRAP's handler, which it goes
# into, traced and stepped; and STOP in a FN over lines, which shows no
# line, as CONT cannot go on. VARS (stage 2): with no variables, in a
# program and after its stop, with each kind, a name never assigned and
# a function's parameter left out, and a long string cut; its colors,
# read with PEEK, with LISTO 3 and LISTO 1; VARS 1, and VARS after CLR.
# WHERE (stage 3): with no frames, in a program and in a FN over lines,
# after an error there, with the PROC's variables, RETURN and CONT after
# it, after a typed error, with a typed FOR, WHERE 1, after CLR and an
# edit, in a TRAP's handler, and in ON FRAME's handler. The frames of a
# typed line: RETURN and NEXT after a typed line that took its place, or
# that the tokenizer did not end, which end at READY., RETURN after a
# short one, which goes on in it, and a typed PROC and a typed LOOP of
# the program's DO, whose EXIT finds the program's LOOP, and whose
# ENDPROC ends at READY. An error in a PROC that a typed line called, 40
# times with no Out of memory: its frames kept for WHERE and VARS, and
# dropped by the next line, with the LOCALs set back, or gone on with by
# ENDPROC (issue #236). BREAK (stage 4):
# set, again, listed, and removed, Undefined line, a 9th, CONT and STEP
# from its stop, in a PROC and in a FN over lines, with TRACE, after
# RENUMBER and an edit, with no number, in a program, after NEW, and of
# a deleted line, which RENUMBER removes.
# Then DBG_TAIL: a loop that the break key of
# DBG_TAIL breaks, STEP after it, and a program whose ON FRAME handler
# runs between its steps unseen, short, as the keys typed after a
# program that runs go into the ring of the keys typed ahead.
DBG_TAIL = NEW\r5 I = 0: J = 0\r10 I = I + 1: J = J + 1: GOTO 10\rRUN\r\003STEP\rSTEP\rSTEP\rPRINT I - J < 2\rNEW\r10 N = 0: ON FRAME GOSUB 100: STOP\r20 A = 1: B = 2: C = 3: D = 4: E = 5\r30 STOP: END\r100 N = N + 1: RETURN\rRUN\rSTEP\rSTEP\rSTEP\rSTEP\rSTEP\rSTEP\rCONT\rPRINT N > 1\rHALT\r
# prof: PROFILE (issue #229), test/prof.bas typed line by line, with
# --step-time, so that the times are the same in each run. PROFILE with
# no counts and its Syntax errors; PROFILE ON before RUN, with a FN on
# one line, a FN over lines, a PROC, and a GOTO, as routines and lines;
# the counts kept by PROFILE OFF and cleared by PROFILE ON; the bits of
# V_DBG and V_DON; no counts after an edit; PROFILE ON and OFF in a
# program, the counts after CLR, and ON FRAME's handler; a line cut to
# the row; TRACE with PROFILE; and no time counted from STOP to CONT.
# Its runs are short, as the keys typed after a program that runs go
# into the ring of the keys typed ahead.
# find: FIND and CHANGE (issue #162), test/find.bas typed line by line,
# with the answers to CHANGE's questions as keys on a line, after which
# its CR is an empty line. FIND with no program; by keyword in either
# case, in a REM and a DATA, and in a string, with the delimiter " too,
# exactly; with another delimiter, of a quote; a constant in hex; with
# each form of the range; with no match; and its Syntax errors, and
# CHANGE's. The reversed matches, read with PEEK on the screen, in
# LIST's colors, over a colon, and with LISTO 1 in the user's, and LIST
# after it plain, and a match at a line's end in the screen's last row,
# with the row after it not reversed. CHANGE answered Y, N, another key,
# and *; a line that
# changes into another keyword, a hex constant, an error at its entry,
# which ends CHANGE with the lines before it changed, and a line emptied,
# which is deleted. FIND in a program, which goes on, and CHANGE there,
# which changes its own line and ends at READY., with no CONT. A line
# that grows to 254 characters and one past it, Line too long; one that
# LIST shows longer than FIND's buffer, found but Line too long for
# CHANGE. Then FIND_TAIL: the break key typed after CHANGE.
FIND_TAIL = CHANGE /X/ TO /Y/\r\003LIST\rHALT\r
# getarr: GET# into the elements of an array with % (issue #279),
# test/getarr.bas typed line by line, on a card. A whole file at once, in
# pieces across the channel's buffer after a BGET, and at its end; SEEK#
# before it, no bytes, the elements around those read, two dimensions, a
# count with no %, both channels, an empty file, and each error, after
# which the next byte is the same.
#
# pack: the text of REM and DATA packed four characters a word (issue
# #209), test/pack.bas typed line by line, on a card. Texts of 0 to 5
# characters, at a word's boundary and past it, their LIST and their
# words, read with PEEK; READ of items in quotes with commas and colons,
# of a last item that ends at a word's boundary, of an empty DATA, and
# after RESTORE; FIND in the text of REM and DATA, with the delimiter "
# too, CHANGE there, and FIND in a program, whose text stays one
# character a word; SAVE and LOAD of the program; and a REM and a DATA
# of 254 characters, the editor's longest line, which were a Line too
# long before. Then PACK_TAIL: a DATA with characters above 0x7F.
PACK_TAIL = 4 DATA \351\377z\rRESTORE 4: READ Q$$: PRINT ASC(Q$$); ASC(MID$$(Q$$, 2)); LEN(Q$$)\rLIST 4\rHALT\r
# graphic: GRAPHIC, DOT, RDOT, and PALETTE (issue #204), test/graphic.bas
# typed line by line. Each mode with a pixel set and read back, and the
# text at READY.; GRAPHIC 2, CLR with BASIC 65's colors in the palette,
# and CLR's PIC_WORDS words; the high-resolution mode (issue #255), on
# its last row too, and CLR's HIRES_WORDS words; DOT off the picture,
# which writes nothing;
# the sprites' bit kept, and with it bit 9, the attributes of the text;
# PALETTE in the text; GRAPHIC 0, which clears the text only after a
# picture or with CLR. Then the errors: modes, colors, and places out of
# range, DOT and RDOT in the text, too few numbers, and DOT as a
# variable; and a program that stops in the chunky mode, whose rows past
# the text's survive, CONT in it, END in the bitmap mode, CONT again, an
# error, and LIST of the tokens; a picture of the high-resolution mode,
# whose words are the monitor's history's too: 40 rows that scroll and a
# CLS while it shows, after which the first word of each row of the
# history and the mark's word hold the picture's pixels alone, and a
# stop, CONT, GRAPHIC 0, and GRAPHIC 3 again, which keep the pixels of
# the mark's word; a stop and CONT with bit 9 set, which
# both keep; an error that TRAP takes, whose handler keeps the picture;
# and CTRL-C in a picture, after which the text shows Break at its top.
# font: FONT and CHARDEF (issue #270), test/font.bas typed line by line.
# FONT CLR, whose copy is read back at 26 words, with the font left as
# it was; FONT ON, which stays at READY., and FONT OFF; CHARDEF of a
# glyph's first and last rows, of three rows, of the font's last, and of
# all 32. Then the errors, after which a dump shows that no row was
# written: a code, a row, and a value past their limits, in a later N
# too, a row past 31, an N that is a string, and Syntax errors of both;
# and an error, after which the character ROM is shown. A program that
# stops with the font RAM shown, with the ROM, and in the chunky mode:
# the ROM at each READY., and CONT, after END and a FONT ON typed too,
# with the font of the stop; an error that TRAP takes, which keeps the
# font, and one that ends the program; STEP; programs that run past
# their last line, into a NEW, and into a CHANGE, which typed leaves the
# font of a FONT ON typed; and FONT_TAIL: CTRL-C in a loop.
FONT_TAIL = \003PRINT HEX$$(PEEK(0xFFFFFF86))\rHALT\r
# frame: ON FRAME GOSUB and FRAME (issue #193), test/frame.bas typed
# line by line, with --step-time, so that FRAME counts once in 16667
# steps. FRAME, which counts; a handler that counts the frames, ON FRAME
# OFF, after which it counts no more, SLEEP, in which it runs, and the
# program's GOSUB, which RETURN still finds past it. The keys typed
# during the RUN must fit the ring of 31, so it waits for few frames; a direct SLEEP, in
# which it does not run. A handler slower than a frame, which runs once
# a frame at most and misses frames. STOP, CONT, and GOTO after END. An
# error in the handler, which TRAP takes, with EL its line, and one that
# no TRAP takes, after which there is no handler; a handler's line that
# is not there; ON X with FRAME in X; ON FRAME GOSUB in direct mode,
# which makes none. Then the errors: ON FRAME with no line, OFF with
# more, and nothing; and FRAME, which is no variable and takes no ( ).
# Then FRAMELINE (issue #228): the counts of a slow line and of the one
# after it, -1 outside the handler, a sign after it, in SLEEP from a PROC
# and a FOR of the handler, typed at a STOP in the handler, and after
# CONT and CLR; and FRAMELINE, which is no variable.
# snd: the sound of issue #178, SND_HEAD and then test/snd.bas typed
# line by line, with --step-time and --wav, whose samples test/wav.py
# shows as an envelope of 50 ms windows from the first sound: each
# window's peak and its frequency. SND_HEAD: a program's held note that
# the break key ends at once. Then OPM, VOL, and SOUND with arguments
# outside, too few, too many, and a string, and ERR$(115); a held note
# that an error ends, one that NEW ends, and one that RUN ends, each at
# once, with no release. A program: a note of 0.1 seconds whose end the
# tick at the statements of a loop gives; a held note of 1000 Hz at VOL
# 15, 7, 0, and 15, released by SOUND 1, 0; two held notes, which SOUND
# alone releases; the lowest and the highest notes, whose ends SLEEP's
# polls give; a note of OPM's writes alone, on the voice that channel 0
# has; and a note after which END goes back to READY., which plays on.
# LIST of the tokens. The program's SLEEPs take the last line into the
# ring of the keys typed ahead: a note of 0.2 seconds, whose end the
# tick in the wait for a key gives, as the input has ended, so BASIC
# waits until the step limit.
SND_HEAD = 10 SOUND 7, 880, 0\r20 GOTO 20\rRUN\r\003NEW\r
# inst: the instruments of issue #178, test/inst.bas typed line by line,
# with --step-time and --wav, as snd. ENVELOPE, INSTRUMENT, and SOUND's
# instrument with numbers outside, too few, too many, and an array that
# no DIM made, too small, of two dimensions, of strings, and with no ()
# or an element, and a fraction, taken toward zero as POKE takes it; an
# ENVELOPE's voice, which NEW sets back to the plain tone. A program:
# INSTRUMENT of an array with % of each field's largest value, and two
# ENVELOPEs, the second with CON and FB, whose voices it prints; a note
# of each of the instruments 0 to 9; one of an instrument from DATA; a
# note of 12, then 12 with a slow attack, which the ENVELOPE between
# them gives, and the plain tone, on the same channel, so each loads its
# voice. LIST of the tokens, with P(). Then HALT, which the SLEEPs take
# into the ring of the keys typed ahead.
# play: the music of issue #178, test/play.bas typed line by line, with
# --step-time and --wav, as snd. PLAY, TEMPO, and RPLAY with a letter
# that is no command, numbers outside, a note outside the 8 octaves, a
# length too long, no digits, a number, a ninth string, and the wrong
# arguments. A program: two voices, of which the first waits at an M
# for the second, in either case, timed; one voice of each U, X, a
# dotted length, a sharp, a flat, and a rest, timed; PLAY alone, which
# ends the music; a SOUND on a voice's channel, which ends its music; an
# M that waits for a voice that SOUND alone ends; 200 notes, more than a
# queue holds, so PLAY waits, timed; and the lowest and the highest
# notes; and a U, which a SOUND on its channel sets back to 15. LIST of
# the tokens. Then HALT, which the SLEEPs take into the ring of the keys
# typed ahead.
# loop: the loops, the counts, and the effects of issue #195,
# test/loop.bas typed line by line, with --step-time and --wav, as play.
# An L with no note or rest before it, a second L right after one, a T
# past 19, and a SOUND of instrument 20. A program: RPLAY's counts of
# the notes and rests to play, the one that sounds among them; a loop,
# which goes on until music after it ends it at the end of its pass,
# timed; two voices that loop together at an M; PLAY alone, and a
# SOUND, which end loops; the effects 16 to 19 on four channels, and 18,
# the noise, on channel 7, and through PLAY's T there, before an
# instrument that turns the noise off. A loop of 126 notes, which fills
# the voice's queue with its L, and goes on; loops of 127 and of 200
# notes, which the queue cannot hold, each an Illegal quantity,
# trapped, whose notes play once; and a loop after them. LIST of the
# tokens. It takes more than MAX_STEPS.
# sample: the sample player of issue #178, test/sample.bas typed line
# by line, with --step-time and --pcm-wav, whose samples test/wav.py
# shows as snd's. SAMPLE and RSAMPLE with too few and too many
# arguments, numbers outside, a string, and 0 words; RSAMPLE in an
# expression. A program: 4000 words of four 8-bit samples, a square of
# 1000 Hz longer than the FIFO, which the tick feeds, timed, with no
# underrun until its end; a square of two 16-bit samples a word, and
# one of a stereo sample a word; SAMPLE alone, which stops the player;
# a SAMPLE that replaces another; and one that plays on after END,
# which RUN stops. The No sample player of a board with the synthesizer
# alone, the Nexys4DDR, niceemu cannot show.
# wav: the WAV files of issue #178, test/wav.bas typed line by line, on
# a copy of super.img with the files of test/wav_card.py, with
# --step-time and --pcm-wav, as sample. SAMPLE of a file that is not
# there, that is no WAV file, of a rate below 1000, of floats, of 24
# bits, and with no data, of a slot that no board has, and with a
# string for the slot. A program: 8-bit mono longer than the FIFO, with
# the name alone, timed, with no underrun until its end; 8-bit stereo,
# 16-bit mono in lower case in slot 0, and 16-bit stereo after a LIST
# chunk, with DIR while it plays; 8-bit mono whose fmt chunk has an odd
# size, and so a pad byte; a file shorter than its data chunk
# says; SAMPLE alone, which closes the file; SAMPLEs that replace one
# another, so that a leak of the 2 handles would fail; a Bad WAV file
# that TRAP takes; and a file that plays on after END, which RUN closes.
# snd_none: the No sound of OPM, SOUND, VOL, ENVELOPE, PLAY, TEMPO, and
# SAMPLE with niceemu --no-sound, typed and in a program, whose TRAP
# takes it as error 115.
SND_NONE = OPM 1, 2\rSOUND\rVOL 1\rENVELOPE 10, 1, 2, 3, 4\rPLAY\rTEMPO 9\rSAMPLE\r10 TRAP 100\r20 SOUND 0, 440, 1\r30 VOL 5: PRINT "ON"\r40 END\r100 PRINT ER, EL, ERR$$(ER): RESUME NEXT\rRUN\rHALT\r
# trap: the errors in a program of stage 9 (issue #120), test/trap.bas
# typed line by line. ER, EL, and ERR$ before any error; then a program
# with a TRAP that makes each error that a program can come to once, and
# whose handler prints ER, EL, and ERR$(ER), and goes on with RESUME NEXT:
# after a statement after THEN, the statement after it, and after a
# block IF and DO, those after them; a GOSUB to a line that is not, whose
# frame goes; an error in a FOR loop, which goes on; one in a FN over
# lines, after which the statement after the call runs, its parameter
# set again; and one in a PROC, which goes on in it. RESUME after the
# handler fixed the cause, RESUME N, ERR$ of 0 to 113, an error in the
# handler, which stops the program, and TRAP alone, after which an error
# stops it too. RENUMBER and LIST of TRAP's and RESUME's lines, ER, EL,
# and ERR$. The failures of issue #158, with no card and no IP address:
# DS and DS$ before any, then a program whose TRAP takes a BSAVE and a
# SAVE with no card, a SAVE and a DIR to a TFTP server with no IP
# address, a server that is not, an offset of NTP that is not, and a slot
# that is not, and whose handler prints ER, EL, DS, ERR$(ER), and DS$;
# the dump of its lines, which shows the 0 after each string, and that
# the .BIN that BSAVE adds to a name without a dot leaves the tokens
# after it; a failure with no TRAP, which stops the program with DS$ and
# the line; and LOAD of a program's text, which a TRAP does not take,
# and which keeps the program. A program whose TRAP takes the Bad
# subscript of INPUT's element, which is no Redo from start, and whose
# handler's RESUME to a line that is not there stops it, with ER and EL
# of that RESUME. A handler that goes on with GOTO and traps again with
# TRAP; and the break key, which a TRAP does not take, and CONT after
# it.
TRAP_TAIL = \003? ER, EL\rCONT\r\003HALT\r
# load_emu: LOAD where 0xFFFFFF9E reads 0, as in niceemu, so a program's RAM
# goes up to the screen: 50000 and FFFEFFFF take words, and FFFF0000 does
# not.
LOAD_EMU = load\r50000 7\rFFFEFFFF 8\rFFFF0000 1\r\rdump 0x50000, 1\rhalt\r
# load_64k: LOAD with 0x10000 words of RAM, as on the Nexys4DDR, which
# build/ram64k.bin writes to 0xFFFFFF9E, where the program is from
# 0x40000, as on every board (issue #238): 4DBFF and 40000 take a word,
# and 3FFFF, below the RAM's first word, 4DC00 and 4FFFF, from the
# stack's room to the variables, and 50000, the RAM's first word again,
# do not. The load wrote below HIMEM, so it ends with NEW. Then a load
# above a lower HIMEM keeps the program, and one at 40000, a .bin
# program's place, does not. HIMEM reads its default and what was set,
# and one below the program is Out of memory.
LOAD_64K = ? HIMEM\r10 PRINT 1\rdump 0x40000, 4\rload\r3FFFF 9\r4DBFF 1\r4DC00 2\r4FFFF 3\r40000 4\r50000 5\r\rlist\rdump 0x4DBFF, 2\rdump 0x4FFFF, 2\rhimem = 0x4B000\r10 PRINT 1\rload\r4B000 8\r\rlist\rload\r40000 9\r\rlist\r? himem\rhimem = 0x3C000\rhalt\r
# The tests of BASIC's memory run a second time on a board with 64K words
# of RAM, as NAME_64k, whose program is at 0x40000 too, and whose HIMEM
# is lower. NAME_64k compares only the lines of the output that differ
# from NAME.expected, with test/NAME_64k.expected. niceemu's memory does
# not repeat, so it is make hwtest that loads a .bin file at 0x40000
# over a program there.
TESTS_64K = arr prog str int trap proc pack swap sfn compile
# time: with --step-time, so the clock starts at 0, not set, and counts a
# microsecond a step, and a copy of super.img in slot 0, each date and
# time in quotes. time shows that
# it is not set, and save writes old.bin with the fixed date. time sets
# 2026-11-11 14:30:01, which time shows, and save writes new.bin with it,
# at 14:30:00 and 100 hundredths. Fifteen times are rejected: 2023-02-29
# and 2100-02-29, as those years have no leap day, 1969 and 2106, before
# and after the years time sets, month 13, November 31, hour 24, minute
# 60, second 60, a year of two digits, a month and a day of one digit, no
# time, a word after it, an hour of three digits, and a time of one
# digit each; timex and ti are no statements. Then the edges that are
# taken: 2000-02-29, 2100-03-01, 2104-02-29, the second past 2^31, and
# the last of 2105. A date and a time with blanks around them in the
# quotes is taken; month 0, day 0, a letter for a digit, and the wrong
# separators are not, and time shows the clock that they left alone. Then
# 2024-02-29, the last day of 2024, a leap year, 2100-02-28, the last of
# 2099, and an empty string, which shows the clock. Last the first of
# 1970, in upper case with blanks, whose year FAT cannot hold, so save
# writes y1970.bin with the fixed date.
TIME = time\rload\r40000 1\r\rbsave "old.bin", 0x40000, 1\rtime "2026-11-11 14:30:01"\rtime\rbsave "new.bin", 0x40000, 1\rtime "2023-02-29 00:00:00"\rtime "2100-02-29 00:00:00"\rtime "1969-12-31 23:59:59"\rtime "2106-01-01 00:00:00"\rtime "2026-13-01 00:00:00"\rtime "2026-11-31 00:00:00"\rtime "2026-11-11 24:00:00"\rtime "2026-11-11 23:60:00"\rtime "2026-11-11 23:59:60"\rtime "26-11-11 00:00:00"\rtime "2026-1-1 00:00:00"\rtime "2026-11-11"\rtime "2026-11-11 01:02:03 x"\rtime "2026-11-11 001:02:03"\rtime "2026-11-11 1:2:3"\rtimex\rti\rtime "2000-02-29 00:00:00"\rtime "2100-03-01 00:00:00"\rtime "2104-02-29 12:00:00"\rtime "2038-01-19 03:14:08"\rtime "2105-12-31 23:59:59"\rtime "  2026-11-11 14:30:01  "\rtime "2026-00-10 00:00:00"\rtime "2026-11-00 00:00:00"\rtime "2O26-11-11 00:00:00"\rtime "2026/11/11 00:00:00"\rtime "2026-11-11T00:00:00"\rtime "2026-11-11 00.00.00"\rtime\rtime "2024-02-29 00:00:00"\rtime "2024-12-31 23:59:59"\rtime "2100-02-28 23:59:59"\rtime "2099-12-31 23:59:59"\rtime ""\rTIME  "1970-01-01 00:00:00" \rbsave "y1970.bin", 0x40000, 1\rhalt\r
# The words of each test that are dumped with the screen: for cmds the
# variables, the cursor's registers, and the IP and MAC addresses
DUMP_cmds    = -d 0xFFFFF000:4 -d 0xFFFFE800:2 -d 0xFFFFFF80:6 -d 0xFFFFFF9F:1 -d 0xFFFFFFB0:3
DUMP_basic   = -d 0xFFFFF000:4 -d 0xFFFFE800:2 -d 0xFFFFFFB0:1
DUMP_expr    = -d 0x40000:16 -d 0xFFFFED51:1
DUMP_load    = -d 0xFFFFF000:4 -d 0xFFFFF005:6 -d 0xFFFFE800:5
DUMP_load_emu = -d 0xFFFFE816:1 -d 0xFFFEFFFF:1
DUMP_load_64k = -d 0xFFFFE816:1
# The steps that a test may take, and the data and dbg tests, which are
# longer
MAX_STEPS = 10000000
MAX_STEPS_LONG = 20000000
# The header of the tests' image, as basic_rom.py check shows it, but for
# its length, which changes with the code
HEADER_TEST = version 9.9.0+0, layout 5, 80 entries, [0-9]* words, RAM 4096 words, flags 3, the compiler [0-9]* words

# The benchmarks (doc/BASIC.md, "Tests"): Rugg/Feldman 1 to 7 and the
# sieve, as they are written, and since stage 6 Rugg/Feldman 8. make bench prints their steps in niceemu
# as the rows of the table in doc/BASIC.md.
BENCH = bench/bm1.bas bench/bm2.bas bench/bm3.bas bench/bm4.bas bench/bm5.bas \
        bench/bm6.bas bench/bm7.bas bench/bm8.bas bench/sieve.bas bench/str.bas

bench: $(ROM_TEST)
	@$(PYTHON) test/bench.py --table $(EMU) $(ROM_TEST) $(BENCH)

# The soak test of TCP's channels whose lifetimes overlap, test/tcpsoak.py
# (issue #244): CONNS connections against tools/lib/tcppeer.py, with the
# seed SEED. It takes about half a minute, with the host's times, so make
# test does not run it; make tcpsoak and tools/release.py do.
CONNS ?= 2000
SEED  ?= 1
tcpsoak: $(ROM_TEST)
	@$(PYTHON) test/tcpsoak.py $(EMU) $(ROM_TEST) $(CONNS) $(SEED)

# The ECMA-55 conformance suite, NBS SP 500-70 (doc/BASIC.md, "Tests"):
# bas55 2.0's 208 programs, fetched into $(BUILD)/ecma55 the first time,
# each typed and run, and its outcome compared with test/ecma55.expected.
# It needs the network once, so make test does not run it.
ecma55: $(ROM_TEST)
	@$(PYTHON) test/ecma55.py $(EMU) $(ROM_TEST) $(BUILD)/ecma55 test/ecma55.expected \
	  $(BUILD)/ecma55.out

# Each test runs the ROM with its input, and compares the console output,
# the dumps, and the screen with test/NAME.expected. The Halted line and
# the registers are left out, as the steps and the registers change with
# the code, and so are those of a stop at the step limit, of which its
# words stay, but for U, bits 23-0 of R14, which must be 0.
# test/dis.py
# checks the rows of DIS against nicedis.py and niceasm first,
# test/disfile.py those of DIS "NAME", a file of a card (issue #273),
# test/dirfail.py the error of a read that fails in DIR's first pass
# alone, on niceemu --link,
# test/ntp.py NTP, with DHCP and DNS before it, test/web.py HTTP$ and
# URL$, test/udp.py UDP's statements, test/tcp.py TCP's, and
# test/tcprace.py the race of #243, on niceemu --link, and
# test/tcpstates.py the states that tools/tcptest.py does not reach,
# against tools/lib/tcppeer.py,
# and test/tftp.py TFTP's
# LOAD and DIR, and test/bench.py runs the benchmarks of bench/ and
# checks their output. time writes to a copy of super.img, and runs with
# --step-time, so that the dates it writes are fixed; its output has what
# the card holds that the image did not (fat_tool.py diff, the dates
# masked) and the order of its sector writes, from a second run with -t
# (fat_tool.py order).
#
# Each test is a target of its own, test-NAME, whose files in build/ and
# cards no other test writes, so that they run side by side. make test
# runs them all, also after one that fails (-k), and prints the lines of
# each together (-O).
SCRIPT_TESTS = header dis disfile dirfail numbers functions compiled bench ntp tftp web udp tcp tcprace tcpstates
BASIC_TESTS  = cmds basic expr funcs prog keys edit long move view redo \
               lines arr str struct proc mach frame snd inst play loop \
               sample wav snd_none trap int kw sfn swap spr char window graphic font dbg \
               find pack getarr listo sect usr load load_emu load_64k time files prof \
               dir data cd enter type compile compile2 compile3 compile4 compile5 wadd mulh joy page fixed regs ports heap
TESTS        = $(SCRIPT_TESTS) $(BASIC_TESTS) $(TESTS_64K:%=%_64k)

test:
	@$(MAKE) -k -Otarget --no-print-directory fmt $(TESTS:%=test-%)

.PHONY: $(TESTS:%=test-%)
$(TESTS:%=test-%): check-folder $(ROM_TEST)

check-folder:
	@test '$(FOLDER_UC)' = NICE || { echo "make test needs FOLDER=NICE, not $(FOLDER)"; exit 1; }

test-header:
	@$(BAS_ROM) check $(BUILD)/basic_image_test.bin > $(BUILD)/header.out
	@if grep -qx '$(BUILD)/basic_image_test.bin: $(HEADER_TEST)' $(BUILD)/header.out; \
	then echo "PASS basic header"; else echo "FAIL basic header"; cat $(BUILD)/header.out; exit 1; fi

test-dis: $(BUILD)/dis.bin
	@$(PYTHON) test/dis.py $(EMU) $(ROM_TEST) $(BUILD)/dis.bin

test-disfile: $(BUILD)/dis.bin $(MON)/build/fat/super.img
	@$(PYTHON) test/disfile.py $(EMU) $(ROM_TEST) $(BUILD)/dis.bin $(MON)/build/fat/super.img

test-dirfail: $(MON)/build/fat/super.img
	@$(PYTHON) test/dirfail.py $(EMU) $(ROM_TEST) $(MON)/build/fat/super.img $(BUILD)

test-numbers:
	@$(PYTHON) test/print_numbers.py $(EMU) $(ROM_TEST)

test-functions:
	@$(PYTHON) test/functions.py $(EMU) $(ROM_TEST)

test-compiled:
	@$(PYTHON) test/compile.py $(EMU) $(ROM_TEST)

test-bench:
	@$(PYTHON) test/bench.py $(EMU) $(ROM_TEST) $(BENCH)

test-ntp test-tftp: test-%:
	@$(PYTHON) test/$*.py $(EMU) $(ROM_TEST) test/$*.expected $(BUILD)/$*.out

test-web test-udp test-tcp test-tcprace test-tcpstates: test-%:
	@$(PYTHON) test/$*.py $(EMU) $(ROM_TEST)

# The commands that write the input of each of BASIC_TESTS: the lines of
# test/NAME.bas, each ended with CR, unless INPUT_NAME has others
TYPED      = tr '\n' '\r' < test/$*.bas
TYPED_HALT = $(TYPED); printf 'HALT\r'
TYPED_IN   = tr '\n' '\r' < test/$*.in
$(foreach t,char window wadd mulh joy page fixed regs ports graphic heap listo sect usr frame inst play loop sample wav,\
  $(eval INPUT_$(t) = $$(TYPED_HALT)))
$(foreach t,files data cd enter,$(eval INPUT_$(t) = $$(TYPED_IN)))
INPUT_cmds = printf '$(CMDS)'
INPUT_basic = printf '$(BASIC)'
INPUT_expr = printf '$(EXPR)'
INPUT_funcs = printf '$(FUNCS)'
INPUT_time = printf '$(TIME)'
INPUT_keys = printf '$(KEYS)'
INPUT_edit = printf '$(EDIT)'
INPUT_long = printf '$(LONG)'
INPUT_move = printf '$(MOVE)'
INPUT_view = printf '$(VIEW)'
INPUT_redo = printf '$(REDO)'
INPUT_lines = printf '$(LINES)'
INPUT_load_emu = printf '$(LOAD_EMU)'
INPUT_load_64k = printf '$(LOAD_64K)'
INPUT_snd_none = printf '$(SND_NONE)'
INPUT_dbg = $(TYPED); printf '$(DBG_TAIL)'
INPUT_dir = $(TYPED); printf 'DIR "MANY"\r\003PRINT "ON"\rHALT\r'
INPUT_font = $(TYPED); printf '$(FONT_TAIL)'
INPUT_type = $(TYPED_IN); printf '$(TYPE_TAIL)'
INPUT_find = $(TYPED); printf '$(FIND_TAIL)'
INPUT_pack = $(TYPED); printf '$(PACK_TAIL)'
INPUT_mach = $(TYPED); printf '$(MACH_TAIL)'
INPUT_compile2 = $(TYPED); printf '\003CONT\rPRINT X\rHALT\r'
INPUT_compile4 = $(TYPED); printf '\003PRINT A%% > 0; B%% - A%%; X%%\rHALT\r'
INPUT_compile5 = $(TYPED); printf '\003PRINT A%%; " "; X%%\rCONT\rHALT\r'
INPUT_compile3 = $(TYPED); \
  printf '\003CONT\rPRINT X\r40 X = X + 1\r50 GOTO 40\rRUN\r\003HALT\r'
INPUT_trap = $(TYPED); printf '$(TRAP_TAIL)'
INPUT_snd = printf '$(SND_HEAD)'; $(TYPED)
INPUT_load = printf '$(LOAD_HEAD)'; \
  head -n 3 $(MON)/build/hello.bin | awk '{ printf "%s\r\n", $$0 }'; \
  tail -n +4 $(MON)/build/hello.bin; printf '$(LOAD_TAIL)'

# The options of niceemu, OPTS_NAME, the step limit where it is not
# MAX_STEPS, STEPS_NAME, the program after the ROM, PROG_NAME, and the
# card that slot 0 gets a copy of, BASE0_NAME
$(foreach t,str mach frame swap dbg prof time files sect cd enter compile compile3 compile4 compile5 wadd mulh page fixed regs ports,$(eval OPTS_$(t) = --step-time))
OPTS_joy = --step-time --keys test/joy.keys
$(foreach t,sample wav,$(eval OPTS_$(t) = --step-time --pcm-wav $(BUILD)/$(t).wav))
$(foreach t,snd inst play loop compile2,$(eval OPTS_$(t) = --step-time --wav $(BUILD)/$(t).wav))
OPTS_snd_none = --no-sound
$(foreach t,listo dbg prof loop data type compile compile2 compile4 wadd mulh joy fixed regs ports getarr cmds basic,$(eval STEPS_$(t) = $(MAX_STEPS_LONG)))
STEPS_compile3 = 60000000
PROG_usr      = $(BUILD)/usr.bin
PROG_load     = $(BUILD)/ram128k.bin
PROG_load_64k = $(BUILD)/ram64k.bin
# The ROM, the tests' unless given here: the Nexys4DDR's, of 32K words
ROM_load_64k  = $(ROM_TEST_32K)
$(foreach t,wav time files sect dir data pack getarr type,$(eval BASE0_$(t) = $(MON)/build/fat/super.img))
$(foreach t,cd enter,$(eval BASE0_$(t) = $(MON)/build/fat/path.img))

$(BUILD)/ram128k.bin: | $(BUILD)
	@echo 'FFFFFF9E 00020000' > $@

$(BUILD)/ram64k.bin: | $(BUILD)
	@echo 'FFFFFF9E 00010000' > $@

# What a test needs but the ROM
$(foreach t,$(BASIC_TESTS),$(eval test-$(t): $(PROG_$(t)) $(BASE0_$(t)) $(or $(ROM_$(t)),$(ROM_TEST))))
test-load: $(MON)/build/hello.bin
test-data: $(MON)/build/fat/full.img
test-cd: $(MON)/build/fat/cwd.img
test-enter: $(MON)/build/hello.bin $(MON)/build/fat/super.img

# TRIM: the output of niceemu in the file $(1) without the registers and
# the steps of its end, but for U
TRIM = sed -e '/^Halted (HALT)/,/^R12 /d' \
	    -e '/Stopped at the step limit/,/^R12 /{/Stopped/!d;s/Stopped at the step limit.*/Stopped at the step limit/;}' \
	    $(1); \
	  sed -n 's/.* R14 ..\(......\) .*/U at the halt \1/p' $(1)

$(BASIC_TESTS:%=test-%): test-%:
	@{ $(or $(INPUT_$*),$(TYPED)); } > $(BUILD)/$*.txt
	@t=$*; opts='$(OPTS_$*)'; base0=$(BASE0_$*); sd=; \
	card() { if [ -n "$$base0" ]; then \
	  cp --sparse=always $$base0 $(BUILD)/$${t}0.img; sd="--sd0 $(BUILD)/$${t}0.img"; fi; \
	  if [ $$t = files ]; then $(PYTHON) test/files_card.py $(BUILD)/files0.img; fi; \
	  if [ $$t = dir ]; then $(PYTHON) test/dir_card.py $(BUILD)/dir0.img; fi; \
	  if [ $$t = wav ]; then $(PYTHON) test/wav_card.py $(BUILD)/wav0.img; fi; \
	  if [ $$t = data ]; then $(PYTHON) test/data_card.py $(BUILD)/data0.img; \
	    cp --sparse=always $(MON)/build/fat/full.img $(BUILD)/data1.img; \
	    sd="$$sd --sd1 $(BUILD)/data1.img"; fi; \
	  if [ $$t = type ]; then \
	    cp --sparse=always $$base0 $(BUILD)/type1.img; \
	    $(PYTHON) test/type_card.py $(BUILD)/type0.img $(BUILD)/type1.img; \
	    sd="$$sd --sd1 $(BUILD)/type1.img"; fi; \
	  if [ $$t = cd ]; then \
	    cp --sparse=always $(MON)/build/fat/cwd.img $(BUILD)/cd1.img; \
	    sd="$$sd --sd1 $(BUILD)/cd1.img"; fi; \
	  if [ $$t = enter ]; then \
	    cp --sparse=always $(MON)/build/fat/super.img $(BUILD)/enter1.img; \
	    $(PYTHON) test/enter_card.py $(MON)/build/hello.bin $(BUILD)/enter0.img $(BUILD)/enter1.img; \
	    sd="$$sd --sd1 $(BUILD)/enter1.img"; fi; }; \
	card; \
	cat $(or $(ROM_$*),$(ROM_TEST)) $(PROG_$*) > $(BUILD)/$$t.full.bin; \
	$(EMU) -s -n $(or $(STEPS_$*),$(MAX_STEPS)) -i $(BUILD)/$$t.txt $(DUMP_$*) $$opts $$sd $(BUILD)/$$t.full.bin \
	  > $(BUILD)/$$t.raw; status=$$?; \
	{ $(call TRIM,$(BUILD)/$$t.raw); echo "exit $$status"; \
	  if [ $$t = time ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/time0.img; \
	    echo "Dates in NICE:"; mdir -i $(BUILD)/time0.img ::NICE | grep -E '^(old|new|y1970) '; \
	    $(PYTHON) $(MON_TEST)/fat_tool.py diff --mask-times $$base0 $(BUILD)/time0.img; \
	    card; \
	    $(EMU) -t -n $(MAX_STEPS) -i $(BUILD)/$$t.txt $$opts $$sd $(BUILD)/$$t.full.bin | \
	      $(PYTHON) $(MON_TEST)/fat_tool.py order --sd0 $$base0; fi; \
	  if [ $$t = snd ] || [ $$t = inst ] || [ $$t = play ] || [ $$t = loop ] || [ $$t = sample ] || [ $$t = wav ] || [ $$t = compile2 ]; then $(PYTHON) test/wav.py $(BUILD)/$$t.wav; fi; \
	  if [ $$t = files ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/files0.img; \
	    for f in PROG.BAS T.TXT EMPTY.BAS IND.BAS LATIN2.BAS; do echo "$$f:"; \
	      mtype -i $(BUILD)/files0.img ::NICE/$$f | od -An -c; done; fi; \
	  if [ $$t = sect ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/sect0.img; \
	    echo "SECT.BAS:"; mtype -i $(BUILD)/sect0.img ::NICE/SECT.BAS; fi; \
	  if [ $$t = data ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/data0.img; \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/data1.img; \
	    for f in OUT.TXT W2.TXT E.TXT END.TXT STOP.TXT BRK.TXT P.TXT COL.TXT NEWAPP.TXT IN.TXT; do echo "$$f:"; \
	      mtype -i $(BUILD)/data0.img ::NICE/$$f | od -An -c; done; \
	    mtype -i $(BUILD)/data0.img ::NICE/ALL.BIN | $(PYTHON) -c 'import sys; d = sys.stdin.buffer.read(); \
	      print("ALL.BIN:", "the bytes 0 to 255" if d == bytes(range(256)) else d.hex())'; \
	    echo "BIG.TXT:"; mtype -i $(BUILD)/data1.img ::NICE/BIG.TXT | wc -c; fi; \
	  if [ $$t = cd ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/cd0.img; \
	    $(PYTHON) $(MON_TEST)/fat_tool.py diff $$base0 $(BUILD)/cd0.img; \
	    cmp $(MON)/build/fat/cwd.img $(BUILD)/cd1.img && echo "Slot 1's card as it was"; fi; \
	  if [ $$t = enter ]; then \
	    $(PYTHON) $(MON_TEST)/fat_check.py $(BUILD)/enter0.img; \
	    for f in X.BAS GAMES/X.BAS; do echo "$$f:"; mtype -i $(BUILD)/enter0.img ::NICE/$$f; done; fi; } \
	  > $(BUILD)/$$t.out; \
	if cmp -s test/$$t.expected $(BUILD)/$$t.out; then echo "PASS basic $$t"; \
	else echo "FAIL basic $$t"; diff test/$$t.expected $(BUILD)/$$t.out; exit 1; fi

# The second runs, with 64K words of RAM
$(TESTS_64K:%=test-%_64k): test-%_64k: $(BUILD)/ram64k.bin $(ROM_TEST_32K)
	@{ $(or $(INPUT_$*),$(TYPED)); } > $(BUILD)/$*_64k.txt
	@t=$*_64k; sd=; \
	if [ -n "$(BASE0_$*)" ]; then \
	  cp --sparse=always $(BASE0_$*) $(BUILD)/$${t}0.img; sd="--sd0 $(BUILD)/$${t}0.img"; fi; \
	cat $(ROM_TEST_32K) $(BUILD)/ram64k.bin > $(BUILD)/$$t.full.bin; \
	$(EMU) -s -n $(or $(STEPS_$*),$(MAX_STEPS)) -i $(BUILD)/$$t.txt $(DUMP_$*) $(OPTS_$*) $$sd $(BUILD)/$$t.full.bin \
	  > $(BUILD)/$$t.raw; status=$$?; \
	{ $(call TRIM,$(BUILD)/$$t.raw); echo "exit $$status"; } > $(BUILD)/$$t.all; \
	diff test/$*.expected $(BUILD)/$$t.all | grep '^[<>]' > $(BUILD)/$$t.out; \
	if cmp -s test/$$t.expected $(BUILD)/$$t.out; then echo "PASS basic $$t"; \
	else echo "FAIL basic $$t"; diff test/$$t.expected $(BUILD)/$$t.out; exit 1; fi

$(foreach t,$(TESTS_64K),$(eval test-$(t)_64k: $(BASE0_$(t))))

# The layout of the sources, as nice_cpu's nicefmt checks it, and the
# table of BASIC's RAM in INTERNALS.md, as ../tools/ram_map.py checks it
# against the .EQUs of the sources
fmt:
	@$(FMT) $(filter-out $(SHARED),$(BAS_SOURCES)) $(BAS_COMP) test/dis.nasm test/usr.nasm
	@$(RAM_MAP) INTERNALS.md "### BASIC's RAM" STACK STACK+BASIC_WORDS \
	  $(ROOT)/monitor/common.nasm $(filter-out $(SHARED),$(BAS_SOURCES)) $(BAS_COMP)

$(BUILD):
	@mkdir -p $@

clean:
	rm -rf $(BUILD)
