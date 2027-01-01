-- The text display: shows the screen of the NiceMon system, 80x32
-- characters, on a video output in the video mode G_MODE (see video_pkg.vhd),
-- with a cursor and a display offset for scrolling, as the VGA of QNICE-FPGA
-- has.
--
-- THEORY OF OPERATION
-- The screen is the 2^G_SCR_ADDR_BITS words at 0xFFFF0000 (src/nicemon.vhd),
-- 32768 on the MEGA65 boards and 8192 on the Nexys4DDR, of which the first
-- 2560 are the emulator's 80x32
-- characters, row by row. Each word is a character in bits 7..0 and its
-- color above (nice_cpu's runtime/ABI.md, nice_screen_put). This module keeps
-- a copy of the screen in a memory of its own (scr_ram.vhd), with a write
-- port in the system clock domain, which takes every write to the screen
-- (scr_*_i), and a read port in the VGA clock domain. So the copy is a
-- crossing of the clock domains, and the block RAM makes it.
--
-- The display shows the 2560 words from the display offset, offs_i, so a
-- program scrolls by adding 80 to the offset and writing the next row after
-- the words shown. The offset wraps at the end of the screen. The cursor is
-- at column cur_x_i and row cur_y_i of the display, and cur_mode_i says how
-- it is shown: bit 0 shows it, bit 1 makes it blink, about twice a second,
-- and bit 2 makes it small, the bottom 4 lines of the character, where it is
-- otherwise the whole character. The cursor swaps the colors of its
-- character. These values are the screen's registers of scr_regs.vhd, in the
-- system clock domain, and ctl_we_i is '1' for a cycle when one of them is
-- written. They cross to the VGA clock domain through a handshake: the
-- values are held while a request goes to the VGA clock, which takes them
-- and acknowledges; a write meanwhile is passed on after the acknowledge.
-- So the display never sees a value half written, and the paths between
-- the clocks need not be timed.
--
-- In the chunky mode of nice_cpu's doc/DEVICES.md §1.10, which mode_i 1
-- selects, the program's 32 rows show 160x128 pixels instead, one word of
-- the screen each, row by row, from the display offset as the text does.
-- A pixel is 8x8 pixels of the display, and its color is the background
-- of its word, bits 31..20; the font and the cursor are not shown. In the
-- bitmap mode of §1.12, which mode_i 2 selects with G_BITMAP (issue #189),
-- they show 320x256 pixels, four to a word, row by row, 80 words a row,
-- from the display offset, the leftmost pixel of a word in bits 7..0. A
-- pixel is 4x4 pixels of the display, so its word is that of the
-- character under it with the row y / 4 for y / 32, and its byte is bits
-- 3..2 of the column. Its byte is the number of a color of the palette,
-- 256 words of 24 bits, 0x00RRGGBB. In the high-resolution mode of §1.13,
-- which mode_i 3 selects with G_HIRES (issue #255), they show 640x512
-- pixels, eight to a word, row by row, 80 words a row, the leftmost pixel
-- of a word in bits 3..0. A pixel is 2x2 pixels of the display, so its
-- word is that of the character under it with the row y / 2 for y / 32,
-- and its 4 bits are bits 3..1 of the column. They are the number of one
-- of the palette's first 16 colors, or with bit 4 of mode_i, bit 10 of
-- the mode word, one of the 16 from 16 * p, where p is the palette of the
-- pixel's row, from a table of 512 rows (vid_mem.vhd, issue #280). The bit
-- does nothing in the other modes. The picture has 40960 words from the
-- start of the screen, whatever the display offset: the screen's 32768,
-- and 8192 more in a memory of their own, at 0xFFFF8000-9FFF
-- (vid_mem.vhd). The debugger's page and strip are
-- drawn over the modes of pixels as over the text.
--
-- With G_SPRITES, bit 2 of mode_i, bit 8 of the mode word, shows the
-- sprites of §13 (sprite.vhd, issue #190) over the text, the chunky mode,
-- the bitmap, or the high-resolution mode, and under the debugger's page and strip. A sprite with
-- the bit behind shows only where the screen has no foreground (issue
-- #205): the pixels of a glyph in the text, whatever the cursor does to
-- the colors, those of the chunky mode whose color is not 0, and those of
-- the bitmap mode and the high-resolution mode whose number is not 0, of
-- 4 bits in the latter, whatever the palette of the row. A sprite of 8 bits a pixel has the
-- colors of the bitmap mode's palette, in every mode (issue #233). The
-- palette and
-- the sprites' memories are the block for video at 0xFFFD0000-7FFF
-- (vid_mem.vhd), which the bus reads and writes through vid_*_i and
-- vid_rdata_o, in the system clock domain, as the fonts.
--
-- frame_o toggles at the start of each vertical blank, in the VGA clock
-- domain, for the frame counter of §1.11 at 0xFFFFFF10, which nicemon.vhd
-- counts after a synchronizer.
--
-- The overlay is the on-board debugger's (src/dbg/dbg.vhd, doc/DEBUGGER.md):
-- 32 rows of 80 words, in a memory of its own, 2^12 words written by the
-- debugger (ovl_*_i) in the system clock domain, and read in the VGA clock
-- domain, as the copy of the screen is. Its rows 0 to 27 are the page, and
-- its rows 28 to 31 the strip. They are drawn over the program's rows: the
-- strip while strip_i is '1', and the page while page_i is '1'. With top_i
-- at '0' the overlay's rows are the display's, so the strip covers the
-- program's rows 28 to 31; with top_i at '1' they are rotated by 4 rows,
-- the display's row r showing the overlay's row (r + 28) mod 32, so the
-- strip covers rows 0 to 3 and the page rows 4 to 31 (issue #183). The
-- program's rows under the overlay are hidden while it is shown, its
-- cursor among them. A word of the overlay is at row * 80 + column, with
-- no display offset. strip_i, page_i, and top_i cross to the VGA clock
-- through synchronizers of their own: they change rarely, and a frame half
-- changed does no harm.
--
-- The characters are 16x32 pixels, from a font of 256 glyphs (font.vhd):
-- the character ROM, Spleen (font_pkg.vhd) with the codes of ISO 8859-1, or
-- the font RAM, which a program writes (nice_cpu's doc/DEVICES.md §1.8).
-- fnt_ram_i, from the font base of scr_regs.vhd, selects the RAM, and it
-- crosses to the VGA clock with the cursor's registers. The overlay is
-- always drawn from the ROM, so that the debugger stays readable whatever a
-- program did to its font. The bus reads and writes both fonts through
-- fnt_*_i and fnt_rdata_o, in the system clock domain, as font.vhd says.
-- So the 32 rows are 1280x1024 pixels, the whole visible area, and the
-- program's rows stay in place in every state of the debugger. The color of a word is two
-- colors of 12 bits, red, green, and blue with 4 bits each: the
-- background in bits 31..20, and the foreground in bits 19..8 (nice_cpu's
-- doc/DEVICES.md §1). Each 4-bit component n becomes the byte n * 0x11, so 0xF
-- is full intensity and 0x0 is none.
--
-- Bit 3 of mode_i, bit 9 of the mode word, turns on the attributes of §1.1
-- in the text mode (issue #202), for the program's words and not the
-- overlay's. Bit 8 of a word then underlines its character, with the
-- foreground in lines 28 and 29 of the cell, and bit 20 makes it blink: in
-- the 16 frames that a blinking cursor is off, the cell shows only its
-- background, as its glyph and its underline are hidden. The cursor swaps
-- the colors all the same, so a steady one still shows there. The blue of
-- each color is its upper three bits, with the top one repeated as the
-- fourth.
--
-- Unlike in NICE's original IDE of 2004,
-- the foreground is not inverted, so a word with only a character, such as
-- 0x41, is black on black.
--
-- The pixel counters (pix.vhd) give the pixel of stage 0. The pipeline:
--   1: the position in the text, the address of the character, or of the
--      pixel in the chunky mode, with the display offset, and in the
--      overlay, whether it is the cursor's, and whether the overlay is
--      shown there
--   2: the word of the character, read from the copy of the screen, and the
--      word of the overlay, and the palette of the pixel's row
--   3: the row of the glyph, read from the font, for the word shown, and
--      the colors, swapped for the cursor, or both the background in the
--      chunky mode; the font's address is the code of stage 2's word and
--      the line. In the bitmap mode and the high-resolution mode, the
--      color of the pixel, read from the palette at the byte or the 4
--      bits of stage 2's word. The sprite's color, if one
--      is there (sprite.vhd), and in the modes of pixels whether the pixel
--      is foreground.
--   4: the color of the pixel, the sprite's where it has one that the
--      foreground does not hide, and the outputs
-- The sync signals and the visible area go through the same stages, so the
-- outputs all belong to the same pixel. The outputs are registers, with
-- the color 0 outside the visible area.
--
-- RESET
-- None. The copy of the screen starts as zeros, as the screen does, the
-- display offset is 0, the cursor is off, the text is shown, not a mode
-- of pixels, and the ROM is shown. The overlay, the font RAM, and the
-- block for video start as zeros.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

library work;
   use work.video_pkg.all;

entity text is
   generic (
      G_MODE          : t_video_mode;
      G_SCR_ADDR_BITS : natural := 15;
      -- The bitmap mode and its palette (scr_regs.vhd keeps mode 2 then),
      -- and the sprites (bit 8 of the mode word)
      G_BITMAP        : boolean := false;
      G_SPRITES       : boolean := false;
      -- The high-resolution mode and its memory (mode 3 likewise)
      G_HIRES         : boolean := false
   );
   port (
      -- The writes to the screen, in the system clock domain
      clk_i       : in  std_logic;
      scr_we_i    : in  std_logic;
      scr_addr_i  : in  std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      scr_data_i  : in  std_logic_vector(31 downto 0);
      -- The screen's registers, in the system clock domain
      ctl_we_i    : in  std_logic;
      cur_x_i     : in  std_logic_vector(6 downto 0);
      cur_y_i     : in  std_logic_vector(4 downto 0);
      cur_mode_i  : in  std_logic_vector(2 downto 0);
      offs_i      : in  std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0);
      -- '1' while the font base selects the font RAM
      fnt_ram_i   : in  std_logic;
      -- The mode word: bits 1..0 0 the text, 1 the chunky mode, 2 the
      -- bitmap mode, 3 the high-resolution mode, bit 2 the sprites,
      -- bit 3 the attributes of the text, and bit 4 the palettes of the
      -- rows of the high-resolution mode
      mode_i      : in  std_logic_vector(4 downto 0);
      -- The bus's port of the fonts (font.vhd), in the system clock domain:
      -- the offset from 0xFFFE0000, a write, and the word read a cycle later
      fnt_we_i    : in  std_logic;
      fnt_addr_i  : in  std_logic_vector(13 downto 0);
      fnt_wdata_i : in  std_logic_vector(15 downto 0);
      fnt_rdata_o : out std_logic_vector(15 downto 0);
      -- The bus's port of the block for video (vid_mem.vhd), in the system
      -- clock domain, likewise: the offset from 0xFFFD0000, or with bit 15
      -- that from 0xFFFF8000
      vid_we_i    : in  std_logic := '0';
      vid_addr_i  : in  std_logic_vector(15 downto 0) := (others => '0');
      vid_wdata_i : in  std_logic_vector(31 downto 0) := (others => '0');
      vid_rdata_o : out std_logic_vector(31 downto 0);
      -- The debugger's overlay, in the system clock domain
      ovl_we_i    : in  std_logic;
      ovl_addr_i  : in  std_logic_vector(11 downto 0);
      ovl_data_i  : in  std_logic_vector(31 downto 0);
      strip_i     : in  std_logic;
      page_i      : in  std_logic;
      -- '1' while the strip is at the top
      top_i       : in  std_logic;

      -- The video output, in the VGA clock domain, and a toggle at the
      -- start of each vertical blank
      vga_clk_i   : in  std_logic;
      frame_o     : out std_logic;
      vga_hs_o    : out std_logic;
      vga_vs_o    : out std_logic;
      vga_de_o    : out std_logic;  -- '1' in the visible area
      vga_red_o   : out std_logic_vector(7 downto 0);
      vga_green_o : out std_logic_vector(7 downto 0);
      vga_blue_o  : out std_logic_vector(7 downto 0)
   );
end entity text;

architecture synthesis of text is

   -- A color of 12 bits, 0xRGB, as 24 bits, 0xRRGGBB
   function expand(c : std_logic_vector(11 downto 0)) return std_logic_vector is
   begin
      return c(11 downto 8) & c(11 downto 8) & c(7 downto 4) & c(7 downto 4) &
             c(3 downto 0) & c(3 downto 0);
   end function expand;

   constant C_COLS        : natural := 80;
   constant C_ROWS        : natural := 32;
   constant C_PAGE_ROWS   : natural := 28;  -- The overlay's page; the strip's rows follow
   constant C_CHAR_WIDTH  : natural := 16;
   constant C_CHAR_HEIGHT : natural := 32;
   -- The lines of the character that the small cursor covers
   constant C_SMALL_CURSOR : natural := 4;

   -- The top left pixel of the text
   constant C_X0 : natural := (G_MODE.h_visible - C_COLS * C_CHAR_WIDTH) / 2;
   constant C_Y0 : natural := (G_MODE.v_visible - C_ROWS * C_CHAR_HEIGHT) / 2;

   constant C_HS_START : natural := G_MODE.h_visible + G_MODE.h_front;
   constant C_VS_START : natural := G_MODE.v_visible + G_MODE.v_front;

   -- The screen's registers, held for the handshake, in the system clock
   -- domain. ctl_dirty is '1' while a write waits for the handshake.
   signal ctl_dirty  : std_logic := '0';
   signal ctl_req    : std_logic := '0';
   signal ctl_ack_s  : std_logic_vector(1 downto 0) := "00";
   signal cur_x_r    : std_logic_vector(6 downto 0) := (others => '0');
   signal cur_y_r    : std_logic_vector(4 downto 0) := (others => '0');
   signal cur_mode_r : std_logic_vector(2 downto 0) := (others => '0');
   signal offs_r     : std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0) := (others => '0');
   signal fnt_ram_r  : std_logic := '0';
   signal mode_r     : std_logic_vector(4 downto 0) := "00000";

   -- The registers as the display uses them, in the VGA clock domain
   signal ctl_req_s    : std_logic_vector(1 downto 0) := "00";
   signal ctl_ack      : std_logic := '0';
   signal cur_x_vga    : std_logic_vector(6 downto 0) := (others => '0');
   signal cur_y_vga    : std_logic_vector(4 downto 0) := (others => '0');
   signal cur_mode_vga : std_logic_vector(2 downto 0) := (others => '0');
   signal offs_vga     : std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0) := (others => '0');
   signal fnt_ram_vga  : std_logic := '0';
   signal mode_vga     : std_logic_vector(4 downto 0) := "00000";

   -- The overlay's mode bits, synchronized to the VGA clock
   signal strip_s : std_logic_vector(1 downto 0) := "00";
   signal page_s  : std_logic_vector(1 downto 0) := "00";
   signal top_s   : std_logic_vector(1 downto 0) := "00";

   attribute async_reg : string;
   attribute async_reg of ctl_ack_s : signal is "TRUE";
   attribute async_reg of ctl_req_s : signal is "TRUE";
   attribute async_reg of strip_s   : signal is "TRUE";
   attribute async_reg of page_s    : signal is "TRUE";
   attribute async_reg of top_s     : signal is "TRUE";

   -- The frames shown, for the blinking of the cursor, and the toggle of
   -- frame_o
   signal frame_cnt : std_logic_vector(4 downto 0) := (others => '0');
   signal frame_tgl : std_logic                    := '0';

   -- Stage 0
   signal pix_x : std_logic_vector(10 downto 0);
   signal pix_y : std_logic_vector(10 downto 0);

   -- Stage 1. text_1 is '1' when the pixel is in the text, addr_1 is the
   -- address of its character, ovl_addr_1 that in the overlay, ovl_1 is '1'
   -- when the overlay is shown there, cur_1 is '1' when the character is the
   -- cursor's, chunky_1 and bmp_1 are '1' when the pixel is the chunky
   -- mode's or one that the palette colors, the bitmap mode's or the
   -- high-resolution mode's, hi_1 is '1' when it is the latter's, and
   -- line_1 and col_1 are its row and
   -- column in the glyph; bits 3..2 of col_1 are the byte of the bitmap's
   -- word, and bits 3..1 the 4 bits of the high-resolution mode's.
   -- hi_addr_1 is the word of the picture in the memory that has its end,
   -- and hi_end_1 is '1' when the pixel's word is there. rowp_addr_1 is the
   -- pixel's row in the table of the palettes of the rows.
   signal hs_1        : std_logic := not G_MODE.sync_active;
   signal vs_1        : std_logic := not G_MODE.sync_active;
   signal vis_1       : std_logic := '0';
   signal text_1      : std_logic := '0';
   signal addr_1      : std_logic_vector(G_SCR_ADDR_BITS - 1 downto 0) := (others => '0');
   signal ovl_addr_1  : std_logic_vector(11 downto 0) := (others => '0');
   signal ovl_1       : std_logic := '0';
   signal cur_1       : std_logic := '0';
   signal chunky_1    : std_logic := '0';
   signal bmp_1       : std_logic := '0';
   signal hi_1        : std_logic := '0';
   signal hi_end_1    : std_logic := '0';
   signal hi_addr_1   : std_logic_vector(12 downto 0) := (others => '0');
   signal rowp_addr_1 : std_logic_vector(8 downto 0) := (others => '0');
   signal line_1      : std_logic_vector(4 downto 0) := (others => '0');
   signal col_1       : std_logic_vector(3 downto 0) := (others => '0');

   -- Stage 2
   signal hs_2       : std_logic := not G_MODE.sync_active;
   signal vs_2       : std_logic := not G_MODE.sync_active;
   signal vis_2      : std_logic := '0';
   signal text_2     : std_logic := '0';
   signal word_2     : std_logic_vector(31 downto 0);
   signal ovl_word_2 : std_logic_vector(31 downto 0);
   signal ovl_2      : std_logic := '0';
   signal cur_2      : std_logic := '0';
   signal chunky_2   : std_logic := '0';
   signal bmp_2      : std_logic := '0';
   signal hi_2       : std_logic := '0';
   signal hi_end_2   : std_logic := '0';
   signal hi_word_2  : std_logic_vector(31 downto 0);
   signal rowp_2     : std_logic_vector(3 downto 0);
   signal line_2     : std_logic_vector(4 downto 0) := (others => '0');
   signal col_2      : std_logic_vector(3 downto 0) := (others => '0');

   -- Stage 3. The font's address and its choice of the RAM are those of
   -- stage 2, and glyph_3 is the row that font.vhd reads; likewise the
   -- palette's address, the byte or the 4 bits of stage 2's word, and
   -- pal_3 its color.
   signal fnt_addr_2 : std_logic_vector(12 downto 0);
   signal fnt_ram_2  : std_logic;
   signal pal_addr_2 : std_logic_vector(7 downto 0);
   signal pal_3      : std_logic_vector(23 downto 0) := (others => '0');
   signal ovl_3      : std_logic := '0';
   signal bmp_3      : std_logic := '0';
   signal hs_3       : std_logic := not G_MODE.sync_active;
   signal vs_3       : std_logic := not G_MODE.sync_active;
   signal vis_3      : std_logic := '0';
   signal text_3     : std_logic := '0';
   signal glyph_3    : std_logic_vector(C_CHAR_WIDTH - 1 downto 0);
   signal fg_3       : std_logic_vector(11 downto 0) := (others => '0');
   signal bg_3       : std_logic_vector(11 downto 0) := (others => '0');
   signal col_3      : std_logic_vector(3 downto 0) := (others => '0');
   -- The attributes: the underline covers this line of the cell, and the
   -- cell is in the off half of its blink, with nothing but its background
   signal under_3 : std_logic := '0';
   signal hide_3  : std_logic := '0';
   -- '1' when the pixel is one of a mode of pixels, and '1'
   -- when such a pixel is foreground
   signal pixel_3 : std_logic := '0';
   signal solid_3 : std_logic := '0';

   -- The sprites (sprite.vhd): a sprite's pixel at stage 3, whether it is
   -- behind the foreground, its color, and the ports of the sprites'
   -- memories in vid_mem.vhd
   signal spr_hit_3   : std_logic;
   signal spr_bhd_3   : std_logic;
   signal spr_color_3 : std_logic_vector(23 downto 0);
   signal spr_addr    : std_logic_vector(6 downto 0);
   signal spr_pos     : std_logic_vector(31 downto 0);
   signal spr_ctl     : std_logic_vector(27 downto 0);
   signal spal_addr   : std_logic_vector(10 downto 0);
   signal spal_word   : std_logic_vector(23 downto 0);
   signal bpal_addr   : std_logic_vector(7 downto 0);
   signal bpal_word   : std_logic_vector(23 downto 0);
   signal bm_addr     : std_logic_vector(13 downto 0);
   signal bm_word     : std_logic_vector(31 downto 0);

   -- Stage 4
   signal hs_4    : std_logic := not G_MODE.sync_active;
   signal vs_4    : std_logic := not G_MODE.sync_active;
   signal de_4    : std_logic := '0';
   signal color_4 : std_logic_vector(23 downto 0) := (others => '0');

begin

   assert C_COLS * C_CHAR_WIDTH <= G_MODE.h_visible and
          C_ROWS * C_CHAR_HEIGHT <= G_MODE.v_visible
      report "The text does not fit in the visible area"
      severity failure;

   assert G_SCR_ADDR_BITS >= 12 and G_SCR_ADDR_BITS <= 15
      report "text: the screen must hold its 2560 words, and at most 32768"
      severity failure;

   assert not G_BITMAP or G_SCR_ADDR_BITS = 15
      report "text: the bitmap mode needs a screen of 32768 words"
      severity failure;

   assert not G_HIRES or G_BITMAP
      report "text: the high-resolution mode needs the bitmap mode's palette"
      severity failure;


   ---------------------------------------------------------------------------
   -- The copy of the screen. It is written in the system clock domain, and
   -- read in the VGA clock domain, for stage 2 of the pipeline.
   ---------------------------------------------------------------------------

   i_scr_ram : entity work.scr_ram
      generic map (
         G_ADDR_BITS => G_SCR_ADDR_BITS
      )
      port map (
         wr_clk_i  => clk_i,
         wr_we_i   => scr_we_i,
         wr_addr_i => scr_addr_i,
         wr_data_i => scr_data_i,
         rd_clk_i  => vga_clk_i,
         rd_addr_i => addr_1,
         rd_data_o => word_2
      ); -- i_scr_ram


   ---------------------------------------------------------------------------
   -- The debugger's overlay, likewise
   ---------------------------------------------------------------------------

   i_ovl_ram : entity work.scr_ram
      generic map (
         G_ADDR_BITS => 12
      )
      port map (
         wr_clk_i  => clk_i,
         wr_we_i   => ovl_we_i,
         wr_addr_i => ovl_addr_i,
         wr_data_i => ovl_data_i,
         rd_clk_i  => vga_clk_i,
         rd_addr_i => ovl_addr_1,
         rd_data_o => ovl_word_2
      ); -- i_ovl_ram


   ---------------------------------------------------------------------------
   -- The fonts, the RAM and the ROM, read by the bus in the system clock
   -- domain and by stage 3 in the VGA clock domain. The overlay's
   -- characters are always the ROM's.
   ---------------------------------------------------------------------------

   fnt_addr_2 <= ovl_word_2(7 downto 0) & line_2 when ovl_2 = '1' else
                 word_2(7 downto 0) & line_2;
   fnt_ram_2  <= fnt_ram_vga and not ovl_2;

   i_font : entity work.font
      port map (
         clk_i      => clk_i,
         we_i       => fnt_we_i,
         addr_i     => fnt_addr_i,
         wdata_i    => fnt_wdata_i,
         rdata_o    => fnt_rdata_o,
         vga_clk_i  => vga_clk_i,
         vga_addr_i => fnt_addr_2,
         vga_ram_i  => fnt_ram_2,
         vga_row_o  => glyph_3
      ); -- i_font


   ---------------------------------------------------------------------------
   -- The block for video (vid_mem.vhd), read and written by the bus in
   -- the system clock domain, and read by the display in the VGA clock
   -- domain: the palette of the bitmap mode by stage 3, at the byte of
   -- stage 2's word that bits 3..2 of the column select, or in the
   -- high-resolution mode at the 4 bits that bits 3..1 select, the end of
   -- that mode's picture and the palette of the row by stage 2, and the sprites' memories by
   -- sprite.vhd
   ---------------------------------------------------------------------------

   p_pal_addr : process (all)
      variable word_v : std_logic_vector(31 downto 0);
   begin
      case col_2(3 downto 2) is
         when "00"   => pal_addr_2 <= word_2(7 downto 0);
         when "01"   => pal_addr_2 <= word_2(15 downto 8);
         when "10"   => pal_addr_2 <= word_2(23 downto 16);
         when others => pal_addr_2 <= word_2(31 downto 24);
      end case;

      if G_HIRES and hi_2 = '1' then
         word_v := word_2;
         if hi_end_2 = '1' then
            word_v := hi_word_2;
         end if;
         pal_addr_2 <= (others => '0');
         if mode_vga(4) = '1' then
            pal_addr_2(7 downto 4) <= rowp_2;
         end if;

         case col_2(3 downto 1) is
            when "000"  => pal_addr_2(3 downto 0) <= word_v(3 downto 0);
            when "001"  => pal_addr_2(3 downto 0) <= word_v(7 downto 4);
            when "010"  => pal_addr_2(3 downto 0) <= word_v(11 downto 8);
            when "011"  => pal_addr_2(3 downto 0) <= word_v(15 downto 12);
            when "100"  => pal_addr_2(3 downto 0) <= word_v(19 downto 16);
            when "101"  => pal_addr_2(3 downto 0) <= word_v(23 downto 20);
            when "110"  => pal_addr_2(3 downto 0) <= word_v(27 downto 24);
            when others => pal_addr_2(3 downto 0) <= word_v(31 downto 28);
         end case;

      end if;
   end process p_pal_addr;

   i_vid_mem : entity work.vid_mem
      generic map (
         G_BITMAP  => G_BITMAP,
         G_SPRITES => G_SPRITES,
         G_HIRES   => G_HIRES
      )
      port map (
         clk_i       => clk_i,
         we_i        => vid_we_i,
         addr_i      => vid_addr_i,
         wdata_i     => vid_wdata_i,
         rdata_o     => vid_rdata_o,
         vga_clk_i   => vga_clk_i,
         pal_addr_i  => pal_addr_2,
         pal_o       => pal_3,
         spr_addr_i  => spr_addr,
         pos_o       => spr_pos,
         ctl_o       => spr_ctl,
         spal_addr_i => spal_addr,
         spal_o      => spal_word,
         bm_addr_i   => bm_addr,
         bm_o        => bm_word,
         bpal_addr_i => bpal_addr,
         bpal_o      => bpal_word,
         hi_addr_i   => hi_addr_1,
         hi_o        => hi_word_2,
         rowp_addr_i => rowp_addr_1,
         rowp_o      => rowp_2
      ); -- i_vid_mem


   ---------------------------------------------------------------------------
   -- The sprites, drawn into line buffers from the memories of vid_mem.vhd,
   -- and read by stage 1, for stage 3
   ---------------------------------------------------------------------------

   gen_sprites : if G_SPRITES generate

      i_sprite : entity work.sprite
         generic map (
            G_MODE => G_MODE
         )
         port map (
            vga_clk_i   => vga_clk_i,
            pix_x_i     => pix_x,
            pix_y_i     => pix_y,
            spr_addr_o  => spr_addr,
            pos_i       => spr_pos,
            ctl_i       => spr_ctl,
            spal_addr_o => spal_addr,
            spal_i      => spal_word,
            bm_addr_o   => bm_addr,
            bm_i        => bm_word,
            bpal_addr_o => bpal_addr,
            bpal_i      => bpal_word,
            hit_o       => spr_hit_3,
            behind_o    => spr_bhd_3,
            color_o     => spr_color_3
         ); -- i_sprite

   else generate
      spr_addr    <= (others => '0');
      spal_addr   <= (others => '0');
      bm_addr     <= (others => '0');
      bpal_addr   <= (others => '0');
      spr_hit_3   <= '0';
      spr_bhd_3   <= '0';
      spr_color_3 <= (others => '0');
   end generate gen_sprites;


   ---------------------------------------------------------------------------
   -- The screen's registers, from the system clock to the VGA clock. The
   -- system side holds the values and raises the request; the VGA side
   -- takes them and raises the acknowledge, which the system side waits for
   -- before it lowers the request and takes the next write. It is a
   -- four-phase handshake: req rises, ack rises, req falls, ack falls.
   -- While req is high, cur_x_r, cur_y_r, cur_mode_r, offs_r,
   -- fnt_ram_r, and mode_r do not
   -- change, because they are loaded only when req and the acknowledge
   -- seen by the system side are both low. So the VGA side reads them
   -- stable, and only the two request and acknowledge bits are
   -- synchronized.
   ---------------------------------------------------------------------------

   p_ctl_sys : process (clk_i)
   begin
      if rising_edge(clk_i) then
         ctl_ack_s <= ctl_ack_s(0) & ctl_ack;
         if ctl_req = '0' and ctl_ack_s(1) = '0' and ctl_dirty = '1' then
            ctl_req    <= '1';
            ctl_dirty  <= '0';
            cur_x_r    <= cur_x_i;
            cur_y_r    <= cur_y_i;
            cur_mode_r <= cur_mode_i;
            offs_r     <= offs_i;
            fnt_ram_r  <= fnt_ram_i;
            mode_r     <= mode_i;
         elsif ctl_req = '1' and ctl_ack_s(1) = '1' then
            ctl_req <= '0';
         end if;
         if ctl_we_i = '1' then
            ctl_dirty <= '1';
         end if;
      end if;
   end process p_ctl_sys;

   p_ctl_vga : process (vga_clk_i)
   begin
      if rising_edge(vga_clk_i) then
         ctl_req_s <= ctl_req_s(0) & ctl_req;
         if ctl_req_s(1) = '1' and ctl_ack = '0' then
            cur_x_vga    <= cur_x_r;
            cur_y_vga    <= cur_y_r;
            cur_mode_vga <= cur_mode_r;
            offs_vga     <= offs_r;
            fnt_ram_vga  <= fnt_ram_r;
            mode_vga     <= mode_r;
            ctl_ack      <= '1';
         elsif ctl_req_s(1) = '0' then
            ctl_ack <= '0';
         end if;
      end if;
   end process p_ctl_vga;

   p_ovl_vga : process (vga_clk_i)
   begin
      if rising_edge(vga_clk_i) then
         strip_s <= strip_s(0) & strip_i;
         page_s  <= page_s(0) & page_i;
         top_s   <= top_s(0) & top_i;
      end if;
   end process p_ovl_vga;


   ---------------------------------------------------------------------------
   -- The pipeline, in the VGA clock domain
   ---------------------------------------------------------------------------

   i_pix : entity work.pix
      generic map (
         G_MODE => G_MODE
      )
      port map (
         clk_i   => vga_clk_i,
         pix_x_o => pix_x,
         pix_y_o => pix_y
      ); -- i_pix

   p_pipeline : process (vga_clk_i)
      variable x_v    : std_logic_vector(10 downto 0);
      variable y_v    : std_logic_vector(10 downto 0);
      variable row_v  : std_logic_vector(4 downto 0);
      variable orow_v : std_logic_vector(4 downto 0);
      variable ovl_v  : std_logic;
      variable col_v  : std_logic_vector(6 downto 0);
      variable addr_v : std_logic_vector(11 downto 0);
      variable prow_v : std_logic_vector(6 downto 0);
      variable pcol_v : std_logic_vector(7 downto 0);
      variable pix_v  : std_logic_vector(14 downto 0);
      variable chk_v  : std_logic;
      variable brow_v : std_logic_vector(7 downto 0);
      variable bix_v  : std_logic_vector(14 downto 0);
      variable bmp_v  : std_logic;
      variable hrow_v : std_logic_vector(8 downto 0);
      variable hix_v  : std_logic_vector(15 downto 0);
      variable hi_v   : std_logic;
      variable word_v : std_logic_vector(31 downto 0);
      variable fg_v   : std_logic_vector(11 downto 0);
      variable bg_v   : std_logic_vector(11 downto 0);
      variable attr_v : std_logic;
      variable show_v : std_logic;
      variable bit_v  : std_logic;
      variable fore_v : std_logic;
   begin
      if rising_edge(vga_clk_i) then
         -- The cursor blinks with bit 4 of the frame counter: 16 frames on
         -- and 16 off, which is about twice a second at 60 Hz.
         if pix_x = 0 and pix_y = 0 then
            frame_cnt <= frame_cnt + 1;
         end if;
         -- The vertical blank starts after the last visible line.
         if pix_x = 0 and pix_y = G_MODE.v_visible then
            frame_tgl <= not frame_tgl;
         end if;

         -- Stage 1. Outside the text the address is not used.
         x_v := pix_x - C_X0;
         y_v := pix_y - C_Y0;
         hs_1 <= not G_MODE.sync_active;
         vs_1 <= not G_MODE.sync_active;
         if pix_x >= C_HS_START and pix_x < C_HS_START + G_MODE.h_sync then
            hs_1 <= G_MODE.sync_active;
         end if;
         if pix_y >= C_VS_START and pix_y < C_VS_START + G_MODE.v_sync then
            vs_1 <= G_MODE.sync_active;
         end if;
         vis_1 <= '1' when pix_x < G_MODE.h_visible and pix_y < G_MODE.v_visible else '0';
         text_1 <= '0';
         if pix_x >= C_X0 and pix_x < C_X0 + C_COLS * C_CHAR_WIDTH and
            pix_y >= C_Y0 and pix_y < C_Y0 + C_ROWS * C_CHAR_HEIGHT then
            text_1 <= '1';
         end if;
         -- The characters are 16x32 pixels, so the row is y / 32 and the
         -- column is x / 16.
         -- row * 80 = row * 64 + row * 16
         row_v  := y_v(9 downto 5);
         col_v  := x_v(10 downto 4);
         addr_v := ('0' & row_v & "000000") + ("000" & row_v & "0000") + ("00000" & col_v);
         -- The overlay's row: the display's, or 28 rows on, with the strip
         -- at the top. ovl_v is '1' where the overlay is shown: the strip
         -- in its rows, and the page in the others.
         orow_v := row_v;
         if top_s(1) = '1' then
            orow_v := row_v + C_PAGE_ROWS;
         end if;
         if orow_v >= C_PAGE_ROWS then
            ovl_v := strip_s(1);
         else
            ovl_v := page_s(1);
         end if;
         -- The chunky mode's pixels are 8x8, so the pixel's row is y / 8
         -- and its column x / 8, and pixel row * 160 = row * 128 + row * 32.
         -- pix_v is below 20480.
         prow_v := y_v(9 downto 3);
         pcol_v := x_v(10 downto 3);
         pix_v  := ("0" & prow_v & "0000000") + ("000" & prow_v & "00000") + ("0000000" & pcol_v);
         chk_v  := '0';
         if mode_vga(1 downto 0) = "01" and ovl_v = '0' then
            chk_v := '1';
         end if;
         -- The bitmap mode's pixels are 4x4, so the pixel's row is y / 4,
         -- and its word is row * 80 + x / 16, the column of the text. bix_v
         -- is below 20480.
         brow_v := y_v(9 downto 2);
         bix_v  := ("0" & brow_v & "000000") + ("000" & brow_v & "0000") + ("00000000" & col_v);
         bmp_v  := '0';
         if G_BITMAP and mode_vga(1 downto 0) = "10" and ovl_v = '0' then
            bmp_v := '1';
         end if;
         -- The high-resolution mode's pixels are 2x2, so the pixel's row is
         -- y / 2, and its word is row * 80 + x / 16. hix_v is below 40960:
         -- bit 15 is '1' for the words past the screen's, and bits 12..0
         -- are their address in the memory of those.
         hrow_v := y_v(9 downto 1);
         hix_v  := ("0" & hrow_v & "000000") + ("000" & hrow_v & "0000") + ("000000000" & col_v);
         hi_v   := '0';
         if G_HIRES and mode_vga(1 downto 0) = "11" and ovl_v = '0' then
            hi_v := '1';
         end if;
         -- addr_v is below 2560, so its 12 bits are the address in the
         -- screen. A
         -- screen too small for the modes of pixels never selects them
         -- (scr_regs.vhd), so the bits of pix_v, bix_v, and hix_v above it do not
         -- matter.
         if chk_v = '1' then
            addr_1 <= offs_vga + pix_v(G_SCR_ADDR_BITS - 1 downto 0);
         elsif bmp_v = '1' then
            addr_1 <= offs_vga + bix_v(G_SCR_ADDR_BITS - 1 downto 0);
         elsif hi_v = '1' then
            addr_1 <= hix_v(G_SCR_ADDR_BITS - 1 downto 0);
         else
            addr_1 <= offs_vga + addr_v;
         end if;
         ovl_addr_1 <= ('0' & orow_v & "000000") + ("000" & orow_v & "0000") + ("00000" & col_v);
         ovl_1      <= ovl_v;
         chunky_1   <= chk_v;
         bmp_1      <= bmp_v or hi_v;
         hi_1       <= hi_v;
         hi_end_1   <= hix_v(15);
         hi_addr_1  <= hix_v(12 downto 0);
         rowp_addr_1 <= hrow_v;
         cur_1      <= '0';
         if row_v = cur_y_vga and col_v = cur_x_vga and ovl_v = '0' and mode_vga(1 downto 0) = "00" then
            cur_1 <= '1';
         end if;
         line_1 <= y_v(4 downto 0);
         col_1  <= x_v(3 downto 0);

         -- Stage 2. word_2 is read by i_scr_ram, and hi_word_2 and rowp_2 by
         -- i_vid_mem.
         hs_2   <= hs_1;
         vs_2   <= vs_1;
         vis_2  <= vis_1;
         text_2 <= text_1;
         ovl_2  <= ovl_1;
         cur_2  <= cur_1;
         chunky_2 <= chunky_1;
         bmp_2    <= bmp_1;
         hi_2     <= hi_1;
         hi_end_2 <= hi_end_1;
         line_2 <= line_1;
         col_2  <= col_1;

         -- Stage 3. glyph_3 is read by i_font. The cursor swaps the colors
         -- of its character.
         word_v := word_2;
         if ovl_2 = '1' then
            word_v := ovl_word_2;
         end if;
         fg_v   := word_v(19 downto 8);
         bg_v   := word_v(31 downto 20);
         -- The attributes take the lowest bit of each blue, and its upper
         -- three become 4 by repetition.
         attr_v := '0';
         if mode_vga(3) = '1' and mode_vga(1 downto 0) = "00" and ovl_2 = '0' then
            attr_v  := '1';
            fg_v(0) := fg_v(3);
            bg_v(0) := bg_v(3);
         end if;
         under_3 <= '0';
         if attr_v = '1' and word_v(8) = '1' and line_2 >= 28 and line_2 <= 29 then
            under_3 <= '1';
         end if;
         hide_3 <= attr_v and word_v(20) and not frame_cnt(4);
         show_v := '0';
         if cur_2 = '1' and cur_mode_vga(0) = '1' then
            show_v := '1';
            if cur_mode_vga(1) = '1' and frame_cnt(4) = '0' then
               show_v := '0';
            end if;
            if cur_mode_vga(2) = '1' and line_2 < C_CHAR_HEIGHT - C_SMALL_CURSOR then
               show_v := '0';
            end if;
         end if;
         if chunky_2 = '1' then
            fg_3 <= bg_v;
            bg_3 <= bg_v;
         elsif show_v = '1' then
            fg_3 <= bg_v;
            bg_3 <= fg_v;
         else
            fg_3 <= fg_v;
            bg_3 <= bg_v;
         end if;
         hs_3   <= hs_2;
         vs_3   <= vs_2;
         vis_3  <= vis_2;
         text_3 <= text_2;
         col_3  <= col_2;
         bmp_3  <= bmp_2;
         ovl_3  <= ovl_2;
         -- The foreground of the modes of pixels: in the high-resolution
         -- mode the 4 bits of the pixel alone, not the palette of its row
         pixel_3 <= chunky_2 or bmp_2;
         solid_3 <= '0';
         if (chunky_2 = '1' and bg_v /= 0) or (bmp_2 = '1' and pal_addr_2(3 downto 0) /= 0) or
            (bmp_2 = '1' and hi_2 = '0' and pal_addr_2(7 downto 4) /= 0) then
            solid_3 <= '1';
         end if;

         -- Stage 4. The leftmost pixel of the glyph is its bit 15. Each
         -- 4-bit component of a color of 12 bits is expanded to 8 bits by
         -- repeating it, so that the full range is used (0xF is 0xFF); a
         -- color of the palette has 8 bits already.
         bit_v  := (glyph_3(C_CHAR_WIDTH - 1 - to_integer(col_3)) or under_3) and not hide_3;
         fore_v := bit_v;
         if pixel_3 = '1' then
            fore_v := solid_3;
         end if;
         color_4 <= (others => '0');
         if text_3 = '1' then
            if G_SPRITES and mode_vga(2) = '1' and spr_hit_3 = '1' and ovl_3 = '0' and
               (spr_bhd_3 = '0' or fore_v = '0') then
               color_4 <= spr_color_3;
            elsif bmp_3 = '1' then
               color_4 <= pal_3;
            elsif bit_v = '1' then
               color_4 <= expand(fg_3);
            else
               color_4 <= expand(bg_3);
            end if;
         end if;
         de_4 <= vis_3;
         hs_4 <= hs_3;
         vs_4 <= vs_3;
      end if;
   end process p_pipeline;

   vga_hs_o    <= hs_4;
   vga_vs_o    <= vs_4;
   vga_de_o    <= de_4;
   vga_red_o   <= color_4(23 downto 16);
   vga_green_o <= color_4(15 downto 8);
   vga_blue_o  <= color_4(7 downto 0);
   frame_o     <= frame_tgl;

end architecture synthesis;
