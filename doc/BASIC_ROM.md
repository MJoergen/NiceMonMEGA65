# BASIC's image outside the bitstream

The design of issue
[#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153): at the
start, the monitor replaces BASIC's part of the ROM with a file from
the SD card. **All five of its [Stages](#stages) are written, and
`V2.3.1` is the release with them. The tools have run on the R6 and
the Nexys4DDR. The decisions of 2026-11-18 are in
[Decisions](#decisions), with those that a review against the code
changed the same day, and [Open questions](#open-questions) has what
is left, the R3. V2.4 moves BASIC's part from `0x4000` to `0x3000`
([BASIC's part from 0x3000](#basics-part-from-0x3000)), and V3.2 to
`0x2800` ([BASIC's part from 0x2800](#basics-part-from-0x2800)).**

- [Goals](#goals)
- [What there is now](#what-there-is-now)
- [The proposal in short](#the-proposal-in-short)
- [The ROM](#the-rom)
- [Why not the control register](#why-not-the-control-register)
- [Why not the first fetch](#why-not-the-first-fetch)
- [The image](#the-image)
- [The cold start](#the-cold-start)
- [The monitor for later BASICs](#the-monitor-for-later-basics)
- [Over the link](#over-the-link)
- [The emulator and the tests](#the-emulator-and-the-tests)
- [The tools](#the-tools)
- [Releases](#releases)
- [BASIC's part from 0x3000](#basics-part-from-0x3000)
- [BASIC's part from 0x2800](#basics-part-from-0x2800)
- [The compiler at 0xE000](#the-compiler-at-0xe000)
- [Not included](#not-included)
- [Decisions](#decisions)
- [Open questions](#open-questions)
- [Stages](#stages)

## Goals

- A change of BASIC needs no new bitstream and no new `.cor` file. The
  monitor is expected to change much less often than BASIC from now on.
- A user can run another BASIC, or their own, by copying one file to
  the card, without Vivado.
- A board with no card, or with no file on it, works as it does today.
- The RAM under the ROM stays free for programs, as it is now.
- A program still runs on the board as `niceemu` runs it.
- No more block RAM, as the Nexys4DDR has little left, and the core's
  timing margin at 100 MHz is small.

## What there is now

- The ROM's image has 32768 words at `0x0000`–`0x7FFF`, in front of
  the RAM, in a ROM of 64K words on the MEGA65 and 32K on the Nexys4DDR,
  from `build/rom.bin` at synthesis (`src/rom.vhd`, `src/mem.vhd`). A
  write to it is dropped.
- Since #152 it holds two images, assembled apart: the monitor's at 0,
  and BASIC's at `BASIC_BASE`, `0x2800` since V3.2. In V2.3, with
  BASIC at `0x4000`, they had 9590 and 5075 words;
  [monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words) has
  what they have now.
- The monitor knows only BASIC's two vectors, `BAS_COLD` at `0x2800`
  and `BAS_WARM` at `0x2802`. BASIC calls the monitor only through the
  entries of the dispatch table, as a program does: table 1.16, with
  80 entries, where it was 1.6, with 37, before this design. Both
  share the
  layout of the RAM at the top, `STACK`, `BASIC_WORDS`, and `MON_RAM`
  of `monitor/common.nasm`.
- The cold start, `mon_reset`, ends with `JMP BAS_COLD`. `SYS 0` runs
  it too. It reads no card: the first `DIR` or `LOAD` mounts one.
- Bit 3 of the link's control register hides the whole ROM, so the RAM
  is at 0. The RAM under the ROM keeps its words while the ROM is
  shown.

## The proposal in short

- BASIC's part of the ROM, `0x2800`–`0x7FFF`, takes the core's writes
  from the FPGA's configuration until the monitor locks it, right
  before BASIC first runs. Then it is locked until the FPGA is
  configured again.
- At that first cold start, the monitor looks for the files
  `BASIC*.ROM` in the folder `NICE` of the cards, and takes the one
  whose header has the highest version. It reads the file once, into
  the program's RAM from `0x40000`, checks it there, and copies it into
  the ROM.
- An invalid file never touches the ROM, and the bitstream's BASIC
  runs.
- To get the bitstream's BASIC back, the card is taken out, or its
  file deleted, and the FPGA is configured again: a power cycle, or a
  new core from MEGAFLASH.
- The lock is set by a store of the monitor's. No new register, and no
  change of the control register.
- The monitor gets what later BASICs need of it, so that a release of
  BASIC alone needs no bitstream
  ([The monitor for later BASICs](#the-monitor-for-later-basics)).

## The ROM

- **A write port.** `src/rom.vhd` gets a write on port B, the data
  bus's port. Its two banks are the even and the odd words, so both
  get the write, for the upper part of each, which is BASIC's part of
  the ROM. The block RAM has the port already, as a true dual-port
  RAM: no block RAM more. The Nexys4DDR, though, has none to spare:
  with the port, its build needed 277 of the 270 RAMB18 places, as a
  memory that is written takes 32 RAMB36 where a ROM took about 27. So
  its ROM is built without the port, `G_ROM_WRITE` false; the loader
  finds it locked and runs the bitstream's BASIC, and
  `nicemon.py load --basic` refuses it. Its contents at configuration
  still come
  from `build/rom.bin`. `synth/rompatch.tcl` finds the ROM's block
  RAMs by their names, `mem_even_reg_*` and `mem_odd_reg_*`, with the
  port and without it, and stops when it does not find the layout that
  it knows.
- **The write is registered**, and reaches the ROM a cycle late. The
  worst path out of the core has 0.12 ns on the R6 in `V2.3`, and the
  register keeps the ROM's 32 block RAMs off the core's store paths. A
  read right behind the write must still return the new word, for the
  probe of [The cold start](#the-cold-start).
- **The lock.** A flag, 0 at configuration, that nothing resets: not
  the system's reset, not a start of the core, not a clear. A write by
  the core to the monitor's part, `0x0000`–`0x27FF`, with the ROM
  shown, sets it. The write itself is dropped, as now. The monitor
  makes that write right before it goes to BASIC
  ([The cold start](#the-cold-start)). A write through a byte window
  that reaches the monitor's part sets it too. A fetch sets nothing
  ([Why not the first fetch](#why-not-the-first-fetch)).
- **The core's writes to BASIC's part.** While the flag is 0 and the
  ROM is shown, a write by the core to `0x2800`–`0x7FFF` goes to the
  ROM. Once it is 1, the write is dropped, as now.
- **The link's writes** to `0x2800`–`0x7FFF` with the ROM shown go to
  the ROM, whatever the flag says ([Over the link](#over-the-link)).
  A link's write to the monitor's part is dropped, as now, and does
  not set the flag.
  With the ROM hidden, they go to the RAM, as now, so the tools are
  unchanged: they hide the ROM before they load.
- **The RAM under the ROM** is untouched, and reached as now, with the
  ROM hidden.
- **In `src/mem.vhd`**, a write to the ROM's range today is dropped.
  It then reaches the ROM's port B, unless it is to the monitor's part,
  or by the core with the flag set. `mem.vhd` does not know today
  whether a request is the link's or the core's, so it gets an input
  for that from `nicemon.vhd`. BASIC's part starts at the generic
  `G_ROM_BASIC`, `BASIC_BASE`, `0x2800` on the boards, and `0x300` in
  the ROM of `tb_nicemon`, which has 2K words. It was the upper half,
  from `0x4000`, until V2.4, and from `0x3000` until V3.2
  ([BASIC's part from 0x2800](#basics-part-from-0x2800)).
  The slack is small on every board, so the timing is to be checked
  after the change.

## Why not the control register

The control register at `0xFFFFFFF0` is the link's, in nice_cpu's
`hdl/src/debug_link.vhd` (DEBUG.md §6). It is not usable here:

- **The core cannot reach it.** To the core, `0xFFFFFFD0`–`FF` are RAM
  ([doc/SYSTEM.md](SYSTEM.md)). The monitor loads the file at power-on,
  on the core, with no host.
- **It belongs to nice_cpu.** A new bit is a change of nice_cpu's link
  and of DEBUG.md, and a nice_cpu release, as the submodule pins only
  tags. V2.3.1 keeps nice_cpu at `V2.3`.

The lock above needs no register at all. A host has the link's own
path to the ROM ([Over the link](#over-the-link)). Two hide bits, one
for each part of the ROM, would be a change of nice_cpu's link for
later, if ever ([Not included](#not-included)).

## Why not the first fetch

The first design set the lock at the first instruction fetch from
BASIC's part, the monitor's `JMP BAS_COLD`. That does not hold on the
pipelined core:

- **Fetches run ahead.** nice_cpu's ISA.md §8.2 lets a core fetch for
  instructions that never run, and the pipelined core does. Its DECODE
  redirects FETCH for a `JMP label` as soon as it decodes it, also
  behind a jump that WRITE has yet to take, such as a `RET`
  (MICROARCH.md §5.4).
- **Measured.** In `tb_hello`, a `JMP 0x4000` right after a `RET`
  never runs, and `niceemu` halts after 5 steps. The core still
  fetches `0x4000`–`0x4006`.
- **Today's ROM would be safe by its layout alone.** Its only jumps
  into BASIC's part are `JMP BAS_COLD` and `JMP BAS_WARM`, each
  reached only past a `CALL`, whose jump DECODE takes itself, so no
  wrong path runs into them. A loader with a `JMP BAS_COLD` a few instructions after a
  `RET`, a taken conditional jump, or the back edge of the copy's loop
  would set the lock early. Then the card's BASIC is skipped, or the
  copy's later writes are dropped, and the ROM is left with a mix of
  two images.
- **`niceemu` cannot show it**, as it fetches only what runs. Every
  test would pass, and the board alone would fail.

Data accesses are exact, in order, and never speculative (ISA.md
§8.2), so a store is a safe trigger. It needs no register either, and
the monitor's write of a word back to itself changes nothing in
`niceemu`, where the ROM is RAM.

## The image

- **The files** are those of the card's folder (`NICE`, or `FOLDER`
  of the build) whose name, as `DIR` shows it, matches `BASIC*.ROM` in
  either case, such as `BASIC-V2.3.2.ROM`. The name is for people; the
  loader goes by the version in the header
  ([Choosing the file](#choosing-the-file)). So a new version is copied
  beside the old ones, which need not be deleted.
- Each is a `.bin` file as every other (nice_cpu's ISA.md §10.4): one
  line of an address and a word for each word. Its addresses must be in
  `0x2800`–`0x7FFF`, or in the compiler's part, `0xE000`–`0xFFFF`
  ([The compiler at 0xE000](#the-compiler-at-0xe000)), and rise from line
  to line, so the header comes
  first. Each of the header's 12 words, `0x2800` to `0x280B`, must
  have its line, also one that is 0; after them, a word with no line
  is 0. A line is an address and a word of 1 to 8 hex digits each,
  with blanks or TABs around them, in at most 76 characters.
  `tools/basic_rom.py check` holds a file to the same rules.
- The extension is not `.BIN`, so that BASIC's `LOAD` does not take
  the file for a program.
- **The header** follows the two vectors. The bitstream's BASIC has it
  too:

| Address | What it holds |
|---|---|
| `0x2800` | `MOVE R15, label` to the cold start, two words |
| `0x2802` | `MOVE R15, label` to the warm start, two words |
| `0x2804` | The magic word, `NBAS` in packed ASCII |
| `0x2805` | The interface: in bits 31..16 the version of the layout of the monitor's RAM, and in bits 15..0 the number of entries of the dispatch table that the image calls |
| `0x2806` | The image's length in words, from `0x2800`, at most 22528 |
| `0x2807` | The checksum: the 32-bit sum of the image's words, starting from `0x2800`, over the length at `0x2806`, this one included, is 0 |
| `0x2808` | The address of the image's version, a packed text, as the banner shows it |
| `0x2809` | The version as a number, which orders the files: the tag's major, minor, and patch numbers in bits 31..24, 23..16, and 15..8, and the commits since the tag, as `git describe` counts them, in bits 7..0, at most 255. `V2.3.2` is `0x02030200`, and the tests' `V9.9` is `0x09090000` |
| `0x280A` | The flags: bit 0 is "keep", bit 1 says that the file has the compiler's part too, and the others are 0 |
| `0x280B` | The words of BASIC's own RAM, below the monitor's at `0xFFFFF000`: 4096 now |
| `0x280C` | The key of the compiler's part, when bit 1 of the flags is set |

- **The interface.** The monitor takes an image whose RAM layout version
  is its own, and whose number of dispatch entries is at most its own,
  41 in `V2.3.1`. A new entry of the monitor then keeps older images
  running. The layout is that of the monitor's own RAM, from
  `0xFFFFF000`, and the screen's rows, and a change of either refuses
  the older images: version 2 has the 28 rows of #157, where version
  1 had 25, version 3 the jumps and calls of one word of nice_cpu
  V3.0 (#172), which a core before V3.0 halts at, and version 4 the 32
  rows of #183, and version 5 the programs at `0x40000` of nice_cpu
  V4.0 (#238). Neither number shows what an entry does: `fs_open` and
  `fs_delete` take paths from `V2.5.1` on (#168), so a BASIC from then
  on reaches the folders inside `NICE` only on a core from then on,
  and gets error 20 for a path on the core of `V2.5`.
- **BASIC's RAM.** Its size is the image's own, the word at `0x280B`.
  The monitor has it in three places today: SP at `mon_reset` and at
  `mon_exit`, and the end of a program's RAM in `bin_line`. It then
  takes them from the header of the BASIC that is in the ROM, or 4096
  where the ROM has no BASIC with the magic word. So a later BASIC
  grows its RAM, as [BASIC.md](BASIC.md#the-memory) plans, with no new
  bitstream, and a program under the monitor then has that much less.
- **"keep".** A BASIC in the ROM with this flag is not replaced: the
  monitor does not look at the cards
  ([The cold start](#the-cold-start)). It is for a monitor that runs
  from RAM. In a file on a card it does not stop the load.
- **The checksum** catches a file cut short, and a file of another
  image. A word that is not in the file counts as 0, as the staging
  area is zeroed first.
- `make rom` writes `basic/build/basic.rom`, and a release names it
  `BASIC-V2.3.2.ROM` after its tag, with the header filled in
  after assembly, as `romsize.py` reads the labels now.

### Choosing the file

- The loader lists the folder of slot 0, then of slot 1, and reads the
  header of each `BASIC*.ROM`: its first twelve lines, up to `0x280B`.
- A file whose header has a wrong magic word, an interface that does
  not fit, a size of BASIC's RAM out of its range, or an address out
  of place is passed over, with its reason on one line.
- Of the rest, it takes the one with the highest version. Of two with
  the same version, it takes the first: slot 0 before slot 1, and in a
  folder the one that comes first, as `DIR` lists it.
- If that file fails the whole check, it tries the next highest, and
  so on. So a new file that is broken still leaves an older one
  running, and the bitstream's BASIC runs only when no file passes.
- A version below that of the BASIC in the ROM is taken all the same,
  with a notice. The user copied it there, and may want an older BASIC
  back, but after a new core an old file on the card is easily
  forgotten.

## The cold start

`mon_reset` does what it does now, then this:

1. **Is the ROM still open?** The monitor writes the complement of the
   last word, `0x7FFF`, reads it back, and writes the word again. If
   the write did not stick, BASIC has run since the configuration, and
   the monitor goes to step 9. So `SYS 0`, and a start by the link, do
   not read the card again.
2. **Is the BASIC in the ROM to be kept?** If its header has the magic
   word and "keep", the monitor goes to step 9.
3. **Is a program loaded?** The loader stages a file in the program's
   RAM, the staging area, 65536 words from `0x40000`, which is all
   zeros after a configuration: a file's words, and the RAM
   under the ROM that the copy writes. If a word of it is not 0, a host has
   loaded a program while the ROM was open. The monitor then goes to
   step 9, when the BASIC in the ROM is whole: its header and its
   checksum fit. So the program stays, and the BASIC in the ROM runs
   it.
4. Choose a file ([Choosing the file](#choosing-the-file)). With none,
   the bitstream's BASIC runs, from step 9.
5. **The read stages** the file in the staging area, which it zeroes
   first. Each line's address must be in BASIC's part or the compiler's,
   and above the line's before, and its word goes to that address plus
   `0x40000`.
   So the ROM is not touched yet.
6. **The check** reads the staged header: the magic word, the
   interface, the length, and the sum over the length must fit, and so
   must the compiler's part when the flags have one. If the
   file is not valid, print why on one line, such as
   `BASIC-V2.3.2.ROM on card 0: bad checksum`, zero the staging area,
   and try the next file.
7. **The copy** writes the staged words over the length, and zeroes
   the rest of BASIC's part and of the compiler's in the ROM. A loop from the RAM to
   the ROM cannot fail as a card can, so the ROM always ends up with a
   whole, checked BASIC.
8. Zero the staging area. Before the copy, the loader prints
   `BASIC-V2.3.2.ROM from card 0`, or, when its version is below that
   of the BASIC that the ROM had,
   `BASIC-V2.3.2.ROM from card 0, older than the core's V2.4`, as the
   copy overwrites the old BASIC's text.
9. **The lock and the jump.** The monitor writes a word of its own
   part back to itself, which sets the lock, and goes to `BAS_COLD`.
   Every path ends here, and it is the monitor's one jump to
   `BAS_COLD`.

- **The staging area** is the program's RAM, which is all zeros at the
  first cold start after a configuration, the only one that loads.
  Step 8 leaves it so, as the configuration did, and as `niceemu`
  starts. It lies below the stack on the MEGA65. The Nexys4DDR, with less
  RAM, stages nothing, as its ROM takes no writes.
- **A program that a host loaded** is in the staging area, and step 3
  leaves it there. The boards boot at configuration on their own, but
  the first cold start takes tenths of a second with a card, 0.4 s on
  the R6 with a card's BASIC, and a host that
  holds the core before its end finds the ROM still open, also for a
  later load. The lock follows as always, so the cards' BASIC is not
  loaded until the next configuration. A hold in the middle of the
  copy of step 7 leaves a BASIC in the ROM that is not whole: the
  loader then goes on, over the program, as the board needs a BASIC.
- **A reset in the middle of a load** leaves words of a file in the
  staging area, which are no program. `BL_BUSY`, a word of the
  monitor's RAM, is not 0 from before step 5 until the staging area
  is zeroed for the last time. A reset keeps the RAM, so the next cold
  start finds the word, zeroes the staging area, and loads again. A
  host's clear zeroes the word with the RAM.
- **A monitor that runs from RAM** finds the ROM open at every cold
  start: in `niceemu`, where `nicemon.py load --monitor --rom` and
  `nicemon.py run --rom` load a ROM image at 0.
  There the loader would replace the BASIC that was just loaded with
  the card's, when no program is at `0x40000`. "keep" is for them: the
  tests' image has it, and the tools set it in
  an image that they load ([The tools](#the-tools)). A release's image
  has it clear, so `niceemu` with a card loads as the board does.
- **A file that hangs.** A `BASIC*.ROM` that passes the check and
  hangs at its cold start leaves the board with no BASIC while its
  card is in. The card is taken out, and the board switched on again:
  the bitstream's BASIC runs, the card goes back in, and `DELETE`
  removes the file. A host can load another image over the link too.
  There is no escape key ([Not included](#not-included)).
- **The banner** is BASIC's, with its own version and the monitor's,
  such as `NiceMon V2.3.1, BASIC V2.3.2`. The monitor's is a text of
  the monitor's image, which a new entry gives
  ([The monitor for later BASICs](#the-monitor-for-later-basics)).
- **A new `BASIC*.ROM`** takes effect at the next configuration, a power
  cycle, as the ROM is locked until then.
- **The time.** A cold start reads no card today. A file of 5067
  words is about 91 KB of text, 180 sectors, read once. The card
  reads 2 to 3 MB/s at 25 MHz. `LOAD` takes about 1400 instructions
  for a line, with its display
  ([basic/README.md](../basic/README.md#loading-without-a-host)), so
  the load may take tenths of a second after the card's Init. The
  Init can take hundreds of milliseconds, and waits up to a second
  for a card that stays idle (`C_OP_COND_MS` of `src/sd/sd_spi.vhd`),
  and on the R3, whose slot 1 has no card detect, an empty slot costs
  its timeout. On the R6, with a file of 5101 words on the card of
  slot 0 and a card in slot 1, the cold start takes 0.37 to 0.38 s
  from the link's `b` notice to `READY.`, about 0.3 s of it the read
  of the file. The R3 with an empty slot is not measured. It happens
  once for each configuration.
- **The monitor's words.** The loader shares `bin_line`'s parse of a
  line with a range of its own, and FAT32's open and read. The guess is
  300 to 450 words, of the 6794 that V2.3 had free below `0x4000`,
  where BASIC started then. The new entries
  are on routines that there are.

## The monitor for later BASICs

A release of BASIC alone cannot change the monitor. So the monitor of
`V2.3.1` has what BASIC's stages 2 and 3 need of it, as the check of
2026-11-18 found it
([BASIC.md](BASIC.md#what-the-stages-need-of-the-monitor)). The
dispatch table is 1.7, with four entries more, 41 in all:

| Entry | What it gives | For |
|---|---|---|
| `mon_build` | The monitor's version text | The banner and `VER`, with BASIC's own version |
| `con_key` | A byte of the console, with a wait or without, and the network kept going meanwhile | BASIC's line, `GET`, and the break poll |
| `scr_back` | The scrollback: some rows back or forward, or the screen again | BASIC's line |
| `fs_complete` | TAB's completion of a file's name, on a line of the caller's | BASIC's line |

- **BASIC's line.** From stage 3 on, BASIC keeps the keys that its
  break poll took in a ring, and reads them first. `con_getline`
  reads the console itself, so BASIC reads its line with a routine of
  its own, on the last three entries, which are on the routines that
  `con_getline` has: `getline_wait`, `hist_up`, `hist_down`,
  `hist_leave`, and `complete`. `con_getline` stays for the programs.
- **The size of BASIC's RAM** is the image's, in its header
  ([The image](#the-image)).
- Stage 2 needs nothing new.

## Over the link

A host can put a BASIC into the ROM over the link, on the UART or over
Ethernet, also after the lock: it holds the core, writes the image to
`0x2800`–`0x7FFF` with the ROM shown, and starts the core. The monitor
finds the ROM locked, and runs that image.

- This is the network load that #153 asks for, with the tools that
  are there now. A load by the board itself, with BOOTP and TFTP, is
  left out ([Not included](#not-included)).
- `nicemon.py load --basic` sets "keep" in the image that it writes,
  so the monitor runs it also where the ROM is still open.
- The tools hide the ROM before every other load, so a program loaded
  at 0 never reaches the ROM.
- The link's clear zeroes the RAM, the screen, and the fonts, not the
  ROM, as now.

## The emulator and the tests

- `niceemu` has no ROM, so `0x2800`–`0x7FFF` is RAM there, and a write
  always goes through. The monitor's probe of step 1 finds it open
  every time, and the loader works there as it does on the board. The
  lock's write puts a word back that is there. A
  program's write to the ROM's range differs from the board's already,
  as the ROM is in front of the RAM there ([EMULATOR.md](EMULATOR.md)).
- So `SYS 0` loads the card's BASIC again in `niceemu`, unless a
  program is in the staging area, where the board finds the ROM
  locked. That is a new row of EMULATOR.md.
- The tests keep `cat rom_test.bin prog.bin`. The tests' image has
  "keep", so no test of today reads a card at its start, and their
  outputs do not change but for the banner.
- **New tests** in `make -C monitor test`, with an image without
  "keep": a card with a valid
  `BASIC*.ROM`, a test image whose banner differs; one with a bad
  checksum, a bad magic word, a newer interface, an address outside the
  range, addresses that fall, and a file cut short, after each of which
  the bitstream's BASIC runs; three versions on one card, the newest
  taken; the newest broken, and the next taken; the same version on
  both slots; slot 1 only; a file older than the ROM's BASIC, with its
  notice; a file with a larger RAM of BASIC's, with `mon_exit`'s SP
  and `bin_line`'s end after it; and `SYS 0` after a load. With
  "keep", a valid file on the card is not taken, nor with a program
  in the staging area, or a word at its end alone, unless the BASIC in
  the ROM is not whole. With `BL_BUSY` set, as after a reset in the
  middle of a load, the staging area is zeroed and the file taken.
  The new entries have a test of their own, as those of table 1.6
  have.
- **In the RTL**: `tb_nicemon` writes the ROM's halves before and after
  a write by the core to the monitor's part, and checks that a fetch
  from BASIC's part does not lock, the lock across a start and a
  clear, the link's writes, and a read right behind a write.
  `formal/mem.sby` gets the rules of the ROM's writes.
- **A whole load in the RTL.** A testbench with the real ROM and the
  model of a card (`sim/sd_card_model.vhd`) loads a `BASIC*.ROM` from
  a FAT32 image, and checks that the ROM is locked after the load and
  not before. The image is a small one with a valid header, whose cold
  start prints a line and starts the monitor again, as a real BASIC's
  5000 lines would take far longer in GHDL. `niceemu` sees neither the
  lock nor a fetch that runs ahead.

## The tools

- `make rom` builds `basic/build/basic.rom` beside `build/rom.bin`.
- `nicemon.py load --basic FILE` loads an image over the link into the
  ROM, with "keep" set, and starts the core. `make load` passes it on.
- `nicemon.py load --monitor --rom FILE` and `nicemon.py run --rom
  FILE` set "keep" in a ROM image that they load into `niceemu`'s RAM.
  So the card's BASIC does not replace it, and the program at
  `0x40000` stays. They refuse a board, whose RAM at 0 is the
  program's too; `make hwtest` tests the board's own ROM.
- `nicemon.py load --monitor` has the end of a program's RAM from the
  words of the monitor's RAM, `MON_VARS`, and of BASIC's, which it takes
  from the header, of the file of `--rom`, or over the link.
  `make hwtest` shares it.
- `make hwtest` checks that the ROM's BASIC part takes a link's write,
  and that the monitor's part does not, then loads a test image with a
  banner of its own, and checks the banner. With a `BASIC*.ROM` on a
  card of the board, it checks the banner after the configuration
  against the file, and without one that is NOT COVERED. It still
  writes nothing to a card. At its end it loads the BASIC it found, so
  that the board is left as it was.
- `nicemon.py sd put` copies `BASIC-V2.3.2.ROM` to a card, as it copies
  any file.
- The README tells the users how to install a new BASIC on a card, and
  what to do with one that hangs.

## Releases

Each release ships `BASIC-V2.3.2.ROM`, named after its tag, as an
asset, beside the bitstreams, the core files, and `demo.bin`. `V2.3.1`
is the first, with `BASIC-V2.3.1.ROM`, the BASIC of its bitstreams, so
that the card's path is tested on a board before the release. Of the
ways the names could follow, when a release may change BASIC alone, A
is decided ([Decisions](#decisions)):

- **A. One series of tags, as now (decided).** A tag still names
  the nice_cpu tag it pins. BASIC has the version of the tag it was
  built with, and the banner shows both. A release that changes only
  BASIC is a point release, such as `V2.3.2`. It ships `BASIC-V2.3.2.ROM`,
  and the bitstreams and core files of the release before, unchanged,
  which its notes name. `release.py` gets a way to stage such a
  release without the three Vivado builds, with `V2.3.2`, the first
  of them. The interface in the header,
  not the name, says whether a BASIC fits a monitor.
- **B. Two version numbers**, such as `NiceMonMEGA65-V2.3.1-V1.0`, as
  #153 suggests. This is clearer about which part changed, but every
  name of a file, a tag, and a note doubles, and the tags no longer
  follow nice_cpu's alone.
- **C. A repository of its own for BASIC.** Against it: BASIC shares
  `common.nasm`, `monlib.nasm`, and `mon.nasm` with the monitor, and its
  tests need the monitor. The monitor's tests of FAT32 type BASIC's
  statements. A split would need those files in a form both
  repositories pin.

## BASIC's part from 0x3000

V2.4 moves `BASIC_BASE` from `0x4000` to `0x3000` (decided on
2026-11-20). The stages 5 to 10 of BASIC were guessed at 6600 words,
and the stages 3 and 4 came in 15 to 21% above their guesses, so they
would not fit in the 6890 words that were free
([BASIC.md](BASIC.md#the-roms-room)).

- BASIC's part has 20480 words, `0x3000`–`0x7FFF`, and the monitor's
  12288, of which it uses 10682 in V2.4.1.
- The boundary is the generic `G_ROM_BASIC` of `src/mem.vhd` and
  `src/nicemon.vhd`, a comparison of the ROM's address with a
  constant, where it was address bit 14. So the move needs a
  bitstream.
- The staging area grows with BASIC's part, to 20480 words, from
  `0x8000` to `0xCFFF`.

## BASIC's part from 0x2800

V3.2 moves `BASIC_BASE` from `0x3000` to `0x2800`, as
[#198](https://github.com/MJoergen/NiceMonMEGA65/issues/198) proposed
(decided on 2026-12-03). BASIC had 3485 words free, and the BASIC issues
of V3.2 were guessed at 2000 to 3100 words, with no room for the
statements of the bitmap mode after them
([BASIC.md](BASIC.md#the-roms-room)).

- BASIC's part has 22528 words, `0x2800`–`0x7FFF`, and the monitor's
  10240, of which it uses 8483, so 1757 are free.
- The move is the same two constants as V2.4's: `BASIC_BASE` for the
  assembly and the tools, and `G_ROM_BASIC` for the FPGA. So it needs
  a bitstream, which V3.2 has anyway, for the screen of 80×32 and the
  devices of nice_cpu's `V3.2`.
- The staging area grows with BASIC's part, to 22528 words, from
  `0x8000` to `0xD7FF`, and lies at `0x40000` since V4.0.
  On the Nexys4DDR, whose ROM takes no writes,
  the loader stages nothing.
- A file of V2.4 to V3.1 has its header at `0x3000`. A monitor from
  V3.2 on passes over it, as its lines are out of place, and so does
  an older monitor with a file from V3.2 on.
- A file from before V2.4 has its header at `0x4000`. A monitor from
  V2.4 on passes over it, as its lines are out of place, and so does
  an older monitor with a file from V2.4 on. Each core then runs its
  bitstream's BASIC, or a file of its own layout. The interface word
  stays, as the layout of the monitor's RAM does not change.
- `tools/basic_rom.py` takes `BASIC_BASE` and `PROGRAM` from
  `monitor/common.nasm`. So the split is that constant for the
  assembly and the tools, and `G_ROM_BASIC` for the FPGA.

## The compiler at 0xE000

V4.1.1 moves the compiler of `COMPILE` out of BASIC's part, which had 238
words free, to the words above the TLS image, `0xE000`–`0xFFFF`
([#279](https://github.com/MJoergen/NiceMonMEGA65/issues/279), decided on
2027-01-01).

- **It needs no new bitstream by itself.** The ROM takes writes from
  `0x2800` up to its end until the lock, so the loader can write there.
  It is the monitor, which the bitstream has, that must know the part.
- **Its header** is at `0xE000`: the magic word, `NCMP`, a key, the
  length, and the checksum, as BASIC's. The key is the same word as the
  one at `0x280C`. It is a CRC of both parts, never 0, so that a BASIC
  never runs the compiler of another build, whose addresses differ.
- **The TLS image** ends below `0xE000` from now on, with 12973 words free.
- **The Nexys4DDR's ROM** ends at `0x7FFF`, so `COMPILE` finds no compiler
  there and does nothing. The programs run as their lines, with the same
  results.
- **Older files** have one part and load as before. They have their own
  compiler in BASIC's part.
- **An older monitor** refuses a file with two parts, as its addresses are
  out of place, and runs its own BASIC. So BASIC's files from V4.1.1 on
  need a core from V4.1.1 on.

## Not included

- **The monitor from a card.** #153 calls it nice to have, with no use
  yet. It needs a loader in the RTL, or a small loader in the ROM that
  copies itself to the RAM first. The header and the checks here would
  serve it too.
- **A hide bit for each part of the ROM.** It would let a host hide
  BASIC's part alone, or the monitor's. It is a change of the control
  register, so of nice_cpu's link, DEBUG.md, and a nice_cpu release.
- **BOOTP and TFTP at the start.** TFTP is in BASIC now, not in the
  monitor (`basic/basic_net.nasm`), so the monitor would need a client
  of its own. The link covers loads from a host until then.
- **An escape key.** The first design had one: a key that waits in the
  input FIFO at the cold start skips the cards. In `niceemu` a test's
  input waits from the first step, so every test that types would skip
  the loader, and on the boards it is a race with the keyboard's scan.
  Taking the card out does the same, with no code
  ([The cold start](#the-cold-start)).
- **The word of the rows that go on**, which BASIC's screen editor
  needs of `mon_putc` ([BASIC.md](BASIC.md#the-later-stages)). The
  editor comes in a release with a bitstream.

## Decisions

Made on 2026-11-18. A review of the first design against the code,
the same day, replaced the second and the fourth, and added those
from the fifth on. A review of the code, that day too, added the
tenth.

1. **The names of the releases**: one series of tags, A of
   [Releases](#releases).
2. **What locks the ROM**: a write by the core to the monitor's part,
   which the monitor makes right before BASIC. It needs no register
   and no change of nice_cpu. The first design had the first fetch
   from BASIC's part
   ([Why not the first fetch](#why-not-the-first-fetch)). The other
   way was a bit that the core sets, at an address of its own, of
   nice_cpu's reserved `0xFFFFFF03`–`0F`.
3. **The file's name**: any `BASIC*.ROM`, of which the loader takes the
   one with the highest version in its header
   ([Choosing the file](#choosing-the-file)). Its extension keeps it
   from `LOAD`.
4. **No escape key.** The first design had a key that skips the cards
   ([Not included](#not-included)). The card taken out is the escape.
5. **"keep"**, a flag of the header, for a monitor that runs from RAM
   ([The cold start](#the-cold-start)).
6. **A file older than the ROM's BASIC** is taken, with a notice.
7. **The banner** is BASIC's, with the monitor's version from a new
   entry, 37.
8. **What BASIC's stage 3 needs of the monitor** is in `V2.3.1`: three
   entries for a line of BASIC's own, and the size of BASIC's RAM in
   the header
   ([The monitor for later BASICs](#the-monitor-for-later-basics)).
9. **The milestone** is `V2.3.1`, which needs no change of nice_cpu.
   It has this issue, with the eighth decision, and no more. The other
   issues that it had, BASIC's stages 2 and 3 among them, went to
   `V2.3.2`.
10. **A program that a host loaded stays**, and the cards' BASIC
    waits for the next configuration
    ([The cold start](#the-cold-start), step 3). The first design let
    the loader overwrite it, as the boards boot before a host can
    load one, which does not hold: with a card's BASIC the cold start
    takes 0.4 s on the R6, and a host that holds the core in that
    time finds the ROM open.
    The other way was a load by the tools after the cold start,
    behind a breakpoint at `BAS_COLD`, which keeps the program and
    the cards' BASIC, but only for these tools.

## Open questions

No question of the design is open. Stage 3 settled two details:

1. **The names** of the entries 37 to 40 are `mon_build`, `con_key`,
   `scr_back`, and `fs_complete`.
2. **The size of BASIC's RAM** that the loader takes is 1024 to 8192
   words (`BAS_RAM_MIN` and `BAS_RAM_MAX` of `monitor/common.nasm`).

One is open:

3. **The R3.** The loader has not run on an R3. The time of its cold
   start with an empty slot 1, which has no card detect, is to be
   measured. On the R6, the cold start with a card's BASIC takes
   0.4 s.

## Stages

1. **The header.** BASIC's image gets the header, with the flags and
   the size of its RAM, the version, and the checksum, and
   `make rom` writes `basic/build/basic.rom`. The tests' image has
   "keep". Nothing else changes. Written: `tools/basic_rom.py` fills
   in the header after assembly, and checks an image.
2. **The RTL.** The ROM's write port, registered, the lock by a store,
   and the new cases of `mem.vhd`, with its input for the link's
   requests, `tb_nicemon`, `formal/mem.sby`, `synth/rompatch.tcl`,
   `doc/SYSTEM.md`, `doc/DEBUG_LINK.md`, `doc/EMULATOR.md`, and a new
   bitstream with its timing. Written: `mem.vhd`'s `rom_wr_o` tells
   `nicemon` of a write to the ROM, which then takes no request in the
   next cycle, whose port B the write has. The R6 met timing with the
   default flow, +0.146 ns, with 244 RAMB36 as before; the ROM's block
   RAMs are named `mem_even_reg_*` and `mem_odd_reg_*` now, which
   `rompatch.tcl` finds, and `make r6 ROMPATCH=` works.
3. **The monitor.** The loader of [The cold start](#the-cold-start),
   with the lock's write; SP and `bin_line`'s end from the header;
   and table 1.7, with the entries 37 to 40, their stubs in `mon.nasm`
   and `mon.h`, and the banner. The tests in `niceemu`, and the whole
   load in the RTL. Written: `monitor/monitor_basic.nasm` is the loader, 818 words, which keeps
   no list of the files and lists the folders again for each choice.
   It leaves a program in the staging area alone, and does a load
   again that a reset broke off.
   Its reasons are `not a BASIC image`, `for another monitor`,
   `bad header`, `bad address`, `bad line`, `bad checksum`, and
   `card error`. `test/basload.py` and `test/hal17.nasm` are its tests
   in `niceemu`. `sim/tb_basload.vhd` is the whole load in the RTL, of
   a small image, `sim/basload.nasm`, which starts the monitor again,
   and checks that the second cold start finds the ROM locked. There a
   load of that image takes about 10 ms at 100 MHz, nearly all of it
   the card's reads, and the copy and the zeroing 3 ms more.
4. **The tools.** `nicemon.py load --basic`, "keep" in the images that the
   tools load, `make hwtest`, the README, and `basic/README.md`.
   Written: `nicemon.py load --basic` and "keep" in a ROM image that
   `nicemon.py load` or `run` loads at 0, and the end of a program's RAM from the
   header; `make linktest` checks "keep" and the refusal of `--basic`
   on `niceemu`. `make hwtest` checks BASIC's part, the load after the
   configuration against the card's file, a test image, and the BASIC
   found put back, and passed on the R6 and the Nexys4DDR.
5. **The release.** `V2.3.1`, with `BASIC-V2.3.1.ROM` as an asset. A
   point release of BASIC alone in `release.py` and `doc/RELEASE.md`
   comes with `V2.3.2`. Written: `release.py` checks BASIC's image
   for a card, its version the tag and no "keep", and stages it as
   `BASIC-<tag>.ROM`; `doc/RELEASE.md` lists it. `V2.3.1` is the
   first release with it.
