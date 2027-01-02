# synth

The Vivado builds, in non-project mode, one directory per board. The MEGA65
is the main board; the Nexys4DDR also builds, with VGA only, a smaller
screen memory, and its LEDs, display, buttons, and switches.

| Path | Board | FPGA |
|---|---|---|
| [r3/](r3/) | MEGA65 R3 and R3A | XC7A200T (`xc7a200tfbg484-2`) |
| [r6/](r6/) | MEGA65 R6 | XC7A200T (`xc7a200tfbg484-2`) |
| [nexys4ddr/](nexys4ddr/) | Digilent Nexys4DDR (Nexys A7-100T) | XC7A100T (`xc7a100tcsg324-1`) |

Every board's top level has `src/system.vhd`, the NiceMon system and the
text display of its screen, with the UART's pins. [common/](common/) holds
the rest that every board shares, as all have a 100 MHz clock and a 7-series
FPGA: the clock and reset (`clk_rst.vhd`, an MMCM that makes the system
clock and the 50 MHz clock of the Ethernet PHY), and the video clocks (`video_clk.vhd`, a second MMCM that makes the
108 MHz pixel clock and the 540 MHz clock of the HDMI serializers), and
the source of noise (`xadc_noise.vhd`, the XADC's readings of the
FPGA's temperature, for the word of random numbers).
[Makefile.inc](Makefile.inc) is the build; each board's `Makefile` gives it
the part, the board's sources, and its constraints.

## Building

To build, with Vivado installed in `/opt/Xilinx/2025.1/Vivado` (or set
`VIVADO_DIR`):

    make -C synth/r6

or `make r6` in the top directory, and likewise for `r3` and `nexys4ddr`.
The bitstream is `synth/r6/build/top.bit`, with timing and utilization
reports next to it. Built in `synth/r6`, it has no ROM, and its core
waits, held, for a host on the debug link. `make r6` in the top directory
builds the ROM first, the monitor, BASIC, and on the MEGA65 the TLS
image, and puts it in the ROM,
`build/rom.bin`, unless `ROM=` gives another
file, or none when empty. The ROM is assembly, so that needs
Python alone ([monitor/](../monitor/INTERNALS.md#building-and-testing)). With

    make -C synth/r6 ROM=/path/to/rom.bin

the core boots at reset from a ROM at address 0, of 64K words on the
MEGA65 and 32K on the Nexys4DDR (`G_ROM_ADDR_BITS`), with the words
of the `.bin` file (`src/rom.vhd`, through `G_ROM_FILE` of `top.vhd`), as
[PROGRAMMING.md](../doc/PROGRAMMING.md#programs-in-the-rom) describes. Vivado reads the file during
synthesis, so the bitstream is rebuilt when it changes, and a word
beyond the ROM fails the build. `make r6
ROM=rom.bin` in the top directory does the same with a path relative
to it.

### A change of the ROM alone

After a build with a ROM, another ROM goes into the same bitstream in
about a minute, with no synthesis, placement, or routing:

    make r6 ROMPATCH=build/rom.bin

The ROM's words are the initial contents of its block RAMs, 64 on the
MEGA65 and 32 on the Nexys4DDR, and
timing does not depend on them. So [rompatch.tcl](rompatch.tcl) opens
the routed checkpoint of the last build, `build/top.dcp`, sets the
words, and writes `build/top.bit`, which meets timing as the build did.
It is `make -C synth/r6 rompatch ROM=file.bin` in the board's directory,
and works likewise for `r3`, `nexys4ddr`, and `cor`. It does not build
the ROM, so run `make rom` first after a change of it.

The build keeps a copy of its ROM, `build/rom_ref.bin`. The patch first
checks that the checkpoint holds that ROM, in the layout that the script
expects, and it writes nothing when it does not. It also stops, and asks
for a build from nothing, when:

- the last build has no ROM, for then the core's logic differs;
- a source, a constraint, or a Makefile is newer than the checkpoint;
- the block RAMs do not cover every bit of every word of the ROM. When
  a bit is 0 in every word of the ROM of the build, synthesis makes it
  a constant and leaves its block RAM out;
- the new ROM has a word beyond the ROM.

The checkpoint and its copy of the ROM stay as they are, so every
patch starts from the last build. A later `make r6` with the patched
ROM does nothing, and one with another ROM builds from nothing. `make
bump` and `make release` always build from nothing.

`FLOW=default` runs every step of Vivado with its default
directives, with which the MEGA65 met 100 MHz until nice_cpu V2.0.
`FLOW=timing` runs them
with directives for timing: `synth_design -directive
PerformanceOptimized -retiming`, `opt_design -directive Explore`,
`place_design -directive ExtraTimingOpt`, or the `PLACE_TIMING` of the
board's Makefile, `AltSpreadLogic_high` on the R6, and `AggressiveExplore`
for `phys_opt_design` and `route_design`, with `phys_opt_design` again
after routing ([Makefile.inc](Makefile.inc)). Every board's Makefile
sets `FLOW=timing`: the MEGA65 misses 100 MHz without it since nice_cpu
V2.0, and the Nexys4DDR's slower part meets 90 MHz by hundredths of a
nanosecond at best, in some builds without it and in others with it
alone (see [Timing](#timing)).

Every registered pin carries `IOB TRUE` in the board's XDC, with a plain
register in front of the pin and no logic between them, so that Vivado
packs the register into the I/O tile. A register that also feeds internal
logic is replicated with a warning; the logic is driven from the source
signal instead.

`make -C synth/r6 cor`, or `make cor` in the top directory for both
revisions, makes the core file `synth/r6/build/NiceMonMEGA65-r6.cor`
from the bitstream, which it builds first if needed. MEGAFLASH writes a
core file into a slot of the MEGA65's flash (hold No Scroll at power on),
and the board then starts the system without a JTAG cable. MEGAFLASH shows
the name `NiceMon` and the version, the commit (`git describe --always
--dirty`); set `COR_NAME` or `COR_VERSION` to change them. A core file
holds its board revision, so flash the R3's on an R3 and the R6's on an
R6. The bitstreams of the R3 and R6 carry their board in their UserID,
`M65` and the revision, which `r3.xdc` and `r6.xdc` set, so that the
tools tell them apart. It needs `coretool`, the Python script `src/tools/coretool` of
[mega65-tools](https://github.com/MEGA65/mega65-tools), on the `PATH` or
in `CORETOOL`.

`make flash PORT=/dev/ttyUSB1 COR=synth/r6/build/NiceMonMEGA65-r6.cor
SLOT=1` writes the core file into slot 1 over the JTAG cable instead, with no key held at
power on. It takes slots 1 to 7, as slot 0 holds the MEGA65's own core,
or 1 to 3 on an R3 with a flash of 32 MiB, an S25FL256S.
It checks the FPGA first, as `make hwtest` does, and stops unless the
flash chip, an S25FL256S on the R3 and an S25FL512S on the R4 to R6, and
the core in slot 0 are those of the core file's revision. It shows what the slot held,
and clears the protection of the slot's sectors, which openFPGALoader
leaves set, with pyftdi (`pip install pyftdi`). It then writes and
verifies the flash, and loads the slot's bitstream into the FPGA over
JTAG, so the system runs at once. Hold No Scroll at power on to start
the slot from the flash, as slot 0's core may start another slot on its
own.

The user LED is on while the core runs. The Nexys4DDR is programmed with
`openFPGALoader -b nexys_a7_100 synth/nexys4ddr/build/top.bit`, or with
Vivado's hardware manager. With a MEGA65 also attached, openFPGALoader
takes the first cable it finds, which may be the MEGA65's. Add
`--ftdi-serial` with the Nexys4DDR's serial number, which
`openFPGALoader --scan-usb` lists, or use `make hwtest`, which checks the
FPGA first.

The Nexys4DDR may also start the system from its quad SPI flash, as a
MEGA65 starts a core from its own. `make flash PORT=/dev/ttyUSB1`, with
the board's serial port, writes `synth/nexys4ddr/build/top.bit` into the
flash with openFPGALoader, and `BIT=nicemon-TAG-nexys4ddr.bit` writes the
bitstream of a release instead, TAG being its tag, such as `V1.1`.
It checks the FPGA first, as `make hwtest` does, and refuses a MEGA65's
bitstream. It verifies the flash, and waits for the board to start from
it. Set jumper JP1 (MODE) to QSPI, and the FPGA then loads the system at
power on and when PROG is pressed. A bitstream with the monitor in its
ROM then shows the monitor, with no USB cable. `make flash PORT=/dev/ttyUSB1 ARGS=--erase` erases
the flash. Vivado's hardware manager can write the flash too.

## The MEGA65

The two MEGA65 boards have the debug UART on the same pins. They differ in
the reset button:

| Path | Reset |
|---|---|
| [r3/](r3/) | The reset button, read by the MAX10 FPGA and sent to the FPGA over a serial link. |
| [r6/](r6/) | The reset button, wired to the FPGA. |

[mega65/](mega65/) holds what the MEGA65 boards share: `mega65.vhd`, the
top level apart from a few pins, with the system clock at 100 MHz, the
keyboard (on the same three pins on both boards; the MAX10 of the R3 is not
involved), and the video outputs; `mega65.xdc`, the constraints for timing,
the keyboard, and configuration; and `mega65.mk`, the part and the sources
for the boards' Makefiles. The pins come from MiSTer2MEGA65, and those of
the video from MandelbrotMEGA65.

The screen is shown on the VGA connector, through the video DAC, and on the
HDMI connector, at 1280×1024 and 60 Hz (see
[SYSTEM.md](../doc/SYSTEM.md#the-screen)). The boards differ in the pins
around the video, which each board's `top.vhd` drives: the R6 has a power
save input on the DAC, and its HDMI level shifter is a PTN3363, where the
R3 has a TPD12S016.

The sound goes to HDMI, at 48 kHz, in the same way on both boards,
with `G_HDMI_AUDIO` in `mega65.vhd` to turn it off, and to the audio
jack (see [SYSTEM.md](../doc/SYSTEM.md#the-sound)), where the boards
differ too. `mega65.vhd` drives both ways, and each board's `top.vhd` takes
its own. The R6 has an AK4432VT DAC, which `src/snd/snd_i2s.vhd` drives
over I2S, with MCLK at 12.5 MHz and 48828 samples a second; its I2C
filter pin is held low. The R3 has its PWM pins to the jack, which
`src/snd/snd_pdm.vhd` drives with a 1-bit modulator at 100 MHz, and
holds its SSM2518 amplifier, which this core does not use, in power
down.

## The Nexys4DDR

`nexys4ddr/top.vhd` is the whole top level, and `nexys4ddr.xdc` has its
pins, from Digilent's master XDC. `nexys4ddr_synth.xdc` keeps two of
nice_cpu's memories in block RAM (see [Block RAM](#block-ram)). The
console is the board's USB-UART, the screen is on its VGA connector, and
LED0 is on while the core runs, or while the program sets it. A USB
keyboard in the USB HID port types into the console too: the board's
PIC24 turns it into PS/2, which
`src/kbd_ps2.vhd` receives and `src/kbd_ps2_ascii.vhd` turns into ASCII,
in a US layout, or a Danish one while switch 15 is up.
`src/kbd_ps2.vhd` also sends the keyboard its CAPS LOCK and Num Lock
LEDs, so the PS/2 pins are open drain, as the I2C pins are. The sound
has the synthesizer alone, mono, on the board's audio jack, through the
1-bit modulator of `src/snd/snd_pdm.vhd`; the pin is open drain, as
Digilent's manual asks, and its amplifier is on. The board's
16 LEDs, two RGB LEDs, seven-segment display, five buttons, and 16 switches
are registers in `0xFFFFFF90`–`96` (see
[SYSTEM.md](../doc/SYSTEM.md#the-nexys4ddrs-devices)). `src/seg7.vhd` scans the
display, and `src/rgb_pwm.vhd` dims the RGB LEDs with 16 levels; both drive
registered outputs in the IOBs. The CPU RESET button resets the system. The
board differs from the MEGA65 in three ways:

- Its FPGA has 135 block RAMs of 36 Kbit, where the MEGA65's has 365. So
  the RAM is 64K words, half the MEGA65's, and the ROM takes no writes
  (`G_ROM_WRITE`); the two take 96 of them. The screen is 8K words, not
  32K, so that it and its copy in `text.vhd` take 16, not 64. With the fonts, the debugger's overlay, and the
  smaller memories of the table of [Block RAM](#block-ram), that is 134
  of 135 with the ROM. 8K words are still more than three screens of 80×32 for
  scrolling.
- Its FPGA is speed grade -1, where the MEGA65's is -2, so the system clock
  is 90 MHz, not 100 MHz; at 100 MHz the pipelined core misses timing by a
  few tenths of a nanosecond or less, as placement varies. The UART runs
  at 230400 baud after reset, as on the MEGA65.
- Its VGA output has 4 bits per color, from resistors, and there is no
  HDMI. The screen's colors have 4 bits per color, so they show
  as on the MEGA65.

## The Ethernet PHYs

Every board has an Ethernet PHY on RMII, which the Ethernet station
(`src/eth/eth.vhd`, [SYSTEM.md](../doc/SYSTEM.md#the-ethernet-station))
drives:

| Board | PHY | Pins |
|---|---|---|
| MEGA65 R3 and R6 | Microchip KSZ8081RNDCA (U4) | `mega65/mega65.xdc`, the same on both |
| Nexys4DDR | SMSC LAN8720A | `nexys4ddr/nexys4ddr.xdc` |

The FPGA gives the PHY its 50 MHz reference clock, from the MMCM of
`common/clk_rst.vhd` through an ODDR, 2.5 ns early (see
[Timing](#timing)). The PHY's reset, active low, is a register in the IOB,
and holds the PHY as long as the system is held in reset: at least 10 ms
after the clock starts, more than either PHY needs. The PHY then runs
with its reset defaults and negotiates the link on its own. MDC and MDIO
are not connected, as no PHY register is read or written, and neither
is the PHY's interrupt, nor the MEGA65's ETH_LED2. RXD, CRS_DV, and RXER go to
`src/eth/rmii_rx.vhd`, and `src/eth/rmii_tx.vhd` drives TXD and TX_EN;
all are registered in the IOBs. The station works only at 100 Mbit/s.

## Third-party files

`r3/max10.vhd` drives the link to the MAX10. It is copied unchanged from
[MandelbrotMEGA65](https://github.com/MJoergen/MandelbrotMEGA65)
(`src/max10/max10.vhd`, commit a3fafd4), which took it from the
[MEGA65 core](https://github.com/MEGA65/mega65-core) by Paul
Gardner-Stephen, via C64MEGA65. It is GPL v3, unlike the rest of this
repository.

`mega65/hdmi/` is the HDMI output of MandelbrotMEGA65 (`src/hdmi/`, commit
a3fafd4), copied unchanged: the Tyto Project by Adam Barnes, via C64MEGA65,
LGPL v3. `mega65/mega65.vhd` drives it, the video DAC, and the clocks as
MandelbrotMEGA65's `mega65.vhd` does.

The other third-party files are `src/uart_serdes.vhd`, from
[cmod-s7](https://github.com/MJoergen/cmod-s7), MIT, with fixes to its
receiver and break detection; `src/video/pix.vhd`, the pixel coordinates,
and `src/video/video_pkg.vhd`, the video modes, from MandelbrotMEGA65,
MIT; and `src/video/font_pkg.vhd`, the
[Spleen](https://github.com/fcambus/spleen) 16×32 font, BSD 2-Clause
(`font/LICENSE.spleen`), with blocks and arrows, which
`font/gen_font_pkg.py` makes from niceemu's font.

## Build times and size

The pipelined builds are those of the release V2.0, of 2026-11-11, each
with that release's ROM, the monitor and the demo, and with
`FLOW=timing`, as `make release` builds them; the multi-cycle ones are
older. The history of
these numbers, and what the builds before taught, is in
[HISTORY.md](HISTORY.md).

A build takes ten to fifteen minutes on an Intel Core i9-10850K (10
cores, 20 threads) with Vivado 2025.1. Before issue #107 built the
MEGA65's RAM without cascaded block RAMs, the R6 with `FLOW=timing` took
up to an hour, most of it in routing. These are the times, in minutes
and seconds, of builds run one at a time; the multi-cycle ones are with
the default flow, on a machine busy with other work:

| Build | Synthesis | Placement | Routing | Bitstream | Total |
|---|---|---|---|---|---|
| R6, pipelined | 3:38 | 3:27 | 3:13 | 0:38 | 11:21 |
| R6, `NICE=multi` | 4:46 | 2:07 | 2:49 | 0:54 | 11:41 |
| R3, pipelined | 4:01 | 1:33 | 2:08 | 0:39 | 8:49 |
| Nexys4DDR, pipelined | 2:45 | 3:05 | 6:04 | 0:49 | 13:22 |
| Nexys4DDR, `NICE=multi` | 3:25 | 2:03 | 1:59 | 0:46 | 8:50 |

Placement includes `phys_opt_design` before routing, and routing the
one after it. The total is that of `make`, with the steps of Vivado
between them.

### Utilization

The utilization is from `build/utilization.rpt`, and the split by module
from `report_utilization -hierarchical` on `build/top.dcp`, in LUTs and
flip-flops:

| Part of the design | R6, pipelined | R6, multi | Nexys4DDR, pipelined | Nexys4DDR, multi |
|---|---|---|---|---|
| The core (`nice_core`) | 8070 / 3493 | 4881 / 1203 | 8056 / 3318 | 4970 / 1047 |
| The debug link (`debug_link`) | 2057 / 1353 | 2623 / 1285 | 2016 / 1358 | 2644 / 1285 |
| The devices (`devices.vhd`): the math unit, the FPU, the counters, the fetch statistics, the SD card controller, the network station's registers, and the port for Ethernet frames | 14803 / 6350 | 4269 / 2857 | 16086 / 6402 | 6669 / 3005 |
| Of which the FPU (nice_cpu's `fpu.vhd`) | 11001 / 2901 | – | 9739 / 2823 | – |
| The Ethernet station (`eth/eth.vhd`) | 2782 / 2732 | 2763 / 2732 | 2787 / 2732 | 3248 / 2865 |
| Of which the TCP server (`eth/eth_tcp.vhd`) | 1903 / 1897 | 1902 / 1897 | 1907 / 1897 | 1633 / 1920 |
| The on-board debugger (`dbg/dbg.vhd`) | 3054 / 2860 | 3026 / 2838 | 3178 / 2950 | 3282 / 2959 |
| The text display (`text.vhd`) | 145 / 206 | 139 / 202 | 127 / 178 | 142 / 178 |
| The keyboard | 728 / 600 | 720 / 592 | 356 / 181 | 235 / 89 |
| The HDMI output | 601 / 1207 | 600 / 1207 | – | – |
| The rest: the UART, the memory's buses, the board's and the screen's registers, and glue | 1110 / 819 | 746 / 530 | 1027 / 886 | 629 / 631 |
| Total | 33350 / 19620 | 19767 / 13446 | 33633 / 18005 | 21819 / 12059 |
| Total, of the FPGA | 24.9 % / 7.3 % | 14.8 % / 5.0 % | 53.0 % / 14.2 % | 34.4 % / 9.5 % |

The pipelined columns are the builds of 2026-11-26, with nice_cpu V3.0
and `FLOW=timing`, which have no interrupts and no timer; the
multi-cycle columns are older and have no FPU. The FPU takes 8 DSPs
since nice_cpu V3.3, where it took 5 in these builds,
and its functions' constants and microcode take block RAM on the MEGA65
and LUTs on the Nexys4DDR (see [Block RAM](#block-ram)). The
watchpoints take about 900 to 1000 LUTs of the core. The R3's pipelined build of the same day takes 33393 LUTs
and 19750 flip-flops, 25.0 % and 7.4 % of the FPGA.

The pipelined core is 6.0 % of the LUTs of the R6's FPGA, and 12.7 % of
the Nexys4DDR's. The multi-cycle core has about three fifths of its LUTs,
3.6 % and 7.8 %, and a third of its flip-flops. The Nexys4DDR's
multi-cycle column is from before issue #103 put five memories into
block RAM (see [Block RAM](#block-ram)), so its devices still have about
2400 LUTs of those memories. Vivado optimizes
across the boundaries of the modules, so the rows move from build to
build more than the logic does; the totals are what count.

The FPU, the math unit, the sound, the settings page of the debugger
(`dbg/dbg_set.vhd`), and the sprites (issue #281) have the 20 DSPs of the
MEGA65's design: 8, 4, 5, 2, and 1. Of the sound's 5, the synthesizer
has 1, and the mixer's interpolation 4, which the Nexys4DDR lacks, as
it lacks the sprites, so its design has 15. The pipelined core uses no block RAM, and
the multi-cycle core one RAMB18, which Vivado infers for `src2_count`,
the register of the shift count.

### Timing

These are the worst setup and hold slacks, in ns:

| Build | Clock | Setup | Hold |
|---|---|---|---|
| R6, pipelined | 100 MHz | 0.110 | 0.036 |
| R6, `NICE=multi` | 100 MHz | −0.913 | 0.036 |
| R3, pipelined | 100 MHz | 0.153 | 0.036 |
| Nexys4DDR, pipelined | 90 MHz | 0.134 | 0.033 |
| Nexys4DDR, `NICE=multi` | 90 MHz | 0.186 | 0.019 |

The R6's two builds and the pipelined ones of the R3 and the Nexys4DDR
are those of 2027-01-02, with nice_cpu V4.2, the palettes of the rows
(issue #280), the sprites of any size (issue #281), and the joysticks
(issue #277), the Nexys4DDR's with the placement `ExtraTimingOpt`. All have
`FLOW=timing`, the ROM at the first words alone, whose decode
compares all the bits of the address above it (issue #210), and the
XADC as the source of noise (issue #230). Neither is in the worst
paths. The Nexys4DDR's multi-cycle build is older
and has no FPU. The R6's multi-cycle build misses 100 MHz, at 77
endpoints, all inside the core: 39 in the registers of its watchpoints,
with the worst path from the instruction word to `wch_pc`, and 38 in the
shift count and the register file, by at most 0.304 ns. Its paths into
and out of the core meet the clock. With `FLOW=timing`, the pipelined core meets its
clock on every board, by less than a fifth of a
nanosecond. In the default flow, the R6 misses by about 0.15 ns
inside the core, in the check of a store into fetched code (issue #107).
The Nexys4DDR met 90 MHz there by 0.039 ns without a ROM, at the bump to
nice_cpu V4.0, and missed it by 0.368 ns at the bump to V4.1
([verified.json](../verified.json)) and in other builds
([HISTORY.md](HISTORY.md)).

In the builds of 2026-12-17, the R6's worst path was into the core, from the SD card's buffer into
WRITE's register file. With nice_cpu V3.5 it was out of the core, from
FETCH's address to the enable of a block RAM of the RAM, with
0.031 ns. Before issue #107, the RAM's
cascaded block RAMs made the read data of the RAM into WRITE's register
file the worst path of the R6. The R3's worst path was in `r3/max10.vhd`,
from the MAX10's inputs to the reset button, and its paths into the core
had 0.141 ns, from the RAM into WRITE's register file, and those out of
it 0.266 ns. The Nexys4DDR's worst path is into the core, from the SD
card's buffer into WRITE's register file, as it was with nice_cpu V3.5.
With V4.0 it was inside the core, from FETCH's address to its count of
the fetches in flight, with 0.016 ns. A write to BASIC's part of the ROM, which only
the MEGA65 has, is far from the limit: the paths to the ROM's write
enables and to its lock have at least 2.098 ns on the R6 and 2.306 ns on
the R3, with the part's start a comparison of the address with
`G_ROM_BASIC`. With the watchpoints and the clock, the R6 missed by
0.404 ns while `devices.vhd` picked its read data with a chain of
multiplexers; it picks it with one AND-OR now, as `nicemon.vhd` does.
The FPU's own paths, within it, into it, and out of it, keep at least
0.571 ns on the R3 and 0.608 ns on the R6. Before that, the R6 without
the watchpoints missed by 0.112 ns, and without the clock met by 0.031
ns, so the clock's word in that chain cost more than the watchpoints.
`verified.json` records the build of the latest release's bump, and the
badge shows it.

Every build writes the five worst paths into the TCP server, within it,
and out of it to `build/tcp_paths.rpt`. Their worst slack is 1.408 ns on
the R6, 1.672 ns on the R3, and 0.888 ns on the Nexys4DDR, in the
builds of the table above.

The PHY's RXD and CRS_DV are timed against the clock on its pin, with the
output delays of the PHYs' data sheets and 1 ns for the traces. The pin's
clock is 2.5 ns early (`common/clk_rst.vhd`); without that, the
Nexys4DDR misses the setup by 0.07 ns. With it, the inputs have 3.5 ns of
setup and 6.5 ns of hold slack on the MEGA65, and 2.2 ns and 1.4 ns on
the Nexys4DDR. TXD and TX_EN are timed against it too, with the setup and
hold times of the PHYs' data sheets; they have 9.7 ns of setup and 1.0 ns
of hold slack on the R6, and 11.1 ns and 0.4 ns on the Nexys4DDR.

### Block RAM

The block RAMs, of 36 Kbit, are these:

| Memory | MEGA65 | Nexys4DDR |
|---|---|---|
| The RAM (`i_ram`), 128K words on the MEGA65 and 64K on the Nexys4DDR | 128 | 64 |
| The ROM (`i_rom`), 64K words on the MEGA65 and 32K on the Nexys4DDR, with a ROM only | 64 | 32 |
| The screen (`i_scr` in `mem.vhd`), 32K or 8K words | 32 | 8 |
| Its copy in `text.vhd` (`scr_ram.vhd`) | 32 | 8 |
| The fonts in `text.vhd` (`font.vhd`): the font RAM, 8K words of 16 bits, and the character ROM, one dual-port ROM | 8 | 8 |
| The debugger's overlay in `text.vhd` (`scr_ram.vhd`), 4K words | 4 | 4 |
| The palette of the bitmap mode in `text.vhd` (`vid_ram.vhd` in `vid_mem.vhd`), 256 words of 24 bits, on the MEGA65 alone (issue #189) | 1 | 0 |
| The last 8192 words of a picture of the high-resolution mode in `vid_mem.vhd`, on the MEGA65 alone (issue #255) | 8 | 0 |
| The palettes of its rows (issue #280), 512 words of 4 bits, one RAMB18 | 0.5 | 0 |
| The sprites' memories beside it, on the MEGA65 alone (issue #190): the positions, 128 words, one block RAM, the control words, 128 of 28 bits (issue #281), one block RAM, the palettes, 2K words of 24 bits, one block RAM and a RAMB18, their copy of the bitmap mode's palette, 256 words of 24 bits, one RAMB18 (issue #233), and the bitmaps, 16K words, 16 block RAMs | 20 | 0 |
| The sprites' two line buffers (`sprite.vhd`), in four memories of 512 entries of 12 bits, one RAMB18 each | 2 | 0 |
| The reciprocals of the sprites' widths in `sprite.vhd` (issue #281), one RAMB18 | 0.5 | 0 |
| The UART's input FIFO (`rx_fifo.vhd`), one RAMB18 | 0.5 | 0.5 |
| The FIFO of received Ethernet frames (`eth/eth_ram.vhd`), 2K bytes, one RAMB18 | 0.5 | 0.5 |
| The FIFO of Ethernet frames to send (`eth/eth_ram.vhd`), 2K bytes, one RAMB18 | 0.5 | 0.5 |
| The copy of a ping in `eth/eth_icmp.vhd`, 2K bytes, one RAMB18 | 0.5 | 0.5 |
| The TCP server's buffers of received and sent bytes (`eth/eth_ram.vhd` in `eth/eth_tcp_buf.vhd`), 2K bytes each, one RAMB18 each | 1 | 1 |
| The station's buffer of a frame for the port for Ethernet frames (`eth/eth_frames.vhd`), 512 words, one RAMB18 | 0.5 | 0.5 |
| The port for Ethernet frames (nice_cpu's `eth_regs.vhd`): the queue of frames received, 2K words, and the send buffer, 512 words | 3 | 3 |
| The SD card controller's buffer (nice_cpu's `sd_regs.vhd`), four RAMB18 | 2 | 2 |
| The debugger's page (`mem_ram` in `dbg/dbg.vhd`), 256 words, one RAMB18 | 0.5 | 0.5 |
| The FPU's functions (nice_cpu's `fpu.vhd`): the table of their constants, 256 words of 64 bits, and the steps of their microcode, which Vivado puts into four block RAMs and a RAMB18 on the MEGA65 and into LUTs on the Nexys4DDR | 5.5 | 1 |
| The sound's synthesizer (nice_cpu's `opm.vhd`): its ROMs of the sine, the exponential, and the phase steps, three RAMB18 on the MEGA65 and LUTs on the Nexys4DDR (issue #176) | 1.5 | 0 |
| The sound's sample player (nice_cpu's `pcm.vhd`): its FIFO of 4096 samples of 32 bits, on the MEGA65 alone | 4 | 0 |
| Total without the ROM, pipelined | 256 of 365 | 102 of 135 |
| Total with the ROM, pipelined | 320 | 134 |

The copy of the screen keeps all 32 bits, as the display reads the
character and both 12-bit colors, so it takes as many block RAMs as the
screen. The multi-cycle core adds half of one more, its RAMB18, on the
MEGA65. The table of `kbd_ps2_ascii.vhd` is in LUTs, 58 of them, though
Vivado's preliminary report of ROMs shows it in block RAM.

On the Nexys4DDR, Vivado makes distributed RAM of a memory that has no
`ram_style` or `rom_style` attribute, though block RAMs are free: it did
with the screen of `mem.vhd`, its font, and the UART's FIFO (issue #70),
and with the five memories of the four rows before the FPU's above, about 2500 LUTs, of which the port's queue of frames alone took 352 RAM64M (issue
#103). The local memories have the attribute. The two in nice_cpu's
`eth_regs.vhd` and `sd_regs.vhd` get `RAM_STYLE` from
`nexys4ddr/nexys4ddr_synth.xdc`, which only synthesis reads, as its
cells' names change in synthesis. That left 2 of the 135 free, of
which the FPU's table of constants has taken one since, and gained
the Nexys4DDR 0.009 ns of setup slack; its worst path into the core
then started at the SD card controller's buffer, with 0.176 ns to spare.
