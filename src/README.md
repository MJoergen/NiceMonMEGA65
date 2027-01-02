# The system

![The system](system.png)

[system.png](system.png) is drawn by [system.tex](system.tex), and
`make diagrams` in the top directory renders it. Edit the LaTeX, not the
PNG.

Every board instantiates `system` ([system.vhd](system.vhd)). The board
level, in [synth/](../synth/README.md), gives it its clocks, its resets,
and its pins, and drives the keyboard. `system` holds four parts:
`nicemon` ([nicemon.vhd](nicemon.vhd)), which is the computer, the
Ethernet station, the on-board debugger, and the text display. The
header of `nicemon.vhd` is the address map, and
[doc/SYSTEM.md](../doc/SYSTEM.md) describes it for users.

## The parts

- **CORE** runs the program. [nice_core.vhd](nice_core.vhd) wraps the
  nice_cpu core that `NICE=pipeline` or `NICE=multi` picks, with an
  architecture from [core/](core/). It reads instructions on a bus of
  its own, two words at a time, and everything else on the data bus.
- **MEMORY** ([mem.vhd](mem.vhd)) holds the RAM, the ROM that the core
  boots from, and the screen. It has two ports: one for the instruction
  bus and one for the data bus, which has the byte windows of [nice_cpu's
  DEVICES.md §9](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#9-byte-windows), with byte enables on the RAM.
  `nicemon` itself answers two blocks beside it: the SD card's buffer
  at `0xFFFB0000`, and the keys held down at `0xFFFC0000` and the
  joysticks at `0xFFFC0010`, those of the board ORed with those that the
  link holds.
- **DEVICES** ([devices.vhd](devices.vhd)) are nice_cpu's: the math unit, the performance counters, the clock of the time of
  day, the fetch statistics, the floating-point unit (FPU), the word of
  random numbers, fed by the board's source of noise, the sound,
  an FM synthesizer and a sample player, whose sum
  ([snd/snd_mix.vhd](snd/snd_mix.vhd)) goes to the board's audio
  outputs, the SD card
  controller ([sd/sd.vhd](sd/sd.vhd)), whose pins go to the board's
  slots, the network station's registers, which hold the Ethernet
  station's addresses and its counts of frames, and the port for
  Ethernet frames, whose frames the station receives and sends. The
  controller has the pins, which the diagram does not show.
- **SCREEN REGS** ([scr_regs.vhd](scr_regs.vhd)) hold the cursor, the
  display offset, the font base, and the mode word.
- **BOARD REGS** ([board_io.vhd](board_io.vhd)) are the Nexys4DDR's
  LEDs, display, buttons, and switches, and, on every board, the size of
  the RAM, the UART's baud rate, and the I2C
  master ([i2c.vhd](i2c.vhd)),
  which reaches the MEGA65's real-time clock or the Nexys4DDR's
  temperature sensor.
- **INPUT FIFO** ([rx_fifo.vhd](rx_fifo.vhd)) holds the console bytes
  that wait for the core: those from the host, which come through the
  link, and those from the keyboard.
- **DEBUG LINK** is nice_cpu's `debug_link`
  ([DEBUG.md](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEBUG.md)).
  A host on the other end reads and writes the memory and the
  registers, loads and starts a program, and pauses and steps the core,
  which also stops at breakpoints. The link also carries the console in
  both directions.
- **UART** ([uart_serdes.vhd](uart_serdes.vhd)) is the link's serial
  line.
- **ETHERNET STATION** ([eth/](eth/README.md)) answers ARP and pings,
  and carries the link over TCP. While a host is connected there, the
  link uses it instead of the UART.
- **DEBUGGER** ([dbg/dbg.vhd](dbg/dbg.vhd),
  [doc/DEBUGGER.md](../doc/DEBUGGER.md)) draws a strip over the bottom
  or the top of the program's screen, in the text display's overlay. The board's toggle
  key shows it, and then the keyboard's bytes go to the debugger
  instead of the input FIFO, and the debugger reads the core through
  the debug link's side port, by its adapter,
  [dbg/dbg_host.vhd](dbg/dbg_host.vhd), beside the UART and the
  Ethernet station, which keep the line. The strip shows the core's
  state and registers, and the instruction at the PC, decoded by
  [dbg/dbg_decode.vhd](dbg/dbg_decode.vhd), and the function keys run
  the core. A page over the program's screen shows and writes the
  memory and sets breakpoints, and another shows and sets the link's
  settings, the IP and MAC addresses and the UART's baud rate, as text
  that [dbg/dbg_set.vhd](dbg/dbg_set.vhd) writes and parses.
- **TEXT DISPLAY** ([video/text.vhd](video/text.vhd)) keeps its own copy
  of the screen, from the writes to it, and shows it with the cursor and
  the overlay on VGA or HDMI. It holds the fonts
  ([video/font.vhd](video/font.vhd)), the font RAM and the character
  ROM, which the data bus reads and writes at `0xFFFE0000`–`3FFF`, and
  draws the screen from the one that the font base selects. On the
  MEGA65 it also holds the block for video at `0xFFFD0000`–`7FFF`
  ([video/vid_mem.vhd](video/vid_mem.vhd)), the palette of the bitmap
  mode and the high-resolution mode, the sprites' memories, and the last
  8192 words of a picture of the high-resolution mode, at
  `0xFFFF8000`–`9FFF`, and draws the sprites over the screen
  ([video/sprite.vhd](video/sprite.vhd)), a row at a time into line
  buffers. It toggles a signal at each vertical blank, which the frame
  counter at `0xFFFFFF10` counts.

## The data bus

The core and the link share the data bus, which is logic in
`nicemon.vhd`, not an entity. While the core runs, the bus is the
core's, and the link reaches only its own registers. While the core is
held, halted, or paused, the bus is the link's.

## The clocks

Most of the system runs on the system clock, 100 MHz on the MEGA65 and
90 MHz on the Nexys4DDR. The text display runs on the pixel clock, and
the Ethernet station's receiver and transmitter on the PHY's 50 MHz
clock. The frames, the screen, the overlay, the fonts, and the block
for video cross between the clocks in dual-clock memories, and the few registers,
and the toggle of the vertical blank, through synchronizers.

## On the board level

Some files here are used by the board level, not by `system`: the
keyboards ([kbd_m65.vhd](kbd_m65.vhd) and
[kbd_m65_ascii.vhd](kbd_m65_ascii.vhd) for the MEGA65, and
[kbd_ps2.vhd](kbd_ps2.vhd) and [kbd_ps2_ascii.vhd](kbd_ps2_ascii.vhd)
for the Nexys4DDR, with the debugger's toggle key in
[kbd_m65_toggle.vhd](kbd_m65_toggle.vhd) and
[kbd_ps2_toggle.vhd](kbd_ps2_toggle.vhd), and the keys held down, as
nice_cpu's bitmap of USB HID IDs, in [kbd_m65_keys.vhd](kbd_m65_keys.vhd)
and [kbd_ps2_keys.vhd](kbd_ps2_keys.vhd)), and the Nexys4DDR's display
and RGB LED drivers ([seg7.vhd](seg7.vhd) and
[rgb_pwm.vhd](rgb_pwm.vhd)).
