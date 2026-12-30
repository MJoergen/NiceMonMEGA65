# The SD cards: the design

This is the design note for storage on the SD cards. The lower half is
written: the registers and the emulator's images, the controller in SPI
mode, and the boards' slots and `make hwtest`, in V1.5. The registers
are now specified by nice_cpu's `doc/DEVICES.md` §5, and the boards'
slots by "The SD card slots" in [SYSTEM.md](SYSTEM.md); where this note
differs from them, they are right. The ROM's sector routines are
written too, in V1.7.1, and
[monitor/INTERNALS.md](../monitor/INTERNALS.md) describes them, and so is
FAT32's reading, with `dir` and `load`, in V1.9, and its writing, with
`save` and `del`, in V1.9.1. It is `monitor/monitor_fat.nasm`, in NICE
assembly since issue #149. The host tool `tools/lib/sdcard.py` lists
the card, and reads, writes, and deletes its files from the host, in
V1.9.1. Its end is written too, in V2.3.2: `SAVE`, `LOAD`, and `DIR`
in the BASIC interpreter of the ROM (#60). The subtasks are listed at
the end.

## Contents

- [Goals](#goals)
- [The cards on the boards](#the-cards-on-the-boards)
- [The layers](#the-layers)
- [The registers](#the-registers)
- [The emulator](#the-emulator)
- [The controller in the RTL](#the-controller-in-the-rtl)
- [The file system](#the-file-system)
- [The ROM](#the-rom)
- [BASIC](#basic)
- [Testing](#testing)
- [Not included](#not-included)
- [Open questions](#open-questions)
- [Subtasks](#subtasks)

## Goals

- A program that uses the SD card runs on the board as `niceemu` runs it,
  with an image file in place of the card.
- The board reads and writes the FAT32 cards that MEGA65 users already
  have, and does not damage what is on them.
- The monitor loads a program from the card to `0x40000`, and saves one.
- BASIC saves and loads its programs as text that a PC can read and edit.

## The cards on the boards

| Board | Slot 0 | Slot 1 |
|---|---|---|
| MEGA65 R3 and R6 | The microSD slot at the back | The full-size SD slot underneath, which holds the MEGA65's system files |
| Nexys4DDR | The microSD slot | none |

Every slot has the 4-bit SD bus (CLK, CMD, and DAT0–DAT3) and card detect.
On the R3 there are limits to both, below. The first stage of the
controller uses the bus in SPI mode.
The MEGA65's full-size slot also has write protect. The pins are the same on
the R3 and the R6:

| Signal | Slot 0 (microSD) | Slot 1 (internal SD) |
|---|---|---|
| CLK | G2 | B17 |
| CMD | J2 | B16 |
| DAT0 | H2 | B18 |
| DAT1 | H3 | C18 |
| DAT2 | J1 | C19 |
| DAT3 | K2 | B15 |
| CD | K1 | D17 |
| WP | | C17 |

These come from the schematics, TE0765-03 for the R3 and TE0765-06 for
the R6, and from mega65-core's `mega65r3.xdc`, which names the slots. Slot
0 is the one mega65-core gives priority to, and the one a user takes out and
puts into a PC, so it is the default. Every line has a 12.1 kΩ pull-up, and
card detect is low when a card is in, as M2M reads it. The Nexys4DDR's slot
also has `SD_RESET`, which must be low to power the card; its pins are in
Digilent's master XDC.

Two limits of the R3, which the R6 does not have:

- **Slot 0 runs in SPI mode, or 1-bit SD mode.** Its DAT2, DAT1, CMD, and
  DAT0 also go to the TCK, TMS, TDO, and TDI of the MAX10 system
  controller, through 0 Ω resistors, for a microSD debug breakout. In 4-bit
  mode DAT2 would clock the MAX10's JTAG port, which could then drive TDO
  onto CMD. In SPI mode and 1-bit mode DAT1 and DAT2 stay high on their
  pull-ups. Revision -04 of the board removed the MAX10 and the resistors,
  so the R6 can run both slots in 4-bit mode, from stage 2 of the
  controller.
- **Slot 1 has no card detect.** The common pin of the tray socket's
  switches is not connected to GND, so CD and WP always read 1. M2M says
  that the R3A fixes it, and revision -04 has the fix. One core file serves
  the R3 and the R3A, so the R3's build ignores CD and WP on slot 1, and a
  missing card shows as a failed Init. A card swapped there is not seen
  either: the slot stays ready for the card before, which the new one
  is not, so its first command times out (error 3). The ROM then drops
  its mount and repeats the command once, which starts the card up.

## The layers

1. **The controller in the RTL** does all of the SD protocol: the start-up
   of the card, the bus width, the CRCs, and the timeouts. A program sees a
   512-byte buffer and the commands "read sector N" and "write sector N".
2. **The registers** are specified in nice_cpu's `doc/DEVICES.md`, as the
   timer and the math unit are, and `niceemu` implements them on an image
   file. So the emulator needs no model of the SD protocol.
3. **The ROM** has the sector routines and FAT32 with a small file API,
   which the monitor's commands use. The file API is in the dispatch
   table; the sector routines are not.
4. **BASIC** calls the file API.

## The registers

Specified in nice_cpu's `doc/DEVICES.md` §5, which is the authoritative
text; this
section keeps the design with its reasons. They take 16 of the words that
nice_cpu reserves for I/O.

| Address | Name | A data read returns | A write |
|---|---|---|---|
| `0xFFFFFFA0` | `SD_CSR` | the status below | starts the command in bits 3..0 |
| `0xFFFFFFA1` | `SD_LBA` | the sector number | sets the sector number |
| `0xFFFFFFA2` | `SD_CHUNK` | the chunk, 0 to 15 | sets the chunk to bits 3..0 |
| `0xFFFFFFA3` | `SD_ERROR` | the error of the last command, 0 for none | is ignored |
| `0xFFFFFFA4` | `SD_SELECT` | the selected slot, 0 or 1 | selects the slot in bit 0 |
| `0xFFFFFFA5` | `SD_LAST` | the number of the card's last sector, valid while "ready" is 1 | is ignored |
| `0xFFFFFFA6` | `SD_SLOTS` | the number of slots of the system, 0 to 2 | is ignored |
| `0xFFFFFFA7` | `SD_BUFFER` | the address of the block of the buffer, `0xFFFB0000` | is ignored |
| `0xFFFFFFA8`–`0xFFFFFFAF` | `SD_BUF0`–`SD_BUF7` | word 8·c + k of the buffer, where c is `SD_CHUNK` and k is 0 to 7 | writes that word |

The commands, in bits 3..0 of a write to `SD_CSR`:

| Command | Name | What it does |
|---|---|---|
| 0 | Init | Start the card in the selected slot up, read its size, and clear "changed" |
| 1 | Read | Read the sector `SD_LBA` into the buffer |
| 2 | Write | Write the buffer to the sector `SD_LBA` |
| 3–15 | | Ignored |

The status, from a read of `SD_CSR`:

| Bit | Meaning |
|---|---|
| 0 | Busy: a command runs |
| 1 | Error: the last command failed, and `SD_ERROR` says why |
| 2 | Present: a card is in the selected slot |
| 3 | Ready: the card in the selected slot has been started up by Init |
| 4 | Changed: a card has been put into the selected slot since the last Init of it |
| 5 | Write-protected: the card's switch is set |
| 9..8 | The card's type: 0 none, 1 SDSC, 2 SDHC or SDXC |
| others | 0 |

The errors: 1 no card, 2 not ready, 3 timeout, 4 CRC, 5 the card reported an
error, 6 write-protected, 7 sector out of range, and 8 Init failed.

**The buffer.** It is 128 words, and each word holds 4 bytes, little-endian:
byte 4n of the sector is bits 7..0 of word n. A program sees it 8 words at a
time, through `SD_BUF0`–`SD_BUF7`, and `SD_CHUNK` chooses which 8. FAT is
little-endian, so:
- a 32-byte directory entry is exactly one chunk: entry n of a directory
  sector is chunk n, with the file's size in `SD_BUF7`;
- entry i of a sector of the FAT is chunk i / 8, word `SD_BUF0` + i mod 8;
- for code from the wasm translator, a word is one little-endian `i32`
  (WASM.md).

The 128 words are also a block of memory, word n at `0xFFFB0000` + n. An
access to the block neither uses nor changes `SD_CHUNK`, and a write to it
while busy is 1 is ignored.

**No side effects on a read.** Reading any of the 16 words changes nothing,
and a write does only what the table says, so the debug link and the on-board
debugger read and write them as the core does, with no rule of their own
([DEBUG.md §3](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#3-requests-and-answers)). A host reads a sector's buffer with one `R`
request of 128 words at the block, and writes one likewise. Where
`SD_BUFFER` reads 0, on a controller without the block, it takes
16 writes of `SD_CHUNK` and 16 requests of 8 words at `SD_BUF0`. The step undo of
[DEBUG.md §7.2](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#72-the-emulator) needs nothing from the controller, as no read moves anything.

**The rules.**

- A program waits for busy to be 0 before it starts a command, and after
  one. In the emulator a command is done at once, and on a board it takes
  from about a millisecond for a Read to hundreds for an Init, so a program
  that waits runs the same on both.
- While busy is 1, the buffer is not defined, and a write to `SD_CSR`,
  `SD_LBA`, `SD_SELECT`, or `SD_BUF0`–`SD_BUF7` is ignored. `SD_CHUNK` can
  be written at any time. No command changes `SD_CHUNK`.
- Every command ends: the controller has a timeout for each step, so busy
  does not stay 1.
- `SD_LBA` is always a sector number. The controller turns it into a byte
  address for an SDSC card. A Read or Write of a sector after `SD_LAST`
  fails with error 7.
- `SD_LAST` is the last sector's number, not the count, so that a card of 2
  TB, 2³² sectors, fits.
- A change of `SD_SELECT` takes effect at once. The status then shows the
  other slot, and "ready" is 0 until an Init of it, as the slots may share
  one controller.
- `SD_SLOTS` is the number of slots that the system has, fixed when it is
  built, whether or not a card is in them. An empty slot counts. Selecting a
  slot at or above `SD_SLOTS` shows no card, and every command fails with
  error 1.
- A slot whose card detect does not work shows "present" as 1 at all times,
  "write-protected" as 0, and "changed" only after reset. A command on it
  with no card fails with error 3 or 8. [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card) would say
  which boards have such a slot.
- The controller runs while the processor is held, paused, or halted, and
  only reset stops it. So a host can read and write the card while the
  processor is paused. A host that does so while a program is paused
  restores what it changed before the program goes on: `SD_CHUNK`, `SD_LBA`,
  `SD_SELECT`, and the buffer, which it can read first, as reads have no
  side effects.
- Reset, which a start of the processor gives the devices ([DEBUG.md §6](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md#6-the-debug-registers)),
  lets a Write that has begun finish, so that no sector on the card is torn,
  and abandons any other command. Then the controller is idle, with slot 0
  selected, `SD_CHUNK` and `SD_LBA` 0, "ready" 0, and "changed" set if a
  card is present. The buffer's contents are not defined. Busy may read 1
  after reset for as long as the Write takes, so a program waits for busy
  before its first command, as before any other.

The registers derive from QNICE-FPGA's at `0xFF20`, which QNICE's monitor
and M2M use. Three other designs were rejected:
- A data port whose cursor moves on every access, as QNICE has. A read with
  a side effect needs a rule of its own for the debug link and the on-board
  debugger, and a memory page shown over it would eat the program's buffer.
- A buffer mapped as 128 words. It needs 128 words of I/O space, and a board
  has 48 left at `0xFFFFFFA0`–`0xFFFFFFCF`.
- A DMA engine that copies the sector to memory. It would be a third master
  on the data bus, which the core and the link already share.

## The emulator

`niceemu --sd0 FILE --sd1 FILE` gives a slot an image file. The emulator
refuses to start with an image whose size is not a multiple of 512 bytes.
The emulator always has 2 slots, as the MEGA65 does, so `SD_SLOTS` is 2 with
any images or none, and `--sd1` alone puts a card in slot 1 and leaves slot
0 empty. A card is present when its image is given, its type is SDHC, and it
is write-protected when the file cannot be written. A command is done before
the next instruction, and a Write goes to the file at once. "Changed" is set
at the start, so a program does the Init that it does on a board. The
emulator's window has no way to take a card out.

Without an image, a program sees what it sees on a MEGA65 with both slots
empty: `SD_SLOTS` = 2, "present" 0, and error 1 on every command. The words
`0xFFFFFFA0`–`0xFFFFFFAF` are always the registers, where they were
ordinary memory, as the other reserved words are, before V1.5.

## The controller in the RTL

The controller comes in two stages. Stage 1 is SPI mode on every
slot, and is written. Stage 2 adds 4-bit SD mode, and is optional.

- **SPI first**, because it is proven on these pins: M2M runs QNICE-FPGA's
  `sdcard.vhd` in SPI mode on both slots of the R3 and the R6. Its lines go
  one way each, DAT3 as chip select, CMD as data in, and DAT0 as data out,
  so there is no tri-state, and DAT1 and DAT2 are never driven, as the R3's
  back slot needs. At 25 MHz it gives 2–3 MB/s, enough for BASIC and the
  monitor.
- **SD mode may never replace it on the MEGA65.** A card in SPI mode
  returns to SD mode only after a power cycle, and the MEGA65's cards
  are always powered. The MEGA65's own core and the M2M cores probably
  use SPI, so a MEGA65 that switches to this core from the core menu may
  hand it cards in SPI mode. Stage 2 starts with a test of that on a
  board, and stage 2 keeps SPI as a fall-back if it is so. The Nexys4DDR
  can cycle its card's power with `SD_RESET`.
- The registers and the buffer in block RAM are a module of nice_cpu's
  `hdl/src`, as nice_cpu's review of the registers proposed, apart from
  the protocol engine, behind a small interface (start, read or write, the
  sector, a stream of bytes, done, and an error). nice_cpu's `hdl/sim` gets
  an engine over an image file, so that its tests diff programs that use
  the card against niceemu. `src/sd/sd.vhd` here has the choice of slot and
  the real engines. Stage 1 has an SPI engine, from QNICE's `sdcard.vhd` rewritten to `doc/CODING_STYLE.md`.
  Stage 2 adds an SD-mode engine, from
  [MJoergen/SDCard](https://github.com/MJoergen/SDCard), which reads a
  card's CID and CSD on the MEGA65, and whose write path is not finished
  (5efe006).
- CRCs are on in both modes, with CMD59 in SPI mode, so that error 4 means
  the same in both.
- Generics per slot: the bus width (1 for SPI, and for SD mode on the R3's
  back slot; 4 for SD mode elsewhere), whether card detect and write
  protect are used, and a power pin.
- The card's clock is 400 kHz for the start-up, then 25 MHz, the default
  speed, from the system clock, which makes 22.5 MHz of it on the
  Nexys4DDR. High speed is not needed.
- The two slots share the controller. The choice of slot is a multiplexer
  in front of the pins, and the slot that is not selected has its clock
  stopped. Card detect and write protect are read for both slots at all
  times.
- The pins are registered with `IOB TRUE` in each board's XDC; in stage 2,
  the output enables of the tri-state CMD and DAT lines too.
- A VHDL model of a card, `sim/sd_card_model.vhd`, answers the commands
  that the controller sends and reads and writes an image file: SPI mode in
  stage 1, and SD mode in both bus widths in stage 2. GHDL in CI cannot use
  the Verilog models in the SDCard repository. `make cosim` has no card
  yet.
- `G_FORMAL` checks, in the engine of SPI mode, `sd_spi.vhd`: every
  state belongs to the command that runs, the card is deselected while
  the engine is idle, the end of a command is one pulse, only a Read
  writes the buffer, and an abort or a reset ends a command at once.

## The file system

FAT32 only, in the first partition of type `0x0B` or `0x0C` of an MBR,
or on a card with no partition table, as `mkfs.fat` makes an image.
Every MEGA65's internal card
is FAT32, and so is any SDHC card as it is sold. SDXC cards come with exFAT
and must be formatted. FAT12 and FAT16 are rejected with a message.

- **Names** are long names (VFAT, #102) of up to 255 characters, or
  8.3 names, matched in either case. A long name is read from the
  long-name entries before an 8.3 entry when their sequence numbers,
  the last-entry bit, and the checksum check; a set that does not is
  passed over, and the 8.3 name stands, as Windows and Linux do. The
  lower-case flags of byte 12 are read too. A character outside ASCII is
  `?`, and such a name is reached as `DIR` shows it, with the `?`, or
  by an 8.3 name in ASCII. A new file
  whose name is an 8.3 name in upper case, or in lower case in a part,
  which byte 12 keeps, gets no long-name entries; any other gets them,
  with an 8.3 alias as Windows and mtools make it, with a tail `~1`,
  `~2`, and on, counted up, when the name does not fit. The entries
  take a run of free slots in a row, which may go on into a new cluster
  of the folder. Deleting a file also deletes the long-name entries right
  before its entry, also those whose checksum does not fit it, which are
  orphans, so that `fsck.fat` finds none.
- **Directories**: in FAT32 the root directory is a cluster chain like any
  other, so a current directory is one cluster number, and `cd` costs
  little. NiceMon works in its folder of the root, `NICE` unless the
  monitor's build sets another, as a card may be shared by several
  cores on the MEGA65, each with a root folder of its own. A card without
  it is refused, with no fallback to the root, and the ROM never creates
  it, so writing happens only in a folder that the user made, on a PC
  or with `nicemon.py sd mkdir` over the link (#140), or that
  `nicemon.py sd format` made with the file system (#142). The folders
  inside it are reached by paths, `GAMES/CHESS.BIN` (#168): the walk
  starts at the folder's cluster for each name, and gives the cluster
  that the name's last part is looked up in. A part that is empty,
  `.`, or `..` is an error, so a path never leaves the folder, and
  cores that share a card stay apart. The ROM makes and deletes no
  folder; `nicemon.py sd` takes the same paths, and its `mkdir PATH`
  makes one over the link, and its `rmdir PATH` deletes an empty one.
- **The current folder** (#217) is a path inside `NICE`, which
  `fs_chdir` sets and BASIC's `CD` shows, so that a program in a
  folder of its own finds the files beside it by their plain names. A
  name with no leading `/` is walked from it, and one with a leading
  `/` from `NICE`. The monitor keeps it as text, such as `GAMES/OLD`,
  empty for `NICE` itself, and not as the one cluster number, and
  walks it before each name. A cluster would save that walk, a sector
  or two of the card, but it dies with the mount, and the ROM mounts
  on its own: the first time, after a card changed, once more after a
  card's error, and after `nicemon.py sd` wrote the card over the
  link. The text stands through those, and it is what `DIR`'s header
  shows. Its rules:
  - `fs_chdir` walks its path before it changes anything, so an error
    leaves the current folder as it was. `..` alone is the folder
    above, which drops the text's last part and reads no card, and in
    `NICE` it is error -20, so the current folder is never above
    `NICE`.
  - The text has at most 255 characters, as a name has, each on its
    own. It is kept as typed, with no `/` at its start or its end.
  - The cold start sets `NICE`, and so does the entry `fs_mount`, the
    mount that a statement's slot asks for, as another card has other
    folders, also when that mount fails. A slot that the board does
    not have, error -27, changes nothing. The mounts that the ROM does
    on its own keep the folder, and so does a program's return.
  - When the card has no such folder, as after a swap, a name with no
    leading `/` is error -33, also the empty name of a folder, until
    `fs_chdir` of `/`. It is an error of its own, as "no
    such file" for a `DIR` or a `SAVE` would not say what is wrong.
  - BASIC's `LOAD "GAMES/CHESS"` and `RUN` of a path set it to the
    file's folder once the file is open, with `fs_chdir` of the name up
    to its last `/` (#218), so that a program finds the files beside
    it, and `SAVE "CHESS"` writes the file that was loaded.
    `LOAD "GAMES/PONG.BIN"`, whose words may be for the program that
    loads them, and the other statements leave it. This is BASIC's
    alone: `fs_open` sets nothing.
  - `nicemon.py sd` does not follow it: it reads and writes FAT32 on
    the host, with its paths from `NICE`. Nor does the loader of
    `BASIC*.ROM`, which mounts first.
- **Writing**, in an order that a reset at any point leaves no worse than
  lost clusters, which `fsck.fat` frees. A file opened to write gets its
  directory entry at once, empty, with no clusters; an existing file is
  truncated so, the entry first and then its clusters freed. The file's
  clusters are taken as its data reaches them, each marked as the end of
  the chain in both copies of the FAT before the one before it is linked
  to it, and its data written; only the close puts the first cluster and
  the size into the entry. A new file's long-name entries are written
  before its 8.3 entry, so a reset between them leaves orphan long-name
  entries, which `fsck.fat` removes as it frees lost clusters. A
  deletion marks the long-name entries, then the entry, then frees the
  clusters. A new cluster is searched from
  FSInfo's next-free hint, as the FAT of a 32 GB card has about four
  million entries, and a deletion moves the hint back to the clusters it
  freed. The hint is read with nothing written, so a write to a full
  card leaves FSInfo alone. Before the first change of the FAT after a mount, FSInfo's free
  count is set to unknown, `0xFFFFFFFF`, which every FAT driver accepts,
  and `fsck.fat` reports as uninitialized. `fs_close` puts the date and
  the time of the clock of the time of day into the entry of a file
  written, and a new entry gets them as its creation too, from
  `monitor_clock.nasm` (#109). The clock keeps local time, as FAT's dates do. While it is not
  set, or its year is before 1980 or past 2106, the date is 2026-01-01 at
  00:00. A
  folder that is full grows by a cluster of
  zeros, written before it is linked, up to 65536 entries.
- **Safety**: the ROM writes only inside the partition, never the MBR or
  the boot sector, and refuses a card whose FAT32 boot sector does not
  check, also one whose volume is larger than its partition or the card,
  or has a 16-bit total of sectors. Only the host's `nicemon.py sd format`
  writes the MBR and the boot sector (#142): it needs the slot named,
  a typed confirmation, `--force` for a card that is not blank, and
  `--system` for one with the MEGA65's system partition, of type
  `0x41`, and refuses a write-protected card.
- **Caches**: one sector of the FAT and one per open file, in the
  monitor's RAM, from `0xFFFFF980`. Two files open at once, a
  read and a write,
  are enough for BASIC and the monitor. "Changed" in the status drops the
  caches and the mount. The FAT's cache and the directory's are
  write-through. A file's sector is written when it is full and at the
  close, so that a program that writes a line at a time, as BASIC's
  `SAVE` does, does not write each sector many times; after the close,
  the card holds what the caches hold, and `sd_read` reads what FAT32
  wrote.
- **Open files**: a file open to write may not be opened again, and a
  file open at all may not be truncated or deleted. A read-only file is
  neither written nor deleted, and the ROM deletes no directory.

## The ROM

The monitor's rule is that the dispatch table gets an entry only when a
program cannot do without it, as for state that the monitor keeps. So:

- **The sector routines** are the ROM's own, with no entries in the table.
  No program needs the card a sector at a time: a program loads and saves
  files, through the file API below. The registers are the same on every
  board and in the emulator, so a program that wants sectors anyway, such
  as a disk editor, drives them itself. It then changes the selected slot,
  the buffer, and the card behind FAT32's back, and calls `fs_mount`
  before it uses the file API again, which drops the caches. Entries for
  the sectors would be kept for ever, by the table's rule, for programs
  that do not need them. The routines are in the C ABI, which FAT32's
  assembly keeps (issue #149), poll busy, and return 0 or the negative of
  `SD_ERROR`, as the file API does:

| Routine | Arguments | Result |
|---|---|---|
| `sd_init` | R1 the slot | 0, or an error |
| `sd_read` | R1 the sector, R2 a buffer of 128 words | 0, or an error |
| `sd_write` | R1 the sector, R2 a buffer of 128 words | 0, or an error |

  - **The slot** is an argument of `sd_init` only, which selects the slot
    and starts its card up. `sd_read` and `sd_write` use the slot of the
    last `sd_init`. The controller has one "ready" for both slots, so a
    change of slot costs an Init, up to hundreds of milliseconds; a slot
    argument to every call would hide that cost, or would need a rule for
    when to repeat the Init. `fs_mount` calls `sd_init`, which drops the
    mount and the caches.
  - **The buffer** is in RAM, 128 words of 4 bytes each, little-endian, as
    the controller's buffer is: byte 4n of the sector is bits 7..0 of word
    n. The routines copy it through `SD_CHUNK` and `SD_BUF0`–`SD_BUF7`, so
    no sector is left in the controller's buffer, which FAT32 uses too.
    The packing keeps FAT's 32-bit fields whole and costs a quarter of the
    words of one byte per word.
  - The card's size is `SD_LAST`, which FAT32 reads after an `sd_init`;
    it is no result, as a card of 1 TB or more has a last
    sector at or above 2³¹, which would read as an error.
- **FAT32** goes in the ROM, as the monitor's own commands need it. Its
  state, the mounted card and the caches, is state that the monitor keeps,
  so the file API gets entries in the table, from 9 on, in the C ABI, with
  a negative result for an error. The table became 1.1 with the first
  five, 1.2 with `fs_write` and `fs_delete`, 1.4 with `fs_readname`,
  for the long names (#102), 1.9 with `fs_seek` and `fs_size`
  (#184), 1.10 with mode 3 of `fs_open`, to append, and `fs_size`
  of a file opened to write (#186), and 1.11 with `fs_chdir` and
  `fs_cwd`, the current folder (#217):

| Entry | Arguments | Result |
|---|---|---|
| `fs_mount` | R1 the slot | 0, or an error |
| `fs_open` | R1 the name, one character per word up to a 0 word, which may be a path of the folders, from the current folder, or from `NICE` after a leading `/`; R2 the mode: 0 read, 1 write (create or truncate), 2 a directory, the current folder for an empty name, `NICE` for `/`, or one by its path, 3 append (create, or write at the end) | a handle |
| `fs_read` | R1 the handle, R2 the buffer, R3 the number of bytes | the bytes read, one per word; 0 at the end |
| `fs_write` | R1 the handle, R2 the buffer, R3 the number of bytes, one per word | the bytes written, fewer when the card is full |
| `fs_close` | R1 the handle | 0, or an error |
| `fs_readdir` | R1 the handle of a directory, R2 a buffer of 4 words | 1 with the 8.3 name, the size, and the attributes in the buffer, or 0 at the end |
| `fs_delete` | R1 the name, or a path | 0, or an error |
| `fs_readname` | R1 the handle of a directory, R2 a buffer of 4 words, R3 a buffer of 256 words | as `fs_readdir`, and the name in R3's buffer, one character per word up to a 0 word: the long name, or the 8.3 name as a name |
| `fs_seek` | R1 the handle of a file opened to read, R2 a position in bytes, past the size the size | 0, or an error; the next `fs_read` reads from there |
| `fs_size` | R1 the handle of a file opened to read or to write, R2 the word address of 2 words | 0, or an error, with the position and the size in the 2 words |
| `fs_chdir` | R1 the path of a folder, as mode 2 of `fs_open` takes it, or `..` for the folder above | 0, or an error, which leaves the current folder as it was |
| `fs_cwd` | R1 a buffer of 256 words | the length of the current folder's path inside `NICE`, which is in the buffer, one character per word up to a 0 word; 0 in `NICE` |

  A file is opened on the slot of the last `fs_mount`. The first `fs_open`
  after reset mounts slot 0, or slot 1 when slot 0 has no card and the
  board has a slot 1.
- **The monitor's commands**, BASIC's `DIR`, `LOAD`, `BSAVE`, and
  `DELETE` since #112: `dir`, which shows the long names;
  `load NAME` reads a program in the
  `.bin` text format, address and word pairs, which is what the tools
  build, so a program goes to the card by a copy on a PC; `save NAME
  ADDR N`, BASIC's `BSAVE "NAME", ADDR, N`, writes N words from ADDR in
  the same format; and `del NAME`. BASIC's `SAVE` writes a program's
  text (below).

## BASIC

Issue #60, stage 4 of BASIC, is written. `SAVE "NAME"` writes the
program as the text that `LIST` gives, each line ended by LF, with
`.BAS` added when the name's last part has no dot. `LOAD "NAME"` reads the file as
lines typed in, after a `NEW` at its first line, and stops at the first
line that cannot be stored, which it shows. `RUN "NAME"` loads and runs
it, and `LOAD` and `RUN` take a TFTP server as a second argument, and
since V2.4.1 `SAVE` too (#155). A name
that ends in `.BIN` is a `.bin` file, as before. `DIR` lists the
directory, and `DIR "PATH"` a folder inside it, and every name may be a
path, `LOAD "GAMES/CHESS.BIN"` (#168). `CD "PATH"` sets the current
folder, where the names with no leading `/` are looked up, and `DIR`
with no path lists it (#217). `LOAD` and `RUN` of a program by a path
set it to the program's folder (#218). Since V4.1, `DIR` lists the
folders first and then the files, each by name, `TYPE "NAME"` shows a
text file, and `DIS "NAME"` disassembles a `.bin` file, neither of
which loads it (#272, #273). The text format is the one that a host pastes into the
console, so a program moves between a PC, the console, and the card in
one format, as the plan for BASIC wants. There are no device numbers
and no Commodore DOS. [basic/README.md](../basic/README.md#the-statements)
has the details.

## Testing

- **niceemu**: the monitor's tests run on images made with `mkfs.fat`,
  `sfdisk`, and `mcopy`. After a test writes, `fsck.fat -n` checks the image
  and `mdir` and `mtype` check what is on it. This tests the FAT32 code
  against a reference, and needs no board. Every byte that a test
  changed on a card is shown and compared, and so is the order of the
  sector writes. Damaged and odd cards, made by changing the bytes of
  those images, test the checks of the code
  ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-tests)). The steps
  that need a board, such as a card pulled out, are done by hand
  ([monitor/INTERNALS.md](../monitor/INTERNALS.md#on-a-board)).
- **GHDL**: `tb_sd` runs `sd.vhd` against the card model, through every
  command and error. `tb_nicemon` reads and writes a sector through the
  core. `make formal` runs the checks in `sd_spi.vhd`.
- **Cosim**: not written. `make cosim` has no card, so `cosimtest` does
  not reach the controller.
- **The board**: `make hwtest` reads sector 0 of each card that is present
  and checks its `55AA`, and reads the FAT32 boot sector. For a FAT32
  card, BASIC's `DIR` must list the folder `NICE` as the host
  reads it from the sectors. It never writes, as the card is the
  user's. A slot with no card is NOT COVERED.
- **The host tool**: `make sdtest` runs `tools/nicemon.py sd` on `niceemu
  --link` with images made by `mkfs.fat`, `sfdisk`, and `mcopy`, on a held
  core and on a running one that has the card in use. After its writes,
  `fsck.fat -n` checks the images, and `mdir` and `mtype` what is on
  them, and the monitor of the tests lists and loads what it put. It
  also runs `tools/nicemon.py nbd`, the card as a block device over NBD, with
  a client of its own.

## Not included

- exFAT, FAT12, and FAT16.
- Characters outside ASCII in long names: they read as `?`, and are
  never written.
- High speed and UHS.
- Interrupts from the controller: the ROM polls.
- C programs' files. The C library calls nothing in the ROM, and a C
  buffer packs 4 bytes in a word. C gets its own `fopen` later, if a
  program needs one.

## Open questions

1. **The language of the FAT32 code**: settled on 2026-11-06, C through
   the wasm translator, in the ROM with `nicewasm --ram`; settled again
   on 2026-11-16, NICE assembly, for the ROM's words (issue #149).
2. **Writes to the MEGA65's internal card**, which holds its system files:
   settled: only in NiceMon's folder, `/NICE`, on either card, as
   reading is.
3. **One controller or two**: settled, one with a multiplexer. Two
   would keep both cards started up, and cost twice the logic for a gain
   only when a program copies between the cards.
4. **Host tools**: a host could read and write the board's card over the
   link while the core is paused, through these registers, and run a FAT
   library on the host, so that a file goes to the card with no PC slot.
   Settled: `tools/lib/sdcard.py`, with its own FAT32 in Python, as
   the monitor's, and only in its folder, but for `mkdir`, which makes
   the folder in the root (#140), and `format`, which writes a new
   FAT32 to the whole card (#142). The ROM keeps the FAT's sector and
   the mount between commands, so a write ends with a change of
   `SD_SELECT` and back, which makes "ready" 0, and the ROM drops its
   mount as for a card taken out (#185); `format` resets the core.

## Subtasks

The spec comes first. After it, the RTL and the ROM go in parallel, as the
ROM is developed in niceemu and needs no board.

| Part | Status |
|---|---|
| The registers in nice_cpu's DEVICES.md, and `niceemu --sd0/--sd1` | Done |
| The controller in the RTL, stage 1: SPI mode, the card model, `tb_sd`, and the formal checks | Done in V1.5 |
| The controller, stage 2: 4-bit SD mode, optional, after a test whether a card leaves SPI mode | Later |
| The pins on the R3, R6, and Nexys4DDR, and the read-only check in `make hwtest` | Done in V1.5 |
| The sector routines in the ROM | Done in V1.7.1 |
| FAT32 reading, `dir`, and `load` | Done in V1.9 |
| The folder `NICE`, set at build time | Done in V1.9 |
| FAT32 writing, `save`, and `del` | Done in V1.9.1 |
| `tools/lib/sdcard.py`, the files on the board's card over the link: `ls`, `get`, `put`, and `del`, which leave the program running (#185) | Done in V1.9.1 |
| Long names (#102), and the dates of files from the clock (#109) | Done in V2.0.1 |
| `nicemon.py sd mkdir`, which makes the folder `NICE` (#140) | Done in V2.2 |
| `nicemon.py sd rmdir`, which deletes an empty folder inside `NICE` | Done in V4.1 |
| `nicemon.py sd format`, which writes a new FAT32 to a card (#142) | Done in V2.4 |
| Paths to the folders inside `NICE`, in the ROM and the tools (#168) | Done in V2.5.1 |
| The current folder, `fs_chdir`, `fs_cwd`, and BASIC's `CD` (#217) | Done in V3.3.1 |
| BASIC's `LOAD` and `RUN` of a path, which enter its folder (#218) | Done in V3.3.1 |
| `tools/lib/sdnbd.py`, the whole card as a block device of a Linux host over NBD, for a mount, while the core is held | Done |
| BASIC's `SAVE`, `LOAD`, and `DIR` | Done in V2.3.2 |
