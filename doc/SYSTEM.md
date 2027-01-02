# The system

This is the system that a program sees on the MEGA65 R3 and R6, and on
the Nexys4DDR: the address map, the screen and the font, the keyboard,
the Nexys4DDR's devices, the Ethernet station, which every board has,
with the port for frames, the SD card slots, the sound, the I2C
bus, with the MEGA65's real-time clock, and at the end a list of
[the differences between the boards](#the-differences-between-the-boards).
[PROGRAMMING.md](PROGRAMMING.md) says how to write a program for it, and
[EMULATOR.md](EMULATOR.md) lists where it differs from `niceemu`.

Some words used here come from other documents:

- **The core** is the NICE CPU, and **the link** is the debug link, the
  remote control with which a PC, the host, reads and writes the board's
  memory. [DEBUG_LINK.md](DEBUG_LINK.md) has the link, and the words
  hold, start, clear, hide, and pause, which are what the link does to
  the core and the memory.
- **DEVICES.md** is nice_cpu's
  [doc/DEVICES.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md),
  which specifies the devices, and which this system follows. It is
  always cited with a section number. DEBUG.md, ISA.md, and
  MICROARCH.md are nice_cpu's too, in `nice_cpu/doc/`.
- **The runtime** is nice_cpu's start-up code and library, which a
  program is built with.

`src/nicemon.vhd` is the system, and its header is the authoritative
address map.

## Address map

The link and the core's data accesses see the same addresses, but for the
debug registers at `0xFFFFFFD0`–`FF`, which only the link sees, and the
console and the read counter, which the link reads as 0 without a side
effect and does not write ([DEBUG.md §3](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#3-requests-and-answers)).

| Address | What it is |
|---|---|
| `0x00000000`–`0xFFFFFFFF` | RAM, wherever nothing below is: 128K words on the MEGA65 and 64K on the Nexys4DDR, repeated through the address space (see [Stack, heap, and variables](#stack-heap-and-variables)). `0xFFFFFF9E` reads the number of words. |
| `0x00000000`–`0x0000FFFF` | The ROM, 64K words on the MEGA65 and 32K, to `0x7FFF`, on the Nexys4DDR, in a bitstream built with one, in front of the RAM here alone: it does not repeat with the RAM. The core boots from it at reset, instead of waiting held for a host. Its image ends at `0x7FFF`. A write to it also writes the RAM under it, which a read sees once the ROM is hidden, or, at any time, at another address of the word, such as `0x00040000`, where a program is (see [The RAM under the ROM](#the-ram-under-the-rom)). Its lower part, `0x0000`–`0x27FF`, the monitor's, takes no write itself. Its upper part, from `0x2800`, BASIC's, takes the link's writes, and the core's until the core first writes to the lower part, which locks it until the FPGA is configured again; then the core's are dropped ([BASIC_ROM.md](BASIC_ROM.md#the-rom)). On the Nexys4DDR, whose block RAMs are too few for a ROM that takes writes, the upper part drops them too. A reset, a start, or a clear does not open the lock, and a clear does not touch the ROM. Bit 3 of the control register hides it, and the RAM under it keeps its words meanwhile ([DEBUG_LINK.md](DEBUG_LINK.md#the-control-register)). [PROGRAMMING.md](PROGRAMMING.md#programs-in-the-rom) has what a program in the ROM must do. |
| `0x10000000`–`0x5FFFFFFF` | The byte windows of [nice_cpu's DEVICES.md §9](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#9-byte-windows): a word, a byte, or a halfword of the RAM, or of the ROM while it is shown, at a byte address, for the core's data accesses and the link (see [The byte windows](#the-byte-windows)). |
| `0xFFFB0000`–`0xFFFB00FF` | The block for storage of [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card), on every board: the 128 words of the SD card's buffer at `0xFFFB0000`–`7F`, which `SD_BUF0`–`SD_BUF7` show 8 at a time. The other words read 0 and take no write. |
| `0xFFFC0000`–`0xFFFC00FF` | The block for input of [nice_cpu's DEVICES.md §14](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#14-keys-held-down-and-joysticks), on every board: the keys held down at `0xFFFC0000`–`07`, and their signature, `0x4B455953`, at `0xFFFC0008`; and the two joysticks at `0xFFFC0010` and `11`, and their signature, `0x4A4F5953`, at `0xFFFC0012`. The other words read 0. A program's write is dropped. A host on the debug link holds keys and switches of its own with a write to `0xFFFC0000`–`07`, `10`, and `11` (see [The keys held down](#the-keys-held-down) and [The joysticks](#the-joysticks)). |
| `0xFFFD0000`–`0xFFFD7FFF` | The block for video of [nice_cpu's DEVICES.md §1.12 and §13](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#112-bitmap-mode), on the MEGA65: the sprites' positions and control words at `0xFFFD0000`–`00FF`, their palettes at `0xFFFD1000`–`17FF`, the palette of the bitmap mode and the high-resolution mode at `0xFFFD2000`–`20FF`, the palettes of the rows of the latter at `0xFFFD3000`–`31FF`, and the sprites' bitmaps at `0xFFFD4000`–`7FFF`. Each word keeps the bits that DEVICES.md says, and the reserved words between them read 0 and take no write. The block is 0 at power-up and after a clear (see [The bitmap mode](#the-bitmap-mode) and [The sprites](#the-sprites)). On the Nexys4DDR the block is RAM. |
| `0xFFFE0000`–`0xFFFE1FFF` | The font RAM of [nice_cpu's DEVICES.md §1.8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#18-font): 256 glyphs of 32 rows, one word a row, read and written, with bits 31..16 reading 0. It is 0 at power-up and after a clear, and a start keeps it (see [The font](#the-font)). |
| `0xFFFE2000`–`0xFFFE3FFF` | The character ROM: Spleen, in the layout of the font RAM. A write is dropped. |
| `0xFFFF0000`–`0xFFFF7FFF` | The screen: 32768 words of memory of their own, the emulator's 80×32 screen and room for scrolling. The 2560 words from the display offset are shown on VGA and HDMI, or VGA only on the Nexys4DDR (see [The screen](#the-screen)), and the link reads them all. |
| `0xFFFF8000`–`0xFFFF9FFF` | On the MEGA65, the last 8192 words of a picture of [the high-resolution mode](#the-high-resolution-mode), a memory of their own. On the Nexys4DDR they are RAM. |
| `0xFFFFA000`–`0xFFFFFEFF` | RAM: the top words of the RAM, as it repeats. The stacks and the monitor's variables are here (see [Stack, heap, and variables](#stack-heap-and-variables)). On the Nexys4DDR the screen ends at `0xFFFF1FFF`, and `0xFFFF2000`–`0xFFFF7FFF` are RAM too, the words `0x2000`–`0x7FFF`, which are under the ROM. |
| `0xFFFFFF00`–`0xFFFFFFFF` | The I/O page: nice_cpu's devices, the board's registers, and the link's debug registers (see [I/O registers](#io-registers)). |

### The byte windows

The memory is word-addressed: each address is a word of 32 bits. C and
WebAssembly hold byte addresses, and read and write single bytes and
halfwords. The byte windows let a data access take a byte address, so
that such a load or store is one `MOVE`, with no shifts and masks.

A window address A has the window in its top four bits, and the byte
address in the rest. It reaches the word W = (A >> 2) AND `0x03FFFFFF`,
and byte A mod 4 of it, or halfword bit 1 of A. Byte 0 is bits 7..0 of
the word, and halfword 0 bits 15..0, as in WebAssembly.

| Window | Addresses | A read returns | A write changes |
|---|---|---|---|
| Word | `0x10000000`–`0x1FFFFFFF` | Word W. | Word W. |
| Byte | `0x20000000`–`0x2FFFFFFF` | The byte, zero-extended. | The byte, to bits 7..0 of the value. |
| Signed byte | `0x30000000`–`0x3FFFFFFF` | The byte, sign-extended. | As the byte window. |
| Halfword | `0x40000000`–`0x4FFFFFFF` | The halfword, zero-extended. | The halfword, to bits 15..0 of the value. |
| Signed halfword | `0x50000000`–`0x5FFFFFFF` | The halfword, sign-extended. | As the halfword window. |

So the byte address of word W is 4 × W, and a window adds its base to
it. For example, the word at `0x8000` has the byte address `0x20000`.
If it holds `0x12A4C6E8`:

| Address | Window | A read returns |
|---|---|---|
| `0x10020000` | Word | `0x12A4C6E8` |
| `0x20020000` | Byte 0 | `0x000000E8` |
| `0x20020001` | Byte 1 | `0x000000C6` |
| `0x20020003` | Byte 3 | `0x00000012` |
| `0x30020001` | Signed byte 1 | `0xFFFFFFC6` |
| `0x40020000` | Halfword 0 | `0x0000C6E8` |
| `0x50020000` | Signed halfword 0 | `0xFFFFC6E8` |
| `0x50020002` | Signed halfword 1 | `0x000012A4` |

A write of `0x000003FF` to `0x20020001` changes byte 1 only, and the
word then holds `0x12A4FFE8`: the bits of the value above bit 7 are
dropped. The word window ignores bits 1..0 of A, and the halfword
windows bit 0, so an access through a window never straddles two words.
With the byte address in R2, a program reads the byte with
`MOVE R1, @0x20000000[R2]`, and writes R1 to it with
`MOVE @0x20000000[R2], R1`.

On the board:

- **One access.** A write through a window changes its byte or halfword
  in one access to the RAM, with byte enables, so the rest of the
  word is not read and written back. A read of a
  byte or a halfword takes a cycle more than a read of a word, for the
  timing at 100 MHz.
- **The RAM repeats.** W reaches the first 64M words, `0x00000000`–
  `0x03FFFFFF`, and the RAM repeats through them as through the whole
  address space, so W reaches the word that its plain address does: RAM
  word W mod 128K on the MEGA65, or W mod 64K on the Nexys4DDR. While
  the ROM is shown, W from 0 to `0xFFFF` on the MEGA65, or to `0x7FFF`
  on the Nexys4DDR, is the ROM's word. A window
  never reaches the screen, the font, or the I/O registers.
- **No code.** An instruction fetch from a window reads the RAM that
  the address aliases, where the emulator reads 0, so no code runs
  through a window.
- **The link** reads and writes through the windows as the core does.

A C or wasm program built with nicewasm's `--byte-windows`, or
`nicebuild.py --byte-windows`, uses them ([PROGRAMMING.md](PROGRAMMING.md)).

### Stack, heap, and variables

The board decodes only the low 17 bits of a RAM address on the MEGA65,
and the low 16 on the Nexys4DDR, so the RAM repeats through the address
space ([nice_cpu's DEVICES.md §8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#8-systems-built-on-the-fpga-core), Aliasing). Each word of the RAM has many
addresses, and a program picks the one that suits it. The top of the
address space is the top of the RAM: on the MEGA65, `0xFFFFF000` is RAM
word `0x1F000`, as are `0x0001F000` and `0x0003F000`. Where a device or
the screen is, its address reaches the device instead, and the RAM word
behind it is reached by another address. So on the MEGA65,
`0xFFFF0000`–`9FFF` is the screen and the rest of a picture of
[the high-resolution mode](#the-high-resolution-mode), and the RAM
words `0x10000`–`0x19FFF` are reached at `0x00010000`–`0x00019FFF`.

A program that the tools load at 0, with the ROM hidden, has its code
and its data from 0 up, and the runtime's start-up code sets SP to
`0xFFFFFF00`, so its stack grows down from the top of the RAM:

| RAM words, MEGA65 | Nexys4DDR | What |
|---|---|---|
| `0x00000` and up | `0x0000` and up | The program: its code, its static data, and, for C, its wasm linear memory. |
| below `0x1FF00` | below `0xFF00` | The stack, from SP = `0xFFFFFF00` down. |
| `0x1FF00`–`0x1FFFF` | `0xFF00`–`0xFFFF` | The words behind the I/O page. A program reaches those at `0xFFFFFF02`–`07`, `11`–`1F`, and `D0`–`FF`, where it has no registers. |

A program under the monitor starts at `0x40000`, the RAM's first word,
above the ROM, whose images are the monitor's at `0x0000`, BASIC's
at `0x2800`, and, on the MEGA65, the TLS image at `0x8000` and BASIC's
compiler at `0xE000`, and shares
the monitor's stack. The monitor keeps the top 4K
words for itself, and BASIC the words below them, as many as its image
says, 4K for the core's own BASIC. So the stack grows down from
`0xFFFFE000` ([monitor/README.md](../monitor/README.md)):

| RAM words, MEGA65 | Nexys4DDR | Address | What |
|---|---|---|---|
| `0x00000` and up | `0x0000` and up | `0x00040000` and up | The program and the stack: 120K words on the MEGA65, and 56K on the Nexys4DDR. Its first words are [the RAM under the ROM](#the-ram-under-the-rom). BASIC's program, its variables, and its arrays are here, up to `HIMEM`, `0x5C800` on the MEGA65 and `0x4DC00` on the Nexys4DDR. |
| `0x1C800`–`0x1DBFF` | | `0xFFFFC800`–`DBFF` | On the MEGA65, whose ROM has the TLS image, the TLS area of its client ([monitor/README.md](../monitor/README.md#tls)). A load writes no word in it, and BASIC's `HIMEM` leaves it free. |
| below `0x1E000` | below `0xE000` | below `0xFFFFE000` | The stack of BASIC, the monitor, and the program, from SP = `0xFFFFE000` down. A load (`LOAD`, `bin_line`) writes no word in its first 1K words, `0x5DC00`–`0x5DFFF` and `0x4DC00`–`0x4DFFF`, which BASIC's `HIMEM` leaves free too. |
| `0x1E000`–`0x1EFFF` | `0xE000`–`0xEFFF` | `0xFFFFE000`–`EFFF` | BASIC's variables ([basic/INTERNALS.md](../basic/INTERNALS.md#basics-ram)). |
| `0x1F000`–`0x1F3FF` | `0xF000`–`0xF3FF` | `0xFFFFF000`–`F3FF` | The monitor's variables ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-monitors-ram)). |
| `0x1F400`–`0x1F70D` | `0xF400`–`0xF70D` | `0xFFFFF400`–`F70D` | The state of the loader of BASIC's image from a card, at the cold start ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-loader-of-basic)). |
| `0x1F70E`–`0x1F87F` | `0xF70E`–`0xF87F` | `0xFFFFF70E`–`F87F` | Kept for the monitor, and not used. |
| `0x1F880`–`0x1FEFF` | `0xF880`–`0xFEFF` | `0xFFFFF880`–`FEFF` | FAT32's state: the current folder, the volume, the caches of the FAT and of the files, and the names ([monitor/INTERNALS.md](../monitor/INTERNALS.md#fat32)). |

The heap of a C program is in its wasm linear memory, after its static
data and its C stack, which are there too: `malloc` takes more of the
linear memory with `memory.grow`, up to the cap that the program was
built with. The NICE stack, which holds the return addresses and the
registers that a call saves, is the one that SP points at. So the
program, its linear memory, and the NICE stack must all fit in the RAM,
and nothing checks that the stack does not grow into the program. A
program learns the size of the RAM from `0xFFFFFF9E`
([PROGRAMMING.md](PROGRAMMING.md#the-memory)).

The stack has a second limit, the screen. On the MEGA65 the addresses
below `0xFFFFA000` are the words of a picture, not the RAM's, so a stack
from `0xFFFFFF00` has `0x5F00` words, nearly 24K, and one under the
monitor, from `0xFFFFE000`, has 16K. A deeper stack writes into the
picture of the high-resolution mode, from its row 409 to its last. On
the Nexys4DDR the screen ends at `0xFFFF2000`, so a stack from
`0xFFFFFF00` has `0xDF00` words, nearly 56K, and one under the monitor,
from `0xFFFFE000`, has `0xC000`, 48K.

In the emulator the memory has 2^32 words and does not repeat, so the
same addresses work there, but each is a word of its own.

### The RAM under the ROM

The ROM is at the first words of the address space alone, and does not
repeat with the RAM. So the first words of the RAM, which are under it,
are at their other addresses while the ROM is shown:

| Board | The ROM | The RAM under it |
|---|---|---|
| MEGA65 | `0x0000`–`0xFFFF` | `0x00040000`–`0x0004FFFF`, and `0x00020000`–`0x0002FFFF` |
| Nexys4DDR | `0x0000`–`0x7FFF` | `0x00040000`–`0x00047FFF`, `0x00010000`–`0x00017FFF`, and all but the first 8K words at `0xFFFF2000`–`0xFFFF7FFF` |

`0x00040000` is where a program under the monitor starts, and where
BASIC keeps its program
([#238](https://github.com/MJoergen/NiceMonMEGA65/issues/238)). The
core's data accesses, its fetches, the byte windows, and the link
reach those words there, as plain RAM: a write there never goes to the
ROM, and does not lock it. A write to the ROM's addresses while the ROM
is shown still writes them too, so a stray write there changes the
program: `POKE 0x100, 1` changes BASIC's program on both boards.

### I/O registers

The words `0xFFFFFF00`–`FF` are the I/O page. Most of its devices are
nice_cpu's, and the rows below say what differs on the board. The
words `0xFFFFFF02`–`07` and `11`–`1F` are RAM, and so are
`0xFFFFFFD0`–`FF` for the core, where only the link has registers.

| Address | What it is |
|---|---|
| `0xFFFFFF00` | The console of [nice_cpu's DEVICES.md §1.2](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#12-console). Its output goes to the line, the UART or a host over TCP, and its input comes from the line and the keyboard, through the input FIFO (below). A break on the UART, or a host's half-close over TCP, ends the line's input, and a read returns `0x200` once the bytes before it are read, until a start or the next connection ([DEBUG_LINK.md](DEBUG_LINK.md#the-debug-link-over-tcp)). The keyboard's bytes still come ([nice_cpu's DEVICES.md §8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#8-systems-built-on-the-fpga-core)). |
| `0xFFFFFF01` | The read counter of [nice_cpu's DEVICES.md §1.7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#17-read-counter), as in the emulator. A start keeps it. |
| `0xFFFFFF02`–`0xFFFFFF07` | Memory, as in the emulator. nice_cpu's [DEVICES.md §8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#8-systems-built-on-the-fpga-core) reserves them for I/O, and the board has no device there. |
| `0xFFFFFF08`–`0xFFFFFF0F` | The sound of [nice_cpu's DEVICES.md §12](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#12-sound), as in the emulator: the FM synthesizer at `0xFFFFFF08`–`09`, and the sample player at `0A`–`0C`, which the Nexys4DDR does not have (see [The sound](#the-sound)). `0D`–`0F` are reserved: they read 0 and take no write. A start of the core resets both. |
| `0xFFFFFF10` | The frame counter of [nice_cpu's DEVICES.md §1.11](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#111-frame-counter): the frames that the display has shown since the reset of the system, about 60 a second, counted at the start of each vertical blank. It counts on every board, while the core runs, is held, or is paused, and a write is dropped. Only a reset of the system resets it. |
| `0xFFFFFF11`–`0xFFFFFF1F` | Memory, as in the emulator. nice_cpu's [DEVICES.md §8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#8-systems-built-on-the-fpga-core) reserves them for I/O, and the board has no device there. |
| `0xFFFFFF20`–`0xFFFFFF3F` | The math unit of [nice_cpu's DEVICES.md §2](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#2-math-unit), as in the emulator. |
| `0xFFFFFF40`–`0xFFFFFF5F` | The performance counters of [nice_cpu's DEVICES.md §3](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#3-performance-counters). The cycles are those of the board's clock, at 100 MHz on the MEGA65 and 90 MHz on the Nexys4DDR, and the microseconds come from it, so they are real time. The instructions and the event counters count as the emulator's do. A read of a low word by the link takes the snapshot, as the core's does, where `niceemu --link` takes none. |
| `0xFFFFFF46`–`0xFFFFFF49` | The clock of the time of day of [nice_cpu's DEVICES.md §10](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#10-clock), within the performance counters, counted from the board's clock. After a reset it is not set, until the ROM's monitor sets it from the MEGA65's real-time clock at its start (see [The I2C bus](#the-i2c-bus)), or a program sets it. It keeps local time, as the real-time clock does. Only a reset of the system resets it: a start keeps the time, and it runs while the core is held, paused, or halted. A read of `0xFFFFFF46` by the link takes the snapshot too. |
| `0xFFFFFF52` | The word of random numbers of [nice_cpu's DEVICES.md §15](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#15-random-numbers), within the performance counters: each read gives another 32 bits, never 0 (see [Random numbers](#random-numbers)). A write is ignored, and no reset restarts it. |
| `0xFFFFFF53` | The raw sample of the board's source of noise, which the word of random numbers mixes in: a count of the samples in bits 31..16, and the last sample in bits 15..0 (see [Random numbers](#random-numbers)). A write is ignored. The emulator reads 0 there, as a system with no source does. |
| `0xFFFFFF60`–`0xFFFFFF7F` | The fetch statistics of [MICROARCH.md §8.1](https://github.com/MJoergen/nice_cpu/blob/main/doc/MICROARCH.md#81-fetch-statistics), which the emulator does not have. With the multi-cycle core (`NICE=multi`), only two of them count. |
| `0xFFFFFF80`–`0xFFFFFF87` | The screen's registers: the cursor, the display offset, the font base, and the mode word (see [The screen](#the-screen)). |
| `0xFFFFFF88`–`0xFFFFFF8F` | The floating-point unit of [nice_cpu's DEVICES.md §11](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#11-floating-point-unit), as in the emulator: a stack of up to 16 binary64 values, on every board. A command takes cycles, and a request that comes while one runs stalls until it ends. A start of the core resets it. |
| `0xFFFFFF90`–`0xFFFFFF9F` | The Nexys4DDR's LEDs, seven-segment display, buttons, and switches at `0xFFFFFF90`–`96` (see [The Nexys4DDR's devices](#the-nexys4ddrs-devices)). On the MEGA65 they read 0 and take no write. On every board, the I2C master is at `0xFFFFFF97`–`9C` (see [The I2C bus](#the-i2c-bus)), `0xFFFFFF9D` is reserved and reads 0, `0xFFFFFF9E` reads the words of the RAM, `0x20000` on the MEGA65 and `0x10000` on the Nexys4DDR, and takes no write, and `0xFFFFFF9F` is the UART's baud rate (see [The baud rate](DEBUG_LINK.md#the-baud-rate)). The emulator has memory there, which reads 0 after a clear, so a program takes 0 to mean no limit. |
| `0xFFFFFFA0`–`0xFFFFFFAF` | The SD card controller of [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card), with 2 slots on the MEGA65 and 1 on the Nexys4DDR (see [The SD card slots](#the-sd-card-slots)). |
| `0xFFFFFFB0`–`0xFFFFFFBF` | The network station of [nice_cpu's DEVICES.md §6](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#6-network-station), on every board: the Ethernet station's addresses, its counts of frames, and the state of the debug link over TCP (see [The Ethernet station](#the-ethernet-station)). |
| `0xFFFFFFC0`–`0xFFFFFFCF` | The port for Ethernet frames of [nice_cpu's DEVICES.md §7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#7-ethernet-frames), on every board: a queue of the frames received, 256 chunks of 32 bytes, and a send buffer, through which a program sends and receives frames of its own (see [Ethernet frames](#ethernet-frames)). |
| `0xFFFFFFD0`–`0xFFFFFFDF` | The debug registers of [DEBUG.md §6](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#6-the-debug-registers), for the link only, here and below: 4 watchpoints, at `0xFFFFFFD4`–`DB`. `0xFFFFFFD0`–`D3` and `D7` are reserved: they read 0 and take no write. While a watchpoint is enabled, the pipelined core runs more slowly. A data access of the core here, and below, goes to the RAM. |
| `0xFFFFFFE0`–`0xFFFFFFEF` | R0–R15 of the core, read live while it runs. The multi-cycle core adds 1 to R15 for each word it fetches, so its live R15 may be the address of a constant word, or of the word after the instruction it carries out. |
| `0xFFFFFFF0`–`0xFFFFFFFF` | The control register ([DEBUG_LINK.md](DEBUG_LINK.md#the-control-register)), the halt reason, never 5 here, the link's version, `0x10`, the free space of the 2048-byte input FIFO, the stop, and 4 breakpoints at `0xFFFFFFF8`–`FB`. |

Instruction fetches from `0xFFFFFF00`–`0xFFFFFFFF` read 0, as [ISA.md §8.3](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#83-input-and-output)
requires.

**The console's input** waits for the core in a FIFO of 2048 bytes. Its
bytes come from the line, which is the UART or a host over TCP, and
from the keyboard:

- A UART byte that arrives when the FIFO is full is lost, and the link
  sends its `o` notice. Over Ethernet, such a byte waits up to 50 ms for
  room, and holds back the bytes behind it, before it is lost with `o`,
  as TCP can wait.
- A keyboard byte waits until the FIFO has room for two, so that a UART
  byte still finds room, and keys typed meanwhile may be lost (see
  [The keyboard](#the-keyboard) and
  [The Nexys4DDR's devices](#the-nexys4ddrs-devices)).
- A break ends the line's input. To end a program's input from a
  terminal, send one ([tools/README.md](../tools/README.md) says how).
  The line's bytes after it are lost, until a start, or a host's
  connection over Ethernet, clears the end of the line's input. A
  keyboard byte goes in after a break as before it, so that a program
  that reads on, as the monitor does, gets the keys.
- While the core is held in reset or has halted, the bytes of the line
  and the keyboard are dropped. While it is paused, they go into the
  FIFO.

**The counters and the math unit** are nice_cpu's own
modules, and behave as the emulator's:

- They are reset with the system, and each time the core starts, as the
  emulator's are when it starts, but not while the link holds the core,
  so the link reads them after a halt. The clock of the time of day is
  the exception: only a reset of the system resets it.
- After a halt, the instruction counter holds the steps that the
  emulator prints.
- The cycle counter runs only while the core runs, so it stops at a
  halt, as the emulator's does.

## The screen

The screen at `0xFFFF0000` is shown on the VGA connector and on the HDMI
connector, at 1280×1024 and 60 Hz, as 80 columns and 32 rows of characters
of 16×32 pixels, as in the emulator, which fill the picture. The
on-board debugger ([DEBUGGER.md](DEBUGGER.md)) draws its strip of 4 rows
over the last 4 rows or the first 4 while it is shown, and hides them.

Word `80 * row + column` is one character, as in nice_cpu's DEVICES.md
§1:

| Bits | What they are |
|---|---|
| 31..20 | The background color: red, green, and blue, with 4 bits each |
| 19..8 | The foreground color, in the same way |
| 7..0 | The character's code, ISO 8859-1 |

A color component `n` gives the byte `n × 0x11`, so `0xF` is full
intensity and `0x0` is none. A write of `0x000FFF41` to `0xFFFF0000`
puts an `A` in the top left corner, white on black, and one of
`0xF00FFF42` to `0xFFFF0001` a white `B` on red next to it. A word with
only a character, such as `0x41`, is black on black. Unlike in NICE's
original IDE of 2004, the foreground is not inverted. The screen is 0
at power-up, which shows as black, and `nice_screen_clear` fills it
with blanks.

The screen's memory is 32768 words, `0xFFFF0000`–`0xFFFF7FFF` (8192
words, `0xFFFF0000`–`0xFFFF1FFF`, on the Nexys4DDR), of which the display
shows 2560 from the display offset, so a program scrolls by adding
80 to the offset and writing the next row after the rows shown, and scrolls
back by taking 80 away, as the QNICE monitor does. The offset wraps at the
end of the memory. The display also has a cursor, which swaps the colors
of its character. The registers are numbered as the VGA registers of
QNICE-FPGA, at `0xFF30` there:

| Address | Register |
|---|---|
| `0xFFFFFF80` | State. Bit 6 shows the cursor, bit 5 makes it blink, about twice a second, bit 4 makes it small, the bottom 4 lines of the character, and bit 10 enables the display offset. Bits 11..4 are kept and read back; the rest read 0. |
| `0xFFFFFF81` | The cursor's column, 0 to 79. |
| `0xFFFFFF82` | The cursor's row, 0 to 31. |
| `0xFFFFFF85` | The display offset, in words, 0 to 32767 (8191 on the Nexys4DDR). It takes effect when bit 10 of the state is set. |
| `0xFFFFFF86` | The font base of [nice_cpu's DEVICES.md §1.8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#18-font), all 32 bits kept and read back: `0xFFFE0000` shows the font RAM, and 0 shows the character ROM, as do the other values, which are reserved (see [The font](#the-font)). |
| `0xFFFFFF87` | The mode word of [nice_cpu's DEVICES.md §1.10](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#110-chunky-mode): 0 shows the text, 1 the chunky mode, 2 the bitmap mode, and 3 the high-resolution mode, and bit 8 shows the sprites over each (see [The chunky mode](#the-chunky-mode), [The bitmap mode](#the-bitmap-mode), [The high-resolution mode](#the-high-resolution-mode), and [The sprites](#the-sprites)). Bit 9 turns on the attributes of the text (see [Underline and blink](#underline-and-blink)). Bit 10 gives each row of the high-resolution mode a palette of its own. On the MEGA65 a write of 0 to 3, or of `0x100` to `0x103`, keeps the value, alone or with bit 9, bit 10, or both, and any other write keeps 0. The Nexys4DDR has only the text with its attributes, and there only a write of `0x200` keeps its value, and any other keeps 0. |

The words `0xFFFFFF83` and `84` read 0 and take no write. In
the emulator these addresses are memory, so a program that writes them runs
there too, without scrolling. Reset, and the clear of the memory (bit 2 of
the control register, which `nicemon.py load` and `nicemon.py run` set), set the offset,
the font base, and the mode word to 0 and turn the cursor off, as at the
start of the emulator. `niceemu --window` draws the same cursor from these
words, as [nice_cpu's DEVICES.md §1](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#1-console-screen-and-read-counter) says, but has no display offset.
A column or row out of range shows no cursor there, where here only
bits 6..0 of the column and 4..0 of the row are kept.

### Underline and blink

With bit 9 of the mode word set, two bits of each word of the text are
attributes of its character, as in
[nice_cpu's DEVICES.md §1.1](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#11-screen):

| Bit | What it does |
|---|---|
| 8 | Underlines the character, with two lines of the foreground color at the bottom of its cell. |
| 20 | Makes the character blink, about twice a second, at the pace of a blinking cursor. While it is off, only the background shows. |

They are the lowest bit of the blue of each color, so each blue has 3
bits then, and 8 steps from none to full. The colors of white on black
text, `0x000FFF00`, have bit 8 set, so a program that turns the
attributes on writes `0x000FFE00` for white text without an underline.

This underlines a blinking `A` in the top left corner:

                    MOVE    @0xFFFFFF87, 0x200        ; the attributes
                    MOVE    @0xFFFF0000, 0x001FFF41   ; A, with both bits

Every board has the attributes. The other modes keep bit 9 and ignore
it, and the debugger's strip and page have no attributes. The monitor
and BASIC leave the bit off, and BASIC's `GRAPHIC` keeps it as a program
set it.

### The chunky mode

In the chunky mode, the program's 32 rows show 160×128 pixels instead
of the characters, each a square of 8×8 pixels of the picture. Word
`160 * y + x` from the display offset is the pixel in column `x`, 0 to
159, and row `y`, 0 to 127, so the 20480 words of a picture fit once in
the screen's 32768. The pixel's color is the word's background color,
bits 31..20, and its other bits are ignored, so a screen of blanks looks
the same in both modes. The cursor and the font are not shown, and the
debugger's strip and page are drawn as in the text.

A program writes 1 to `0xFFFFFF87` and reads the word back: 1 means that
the board has the mode, and 0 that it has not, as on the Nexys4DDR,
whose 8192 words of the screen hold no picture. `niceemu --window` shows
the mode too, but without the display offset.

The monitor keeps its history of the rows that left the screen in the
words after a picture's 20480, so a picture of this mode or the bitmap
mode leaves it. BASIC shows the pictures and sets their pixels with
`GRAPHIC`, `DOT`, `RDOT`, and `PALETTE`, and no `POKE`
([basic/README.md](../basic/README.md#pictures)).

### The bitmap mode

In the bitmap mode, mode 2 of `0xFFFFFF87`, the program's 32 rows show
320×256 pixels, each a square of 4×4 pixels of the picture, as in
[nice_cpu's DEVICES.md §1.12](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#112-bitmap-mode).
A pixel is a byte, so a word holds four. The pixel in column `x`, 0 to
319, and row `y`, 0 to 255, is byte `x mod 4` of word
`80 * y + x / 4` from the display offset, where byte 0 is bits 7..0.
The 20480 words of a picture fit once in the screen's 32768. The byte
is an index into the palette at `0xFFFD2000`–`20FF`, whose word
`0x00RRGGBB` is the pixel's color, with 8 bits for each of red, green,
and blue. The cursor and the font are not shown, and the debugger's
strip and page are drawn as in the text.

The palette keeps bits 23..0 of a word, and bits 31..24 read 0. It is
0 at power-up and after a clear, so a program fills it before it shows a
picture, and a start keeps it. A program writes 2 to `0xFFFFFF87` and
reads the word back: 2 means that the board has the mode, and 0 that it
has not, as on the Nexys4DDR.

The frame counter at `0xFFFFFF10` counts the frames that the display
has shown, at the start of each vertical blank, so a program that waits
for it to change draws its next picture while the display shows none.

### The high-resolution mode

In the high-resolution mode, mode 3 of `0xFFFFFF87`, the program's 32
rows show 640×512 pixels, each a square of 2×2 pixels of the picture,
as in [nice_cpu's DEVICES.md §1.13](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#113-high-resolution-mode).
A pixel is 4 bits, so a word holds eight. The pixel in column `x`, 0 to
639, and row `y`, 0 to 511, is in word `0xFFFF0000 + 80 * y + x / 8`, in
the 4 bits from bit `4 * (x mod 8)`, so the leftmost is in bits 3..0.
They choose one of the first 16 colors of the bitmap mode's palette,
`0xFFFD2000`–`200F`. The display offset, the cursor, and the font are
ignored, and the debugger's strip and page are drawn as in the text.

A picture is 40960 words, `0xFFFF0000`–`9FFF`, more than the screen's
32768. The last 8192, from `0xFFFF8000`, are a memory of their own. They
are 0 at power-up and after a clear, and a start keeps them. The
core and the link read and write them as the others, and a read of the
core takes a clock cycle more. An instruction there is not fetched
from this memory but from the RAM, so a program keeps no code there.

A program writes 3 to `0xFFFFFF87` and reads the word back: 3 means that
the board has the mode, and 0 that it has not, as on the Nexys4DDR.

With bit 10 of the mode word, `0x403`, or `0x503` with the sprites, each
row has 16 colors of its own, so a picture has up to 256. The word at
`0xFFFD3000 + y` is the palette p of row y, 0 to 15, in bits 3..0, and a
pixel of value v in the row has the color at `0xFFFD2000 + 16 * p + v`.
The words keep these 4 bits alone, also while the bit is off, and are 0
at power-up and after a clear. Without the bit, every row has palette 0.
A pixel of value 0 is the background in every palette, where a sprite
behind the foreground shows. A program writes `0x403` and reads it back:
0 means that the board has no palettes of the rows, as the Nexys4DDR and
the cores before V4.2, and the program then writes 3.

The picture takes the words of the monitor's history of rows too.
While the mode word shows the mode, the monitor leaves them alone: it
keeps no row that scrolls off the text, and shows no history, so its
text goes into the picture's first 32 rows alone. And the monitor drops
the history when it finds that a picture of this mode wrote over it: it
keeps a mark, the word `0x54534948`, at `0xFFFF5000`, and starts the
history anew when the mark is gone. It looks when it next keeps a row
or shows the history, in another mode, and writes the mark with the row
that it keeps. So a picture that a program hides keeps its words until
a row scrolls off the text, and from then on such rows are in the
picture's rows 256 to 409. A program that draws only a few pixels may
leave the mark's word as it was, so it writes 0 to it, and the monitor
then shows no history with those pixels in it.

### The sprites

The MEGA65 has the 128 sprites of [nice_cpu's DEVICES.md
§13](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#13-sprites):
images of 32×32 pixels that move over the screen. Bit 8 of the mode word
at `0xFFFFFF87` shows them over the text and each of the pictures, so
the word keeps `0x100` to `0x103`. A program writes one of them and
reads it back: the value means that the board has the sprites, and 0
that it has not, as on the Nexys4DDR.

Each sprite has two words: its position at `0xFFFD0000 + 2n`, with x in
bits 15..0 and y in bits 31..16, both signed, and its control word at
`0xFFFD0001 + 2n`:

| Bit | What it does |
|---|---|
| 31 | Shows the sprite. |
| 27..21 | Its height, 1 to 127 rows of the grid, or 0 for the height of its bitmap. |
| 20..14 | Its width, 1 to 127 columns of the grid, or 0 for the width of its bitmap. |
| 13 | Gives it 8 bits a pixel, in the colors of the bitmap mode's palette. |
| 12 | Puts the sprite behind the foreground of the screen. |
| 11 | Magnifies it in y: each row of the bitmap covers two rows of the grid. Ignored with a height. |
| 10 | Magnifies it in x, its columns likewise. Ignored with a width. |
| 9 | Mirrors it in y, top to bottom. |
| 8 | Mirrors it in x, left to right. |
| 6..0 | The number of its bitmap. |

The control word keeps only these bits. The position is the top left
corner of the sprite, also when it is magnified, mirrored, or has a width
or a height. A sprite of width w shows its whole image in w columns:
column k of them shows column `32 * k / w` of the image, rounded down,
and the rows likewise. The cores before V4.2 have no widths and heights,
and bits 27..14 read 0 there, so a program finds out by reading them
back. The
foreground is the pixels of a character that are set in its glyph and
its underline, while it is not blinked off, the pixels of the chunky
mode whose color is not 0, and those of the bitmap mode and the
high-resolution mode whose color number is not 0. A sprite behind it
shows only on the other pixels.

Each sprite has its own palette of 16 colors at `0xFFFD1000 + 16n`,
`0x00RRGGBB` as in the bitmap mode, where color 0 is transparent. The
128 bitmaps at `0xFFFD4000` are 128 words each: row r of bitmap b is the
4 words from `0xFFFD4000 + 128b + 4r`, 8 pixels of 4 bits a word, the
leftmost in bits 31..28. Sprites share the bitmaps, so one image needs
one store.

A sprite with bit 13 has an image of 32×32 bytes, 256 words, in two
bitmaps: 2k and 2k + 1, for a bitmap number of 2k or 2k + 1. Row r is
the 8 words from `0xFFFD4000 + 256k + 8r`, 4 pixels a word, the leftmost
in bits 7..0, as in the bitmap mode. A pixel of value v has color v of
the bitmap mode's palette at `0xFFFD2000`, in every mode of the screen,
and the sprite's own palette is not used. Value 0 is transparent. In the
text and the chunky mode the screen does not use that palette, so a
program writes it for its sprites. The high-resolution mode shows its
first 16 colors, so a program with both keeps the sprites' own colors in
the words from 16.

A pixel of a sprite is 2×2 pixels of the display, so the positions are
on a grid of 640×512, and a sprite covers 64×64 pixels of the display,
4×2 characters, and twice as many each way when it is magnified. The
display offset does not move the sprites. A sprite partly off the grid
shows the part on it. A sprite with a lower number is in front of one
with a higher number, and where the two overlap only the one in front
counts: if it is behind the foreground, the foreground hides both. The
debugger's strip and page are in front of the sprites. All 128 may share
the same rows, also when they are magnified or have 8 bits a pixel. But
the widths of the sprites that have one may sum to 2048 columns on a row
of the grid, and no more. The display reads the
sprites' words for a row of the grid just before it shows the row, and
for the first row at the end of the vertical blank, some 0.6 ms after
the frame counter counts. So a program that changes its sprites right
after the frame counter changes, within that time, has the display show
no frame half changed. BASIC's `SPRITE`, `MOVSPR`, `SPRCOLOR`,
`SPRDEF`, and `SPRCHAR` write these words
([basic/README.md](../basic/README.md#sprites)).

### The font

The characters are drawn from one of two fonts of 256 glyphs, as in
[nice_cpu's DEVICES.md §1.8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#18-font) and `niceemu --window`. The character ROM at
`0xFFFE2000` holds [Spleen](https://github.com/fcambus/spleen) 16×32 with
the codes of ISO 8859-1, and blocks and arrows at `0x80`–`0x99`, where
ISO 8859-1 has none. `0x00`–`0x1F`, `0x7F`, and `0x9A`–`0x9F` are blank.
The code of each block and arrow is the low byte of its Unicode code
point: the blocks U+2580–U+258F at `0x80`–`0x8F`, such as ▀ at `0x80`,
▄ at `0x84`, and █ at `0x88`, and the arrows ← ↑ → ↓ ↔ ↕ ↖ ↗ ↘ ↙,
U+2190–U+2199, at `0x90`–`0x99`. nice_cpu's DEVICES.md §1.8 has the
rows of each. The word at `0xFFFE3000`, row 0 of `0x80`, reads `0xFFFF`
in a ROM with these glyphs, and 0 in the ROM of a core before V2.6,
where `0x80`–`0x9F` are blank, so a program can tell the two apart.
The font RAM at `0xFFFE0000` holds what a program writes. In both, the
word at the font's address + `32 * c + r` is row `r` of the glyph of code
`c`, row 0 at the top, and its bits 15..0 are the 16 pixels, the leftmost
in bit 15. A set bit is drawn in the foreground color, and a clear bit in
the background color.

The font base at `0xFFFFFF86` selects the font shown: 0, after reset and
a clear, shows Spleen, and `0xFFFE0000` the font RAM. A write to a glyph
shows in the next frame in every cell with its code while the RAM is
selected, and a write to the base changes the whole screen at once. The
debugger's strip and page are always drawn in Spleen.

A program that wants Spleen's letters and a few symbols of its own copies
the ROM into the RAM, 8192 words, changes the glyphs it wants, and writes
`0xFFFE0000` to the base:

                    MOVE    R1, 0xFFFE2000  ; the character ROM
                    MOVE    R2, 0xFFFE0000  ; the font RAM
                    MOVE    R3, 8192
    COPY            MOVE    @R2++, @R1++
                    SUB[M]  R3, R3, 1
            ?!Z     JMP     COPY
                    MOVE    @0xFFFFFF86, 0xFFFE0000  ; show the font RAM

BASIC's `FONT CLR`, `CHARDEF`, and `FONT ON` do this in a program in
BASIC, and at its end BASIC shows Spleen again
([basic/README.md](../basic/README.md#characters-of-your-own)).

The monitor writes 0 to the base at its start and when a program returns
to it, so its text is in Spleen whatever the program did, and the
program's font stays in the RAM. The font RAM is 0 at power-up and after
a clear, and a start keeps it, as it keeps the screen. An instruction
fetch in `0xFFFE0000`–`0xFFFE3FFF` reads the memory that these addresses
alias, and not the fonts: on every board the RAM's words, and never
the ROM's. So a program does not
run from its font
([nice_cpu's DEVICES.md §8](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#8-systems-built-on-the-fpga-core), and [EMULATOR.md](EMULATOR.md)).

The video output comes from MandelbrotMEGA65, which uses the same mode on
the MEGA65. The HDMI output carries the sound too (see [The sound](#the-sound)).

## The keyboard

The MEGA65's own keyboard types into the same input as the UART: what
you type goes to the program while it runs or is paused, and is dropped
while the core is held in reset or has halted. The keys give ASCII, as a
terminal sends it. [nice_cpu's DEVICES.md §1](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#1-console-screen-and-read-counter) defines the bytes of the keys
that every keyboard has, which `niceemu --window` sends too, and the
MEGA65's keyboard follows it. The table has
the MEGA65's keys:

| Key | Byte |
|---|---|
| Letters, digits, symbols | Their ASCII; SHIFT or CAPS LOCK for capitals |
| RETURN | CR |
| INST/DEL | DEL (`0x7F`), also with SHIFT or CTRL |
| RUN/STOP | CTRL-C (`0x03`) |
| ESC, TAB | ESC, TAB |
| Cursor keys | `ESC [ A` to `ESC [ D`, as ANSI terminals send them |
| SHIFT with CRSR→ or CRSR↓ | The other direction, `ESC [ D` or `ESC [ A`, as on the C64 |
| F1, F3, F5, F7, F9, F11 | As xterm sends them: `ESC O P` and `ESC O R` for F1 and F3, and `ESC [ 15 ~`, `ESC [ 18 ~`, `ESC [ 20 ~`, and `ESC [ 23 ~` for the others |
| SHIFT with F1 to F11 | The even keys F2 to F12, as xterm sends them: `ESC O Q`, `ESC O S`, `ESC [ 17 ~`, `ESC [ 19 ~`, `ESC [ 21 ~`, and `ESC [ 24 ~` |
| CLR/HOME | Home, `ESC [ H`, as xterm sends it, also with SHIFT |
| CTRL and MEGA with CRSR↑ or CRSR↓ | Page Up or Page Down, `ESC [ 5 ~` or `ESC [ 6 ~`, as xterm sends them; SHIFT with CRSR↓ is CRSR↑ here too |
| CTRL with a letter | Its control code |
| £, ↑, ← | `\`, `^`, `_` (`\|`, `~`, `` ` `` with SHIFT) |
| SHIFT with `=`, `:`, `;`, `0` | `_`, `[`, `]`, `{` |
| MEGA with `:`, `;` | `{`, `}`, also with SHIFT |

A held key repeats after half a second, 20 times a second. F13, HELP,
NO SCROLL, RESTORE, and the modifiers give nothing. MEGA on its own
changes only `:` and `;`, to `{` and `}`, as on the MEGA65 itself. With
CTRL it makes the cursor keys up and down Page Up and Page Down, and
without CTRL they stay the cursor keys. MEGA and HELP together toggle the
on-board debugger ([DEBUGGER.md](DEBUGGER.md)), and while it has the
focus the keys go to it, not to the core. The keyboard's drive
LED is green while the core runs, like the user LED.

The bytes of a key wait until the core's input has room for them, and
the keyboard is not scanned meanwhile, so a key that is pressed and
released while they wait is lost. A key held down until then is not.

### The keys held down

The keys also show which of them are held down, for a game that must
know how long a key is held, or which keys are held at once. A program
reads them at `0xFFFC0000`–`07`, a bit for each key: bit n mod 32 of the
word at `0xFFFC0000 + n / 32` is set while key n is held. A key's number
is its USB HID usage ID, the number that a USB keyboard sends for it,
such as 0x04 for `A` and 0x50 for Left. The signature at `0xFFFC0008`
reads `0x4B455953`, "KEYS", so a program knows that the keys are there
([nice_cpu's DEVICES.md §14](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#14-keys-held-down-and-joysticks)).
BASIC's `KEY(N)` reads them ([basic/README.md](../basic/README.md)).

The bits follow the keys within a millisecond, also while the program
does not read its input, and also for the keys that type nothing, such
as SHIFT, CTRL, and F13. While the on-board debugger has the focus, the
keyboard's all read 0. On the MEGA65, a key gives the ID of the PC key with the
same legend, or else of the PC key in its place:

| MEGA65 key | ID |
|---|---|
| `A` to `Z`, `1` to `9`, `0` | 0x04 to 0x1D, 0x1E to 0x26, 0x27 |
| RETURN, ESC, INST/DEL, TAB, SPACE | 0x28, 0x29, 0x2A, 0x2B, 0x2C |
| CRSR→, CRSR←, CRSR↓, CRSR↑ | 0x4F, 0x50, 0x51, 0x52 |
| `-`, `=`, `@`, ↑, £, `;`, `:`, ←, `,`, `.`, `/` | 0x2D, 0x2E, 0x2F, 0x30, 0x31, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38 |
| `+`, `*` | 0x57, 0x55, the keypad's |
| F1, F3, F5, F7, F9, F11, F13 | 0x3A, 0x3C, 0x3E, 0x40, 0x42, 0x44, 0x68 |
| CAPS LOCK, while it is locked | 0x39 |
| RUN/STOP, NO SCROLL, CLR/HOME, HELP | 0x48 (Pause), 0x47 (Scroll Lock), 0x4A (Home), 0x75 |
| CTRL, left SHIFT, ALT, MEGA, right SHIFT | 0xE0, 0xE1, 0xE2, 0xE3, 0xE5 |

Each key sets its own bit alone: CRSR← is 0x50, not SHIFT with CRSR→.
RESTORE has no bit. The Nexys4DDR's PS/2 keyboard gives the ID of each
key of a PC keyboard, the keypad's and the right modifiers' too, but for
the keypad's 2, 4, and 8, which give those of Down, Left, and Up, also
with Num Lock on: the board's PIC24 sends the cursor keys as these.
Pause has no ID of its own.

A keyboard may not show every set of keys held at once: a matrix may
show a key that is not held, and a PS/2 keyboard has limits of its own.

**Keys from the host.** A host on the debug link holds keys too, so that
a script can play a game. Its write to one of the 8 words sets the 32
keys of that word that it holds, and a program, and the host, read them
together with the keyboard's. The host writes them while the core is
paused, held, or halted, as it writes every device. They type nothing
into the console, and the on-board debugger's focus does not hide them.
A start and a clear keep them, and only a reset of the board releases
them, so a host writes 0 before it leaves.
[`examples_basic/test/tennis.py`](../examples_basic/test/tennis.py) plays
a game so, on `niceemu`.

### The joysticks

A program reads the two joystick ports of the MEGA65 at `0xFFFC0010`,
joystick 1, and `0xFFFC0011`, joystick 2. A bit is 1 while its switch is
closed:

| Bit | Switch |
|---|---|
| 0 | Up |
| 1 | Down |
| 2 | Left |
| 3 | Right |
| 4 | Fire |

Bits 31..5 read 0, and a later button may have one of them, so a program
tests the bits that it knows. Joystick 1 is the board's port A, and
joystick 2 its port B. The signature at `0xFFFC0012` reads `0x4A4F5953`,
"JOYS", so a program knows that the words are there. Every board has
them, and on the Nexys4DDR, which has no joystick ports, both read 0.
BASIC's `JOY(N)` reads them
([basic/README.md](../basic/README.md#the-joysticks)).

The words show the switches as they are, some 30 ns late, with no
debouncing. A program that reads them once a frame sees each change once.
A joystick types nothing into the console, and sets no bit of the keys,
and the on-board debugger's focus does not hide it. The ports' second and
third buttons and the paddles are not read.

A host on the debug link holds switches as it holds keys: its write to
one of the two words sets the five that it holds of that joystick, and
every read has them together with the port's. A start and a clear keep
them, and only a reset of the board releases them.

## The Nexys4DDR's devices

On the Nexys4DDR, a USB keyboard in the board's USB HID port types into the
same input (the board's PIC24 turns it into PS/2). Its keys give the same
bytes, for a US layout, or for a [Danish one](#the-danish-layout) while
switch 15 is up: Enter is CR, Backspace and Delete are DEL, the
cursor keys are `ESC [ A` to `ESC [ D`, F1 to F12 are as on the MEGA65,
also with SHIFT, Home, Page Up, and Page Down give `ESC [ H`, `ESC [ 5 ~`,
and `ESC [ 6 ~`, and CTRL with a letter is its control code. The keypad's
Enter is CR, and its `/`, `*`, `-`, and `+` are themselves. Its other
keys follow Num Lock, which each press turns on or off, and which is off
at the start: on, they give their digits and the dot; off, 8, 2, 4, and 6
are the cursor keys, 7 is Home, 9 Page Up, 3 Page Down, and the dot
Delete, and 1, 5, and 0 give nothing, as on a PC. The PIC24 sends the
cursor keys Up, Down, and Left as the keypad's 8, 2, and 4, so they move
the cursor only while Num Lock is off. CTRL with Num Lock is Pause, and
leaves Num Lock as it is. Scroll Lock gives nothing, and toggles the on-board debugger, as MEGA
and HELP do on the MEGA65. A held key repeats as the keyboard repeats it. The keyboard's CAPS LOCK
and Num Lock LEDs show whether they are on, with no program: the board
sends the keyboard the LEDs each time one of them changes, at reset, and
when a keyboard is plugged in, once no key has come for 100 ms.
Now and then the PIC24 takes the LEDs and then hangs, with no keys, until
it gets them again, so the board sends them again when the PIC24 does
not answer, two times at once and then once a second until it does. The Scroll Lock LED stays off. A PS/2
keyboard can't wait, so keys typed while the core's input is full are
lost: the bytes of one key wait until there is room, and the keys typed
meanwhile give nothing. The MEGA65's keyboard loses only the keys pressed
and released in that time (see [The keyboard](#the-keyboard)).

### The Danish layout

While switch 15, the leftmost, is up, the Nexys4DDR's keyboard has the
layout of a Danish PC keyboard. The switch may change at any time, and
counts from the next key. The characters above 0x7F are those of ISO
8859-1, a byte each, as BASIC's strings and the font have them. These
keys differ from the US layout, named by what a Danish keyboard shows:

| Key | Alone | With SHIFT | With AltGr |
|---|---|---|---|
| `½`, left of `1` | `½` 0xBD | `§` 0xA7 | |
| `2` | `2` | `"` | `@` |
| `3` | `3` | `#` | `£` 0xA3 |
| `4` | `4` | `¤` 0xA4 | `$` |
| `6` | `6` | `&` | |
| `7` | `7` | `/` | `{` |
| `8` | `8` | `(` | `[` |
| `9` | `9` | `)` | `]` |
| `0` | `0` | `=` | `}` |
| `+` | `+` | `?` | |
| `´` | `´` 0xB4 | `` ` `` | `\|` |
| `Å` | `å` 0xE5 | `Å` 0xC5 | |
| `¨` | `¨` 0xA8 | `^` | `~` |
| `Æ` | `æ` 0xE6 | `Æ` 0xC6 | |
| `Ø` | `ø` 0xF8 | `Ø` 0xD8 | |
| `'` | `'` | `*` | |
| `<`, beside the left SHIFT | `<` | `>` | `\` |
| `,` | `,` | `;` | |
| `.` | `.` | `:` | |
| `-` | `-` | `_` | |
| `M` | `m` | `M` | `µ` 0xB5 |

- A key with nothing in the last column gives with AltGr what it gives
  without it. AltGr with `E` gives nothing, as ISO 8859-1 has no `€`.
- `´`, `` ` ``, `¨`, `^`, and `~` come at once, and do not join the next
  letter.
- CAPS LOCK gives `Æ`, `Ø`, and `Å` too, and CTRL with a character above
  0x7F gives nothing.
- A program still reads switch 15 in `0xFFFFFF96`, so one that uses the
  switch changes the layout too.

In the US layout, AltGr changes nothing, and the key beside the left SHIFT
types nothing. The keys held down (see [The keys held
down](#the-keys-held-down)) are the same in both layouts, as their numbers
name places on the keyboard: that key is 0x64.

### The devices' registers

The Nexys4DDR's LEDs, seven-segment display, buttons, and switches are
registers in `0xFFFFFF90`–`96`, for the core and the link alike. Only the
Nexys4DDR has them: on the MEGA65 these words read 0 and take no write,
where the emulator has memory there. `0xFFFFFF9E`, the size of
the RAM, is on every board (see [I/O registers](#io-registers)), and `0xFFFFFF9F`, the UART's
baud rate (see [The baud rate](DEBUG_LINK.md#the-baud-rate)), and so is the Ethernet
station at `0xFFFFFFB0` (see [The Ethernet
station](#the-ethernet-station)). Reset clears the
registers that can be written, and a start of the core does not, so a
program's display stays after it halts.

| Address | Access | What it is |
|---|---|---|
| `0xFFFFFF90` | Read, write | The 16 LEDs, bit n for LED n. LED0 is also on while the core runs. |
| `0xFFFFFF91` | Read, write | RGB LED 0: bits 11..8 red, 7..4 green, 3..0 blue, each a level from 0 (dark) to 15. Bits 31..12 read 0 and are dropped. |
| `0xFFFFFF92` | Read, write | RGB LED 1, in the same way. |
| `0xFFFFFF93` | Read, write | The segments of digits 3..0, a byte each, digit 0 (the rightmost) in bits 7..0. |
| `0xFFFFFF94` | Read, write | The segments of digits 7..4, in the same way, digit 4 in bits 7..0. |
| `0xFFFFFF95` | Read only | The five buttons: bit 0 the center one, then up, left, right, and down (bits 1 to 4). 1 when pressed. |
| `0xFFFFFF96` | Read only | The 16 switches, bit n for switch n. 1 when the switch is up. Switch 15 also selects [the keyboard's layout](#the-danish-layout). |

The seven-segment display takes the segments as raw bits, so a program
brings its own font. In each byte, bit 0 is segment A, bit 1 B, and so on
up to bit 6 for G, and bit 7 is the decimal point; a 1 lights it, and a
byte of 0 leaves the digit dark. `0x0000006D` in `0xFFFFFF93` lights segments
A, C, D, F, and G, which shows a 5 on digit 0. The display is scanned at about
1 kHz per digit, so the digits look steady. The RGB LEDs are very bright at
full level; 1 to 3 is a comfortable range. The buttons and the switches are
synchronized to the clock but not debounced. While the on-board debugger
has the focus ([DEBUGGER.md](DEBUGGER.md#the-nexys4ddr)), the buttons
are its keys and read 0 here, and the display shows its segments; the
registers keep their values and show again when the focus is left. The CPU RESET button is not a
register: it resets the system. The words `0xFFFFFF97` to `9C` are
the I2C master of every board (see [The I2C bus](#the-i2c-bus)).

## The Ethernet station

`0xFFFFFFB0`–`BF` are on every board, the MEGA65 too. They are the
network station of [nice_cpu's DEVICES.md §6](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#6-network-station), here the Ethernet station,
which carries the debug link over TCP
([DEBUG_LINK.md](DEBUG_LINK.md#the-debug-link-over-tcp)). It answers ARP requests for its
IP address and pings to it, and serves the link on TCP port 4510.

| Address | Name | Access | What it is |
|---|---|---|---|
| `0xFFFFFFB0` | `NET_IP` | Read, write | The IP address, the first byte in bits 31..24: `0xC0A80141` is 192.168.1.65. 0 after reset, which answers nothing. |
| `0xFFFFFFB1` | `NET_MAC_HI` | Read, write | The first two bytes of the MAC address, in bits 15..0. Bits 31..16 read 0 and are dropped. |
| `0xFFFFFFB2` | `NET_MAC_LO` | Read, write | The last four bytes of the MAC address. The address after reset is the board's: 02:4E:49:43:45:03 on the R3, 02:4E:49:43:45:06 on the R6, and 02:4E:49:43:45:0A on the Nexys4DDR. |
| `0xFFFFFFB3` | `NET_RX_GOOD` | Read only | The good frames received, to any address. |
| `0xFFFFFFB4` | `NET_RX_BAD` | Read only | The bad frames received, and the good ones that were dropped. |
| `0xFFFFFFB5` | `NET_TX` | Read only | The frames sent: the ARP and ping replies, the TCP segments, and a program's frames. |
| `0xFFFFFFB6` | `NET_STATUS` | Read only | Bit 31 while a host is connected to the link over TCP, and the TCP port of the link, 4510, in bits 15..0. |
| `0xFFFFFFB7`–`BF` | | Read only | 0. |

Only a reset of the system sets the addresses and the counts, not a
start of the core nor the link's clear, so a host keeps its connection
through a start, and a program finds the addresses that an earlier one
set. The counts start at 0 at reset and wrap at 2^32. A good frame has at
least 64 bytes and a right frame check sequence, and has come through the
FIFO of received frames to the system clock. A bad frame has a wrong
sequence, is shorter, did not end on a byte, or had a receive error, a
symbol that the PHY could not decode. A good frame is dropped
when it finds that FIFO full. The PHY negotiates the link on its own, so
a cable to a switch gives a good count that rises with the broadcasts on
the network, and a bad count that stays at 0. The station works only at
100 Mbit/s; with a link at 10 Mbit/s, every frame counts as bad. A write
to `0xFFFFFFB0`–`B2` while a host is connected, or while a reply goes
out, breaks that connection or reply. The frames that the station does
not serve go to the port for Ethernet frames (see [Ethernet
frames](#ethernet-frames)).

The station keeps the frames to its MAC address and to everyone, and
drops the others. It answers each ARP request for its IP address with
an ARP reply, and each ICMP echo request, a ping, to its MAC and IP
addresses with an echo reply of the same data, up to the 1472 bytes that
fit in a frame. It answers only whole IPv4 packets without options, and
no ping to everyone. With the IP address at 0, as after reset, it answers
nothing, until a program or the link gives it an address. The ROM's
monitor does so on its own after a reset, with an address from the
network's DHCP server
([monitor/README.md](../monitor/README.md#the-network)). The MAC address
is a locally administered one,
one for each kind of board, so that an R3, an R6, and a Nexys4DDR on one
network differ. Two boards of the same kind on one network need
different ones, which BASIC's `MAC` sets. On the link, for
example, with the core paused, as the link reaches only its own
registers while the core runs:

    make mon PORT=/dev/ttyUSB1
    dbg> pause
    dbg> w FFFFFFB0 C0A80141
    dbg> go

Then `ping 192.168.1.65` from a PC on the network gets its answers, and
`0xFFFFFFB5` counts the replies, the ARP reply and one for each ping.
BASIC's `IP` shows and sets the IP address from the keyboard or
the line, `DHCP` gets it from a DHCP server, and its `MAC` sets the MAC
address ([monitor/README.md](../monitor/README.md#the-network)). The
demo's F11 shows
the addresses and the counts, and sets the addresses from the keyboard
([demo/README.md](../demo/README.md)).

### Ethernet frames

`0xFFFFFFC0`–`CF` are the port for Ethernet frames of [nice_cpu's
DEVICES.md §7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#7-ethernet-frames), on every board. A program sends and receives frames of its
own through it, for DHCP, DNS, or TFTP, and builds and parses them
itself. §7 has the registers, the queue of the frames received, the send
buffer, and the window of `ETH_BUF0`–`7` on them.

The station keeps the frames it serves, as niceemu's does: an ARP
request for its IP address, an ICMP echo request to it, and TCP to port
4510 of it, while the IP address is not 0. Every other frame to its MAC
address, or to everyone, goes to the port, so while the IP address is 0
they all do. The station decides as niceemu does, from the headers, so
a program sees the frames that it sees in niceemu. A ping that the
station keeps may still get no answer, as its responder answers only the
pings above. The port takes a frame only while it is enabled, and counts
it in `ETH_DROPPED` when its queue has no room for it. The queue holds 5
frames of 1514 bytes, or 128 of 60. A frame that the station
keeps never counts there.

While bit 3 of `ETH_CSR`, "no broadcasts", is 1, a frame to everyone does
not enter the queue and is not counted. Most are the ARP requests of
other hosts for other hosts. The station still answers those for its own
address.

A frame that a program sends goes out with the station's own frames,
one at a time; the replies and the TCP segments of the link come first
when they are ready at the same time. The station pads a frame shorter
than 60 bytes, adds the check sequence, and counts it in `NET_TX`. Busy,
bit 2 of `ETH_CSR`, reads 1 while the frame is copied into the station's
FIFO of frames to send, about 6 cycles a word: 0.3 µs for a frame of 20
bytes and 23 µs for one of 1514 at 100 MHz, and longer while the station
sends a frame of its own first. The frame may still be on its way to the
wire when busy is 0, but the send buffer is free, as the FIFO has the
whole frame. The emulator sends a frame in the write of `ETH_TX_LEN`.

A start of the core resets the port: it is disabled, its queue is
empty, and `ETH_DROPPED` and `ETH_CHUNK` are 0. A frame that is being
sent goes on. The send buffer keeps its words, and is 0 after a reset
of the system. The link reads and writes the port as the core does,
while the core is paused, held, or halted.

The monitor in the ROM uses the port in BASIC's `DHCP`, which gets the
station's IP address from a DHCP server, in the same DHCP in the
background after a reset, while BASIC waits for a line, in `LOAD` and
`DIR` from a TFTP server and `SAVE` and `BSAVE` to one, in `NTP`, which asks a time server, and in
its entries for programs: UDP, DHCP,
DNS, and TCP, as a client and as a server
([monitor/](../monitor/README.md#tcp-and-dns)). Its TCP is a stack of
its own, apart from the station's TCP server of port 4510, which a
program cannot listen on. While those entries have the network on, the
ROM alone reads the port's queue and writes its send buffer, so a
program that uses them does not touch `0xFFFFFFC0`–`CF`. The ROM keeps
broadcasts out of the queue, except during DHCP and while the UDP
endpoint is open.
It disables the port at its start, at the end of each such statement,
and when a program returns, so a program that does not enable it sees
no frame. Its frame routines and ARP cache are its own, with no entries
for programs ([monitor/](../monitor/README.md#the-network)).

## The SD card slots

The SD card controller of [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card) is at
`0xFFFFFFA0`–`AF`, with the boards' slots.
`SD_SLOTS` is 2 on the MEGA65 and 1 on the Nexys4DDR.
The buffer is also the block of 128 words at `0xFFFB0000`, whose address
`SD_BUFFER` at `0xFFFFFFA7` reads. A host on the debug link reads a sector
through it in 4 requests.

| Board | Slot 0, the default | Slot 1 |
|---|---|---|
| MEGA65 R3 and R6 | The microSD slot at the back | The full-size slot underneath, with the MEGA65's system files |
| Nexys4DDR | The microSD slot | none |

- The controller runs the cards in SPI mode: CLK is the clock, CMD the
  data to the card, DAT3 the chip select, and DAT0 the data from the
  card. DAT1 and DAT2 are not driven. One engine serves both slots, and
  the slot that it does not serve rests, with its clock low and the
  other lines high.
- Init starts the card at 400 kHz, and the commands after it run at
  25 MHz on the MEGA65 and 22.5 MHz on the Nexys4DDR, the clock divided
  by 4. It reads the card's version, its type, SDSC or SDHC and SDXC,
  and its size from the CSD, and it turns the card's CRC checks on, so
  that a corrupted command or block fails with error 4. Every step has a
  timeout: about a second for the start-up, 100 ms for a block to read,
  and 500 ms for a block to be written.
- A command takes time: busy reads 1 until it ends, as on any board of
  [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card), where the emulator ends it at once. A Read
  takes about a millisecond, and an Init from tens to hundreds of
  milliseconds, each within its timeout above.
- Every slot but the R3's slot 1 (below) has card detect, and the
  R6's slot 1 also has write protect. A card that is put in or taken
  out counts after 10 ms, but
  after a reset the slot shows at once what the pin says, so a card
  that is in is there for the first command.
- The MEGA65's cards are always powered. The Nexys4DDR switches its
  card's power with `SD_RESET`: off after reset, off for 20 ms and on
  again at each Init, so that the card starts from power-up, and on
  after it.
- A start of the core resets the controller's registers: a Write that
  runs finishes first, so that no sector is torn, and any other command
  is abandoned. The controller runs while the core is held, paused, or
  halted, so the link reaches the card then. After a reset that
  abandoned a command, the next Init first clocks 1024 bytes, so that a
  card in the middle of a block finishes it.
- On the R3, slot 0's DAT1, DAT2, CMD, and DAT0 also reach the JTAG pins
  of the MAX10, so the slot runs in SPI mode or 1-bit SD mode only. Plug
  no JTAG cable into the MAX10's header J17 while a card is in it.
- On the R3, slot 1 has no card detect and no write protect, as the
  common pin of the socket's switches is not connected to GND. The R3
  build ignores them, so a missing card shows as a failed start-up,
  error 3 or 8. A card put in there in place of another does not
  answer the first read, so the ROM starts it up and repeats the
  command once. The R3A fixed it, but one core serves both.

## The sound

The sound of
[nice_cpu's DEVICES.md §12](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#12-sound)
is an FM synthesizer with the registers of Yamaha's YM2151, at
`0xFFFFFF08`–`09`, and a sample player, which plays the samples that a
program writes, at `0xFFFFFF0A`–`0C`. Both give stereo samples of 16
bits, the synthesizer some 55930 a second, and the player at the rate
that a program sets. The board adds the two, left and right, so that a
sum beyond 16 bits stays at the largest value. The emulator's window
plays the same samples.

An output that takes the sum at a rate of its own, such as 48 kHz,
would repeat or drop a source's samples, and add tones that are not in
it. So the MEGA65 draws a straight line between each source's last two
samples, and the outputs take the sum from those lines. The sound is
then a source's sample period late, at most 1 ms with the player at its
slowest rate. The Nexys4DDR holds each source's last sample instead:
its 1-bit modulator takes the sum at its system clock, which adds no
such tones.

| Board | Output | Sources |
|---|---|---|
| MEGA65 R6 | The audio jack, through the audio DAC, an AK4432VT, which takes the sum 48828 times a second, and HDMI | The synthesizer and the player |
| MEGA65 R3 | The audio jack, through a filter, from a 1-bit modulator at 100 MHz, and HDMI | The synthesizer and the player |
| Nexys4DDR | The mono audio jack, through a filter, from a 1-bit modulator at 90 MHz: the left and the right channel, added and halved | The synthesizer alone |

The Nexys4DDR has too few block RAMs for the player's FIFO, so its
words `0xFFFFFF0A`–`0F` read 0 and take no write, and a program finds
that out from `0xFFFFFF0C`, as DEVICES.md §12.7 says.

HDMI carries the sum at 48000 samples a second, in the audio packets
that the display gets in the blanking between the lines. 1280×1024 is
not one of the video modes of the HDMI standard, so its number there,
the VIC, is 0, which most displays accept. A display that shows the
picture but plays no sound may reject that. A build of the core with
`G_HDMI_AUDIO` false in `synth/mega65/mega65.vhd` sends the picture
alone, as DVI.

The sound runs while the core is held, paused, or halted, so a note
goes on sounding. A start of the core resets it. The monitor resets it
too, at its start and when a program returns, so a note that a program
leaves sounding stops at the prompt
([monitor/README.md](../monitor/README.md)). BASIC plays it with
`SOUND`, `VOL`, and `OPM` ([basic/README.md](../basic/README.md#sound)).

A write to a full FIFO waits until a sample makes room: up to 18 µs for
the synthesizer, and up to 1 ms for the player at its lowest rate. The
debug link waits for it too.

## The I2C bus

I2C is a bus of two wires, a clock, SCL, and data, SDA, which connects
small chips on a board. Each chip has an address of 7 bits. The FPGA is
the master: it starts each transfer, and the chip at the address
answers. Every board has an I2C master at `0xFFFFFF97`–`9C`, on its
bus:

| Board | Chips on the bus |
|---|---|
| MEGA65 R6 | The real-time clock, an RV-3032-C7 at `0x51`; EEPROMs |
| MEGA65 R3 | The real-time clock, an ISL12020M at `0x6F`, with its RAM at `0x57`; an EEPROM |
| Nexys4DDR | The temperature sensor, an ADT7420 at `0x4B` |

The **real-time clock** keeps the date and the time with a battery,
while the board is off. All the MEGA65's cores share it, and keep it in
local time.

**The ROM reads it.** At its start, the monitor in the ROM sets the
clock of the time of day (see [I/O registers](#io-registers)) from the
real-time clock, when the clock is not set yet. So after the power-up a
program finds the clock set. The monitor leaves the clock as it is when
the real-time clock says that it lost its time, as after a flat battery
or a new chip: the RV-3032-C7's flags VLF and PORF, and the ISL12020M's
flag RTCF. It leaves it too when what the chip holds is no date and
time, such as a digit over 9.

**`TIME` writes it.** BASIC's `TIME` with a date and a time sets
the real-time clock too, in the years 2000 to 2099, and clears the flags
that say that it lost its time. So `TIME` once sets the clock for every
later start, and for the MEGA65's other cores. `make hwtest` sets it to
the host's local time. A program that sets the clock of the time of day
leaves the real-time clock as it is. The Nexys4DDR has no real-time
clock, so its clock is not set until a program, `TIME`, or `NTP` sets it.

A chip's data are in its **registers**, each a byte, which a
transaction reads or writes. The master does a whole transaction at
once, of up to 16 bytes:

| Address | Access | What it is |
|---|---|---|
| `0xFFFFFF97` | Read, write | The command. Bits 6..0 the chip's address, bit 7 read (1) or write (0), bits 15..8 the register, bits 20..16 the count of bytes, 0 to 16 (more count as 16), and bit 21 "no register". A write starts the transaction. A read returns the last command. |
| `0xFFFFFF98` | Read only | The status: bit 0 present, always 1, bit 1 busy, bit 2 NACK, and bit 3 timeout. |
| `0xFFFFFF99`–`9C` | Read, write | The data, 16 bytes, 4 in a word: byte 0 in bits 7..0 of `0xFFFFFF99`, byte 3 in bits 31..24, byte 4 in bits 7..0 of `0xFFFFFF9A`, and so on. |

- **A read** sends the register to the chip, and then takes the count's
  bytes into the data, from that register on. **A write** sends the
  register, and then the count's bytes of the data. Most chips move on
  to the next register after each byte.
- **"No register"** leaves the register out: a read takes the bytes from
  where the chip's last transaction left it, and a write sends only the
  data. A chip whose registers have addresses of two bytes, such as an
  EEPROM, needs it.
- **Busy** is 1 from the write of the command until the transaction
  ends. A command or data written meanwhile is dropped, so a program
  waits for busy to read 0, before and after a command. A transaction
  of 16 bytes takes about 2 ms.
- **NACK** is 1 when no chip answered the address, or a chip refused a
  byte written. **Timeout** is 1 when a chip held SCL low for longer
  than 10 ms. Either ends the transaction, and the next command clears
  them.
- The bus runs at 100 kHz. A chip may hold SCL low, which slows the
  transfer down.
- After a reset of the system the master first frees the bus from a
  chip that the reset caught in the middle of a transfer, and is busy
  for up to about 100 µs meanwhile.
- **In the emulator**, these words are memory, so the status reads 0 at
  the start: bit 0, present, is 0, and a program finds no I2C master
  there, as long as it does not write the status itself.

To read the RV-3032-C7's seconds, its register 1, as two BCD digits in
R1, with the command of a read of 1 byte from register 1 of the chip at
`0x51`:

    :
                    AND[M]  R0, @0xFFFFFF98, 2      ; busy?
            ?!Z     JMP     :-
                    MOVE    @0xFFFFFF97, 0x000101D1
    :
                    AND[M]  R0, @0xFFFFFF98, 2
            ?!Z     JMP     :-
                    AND     R1, @0xFFFFFF99, 0xFF

## Random numbers

A read of `0xFFFFFF52` gives 32 bits that cannot be predicted, for the
sequence numbers of a network connection, or the salt of a password. Two
reads give two different words, and a read waits for nothing.

The words come from a generator, the cipher Trivium, that steps in every
clock cycle. It starts the same at each load of the bitstream, so what
makes a word hard to guess is what the board has mixed into it since
then. Its source of noise is the FPGA's own temperature sensor, which
the FPGA's analog-to-digital converter, the XADC, reads about a million
times a second. The low bits of each reading are noise, and the
generator takes its low 8 bits. It also takes events whose exact cycle
nobody knows:

- each edge of the UART's input,
- each key of the keyboard,
- each Ethernet frame received, whoever it is for,
- each bit that an SD card answers,
- each bit that a chip on the I2C bus answers, the MEGA65's real-time
  clock or the Nexys4DDR's temperature sensor,
- on the Nexys4DDR, its buttons and switches.

**The first words.** The XADC starts when the FPGA does, and reads the
sensor about 10,000 times in the 10 ms that the board holds its reset,
before the first instruction. Each reading adds more than 3 bits of
noise (below), so even the first word is mixed from far more noise
than the generator's 288 bits of state can hold. That is an estimate
from a measurement, not a proof: it does not promise the quality that
the key of a cipher needs.

**The raw samples.** `0xFFFFFF53` reads the source itself: a count of
the readings in bits 31..16, and the last reading in bits 15..0, whose
top 12 bits are the XADC's. The words at `0xFFFFFF52` look random
whatever the source does, so only this word shows that it works. `make
hwtest` checks that the count moves and the low bits change, and
`tools/noise.py` records 65536 readings in a row, and writes them for
NIST's tool of SP 800-90B, `ea_non_iid`, which estimates their
min-entropy.

| Board | Readings | Spread of 12 bits | Bits 7..1 | Bits 7..4 | Load to load |
|---|---|---|---|---|---|
| MEGA65 R6 | 1048576 | 49 values | 5.13 bits | 3.14 bits | 4 loads, all different |
| Nexys4DDR | 1048576 | 25 values | 3.70 bits | 1.55 bits | 4 loads, all different |

Bits 7..1 are those that the generator takes, but bit 0, which is
always 0. Bits 7..4 are the low 4 of the XADC's 12, and bits 3..1 lie
below them. Each estimate is `ea_non_iid`'s, in bits a reading: the
smallest of its estimates, of the readings and of their bits.

The ROM takes its network's numbers from this word, and so does the
station that serves the debug link over TCP. `RND(0)` of BASIC starts
from it.

## The differences between the boards

The MEGA65 R3 and R6 are the main boards, and the Nexys4DDR has a
smaller and slower FPGA, and other devices. This is what differs for a
user or a program:

| What | MEGA65 R3 and R6 | Nexys4DDR |
|---|---|---|
| System clock | 100 MHz | 90 MHz |
| [RAM](#stack-heap-and-variables) | 128K words | 64K words |
| The program and the stack, under the monitor | 120K words | 56K words |
| [The ROM](#the-ram-under-the-rom) | 64K words | 32K words |
| The default `HIMEM` of BASIC's [program](../basic/README.md#programs), from `0x40000` | `0x5C800`, 114K words | `0x4DC00`, 55K words |
| [HTTPS](../monitor/README.md#tls) | The TLS image of the ROM, at `0x8000` | None |
| BASIC's [`COMPILE`](../basic/README.md#compiled-functions-and-procedures) | The compiler in the ROM, at `0xE000` | Does nothing, so the functions run as their lines |
| BASIC's part of the ROM | Takes writes, so a card's `BASIC*.ROM` ([BASIC_ROM.md](BASIC_ROM.md)) or the host can replace it | Takes no writes, so it is always the bitstream's |
| Video output | VGA and HDMI | VGA, with 4 bits per color |
| [The screen's memory](#the-screen) | 32K words | 8K words |
| The history of the rows that left the screen | 153 rows | 70 rows |
| [The chunky mode](#the-chunky-mode), and [the bitmap mode](#the-bitmap-mode) and [the high-resolution mode](#the-high-resolution-mode) with their palette | Yes | No: `GRAPHIC 1` to `GRAPHIC 3`, and `PALETTE` are BASIC's error 120, `No graphics` |
| [The sprites](#the-sprites) | 128 | None: their statements are BASIC's error 119, `No sprites` |
| [The sound](#the-sound)'s sources | The synthesizer and the sample player | The synthesizer alone: `SAMPLE` is BASIC's error 116, `No sample player` |
| The sound's output | Stereo, on the audio jack and HDMI | Mono, on the audio jack |
| [Keyboard](#the-keyboard) | The MEGA65's own | A USB keyboard, as PS/2, in the US layout or [the Danish one](#the-danish-layout) |
| Keys typed while the core's input is full | Lost when pressed and released in that time | Lost |
| The key of [the on-board debugger](DEBUGGER.md) | MEGA and HELP | Scroll Lock; the buttons and the seven-segment display are the debugger's too while it has the focus |
| LEDs, RGB LEDs, seven-segment display, buttons, and switches at `0xFFFFFF90`–`96` | Read 0, and take no write | [Yes](#the-nexys4ddrs-devices) |
| [SD card slots](#the-sd-card-slots) | 2, with a clock of 25 MHz | 1, with a clock of 22.5 MHz, and its power switched |
| [Real-time clock](#the-i2c-bus) | Yes: the ROM sets the clock of the time of day from it | None: `TIME`, `NTP`, or a program sets the clock |
| Other chips on the I2C bus | EEPROMs | A temperature sensor |
| [MAC address](#the-ethernet-station) after reset | `02:4E:49:43:45:03` on the R3, and `02:4E:49:43:45:06` on the R6 | `02:4E:49:43:45:0A` |
| The flash that the board starts from | A core file in a slot | A bitstream, with jumper JP1 on QSPI |

The R3 and the R6 differ in three more ways:

- The R6's audio jack has a DAC, and the R3's a 1-bit modulator and a
  filter (see [The sound](#the-sound)).
- The R3's SD card slot 1 has no card detect and no write protect (see
  [The SD card slots](#the-sd-card-slots)).
- Their real-time clocks are different chips (see
  [The I2C bus](#the-i2c-bus)). The ROM and `TIME` handle both.

The rest is the same on every board: the core with its FPU, the text and
the fonts, the keys held down, the Ethernet station, the debug link with
its 4 breakpoints and 4 watchpoints, the monitor, and BASIC, but for the
errors above.
