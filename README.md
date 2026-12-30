# NiceMonMEGA65

[![CI](https://github.com/MJoergen/NiceMonMEGA65/actions/workflows/ci.yml/badge.svg)](https://github.com/MJoergen/NiceMonMEGA65/actions/workflows/ci.yml)

BASIC on the NICE CPU on the MEGA65, with remote control from a PC

![BASIC's READY. after a program that times a loop of a million](doc/images/basic.png)

A program typed at BASIC's `READY.`, which times an empty `FOR` loop
of a million. `TI` counts microseconds, so it prints the seconds. The
picture is the screen of a MEGA65 R6, which runs the loop in about 3
seconds, drawn by `tools/screenshot.py`.

This project runs the [NICE CPU](https://github.com/MJoergen/nice_cpu) on
the [MEGA65](https://mega65.org/) (R3 and R6), a modern FPGA computer in
the form of a Commodore 65. Like the Commodore, it starts into BASIC. A
line typed with a number is a line of the program, and a line without
one runs at once. BASIC has numbers and strings, arrays, and programs
with loops, functions, and procedures. It has a screen editor, files on
the SD card, the network, sprites, and sound: an FM synthesizer that
plays music, and samples. A program catches its errors with `TRAP`,
and `LIST` shows it indented and in colors
([basic/README.md](basic/README.md)).
A BASIC program is kept as its text, a `.BAS` file, which an editor on
a PC opens too.

The system shows a screen of 80×32 characters on HDMI and VGA, reads
the keyboard, and plays sound on the audio jack and over HDMI
([doc/SYSTEM.md](doc/SYSTEM.md)). NICE is a 32-bit CPU with its own
instruction set, assembler, C toolchain, and emulator, `niceemu`, so
programs in NICE assembly or C run on the board too, as they run in
`niceemu` ([Writing programs](#writing-programs)). The system also
builds for the Digilent Nexys4DDR (see
[synth/](synth/README.md#the-nexys4ddr)).

A few words come up throughout:

- A **core** is the MEGA65's word for a design in its FPGA, which turns
  it into another computer. This project is one, and a core file
  (`.cor`) holds it. The other documents also call the NICE CPU itself
  "the core"; this one says "the processor".
- **BASIC** is in the ROM, beside the **monitor**, the program that
  the system starts with. The monitor starts BASIC, and has the
  routines for the screen, the files, and the network that BASIC and
  programs in machine code call ([monitor/](monitor/README.md)).
- **[Remote control](doc/DEBUG_LINK.md)** lets a PC load, run, pause,
  step, and inspect programs on the board, over its Ethernet port or its
  serial port. It is nice_cpu's
  [debug link](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md).
- The **console** is a program's text input and output. The output goes
  to the PC, over the same connection as remote control, and the input
  comes from the PC and from the keyboard. BASIC's lines come from both.

There are three ways to use the system:

- [On its own](#on-its-own), as a MEGA65 with a keyboard and a screen,
  and no cable to a PC. The MEGA65 starts the core from its flash, and
  BASIC loads programs from the SD card. MEGA+HELP brings up a
  [debugger](#the-on-board-debugger) on the screen.
- [Over Ethernet](#over-ethernet), where a PC on the network types
  programs into BASIC, loads programs by remote control, talks to them,
  and debugs them.
- [Over the serial port](#over-the-serial-port), where a PC does the
  same, with the same tools. This needs a JTAG cable.

## Quick start

1. Download the core file for your board from the latest
   [release](https://github.com/MJoergen/NiceMonMEGA65/releases):
   `nicemon-TAG-r6.cor` for the R6, or `nicemon-TAG-r3.cor` for the R3
   and R3A, where TAG is the release, such as `V4.1`. A core file holds
   its board revision, so use the one for yours.
2. Copy it to the SD card, and hold No Scroll while you switch the MEGA65
   on. MEGAFLASH, the MEGA65's core menu, appears. Let it write the core
   file into a free slot of the flash.
3. Start the system from that slot. The screen shows the banner and
   BASIC's `READY.`. Type the program of the picture above, each line
   followed by RETURN, and then `RUN`. `HELP` lists the statements.
4. For more programs, download `examples-TAG.zip` from the same
   release. On an SD card, make the folder `NICE`, and inside it a
   folder `EXAMPLES`, and copy the zip's files into that (see
   [The SD cards](#the-sd-cards)). Put the card in the board, and type
   `RUN "EXAMPLES/CHESS"` and RETURN.
   [The examples](#the-examples) says what each one does.

## On its own

With nothing connected but a screen, the MEGA65 starts BASIC from the
ROM. It shows its version and `READY.`, and takes a line at a time. A
line that starts with a number is kept as a line of the program, in
the order of the numbers. Any other line runs at once, such as
`PRINT 2 + 3` or `RUN`.

| Statement | What it does |
|---|---|
| `HELP` | Lists the statements, a page at a time |
| `LIST`, `RUN`, `NEW` | Shows the program, runs it, or deletes it |
| `AUTO`, `RENUMBER` | Types the number of each line before it, or numbers the lines again |
| `SAVE "NAME"`, `LOAD "NAME"` | Saves the program to the SD card as the text `NAME.BAS`, and loads it |
| `RUN "NAME"` | Loads a program from the SD card and runs it |
| `DIR` | Lists the files on the SD card |
| `CD "NAME"`, `CD ".."` | Goes into a folder of the SD card, and back out of it |
| `DELETE "NAME"` | Deletes a file on the SD card |
| `TYPE "NAME"` | Shows a text file on the SD card, a page at a time |
| `DIS "NAME"` | Shows the instructions of a program on the SD card, a page at a time |
| CTRL-C | Stops a program, and `CONT` goes on |

Keywords are in either case, and numbers in decimal, or in hex after
`0x`. [basic/README.md](basic/README.md#the-statements) has the others:
the strings, the data files, `HTTP$`, UDP, and TCP, the colors, the cursor,
the pictures, `GRAPHIC` and `DOT`, the sprites, and the sound, `PLAY`,
`SOUND`, and `SAMPLE`.

The screen is the editor. The cursor keys move over the lines on it,
and RETURN takes the line that the cursor is in, so a line that `LIST`
showed is changed and entered again with the cursor up to it, the
change, and RETURN. The rows that leave the top of the screen are
kept: CRSR↑ at the top row brings them back a row at a time, and CTRL
and MEGA with CRSR↑ a page at a time
([basic/README.md](basic/README.md#the-statements)).

`TI` is the time since the board started, in microseconds, so a
program times itself, as the one in the picture does. A statement takes
some 3 to 10 microseconds on the R6, and the sieve of Eratosthenes up
to 8191 about 0.4 seconds ([doc/BASIC.md](doc/BASIC.md#the-benchmarks)).

The ROM can also hold a program of your own (see
[Building your own ROM](#building-your-own-rom)).

### The examples

Each release has `examples-TAG.zip`, with BASIC programs, the `.bas`
files, and programs in machine code, the `.bin` files. The BASIC ones
are in [examples_basic/](examples_basic/README.md):

| Program | What it is |
|---|---|
| `chess.bas` | A chess program in BASIC alone, which plays a legal game against you or against itself |
| `connect4.bas` | Connect Four in BASIC alone, for two players, or against the computer |
| `gomoku.bas` | Gomoku, five in a row on a board of 15 by 15, in BASIC alone, for two players, or against the computer |
| `hex.bas` | Hex, on a board of 11 by 11 hexagons, in BASIC alone, for two players, or against the computer |
| `twinkle.bas` | Twinkle, Twinkle, Little Star on two voices and a bass drum, with `PLAY`, and its verse on the screen |
| `tunes.bas` | Two more tunes on two voices and a bass drum, The Wellerman and Ievan Polkka |
| `mandelbrot.bas` | The Mandelbrot set in the MEGA65's chunky mode, 160×128 pixels |
| `mandelfn.bas` | The same picture, 5 times as fast, with its inner loop a function that `COMPILE` turns into machine code |
| `mandelc.bas` | The same picture, 6 times as fast, with its inner loop in C, `mandelc.bin`, that it calls with `USR` |
| `tennis.bas` | A tennis game against the computer, or for two players, on one board or on two over the network or the Internet |
| `maze.bas` | A game in a maze, against the clock, in three levels, after QNICE-FPGA's `maze2d.c` |
| `billiard.bas` | A billiard table with 16 balls, on the MEGA65: aim, shoot, and pot them |
| `weather.bas` | A weather display, which fetches the weather of a place from the Internet with `HTTP$`, with the news of the BBC under it, over HTTPS |
| `sieve.bas` | Counts primes in BASIC, then again as a function that `COMPILE` turns into machine code, and with a routine of machine code that it calls with `USR`, and compares the times |

Copy the zip's files into a folder of the card, such as `EXAMPLES`
inside `NICE`. `RUN "EXAMPLES/CHESS"` runs a program there, and BASIC
adds the `.BAS`. It also goes into the folder, so the next one is
`RUN "TENNIS"`, with its name alone, and `DIR` lists them all.
`LOAD "CHESS"` loads a program, to list it and change it first.
`weather.bas` needs the Ethernet port on a network with a DHCP server.
`sieve.bas` and `mandelc.bas` load their routines of machine code,
`sieve.bin` and `mandelc.bin`, so they need those files beside them.

The `.bin` files are programs in C, from
[examples_c/](examples_c/README.md), and in NICE assembly, from
[examples_nasm/](examples_nasm/README.md). Some run under BASIC, from
the card: `RUN "SOUND.BIN"` plays a scale, and `RUN "WEATHER.BIN"` is
the weather display written in C. The others run on their own, loaded
by remote control ([Writing programs](#writing-programs)). Each
folder's README says which.

### More programs

Some larger programs have repositories of their own. They run under
BASIC, from the card. Each release of one has its files for the
MEGA65. Most releases are an archive, a `.tar.gz` file, to unpack on a
PC, and some keep the MEGA65's files in the archive's folder `mega65`.
Copy them into the folder `NICE`, and `RUN` the one that the table
names. TAG is the release, such as `V1.2`.

| Program | What it is | Start it with |
|---|---|---|
| [nice_chess](https://github.com/MJoergen/nice_chess) | A chess engine in C, with the board on the screen | `RUN "nice_chess-TAG.bin"` |
| [nice_othello](https://github.com/MJoergen/nice_othello) | An Othello engine in C, which learned to play by playing itself | `RUN "nice_othello-TAG.bin"` |
| [nice_touchdown](https://github.com/MJoergen/nice_touchdown) | TouchDown, a game of pawns on boards from 4×4 to 12×6, against an engine | `RUN "touchdown.bin"` |
| [nice_mandelbrot](https://github.com/MJoergen/nice_mandelbrot) | The Mandelbrot set in C, in the bitmap mode | `RUN "nice_mandelbrot_1.3.bin"`, with the release's version |
| [nice_mp3](https://github.com/MJoergen/nice_mp3) | An MP3 player, which browses the card's folders and plays MP3 and WAV files | `RUN "MP3"` |

Each program's README says what it needs, and which of its files run
on the Nexys4DDR.

### The SD cards

BASIC reads and writes files on FAT32 cards, in the folder `NICE` of
the root directory, with `DIR`, `LOAD`, `SAVE`, and `DELETE`. To run a
program from a card:

1. On a PC, make the folder `NICE` on the card, and copy the program's
   `.bas` file into it. BASIC never makes the folder, and fails on a
   card without it, as a card may be shared with other cores, each
   with a folder of its own. With no PC slot, `make sdcard CMD=mkdir`
   makes it by remote control, on a card that has FAT32, and
   `make sdcard CMD="--slot 0 format"` formats a card as FAT32 with
   the folder, erasing all of it.
2. Put the card in the board, and type `RUN "NAME"`.

On the MEGA65, slot 0 is the microSD slot at the back, and slot 1 the
full-size slot underneath. BASIC takes the card in slot 0, or the one
in slot 1 when slot 0 is empty. The card in slot 1 holds the MEGA65's
system files: a program that writes there can damage them, so test one
on a card of its own in slot 0. On the Nexys4DDR, slot 0 is its microSD
slot.

A PC reaches the card by remote control too, with no card reader:
`make sdcard ETH=192.168.1.65 CMD=ls` lists `NICE`, `CMD="get NAME"`
copies a file off the card, `CMD="put FILE"` writes one,
`CMD="del NAME"` deletes one, `CMD=mkdir` makes the folder `NICE`, and
`CMD="--slot N format"` erases the card and writes a new FAT32.
The board goes on running: after a write, the monitor reads the card
again, and a BASIC program in memory stays
([tools/README.md](tools/README.md#nicemonpy-sd)). On Linux,
`make sdnbd ETH=192.168.1.65` serves the whole card as a disk, which
`nbd-client` connects and the PC mounts as a folder, for the file
manager, while the processor is held in reset
([tools/README.md](tools/README.md#nicemonpy-nbd)).

Files may be in folders inside `NICE` too: `RUN "GAMES/CHESS"` runs
one, and `DIR "GAMES"` lists the folder. `CD "GAMES"` goes into the
folder, which is then the current folder: `DIR`, `LOAD`, `SAVE`, and
the others work there, so `RUN "CHESS"` runs the same program, and a
program finds the files beside it by their names alone. `CD ".."` goes
back out, `CD "/"` back to `NICE`, and `CD` alone shows where you are.
`RUN` and `LOAD` of a program in a folder go into it too, so after
`LOAD "GAMES/CHESS"`, `SAVE "CHESS"` writes the same file, and the
next program there is `RUN "PONG"`. `RUN "GAMES/PONG"` would then look
for a folder `GAMES` inside `GAMES`. A name that starts with a `/`,
such as `RUN "/GAMES/PONG"`, starts in `NICE`, wherever you are. BASIC
makes no folder. A PC makes one, or
`make sdcard ETH=192.168.1.65 CMD="mkdir GAMES"`, and
`CMD="rmdir GAMES"` deletes one that is empty.

A BASIC program reads and writes files of its own with `DOPEN#`,
`PRINT#`, `INPUT#`, and the others
([basic/README.md](basic/README.md#data-files)). A program in machine
code uses the monitor's routines
([monitor/README.md](monitor/README.md#files)), or drives the SD card
controller itself, a sector of 512 bytes at a time.
[SYSTEM.md](doc/SYSTEM.md#the-sd-card-slots) has the details, and the
limits of the R3.

### A new BASIC

BASIC is the upper part of the ROM, and on the MEGA65 a card can bring
a newer one, with no new core file. The Nexys4DDR's ROM takes no
writes, so it always runs its bitstream's BASIC. The BASIC file of
V4.1 fits a core of V4.0.2 or later. An older core passes over it,
as it lacks entries that this BASIC calls, and a core of V4.0 or later
passes over the files of V3.5 and before, as the monitor's memory
changed. Then the core runs its own BASIC. The high-resolution mode is
in the core, so on a core of V4.0.2 this BASIC's `GRAPHIC 3` is the
error `No graphics`. Each release has its BASIC as a file of its own,
such as `BASIC-V4.1.ROM`.
To use it:

1. Copy the file into the folder `NICE` of a card. Older ones may stay
   there, as the monitor takes the highest version.
2. Switch the board off and on. The monitor loads the file and names
   it, `BASIC-V4.1.ROM from card 0`, before the banner, which shows
   both versions: `NiceMon V4.0.2, BASIC V4.1`.

The monitor checks the file first. One that fails, such as a file cut
short, gets a line that says why, and the next highest version is
tried; with none, the core's own BASIC runs. A BASIC older than the
core's runs too, with a note. The monitor loads only after the board
is switched on: the reset button and `SYS 0` keep the BASIC that runs.

If a BASIC from a card hangs at its start, take the card out and
switch the board off and on, so that the core's own BASIC runs. Then put
the card back, and remove the file with `DELETE "BASIC-V4.1.ROM"`.

Over the network, `tools/nicemon.py load --eth 192.168.1.65 --basic
BASIC-V4.1.ROM` puts a BASIC into the ROM at once, until the board is
switched off ([tools/README.md](tools/README.md#loading-basic-into-the-rom)).

### The on-board debugger

MEGA+HELP brings up the debugger, with no cable and no PC. On the
Nexys4DDR the key is Scroll Lock. The debugger shows a strip of four
rows over the bottom of the program's screen, or its top after F8, and
the keyboard is the debugger's until MEGA+HELP is pressed again. The program keeps running until F3
pauses it.

![BASIC running the loop of the picture above, paused, with the debugger's strip](doc/images/debugger.png)

BASIC in the loop of the picture at the top, paused on the R6, as F3
pauses it. `tools/screenshot.py --debugger` drew it over the link, with
the strip laid out as the board lays it out. The strip shows the processor, which runs
BASIC's interpreter, not the lines of BASIC's program.

The strip shows:

- The registers R0 to R15, live while the program runs.
- The state of the program, the PC, the instruction word there, and the
  flags of the status register.
- The instruction at the PC, decoded in the assembler's syntax.
- The keys.

| State | What it means |
|---|---|
| `RUNNING` | The program runs |
| `PAUSED` | The program is paused |
| `BRK n` | The program stopped at breakpoint n |
| `WCH n` | The program stopped at watchpoint n, which only a PC sets |
| `HALTED n` | The program halted: n is 1 after `HALT`, and 2 after a reserved control word |
| `RESET` | The processor is held in reset |

| Key | Action |
|---|---|
| F1 | Step: one instruction of a paused program |
| F3 | Pause, or go on |
| F4 (SHIFT and F3) | Restart the program from address 0 |
| F5 | The settings page, on or off |
| F8 (SHIFT and F7) | Move the strip between the bottom and the top |
| F11 | The page of memory, on or off |
| F12 (SHIFT and F11) | Keep the strip up after MEGA+HELP, or not |
| MEGA+HELP | Back to the program, which gets its keyboard again |

**The page of memory** (F11) replaces the program's screen with a
window on the memory. The cursor keys move through it, CTRL and MEGA
with CRSR up or down a page at a time, and CLR/HOME to the window's
first word. Hex digits and RETURN write a word at the cursor, `a` and
an address move the window there, `b` sets a breakpoint at the cursor
or clears it, and ESC leaves. The program stops at a breakpoint, and
the strip says `BRK n`.

**The settings page** (F5) shows the IP address, the MAC address, the
TCP port, and the serial port's baud rate, as `192.168.1.65`,
`02:4E:49:43:45:06`, `4510`, and `230400`. CRSR up and down choose a
setting, and you type the new value as it is shown, or step through the
baud rates with CRSR left and right; RETURN writes it. The program must
be paused, halted, or held. A new address breaks a PC's TCP connection,
and a new rate cuts off a PC on the serial port until it follows with
`--baud`; a reset brings back 230400.

**Keeping the strip** (F12): with `keep strip: on`, the strip stays on
the screen when MEGA+HELP goes back to the program. It shows the
registers live while the keys are the program's, and a halt or a
breakpoint brings the debugger back.

The debugger cannot load a program. That takes BASIC, or a PC
over [Ethernet](#over-ethernet) or the
[serial port](#over-the-serial-port), which keeps its connection while
the debugger is up. [DEBUGGER.md](doc/DEBUGGER.md) has the design.

## Over Ethernet

Remote control runs over the board's Ethernet port, on TCP port 4510. A
PC on the network may then load, run, and debug programs, with no JTAG
cable. Remote control has no password, and the board gets an IP
address from the network on its own
([Giving the board an address](#giving-the-board-an-address)), so plug
the cable only into a network you trust.

The tools on the PC, such as `tools/nicemon.py`, are in this
repository, and [tools/README.md](tools/README.md#setting-up) says how
to set them up.

### Giving the board an address

After a reset the board has no IP address, but it has a MAC address,
the address of its Ethernet port on the local network. That is
`02:4E:49:43:45:06` on the R6, `02:4E:49:43:45:03` on the R3, and
`02:4E:49:43:45:0A` on the Nexys4DDR. The 2 of the first byte marks an
address that is set locally, not one that a maker of network cards was
given. The next four bytes spell `NICE` in ASCII, and the last one is
the board.

The board asks the network's DHCP server for an IP address on its own,
in the background, while BASIC waits for a line or runs a program. When
the server answers, a few seconds after the reset, BASIC shows the
address after `READY.`:

    READY.
    IP address 192.168.1.65 from DHCP

Without a cable or a server, nothing is shown, and the board asks
again, less and less often. BASIC's statements also set an address:

| Statement | What it does |
|---|---|
| `IP "192.168.1.65"` | Sets the IP address; `IP` alone shows it |
| `DHCP` | Gets an address from the network's DHCP server, and shows it with the mask, the gateway, the DNS server, the DHCP server, and the time server, if the network has one |
| `MAC "02:4E:49:43:45:01"` | Sets the MAC address; `MAC` alone shows it. A second board on the same network needs one of its own |

The board renews a DHCP lease while BASIC waits for a line or runs a
program, and while a program in machine code uses the network. One
that does not use the network renews nothing, so if it runs longer
than the lease, the server may give the address to another computer.
A fixed address outside the
server's range, or one that the server reserves for the MAC address,
avoids that.

The on-board debugger's [settings page](#the-on-board-debugger) (F5)
sets the addresses too.

### Loading a program from the network

Once the board has an address, `RUN "CHESS", "192.168.1.10"` loads a
program from a TFTP server on the network, and runs it, as `RUN` does
from the card, and `LOAD "CHESS", "192.168.1.10"` loads it. TFTP is a
simple protocol for fetching and sending files. `make tftpd` on a PC is
such a server: it serves `build/examples`, the examples that
`make examples` gathers, and `DIR "192.168.1.10", "*.BAS"` lists its
BASIC programs
([monitor/README.md](monitor/README.md#the-network), which also says
how to serve without root). `make tftpd ARGS=--write` also takes
files from the board: `SAVE "CHESS", "192.168.1.10"` writes the
program to the PC, and `BSAVE "DATA", 0x9000, 100, "192.168.1.10"`
writes words. TFTP has no login, so anyone who reaches the port may
write to the folder while `--write` is on.

### Typing a program from the PC

`tools/nicemon.py load --eth 192.168.1.65 --bas prog.bas` types a BASIC
program from the PC into BASIC, after a `NEW`, and runs it, with no
card and no server. `tools/nicemon.py run --eth 192.168.1.65 --bas
prog.bas` does the same, and prints on the PC what the program prints
([tools/README.md](tools/README.md#running-a-basic-program)).

### Setting the clock from the network

Once the board has an address, `NTP "", "+01:00"` sets
its clock from a time server on the internet, `pool.ntp.org`, or from
the network's own when DHCP names one. A time server gives UTC, the
time of no time zone, and the clock keeps local time. So the statement
takes the difference, local time less UTC: `+01:00` in Central Europe
in winter, and `+02:00` in summer. Without it, the clock is set to
UTC. A server's name or address comes first, in place of `""`, as in
`NTP "192.168.1.1", "+01:00"`.

On the MEGA65 the statement sets the real-time clock too, so the time
stays over a power cycle. The Nexys4DDR has no real-time clock, so
there `NTP` after each reset is the way to set the clock without a
PC ([basic/README.md](basic/README.md#the-statements)).

### Reading a web page

BASIC's `HTTP$` fetches a page from a web server and gives its text
as a string. After `DHCP`, which also gets the DNS server that finds
a server by its name:

    PRINT HTTP$("wttr.in", "/Copenhagen?format=3")

shows the weather of Copenhagen in one line. The first string is the
server, and the second the path of the page. A page that moved is
fetched from its new address. With `https://` before
the server, as in `HTTP$("https://wttr.in", "/Oslo?format=3")`, the
page comes encrypted over HTTPS, on the MEGA65. HTTPS checks the
server's certificates against the roots that the ROM trusts, which
most sites of the Internet lead to, and their dates, so the clock must
be set first, by `NTP` above or the real-time clock. A site with
another root fails with `No trusted root`, unless its root is a file
in the card's folder `NICE/ROOTS`
([basic/README.md](basic/README.md#tcp)). The text has 255 characters
at most. `URL$` encodes a part
of a path, such as the name of a place with a blank in it
([basic/README.md](basic/README.md#http)). `weather.bas`, in the
release's `examples-TAG.zip`, is a weather display written with it
([examples_basic/README.md](examples_basic/README.md#the-weather-display-in-basic)).

### Talking to a program

There are two ways to talk to a program on the board from a PC:

- `tools/nicemon.py mon --eth 192.168.1.65` is an interactive shell (see
  [Using the interactive shell](#using-the-interactive-shell)). At its
  prompt, it takes debug commands and shows the program's output, and
  `send TEXT` sends text to the program. Its `console` command passes
  your keys straight to the program, as a terminal does, until Ctrl-]
  returns to the prompt. There the Enter key is the board's RETURN,
  which runs BASIC's line.
- A plain client, such as `nc 192.168.1.65 4510`, is a terminal to the
  program. It sends each line you type to the program, or to BASIC,
  and shows what it prints. It has no remote control: it cannot load a
  program, pause it, or read its memory, and a message of the link
  shows in it as raw text, such as `h01#C9` when the program halts.

The other tools take `--eth 192.168.1.65` too
([tools/README.md](tools/README.md#over-ethernet)), and
[SYSTEM.md](doc/SYSTEM.md#the-ethernet-station) describes the
Ethernet station.

### The screen in a web browser

A PC on the network can show the board's screen in a web browser, and
type on the board, from another room:

    tools/nicemon.py view --eth 192.168.1.65

Then open `http://localhost:8080` on that PC. The page shows the text and
the graphics, but plays no sound. The tool pauses the program for about a
hundredth of a second, some 6 times a second, to read the screen.
[tools/README.md](tools/README.md#nicemonpy-view) has the keys and the
options.

### Logging in to a BASIC program

A BASIC program on the MEGA65 can serve `ssh` or PuTTY, such as a
bulletin board that people log in to. The connection is encrypted, and the
PC's terminal shows what the program sends. The board first needs a host
key of its own on the card, which `ssh-keygen` makes on the PC. The
program then listens with `TCP LISTEN#1, 2222, SSH`, and
`ssh -p 2222 anna@192.168.1.65` on the PC connects to it. Every client
gets in, so the program itself asks for a password, if it wants one.
[basic/README.md](basic/README.md#ssh) has the steps and a program.

A program can also be the client, and call such a program on another
board. This works on the Nexys4DDR too, with the file `SSH.BIN` of the
release on its card
([basic/README.md](basic/README.md#calling-a-host)).

### One connection at a time

The board serves one PC at a time. While a PC is connected, it has the
program's console and remote control to itself: what comes in on the
[serial port](#over-the-serial-port) is dropped, and all output goes to
the PC. When the PC disconnects, they go back to the serial port. The
[on-board debugger](#the-on-board-debugger) works beside the PC, which
keeps its connection while the debugger is up.

Ctrl-C ends `nc`. The program then reads the end of its input from the
PC, though the keyboard still types, until the program is started again
or a PC connects again. The board also keeps the closed connection, so
the serial port stays cut off until a tool connects from the same PC,
such as `tools/nicemon.py mon --eth 192.168.1.65`, or the board is reset. The
tools end their connections so that the serial port is back at once.

## Over the serial port

Remote control runs over the MEGA65's serial port too, its debug UART.
It needs the JTAG cable, whose USB port carries it.
`tools/nicemon.py mon --port /dev/ttyUSB1` is then the interactive shell, and a
terminal program, such as `picocom`, the plain client, as
[over Ethernet](#over-ethernet). The other tools take `--port` too. To
set them up, see [tools/README.md](tools/README.md#setting-up).

The port runs at 230400 baud, 8-N-1, after reset, which is the tools'
default on Linux and macOS alike. BASIC's `BAUD` sets another
rate, from 115200 to 2 Mbaud, which the tools then take with `--baud`
([DEBUG_LINK.md](doc/DEBUG_LINK.md#the-baud-rate)). On Linux, 2 Mbaud
loads a program about nine times as fast.

The serial port also gives the board its IP address without the
keyboard. Pause the processor, write the address to `0xFFFFFFB0`, the
first byte in bits 31..24, here 192.168.1.65, and go on:

    tools/nicemon.py mon --port /dev/ttyUSB1
    dbg> pause
    dbg> w FFFFFFB0 C0A80141
    dbg> go
    dbg> q

## Using the interactive shell

`tools/nicemon.py mon` takes the connection to the board as an option, as the
other tools do: `--eth` for the Ethernet port, or `--port` for the
serial port. One of the two must be given:

    tools/nicemon.py mon --eth 192.168.1.65
    tools/nicemon.py mon --port /dev/ttyUSB1

The shell is the same either way. It starts by printing the state of
the processor:

<pre>
$ <b>tools/nicemon.py mon --eth 192.168.1.65</b>
halted: HALT, ROM hidden, control 0000000a, link version 1.0, input free 2048
PC=0000000d
</pre>

The processor may be running, paused, at a breakpoint, held in reset,
halted, or held after a halt, with the reason. Then come whether the
ROM is hidden, the value of the control register, the version of the
link as major.minor, and the free bytes in the program's input buffer.
A paused or halted processor shows its PC too. The ROM is hidden when a tool has loaded a
program at address 0 in its place, to run it as the emulator does; the
reset button brings BASIC back.

Numbers are hex. These are the commands used most:

| Command | What it does |
|---|---|
| `help`, `help CMD` | Lists the commands, one on a line with what it does, or describes one in full |
| `status` | Prints the state again |
| `load FILE` | Loads a program at address 0, and leaves the processor held in reset |
| `go` (`g`), `pause`, `step N` (`s`) | Starts the program or goes on, pauses it, or runs N instructions of it |
| `b ADDR`, `bd N` | Sets a breakpoint, or disables it |
| `regs`, `r ADDR N` | Shows the registers, or N words of memory |
| `w ADDR WORD` | Writes a word of memory |
| `set Rn VALUE`, `pc ADDR` | Sets a register, or the PC, of a paused processor |
| `d ADDR N` | Disassembles N instructions |
| `send TEXT`, `console` (`c`) | Sends text to the program, or passes your keys to it until Ctrl-] |
| `quit` (`q`) | Leaves the shell, and the processor as it is |

The program's output and the link's messages, such as
`[paused, PC=...]`, are shown as they arrive. The shell is nice_cpu's
debugger, with the prompt `dbg>`, and its
[debugger/README.md](https://github.com/MJoergen/nice_cpu/blob/main/debugger/README.md#the-commands)
describes every command; [tools/README.md](tools/README.md#nicemonpy-mon) has
what the board adds, and a worked example, a session with a program in
NICE assembly.

## Writing programs

A BASIC program is its text. Type it on the board, or write it in an
editor on a PC as a `.bas` file, with a line number at the start of
each line, the keywords in either case. Then copy it to the card, serve
it with TFTP, or type it from the PC with `nicemon.py load --bas`
([Typing a program from the PC](#typing-a-program-from-the-pc)).
`SAVE` writes a program on the board as `LIST` shows it, which `LOAD`
reads back. [basic/README.md](basic/README.md) describes the
statements, and [examples_basic/](examples_basic/README.md#writing-programs-like-these)
how to write programs like the examples, and how BASIC calls a routine
of machine code where it is slow.

Programs in machine code are NICE assembly, or C, Rust, or Zig through
WebAssembly, built on a PC into `.bin` files, with the tools of this
repository (see [tools/README.md](tools/README.md#setting-up)). A `.bin` file is text,
one line for each word, with its address and its value in hex. There
are two kinds:

| | A program on its own | A program under the monitor |
|---|---|---|
| Built at address | 0 | `0x40000` |
| Loaded by | `tools/nicemon.py load`, which hides the ROM | BASIC's `LOAD` or `RUN`, from the card, a paste, or TFTP, or `tools/nicemon.py load --monitor` |
| It may use | The hardware's registers | Those, and the monitor's routines for the screen, the files, and the network |
| `printf` prints | To the PC | To the screen and the PC |
| In `niceemu` | It runs the same | It runs behind the monitor, joined into one file |

A program under the monitor returns to BASIC when it ends.
[PROGRAMMING.md](doc/PROGRAMMING.md) has how to write, build, and run
both, the C library, and the memory limits, and
[tools/README.md](tools/README.md#running-a-program-under-the-monitor)
has `nicemon.py load --monitor`. The examples in
[C](examples_c/README.md) and in
[NICE assembly](examples_nasm/README.md) are of both kinds.

### Building your own ROM

The ROM can hold a program of your own, built into a core file of your
own. There are two steps: first the program, then the core.

The program is
[NICE assembly](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md),
assembled with `niceasm` into a `.bin` file, like any other program:

    python3 nice_cpu/assembler/niceasm.py -o prog.bin prog.nasm

[PROGRAMMING.md](doc/PROGRAMMING.md#programs-in-the-rom) has the limits
of a program in the ROM. Try the program in `niceemu` first, as there
is currently no way to put a new ROM into the MEGA65 without building a
new core file.

Then build the core file with the program as its ROM:

    make cor ROM=prog.bin

That builds the cores of the R3 and the R6, with `prog.bin` in their
ROM in place of the monitor and BASIC. It needs Vivado and `coretool` (see
[synth/](synth/README.md)). The core files are
`synth/r6/build/NiceMonMEGA65-r6.cor` and
`synth/r3/build/NiceMonMEGA65-r3.cor`.

After that build, a change of the program needs no build from nothing:

    make cor ROMPATCH=prog.bin

puts the new `prog.bin` into the cores of the last build, in about a
minute each ([synth/](synth/README.md#a-change-of-the-rom-alone)).

## On the Nexys4DDR

A Nexys4DDR starts the system from its flash, as the MEGA65 does. Write
the release's `nicemon-TAG-nexys4ddr.bit` into the flash once, over the
board's USB cable, with
`make flash PORT=/dev/ttyUSB1 BIT=nicemon-TAG-nexys4ddr.bit`
(needs openFPGALoader). Set jumper JP1 (MODE) to QSPI. The board then
starts BASIC when it is switched on, with a USB keyboard in its
USB HID port (see [synth/](synth/README.md#building)). The keyboard's
layout is US English, or Danish while switch 15, the leftmost, is up
([SYSTEM.md](doc/SYSTEM.md#the-danish-layout)).

The board has less memory than the MEGA65, and no HDMI, pictures,
sprites, sample player, or real-time clock.
[SYSTEM.md](doc/SYSTEM.md#the-differences-between-the-boards) lists all
the differences.

## Documentation

- [doc/](doc/README.md) has the reference documents: how to write
  programs in machine code, the address map, remote control, and the
  differences from the emulator.
- [basic/README.md](basic/README.md) describes BASIC: its statements,
  its numbers, its strings, its programs, its files, its screen, and
  its sound.
- [examples_basic/](examples_basic/README.md),
  [examples_c/](examples_c/README.md), and
  [examples_nasm/](examples_nasm/README.md) have the examples, in BASIC,
  in C, and in NICE assembly.
- [monitor/README.md](monitor/README.md) describes the monitor: its
  routines for programs in machine code, the files, and the network.
- [tools/README.md](tools/README.md) describes the tools on the PC.
- [RELEASE_NOTES.md](doc/RELEASE_NOTES.md) has what changed in each
  release.
- [CONTRIBUTING.md](CONTRIBUTING.md) is for those who change this
  repository: the tests, the formal checks, and the board test.

## License

MIT, see [LICENSE](LICENSE), like the files copied from cmod-s7 and
MandelbrotMEGA65. The exceptions are the third-party files named in
[synth/README.md](synth/README.md):

- `synth/r3/max10.vhd` is GPL v3. It has no license header of its own, so
  this rests on its origin in the MEGA65 core.
- The HDMI output in `synth/mega65/hdmi/` is LGPL v3.
- The Spleen font in `src/video/font_pkg.vhd` is BSD 2-Clause, see
  `font/LICENSE.spleen`. The four diagonal arrows at `0x96` to `0x99`
  are not Spleen's, and come from nice_cpu's emulator, as the rest of
  the font does.

`src/kbd_m65.vhd` is written after the GPL v3 driver of MiSTer2MEGA65,
with the same timing on the pins but none of its code, and is MIT like the
rest of `src/`.
