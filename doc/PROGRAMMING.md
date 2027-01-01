# Writing programs

## Contents

- [Introduction](#introduction)
- [A first program in C](#a-first-program-in-c)
- [A first stand-alone program in NICE assembly](#a-first-stand-alone-program-in-nice-assembly)
- [Three levels](#three-levels)
- [Programs under the monitor](#programs-under-the-monitor)
- [C](#c)
- [The memory](#the-memory)
- [The keyboard](#the-keyboard)
- [The screen](#the-screen)
- [The sound](#the-sound)
- [The SD card and the network](#the-sd-card-and-the-network)
- [The monitor's error codes](#the-monitors-error-codes)
- [Programs in the ROM](#programs-in-the-rom)

## Introduction

A program is NICE assembly, or C, built on a PC into a `.bin` file,
which has one line per word, the address and the word in hex. The tools
are in the nice_cpu submodule: the assembler, `niceasm`, the C
toolchain, and the emulator, `niceemu`, in which a program can run
before it goes to the board.

Three documents say what a program sees:

- nice_cpu's [doc/ISA.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md) is the
  instruction set.
- nice_cpu's [doc/DEVICES.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md)
  specifies the devices: the console, the math unit, the performance
  counters, and the others. It is cited here as "nice_cpu's
  DEVICES.md".
- [SYSTEM.md](SYSTEM.md) here has the address map of the board, with
  its screen, its keyboard, and its memory, which is 128K words on the
  MEGA65 and 64K on the Nexys4DDR, not 2³² as in the emulator.

There are two kinds of program:

- A program **under the monitor** is built at `0x40000`, and may call
  the monitor's routines in the ROM, for the screen, the files, and the
  network. The monitor loads it, from the SD card, the network, or a
  paste, and it returns to the monitor (see
  [Programs under the monitor](#programs-under-the-monitor)).
- A program **on its own** is built at address 0, and has only the
  hardware. A PC loads it with `tools/nicemon.py load`, which hides the ROM, and
  it runs the same in `niceemu` (see
  [Programs in the ROM](#programs-in-the-rom)).

## A first program in C

This program runs under the monitor. It writes a greeting in yellow,
on the screen and on the console, which goes to the PC, and returns to
the monitor:

    // hello.c: a greeting in yellow, under the monitor
    #include <stdio.h>
    #include "mon.h"

    int main(void)
    {
        unsigned old = mon_scr_color(MON_FG_YELLOW | MON_BG_BLACK);
        printf("Hello, world!\n");
        mon_scr_color(old);
        return 0;
    }

`printf` prints through the monitor's `mon_putc`, and
`mon_scr_color`, declared in `monitor/mon.h`, is one of the monitor's
routines, `scr_color` of the
[dispatch table](../monitor/README.md#the-dispatch-table). Every
function of `mon.h` starts with `mon_`, so that it clashes with none of
the program's. Its color is a foreground and a background of `mon.h`,
or-ed. Build it at `0x40000` with `nicebuild.py`, which needs clang
(see [C](#c)):

    nice_cpu/translator/nicebuild.py --monitor --asm monitor/mon.nasm \
        -I monitor -o hello.bin hello.c

On the board, copy `hello.bin` to the folder `NICE` of the SD card,
and type `LOAD "HELLO.BIN"` and then `SYS 0x40000` at BASIC's `READY.`. Or load
and run it from a PC on the board's network (the
[README](../README.md#over-ethernet) says how the board gets its
address):

    tools/nicemon.py load --eth 192.168.1.65 --monitor hello.bin

The greeting is on the board's screen, and BASIC's `READY.` follows
it. `tools/nicemon.py mon` is a debugger
([tools/README.md](../tools/README.md)).

Run it in the emulator, which is built with
`make -C nice_cpu/emulator build`. The emulator has no ROM, so the
ROM, the monitor and BASIC, built with `make rom`, is joined in front of
the program.
The input, which `-i -` reads from stdin, types `SYS 0x40000`, which
runs the program, and `HALT`, which halts the emulator when the program has
returned. The emulator prints the console's output, why it stopped,
and the registers, and with `--screen` the screen:

    cat build/rom.bin hello.bin > joined.bin
    printf 'SYS 0x40000\rHALT\r' | \
        nice_cpu/emulator/zig-out/bin/niceemu --screen -i - joined.bin

## A first stand-alone program in NICE assembly

A program on its own starts at address 0, with no monitor, and has
only the hardware. It writes to the screen itself: the screen is memory
at `0xFFFF0000`, one word for each character, with its code in the low
byte and its color above it (see [The screen](#the-screen)). This
program writes a greeting in yellow at the top left, and halts:

    ; hello.nasm: a greeting in yellow, on its own at 0
                    MOVE    R1, hello.text  ; the next character
                    MOVE    R2, 0xFFFF0000  ; the top left, in yellow
    :               MOVE[M] R3, @R1++
            ?Z      HALT                    ; at the 0 word
                    OR      @R2++, R3, 0x000FF000
                    JMP     :-
    hello.text
                    .ASCII_L 'Hello, world!'

`@R1++` reads the word that R1 points to, and then adds 1 to R1.
`MOVE[M]` copies it and sets the Z flag when it is 0, the word that
`.ASCII_L` puts after the text, and `?Z HALT` then stops the processor.
`OR` adds the color, and `:` is a label without a name, to which `:-`
jumps back. The program ends with `HALT`, as there is no monitor to
return to. Assemble it:

    python3 nice_cpu/assembler/niceasm.py -o hello.bin hello.nasm

The monitor loads programs at `0x40000`, not at 0, so it cannot load
this one. It gets onto the board in one of two ways:

- **From a PC on the board's network.** `tools/nicemon.py load` holds the
  processor, hides the ROM, loads the program at 0, and starts it (the
  [README](../README.md#over-ethernet) says how the board gets its
  address):

      tools/nicemon.py load --eth 192.168.1.65 hello.bin

  The greeting appears over the monitor's old text, which stays on the
  screen. The reset button brings the monitor back.
- **As the ROM of a core of your own.** `make cor ROM=hello.bin` builds
  the core files with the program in their ROM, and the board runs it
  whenever it starts that core. It needs Vivado and `coretool`
  ([README](../README.md#building-your-own-rom)). This program can be in
  the ROM, as it writes only to the screen (see
  [Programs in the ROM](#programs-in-the-rom)).

Run it in the emulator, which shows the screen in color with
`--color`:

    nice_cpu/emulator/zig-out/bin/niceemu --color hello.bin

## Three levels

A program uses what the system gives on three levels, and each is
there in different cases:

| Level | What it is | Where it is | In `niceemu` |
|---|---|---|---|
| 1. The hardware | The CPU and the I/O registers | Always | The same, but for the differences of [EMULATOR.md](EMULATOR.md) |
| 2. The ROM | The monitor's routines, called through the dispatch table at `0x0000`: a terminal on the screen, the files of the SD card, UDP, DNS, TCP, and HTTP, and on the MEGA65 TLS and SSH | While the ROM is visible: for a program at `0x40000` under the monitor | Only with the monitor joined at 0 |
| 3. The libraries | `monlib.nasm`, nice_cpu's runtime, and its C library | In the program's own image, joined when it is built | The same |

**The hardware.** Every program has the console at `0xFFFFFF00`, the
math unit, the counters, the screen, the fonts, the
keyboard, the network station, the port for Ethernet frames, and the SD
card controller, as registers. nice_cpu's DEVICES.md specifies its
devices, and [SYSTEM.md](SYSTEM.md) here the address map and the
board's own registers. A program on its own uses only this level.

The emulator, `niceemu`, has all of them, with the differences that
[EMULATOR.md](EMULATOR.md) lists. Its SD cards are image files,
`--sd0 FILE` and `--sd1 FILE`, and its frames come from a file,
`--eth-in`, or from UDP, `--eth-udp`.

**The ROM.** The monitor gives a program at `0x40000` eighty routines.
The program calls them through the dispatch table, a row of jumps at
fixed addresses at the start of the ROM
([monitor/README.md](../monitor/README.md#the-dispatch-table)). BASIC,
an image of its own in the ROM at `0x2800`, calls the monitor through
them alone, so a program can do all that BASIC does:

- A terminal on the screen, with the cursor, the scrolling, and a copy
  to the PC: `mon_putc`, `mon_out`, `scr_cls`, `scr_moveto`,
  `scr_getxy`, and `scr_color`.
- The files of the SD card, `fs_mount` to `fs_delete`, `fs_readname`,
  `fs_seek`, and `fs_size`: they read, move in, write, list, and delete the files of the
  card's folder `NICE`, and those of the folders inside it, by a path
  such as `GAMES/CHESS.BIN`. `fs_chdir` sets the current folder, where
  a name with no `/` at its start is looked up, and `fs_cwd` gives it.
- A UDP endpoint, `udp_open` to `udp_close`, which sends and receives
  datagrams.
- The IP settings, `net_config`, `net_set`, `net_dhcp`, and `net_poll`,
  the names of hosts, `dns_lookup`, and up to four TCP connections,
  `tcp_open` to `tcp_listen`, as a client or a server.
- An HTTP client, `http_open` to `http_close`, which fetches a URL.
- On the MEGA65, TLS on a TCP connection, `tls_open` to `tls_close`,
  an SSH server and client, `ssh_listen` and `ssh_connect` with
  `ssh_state` to `ssh_close`, and the pieces that they are built of,
  such as SHA-256, X25519, Ed25519, and random words. The Nexys4DDR
  has the SSH client from a file
  ([monitor/README.md](../monitor/README.md#the-ssh-client)).
- The line that BASIC reads, `con_getline`, with TAB's completion of
  a file's name, `fs_complete`, a key of the console, `con_key`, the
  scrollback, `scr_back`, and the rows of the screen that go on from
  the row above, `scr_links`.
- A line of a `.bin` file, `bin_line`, the clock, `clock_set`, and
  the servers that DHCP gave, `net_servers`.
- The return to the monitor, `mon_exit`, the state after a program
  that another ran, `mon_restore`, and the versions, `mon_version` and
  `mon_build`.

They are there whenever the ROM is visible, as it is for a program that
the monitor runs. They are not there for a program at 0, as `nicemon.py load`
without `--monitor` hides the ROM. The ROM has other routines, such as
the SD card's sectors and the ARP cache, which have no entries, and
which a program does not call
([monitor/INTERNALS.md](../monitor/INTERNALS.md)).

**The libraries.** These are assembly files and C libraries that a
program joins when it is built. They are in its image, and only in a
program that joins them: there is no linker, so a program that joins a
file has all of it. `monitor/monlib.nasm` has the routines that
BASIC's statements use too, `_io_puts`, `_io_puthex`, `_io_gets`, and
others ([monitor/README.md](../monitor/README.md#the-shared-routines));
they print through `mon_putc`, so they need the ROM. nice_cpu's runtime
(`lib.nasm`, `muldiv_mpu.nasm`) and its C library need no ROM, and run
the same on the board and in `niceemu`.

## Programs under the monitor

The monitor in the ROM runs a program at `0x40000` as a subroutine, and
the program returns to it. The program has 120K words of RAM on the
MEGA65 and 56K on the Nexys4DDR (see [The memory](#the-memory)).

**Building.** Assemble the program at `0x40000`, with nice_cpu's
`start_mon.nasm` in front, in place of its usual start-up file, and the
files it uses joined after it, as `monitor/Makefile` builds
`test/hello.nasm`:

    cat nice_cpu/runtime/start_mon.nasm prog.nasm monitor/monlib.nasm \
        monitor/mon.nasm nice_cpu/runtime/lib.nasm \
        nice_cpu/runtime/muldiv_mpu.nasm > prog_all.nasm
    python3 nice_cpu/assembler/niceasm.py -o prog.bin prog_all.nasm

The program starts at its label `_main`, and calls an entry through its
stub in `monitor/mon.nasm`, such as `CALL _mon_putc`. A C program
declares the entries with `monitor/mon.h`, and is built with:

    nice_cpu/translator/nicebuild.py --monitor --asm monitor/mon.nasm \
        -I monitor -o prog.bin prog.c

[monitor/README.md](../monitor/README.md#programs) has the details.

**Loading.** On the board, BASIC's `LOAD "NAME.BIN"` reads the `.bin`
file from the SD card, `LOAD "NAME.BIN", "IP"` from the network, and
`LOAD` from a paste, and `SYS 0x40000` runs it. `RUN "NAME.BIN"` does
both. From a PC, `tools/nicemon.py load --monitor` loads and runs it
([tools/README.md](../tools/README.md#running-a-program-under-the-monitor)).

**Larger examples.** The programs that the README lists in
[More programs](../README.md#more-programs) are in C, each in a
repository of its own, with its build and its tests. Four are programs
under the monitor. nice_mp3 is a BASIC program that loads its core,
in C, above `HIMEM` and calls it with `USR`, as
`examples_basic/mandelc.bas` does.

**In the emulator.** `niceemu` has no ROM. There the monitor is a
program at 0 like any other, and a program under it is joined after it,
as a `.bin` file is address and word pairs:

    make rom
    cat build/rom.bin prog.bin > joined.bin
    printf 'SYS 0x40000\rHALT\r' | niceemu -i - --sd0 card.img joined.bin

The input types `SYS 0x40000`, which runs the program at `0x40000`, and
`HALT`, which halts the core when the program returns, and `--sd0` gives it a
card. A program built for the monitor that runs alone in `niceemu`
jumps into an empty dispatch table.

**Tests in the emulator.** A program's tests can run it the same way
with no checkout of this repository. Each release from `V4.0.2` on has
the ROM as a file, `rom_test-V4.1.1.bin`, with the monitor, BASIC, and
the TLS image. It takes the place of `build/rom.bin` above, and
differs from it in two ways that suit a test:

- Its version is `V9.9` in every release, so the banner stays the same.
- It never loads a BASIC from the card, as the board's ROM does with a
  `BASIC*.ROM` in the folder `NICE`.

`make build/rom_test.bin` builds the same file here. A test can check:

- The text that the program prints with `mon_putc`, or with C's
  `printf`. It goes to the screen and to the console, so it is in
  `niceemu`'s output, unless the program turned the console off with
  `mon_out`.
- The value that the program returns, in the line `Returned 0000002A`
  after it, in hex.
- The files that it wrote, in the card's image, such as with mtools'
  `mdir` and `mtype`.
- What it writes to the screen's memory itself, which is not in the
  console's text, with `niceemu --screen`.

## C

C goes through WebAssembly, with the tools of the nice_cpu submodule: clang
compiles the program to a wasm module and links it with nice_cpu's C
library, `nicewasm` translates the module to NICE assembly, and `niceasm`
assembles it together with the start-up code and the runtime library.
`nicebuild.py` does all of it in one command:

    nice_cpu/translator/nicebuild.py -o prog.bin prog.c

A program that uses floats computes them on the floating-point unit,
the FPU, at `0xFFFFFF88`–`8F`, which every board and the emulator have
([SYSTEM.md](SYSTEM.md#io-registers)), and so do the functions of
`math.h`, `sin` to `hypot`. Such a program checks for the FPU at its
start, and traps with code 9, "no FPU", on a system that has none.

You need clang with the wasm32 target, `wasm-ld`, and `llvm-ar` (on
Debian and Ubuntu, the `clang`, `lld`, and `llvm` packages). The steps
it runs are those of
[nice_cpu/runtime/README.md](https://github.com/MJoergen/nice_cpu/blob/main/runtime/README.md), and the
translator's README,
[nice_cpu/translator/README.md](https://github.com/MJoergen/nice_cpu/blob/main/translator/README.md), has them
for Zig and Rust too.

A wasm trap, such as an access outside the program's memory, prints a
line such as `trap 2: memory access out of bounds at 00003dc9` before
the core halts.

**The C library** has `printf`, `scanf`, `puts`, `putchar`, `getchar`,
the `FILE` functions on `stdin`, `stdout`, and `stderr`, which are all
the console, the string functions, `malloc`, `rand`, `exit`, `assert`,
and more.

- `putchar` and `getchar` use the console at `0xFFFFFF00`. It writes to
  the PC, over a TCP connection to the Ethernet port or the serial
  port, and reads from the PC and the keyboard. `getchar` waits for a
  byte, and returns `EOF` once the PC has ended the input.
- `nice.h` declares the device routines of nice_cpu's runtime/ABI.md:
  `nice_putc`, `nice_getc`, `nice_pollc`, and `nice_print` for the
  console, `nice_cycles`, `nice_instructions`, and `nice_micros` for the
  performance counters, and `nice_isqrt64`, the math unit's square
  root. `examples_c/primes.c` uses the cycles and the instructions.
- `nice_peek` and `nice_poke` read and write any NICE address, such as
  the math unit's.
- `nice_screen_put` and `nice_screen_clear` write the screen at
  `0xFFFF0000`, which the VGA and HDMI outputs show (VGA only on the
  Nexys4DDR).
- `time.h` has `clock()`, which counts microseconds. On the board they
  are real time; in the emulator they are the host's time, or a step
  each with `niceemu --step-time`.
- `time()` reads the clock of the time of day
  ([nice_cpu's DEVICES.md §10](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#10-clock)).
  On the MEGA65 the ROM's monitor sets the clock from the real-time
  clock at its start, in local time
  ([SYSTEM.md](SYSTEM.md#the-i2c-bus)). On the Nexys4DDR, and on a
  board without the ROM, the clock holds no time after a reset, and
  `time()` returns -1 until a program sets it with `nice_clock_set`. In
  the emulator it is the host's time.

**Multiplying and dividing.** The translated code and the runtime
routines multiply and divide with the math unit, so the program is
joined with `muldiv_mpu.nasm`. A system without the math unit would
translate with `nicewasm --no-mpu` and use `muldiv_soft.nasm` instead.

**Bytes.** The memory is addressed in words of 32 bits, and C reads and
writes single bytes. The board has the byte windows of [nice_cpu's
DEVICES.md §9](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#9-byte-windows)
for that (see [SYSTEM.md](SYSTEM.md#the-byte-windows)), so
`nicebuild.py --byte-windows` makes each byte or halfword load and
store of the program one `MOVE`, where it is a few instructions without
them. nice_cpu's benchmark, `bench/bench.c`, built so with
`--trust-alignment` too, as `make examples` builds its programs, runs
15% fewer instructions and 10% fewer cycles on the board
(CONTRIBUTING.md, "The examples"). Such a program runs on the board and
in the emulator, but not on a system without the windows. Its start-up
code halts with wasm trap 8, `memory beyond the byte windows`, when the
linear memory lies above the words that the windows reach, which cannot
happen in the board's RAM.

**Size.** The program's wasm linear memory, which holds its data, its C
stack, and its heap, is one page, 16384 words, and the program and its
memory must fit below the stack in the RAM. With `printf` and `scanf`,
the prime example takes about 30K words in all, as `make examples`
builds it.

## The memory

A program learns the size of the RAM from `0xFFFFFF9E`, which reads its
words, `0x20000` on the MEGA65 and `0x10000` on the Nexys4DDR. In the
emulator that word is plain memory, which reads 0, and 0 means no limit.
So one binary can take what each target has: build it with a cap of
several pages, `nicebuild.py --memory-pages 4`, and at the start read
the word with `nice_peek`, work out what fits below the stack, and grow
the linear memory with `__builtin_wasm_memory_grow` to that, or to the
cap when the word is 0.

Under the monitor, the variables are the top 8K words of the RAM: the
monitor's 4K at `0xFFFFF000`, and BASIC's 4K below them at
`0xFFFFE000`. The stack grows down from them, so a program at `0x40000`
has 120K words on the MEGA65 and 56K on the Nexys4DDR
([monitor/README.md](../monitor/README.md#programs)).
[SYSTEM.md](SYSTEM.md#stack-heap-and-variables) has the layout, and
how deep the stack may grow.

### The RAM under the ROM

The ROM is at the first words of the address space: the monitor at
`0x0000`–`0x27FF`, and BASIC from `0x2800`. A program's RAM starts at
`0x40000`, which is the RAM's first word, so the same words are under
the ROM at 0 too ([SYSTEM.md](SYSTEM.md#the-ram-under-the-rom)). A write
to the ROM's addresses always writes the RAM under it, while the ROM is
shown, and the ROM keeps its words. So a stray write to a low address,
such as through a pointer of 0, writes the program's own first words,
and in the emulator, which has no ROM, it writes the monitor's
([EMULATOR.md](EMULATOR.md#what-does-not-match)). A program cannot hide
the ROM, as its own code is under it.

## The keyboard

The MEGA65's own keyboard types into the console's input, beside the
PC, so a program reads it with `getchar`, and the keys give ASCII, as a
terminal sends it. [SYSTEM.md](SYSTEM.md#the-keyboard) has the table of
keys. The [demo](../demo/README.md) uses letters, digits, and
symbols, RETURN, INST/DEL, TAB, the cursor keys, and CTRL-L in its
typewriter, the function keys to switch demos, F12 to return to the
monitor, and I, M, and CTRL-C (RUN/STOP) in its F11, and ignores the
rest.

## The screen

The screen at `0xFFFF0000` is shown on the VGA and HDMI connectors, as 80
columns and 32 rows of characters. Word `80 * row + column` is one
character: its code, ISO 8859-1, in bits 7..0, and its color above, the
background in bits 31..20 and the foreground in bits 19..8, each 4 bits of
red, green, and blue. So `0x000FFF41` is a white `A` on black, and `0x41`
alone is black on black. `nice_screen_clear` fills the screen with blanks.
The cursor, the scrolling, and the exact colors are in
[SYSTEM.md](SYSTEM.md#the-screen). Under the monitor, `mon_putc` and the
`scr_*` entries are a terminal on the screen, which moves the cursor and
scrolls.

On the MEGA65, the mode word at `0xFFFFFF87` shows a picture in place of
the text: the chunky mode of 160×128 pixels, the bitmap mode of 320×256,
or the high-resolution mode of 640×512, and sprites over any of them
([SYSTEM.md](SYSTEM.md#the-chunky-mode)). A picture is in the screen's
memory, so `mon_putc` writes into its top rows. The monitor shows the
text again when the program returns to it.

A program can draw its own characters, such as the pieces of a game. The
font RAM at `0xFFFE0000` has a glyph of 32 words for each code, one word a
row, the top row first, with the leftmost of its 16 pixels in bit 15.
The character ROM at `0xFFFE2000` holds the font Spleen in the same
layout. A program copies the ROM into the RAM, writes the glyphs it
wants, and writes `0xFFFE0000` to the font base at `0xFFFFFF86` to show
them. The codes `0x00`–`0x1F`, `0x7F`, and `0x9A`–`0x9F` are blank in
the ROM, so new glyphs there change no text. The ROM has blocks and
arrows at `0x80`–`0x99`, which a program can use without the font RAM,
on a core from V2.6; the word at `0xFFFE3000` reads `0xFFFF` when it has
them. A glyph wider than a character is drawn
across several codes side by side. The monitor shows Spleen again when
the program returns to it. [SYSTEM.md](SYSTEM.md#the-font) has the
details and a loop that copies the ROM, and `niceemu --window` draws the
same font.

## The sound

The sound at `0xFFFFFF08`–`0F` is an FM synthesizer with the registers
of Yamaha's YM2151, and a player of samples that a program writes.
A program writes a register of the synthesizer, its number and its
data, as one word to `0xFFFFFF08`. To play A4 on channel 0:

                    MOVE    R1, 0xFFFFFF08
                    MOVE    @R1, 0x20C7     ; L, R, CON 7
                    MOVE    @R1, 0x284A     ; KC: block 4, A
                    MOVE    @R1, 0x607F     ; TL of M1, M2, C1: silent
                    MOVE    @R1, 0x687F
                    MOVE    @R1, 0x707F
                    MOVE    @R1, 0x5801     ; MUL of C2: 1
                    MOVE    @R1, 0x981F     ; AR of C2: 31
                    MOVE    @R1, 0xF80F     ; RR of C2: 15
                    MOVE    @R1, 0x0878     ; key on, channel 0

and `0x0800` to stop it. The player takes stereo samples of 16 bits at
`0xFFFFFF0A`, at the rate that a program writes to `0xFFFFFF0B`.
[nice_cpu's DEVICES.md §12](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#12-sound)
has the registers and how to use them, and `niceemu --window` plays the
same sound. The Nexys4DDR has the synthesizer alone, and the monitor
silences both when a program returns
([SYSTEM.md](SYSTEM.md#the-sound)).

## The SD card and the network

Under the monitor, a program reads and writes files with the `fs_*`
entries, sends and receives UDP datagrams with the `udp_*` entries
([monitor/README.md](../monitor/README.md#files)), and, from the
dispatch table 1.5 on, gets its IP settings, looks up names, and opens
TCP connections with the `net_*`, `dns_lookup`, and `tcp_*` entries
([monitor/README.md](../monitor/README.md#tcp-and-dns)).

**The network moves only when the program calls it.** A program that
has a connection, a handle that listens, or the UDP endpoint open calls
`net_poll`, or another entry of the network, every 100 ms or so. It
waits for a key in a loop of `nice_pollc` and `net_poll`, never with
`getchar` or `nice_getc`, which wait and do not poll. The file entries
do not poll, so it reads or writes a large file in parts, with a poll
between them.

In C, the entries of the network take C's own pointers. A program
includes `mon.h`, and is built with the stubs of `mon_c.nasm` too:

    nice_cpu/translator/nicebuild.py --monitor --asm monitor/mon.nasm \
        --asm monitor/mon_c.nasm -I monitor -o get.bin get.c

The file and UDP entries take NICE word addresses, one character or
byte per word, and not C pointers. `mon_words`, a stub of `mon_c.nasm`,
gives the address of an array of `unsigned` words of the program, so
`mon_fs_open(mon_words(name), 0)` opens the file whose name is in
`name`, one character per word up to a 0 word. `examples_c/weather.c` reads its
settings so.

A page of the web, which the monitor's HTTP client fetches
([monitor/README.md](../monitor/README.md#http)), following redirects:

```c
// Fetches the page at http://example.com/ and prints it.
#include <stdio.h>
#include "mon.h"

static unsigned block[MON_HTTP_WORDS];

int main(void)
{
    if (mon_version() < 0x0001000F) {
        printf("Needs the dispatch table 1.15\n");
        return 1;
    }
    char buf[256];
    int r = mon_http_open(block, "http://example.com/");
    while (r >= 0) {            // 0 while no bytes wait
        r = mon_http_recv(block, buf, sizeof buf);
        for (int i = 0; i < r; i++)
            putchar(buf[i]);
    }
    if (r == MON_E_TEOF) {      // the end of the page, else an error
        mon_http_info_t info;
        mon_http_info(block, &info);
        printf("\nStatus %d from %s\n", info.status, info.url);
        r = 0;
    } else
        printf("Error %d\n", r);
    mon_http_close(block);
    return r;
}
```

With `https://` in the URL, the page comes over TLS, on the MEGA65, with
the clock set. The program may count the time with `nice_micros` and stop
when the server takes too long.

A client of TCP, which does the same by hand, for a protocol of its own.
Each call of `mon_tcp_send`, `mon_tcp_recv`, and `mon_tcp_state` polls, so the
loops need no `mon_net_poll` of their own:

```c
// Fetches the page at http://example.com/ and prints it.
#include <stdio.h>
#include "mon.h"

#define RX 1024
#define TX 256
static unsigned cb[MON_TCP_CB_WORDS(RX, TX)];
static const char req[] = "GET / HTTP/1.0\r\nHost: example.com\r\n\r\n";

int main(void)
{
    if (mon_version() < 0x00010005) {
        printf("Needs the dispatch table 1.5\n");
        return 1;
    }
    unsigned ip;
    int r = mon_dns_lookup("example.com", &ip);
    if (r < 0) {
        printf("DNS error %d\n", r);
        return 1;
    }
    int h = mon_tcp_open(cb, ip, 80, MON_TCP_SIZES(RX, TX));
    if (h < 0) {
        printf("TCP error %d\n", h);
        return 1;
    }
    unsigned sent = 0;
    char buf[64];
    for (;;) {                  // each call polls
        if (sent < sizeof req - 1) {
            r = mon_tcp_send(h, req + sent, sizeof req - 1 - sent);
            if (r < 0)
                break;
            sent += (unsigned)r;
        }
        r = mon_tcp_recv(h, buf, sizeof buf);
        if (r < 0)
            break;              // MON_E_TEOF at the end, or an error
        for (int i = 0; i < r; i++)
            putchar(buf[i]);
    }
    mon_tcp_close(h, 0);
    while (mon_tcp_state(h) != MON_TCP_FREE)
        ;                       // mon_tcp_state polls too
    return r == MON_E_TEOF ? 0 : r;
}
```

A server, which listens on port 7, and sends back what a peer sends,
one peer after another, until a key is pressed. `mon_tcp_recv` gives 0
while the handle waits for a peer in `MON_TCP_LISTEN`, and `MON_E_TEOF` once the peer
has closed:

```c
// Sends back what a peer sends to port 7, one peer after another, until
// a key is pressed.
#include <nice.h>
#include "mon.h"

#define SIZES MON_TCP_SIZES(512, 512)
static unsigned cb[MON_TCP_CB_WORDS(512, 512)];

int main(void)
{
    char buf[64];
    unsigned len = 0, done = 0;
    int h = mon_tcp_listen(cb, 7, SIZES);
    while (h >= 0 && nice_pollc() < 0) {
        int r;
        if (len == 0) {
            r = mon_tcp_recv(h, buf, sizeof buf);
            if (r > 0) {
                len = (unsigned)r;
                done = 0;
            }
        } else {
            r = mon_tcp_send(h, buf + done, len - done);
            if (r > 0 && (done += (unsigned)r) == len)
                len = 0;
        }
        if (r < 0) {            // MON_E_TEOF, or the connection's error
            mon_tcp_close(h, 0);
            while (mon_tcp_state(h) != MON_TCP_FREE)
                ;
            h = mon_tcp_listen(cb, 7, SIZES);
            len = 0;
        }
    }
    if (h >= 0)
        mon_tcp_close(h, 1);
    return 0;
}
```

On the MEGA65, a program serves clients of SSH as well, with the `ssh_*`
entries on a handle of `mon_tcp_listen`
([monitor/README.md](../monitor/README.md#ssh)). This one greets a client
by its user's name, and sends back what it types, up to a `Q`:

```c
// Serves one client of ssh -p 2222, with the key NICE/SSH/HOSTKEY.
#include <stdio.h>
#include "mon.h"

#define SIZES MON_TCP_SIZES(512, 512)
static unsigned cb[MON_TCP_CB_WORDS(512, 512)];
static unsigned block[MON_SSH_WORDS];
static mon_ssh_info_t info;

// Sends all of it, as mon_ssh_send takes only what fits.
static int put(const char *p, int n)
{
    int r = 0;
    while (n > 0 && (r = mon_ssh_send(block, p, n)) >= 0) {
        p += r;
        n -= r;
    }
    return r;
}

int main(void)
{
    char buf[80];
    int h = mon_tcp_listen(cb, 2222, SIZES);
    int r = h < 0 ? h : mon_ssh_listen(h, block, 0);
    if (r < 0) {
        printf("Error %d\n", r);
        return r;               // the return closes the handle
    }
    while ((r = mon_ssh_state(block)) == MON_TCP_LISTEN
           || r == MON_TCP_CONNECTING || r == MON_TCP_HANDSHAKE)
        ;                       // a step of the handshake at each call
    if (r == MON_TCP_OPEN) {
        mon_ssh_info(block, &info);
        put(buf, sprintf(buf, "Hello, %s\r\n", info.user));
        while ((r = mon_ssh_recv(block, buf, sizeof buf)) >= 0) {
            put(buf, r);
            if (r > 0 && buf[r - 1] == 'Q')
                break;
        }
    }
    mon_ssh_close(block, 0);
    while (mon_ssh_state(block) != MON_TCP_FREE)
        ;
    return 0;
}
```

A client of SSH opens a handle with `mon_tcp_open`, and gives it to
`mon_ssh_connect` with the block, the user's name, and the terminal's
size, `80 << 16 | 28`. The rest is as above. Before it sends a secret, it
compares the 32 bytes of `mon_ssh_hostkey` with the ones it knows. On the
Nexys4DDR it first loads `SSH.BIN` at `0x4C400`, and calls
`mon_ssh_image(0x4C400)`, so its own code, data, and stack must stay out
of `0x4C400` to `0x4DBFF`.

A program on its own has no monitor to call. It drives the hardware
itself, and a program under the monitor may do so too:

- The SD card controller at `0xFFFFFFA0` reads and writes a sector at a
  time ([nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card), and [SYSTEM.md](SYSTEM.md#the-sd-card-slots)).
  A program under the monitor that drives it calls `fs_mount` before it
  uses the files again.
- The port for Ethernet frames at `0xFFFFFFC0` receives the frames that
  the board does not answer itself, and sends the program's
  ([nice_cpu's DEVICES.md §7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#7-ethernet-frames), and [SYSTEM.md](SYSTEM.md#ethernet-frames)).
  `sim/udp.nasm` answers a UDP datagram through it.

## The monitor's error codes

The entries of the files and the network return a negative number for an
error. BASIC's file statements print the number with its text, as
`File error 29, no folder NICE on the card`, or as
`SD error 1 in slot 0, no card` for an error of the SD controller. The
SD controller's errors are those of `SD_ERROR` ([nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card)), negated:

| Error | Meaning |
|---|---|
| -1 | No card is in the selected slot |
| -2 | The card is not ready: Read or Write before a successful Init |
| -3 | Timeout: the card did not answer |
| -4 | CRC: the data from the card was corrupted |
| -5 | The card reported an error |
| -6 | Write-protected: Write to a card whose switch is set |
| -7 | Out of range: Read or Write of a sector after `SD_LAST` |
| -8 | Init failed |

The file entries, `fs_mount` to `fs_delete`, add those of FAT32
([monitor/README.md](../monitor/README.md#files)):

| Error | Meaning |
|---|---|
| -16 | No FAT32 file system |
| -17 | FAT12, which is not supported |
| -18 | FAT16, which is not supported |
| -19 | exFAT, which is not supported |
| -20 | Not a valid name: empty, or longer than 255 characters; a path with a part that is empty, `.`, or `..`; for a new file also a name with a control code, one of `"*:<>?`, a backslash, or a vertical bar, or one that ends in a blank or a dot. A `/` separates the parts of a path, so it is no character of a name |
| -21 | No such file, or no such folder of its path |
| -22 | A directory, opened as a file, or a file used as a folder of a path |
| -23 | Too many open files: two are |
| -24 | Not an open file, or not one of the right kind |
| -25 | No such mode |
| -26 | The FAT is damaged: a cluster outside the volume, a chain shorter than the file, or a volume larger than its partition or the card |
| -27 | No such slot |
| -28 | The card has changed, and the mount was dropped |
| -29 | No folder `NICE` on the card, or the folder of the build |
| -30 | The card is full, or the folder has 65536 entries |
| -31 | The file is open: to write, or at all for a write or a deletion |
| -32 | The file is read-only |
| -33 | The current folder is not on the card, as after another card went in: `fs_chdir` of `/` sets `NICE` again |

The UDP entries, `udp_open` to `udp_close`, have their own
([monitor/README.md](../monitor/README.md#the-network)):

| Error | Meaning |
|---|---|
| -40 | No IP address: `NET_IP` is 0 |
| -41 | No such port: 0 to send to, or past 65535 |
| -42 | The endpoint is not open |
| -43 | More than 1472 bytes |
| -44 | No answer to ARP from the host, or from the gateway, or none for a host in another network |

The entries of the IP settings, DNS, and TCP, from `net_config` to
`tcp_listen`, return those of UDP too, -40, -41, and -44, and their own
([monitor/README.md](../monitor/README.md#tcp-and-dns)). `mon.h` names
them all:

| Error | Name | Meaning |
|---|---|---|
| -45 | `MON_E_NODHCP` | No answer from a DHCP server |
| -46 | `MON_E_NODNS` | No DNS server |
| -47 | `MON_E_DNSTIME` | No answer from the DNS server |
| -48 | `MON_E_DNSNAME` | No such name, no A record for it, or not a valid name |
| -49 | `MON_E_DNSFAIL` | The DNS server reported an error, or a truncated answer |
| -50 | `MON_E_THANDLE` | Not a handle, or a free one |
| -51 | `MON_E_TFULL` | Every handle is in use: 4 are |
| -52 | `MON_E_TSIZE` | A ring of fewer than 64 bytes, or a control block that is not aligned or lies below `0x40000` |
| -53 | `MON_E_TREFUSED` | The peer refused the connection |
| -54 | `MON_E_TRESET` | The peer reset the connection, or the IP address changed |
| -55 | `MON_E_TTIMEOUT` | No answer from the peer |
| -56 | `MON_E_TCLOSED` | The connection is closing, after `tcp_close` |
| -57 | `MON_E_TEOF` | The peer has closed, and every byte is read |

The entries of TLS, 46 to 62 ([TLS](../monitor/README.md#tls)), have
their own:

| Error | Name | Meaning |
|---|---|---|
| -58 | `MON_E_NOTLS` | The ROM has no TLS image, as on the Nexys4DDR |
| -59 | `MON_E_TLSBUSY` | A TLS connection is open already |
| -60 | `MON_E_TLSCLOCK` | The clock of the time of day is not set |
| -61 | `MON_E_TLSPROTO` | The server broke the protocol, or offers nothing that the client takes |
| -62 | `MON_E_TLSALERT` | The server sent an alert |
| -63 | `MON_E_TLSTAG` | A record's tag does not fit: it was changed on the way |
| -64 | `MON_E_TLSROOT` | The certificates lead to no trusted root |
| -65 | `MON_E_TLSSIG` | A signature does not fit its key |
| -66 | `MON_E_TLSNAME` | The certificate is not for the host name |
| -67 | `MON_E_TLSDATE` | A certificate is not valid at the time of the clock |
| -68 | `MON_E_TLSCERT` | A certificate cannot be parsed, has a critical extension that the client does not know, or has a key that is neither RSA's nor ECDSA's on P-256 or P-384; the server's certificate is not for signatures or not for a server, by its `keyUsage` or `extendedKeyUsage`; or the server sent more than 15 KB of certificates |

The entries of SSH, 63 to 72 and 77 to 79
([SSH](../monitor/README.md#ssh)), return -58 too, and those of the server
and the client also the errors of TCP and their own:

| Error | Name | Meaning |
|---|---|---|
| -69 | `MON_E_SSHKEY` | No host key on the card, or one that is no Ed25519 key, has a passphrase, or is damaged |
| -70 | `MON_E_SSHPROTO` | The other side broke the protocol, or sent a packet too long |
| -71 | `MON_E_SSHALG` | The client and the server have no algorithm in common |
| -72 | `MON_E_SSHTAG` | A packet's tag does not fit: it was changed on the way |
| -73 | `MON_E_SSHTIME` | The handshake, or a later key exchange, took more than 30 seconds |
| -77 | `MON_E_SSHSIG` | A signature of Ed25519 does not fit, or the key is none: of `ed25519_verify`, or of the host that the client connects to |
| -78 | `MON_E_SSHAUTH` | The host refused the client's login, its channel, or its shell, or the user's name is empty or longer than 64 bytes |
| -79 | `MON_E_SSHSTRICT` | The other side has no strict key exchange, the protection against the Terrapin attack |

The entries of HTTP, 73 to 76 ([HTTP](../monitor/README.md#http)), return
those of DNS, TCP, and TLS, and their own:

| Error | Name | Meaning |
|---|---|---|
| -74 | `MON_E_HTTPURL` | The URL is not `http://` or `https://`, has no host or a port that is none, or is longer than 527 bytes |
| -75 | `MON_E_HTTPBAD` | The answer is not HTTP, or its chunks are damaged |
| -76 | `MON_E_HTTPSHORT` | The server closed before the end of the headers or the body |

`MON_E_PORT`, -41, is also a port of `tcp_listen` that is 0, past 65535, or
4510, the port of remote control.

## Programs in the ROM

A program can also be the ROM of a core file (see "Building your own ROM"
in the [README](../README.md#building-your-own-rom)). It must do three
things:

- **Fit in the ROM**, which is 64K words on the MEGA65, at
  `0x0000`–`0xFFFF`, and 32K on the Nexys4DDR, at `0x0000`–`0x7FFF`.
- **Keep its stack and its variables in the RAM**, at `0x40000` or above
  ([SYSTEM.md](SYSTEM.md#stack-heap-and-variables)), as a write to the
  ROM is dropped. With a stack in the ROM, as `hello.nasm` of nice_cpu
  has at `0x1000`, a pushed return address is lost and reads back as 0,
  and the program starts over, forever.
- **In C, be built with `nicebuild.py --ram ADDR`.** A C program keeps
  its data in its image, which would be in the ROM too, and `--ram`
  puts the words it writes in the RAM from `ADDR` (nice_cpu's
  `translator/README.md`). The monitor itself has no C.

The layout follows QNICE-FPGA, whose monitor is in the ROM at
`0x0000`–`0x7FFF`, but its programs load at `0x40000`, the RAM's first
word, as nice_cpu's `runtime/ABI.md` has them.
[`sim/rom.nasm`](../sim/rom.nasm) is a small example, a greeting, and
the boards' ROM, `build/rom.bin`, is a larger one: three images,
assembled apart, the monitor's at `0x0000`
([monitor/](../monitor/README.md)), BASIC's at `0x2800`
([basic/](../basic/README.md)), and, on the MEGA65 alone, the TLS
image at `0x8000` ([tls/](../tls/README.md)), which `rom.mk` joins.
