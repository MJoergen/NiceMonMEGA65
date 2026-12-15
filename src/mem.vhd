-- The memory of the NiceMon system (src/nicemon.vhd): the RAM, the ROM, and
-- the screen, on the core's instruction bus and on port B, which the core's
-- data bus and the debug link share, and the clear of the memory.
--
-- THEORY OF OPERATION
-- The RAM has 2^G_RAM_ADDR_BITS words and repeats through the address
-- space. The ROM, 2^G_ROM_ADDR_BITS words from G_ROM_FILE, is in front of
-- the RAM at address 0 alone, while it is shown, and does not repeat with
-- the RAM: the words of the RAM under it are always at their other
-- addresses, the first of them 2^G_RAM_ADDR_BITS (issue #210). A build
-- without G_ROM_FILE has no ROM, and reads 0 there. The link's rom_hidden_i and
-- bit 1 of the core's rom_hide_i hide the whole ROM, and bit 0 of
-- rom_hide_i hides BASIC's part, the words of the ROM from G_ROM_BASIC
-- up, so that the RAM is there instead and the monitor's part stays
-- (issue #177). A hidden word is RAM on port A, on port B, and through
-- the byte windows. A fetch takes its memory from
-- rom_hide_i in the cycle that it is taken, and a write of the core to
-- 0xFFFFFF9D changes rom_hide_i at the end of the cycle that the bus takes
-- it, so a fetch taken in the next cycle sees the new map, as nice_cpu's
-- pipeline needs for a word that G_MAP_BASE names (issue #188). The screen is the
-- 2^G_SCR_ADDR_BITS words from 0xFFFF0000, memory of its own. Each is read
-- in the cycle after the address is given, as block RAM does.
--
-- Port A is the core's instruction bus, which never stalls. It reads an
-- aligned pair of words, the word at the lower address in bits 31..0, and
-- acknowledges it in the next cycle. A pair lies wholly in the RAM, the
-- ROM, the screen, or the I/O page, 0xFFFFFF00-FF, so the address of its
-- first word decides where it is read; a pair in the I/O page reads 0
-- (ISA.md §8.3). A reset of the core (core_rst_i) drops the acknowledges
-- of the fetches in flight, and an acknowledge that comes while CYC is low
-- is dropped, as Wishbone ignores it.
--
-- Port B takes the request that nicemon takes in this cycle, when it is to
-- memory (stb_i), and its address, which nicemon drives in every cycle.
-- A write goes to the screen, or else to the RAM, also when it is to the
-- ROM while the ROM is shown: then it writes the RAM under the ROM, which
-- a read sees once the ROM is hidden, or at another address of the word.
-- A write to the shown ROM also goes
-- to the ROM when it is to BASIC's part, by the link (link_i), or by the
-- core while the lock is open. A write by the
-- core to the monitor's part, the words below, closes the lock, which nothing opens
-- again but a configuration of the FPGA: not a reset, a start, or a
-- clear (issue #153, doc/BASIC_ROM.md). A fetch does not close it, as
-- the core fetches ahead of what it runs. The write to the ROM is
-- registered, and reaches the ROM's port B in the next cycle, which keeps
-- the ROM's block RAMs off the core's store paths. rom_wr_o says, in the
-- cycle of the request, that it is such a write, and nicemon then takes
-- no request in the next cycle, whose port B the write has. A read
-- after it returns the word written. A read returns the word of the
-- memory of its address on rdata_o, in the next cycle. For the core's
-- path from the RAM, which has the least slack at 100 MHz, the words of
-- the three memories also come out on their own, on rdata_ram_o,
-- rdata_rom_o, and rdata_scr_o, and b_mem_o says, in the cycle of the
-- request, in which of them its word will be, one bit each: nicemon
-- registers that with the other sources of its read data, so that it
-- picks the word with one AND-OR of registered bits, not with a chain of
-- multiplexers.
--
-- Port B has the byte windows of nice_cpu's DEVICES.md §9. An address A
-- whose top four bits are 1 to 5 reaches the word W = (A >> 2) AND
-- 0x03FFFFFF, which lies in the RAM, or in the ROM while it is shown, as
-- a plain address W does, and never in the screen. A write through the
-- byte windows, 2 and 3, writes bits 7..0 of the value to byte A mod 4 of
-- W, and one through the halfword windows, 4 and 5, bits 15..0 to
-- halfword bit 1 of A, with the RAM's byte enables, in one access. A read
-- returns the word W on rdata_o, and on rdata_win_o the value of its
-- window: that byte or halfword, zero-extended by windows 2 and 4 and
-- sign-extended by 3 and 5, or the whole word in window 1 and outside the
-- windows. The window and bits 1..0 of A are kept for the cycle of the
-- read's word. rdata_win_o is a LUT level or two later than rdata_o, too
-- late for the core's path from the RAM at 100 MHz, so nicemon registers
-- it and acknowledges a read through windows 2 to 5 a cycle later. Port A does
-- not decode the windows: a fetch there reads the RAM that the address
-- aliases, as the ROM is at 0 alone, which DEVICES.md §9 allows. Every write to the
-- screen is also given out on scr_*_o, a cycle late, for a display that
-- keeps a copy (src/video/text.vhd). The register keeps the core's store
-- paths short, for the display lies far from the core on the FPGA.
--
-- A clear starts with clear_i, and writes 0 to one word of the RAM and one
-- of the screen in each cycle, the RAM under the ROM included, through
-- 2^C_CLR_BITS cycles, while clearing_o is high. Then clear_done_o is high
-- for a cycle. nicemon takes no request meanwhile.
--
-- With G_FORMAL, it states the properties that formal/mem.sby proves: each
-- write reaches the screen or the RAM, by its address, and no other, in
-- the bytes of its window, a write reaches the ROM a cycle late, and only
-- BASIC's part, while it is shown,
-- the lock closes only by the core's write to the monitor's part, and
-- never opens, the clear writes
-- 0 to every word, a read returns the word of the memory of its address,
-- and each fetch is acknowledged once.
--
-- RESET
-- Synchronous. Reset ends a clear, and drops the acknowledges of the
-- fetches; the core's reset drops those too. The memory is not changed.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

entity mem is
   generic (
      G_RAM_ADDR_BITS : natural;
      -- The screen has 2^G_SCR_ADDR_BITS words.
      G_SCR_ADDR_BITS : natural;
      -- The ROM: 2^G_ROM_ADDR_BITS words from the .bin file G_ROM_FILE, or
      -- none when the file name is empty
      G_ROM_FILE      : string  := "";
      G_ROM_ADDR_BITS : natural;
      -- BASIC's part of the ROM takes writes (issue #153), or none, so
      -- that the ROM takes fewer block RAMs, as on the Nexys4DDR
      G_ROM_WRITE     : boolean := true;
      -- The first word of BASIC's part, below 2^G_ROM_ADDR_BITS: BASIC_BASE
      -- of monitor/common.nasm
      G_ROM_BASIC     : natural;
      -- Start the RAM with any contents, for formal/nicemon.sby
      G_RAM_ANY       : boolean := false;
      -- The properties for formal/mem.sby; implies G_RAM_ANY
      G_FORMAL        : boolean := false
   );
   port (
      clk_i        : in  std_logic;
      rst_i        : in  std_logic;
      -- Bit 3 of the link's control register: the ROM is hidden, and the
      -- RAM is at 0
      rom_hidden_i : in  std_logic;
      -- The core's hiding of the ROM, 0xFFFFFF9D (src/board_io.vhd): bit 0
      -- hides BASIC's part, and bit 1 the whole ROM
      rom_hide_i   : in  std_logic_vector(1 downto 0);
      -- The request on port B is the link's, not the core's
      link_i       : in  std_logic;
      -- The request writes the ROM, in the next cycle, which takes no
      -- request then
      rom_wr_o     : out std_logic;
      -- Port A: the core's instruction bus, with the pair address
      core_rst_i   : in  std_logic;
      ibus_cyc_i   : in  std_logic;
      ibus_stb_i   : in  std_logic;
      ibus_addr_i  : in  std_logic_vector(30 downto 0);
      ibus_ack_o   : out std_logic;
      ibus_data_o  : out std_logic_vector(63 downto 0);
      -- Port B: the address of the request, the core's or the link's, and
      -- stb_i when it is taken in this cycle and is to memory
      stb_i        : in  std_logic;
      we_i         : in  std_logic;
      addr_i       : in  std_logic_vector(31 downto 0);
      wdata_i      : in  std_logic_vector(31 downto 0);
      -- The word read by the request one cycle earlier, and its value
      -- through the request's byte window
      rdata_o      : out std_logic_vector(31 downto 0);
      rdata_win_o  : out std_logic_vector(31 downto 0);
      -- The memory of addr_i, one bit each: bit 0 the RAM, bit 1 the ROM,
      -- and bit 2 the screen; and the word that each read, as rdata_o is
      b_mem_o      : out std_logic_vector(2 downto 0);
      rdata_ram_o  : out std_logic_vector(31 downto 0);
      rdata_rom_o  : out std_logic_vector(31 downto 0);
      rdata_scr_o  : out std_logic_vector(31 downto 0);
      -- The clear: its start, while it runs, and a pulse at its end
      clear_i      : in  std_logic;
      clearing_o   : out std_logic;
      clear_done_o : out std_logic;
      -- The writes to the screen: the word's offset from 0xFFFF0000, and
      -- the word written
      scr_we_o     : out std_logic;
      scr_addr_o   : out std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      scr_data_o   : out std_logic_vector(31 downto 0)
   );
end entity mem;

architecture synthesis of mem is

   -- The screen: 0xFFFF0000 and the 2^G_SCR_ADDR_BITS words from it
   constant C_SCR_BITS : natural := G_SCR_ADDR_BITS;
   -- 0xFFFF0000 without its low C_SCR_BITS bits: bits 31..16 are '1' and
   -- the rest '0'. That holds only for C_SCR_BITS <= 16, which the assert
   -- below checks.
   constant C_SCR_BASE : std_logic_vector(31 downto C_SCR_BITS) := (31 downto 16 => '1', others => '0');

   -- The clearing counts through the larger of the RAM and the screen.
   constant C_CLR_BITS : natural := maximum(G_RAM_ADDR_BITS, C_SCR_BITS);

   -- Whether a word address is in the ROM's range, which is at 0 alone
   function in_rom(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return or(addr(31 downto G_ROM_ADDR_BITS)) = '0';
   end function in_rom;

   -- G_ROM_BASIC as an address of the ROM, without numeric_std_unsigned's
   -- to_slv, which CI's GHDL cannot synthesize
   function rom_basic return std_logic_vector is
      variable res_v : std_logic_vector(G_ROM_ADDR_BITS - 1 downto 0);
      variable n_v   : natural := G_ROM_BASIC;
   begin
      for i in 0 to G_ROM_ADDR_BITS - 1 loop
         if n_v mod 2 = 1 then
            res_v(i) := '1';
         else
            res_v(i) := '0';
         end if;
         n_v := n_v / 2;
      end loop;
      return res_v;
   end function rom_basic;

   constant C_ROM_BASIC : std_logic_vector(G_ROM_ADDR_BITS - 1 downto 0) := rom_basic;

   -- Whether a word address of the ROM is in BASIC's part
   function in_basic(addr : std_logic_vector(31 downto 0)) return boolean is
   begin
      return addr(G_ROM_ADDR_BITS - 1 downto 0) >= C_ROM_BASIC;
   end function in_basic;

   -- The memory that a memory address lands in: the screen, the ROM while
   -- its part is shown, or else the RAM
   type t_mem is (MEM_RAM, MEM_ROM, MEM_SCR);

   -- The byte window of a data address (DEVICES.md §9), by its top four
   -- bits, 1 to 5, or none
   type t_win is (WIN_NONE, WIN_WORD, WIN_BYTE, WIN_SBYTE, WIN_HALF, WIN_SHALF);

   function win_of(addr : std_logic_vector(31 downto 0)) return t_win is
   begin

      case addr(31 downto 28) is
         when "0001" => return WIN_WORD;
         when "0010" => return WIN_BYTE;
         when "0011" => return WIN_SBYTE;
         when "0100" => return WIN_HALF;
         when "0101" => return WIN_SHALF;
         when others => return WIN_NONE;
      end case;

   end function win_of;

   -- The word address that a data address reaches: (A >> 2) AND 0x03FFFFFF
   -- in a window, else A itself
   function word_of(addr : std_logic_vector(31 downto 0)) return std_logic_vector is
   begin
      if win_of(addr) = WIN_NONE then
         return addr;
      end if;
      return "000000" & addr(27 downto 2);
   end function word_of;

   -- The bytes that a write through window win changes, bit i for bits
   -- 8i + 7..8i, with lane = bits 1..0 of its address
   function lanes_of(win  : t_win;
                     lane : std_logic_vector(1 downto 0)) return std_logic_vector is
   begin

      case win is
         when WIN_BYTE | WIN_SBYTE =>

            case lane is
               when "00" => return "0001";
               when "01" => return "0010";
               when "10" => return "0100";
               when others => return "1000";
            end case;

         when WIN_HALF | WIN_SHALF =>
            if lane(1) = '1' then
               return "1100";
            end if;
            return "0011";
         when others =>
            return "1111";
      end case;

   end function lanes_of;

   -- The value of a write through window win, in every lane that it may
   -- change: bits 7..0 in each byte, or bits 15..0 in each halfword
   function lane_data(win  : t_win;
                      data : std_logic_vector(31 downto 0)) return std_logic_vector is
   begin

      case win is
         when WIN_BYTE | WIN_SBYTE =>
            return data(7 downto 0) & data(7 downto 0) & data(7 downto 0) & data(7 downto 0);
         when WIN_HALF | WIN_SHALF =>
            return data(15 downto 0) & data(15 downto 0);
         when others =>
            return data;
      end case;

   end function lane_data;

   -- What a read through window win returns of word, with lane = bits 1..0
   -- of its address
   function win_read(win  : t_win;
                     lane : std_logic_vector(1 downto 0);
                     word : std_logic_vector(31 downto 0)) return std_logic_vector is
      variable byte_v : std_logic_vector(7 downto 0);
      variable half_v : std_logic_vector(15 downto 0);
   begin

      case lane is
         when "00" => byte_v := word(7 downto 0);
         when "01" => byte_v := word(15 downto 8);
         when "10" => byte_v := word(23 downto 16);
         when others => byte_v := word(31 downto 24);
      end case;

      if lane(1) = '1' then
         half_v := word(31 downto 16);
      else
         half_v := word(15 downto 0);
      end if;

      case win is
         when WIN_BYTE => return X"000000" & byte_v;
         when WIN_SBYTE => return (31 downto 8 => byte_v(7)) & byte_v;
         when WIN_HALF => return X"0000" & half_v;
         when WIN_SHALF => return (31 downto 16 => half_v(15)) & half_v;
         when others => return word;
      end case;

   end function win_read;

   function mem_of(addr       : std_logic_vector(31 downto 0);
                   rom_hidden : std_logic;
                   rom_hide   : std_logic_vector(1 downto 0)) return t_mem is
   begin
      if addr(31 downto C_SCR_BITS) = C_SCR_BASE then
         return MEM_SCR;
      elsif rom_hidden = '0' and rom_hide(1) = '0' and in_rom(addr) and
            not (rom_hide(0) = '1' and in_basic(addr)) then
         return MEM_ROM;
      end if;
      return MEM_RAM;
   end function mem_of;

   -- The clear: the address, and a pulse when it is done
   signal clearing : std_logic := '0';
   signal clr_addr : std_logic_vector(C_CLR_BITS - 1 downto 0);
   signal clr_done : std_logic := '0';

   -- Port A: the first word of the pair, and where the pair was read
   signal ibus_word : std_logic_vector(31 downto 0);
   signal ibus_ack  : std_logic := '0';
   signal ibus_io   : std_logic := '0';
   signal ibus_mem  : t_mem     := MEM_RAM;

   -- Port B: the window and the word address of the request, and the
   -- memory, the window, and bits 1..0 of the address of the last one
   signal b_win   : t_win;
   signal b_word  : std_logic_vector(31 downto 0);
   signal rd_mem  : t_mem                        := MEM_RAM;
   signal rd_win  : t_win                        := WIN_NONE;
   signal rd_lane : std_logic_vector(1 downto 0) := "00";
   signal rd_word : std_logic_vector(31 downto 0);

   -- The RAM's ports
   signal ram_a_addr  : std_logic_vector(G_RAM_ADDR_BITS - 2 downto 0);
   signal ram_a_data  : std_logic_vector(63 downto 0);
   signal ram_b_addr  : std_logic_vector(G_RAM_ADDR_BITS - 1 downto 0);
   signal ram_b_we    : std_logic_vector(3 downto 0);
   signal ram_b_wdata : std_logic_vector(31 downto 0);
   signal ram_b_rdata : std_logic_vector(31 downto 0);

   -- The ROM, read at the addresses of the RAM's ports, but for port B in
   -- the cycle of a write, which has its own
   signal rom_a_data : std_logic_vector(63 downto 0);
   signal rom_b_data : std_logic_vector(31 downto 0);
   signal rom_b_addr : std_logic_vector(G_ROM_ADDR_BITS - 1 downto 0);

   -- The lock of BASIC's part, which only a configuration opens; the
   -- request that writes BASIC's part, and the one that closes the lock;
   -- and the write, a cycle late: the bytes, the address, and the word
   signal rom_lock  : std_logic := '0';
   signal rom_wr    : std_logic;
   signal rom_close : std_logic;
   signal rom_we    : std_logic_vector(3 downto 0) := "0000";
   signal rom_waddr : std_logic_vector(G_ROM_ADDR_BITS - 1 downto 0);
   signal rom_wdata : std_logic_vector(31 downto 0);

   -- The screen, like the RAM, written with ram_b_wdata
   signal scr_a_data  : std_logic_vector(63 downto 0);
   signal scr_b_addr  : std_logic_vector(C_SCR_BITS - 1 downto 0);
   signal scr_b_we    : std_logic;
   signal scr_b_rdata : std_logic_vector(31 downto 0);

begin

   assert G_ROM_ADDR_BITS < G_RAM_ADDR_BITS
      report "mem: the ROM must leave room for RAM above it"
      severity failure;

   assert G_ROM_BASIC > 0 and G_ROM_BASIC < 2 ** G_ROM_ADDR_BITS
      report "mem: BASIC's part must lie inside the ROM, above the monitor's"
      severity failure;

   assert C_SCR_BITS <= 16
      report "mem: the screen must lie in 0xFFFF0000-FFFF"
      severity failure;

   ---------------------------------------------------------------------------
   -- Port A: the instruction bus
   ---------------------------------------------------------------------------

   ibus_word  <= ibus_addr_i & '0';
   ram_a_addr <= ibus_addr_i(G_RAM_ADDR_BITS - 2 downto 0);

   p_ibus : process (clk_i)
   begin
      if rising_edge(clk_i) then
         ibus_ack <= ibus_cyc_i and ibus_stb_i;
         ibus_io  <= and(ibus_word(31 downto 8));
         ibus_mem <= mem_of(ibus_word, rom_hidden_i, rom_hide_i);
         if rst_i = '1' or core_rst_i = '1' then
            ibus_ack <= '0';
         end if;
      end if;
   end process p_ibus;

   ibus_ack_o  <= ibus_ack and ibus_cyc_i;
   ibus_data_o <= (others => '0') when ibus_io = '1' else
                  scr_a_data when ibus_mem = MEM_SCR else
                  rom_a_data when ibus_mem = MEM_ROM else
                  ram_a_data;


   ---------------------------------------------------------------------------
   -- Port B and the clear
   ---------------------------------------------------------------------------

   b_win  <= win_of(addr_i);
   b_word <= word_of(addr_i);

   ram_b_addr  <= clr_addr(G_RAM_ADDR_BITS - 1 downto 0) when clearing = '1' else
                  b_word(G_RAM_ADDR_BITS - 1 downto 0);
   ram_b_wdata <= (others => '0') when clearing = '1' else
                  lane_data(b_win, wdata_i);
   scr_b_addr  <= clr_addr(C_SCR_BITS - 1 downto 0) when clearing = '1' else
                  addr_i(C_SCR_BITS - 1 downto 0);

   -- A write is served in the cycle that its request is taken, and in no
   -- other cycle. While the memory is cleared, both are written. The
   -- screen lies beyond the windows, so its writes are of whole words. A
   -- write to the shown ROM writes the RAM under it, so that a program
   -- that hides the ROM never harms it (issue #177).
   p_we : process (all)
   begin
      ram_b_we <= "0000";
      scr_b_we <= '0';
      if clearing = '1' then
         ram_b_we <= "1111";
         scr_b_we <= '1';
      elsif stb_i = '1' and we_i = '1' then

         case mem_of(b_word, rom_hidden_i, rom_hide_i) is
            when MEM_SCR => scr_b_we <= '1';
            when MEM_ROM | MEM_RAM => ram_b_we <= lanes_of(b_win, addr_i(1 downto 0));
         end case;

      end if;
   end process p_we;

   p_b : process (clk_i)
   begin
      if rising_edge(clk_i) then
         clr_done <= '0';

         if stb_i = '1' then
            rd_mem  <= mem_of(b_word, rom_hidden_i, rom_hide_i);
            rd_win  <= b_win;
            rd_lane <= addr_i(1 downto 0);
         end if;

         if clearing = '1' then
            clr_addr <= clr_addr + 1;
            if and(clr_addr) = '1' then
               clearing <= '0';
               clr_done <= '1';
            end if;
         elsif clear_i = '1' then
            clearing <= '1';
            clr_addr <= (others => '0');
         end if;

         if rst_i = '1' then
            clearing <= '0';
            clr_done <= '0';
         end if;
      end if;
   end process p_b;

   rd_word     <= scr_b_rdata when rd_mem = MEM_SCR else
              rom_b_data when rd_mem = MEM_ROM else
              ram_b_rdata;
   rdata_o     <= rd_word;
   rdata_win_o <= win_read(rd_win, rd_lane, rd_word);

   with mem_of(b_word, rom_hidden_i, rom_hide_i) select b_mem_o <=
      "001" when MEM_RAM,
      "010" when MEM_ROM,
      "100" when MEM_SCR;

   ---------------------------------------------------------------------------
   -- The writes to the ROM and the lock
   ---------------------------------------------------------------------------

   rom_wr    <= '1' when stb_i = '1' and we_i = '1' and clearing = '0' and
                         mem_of(b_word, rom_hidden_i, rom_hide_i) = MEM_ROM and
                         in_basic(b_word) and
                         (link_i = '1' or rom_lock = '0') else
                '0';
   rom_close <= '1' when stb_i = '1' and we_i = '1' and clearing = '0' and link_i = '0' and
                         mem_of(b_word, rom_hidden_i, rom_hide_i) = MEM_ROM and
                         not in_basic(b_word) else
                '0';
   rom_wr_o  <= rom_wr;

   p_rom_wr : process (clk_i)
   begin
      if rising_edge(clk_i) then
         rom_we    <= "0000";
         if rom_wr = '1' then
            rom_we <= lanes_of(b_win, addr_i(1 downto 0));
         end if;
         rom_waddr <= b_word(G_ROM_ADDR_BITS - 1 downto 0);
         rom_wdata <= lane_data(b_win, wdata_i);
         if rom_close = '1' then
            rom_lock <= '1';
         end if;
      end if;
   end process p_rom_wr;

   rom_b_addr <= rom_waddr when rom_we /= "0000" else
                 ram_b_addr(G_ROM_ADDR_BITS - 1 downto 0);

   rdata_ram_o <= ram_b_rdata;
   rdata_rom_o <= rom_b_data;
   rdata_scr_o <= scr_b_rdata;

   clearing_o   <= clearing;
   clear_done_o <= clr_done;

   p_scr_out : process (clk_i)
   begin
      if rising_edge(clk_i) then
         scr_we_o   <= scr_b_we;
         scr_addr_o <= scr_b_addr;
         scr_data_o <= ram_b_wdata;
      end if;
   end process p_scr_out;


   ---------------------------------------------------------------------------
   -- The memories
   ---------------------------------------------------------------------------

   i_ram : entity work.ram
      generic map (
         G_ADDR_BITS => G_RAM_ADDR_BITS,
         G_FORMAL    => G_FORMAL or G_RAM_ANY
      )
      port map (
         clk_i     => clk_i,
         a_addr_i  => ram_a_addr,
         a_data_o  => ram_a_data,
         b_addr_i  => ram_b_addr,
         b_we_i    => ram_b_we,
         b_wdata_i => ram_b_wdata,
         b_rdata_o => ram_b_rdata
      ); -- i_ram

   gen_rom : if G_ROM_FILE /= "" generate

      -- The ROM, read at the addresses of both memory ports. Its words are
      -- taken instead of the RAM's while it is not hidden.
      i_rom : entity work.rom
         generic map (
            G_ADDR_BITS => G_ROM_ADDR_BITS,
            G_INIT_FILE => G_ROM_FILE,
            G_WRITE     => G_ROM_WRITE
         )
         port map (
            clk_i     => clk_i,
            a_addr_i  => ram_a_addr(G_ROM_ADDR_BITS - 2 downto 0),
            a_data_o  => rom_a_data,
            b_addr_i  => rom_b_addr,
            b_we_i    => rom_we,
            b_wdata_i => rom_wdata,
            b_data_o  => rom_b_data
         ); -- i_rom

   end generate gen_rom;

   gen_no_rom : if G_ROM_FILE = "" generate

      rom_a_data <= (others => '0');
      rom_b_data <= (others => '0');

   end generate gen_no_rom;

   -- The screen, at 0xFFFF0000. It is memory, as in the emulator, so the link
   -- can read what a program wrote there. Without it the address would
   -- land at word 0 of the main memory.
   i_scr : entity work.ram
      generic map (
         G_ADDR_BITS => C_SCR_BITS
      )
      port map (
         clk_i     => clk_i,
         a_addr_i  => ibus_addr_i(C_SCR_BITS - 2 downto 0),
         a_data_o  => scr_a_data,
         b_addr_i  => scr_b_addr,
         b_we_i    => (others => scr_b_we),
         b_wdata_i => ram_b_wdata,
         b_rdata_o => scr_b_rdata
      ); -- i_scr


   ---------------------------------------------------------------------------
   -- The properties of formal/mem.sby. The memories themselves are
   -- src/ram.vhd and src/rom.vhd; these check what reaches their ports and
   -- what is taken from them. formal/formal_mem.vhd checks the words read
   -- against a model of one word of the RAM and one of the screen.
   ---------------------------------------------------------------------------

   gen_formal : if G_FORMAL generate
      -- The memory of port B's address, and of port A's pair
      signal f_mem   : t_mem;
      signal f_imem  : t_mem;
      signal f_ifull : std_logic;
      -- The last cycle of a clear
      signal f_last : std_logic;
      -- What a write of this request would write to the ROM: its bytes,
      -- and its word in them
      signal f_lanes : std_logic_vector(3 downto 0);
      signal f_ldata : std_logic_vector(31 downto 0);
      signal f_upper : std_logic;
   begin

      f_lanes <= lanes_of(b_win, addr_i(1 downto 0));
      f_ldata <= lane_data(b_win, wdata_i);
      f_upper <= '1' when in_basic(b_word) else '0';

      f_mem   <= mem_of(b_word, rom_hidden_i, rom_hide_i);
      f_imem  <= mem_of(ibus_word, rom_hidden_i, rom_hide_i);
      f_ifull <= and(ibus_word(31 downto 8));
      f_last  <= clearing and and(clr_addr);

      -- psl default clock is rising_edge(clk_i);

      -- A write reaches the screen, or else the RAM, the RAM under the ROM
      -- too while the ROM is shown, at the word that its window reaches,
      -- in the bytes of its window, and no other. formal_mem.vhd checks
      -- the windows' bytes against a model of its own.
      -- psl f_we_ram : assert always
      --    clearing = '0' ->
      --    (ram_b_we /= 0) = (stb_i = '1' and we_i = '1' and f_mem /= MEM_SCR) and
      --    (ram_b_we = 0 or ram_b_we = lanes_of(b_win, addr_i(1 downto 0))) and
      --    ram_b_addr = b_word(G_RAM_ADDR_BITS - 1 downto 0) and
      --    ram_b_wdata = lane_data(b_win, wdata_i);
      -- psl f_we_scr : assert always
      --    clearing = '0' ->
      --    (scr_b_we = '1') = (stb_i = '1' and we_i = '1' and f_mem = MEM_SCR) and
      --    scr_b_addr = addr_i(C_SCR_BITS - 1 downto 0);

      -- A word is in the ROM only while its part is shown: never while
      -- the link or bit 1 hides the whole ROM, and never in BASIC's part
      -- while bit 0 hides it.
      -- psl f_hide_all : assert always
      --    (rom_hidden_i = '1' or rom_hide_i(1) = '1') -> f_mem /= MEM_ROM and f_imem /= MEM_ROM;
      -- psl f_hide_basic : assert always
      --    rom_hide_i(0) = '1' and f_upper = '1' -> f_mem /= MEM_ROM;

      -- The ROM is at the first words of the address space alone, and not
      -- in the repeats of the RAM.
      -- psl f_rom_at_0 : assert always
      --    (f_mem = MEM_ROM -> b_word < 2 ** G_ROM_ADDR_BITS) and
      --    (f_imem = MEM_ROM -> ibus_word < 2 ** G_ROM_ADDR_BITS);

      -- A write reaches the ROM in the cycle after its request, at the word
      -- and in the bytes of its window, when it is to BASIC's part with the
      -- ROM shown, and by the link or while the lock is open; else nothing
      -- reaches the ROM. Port B of the ROM then has the write's address.
      -- psl f_rom_write : assert always
      --    {rom_wr} |=>
      --    {rom_we = prev(f_lanes) and rom_wdata = prev(f_ldata) and
      --     rom_waddr = prev(b_word(G_ROM_ADDR_BITS - 1 downto 0))};
      -- psl f_rom_no_write : assert always {not rom_wr} |=> {rom_we = 0};
      -- psl f_rom_wr : assert always
      --    rom_wr = '1' <->
      --    (stb_i = '1' and we_i = '1' and clearing = '0' and f_mem = MEM_ROM and f_upper = '1' and
      --     (link_i = '1' or rom_lock = '0'));
      -- psl f_rom_part : assert always rom_we /= 0 -> rom_b_addr >= C_ROM_BASIC;
      -- psl f_rom_addr : assert always rom_we /= 0 -> rom_b_addr = rom_waddr;

      -- The lock never opens, and closes only with a write by the core to
      -- the monitor's part with the ROM shown, which a fetch is not.
      -- psl f_lock_stays : assert always {rom_lock} |=> {rom_lock};
      -- psl f_lock_close : assert always {not rom_lock} |=> {rom_lock = prev(rom_close)};
      -- psl f_rom_close : assert always
      --    rom_close = '1' <->
      --    (stb_i = '1' and we_i = '1' and clearing = '0' and link_i = '0' and
      --     f_mem = MEM_ROM and f_upper = '0');
      -- psl c_lock : cover {rom_wr and not link_i and not rst_i; true[*]; rom_lock; rom_wr and link_i};

      -- The clear writes 0 to both memories at clr_addr, which counts from
      -- 0 through every address, and then ends, with clear_done_o for a
      -- cycle. It starts only with clear_i.
      -- psl f_clr_we : assert always
      --    clearing = '1' ->
      --    ram_b_we = "1111" and scr_b_we = '1' and ram_b_wdata = 0 and
      --    ram_b_addr = clr_addr(G_RAM_ADDR_BITS - 1 downto 0) and
      --    scr_b_addr = clr_addr(C_SCR_BITS - 1 downto 0);
      -- psl f_clr_start : assert always
      --    {clear_i and not clearing and not rst_i} |=> {clearing = '1' and clr_addr = 0};
      -- psl f_clr_step : assert always
      --    {clearing and not f_last and not rst_i} |=>
      --    {clearing = '1' and clr_addr = prev(clr_addr) + 1};
      -- psl f_clr_end : assert always
      --    {f_last and not rst_i} |=> {not clearing and clr_done};
      -- psl f_clr_idle : assert always
      --    {(not clearing and not clear_i) or rst_i} |=> {not clearing};
      -- psl f_clr_once : assert always
      --    {not f_last or rst_i} |=> {not clr_done};

      -- A read returns the word of the memory of its address, which the
      -- memory reads at the address of f_we_ram and f_we_scr, and its byte
      -- or halfword through a window on rdata_win_o.
      -- psl f_read : assert always
      --    {stb_i = '1' and we_i = '0'} |=>
      --    {rd_win = prev(b_win) and rd_lane = prev(addr_i(1 downto 0)) and
      --     rdata_o = rd_word and rdata_win_o = win_read(rd_win, rd_lane, rd_word) and
      --     ((prev(f_mem) = MEM_RAM and rd_word = ram_b_rdata) or
      --      (prev(f_mem) = MEM_ROM and rd_word = rom_b_data) or
      --      (prev(f_mem) = MEM_SCR and rd_word = scr_b_rdata))};

      -- Each fetch is acknowledged once, in the next cycle, unless the core
      -- is reset or drops CYC, and its pair is read from the memory of its
      -- address, or is 0 in the I/O page.
      -- psl f_fetch_ack : assert always
      --    {ibus_cyc_i and ibus_stb_i and not core_rst_i and not rst_i} |=>
      --    {ibus_ack_o = ibus_cyc_i};
      -- psl f_fetch_once : assert always
      --    {not (ibus_cyc_i and ibus_stb_i) or core_rst_i or rst_i} |=> {not ibus_ack_o};
      -- psl f_fetch_cyc : assert always ibus_ack_o = '1' -> ibus_cyc_i = '1';
      -- psl f_fetch : assert always
      --    {true} |=>
      --    {(prev(f_ifull) = '1' and ibus_data_o = 0) or
      --     (prev(f_ifull) = '0' and
      --      ((prev(f_imem) = MEM_RAM and ibus_data_o = ram_a_data) or
      --       (prev(f_imem) = MEM_ROM and ibus_data_o = rom_a_data) or
      --       (prev(f_imem) = MEM_SCR and ibus_data_o = scr_a_data)))};

      -- The display hears of each write to the screen, a cycle late.
      -- psl f_scr_out : assert always
      --    {true} |=>
      --    {scr_we_o = prev(scr_b_we) and scr_addr_o = prev(scr_b_addr) and
      --     scr_data_o = prev(ram_b_wdata)};

      -- psl c_clear : cover {clear_i and not rst_i; clearing[*]; clr_done};
      -- psl c_win_write : cover
      --    {stb_i = '1' and we_i = '1' and rst_i = '0' and b_win = WIN_BYTE and
      --     addr_i(1 downto 0) = "10" and f_mem = MEM_RAM};
      -- psl c_win_read : cover
      --    {stb_i = '1' and we_i = '0' and rst_i = '0' and b_win = WIN_SHALF and f_mem = MEM_RAM; true};
      -- psl c_rom_read : cover
      --    {stb_i = '1' and we_i = '0' and rst_i = '0' and f_mem = MEM_ROM; true};
      -- A read of the RAM under the shown ROM, at the RAM's size plus its
      -- address
      -- psl c_rom_under : cover
      --    {stb_i = '1' and we_i = '0' and rst_i = '0' and rom_hidden_i = '0' and rom_hide_i = "00" and
      --     b_word = 2 ** G_RAM_ADDR_BITS; true};
      -- psl c_rom_write : cover {stb_i = '1' and we_i = '1' and rst_i = '0' and f_mem = MEM_ROM};
      -- A read of BASIC's part while bit 0 hides it, which reads the RAM,
      -- and a fetch of the monitor's part meanwhile
      -- psl c_hide_basic : cover
      --    {stb_i = '1' and we_i = '0' and rst_i = '0' and rom_hide_i = "01" and f_upper = '1' and
      --     in_rom(b_word); true};
      -- psl c_hide_fetch : cover
      --    {ibus_cyc_i = '1' and ibus_stb_i = '1' and rst_i = '0' and rom_hide_i = "01" and
      --     f_imem = MEM_ROM; ibus_ack_o = '1'};
      -- psl c_rom_fetch : cover
      --    {ibus_cyc_i = '1' and ibus_stb_i = '1' and rst_i = '0' and f_imem = MEM_ROM; ibus_ack_o = '1'};
      -- psl c_scr_write : cover
      --    {stb_i = '1' and we_i = '1' and rst_i = '0' and f_mem = MEM_SCR; scr_we_o = '1'};
      -- psl c_scr_fetch : cover
      --    {ibus_cyc_i = '1' and ibus_stb_i = '1' and rst_i = '0' and f_imem = MEM_SCR and
      --     f_ifull = '0'; ibus_ack_o = '1'};
      -- psl c_io_fetch : cover {ibus_cyc_i and ibus_stb_i and not rst_i and f_ifull; ibus_ack_o};
   end generate gen_formal;

end architecture synthesis;
