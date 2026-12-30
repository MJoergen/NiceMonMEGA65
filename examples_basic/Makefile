# Tests the examples in BASIC in niceemu. BASIC needs no build: a .bas
# file is the program's text, which BASIC's LOAD reads from a card and
# tools/nicemon.py load --bas types.
#
# sieve.bas shows how BASIC and machine code work together: it loads a
# routine of machine code, SIEVE.BIN, above its HIMEM, and calls it with
# USR. niceasm assembles the routine from sieve.nasm, beside it, for
# 0x4B000, the program's HIMEM. The test runs sieve.bas in
# niceemu with the monitor of the tests, ../build/rom_test.bin, and a
# card in slot 0 with both in the folder EXAMPLES of its folder NICE,
# with RUN "EXAMPLES/SIEVE", which enters the folder, so that the
# program's LOAD "SIEVE.BIN" finds the routine beside it (issue #218),
# with --step-time, so that TI counts a
# microsecond a step, and compares the output with test/sieve.expected.
#
# weather.bas is the weather display in BASIC, which fetches with
# BASIC's HTTP$. tools/weathertest.py runs it in niceemu against its
# server of HTTP (make weathertest at the top), with the answers of
# ../examples_c/test.
#
# chess.bas is a chess program in BASIC. The test types it into BASIC in
# niceemu, with no card, sets its time limit to 2 seconds, which
# --step-time makes 2 million steps, and its board to text, and plays
# three moves of white against it, one of them typed wrong first. The
# output after RUN, up to the step limit, where it waits for the fourth
# move, is compared with test/chess.expected. Then it plays the same
# moves with the board drawn, with the Nexys4DDR's 64K words of RAM
# (RAM_64K), so that it fails when the program outgrows that board's
# memory, and compares the board's words of the screen, the pieces' glyphs in the
# font RAM, and the screen with test/chess_board.expected.
#
# connect4.bas is Connect Four in BASIC. The test types it into BASIC
# in niceemu, with no card, sets the computer's look-ahead to 4 moves and
# its board to text, and plays red against it: a key that is no column,
# column 1 until yellow wins, the keys after the game, which the
# question of another game skips, Y, a move, Q, and N. The output after
# RUN is compared with test/connect4.expected. Then it plays the first
# game with the board drawn, with the Nexys4DDR's 64K words of RAM, and
# compares the board's words of the screen, the disc's glyphs in the
# font RAM, and the screen with test/connect4_board.expected.
#
# gomoku.bas is Gomoku on a board of 15 by 15 in BASIC. The test types it
# into BASIC in niceemu, with no card, sets its board to text, and plays
# black against it, which looks 3 moves ahead: H8, then h8, taken, and
# H0, off the board, which it refuses, then moves until white wins, Y, Q
# in the new game, and N. The output after RUN, up to the step limit,
# is compared with test/gomoku.expected. Then it plays the first game with
# the board drawn and the cursor keys, with the Nexys4DDR's 64K words of
# RAM, and compares the board's words of the screen, the lines'
# and the stone's glyphs in the font RAM, and the screen with
# test/gomoku_board.expected. BASIC keeps 31 keys typed ahead while a
# program runs, so the keys of each test after RUN are 31 at most.
#
# hex.bas is Hex on a board of 11 by 11 in BASIC. The test types it into
# BASIC in niceemu, with no card, sets the computer's look-ahead to 2
# moves, its board to text, and RND's numbers, and plays red against it:
# E6, which yellow swaps, then f6, L1 and A12, off the
# board, which it refuses, B2, Q, and N. The output after RUN is compared
# with test/hex.expected. hex_self is a game of the computer against
# itself, 1 move ahead, whose end, with the stones that won in lower case,
# is compared with test/hex_self.expected. hex_board plays a game with the
# board drawn and the keys H, K, and SPACE, which yellow wins, with the
# Nexys4DDR's 64K words of RAM, and compares the board's words of the
# screen, the hexagons' glyphs in the font RAM, and the screen with
# test/hex_board.expected.
#
# twinkle.bas plays Twinkle, Twinkle, Little Star on three voices with
# PLAY. The test types it into BASIC in niceemu, with --step-time and
# --wav, compares the verse that it prints with test/twinkle.expected,
# and checks that the sound lasts 21 to 23 seconds: 6 lines of 8 quarter
# notes of 0.4 seconds at TEMPO 12, and the time to type the program.
#
# tunes.bas plays two tunes on three voices, The Wellerman and Ievan
# Polkka, and is tested as twinkle.bas is, with test/tunes.expected, and
# a sound of 48 to 52 seconds: 113 quarter notes of 0.4 seconds at
# TEMPO 12, 65 of the one and 48 of the other, and the time to type the
# program.
#
# mandelbrot.bas draws the Mandelbrot set in the chunky mode. The test
# types it into BASIC in niceemu, with --step-time, so that TI counts a
# microsecond a step, presses a key once it has drawn, and compares what
# it prints, its time and a sum of the picture's pixels (PICTURE, two
# lines that the test adds), with test/mandelbrot.expected.
#
# mandelfn.bas draws the same picture with its inner loop a function of
# DEF FN, which COMPILE turns into machine code. It is tested as
# mandelbrot.bas is, with test/mandelfn.expected, which has the same sum.
#
# mandelc.bas draws the same picture with its inner loop in C, a routine
# that it loads above its HIMEM, as sieve.bas does, and calls with USR.
# nice_cpu's nicebuild.py builds MANDELC.BIN from mandelc.c: --entries
# puts a jump to each exported function from 0x4B000 on, the address that
# USR calls, --limit fails a routine that reaches the stack's room,
# and --inline-fpu writes the FPU's accesses inline. The test runs it from a
# card, as sieve.bas, and compares what it prints, its time, with
# test/mandelc.expected.
#
# tennis.bas is a tennis game with sprites, against the computer or
# for two players. On the Nexys4DDR, characters of the font RAM stand for
# the sprites, which test/tennis.py plays too, with --font.
# test/tennis.py types it into BASIC in niceemu --link, stops it once a
# frame, and plays it, with the keys held down over the link. It must win
# the game. Then it plays a game of two players. test/tennis_online.py
# plays the online game on two niceemus, whose Ethernet frames it passes on,
# also as the routers of two homes on the Internet, where both may call.
#
# maze.bas is a game in a maze, after maze2d.c of QNICE-FPGA. The test
# types it into BASIC in niceemu, with the Nexys4DDR's 64K words of RAM,
# starts RND from -1, and puts the exit next to the start (MAZE_EXIT).
# It plays level 2: G carves a maze, X shows the exit for 10 seconds
# more, and W, D, A, and S step into the walls around the start until
# the first way open, which escapes. It compares the screen's words, the
# glyph of the bricks in the font RAM, and the player's sprite with
# test/maze.expected.
#
# billiard.bas is a billiard table with sprites, on a picture of the
# bitmap mode, after the game in Ruby. test/billiard.py types it into
# BASIC in niceemu --link, stops it once a frame, holds the keys down
# over the link, as tennis.py does, and compares the balls in each frame
# with its own model of the physics.
#
# make          builds build/sieve.bin and build/mandelc.bin
# make test     runs sieve.bas, chess.bas twice, connect4.bas twice,
#               gomoku.bas twice, hex.bas three times,
#               twinkle.bas, tunes.bas, mandelbrot.bas, mandelfn.bas,
#               mandelc.bas, tennis.bas, maze.bas, and billiard.bas in
#               niceemu, with -j side by side; make test-NAME runs one
# make clean    removes build/ and test/build/
#
# Needs Python 3, and for mandelc.bin clang with the wasm32 target and
# wasm-ld (the lld package). The test needs niceemu, built with make -C
# ../nice_cpu/emulator build, mkfs.fat, and mtools.

PYTHON ?= python3
CLANG  ?= clang
NICE_CPU = ../nice_cpu
EMU      = $(NICE_CPU)/emulator/zig-out/bin/niceemu
ROM_TEST = ../build/rom_test.bin
BUILD    = build
SIEVE    = $(BUILD)/sieve.bin
MANDELC  = $(BUILD)/mandelc.bin
# The ROM of the tests with the words of the Nexys4DDR's RAM at 0xFFFFFF9E,
# so that BASIC's program is from 0x40000 to HIMEM, 0x4DC00 (issue #238)
RAM_64K  = test/build/rom_64k.bin
# The statements that sum the pixels of the chunky mode's picture in S
PICTURE  = S = 0: FOR Y = 0 TO 127: FOR X = 0 TO 159: S = (S * 31 + RDOT(X, Y)) MOD 65521: NEXT: NEXT
# The line of maze.bas that puts the exit next to the start, in its first
# way open of north, east, west, and south, the order of the keys WDAS
MAZE_EXIT = 1480 WAY = 0: DO WHILE (GRID%%(START) AND BIT%%(WAY)) = 0: WAY += 1: LOOP: ENDSQ = START + OFFSET%%(WAY)
# The tools are prerequisites, so a bump of the submodule rebuilds the files.
NICEASM  = $(wildcard $(NICE_CPU)/assembler/*.py)
NICEWASM = $(wildcard $(NICE_CPU)/translator/*.py)
RUNTIME  = $(wildcard $(NICE_CPU)/runtime/*.nasm $(NICE_CPU)/runtime/libc/*/*.[ch])

all: $(SIEVE) $(MANDELC)

# sieve.bin, the routine that sieve.bas loads and calls
$(SIEVE): sieve.nasm $(NICEASM) | $(BUILD)
	$(PYTHON) $(NICE_CPU)/assembler/niceasm.py -o $@ sieve.nasm

# mandelc.bin, the routine in C that mandelc.bas loads and calls. The
# first step only checks mandelc.c, with the warnings, which nicebuild
# does not ask for.
$(MANDELC): mandelc.c $(NICEWASM) $(NICEASM) $(RUNTIME) | $(BUILD)
	$(CLANG) --target=wasm32 -ffreestanding -fsyntax-only -Wall -Wextra mandelc.c
	CLANG=$(CLANG) $(PYTHON) $(NICE_CPU)/translator/nicebuild.py --entries 0x4B000 --export mandel \
	  --limit 0x4DC00 --inline-fpu -o $@ mandelc.c

# Each test is a target of its own, test-NAME, whose files in test/build/
# no other test writes, so that make -j runs them side by side. make test
# runs them all, also after one that fails (-k), and prints the lines of
# each together (-O).
TESTS = sieve chess chess_board connect4 connect4_board gomoku gomoku_board \
        hex hex_self hex_board twinkle tunes mandelbrot mandelfn mandelc \
        tennis tennis_font tennis_online billiard maze

test:
	@$(MAKE) -k -Otarget --no-print-directory $(TESTS:%=test-%)

.PHONY: $(TESTS:%=test-%)
$(TESTS:%=test-%): $(ROM_TEST) | test/build

test-sieve: test/build/sieve.img
	printf 'RUN "EXAMPLES/SIEVE"\rHALT\r' > test/build/sieve.in
	$(EMU) -s -n 100000000 --step-time --sd0 test/build/sieve.img -i test/build/sieve.in \
	  $(ROM_TEST) | sed -e '/^Halted/,$$d' > test/build/sieve.out
	@if cmp -s test/sieve.expected test/build/sieve.out; then echo "PASS sieve"; \
	else echo "FAIL sieve"; diff test/sieve.expected test/build/sieve.out; exit 1; fi

test-chess:
	{ cat chess.bas; printf '30 THINKSECONDS = 2\n50 DRAWN = 0\n6230 SEED = RND(-5)\nRUN\nW\ne2e4\ne2e5\nd2d4\ng1f3\n'; } \
	  | tr '\n' '\r' > test/build/chess.in
	$(EMU) --step-time -n 95000000 -i test/build/chess.in $(ROM_TEST) \
	  | sed -e '1,/^RUN/d' -e '/Stopped at the step limit/{s/Stopped at.*//;q;}' > test/build/chess.out
	@if cmp -s test/chess.expected test/build/chess.out; then echo "PASS chess"; \
	else echo "FAIL chess"; diff test/chess.expected test/build/chess.out; exit 1; fi

test-chess_board: $(RAM_64K)
	{ cat chess.bas; printf '30 THINKSECONDS = 2\n6230 SEED = RND(-5)\nRUN\nW\ne2e4\ne2e5\nd2d4\ng1f3\n'; } \
	  | tr '\n' '\r' > test/build/chess_board.in
	$(EMU) --step-time -s -n 100000000 -d 0xFFFF0000:1280 -d 0xFFFE1800:1536 \
	  -i test/build/chess_board.in $(RAM_64K) | sed -n -e '/^ffff0000:/,$$p' > test/build/chess_board.out
	@if cmp -s test/chess_board.expected test/build/chess_board.out; then echo "PASS chess_board"; \
	else echo "FAIL chess_board"; diff test/chess_board.expected test/build/chess_board.out; exit 1; fi

test-connect4:
	{ cat connect4.bas; printf '30 LOOKAHEAD = 4\n40 DRAWN = 0\nRUN\nR\nx11111111Y4QNHALT\n'; } \
	  | tr '\n' '\r' > test/build/connect4.in
	$(EMU) --step-time -n 100000000 -i test/build/connect4.in $(ROM_TEST) \
	  | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/connect4.out
	@if cmp -s test/connect4.expected test/build/connect4.out; then echo "PASS connect4"; \
	else echo "FAIL connect4"; diff test/connect4.expected test/build/connect4.out; exit 1; fi

test-connect4_board: $(RAM_64K)
	{ cat connect4.bas; printf '30 LOOKAHEAD = 4\nRUN\nR\nx1111111'; } \
	  | tr '\n' '\r' > test/build/connect4_board.in
	$(EMU) --step-time -s -n 100000000 -d 0xFFFF0000:1920 -d 0xFFFE1800:576 \
	  -i test/build/connect4_board.in $(RAM_64K) | sed -n -e '/^ffff0000:/,$$p' > test/build/connect4_board.out
	@if cmp -s test/connect4_board.expected test/build/connect4_board.out; then echo "PASS connect4_board"; \
	else echo "FAIL connect4_board"; diff test/connect4_board.expected test/build/connect4_board.out; exit 1; fi

test-gomoku:
	{ cat gomoku.bas; printf '50 DRAWN = 0\nRUN\nB\nH8\nh8\nH0\nH9\nH10\nG9\nJ9\nK9\nYQ\nN'; } \
	  | tr '\n' '\r' > test/build/gomoku.in
	$(EMU) --step-time -n 400000000 -i test/build/gomoku.in $(ROM_TEST) \
	  | sed -e '1,/^RUN/d' -e '/Stopped at the step limit/{s/Stopped at.*//;q;}' > test/build/gomoku.out
	@if cmp -s test/gomoku.expected test/build/gomoku.out; then echo "PASS gomoku"; \
	else echo "FAIL gomoku"; diff test/gomoku.expected test/build/gomoku.out; exit 1; fi

test-gomoku_board: $(RAM_64K)
	{ cat gomoku.bas; printf 'RUN\nB\n kkl kkkk \033[Bjh kllll llllll '; } \
	  | tr '\n' '\r' > test/build/gomoku_board.in
	$(EMU) --step-time -s -n 400000000 -d 0xFFFF0000:1600 -d 0xFFFE1800:448 \
	  -i test/build/gomoku_board.in $(RAM_64K) | sed -n -e '/^ffff0000:/,$$p' > test/build/gomoku_board.out
	@if cmp -s test/gomoku_board.expected test/build/gomoku_board.out; then echo "PASS gomoku_board"; \
	else echo "FAIL gomoku_board"; diff test/gomoku_board.expected test/build/gomoku_board.out; exit 1; fi

test-hex:
	{ cat hex.bas; printf '30 LOOKAHEAD = 2\n50 DRAWN = 0\n4620 SEED = RND(-1)\nRUN\nR\nE6\nf6\nL1\nA12\nB2\nQ\nNHALT\n'; } \
	  | tr '\n' '\r' > test/build/hex.in
	$(EMU) --step-time -n 100000000 -i test/build/hex.in $(ROM_TEST) \
	  | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/hex.out
	@if cmp -s test/hex.expected test/build/hex.out; then echo "PASS hex"; \
	else echo "FAIL hex"; diff test/hex.expected test/build/hex.out; exit 1; fi

test-hex_self:
	{ cat hex.bas; printf '30 LOOKAHEAD = 1\n50 DRAWN = 0\n4620 SEED = RND(-1)\nRUN\nN\nNHALT\n'; } \
	  | tr '\n' '\r' > test/build/hex_self.in
	$(EMU) --step-time -n 200000000 -i test/build/hex_self.in $(ROM_TEST) \
	  | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' | tail -n 20 > test/build/hex_self.out
	@if cmp -s test/hex_self.expected test/build/hex_self.out; then echo "PASS hex_self"; \
	else echo "FAIL hex_self"; diff test/hex_self.expected test/build/hex_self.out; exit 1; fi

test-hex_board: $(RAM_64K)
	{ cat hex.bas; printf '30 LOOKAHEAD = 2\n4620 SEED = RND(-1)\nRUN\nR\nh k k k k k k k k k k k '; } \
	  | tr '\n' '\r' > test/build/hex_board.in
	$(EMU) --step-time -s -n 200000000 -d 0xFFFF0000:1280 -d 0xFFFE1800:128 \
	  -i test/build/hex_board.in $(RAM_64K) | sed -n -e '/^ffff0000:/,$$p' > test/build/hex_board.out
	@if cmp -s test/hex_board.expected test/build/hex_board.out; then echo "PASS hex_board"; \
	else echo "FAIL hex_board"; diff test/hex_board.expected test/build/hex_board.out; exit 1; fi

test-twinkle:
	{ cat twinkle.bas; printf 'RUN\nHALT\n'; } | tr '\n' '\r' > test/build/twinkle.in
	$(EMU) -s -n 60000000 --step-time --wav test/build/twinkle.wav -i test/build/twinkle.in \
	  $(ROM_TEST) | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/twinkle.out
	@if cmp -s test/twinkle.expected test/build/twinkle.out && \
	  $(PYTHON) -c 'import sys, wave; w = wave.open(sys.argv[1]); \
	    sys.exit(not 21 <= w.getnframes() / w.getframerate() <= 23)' test/build/twinkle.wav; \
	then echo "PASS twinkle"; \
	else echo "FAIL twinkle"; diff test/twinkle.expected test/build/twinkle.out; exit 1; fi

test-tunes:
	{ cat tunes.bas; printf 'RUN\nHALT\n'; } | tr '\n' '\r' > test/build/tunes.in
	$(EMU) -s -n 120000000 --step-time --wav test/build/tunes.wav -i test/build/tunes.in \
	  $(ROM_TEST) | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/tunes.out
	@if cmp -s test/tunes.expected test/build/tunes.out && \
	  $(PYTHON) -c 'import sys, wave; w = wave.open(sys.argv[1]); \
	    sys.exit(not 48 <= w.getnframes() / w.getframerate() <= 52)' test/build/tunes.wav; \
	then echo "PASS tunes"; \
	else echo "FAIL tunes"; diff test/tunes.expected test/build/tunes.out; exit 1; fi

test-mandelbrot:
	{ cat mandelbrot.bas; printf '375 $(PICTURE)\n395 PRINT "PICTURE "; S\nRUN\n \nHALT\n'; } \
	  | tr '\n' '\r' > test/build/mandelbrot.in
	$(EMU) -s -n 400000000 --step-time -i test/build/mandelbrot.in \
	  $(ROM_TEST) | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/mandelbrot.out
	@if cmp -s test/mandelbrot.expected test/build/mandelbrot.out; then echo "PASS mandelbrot"; \
	else echo "FAIL mandelbrot"; diff test/mandelbrot.expected test/build/mandelbrot.out; exit 1; fi

test-mandelfn:
	{ cat mandelfn.bas; printf '305 $(PICTURE)\n325 PRINT "PICTURE "; S\nRUN\n \nHALT\n'; } \
	  | tr '\n' '\r' > test/build/mandelfn.in
	$(EMU) -s -n 200000000 --step-time -i test/build/mandelfn.in \
	  $(ROM_TEST) | sed -e '1,/^RUN/d' -e '/^Halted/,$$d' > test/build/mandelfn.out
	@if cmp -s test/mandelfn.expected test/build/mandelfn.out; then echo "PASS mandelfn"; \
	else echo "FAIL mandelfn"; diff test/mandelfn.expected test/build/mandelfn.out; exit 1; fi

test-mandelc: test/build/mandelc.img
	printf 'RUN "EXAMPLES/MANDELC"\r \rHALT\r' > test/build/mandelc.in
	$(EMU) -s -n 100000000 --step-time --sd0 test/build/mandelc.img -i test/build/mandelc.in \
	  $(ROM_TEST) | sed -e '/^Halted/,$$d' > test/build/mandelc.out
	@if cmp -s test/mandelc.expected test/build/mandelc.out; then echo "PASS mandelc"; \
	else echo "FAIL mandelc"; diff test/mandelc.expected test/build/mandelc.out; exit 1; fi

test-tennis:
	$(PYTHON) test/tennis.py $(ROM_TEST)

test-tennis_font: $(RAM_64K)
	$(PYTHON) test/tennis.py --font $(RAM_64K)

test-tennis_online:
	$(PYTHON) test/tennis_online.py $(ROM_TEST)

test-billiard:
	$(PYTHON) test/billiard.py $(ROM_TEST)

test-maze: $(RAM_64K)
	{ cat maze.bas; printf '30 SEED = RND(-1)\n$(MAZE_EXIT)\nRUN\n2GXWDAS'; } \
	  | tr '\n' '\r' > test/build/maze.in
	$(EMU) --step-time -s -n 60000000 -d 0xFFFF0000:2560 -d 0xFFFE1800:32 -d 0xFFFD0000:2 \
	  -i test/build/maze.in $(RAM_64K) | sed -n -e '/^ffff0000:/,$$p' > test/build/maze.out
	@if cmp -s test/maze.expected test/build/maze.out; then echo "PASS maze"; \
	else echo "FAIL maze"; diff test/maze.expected test/build/maze.out; exit 1; fi

# The card of the test: FAT32 on the whole card, with both in the
# folder EXAMPLES of NICE
test/build/sieve.img: $(SIEVE) sieve.bas Makefile
	mkdir -p test/build
	rm -f $@
	truncate -s 40M $@
	mkfs.fat -F 32 -i 4E494345 $@ > /dev/null
	mmd -i $@ ::NICE ::NICE/EXAMPLES
	mcopy -i $@ $(SIEVE) ::NICE/EXAMPLES/SIEVE.BIN
	mcopy -i $@ sieve.bas ::NICE/EXAMPLES/SIEVE.BAS

# The card of mandelc.bas's test, as sieve.bas's
test/build/mandelc.img: $(MANDELC) mandelc.bas Makefile
	mkdir -p test/build
	rm -f $@
	truncate -s 40M $@
	mkfs.fat -F 32 -i 4E494345 $@ > /dev/null
	mmd -i $@ ::NICE ::NICE/EXAMPLES
	mcopy -i $@ $(MANDELC) ::NICE/EXAMPLES/MANDELC.BIN
	mcopy -i $@ mandelc.bas ::NICE/EXAMPLES/MANDELC.BAS

$(ROM_TEST): FORCE
	$(MAKE) -C .. build/rom_test.bin

$(RAM_64K): $(ROM_TEST)
	mkdir -p test/build
	{ cat $(ROM_TEST); echo 'FFFFFF9E 00010000'; } > $@

$(BUILD) test/build:
	mkdir -p $@

clean:
	rm -rf $(BUILD) test/build

.PHONY: all test clean FORCE
