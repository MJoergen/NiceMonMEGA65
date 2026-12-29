# Documentation

The reference documents for NiceMonMEGA65. The [README](../README.md) in
the root is for users of the core files, and
[CONTRIBUTING.md](../CONTRIBUTING.md) is for those who change this
repository.

For those who write programs, or control the board from a PC:

- [PROGRAMMING.md](PROGRAMMING.md) has how to write, build, and run
  programs, in NICE assembly and in C, the C library, and how a program
  uses the screen and the keyboard. Start here.
- [SYSTEM.md](SYSTEM.md) has the address map, the screen and the font,
  the keyboard, the Nexys4DDR's devices, the Ethernet station with the
  port for frames, the SD card slots, the I2C bus with the MEGA65's
  real-time clock, and the differences between the boards.
- [DEBUG_LINK.md](DEBUG_LINK.md) has the debug link, which is remote
  control: the words used for it, such as hold, pause, and step, the
  control register, the UART's baud rate, and the link over TCP.
- [EMULATOR.md](EMULATOR.md) has the known differences between the board
  and the emulator, `niceemu`.
- [RELEASE_NOTES.md](RELEASE_NOTES.md) lists the changes in each release,
  newest first.

More are beside their code:

- [basic/README.md](../basic/README.md) has BASIC, which the board
  starts with: its statements, functions, and errors.
- [monitor/README.md](../monitor/README.md) has the monitor, the part of
  the ROM below BASIC, with the routines that a program calls for the
  screen, the keyboard, the files, and the network.
- [tools/README.md](../tools/README.md) has the tools on the PC,
  `nicemon.py` and its subcommands, which load, run, and debug programs
  on the board.
- [examples_basic/](../examples_basic/README.md),
  [examples_c/](../examples_c/README.md), and
  [examples_nasm/](../examples_nasm/README.md) have the examples, in
  BASIC, in C, and in NICE assembly, and how to build and run them.
- [demo/README.md](../demo/README.md) has the demo, a program that
  shows that the keyboard and the screen work.

Design notes, which record how a part came to be as it is:

- [VIEW.md](VIEW.md) is the design note of `nicemon.py view`, the
  board's screen in a web browser.
- [DEBUGGER.md](DEBUGGER.md) is the design note of the on-board debugger,
  the functions of `nicemon.py mon` with the MEGA65's own keyboard and
  screen, of which stages 1 to 10 are written.
- [SDCARD.md](SDCARD.md) is the design of the storage on the SD cards,
  from the registers to BASIC's `SAVE` and `LOAD`. The controller, the
  slots, the ROM's reading and writing of FAT32 cards, and BASIC's
  statements for the files are written.
- [BASIC_SURVEY.md](BASIC_SURVEY.md) is the survey of the BASIC dialects
  behind the interpreter in the ROM.
- [BASIC.md](BASIC.md) is the design note of that interpreter, with its
  decisions, the room in the ROM, and its ten stages, which are all
  written.
- [BASIC_ROM.md](BASIC_ROM.md) is the design of BASIC's image from a
  card's `BASIC*.ROM`, which replaces BASIC's part of the ROM at the
  first cold start.
- [TLS.md](TLS.md) is the design of HTTPS, the TLS 1.3 client in the
  ROM's third image, on the MEGA65.
- [HTTP.md](HTTP.md) is the design of the monitor's HTTP client, which
  BASIC's `HTTP$` and programs in C call.
- [SSH.md](SSH.md) is the design of the SSH server and the SSH client,
  which BASIC's `TCP LISTEN` and `TCP OPEN` reach with `SSH`.

For those who change this repository:

- [monitor/INTERNALS.md](../monitor/INTERNALS.md) has what the monitor
  keeps for itself: the routines with no entries, FAT32, the
  scrollback, every word of its RAM, the ROM's words, and the build
  and the tests.
- [basic/INTERNALS.md](../basic/INTERNALS.md) has how BASIC keeps a
  program in memory: the lines, their tokens, the variables, and the
  strings, and every word of BASIC's own RAM.
- [tls/README.md](../tls/README.md) has the TLS image, the ROM's third
  image, with TLS and SSH: its pieces, its build, its tests, and its
  words.
- [src/README.md](../src/README.md) and
  [src/eth/README.md](../src/eth/README.md) are block diagrams of the
  system and of its Ethernet station.
- [synth/README.md](../synth/README.md) has the Vivado builds of the
  boards, with their timing and size, and
  [synth/HISTORY.md](../synth/HISTORY.md) the history of those numbers.
- [CODING_STYLE.md](CODING_STYLE.md) is the style that the VHDL follows.
- [RELEASE.md](RELEASE.md) describes how a release is made.
