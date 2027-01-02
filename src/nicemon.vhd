-- The NiceMon system: the NICE core, its memory and I/O, and the debug link
-- of nice_cpu/doc/DEBUG.md on the UART. It is the same for every board. The
-- board's top level gives it a clock, a reset, the UART pins, and optionally
-- a keyboard: a stream of bytes that is input like the UART's.
--
-- Words used here (doc/DEBUG_LINK.md has them in full; DEBUG.md, ISA.md,
-- MICROARCH.md, and DEVICES.md are nice_cpu's, in
-- nice_cpu/doc/):
--   link    nice_cpu's debug link, a second bus master that a host drives
--           with packets on the UART
--   held    bit 0 of the link's control register is 1: the core is in reset
--   start   bit 0 goes from 1 to 0: the devices reset, and the core runs
--   hidden  bit 3 is 1: the ROM is out of the way, and the RAM is at 0
--   paused  bit 4 is 1: the core stops between instructions
--   notice  a packet the link sends on its own: b10 at reset, h at a halt,
--           p at a pause, x at a breakpoint, w at a watchpoint, and o for
--           a lost input byte
--
-- THEORY OF OPERATION
-- The core (src/nice_core.vhd, wrapping one of nice_cpu's cores) has an
-- instruction bus and a data bus, both pipelined Wishbone. The instruction
-- bus is 64 bits wide: it reads an aligned pair of words from port A of the
-- memory (src/mem.vhd), the word at the lower address in bits 31..0. The
-- data bus shares port B of the memory and the I/O registers with the debug
-- link (nice_cpu/hdl/src/debug_link.vhd), a second Wishbone master. The link
-- shares the UART with the console: through it a host reads and writes the
-- memory, loads and starts a program, and learns when it halts. While
-- net_on_i is '1', the link's byte streams are those of the net_* ports
-- instead, a connection over TCP (eth/eth_tcp.vhd), and the UART's bytes
-- are dropped, and none is sent on it. The bytes to the link, the breaks,
-- and the renewals of the line's input go through a register stage after
-- that choice (p_lnk_rx), for the timing: it holds a byte, a break waits
-- behind the byte before it, a renewal waits behind the break before it,
-- and no byte is taken while either waits, so that the order stays and a
-- byte that waits when net_on_i changes still reaches the link. A
-- console byte that finds the core's input FIFO full waits in the link
-- for up to G_LINK_WAIT_US, 50 ms, while net_on_i is '1', as TCP holds
-- the host back, and is lost at once from the UART; if net_on_i falls
-- during the wait, the byte is lost with `o` at once, on the UART. The
-- on-board debugger (dbg/dbg.vhd, doc/DEBUGGER.md) is the link's client
-- in the system (DEBUG.md §3): the dbg_* ports are the link's side port,
-- a word at a time, beside the host's line, which keeps its answers, its
-- notices, and the console, and gets the notices of a stop that the
-- debugger caused.
--
-- Address map, as in the emulator (nice_cpu/emulator/README.md), and the
-- same for the link and the core's data bus apart from the link's own
-- registers at the end:
--   0x00000000-0xFFFFFFFF  Memory (src/mem.vhd), where no register below
--                          is. It has 2^G_RAM_ADDR_BITS words and repeats
--                          through the address space, so the runtime's
--                          stack below 0xFFFFFF00 lands in the top of the
--                          memory, and so do the words of 0xFFFFFF00-FF
--                          that are not registers.
--   0x00000000-0x0000FFFF  The ROM, 2^G_ROM_ADDR_BITS words from G_ROM_FILE
--                          (src/rom.vhd), which the core boots from, as
--                          QNICE-FPGA's monitor is at 0x0000-0x7FFF: 64K
--                          words on the MEGA65, and 32K, to 0x7FFF, on
--                          the Nexys4DDR. The image ends at 0x7FFF.
--                          It is in front of the RAM here alone, and does
--                          not repeat with it, so the RAM under it is at
--                          0x00010000 and 0x00040000 with a RAM of 2^16
--                          words, and at 0x00020000 and 0x00040000 with
--                          one of 2^17 (issue #210). 0x00040000 is where a
--                          program is (issue #238), so a write to the ROM
--                          writes the RAM under it, the program's, which a
--                          read sees there, or here once the ROM is hidden.
--                          A write to its lower part, the monitor's, below
--                          G_ROM_BASIC, 0x2800, does not reach the ROM;
--                          one by the core closes the lock of the upper
--                          part, BASIC's, until the FPGA is configured
--                          again. A write to BASIC's part also goes
--                          to the ROM when it is the link's, or the core's
--                          while the lock is open
--                          (issue #153); with G_ROM_WRITE false, as on the
--                          Nexys4DDR, none does. Bit 3 of the link's
--                          control register hides it, so that the RAM is at
--                          0 as in the emulator. A build without
--                          G_ROM_FILE has no ROM.
--   0x10000000-0x5FFFFFFF  The byte windows of DEVICES.md §9 (src/mem.vhd),
--                          for the data bus and the link: an address A
--                          reaches word (A >> 2) AND 0x03FFFFFF, the
--                          word, a byte, or a halfword of it, zero- or
--                          sign-extended, by the top four bits, 1 to 5.
--                          That word is in the RAM, or in the ROM while it
--                          is shown. A fetch there reads the RAM that the
--                          address aliases. A read through
--                          windows 2 to 5 takes a cycle more than one of
--                          the memory, as one of the fonts does.
--   0xFFFB0000-0xFFFB00FF  The block for storage of DEVICES.md §5, with
--                          G_SD_SLOTS > 0 (issue #215): the 128 words of
--                          the SD card's buffer at 0xFFFB0000-7F, which
--                          the controller below has. The other words read
--                          0, and a write to them is dropped. With
--                          G_SD_SLOTS = 0 the words are memory.
--   0xFFFC0000-0xFFFC00FF  The block for input of DEVICES.md §14 (issue
--                          #191): the keys held down at 0xFFFC0000-07,
--                          kbd_keys_i, bit n mod 32 of word n / 32 for the
--                          key with the HID ID n, and the signature
--                          0x4B455953, "KEYS", at 0xFFFC0008. The other
--                          words read 0. The link's write to 0xFFFC0000-07
--                          sets the 32 keys of the word that the host
--                          holds, which every read returns ORed with the
--                          keyboard's (issue #216). Joysticks 1 and 2,
--                          joy_i, are at 0xFFFC0010 and 11 (issue #277),
--                          bit 0 up, 1 down, 2 left, 3 right, and 4 fire,
--                          and their signature 0x4A4F5953, "JOYS", at
--                          0xFFFC0012. The link's write to a joystick's
--                          word sets the switches that the host holds, as
--                          for the keys. Only rst_i releases the host's.
--                          Every other write is dropped. An
--                          instruction fetch in the block reads the
--                          memory that the address aliases.
--   0xFFFD0000-0xFFFD7FFF  With G_BITMAP, the block for video of DEVICES.md
--                          §1.12 and §13, whose memories are the display's
--                          (vid_*_o, in src/video/vid_mem.vhd): the palette
--                          of the bitmap mode at 0xFFFD2000-20FF (issue
--                          #189), and with G_SPRITES the sprites' positions
--                          and control words at 0xFFFD0000-00FF, palettes
--                          at 0xFFFD1000-17FF, and bitmaps at
--                          0xFFFD4000-7FFF (#190), and with G_HIRES the
--                          palettes of the rows of the high-resolution
--                          mode at 0xFFFD3000-31FF (#280). Each word keeps the bits
--                          of DEVICES.md and reads them back; the reserved
--                          words read 0 and take no write. A read takes a
--                          cycle more than one of the memory, as one of the
--                          fonts does. The block is 0 at power-up and after
--                          the clear, and a start keeps it. An instruction
--                          fetch in the block reads the memory that the
--                          address aliases. Without G_BITMAP, as on the
--                          Nexys4DDR, the block is memory.
--   0xFFFE0000-0xFFFE1FFF  The font RAM of DEVICES.md §1.8: the word at
--                          0xFFFE0000 + 32 * c + r is row r of the glyph
--                          of code c, the top row first, in bits 15..0 with
--                          the leftmost pixel in bit 15. Bits 31..16 read
--                          0. The memory is the display's (fnt_*_o, in
--                          src/video/font.vhd), and a read of it takes a
--                          cycle more than one of the memory. It is 0 at power-up and after the
--                          clear, and a start keeps it.
--   0xFFFE2000-0xFFFE3FFF  The character ROM, Spleen in the same layout.
--                          A write to it is dropped. The font base, 86
--                          below, selects the font that the display shows.
--                          An instruction fetch in 0xFFFE0000-3FFF reads
--                          the RAM that the address aliases, not a font
--                          (DEVICES.md §8).
--   0xFFFF0000-0xFFFF7FFF  The screen: 2^G_SCR_ADDR_BITS words of memory of
--                          their own, so that the emulator's 80x32 screen,
--                          the first 2560, does not land on word 0. The rest
--                          is for scrolling, through the display offset
--                          below. Every write to it is also given out on
--                          scr_*_o, for a display that keeps a copy
--                          (src/video/text.vhd).
--   0xFFFF8000-0xFFFF9FFF  With G_HIRES, the last 8192 words of the picture
--                          of the high-resolution mode (DEVICES.md §1.13,
--                          issue #255), whose first 32768 are the screen.
--                          They are memory of all 32 bits in every mode, in
--                          the display's block for video (vid_*_o, with
--                          bit 15 of vid_addr_o at '1'), so a read takes a
--                          cycle more than one of the RAM. They are 0 at
--                          power-up and after the clear, and a start keeps
--                          them. An instruction fetch there reads the RAM
--                          that the address aliases. Without G_HIRES, as on
--                          the Nexys4DDR, they are RAM, as the words after
--                          them.
--   0xFFFFA000-0xFFFFFEFF  RAM, between the picture and the I/O page: with
--                          a screen of 2^15 words, G_HIRES, and a RAM of
--                          2^17, as on the MEGA65, the RAM words
--                          0x1A000-0x1FEFF. Without G_HIRES they start
--                          after the screen, at 0xFFFF8000. A smaller
--                          screen leaves more of them: with 2^13 words
--                          and a RAM of 2^16, as on the Nexys4DDR, they
--                          start at 0xFFFF2000, and the first of them, to
--                          0xFFFF7FFF, are the RAM under the ROM. The
--                          runtime's stack starts at 0xFFFFFF00 and grows
--                          down into them, and so does the stack of a
--                          program in the ROM.
--   0xFFFFFF00             The console of DEVICES.md §1. A write sends bits
--                          7..0 to the UART. It waits while the previous
--                          byte is still waiting to be sent. A read by the
--                          core takes the oldest byte received from the UART
--                          or the keyboard, and returns it in bits 7..0 with
--                          bit 8 set, or 0 when no byte has arrived. The
--                          core's input waits in a FIFO of 2^G_RX_FIFO_BITS
--                          bytes, in block RAM, and a UART byte that arrives
--                          when it is full is lost, and the link sends `o`.
--                          A break on the UART, a frame of ten 0 bits, or a
--                          host's half-close over TCP, ends the line's
--                          input until the next start, or until a host
--                          connects over TCP (DEBUG.md §7): the host's
--                          bytes after the break are dropped, and once the
--                          FIFO is empty a read returns 0x200 (bit 9). The
--                          keyboard's bytes still go into the FIFO, and a
--                          read returns them (DEVICES.md §8). A read by the
--                          link returns 0 and takes nothing, and a write by
--                          the link is dropped.
--   0xFFFFFF01             The read counter of the emulator: a read by the
--                          core returns the number of its reads since the
--                          last write, and a write sets that number. A read
--                          by the link returns 0 and does not count, and a
--                          write by the link is dropped. It is 0 after
--                          reset, and a start keeps it (DEVICES.md §1).
--   0xFFFFFF08-0xFFFFFF0F  With G_SOUND > 0, the sound of DEVICES.md §12
--                          (nice_cpu/hdl/src/opm.vhd and pcm.vhd, in
--                          src/devices.vhd): the synthesizer at 08-09,
--                          and with G_SOUND = 2 the sample player at
--                          0A-0C, whose words read 0 with G_SOUND = 1.
--                          0D-0F, which DEVICES.md reserves for the
--                          sound, read 0, and a write to them is
--                          dropped. A
--                          write to a full FIFO stalls the core and the
--                          link until a sample makes room. The samples,
--                          held, or with G_SOUND_INTERP interpolated, and
--                          mixed, are snd_left_o and snd_right_o. Without the sound, the words are
--                          memory, as with niceemu's --no-sound.
--   0xFFFFFF10             The frame counter of DEVICES.md §1.11 (issue
--                          #189): the number of toggles of frame_i, which
--                          the display toggles at the start of each
--                          vertical blank (src/video/text.vhd), 60 times a
--                          second, also while the core is held, paused, or
--                          halted. Read only: a write is dropped. Only
--                          reset clears it; without a display it stays 0.
--   0xFFFFFF20-0xFFFFFF7F  The devices of nice_cpu (src/devices.vhd):
--   0xFFFFFF20-0xFFFFFF3F  The math unit of DEVICES.md §2
--                          (nice_cpu/hdl/src/mpu.vhd).
--   0xFFFFFF40-0xFFFFFF5F  The performance counters of DEVICES.md §3
--                          (nice_cpu/hdl/src/perf.vhd): cycles,
--                          instructions, and microseconds, the last
--                          derived from G_CLOCK_HZ, and the event counters
--                          at 4A-51: data reads, stores, skips, and
--                          jumps, of the core's own requests. 54-5E read
--                          0.
--                          Within them, at 52, the word of random numbers
--                          of DEVICES.md §15 (nice_cpu/hdl/src/random.vhd),
--                          which no reset resets, with the sources of
--                          devices.vhd's entropy_i and noise_i, and at 53
--                          noise_i, the raw sample of the board's source
--                          of noise, or 0 without one (issue #230).
--                          Within them, at 46-49, the clock of the time of
--                          day of DEVICES.md §10 (nice_cpu/hdl/src/tod.vhd),
--                          which only rst_i resets (devices.vhd).
--   0xFFFFFF60-0xFFFFFF7F  The fetch statistics of MICROARCH.md §8.1
--                          (nice_cpu/hdl/src/fetch_stats.vhd), part of the
--                          performance counters of DEVICES.md §3. The
--                          multi-cycle core reports no events to them, so
--                          only FS_CYCLES and FS_CAUSE + 13, OTHER, count.
--   0xFFFFFF80-0xFFFFFF87  The screen's registers (src/scr_regs.vhd),
--                          numbered as QNICE-FPGA's VGA registers at
--                          0xFF30, for the display: 80 is the state, with
--                          bit 6 showing the cursor, bit 5 making it blink,
--                          bit 4 making it small, and bit 10 enabling the
--                          display offset; 81 and 82 are the cursor's
--                          column and row; 85 is the display offset, in
--                          words: the display shows the 2560 words from it,
--                          so adding 80 scrolls a line; and 86 is the font
--                          base of DEVICES.md §1.8: 0xFFFE0000 shows the font
--                          RAM, and any other value the character ROM; and
--                          87 is the mode word of DEVICES.md §1.10, 1 for
--                          the chunky mode, which only a screen of 32768
--                          words keeps, 2 for the bitmap mode of §1.12,
--                          which only G_BITMAP keeps, 3 for the
--                          high-resolution mode of §1.13, which only
--                          G_HIRES keeps, and 0 for the text;
--                          and with G_SPRITES bit 8 with each of them, for
--                          the sprites of §13; and bit 9 with each of
--                          them, for the attributes of the text of §1.1,
--                          on every board; and with G_HIRES bit 10 with
--                          each of them, for the palettes of the rows of
--                          §1.13.
--                          Bits 11..4 of the state are kept and read back;
--                          the other bits, and the words 83 and 84,
--                          read 0 and take no write. The registers go out on
--                          scr_cur_*_o, scr_offs_o, scr_fnt_ram_o, and
--                          scr_mode_o,
--                          with scr_ctl_we_o
--                          for a cycle when one is written, and when they
--                          are cleared by reset or by the clear of the memory.
--   0xFFFFFF88-0xFFFFFF8F  The floating-point unit of DEVICES.md §11
--                          (nice_cpu/hdl/src/fpu.vhd, in src/devices.vhd),
--                          a stack of up to 16 binary64 values. A
--                          request that comes while a command runs stalls
--                          until it ends. A start of the core resets it.
--   0xFFFFFF90-0xFFFFFF9F  The board's devices (src/board_io.vhd): 90-96
--                          with G_BOARD_IO (the Nexys4DDR), 97-9C with G_I2C,
--                          and 9E-9F on every board. Without them, and in
--                          the words that are not registers, a read
--                          returns 0 and a write is dropped. Reset clears the writable ones, or
--                          sets them as 9F says; a start of the core does
--                          not.
--     90  The 16 LEDs, bit n for LED n. Read and write.
--     91  RGB LED 0: bits 11..8 red, 7..4 green, 3..0 blue, each a level
--         of 0 to 15. Read and write.
--     92  RGB LED 1, as 91.
--     93  The segments of digits 3..0 of the seven-segment display, a byte
--         each, digit 0 in bits 7..0: bit 0 is segment A, up to bit 6 for
--         G, and bit 7 is the decimal point; 1 lights it. Read and write.
--     94  The segments of digits 7..4, as 93, digit 4 in bits 7..0.
--     95  The five buttons, bit 0 for the center one, then up, left, right,
--         and down. Read only, synchronized to the clock.
--     96  The 16 switches, bit n for switch n. Read only, synchronized.
--     97  The I2C master's command (src/i2c.vhd, #105): bits 6..0 the
--         chip's address, bit 7 read, bits 15..8 the register, bits
--         20..16 the count of bytes, up to 16, and bit 21 "no register".
--         A write starts a transaction, unless one runs. Read and write.
--     98  Its status: bit 0 present, bit 1 busy, bit 2 NACK, and bit 3
--         timeout. Read only. In niceemu it is plain memory, which reads
--         0, no I2C master, as long as nothing writes it.
--     99-9C  Its data, 16 bytes, byte 0 in bits 7..0 of 99. Read and
--         write.
--     9D  Reserved, reads 0 (issue #238).
--     9E  The words of the RAM, 2^G_RAM_ADDR_BITS: 0x20000 on the MEGA65
--         and 0x10000 on the Nexys4DDR. Read only. In niceemu it is plain
--         memory, which reads 0 after the clear, and 0 means no limit.
--     9F  The UART's baud rate in bit/s, uart_baud_o: G_UART_BAUDRATE after
--         reset, 230400 on the boards. A write of 115200, 230400, 460800,
--         921600, 1000000, 1500000, or 2000000 sets it, and of any other
--         value is dropped. The UART takes the new rate once it has sent
--         nothing for 1 ms after the write, so the link's `k` to the write
--         still goes out at the old rate. A start of the core keeps it. Read and write. In
--         niceemu it is plain memory.
--   0xFFFFFFA0-0xFFFFFFAF  The SD card controller of DEVICES.md §5
--                          (src/sd/sd.vhd, in src/devices.vhd), with
--                          G_SD_SLOTS > 0: the registers and the buffer of
--                          nice_cpu/hdl/src/sd_regs.vhd, and an engine in
--                          SPI mode. Its registers are reset when the core
--                          starts, but a Write that runs finishes, and it
--                          runs while the core is held, paused, or halted,
--                          so the link reaches it then. With G_SD_SLOTS =
--                          0 there is no controller, and the words are
--                          memory (nice_cpu's DEVICES.md §8).
--   0xFFFFFFB0-0xFFFFFFBF  The network station of DEVICES.md §6
--                          (nice_cpu/hdl/src/net_regs.vhd, in
--                          src/devices.vhd): B0 its IP address, eth_ip_o,
--                          the first byte in bits 31..24, 0 after reset,
--                          which answers nothing; B1 and B2 its MAC
--                          address, eth_mac_o, bits 47..32 and 31..0,
--                          G_ETH_MAC after reset, 02:4E:49:43:45:00 by
--                          default; B3, B4, and B5 the counts of the good
--                          frames received, eth_rx_i, the bad or dropped
--                          ones, eth_rx_bad_i, and those sent, eth_tx_i
--                          (system.vhd); B6 NET_STATUS, net_on_i in bit 31
--                          and G_TCP_PORT in bits 15..0; B7-BF read 0.
--                          Only the system's reset resets them, not a
--                          start of the core.
--   0xFFFFFFC0-0xFFFFFFCF  The port for Ethernet frames of DEVICES.md §7
--                          (nice_cpu/hdl/src/eth_regs.vhd, in
--                          src/devices.vhd): ETH_CSR, ETH_RX_LEN,
--                          ETH_TX_LEN, ETH_CHUNK, ETH_DROPPED, and the
--                          window ETH_BUF0-7 on the queue of frames
--                          received and the send buffer. The station puts
--                          the frames it does not serve into the queue,
--                          and sends the frame of the send buffer, through
--                          eth_q_*_i and eth_tx_* (eth/eth_frames.vhd).
--                          A start of the core resets the port, but a
--                          frame being sent goes on. Without a station,
--                          as in tb_nicemon, no frame comes, and with
--                          G_ETH_HOLD_ACK the simulation's station
--                          (nice_cpu/hdl/sim/eth_sim.vhd) serves the
--                          writes that enable and send, as in niceemu.
--   0xFFFFFFD0-0xFFFFFFFF  The debug registers of DEBUG.md §6, for the link
--                          only, which debug_link holds: the
--                          G_WATCHES watchpoints at D4-DB: their enable
--                          bits, their number, the address of the step
--                          that hit, and their addresses, R0-R15 of the
--                          core, live while it runs and those of the stop
--                          after a halt or at a pause (DEBUG.md §6), the
--                          control register, the halt reason (1 or 2
--                          here), the version, 0x10 (DEBUG.md §6), the free
--                          space of the core's input FIFO, and the
--                          G_BREAKS breakpoints: their enable
--                          bits, their number, the stop register, and
--                          their addresses. The bits of the control
--                          register:
--                            0  hold the core in reset
--                            1  halted, read only
--                            2  clear the RAM, the RAM under the ROM and
--                               the screen included, to 0, as the
--                               emulator's memory is at the start
--                            3  hide the ROM; reads 1 in a build without
--                               a ROM
--                            4  pause the core
--                            5  step, with bit 4, a paused core
--                          The core's data accesses to these words go to
--                          the memory.
-- Instruction fetches from 0xFFFFFF00-0xFFFFFFFF read 0 (ISA.md §8.3).
--
-- The core runs while bit 0 of the control register is 0, it has not
-- halted, and it is not paused. Then the link reaches only its debug
-- registers, and the core owns port B. While the core is held, halted, or
-- paused, the link owns port B, and the core's data bus is stalled. A host
-- loads a program with W packets and starts it by writing 0 to bit 0, and
-- the link sends `h` when it halts, after the core's last console byte.
-- Bit 4 of the control register drives the core's pause_i, and the link
-- sends `p` when the core has paused at a step boundary, with no bus cycle
-- open (nice_cpu's MICROARCH.md §6.1). A write of 0 to bit 4 makes it go
-- on. A write with bits 4 and 5 set to a paused core is a step: the link
-- drops pause_i for one cycle, the core runs one step, and pauses again.
-- The link holds the breakpoints, and passes them to the core, which
-- compares them and pauses on its own before the instruction at an enabled
-- one. Then the link raises pause_i, so that the stop is a pause as any
-- other, and sends `x` with the breakpoint's number instead of `p`. While
-- the core waits for that, it is paused as at any other pause.
-- Console bytes from the host reach the core's FIFO only while it runs
-- or is paused (DEBUG.md §1), and so do the keyboard's: while the core is
-- held or halted, a keyboard byte is taken and dropped.
-- Unlike a UART byte, a keyboard byte is not lost when the core's FIFO is
-- full: it waits until there is room. It is written only while the FIFO has
-- room for two bytes, and not in a cycle with a byte from the link, so a
-- byte that the link's free-space register allowed always finds room.
--
-- The core starts as the emulator does: the math unit, the performance
-- counters are reset each time bit 0 of the control register goes to 0.
-- So, after a halt, the instruction counter holds the number of steps that
-- the emulator prints. The cycle counter runs only while the core runs, so
-- it stops at a halt and while the core is paused, as the emulator's do, and
-- run during a step. The
-- fetch statistics are cleared at the start too, and count only while the
-- core runs, as the counters do. A read of CYCLE_LO, INSTR_LO, or TIME_LO
-- by the link takes a snapshot, as one by the core does, where niceemu
-- takes none; DEBUG.md §3 allows both while the core is held, halted, or
-- paused, and a start resets them.
--
-- The data bus of the core is stalled while the link owns port B, and while a
-- write to the UART waits. A request of the link is stalled until no device
-- is busy or owes the core an acknowledge, and the MPU does not stall, and
-- is then served. Every request is acknowledged in the cycle after it is
-- served, but a read of the fonts: their word comes from the display's
-- memory in the cycle after, and is registered in rd_io, so the read is
-- acknowledged a cycle later, and both buses are stalled meanwhile. The
-- word of the fonts is not on the paths from the RAM to the core's WRITE
-- stage, which have little slack at 100 MHz.
-- A request of the core for the MPU, the performance counters, the or the fetch
-- statistics goes to src/devices.vhd in the cycle it is
-- taken, as one for memory does, and the device acknowledges it. The MPU
-- may stall until it does, which stalls the core and the link too, so the
-- core's requests are acknowledged in their order. A link request for a
-- device is latched there and passed to the device, and it is
-- acknowledged in the cycle after the device's acknowledge.
--
-- A clear of the memory, which the link asks for with clear_o, writes 0 to
-- one word of the RAM and one of the screen in each cycle, in src/mem.vhd,
-- 2^17 cycles in all on the MEGA65, 1.3 ms at 100 MHz, and 2^16 on the
-- Nexys4DDR, and clears the screen's registers. Beside it, a word of the
-- font RAM is written 0 in each cycle on the fnt_* port, 8192 cycles, and
-- of the block for video on the vid_* port, 32768 cycles, or 40960 with
-- the words of the high-resolution mode, so the clear
-- lasts as long as the longest of the three.
-- The link holds the core meanwhile, and makes no access.
--
-- RESET
-- Synchronous. After reset bit 0 of the control register is 1 when
-- G_CPU_RUN_AT_RESET is false, so the core waits for the host, and 0
-- otherwise, so the core boots from the ROM, which reset shows: rom_hidden is
-- cleared, or stays 1 in a build without a ROM. The link sends `b10`, and
-- clears the breakpoints. The
-- screen's registers, the read counter, and the board's writable registers
-- (LEDs, RGB levels, and display segments), which the clear keeps, are
-- cleared. The memory is not changed.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;
   use ieee.numeric_std.all;

library work;
   use work.trace_pkg.all;
   use work.pipe_pkg.all;
   use work.bus_pkg.all;

entity nicemon is
   generic (
      G_CLOCK_HZ         : natural;
      G_UART_BAUDRATE    : natural := 115_200;
      -- The RAM has 2^G_RAM_ADDR_BITS words, which 0xFFFFFF9E reads.
      G_RAM_ADDR_BITS    : natural := 16;
      -- The screen has 2^G_SCR_ADDR_BITS words.
      G_SCR_ADDR_BITS    : natural := 15;
      -- The core's input FIFO has 2^G_RX_FIFO_BITS bytes.
      G_RX_FIFO_BITS     : natural := 11;
      -- The ROM: 2^G_ROM_ADDR_BITS words from the .bin file G_ROM_FILE, or
      -- none when the file name is empty
      G_ROM_FILE         : string  := "";
      G_ROM_ADDR_BITS    : natural := 15;
      -- BASIC's part of the ROM takes writes until it is locked (issue
      -- #153), or none: the Nexys4DDR's block RAMs are too few for it
      G_ROM_WRITE        : boolean := true;
      -- The first word of BASIC's part of the ROM: BASIC_BASE of
      -- monitor/common.nasm
      G_ROM_BASIC        : natural := 16#2800#;
      G_CPU_RUN_AT_RESET : boolean := false;
      -- The board has LEDs, a seven-segment display, buttons, and switches
      -- in 0xFFFFFF90-9F
      G_BOARD_IO         : boolean := false;
      -- The display has the bitmap mode and its palette at 0xFFFD2000-20FF
      -- (DEVICES.md §1.12), which needs a screen of 2^15 words; tb_nicemon
      -- sets it with a smaller one, to test the words. With it, the display
      -- has the sprites of §13 too with G_SPRITES.
      G_BITMAP           : boolean := false;
      G_SPRITES          : boolean := false;
      -- With G_BITMAP, the display has the high-resolution mode too, and
      -- its last 8192 words at 0xFFFF8000-9FFF (DEVICES.md §1.13)
      G_HIRES            : boolean := false;
      -- The board has an I2C bus, whose master is at 0xFFFFFF97-9C
      G_I2C              : boolean := false;
      -- The sound at 0xFFFFFF08-0F: 0 none, 1 the synthesizer alone, 2 the
      -- synthesizer and the sample player (src/devices.vhd). The
      -- synthesizer needs G_CLOCK_HZ of 24 MHz or more, but with G_FORMAL.
      G_SOUND            : natural range 0 to 2 := 0;
      -- The line between each source's samples instead of the held sample
      -- (src/snd/snd_mix.vhd)
      G_SOUND_INTERP     : boolean := false;
      -- The number of breakpoints of the debug link, 0 to 8 (DEBUG.md §6)
      G_BREAKS           : natural range 0 to C_BREAKS_MAX := 4;
      -- The number of watchpoints of the debug link, 0 to 4 (DEBUG.md §6)
      G_WATCHES          : natural range 0 to C_WATCHES_MAX := 4;
      -- The microseconds that a console byte over TCP waits for room in
      -- the core's input FIFO (DEBUG.md §1); G_CLOCK_HZ is at least 1 MHz
      G_LINK_WAIT_US     : positive := 50_000;
      -- The network station's MAC address after reset, and the TCP port of
      -- the link, which NET_STATUS reads (devices.vhd)
      G_ETH_MAC          : std_logic_vector(47 downto 0) := X"024E49434500";
      G_TCP_PORT         : natural range 0 to 65535     := 4510;
      -- The SD card slots, 0 for no controller, and those of src/sd/sd.vhd:
      -- the slots with card detect, slot 0's power switch, and the ACK of a
      -- command held until it ends, as in nice_cpu's simulation, and the
      -- card's clock during its start-up, faster in a testbench
      G_SD_SLOTS         : natural range 0 to 2         := 0;
      G_SD_DETECT        : std_logic_vector(1 downto 0) := "11";
      G_SD_POWER         : boolean                      := false;
      G_SD_HOLD_ACK      : boolean                      := false;
      G_SD_SLOW_HZ       : positive                     := 400_000;
      -- The ACK of a write that enables the port for Ethernet frames, or
      -- sends a frame, held until eth_sim.vhd has served it
      G_ETH_HOLD_ACK     : boolean                      := false;
      -- The checks of formal/nicemon.sby; implies G_RAM_ANY of mem and
      -- G_FPU_FREE of devices
      G_FORMAL           : boolean := false
   );
   port (
      clk_i             : in  std_logic;
      rst_i             : in  std_logic;
      uart_rxd_i        : in  std_logic;
      uart_txd_o        : out std_logic;
      -- The keyboard's bytes, input like the UART's
      kbd_valid_i       : in  std_logic := '0';
      kbd_ready_o       : out std_logic;
      kbd_data_i        : in  std_logic_vector(7 downto 0) := X"00";
      -- The keys held down, bit n for the key with the HID ID n, read at
      -- 0xFFFC0000-07
      kbd_keys_i        : in  std_logic_vector(255 downto 0) := (others => '0');
      -- The joysticks' switches, 1 while held, read at 0xFFFC0010-11: bits
      -- 4..0 of joystick 1, and bits 9..5 of joystick 2, each from bit 0
      -- up, down, left, right, and fire
      joy_i             : in  std_logic_vector(9 downto 0) := (others => '0');
      -- '1' while the core runs: not held, halted, or paused
      running_o         : out std_logic;
      -- The core's pause and halt, 0 while it is held, for the on-board
      -- debugger's catch (dbg/dbg.vhd)
      paused_o          : out std_logic;
      halted_o          : out std_logic;
      -- The writes to the screen, by the core or the link: the word's offset
      -- from 0xFFFF0000, and the word written
      scr_we_o          : out std_logic;
      scr_addr_o        : out std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      scr_data_o        : out std_logic_vector(31 downto 0);
      -- The screen's registers: the cursor's column, row, and mode (bit 0
      -- shown, bit 1 blinking, bit 2 small), and the display offset, which
      -- is 0 while bit 10 of the state is 0. scr_ctl_we_o is '1' for a
      -- cycle when a register is written.
      scr_ctl_we_o      : out std_logic;
      scr_cur_x_o       : out std_logic_vector(6 downto 0);
      scr_cur_y_o       : out std_logic_vector(4 downto 0);
      scr_cur_mode_o    : out std_logic_vector(2 downto 0);
      scr_offs_o        : out std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      -- '1' while the font base, 0xFFFFFF86, selects the font RAM
      scr_fnt_ram_o     : out std_logic;
      -- The mode word, 0xFFFFFF87: 0 the text, 1 the chunky mode, 2 the
      -- bitmap mode, and bits 2 to 4 its bits 8 to 10, the sprites, the
      -- attributes of the text, and the palettes of the rows
      scr_mode_o        : out std_logic_vector(4 downto 0);
      -- The fonts at 0xFFFE0000-3FFF (src/video/font.vhd): the word's offset
      -- from 0xFFFE0000, given in every cycle, a write, and the word read at
      -- the offset of the cycle before. Without a display, the fonts read 0.
      fnt_we_o          : out std_logic;
      fnt_addr_o        : out std_logic_vector(13 downto 0);
      fnt_wdata_o       : out std_logic_vector(15 downto 0);
      fnt_rdata_i       : in  std_logic_vector(15 downto 0) := (others => '0');
      -- The block for video at 0xFFFD0000-7FFF (src/video/vid_mem.vhd),
      -- with G_BITMAP, likewise, at the offset in the block, or with bit
      -- 15 at '1' at that from 0xFFFF8000, with G_HIRES, and the
      -- display's toggle at the start of each vertical blank, in its own
      -- clock domain, for the frame counter
      vid_we_o          : out std_logic;
      vid_addr_o        : out std_logic_vector(15 downto 0);
      vid_wdata_o       : out std_logic_vector(31 downto 0);
      vid_rdata_i       : in  std_logic_vector(31 downto 0) := (others => '0');
      frame_i           : in  std_logic                     := '0';
      -- The board's devices (G_BOARD_IO): the LEDs, the two RGB LEDs'
      -- levels, the display's segments, and the buttons and switches, which
      -- are synchronized here. Without G_BOARD_IO the outputs are 0.
      brd_led_o         : out std_logic_vector(15 downto 0);
      brd_rgb0_o        : out std_logic_vector(11 downto 0);
      brd_rgb1_o        : out std_logic_vector(11 downto 0);
      brd_seg_o         : out std_logic_vector(63 downto 0);
      brd_btn_i         : in  std_logic_vector(4 downto 0)  := (others => '0');
      brd_sw_i          : in  std_logic_vector(15 downto 0) := (others => '0');
      -- The counts of Ethernet frames received, good and bad or dropped,
      -- and of those sent, and the station's addresses (0xFFFFFFB0-BF)
      eth_rx_i          : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_rx_bad_i      : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_tx_i          : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_mac_o         : out std_logic_vector(47 downto 0);
      eth_ip_o          : out std_logic_vector(31 downto 0);
      -- The port for Ethernet frames (0xFFFFFFC0-CF, devices.vhd): the
      -- frames that the station puts into its queue, and the frame of its
      -- send buffer, which the station sends; eth_enable_o and
      -- eth_enable_done_i for G_ETH_HOLD_ACK
      eth_enable_o      : out std_logic;
      eth_enable_done_i : in  std_logic                     := '0';
      eth_q_start_i     : in  std_logic                     := '0';
      eth_q_we_i        : in  std_logic                     := '0';
      eth_q_addr_i      : in  std_logic_vector(8 downto 0)  := (others => '0');
      eth_q_data_i      : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_q_done_i      : in  std_logic                     := '0';
      eth_q_len_i       : in  std_logic_vector(10 downto 0) := (others => '0');
      eth_tx_start_o    : out std_logic;
      eth_tx_len_o      : out std_logic_vector(10 downto 0);
      eth_tx_addr_i     : in  std_logic_vector(8 downto 0)  := (others => '0');
      eth_tx_data_o     : out std_logic_vector(31 downto 0);
      eth_tx_done_i     : in  std_logic                     := '0';
      -- The UART's baud rate, 0xFFFFFF9F
      uart_baud_o       : out std_logic_vector(31 downto 0);
      -- The link's byte streams over TCP, which take the UART's place
      -- while net_on_i is '1': the host's bytes and its half-close, a
      -- break, a connection that opens, which renews the line's input,
      -- the link's resume (DEBUG.md §7), and the bytes to the host
      net_on_i          : in  std_logic                    := '0';
      net_rx_data_i     : in  std_logic_vector(7 downto 0) := X"00";
      net_rx_valid_i    : in  std_logic                    := '0';
      net_rx_ready_o    : out std_logic;
      net_rx_break_i    : in  std_logic                    := '0';
      net_rx_renew_i    : in  std_logic                    := '0';
      net_tx_data_o     : out std_logic_vector(7 downto 0);
      net_tx_valid_o    : out std_logic;
      net_tx_ready_i    : in  std_logic                    := '0';
      -- The side port of the debug link (debug_link.vhd, contract g), for
      -- the on-board debugger (dbg/dbg_host.vhd): a word, held until
      -- dbg_done_o, which brings the word read, or dbg_err_o for a word
      -- that is not a debug register while the core runs (DEBUG.md §3)
      dbg_valid_i       : in  std_logic                     := '0';
      dbg_we_i          : in  std_logic                     := '0';
      dbg_addr_i        : in  std_logic_vector(31 downto 0) := (others => '0');
      dbg_wdata_i       : in  std_logic_vector(31 downto 0) := (others => '0');
      dbg_done_o        : out std_logic;
      dbg_err_o         : out std_logic;
      dbg_rdata_o       : out std_logic_vector(31 downto 0);
      -- The SD card slots' pins, bit i for slot i (src/sd/sd.vhd)
      sd_clk_o          : out std_logic_vector(1 downto 0);
      sd_cmd_o          : out std_logic_vector(1 downto 0);
      sd_dat3_o         : out std_logic_vector(1 downto 0);
      sd_dat0_i         : in  std_logic_vector(1 downto 0)  := "11";
      sd_cd_n_i         : in  std_logic_vector(1 downto 0)  := "11";
      sd_wp_i           : in  std_logic_vector(1 downto 0)  := "00";
      sd_pwr_n_o        : out std_logic;
      -- The I2C bus's lines (src/i2c.vhd), with G_I2C: 0 pulls the pin
      -- low, and 1 releases it
      i2c_scl_o         : out std_logic;
      i2c_sda_o         : out std_logic;
      i2c_scl_i         : in  std_logic                     := '1';
      i2c_sda_i         : in  std_logic                     := '1';
      -- The sound's samples, mixed (src/snd/snd_mix.vhd), signed, valid in
      -- every cycle, and 0 without G_SOUND
      snd_left_o        : out std_logic_vector(15 downto 0);
      snd_right_o       : out std_logic_vector(15 downto 0);
      -- The board's source of noise, a count in bits 31..16 and a sample
      -- in bits 15..0, as 0xFFFFFF53 reads, synchronous to clk_i; 0
      -- without one
      noise_i           : in  std_logic_vector(31 downto 0)  := (others => '0');
      -- A random word in every cycle, as 0xFFFFFF52 reads, for the
      -- station's TCP server (eth/eth_tcp.vhd)
      random_o          : out std_logic_vector(31 downto 0)
   );
end entity nicemon;

architecture synthesis of nicemon is

   -- The received bytes for the core. A power of two, so that the pointers
   -- wrap.
   constant C_RX_FIFO_BITS : natural := G_RX_FIFO_BITS;

   constant C_UART_DATA  : std_logic_vector(31 downto 0) := X"FFFFFF00";
   constant C_READ_COUNT : std_logic_vector(31 downto 0) := X"FFFFFF01";
   -- The screen: 0xFFFF0000 and the 2^G_SCR_ADDR_BITS words from it, of
   -- which the emulator's screen is the first 2560
   constant C_SCR_BITS : natural := G_SCR_ADDR_BITS;
   -- The fonts: 0xFFFE0000-3FFF, the RAM and then the ROM
   constant C_FNT_BASE : std_logic_vector(31 downto 14) := X"FFFE" & "00";
   -- The block for video, 0xFFFD0000-7FFF, and the frame counter
   constant C_VID_BASE : std_logic_vector(31 downto 15) := X"FFFD" & '0';
   -- The last words of the high-resolution mode's picture, 0xFFFF8000-9FFF.
   -- Bit 17 of the address tells them from the block for video.
   constant C_HI_BASE : std_logic_vector(31 downto 13) := X"FFFF" & "100";
   constant C_FRAME   : std_logic_vector(31 downto 0)  := X"FFFFFF10";
   -- The block for input, 0xFFFC0000-00FF, and in it the signature of the
   -- keys held down, "KEYS"
   constant C_KEY_BASE : std_logic_vector(31 downto 8)  := X"FFFC00";
   -- The block for storage, 0xFFFB0000-00FF, with G_SD_SLOTS > 0, whose
   -- first 128 words are the buffer of the SD card
   constant C_STO_BASE : std_logic_vector(31 downto 8)  := X"FFFB00";
   constant C_KEY_SIG  : std_logic_vector(31 downto 0)  := X"4B455953";
   -- The joysticks' signature in the block for input, "JOYS"
   constant C_JOY_SIG : std_logic_vector(31 downto 0) := X"4A4F5953";
   -- The screen's registers: 0xFFFFFF80-87
   constant C_SCR_REGS_BASE : std_logic_vector(31 downto 3) := X"FFFFFF8" & '0';

   -- The board's devices: 0xFFFFFF90-9F
   constant C_BRD_BASE : std_logic_vector(31 downto 4) := X"FFFFFF9";

   -- The devices of nice_cpu/hdl/src, by the address bits above their offset
   constant C_SND_BASE  : std_logic_vector(31 downto 3) := X"FFFFFF0" & '1';  -- 0xFFFFFF08-0F, with G_SOUND > 0
   constant C_MPU_BASE  : std_logic_vector(31 downto 5) := X"FFFFFF" & "001"; -- 0xFFFFFF20-3F
   constant C_PERF_BASE : std_logic_vector(31 downto 5) := X"FFFFFF" & "010"; -- 0xFFFFFF40-5F
   constant C_FS_BASE   : std_logic_vector(31 downto 5) := X"FFFFFF" & "011"; -- 0xFFFFFF60-7F
   constant C_FPU_BASE  : std_logic_vector(31 downto 3) := X"FFFFFF8" & '1';  -- 0xFFFFFF88-8F
   constant C_SD_BASE   : std_logic_vector(31 downto 4) := X"FFFFFFA";        -- 0xFFFFFFA0-AF, with G_SD_SLOTS > 0
   constant C_NET_BASE  : std_logic_vector(31 downto 4) := X"FFFFFFB";        -- 0xFFFFFFB0-BF
   constant C_ETH_BASE  : std_logic_vector(31 downto 4) := X"FFFFFFC";        -- 0xFFFFFFC0-CF

   -- The last word that the clear of the display's memories writes
   function vid_last return std_logic_vector is
   begin
      if G_HIRES then
         return X"9FFF";
      end if;
      return X"7FFF";
   end function vid_last;

   constant C_VID_LAST : std_logic_vector(15 downto 0) := vid_last;

   -- Whether an address is an I/O register, not memory. The words of
   -- 0xFFFFFF00-FF that are not registers are memory, as in the emulator.
   -- They land in the top 256 words of the RAM, which nothing else reaches.
   -- The link never puts its debug registers, 0xFFFFFFD0-FF, on the bus.
   function is_io(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      if and(addr(31 downto 8)) = '0' then
         return false;
      end if;
      return addr(7 downto 1) = "0000000" or                        -- console, read counter
             addr(7 downto 0) = X"10" or                            -- the frame counter
             (addr(7 downto 3) = "00001" and G_SOUND > 0) or        -- the sound
             addr(7 downto 5) = "001" or                            -- MPU
             addr(7 downto 6) = "01" or                             -- perf, fetch statistics
             addr(7 downto 4) = X"8" or                             -- screen registers, FPU
             addr(7 downto 4) = X"9" or                             -- the board's devices
             (addr(7 downto 4) = X"A" and G_SD_SLOTS > 0) or        -- the SD card
             addr(7 downto 4) = X"B" or                             -- the network station
             addr(7 downto 4) = X"C";                               -- the port for frames
   end function is_io;

   -- Whether an address is in the byte or halfword windows of DEVICES.md
   -- §9, 0x20000000-0x5FFFFFFF, whose reads take a cycle more
   function is_win(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return addr(31 downto 28) >= X"2" and addr(31 downto 28) <= X"5";
   end function is_win;

   -- Whether an address is in the fonts, which are not memory
   function is_fnt(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return addr(31 downto 14) = C_FNT_BASE;
   end function is_fnt;

   -- Whether an address is in the block for video, with G_BITMAP, or one
   -- of the last words of the high-resolution mode's picture, with G_HIRES,
   -- which are the display's, not src/mem.vhd's
   function is_vid(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return (G_BITMAP and addr(31 downto 15) = C_VID_BASE) or
             (G_HIRES and addr(31 downto 13) = C_HI_BASE);
   end function is_vid;

   -- Whether an address is in the block for input, which is not memory
   function is_key(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return addr(31 downto 8) = C_KEY_BASE;
   end function is_key;

   -- Whether an address is in the block for storage, with an SD card
   -- controller, which is not memory, and in it in the SD card's buffer,
   -- which is the controller's
   function is_sto(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return addr(31 downto 8) = C_STO_BASE and G_SD_SLOTS > 0;
   end function is_sto;

   function is_buf(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return is_sto(addr) and addr(7) = '0';
   end function is_buf;

   -- Whether an address is one of a device's
   function is_dev(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return (addr(31 downto 3) = C_SND_BASE and G_SOUND > 0) or
             addr(31 downto 5) = C_MPU_BASE or addr(31 downto 5) = C_PERF_BASE or
             addr(31 downto 5) = C_FS_BASE or
             addr(31 downto 3) = C_FPU_BASE or
             (addr(31 downto 4) = C_SD_BASE and G_SD_SLOTS > 0) or is_buf(addr) or
             addr(31 downto 4) = C_NET_BASE or addr(31 downto 4) = C_ETH_BASE;
   end function is_dev;

   -- The source of the read data of the last request served, one bit
   -- each: rd_io, which also takes the word of the fonts, the RAM, the
   -- ROM, and the screen (bits 3..1 as src/mem.vhd's b_mem_o), the
   -- console's FIFO, or the device that acknowledges the core. One-hot,
   -- so that the read data is one AND-OR of registered bits, for the path
   -- from the RAM to the core, which has the least slack.

   subtype t_src is std_logic_vector(5 downto 0);

   constant C_SRC_IO  : t_src := "000001";
   constant C_SRC_RX  : t_src := "010000";
   constant C_SRC_DEV : t_src := "100000";

   -- Core
   signal cpu_rst    : std_logic;
   signal cpu_hold   : std_logic;
   signal cpu_halted : std_logic;
   signal cpu_why    : t_halt;
   -- The link's request of a pause, and the core's pause
   signal cpu_pause  : std_logic;
   signal cpu_paused : std_logic;
   -- A host's write of R1-R15 while paused, from the link to the core
   signal reg_we   : std_logic;
   signal reg_idx  : std_logic_vector(3 downto 0);
   signal reg_data : std_logic_vector(31 downto 0);
   -- The breakpoints, which the link holds and the core compares
   signal brk_addr    : t_brk_addrs;
   signal brk_en      : std_logic_vector(C_BREAKS_MAX - 1 downto 0);
   signal wch_addr    : t_wch_addrs;
   signal wch_en      : std_logic_vector(2 * C_WATCHES_MAX - 1 downto 0);
   signal wch_hit     : std_logic_vector(C_WATCHES_MAX - 1 downto 0);
   signal wch_pc      : std_logic_vector(31 downto 0);
   signal cpu_instret : std_logic;
   signal cpu_retire  : t_retire;
   signal cpu_stats   : t_fetch_events;
   -- The core's registers, for the link, which keeps them at a halt, and
   -- the same as one vector, R(n) in bits 32 * n + 31 .. 32 * n
   signal cpu_regs      : t_regs;
   signal cpu_regs_flat : std_logic_vector(511 downto 0);
   -- The wait and the hidden state of the core, for the link (DEBUG.md §6)
   -- '1' while the core is started and has not halted: it runs or is
   -- paused, and takes input
   signal cpu_started : std_logic;
   -- '1' while the core runs: started, and not paused. The counters and
   -- the fetch statistics count only then.
   signal cpu_running : std_logic;
   -- The halt reason, the code of nice_cpu's DEBUG.md §6
   signal halt_reason : std_logic_vector(2 downto 0);

   -- Clearing the memory (src/mem.vhd), the font RAM, and the block for
   -- video, and a pulse for the link when all are done. clearing is a
   -- register, '1' from the cycle after the start until the cycle after
   -- all are done, for the
   -- stalls, and clearing_d is clearing a cycle late.
   signal mem_clearing : std_logic;
   -- A read of the fonts or the block for video, or through a byte window,
   -- that waits a cycle for its word, which goes to rd_io, whether it is
   -- the block's word (late_vid) or the fonts', and whether it is the
   -- link's
   signal fnt_rd       : std_logic                     := '0';
   signal late_vid     : std_logic                     := '0';
   signal win_rd       : std_logic                     := '0';
   signal late_link    : std_logic                     := '0';
   signal fnt_clearing : std_logic                     := '0';
   signal fnt_clr_addr : std_logic_vector(12 downto 0) := (others => '0');
   signal vid_clearing : std_logic                     := '0';
   signal vid_clr_addr : std_logic_vector(15 downto 0) := (others => '0');
   signal clearing     : std_logic                     := '0';
   signal clearing_d   : std_logic                     := '0';
   signal clr_done     : std_logic;
   -- The link's request for a clear, high until clr_done, and the cycle
   -- that starts the clear
   signal link_clear : std_logic;
   signal clr_start  : std_logic;

   -- Bit 3 of the control register: the ROM is hidden, and the RAM is at 0
   signal rom_hidden : std_logic;

   -- The screen's registers (src/scr_regs.vhd): the request served, when
   -- it is to 0xFFFFFF80-8F, and the word it reads
   signal sreg_stb   : std_logic;
   signal sreg_rdata : std_logic_vector(31 downto 0);

   -- The board's devices (src/board_io.vhd): the request served, when it is
   -- to 0xFFFFFF90-9F, and the word it reads
   signal brd_entropy : std_logic_vector(21 downto 0);
   signal entropy     : std_logic_vector(25 downto 0);
   signal brd_stb     : std_logic;
   signal brd_rdata   : std_logic_vector(31 downto 0);
   -- The cycles of the UART's bit, from the baud rate at 0xFFFFFF9F
   signal uart_div : std_logic_vector(15 downto 0);
   -- The number of the core's data reads of 0xFFFFFF01 since it was written
   signal read_count : std_logic_vector(31 downto 0) := (others => '0');

   -- The frame counter at 0xFFFFFF10, and frame_i's synchronizer, whose
   -- last two stages show a toggle
   signal frame_cnt : std_logic_vector(31 downto 0) := (others => '0');
   signal frame_s   : std_logic_vector(2 downto 0)  := "000";

   attribute async_reg : string;
   attribute async_reg of frame_s : signal is "TRUE";

   -- The keys that the host on the link holds, and the keys held down:
   -- those ORed with kbd_keys_i, a cycle late. The OR is in front of the
   -- register, so it is not on the path of a read. The link's next request
   -- comes more than a cycle after its write.
   signal host_keys : std_logic_vector(255 downto 0) := (others => '0');
   signal keys      : std_logic_vector(255 downto 0) := (others => '0');
   -- The same of the joysticks' switches, joy_i
   signal host_joy : std_logic_vector(9 downto 0) := (others => '0');
   signal joy      : std_logic_vector(9 downto 0) := (others => '0');

   -- Word n of the keys held down, bits 32 * n + 31 .. 32 * n
   function key_word(k : std_logic_vector(255 downto 0);
                     n : std_logic_vector(2 downto 0)) return std_logic_vector is
   begin
      case n is
         when "000"  => return k(31 downto 0);
         when "001"  => return k(63 downto 32);
         when "010"  => return k(95 downto 64);
         when "011"  => return k(127 downto 96);
         when "100"  => return k(159 downto 128);
         when "101"  => return k(191 downto 160);
         when "110"  => return k(223 downto 192);
         when others => return k(255 downto 224);
      end case;
   end function key_word;

   signal ibus_cyc  : std_logic;
   signal ibus_stb  : std_logic;
   signal core_iack : std_logic;
   signal ibus_addr : std_logic_vector(30 downto 0);   -- the pair address
   signal ibus_data : std_logic_vector(63 downto 0);

   signal dbus_cyc   : std_logic;
   signal dbus_stb   : std_logic;
   signal dbus_stall : std_logic;
   signal dbus_ack   : std_logic;
   signal dbus_we    : std_logic;
   signal dbus_addr  : std_logic_vector(31 downto 0);
   signal dbus_wdata : std_logic_vector(31 downto 0);
   signal dbus_rdata : std_logic_vector(31 downto 0);
   -- The acknowledge of a core request served here, not by a device
   signal srv_ack : std_logic := '0';

   -- The link's Wishbone master. It owns port B while the core is held,
   -- halted, or paused, and its request is taken in a cycle with no stall.
   signal link_cyc   : std_logic;
   signal link_stb   : std_logic;
   signal link_stall : std_logic;
   signal link_ack   : std_logic := '0';
   signal link_we    : std_logic;
   signal link_addr  : std_logic_vector(31 downto 0);
   signal link_wdata : std_logic_vector(31 downto 0);
   signal link_owns  : std_logic;
   signal link_take  : std_logic;

   -- A core write to the UART that waits for the byte before it to go
   signal tx_wait : std_logic := '0';
   -- tx_wait, fnt_rd, win_rd, or a write to the ROM in the cycle before, as
   -- one register for the stall of the buses
   signal bus_wait     : std_logic := '0';
   signal tx_wait_data : std_logic_vector(7 downto 0);

   -- The devices (src/devices.vhd): the core's request for one, taken in
   -- this cycle, and the link's, their acknowledges, and the word of the
   -- device that acknowledges. The link's request waits while dev_busy is
   -- high, a device owes the core an acknowledge while core_owed is high,
   -- and dev_stall is the MPU's stall.
   signal core_take : std_logic;
   signal core_dev  : std_logic;
   signal link_dev  : std_logic;
   -- The request's address is in the SD card's buffer at 0xFFFB0000
   signal core_buf     : std_logic;
   signal link_buf     : std_logic;
   signal dev_core_ack : std_logic;
   signal dev_link_ack : std_logic;
   signal dev_rdata    : std_logic_vector(31 downto 0);
   signal dev_busy     : std_logic;
   signal core_owed    : std_logic;
   signal dev_stall    : std_logic;

   -- The request served in this cycle: the link's while it owns port B, or
   -- else the core's
   signal bus_take  : std_logic;
   signal bus_addr  : std_logic_vector(31 downto 0);
   signal bus_we    : std_logic;
   signal bus_wdata : std_logic_vector(31 downto 0);


   -- The memory (src/mem.vhd): the request served, when it is to memory,
   -- and the word it reads
   signal mem_stb       : std_logic;
   signal mem_rom_wr    : std_logic;
   signal mem_rdata     : std_logic_vector(31 downto 0);
   signal mem_rdata_win : std_logic_vector(31 downto 0);
   -- The memory that the request on the bus reaches, and the word of each
   -- memory, for dbus_rdata
   signal mem_b_mem     : std_logic_vector(2 downto 0);
   signal mem_rdata_ram : std_logic_vector(31 downto 0);
   signal mem_rdata_rom : std_logic_vector(31 downto 0);
   signal mem_rdata_scr : std_logic_vector(31 downto 0);

   -- The source of the read data of the last request, and the word of an
   -- I/O register
   signal rd_src : t_src := C_SRC_IO;
   signal rd_io  : std_logic_vector(31 downto 0);

   -- UART
   signal ser_rx_valid : std_logic;
   signal ser_rx_ready : std_logic;
   signal ser_rx_data  : std_logic_vector(7 downto 0);
   signal ser_rx_break : std_logic;
   signal ser_tx_valid : std_logic;
   signal ser_tx_ready : std_logic;
   signal ser_tx_data  : std_logic_vector(7 downto 0);
   -- The link's byte streams, from the UART or over TCP, and the bytes to
   -- the link after the register stage, with a break that waits behind
   -- the byte in it, and a renewal that waits behind the break
   signal mux_rx_valid : std_logic;
   signal mux_rx_ready : std_logic;
   signal mux_rx_data  : std_logic_vector(7 downto 0);
   signal mux_rx_break : std_logic;
   signal mux_rx_renew : std_logic;
   signal lnk_rx_valid : std_logic                    := '0';
   signal lnk_rx_ready : std_logic;
   signal lnk_rx_data  : std_logic_vector(7 downto 0) := X"00";
   signal lnk_rx_break : std_logic;
   signal lnk_rx_renew : std_logic;
   signal lnk_rx_wait  : std_logic                    := '0';
   signal lnk_rx_rwait : std_logic                    := '0';
   signal lnk_tx_valid : std_logic;
   signal lnk_tx_ready : std_logic;
   signal lnk_tx_data  : std_logic_vector(7 downto 0);

   -- The input: a console byte from the link, or a keyboard byte
   signal link_in_valid : std_logic;
   signal link_in_data  : std_logic_vector(7 downto 0);
   signal kbd_room      : std_logic;
   signal kbd_take      : std_logic;
   signal in_valid      : std_logic;
   signal in_data       : std_logic_vector(7 downto 0);
   -- The end of the line's input, a break on the UART or a host's
   -- half-close over TCP: the link's eoi_o, high until the next start or
   -- the next connection over TCP. While it is high, the link forwards none
   -- of the host's bytes, and a read of the console with the FIFO empty
   -- returns 0x200. The keyboard's bytes still go in (DEVICES.md §8).
   signal link_eoi : std_logic;

   -- The core's console output, to the link
   signal cpu_tx_valid : std_logic := '0';
   signal cpu_tx_ready : std_logic;
   signal cpu_tx_data  : std_logic_vector(7 downto 0);
   -- The core's input FIFO (src/rx_fifo.vhd). rx_q holds the oldest byte in
   -- the cycle after a read of the console takes it.
   signal rx_wr_en : std_logic;
   signal rx_take  : std_logic;
   signal rx_empty : std_logic;
   signal rx_q     : std_logic_vector(7 downto 0);
   -- The free bytes of the FIFO
   signal rx_free : std_logic_vector(C_RX_FIFO_BITS downto 0);
   signal free    : std_logic_vector(15 downto 0);

begin

   assert C_SCR_BITS >= 12 and C_SCR_BITS <= 15
      report "nicemon: the screen must hold its 2560 words, below the I/O registers"
      severity failure;

   assert G_RX_FIFO_BITS <= 15
      report "nicemon: the free space of the input FIFO must fit in 16 bits"
      severity failure;

   ---------------------------------------------------------------------------
   -- The core
   ---------------------------------------------------------------------------

   cpu_rst <= rst_i or cpu_hold;

   -- No write of the core changes the memory map (ISA.md §8.2, issue
   -- #238), so nice_core names no word with G_MAP_BASE and G_MAP_MASK.
   i_core : entity work.nice_core
      generic map (
         G_BREAKS  => G_BREAKS,
         G_WATCHES => G_WATCHES
      )
      port map (
         clk_i         => clk_i,
         rst_i         => cpu_rst,
         ibus_cyc_o    => ibus_cyc,
         ibus_stb_o    => ibus_stb,
         ibus_stall_i  => '0',
         ibus_ack_i    => core_iack,
         ibus_addr_o   => ibus_addr,
         ibus_data_i   => ibus_data,
         dbus_cyc_o    => dbus_cyc,
         dbus_stb_o    => dbus_stb,
         dbus_stall_i  => dbus_stall,
         dbus_ack_i    => dbus_ack,
         dbus_we_o     => dbus_we,
         dbus_addr_o   => dbus_addr,
         dbus_data_o   => dbus_wdata,
         dbus_data_i   => dbus_rdata,
         pause_i       => cpu_pause,
         paused_o      => cpu_paused,
         brk_addr_i    => brk_addr,
         brk_en_i      => brk_en,
         wch_addr_i    => wch_addr,
         wch_en_i      => wch_en,
         wch_hit_o     => wch_hit,
         wch_pc_o      => wch_pc,
         reg_we_i      => reg_we,
         reg_idx_i     => reg_idx,
         reg_data_i    => reg_data,
         halted_o      => cpu_halted,
         halt_reason_o => cpu_why,
         instret_o     => cpu_instret,
         regs_o        => cpu_regs,
         retire_o      => cpu_retire,
         stats_o       => cpu_stats
      ); -- i_core

   cpu_started <= not cpu_hold and not cpu_halted;
   cpu_running <= cpu_started and not cpu_paused;
   running_o   <= cpu_running;
   paused_o    <= cpu_paused;
   halted_o    <= cpu_halted;

   gen_regs : for n in 0 to 15 generate
      cpu_regs_flat(32 * n + 31 downto 32 * n) <= cpu_regs(n);
   end generate gen_regs;

   halt_reason <= halt_code(cpu_why);


   ---------------------------------------------------------------------------
   -- Data bus and link: memory port B and the I/O registers
   ---------------------------------------------------------------------------

   -- The core's request is taken in a cycle with no stall. The MPU's stall
   -- holds the core while it computes a result that the core reads.
   dbus_stall <= link_owns or bus_wait or dev_busy or clearing or dev_stall;
   dbus_ack   <= (srv_ack or dev_core_ack) and dbus_cyc;

   -- The link owns port B while the core is held, halted, or paused. Its
   -- request waits while a device is busy, owes the core an acknowledge, or
   -- the MPU stalls, and is then taken.
   link_owns  <= cpu_hold or cpu_halted or cpu_paused;
   link_stall <= not link_owns or dev_busy or core_owed or dev_stall or clearing or bus_wait;
   link_take  <= link_cyc and link_stb and not link_stall;

   -- A request of the core in reset is dropped: it is not taken, whatever it
   -- is, though the core's registered request may still show in the first
   -- cycle of a hold.
   core_take <= dbus_cyc and dbus_stb and not dbus_stall and not cpu_rst;
   core_dev  <= '1' when core_take = '1' and is_dev(dbus_addr) else
                '0';
   link_dev  <= '1' when link_take = '1' and is_dev(link_addr) else
                '0';
   core_buf  <= '1' when is_buf(dbus_addr) else
                '0';
   link_buf  <= '1' when is_buf(link_addr) else
                '0';

   -- The link's and the core's requests are never taken in the same cycle
   -- (f_link_take), nor while the memory is cleared. The address is the
   -- link's while it owns port B, when the core's request is stalled, so it
   -- does not wait for the stall, and the memory's address does not either.
   bus_take  <= link_take or core_take;
   bus_addr  <= link_addr when link_owns = '1' else
                dbus_addr;
   bus_we    <= link_we when link_owns = '1' else
                dbus_we;
   bus_wdata <= link_wdata when link_owns = '1' else
                dbus_wdata;
   mem_stb   <= '1' when bus_take = '1' and not is_io(bus_addr) and not is_fnt(bus_addr) and
                         not is_vid(bus_addr) and not is_key(bus_addr) and
                         not is_sto(bus_addr) else
                '0';

   -- A console read returns the byte in bits 7..0 and bit 8 set (the header,
   -- 0xFFFFFF00).
   dbus_rdata <= gate(rd_io, rd_src(0)) or
                 gate(mem_rdata_ram, rd_src(1)) or
                 gate(mem_rdata_rom, rd_src(2)) or
                 gate(mem_rdata_scr, rd_src(3)) or
                 gate(X"00000" & "0001" & rx_q, rd_src(4)) or
                 gate(dev_rdata, rd_src(5));

   p_dbus : process (clk_i)

      -- The next tx_wait, fnt_rd, and win_rd, for bus_wait
      variable tx_wait_v : std_logic;
      variable fnt_rd_v  : std_logic;
      variable win_rd_v  : std_logic;
      -- The next late_link, which a read of the link that waits keeps from
      -- the drop of the core's requests in reset
      variable late_link_v : std_logic;

      -- Serve one request. link is true for the link's.
      procedure serve(link  : boolean;
                      addr  : std_logic_vector(31 downto 0);
                      we    : std_logic;
                      wdata : std_logic_vector(31 downto 0)) is
      begin
         rd_src <= C_SRC_IO;
         rd_io  <= (others => '0');
         if (is_fnt(addr) or is_vid(addr)) and we = '0' then
            -- The fonts and the block for video return the word in the next
            -- cycle, which goes to rd_io then, and is acknowledged in the
            -- cycle after.
            fnt_rd_v := '1';
            late_vid <= '0';
            if is_vid(addr) then
               late_vid <= '1';
            end if;
            late_link_v := '0';
            if link then
               late_link_v := '1';
            end if;
            return;
         elsif is_win(addr) and we = '0' then
            -- The memory has taken the request (mem_stb). The byte or the
            -- halfword of its word comes a LUT level later than the word,
            -- too late for the core in the next cycle, so it goes to rd_io
            -- then, and is acknowledged in the cycle after, as the fonts'.
            win_rd_v  := '1';
            late_link_v := '0';
            if link then
               late_link_v := '1';
            end if;
            return;
         elsif is_fnt(addr) or is_vid(addr) then
            -- The fonts or the block for video have taken the write
            -- (fnt_we_o, vid_we_o), or it is dropped.
            null;
         elsif is_key(addr) then
            -- The keys held down, 32 to a word, and the signature; the
            -- other words read 0. The link's write to the keys sets the
            -- host's, and any other write is dropped. So are the
            -- joysticks, five switches to a word, and their signature.
            if we = '1' and link and addr(7 downto 3) = "00000" then
               for i in 0 to 7 loop
                  if addr(2 downto 0) = std_logic_vector(to_unsigned(i, 3)) then
                     host_keys(32 * i + 31 downto 32 * i) <= wdata;
                  end if;
               end loop;
            elsif we = '0' and addr(7 downto 3) = "00000" then
               rd_io <= key_word(keys, addr(2 downto 0));
            elsif we = '0' and addr(7 downto 0) = X"08" then
               rd_io <= C_KEY_SIG;
            elsif addr(7 downto 0) = X"10" then
               if we = '0' then
                  rd_io(4 downto 0) <= joy(4 downto 0);
               elsif link then
                  host_joy(4 downto 0) <= wdata(4 downto 0);
               end if;
            elsif addr(7 downto 0) = X"11" then
               if we = '0' then
                  rd_io(4 downto 0) <= joy(9 downto 5);
               elsif link then
                  host_joy(9 downto 5) <= wdata(4 downto 0);
               end if;
            elsif we = '0' and addr(7 downto 0) = X"12" then
               rd_io <= C_JOY_SIG;
            end if;
         elsif is_sto(addr) and not is_buf(addr) then
            -- The reserved words of the block for storage read 0, and a
            -- write is dropped.
            null;
         elsif not is_io(addr) and not is_buf(addr) then
            -- The memory has taken the request (mem_stb), and returns its
            -- word in the next cycle, from the memory of mem_b_mem.
            rd_src <= "00" & mem_b_mem & '0';
         elsif is_dev(addr) and not link then
            -- A device has taken the core's request (core_dev), and it
            -- acknowledges it, with its word.
            rd_src <= C_SRC_DEV;
            return;
         elsif is_dev(addr) then
            -- The devices have latched the link's request (link_dev), which
            -- is acknowledged when the device acknowledges it.
            return;
         elsif addr = C_UART_DATA and we = '1' and not link then
            if cpu_tx_valid = '1' and cpu_tx_ready = '0' then
               -- The byte before still waits. The core may drop its request
               -- once it is taken, so the byte is kept until it can go.
               tx_wait_v    := '1';
               tx_wait_data <= wdata(7 downto 0);
               return;
            end if;
            cpu_tx_data  <= wdata(7 downto 0);
            cpu_tx_valid <= '1';
         elsif addr = C_UART_DATA and link then
            -- A link read returns 0 and takes no byte, and a write is
            -- dropped (DEBUG.md §3).
            null;
         elsif addr = C_UART_DATA and we = '0' then
            if rx_empty = '0' then
               -- rx_take takes the byte, and it comes from rx_q in the next
               -- cycle.
               rd_src <= C_SRC_RX;
            elsif link_eoi = '1' then
               rd_io(9) <= '1';
            end if;
         elsif addr = C_FRAME then
            -- The frame counter, which drops a write
            if we = '0' then
               rd_io <= frame_cnt;
            end if;
         elsif addr = C_READ_COUNT and link then
            -- A link read returns 0 and does not count, and a write is
            -- dropped (DEBUG.md §3).
            null;
         elsif addr = C_READ_COUNT then
            -- As in the emulator: a write sets the count, and a read
            -- returns it and counts.
            if we = '1' then
               read_count <= wdata;
            else
               rd_io      <= read_count;
               read_count <= read_count + 1;
            end if;
         elsif addr(31 downto 3) = C_SCR_REGS_BASE then
            -- The screen's registers, which take a write themselves (sreg_stb)
            if we = '0' then
               rd_io <= sreg_rdata;
            end if;
         elsif addr(31 downto 4) = C_BRD_BASE then
            -- The board's devices, which take a write themselves (brd_stb)
            if we = '0' then
               rd_io <= brd_rdata;
            end if;
         end if;
         if link then
            link_ack <= '1';
         else
            srv_ack <= '1';
         end if;
      end procedure serve;

   begin
      if rising_edge(clk_i) then
         srv_ack   <= '0';
         link_ack  <= '0';
         tx_wait_v := tx_wait;
         fnt_rd_v  := fnt_rd;
         win_rd_v  := win_rd;
         late_link_v := late_link;

         if cpu_tx_valid = '1' and cpu_tx_ready = '1' then
            cpu_tx_valid <= '0';
         end if;

         if fnt_rd = '1' or win_rd = '1' then
            -- The word of the fonts, or of the byte window, from a
            -- register, so that their logic is not on the paths from the
            -- RAM to the core
            fnt_rd_v := '0';
            win_rd_v := '0';
            rd_src   <= C_SRC_IO;
            if fnt_rd = '1' and late_vid = '1' then
               rd_io <= vid_rdata_i;
            elsif fnt_rd = '1' then
               rd_io <= X"0000" & fnt_rdata_i;
            else
               rd_io <= mem_rdata_win;
            end if;
            if late_link = '1' then
               link_ack <= '1';
            else
               srv_ack <= '1';
            end if;
         elsif dev_busy = '1' then
            if dev_link_ack = '1' then
               rd_src   <= C_SRC_IO;
               rd_io    <= dev_rdata;
               link_ack <= '1';
            end if;
         elsif clearing = '1' or clr_start = '1' then
            -- The link asks for a clear, with the core held: the screen's
            -- registers now (clr_start), then every word of the memory,
            -- which src/mem.vhd writes meanwhile.
            null;
         elsif link_take = '1' then
            serve(true, link_addr, link_we, link_wdata);
         elsif tx_wait = '1' then
            if cpu_tx_valid = '0' or cpu_tx_ready = '1' then
               cpu_tx_data  <= tx_wait_data;
               cpu_tx_valid <= '1';
               tx_wait_v    := '0';
               srv_ack      <= '1';
            end if;
         elsif core_take = '1' then
            serve(false, dbus_addr, dbus_we, dbus_wdata);
         end if;

         -- A request of the core in reset is dropped.
         if cpu_rst = '1' then
            srv_ack <= '0';
            tx_wait_v := '0';
            if late_link_v = '0' then
               fnt_rd_v := '0';
               win_rd_v := '0';
            end if;
         end if;

         if rst_i = '1' then
            fnt_rd_v     := '0';
            win_rd_v     := '0';
            link_ack     <= '0';
            cpu_tx_valid <= '0';
            read_count   <= (others => '0');
            host_keys    <= (others => '0');
            host_joy     <= (others => '0');
         end if;

         tx_wait  <= tx_wait_v;
         fnt_rd   <= fnt_rd_v;
         win_rd   <= win_rd_v;
         late_link <= late_link_v;
         -- A write to the ROM has its port B in the next cycle (mem.vhd)
         bus_wait <= tx_wait_v or fnt_rd_v or win_rd_v or mem_rom_wr;
      end if;
   end process p_dbus;

   -- A byte for the core goes into its FIFO while the core runs or is
   -- paused. The FIFO drops it when it is full. A read of the console
   -- by the core takes the oldest byte, in the cycle that serves it: the
   -- cycle that accepts the request. The FIFO is in reset while the core is
   -- held, so a program starts with no input.
   rx_wr_en <= in_valid and cpu_started;
   rx_take  <= '1' when core_take = '1' and
                        dbus_addr = C_UART_DATA and dbus_we = '0' else
               '0';

   i_rx_fifo : entity work.rx_fifo
      generic map (
         G_ADDR_BITS => C_RX_FIFO_BITS
      )
      port map (
         clk_i     => clk_i,
         rst_i     => cpu_rst,
         wr_en_i   => rx_wr_en,
         wr_data_i => in_data,
         full_o    => open,
         free_o    => rx_free,
         rd_en_i   => rx_take,
         empty_o   => rx_empty,
         rd_data_o => rx_q
      ); -- i_rx_fifo


   ---------------------------------------------------------------------------
   -- The math unit (DEVICES.md §2), the performance counters (§3), the
   -- fetch statistics, the SD card controller (§5), the
   -- network station (§6), the port for Ethernet frames (§7), the FPU
   -- (§11), and the sound (§12) from
   -- nice_cpu, in src/devices.vhd. They are reset with the system, and all
   -- but the station also when the core starts, as the emulator's are when
   -- it starts.
   ---------------------------------------------------------------------------

   i_devices : entity work.devices
      generic map (
         G_CLOCK_HZ     => G_CLOCK_HZ,
         G_SD_SLOTS     => G_SD_SLOTS,
         G_SD_DETECT    => G_SD_DETECT,
         G_SD_POWER     => G_SD_POWER,
         G_SD_HOLD_ACK  => G_SD_HOLD_ACK,
         G_SD_SLOW_HZ   => G_SD_SLOW_HZ,
         G_ETH_HOLD_ACK => G_ETH_HOLD_ACK,
         G_ETH_MAC      => G_ETH_MAC,
         G_SOUND        => G_SOUND,
         G_SOUND_INTERP => G_SOUND_INTERP,
         G_FPU_FREE     => G_FORMAL
      )
      port map (
         clk_i             => clk_i,
         rst_i             => rst_i,
         hold_i            => cpu_hold,
         run_i             => cpu_running,
         instret_i         => cpu_instret,
         events_i          => cpu_stats,
         retire_i          => cpu_retire,
         dbus_stb_i        => dbus_stb,
         dbus_we_i         => dbus_we,
         dbus_stall_i      => dbus_stall,
         core_cyc_i        => dbus_cyc,
         core_stb_i        => core_dev,
         core_we_i         => dbus_we,
         core_addr_i       => dbus_addr(7 downto 0),
         core_buf_i        => core_buf,
         core_wdata_i      => dbus_wdata,
         core_ack_o        => dev_core_ack,
         link_stb_i        => link_dev,
         link_we_i         => link_we,
         link_addr_i       => link_addr(7 downto 0),
         link_buf_i        => link_buf,
         link_wdata_i      => link_wdata,
         link_ack_o        => dev_link_ack,
         rdata_o           => dev_rdata,
         busy_o            => dev_busy,
         owed_o            => core_owed,
         stall_o           => dev_stall,
         sd_clk_o          => sd_clk_o,
         sd_cmd_o          => sd_cmd_o,
         sd_dat3_o         => sd_dat3_o,
         sd_dat0_i         => sd_dat0_i,
         sd_cd_n_i         => sd_cd_n_i,
         sd_wp_i           => sd_wp_i,
         sd_pwr_n_o        => sd_pwr_n_o,
         eth_rx_i          => eth_rx_i,
         eth_rx_bad_i      => eth_rx_bad_i,
         eth_tx_i          => eth_tx_i,
         net_on_i          => net_on_i,
         net_port_i        => std_logic_vector(to_unsigned(G_TCP_PORT, 16)),
         eth_ip_o          => eth_ip_o,
         eth_mac_o         => eth_mac_o,
         eth_enable_o      => eth_enable_o,
         eth_enable_done_i => eth_enable_done_i,
         eth_q_start_i     => eth_q_start_i,
         eth_q_we_i        => eth_q_we_i,
         eth_q_addr_i      => eth_q_addr_i,
         eth_q_data_i      => eth_q_data_i,
         eth_q_done_i      => eth_q_done_i,
         eth_q_len_i       => eth_q_len_i,
         eth_tx_start_o    => eth_tx_start_o,
         eth_tx_len_o      => eth_tx_len_o,
         eth_tx_addr_i     => eth_tx_addr_i,
         eth_tx_data_o     => eth_tx_data_o,
         eth_tx_done_i     => eth_tx_done_i,
         snd_left_o        => snd_left_o,
         snd_right_o       => snd_right_o,
         entropy_i         => entropy,
         noise_i           => noise_i,
         random_o          => random_o
      ); -- i_devices

   -- The sources of the generator of random numbers (devices.vhd), each in
   -- the clock domain of clk_i: the board's, SDA, the switches, and the
   -- buttons; bit 0 of the counts of frames, which changes as a frame
   -- comes; a key; and the UART's input
   entropy <= brd_entropy & eth_rx_bad_i(0) & eth_rx_i(0) & kbd_valid_i & uart_rxd_i;

   -- The memory: the RAM, the ROM, and the screen, on the instruction bus
   -- and on port B, and the clear. A display keeps its own copy of the
   -- screen, from the writes given out on scr_*_o.
   i_mem : entity work.mem
      generic map (
         G_RAM_ADDR_BITS => G_RAM_ADDR_BITS,
         G_SCR_ADDR_BITS => C_SCR_BITS,
         G_ROM_FILE      => G_ROM_FILE,
         G_ROM_ADDR_BITS => G_ROM_ADDR_BITS,
         G_ROM_WRITE     => G_ROM_WRITE,
         G_ROM_BASIC     => G_ROM_BASIC,
         G_RAM_ANY       => G_FORMAL
      )
      port map (
         clk_i        => clk_i,
         rst_i        => rst_i,
         rom_hidden_i => rom_hidden,
         link_i       => link_owns,
         rom_wr_o     => mem_rom_wr,
         core_rst_i   => cpu_rst,
         ibus_cyc_i   => ibus_cyc,
         ibus_stb_i   => ibus_stb,
         ibus_addr_i  => ibus_addr,
         ibus_ack_o   => core_iack,
         ibus_data_o  => ibus_data,
         stb_i        => mem_stb,
         we_i         => bus_we,
         addr_i       => bus_addr,
         wdata_i      => bus_wdata,
         rdata_o      => mem_rdata,
         rdata_win_o  => mem_rdata_win,
         b_mem_o      => mem_b_mem,
         rdata_ram_o  => mem_rdata_ram,
         rdata_rom_o  => mem_rdata_rom,
         rdata_scr_o  => mem_rdata_scr,
         clear_i      => clr_start,
         clearing_o   => mem_clearing,
         clear_done_o => open,
         scr_we_o     => scr_we_o,
         scr_addr_o   => scr_addr_o,
         scr_data_o   => scr_data_o
      ); -- i_mem

   -- The board's devices, which take the request served, when it is theirs
   brd_stb <= '1' when bus_take = '1' and bus_addr(31 downto 4) = C_BRD_BASE else
              '0';

   i_board_io : entity work.board_io
      generic map (
         G_BOARD_IO      => G_BOARD_IO,
         G_I2C           => G_I2C,
         G_RAM_WORDS     => 2 ** G_RAM_ADDR_BITS,
         G_CLOCK_HZ      => G_CLOCK_HZ,
         G_UART_BAUDRATE => G_UART_BAUDRATE
      )
      port map (
         clk_i       => clk_i,
         rst_i       => rst_i,
         stb_i       => brd_stb,
         we_i        => bus_we,
         addr_i      => bus_addr(3 downto 0),
         wdata_i     => bus_wdata,
         rdata_o     => brd_rdata,
         led_o       => brd_led_o,
         rgb0_o      => brd_rgb0_o,
         rgb1_o      => brd_rgb1_o,
         seg_o       => brd_seg_o,
         btn_i       => brd_btn_i,
         sw_i        => brd_sw_i,
         uart_baud_o => uart_baud_o,
         uart_div_o  => uart_div,
         i2c_scl_o   => i2c_scl_o,
         i2c_sda_o   => i2c_sda_o,
         i2c_scl_i   => i2c_scl_i,
         i2c_sda_i   => i2c_sda_i,
         entropy_o   => brd_entropy
      ); -- i_board_io

   -- The screen's registers, which take the request served, when it is
   -- theirs, and are cleared at the start of a clear of the memory. The
   -- link makes no request while it asks for a clear (contract f of
   -- debug_link.vhd), and the core is held, so a clear never meets a
   -- request (f_clr_alone).
   sreg_stb  <= '1' when bus_take = '1' and bus_addr(31 downto 3) = C_SCR_REGS_BASE else
                '0';
   clr_start <= link_clear and not clr_done and not clearing and not dev_busy;

   -- The fonts take the address of port B in every cycle, and a write that
   -- is served, which they drop in the ROM. The clear writes 0 to the font
   -- RAM, a word in each cycle, beside the clear of the memory, and is done
   -- when both are.
   fnt_we_o    <= '1' when fnt_clearing = '1' or
                           (bus_take = '1' and bus_we = '1' and is_fnt(bus_addr)) else
                  '0';
   fnt_addr_o  <= '0' & fnt_clr_addr when fnt_clearing = '1' else
                  bus_addr(13 downto 0);
   fnt_wdata_o <= (others => '0') when fnt_clearing = '1' else
                  bus_wdata(15 downto 0);

   -- The block for video likewise, cleared beside the font RAM, a word in
   -- each cycle, 32768 cycles, and then the 8192 words of the
   -- high-resolution mode; vid_mem.vhd drops a write to a reserved word
   vid_we_o    <= '1' when vid_clearing = '1' or
                           (bus_take = '1' and bus_we = '1' and is_vid(bus_addr)) else
                  '0';
   vid_addr_o  <= vid_clr_addr when vid_clearing = '1' else
                  bus_addr(17) & bus_addr(14 downto 0);
   vid_wdata_o <= (others => '0') when vid_clearing = '1' else
                  bus_wdata;

   -- The frame counter counts each toggle of frame_i, after a synchronizer
   -- from the display's clock domain. The constraints of the boards bound
   -- the path from the display's clock (synth/mega65/mega65.xdc). The keys
   -- held down and the joysticks, in the system clock domain already, are
   -- registered here, with the host's.
   p_frame : process (clk_i)
   begin
      if rising_edge(clk_i) then
         keys    <= kbd_keys_i or host_keys;
         joy     <= joy_i or host_joy;
         frame_s <= frame_s(1 downto 0) & frame_i;
         if frame_s(2) /= frame_s(1) then
            frame_cnt <= frame_cnt + 1;
         end if;
         if rst_i = '1' then
            frame_cnt <= (others => '0');
         end if;
      end if;
   end process p_frame;

   clr_done <= clearing_d and not clearing;

   p_fnt_clear : process (clk_i)
   begin
      if rising_edge(clk_i) then
         clearing_d <= clearing;
         if clr_start = '1' then
            clearing <= '1';
         elsif mem_clearing = '0' and fnt_clearing = '0' and vid_clearing = '0' then
            clearing <= '0';
         end if;
         if vid_clearing = '1' then
            vid_clr_addr <= vid_clr_addr + 1;
            if vid_clr_addr = C_VID_LAST then
               vid_clearing <= '0';
            end if;
         elsif clr_start = '1' and G_BITMAP then
            vid_clearing <= '1';
            vid_clr_addr <= (others => '0');
         end if;
         if fnt_clearing = '1' then
            fnt_clr_addr <= fnt_clr_addr + 1;
            if and(fnt_clr_addr) = '1' then
               fnt_clearing <= '0';
            end if;
         elsif clr_start = '1' then
            fnt_clearing <= '1';
            fnt_clr_addr <= (others => '0');
         end if;

         if rst_i = '1' then
            fnt_clearing <= '0';
            vid_clearing <= '0';
            clearing     <= '0';
            clearing_d   <= '0';
         end if;
      end if;
   end process p_fnt_clear;

   i_scr_regs : entity work.scr_regs
      generic map (
         G_SCR_ADDR_BITS => C_SCR_BITS,
         G_BITMAP        => G_BITMAP,
         G_SPRITES       => G_SPRITES,
         G_HIRES         => G_HIRES
      )
      port map (
         clk_i      => clk_i,
         rst_i      => rst_i,
         clear_i    => clr_start,
         stb_i      => sreg_stb,
         we_i       => bus_we,
         addr_i     => bus_addr(3 downto 0),
         wdata_i    => bus_wdata,
         rdata_o    => sreg_rdata,
         ctl_we_o   => scr_ctl_we_o,
         cur_x_o    => scr_cur_x_o,
         cur_y_o    => scr_cur_y_o,
         cur_mode_o => scr_cur_mode_o,
         offs_o     => scr_offs_o,
         fnt_ram_o  => scr_fnt_ram_o,
         mode_o     => scr_mode_o
      ); -- i_scr_regs


   ---------------------------------------------------------------------------
   -- UART and the debug link (DEBUG.md). The link sends the answers, the
   -- notices, and the core's console bytes, and passes the host's console
   -- bytes to the core's input while it runs.
   ---------------------------------------------------------------------------

   i_uart_serdes : entity work.uart_serdes
      generic map (
         G_DIVISOR => (G_CLOCK_HZ + G_UART_BAUDRATE / 2) / G_UART_BAUDRATE,
         G_QUIET   => G_CLOCK_HZ / 1000
      )
      port map (
         clk_i      => clk_i,
         rst_i      => rst_i,
         div_i      => uart_div,
         tx_valid_i => ser_tx_valid,
         tx_ready_o => ser_tx_ready,
         tx_data_i  => ser_tx_data,
         rx_valid_o => ser_rx_valid,
         rx_ready_i => ser_rx_ready,
         rx_data_o  => ser_rx_data,
         rx_break_o => ser_rx_break,
         uart_tx_o  => uart_txd_o,
         uart_rx_i  => uart_rxd_i
      ); -- i_uart_serdes

   -- The link's bytes go to the TCP connection while there is one, else
   -- to the UART; the other's are dropped, and so is its break.
   mux_rx_valid   <= net_rx_valid_i when net_on_i = '1' else
                     ser_rx_valid;
   mux_rx_data    <= net_rx_data_i when net_on_i = '1' else
                     ser_rx_data;
   mux_rx_break   <= net_rx_break_i when net_on_i = '1' else
                     ser_rx_break;
   mux_rx_renew   <= net_rx_renew_i and net_on_i;
   ser_rx_ready   <= mux_rx_ready or net_on_i;
   net_rx_ready_o <= mux_rx_ready or not net_on_i;
   ser_tx_data    <= lnk_tx_data;
   net_tx_data_o  <= lnk_tx_data;
   ser_tx_valid   <= lnk_tx_valid and not net_on_i;
   net_tx_valid_o <= lnk_tx_valid and net_on_i;
   lnk_tx_ready   <= net_tx_ready_i when net_on_i = '1' else
                     ser_tx_ready;

   -- The register stage: a byte is taken when the stage is empty or its
   -- byte goes, unless a break or a renewal waits or comes; the break
   -- goes once the byte before it has, and the renewal once the byte and
   -- the break before it have, so that the link sees them in the order
   -- of the line (DEBUG.md §7), with the next byte a cycle after the
   -- renewal at the earliest.
   mux_rx_ready <= '1' when (lnk_rx_valid = '0' or lnk_rx_ready = '1') and
                            lnk_rx_wait = '0' and lnk_rx_rwait = '0' and
                            mux_rx_break = '0' and mux_rx_renew = '0' else
                   '0';
   lnk_rx_break <= lnk_rx_wait and not lnk_rx_valid;
   lnk_rx_renew <= lnk_rx_rwait and not lnk_rx_wait and not lnk_rx_valid;

   p_lnk_rx : process (clk_i)
   begin
      if rising_edge(clk_i) then
         if lnk_rx_ready = '1' then
            lnk_rx_valid <= '0';
         end if;
         if mux_rx_valid = '1' and mux_rx_ready = '1' then
            lnk_rx_valid <= '1';
            lnk_rx_data  <= mux_rx_data;
         end if;

         if mux_rx_break = '1' then
            lnk_rx_wait <= '1';
         elsif lnk_rx_break = '1' then
            lnk_rx_wait <= '0';
         end if;
         if mux_rx_renew = '1' then
            lnk_rx_rwait <= '1';
         elsif lnk_rx_renew = '1' then
            lnk_rx_rwait <= '0';
         end if;

         if rst_i = '1' then
            lnk_rx_valid <= '0';
            lnk_rx_wait  <= '0';
            lnk_rx_rwait <= '0';
         end if;
      end if;
   end process p_lnk_rx;

   free <= (15 downto C_RX_FIFO_BITS + 1 => '0') & rx_free;

   i_debug_link : entity work.debug_link
      generic map (
         G_TIMEOUT   => G_CLOCK_HZ / 10,
         G_WAIT      => G_CLOCK_HZ / 1_000_000 * G_LINK_WAIT_US,
         G_HAS_ROM   => G_ROM_FILE /= "",
         G_BOOT_HELD => not G_CPU_RUN_AT_RESET,
         G_BREAKS    => G_BREAKS,
         G_WATCHES   => G_WATCHES
      )
      port map (
         clk_i          => clk_i,
         rst_i          => rst_i,
         rx_valid_i     => lnk_rx_valid,
         rx_ready_o     => lnk_rx_ready,
         rx_data_i      => lnk_rx_data,
         rx_break_i     => lnk_rx_break,
         rx_resume_i    => lnk_rx_renew,
         rx_flow_i      => net_on_i,
         tx_valid_o     => lnk_tx_valid,
         tx_ready_i     => lnk_tx_ready,
         tx_data_o      => lnk_tx_data,
         con_valid_i    => cpu_tx_valid,
         con_ready_o    => cpu_tx_ready,
         con_data_i     => cpu_tx_data,
         con_in_valid_o => link_in_valid,
         con_in_data_o  => link_in_data,
         free_i         => free,
         eoi_o          => link_eoi,
         hold_o         => cpu_hold,
         rom_hide_o     => rom_hidden,
         clear_o        => link_clear,
         clear_done_i   => clr_done,
         halted_i       => cpu_halted,
         halt_reason_i  => halt_reason,
         pause_o        => cpu_pause,
         paused_i       => cpu_paused,
         regs_i         => cpu_regs_flat,
         side_valid_i   => dbg_valid_i,
         side_we_i      => dbg_we_i,
         side_addr_i    => dbg_addr_i,
         side_data_i    => dbg_wdata_i,
         side_done_o    => dbg_done_o,
         side_err_o     => dbg_err_o,
         side_data_o    => dbg_rdata_o,
         brk_addr_o     => brk_addr,
         brk_en_o       => brk_en,
         wch_addr_o     => wch_addr,
         wch_en_o       => wch_en,
         wch_hit_i      => wch_hit,
         wch_pc_i       => wch_pc,
         reg_we_o       => reg_we,
         reg_idx_o      => reg_idx,
         reg_data_o     => reg_data,
         wb_cyc_o       => link_cyc,
         wb_stb_o       => link_stb,
         wb_stall_i     => link_stall,
         wb_ack_i       => link_ack,
         wb_we_o        => link_we,
         wb_addr_o      => link_addr,
         wb_data_o      => link_wdata,
         wb_data_i      => dbus_rdata
      ); -- i_debug_link

   -- The input: a console byte from the link, or else a keyboard byte. While
   -- the core runs or is paused, a keyboard byte waits until the FIFO has
   -- room for two, so that a byte from the link, which the link sends only
   -- when the free space was not 0 a cycle earlier, finds room. Otherwise it
   -- is taken and dropped: while the core is held or halted. After the end
   -- of the line's input it still goes in (DEVICES.md §8).
   kbd_room <= '1' when rx_free >= 2 else
               '0';
   kbd_take <= kbd_valid_i and not link_in_valid and
               (not cpu_started or kbd_room);
   in_valid <= link_in_valid or kbd_take;
   in_data  <= link_in_data when link_in_valid = '1' else kbd_data_i;

   kbd_ready_o <= kbd_take;


   ---------------------------------------------------------------------------
   -- The checks of formal/nicemon.sby. The core's two buses are pipelined
   -- Wishbone, and nice_cpu's formal checks prove either core right for
   -- any slave that sends ACK only while CYC is high, and only for a
   -- request that waits. These check that this system is such a slave for
   -- the core and for the link, the devices included, that the link is
   -- served only while it owns port B, and that its reads and writes of the
   -- console and the read counter have no side effect (DEBUG.md §3).
   -- A read of memory, 0xFFFFFF80-8F, or 0xFFFFFF90-9F returns the word of
   -- src/mem.vhd, src/scr_regs.vhd, or src/board_io.vhd, whose own checks,
   -- in formal/mem.sby, formal/scr_regs.sby, and formal/board_io.sby,
   -- prove those words right.
   -- A request of the core waits from the cycle that accepts it until its
   -- ACK, or until the core is reset, which drops it. The pipelined core
   -- has several requests waiting on a bus, so f_ibus_wait and f_dbus_wait
   -- count them. The link has one request at a time.
   ---------------------------------------------------------------------------

   gen_formal : if G_FORMAL generate
      signal f_ibus_wait : natural range 0 to 15 := 0;
      signal f_dbus_wait : natural range 0 to 15 := 0;
      signal f_link_wait : std_logic := '0';
      signal f_rx_byte   : std_logic;
      signal f_rx_end    : std_logic;
      -- A request through windows 2 to 5
      signal f_win : std_logic;
      -- A link access of the console or the read counter
      signal f_link_con : std_logic;
      -- A request served of the block for video, and of the frame counter
      signal f_vid   : std_logic;
      signal f_frame : std_logic;
   begin

      p_wait : process (clk_i)
      begin
         if rising_edge(clk_i) then
            if ibus_cyc = '1' and ibus_stb = '1' and core_iack = '0' then
               f_ibus_wait <= f_ibus_wait + 1;
            elsif (ibus_cyc = '0' or ibus_stb = '0') and core_iack = '1' then
               f_ibus_wait <= f_ibus_wait - 1;
            end if;
            if dbus_cyc = '1' and dbus_stb = '1' and dbus_stall = '0' and dbus_ack = '0' then
               f_dbus_wait <= f_dbus_wait + 1;
            elsif (dbus_cyc = '0' or dbus_stb = '0' or dbus_stall = '1') and dbus_ack = '1' then
               f_dbus_wait <= f_dbus_wait - 1;
            end if;
            if link_take = '1' then
               f_link_wait <= '1';
            elsif link_ack = '1' then
               f_link_wait <= '0';
            end if;

            if cpu_rst = '1' then
               f_ibus_wait <= 0;
               f_dbus_wait <= 0;
            end if;
            if rst_i = '1' then
               f_link_wait <= '0';
            end if;
         end if;
      end process p_wait;

      -- A read of the console by the core takes a byte, or finds the FIFO
      -- empty after the end of the line's input
      f_rx_byte <= rx_take and not rx_empty;
      f_rx_end  <= rx_take and rx_empty and link_eoi;

      f_win      <= '1' when is_win(bus_addr) else
               '0';
      f_vid      <= '1' when bus_take = '1' and is_vid(bus_addr) else
                    '0';
      f_frame    <= '1' when bus_take = '1' and bus_addr = C_FRAME else
                    '0';
      f_link_con <= '1' when link_take = '1' and
                             (link_addr = C_UART_DATA or link_addr = C_READ_COUNT) else
                    '0';

      -- psl default clock is rising_edge(clk_i);

      -- The core's buses
      -- psl f_ibus_ack : assert always
      --    rst_i = '0' and core_iack = '1' -> ibus_cyc = '1' and f_ibus_wait /= 0;
      -- psl f_dbus_ack : assert always
      --    rst_i = '0' and dbus_ack = '1' -> dbus_cyc = '1' and f_dbus_wait /= 0;

      -- The link's port: one ACK for each request, while CYC is high, and a
      -- request only while the link owns port B and makes no clear
      -- psl f_link_ack : assert always
      --    rst_i = '0' and link_ack = '1' -> link_cyc = '1' and f_link_wait = '1';
      -- psl f_link_take : assert always
      --    link_take = '1' -> link_owns = '1' and core_take = '0' and clearing = '0';
      -- psl f_link_one : assert always
      --    rst_i = '0' and link_take = '1' -> f_link_wait = '0';

      -- The request served is that of the master that owns port B, whose
      -- address bus_addr and the memory take.
      -- psl f_bus_owner : assert always
      --    bus_take = '1' -> (link_take = '1') = (link_owns = '1');

      -- The link's read of the console or the read counter returns 0, and
      -- neither its read nor its write changes the input, the output, or
      -- the count. While the core is paused, a byte may come into the FIFO
      -- in the same cycle, which is not the link's doing.
      -- psl f_link_con_read : assert always
      --    {f_link_con and not link_we and not rst_i} |=>
      --    {rst_i = '1' or (link_ack = '1' and dbus_rdata = 0)};
      -- psl f_link_con_side : assert always
      --    {f_link_con and not rst_i} |=>
      --    {rst_i = '1' or (stable(read_count) and stable(cpu_tx_data) and
      --                     (stable(rx_empty) or prev(rx_wr_en) = '1'))};
      -- psl f_link_con_take : assert always f_link_con = '1' -> rx_take = '0';

      -- The core gets one acknowledge at a time, from here or from a
      -- device, whose own checks, in formal/devices.sby, prove that each
      -- answers a request.
      -- psl f_one_ack : assert always
      --    rst_i = '0' -> not (srv_ack = '1' and dev_core_ack = '1');

      -- The clear: the link hears that it is done only while it asks.
      -- psl f_clr_done : assert always rst_i = '0' and clr_done = '1' -> link_clear = '1';
      -- psl f_clr_alone : assert always clr_start = '1' -> bus_take = '0';

      -- The console's answer: a byte with bit 8, 0x200 at the end, or 0
      -- psl f_console : assert always
      --    {rx_take and not rst_i} |=>
      --    {rst_i = '1' or cpu_rst = '1' or
      --     (dbus_ack = '1' and dbus_rdata(31 downto 10) = 0 and
      --      dbus_rdata(8) = prev(f_rx_byte) and dbus_rdata(9) = prev(f_rx_end))};

      -- A read of memory, 0xFFFFFF80-8F, or 0xFFFFFF90-9F returns the word
      -- of the memory, the screen's registers, or the board's, which
      -- formal/mem.sby, formal/scr_regs.sby, and formal/board_io.sby prove
      -- right. The memory's word comes in the cycle after the request, and
      -- its byte or halfword through windows 2 to 5 in the cycle after that.
      -- psl f_mem_read : assert always
      --    {mem_stb and not bus_we and not rst_i and not f_win} |=>
      --    {rst_i = '1' or ((link_ack or srv_ack) = '1' and dbus_rdata = mem_rdata)};
      -- The link's read is answered also while the core is in reset.
      -- psl f_win_read : assert always
      --    {mem_stb and not bus_we and not rst_i and f_win and core_take} |=>
      --    {rst_i = '1' or (link_ack = '0' and srv_ack = '0' and bus_wait = '1');
      --     rst_i = '1' or prev(rst_i) = '1' or cpu_rst = '1' or prev(cpu_rst) = '1' or
      --     (srv_ack = '1' and dbus_rdata = prev(mem_rdata_win))};
      -- psl f_win_read_link : assert always
      --    {mem_stb and not bus_we and not rst_i and f_win and link_take} |=>
      --    {rst_i = '1' or (link_ack = '0' and srv_ack = '0' and bus_wait = '1');
      --     rst_i = '1' or prev(rst_i) = '1' or
      --     (link_ack = '1' and dbus_rdata = prev(mem_rdata_win))};
      -- psl c_win_read : cover {mem_stb and not bus_we and not rst_i and f_win and core_take; true; srv_ack};
      -- psl c_win_read_link : cover
      --    {mem_stb and not bus_we and not rst_i and f_win and link_take and cpu_rst; true; link_ack};
      -- psl f_sreg_read : assert always
      --    {sreg_stb and not bus_we and not rst_i} |=>
      --    {rst_i = '1' or ((link_ack or srv_ack) = '1' and dbus_rdata = prev(sreg_rdata))};
      -- psl f_brd_read : assert always
      --    {brd_stb and not bus_we and not rst_i} |=>
      --    {rst_i = '1' or ((link_ack or srv_ack) = '1' and dbus_rdata = prev(brd_rdata))};

      -- The block for video is not memory, and the frame counter reads its
      -- count, and only counts up by one, whatever is written to it.
      -- psl f_vid_mem : assert always f_vid = '1' -> mem_stb = '0';

      -- Only the link's write to 0xFFFC0000-07 and a reset change the
      -- host's keys, and the write sets its word.
      -- psl f_host_keep : assert always
      --    {rst_i = '0' and not (link_take = '1' and link_we = '1' and
      --     link_addr(31 downto 3) = X"FFFC000" & '0')} |=> {host_keys = prev(host_keys)};
      -- psl f_host_set : assert always
      --    {rst_i = '0' and link_take = '1' and link_we = '1' and link_addr = X"FFFC0002"} |=>
      --    {host_keys(95 downto 64) = prev(link_wdata)};
      -- The joysticks that the host holds likewise, at 0xFFFC0010-11.
      -- psl f_joy_keep : assert always
      --    {rst_i = '0' and not (link_take = '1' and link_we = '1' and
      --     link_addr(31 downto 1) = X"FFFC001" & "000")} |=> {host_joy = prev(host_joy)};
      -- psl f_joy_set : assert always
      --    {rst_i = '0' and link_take = '1' and link_we = '1' and link_addr = X"FFFC0011"} |=>
      --    {host_joy(9 downto 5) = prev(link_wdata(4 downto 0))
      --     and host_joy(4 downto 0) = prev(host_joy(4 downto 0))};
      -- psl f_frame_read : assert always
      --    {f_frame and not bus_we and not rst_i} |=>
      --    {rst_i = '1' or ((link_ack or srv_ack) = '1' and dbus_rdata = prev(frame_cnt))};
      -- psl f_frame_step : assert always
      --    {not rst_i} |=> {frame_cnt = prev(frame_cnt) or frame_cnt = prev(frame_cnt) + 1};
      -- psl c_frame_read : cover {f_frame and not bus_we and not rst_i; frame_cnt /= 0};
      -- psl c_hi_read : cover
      --    {f_vid = '1' and bus_addr(17) = '1' and bus_we = '0' and rst_i = '0'; true; link_ack or srv_ack};
      -- psl c_vid_read : cover {f_vid and not bus_we and not rst_i; true; link_ack or srv_ack};

      -- psl c_console : cover {f_rx_byte and not rst_i};
      -- psl c_console_end : cover {f_rx_end and not rst_i};
      -- psl c_tx_wait : cover {tx_wait and not rst_i};
      -- psl c_dev_core : cover {core_dev and not rst_i and not cpu_rst; dbus_ack};
      -- psl c_dev_link : cover {dev_busy and not rst_i; link_ack};
      -- psl c_core_mem : cover {mem_stb and core_take and not bus_we and not rst_i; srv_ack};
      -- psl c_link_mem : cover {link_take and not link_we and not rst_i; link_ack};
      -- psl c_link_con : cover {f_link_con and not rst_i};
      -- psl c_link_paused : cover
      --    {link_take and cpu_paused and not cpu_hold and not cpu_halted and not rst_i; link_ack};
      -- psl c_clear : cover {clearing and not rst_i};

      gen_formal_rom : if G_ROM_FILE /= "" generate
      begin
         -- The link shows the ROM. The covers here and in gen_formal_brd
         -- are unreachable without the ROM or the registers.
         -- psl c_rom_show : cover {rom_hidden and not rst_i; not rom_hidden and not rst_i};
      end generate gen_formal_rom;

      gen_formal_brd : if G_BOARD_IO generate
      begin
         -- psl c_brd_core : cover {brd_stb and core_take and bus_we and not rst_i};
         -- psl c_brd_link : cover {brd_stb and link_take and not bus_we and not rst_i; link_ack};
         -- psl c_brd_btn : cover {brd_stb = '1' and bus_we = '0' and bus_addr(3 downto 0) = X"5" and
         --                        brd_rdata /= 0 and rst_i = '0'};
         -- psl c_brd_none : cover {brd_stb = '1' and bus_addr(3 downto 0) = X"F" and rst_i = '0'};
      end generate gen_formal_brd;

      gen_formal_sd : if G_SD_SLOTS > 0 generate
      begin
         -- The core and the link reach the SD card controller.
         -- psl c_sd_core : cover
         --    {core_dev = '1' and dbus_addr(31 downto 4) = C_SD_BASE and rst_i = '0' and
         --     cpu_rst = '0'; dbus_ack = '1'};
         -- psl c_sd_link : cover
         --    {link_dev = '1' and link_addr(31 downto 4) = C_SD_BASE and rst_i = '0'; true[*];
         --     link_ack = '1'};

         -- The block of the buffer is the controller's, and not memory,
         -- and the reserved words after it read 0.
         -- psl f_buf_dev : assert always
         --    bus_take = '1' and bus_addr(31 downto 7) = X"FFFB00" & '0' ->
         --    mem_stb = '0' and (core_dev = '1' or link_dev = '1');
         -- psl f_sto_read : assert always
         --    {bus_take = '1' and bus_addr(31 downto 7) = X"FFFB00" & '1' and bus_we = '0' and
         --     rst_i = '0'} |=>
         --    {rst_i = '1' or ((link_ack or srv_ack) = '1' and dbus_rdata = 0)};
         -- psl c_buf_core : cover
         --    {core_dev = '1' and core_buf = '1' and rst_i = '0' and cpu_rst = '0'; dbus_ack = '1'};
         -- psl c_buf_link : cover
         --    {link_dev = '1' and link_buf = '1' and rst_i = '0'; true[*]; link_ack = '1'};
      end generate gen_formal_sd;

   end generate gen_formal;

end architecture synthesis;
