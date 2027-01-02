# The examples in BASIC

Programs in BASIC, the BASIC of the board's ROM. A `.bas` file is the
program's text, so it needs no build: BASIC reads it from the SD card
or the network, or the PC types it. Two examples combine BASIC with a
routine of machine code for the part where BASIC is slow: `sieve.bas`
with one in NICE assembly, `sieve.nasm`, and `mandelc.bas` with one in
C, `mandelc.c`. The examples in C are in
[examples_c/](../examples_c/README.md), and those in NICE assembly
alone in [examples_nasm/](../examples_nasm/README.md).

| Program | What it does |
|---|---|
| `sieve.bas`, `sieve.nasm` | BASIC and machine code together: the program counts primes in BASIC, then again as a function that `COMPILE` turns into machine code, and with a routine of machine code, `sieve.bin`, assembled from `sieve.nasm`, that it loads beside it and calls with `USR`, and compares the times ([BASIC with machine code](#basic-with-machine-code), below). |
| `weather.bas` | A weather display, which fetches with `HTTP$`, with the BBC's headlines under it in a ticker, over HTTPS on the MEGA65 ([The weather display in BASIC](#the-weather-display-in-basic), below). |
| `chess.bas` | A chess program in BASIC alone, which plays a legal game against a player or against itself on a board drawn with pieces of its own font ([Chess in BASIC](#chess-in-basic), below). |
| `connect4.bas` | Connect Four in BASIC alone, for two players, or a player against the computer, on a board drawn with discs of its own font ([Connect Four in BASIC](#connect-four-in-basic), below). |
| `gomoku.bas` | Gomoku, five in a row on a board of 15 by 15, in BASIC alone, for two players, or a player against the computer, on a board drawn with stones of its own font ([Gomoku in BASIC](#gomoku-in-basic), below). |
| `hex.bas` | Hex, on a board of 11 by 11 hexagons, in BASIC alone, for two players, or a player against the computer, with the swap of the first stone, on a board drawn with hexagons of its own font ([Hex in BASIC](#hex-in-basic), below). |
| `twinkle.bas` | Twinkle, Twinkle, Little Star on two voices and a bass drum, with `PLAY`, and its verse on the screen ([A tune in BASIC](#a-tune-in-basic), below). |
| `tunes.bas` | Two tunes on two voices and a bass drum, The Wellerman and Ievan Polkka, with `PLAY` ([Two more tunes](#two-more-tunes), below). |
| `mandelbrot.bas` | The Mandelbrot set in the chunky mode, 160×128 pixels, with `GRAPHIC` and `DOT` ([The Mandelbrot set](#the-mandelbrot-set), below). |
| `mandelfn.bas` | The same picture, with its inner loop a function that `COMPILE` turns into machine code ([The Mandelbrot set, compiled](#the-mandelbrot-set-compiled), below). |
| `mandelc.bas`, `mandelc.c` | The same picture, with its inner loop in C, a routine, `mandelc.bin`, built from `mandelc.c` through WebAssembly, that the program loads beside it and calls with `USR` ([BASIC with C](#basic-with-c), below). |
| `tennis.bas` | A tennis game against the computer, or for two players, on one board or on two over the network or across the Internet, with sprites on the MEGA65, the keys held down, and sound ([Tennis in BASIC](#tennis-in-basic), below). |
| `maze.bas` | A game in a maze, against the clock, in three levels, with a sprite for the player and bricks of its own font ([A maze in BASIC](#a-maze-in-basic), below). |
| `billiard.bas` | A billiard table with 16 balls and physics alone, with sprites on a picture of the bitmap mode ([Billiard in BASIC](#billiard-in-basic), below). |

Each section of a program starts with a line marked `REM ##`. On a
board with V4.2 or later, `LIST` shows an empty line before each, as it
does from V3.4 on after `LISTO 7`, and `RENUMBER` keeps their round numbers
([basic/README.md](../basic/README.md#how-listings-look)). Older
versions take the marks as remarks. The files have the empty lines too,
which `LOAD` passes over.

`mandelfn.bas` uses `COMPILE`, so it needs V3.4 or
later, and on an older version it stops with a `Syntax error`.
`billiard.bas` compiles procedures too, so it needs V3.5 or later.
`sieve.bas` and `mandelc.bas` load their routines at `0x4B000`, so they
need V4.0 or later.
`chess.bas`, `connect4.bas`, `gomoku.bas`, `hex.bas`, `maze.bas`,
`tennis.bas`, and `weather.bas` draw characters of their own with `FONT`, `tennis.bas`
reads the board's addresses with `IP$` and `MAC$`, and `weather.bas`
reads its address with `IP$` and writes its ticker with `SPRCHAR`, so these seven need V4.0.2 or later.

## The tools

A program needs nothing but a board with the core, as BASIC is in the
ROM, and a text editor to change it, for which Vim has
[colors](../basic/README.md#in-vim). `sieve.bas` needs `sieve.bin` too,
which nice_cpu's assembler, `nice_cpu/assembler/niceasm.py`, assembles
from `sieve.nasm`. It needs Python 3 and the nice_cpu submodule,
checked out with `git submodule update --init`. `mandelc.bas` needs
`mandelc.bin`, built from `mandelc.c` with clang, its wasm32 target,
and `wasm-ld`, in Debian and Ubuntu the packages `clang` and `lld`.
The other tools of the PC are optional:

- `tools/nicemon.py`, with Python 3, types a program into the board
  over the debug link, and writes the files of the SD card
  ([tools/README.md](../tools/README.md)).
- `niceemu`, nice_cpu's emulator, runs a program on the PC, with the
  ROM built by `make rom`. Build it once, which needs Zig:

      make -C nice_cpu/emulator build

  `make -C nice_cpu/emulator window` builds it with the window of
  `--window` instead, which shows the screen, takes the keys, and
  plays the sound.

## Building

    make -C examples_basic

assembles `sieve.bin` and builds `mandelc.bin` in
`examples_basic/build/`, the two files here that need a build. By
hand, `niceasm` assembles `sieve.bin` alone, as it has its own `.ORG`
and joins nothing:

    python3 nice_cpu/assembler/niceasm.py -o sieve.bin examples_basic/sieve.nasm

`nicebuild.py` builds `mandelc.bin`, as [BASIC with C](#basic-with-c)
below shows. `make examples` at the top builds both too, with the examples of
`examples_c/` and `examples_nasm/`, and gathers them with the `.bas`
files and the others' `.bin` files in `build/examples/`, the folder
that `make tftpd` serves and the release zips.
`make -C examples_basic clean` removes the build.

## Running

**From the SD card.** Copy the program to the folder `NICE` of the card,
with a card reader, or over the link while the board runs:

    tools/nicemon.py sd --eth 192.168.1.65 put examples_basic/chess.bas CHESS.BAS
    make sdcard ETH=192.168.1.65 CMD="put examples_basic/chess.bas CHESS.BAS"

Then type `RUN "CHESS"` at BASIC's `READY.`, or `LOAD "CHESS"`, to
list and change it before `RUN`. BASIC adds the `.BAS`.

The examples may be in a folder of their own inside `NICE`, such as
`EXAMPLES`, which a PC makes, or `nicemon.py sd mkdir EXAMPLES`. Then
`RUN "EXAMPLES/CHESS"` runs one, and goes into the folder, so the next
is `RUN "SIEVE"`, with its name alone. `sieve.bas` and `mandelc.bas`
load their routines of machine code by their names alone,
`LOAD "SIEVE.BIN"`, which is a file of the current folder, so they run
in any folder that has both of their files.

**From the PC, over the debug link.** `--bas` types the program into
BASIC and runs it, with no card
([tools/README.md](../tools/README.md#running-a-basic-program)):

    tools/nicemon.py load --eth 192.168.1.65 --bas examples_basic/chess.bas
    make load FILE=examples_basic/chess.bas ETH=192.168.1.65 ARGS=--bas

`--port /dev/ttyUSB1`, or `PORT=/dev/ttyUSB1` for `make`, takes the
serial port in place of `--eth`. `tools/nicemon.py run --bas` does the
same, and prints what the program prints on the PC.

**From the PC, over TFTP.** `make examples` gathers the `.bas` files in
`build/examples/`, and `make tftpd` serves that folder. On the board,
`LOAD "CHESS", "192.168.1.10"` loads the program from the PC at that
address ([monitor/README.md](../monitor/README.md#the-network)).

**In the emulator.** `niceemu` runs the ROM, and its input types the
program's lines, each ended by CR, and `RUN`:

    make rom
    { cat examples_basic/twinkle.bas; printf 'RUN\n'; } | tr '\n' '\r' > twinkle.in
    nice_cpu/emulator/zig-out/bin/niceemu --window -i twinkle.in build/rom.bin

The window takes the keys after the input, so a program that asks,
such as `chess.bas`, can be played there. Without the window, the input
ends with `HALT`, which stops the emulator when the program ends, and
`--wav FILE` writes the sound to a file, as the tests do:

    { cat examples_basic/twinkle.bas; printf 'RUN\nHALT\n'; } | tr '\n' '\r' > twinkle.in
    nice_cpu/emulator/zig-out/bin/niceemu --wav twinkle.wav -i twinkle.in build/rom.bin

## Testing

    make -C examples_basic test

runs `sieve.bas`, with `sieve.bin` on a card, `chess.bas`,
`connect4.bas`, `gomoku.bas`, `hex.bas`, `twinkle.bas`, `tunes.bas`,
`mandelbrot.bas`, `mandelfn.bas`, `mandelc.bas`, with `mandelc.bin` on
a card, and `maze.bas` in `niceemu`, and
compares what each prints, or for `maze.bas` its screen, with its file in
`test/`. A script plays `tennis.bas` in `niceemu`, and must win, one
plays its online
game on two `niceemu`s, and another shoots
in `billiard.bas`, and checks where the balls go. It
needs mtools and `mkfs.fat` for the card. `make -C examples_basic -j test`
runs them side by side, and `make -C examples_basic test-chess` that of
`chess.bas` alone. `make weathertest` at the top
runs it, and `weather.bas` against a server of the test
([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)).

## Writing programs like these

- [basic/README.md](../basic/README.md) is BASIC for those who use it:
  its [statements](../basic/README.md#the-statements),
  [programs](../basic/README.md#programs),
  [strings](../basic/README.md#strings) and
  [HTTP](../basic/README.md#http),
  [data files](../basic/README.md#data-files),
  [the screen and the time](../basic/README.md#the-screen-and-the-time),
  [sound](../basic/README.md#sound), and
  [machine code beside a program](../basic/README.md#machine-code-beside-a-program).
  `HELP` on the board lists the statements too.
- [Your own routine](#your-own-routine), below, says how to write a
  routine in NICE assembly for a BASIC program, as `sieve.nasm` is, and
  nice_cpu's [doc/ISA.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md)
  is the instruction set, with the
  [assembler's syntax](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#10-assembler-syntax)
  in §10.
- [doc/BASIC.md](../doc/BASIC.md) is BASIC's design note, with the
  decisions behind its statements, and
  [doc/BASIC_SURVEY.md](../doc/BASIC_SURVEY.md) the dialects that it
  follows.
- [README.md](../README.md) says how to set up the board, its SD card,
  and its network.

## BASIC with machine code

`sieve.bas` is a BASIC program that calls a routine of machine code,
`sieve.bin`, for the part where BASIC is slow. It counts the primes
with the sieve of Eratosthenes, as BYTE's benchmark does, three times:
in BASIC, in the same lines as a function that `COMPILE` turns into
machine code, and with the routine. It prints how long each took:

    Words loaded: 31, 0004B000 to 0004B01E
    BASIC:
    1899 PRIMES IN 9904 MS
    COMPILED:
    1899 PRIMES IN 514 MS
    MACHINE CODE:
    1899 PRIMES IN 154 MS
    COMPILED IS 19 TIMES AS FAST AS BASIC
    MACHINE CODE IS 64 TIMES AS FAST AS BASIC

Those times are from `niceemu`'s test, which counts a microsecond for
each instruction, so the ratio is that of the instructions. A board
runs all three faster, the MEGA65 at 100 MHz:

| | BASIC | Compiled | Machine code |
|---|---:|---:|---:|
| MEGA65 R6 | 319 ms | 9 ms | 3.9 ms |
| `niceemu`, a microsecond an instruction | 9904 ms | 514 ms | 154 ms |

On the R6 the program prints that the compiled sieve is over 30 times
as fast as BASIC, and the machine code 80 times. The routine's time is
whole milliseconds, so its ratio on a board is rough.

### Running it

1. Copy `sieve.bas` and `sieve.bin` to the folder `NICE` of the SD card.
   The examples' zip of each release has both, and
   `make -C examples_basic` assembles `sieve.bin` in
   `examples_basic/build/`. Over the link:

       tools/nicemon.py sd --eth 192.168.1.65 put examples_basic/sieve.bas SIEVE.BAS
       tools/nicemon.py sd --eth 192.168.1.65 put examples_basic/build/sieve.bin SIEVE.BIN

2. On the board, at BASIC's `READY.`, type `RUN "SIEVE"`.

`make load FILE=examples_basic/sieve.bas ETH=IP ARGS=--bas` types the
program from the PC instead, but it still loads `SIEVE.BIN` from the
card.

### How it works

BASIC keeps its program, its variables, and its arrays below `HIMEM`,
and never writes above it. Line 30, `HIMEM = 0x4B000`, makes room above
`0x4B000`, and comes first, as it clears the variables. Line 40 loads
`SIEVE.BIN`, which `sieve.nasm` assembles for `0x4B000` with `.ORG`.
All of its words are at `HIMEM` or above, so the `LOAD` leaves the
program alone, and it goes on with the next line. A `.bin` file built
for `0x40000`, where a program under the monitor starts, would end it
instead, as it is in BASIC's memory on every board
([basic/README.md](../basic/README.md#machine-code-beside-a-program)).

Line 70, `COMPILE FNSIEVE`, turns the function of lines 520 to 640
into machine code. The function is lines 130 to 230 again, with `N%`
for `SIZE%`, so line 330, `C% = FNSIEVE(SIZE%)`, runs the same sieve,
compiled. Its loops are `FOR` loops, which `COMPILE` takes
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)).
The inner one, lines 180 and 580, strikes out the multiples of the
prime `P%` with `STEP P%`. It starts only when the first multiple is
in the array, `IF I% + P% <= SIZE%`, as the body of a `FOR` runs once
at least.

Every variable of the sieve has `%`, so it holds a whole number. The
compiled code keeps such a variable as a word, and counts without the
FPU, which makes it 2.5 times as fast as with doubles on the R6.
BASIC's lines, which compute in doubles anyway, get a little slower, as
each `%` variable is turned into a double and back. The compiled sieve
is still about 7 times as slow as the routine on the R6, as each
element of `F%` is checked against its `DIM`.

Line 430, `C% = USR(0x4B000, SIZE%)`, calls the routine at `0x4B000` with
the size in R1, and gives the count that the routine leaves in R1, so
the routine is a C function, `int sieve(int size)`
([basic/README.md](../basic/README.md#machine-code-beside-a-program)).
The routine keeps its flags, a word each, from `0x4B100` up to
`0x4DBFF`, below the Nexys4DDR's stack's room, which are free on both
the MEGA65 and the Nexys4DDR. So the same file runs on both. It returns with
`RET`, and keeps the registers R7 to R13, which BASIC uses. `USR` prints
nothing, so the program's output is its own.

`make -C examples_basic test` runs the program in `niceemu` with a card
that holds both files, and compares what it prints with
`test/sieve.expected`.

### Your own routine

The same steps make a routine of your own for a BASIC program:

1. Choose its room above a `HIMEM`, from `0x40000` up and below
   `0x4DC00` to run on both boards, and start the `.nasm` file with `.ORG` there.
2. Take up to four numbers in R1 to R4, as `USR(A, X1, X2, X3, X4)`
   passes them, and leave the result in R1, as the size and the count
   here. Words in memory that BASIC and the routine share pass more:
   `POKE` and `PEEK` reach them.
3. End the routine with `RET`, and keep R7 to R13, which BASIC uses, as
   nice_cpu's [runtime/ABI.md](https://github.com/MJoergen/nice_cpu/blob/main/runtime/ABI.md)
   asks of a function.
4. Assemble it with `niceasm`, copy the `.bin` file beside the program,
   and in the program set `HIMEM` first, then `LOAD` the file, and call
   it with `USR`. `SYS` calls it too, as a statement, which prints the
   status in R1 and restores the screen and the sound afterwards.

[basic/README.md](../basic/README.md#machine-code-beside-a-program)
says how BASIC keeps out of the routine's way, and
[examples_nasm/README.md](../examples_nasm/README.md#writing-programs-like-these)
where to read about NICE assembly.

## The weather display in BASIC

`weather.bas` is the weather display of
[examples_c/weather.c](../examples_c/README.md#the-weather-display),
`weather.bin`, rewritten in BASIC: the screen, the keys, the fetch, and
the text of the answer, with the news of the BBC under it, a ticker of
headlines. It has no `PEEK` and no `POKE`: BASIC's statements do all
of it. It needs a BASIC with `IP$`, `SPRCHAR`, and `FONT`, that of V4.0.2 or
later ([basic/README.md](../basic/README.md#text-in-a-sprite)). On the
Nexys4DDR, whose ROM has no TLS, the box of the news says so, and the
weather works.

### Running it

1. Copy `weather.bas` to the folder `NICE` of the SD card. The
   examples' zip of each release has it.
2. On the board, at BASIC's `READY.`, type `LOAD "WEATHER"`.
3. Change the settings in lines 90 to 130, if needed, and type `RUN`.

The settings are lines of the program, not a file, as BASIC cannot
read a file's text:

    90 PLACE$ = "Hundested"
    100 SERVER$ = "wttr.in": PORT = 80
    110 UNITS$ = "m"
    120 NEWS$ = "feeds.bbci.co.uk": NPATH$ = "/news/rss.xml": NPORT = 443
    130 TSLOW = 1

`PLACE$ = ""` lets wttr.in guess the place, and `UNITS$` is `"m"`,
`"u"`, or `""`, as `units` in `WEATHER.CFG`. A character from `0x80`,
such as `CHR$(252)`, ü, goes to the server in UTF-8. `NEWS$` and
`NPATH$` are the feed of RSS, of the BBC or another, on port `NPORT`
with TLS, and `NEWS$ = ""` shows no news. `TSLOW` is the frames for
each step of the ticker, a pixel of the sprites' grid: 1 moves it 60
pixels a second, 7.5 characters, and 2 half as fast. `SAVE
"WEATHER"` keeps the changes on the card.

The screen is that of `weather.bin`, but for the texts of the errors,
which are BASIC's `DS$`, such as `The server refused the connection`.
The colors are orange, brown, and yellow with little blue, so that they
are easy on the eyes at night. Lines 220 to 235 set them.
Under it, a box shows the first nine headlines of the feed in a
ticker: one line that moves smoothly to the left, with the headlines
one after the other and `+++` between them, and around again. On the
Nexys4DDR, which has no sprites, the box shows one headline at a time
instead, the next every 10 seconds. R fetches now, and Q goes back to
BASIC. CTRL-C stops the program too: `SPRITE OFF` then hides the
ticker, and `FOREGROUND 15, 15, 12` gives the text its usual color again.

### How it works

`PROCFETCH` builds the path with `URL$`, and fetches it with `HTTP$`:

    P$ = "/" + URL$(PLACE$) + "?format=%l|%C|%t|%w|%h"
    ...
    IF FAILED = 0 THEN B$ = HTTP$(H$, P$)

Before it, `TRAP` points to a handler, which sets `FAILED`, keeps
`DS$` as the text of the error, or `ERR$(ER)` for an error of BASIC,
such as `String too long`, and goes on with `RESUME NEXT`. When the
board has no IP address, the program types `DHCP` first, and so it
does when `HTTP$` finds no DNS server, `DS` 46, and then fetches
again. `DHCP` prints its lines from row 20, which the program then
clears. `HTTP$` has
decoded the text from UTF-8 already, with the wind's arrows as the
codes of their glyphs, so `FNPARSE` only splits the first line at its
`|`s with `INSTR`, into the five fields.

After the weather, `PROCNEWSFETCH` fetches the feed, which is longer
than a string, so not with `HTTP$`. It opens a channel with TLS, sends
the request of HTTP itself, and reads the answer as it comes with
`TCP$`, into a string, where it looks for each `<item>` and the
`<title>` after it, and keeps the part that may hold one cut in two.
`PROCCLEAN` takes a title out of its `CDATA`, or turns its entities,
such as `&amp;`, into characters, and decodes its UTF-8 itself, as
`TCP$` gives the bytes as they are: ISO 8859-1 as it is, the curly
quotes and the dashes as `'`, `"`, and `-`, and a `?` for anything
else.

The program writes its texts with `CHAR`, which cuts them at the
screen's edges. Its colors are words of the screen, such as
`0x520FD900` for light yellow on brown, as `weather.bin` has them, and
`PROCCOLOR` turns one into `BACKGROUND` and `FOREGROUND`. The wind's
arrows are the character ROM's, at `0x90`–`0x99`. The address in the
top bar is `IP$`.

The clock's large digits are 10×14 dots of 8×8 pixels, drawn in lines
610 to 655, a number for each row of dots. A cell of the screen holds
2×4 dots, so a digit is 5 cells wide and 4 high. At the start,
`PROCGLYPHS` copies the character ROM to the font RAM with `FONT CLR`,
gives each different cell of the digits a glyph there with `CHARDEF`,
28 of them from code 1 on, which are blank in the ROM, and keeps the
characters of each row of a digit as a string, which `PROCBIG` writes
with `CHAR`. `FONT ON` shows the font RAM. After CTRL-C, BASIC shows
the character ROM again, so the clock's digits are then blank, but for
their full blocks, until `CLS`.

The program finds out whether the board has sprites with `SPRITE OFF`
under a `TRAP`: without them it is an error, and the handler clears
`HS`.

The ticker is 22 sprites side by side, each 32 pixels wide with 4
characters in its bitmap, which the handler of `ON FRAME GOSUB` moves
a pixel to the left each frame, with a `MOVSPR` for each. A pixel of a
sprite is 2×2 pixels of the screen, so a character of 16×32 pixels of
the font is 8×16 in a sprite, and `SPRCHAR` writes it there: every
other row of its glyph, and every other pixel of the row. When the
leftmost sprite has gone past the left edge, it goes to the right of
the last, beyond the right edge, and the handler writes its next 4
characters, one in each of the next 4 frames. Two more sprites, in the
color of the screen's background, cover columns 0 and 79, so that the
text starts and ends at the box's edges: their bitmap is a full block,
`CHR$(0x88)`, of `SPRCHAR`. The handler runs as lines, some 14,000
instructions a frame in `niceemu`, and some 17,000 in a frame that
writes a character. `niceemu --step-time` counts 16,667 instructions
to a frame, so there the ticker leaves the rest of the program little
time.

The clock and the ticker stop while a fetch waits, for a second or so,
where `weather.bin` fetches while it runs.

`make weathertest` runs it in `niceemu` against the same server of the
test as `weather.bin`, with the same answers, and checks its screen and
its requests, and the ticker's text in the sprites' memory
([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)).

## Chess in BASIC

`chess.bas` plays chess, and is written in BASIC alone. It is a very
simple version of [nice_chess](https://github.com/MJoergen/nice_chess),
the chess program in C, `CHESS.BIN`: it keeps the negamax search with a
time limit for each move, a simple evaluation, and a small opening
book, and leaves out the rest, such as the transposition table, the
levels, and the remote play. It knows all the rules of a move:
castling, en passant, and the promotions to each piece.

### Running it

1. Copy `chess.bas` to the folder `NICE` of the SD card. The examples'
   zip of each release has it.
2. On the board, at BASIC's `READY.`, type `RUN "CHESS"`. `RUN
   "CHESS.BIN"` starts nice_chess instead.
3. Answer `W` to play white, `B` to play black, or `N` to watch the
   program play itself.

`make load FILE=examples_basic/chess.bas ETH=IP ARGS=--bas` types the
program from the PC instead.

A move is typed as its two squares, such as `e2e4`, in either case, and
a promotion with its piece after them, `e7e8q`, or `n`, `b`, or `r`;
with none it is a queen. Castling is the king's move, `e1g1`. A move
that is not legal is asked for again. The game ends at a checkmate, a
stalemate, the fifty-move rule, a threefold repetition, or when only
the kings are left, or a king and one bishop or knight against a king.
The search takes a position that has been seen before as a draw, and
scores a draw, as that or a stalemate or by the fifty-move rule, as
`CONTEMPT` centipawns less than even for the side that thinks, so it
plays a slightly worse move rather than a loop. A side that is behind
by more still steers into one. A position is known by its
key, a word of 32 bits: the XOR of a random word for each piece on its
square, for the castling rights, and for the file of en passant.

![The screen of chess.bas after three moves of each side](images/chess.png)

The board is drawn after each move, with white at the bottom, or black
when you play black, and the two squares of the last move in yellow.
White's pieces and the text are a light yellow and the squares brown,
with little blue, so that they are easy on the eyes at night. After
CTRL-C, `FOREGROUND 15, 15, 12` gives the text its usual color again.
The moves and the lines of the search are listed to the right of the
board, and you type your move below them. At the end of a game, a key
clears the screen. The picture is the screen after three moves of
each side, in `niceemu`.

A square is 4 by 2 characters, 64 by 64 pixels, and its piece 8
characters of a font of the program's own, drawn from the chess symbols
of the font DejaVu Sans. At its start, the program copies the character
ROM to the font RAM with `FONT CLR`, draws the pieces there with
`CHARDEF` over the codes `0xC0` to `0xEF`, the letters `À` to `ï`, and
shows the font RAM with `FONT ON`
([basic/README.md](../basic/README.md#characters-of-your-own)). So while
it runs, those letters show as pieces. BASIC shows the character ROM
again when the program ends, or stops at CTRL-C.

`chess_pieces.py` draws the pieces from the font and writes them as the
`DATA` lines at the end of `chess.bas`: `python3 chess_pieces.py
--write`, in `examples_basic/`. Its header says how the lines hold the
pieces. It needs Pillow and DejaVu Sans, on Debian and Ubuntu the
packages `python3-pil` and `fonts-dejavu-core`, and `--check` tells
whether `chess.bas` has the pieces that it draws.

Line 50 chooses the board:

    50 DRAWN = 1: REM 0 PRINTS THE BOARD AS TEXT

With `DRAWN = 0`, the program prints the board after each move, as
text, with white's pieces in upper case and black's in lower case, and
prints the moves below it. Only the screen has the picture, so a
terminal on the debug link sees the board with `DRAWN = 0` alone, but
the moves and the lines of the search in either case.

The program thinks 10 seconds on a move. Line 30 sets that, and line
40 the deepest search, in plies, which a test may lower:

    30 THINKSECONDS = 10: REM THE SECONDS THAT THE COMPUTER THINKS ON A MOVE
    40 MAXDEPTH = 30: REM THE DEEPEST SEARCH, IN PLIES, BEFORE THE CAPTURES

Line 55 sets the cost of a draw, which 0 makes even:

    55 CONTEMPT = 25: REM WHAT A DRAW COSTS THE COMPUTER, IN CENTIPAWNS

While it thinks, it prints a line for each depth that it has searched,
with the score in centipawns for the side to move, the best move, the
nodes, and the seconds so far:

    DEPTH 2, SCORE 15, b8c6, NODES 412, 3.2 S

Its first move as white, and its answer to white's first move, come
from a small opening book instead, chosen at random, so that the games
differ. It prints such a move as `BOOK, e7e5`. The book is the `DATA`
lines before the pieces': a move, and the replies to choose from. It
opens with one of 8 moves as white, such as `f2f4`, and has replies to
each of white's 20 first moves, `d7d6` always among them. A move whose
line you take out is searched instead.

### How it works

The program uses BASIC's structured statements: the main loop is a
`DO` and `LOOP`, each part of it a procedure, such as `PROCSHOWBOARD`,
`PROCHUMANMOVE`, and `PROCCOMPUTERMOVE`, and the tests are functions,
such as `FNATTACKED(SQUARE, BY)` and `FNEVALUATE`. The names say what
they hold, such as `BOARD%`, `SIDE`, and `CASTLING`. Most procedures
keep their own variables with `LOCAL`. Those that the search calls
most often, such as `PROCGENERATE` and `FNATTACKED`, use the program's
variables instead, as `LOCAL` takes time.

Line 60 compiles the generator of the moves, `PROCGENPIECES`, and the
functions of the search that compute with numbers alone, `FNATTACKED`,
`FNEXPOSED`, `FNEVALUATE`, `FNFROM`, `FNTO`, and `FNREPEATS`, with `COMPILE`
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)).
A compiled procedure calls no other, so `PROCGENPIECES` adds each move
itself and has the pawns' moves in its lines, and `PROCGENERATE` calls
it and then `PROCCASTLING`, which calls `FNATTACKED` and stays as its
lines. The moves and the scores stay the same. In `niceemu`, the
searches of a game to a depth of 3 take 444 seconds instead of 1152,
2.6 times as fast. The rest of the time is mostly in the procedures
that make a move and take it back, `PROCMAKEMOVE` and `PROCUNMAKEMOVE`,
and in the search, which call other procedures, so `COMPILE` does not
take them.

The board is 10 by 12 squares, `BOARD%(119)`, with a border of 7s
around the 8 by 8, so that a knight's jump or a slide off the board
finds a 7 and stops. A piece is 1 to 6, pawn to king, positive for
white and negative for black. The squares of each side's pieces are
kept in a list, `PIECELIST%`, so that the moves are generated from 16
squares and not from 64. A move is a number: its square from, plus 128
times its square to, plus 16384 times its piece of promotion.

The moves are generated as a piece moves, without regard to its king,
and the search makes each move and drops it when its own king is then
in check. That test is the whole attack on the king only after a move
of the king, en passant, or a move out of check; else it only looks
along the line from the king through the square that the piece left,
for a pin.

The search is negamax with alpha-beta, by iterative deepening: depth 1,
then 2, and so on, until half the time is gone, as the next depth would
not end in time. A depth that the time stops is dropped, but for a
better move than the last depth's that it has found already. Each node
tries the captures first, the most valuable victim first, and at depth
0 a quiescence search goes on with the captures alone. A position with
no legal move is a mate or a stalemate. The search is `PROCSEARCH`,
which calls itself for each move. It keeps the state of each ply, such
as `ALPHA%(PLY)` and `BETA%(PLY)`, in arrays and not in parameters, as
a ply takes 12 of BASIC's 512 words of frames as it is, for the
procedure and its `DO` loop. So the quiescence search stops at ply 32,
`MAXPLY`, where the frames still have room.

With the board drawn, the text at its right is a window, which
`PROCGRAPHICSTART` sets with `WINDOW PANELX, 0, 79, PANELROWS - 1`,
columns 34 to 79 and rows 0 to 24, after it drew the board's labels
([basic/README.md](../basic/README.md#the-screen-and-the-time)). So
`PROCSAY` only prints, in either case, and the window scrolls on its
own. It breaks a long line at a blank, which `RINSTR` finds, as the
window would break it in the middle of a word. The question of your
move is below the window, as `INPUT` and `CHAR` keep the whole screen,
and `PROCGRAPHICEND` gives the whole screen back to `PRINT` with
`WINDOW` alone before its `CLS`. The window ends when the program
stops, so after CTRL-C, `CONT` prints the text on the whole screen.

The opening book is `FNBOOKMOVE`. It reads the book's `DATA` until
it finds the last move, or `""` for none, and takes one of its
replies with `RND(1)`. `RND(0)` at the start makes the numbers differ
from game to game, as it starts them from the cycle counter.

The evaluation is Tomasz Michniewski's "simplified evaluation
function": the material, 100 for a pawn, 320 for a knight, 330 for a
bishop, 500 for a rook, and 900 for a queen, and a bonus for each piece
by its square. The king has two tables, one for the middle game and one
for the end game, which are mixed by the material left. The score is
kept up to date as each move is made and taken back.

BASIC is slow for this: a generation of the moves takes some 700
statements, so the program searches a few hundred nodes a second on the
MEGA65, and 2 or 3 moves deep in its 10 seconds. It plays a legal game,
but a weak one, and it may not find the mate in a won end game before
the fifty-move rule.

`make -C examples_basic test` types the program into BASIC in `niceemu`,
sets its time to 2 seconds with line 30, which `--step-time` makes 2
million steps, the board to text with line 50, and the book's choices
with line 6230, `SEED = RND(-5)`, as `RND(0)` would start them from the
steps that the typing took. It plays three moves of white against it,
one of them typed wrong first, and compares what it prints with
`test/chess.expected`. Then it plays the same moves with the board
drawn, and compares the board's words of the screen, the pieces in the
font RAM, and the screen with `test/chess_board.expected`. That run has
the Nexys4DDR's 64K words of RAM, `0x10000` at `0xFFFFFF9E`, where the
program fits with some 39000 words to spare, so the test fails when it
grows past them. The book's choices in the tests come from the cycle
counter, which is the same in each run of `niceemu`, but changes with
the program.

## Connect Four in BASIC

`connect4.bas` plays Connect Four, and is written in BASIC alone. Two
players take turns to drop a disc into one of the 7 columns of a board
that stands upright, 6 cells high, and the disc falls to the lowest
free cell. Red starts. The first to get four discs in a line, across,
up, or diagonally, wins, and a full board is a draw. Either player, or
both, or neither, may be the computer.

### Running it

1. Copy `connect4.bas` to the folder `NICE` of the SD card. The
   examples' zip of each release has it.
2. On the board, at BASIC's `READY.`, type `RUN "CONNECT4"`.
3. Answer `R` to play red against the computer, `Y` to play yellow,
   `B` for two players at one keyboard, or `N` to watch the computer
   play itself.

`make load FILE=examples_basic/connect4.bas ETH=IP ARGS=--bas` types
the program from the PC instead.

A move is a key, `1` to `7`, for the column, with no RETURN. A full
column and the other keys are ignored, and `Q` stops the game. At the
end of a game, `Y` starts another, and `N` ends the program and clears
the screen.

![The screen of connect4.bas, where the computer, yellow, has won](images/connect4.png)

The board is drawn after each move, and the disc falls into its
column. The four discs that win have a light background. The moves
and the computer's search are listed to the right of the board, and
the question of the next move is below it. The picture is the screen
at the end of the test's game in `niceemu`, whose seconds are its steps,
a million a second.

A cell is 6 by 3 characters, 96 by 96 pixels, and its disc 18 characters
of a font of the program's own. At its start, the program copies the
character ROM to the font RAM with `FONT CLR`, draws a disc there with
`CHARDEF` over the codes `0xC0` to `0xD1`, the letters `À` to `Ñ`, and
shows the font RAM with `FONT ON`
([basic/README.md](../basic/README.md#characters-of-your-own)). The disc
is a circle, which the program computes a row at a time with `SQR`. The
color of a character makes it red, yellow, or a black hole in the brown
board. The text is a light yellow, and no color has much blue, so that
they are easy on the eyes at night. After CTRL-C,
`FOREGROUND 15, 15, 12` gives the text its usual color again. BASIC
shows the character ROM again when the program ends, or stops at CTRL-C.

Line 40 chooses the board, as in `chess.bas`:

    40 DRAWN = 1: REM 0 PRINTS THE BOARD AS TEXT

With `DRAWN = 0`, the program prints the board after each move, as
text, with `R` for red, `Y` for yellow, and `.` for an empty cell, and
the four that win in lower case. A terminal on the debug link sees
the game with `DRAWN = 0` alone.

Line 30 sets how many moves the computer looks ahead, 1 to 12:

    30 LOOKAHEAD = 6: REM THE MOVES THAT THE COMPUTER LOOKS AHEAD, 1 TO 12

More moves ahead play better, and take longer. After each move of the
computer, the program prints the value of the position for the
computer, the nodes, which are the positions that it searched, and the
seconds:

    VALUE -12, 730 NODES, 1.8 S

A value from 10000 up is a win that the computer has found, and one
from -10000 down a loss that it cannot avoid. With 6 moves ahead, a
game of the computer against itself takes 18.7 seconds on the MEGA65 R6
with `DRAWN = 0`, with the same moves as in `niceemu`: 0.5 seconds a move
on average, less as the board fills up (measured 2027-01-01). With the procedures as
lines, without line 50's `COMPILE` of them, it took 56 seconds, 1.4
seconds a move, and 5.4 at most (measured 2026-12-16). A hard position
may take longer: one move of another game took 530 million steps of
`niceemu` as lines, some 15 seconds on the R6.

### How it works

The program has the same shape as `chess.bas`: the main loop is a
`DO` and `LOOP`, each part a procedure, such as `PROCHUMANMOVE` and
`PROCCOMPUTERMOVE`, and the search a function, `FNSEARCH`.

The board is `CELL%(41)`, cell `7 * ROW + COLUMN`, with row 0 at the
bottom, 0 for an empty cell, and 1 or 2 for red's or yellow's disc.
`HEIGHT%` holds the discs in each column, so a move is only its
column. The board has 69 fours in a line, which `PROCSETUP` lists at
the start: `FOURCELL%` has the 4 cells of each, and `FOURSOF%` the
fours of each cell, 3 to 13 of them.

`COUNT%(PLAYER, FOUR)` counts each player's discs in each four. A
four that holds the discs of one player alone is worth 1, 4, or 16 to
that player, for 1, 2, or 3 discs, and a four with both players' discs
is worth nothing. The score is red's fours less yellow's. A move,
`PROCPLAY`, changes only the counts and the values of the fours
through its cell, and a fourth disc in a four is a win. `PROCUNPLAY`
takes the move back. So a move costs a few statements for each of its
fours, and the search never looks at the whole board. The fours favor
the middle columns, as more of them pass through the middle. Line 50
compiles both procedures with `COMPILE`
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)),
so the computer's move takes about a third of the time of their lines.

The search is negamax with alpha-beta to the depth of line 30. It
tries the columns from the middle out, 4, 3, 5, 2, 6, 1, 7, as the
middle ones are often the best, which makes the cutoffs of alpha-beta
come early. A win is worth 10000 plus the moves still to look at, so
that the computer wins as soon as it can, and loses as late as it can.
`FNSEARCH` calls itself for each move. Its depth is limited by BASIC's
512 words of frames, which its parameters, its `LOCAL`s, and its `FOR`
loop take, so `PROCPLAY` and `PROCUNPLAY` keep their variables in the
program's, without `LOCAL`, which is faster too. 12 moves ahead fit,
and 13 are `Out of memory`.

The text at the right of the drawn board is a window of `PRINT`, as in
`chess.bas`, columns 46 to 79 and rows 0 to 24, so the program prints
its lines in either case, and a new game clears the window with `CLS`.
The question of the next move is written below the board with `CHAR`,
`PROCASK`, which keeps the whole screen.

`make -C examples_basic test` types the program into BASIC in
`niceemu`, looks 4 moves ahead with line 30, prints the board as text
with line 40, and plays red against the computer: a key that is no
column, then column 1 until the computer wins, then `Y` for another
game, a move, `Q`, and `N`. It compares what the program prints with
`test/connect4.expected`. Then it plays the first game with the board
drawn, and compares the board's words of the screen, the disc in the
font RAM, and the screen with `test/connect4_board.expected`. That run
has the Nexys4DDR's 64K words of RAM, so the test fails if the program
outgrows that board's memory.

## Gomoku in BASIC

`gomoku.bas` plays Gomoku, five in a row, and is written in BASIC
alone. Two players, black and white, take turns to put a stone of
their color on a free cell of a board of 15 by 15. Black starts. The
first to get five stones in a line, across, up, or diagonally, wins,
and a full board is a draw. A line of more than five wins too. Either
player, or both, or neither, may be the computer.

### Running it

1. Copy `gomoku.bas` to the folder `NICE` of the SD card. The
   examples' zip of each release has it.
2. On the board, at BASIC's `READY.`, type `RUN "GOMOKU"`.
3. Answer `B` to play black against the computer, `W` to play white,
   `T` for two players at one keyboard, or `N` to watch the computer
   play itself.

`make load FILE=examples_basic/gomoku.bas ETH=IP ARGS=--bas` types
the program from the PC instead.

A cell has a name, its column, `A` to `O` from the left, and its row,
`1` to `15` from the bottom, so `H8` is the middle. On the drawn
board, the cursor keys, or `H`, `J`, `K`, and `L` as in vim, move a
green cursor, and SPACE or RETURN puts the stone there. The cursor
starts on the last move, or in the middle. `Q` stops the game. At the
end of a game, `Y` starts another, and `N` ends the program and clears
the screen.

![The screen of gomoku.bas, where the computer, white, has won](images/gomoku.png)

A cell is 2 by 1 characters, 32 by 32 pixels, with the lines of the
grid through its middle, and a stone over them. At its start, the
program copies the character ROM to the font RAM with `FONT CLR`, draws
the lines and the stone there with `CHARDEF` over the codes `0xC0` to
`0xCD`, the letters `À` to `Í`, and shows the font RAM with `FONT ON`
([basic/README.md](../basic/README.md#characters-of-your-own)). The lines come in 12 glyphs, the left and the
right half of a cell, with or without the line across, which the
edges have on one side only, and with the line up and down, down
only, or up only. The stone is a circle, which the program computes a
row at a time with `SQR`, and the color of its characters makes it
black or white, a light yellow, as the text, which is easy on the eyes
at night. The last move has a light background, and the five that wins
a red one. After CTRL-C, `FOREGROUND 15, 15, 12` gives the text its
usual color again. The moves and the computer's search are listed to the
right of the board, and the question of the next move is below it. The
picture is the screen at the end of the test's game in `niceemu`, whose
seconds are its steps, a million a second. BASIC shows the character ROM
again when the program ends, or stops at CTRL-C.

Line 50 chooses the board, as in `chess.bas`:

    50 DRAWN = 1: REM 0 PRINTS THE BOARD AS TEXT

With `DRAWN = 0`, the program prints the board before each move, as
text, with `X` for black, `O` for white, and `.` for a free cell, and
the five that wins in lower case. A move is then typed, such as `H8`,
in either case, and RETURN; a cell that is not free, or not on the
board, asks again. A terminal on the debug link sees the game with
`DRAWN = 0` alone.

Lines 30 and 40 set how the computer looks ahead:

    30 LOOKAHEAD = 3: REM THE MOVES THAT THE COMPUTER LOOKS AHEAD, 1 TO 11
    40 WIDTH = 8: REM THE CELLS THAT IT TRIES IN EACH POSITION, 1 TO 225

`LOOKAHEAD` counts the moves of both players, its own first, and
`WIDTH` is how many of the free cells it tries for each, the best
first (How it works below). More of either plays better, and takes
longer. With `LOOKAHEAD = 1`, the computer plays the cell of the best
score at once, with no look ahead. After each move of the computer,
the program prints the value of the position for the computer, the
nodes, which are the positions that it searched, and the seconds:

    VALUE 848, 24 NODES, 0.9 S

A value from 10000000 up is a win that the computer has found, and
one from -10000000 down a loss that it cannot avoid. 9999998 and
9999999, and their negatives, are a win or a loss that it sees one
move past its depth: two fours that cannot both be blocked, or a four
that wins at the next move. With 3 moves ahead, a game of the
computer against itself takes 6.1 seconds on the MEGA65 R6, with the
same moves as in `niceemu`: 0.2 seconds a move on average, less once a
win is in sight (measured 2027-01-01). With the procedures as lines,
without line 60's `COMPILE` of them, it took 35 seconds, 1.1 seconds a
move, and 2.5 at most (measured 2026-12-16). `niceemu` with
`--step-time` prints its steps as the seconds, a million a second,
about 27 times the R6's.

### How it works

The program has the same shape as `connect4.bas`: the main loop is a
`DO` and `LOOP`, each part a procedure, such as `PROCHUMANMOVE` and
`PROCCOMPUTERMOVE`, and the search a function, `FNSEARCH`.

The board is `CELL%(224)`, cell `15 * ROW + COLUMN`, with row 0 at
the bottom, 0 for a free cell, and 1 or 2 for black's or white's
stone. The board has 572 fives in a line, which `PROCSETUP` lists at
the start: `FIVESTART%` and `FIVESTEP%` have the first cell of each
and the step to the next, and `WINOF%` the fives of each cell, 3 to 20
of them, from `WINOF%(20 * CELL)` on, with their number in `WINS%`.
`KIND%(FIVE)` is the black stones in a five plus 6 times the white
ones, so it tells both counts in one number, 0 to 30. A move,
`PROCPLAY`, adds 1 or 6 to the kinds of the fives through its cell,
and a kind of 5 or 30, five stones of one player, is a win.
`PROCUNPLAY` takes the move back. So a move costs a few statements
for each of its fives, and never looks at the whole board.

The computer scores each free cell within 2 cells of the stones by
the fives through it, in `PROCCANDIDATES`. A five is worth more the
more stones of one player it holds, and nothing when it holds both
players' stones:

| Stones in the five | 0 | 1 | 2 | 3 | 4 |
|---|---:|---:|---:|---:|---:|
| The side to move's alone | 7 | 35 | 800 | 15000 | 800000 |
| The other side's alone | 7 | 15 | 400 | 1800 | 100000 |

So, as a rule, a cell that makes five comes first, then one that
blocks the other side's four, then one that makes a four, and so on.
The values, a common choice of Gomoku programs, rate the side's own
fives above the other's of the same stones, so it attacks when it
can, and blocks when it must. `TUPLE%(SIDE, KIND)` holds them for each
side and kind, so the score of a cell is a sum of 3 to 20 elements,
one `FOR` loop of a statement. Of the cells of equal score, the one
nearest the middle comes first, which `NEARMIDDLE%` adds. The first
move of the computer, on an empty board, is the middle.

The search is negamax with alpha-beta to the depth of line 30, as in
`connect4.bas`, but a position of Gomoku has up to 225 moves, too many
to try them all. So it tries only the `WIDTH` cells of the best score,
best first, which also makes the cutoffs of alpha-beta come early.
Scoring the cells is most of the work. Line 60 compiles
`PROCCANDIDATES`, `PROCPLAY`, and `PROCUNPLAY` with `COMPILE`
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)),
so a position takes about 200000 steps of `niceemu`, a fifth of the
steps of their lines, and a move the nodes times that. A win is worth 10000000 plus the moves still to
look at, so that the computer wins as soon as it can.

At the end of the search, `FNLEAF` values the position with the score
that `PROCPLAY` keeps up to date: each five with the stones of one
player alone is worth 1, 10, 100, or 1000 to that player, for 1 to 4
stones, `WORTH%`, and the score is black's fives less white's. It
counts the fours and threes of each player too, in `FOURS` and
`THREES`. A four of the side to move wins at its next move, and two
fours of the other side cannot both be blocked. Else the side to move
gets 300 for each of its threes, `TURNBONUS`, as it may make a four of
one now, while the other side must answer. Matches of the computer
against itself, from a few openings, showed what each part is worth:
with the bonus, 3 moves ahead won 7 games of 8 against the score
alone, and without it 5. `FNLEAF` computes with numbers alone, so line
60 turns it into machine code with `COMPILE`
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)).

The search calls itself for each move, and its depth is limited by
BASIC's 512 words of frames, so `PROCPLAY` and `PROCUNPLAY` keep their
variables in the program's, without `LOCAL`. 11 moves ahead fit, and
12 are `Out of memory`.

As a rule, the computer blocks the fours and threes that it sees, and
makes its own, but 3 moves ahead do not see every threat of two
threes at once, and 8 cells may leave out the move that answers one.

The text at the right of the drawn board is a window of `PRINT`, as in
`chess.bas`, columns 37 to 79 and rows 0 to 24, so the program prints
its lines in either case, and a new game clears the window with `CLS`.
The question of the next move is written below the board with `CHAR`,
`PROCASK`, which keeps the whole screen.

`make -C examples_basic test` types the program into BASIC in
`niceemu`, prints the board as text with line 50, and plays black
against the computer: `H8`, then `h8`, taken, and `H0`, off the board,
which it refuses, then moves until the computer wins, then `Y` for
another game, `Q`, and `N`. It compares what the program prints with
`test/gomoku.expected`. Then it plays the first game with the board
drawn, with the cursor keys and `H`, `J`, `K`, and `L`, and compares
the board's words of the screen, the lines and the stone in the font
RAM, and the screen with `test/gomoku_board.expected`. That run has the
Nexys4DDR's 64K words of RAM, so the test fails if the program outgrows
that board's memory.

## Hex in BASIC

`hex.bas` plays [Hex](https://en.wikipedia.org/wiki/Hex_(board_game)),
and is written in BASIC alone. Two players, red and yellow, take turns
to put a stone of their color on a free cell of a board of 11 by 11
hexagons. Red starts, and wins with a chain of stones from the top edge
to the bottom one, and yellow with one from the left edge to the right
one. The edges have the color of their player. A game of Hex has no
draw. Either player, or both, or neither, may be the computer.

The first stone is worth a lot in Hex, so yellow may swap: instead of
its first move, it takes red's stone over. The stone becomes yellow and
moves to its mirror image, from E2 to B5, where it is worth as much to
yellow as it was to red, and red moves next.

### Running it

1. Copy `hex.bas` to the folder `NICE` of the SD card. The examples' zip
   of each release has it.
2. On the board, at BASIC's `READY.`, type `RUN "HEX"`.
3. Answer `R` to play red against the computer, `Y` to play yellow, `T`
   for two players at one keyboard, or `N` to watch the computer play
   itself.

`make load FILE=examples_basic/hex.bas ETH=IP ARGS=--bas` types the
program from the PC instead.

A cell has a name, its column, `A` to `K` from the left, and its row,
`1` to `11` from the top, so `F6` is the middle. On the drawn board, the
cursor keys, or `H`, `J`, `K`, and `L` as in vim, move a green cursor,
and SPACE or RETURN puts the stone there. Up and down keep the column,
which leans to the right. `S` swaps, when yellow may, and `Q` stops the
game. At the end of a game, `Y` starts another, and `N` ends the program
and clears the screen.

![The screen of hex.bas, where the computer, yellow, has won](images/hex.png)

A cell is 2 by 1 characters, 32 by 32 pixels, and each row is one
character to the right of the row above. At its start, the program
copies the character ROM to the font RAM with `FONT CLR`, draws a
hexagon and one with a hole there with `CHARDEF` over the codes `0xC0`
to `0xC3`, the letters `À` to `Ã`, and shows the font RAM with `FONT ON`
([basic/README.md](../basic/README.md#characters-of-your-own)). The last
stone has the hole, and so do the stones that won. The cursor on a stone
is a green hole. After CTRL-C, `FOREGROUND 15, 15, 12` gives the text
its usual color again. The picture is the screen at the end of the
test's game in `niceemu`, whose seconds are its steps, a million a
second.

Line 50 chooses the board, as in `chess.bas`:

    50 DRAWN = 1: REM 0 PRINTS THE BOARD AS TEXT

With `DRAWN = 0`, the program prints the board before each move, as
text, with `R`, `Y`, and `.` for a free cell, and the stones that won in
lower case. A move is then typed, such as `F6`, in either case, or `S`
or `Q`, and RETURN. A terminal on the debug link sees the game with
`DRAWN = 0` alone.

Lines 30 and 40 set how the computer looks ahead:

    30 LOOKAHEAD = 4: REM THE MOVES THAT THE COMPUTER LOOKS AHEAD, 1 TO 10
    40 WIDTH = 4: REM THE CELLS THAT IT TRIES IN EACH POSITION, TWICE AS MANY FIRST

A smaller `LOOKAHEAD` is faster and plays worse. After each move of the
computer, the program prints the value of the position for the computer,
the nodes, which are the positions that it searched, and the seconds:

    VALUE 250, 20 NODES, 7.3 S

Each 100 of the value is one stone fewer to go than the other player,
less 50, as the other player is to move. 10000 is
a chain with gaps that the other player can mostly not cut, and 1000000
and more a win that the computer has found. The negatives are the same
for the other player. A move takes about 40 million steps of `niceemu`
on average, and 66 million at most in two games of the computer against
itself. At the 27 million steps a second of `gomoku.bas` on the MEGA65
R6, that is 1.5 seconds, and 2.5 at most, but `hex.bas` has not been
timed on a board.

### How it works

The board is `BOARD%(209)`, 14 squares a row, with the 11 by 11 cells
in the middle. The edges lie around them as rows and columns of stones
of their player, so a chain to an edge is a chain to a stone. The six
neighbors of a square are at fixed steps from it, `AROUND%`.

The computer values a position by the length of each player's shortest
path, the stones that it still needs to join its edges. A path steps
from a square to a neighbor, or over a bridge: to the square behind two
neighbors that are both free. The other player can take only one of the
two, and the player then takes the other, so a bridge costs no stone.
`PROCPATHS` finds the lengths from an edge to all squares with a queue,
the nearest first, where a free cell adds one, and a stone of the
player's own nothing.

With the lengths from both edges, `PROCTHROUGH` has the length of the
shortest path through each cell. The best cells are those on short paths
of both players, as a move there helps the one and hinders the other,
and `PROCCANDIDATES` picks them. The search, `FNSEARCH`, is negamax with
alpha-beta, as in `gomoku.bas`, over the best 8 cells for its first
move, and 4 for each move after it.

At the end of the search, `FNLEAF` takes the difference of the two
lengths. It needs one pass of `PROCPATHS` and not four: a stone on a
cell makes the paths through the cell one shorter, so the player's own
length follows from the position before, and only the other player's is
measured again. Line 60 compiles the three procedures with `COMPILE`
([basic/README.md](../basic/README.md#compiled-functions-and-procedures)).
The program knows a win the same way: when a player has won, the other
has no path left.

As a rule of thumb, the computer swaps a first stone in the rows 3 to 9.
Its own first stone is a random one in row 2, so that the games differ.

The search was chosen with a copy of it in C, which gives the same moves
and values. Of 64 games each, it won 60 against a player that always takes
the first cell of `PROCCANDIDATES`, 42 against 2 moves ahead, and 45 against a Monte Carlo search with 1000 games a move, but
it lost to one with 4000. It should beat a beginner, but not a player
who knows the game: it counts two bridges that share a free cell as if
both held, and it does not see a long ladder along an edge to its end.

`make -C examples_basic test` types the program into BASIC in `niceemu`
three times, with fixed numbers of `RND`. It plays red as text, with a
stone that yellow swaps and moves that are refused, then lets the
computer play itself 1 move ahead to the end, and then plays a game with
the board drawn, with the Nexys4DDR's 64K words of RAM, until yellow
wins. It compares the output with `test/hex.expected` and
`test/hex_self.expected`, and the screen and the glyphs with
`test/hex_board.expected`.

## A tune in BASIC

`twinkle.bas` plays the old tune Twinkle, Twinkle, Little Star on the
MEGA65's synthesizer, and prints each line of its verse as that line
plays. It takes about 20 seconds. The Nexys4DDR plays it too.

### Running it

1. Copy `twinkle.bas` to the folder `NICE` of the SD card. The
   examples' zip of each release has it.
2. On the board, at BASIC's `READY.`, type `RUN "TWINKLE"`.

`make load FILE=examples_basic/twinkle.bas ETH=IP ARGS=--bas` types the
program from the PC instead.

### How it works

`PLAY` takes a string of notes for each voice, and plays them while the
program goes on ([basic/README.md](../basic/README.md#music)). Voice 1 has the tune on
a piano, instrument 10, voice 2 a bass line an octave lower on a guitar,
instrument 11, a little softer, `U13`, and voice 3 a bass drum,
instrument 12, on every second beat. Line 120 sets them, and each voice
keeps them for the rest of the tune.

Instruments 10 to 15 are a program's own. Lines 112 to 118 read three of
them from the `DATA` at line 430 and set them with `INSTRUMENT`. The
first two are the ROM's piano and guitar, instruments 0 and 5, but their
notes fade faster, so that two notes of the same pitch in a row are heard
as two.

Each `DATA` line has a line of the verse, the tune's notes for it, and
the bass's. `Q` makes the notes that follow quarter notes and `H` half
notes, and `O2` and `O3` change the octave. The `M` at the end of
each string waits until all the voices have come to it, so they stay
together. The loop prints a line of the verse, plays its notes, and
waits with `RPLAY` until all of them have ended, before the next line.
`TEMPO 12` makes a quarter note 0.4 seconds; a larger number plays
faster.

`make -C examples_basic test` types the program into BASIC in `niceemu`, with
`--step-time` and `--wav`, compares the verse that it prints with
`test/twinkle.expected`, and checks that the sound lasts 21 to 23
seconds, with the time to type the program.

## Two more tunes

`tunes.bas` plays two tunes, one after the other: the shanty The
Wellerman, with its first verse and chorus on the screen, and the
Finnish polka Ievan Polkka, with the part of the tune that plays. As
in a piano battle of the two, both are in A minor and at one tempo,
and the polka follows the shanty at once. It takes about 45 seconds.
The Nexys4DDR plays it too. Copy it to the card and type
`RUN "TUNES"`, or load it from the PC, as `twinkle.bas` above.

It works as `twinkle.bas` does, with a `DATA` line for each tune
before its lines: its name, the instruments and volumes of the tune and
the bass, and the number of its lines. Each line plays with one `PLAY`, its
strings ended by an `M`. `TEMPO 12` makes a quarter note 0.4 seconds
in both. The Wellerman is in 4/4, the tune on a flute and the bass
in half notes on a guitar, two bars a line; its first line has the
upbeat, while the bass rests. Ievan Polkka is in 2/4, moved down a
fourth from its usual D minor, the tune in eighths and sixteenths (`I`
and `S`) on an accordion and a quarter note of bass on each beat on
a piano, four bars a line. A dotted eighth is `.A` after an `I`.

Voice 3 is a bass drum on every second quarter note of both tunes, the
first and the third beat of a bar of The Wellerman, and the first of a
bar of Ievan Polkka. The five instruments are the program's own,
10 to 14, which `INSTRUMENT` sets from the `DATA` at line 930. Four of
them are the ROM's flute, accordion, guitar, and piano, but their notes
fade faster, as `PLAY` starts each note right at the end of the one
before it, and two of the same pitch would sound like one long note. The
fields `D1R` and `D1L` say how fast and how far a note fades. The
accordion plays at `U14`, as it is louder than the flute at the same
volume.

`make -C examples_basic test` plays it in `niceemu` as `twinkle.bas`,
compares what it prints with `test/tunes.expected`, and checks that
the sound lasts 48 to 52 seconds, with the time to type the program.

## The Mandelbrot set

`mandelbrot.bas` draws the Mandelbrot set in the chunky mode of the
MEGA65, 160×128 pixels, from -2.25 to 0.75 on the real axis and from
-1.2 to 1.2 on the imaginary one. Each pixel takes up to 32 iterations.
The set is black, and the points outside it have a color for the number
of iterations that they took to escape, from dark red through orange to
light yellow, with little blue, so that they are easy on the eyes at
night. When the picture is done, a key brings back the text,
and the program prints how long it took. Copy it to the card and type
`RUN "MANDELBROT"`, or load it from the PC, as `twinkle.bas` above. The
Nexys4DDR has no chunky mode, and there the program says so and ends.

Line 220, `GRAPHIC 1`, shows the chunky mode. On a board without it,
`GRAPHIC 1` is the error `No graphics`, which the `TRAP` of line 210
takes to line 510. Line 340, `DOT X, Y, C`, sets the pixel in column
`X` and row `Y` to the color `C`, a number `0xRGB` with 4 bits each of
red, green, and blue. Lines 130 to 190 make the colors once, in the
array `C%`, so the loop of the pixels only looks them up. Line 390,
`GRAPHIC 0`, shows the text again, cleared, before the time is
printed.

The picture takes 8.1 seconds on the MEGA65 R6, and 295 seconds in
`niceemu`'s test, which counts a microsecond for each instruction:

| | Time |
|---|---:|
| MEGA65 R6 | 8101 ms |
| `niceemu`, a microsecond an instruction | 295218 ms |

Nearly all of it is the inner loop, lines 290 to 330, which
`mandelc.bas` below does in C.

`make -C examples_basic test` runs it in `niceemu`, presses a key when
the picture is done, and compares what it prints, the time, with
`test/mandelbrot.expected`. Two lines that the test adds print a sum of
the picture's pixels as well.

## The Mandelbrot set, compiled

`mandelfn.bas` draws the picture of `mandelbrot.bas`, with its inner
loop, the iterations of one pixel, as the function `FNM` of lines 410 to
480. Line 40, `COMPILE FNM`, turns it into machine code, and line 270
calls it for each pixel. It needs V3.4, no other file, and no tool of
the PC. Without line 40 the picture is the same, but slower.
[basic/README.md](../basic/README.md#compiled-functions-and-procedures) says what
`COMPILE` takes.

The picture takes 1.6 seconds on the MEGA65 R6, 5 times as fast as
`mandelbrot.bas`:

| Inner loop | MEGA65 R6 | `niceemu`, a microsecond an instruction |
|---|---:|---:|
| BASIC, `mandelbrot.bas` | 8101 ms | 295218 ms |
| Compiled, `mandelfn.bas` | 1611 ms | 38752 ms |
| C, `mandelc.bas`, below | 1280 ms | 35944 ms |

`make -C examples_basic test` runs it as `mandelbrot.bas`, with
`test/mandelfn.expected`, whose sum of the pixels is the same.

## BASIC with C

`mandelc.bas` draws the picture of `mandelbrot.bas`, with its inner
loop, the iterations of one pixel, in a routine of C, `mandelc.bin`,
built from `mandelc.c`. The rest is BASIC as before: the colors, the
loops over the pixels, and the `DOT` of each. It takes 1.3 seconds
on the MEGA65 R6, 6 times as fast as `mandelbrot.bas`. The last row is
a routine for the same loop written by hand in NICE assembly, which is
no example here, for comparison. It was timed with a program that set
each pixel with `POKE`, which takes 1.4 seconds more in `niceemu` and
30 to 40 ms more on the board than `DOT`:

| Inner loop | MEGA65 R6 | `niceemu`, a microsecond an instruction |
|---|---:|---:|
| BASIC, `mandelbrot.bas` | 8101 ms | 295218 ms |
| C, `mandelc.bas` | 1280 ms | 35944 ms |
| NICE assembly by hand | 999 ms | 28267 ms |

In `niceemu`, the iterations of all the pixels take about 280 seconds
in BASIC and about 18 in C, so the C runs the loop about 15 times as
fast. BASIC's own work of each pixel, about 18 seconds for all of
them, stays, and is half of the time of `mandelc.bas`. The routine by
hand runs the loop about twice as fast as the C, as it keeps the point
on the FPU's stack throughout, where the translated code pushes the
operands of each operation and pops its result. The board gains less
from either routine than `niceemu`, 6 and 8 times against 8 and 10,
as a command of the FPU takes more than the one step that `niceemu`
counts for it, and both routines are mostly such commands.

### Running it

1. Copy `mandelc.bas` and `mandelc.bin` to the folder `NICE` of the SD
   card. The examples' zip of each release has both, and
   `make -C examples_basic` builds `mandelc.bin` in
   `examples_basic/build/`. Over the link:

       tools/nicemon.py sd --eth 192.168.1.65 put examples_basic/mandelc.bas MANDELC.BAS
       tools/nicemon.py sd --eth 192.168.1.65 put examples_basic/build/mandelc.bin MANDELC.BIN

2. On the board, at BASIC's `READY.`, type `RUN "MANDELC"`, and a key
   when the picture is done.

### How it works

`mandelc.c` is one function, `int mandel(int crfix, int cifix, int
maxit)`, which iterates z = z² + c from z = 0 and returns the number
of iterations after which |z|² > 4, or 0 when z stays within for
`maxit` of them. `USR` passes whole words only, so line 290 passes the
point c scaled by 2^28, and the function scales it back to doubles.
Lines 30 and 290 are the `HIMEM`, the `LOAD`, and the `USR` of
`sieve.bas` ([How it works](#how-it-works), above).

nice_cpu's `nicebuild.py` builds `mandelc.bin` in one step:

    python3 nice_cpu/translator/nicebuild.py --entries 0x4B000 --export mandel \
      --limit 0x4DC00 --inline-fpu -o mandelc.bin examples_basic/mandelc.c

It calls clang, which compiles the C to WebAssembly, translates that to
NICE assembly, and assembles it
([translator/README.md](https://github.com/MJoergen/nice_cpu/blob/main/translator/README.md#routines-for-a-host)).

- `--entries 0x4B000` builds functions that another program calls, here
  BASIC, instead of a program of its own. The file starts at `0x4B000`
  with a jump to each function that `--export` names, so `USR(0x4B000,
  ...)` calls `mandel`.
- `--limit 0x4DC00` fails the build if the routine does not fit below
  the stack's room on the Nexys4DDR, as the last free word there is
  `0x4DBFF`.
- `--inline-fpu` makes each operation on doubles a few accesses of the
  FPU, with no call of a library, which is faster.

The file has 1192 words, most of them nice_cpu's runtime library, which
every routine in C gets. The next section shows what it is good for.

`make -C examples_basic test` runs the program in `niceemu` with a card
that holds both files, presses a key when the picture is done, and
compares what it prints, the time, with `test/mandelc.expected`.

### Your own routine in C

The same command makes a routine of your own:

1. Write the functions in C, each with up to four `int` arguments and
   an `int` result. These are the numbers that `USR(A, X1, X2, X3, X4)`
   passes and returns.
2. Build them, with an `--export` for each function that BASIC calls:

       python3 nice_cpu/translator/nicebuild.py --entries 0x4B000 \
         --export first --export second --limit 0x4DC00 -o my.bin my.c

3. Copy `my.bin` beside the program, and in the program set `HIMEM =
   0x4B000` first, then `LOAD "MY.BIN"`. `USR(0x4B000, ...)` calls the
   first function, `USR(0x4B001, ...)` the second, and so on.

The C may use what a program in C uses, with these differences:

- **Variables keep their values** from one `USR` to the next, until the
  file is loaded again. The first `USR` after the `LOAD` sets them up,
  so there is nothing to call before it.
- **The C library** is there, such as `memcpy`, `qsort`, and `sin`.
  `malloc` fails, unless `--memory-bytes BYTES` gives it memory.
- **The output** of `printf` goes to the console, the serial port or the
  network, and not to the screen. Return a number, and let BASIC print
  it.
- **An error**, such as a division by 0, halts the processor, after a
  line on the console that says what it was. So does `exit`. The reset
  button starts the board again.

## Tennis in BASIC

`tennis.bas` is a tennis game against the computer, or for two players
on one keyboard, or on two boards over the network or across the
Internet. Two players, each a
semicircle on the ground, hit a ball over a net. You move the one on the left, and the computer, or
player 2, the one on the right. The ball falls under gravity and
bounces off the players, the walls, the ceiling, and the net. When it
touches the ground on your side, the computer gets a point, and on its
side, you do. The first to 7 points wins. It follows
[`tennis.c`](https://github.com/sy2002/QNICE-FPGA/blob/dev_V2.0/c/test_programs/tennis.c)
of QNICE-FPGA.

![The screen of tennis.bas in the middle of a rally](images/tennis.png)

The picture is the screen in the middle of a rally, in `niceemu`. The
two semicircles and the ball are sprites, and everything else is text.
The colors have little blue, so that they are easy on the eyes at night.
After CTRL-C, `FOREGROUND 15, 15, 12` gives the text its usual color again.

The Nexys4DDR plays it too, with a PS/2 keyboard. It has no sprites, so
there the ball and the players are characters, which move as smoothly,
but have no darker edge. Where the ball touches a player, a part of the
player takes the ball's color.

### Running it

Copy it to the card and type `RUN "TENNIS"`, or load it from the PC, as
`twinkle.bas` above. Turn off the on-board debugger's strip while you
play, as it covers the bottom of the court. The keys:

| Key | What it does |
|---|---|
| ← or A, held | Move left |
| → or D, held | Move right |
| ↑ or W | Jump, and again at each landing while it is held |
| 2 | Start a new game of two players |
| 1 | Start a new game against the computer |
| O | Look for another board on the network, or wait for the call of one across the Internet, and start an online game with it |
| J | Join a board across the Internet, whose address you type |
| P | Pause, and again to go on |
| M | Turn the music off or on |
| N | Start a new game, for as many players as before |
| Q | Quit: hide the sprites, stop the sound, clear the screen, and end |
| F | Show in row 31 the time of the last frame's work and the frames missed, or the keys again |

With two players, player 1 on the left has A, D, and W, and player 2 on
the right ←, →, and ↑. The scores are then `P1` and `P2`.

### Playing online

Two boards on one network, such as two on the same switch or router,
play one game, with a player at each:

1. Give each board an IP address with BASIC's `DHCP`, or with `IP`. The
   ROM does so on its own after a reset when the network has a DHCP
   server.
2. Two R6s have the same MAC address after a reset, and so have two R3s,
   and two Nexys4DDRs. Give one of them another, and then an address:

       MAC "02:4E:49:12:34:56"
       DHCP

   Boards of two kinds, such as an R6 and a Nexys4DDR, differ, and need
   no `MAC`.
3. Run the game on both, and press O on both. They find each other, with
   no address to type, and start a new game.

The game says at the top what is wrong, such as `SAME MAC ADDRESS`, with
the `MAC` to type on one of the two boards. No reason shows when the two
are not on the same network, as broadcasts do not pass a router: both go
on looking, until 1, 2, or Q. Then play [across the
Internet](#playing-across-the-internet).

You are `YOU` on your own screen, with the cursor keys and with A, D,
and W, and the other player is `P2`, or `P1`, on the side where they
play. The board with the lower MAC address has the player on the left.
Either player may pause with P, go on, and start a new game with N. Q, M,
and F are for your own board alone, and 1 and 2 leave the online game.
When the other player leaves, or the other board has been silent for 10
seconds, the online game is over, and P starts one against the computer.
After 1 second of silence the game waits, and goes on by itself when the
other board is back.

The datagrams are not encrypted, and the game takes them from anyone on
the network, so play it on a network that you trust.

### Playing across the Internet

Two boards in two homes play the same game. One player waits, and the
other calls:

1. Both boards need an address, a gateway, and a DNS server, from `DHCP`.
   `IP` alone sets no gateway. The two may have the same MAC address here.
2. The player who waits has the router forward UDP port 6510 to the board,
   port 6510 there too, and finds out the router's public IPv4 address.
   That does not work when the provider shares one address among its
   customers (carrier-grade NAT); then let the other player wait.
3. The player who waits presses O. The top row says `LOOKING FOR THE
   OTHER BOARD: PRESS O THERE TOO`, which is for two boards on one
   network: here the other player presses J.
4. The other presses J, types that address, or a name for it, and
   RETURN. DEL deletes a character, and ESC gives up. This player's router
   needs no setup.

The top row says `CALLING` and the address until the other board answers,
or `CANNOT REACH` and the address when there is no gateway or no such
name. `CALLING` stays when no answer comes, as with a wrong address, a
port that is not forwarded, or a player who has not pressed O. J does
nothing meanwhile: press 1 or 2, which ends the call, and then J again.
A board that calls does not answer a call. So when both players
call, the top row says `THE OTHER PLAYER CALLS TOO: ONE OF YOU MUST PRESS
O`. One of them then presses O, which waits for the call of the other,
and the game starts. The player who waited runs the game and is on the
left. The game of the other is behind by the time that a datagram takes
there and back, so far away, or on a slow line, the player answers the
keys late.

While you wait, anyone who sends the right datagram to the port can start
a game with you. Forward UDP port 6510 alone, and only while you play.
Never make the board the router's DMZ host: that opens TCP port 4510
to the Internet, the debug link, which has full control of the board.

The ball bounces off your semicircle in a direction that depends on
where it hits you and on how you move. Moving toward the ball sends it
away faster, and so does jumping into it. A jump is 50 pixels high, about
half the height of the net, and you can move in the air. The ball also
bounces off your flat side from below while you are in the air. The
computer jumps too, at some of the balls that fall on it.

### How it works

**The screen.** Row 0 has the scores and a message, rows 1 and 30 are
the ceiling and the ground, columns 0 and 79 the walls, and the net is
in columns 39 and 40 of rows 24 to 29. They are drawn once with `CHAR`,
from the block `CHR$(0x88)`. The ball and the two players are sprites
0, 1, and 2, whose bitmaps the program computes at its start, a row at
a time with `SPRDEF`. The game computes in the sprites' coordinates,
640×512, in which a character is 8 wide and 16 high.

**The frames.** The handler of `ON FRAME GOSUB`, line 3500, runs at
the start of each of the 60 frames a second. It moves the three
sprites with `MOVSPR` and counts the frame in `HTICK`. The main loop,
from line 550, waits until `HTICK` changes, then reads the keys with
`KEY(N)`, which tells whether a key is held down, moves the computer's
player, and simulates one frame. It writes the new positions into the
set of `SX()` and `SY()` that the handler does not show, then switches
`SB` to it in one statement. So the handler never moves a sprite to a
position half written.

**Without sprites,** the first `SPRITE` of the game is an error, whose
handler sets `HSPRITE` to 0. The game then copies the character ROM into
the font RAM with `FONT CLR`, and shows the ball and the players with characters whose
glyphs it writes anew when they move, from line 6000. The ball covers up
to 3 by 2 characters, and a player 5 by 2. `PROCSHAPE` computes both
shapes once, for each of the 8 places in a character where they may
start. In each frame `PROCGLYPHS` copies them into the glyphs, at their
height. There are two sets of 26 codes, from `0xA0` on, so the glyphs on
the screen never change: the handler calls `PROCSHOW`, which puts the
other set's characters there. A character has one color, so where the
ball shares one with a player, its glyph has both, in the ball's color.
`COMPILE` turns these procedures into machine code.

**The physics.** BASIC's numbers are doubles, so the positions and the
speeds are fractions of a pixel. Each frame is simulated in 10 steps,
so that the fastest ball, 16 pixels a frame, moves at most 1.6 pixels
a step and never passes through the net. At every bounce the ball is
put back to touch what it hit, and its speed is reflected about the
normal, which `HYPOT` gives. A player that moves into the ball adds to
its speed, but only half of what an elastic bounce would add, or the
ball would be too fast: `PUSH`, in line 117, is that part. The ball
never leaves slower than the player moves toward it. The net's top
corners are points, off which the ball bounces as off a circle. A
player in the air falls under a gravity of its own, twice the ball's,
in the same 10 steps, and the ball bounces off its flat side as off
the nearest point of it. After each bounce the ball turns by a random
angle of up to 2°, and after a player's hit it speeds up by up to 3%,
so no two rallies are alike.

**The computer** moves at the same speed as you, 4 pixels a frame. It
aims a little to the right of the ball, so that it hits the ball back
to the left, over the net, and waits in the middle of its half while
the ball is on yours. When the ball falls past a height of 90 pixels
above the ground, right over the computer's player, it jumps, with a
chance of 3 in 10.

**The sound** is the synthesizer's. The music is two voices of `PLAY`,
whose next phrase the game queues when `RPLAY(1)` says that fewer than
6 notes are left. The effects are `SOUND` on the channels that the
music leaves free: a blip when a player hits the ball, a click off a
wall or the net, three notes for a point, and a tune at the game's end.

**The online game** needs only `UDP OPEN`, `UDP SEND`, and `UDP$`, on
port 6510, and the board's own addresses, `IP$` and `MAC$`. One board, the host, runs the game. In each frame the guest
sends which of its keys are held, and draws what the host sends: where
the ball and the players are, the score, and the state of the game, 25
bytes in all.

- Every datagram has the whole state and a number, so a lost one costs a
  frame, and one that comes after a newer one is passed over. Nothing is
  acknowledged or sent again. The presses of P and N, and the hits that
  make a sound, are sent as counts, so none is missed when a datagram is
  lost.
- A board that looks for another sends its MAC address, the 17
  characters of `MAC$`, to everyone, `255.255.255.255`, twice a second. The one with the lower address is
  the host. The other answers with its keys, which starts the game.
- A board that calls another, after J, broadcasts nothing, and sends its
  keys to the address typed, twice a second, until the other board's
  state comes. So the board that waits is the host, whatever the MAC
  addresses are.
- Each board sends to the address and the port that the other's last
  datagram came from, `UDPIP$` and `UDPPORT`, as a router may send it from
  another port than 6510, and may change that port during the game.
- `PROCRECV` reads `UDP$` until it is empty before the frame's
  `UDP SEND`, which would keep only one of the datagrams that wait.
- Each datagram starts with `NT` and a version, `CHR$(2)`, which a change
  of their format must raise.
- `UDP SEND` asks for the other board's MAC address about once a minute,
  and waits up to 3 seconds for it. An error then ends the online game,
  through the `TRAP` of line 4900.
- The strings of the datagrams fill BASIC's memory, which it sweeps now
  and then, for about the work of a frame or two. The game does so with
  `FRE(0)` after each point, so it is rarer while the ball is up.

On the MEGA65 R6, the work of a frame took 2.5 ms on average and
under 6 ms at most before the players could jump, well within the
16.7 ms of a frame. In `niceemu`, a frame of the online game took the
host at most a fifth more steps than one of two players on one keyboard,
but for the sweeps, and the guest less than half as many. The guest's
picture was 0 to 3 frames behind the host's there. Without sprites, a
frame takes about a third more steps than with them. None of this has
been measured on boards.

`make -C examples_basic test` runs `test/tennis.py`, which plays the game
in `niceemu` and must win it. The script types the program into BASIC,
stops the game once a frame over the debug link, reads where the sprites
are, and holds the keys down with a write to `0xFFFC0002`. It computes
where the ball comes down with the game's own physics, and hits it to
where the computer's player cannot be in time. Between the points it
jumps, and it checks the height of each jump, the computer's too. Then
it plays a game of two players, and checks that the keys of each move
that player alone. With `--font` it does the same with the characters of
a board without sprites, and the Nexys4DDR's 64K words of RAM, and
compares each pixel of the ball and the players with their places.
`test/tennis_online.py` plays the online game on two
`niceemu`s, and passes their Ethernet frames on itself, a frame of the
screen at a time, so that it can lose some and delay others. It checks
that both show the same game, the keys of each, the silences, the ends,
the messages about the addresses, and a board without sprites against
one with them. Last, it is the Internet and the routers of two homes, one
of which changes the ports, for a game that J starts, and for two players
who both call.

## A maze in BASIC

`maze.bas` is a game in a maze. You are trapped in a maze of 39 by 14
squares, and find your way to the `*` to escape, against the clock. It
follows
[`maze2d.c`](https://github.com/sy2002/QNICE-FPGA/blob/develop/c/test_programs/maze2d.c)
of QNICE-FPGA, with its three levels:

- In level 1, you see the whole maze.
- In level 2, you see the squares that you walked.
- In level 3, a torch lights only the square that you are in.

![The screen of maze.bas in level 1, at the start of a maze](images/maze.png)

The picture is the screen in level 1 at the start, in `niceemu`. The
walls are bricks of the program's own font, the player with the torch
is a sprite, and the rest is text.

On the Nexys4DDR, which has no sprites, the player is an `@`.

### Running it

Copy it to the card and type `RUN "MAZE"`, or load it from the PC, as
`twinkle.bas` above. The keys:

| Key | What it does |
|---|---|
| G | Generate a new maze, in the menu or after an escape |
| 1, 2, 3 | Choose the level, in the menu |
| W, A, S, D, or H, J, K, L, or the cursor keys | Move |
| X | Show the exit until the next key, in levels 2 and 3, for 10 seconds more on the clock |
| R | Start the maze again, with the clock from 0 |
| M | Go back to the menu |
| Q | Quit |

### How it works

**The maze** has 39 columns and 14 rows of squares, which fill the
screen's 80 by 32 characters with a row above for the title and two
below. Each square is 3 by 3 characters, and two neighbors share the
wall between them, so the maze is 79 by 29 characters. `GRID%()`
keeps a word for each square: a bit for each of the four ways out
that is open, and bit 7 once you were there.

**The carving** starts with walls everywhere. It is a random walk, as
in `maze2d.c`: it opens the wall to each neighbor that it finds new,
and when it comes to a square that is already in the maze, it now and
then jumps to another square of the maze so far. The walk is a
function that `COMPILE` turns into machine code, `FNMAKE`. It `POKE`s
the squares that it opens into the screen, and waits 2 ms after each, so
the carving takes about a second on the board, and can be seen.

**The drawing** is another compiled function, `FNDRAW`. It draws the
squares that the level shows, with a `POKE` for each character. A word
of the screen holds the character and its colors, so one `POKE` does
both. The squares that you walked have a brown dot.

**The player** is sprite 0, whose bitmap is 8 by 16 pixels of a
sprite, one character. The handler of `ON FRAME GOSUB`, line 9000,
moves it from square to square in two frames. It also makes the
torch's flame flicker with `SPRCOLOR`, and shows the clock, which counts
from `TI`. The handler runs while `GETKEY` waits for a key, so the
clock and the flame go on between moves.

**The walls** are glyph `0xC0` of the font RAM, a pattern of bricks,
which the program writes with `CHARDEF` after it copies the character
ROM there with `FONT CLR`. Each level has a color of its
own: sand, orange, and red, with little blue, so that they are easy on
the eyes at night.

**The sound** is `SOUND` with the ROM's effects: a blip for a step, a
click for a wall, a laser for a hint, and a tune with `PLAY` at the
escape.

Unlike `maze2d.c`, `R` sets the clock to 0 and puts you back at the
start, and the end shows the whole maze with the path that you walked.
It keeps no records of the best times yet.

`make -C examples_basic test` types the program into BASIC in
`niceemu`, with the exit put next to the start. It plays level 2 with
a hint until it escapes, and compares the screen, the bricks in the
font RAM, and the sprite with `test/maze.expected`.

## Billiard in BASIC

`billiard.bas` is a billiard table with physics alone, and no turns or
rules. You shoot the cue ball at 15 others, which roll, hit each other
and the rails, and fall into the six pockets. A ball in a pocket goes to
the tray above the table, and the cue ball goes back to its spot. It is
a port of
[Billiard](https://github.com/MJoergen/ruby/tree/master/Billiard), a
game in Ruby.

![The screen of billiard.bas with the cue drawn back](images/billiard.png)

The picture is the screen in `niceemu`, after a first shot that potted
ball 4, with the cue drawn back for the second. The long yellow line is
the way of the cue ball to the ball that it meets, which is green. The
black spot is where the two touch, and the short yellow line the way of
the cue ball after it. The red line is how far the cue is drawn back.

The cloth is brown, the room around the table dark, and the text a light
yellow, with little blue, so that they are easy on the eyes at night.
After CTRL-C, `FOREGROUND 15, 15, 12` gives the text its usual color again.

The game needs the sprites and the bitmap mode of the MEGA65. The
Nexys4DDR has neither, and there the game prints `THIS NEEDS THE SPRITES
AND THE BITMAP MODE OF THE MEGA65.` and ends.

### Running it

Copy it to the card and type `RUN "BILLIARD"`, or load it from the PC,
as `twinkle.bas` above. A screen of text lists the keys, and any key
starts the game. The keys are those of the board's own keyboard:

| Key | What it does |
|---|---|
| ← or →, held | Turn the aim, faster while the key is held |
| SHIFT with ← or → | Turn it in fine steps, 0.02° a frame |
| SPACE, held | Draw the cue back, for up to 2 seconds: the longer, the harder the shot |
| ↓ with SPACE | Let the cue forward again, all the way for no shot |
| SPACE, released | Shoot |
| Z | Start again |
| P | Pause, and again to go on |
| Q | Move the balls one step of 1/120 second, such as in a pause |
| ESC | Quit: hide the sprites, clear the screen, and end |

The aim shows while the cue ball is at rest, and while SPACE is held. As
in the Ruby game, you may shoot while the balls still roll, and a shot
adds to the speed that the cue ball has.

### How it works

**The scale.** The program computes in the lengths of the Ruby game,
where the cloth is 800 by 400 and a ball has a radius of 11. The screen
shows them 8/11 as large on the sprites' grid of 640×512, so the table
with its rails fills the width, and a ball is 16 pixels across.

**The table** is a picture in the bitmap mode, whose pixels are two of
the grid each way. `PROCTABLE` computes the color of each pixel from how
far it is past the edge of the cloth, the same for each quarter of the
table, and writes 4 pixels with each `POKE`. The cloth is color 0, so
the shadows of the balls, sprites behind the picture, show on the cloth
alone, and not on the rails.

**The balls** are 16 sprites, each with a bitmap that `PROCBALL` draws:
the ball, its light, the light yellow around its number, the stripe of
balls 9 to 15, and the number, whose digits are 3 by 5 pixels. Their
shadows are 16 sprites more, which share one bitmap.

**The physics** is `PROCSTEP`, which runs twice a frame, 120 times a
second, as in the Ruby game. Each ball that rolls moves by its speed.
Near the edge it is checked against the rails, the 12 lines and the 12
corners of the pockets' jaws, and the 6 pockets. Then each of the 120
pairs of balls is checked, and two that touch and approach exchange
their speeds along the line between them. A compiled procedure calls no
other, so the bounce is written out in each place that needs it.

**The aim** is `PROCAIM`, which finds the first ball or rail on the way
of the cue ball, and the way after it. `PROCLINE` draws a line with
sprites that all show one bitmap, a piece of the line 24 pixels long. So
a turn of the aim draws one small bitmap again and moves the sprites,
which are finer than the pixels of the picture.

**The frames.** The main loop, from line 220, waits for `FRAME` to
change, then moves the sprites, draws the aim, reads the keys with
`KEY(N)`, and computes the next frame. `PROCINPUT`, line 430, alone reads
the controls of the cue, so other controls need a change there alone.

**The sound** is a click with `SOUND`, at the pitch of the Ruby game's
sample, for the hardest hit of the frame. `VOL` before it makes a harder
hit louder.

`COMPILE` turns the six procedures that do the most into machine code.
On the MEGA65 R6, the two steps of the physics take 0.8 ms on average
in the first 15 seconds of a hard first shot, and 1.5 ms at most. The
whole work of a frame takes 2.6 ms at most then, and the aim 2.3 ms more
when it shows, well within the 16.7 ms of a frame. The table and the
bitmaps take 0.65 seconds at the start.

It differs from the Ruby game in these ways:

- The colors are warm ones with little blue, and not a green cloth on
  white.
- The keys aim and shoot, and not the mouse. The aim shows before SPACE
  is held too, so that it can be turned first.
- The camera does not move, as the whole table is on the screen.
- A ball that would roll on for less than 0.01 stops. In the Ruby game
  it rolls on for ever, slower and slower.
- One hit sounds in each frame, the hardest.
- A cue ball that touches a rail, and is aimed away from it, shows its
  way across the table. In the Ruby game the line ends at that rail.

`make -C examples_basic test` runs `test/billiard.py`, which plays the
game in `niceemu`. The script types the program into BASIC, stops the
game once a frame over the debug link, and holds the keys down with
writes to `0xFFFC0000`. It has a model of the physics, and each ball must
be where the model has it, to the pixel, in every frame of two shots, one
that pots a ball and one that pots the cue ball. It checks the lines of
the aim, the pause, the step, a new start, and the end as well.
