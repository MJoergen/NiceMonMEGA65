# The examples in NICE assembly

Programs in NICE assembly, the NICE CPU's own language, which nice_cpu's
assembler, `niceasm`, turns into `.bin` files. The examples in C are in
[examples_c/](../examples_c/README.md), and those in BASIC in
[examples_basic/](../examples_basic/README.md), with `sieve.nasm`, a
routine in assembly that a BASIC program calls
([BASIC with machine code](../examples_basic/README.md#basic-with-machine-code)).

| Program | What it does |
|---|---|
| `sound.nasm` | A test of the sound by ear: a scale from C4 to C5 on the synthesizer, and then a tone of 500 Hz for a second from the sample player, louder on the left. It runs under the monitor, at `0x40000`. The Nexys4DDR plays the scale alone ([SYSTEM.md](../doc/SYSTEM.md#the-sound)). |
| `hightone.nasm` | A test of the sound by ear at a high rate: sines of 4, 8, and 12 kHz from the sample player at 48000 samples a second, two seconds each. Each should sound as one clean tone, with no other tones that rise and fall beside it. It runs under the monitor, as `sound.nasm` does. The Nexys4DDR has no sample player, so it plays nothing there. |

## The tools

The build needs Python 3 and the nice_cpu submodule, checked out with
`git submodule update --init`: the assembler is
`nice_cpu/assembler/niceasm.py`, a script with no other needs. Beside
it are `nicedis.py`, the disassembler, and `nice.vim`, the syntax of
the language for vim
([nice_cpu's assembler/README.md](https://github.com/MJoergen/nice_cpu/blob/main/assembler/README.md)).

To run a program in the emulator, build `niceemu` once, which needs
Zig:

    make -C nice_cpu/emulator build

`make -C nice_cpu/emulator window` builds it with the window of
`--window` instead, which shows the screen and plays the sound.

## Building

    make -C examples_nasm

assembles `sound.bin` and `hightone.bin` in
`examples_nasm/build/`. `make examples` at the top does that too, with
the examples of `examples_c/` and `examples_basic/`, and gathers them in
`build/examples/`, the folder that `make tftpd` serves and the release
zips. `make -C examples_nasm clean`
removes the build.

Each file has its own `.ORG`, and joins nothing, so `niceasm` assembles
it alone:

    python3 nice_cpu/assembler/niceasm.py -o sound.bin examples_nasm/sound.nasm

`--symbols sound.sym` writes its labels too, for `niceemu --symbols`
and the debugger, `tools/nicemon.py mon --symbols`. A program that
calls the monitor's routines by name, such as `_mon_putc`, or that uses
nice_cpu's runtime, is joined with them before it is assembled
([doc/PROGRAMMING.md](../doc/PROGRAMMING.md#programs-under-the-monitor)).

## Running

`sound.bin` and `hightone.bin` are programs **under the monitor**: they
start at `0x40000`, and return to the monitor with `RET`. Copy one to the
folder `NICE` of the SD card, with a card reader or over the link:

    tools/nicemon.py sd --eth 192.168.1.65 put examples_nasm/build/sound.bin SOUND.BIN

Then type `LOAD "SOUND.BIN"` and `SYS 0x40000`, or `RUN "SOUND.BIN"`, at
BASIC's `READY.`. From the PC, `--monitor` loads it and runs it under
the monitor in one step
([tools/README.md](../tools/README.md#running-a-program-under-the-monitor)):

    tools/nicemon.py load --eth 192.168.1.65 --monitor examples_nasm/build/sound.bin
    make load FILE=examples_nasm/build/sound.bin ETH=192.168.1.65 ARGS=--monitor

`--port /dev/ttyUSB1`, or `PORT=/dev/ttyUSB1` for `make`, takes the
serial port in place of `--eth`.

`niceemu` has no ROM, so the ROM, the monitor and BASIC, built with
`make rom`, is joined in front of the program, and the input types
`SYS 0x40000`, and `HALT` when it has returned. `--wav` writes what the
synthesizer plays to a WAV file, and `--pcm-wav` what the sample player
plays, and `--step-time` makes the time of the program that of its
steps, so that the files have their whole length:

    make rom
    cat build/rom.bin examples_nasm/build/sound.bin > sound_joined.bin
    printf 'SYS 0x40000\rHALT\r' | nice_cpu/emulator/zig-out/bin/niceemu \
        --step-time --wav scale.wav --pcm-wav tone.wav -i - sound_joined.bin

## Testing

    make -C examples_nasm test

runs `sound.bin` and `hightone.bin` under the monitor of the tests,
`build/rom_test.bin`, in `niceemu`, and checks that each returns, and
that the sample player's WAV file has the length that it should.
`make weathertest` at the top runs it.

## Writing programs like these

- [doc/PROGRAMMING.md](../doc/PROGRAMMING.md) says how to write a
  program for the board: [a first stand-alone program in NICE
  assembly](../doc/PROGRAMMING.md#a-first-stand-alone-program-in-nice-assembly),
  [programs under the monitor](../doc/PROGRAMMING.md#programs-under-the-monitor),
  the [three levels](../doc/PROGRAMMING.md#three-levels) of the
  hardware, the ROM, and the libraries, and the memory, the screen, the
  keyboard, and [the sound](../doc/PROGRAMMING.md#the-sound).
- nice_cpu's [doc/ISA.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md)
  is the instruction set, with the
  [assembler's syntax](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#10-assembler-syntax)
  in §10, and its
  [doc/DEVICES.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md)
  the devices, among them
  [the sound](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#12-sound)
  in §12. Its [runtime/ABI.md](https://github.com/MJoergen/nice_cpu/blob/main/runtime/ABI.md)
  says which registers a routine keeps.
- [monitor/README.md](../monitor/README.md#programs) is the monitor for
  a program under it, with the
  [dispatch table](../monitor/README.md#the-dispatch-table) of its
  routines and the [shared routines](../monitor/README.md#the-shared-routines)
  of `monitor/monlib.nasm`.
- [examples_basic/README.md](../examples_basic/README.md#your-own-routine)
  says how to write a routine in assembly for a BASIC program, after
  `examples_basic/sieve.nasm`.
- [doc/SYSTEM.md](../doc/SYSTEM.md) is the board's address map, and
  [doc/EMULATOR.md](../doc/EMULATOR.md) the differences between the
  board and `niceemu`.
