-- The screen's registers at 0xFFFFFF80-87 (src/nicemon.vhd), numbered as
-- QNICE-FPGA's VGA registers at 0xFF30, for a display of the screen
-- (src/video/text.vhd).
--
-- THEORY OF OPERATION
-- nicemon serves one request in a cycle, the link's or the core's, and
-- gives it here with stb_i when it is to 0xFFFFFF80-87; addr_i is the word's
-- offset. A write sets the register of its word in the same cycle. rdata_o
-- is the word at addr_i, combinationally, which nicemon registers for its
-- acknowledge in the next cycle. The registers, by their offset:
--   0  The state. Bits 11..4 are kept and read back: bit 6 shows the
--      cursor, bit 5 makes it blink, bit 4 makes it small, and bit 10
--      enables the display offset. The other bits read 0.
--   1  The cursor's column, bits 6..0.
--   2  The cursor's row, bits 4..0.
--   5  The display offset, in words, bits G_SCR_ADDR_BITS - 1..0: the
--      display shows the 2560 words from it, so adding 80 scrolls a line.
--   6  The font base of nice_cpu's doc/DEVICES.md §1.8, all 32 bits, as
--      QNICE's VGA_FONT_OFFS: 0xFFFE0000 shows the font RAM, and any other
--      value the character ROM, 0 among them.
--   7  The mode word of nice_cpu's doc/DEVICES.md §1.10: 0 is the text,
--      1 the chunky mode, 160x128 pixels of one word each, and 2 the
--      bitmap mode of §1.12, 320x256 pixels of a byte each (issue #189),
--      and 3 the high-resolution mode of §1.13, 640x512 pixels of 4 bits
--      each (issue #255).
--      A write of 1 keeps 1 where the screen holds the 20480 words of the
--      chunky mode, G_SCR_ADDR_BITS 15 or more, a write of 2 keeps 2 with
--      G_BITMAP, where the display has the mode and its palette, a write
--      of 3 keeps 3 with G_HIRES, where it has the mode's memory too, and
--      any other write keeps 0, so a program that writes a mode and reads 0
--      knows that the mode is missing. Bit 8 shows the sprites of §13
--      over the mode (issue #190): with G_SPRITES a write of 0x100 to
--      0x103 keeps the value, where the mode of its bits 7..0 is kept
--      too, and any other value with bit 8 keeps 0. Bit 9 turns on the
--      attributes of the text, underline and blink, of §1.1 (issue #202).
--      Every board has them, and the bit is kept with each value that is
--      kept without it, so 0x200 is kept everywhere. Bit 10 gives each
--      row of the high-resolution mode a palette of its own (issue #280):
--      with G_HIRES it is kept likewise, with every mode, and without it
--      a value with the bit keeps 0.
-- The words 3, 4, and 8-F read 0 and take no write.
--
-- The registers go out on cur_x_o, cur_y_o, cur_mode_o (bit 0 shown, bit 1
-- blinking, bit 2 small), offs_o, which is 0 while bit 10 of the state
-- is 0, fnt_ram_o, which is '1' while the base is 0xFFFE0000, and
-- mode_o, the mode word. ctl_we_o is '1' for a cycle after any
-- write to 0xFFFFFF80-87, and after clear_i or reset, which clear the
-- registers, so that the display takes them.
--
-- With G_FORMAL, it states the properties that formal/scr_regs.sby proves:
-- a write to a register's word sets it, the font base and the mode word
-- included, the mode word only to a mode and sprites that the board has, the
-- registers change only so or by a clear or reset, each word
-- reads its register, or 0, and ctl_we_o follows each write, clear, and
-- reset.
--
-- RESET
-- Synchronous. Reset clears the registers, as clear_i does.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

entity scr_regs is
   generic (
      G_SCR_ADDR_BITS : natural;
      -- The display has the bitmap mode and its palette, and the sprites
      G_BITMAP        : boolean := false;
      G_SPRITES       : boolean := false;
      -- The display has the high-resolution mode and its memory
      G_HIRES         : boolean := false;
      -- The properties for formal/scr_regs.sby
      G_FORMAL        : boolean := false
   );
   port (
      clk_i      : in  std_logic;
      rst_i      : in  std_logic;
      -- The clear of the memory, which clears the registers too
      clear_i    : in  std_logic;
      -- The request served in this cycle, when it is to 0xFFFFFF80-87
      stb_i      : in  std_logic;
      we_i       : in  std_logic;
      addr_i     : in  std_logic_vector(3 downto 0);
      wdata_i    : in  std_logic_vector(31 downto 0);
      rdata_o    : out std_logic_vector(31 downto 0);
      -- The display
      ctl_we_o   : out std_logic;
      cur_x_o    : out std_logic_vector(6 downto 0);
      cur_y_o    : out std_logic_vector(4 downto 0);
      cur_mode_o : out std_logic_vector(2 downto 0);
      offs_o     : out std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      fnt_ram_o  : out std_logic;
      -- The mode word: bits 1..0 0 the text, 1 the chunky mode, 2 the
      -- bitmap mode, 3 the high-resolution mode, bit 2 the
      -- sprites, its bit 8, bit 3 the attributes of the text, its bit 9,
      -- and bit 4 the palettes of the rows, its bit 10
      mode_o     : out std_logic_vector(4 downto 0)
   );
end entity scr_regs;

architecture synthesis of scr_regs is

   -- The registers; the mode word's bit 4 is its bit 10, the palettes of
   -- the rows, bit 3 its bit 9, the attributes,
   -- bit 2 its bit 8, the sprites, and bits 1..0 its bits 1..0, the mode
   signal state  : std_logic_vector(11 downto 4)                  := (others => '0');
   signal cur_x  : std_logic_vector(6 downto 0)                   := (others => '0');
   signal cur_y  : std_logic_vector(4 downto 0)                   := (others => '0');
   signal offs   : std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0) := (others => '0');
   signal base   : std_logic_vector(31 downto 0)                  := (others => '0');
   signal mode   : std_logic_vector(4 downto 0)                   := "00000";
   signal ctl_we : std_logic                                      := '0';

   -- The font base that shows the font RAM
   constant C_FONT_RAM : std_logic_vector(31 downto 0) := X"FFFE0000";

   -- The chunky mode needs 160 * 128 = 20480 words of the screen. The
   -- bitmap mode needs as many and the display's palette, which G_BITMAP
   -- says the system has; system.vhd sets it only with the 20480 words,
   -- and tb_nicemon with a small screen, to test the word.
   constant C_CHUNKY  : boolean := G_SCR_ADDR_BITS >= 15;
   constant C_BITMAP  : boolean := G_BITMAP;
   constant C_SPRITES : boolean := G_SPRITES;
   constant C_HIRES   : boolean := G_HIRES;

   -- The mode word that a write of the data keeps: the value, where the
   -- board has its mode and its sprites, or 0
   function keep(data : std_logic_vector(31 downto 0)) return std_logic_vector is
      variable mode_v : std_logic_vector(4 downto 0);
   begin
      mode_v := "00000";
      if data(31 downto 11) = 0 and data(7 downto 2) = 0 and
         (data(8) = '0' or C_SPRITES) and (data(10) = '0' or C_HIRES) then
         if data(1 downto 0) = "00" or
            (data(1 downto 0) = "01" and C_CHUNKY) or
            (data(1 downto 0) = "10" and C_BITMAP) or
            (data(1 downto 0) = "11" and C_HIRES) then
            mode_v := data(10 downto 8) & data(1 downto 0);
         end if;
      end if;
      return mode_v;
   end function keep;

begin

   p_write : process (clk_i)
   begin
      if rising_edge(clk_i) then
         ctl_we <= '0';

         if stb_i = '1' and we_i = '1' then
            ctl_we <= '1';

            case addr_i is
               when X"0"   => state <= wdata_i(11 downto 4);
               when X"1"   => cur_x <= wdata_i(6 downto 0);
               when X"2"   => cur_y <= wdata_i(4 downto 0);
               when X"5"   => offs  <= wdata_i(G_SCR_ADDR_BITS - 1 downto 0);
               when X"6"   => base  <= wdata_i;
               when X"7"   => mode <= keep(wdata_i);
               when others => null;
            end case;

         end if;

         if clear_i = '1' or rst_i = '1' then
            state  <= (others => '0');
            cur_x  <= (others => '0');
            cur_y  <= (others => '0');
            offs   <= (others => '0');
            base   <= (others => '0');
            mode   <= "00000";
            ctl_we <= '1';
         end if;
      end if;
   end process p_write;

   p_read : process (all)
   begin
      rdata_o <= (others => '0');

      case addr_i is
         when X"0"   => rdata_o(11 downto 4) <= state;
         when X"1"   => rdata_o(6 downto 0) <= cur_x;
         when X"2"   => rdata_o(4 downto 0) <= cur_y;
         when X"5"   => rdata_o(G_SCR_ADDR_BITS - 1 downto 0) <= offs;
         when X"6"   => rdata_o <= base;
         when X"7"   =>
            rdata_o(10 downto 8) <= mode(4 downto 2);
            rdata_o(1 downto 0)  <= mode(1 downto 0);
         when others => null;
      end case;
   end process p_read;

   ctl_we_o   <= ctl_we;
   cur_x_o    <= cur_x;
   cur_y_o    <= cur_y;
   cur_mode_o <= state(4) & state(5) & state(6);
   offs_o     <= offs when state(10) = '1' else
                 (others => '0');
   fnt_ram_o  <= '1' when base = C_FONT_RAM else
                 '0';
   mode_o     <= mode;


   gen_formal : if G_FORMAL generate
      -- A write to the word of register n in this cycle: the state, the
      -- column, the row, the offset, the font base, and the mode word
      signal f_wr : std_logic_vector(5 downto 0);
      -- '1' when the board has the chunky mode, the bitmap mode, the
      -- high-resolution mode, and the sprites, the data without bits
      -- 10 and 9, whether the board has the bits that it sets there, the
      -- two bits, and the mode that a write of the data keeps
      signal f_has : std_logic;
      signal f_bmp : std_logic;
      signal f_hi  : std_logic;
      signal f_spr : std_logic;
      signal f_low : std_logic_vector(31 downto 0);
      signal f_ok  : std_logic;
      signal f_att : std_logic_vector(1 downto 0);
      signal f_new : std_logic_vector(4 downto 0);
      -- A write, a clear, or a reset in this cycle
      signal f_any : std_logic;
   begin

      f_wr(0) <= stb_i and we_i when addr_i = X"0" else '0';
      f_wr(1) <= stb_i and we_i when addr_i = X"1" else '0';
      f_wr(2) <= stb_i and we_i when addr_i = X"2" else '0';
      f_wr(3) <= stb_i and we_i when addr_i = X"5" else '0';
      f_wr(4) <= stb_i and we_i when addr_i = X"6" else '0';
      f_wr(5) <= stb_i and we_i when addr_i = X"7" else '0';
      f_has   <= '1' when C_CHUNKY else '0';
      f_bmp   <= '1' when C_BITMAP else '0';
      f_hi    <= '1' when C_HIRES else '0';
      f_spr   <= '1' when C_SPRITES else '0';
      f_low   <= wdata_i and X"FFFFF9FF";
      f_ok    <= f_hi or not wdata_i(10);
      f_att   <= wdata_i(10 downto 9);
      f_new   <= "00000" when f_ok = '0' else
                 f_att & "000" when f_low = X"00000000" else
                 f_att & "001" when f_has = '1' and f_low = X"00000001" else
                 f_att & "010" when f_bmp = '1' and f_low = X"00000002" else
                 f_att & "011" when f_hi = '1' and f_low = X"00000003" else
                 f_att & "100" when f_spr = '1' and f_low = X"00000100" else
                 f_att & "101" when f_spr = '1' and f_has = '1' and f_low = X"00000101" else
                 f_att & "110" when f_spr = '1' and f_bmp = '1' and f_low = X"00000102" else
                 f_att & "111" when f_spr = '1' and f_hi = '1' and f_low = X"00000103" else
                 "00000";
      f_any   <= (stb_i and we_i) or clear_i or rst_i;

      -- psl default clock is rising_edge(clk_i);

      -- A write sets its register, and nothing else changes one but a clear
      -- or reset, which clears them all.
      -- psl f_state_wr : assert always
      --    {f_wr(0) and not clear_i and not rst_i} |=> {state = prev(wdata_i(11 downto 4))};
      -- psl f_cur_x_wr : assert always
      --    {f_wr(1) and not clear_i and not rst_i} |=> {cur_x = prev(wdata_i(6 downto 0))};
      -- psl f_cur_y_wr : assert always
      --    {f_wr(2) and not clear_i and not rst_i} |=> {cur_y = prev(wdata_i(4 downto 0))};
      -- psl f_offs_wr : assert always
      --    {f_wr(3) and not clear_i and not rst_i} |=>
      --    {offs = prev(wdata_i(G_SCR_ADDR_BITS - 1 downto 0))};
      -- psl f_base_wr : assert always
      --    {f_wr(4) and not clear_i and not rst_i} |=> {base = prev(wdata_i)};
      -- psl f_state_keep : assert always {not f_wr(0) and not clear_i and not rst_i} |=> {stable(state)};
      -- psl f_cur_x_keep : assert always {not f_wr(1) and not clear_i and not rst_i} |=> {stable(cur_x)};
      -- psl f_cur_y_keep : assert always {not f_wr(2) and not clear_i and not rst_i} |=> {stable(cur_y)};
      -- psl f_offs_keep : assert always {not f_wr(3) and not clear_i and not rst_i} |=> {stable(offs)};
      -- psl f_base_keep : assert always {not f_wr(4) and not clear_i and not rst_i} |=> {stable(base)};
      -- psl f_mode_wr : assert always
      --    {f_wr(5) and not clear_i and not rst_i} |=> {mode = prev(f_new)};
      -- psl f_mode_keep : assert always {not f_wr(5) and not clear_i and not rst_i} |=> {stable(mode)};
      -- psl f_mode_none : assert always (f_hi = '0' -> mode(1 downto 0) /= "11") and
      --                                (f_has = '0' -> mode(1 downto 0) /= "01") and
      --                                (f_bmp = '0' -> mode(1 downto 0) /= "10") and
      --                                (f_spr = '0' -> mode(2) = '0') and
      --                                (f_hi = '0' -> mode(4) = '0');
      -- psl f_clear : assert always
      --    {clear_i or rst_i} |=>
      --    {state = 0 and cur_x = 0 and cur_y = 0 and offs = 0 and base = 0 and mode = "00000"};

      -- The display hears of each write, clear, and reset, and of nothing
      -- else.
      -- psl f_ctl_we : assert always {f_any} |=> {ctl_we_o};
      -- psl f_ctl_quiet : assert always {not f_any} |=> {not ctl_we_o};

      -- Each word reads its register, or 0.
      -- psl f_rd_state : assert always
      --    addr_i = X"0" -> rdata_o(31 downto 12) = 0 and rdata_o(11 downto 4) = state and
      --                     rdata_o(3 downto 0) = 0;
      -- psl f_rd_cur_x : assert always
      --    addr_i = X"1" -> rdata_o(31 downto 7) = 0 and rdata_o(6 downto 0) = cur_x;
      -- psl f_rd_cur_y : assert always
      --    addr_i = X"2" -> rdata_o(31 downto 5) = 0 and rdata_o(4 downto 0) = cur_y;
      -- psl f_rd_offs : assert always
      --    addr_i = X"5" -> rdata_o(31 downto G_SCR_ADDR_BITS) = 0 and
      --                     rdata_o(G_SCR_ADDR_BITS - 1 downto 0) = offs;
      -- psl f_rd_base : assert always addr_i = X"6" -> rdata_o = base;
      -- psl f_rd_mode : assert always
      --    addr_i = X"7" -> rdata_o(31 downto 11) = 0 and rdata_o(10 downto 8) = mode(4 downto 2) and
      --                     rdata_o(7 downto 2) = 0 and rdata_o(1 downto 0) = mode(1 downto 0);
      -- psl f_rd_none : assert always
      --    (addr_i = X"3" or addr_i = X"4" or addr_i > X"7") -> rdata_o = 0;

      -- The offset goes out only while bit 10 of the state enables it.
      -- psl f_offs_on : assert always state(10) = '1' -> offs_o = offs;
      -- psl f_offs_off : assert always state(10) = '0' -> offs_o = 0;

      -- The font RAM is shown only while the base is its address.
      -- psl f_fnt_ram : assert always (fnt_ram_o = '1') = (base = X"FFFE0000");

      -- psl c_fnt_ram : cover {f_wr(4) and not rst_i and not clear_i; fnt_ram_o};
      -- psl c_mode : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "00001"};
      -- psl c_mode_bitmap : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "00010"};
      -- psl c_mode_sprites : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "00110"};
      -- psl c_mode_attrs : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "01000"};
      -- psl c_mode_all : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "01110"};
      -- psl c_mode_hires : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "00011"};
      -- psl c_mode_hires_all : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "01111"};
      -- psl c_mode_rows : cover {f_wr(5) and not rst_i and not clear_i; mode_o = "10011"};
      -- psl c_offs : cover {f_wr(0) and wdata_i(10) and not rst_i; f_wr(3) and not rst_i; offs_o /= 0};
   end generate gen_formal;

end architecture synthesis;
