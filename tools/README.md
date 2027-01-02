# The host tools

The tools run on the host, and control the board remotely over its
Ethernet port or its debug UART, with the debug link of
[DEBUG.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md).
They use only the Python standard library, and run on Linux and macOS, but
`nicemon.py flash` needs Linux, and pyftdi for the MEGA65.

## Setting up

BASIC needs no tools on a PC. They are for typing BASIC programs from
the PC, for building programs in machine code, and for remote control,
over Ethernet or over the serial port. They are all in this
repository. Clone it with the submodule, which has the assembler, the
emulator, and the C library:

    git clone --recurse-submodules https://github.com/MJoergen/NiceMonMEGA65.git

or, in an existing clone:

    git submodule update --init

The emulator, `niceemu`, is built with `make -C nice_cpu/emulator
build`, which needs Zig (see
[nice_cpu/emulator/](https://github.com/MJoergen/nice_cpu/blob/main/emulator/README.md)).

## The subcommands

`tools/nicemon.py` is the command that users run, with a subcommand for
each tool, which has a section of its own below, in this order:

    tools/nicemon.py load  --eth 192.168.1.65 [--monitor] prog.bin
    tools/nicemon.py load  --eth 192.168.1.65 --bas prog.bas
    tools/nicemon.py run   --eth 192.168.1.65 prog.bin
    tools/nicemon.py mon   --eth 192.168.1.65 [prog.bin]
    tools/nicemon.py view  --eth 192.168.1.65 [prog.bin]
    tools/nicemon.py sd    --eth 192.168.1.65 ls
    tools/nicemon.py nbd   --eth 192.168.1.65
    tools/nicemon.py flash --port /dev/ttyUSB1 (--bit f.bit | --cor f.cor --flash-slot N)
    tools/nicemon.py tftpd [--dir DIR]

- [nicemon.py load](#nicemonpy-load) loads a program into the board and
  starts it, or an image of BASIC into the ROM.
- [nicemon.py run](#nicemonpy-run) runs a program on the board and
  prints what `niceemu` prints, for diffing.
- [nicemon.py mon](#nicemonpy-mon) is an interactive shell on the link.
- [nicemon.py view](#nicemonpy-view) shows the board's screen in a web
  browser, and types on the board from there.
- [nicemon.py sd](#nicemonpy-sd) lists, copies, writes, and deletes
  the files of the board's SD card.
- [nicemon.py nbd](#nicemonpy-nbd) serves the board's SD card as a disk
  of a Linux PC.
- [nicemon.py flash](#nicemonpy-flash) writes the flash that a board
  starts from.
- [nicemon.py tftpd](#nicemonpy-tftpd) serves files to BASIC's `LOAD`
  and `DIR`.

[hwtest.py](#hwtestpy) tests the board, and [the other
tools](#the-other-tools) test the tools and build releases. The modules
that are not commands of their own, those of the subcommands among
them, are in `tools/lib/`, which [lib/README.md](lib/README.md)
describes.

| Tool | What it does |
|---|---|
| `nicemon.py` | The front end, with the subcommands below. |
| `hwtest.py` | Programs the FPGA with openFPGALoader and tests the system on the board. |
| `linktest.py` | Checks `nicemon.py run` and `mon`, and the link on `niceemu --link` against plain `niceemu`, without a board. |
| `screenshottest.py` | Checks `screenshot.py` against `niceemu --snap`, in each mode and with the sprites, and its pictures of a board on `niceemu --link`, without a board. |
| `viewtest.py` | Checks `nicemon.py view` and its page's drawing on `niceemu --link`, without a board. It needs Node.js for the drawing. |
| `sdtest.py` | Checks `nicemon.py sd` and `nbd` on `niceemu --link` with images of a card, without a board. |
| `tftptest.py` | Checks `nicemon.py tftpd`, and BASIC's TFTP in `niceemu` against it, without a board. |
| `tcptest.py` | Checks the monitor's TCP in `niceemu` against `tcppeer.py`, and its timers with `--step-time`, without a board. |
| `httptest.py` | Checks the monitor's HTTP client in `niceemu` against `tcppeer.py` and the TLS servers of `tlspeer.py`, without a board. It needs Python's `cryptography`. |
| `tlstest.py` | Checks the ROM's TLS client, and BASIC's TLS, in `niceemu` against the TLS servers of `tlspeer.py`, without a board. It needs Python's `cryptography`. |
| `sshtest.py` | Checks the ROM's SSH server in `niceemu` against the SSH clients of `sshpeer.py` and OpenSSH's `ssh`, without a board. It needs Python's `cryptography`, `ssh`, `ssh-keygen`, and mtools. |
| `sshcltest.py` | Checks the ROM's SSH client in `niceemu` against the SSH hosts of `sshpeer.py` and OpenSSH's `sshd`, without a board. `make sshtest` runs it too. |
| `ssh_image.py` | Adds the checksum to `SSH.BIN`, the SSH client for the Nexys4DDR, after assembly, and checks one. |
| `weathertest.py` | Checks the weather display, `examples_c/weather.c`, and its BASIC version, `examples_basic/weather.bas`, in `niceemu` against `tcppeer.py`, without a board. |
| `cosimtest.py` | Checks `nicemon.py run` and the RTL on `make cosim` against plain `niceemu`, without a board. |
| `romsize.py` | Measures the words of the ROM and of the demo, and writes or checks their tables in `monitor/INTERNALS.md`, `basic/README.md`, `tls/README.md`, and `demo/README.md`. |
| `ram_map.py` | Checks the tables of the monitor's RAM and BASIC's in `monitor/INTERNALS.md` and `basic/INTERNALS.md` against the sources. |
| `basic_rom.py` | Fills in the header of BASIC's image after assembly, and checks an image, such as a `BASIC*.ROM` file for a card. |
| `basic_help.py` | Encodes the lines of BASIC's `HELP`, `basic/help.txt`, by pairs, as assembly for BASIC's image. |
| `screenshot.py` | Runs a program in `niceemu` and draws its screen as a PNG picture, as the display shows it, in its mode and with its sprites, and with `--debugger` the on-board debugger's strip over its last rows. With a link option, it draws a board's screen, read over the link. |
| `noise.py` | Records the raw samples of the board's source of noise, the XADC, and estimates their min-entropy. |
| `bump.py` | Moves nice_cpu to a tag, builds the R6 and Nexys4DDR bitstreams, and writes the badge files and `verified.json`. |
| `release.py` | Builds, tests, and stages a release, and publishes it with `--publish` (see [RELEASE.md](../doc/RELEASE.md)). |

## nicemon.py

`nicemon.py --help` lists the subcommands, and `nicemon.py SUBCOMMAND
--help`, or `nicemon.py help SUBCOMMAND`, gives a subcommand's usage, a
short description, and its options. Each subcommand is a module of
`tools/lib/`, which the others import as a library, and which
`nicemon.py` imports only when its subcommand runs, so that only `flash`
needs pyftdi, and whose header says more. The name is that of the project and
of `src/nicemon.vhd` too, and matches nice_cpu's `nicedbg`, `nicelink`,
and `nicebin`.

The subcommands look like one command:

- Errors, warnings, and progress go to stderr, each line after
  `nicemon.py SUBCOMMAND: `. stdout carries only the console and the
  data that a subcommand prints: `run`'s output, `sd ls`, and
  `sd get NAME -`, so it can be piped.
- The exit status is 0 for success, 1 for an error of the board, the
  link, or a file, 2 for an error of the command line, 130 after
  Ctrl-C, and 141 when stdout closes early, as with
  `nicemon.py sd ls | head`. `run` exits with the program's status
  instead, and with 1 for an error of the command line, as `niceemu`
  does (see [Exit status](#exit-status)).
- The help of each subcommand gives each option's text in lower case,
  with its default in parentheses. The link's options are a group of
  their own, "the link", with the same text in every subcommand.
- `nicemon.py --version` prints the tags of this repository and of
  nice_cpu, from `git describe`, such as
  `nicemon.py V4.1.1, nice_cpu V4.1`.

`tools/lib/cli.py` has the messages, the exit codes, and the `--listen`
option that `nbd` and `tftpd` share.

## The line

The board's line carries the program's console both ways, and the
packets of the debug link between its bytes (see
[DEBUG_LINK.md](../doc/DEBUG_LINK.md)). The line is a TCP
connection to the board's Ethernet port, or its debug UART, which needs
a JTAG cable. The tools use the link, and `niceemu --link` serves the
same link, so the tools drive the emulator as they drive the board.
When they connect, the tools read the link's version, and stop on a
major other than 1, which they do not know ([DEBUG.md §9](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#9-versions)).

`load`, `run`, `mon`, `view`, `sd`, and `nbd` take the line as an option, shown
as `(link)` in their usage, one of:

- `--eth HOST[:PORT]` for the board's Ethernet port (see
  [Over Ethernet](#over-ethernet)), such as `--eth 192.168.1.65`.
- `--port DEVICE [--baud N]` for its serial port (see
  [The serial port](#the-serial-port)), such as `--port /dev/ttyUSB1`.
- `--tcp [HOST:]PORT` for `niceemu --link` (see
  [Without a board](#without-a-board)).
- `--cosim PORT` for the simulated system of `make cosim` (see
  [On the simulated board](#on-the-simulated-board)), at about 250 UART
  bytes a second.

`flash` and `hwtest.py` take `--port` alone, and `hwtest.py`'s `--eth`
tests the Ethernet port beside it.

`make` has a target for each subcommand, which runs `nicemon.py`:
`make load`, `make run`, `make mon`, `make view`, `make sdcard`,
`make sdnbd`, `make flash`, and `make tftpd`. Those of the line take
`ETH=192.168.1.65` for the Ethernet port, or `PORT=/dev/ttyUSB1` for
the serial port, and one of the two. They pass `ARGS=` on to the
subcommand, and `ARGS="--tcp 4000"` drives `niceemu --link 4000`
instead of the board. Each section below names its target.

### Over Ethernet

The board serves remote control on TCP port 4510 of its Ethernet
station, once it has an IP address
([DEBUG_LINK.md](../doc/DEBUG_LINK.md#the-debug-link-over-tcp)). After reset it
has none, and the monitor gets one from the network's DHCP server on
its own, and shows it after BASIC's `READY.`
([README](../README.md#giving-the-board-an-address)). BASIC's `IP`
sets another, `IP "192.168.1.65"`, and the demo's F11 does
too: I types a new IP address. Then use `--eth` with any tool:

    tools/nicemon.py run --eth 192.168.1.65 prog.bin

`--eth HOST:PORT` names another port. A plain TCP client, such as
`nc -N 192.168.1.65 4510`, shows the program's console. It sends each
line you type, and Ctrl-D sends a break, which ends the line's input
(`-N` makes the end of stdin a half-close, which the board takes as a
break). The board keeps the connection after that, so Ctrl-C then ends
`nc`.

The board serves one host at a time. While a host is connected over
Ethernet, the UART carries no link: its bytes are dropped. A new
connection from the same host replaces the old one. The tools end their
connection with a reset, so that the UART has the link again at once;
after `nc`, the UART has it again when a tool connects from the same
host, or after a reset of the board. The link has no password, and the
monitor gets an IP address from DHCP on its own, so plug the cable
only into a network you trust.

### The serial port

The MEGA65's debug UART runs at 230400 baud, 8-N-1, after reset, the
tools' `--baud` by default, or at the rate written to `0xFFFFFF9F`
([doc/DEBUG_LINK.md](../doc/DEBUG_LINK.md#the-baud-rate)), which `--baud` must
match. It needs the JTAG cable, whose USB port carries it. It is usually the serial device
`/dev/ttyUSB1`. Give it to the tools with `--port`, or to `make` with
`PORT=`, and open it in your terminal program. On
macOS, use the `/dev/cu.*` device, as a `/dev/tty.*` device blocks on
open. The port must not be open in a terminal while a tool runs.

A terminal program, such as `picocom`, shows the program's console:
`picocom -b 230400 /dev/ttyUSB1`. In picocom,
`Ctrl-A Ctrl-\` sends a break, which ends the line's input; the
keyboard's goes on.

The debug link on the serial port gives the board an IP address too,
with no key typed. The core is paused for the write, as the link
reaches only its own registers while the core runs:

    tools/nicemon.py mon --port /dev/ttyUSB1
    dbg> pause
    dbg> w FFFFFFB0 C0A80141
    dbg> go
    dbg> q

### Without a board

`--tcp PORT` drives `niceemu --link PORT` instead of the board, which
checks the tools and the link against the plain emulator:

    nice_cpu/emulator/zig-out/bin/niceemu --link 4000 &
    tools/nicemon.py run --tcp 4000 prog.bin

`--tcp HOST:PORT` reaches a `niceemu` on another computer, which serves
the link on an address other than 127.0.0.1. An IPv6 HOST goes in
brackets, as for `niceemu --link`:

    niceemu --link 0.0.0.0:4510 prog.bin       # on emuhost
    tools/nicemon.py mon --tcp emuhost:4510    # on your own computer

The link has no authentication: anyone who reaches the port can read
and write the emulator's memory. Serve it beyond 127.0.0.1 only on a
trusted network. Elsewhere, forward the port over SSH instead:

    ssh -L 4510:127.0.0.1:4510 emuhost 'niceemu --link 4510 prog.bin'
    tools/nicemon.py mon --tcp 4510

With `--tcp`, the end of the input half-closes the connection, and `--dump`
cannot reach `0xFFFFFFD0`–`FF`, which are the emulator's memory.

### On the simulated board

`--cosim PORT` drives the RTL itself, which `make cosim` runs in GHDL
with its debug UART on a TCP port of 127.0.0.1. It needs GHDL and gcc,
but no board and no Vivado:

    make cosim COSIM_PORT=4000 &
    tools/nicemon.py run --cosim 4000 prog.bin

`make cosim` prints `cosim: port N`, and without `COSIM_PORT` it takes
any free port. `ROM=file.bin` gives the system a ROM, and `NICE=multi`
the multi-cycle core. It runs until Ctrl-C.

The connection is the UART line, as a USB serial adapter is: it sends
no `b` notice, and a half-close is a break, which ends the line's
input. One host is served at a time.

The simulation is far slower than real time, 50 to 250 bytes a second
on the UART, by the computer. A clear of the memory takes about 4 s,
and a load of 1000 words 40 to 150 s, so only small programs are
practical. The tools wait longer for an answer there, 20 s and 50 ms
more for each byte of the
request (`COSIM_WAIT` and `COSIM_BYTE` in `lib/boardlink.py`).

`make cosimtest`, `tools/cosimtest.py`, uses it to check the RTL with
the tools as `make hwtest` checks the board. It starts `make cosim` on
a free port, and runs on it:

- hwtest's checks of bad packets, but for the gap between two bytes,
  which is far shorter in simulated time;
- its checks of the pause, the step, the breakpoints, the writes of
  the registers, and the FPU;
- the programs that `make hwtest` compares, with `nicemon.py run
  --cosim` and with `niceemu`, whose output and exit status must be the
  same, and under the monitor of the tests, `build/rom_test_32k.bin`,
  the ROM without the TLS image, which
  the simulation has in its ROM, the monitor's test program with
  `--monitor`, BASIC's `LOAD`, and the demo;
- the clock from the model of the R6's real-time clock at the
  monitor's cold start, and BASIC's `TIME`, which writes it;
- and `nicemon.py load`'s refusal of a word beyond the simulated
  system's 64K words of RAM.

It leaves out nice_cpu's benchmark and the demo's self-test, which would
take too long. It prints a line for each check, and last how many
passed, and exits with status 1 when one fails. `NICE=multi` in the
environment picks the multi-cycle core. CI runs it on both cores,
under an hour on each
([CONTRIBUTING.md](../CONTRIBUTING.md#the-simulated-board)).

## nicemon.py load

`nicemon.py load` loads a program into the board and starts it. It holds
the core, hides the ROM if there is one, clears the memory, writes the
words with `W` packets, and then starts the core. It holds the core
first, so it also works while a program runs.

    tools/nicemon.py load (link) [--hold] [(--monitor | --bas) [--rom FILE] | --basic] FILE

- `FILE` is a `.bin` file, one line per word, the address and the word
  in hex.
- `--hold` loads the program and leaves the core held in reset.
- `--monitor` runs a program at `0x40000` under the monitor in the ROM,
  and `--rom FILE` loads FILE at 0 in place of the ROM, in `niceemu`
  alone (see
  [Running a program under the monitor](#running-a-program-under-the-monitor)).
- `--bas` takes FILE as the text of a BASIC program, types it into the
  ROM's BASIC, and runs it, with `--rom FILE` as for `--monitor` (see
  [Running a BASIC program](#running-a-basic-program)).
- `--basic` loads an image of BASIC into the ROM (see
  [Loading BASIC into the ROM](#loading-basic-into-the-rom)).

`make load FILE=prog.bin (ETH=IP | PORT=DEVICE)` runs it, with
`ARGS=--hold`, `ARGS=--monitor`, `ARGS=--bas`, or `ARGS=--basic`. Ctrl-C during a load
leaves the core held.

### Running a program

A program is assembled with the assembler of the nice_cpu submodule. For
example, with `sim/echo.nasm`, which echoes what you type until a `.`:

    python3 nice_cpu/assembler/niceasm.py -o echo.bin sim/echo.nasm
    tools/nicemon.py load --eth 192.168.1.65 echo.bin
    nc -N 192.168.1.65 4510

Type a line, and the program echoes it. When you type `.`, it halts,
and the board sends its halt notice, which shows in the terminal as a
few letters after a stray character, such as `h01#C9`. What you type
goes to the program while it runs, and is dropped while the core is
held in reset or has halted. To end the line's input, send a break:
Ctrl-D in `nc -N`, or `Ctrl-A Ctrl-\` in picocom on the serial port,
after `tools/nicemon.py load --port /dev/ttyUSB1 echo.bin`.

### The .bin file

`nicemon.py load` takes the lines that `niceemu` takes:

- Each line has two fields of 1 to 8 hex digits, with no `0x`, sign, or
  underscore.
- No address is repeated, and there is at least one word.
- As in `niceemu`, only LF ends a line, only blanks and tabs part the
  fields, and a CR at the end of a line is ignored.
- A word where the board has no memory of its own is rejected. The RAM is
  the words `0` to `0x1FFFF` on the MEGA65 and `0` to `0xFFFF` on the
  Nexys4DDR, and the screen is the words `0xFFFF0000` to `0xFFFF1FFF`,
  the 8192 that both boards have. The file is checked against the
  MEGA65's RAM before the link opens, and against the board's, which
  `0xFFFFFF9E` reads, after the core is held; `niceemu` reads 0 there,
  and takes any address of the MEGA65's.

Any other address would land on a RAM word, or on a register of the I/O
page, where the emulator has a word of its own, so the program would run
differently. A program can still write the rest of the MEGA65's screen
when it runs.

### Running a program under the monitor

`nicemon.py load` runs a `.bin` file in one of two ways, and the program
decides which. It is built for one of them, and does not run in the
other.

**A bare program**, as in [Running a program](#running-a-program), has
the whole machine to itself. It starts at address 0, so `nicemon.py
load` hides the ROM, and there is no monitor and no BASIC. The program
has only the [hardware](../doc/SYSTEM.md): it prints by writing the
console register, which sends a byte on the line, and it shows something
on the screen only if it writes the screen's memory itself. When it
ends, it halts the core. This is how `niceemu` runs a program of its
own, so a bare program runs on the board and in the emulator alike. Use
it for the tests of the hardware, for programs that compare the board
with `niceemu`, and for programs that want no ROM in their way.

**A program under the monitor** runs as a guest of the ROM. It starts at
`0x40000`, the first word of the RAM, which is under the ROM at 0 too,
and the monitor and BASIC stay where they are.
The monitor calls the program as a subroutine, and the program calls the
monitor's routines through its dispatch table: `mon_putc` prints on the
screen and the line at once, and others read the keyboard, move the
cursor, set the colors, and reach the SD card, the clock, and the
network ([monitor/](../monitor/README.md#programs)). When the program
returns, the monitor prints the status that it returned, and BASIC waits
for the next statement, as after any other statement. This is the kind of
program that you put on an SD card and start with BASIC's `LOAD` and
`SYS 0x40000`, such as the releases' `demo.bin` and `weather.bin`, and
the kind that `nicebuild.py --monitor` builds from C. A program for the
monitor is assembled at `0x40000` with nice_cpu's `start_mon.nasm` in
place of the start-up file at 0.

`--monitor` runs the second kind. It does over the link what the card
and BASIC would do, and so saves the trip of the card from the PC to the
board while you work on such a program:

    tools/nicemon.py load --eth 192.168.1.65 --monitor prog.bin
    make load FILE=prog.bin ETH=192.168.1.65 ARGS=--monitor

Step by step, `nicemon.py load`:

1. holds the core, and keeps the ROM visible.
2. clears the memory, and writes the program from `0x40000`.
3. starts the core. The monitor boots cold, and leaves the RAM from
   `0x40000` alone.
4. types `SYS 0x40000` and CR on the line, as you would on the keyboard,
   and BASIC calls the program.

Without `--monitor`, the same program would start at address 0, which
holds no code of it. A bare program loaded with `--monitor` is refused,
as it has words below `0x40000`.

#### What `--monitor` refuses

The checks catch a program that would not survive the monitor's boot:

- A word below `0x40000`, where the program's RAM starts.
- A word in the screen, as the monitor clears the screen when it boots.
  A program under the monitor writes the screen itself when it runs.
- A word at the variables or above, the top of the RAM that the monitor
  and BASIC keep for themselves: from `0x5E000` on the MEGA65 and from
  `0x4E000` on the Nexys4DDR. The variables are the monitor's 4K words, and
  BASIC's RAM below them, as many words as the header of BASIC's image
  says.
- A bitstream without a ROM, which has no monitor to run the program.

The top words below the variables are the stack that the monitor and the
program share. The monitor uses it before the program runs, so a word of
the program there is overwritten; a program leaves room for the stack
anyway.

#### With another ROM

`--rom FILE` loads FILE at 0 in place of the ROM, and runs the program
under that monitor. FILE is usually `build/rom.bin`, the monitor and
BASIC joined. It is for `niceemu --link`, which has no ROM. A board
refuses it: its RAM at 0, where FILE would be with the ROM hidden, is
also the RAM at `0x40000`, where the program is. To try a new build of
the ROM on a board, patch it into the bitstream with `make r6
ROMPATCH=build/rom.bin`, or load its BASIC with `--basic`. The
program's RAM then ends below the variables of the BASIC in FILE.

`nicemon.py load` and `nicemon.py run` set BASIC's flag "keep" in a ROM
image that they load at 0, so that the monitor runs that BASIC and does not load a card's
`BASIC*.ROM` in its place, which would also clear the program
([doc/BASIC_ROM.md](../doc/BASIC_ROM.md)).

A MEGA65 loads a card's `BASIC*.ROM` when it is switched on, which
takes a few seconds. A program that `--monitor` loads before that has
ended stays, and the core's own BASIC runs it. The card's BASIC is
then not loaded until the board is switched off and on again.

#### Comparing with the emulator

`nicemon.py run --monitor` runs the program so as well, and prints what
`niceemu` prints, so that the board's output can be compared with the
emulator's. It sends `SYS 0x40000` and CR before the input, and takes
`--rom FILE` too. Unlike a bare program, a program under the monitor
does not halt the core when it ends: it returns to BASIC, which reads on.
So the input ends with BASIC's `HALT`, which halts the core, as in the
monitor's tests. `niceemu` has no ROM of its own, so it gets the ROM and
the program joined in one file, and `SYS 0x40000` in its input:

    printf 'HALT\r' > h.txt
    tools/nicemon.py run --tcp PORT --monitor --rom build/rom_test.bin \
        --input h.txt monitor/build/hello.bin
    printf 'SYS 0x40000\rHALT\r' > rh.txt
    cat build/rom_test.bin monitor/build/hello.bin > joined.bin
    niceemu -i rh.txt joined.bin

`make hwtest`, `make linktest`, and `make cosimtest` compare the two so
with `monitor/test/hello.nasm`. On a board, `make hwtest` runs it under
the monitor in the board's ROM, over the UART and Ethernet, and gives
`niceemu` a copy of that ROM, which it reads over the link.

### Running a BASIC program

A BASIC program is a third kind of program. It is no `.bin` file of
words, but its text, such as

    10 FOR I = 1 TO 3
    20 PRINT "HELLO"; I
    30 NEXT I

On the board, BASIC's `LOAD "NAME"` reads such a file from the SD card,
or from a TFTP server, as if its lines were typed, and `RUN` runs it.
`--bas` does the same from the PC, with no card, and so is to a BASIC
program what `--monitor` is to a program at `0x40000`:

    tools/nicemon.py load --eth 192.168.1.65 --bas prog.bas
    make load FILE=prog.bas ETH=192.168.1.65 ARGS=--bas

Step by step, `nicemon.py load`:

1. reads the file and checks each line, before it opens the link.
2. holds the core, clears the memory, and keeps the ROM visible.
3. starts the core. The monitor boots cold, and BASIC prints `READY.`
   on the line.
4. waits for that `READY.`, then types the lines, each ended by CR, and
   `RUN` and CR, as you would on the keyboard. BASIC stores the lines,
   and runs the program.
5. waits until BASIC has read all it typed, and closes the link.

So the program runs with BASIC's memory as after the board's cold start,
and a program that was there before is gone.

The file is read as `LOAD "NAME"` reads one: a line ends with CR LF,
LF, or CR, a TAB is a blank, and a line of blanks is passed over. The
blanks before a line's number, and all but one after it, are dropped,
so the indent that BASIC's `SAVE` writes is not typed, and does not
count toward the line's 254 characters. A
line that `LOAD` would stop at is refused before the link opens: one
that does not start with its number, one longer than 254 characters,
and one with a byte that is no character, a control code or one from
`0x80` to `0x9F`.

BASIC's text is ISO 8859-1, with a byte for each character, such as
`E6` for `æ`, and most editors on a PC save UTF-8, where `æ` is two
bytes. So a file that is valid UTF-8 is converted before it is typed,
and one with a character that ISO 8859-1 lacks, such as `€`, is
refused. Any other file is typed as it is, as ISO 8859-1. A file of
ASCII alone is the same in both.

A line that the board cannot store anyway, such as one with
a `Syntax error`, is shown with its error on the screen and the line,
and the lines after it are still typed.

The typing goes as fast as BASIC reads, which `nicemon.py load` learns
from the free space of the core's input buffer, so no byte is lost, even
over the serial port.

`--rom FILE` loads FILE at 0 in place of the ROM, as for `--monitor`,
in `niceemu --link` alone, and types the program into its BASIC. `--hold` does not go with `--bas`,
as a held core cannot take the lines.

`nicemon.py run --bas` runs the program so too, and prints what
`niceemu` prints. It sends the lines and `RUN` before the input. When
the program ends, BASIC reads on, so the program, or the input after it,
ends with `HALT`, which halts the core. `niceemu` gets the ROM and, in
its input, the lines and `RUN`. For a file of ASCII whose lines end
with LF, with no TAB and no blank line, `tr` makes them:

    printf '10 PRINT "HELLO"\n20 HALT\n' > prog.bas
    tools/nicemon.py run --tcp PORT --bas --rom build/rom.bin prog.bas
    (tr '\n' '\r' < prog.bas; printf 'RUN\r') > in.txt
    niceemu -i in.txt build/rom.bin

`make hwtest` and `make linktest` compare the two so.

### Loading BASIC into the ROM

BASIC's part of the ROM, from `0x2800`, takes the link's writes.
`--basic` puts an image of BASIC there, such as `basic/build/basic.rom`
or a release's `BASIC-V4.1.1.ROM`, and starts the monitor with it:

    tools/nicemon.py load --eth 192.168.1.65 --basic BASIC-V4.1.1.ROM
    make load FILE=basic/build/basic.rom ETH=192.168.1.65 ARGS=--basic

`nicemon.py load` checks the image as `tools/basic_rom.py check` does, holds the
core, clears the memory, writes the image with "keep" set and zeros
after it up to `0x7FFF`, and its compiler likewise at `0xE000`–`0xFFFF`,
reads both back, and starts the core with
the ROM shown. The ROM keeps that BASIC until the FPGA is configured
again, as when the board is switched off. A bitstream without a ROM, or
one older than V2.4, whose ROM takes no writes below `0x4000`, is
refused, and so is the Nexys4DDR's ROM, which takes no writes, as its
block RAMs are too few.

## nicemon.py run

`nicemon.py run` loads a program into cleared memory, as `load` does,
starts it, sends it its input, and copies its output to stdout. When the
program halts, it prints what `niceemu` prints: why and after how many
steps the program halted, and the registers.

    tools/nicemon.py run (link) [--input FILE] [--dump ADDR:N]... [--screen]
                         [--ide2004] [--symbols FILE] [--timeout SEC]
                         [(--monitor | --bas) [--rom FILE]] FILE

- `--input FILE` is the program's input, stdin by default (see
  [Input](#input)).
- `--dump ADDR:N`, `--screen`, `--ide2004`, and `--symbols FILE` print
  memory, the screen, and where the program halted, after the halt (see
  [Dumps and symbols](#dumps-and-symbols)).
- `--timeout SEC` gives up after SEC seconds, 60 by default (see
  [The time limit](#the-time-limit)).
- `--monitor` and `--rom FILE` run a program under the monitor, as for
  `load` (see
  [Running a program under the monitor](#running-a-program-under-the-monitor)).
- `--bas` runs the text of a BASIC program, as for `load` (see
  [Running a BASIC program](#running-a-basic-program)).
- `--no-cycle-counter` is accepted and ignored, as the cycle counter
  always runs.

`make run FILE=prog.bin (ETH=IP | PORT=DEVICE)` runs it, with
`ARGS="--input in.txt --dump 0x100:16 --screen --timeout 5"`, for
example.

### Comparing with the emulator

`nicemon.py run` takes niceemu's `--input`, `--dump`, `--screen`, and
`--symbols` options by their long names, and niceemu's `-2004` as
`--ide2004`, so the output of the two can be compared:

    nice_cpu/emulator/zig-out/bin/niceemu --dump 0x110:2 --screen prog.bin > emu.txt
    tools/nicemon.py run --eth 192.168.1.65 --dump 0x110:2 --screen prog.bin > board.txt
    diff emu.txt board.txt

[EMULATOR.md](../doc/EMULATOR.md) has the table of the known differences
from the emulator.

### Exit status

The exit status is that of `niceemu`:

- 0 after `HALT`.
- 1 for a usage error or an unreadable file, before the core is touched.
- 2 after any other halt.
- 3 at the time limit (below).
- 130 after Ctrl-C, which holds the core.
- 141 when stdout closes early, as with `nicemon.py run ... | head`.

### Input

Its input is stdin, or the file of `--input`. On a terminal, Ctrl-D ends the
input. Before each part of at most 256 bytes, `nicemon.py run` reads the free
space of the core's input FIFO, and sends no more than that, so no byte
is lost, however far the program falls behind. At the end of the input,
`nicemon.py run` sends a break, so that a read returns `0x200`, as in the
emulator. It reads the output on while it waits for the input to go out
and holds the break, as the board sends with no flow control and the
kernel's buffer of the serial port fills in about 20 ms. Input that the program has not read when it halts is dropped,
as by the emulator. The link's halt notice comes after the program's last
byte, so the output ends there.

### Dumps and symbols

- `--dump ADDR:N` takes numbers as `niceemu` does, up to 32 bits, with no sign
  or underscore, but N is at most 131072 words.
- The words at `0xFFFFFFD0` to `0xFFFFFFFF` are read through their RAM
  alias, `0x0001FFD0` to `0x0001FFFF` on the MEGA65 and `0x0000FFD0` to
  `0x0000FFFF` on the Nexys4DDR, for the link has its debug registers
  there. The link reads the console and the read counter,
  `0xFFFFFF00` and `01`, as 0.
- The memory is 128K words on the MEGA65 and 64K on the Nexys4DDR,
  repeated through the address space, so `--dump` beyond them shows the same
  words again.
- `--symbols FILE` reads the labels that `niceasm.py --symbols` writes.
  After a halt other than `HALT`, it prints where the program was, `At
  label+0x1f`, if the file has any labels. After a halt at
  `___wasm_trap`, the default wasm trap handler, it prints the trap's
  code and location from R1 and R2, as `niceemu` does.
- `--ide2004` prints the screen from `0x400`, as `niceemu -2004` does. That
  is plain RAM on the board, not the screen that the display shows.

### The time limit

`niceemu` has no step limit unless `-n` gives one, and `nicemon.py run` gives up
after 60 seconds. `--timeout SEC` sets that (0 for no limit). At the
limit, `nicemon.py run` holds the core, prints "Stopped at the time limit after
SEC s" and the `--dump` and `--screen` output, and exits with status 3,
as `niceemu -n` does at its step limit. It prints no registers, no step
count, and no location for `--symbols`, as a hold leaves the registers
undefined ([DEBUG.md §6](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#6-the-debug-registers)).

### Step counts

The step count is the core's instruction counter. A read of the
console in the emulator waits for the next byte, but on the board it
returns 0 while no byte has arrived. So a program that waits for input in
a loop runs more steps on the board, and its step count differs.

## nicemon.py mon

`nicemon.py mon` is an interactive shell for remote control. It loads a program,
starts, holds, pauses, and steps the core, sets breakpoints, reads
and writes the registers and the memory, and disassembles, with one
short command each. It also passes text to and from the program. The
README lists [its commands](../README.md#using-the-interactive-shell),
and [A worked example](#a-worked-example) below shows a session.
It is nice_cpu's debugger, `nicedbg.py`, with the board's links and a
check of the board's memory. nice_cpu's
[debugger/README.md](https://github.com/MJoergen/nice_cpu/blob/main/debugger/README.md#the-commands)
describes the commands, the notices, and the labels.

    tools/nicemon.py mon (link) [--symbols FILE] [FILE]

- `--symbols FILE` reads the labels of a `.sym` file, which
  `niceasm.py --symbols` and `nicebuild.py --symbols` write, as the
  `symbols` command does.
- `FILE`, a `.bin` file, is optional. It is checked before the link
  opens, and loaded at the start, as the `load` command does, and the
  core is left held in reset. Without it, `nicemon.py mon` starts with
  `status`, and leaves the core as it is.

`make mon (ETH=IP | PORT=DEVICE)` runs it, and takes `FILE=` and
`ARGS=`, for example `make mon ARGS="--tcp 4000"`. On the serial port,
no other program may have the port open while it runs.

### A worked example

This session ran on the MEGA65 R6, over its Ethernet port at
192.168.1.65, with `sim/echo.nasm`. The program echoes what it reads
from the console, and halts at a `.`. These are its instructions, and
their addresses:

    0  LOOP  MOVE    R1, @CONSOLE      ; bit 8 set when a byte has arrived
    2        AND[M]  R2, R1, 0x100
    4    ?Z  JMP     LOOP              ; nothing yet
    5        AND     R1, R1, 0xFF
    7        MOVE    @CONSOLE, R1      ; echo the byte
    9        SUB[M]  R2, R1, 0x2E      ; a '.'?
    B   ?!Z  JMP     LOOP
    C        HALT

Assemble it, and start `nicemon.py mon`. The state shown here is that after an
earlier program halted. Load the program, and the processor is held in
reset, with the program in memory. The control register then reads
`00000009`: bit 0 holds the processor, and bit 3 hides the ROM
([DEBUG_LINK.md](../doc/DEBUG_LINK.md#the-control-register)):

<pre>
$ <b>python3 nice_cpu/assembler/niceasm.py -o echo.bin sim/echo.nasm</b>
$ <b>tools/nicemon.py mon --eth 192.168.1.65</b>
halted: HALT, ROM hidden, control 0000000a, link version 1.0, input free 2048
PC=0000000d
'help' lists the commands, and 'q' quits.
dbg&gt; <b>load echo.bin</b>
loaded 13 words; the processor is held in reset
dbg&gt; <b>status</b>
held, ROM hidden, control 00000009, link version 1.0, input free 2048
dbg&gt; <b>r 0 d</b>
00000000: 00007800 ffffff00 03a080b0 00000100 3c9ffffb 01a040b0 000000ff 001c0080
00000008: ffffff00 022080b0 0000002e bc9ffff4 0c000000
</pre>

Start the program, and pause it. It waits in its loop for input. The PC
comes with the instruction there, the next one to run. R14 is the
status register, and it reads `0x09000000`: Z (bit 27), as no byte has
arrived, and bit 24, which is always 1. The shell shows the jump `?Z JMP LOOP` as
`?Z JMP 0x0`, with the address of `LOOP`:

<pre>
dbg&gt; <b>go</b>
dbg&gt; <b>pause</b>
[paused, PC=00000000  MOVE R1, @0xffffff00]
dbg&gt; <b>regs</b>
R0  00000000 R1  00000000 R2  00000000 R3  00000000
R4  00000000 R5  00000000 R6  00000000 R7  00000000
R8  00000000 R9  00000000 R10 00000000 R11 00000000
R12 00000000 R13 00000000 R14 09000000 R15 00000000
dbg&gt; <b>s 3</b>
PC=00000002  AND[M] R2, R1, 0x100
PC=00000004  ?Z JMP 0x0
PC=00000000  MOVE R1, @0xffffff00
</pre>

Set a breakpoint at 5, which the program reaches only when a byte has
arrived, and go on. Send it an `A`, and it stops. R1 holds the console's
read: bit 8 set, and `0x41`, the `A`. R14 is `0x01000000`, as Z is clear:

<pre>
dbg&gt; <b>b 5</b>
0: 00000005
dbg&gt; <b>g</b>
dbg&gt; <b>send A</b>
[breakpoint 0, PC=00000005  AND R1, R1, 0xff]
dbg&gt; <b>regs</b>
R0  00000000 R1  00000141 R2  00000100 R3  00000000
R4  00000000 R5  00000000 R6  00000000 R7  00000000
R8  00000000 R9  00000000 R10 00000000 R11 00000000
R12 00000000 R13 00000000 R14 01000000 R15 00000005
dbg&gt; <b>s</b>
PC=00000007  MOVE @0xffffff00, R1
dbg&gt;
A
PC=00000009  SUB[M] R2, R1, 0x2e
dbg&gt;
PC=0000000b  ?!Z JMP 0x0
</pre>

An empty line repeats the last `step` command, here one step at a time.
The step at 7 echoes the `A`. Then disable the breakpoint, go on, and
type to the program in the console, until Ctrl-]. A `.` ends it:

<pre>
dbg&gt; <b>bd all</b>
dbg&gt; <b>g</b>
dbg&gt; <b>c</b>
console; Ctrl-] returns to the prompt
Hello
dbg&gt; <b>send .</b>
.
[halted: HALT, PC=0000000d]
dbg&gt; <b>status</b>
halted: HALT, ROM hidden, control 0000000a, link version 1.0, input free 2048
PC=0000000d
dbg&gt; <b>q</b>
</pre>

### On the board

The prompt is `dbg>`, nicedbg's. `help` lists the commands, and `help
CMD` describes one. Its messages say "the processor", which is the core
here. Leaving changes nothing on the board: a running program goes on.

- `load FILE`, and a `FILE` at the start, refuse a word that the
  board has no memory at, as `nicemon.py load` does: one beyond the MEGA65's
  RAM and the screen, or beyond the RAM that `0xFFFFFF9E` reads.
- The MEGA65 and the Nexys4DDR have 4 breakpoints.
- While the core runs, the link reaches only its debug registers at
  `FFFFFFD0`–`FF`. Pause or hold the core to read the rest. `regs`
  shows R0 to R15 live while it runs.
- Bytes sent while the core is held in reset or has halted are dropped,
  and bytes sent while it is paused wait for it.

### Running a C program

Build the C examples (see [PROGRAMMING.md](../doc/PROGRAMMING.md) for what
that needs):

    make examples

That builds `examples_c/build/primes.bin` from `examples_c/primes.c`, which
counts primes. Load it with `nicemon.py mon`, start it, and pass the terminal to
it with `console`, so that its first prompt is not lost:

    tools/nicemon.py mon --eth 192.168.1.65 examples_c/build/primes.bin
    dbg> go
    dbg> c

The program asks for a limit, reads it with `scanf`, and counts the primes
up to it. It asks again until you enter 0, and then halts. The program does
not echo what you type, so the number shows only after you press Enter:

    Count the primes up to (0 to stop): 1000
    Primes up to 1000: 168
    24288 instructions in 43723 cycles

The third line comes from the performance counters, and the numbers are
from the board with the pipelined core, where the 43723 cycles at 100 MHz
take about 0.44 ms.

## nicemon.py view

`nicemon.py view` shows the board's screen in a web browser, and types on
the board with the PC's keyboard, as a remote desktop does. It serves
the page itself, so the PC needs only Python and a browser:

    tools/nicemon.py view --eth 192.168.1.65

Then open `http://localhost:8080`. The page shows the text, the chunky
mode, the bitmap mode, or the high-resolution mode, with the sprites and
the cursor, as the display does. What the program prints also goes to
the tool's stdout. Ctrl-C ends it, and the program runs on.

    tools/nicemon.py view (link) [--share PERCENT] [--listen [HOST:]PORT] [(--monitor | --bas) [--rom FILE]] [FILE]

- `FILE` is optional. It is loaded and started first, as `nicemon.py
  load` does it, with the same `--monitor`, `--bas`, and `--rom`. Without
  it, the program on the board runs on.
- `--share PERCENT` is how much of the time the core may be paused for
  the picture (see [The pauses](#the-pauses)).
- `--listen [HOST:]PORT` is where the page is served, `127.0.0.1:8080` by
  default, which only this PC reaches. Port 0 picks a free one, printed
  on stderr. There is no password, so listen on another address only in
  a network you trust, and open the page there by the PC's IP address,
  or by the HOST that you gave. Over SSH,
  `ssh -L 8080:localhost:8080 HOST` brings the page of another computer
  to yours.

`make view (ETH=IP | PORT=DEVICE)` runs it, and takes `FILE=` and
`ARGS=`.

The board takes one host at a time, so no other tool can connect
meanwhile ([The line](#the-line)). One page at a time shows the screen:
a new one takes over from the old one.

### The keys of the page

The keys go to the board while the page has the focus, and the line under
the picture is then white. Each key types what it types on the PC, with
your layout, and a program also sees it held down
([doc/SYSTEM.md](../doc/SYSTEM.md#the-keys-held-down)). A character
of ISO 8859-1, such as `æ` or `é`, types its one byte, as BASIC's
strings and the font have it. A character that ISO 8859-1 lacks, such
as `€`, types nothing. The keys that the MEGA65 names in another way:

| MEGA65 | PC, or the page |
|---|---|
| RUN/STOP | Pause, or the button |
| CLR/HOME | Home |
| INST/DEL | Backspace |
| NO SCROLL | Scroll Lock |
| HELP, F13 | The buttons |
| MEGA | The left Windows or Command key |

The browser keeps some keys for itself, such as Ctrl-W and Ctrl-T. MEGA
with HELP, for the on-board debugger, works on the board's own keyboard
alone.

### The pauses

The tool can read the screen only while the core is paused, so it pauses
it again and again, for about 10 ms over Ethernet. `--share` says how
much of the time that may take: 5 percent by default, which gives about
6 pictures a second of text, and one of the chunky or the bitmap mode
every 2 seconds. One of the high-resolution mode has twice the words and
takes twice as long. `--share 40` gives about 10 of those a second, and
slows the program down by as much. The page shows the share and the
pictures a second, and while no page is open, or it is hidden, nothing
is paused.

A program cannot tell that it was paused from its counters, but its
sound, and a game that counts the frames of the display, may stumble.

Over the serial port a picture takes far longer, so the share is 50
percent by default. At 230400 baud a text screen then comes about every 4
seconds. A higher baud rate
([doc/DEBUG_LINK.md](../doc/DEBUG_LINK.md#the-baud-rate)) is faster.

A font, a palette, or a sprite's image that a program changes while it
shows may come some seconds late. The page has no sound.
[doc/VIEW.md](../doc/VIEW.md) has the design.

## nicemon.py sd

`nicemon.py sd` reads and writes the board's SD card over the link, so a
file goes to the card and comes off it with no PC slot. It reads and
writes the card's FAT32 itself, as the monitor does, and only the
monitor's folder `NICE` (see
[SYSTEM.md](../doc/SYSTEM.md#the-sd-card-slots)), which it can make.

    tools/nicemon.py sd (link) [--slot N] [--hold] [--folder NAME] COMMAND

- `ls [PATH]` lists the folder as BASIC's `DIR` does, by the long
  names, with the 8.3 name after the row of a file that has a long
  name, or with `PATH` a folder inside it, as `DIR "PATH"` does.
- `get NAME [DEST]` copies a file to `DEST`, by default its name in the
  current directory, under its name into `DEST` when that is a
  directory, or with `-` to stdout. The name it writes is the
  long name when that is a plain file name, or else the 8.3 name, so a
  card's long name with a path in it writes nowhere else.
- `put SRC [NAME]` writes the host's file `SRC`, or stdin for `-`, as the
  file `NAME`, by default `SRC`'s own name. It makes the file, or
  truncates it when it is there, as BASIC's `SAVE` does.
- `del NAME` deletes a file, with its long name, if it has one.
- `mkdir [PATH]` makes the folder in the root of a card that has FAT32
  but not the folder, which the monitor never makes, or with `PATH` a
  folder inside it, such as `GAMES` or `GAMES/OLD`, or says that it is
  there already.
- `rmdir PATH` deletes a folder inside `NICE`, such as `GAMES/OLD`, when
  it is empty.
- `format [--label L] [--force] [--system] [--yes]` erases the whole
  card in the slot of `--slot` and writes a new FAT32 with the folder
  (see [Formatting a card](#formatting-a-card)).
- `--slot N` is the card's slot, `--hold` holds the core and starts it
  again from reset (see [The core](#the-core)), and `--folder NAME` names another
  folder of the root than `NICE`.

`make sdcard CMD=COMMAND (ETH=IP | PORT=DEVICE)` runs it:

```
tools/nicemon.py sd --eth 192.168.1.65 ls
tools/nicemon.py sd --eth 192.168.1.65 get HELLO.BIN
tools/nicemon.py sd --eth 192.168.1.65 put prog.bas
make sdcard ETH=192.168.1.65 CMD="del PROG.BAS"
make sdcard ETH=192.168.1.65 CMD=mkdir
make sdcard ETH=192.168.1.65 CMD="mkdir GAMES"
make sdcard ETH=192.168.1.65 CMD="put chess.bin GAMES/"
make sdcard ETH=192.168.1.65 CMD="rmdir OLD"
make sdcard ETH=192.168.1.65 CMD="--slot 0 format"
```

`ls` and `get NAME -` print to stdout, and the others report on stderr.

### The files

`get` and `del` take the 8.3 name or the long name, in either case.
`put` writes an 8.3 name, or a long name of up to 255 characters with
an 8.3 alias, as the monitor does, so a host file such as
`my program.bas` keeps its name. The folder of `mkdir` must be an 8.3
name with no extension, as `NICE` is.

A `NAME` may be a path of the folders inside `NICE`, such as
`GAMES/CHESS.BIN`, as the monitor takes it: each part
before a `/` is a folder, by its long name or its 8.3 name, a leading
`/` is `NICE` itself, and a part that is empty, `.`, or `..` is error 20,
so a path never leaves `NICE`. A folder that is not there is error 21,
and a file used as one is error 22. `put SRC GAMES/` writes `SRC`'s own
name into `GAMES`. `mkdir PATH` makes a folder inside `NICE`, whose
folders before the last must be there, with a long name or an 8.3
name, as a file gets. `rmdir PATH` refuses a folder with anything in
it, hidden files too, and never deletes `NICE` itself. The tool does not follow the current folder
that BASIC's `CD` set on the board: its paths always start in `NICE`.

A card with no FAT32 file system, or with FAT16 or exFAT, must be
formatted as FAT32 first, with `format` or on a PC; the tool says so. A
card with FAT32 but no folder gets the hint of `mkdir`.

The writes keep to the order of the monitor's FAT32 code, so that a
reset at any point leaves the card no worse than with lost clusters,
which `fsck.fat` frees. `mkdir` writes the folder's cluster before the
entry of it in the folder before it. A new entry has the host's date and time. When
the card fills up, the file keeps what fitted, and `put` says error 30.

### Formatting a card

`format` needs `--slot`, so that no card is erased by chance. It shows
the card's size, its partitions, and their labels, and asks you to type
the slot's number; `--yes` skips that. It refuses:

- a write-protected card;
- a card that is not blank, unless `--force` is given. A blank card has
  only zeros, or only ones, in its first sector;
- a card with the MEGA65's system partition, of type `0x41`, unless
  `--system` is given too. That is the card in slot 1 of a MEGA65, which
  the MEGA65's own SD card utility formats with its system files;
- a card too small for FAT32, under about 37 MB.

It writes the card as cards are sold: one partition of type `0x0C`
from sector 8192 to the end, two FATs, Microsoft's cluster size for the
card's size, the folder `NICE`, and the label `NICE`, or that of
`--label`. A card of most sizes needs about 30000 sectors written,
which takes minutes over Ethernet and much longer over the serial port.
A format that breaks off leaves a card with no FAT32, as the old MBR is
cleared first and the new one written last.

### The core

The core can be in any state. A running core is paused while the tool
works, and goes on afterwards, so a BASIC program being typed, or a
program at `0x40000`, stays in memory. The tool puts back `SD_LBA`,
`SD_CHUNK`, `SD_SELECT`, and the buffer at the end.

- `ls` and `get` use the paused program's card: its slot, which
  BASIC's `DIR` or `LOAD` must have started up since the card was put
  in. After a write of the tool, they start the card up themselves,
  and leave it to the program as the write did. `--slot` of another
  slot is refused.
- `put`, `del`, `mkdir`, and `rmdir` take the slot of `--slot`, or the
  program's when it has a card, or else slot 0, or slot 1 when slot 0
  is empty, and start the card up when it is not. After a write, the
  card looks to the program as if it was taken out and put back: the
  monitor drops what it knew of the card, and its next `DIR`, `LOAD`,
  or `SAVE` reads it again, with the new file. A file that a program
  had open is closed, and its next use is error 28. A program in the
  middle of a write of its own loses it, with lost clusters at worst.

While the core is held or has halted, the tool takes the slot of
`--slot`, or slot 0, or slot 1 when slot 0 has no card, as the monitor
does, and starts the card up. A held core stays held.

`--hold` holds a running or paused core instead, and starts it again
from reset afterwards, so that `ls` and `get` read any slot, whatever
the program had; the program is lost. `format` always does so.

### The speed

On an R6, a file comes at about 500 KB a second over Ethernet, and goes
at about 200 KB a second. On the serial port of a Linux PC it comes at
about 8 KB and goes at about 5 KB a second.

The tool moves the words of a sector as one block, at `0xFFFB0000`. A
board with a bitstream before `V3.4` lacks the block, so there a sector
takes 32 requests, and the tool is slower. Each request waits for its
answer. The
FTDI chip of the cable holds each short answer back for a time, its
latency timer, and that time, not the baud rate, sets the speed there.
On Linux, every tool sets the timer to 1 ms when it opens the port. On
macOS the timer stays as the driver has it, so the serial port may be
slower there.
`make sdtest` checks the tool on `niceemu --link`, without a board.

## nicemon.py nbd

`nicemon.py nbd` makes the board's SD card a disk of a Linux PC, so that the
card is a folder there, and files go to it and come off it with the
file manager. It is a server of NBD, Linux's network block device, on
port 10809 of `127.0.0.1`. Its disk is the card: each read and write is
a read or write of the card's sectors over the link. `nbd-client`
connects `/dev/nbd0` to it, and the kernel mounts the card's FAT32 as
any other, all of it, not only `NICE`, with every folder, long names,
and renames. It needs the `nbd` module and `nbd-client` (package
`nbd-client` on Debian and Ubuntu), and root for them and the mount.

    tools/nicemon.py nbd (link) [--slot N] [--read-only] [--hold] [--listen [HOST:]PORT]

- `--slot N` picks the slot, as for `nicemon.py sd`.
- `--read-only` refuses writes, and pauses the core instead of holding
  it, and `--hold` holds it all the same (see [The core and the kernel](#the-core-and-the-kernel)).
- `--listen [HOST:]PORT` moves the server, `127.0.0.1:10809` by
  default; port 0 picks a free one.

`make sdnbd (ETH=IP | PORT=DEVICE)` runs it:

```
tools/nicemon.py nbd --eth 192.168.1.65 &
sudo modprobe nbd
sudo nbd-client -N sd localhost /dev/nbd0
sudo mount -o uid=$(id -u),gid=$(id -g) /dev/nbd0p1 /mnt
cp prog.bas /mnt/NICE/
sudo umount /mnt
sudo nbd-client -d /dev/nbd0
kill %1
```

`/dev/nbd0p1` is the first partition of a card with an MBR, as the
MEGA65's cards have; a card that is FAT32 from sector 0 mounts as
`/dev/nbd0`. A desktop usually mounts the partition itself once
`nbd-client` has connected it.

### The core and the kernel

The core is held from the start until the server ends, with Ctrl-C,
which exits with status 130, or SIGTERM, which exits with 0, and
then starts again from reset, as with `--hold` of `nicemon.py sd`. The
kernel keeps the card's FAT and folders in its cache, so a program on
the board that used the card at the same time would see it stale, and
the board would see the kernel's. A held core stays held.

Unmount before the server stops: `umount` writes what the kernel kept.
The kernel writes in its own order, not in the careful order of
`nicemon.py sd` and the monitor, so a link that breaks during a write can
leave the FAT damaged, which `fsck.fat` repairs.

With `--read-only`, the server refuses writes, and the core is paused
instead of held, and goes on at the end, as for `nicemon.py sd ls`. The
card is then the paused program's, in its slot, as for `ls`;
`--hold` holds the core all the same, to reach any slot.
Mount it with `-o ro`.

### The speed of a mount

The speed is that of `nicemon.py sd`: about 500 KB a second reading and
200 KB a second writing over Ethernet on an R6, and about 8 KB and 5 KB
a second on the serial port of a Linux PC. `make sdtest` checks the
server with a client of its own on `niceemu --link`.

On the serial port, a mount can take minutes. The kernel reads
ahead 128 KB, 256 sectors, for a small read, and the desktop's udev
reads the card when `nbd-client` connects it. A smaller read-ahead makes
it faster, and must be set before the mount, as reads that are already
waiting keep their size. Here the board's port is
`ttyUSB1`:

```
tools/nicemon.py nbd --port /dev/ttyUSB1 &
sudo modprobe nbd
sudo nbd-client -N sd localhost /dev/nbd0
echo 4 | sudo tee /sys/block/nbd0/queue/read_ahead_kb
sudo mount -o uid=$(id -u),gid=$(id -g) /dev/nbd0p1 /mnt
```

The fourth line makes the read-ahead 4 KB, on the disk that `nbd-client`
connected.

## nicemon.py flash

`nicemon.py flash` writes the flash that a board starts from, over the
JTAG cable on the USB device of `--port`, with openFPGALoader, and
checks the FPGA first, as `hwtest.py` does. It runs on Linux only, and
the MEGA65 needs pyftdi.

    tools/nicemon.py flash --port DEVICE [--baud N] [--bit FILE] [--erase]
    tools/nicemon.py flash --port DEVICE [--baud N] --cor FILE --flash-slot N
                           [--no-board-check]

- `--port DEVICE` is the board's serial port, whose USB device has the
  JTAG cable too, and `--baud N` the UART's rate, 230400 by default.
- On the Nexys4DDR, `--bit FILE` is the bitstream to write,
  `synth/nexys4ddr/build/top.bit` by default, and `--erase` erases the
  flash instead. It refuses a MEGA65's bitstream, verifies the flash,
  and waits for the board to start from it.
- On the MEGA65, `--cor FILE --flash-slot N` writes a core file into slot N of
  the flash, 1 to 7, or 1 to 3 in an R3's flash of 32 MiB, with no
  MEGAFLASH: it checks that the flash chip and slot 0's core are
  those of the file's board revision (`--no-board-check` skips the
  chip), shows what the slot held, clears the
  protection of the slot's sectors, writes, verifies, and loads the slot
  into the FPGA.

`make flash PORT=/dev/ttyUSB1 [BIT=FILE]` is the Nexys4DDR's form, with
`ARGS=--erase` to erase, and `make flash PORT=/dev/ttyUSB1 COR=FILE
SLOT=N` the MEGA65's ([synth/README.md](../synth/README.md#building)).

`jtag.py` has what both share: it finds the JTAG cable of `--port`,
checks the FPGA's part, and on a MEGA65 the flash chip.

## nicemon.py tftpd

`nicemon.py tftpd` serves the files of a folder to BASIC's `LOAD` and
`DIR` over TFTP, with a listing for a name with `*` or `?`, and with
`--write` takes the files of its `SAVE` and `BSAVE`. It uses no link,
and so takes none of its options.

    tools/nicemon.py tftpd [--dir DIR] [--listen [ADDR:]PORT] [--retry-wait SEC] [--tries N] [--write]

- `--dir DIR` is the folder served, the current one by default.
- `--listen [ADDR:]PORT` is where it listens, `0.0.0.0:69` by default,
  all of the host's addresses. Port 69 needs root on Linux, or the
  capability to bind a low port, which
  `sudo setcap cap_net_bind_service=+ep $(readlink -f $(which python3))`
  gives Python; another port, such as
  `--listen 6969`, needs none, and BASIC reaches it with
  `LOAD "NAME.BIN", "IP:6969"`. Port 0 picks a free one, printed on
  stderr.
- `--retry-wait SEC` is the wait for an ACK before a block is sent
  again, 1 by default, and `--tries N` the sends of a block in all, 5
  by default. A write waits as long for each DATA, and sends its ACK
  again meanwhile.
- `--write` takes write requests, which it refuses with ERROR 2
  without it. A file goes into the folder under the name of the
  request, or under that of the one file that has the name in another
  case, and replaces a file that is there, as `SAVE` to the card does.
  A name with `*` or `?`, or that of a directory or a symbolic link, is
  refused. The blocks go to a temporary file, whose name starts with a
  dot, which is renamed at the end, so that a transfer that fails, such
  as one that BASIC's CTRL-C stops, leaves no half file. TFTP has no
  login: anyone who reaches the port may write to the folder.

`make tftpd [TFTP_DIR=DIR] [TFTP_PORT=PORT] [ARGS=--write]` serves `build/examples`
([monitor/README.md](../monitor/README.md#the-network)). It reports each
transfer on stderr, and Ctrl-C stops it.

## hwtest.py

`tools/hwtest.py` programs the FPGA and tests the system on the board,
which [CONTRIBUTING.md](../CONTRIBUTING.md#testing-the-board) describes
check by check. It is a program of its own, not a subcommand. It needs
the board's debug UART, `--port`, and finds the JTAG cable on the same
USB device:

    tools/hwtest.py --port /dev/ttyUSB1 [--baud 230400] [--bit FILE]
                    [--board mega65|nexys4ddr] [--no-program]
                    [--no-board-check] [--eth HOST[:PORT]]

- `--bit FILE` is the bitstream to program, `synth/r6/build/top.bit` by
  default. The FPGA's IDCODE must be the part the bitstream was built
  for, and tells which board is tested. `--board` names the board
  instead; without either, a path with `nexys4ddr` in it means the
  Nexys4DDR.
- On a MEGA65, the flash chip must be that of the bitstream's board, an
  S25FL256S on the R3 and an S25FL512S on the R6, as the R3 and R6 have
  the same FPGA. The bitstream names its board by its UserID, or else by
  its path. `--no-board-check` skips that check.
- `--no-program` skips the programming and the boot test, for a board
  that is already programmed. Programming needs Linux; with
  `--no-program` the script runs wherever `nicemon.py load` does.
- `--eth HOST` tests the Ethernet station too, after every other check:
  it gives the board the IP address HOST through BASIC's `IP`,
  pings it, and runs the programs over TCP. Without `--eth`, or when no
  frame reaches the station, the summary names the station after NOT
  COVERED, and the run still passes.
- On Linux it checks that the latency timer of the cable's FTDI chip is
  1 ms, as every tool sets it when it opens the port. With 16 ms, the
  chip's own setting, the run takes twice as long. Where the system does
  not show the timer, as on macOS, the summary names it after NOT
  COVERED, and the run still passes.
- After its checks on the link and the registers it sets the UART to
  2000000 baud, nearly nine times the default rate, for the rest of the
  run, and sets `--baud` again at its end. With
  `--baud 2000000`, or on a host that lacks the rate, the run stays at
  `--baud`.
- It prints a line for each check, `[PASS]` or `[FAIL]`, and last how
  many passed, with SKIPPED for the checks that need niceemu when it is
  missing.

`make hwtest PORT=/dev/ttyUSB1 [BIT=FILE] [ETH=IP]` builds the examples
and niceemu first, and runs it.

## The other tools

- `tools/bump.py TAG [--push]` moves nice_cpu to the tag, builds the R6
  and the Nexys4DDR, and commits `badge-mega65.json`,
  `badge-nexys4ddr.json`, and `verified.json`, pushed with `--push`.
  `--reports DIR [--nexys-reports DIR]` builds and commits nothing, and
  prints what the timing reports in DIR would give. `make bump TAG=V1.0
  [ARGS=--push]` runs it
  ([CONTRIBUTING.md](../CONTRIBUTING.md#the-timing-badges)).
- `tools/release.py TAG --port DEVICE [--eth IP] [--board r3|r6]
  [--bbs DIR | --no-bbs]` builds, tests, and stages a release, and
  `tools/release.py TAG --publish` tags and publishes it. `--board`
  names the MEGA65 on the cable, which `make hwtest` tests, the R6 by
  default. `--bbs` names the checkout of nice_bbs, whose `make test`
  runs on the ROM of the tests, `../nice_bbs` by default, and
  `--no-bbs` skips it. `make release
  TAG=V1.0 PORT=DEVICE` passes the port, and `ARGS="--eth IP"`,
  `ARGS="--board r3"`, or `ARGS=--publish` the rest
  ([RELEASE.md](../doc/RELEASE.md)).
- `tools/linktest.py`, `tools/sdtest.py`, `tools/tftptest.py`,
  `tools/tcptest.py`, `tools/httptest.py`, `tools/tlstest.py`, `tools/sshtest.py`,
  `tools/sshcltest.py`, `tools/weathertest.py`,
  `tools/screenshottest.py`, `tools/viewtest.py`, and
  `tools/cosimtest.py` take no options,
  but for `tcptest.py`, whose `--clients` and `--timers` run one of its
  two parts alone. They need niceemu, and `make linktest`, `make
  sdtest`, `make tftptest`, `make tcptest`, `make httptest`, `make tlstest`, `make
  sshtest`, `make weathertest`, `make screenshottest`, `make
  viewtest`, and `make cosimtest`, which runs
  on `make cosim`, build it first
  ([CONTRIBUTING.md](../CONTRIBUTING.md#the-tools-and-niceemu)).
- `tools/romsize.py` is run by `make romsize`, which writes the tables
  of the ROM's words anew, and by the tests of the monitor and the
  demo, which check them
  ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words),
  [basic/README.md](../basic/README.md#its-words),
  [tls/README.md](../tls/README.md#its-words), and
  [demo/README.md](../demo/README.md#its-words)).
- `tools/ram_map.py DOC HEADING FROM TO COMMON.nasm SOURCES...` checks
  the table after the line HEADING of DOC, a table of the words of the
  RAM from FROM up to below TO, against the `.EQU`s of the sources:
  each word of the RAM has a row with its address and its file, and
  the rows follow one another with no gap and no overlap. `make -C
  monitor test` and `make -C basic test` run it
  ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-monitors-ram) and
  [basic/INTERNALS.md](../basic/INTERNALS.md#basics-ram)).
- `tools/basic_rom.py fill IN OUT --version V [--keep]` fills in the
  header of BASIC's image after assembly: its length, its version as a
  number, the flag "keep" with `--keep`, and its checksum. `make rom`
  runs it. `tools/basic_rom.py check FILE...` checks each image's
  lines, addresses, header, and checksum, as the monitor checks a
  card's `BASIC*.ROM`, and prints its version, length, and flags
  ([doc/BASIC_ROM.md](../doc/BASIC_ROM.md#the-image)).
- `tools/screenshot.py [-i FILE] [-n N] [--debugger] [-o FILE] prog.bin`
  runs the program in niceemu, with the console input of `-i` and at
  most `-n` steps, as niceemu's options, and draws the screen as the
  display shows it into `-o`, `screen.png` by default, with the on-board
  debugger's strip over its last 4 rows with `--debugger`. It draws the
  text, or the picture of the chunky, the bitmap, or the
  high-resolution mode, as the mode word at
  `0xFFFFFF87` chooses, the sprites over them when its bit 8 is set, and
  the underline of the text when its bit 9 is set, and each row of the
  high-resolution mode in the colors of its own palette when its bit 10
  is set, as `niceemu --snap` does. niceemu has no display offset, so its picture starts at
  `0xFFFF0000`. `tools/screenshot.py (link)
  [--debugger] [-o FILE]`, with `--eth`, `--port`, `--tcp`, or `--cosim`
  and no program, draws a board's screen instead: it pauses a running
  processor, reads the screen, the cursor, and the fonts, the palette,
  or the sprites that the mode word shows over the link, and lets it go
  on. When bit 10 of `0xFFFFFF80` turns the display offset on, it reads
  the screen from the offset at `0xFFFFFF85`, wrapped at the end of the
  screen's memory, as the display shows it, but in the high-resolution
  mode, which ignores the offset. It finds the memory's size
  as the monitor does, by a write of `0xFFFFFFFF` to the offset and of
  the offset back, so the display shows another offset for a moment.
  The cursor and the sprites do not move with the offset. With `--debugger` it draws the strip from the registers that it
  reads at the pause, which a processor held in reset does not have. A
  program, `-i`, or `-n` with a link is an error. The pictures of
  `doc/images/` are drawn with it, as its docstring says.
- `tools/noise.py (--eth HOST | --port DEVICE) [--runs N] [--bits K]
  [--out FILE] [--nist FILE]` records the raw samples of the board's
  source of noise, the XADC's readings at `0xFFFFFF53`. It loads
  `tools/noise.nasm` at 0, with the ROM hidden, and runs it N times,
  each a run of 65536 samples. It prints how the bits are spread and
  two estimates of their min-entropy, from NIST SP 800-90B. `--out`
  writes the samples, two bytes each, `--read FILE` reads such a file
  instead of a board, and `--nist FILE` writes a byte a sample for
  NIST's own tool, `ea_non_iid -v FILE 7`
  ([doc/SYSTEM.md](../doc/SYSTEM.md#random-numbers)).
