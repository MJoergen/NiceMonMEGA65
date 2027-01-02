-- Tests the NiceMon system (src/nicemon.vhd) through its UART, as a host
-- on the debug link of nice_cpu/doc/DEBUG.md would: it loads programs with
-- W packets, runs them on the core, and checks the console bytes and the
-- packets that come back.
--
-- PASS AND FAIL
-- Each check is an assert or a report with severity failure, which stops
-- GHDL with a nonzero exit status. The test ends with stop(0), so only a
-- run that passes every check exits with 0, and sim/Makefile prints PASS
-- for that and FAIL, with the log, for anything else. The step counts that
-- steps 4, 9, and 11 check are the generics G_HELLO_STEPS, G_EMU_STEPS,
-- G_RESERVED_STEPS, and G_BYTEWIN_STEPS, which sim/Makefile sets from
-- STEPS_HELLO, STEPS_EMU, STEPS_RESERVED, and STEPS_BYTEWIN. The event counters of DEVICES.md §3 that
-- step 4 checks after hello are G_HELLO_EVENTS, from EVENTS_HELLO. "make
-- -C sim check-steps" runs the same programs in niceemu and compares its
-- counts with those.
--
-- THEORY OF OPERATION
-- p_main sends packets and console bytes to the UART. p_uart_rx decodes the
-- UART output, and splits it as a host does: the console bytes go to
-- con_str, with ESC ESC as 0xFF, and each packet to pkt_str, from its tag
-- to its checksum and an LF. expect_con() checks the console bytes, and
-- wr(), check(), and expect_pkt() the packets. The checksums come from
-- pkt(), which the examples of DEBUG.md §8, worked out by hand there, check
-- first. A program that halts quickly may send its `h` before the `k` of
-- the write that started it; wr() keeps it for expect_halt(). The steps:
--
-- 1. The link's `b10` after reset, and the ROM, which holds G_ROM_FILE: the
--    core boots from it at reset, prints its greeting, and halts. Its stack
--    is in the RAM, at the top of the memory, for a push to the ROM is lost.
--    The ROM is at 0, read only, with the RAM above it; bit 3 of the
--    control register hides it, and shows it again; and the core boots from
--    it again when it is started with the ROM shown. BASIC's part,
--    0x300-0x7FF, which no single address bit marks, took the core's write before the core's write to the
--    monitor's part, the lock, and drops it after (rom.nasm), takes the
--    link's after it, also through a byte window, and stays locked
--    through a start and a reset. Every write to the shown ROM also writes
--    the RAM under it, a program's on a board (issue #238), as the link
--    sees too. While the ROM is shown, the RAM under it is at the RAM's
--    size plus its address, at its other repeats, and through the byte
--    windows, and the core runs code from there (rom.nasm, issue #210).
--    0xFFFFFF9D reads 0 and drops a write. From then on
--    the ROM is hidden, as the tools hide it, so the RAM is at 0 as in the
--    emulator. The version register reads 0x10, and the free space 16, the
--    whole FIFO. The network station at 0xFFFFFFB0 has its addresses after
--    reset, IP 0 and MAC 02:4E:49:43:45:00, which a write sets, its counts
--    at 0, and NET_STATUS with the port and no host; a start keeps the
--    addresses.
-- 2. Load G_HELLO_FILE with W packets, and read its first word back.
-- 3. The control register: the core is held in reset.
-- 4. Start the core. It prints "Hello, NICE!" and halts, and the link sends
--    `h01`: the control register shows the halted flag, the halt reason is
--    HALT, and the instruction counter holds the steps that niceemu prints
--    for the program (G_*_STEPS). The microsecond counter holds the cycle
--    counter's count over the cycles per microsecond, as the two stop in
--    the same cycle, and its high word is 0. The clock is 90 MHz, so the
--    check fails if G_CLOCK_HZ does not reach perf.vhd, whose default is
--    100 MHz.
-- 5. Hold the core, load G_ECHO_FILE, and start it. It echoes the bytes it
--    receives until a '.', which checks the console both ways: every byte
--    from 0x80 to 0xFF, 0xFF as ESC ESC, and a byte with a bad stop bit,
--    which must be dropped without losing the bytes after it. While it
--    runs, the link reads its debug registers, R15 among them, live: it
--    is in the loop that waits for a byte, and moves between reads
--    (DEBUG.md §6); and a read of memory gets
--    `e02`. Then a pause: the link sends `p`, before or after the `k` of
--    its write. While the core is paused, bit 4 of the control register
--    reads 1, the link reads the memory and R15, which points into the
--    program, the cycle counter and the running output stop, two reads
--    of the word of random numbers at 0xFFFFFF52 differ and are not 0,
--    two of the raw sample at 53 have two counts, a write of
--    R5 takes, and a console byte waits in the FIFO. When the core goes
--    on, it echoes the byte, a write of R5 gets `e04`, and after the halt
--    R5 holds the word written while paused.
-- 6. Hold the core, load G_FIFO_FILE, and start it. It waits before it
--    echoes, so the 17 bytes sent meanwhile pile up in the core's input
--    FIFO. The FIFO keeps the first 16, and the link drops the 17th and
--    sends `o`, so a '.' sent after them is echoed right after the 16th.
-- 7. Use the math unit from the link, and the clock of the time of day
--    (nice_cpu's DEVICES.md §10): not set after reset; set to 999990
--    microseconds before a second, it reads the next second 20
--    microseconds later, the seconds of the snapshot that the read of
--    CLOCK_USEC took, and "set". The words around it are still the
--    counters'. A clear of "set" keeps the time.
-- 8. Hold the core, load G_DEVICES_FILE, and run it. It uses the math unit,
--    the performance counters, and the floating-point unit (FPU), and
--    leaves the results in memory,
--    which the link reads back after the core has halted. It divides on
--    the FPU and reads the quotient while the command runs, so that the
--    reads wait, and leaves a square root there: the link reads it and
--    the FPU's status. The start
--    kept the clock and its "set", as only a reset of the system resets
--    it. The link reaches the sound (DEVICES.md §12): the synthesizer's
--    status, with its 0x2151, and a write that a sample takes from its
--    FIFO, and the sample player's rate, its status, and its reset by a
--    write of the status with bit 31, which sets the rate to 0; and 0D-0F
--    read 0.
-- 9a. Hold the core, load G_EMU_FILE, and run it. It writes the screen,
--    memory in the I/O range, and the read counter, and sets R5. The link
--    reads them back, and the registers, with the values that
--    "niceemu -d" prints for the same program. The math unit was reset
--    when the core started.
-- 9b. The link's reads of the console and the read counter return 0, and
--    its writes to them are dropped: G_COUNT_FILE, run next, reads the count that G_EMU_FILE left, as a start keeps it.
--    The fetch statistics still run, but stopped at the halt: two reads of
--    FS_CYCLES are equal. The link writes and reads the screen's
--    registers, which go out to the display, and the fonts: the character
--    ROM holds Spleen and the blocks and arrows at 0x80 to 0x99, which
--    0xFFFF at 0xFFFE3000 tells, and drops a write, the font RAM keeps
--    bits 15..0 of a word and leaves the RAM it aliases, and the font base
--    selects it. The mode word keeps 2, the bitmap mode, and 0x100 and
--    0x102, with the sprites, and 3 and 0x103, the high-resolution mode,
--    but not the chunky mode on the small screen; the last words of that
--    mode's picture, 0xFFFF8000-9FFF, keep all their bits and leave the
--    RAM they alias (issue #255); the
--    palette keeps bits 23..0 of a word and leaves the RAM it aliases, the
--    sprites' words keep the bits of DEVICES.md §13.1, and the reserved
--    words of the block for video read 0; and the frame counter counts the
--    toggles of frame_i, one every 2 us here, and drops a write (issues
--    #189 and #190).
--    The block for input reads the keys held down, 32 to a word, and the
--    signature, and its other words 0; the link's write to the keys sets
--    the host's, which read ORed with the keyboard's, and any other write
--    is dropped, and leaves the RAM it aliases (issues #191 and #216).
--    It writes and reads the board's registers (LEDs, RGB levels, display
--    segments), which go out, and reads the buttons and switches; the
--    read-only words and those that are not registers take no write.
-- 9c. Then G_COUNTERS_FILE reads through the core's data bus what the link
--    reads elsewhere: the fetch statistics, which the start cleared and the
--    program stops, so FS_CYCLES is small, the FS_CAUSE words sum to it, and
--    with the multi-cycle core only FS_CAUSE + 13 counts; the microsecond
--    counter, right after the cycle counter; the LEDs, which it writes; and
--    the buttons and switches; and the fonts, a row of the font RAM that
--    it writes and reads at once, a row of the ROM, which drops its write,
--    and the font base, which selects the RAM; and the keys held down, the
--    host's with the keyboard's, whose write it tries in vain. The start
--    kept the screen's and the board's registers, and the host's keys.
-- 10. Clear the memory: what the programs left is gone, the font RAM, the
--    font base, the mode word, the palette, and the sprites included, and
--    the core is held. The station keeps its
--    addresses. The clear ends the halt, so bit 1 and the halt reason read 0
--    (link version 5).
-- 11. Load G_RESERVED_FILE, and run it. It halts on a reserved control
--    word, which the halt reason and `h02` show, after the steps of niceemu.
--    Then G_BYTEWIN_FILE, which reads and writes through the byte windows
--    of nice_cpu's DEVICES.md §9: its registers and the words it wrote are
--    those of niceemu, after its steps. The link reads a byte and a
--    signed halfword through the windows, and writes a byte, which leaves
--    the rest of its word.
-- 12. Load G_BREAK_FILE, with breakpoint 0 at the address of its label READ,
--    an instruction that reads memory, and 1 at ROUTINE, the first of the
--    routine that it calls, and start it. The core stops at READ, the link
--    sends `x00`, bit 4 reads 1, and the stop register holds 0x100. A go on
--    stops at ROUTINE with `x01`. Then, with the breakpoints disabled, a go on
--    runs it to its halt, and the stop register reads 0. Then the four
--    watchpoints (link version 7): watchpoint 0 on the reads of 0x200
--    stops after READ with `w00`, R15 at the next instruction,
--    0xFFFFFFD6 at READ, and 0x200 in the stop register; watchpoint 1 on
--    the writes there stops after STORE, in the routine, with `w01`, and
--    0x201. Disabled, a go on runs to the halt, and 0xFFFFFFD6 and the
--    stop register read 0. A start stops at READ again.
-- 13. A clear ends the stop: the stop register reads 0.
-- 14. Load G_EOF_FILE, and run it. It echoes its input until the line's
--    input ends, which a break on the UART does, and halts with 0x200 in
--    R1. Console bytes sent after the halt are dropped.
-- 15. The keyboard input, a stream of bytes as kbd_m65_ascii.vhd sends them:
--    bytes typed while the core is held are dropped, and G_FIFO_FILE again,
--    with more bytes typed than its FIFO holds. None is lost, for the
--    keyboard waits. Then G_FIFO_FILE once more, with a break on the UART
--    while it runs: the host's bytes after the break are dropped, and the
--    keys still reach the program, which reads on at 0x200 and echoes
--    them (nice_cpu's DEVICES.md §8).
-- 16. The link over TCP, with the net_* ports driven as eth/eth_tcp.vhd
--    drives them: a host connects, and G_FIFO_FILE echoes its bytes over
--    TCP; its half-close is a break, after which its bytes are dropped;
--    the next connection renews the line's input, the link's resume
--    (DEBUG.md §7), and its bytes reach the program again; NET_STATUS has
--    bit 31 while the host is connected. Then a flood over TCP:
--    G_FIFO_FILE's 40 bytes and a '.' sent while it waits are
--    held back, not lost, as TCP holds the host back, and all echoed,
--    with no `o`. While it is paused, the 17th byte waits C_LINK_WAIT,
--    the link's G_WAIT, and is lost with one `o`; the bytes behind it
--    are lost at once, and a request after them is answered. A host
--    that leaves during the wait ends it at once, with the `o` on the
--    UART.
-- 17. Load G_SD_FILE, and run it, with an SD card in slot 0, a model of
--    one on the image G_SD_IMAGE (sd_card_model.vhd), and slot 1 empty.
--    The program is nice_cpu's emulator/test/sd.nasm for a card of 1024
--    sectors: Init, Read, and Write through the core, and the checks of
--    the registers that need no card. The controller holds the ACK of a
--    command until it ends, as nice_cpu's simulation does, so the program
--    takes niceemu's steps, G_SD_STEPS, and leaves the words that
--    "niceemu --sd0" leaves, among them those of the buffer as a block at
--    0xFFFB0000. Then the link reads the buffer while the core is halted,
--    through the chunks and the block, and writes the block.
-- 18. Load G_ETH_FILE, nice_cpu's emulator/test/eth.nasm, and run it
--    with the port for Ethernet frames and nice_cpu's simulation of its
--    station (hdl/sim/eth_sim.vhd), which gives the frames of
--    G_ETH_IN_FILE, test/eth.in, and writes those sent to
--    G_ETH_OUT_FILE, as niceemu's --eth-in and --eth-out do. The port
--    holds the ACK of a write that enables it or sends until the station
--    has served it, so the program takes niceemu's steps, G_ETH_STEPS,
--    and leaves the words of test/eth.expected. sim/Makefile compares the
--    frames sent with test/eth.frames.expected.
-- 19. The baud rate at 0xFFFFFF9F: it reads G_UART_BAUDRATE and drops a
--    value it does not take. A write of 2000000, after more than 1 ms of
--    quiet, is answered at the old rate, and so is a read until the UART
--    has sent nothing for 1 ms after the write; then the link answers at
--    2 Mbaud.
-- 20. A reset while G_ECHO_FILE runs: the link sends `b10` at
--    G_UART_BAUDRATE, the core boots from the ROM again, and the screen's
--    and the board's registers, the baud rate, the station's addresses,
--    and the breakpoints are cleared.
--
-- PARTS
-- The steps are six parts, which G_PART selects, so that sim/Makefile runs
-- them side by side: 1 to 9a and G_COUNT_FILE of 9b (part 1), the rest of
-- 9b to 11 (part 2), 12 to 16 (part 3), 17 (part 4), 18 (part 5), and 19
-- and 20 (part 6). Each part starts with the reset of step 1, the `b10`,
-- the ROM's greeting, and its halt; in parts 2 to 6 the link then writes
-- what part 1 leaves that they need: the station's addresses, the ROM's
-- word at 0x7FE, which rom.nasm copies to 0x901 at each boot, and the hold
-- with the ROM hidden. Each checks the sources of the random words that it
-- moves. G_PART = 0 runs the parts in order, one after another, as one
-- test.
--
-- The core's input FIFO has 16 bytes here, so that step 6 is short, and the
-- RAM, the ROM, and the screen are small, so that the clearing is.
--
-- The UART runs at a tenth of the clock rate, so that the test is fast,
-- but for step 19.
-- G_NICE says which core runs, for the check that only the multi-cycle core
-- passes.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

   use std.textio.all;
   use std.env.all;

library work;
   use work.font_pkg.all;

entity tb_nicemon is
   generic (
      G_HELLO_FILE     : string;
      G_ROM_FILE       : string;
      G_ECHO_FILE      : string;
      G_FIFO_FILE      : string;
      G_DEVICES_FILE   : string;
      G_EMU_FILE       : string;
      G_COUNT_FILE     : string;
      G_RESERVED_FILE  : string;
      G_BYTEWIN_FILE   : string;
      G_EOF_FILE       : string;
      G_COUNTERS_FILE  : string;
      G_BREAK_FILE     : string;
      G_SD_FILE        : string;
      -- The image of the card in slot 0, sim/Makefile's sd.img
      G_SD_IMAGE       : string;
      -- nice_cpu's eth.nasm, the frames it gets, and the file of the
      -- frames it sends
      G_ETH_FILE       : string;
      G_ETH_IN_FILE    : string;
      G_ETH_OUT_FILE   : string;
      -- The core, pipeline or multi, as NICE selects it
      G_NICE           : string;
      -- The steps that niceemu counts for hello, emu, reserved, bytewin,
      -- sd, and eth
      G_HELLO_STEPS    : natural;
      G_EMU_STEPS      : natural;
      G_RESERVED_STEPS : natural;
      G_BYTEWIN_STEPS  : natural;
      G_SD_STEPS       : natural;
      G_ETH_STEPS      : natural;
      -- The low words of the event counters that niceemu counts for hello:
      -- the data reads, stores, skips, jumps, and interrupts, in hex
      G_HELLO_EVENTS   : string;
      -- The part of the steps that runs, 1 to 6, or 0 for all of them, one
      -- after another (PARTS below)
      G_PART           : natural := 0
   );
end entity tb_nicemon;

architecture simulation of tb_nicemon is

   -- The Nexys4DDR's clock, not the default of perf.vhd, so that the
   -- microsecond counter shows that G_CLOCK_HZ reaches it
   constant C_CLOCK_HZ : natural := 90_000_000;
   constant C_PERIOD   : time    := 1 sec / C_CLOCK_HZ;
   constant C_BAUDRATE : natural := 9_000_000;
   constant C_BIT_TIME : time    := (C_CLOCK_HZ / C_BAUDRATE) * C_PERIOD;
   -- 2 Mbaud, the boards' rate, which 0xFFFFFF9F takes
   constant C_BIT_2M : time := (C_CLOCK_HZ / 2_000_000) * C_PERIOD;
   -- Longer than the slowest answer
   constant C_TIMEOUT : time    := 1 ms;
   -- The wait of a console byte over TCP for room in the FIFO, longer than
   -- G_FIFO_FILE's wait, under 200 us with the pipelined core and about
   -- 500 us with the multi-cycle one
   constant C_LINK_WAIT_US : positive := 1500;
   constant C_LINK_WAIT    : time     := C_LINK_WAIT_US * 1 us;
   -- More bytes than the FIFO holds, for the flood over TCP
   constant C_FLOOD : string := "0123456789abcdefghijklmnopqrstuvwxyzABCD";

   constant C_LF  : character := character'val(10);
   constant C_ESC : character := character'val(255);

   signal clk     : std_logic;
   signal rst     : std_logic;
   signal uart_rx : std_logic := '1';
   signal uart_tx : std_logic;
   signal running : std_logic;

   signal kbd_valid : std_logic := '0';
   signal kbd_ready : std_logic;
   signal kbd_data  : std_logic_vector(7 downto 0) := X"00";
   -- The keys held down: HID 0x04, 0x50, and 0xFF
   signal kbd_keys : std_logic_vector(255 downto 0) :=
         (16#04# => '1', 16#50# => '1', 16#FF# => '1', others => '0');
   -- The joysticks: 1 holds right and fire, and 2 down
   signal joy : std_logic_vector(9 downto 0) := "00010" & "11000";

   signal scr_ctl_we   : std_logic;
   signal scr_cur_x    : std_logic_vector(6 downto 0);
   signal scr_cur_y    : std_logic_vector(4 downto 0);
   signal scr_cur_mode : std_logic_vector(2 downto 0);
   signal scr_offs     : std_logic_vector(11 downto 0);
   signal scr_fnt_ram  : std_logic;
   signal scr_mode     : std_logic_vector(4 downto 0);

   -- The block for video, as the display holds it (src/video/vid_mem.vhd),
   -- and the display's toggle at each vertical blank, here every 2 us
   signal vid_we    : std_logic;
   signal vid_addr  : std_logic_vector(15 downto 0);
   signal vid_wdata : std_logic_vector(31 downto 0);
   signal vid_rdata : std_logic_vector(31 downto 0);
   signal frame     : std_logic := '0';

   -- The fonts, as the display holds them (src/video/font.vhd)
   signal fnt_we    : std_logic;
   signal fnt_addr  : std_logic_vector(13 downto 0);
   signal fnt_wdata : std_logic_vector(15 downto 0);
   signal fnt_rdata : std_logic_vector(15 downto 0);

   signal brd_led  : std_logic_vector(15 downto 0);
   signal brd_rgb0 : std_logic_vector(11 downto 0);
   signal brd_rgb1 : std_logic_vector(11 downto 0);
   signal brd_seg  : std_logic_vector(63 downto 0);
   signal brd_btn  : std_logic_vector(4 downto 0)  := "00000";
   signal brd_sw   : std_logic_vector(15 downto 0) := X"0000";

   -- The link over TCP, as eth/eth_tcp.vhd drives nicemon: a connection,
   -- the host's bytes, its half-close, and the renewal of the line's input
   -- by the next connection; the bytes to the host, taken at once
   signal net_on       : std_logic                    := '0';
   signal net_rx_data  : std_logic_vector(7 downto 0) := X"00";
   signal net_rx_valid : std_logic                    := '0';
   signal net_rx_ready : std_logic;
   signal net_rx_break : std_logic                    := '0';
   signal net_rx_renew : std_logic                    := '0';
   signal net_tx_data  : std_logic_vector(7 downto 0);
   signal net_tx_valid : std_logic;

   -- The SD card slots: a card in slot 0, and none in slot 1
   signal sd_clk  : std_logic_vector(1 downto 0);
   signal sd_cmd  : std_logic_vector(1 downto 0);
   signal sd_dat3 : std_logic_vector(1 downto 0);
   signal sd_dat0 : std_logic_vector(1 downto 0) := "11";

   -- The console bytes, and the packets, each from its tag to its checksum
   -- and an LF
   signal con_str : string(1 to 4096);
   signal con_len : natural := 0;
   signal pkt_str : string(1 to 65536);
   signal pkt_len : natural := 0;

   -- The checksum of DEBUG.md §2, in two hex digits
   function cksum(s : string) return string is
      variable sum_v : natural := 0;
   begin
      for i in s'range loop
         sum_v := (sum_v + character'pos(s(i))) mod 256;
      end loop;
      return to_hstring(to_slv(sum_v, 8));
   end function cksum;

   -- A packet, from its tag to its checksum
   function pkt(tag : character; payload : string) return string is
   begin
      return tag & payload & "#" & cksum(tag & payload);
   end function pkt;

   -- The UART's bit time, which follows the rate at 0xFFFFFF9F
   signal bit_time : time := C_BIT_TIME;

   -- The station's addresses, and the port for Ethernet frames with the
   -- simulation's station
   signal eth_ip          : std_logic_vector(31 downto 0);
   signal eth_mac         : std_logic_vector(47 downto 0);
   signal eth_enable      : std_logic;
   signal eth_enable_done : std_logic;
   signal eth_q_start     : std_logic;
   signal eth_q_we        : std_logic;
   signal eth_q_addr      : std_logic_vector(8 downto 0);
   signal eth_q_data      : std_logic_vector(31 downto 0);
   signal eth_q_done      : std_logic;
   signal eth_q_len       : std_logic_vector(10 downto 0);
   signal eth_tx_start    : std_logic;
   signal eth_tx_len      : std_logic_vector(10 downto 0);
   signal eth_tx_addr     : std_logic_vector(8 downto 0);
   signal eth_tx_data     : std_logic_vector(31 downto 0);
   signal eth_tx_done     : std_logic;

   -- The random word of each cycle, that of a generator with no source,
   -- and the sources that have been 0 and 1
   -- The sources that the test moves: the UART, a key, the buttons, the
   -- switches of X"8001" and X"1234", DAT0 of slot 0, and the low byte of
   -- the source of noise
   constant C_SRC_UART  : std_logic_vector(35 downto 0) := X"000000001";
   constant C_SRC_KEY   : std_logic_vector(35 downto 0) := X"000000002";
   constant C_SRC_BOARD : std_logic_vector(35 downto 0) := X"001246BF0";
   constant C_SRC_SD    : std_logic_vector(35 downto 0) := X"004000000";
   constant C_SRC_NOISE : std_logic_vector(35 downto 0) := X"FF0000000";
   constant C_SOURCES   : std_logic_vector(35 downto 0) := C_SRC_UART or C_SRC_KEY or C_SRC_BOARD or C_SRC_SD or
                                                           C_SRC_NOISE;
   signal   random      : std_logic_vector(31 downto 0);
   signal   random_none : std_logic_vector(31 downto 0);
   signal   seen_0      : std_logic_vector(35 downto 0) := (others => '0');
   signal   seen_1      : std_logic_vector(35 downto 0) := (others => '0');
   -- A stand-in for the XADC (synth/common/xadc_noise.vhd): a new sample
   -- every 104 cycles, with its count, from an LFSR
   signal noise : std_logic_vector(31 downto 0) := (others => '0');

   -- Whether part n of the steps runs
   function in_part(n : natural) return boolean is
   begin
      return G_PART = 0 or G_PART = n;
   end function in_part;

   -- The sources that part n moves: the UART and the noise in each, the
   -- buttons and the switches in part 2, a key in part 3, and the card in
   -- part 4
   function part_sources(n : natural) return std_logic_vector is
   begin
      case n is
         when 0      => return C_SOURCES;
         when 2      => return C_SRC_UART or C_SRC_BOARD or C_SRC_NOISE;
         when 3      => return C_SRC_UART or C_SRC_KEY or C_SRC_NOISE;
         when 4      => return C_SRC_UART or C_SRC_SD or C_SRC_NOISE;
         when others => return C_SRC_UART or C_SRC_NOISE;
      end case;
   end function part_sources;

begin

   p_clk : process
   begin
      clk <= '1', '0' after C_PERIOD / 2;
      wait for C_PERIOD;
   end process p_clk;


   i_nicemon : entity work.nicemon
      generic map (
         G_CLOCK_HZ         => C_CLOCK_HZ,
         G_UART_BAUDRATE    => C_BAUDRATE,
         G_RAM_ADDR_BITS    => 12,
         G_SCR_ADDR_BITS    => 12,
         G_RX_FIFO_BITS     => 4,
         G_ROM_FILE         => G_ROM_FILE,
         G_ROM_ADDR_BITS    => 11,
         G_ROM_BASIC        => 16#300#,
         G_CPU_RUN_AT_RESET => true,
         G_BOARD_IO         => true,
         G_BITMAP           => true,
         G_SPRITES          => true,
         G_HIRES            => true,
         G_LINK_WAIT_US     => C_LINK_WAIT_US,
         G_SD_SLOTS         => 2,
         G_SD_HOLD_ACK      => true,
         G_SD_SLOW_HZ       => 4_000_000,
         G_ETH_HOLD_ACK     => true,
         G_SOUND            => 2
      )
      port map (
         clk_i             => clk,
         rst_i             => rst,
         uart_rxd_i        => uart_rx,
         uart_txd_o        => uart_tx,
         kbd_valid_i       => kbd_valid,
         kbd_ready_o       => kbd_ready,
         kbd_data_i        => kbd_data,
         kbd_keys_i        => kbd_keys,
         joy_i             => joy,
         running_o         => running,
         scr_we_o          => open,
         scr_addr_o        => open,
         scr_data_o        => open,
         scr_ctl_we_o      => scr_ctl_we,
         scr_cur_x_o       => scr_cur_x,
         scr_cur_y_o       => scr_cur_y,
         scr_cur_mode_o    => scr_cur_mode,
         scr_offs_o        => scr_offs,
         scr_fnt_ram_o     => scr_fnt_ram,
         scr_mode_o        => scr_mode,
         fnt_we_o          => fnt_we,
         fnt_addr_o        => fnt_addr,
         fnt_wdata_o       => fnt_wdata,
         fnt_rdata_i       => fnt_rdata,
         vid_we_o          => vid_we,
         vid_addr_o        => vid_addr,
         vid_wdata_o       => vid_wdata,
         vid_rdata_i       => vid_rdata,
         frame_i           => frame,
         brd_led_o         => brd_led,
         brd_rgb0_o        => brd_rgb0,
         brd_rgb1_o        => brd_rgb1,
         brd_seg_o         => brd_seg,
         brd_btn_i         => brd_btn,
         brd_sw_i          => brd_sw,
         net_on_i          => net_on,
         net_rx_data_i     => net_rx_data,
         net_rx_valid_i    => net_rx_valid,
         net_rx_ready_o    => net_rx_ready,
         net_rx_break_i    => net_rx_break,
         net_rx_renew_i    => net_rx_renew,
         net_tx_data_o     => net_tx_data,
         net_tx_valid_o    => net_tx_valid,
         net_tx_ready_i    => '1',
         sd_clk_o          => sd_clk,
         sd_cmd_o          => sd_cmd,
         sd_dat3_o         => sd_dat3,
         sd_dat0_i         => sd_dat0,
         sd_cd_n_i         => "10",
         sd_wp_i           => "00",
         sd_pwr_n_o        => open,
         eth_mac_o         => eth_mac,
         eth_ip_o          => eth_ip,
         eth_enable_o      => eth_enable,
         eth_enable_done_i => eth_enable_done,
         eth_q_start_i     => eth_q_start,
         eth_q_we_i        => eth_q_we,
         eth_q_addr_i      => eth_q_addr,
         eth_q_data_i      => eth_q_data,
         eth_q_done_i      => eth_q_done,
         eth_q_len_i       => eth_q_len,
         eth_tx_start_o    => eth_tx_start,
         eth_tx_len_o      => eth_tx_len,
         eth_tx_addr_i     => eth_tx_addr,
         eth_tx_data_o     => eth_tx_data,
         eth_tx_done_i     => eth_tx_done,
         noise_i           => noise,
         random_o          => random
      ); -- i_nicemon

   p_noise : process (clk)
      variable lfsr_v  : std_logic_vector(15 downto 0) := X"ACE1";
      variable count_v : natural range 0 to 103        := 0;
   begin
      if rising_edge(clk) then
         if count_v = 103 then
            count_v := 0;
            lfsr_v  := lfsr_v(14 downto 0) & (lfsr_v(15) xor lfsr_v(13) xor lfsr_v(12) xor lfsr_v(10));
            noise   <= (noise(31 downto 16) + 1) & lfsr_v;
         else
            count_v := count_v + 1;
         end if;
      end if;
   end process p_noise;

   -- The same generator with no source: the system's words are its own
   -- until a source changes, and others from then on (step 5).
   i_random : entity work.random
      port map (
         clk_i      => clk,
         rst_i      => '0',
         entropy_i  => "0",
         wb_cyc_i   => '1',
         wb_stb_i   => '1',
         wb_stall_o => open,
         wb_ack_o   => open,
         wb_we_i    => '0',
         wb_data_o  => random_none
      ); -- i_random

   -- The sources that have been 0 and 1 (devices.vhd)
   p_entropy : process (clk)
      alias entropy is << signal .tb_nicemon.i_nicemon.i_devices.entropy : std_logic_vector >>;
   begin
      if rising_edge(clk) then
         seen_0 <= seen_0 or not entropy;
         seen_1 <= seen_1 or entropy;
      end if;
   end process p_entropy;

   -- nice_cpu's simulation of the station of the port for Ethernet frames
   i_eth_sim : entity work.eth_sim
      generic map (
         G_IN_FILE  => G_ETH_IN_FILE,
         G_OUT_FILE => G_ETH_OUT_FILE
      )
      port map (
         clk_i         => clk,
         ip_i          => eth_ip,
         mac_i         => eth_mac,
         tcp_port_i    => X"119E",
         enable_i      => eth_enable,
         enable_done_o => eth_enable_done,
         rx_start_o    => eth_q_start,
         rx_we_o       => eth_q_we,
         rx_addr_o     => eth_q_addr,
         rx_data_o     => eth_q_data,
         rx_done_o     => eth_q_done,
         rx_len_o      => eth_q_len,
         tx_start_i    => eth_tx_start,
         tx_len_i      => eth_tx_len,
         tx_addr_o     => eth_tx_addr,
         tx_data_i     => eth_tx_data,
         tx_done_o     => eth_tx_done
      ); -- i_eth_sim

   -- The fonts, with the display's port idle
   i_font : entity work.font
      port map (
         clk_i      => clk,
         we_i       => fnt_we,
         addr_i     => fnt_addr,
         wdata_i    => fnt_wdata,
         rdata_o    => fnt_rdata,
         vga_clk_i  => clk,
         vga_addr_i => (others => '0'),
         vga_ram_i  => '0',
         vga_row_o  => open
      ); -- i_font

   -- The block for video, with the display's ports idle
   i_vid_mem : entity work.vid_mem
      generic map (
         G_BITMAP  => true,
         G_SPRITES => true,
         G_HIRES   => true
      )
      port map (
         clk_i       => clk,
         we_i        => vid_we,
         addr_i      => vid_addr,
         wdata_i     => vid_wdata,
         rdata_o     => vid_rdata,
         vga_clk_i   => clk,
         pal_addr_i  => (others => '0'),
         pal_o       => open,
         spr_addr_i  => (others => '0'),
         pos_o       => open,
         ctl_o       => open,
         spal_addr_i => (others => '0'),
         spal_o      => open,
         bm_addr_i   => (others => '0'),
         bm_o        => open,
         bpal_addr_i => (others => '0'),
         bpal_o      => open,
         hi_addr_i   => (others => '0'),
         hi_o        => open,
         rowp_addr_i => (others => '0'),
         rowp_o      => open
      ); -- i_vid_mem

   frame <= not frame after 2 us;

   i_sd_card_model : entity work.sd_card_model
      generic map (
         G_FILE    => G_SD_IMAGE,
         G_SECTORS => 1024,
         G_TYPE    => 2
      )
      port map (
         sclk_i => sd_clk(0),
         mosi_i => sd_cmd(0),
         cs_n_i => sd_dat3(0),
         miso_o => sd_dat0(0)
      ); -- i_sd_card_model


   -- Decodes the link's output, from the UART, 8-N-1, sampling in the
   -- middle of each bit, or over TCP, a byte a cycle while net_on is '1',
   -- and splits it into console bytes and packets.
   p_uart_rx : process
      variable byte_v : std_logic_vector(7 downto 0);
      variable c_v    : character;
      -- 0: console bytes, 1: after ESC, 2: in a packet, 3 and 4: the
      -- checksum's digits
      variable st_v  : natural range 0 to 4 := 0;
      variable buf_v : string(1 to 65536);
      variable n_v   : natural              := 0;
   begin
      wait until uart_tx = '0' or (rising_edge(clk) and net_tx_valid = '1');
      if uart_tx = '0' then
         wait for bit_time / 2;
         for i in 0 to 7 loop
            wait for bit_time;
            byte_v(i) := uart_tx;
         end loop;
         wait for bit_time;
         assert uart_tx = '1'
            report "tb_nicemon: bad stop bit"
            severity failure;
      else
         byte_v := net_tx_data;
      end if;
      c_v := character'val(to_integer(byte_v));

      case st_v is
         when 0 =>
            if c_v = C_ESC then
               st_v := 1;
            else
               con_str(con_len + 1) <= c_v;
               con_len              <= con_len + 1;
            end if;
         when 1 =>
            if c_v = C_ESC then
               con_str(con_len + 1) <= C_ESC;
               con_len              <= con_len + 1;
               st_v                 := 0;
            else
               assert (c_v >= 'a' and c_v <= 'z') or (c_v >= 'A' and c_v <= 'Z')
                  report "tb_nicemon: ESC and a byte that is neither ESC nor a letter"
                  severity failure;
               buf_v(1) := c_v;
               n_v      := 1;
               st_v     := 2;
            end if;
         when others =>
            assert c_v /= C_ESC
               report "tb_nicemon: ESC inside a packet"
               severity failure;
            n_v        := n_v + 1;
            buf_v(n_v) := c_v;
            if st_v = 2 and c_v = '#' then
               st_v := 3;
            elsif st_v = 3 then
               st_v := 4;
            elsif st_v = 4 then
               pkt_str(pkt_len + 1 to pkt_len + n_v + 1) <= buf_v(1 to n_v) & C_LF;
               pkt_len                                   <= pkt_len + n_v + 1;
               st_v                                      := 0;
            end if;
      end case;
   end process p_uart_rx;


   -- The steps of the test, one after another, are long by nature.
   -- vsg_off length_003
   p_main : process
      variable con_pos_v : natural := 0;
      variable pkt_pos_v : natural := 0;
      -- An `h` that came before the answer that wr() waited for
      variable halt_v   : line;
      variable cycles_v : std_logic_vector(31 downto 0);
      variable micros_v : std_logic_vector(31 downto 0);
      variable fs_v     : std_logic_vector(31 downto 0);
      variable alias_v  : std_logic_vector(31 downto 0);
      variable alias2_v : std_logic_vector(31 downto 0);
      variable frame_v  : std_logic_vector(31 downto 0);
      variable moved_v  : boolean;
      variable t0_v     : time;

      -- Sends one byte, with the stop bit given, on the UART, or over TCP
      -- while net_on is '1', where it waits until nicemon takes it.
      procedure send_byte(c : character; stop_bit : std_logic := '1') is
         variable byte_v : std_logic_vector(7 downto 0);
      begin
         byte_v := to_slv(character'pos(c), 8);
         if net_on = '1' then
            wait until rising_edge(clk);
            net_rx_data  <= byte_v;
            net_rx_valid <= '1';
            loop
               wait until rising_edge(clk);
               exit when net_rx_ready = '1';
            end loop;
            net_rx_valid <= '0';
            return;
         end if;
         uart_rx <= '0';
         wait for bit_time;
         for b in 0 to 7 loop
            uart_rx <= byte_v(b);
            wait for bit_time;
         end loop;
         uart_rx <= stop_bit;
         wait for bit_time;
         uart_rx <= '1';
      end procedure send_byte;

      -- A break: the line is low for longer than a frame.
      procedure send_break is
      begin
         uart_rx <= '0';
         wait for 12 * bit_time;
         uart_rx <= '1';
         wait for bit_time;
      end procedure send_break;

      -- A host's half-close over TCP, and a connection that opens, as
      -- eth/eth_tcp.vhd gives them: a break, and a renewal, for a cycle
      procedure net_break is
      begin
         wait until rising_edge(clk);
         net_rx_break <= '1';
         wait until rising_edge(clk);
         net_rx_break <= '0';
      end procedure net_break;

      procedure net_renew is
      begin
         wait until rising_edge(clk);
         net_rx_renew <= '1';
         wait until rising_edge(clk);
         net_rx_renew <= '0';
      end procedure net_renew;

      procedure send(s : string) is
      begin
         for i in s'range loop
            send_byte(s(i));
         end loop;
      end procedure send;

      -- Console bytes, with 0xFF as ESC ESC
      procedure send_con(s : string) is
      begin
         for i in s'range loop
            if s(i) = C_ESC then
               send_byte(C_ESC);
            end if;
            send_byte(s(i));
         end loop;
      end procedure send_con;

      -- Types s on the keyboard: each byte waits until it is taken.
      procedure kbd_send(s : string) is
      begin
         for i in s'range loop
            wait until rising_edge(clk);
            kbd_data  <= to_slv(character'pos(s(i)), 8);
            kbd_valid <= '1';
            loop
               wait until rising_edge(clk);
               exit when kbd_ready = '1';
            end loop;
            kbd_valid <= '0';
         end loop;
      end procedure kbd_send;

      -- The next console bytes must be s.
      procedure expect_con(s : string) is
      begin
         if con_len < con_pos_v + s'length then
            wait until con_len >= con_pos_v + s'length for C_TIMEOUT;
         end if;
         assert con_len >= con_pos_v + s'length
            report "tb_nicemon: timeout, waiting for """ & s & """, got """ &
                   con_str(con_pos_v + 1 to con_len) & """"
            severity failure;
         assert con_str(con_pos_v + 1 to con_pos_v + s'length) = s
            report "tb_nicemon: expected """ & s & """, got """ &
                   con_str(con_pos_v + 1 to con_pos_v + s'length) & """"
            severity failure;
         con_pos_v := con_pos_v + s'length;
      end procedure expect_con;

      -- The next packet
      procedure next_pkt(p : out line; what : string) is
         variable end_v : natural;
      begin
         if pkt_len = pkt_pos_v then
            wait until pkt_len > pkt_pos_v for C_TIMEOUT;
         end if;
         assert pkt_len > pkt_pos_v
            report "tb_nicemon: timeout, waiting for " & what
            severity failure;
         end_v := pkt_pos_v + 1;
         while pkt_str(end_v) /= C_LF loop
            end_v := end_v + 1;
         end loop;
         -- Indexed from 1
         p         := new string(1 to end_v - 1 - pkt_pos_v);
         p.all     := pkt_str(pkt_pos_v + 1 to end_v - 1);
         pkt_pos_v := end_v;
      end procedure next_pkt;

      -- The next packet must be s.
      procedure expect_pkt(s : string) is
         variable p_v : line;
      begin
         next_pkt(p_v, s);
         assert p_v.all = s
            report "tb_nicemon: expected the packet " & s & ", got " & p_v.all
            severity failure;
         deallocate(p_v);
      end procedure expect_pkt;

      -- The answer to a request, which must be s. An `h` before it is kept.
      procedure expect_answer(s : string) is
         variable p_v : line;
      begin
         loop
            next_pkt(p_v, s);
            exit when p_v.all(1) /= 'h';
            assert halt_v = null
               report "tb_nicemon: two halt notices, " & halt_v.all & " and " & p_v.all
               severity failure;
            halt_v := p_v;
         end loop;
         assert p_v.all = s
            report "tb_nicemon: expected the answer " & s & ", got " & p_v.all
            severity failure;
         deallocate(p_v);
      end procedure expect_answer;

      -- Writes the control register, and checks the answer and the notice
      -- of the stop that follows, `p` or `x`, which come in either order.
      procedure wr_stop(data : string; notice : string) is
         variable a_v : line;
         variable b_v : line;
      begin
         send(C_ESC & pkt('W', "FFFFFFF00001" & data));
         next_pkt(a_v, "the answer to the write");
         next_pkt(b_v, "the notice " & notice);
         assert (a_v.all = pkt('k', "FFFFFFF00001") and b_v.all = notice) or
                (b_v.all = pkt('k', "FFFFFFF00001") and a_v.all = notice)
            report "tb_nicemon: expected the k and " & notice & ", got " &
                   a_v.all & " and " & b_v.all
            severity failure;
         deallocate(a_v);
         deallocate(b_v);
      end procedure wr_stop;

      -- Writes the control register with a pause, and checks the answer and
      -- the `p` notice.
      procedure wr_pause(data : string) is
      begin
         wr_stop(data, "p#70");
      end procedure wr_pause;

      -- The halt notice, with its reason in two hex digits
      procedure expect_halt(reason : string) is
      begin
         if halt_v = null then
            expect_pkt(pkt('h', reason));
         else
            assert halt_v.all = pkt('h', reason)
               report "tb_nicemon: expected the halt notice " & pkt('h', reason) &
                      ", got " & halt_v.all
               severity failure;
            deallocate(halt_v);
         end if;
      end procedure expect_halt;

      -- Writes one word, and checks the answer.
      procedure wr(addr : string; data : string) is
      begin
         send(C_ESC & pkt('W', addr & "0001" & data));
         expect_answer(pkt('k', addr & "0001"));
      end procedure wr;

      -- Reads one word.
      procedure read_word(addr : string; word : out std_logic_vector(31 downto 0)) is
         variable p_v : line;
         variable l_v : line;
      begin
         send(C_ESC & pkt('R', addr & "0001"));
         loop
            next_pkt(p_v, "the answer to R " & addr);
            exit when p_v.all(1) /= 'h';
            halt_v := p_v;
         end loop;
         assert p_v'length = 24 and p_v.all(1 to 13) = "r" & addr & "0001"
            report "tb_nicemon: expected the answer to R " & addr & ", got " & p_v.all
            severity failure;
         assert p_v.all = pkt('r', p_v.all(2 to 21))
            report "tb_nicemon: a bad checksum in " & p_v.all
            severity failure;
         l_v := new string'(p_v.all(14 to 21));
         hread(l_v, word);
         deallocate(l_v);
         deallocate(p_v);
      end procedure read_word;

      -- Reads one word, which must be data.
      procedure check(addr : string; data : string) is
         variable word_v : std_logic_vector(31 downto 0);
      begin
         read_word(addr, word_v);
         assert to_hstring(word_v) = data
            report "tb_nicemon: R " & addr & " gives " & to_hstring(word_v) & ", not " & data
            severity failure;
      end procedure check;

      function upper(s : string) return string is
         variable res_v : string(1 to s'length) := s;
      begin
         for i in res_v'range loop
            if res_v(i) >= 'a' and res_v(i) <= 'f' then
               res_v(i) := character'val(character'pos(res_v(i)) - 32);
            end if;
         end loop;
         return res_v;
      end function upper;

      -- Writes each word of the .bin file with a W packet. Returns the
      -- first word, as an r answer has it.
      procedure load(name : string; first : out string(1 to 8)) is
         file     f       : text;
         variable l       : line;
         variable first_v : boolean := true;
      begin
         file_open(f, name, read_mode);
         while not endfile(f) loop
            readline(f, l);
            if l'length > 0 then
               assert l'length = 17
                  report "tb_nicemon: " & name & " has a line that is not 'address word': '" & l.all & "'"
                  severity failure;
               if first_v then
                  first   := upper(l.all(10 to 17));
                  first_v := false;
               end if;
               wr(upper(l.all(1 to 8)), upper(l.all(10 to 17)));
            end if;
         end loop;
         file_close(f);
         assert not first_v
            report "tb_nicemon: " & name & " has no words"
            severity failure;
      end procedure load;

      -- A step count, as an r answer has it
      function steps(n : natural) return string is
      begin
         return to_hstring(to_stdlogicvector(n, 32));
      end function steps;

      -- The first word of the .bin file, as an r answer has it
      impure function first_word(name : string) return string is
         file     f : text;
         variable l : line;
      begin
         file_open(f, name, read_mode);
         readline(f, l);
         file_close(f);
         return upper(l.all(10 to 17));
      end function first_word;

      variable first_v : string(1 to 8);
      variable word_v  : std_logic_vector(31 downto 0);
      variable high_v  : string(1 to 128);

   begin
      rst <= '1';
      wait for 100 ns;
      wait until rising_edge(clk);
      rst <= '0';

      -- The examples of DEBUG.md §8, whose checksums are worked out by hand
      assert pkt('W', "0000010000021122334455667788") = "W0000010000021122334455667788#E2" and
             pkt('k', "000001000002") = "k000001000002#AE" and
             pkt('R', "000001000001") = "R000001000001#94" and
             pkt('r', "00000100000111223344") = "r00000100000111223344#48" and
             pkt('b', "07") = "b07#C9" and pkt('h', "01") = "h01#C9" and
             pkt('e', "5202") = "e5202#2E" and
             pkt('W', "FFFFFFF0000100000009") = "WFFFFFFF0000100000009#BB" and
             pkt('k', "FFFFFFF00001") = "kFFFFFFF00001#46"
         report "tb_nicemon: pkt() does not give the packets of DEBUG.md §8"
         severity failure;

      report "tb_nicemon: b10, and the ROM";
      expect_pkt("b10#C3");
      expect_con("Hello from the ROM!" & C_LF);
      expect_halt("01");
      first_v := first_word(G_ROM_FILE);
      if in_part(1) then
         check("FFFFFFF0", "00000002");         -- halted, the ROM shown
         -- The RAM under the ROM (rom.nasm) has UNDER's copy, which ran
         -- from there, and the write after the lock
         check("00000903", "00000077");         -- the copy ran from the RAM
         check("00000904", "00001234");         -- the RAM under 0x10
         check("00000902", "5A5A0001");         -- the RAM under 0x7FE
         read_word("00000905", word_v);         -- the ROM's word 0x10
         check("00000010", to_hstring(word_v));
         check("000007FE", "5A5A0000");         -- the ROM
         check("FFFFFF9D", "00000000");         -- reserved: reads 0,
         wr("FFFFFF9D", "00000003");            -- and drops a write
         check("FFFFFF9D", "00000000");
         -- While the ROM is shown, the RAM under it is at its other
         -- addresses, as the ROM does not repeat with the RAM (issue #210):
         -- at the RAM's size plus the address, in the top of the address
         -- space, and through the byte windows
         check("00001010", "00001234");
         check("000017FE", "5A5A0001");
         check("FFFFF7FE", "5A5A0001");
         check("10004040", "00001234");         -- window 1, word 0x1010
         check("20005FFB", "0000005A");         -- byte 3 of word 0x17FE
         wr("000017FE", "7E577E57");            -- which is not a write to the ROM
         check("000017FE", "7E577E57");
         check("000007FE", "5A5A0000");
         wr("20005FF8", "00000001");
         check("000017FE", "7E577E01");
         wr("000017FE", "5A5A0001");
         check("00001000", first_v);            -- the RAM under 0, which MOVE @0, @0 wrote
         check("FFFFFFF2", "00000010");         -- the version
         check("FFFFFFF3", "00000010");         -- the free space: 16 bytes
         check("FFFFFF9E", "00001000");         -- the RAM's words, 2 ** G_RAM_ADDR_BITS
         wr("FFFFFF9E", "00000001");            -- dropped
         check("FFFFFF9E", "00001000");
         check("FFFFFFB0", "00000000");         -- NET_IP, 0 after reset
         check("FFFFFFB1", "0000024E");         -- NET_MAC_HI and NET_MAC_LO, 02:4E:49:43:45:00
         check("FFFFFFB2", "49434500");
         check("FFFFFFB3", "00000000");         -- the counts
         check("FFFFFFB5", "00000000");
         check("FFFFFFB6", "0000119E");         -- NET_STATUS: no host, port 4510
         check("FFFFFFB7", "00000000");
         wr("FFFFFFB0", "C0A80141");            -- 192.168.1.65
         wr("FFFFFFB1", "FFFF0002");            -- bits 31..16 are dropped
         wr("FFFFFFB2", "4E494301");
         wr("FFFFFFB6", "00000001");            -- read only
         check("FFFFFFB0", "C0A80141");
         check("FFFFFFB1", "00000002");
         check("FFFFFFB2", "4E494301");
         check("FFFFFFB6", "0000119E");
         check("00000000", first_v);            -- the ROM
         wr("00000000", "12345678");            -- dropped
         check("00000000", first_v);
         check("00001000", "12345678");         -- and in the RAM under it
         -- BASIC's part, 0x300-0x7FF: the core's write before the lock went
         -- to the ROM, and read back right behind it, and the one after it
         -- was dropped (rom.nasm); the link's go to the ROM after the lock,
         -- also through a byte window
         check("00000900", "00000001");
         check("00000901", "5A5A0000");
         check("000007FF", "00000001");
         check("000007FE", "5A5A0000");
         wr("000007FE", "11223344");
         check("000007FE", "11223344");
         wr("20001FF9", "000000EE");            -- byte 1 of 0x7FE
         check("000007FE", "1122EE44");
         read_word("00000300", word_v);         -- PUTS, the first word of BASIC's part,
         wr("00000300", "22222222");            -- takes the link's write
         check("00000300", "22222222");
         wr("00000300", to_hstring(word_v));
         check("000002FF", "00000000");         -- the last word of the monitor's part
         wr("000002FF", "11111111");            -- drops it
         check("000002FF", "00000000");
         check("00000800", "00000000");         -- the RAM above the ROM
         wr("00000800", "12345678");
         check("00000800", "12345678");
         wr("FFFFFFF0", "00000009");            -- hold the core, and hide the ROM
         check("FFFFFFF0", "0000000B");         -- held, and still halted until a start
         check("00000000", "12345678");         -- the RAM under the ROM, which the
         check("000002FF", "11111111");         -- link's writes to the ROM wrote
         wr("00000000", "ABCD1234");
         check("00000000", "ABCD1234");
         wr("000007FE", "CAFEBABE");            -- the RAM under BASIC's part
         check("000007FE", "CAFEBABE");
         wr("FFFFFFF0", "00000001");            -- the ROM shown again
         check("00000000", first_v);
         check("000007FE", "1122EE44");
         wr("FFFFFFF0", "00000000");            -- the core boots from it again
         expect_con("Hello from the ROM!" & C_LF);
         expect_halt("01");
         check("FFFFFFF0", "00000002");
         check("00000900", "00000001");         -- the lock stays closed after a start:
         check("00000901", "1122EE44");         -- both of the core's writes missed the ROM,
         check("00000902", "1122EE45");         -- and went to the RAM under it
         check("000017FF", "00000002");
         check("000007FF", "00000001");         -- the ROM
         check("FFFFFFB0", "C0A80141");         -- the start keeps the station's addresses
         check("FFFFFFB2", "4E494301");
         wr("FFFFFFF0", "00000009");            -- hidden from here on
         check("00000000", first_v);            -- MOVE @0, @0 wrote the RAM under 0
      else
         -- What the other parts need of what part 1 leaves: the station's
         -- addresses, which the clear keeps, and the word of the ROM that
         -- rom.nasm copies to 0x901 at a boot, which the reset checks. The ROM
         -- is hidden from here on, as after part 1.
         wr("000007FE", "1122EE44");
         wr("FFFFFFB0", "C0A80141");
         wr("FFFFFFB1", "00000002");
         wr("FFFFFFB2", "4E494301");
         wr("FFFFFFF0", "00000009");
      end if;

      if in_part(1) then
         report "tb_nicemon: load " & G_HELLO_FILE;
         load(G_HELLO_FILE, first_v);
         check("00000000", first_v);
         check("FFFFFFF0", "0000000B");
         assert running = '0'
            report "tb_nicemon: the core runs while it is held"
            severity failure;

         report "tb_nicemon: run";
         wr("FFFFFFF0", "00000008");
         expect_con("Hello, NICE!" & C_LF);
         expect_halt("01");
         check("FFFFFFF0", "0000000A");
         check("FFFFFFF1", "00000001");         -- halted by HALT
         check("FFFFFF42", steps(G_HELLO_STEPS));
         check("FFFFFF43", "00000000");
         -- The event counters count the program's own reads and stores, not
         -- the link's (DEVICES.md §3), as niceemu counts them
         check("FFFFFF4A", G_HELLO_EVENTS(1 to 8));
         check("FFFFFF4C", G_HELLO_EVENTS(9 to 16));
         check("FFFFFF4E", G_HELLO_EVENTS(17 to 24));
         check("FFFFFF50", G_HELLO_EVENTS(25 to 32));
         -- The microsecond counter stopped with the cycle counter, so it holds
         -- the cycles over the cycles per microsecond
         read_word("FFFFFF40", cycles_v);
         read_word("FFFFFF44", micros_v);
         check("FFFFFF45", "00000000");         -- the microseconds' high word
         report "tb_nicemon: " & to_hstring(micros_v) & " microseconds after " &
                to_hstring(cycles_v) & " cycles";
         assert to_integer(micros_v) = to_integer(cycles_v) / (C_CLOCK_HZ / 1_000_000)
            report "tb_nicemon: the microsecond counter does not match the cycle counter at " &
                   natural'image(C_CLOCK_HZ) & " Hz"
            severity failure;

         report "tb_nicemon: load " & G_ECHO_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_ECHO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         assert running = '1'
            report "tb_nicemon: the core does not run"
            severity failure;
         send_con("ab");
         expect_con("ab");
         -- While the program runs, the link reaches its debug registers only,
         -- and reads R0-R15 live: R15 is in the loop that waits for a byte,
         -- the three instructions of two words at 0, 2, and 4, and moves
         -- between reads. The pipelined core commits an instruction at a
         -- time, so its R15 is 0, 2, or 4; the multi-cycle core adds 1 to
         -- R15 for each word it fetches, so a read within an instruction
         -- shows its constant word, 1, 3, or 5, or 6 while the branch at 4
         -- is carried out. The read of the console takes most of the loop,
         -- so most reads show 0, and the link reads until R15 has moved.
         check("FFFFFFF0", "00000008");
         check("FFFFFFF3", "00000010");
         read_word("FFFFFFEF", micros_v);
         moved_v := false;
         for i in 1 to 16 loop
            exit when moved_v;
            read_word("FFFFFFEF", cycles_v);
            assert cycles_v <= 6
               report "tb_nicemon: R15 is " & to_hstring(cycles_v) & " while the core waits for a byte"
               severity failure;
            if cycles_v /= micros_v then
               moved_v := true;
            end if;
         end loop;
         assert moved_v
            report "tb_nicemon: R15 stays " & to_hstring(micros_v) & " while the core runs"
            severity failure;
         send(C_ESC & pkt('R', "000001000001"));
         expect_answer("e5202#2E");
         send(C_ESC & pkt('W', "00000100000100000000"));
         expect_answer(pkt('e', "5702"));
         -- A pause, which gives the link the memory and R0-R15
         wr_pause("00000018");
         check("FFFFFFF0", "00000018");
         assert running = '0'
            report "tb_nicemon: the core runs while it is paused"
            severity failure;
         check("00000000", first_v);
         read_word("FFFFFFEF", cycles_v);
         assert cycles_v < X"00000020"
            report "tb_nicemon: R15 is " & to_hstring(cycles_v) & " while paused"
            severity failure;
         read_word("FFFFFF40", cycles_v);
         check("FFFFFF40", to_hstring(cycles_v));
         -- The word of random numbers, also while the core is paused: not 0,
         -- two reads differ, a write is ignored, and the UART's input has
         -- made the words others than those of a generator with no source
         read_word("FFFFFF52", cycles_v);
         wr("FFFFFF52", "00000000");
         read_word("FFFFFF52", micros_v);
         assert cycles_v /= 0 and micros_v /= 0 and cycles_v /= micros_v
            report "tb_nicemon: RANDOM reads " & to_hstring(cycles_v) & " and " & to_hstring(micros_v)
            severity failure;
         wait until rising_edge(clk);
         assert random /= random_none
            report "tb_nicemon: the UART's input does not change the random words"
            severity failure;
         -- The raw sample of the source of noise, a new one at each read,
         -- and a write is ignored
         read_word("FFFFFF53", cycles_v);
         wr("FFFFFF53", "00000000");
         read_word("FFFFFF53", micros_v);
         assert cycles_v /= 0 and cycles_v(31 downto 16) /= micros_v(31 downto 16)
            report "tb_nicemon: NOISE reads " & to_hstring(cycles_v) & " and " & to_hstring(micros_v)
            severity failure;
         check("FFFFFF54", "00000000");
         -- A write of R5, which the program does not use, reaches the core
         wr("FFFFFFE5", "0000CAFE");
         check("FFFFFFE5", "0000CAFE");
         send_con("y");
         wait for 40 * bit_time;
         assert con_len = con_pos_v
            report "tb_nicemon: the core echoed while it was paused"
            severity failure;
         check("FFFFFFF3", "0000000F");
         wr("FFFFFFF0", "00000008");
         expect_con("y");
         check("FFFFFFF0", "00000008");
         -- A write of R0-R15 while the core runs gets e04
         send(C_ESC & pkt('W', "FFFFFFE5000100000000"));
         expect_answer(pkt('e', "5704"));
         -- Bytes with bit 7 set, and 0xFF as ESC ESC both ways
         for i in high_v'range loop
            high_v(i) := character'val(127 + i);
         end loop;
         send_con(high_v);
         expect_con(high_v);
         -- A byte with a bad stop bit is dropped, and the bytes right after it
         -- arrive.
         send_byte('x', '0');
         wait for bit_time;
         send_con("cd.");
         expect_con("cd.");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");
         check("FFFFFFE5", "0000CAFE");         -- the core kept the write

         report "tb_nicemon: load " & G_FIFO_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         send_con("0123456789abcdefX");
         expect_pkt("o#6F");
         expect_con("0123456789abcdef");
         send_con(".");
         expect_con(".");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");

         report "tb_nicemon: the math unit from the link";
         wr("FFFFFF20", "000003E8");            -- A = 1000
         wr("FFFFFF21", "00000007");            -- B = 7
         check("FFFFFF28", "0000008E");         -- A / B = 142
         check("FFFFFF24", "00001B58");         -- A * B = 7000

         report "tb_nicemon: the clock of the time of day from the link";
         check("FFFFFF49", "00000000");         -- not set after reset
         wr("FFFFFF47", "12345678");            -- the seconds, staged
         wr("FFFFFF48", "00000009");
         wr("FFFFFF46", "000F41F6");            -- 999990 us: sets the clock
         check("FFFFFF49", "00000001");
         wait for 20 us;
         read_word("FFFFFF46", micros_v);       -- takes the snapshot
         assert to_integer(micros_v) < 100
            report "tb_nicemon: the clock's microseconds after a second are " & to_hstring(micros_v)
            severity failure;
         check("FFFFFF47", "12345679");         -- the next second
         check("FFFFFF48", "00000009");
         check("FFFFFF45", "00000000");         -- the counters' words around it
         wr("FFFFFF49", "00000000");            -- clears "set"
         check("FFFFFF49", "00000000");
         check("FFFFFF48", "00000009");
         wr("FFFFFF46", "00000000");            -- sets it again, at the staged time
         check("FFFFFF49", "00000001");

         report "tb_nicemon: load " & G_DEVICES_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_DEVICES_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");
         check("00000100", "0000008E");         -- 1000 / 7 = 142
         check("00000101", "00000006");         -- 1000 % 7 = 6
         check("00000102", "FFFFFF72");         -- -1000 / 7 = -142
         check("00000103", "FFFFE4A8");         -- -1000 * 7 = -7000
         check("00000104", "00000001");         -- instructions between two reads
         check("00000106", "4061DB6D");         -- 1000.0 / 7.0 in the FPU
         check("00000107", "B6DB6DB7");
         check("00000108", "0000008E");         -- as a word, 142
         check("FFFFFF89", "4027E792");         -- its square root, X, over the link
         check("FFFFFF88", "0AF6B214");
         check("FFFFFF8D", "00200001");         -- the status: depth 1, fits
         check("FFFFFF09", "21510000");         -- the sound: 0x2151, its FIFO empty
         wr("FFFFFF08", "000020C7");            -- a write, which the next sample takes
         wait for 40 us;                        -- two samples' time
         check("FFFFFF09", "21510000");
         check("FFFFFF0C", "10000000");         -- the player: depth 4096, empty
         wr("FFFFFF0B", "00000001");            -- a rate of 1 sets 1000 Hz
         check("FFFFFF0B", "000003E8");
         wr("FFFFFF0C", "80000000");            -- the reset stops it
         check("FFFFFF0B", "00000000");
         check("FFFFFF0C", "10000000");
         wr("FFFFFF0D", "12345678");
         check("FFFFFF0D", "00000000");
         check("FFFFFF49", "00000001");         -- the start kept the clock
         read_word("FFFFFF46", micros_v);
         check("FFFFFF48", "00000009");

         report "tb_nicemon: load " & G_EMU_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_EMU_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");
         check("FFFFFF42", steps(G_EMU_STEPS));
         check("FFFFFF20", "00000000");         -- the math unit's A, reset
         check("FFFF0000", "00000041");         -- the screen
         check("FFFF07CF", "00000042");
         check("00000000", first_v);            -- not overwritten by the screen
         check("00000110", "00001234");         -- memory at 0xFFFFFF03
         check("FFFFFF03", "00001234");
         check("00000111", "00000002");         -- the read counter, as the program read it
         check("FFFFFFE0", "00000000");         -- R0
         check("FFFFFFE5", "0000CAFE");         -- R5
         check("FFFFFFEE", "01000000");         -- R14, the status register
         check("FFFFFFEF", "0000001B");         -- R15, after the HALT
         -- The link's reads of the console and the read counter return 0, and
         -- its writes to them are dropped (DEBUG.md §3).
         check("FFFFFF00", "00000000");
         check("FFFFFF01", "00000000");
         wr("FFFFFF00", "00000041");
         wr("FFFFFF01", "00000055");

         report "tb_nicemon: load " & G_COUNT_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_COUNT_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("00000100", "00000003");         -- the count that emu.nasm left
         expect_con("");
         assert con_len = con_pos_v
            report "tb_nicemon: the link's write to the console reached the UART"
            severity failure;
      end if;

      if in_part(2) then
         report "tb_nicemon: the screen's registers";
         check("FFFFFF60", "00000001");         -- the fetch statistics run
         read_word("FFFFFF61", fs_v);           -- but not after the halt
         wait for 1 us;
         check("FFFFFF61", to_hstring(fs_v));
         wr("FFFFFF60", "00000000");            -- stop them
         check("FFFFFF60", "00000000");
         wr("FFFFFF60", "00000003");            -- run, and clear
         check("FFFFFF60", "00000001");
         wr("FFFFFF80", "000000E0");            -- the cursor shown, blinking
         wr("FFFFFF81", "0000004F");            -- column 79
         wr("FFFFFF82", "00000018");            -- row 24
         wr("FFFFFF85", "00000050");            -- the display offset, one row
         check("FFFFFF80", "000000E0");
         check("FFFFFF81", "0000004F");
         check("FFFFFF82", "00000018");
         check("FFFFFF85", "00000050");
         wr("FFFFFF83", "00000001");            -- not a register
         check("FFFFFF83", "00000000");
         check("FFFFFF8F", "00000000");
         assert scr_cur_x = to_slv(79, 7) and scr_cur_y = to_slv(24, 5) and scr_cur_mode = "011"
            report "tb_nicemon: the cursor's registers do not go out"
            severity failure;
         assert scr_offs = 0
            report "tb_nicemon: the display offset goes out while not enabled"
            severity failure;
         wr("FFFFFF80", "00000C50");            -- the offset enabled, a small cursor
         check("FFFFFF80", "00000C50");
         assert scr_offs = 80 and scr_cur_mode = "101"
            report "tb_nicemon: the display offset does not go out"
            severity failure;
         wr("FFFFFF80", "00000000");

         report "tb_nicemon: the fonts";
         check("FFFE2829", "0000" & to_hstring(C_FONT(16#41# * 32 + 9)));  -- Spleen's A, row 9
         check("FFFE3FFF", "0000" & to_hstring(C_FONT(8191)));
         check("FFFE3000", "0000FFFF");                                    -- row 0 of 0x80, the upper half block
         wr("FFFE2829", "00000000");                                       -- the ROM takes no write
         check("FFFE2829", "0000" & to_hstring(C_FONT(16#41# * 32 + 9)));
         check("FFFE0000", "00000000");                                    -- the font RAM, 0 at power-up
         -- The RAM that the range aliases is not written
         read_word("00000FFF", alias_v);
         wr("FFFE0000", "1234ABCD");            -- bits 31..16 are dropped
         wr("FFFE1FFF", "0000FFFF");
         check("FFFE0000", "0000ABCD");
         check("FFFE1FFF", "0000FFFF");
         check("00000FFF", to_hstring(alias_v));
         check("FFFFFF86", "00000000");         -- the font base
         wr("FFFFFF86", "FFFE0000");
         check("FFFFFF86", "FFFE0000");
         assert scr_fnt_ram = '1'
            report "tb_nicemon: the font base does not select the font RAM"
            severity failure;
         wr("FFFFFF86", "FFFE0001");            -- reserved, so the ROM is shown
         check("FFFFFF86", "FFFE0001");
         assert scr_fnt_ram = '0'
            report "tb_nicemon: a reserved font base selects the font RAM"
            severity failure;
         wr("FFFFFF86", "00000000");

         report "tb_nicemon: the bitmap mode, the sprites, and the frame counter";
         wr("FFFFFF87", "00000001");            -- no chunky mode on a small screen
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000101");
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000003");            -- the high-resolution mode
         check("FFFFFF87", "00000003");
         wr("FFFFFF87", "00000303");            -- with the sprites and bit 9
         check("FFFFFF87", "00000303");
         assert scr_mode = "01111"
            report "tb_nicemon: the mode word does not select the high-resolution mode"
            severity failure;
         wr("FFFFFF87", "00000004");
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000103");
         check("FFFFFF87", "00000103");
         wr("FFFFFF87", "00000301");
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000503");            -- with the palettes of the rows
         check("FFFFFF87", "00000503");
         assert scr_mode = "10111"
            report "tb_nicemon: the mode word does not select the palettes of the rows"
            severity failure;
         wr("FFFFFF87", "00000702");            -- a bit that each mode keeps
         check("FFFFFF87", "00000702");
         wr("FFFFFF87", "00000401");            -- but not one that is missing
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000400");
         check("FFFFFF87", "00000400");
         wr("FFFFFF87", "00000800");
         check("FFFFFF87", "00000000");
         wr("FFFFFF87", "00000200");            -- the text with its attributes
         check("FFFFFF87", "00000200");
         wr("FFFFFF87", "00000302");            -- which each mode keeps
         check("FFFFFF87", "00000302");
         assert scr_mode = "01110"
            report "tb_nicemon: the mode word does not select the attributes"
            severity failure;
         wr("FFFFFF87", "00000100");            -- the text with the sprites
         check("FFFFFF87", "00000100");
         wr("FFFFFF87", "00000002");            -- the bitmap mode
         check("FFFFFF87", "00000002");
         wr("FFFFFF87", "00000102");            -- with the sprites, which the clear ends
         check("FFFFFF87", "00000102");
         assert scr_mode = "00110"
            report "tb_nicemon: the mode word does not select the bitmap mode and the sprites"
            severity failure;
         -- The palette keeps bits 23..0, and leaves the RAM it aliases
         read_word("00000000", alias_v);
         read_word("00000100", alias2_v);
         check("FFFD2000", "00000000");          -- 0 at power-up
         wr("FFFD2000", "AB123456");
         wr("FFFD20FF", "FFFFFFFF");
         check("FFFD2000", "00123456");
         check("FFFD20FF", "00FFFFFF");
         -- The sprites' words: a position keeps all its bits, a control word
         -- bits 31, 27..8, and 6..0, a color of a palette bits 23..0, and a word of a
         -- bitmap all its bits
         check("FFFD0000", "00000000");          -- 0 at power-up
         check("FFFD7FFF", "00000000");
         wr("FFFD0000", "FFF80064");
         wr("FFFD00FE", "12345678");
         wr("FFFD0001", "FFFFFFFF");
         wr("FFFD00FF", "7FFFFF85");
         wr("FFFD1001", "AB123456");
         wr("FFFD17FF", "FFFFFFFF");
         wr("FFFD4000", "89ABCDEF");
         wr("FFFD7FFF", "FEDCBA98");
         check("FFFD0000", "FFF80064");
         check("FFFD00FE", "12345678");
         check("FFFD0001", "8FFFFF7F");
         check("FFFD00FF", "0FFFFF05");
         check("FFFD1001", "00123456");
         check("FFFD17FF", "00FFFFFF");
         check("FFFD4000", "89ABCDEF");
         check("FFFD7FFF", "FEDCBA98");
         -- The last words of the high-resolution mode's picture
         check("FFFF8000", "00000000");          -- 0 at power-up
         check("FFFF9FFF", "00000000");
         wr("FFFF8000", "A1B2C3D4");
         wr("FFFF9FFF", "4D3C2B1A");
         check("FFFF8000", "A1B2C3D4");
         check("FFFF9FFF", "4D3C2B1A");
         check("FFFD0000", "FFF80064");          -- not the block for video
         check("FFFFA000", to_hstring(alias_v)); -- past them, the RAM
         -- The palettes of the rows keep bits 3..0
         check("FFFD3000", "00000000");          -- 0 at power-up
         wr("FFFD3000", "FFFFFFF5");
         wr("FFFD31FF", "1234567A");
         check("FFFD3000", "00000005");
         check("FFFD31FF", "0000000A");
         check("FFFD2000", "00123456");          -- not the palette
         -- The reserved words of the block read 0 and take no write
         wr("FFFD3200", "11111111");
         check("FFFD3200", "00000000");
         wr("FFFD0100", "11111111");
         wr("FFFD0FFF", "11111111");
         wr("FFFD1800", "11111111");
         wr("FFFD2100", "11111111");
         wr("FFFD3FFF", "11111111");
         check("FFFD0100", "00000000");
         check("FFFD0FFF", "00000000");
         check("FFFD1800", "00000000");
         check("FFFD2100", "00000000");
         check("FFFD3FFF", "00000000");
         check("00000000", to_hstring(alias_v));
         check("00000100", to_hstring(alias2_v));
         check("FFFD8000", to_hstring(alias_v)); -- past the block, the RAM
         -- The frame counter counts the toggles, one every 2 us, and drops a
         -- write
         -- (each read takes the link's bytes too, so the time is measured)
         read_word("FFFFFF10", frame_v);
         t0_v := now;
         wait for 20 us;
         read_word("FFFFFF10", alias2_v);
         assert to_integer(alias2_v - frame_v) >= (now - t0_v) / 2 us - 3 and
                to_integer(alias2_v - frame_v) <= (now - t0_v) / 2 us + 3
            report "tb_nicemon: the frame counter counted " & to_hstring(alias2_v - frame_v) &
                   " in " & time'image(now - t0_v)
            severity failure;
         wr("FFFFFF10", "12345678");
         read_word("FFFFFF10", frame_v);
         assert frame_v - alias2_v <= 1000
            report "tb_nicemon: the frame counter took a write: " & to_hstring(frame_v)
            severity failure;

         report "tb_nicemon: the keys held down";
         check("FFFC0000", "00000010");         -- 0x04
         check("FFFC0001", "00000000");
         check("FFFC0002", "00010000");         -- 0x50
         check("FFFC0007", "80000000");         -- 0xFF
         check("FFFC0008", "4B455953");         -- "KEYS"
         check("FFFC0009", "00000000");
         check("FFFC00FF", "00000000");
         read_word("00000001", alias_v);
         wr("FFFC0008", "12345678");
         wr("FFFC0009", "12345678");
         check("FFFC0008", "4B455953");
         check("FFFC0009", "00000000");
         check("00000001", to_hstring(alias_v));
         -- The host's keys, a word at a time, ORed with the keyboard's
         for i in 0 to 7 loop
            wr("FFFC000" & integer'image(i), "8000000" & integer'image(i + 1));
         end loop;
         check("FFFC0000", "80000011");
         check("FFFC0001", "80000002");
         check("FFFC0002", "80010003");
         for i in 3 to 7 loop
            check("FFFC000" & integer'image(i), "8000000" & integer'image(i + 1));
         end loop;
         check("00000001", to_hstring(alias_v));
         for i in 0 to 7 loop
            wr("FFFC000" & integer'image(i), "00000000");
         end loop;
         check("FFFC0000", "00000010");         -- the keyboard's keys stay
         check("FFFC0001", "00000000");
         check("FFFC0007", "80000000");
         wr("FFFC0002", "00008000");            -- 0x4F, held from here on

         report "tb_nicemon: the joysticks";
         check("FFFC000F", "00000000");
         check("FFFC0010", "00000018");         -- right and fire
         check("FFFC0011", "00000002");         -- down
         check("FFFC0012", "4A4F5953");         -- "JOYS"
         check("FFFC0013", "00000000");
         wr("FFFC0012", "12345678");
         wr("FFFC0013", "12345678");
         check("FFFC0012", "4A4F5953");
         check("FFFC0013", "00000000");
         -- The host's switches, bits 4..0 alone, ORed with the ports'
         wr("FFFC0010", "FFFFFFE1");            -- up
         check("FFFC0010", "00000019");
         check("FFFC0011", "00000002");
         wr("FFFC0011", "FFFFFFFF");
         check("FFFC0010", "00000019");
         check("FFFC0011", "0000001F");
         joy <= (others => '0');
         wait for 1 us;
         check("FFFC0010", "00000001");
         check("FFFC0011", "0000001F");
         wr("FFFC0011", "00000000");
         check("FFFC0011", "00000000");
         joy <= "00010" & "11000";              -- as before, for the other parts
         wait for 1 us;
         check("00000001", to_hstring(alias_v));
         check("FFFC0000", "00000010");         -- the keys are not changed
         check("FFFC0002", "00018000");
         wr("FFFC0011", "00000014");            -- left and fire, from here on

         report "tb_nicemon: the board's devices";
         check("FFFFFF90", "00000000");         -- all clear after reset
         wr("FFFFFF90", "0000A5C3");
         wr("FFFFFF91", "00000123");
         wr("FFFFFF92", "00000FED");
         wr("FFFFFF93", "76543210");
         wr("FFFFFF94", "FEDCBA98");
         check("FFFFFF90", "0000A5C3");
         check("FFFFFF91", "00000123");
         check("FFFFFF92", "00000FED");
         check("FFFFFF93", "76543210");
         check("FFFFFF94", "FEDCBA98");
         assert brd_led = X"A5C3" and brd_rgb0 = X"123" and brd_rgb1 = X"FED" and
                brd_seg = X"FEDCBA9876543210"
            report "tb_nicemon: the board's registers do not go out"
            severity failure;
         wr("FFFFFF91", "0000FFFF");            -- bits above the levels are dropped
         check("FFFFFF91", "00000FFF");
         brd_btn <= "10110";
         brd_sw  <= X"8001";
         wait for 100 ns;
         check("FFFFFF95", "00000016");
         check("FFFFFF96", "00008001");
         wr("FFFFFF95", "0000001F");            -- read only
         wr("FFFFFF96", "0000FFFF");
         check("FFFFFF95", "00000016");
         check("FFFFFF96", "00008001");
         wr("FFFFFF97", "00000007");            -- not registers
         check("FFFFFF97", "00000000");
         wr("FFFFFF9F", "00000001");            -- not a baud rate, dropped
         check("FFFFFF9F", "00895440");
         check("FFFFFF90", "0000A5C3");         -- the other words took no write
         brd_btn <= "00000";
         brd_sw  <= X"0000";
         wait for 100 ns;

         report "tb_nicemon: load " & G_COUNTERS_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_COUNTERS_FILE, first_v);
         wr("FFFFFF81", "00000021");            -- the cursor's column
         brd_btn <= "01001";
         brd_sw  <= X"1234";
         wait for 100 ns;
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");
         -- The start cleared the fetch statistics, which counted since the
         -- link cleared them, and the program stopped them
         read_word("00000100", fs_v);
         report "tb_nicemon: " & to_hstring(fs_v) & " cycles of fetch statistics";
         assert fs_v /= 0 and fs_v < 64
            report "tb_nicemon: the start does not clear the fetch statistics, or they do not count"
            severity failure;
         -- The FS_CAUSE words sum to FS_CYCLES, which stays stopped
         check("00000102", to_hstring(fs_v));
         check("FFFFFF61", to_hstring(fs_v));
         -- Every cycle of the multi-cycle core is OTHER
         if G_NICE = "multi" then
            check("00000101", to_hstring(fs_v));
         end if;
         check("00000103", "00000000");         -- FS_CTRL, stopped
         -- The microseconds, read right after the cycles
         read_word("00000104", cycles_v);
         read_word("00000105", micros_v);
         report "tb_nicemon: " & to_hstring(micros_v) & " microseconds after " &
                to_hstring(cycles_v) & " cycles, read by the core";
         assert micros_v /= 0 and
                (to_integer(micros_v) = to_integer(cycles_v) / (C_CLOCK_HZ / 1_000_000) or
                 to_integer(micros_v) = to_integer(cycles_v) / (C_CLOCK_HZ / 1_000_000) + 1)
            report "tb_nicemon: the core reads a microsecond counter that does not match the cycle counter"
            severity failure;
         check("00000106", "00000000");                                    -- TIME_HI
         check("00000107", "00005A5A");                                    -- the LEDs, written by the core
         assert brd_led = X"5A5A"
            report "tb_nicemon: the core's write to the LEDs does not go out"
            severity failure;
         check("00000108", "00000009");                                    -- the buttons
         check("00000109", "00001234");                                    -- the switches
         check("0000010A", "00001234");                                    -- the glyph's row, read at once
         check("FFFE1005", "00001234");
         check("0000010B", "0000" & to_hstring(C_FONT(16#41# * 32 + 9)));  -- Spleen's A
         check("0000010C", "0000" & to_hstring(C_FONT(16#41# * 32 + 9)));  -- the write dropped
         check("0000010D", "FFFE0000");                                    -- the font base
         check("0000010E", "00018000");                                    -- the keys, the write dropped
         assert scr_fnt_ram = '1'
            report "tb_nicemon: the core's font base does not select the font RAM"
            severity failure;
         -- A start does not clear the screen's and the board's registers
         check("FFFFFF81", "00000021");
         check("FFFFFF94", "FEDCBA98");
         check("FFFC0002", "00018000");         -- the host's keys
         check("FFFC0010", "00000019");         -- and its joysticks
         check("FFFC0011", "00000016");
         brd_btn <= "00000";
         brd_sw  <= X"0000";
         wait for 100 ns;

         report "tb_nicemon: clear the memory";
         wr("FFFFFFF0", "0000000D");
         check("FFFFFFF0", "00000009");                                    -- held: the clear ends the halt
         check("FFFFFFF1", "00000000");                                    -- and its reason
         check("00000000", "00000000");
         check("00000110", "00000000");
         check("FFFF0000", "00000000");                                    -- the screen
         check("FFFF07CF", "00000000");
         check("FFFFFF02", "00000000");                                    -- the top of the memory
         check("FFFFFF81", "00000000");                                    -- the screen's registers, as at the start
         check("FFFFFF82", "00000000");
         check("FFFFFF85", "00000000");
         check("FFFFFF86", "00000000");                                    -- the font base
         check("FFFC0002", "00018000");                                    -- the host's keys stay
         check("FFFC0011", "00000016");                                    -- and its joysticks
         assert scr_cur_x = 0 and scr_cur_y = 0 and scr_fnt_ram = '0'
            report "tb_nicemon: the clear does not reset the cursor and the font base"
            severity failure;
         check("FFFE0000", "00000000");                                    -- the font RAM
         check("FFFE1005", "00000000");
         check("FFFE1FFF", "00000000");
         check("FFFE2829", "0000" & to_hstring(C_FONT(16#41# * 32 + 9)));  -- the ROM stays
         check("FFFFFF87", "00000000");                                    -- the text
         check("FFFD2000", "00000000");                                    -- the palette
         check("FFFD20FF", "00000000");
         check("FFFD0000", "00000000");                                    -- the sprites
         check("FFFD00FF", "00000000");
         check("FFFD1001", "00000000");
         check("FFFD4000", "00000000");
         check("FFFD7FFF", "00000000");
         check("FFFD3000", "00000000");                                    -- the palettes of the rows
         check("FFFD31FF", "00000000");
         check("FFFF8000", "00000000");                                    -- the high-resolution mode's words
         check("FFFF9FFF", "00000000");
         check("FFFFFF93", "76543210");                                    -- the board's registers are kept
         check("FFFFFFB0", "C0A80141");                                    -- and the station's addresses

         report "tb_nicemon: load " & G_RESERVED_FILE;
         load(G_RESERVED_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         expect_halt("02");                     -- a reserved control word
         check("FFFFFFF1", "00000002");
         check("FFFFFF42", steps(G_RESERVED_STEPS));
         check("FFFFFFE1", "00000001");         -- R1
         check("FFFFFFEF", "00000007");         -- R15

         report "tb_nicemon: load " & G_BYTEWIN_FILE;
         wr("FFFFFFF0", "0000000D");
         load(G_BYTEWIN_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFF42", steps(G_BYTEWIN_STEPS));
         check("FFFFFFE1", "00000001");         -- R1, byte 0
         check("FFFFFFE2", "FFFFFF80");         -- R2, byte 3, signed
         check("FFFFFFE3", "000000FF");         -- R3, byte 2
         check("FFFFFFE4", "0000007F");         -- R4, byte 1, signed
         check("FFFFFFE5", "FFFF8001");         -- R5, halfword 1, signed
         check("FFFFFFE6", "00007FFF");         -- R6, halfword 0
         check("FFFFFFE7", "80017FFF");         -- R7, the word
         check("FFFFFFE8", "00007FFF");         -- R8, halfword 0, signed
         check("FFFFFFE9", "00000022");         -- R9, byte 2 of word 0x204
         check("FFFFFFEC", "00000078");         -- R12, indexed
         check("00000202", "AB007800");         -- bytes 1 and 3
         check("00000203", "CAFE1234");         -- halfwords 0 and 1
         check("00000204", "11223344");         -- the word
         check("20000809", "00000078");         -- the link reads a byte
         check("5000080E", "FFFFCAFE");         -- and a signed halfword
         wr("20000808", "123456EE");            -- and writes byte 0
         check("00000202", "AB0078EE");
      end if;

      if in_part(3) then
         report "tb_nicemon: load " & G_BREAK_FILE;
         wr("FFFFFFF0", "0000000D");
         check("FFFFFFF5", "00000004");         -- four breakpoints
         load(G_BREAK_FILE, first_v);
         wr("FFFFFFF8", "0000000B");            -- 0 at READ
         wr("FFFFFFF9", "00000012");            -- 1 at ROUTINE
         wr("FFFFFFF4", "00000003");
         check("FFFFFFF4", "00000003");
         wr_stop("00000008", pkt('x', "00"));
         check("FFFFFFF0", "00000018");         -- paused
         check("FFFFFFEF", "0000000B");         -- R15
         check("FFFFFFF6", "00000100");         -- the stop
         wr_stop("00000008", pkt('x', "01"));
         check("FFFFFFEF", "00000012");
         check("FFFFFFF6", "00000101");
         wr("FFFFFFF4", "00000000");
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFFF6", "00000000");
         check("FFFFFFE7", "00001234");         -- R7, from the routine

         report "tb_nicemon: the watchpoints";
         check("FFFFFFD5", "00000004");         -- four watchpoints
         wr("FFFFFFD8", "00000200");            -- 0 and 1 at the word READ reads
         wr("FFFFFFD9", "00000200");
         wr("FFFFFFD4", "00000001");            -- 0 on its reads
         check("FFFFFFD4", "00000001");
         wr("FFFFFFF0", "00000009");
         wr_stop("00000008", pkt('w', "00"));
         check("FFFFFFF0", "00000018");         -- paused
         check("FFFFFFEF", "0000000C");         -- R15 at TWO, after READ
         check("FFFFFFD6", "0000000B");         -- the hit at READ
         check("FFFFFFF6", "00000200");         -- the stop
         wr("FFFFFFD4", "00000008");            -- 1 on its writes
         wr_stop("00000008", pkt('w', "01"));
         check("FFFFFFD6", "00000014");         -- the hit at STORE
         check("FFFFFFF6", "00000201");
         check("00000200", "00001234");
         wr("FFFFFFD4", "00000000");
         wr("FFFFFFF0", "00000008");
         expect_halt("01");
         check("FFFFFFD6", "00000000");
         check("FFFFFFF6", "00000000");
         wr("FFFFFFF4", "00000001");            -- start again, to READ
         wr("FFFFFFF0", "00000009");
         wr_stop("00000008", pkt('x', "00"));
         check("FFFFFFF6", "00000100");

         report "tb_nicemon: the clear ends the stop";
         wr("FFFFFFF0", "0000000D");
         check("FFFFFFF6", "00000000");
         check("FFFFFFF0", "00000009");
         wr("FFFFFFF4", "00000000");

         report "tb_nicemon: load " & G_EOF_FILE;
         wr("FFFFFFF0", "0000000D");
         load(G_EOF_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         send_con("ab");
         expect_con("ab");
         send_break;
         expect_halt("01");
         check("FFFFFFE1", "00000200");         -- R1, the end of the input
         send_con("zz");                        -- dropped, as the core has halted
         check("FFFFFFF0", "0000000A");
         check("FFFFFFF3", "00000010");

         report "tb_nicemon: the keyboard";
         wr("FFFFFFF0", "00000009");
         kbd_send("xyz");                       -- dropped, as the core is held
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         kbd_send("0123456789abcdefXYZ.");
         expect_con("0123456789abcdefXYZ.");
         expect_halt("01");
         check("FFFFFFF0", "0000000A");

         report "tb_nicemon: the keyboard after a break";
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         send_con("ab");
         expect_con("ab");
         send_break;                            -- the line's input ends
         send_con("zz");                        -- dropped by the link
         kbd_send("cd.");                       -- the keys still come
         expect_con("cd.");
         expect_halt("01");
         check("FFFFFFF3", "00000010");         -- the FIFO is empty: no "zz"

         report "tb_nicemon: a connection over TCP renews the line";
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         net_on <= '1';                         -- a host connects: the link is on TCP
         net_renew;
         send_con("ab");
         expect_con("ab");
         net_break;                             -- the host's half-close
         send_con("zz");                        -- dropped by the link
         net_renew;                             -- the next host connects
         send_con("cd.");                       -- and its bytes reach the program
         expect_con("cd.");
         expect_halt("01");
         check("FFFFFFF3", "00000010");         -- the FIFO is empty: no "zz"
         check("FFFFFFB6", "8000119E");         -- NET_STATUS: a host, on port 4510
         net_on <= '0';                         -- the host leaves: the link goes back to the UART
         wait until rising_edge(clk);
         check("FFFFFFB6", "0000119E");

         report "tb_nicemon: a flood over TCP waits for a program that reads";
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         net_on <= '1';
         net_renew;
         t0_v := now;
         send_con(C_FLOOD & ".");               -- held back while the FIFO is full
         assert now - t0_v > 20 us
            report "tb_nicemon: the flood over TCP was not held back"
            severity failure;
         expect_con(C_FLOOD & ".");             -- none lost
         expect_halt("01");                     -- and no `o` before the halt
         check("FFFFFFF3", "00000010");

         report "tb_nicemon: a flood over TCP to a paused program gives one o";
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         wr_pause("00000018");
         send_con("0123456789abcdef");          -- fills the FIFO
         send_con("X");                         -- waits in the link
         t0_v := now;
         send_con("YZ");                        -- Z waits behind X, until the wait ends
         assert now - t0_v >= C_LINK_WAIT - 20 * C_PERIOD and
                now - t0_v <= C_LINK_WAIT + 200 * C_PERIOD
            report "tb_nicemon: the wait over TCP took " & time'image(now - t0_v) &
                   ", not " & time'image(C_LINK_WAIT)
            severity failure;
         expect_pkt("o#6F");                    -- X is lost
         check("FFFFFFF3", "00000000");         -- Y and Z are lost at once, with no second `o`
         wr("FFFFFFF0", "00000008");
         expect_con("0123456789abcdef");
         send_con(".");                         -- there is room again: no wait
         expect_con(".");
         expect_halt("01");

         report "tb_nicemon: a host that leaves during the wait";
         wr("FFFFFFF0", "00000009");
         load(G_FIFO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         wr_pause("00000018");
         send_con("0123456789abcdef");
         send_con("X");                         -- waits in the link
         t0_v := now;
         wait for 10 * C_PERIOD;
         net_on <= '0';                         -- the host leaves
         expect_pkt("o#6F");                    -- X is lost at once, and the `o` goes on the UART
         assert now - t0_v < C_LINK_WAIT / 2
            report "tb_nicemon: the byte waited after the host left"
            severity failure;
         wr("FFFFFFF0", "00000008");            -- over the UART
         expect_con("0123456789abcdef");
         send_con(".");
         expect_con(".");
         expect_halt("01");
      end if;

      if in_part(4) then
         report "tb_nicemon: load " & G_SD_FILE;
         wr("FFFFFFF0", "00000009");
         load(G_SD_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         -- The first Init after reset clocks 1024 bytes before the card's
         -- start-up (src/sd/sd_spi.vhd), which takes about 2 ms here.
         wait until running = '0' for 20 ms;
         expect_halt("01");
         check("FFFFFF42", steps(G_SD_STEPS));
         -- The words of "niceemu --sd0 sd.img -d 0x200:32" for the program
         check("00000200", "00000002");         -- SD_SLOTS
         check("00000201", "00000014");         -- present, changed
         check("00000202", "00000000");         -- SD_LAST before Init
         check("00000203", "00000002");         -- Read before Init: not ready
         check("00000204", "00000016");
         check("00000205", "0000020C");         -- Init: present, ready, type 2
         check("00000206", "000003FF");         -- SD_LAST
         check("00000207", "00000000");
         check("00000208", "00000000");         -- command 7 is ignored
         check("00000209", "00000000");         -- Read of sector 1
         check("0000020A", "0D0C0B0A");         -- bytes 512..515
         check("0000020B", "29282726");
         check("0000020C", "13121110");         -- chunk 15
         check("0000020D", "00000002");         -- SD_CHUNK takes bits 3..0
         check("0000020E", "4D4C4B4A");
         check("0000020F", "00000007");         -- sector 1024 is out of range
         check("00000210", "0000020E");
         check("00000211", "00000000");         -- Write of sector 0
         check("00000212", "81807F7E");         -- sector 1 again
         check("00000213", "CAFEF00D");         -- sector 0, as written
         check("00000214", "0D0C0B0A");
         check("00000215", "00000000");
         check("00000216", "00000001");         -- SD_SELECT takes bits 3..0
         check("00000217", "00000000");         -- slot 1 is empty
         check("00000218", "00000001");         -- Init: no card
         check("00000219", "00000002");
         check("0000021A", "00000006");         -- slot 0: not ready, not changed
         check("0000021B", "00000000");
         check("0000021C", "00000002");         -- Read: not ready
         check("0000021D", "00000001");         -- slot 5: no card
         check("0000021E", "FFFB0000");         -- SD_BUFFER
         check("0000021F", "00000001");         -- a write of SD_ERROR is ignored
         check("00000220", "FFFB0000");         -- and one of SD_BUFFER
         check("00000221", "0D0C0B0A");         -- the block of the buffer: word 0
         check("00000222", "13121110");         -- word 127
         check("00000223", "81807F7E");         -- word 29
         check("00000224", "DEADBEEF");         -- word 42 written, in SD_BUF2
         check("00000225", "600DF00D");         -- SD_BUF7 written, in word 47
         check("00000226", "00000005");         -- SD_CHUNK as it was
         check("00000227", "00000000");         -- Write of sector 0
         check("00000228", "A2A1A09F");         -- sector 1 again, word 100
         check("00000229", "11223344");         -- sector 0, as written
         check("0000022A", "DEADBEEF");
         check("FFFFFFA0", "0000020C");         -- the controller at the end
         check("FFFFFFA4", "00000000");
         check("FFFFFFA8", "ADACABAA");         -- chunk 5 of sector 0
         check("FFFFFFAF", "600DF00D");
         -- The link reaches the registers and the buffer while the core is
         -- halted. It starts no command here: with G_SD_HOLD_ACK its write
         -- would wait for the end of the command, and the bytes of the packet
         -- after it would be lost meanwhile. On the boards the ACK is not held.
         wr("FFFFFFA2", "0000000F");
         check("FFFFFFA2", "0000000F");
         check("FFFFFFAF", "13121110");         -- bytes 1020..1023 of the image
         -- The same through the block, which leaves SD_CHUNK alone, and whose
         -- reserved words read 0 and take no write
         check("FFFB0000", "0D0C0B0A");
         check("FFFB002A", "DEADBEEF");
         check("FFFB007F", "13121110");
         wr("FFFB007F", "12345678");
         check("FFFB007F", "12345678");
         check("FFFFFFAF", "12345678");
         check("FFFFFFA2", "0000000F");
         wr("FFFB0080", "0000ABCD");
         check("FFFB0080", "00000000");
         check("FFFB0000", "0D0C0B0A");
         check("FFFB00FF", "00000000");
      end if;

      if in_part(5) then
         report "tb_nicemon: load " & G_ETH_FILE;
         wr("FFFFFFF0", "00000009");
         -- niceemu's MAC address, as the frames of G_ETH_IN_FILE are to it
         wr("FFFFFFB1", "0000024E");
         wr("FFFFFFB2", "49434500");
         load(G_ETH_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         wait until running = '0' for 1 ms;
         expect_halt("01");
         check("FFFFFF42", steps(G_ETH_STEPS));
         -- The words of "niceemu --eth-in test/eth.in -d 0x200:46" for it
         check("00000200", "00000000");         -- ETH_CSR after reset
         check("00000201", "00000000");         -- ETH_RX_LEN
         check("00000202", "00000000");         -- ETH_DROPPED
         check("00000203", "00000003");         -- enabled, a frame waits
         check("00000204", "0000003C");         -- A
         check("00000205", "00000001");         -- C dropped
         check("00000206", "0000024E");         -- A's destination
         check("00000207", "49434500");
         check("00000208", "02000000");         -- its source
         check("00000209", "000188B5");         -- and the EtherType
         check("0000020A", "00010203");
         check("0000020B", "04050607");
         check("0000020C", "08090A0B");
         check("0000020D", "0C0D0E0F");
         check("0000020E", "10111213");         -- chunk 1
         check("0000020F", "00000000");         -- chunk 48
         check("00000210", "0000013F");         -- ETH_CHUNK after 0x1FF
         check("00000211", "0000000E");         -- B
         check("00000212", "000288B5");
         check("00000213", "000005EA");         -- L1, long
         check("00000214", "001188B5");
         check("00000215", "D8D9DADB");         -- its last 4 bytes
         check("00000216", "0000000E");         -- D, after L2 to L5
         check("00000217", "000388B5");
         check("00000218", "00000000");         -- the queue is empty
         check("00000219", "00000001");
         check("0000021A", "00000003");         -- F arrived after the send
         check("0000021B", "000005EA");         -- it lies around the end of the queue
         check("0000021C", "000688B5");
         check("0000021D", "00010203");
         check("0000021E", "70717273");
         check("0000021F", "D8D9DADB");
         check("00000220", "450088B5");         -- the send buffer
         check("00000221", "00000009");         -- no broadcasts
         check("00000222", "0000000B");         -- H, and not G, waits
         check("00000223", "0000000E");
         check("00000224", "000888B5");
         check("00000225", "00000002");         -- C and M dropped
         check("00000226", "00000003");         -- broadcasts again
         check("00000227", "0000000B");
         check("00000228", "00000014");         -- N, to everyone
         check("00000229", "000E88B5");
         check("0000022A", "00000000");         -- N released
         check("0000022B", "00000000");         -- after a write of 0
         check("0000022C", "00000000");
         check("0000022D", "00000000");
         -- The port at the end, as the link reads it while the core is halted
         check("FFFFFFC0", "00000000");
         check("FFFFFFC3", "00000100");
         check("FFFFFFC8", "0000FFFF");         -- the send buffer's first words
         check("FFFFFFC9", "FFFFFFFF");
         check("FFFFFFCA", "024E4943");
         check("FFFFFFCB", "450088B5");
      end if;

      if in_part(6) then
         report "tb_nicemon: the UART's baud rate";
         check("FFFFFF9F", "00895440");         -- 9000000, G_UART_BAUDRATE
         wr("FFFFFF9F", "00001234");            -- not a rate it takes, dropped
         check("FFFFFF9F", "00895440");
         -- The line quiet for longer than the wait, which then starts at the
         -- write
         wait for 1100 us;
         wr("FFFFFF9F", "001E8480");            -- 2000000, and the k at the old rate
         -- The new rate waits for 1 ms with nothing sent: a read before it
         -- is answered at the old rate, and starts the wait again
         wait for 600 us;
         check("FFFFFF9F", "001E8480");
         wait for 600 us;
         check("FFFFFF9F", "001E8480");
         wait for 1100 us;
         bit_time <= C_BIT_2M;
         wait for 1 us;                         -- for the new bit time to show
         check("FFFFFF9F", "001E8480");         -- at 2 Mbaud
         check("FFFFFFF2", "00000010");

         report "tb_nicemon: a reset while the core runs";
         wr("FFFFFF81", "00000021");
         wr("FFFFFF86", "FFFE0000");
         wr("FFFFFF85", "00000050");
         wr("FFFFFF90", "0000A5C3");
         wr("FFFFFFF8", "00001000");            -- a breakpoint the echo never reaches
         wr("FFFFFFF4", "00000001");
         wr("FFFFFFF0", "00000009");
         load(G_ECHO_FILE, first_v);
         wr("FFFFFFF0", "00000008");
         send_con("ab");
         expect_con("ab");
         wait until rising_edge(clk);
         rst      <= '1';
         bit_time <= C_BIT_TIME;
         wait for 100 ns;
         wait until rising_edge(clk);
         rst <= '0';
         -- The core boots from the ROM again, and the UART is back at
         -- G_UART_BAUDRATE
         expect_pkt("b10#C3");
         expect_con("Hello from the ROM!" & C_LF);
         expect_halt("01");
         check("FFFFFFF0", "00000002");
         check("000017FF", "00000002");         -- the RAM under BASIC's part has its
         check("000007FF", "00000001");         -- write after the lock: a reset keeps it closed
         check("00000901", "1122EE44");
         check("FFFFFF81", "00000000");         -- the screen's registers
         check("FFFFFF85", "00000000");
         check("FFFFFF86", "00000000");
         check("FFFC0002", "00010000");         -- the host's keys
         check("FFFC0010", "00000018");         -- and its joysticks
         check("FFFC0011", "00000002");
         check("FFFFFF90", "00000000");         -- the board's registers
         check("FFFFFF94", "00000000");
         check("FFFFFF9F", "00895440");         -- the baud rate
         check("FFFFFFB0", "00000000");         -- the station's addresses
         check("FFFFFFB2", "49434500");
         check("FFFFFFF4", "00000000");         -- the breakpoints
         check("FFFFFFF8", "00000000");
         assert scr_cur_x = 0 and scr_offs = 0 and brd_led = 0 and brd_seg = 0
            report "tb_nicemon: the reset does not clear the screen's and the board's registers"
            severity failure;
      end if;

      -- The sources of the random words that the part moves: the UART, a
      -- key, the buttons and the switches, and the card of slot 0
      assert (seen_0 and seen_1 and part_sources(G_PART)) = part_sources(G_PART)
         report "tb_nicemon: the sources that changed are " & to_hstring(seen_0 and seen_1)
         severity failure;
      assert pkt_len = pkt_pos_v and con_len = con_pos_v
         report "tb_nicemon: more output than expected: """ & con_str(con_pos_v + 1 to con_len) &
                """ and the packets """ & pkt_str(pkt_pos_v + 1 to pkt_len) & """"
         severity failure;

      report "tb_nicemon: PASS";
      stop(0);
   end process p_main;

   -- vsg_on length_003

end architecture simulation;
