-- The memories of the block for video at 0xFFFD0000-7FFF of nice_cpu's
-- doc/DEVICES.md §1.12 and §13: the palette of the bitmap mode, with
-- G_BITMAP or G_SPRITES, and the sprites' positions, control words,
-- palettes, and bitmaps, with G_SPRITES (issues #189, #190, and #233), and with G_HIRES the last 8192 words of
-- the picture of the high-resolution mode of §1.13, at 0xFFFF8000-9FFF
-- (issue #255), and the palettes of its rows (issue #280). The bus reads and writes
-- them in the system clock domain, and the display reads them in the VGA
-- clock domain.
--
-- THEORY OF OPERATION
-- addr_i is the offset in the block, bits 14..0 of the address, with bit
-- 15 at '0', or with bit 15 at '1' the offset from 0xFFFF8000. The block
-- is decoded by bits 14..12, and the parts within:
--   0x0000-00FF  the sprites' positions, at the even words, all 32 bits,
--                and their control words, at the odd words, which keep
--                bits 31, 27..8, and 6..0
--   0x1000-17FF  the sprites' palettes, 16 colors a sprite, bits 23..0
--   0x2000-20FF  the palette of the bitmap mode, bits 23..0, which the
--                sprites of 8 bits a pixel have too
--   0x3000-31FF  the palettes of the rows of the high-resolution mode, a
--                word a row, bits 3..0
--   0x4000-7FFF  the bitmaps, 128 of 32 rows of 4 words, all 32 bits
--   0x8000-9FFF  the words of the picture from its word 32768, which the
--                screen does not hold, all 32 bits
-- Each part is a memory of its own (vid_ram.vhd), so each word is read
-- back as it was kept, and a part that is missing, and the reserved words
-- between them, read 0 and take no write. we_i writes wdata_i at addr_i,
-- and rdata_o is the word at addr_i a cycle later, as block RAM reads, as
-- nicemon.vhd reads the fonts. A control word is kept as 28 bits,
-- bits 31, 27..8, and 6..0 in this order (issue #281).
--
-- The display's ports, in the VGA clock domain, give the word at their
-- address a cycle later: the palette's color, a sprite's position and
-- control word, a color of a sprite's palette, a word of a bitmap, a
-- color of the palette for the sprites of 8 bits a pixel, a word of
-- the picture, and the palette of a row. The display
-- reads the palette for the bitmap mode on the one port and the sprites
-- read it on the other, so the sprites have a copy of their own, written
-- with the palette, from which they read.
--
-- RESET
-- None. The memories start as zeros, and nicemon.vhd's clear zeros them.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

entity vid_mem is
   generic (
      G_BITMAP  : boolean := false;
      G_SPRITES : boolean := false;
      G_HIRES   : boolean := false
   );
   port (
      -- The bus's port, in the system clock domain
      clk_i       : in  std_logic;
      we_i        : in  std_logic;
      addr_i      : in  std_logic_vector(15 downto 0);
      wdata_i     : in  std_logic_vector(31 downto 0);
      rdata_o     : out std_logic_vector(31 downto 0);

      -- The display's ports, in the VGA clock domain
      vga_clk_i   : in  std_logic;
      pal_addr_i  : in  std_logic_vector(7 downto 0);
      pal_o       : out std_logic_vector(23 downto 0);
      spr_addr_i  : in  std_logic_vector(6 downto 0);
      pos_o       : out std_logic_vector(31 downto 0);
      ctl_o       : out std_logic_vector(27 downto 0);
      spal_addr_i : in  std_logic_vector(10 downto 0);
      spal_o      : out std_logic_vector(23 downto 0);
      bm_addr_i   : in  std_logic_vector(13 downto 0);
      bm_o        : out std_logic_vector(31 downto 0);
      bpal_addr_i : in  std_logic_vector(7 downto 0);
      bpal_o      : out std_logic_vector(23 downto 0);
      hi_addr_i   : in  std_logic_vector(12 downto 0);
      hi_o        : out std_logic_vector(31 downto 0);
      rowp_addr_i : in  std_logic_vector(8 downto 0);
      rowp_o      : out std_logic_vector(3 downto 0)
   );
end entity vid_mem;

architecture synthesis of vid_mem is

   -- The part of an address, and the one read a cycle ago
   type t_part is (PART_NONE, PART_POS, PART_CTL, PART_SPAL, PART_PAL, PART_ROWP, PART_BM, PART_HI);

   function part(addr : std_logic_vector(15 downto 0)) return t_part is
   begin
      if addr(15) = '1' then
         if G_HIRES then
            return PART_HI;
         end if;
         return PART_NONE;
      elsif G_SPRITES and addr(14 downto 8) = "0000000" then
         if addr(0) = '0' then
            return PART_POS;
         end if;
         return PART_CTL;
      elsif G_SPRITES and addr(14 downto 11) = "0010" then
         return PART_SPAL;
      elsif (G_BITMAP or G_SPRITES) and addr(14 downto 8) = "0100000" then
         return PART_PAL;
      elsif G_HIRES and addr(14 downto 9) = "011000" then
         return PART_ROWP;
      elsif G_SPRITES and addr(14) = '1' then
         return PART_BM;
      end if;
      return PART_NONE;
   end function part;

   signal part_now : t_part;
   signal part_rd  : t_part := PART_NONE;

   signal pos_rdata  : std_logic_vector(31 downto 0) := (others => '0');
   signal ctl_rdata  : std_logic_vector(27 downto 0) := (others => '0');
   signal spal_rdata : std_logic_vector(23 downto 0) := (others => '0');
   signal pal_rdata  : std_logic_vector(23 downto 0) := (others => '0');
   signal bm_rdata   : std_logic_vector(31 downto 0) := (others => '0');
   signal hi_rdata   : std_logic_vector(31 downto 0) := (others => '0');
   signal rowp_rdata : std_logic_vector(3 downto 0) := (others => '0');

   signal pos_we  : std_logic;
   signal ctl_we  : std_logic;
   signal spal_we : std_logic;
   signal pal_we  : std_logic;
   signal bm_we   : std_logic;
   signal hi_we   : std_logic;
   signal rowp_we : std_logic;

begin

   part_now <= part(addr_i);

   pos_we  <= we_i when part_now = PART_POS else '0';
   ctl_we  <= we_i when part_now = PART_CTL else '0';
   spal_we <= we_i when part_now = PART_SPAL else '0';
   pal_we  <= we_i when part_now = PART_PAL else '0';
   bm_we   <= we_i when part_now = PART_BM else '0';
   hi_we   <= we_i when part_now = PART_HI else '0';
   rowp_we <= we_i when part_now = PART_ROWP else '0';

   p_part : process (clk_i)
   begin
      if rising_edge(clk_i) then
         part_rd <= part_now;
      end if;
   end process p_part;

   p_rdata : process (all)
   begin
      rdata_o <= (others => '0');

      case part_rd is
         when PART_POS =>
            rdata_o <= pos_rdata;
         when PART_CTL =>
            rdata_o(31)          <= ctl_rdata(27);
            rdata_o(27 downto 8) <= ctl_rdata(26 downto 7);
            rdata_o(6 downto 0)  <= ctl_rdata(6 downto 0);
         when PART_SPAL =>
            rdata_o(23 downto 0) <= spal_rdata;
         when PART_PAL =>
            rdata_o(23 downto 0) <= pal_rdata;
         when PART_ROWP =>
            rdata_o(3 downto 0) <= rowp_rdata;
         when PART_BM =>
            rdata_o <= bm_rdata;
         when PART_HI =>
            rdata_o <= hi_rdata;
         when PART_NONE =>
            null;
      end case;
   end process p_rdata;

   gen_pal : if G_BITMAP or G_SPRITES generate

      i_pal_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 8,
            G_DATA_BITS => 24
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => pal_we,
            a_addr_i  => addr_i(7 downto 0),
            a_wdata_i => wdata_i(23 downto 0),
            a_rdata_o => pal_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => pal_addr_i,
            b_rdata_o => pal_o
         ); -- i_pal_ram

   else generate
      pal_o <= (others => '0');
   end generate gen_pal;

   gen_sprites : if G_SPRITES generate

      i_pos_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 7,
            G_DATA_BITS => 32
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => pos_we,
            a_addr_i  => addr_i(7 downto 1),
            a_wdata_i => wdata_i,
            a_rdata_o => pos_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => spr_addr_i,
            b_rdata_o => pos_o
         ); -- i_pos_ram

      i_ctl_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 7,
            G_DATA_BITS => 28
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => ctl_we,
            a_addr_i  => addr_i(7 downto 1),
            a_wdata_i => wdata_i(31) & wdata_i(27 downto 8) & wdata_i(6 downto 0),
            a_rdata_o => ctl_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => spr_addr_i,
            b_rdata_o => ctl_o
         ); -- i_ctl_ram

      i_spal_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 11,
            G_DATA_BITS => 24
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => spal_we,
            a_addr_i  => addr_i(10 downto 0),
            a_wdata_i => wdata_i(23 downto 0),
            a_rdata_o => spal_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => spal_addr_i,
            b_rdata_o => spal_o
         ); -- i_spal_ram

      i_bm_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 14,
            G_DATA_BITS => 32
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => bm_we,
            a_addr_i  => addr_i(13 downto 0),
            a_wdata_i => wdata_i,
            a_rdata_o => bm_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => bm_addr_i,
            b_rdata_o => bm_o
         ); -- i_bm_ram

      -- The copy of the palette for the sprites, written with it; its own
      -- read port is not used
      i_bpal_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 8,
            G_DATA_BITS => 24
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => pal_we,
            a_addr_i  => addr_i(7 downto 0),
            a_wdata_i => wdata_i(23 downto 0),
            a_rdata_o => open,
            b_clk_i   => vga_clk_i,
            b_addr_i  => bpal_addr_i,
            b_rdata_o => bpal_o
         ); -- i_bpal_ram

   else generate
      pos_o  <= (others => '0');
      ctl_o  <= (others => '0');
      spal_o <= (others => '0');
      bm_o   <= (others => '0');
      bpal_o <= (others => '0');
   end generate gen_sprites;

   gen_hires : if G_HIRES generate

      i_hi_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 13,
            G_DATA_BITS => 32
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => hi_we,
            a_addr_i  => addr_i(12 downto 0),
            a_wdata_i => wdata_i,
            a_rdata_o => hi_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => hi_addr_i,
            b_rdata_o => hi_o
         ); -- i_hi_ram

      i_rowp_ram : entity work.vid_ram
         generic map (
            G_ADDR_BITS => 9,
            G_DATA_BITS => 4
         )
         port map (
            a_clk_i   => clk_i,
            a_we_i    => rowp_we,
            a_addr_i  => addr_i(8 downto 0),
            a_wdata_i => wdata_i(3 downto 0),
            a_rdata_o => rowp_rdata,
            b_clk_i   => vga_clk_i,
            b_addr_i  => rowp_addr_i,
            b_rdata_o => rowp_o
         ); -- i_rowp_ram

   else generate
      hi_o   <= (others => '0');
      rowp_o <= (others => '0');
   end generate gen_hires;

end architecture synthesis;
