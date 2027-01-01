-- Tests the text display (src/video/text.vhd) at 1280x1024 @ 60 Hz.
--
-- THEORY OF OPERATION
-- p_write fills the screen through the write port, in the system clock
-- domain: a line of text in white on black, a line in the color of
-- print.nasm (nice_cpu/assembler/test/print.nasm), the 256 codes in many colors, and the 48 words after the 2560
-- of the screen, which must not show at a display offset of 0. It also
-- fills the debugger's overlay: the page, rows 0 to 27, with the 256 codes
-- in other colors, the strip, rows 28 to 31, with text, and the words after
-- them, which must not show. It keeps a model of the screen and of the
-- overlay. It writes the font RAM through the bus's port, the ROM's glyphs
-- with the 64 codes 0x00-0x1F and 0x80-0x9F, which ISO 8859-1 has no glyph
-- for, drawn as boxes, which it keeps in a model too, and reads back a word of the RAM and of the ROM, which drops
-- a write.
--
-- The VGA clock starts when p_write is done, so the first frame shows all
-- the writes. p_check selects the font RAM, and checks that whole frame in the VGA clock
-- domain: the number of visible pixels in each line and of visible lines,
-- the widths of the sync pulses, and the color of every visible pixel, as
-- the models and the fonts give it: the program's 32 rows from line 0, in
-- the font RAM, and the strip over the last 4, in the ROM (font_pkg.vhd).
-- With G_PPM_FILE it also writes the frame as a PPM picture. Then, in the
-- vertical blanking after that frame, it hides the strip, sets the display
-- offset to one row, puts the cursor on row 30, and selects the ROM, and
-- checks the whole next frame: all 32 rows show the words from 80 in
-- Spleen, and the cursor swaps the colors of its character. Then it shows
-- the page and the strip at the top (issue #183), and selects the font
-- RAM again, and checks the first five rows of text of the third frame:
-- the strip in rows 0 to 3, and the page's first row in row 4, in the
-- ROM. Last it hides the page and selects the chunky mode of nice_cpu's
-- DEVICES.md §1.10, with the display offset at 20000, so that the pixels
-- wrap at the end of the screen, and checks the whole fourth frame:
-- 160x128 pixels of 8x8, each the background of its word, no cursor, and
-- the strip over the top 4 rows. p_write fills the words from 2608 to the end of the screen
-- for it. Last it selects the bitmap mode of §1.12 (issue #189), with the
-- display offset at 20000 and the strip at the top, and checks the whole
-- fifth frame: 320x256 pixels of 4x4, four to a word, each the color of
-- the palette at its byte. p_write also fills the palette through the
-- bus's port, which keeps 24 bits, and reads two words back. frame_o
-- toggles once in each frame. Last it shows the sprites of §13 over the
-- bitmap (issue #190), and checks the whole sixth frame: the sprites that
-- p_write sets, 40 of them, past each edge of the grid, in front of each
-- other by their numbers, 31 on the same rows, and under the strip, with
-- pixels of 2x2 in the colors of their palettes, and three of 8 bits a
-- pixel (issue #233) in those of the bitmap mode's. p_write writes their
-- memories, the bitmaps with transparent pixels, and reads words back.
-- Then, in the vertical blank after that frame, after frame_o's toggle, it
-- hides the strip, and p_write moves sprites 0 and 5 on row 0 of the
-- grid, as a program does that waits for the frame counter, and it checks
-- the first 32 lines of the seventh frame: they show the sprites moved
-- from the first line on, as the drawing of row 0 waits for the end of
-- the blank. Then it shows the bits of the sprites' control words (issue
-- #205): in the first 130 lines of the eighth frame, 128 magnified and
-- mirrored sprites on the same rows over the bitmap, some of them behind
-- its foreground, and half of them of 8 bits a pixel; in the whole ninth
-- frame, over the chunky mode, a sprite of each combination of the bits,
-- 4 bits a pixel and 8, one behind the foreground in front of one that is
-- not, and magnified ones past each edge of the grid; and in
-- the whole tenth frame the same over the text, with the cursor over a
-- sprite behind. Before the text, the same sprites are over the
-- high-resolution mode of §1.13 (issue #255) for a whole frame: 640x512
-- pixels of 2x2, eight to a word, in the palette's first 16 colors, from
-- the start of the screen though the display offset is 20000, with the
-- rows from 409 down in the words that p_write writes at 0xFFFF8000-9FFF
-- through the bus's port, and reads back. The eighth frame takes the longest row that the drawing
-- has. Last come the attributes of the text (issue #202), with words of
-- every color, a steady cursor on a blinking cell, the sprites, and the
-- debugger's strip, which has no attributes: a whole frame in the off half
-- of the blink, and one in the on half, after the 16th frame. It stops
-- there, for each frame takes over a minute to simulate.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;
   use ieee.numeric_std.all;

   use std.textio.all;

library work;
   use work.video_pkg.all;
   use work.font_pkg.all;

entity tb_text is
   generic (
      G_PPM_FILE : string := ""
   );
end entity tb_text;

architecture simulation of tb_text is

   constant C_MODE     : t_video_mode := C_VIDEO_1280X1024;
   constant C_SCR_BITS : natural      := 15;

   -- The screen, and the words of the high-resolution mode after it
   type t_scr is array (0 to 40959) of std_logic_vector(31 downto 0);
   type t_ovl is array (0 to 4095) of std_logic_vector(31 downto 0);
   type t_pal is array (0 to 255) of std_logic_vector(23 downto 0);
   -- The sprites' memories: positions, control words, palettes, and
   -- bitmaps (DEVICES.md §13.1)
   type t_spos is array (0 to 127) of std_logic_vector(31 downto 0);
   type t_spal is array (0 to 2047) of std_logic_vector(23 downto 0);
   type t_sbm is array (0 to 16383) of std_logic_vector(31 downto 0);

   signal clk     : std_logic := '1';
   signal vga_clk : std_logic := '1';
   signal running : boolean   := true;

   signal scr_we   : std_logic := '0';
   signal scr_addr : std_logic_vector(C_SCR_BITS - 1 downto 0);
   signal scr_data : std_logic_vector(31 downto 0);
   signal model    : t_scr := (others => (others => '0'));
   signal written  : boolean := false;
   -- p_check asks p_write to move the sprites, and p_write has moved them
   signal move  : boolean := false;
   signal moved : boolean := false;
   -- Then it asks for the sprites and the words of the eighth frame, and
   -- of the ninth and the tenth, and those of the attributes, and p_write
   -- has written them
   signal scene_req  : natural := 0;
   signal scene_done : natural := 0;
   signal frames     : natural := 0;

   signal ctl_we   : std_logic := '0';
   signal cur_x    : std_logic_vector(6 downto 0) := (others => '0');
   signal cur_y    : std_logic_vector(4 downto 0) := (others => '0');
   signal cur_mode : std_logic_vector(2 downto 0) := (others => '0');
   signal offs     : std_logic_vector(C_SCR_BITS - 1 downto 0) := (others => '0');
   signal fnt_ram  : std_logic := '0';
   signal mode     : std_logic_vector(4 downto 0) := "00000";

   signal fnt_we    : std_logic := '0';
   signal fnt_addr  : std_logic_vector(13 downto 0) := (others => '0');
   signal fnt_wdata : std_logic_vector(15 downto 0) := (others => '0');
   signal fnt_rdata : std_logic_vector(15 downto 0);
   signal fnt_model : t_font := (others => (others => '0'));

   signal vid_we     : std_logic := '0';
   signal vid_addr   : std_logic_vector(15 downto 0) := (others => '0');
   signal vid_wdata  : std_logic_vector(31 downto 0) := (others => '0');
   signal vid_rdata  : std_logic_vector(31 downto 0);
   signal pal_model  : t_pal  := (others => (others => '0'));
   signal pos_model  : t_spos := (others => (others => '0'));
   signal ctl_model  : t_spos := (others => (others => '0'));
   signal spal_model : t_spal := (others => (others => '0'));
   signal bm_model   : t_sbm  := (others => (others => '0'));
   signal frame      : std_logic;

   signal ovl_we    : std_logic := '0';
   signal ovl_addr  : std_logic_vector(11 downto 0);
   signal ovl_data  : std_logic_vector(31 downto 0);
   signal ovl_model : t_ovl     := (others => (others => '0'));
   signal strip     : std_logic := '0';
   signal page      : std_logic := '0';
   signal top       : std_logic := '0';

   signal hs    : std_logic;
   signal vs    : std_logic;
   signal de    : std_logic;
   signal red   : std_logic_vector(7 downto 0);
   signal green : std_logic_vector(7 downto 0);
   signal blue  : std_logic_vector(7 downto 0);

   -- The color (RGB, 8 bits each) that the pixel (x, y) of the visible area
   -- must have, with the display offset disp and, when cursor is true, the
   -- cursor at (cx, cy), and with the strip and the page of the overlay
   -- shown when shown and paged are true, the strip at the top when at_top
   -- is true, and the program's rows in the font RAM fnt when ram is true,
   -- or in the chunky mode when chunk is true, or in the bitmap mode with
   -- the palette pal when bmp is true, and with the sprites of the memories
   -- spos, sctl, spal, and sbm in front when spr is true, and the text with
   -- its attributes when attrs is true, in the off half of the blink when
   -- off is true, or in the high-resolution mode when hires is true
   function expected(scr    : t_scr;
                     ovl    : t_ovl;
                     fnt    : t_font;
                     pal    : t_pal;
                     spos   : t_spos;
                     sctl   : t_spos;
                     spal   : t_spal;
                     sbm    : t_sbm;
                     spr    : boolean;
                     ram    : boolean;
                     x, y   : natural;
                     disp   : natural;
                     cursor : boolean;
                     cx, cy : natural;
                     shown  : boolean;
                     paged  : boolean;
                     at_top : boolean;
                     chunk  : boolean;
                     bmp    : boolean;
                     attrs  : boolean;
                     off    : boolean;
                     hires  : boolean) return std_logic_vector is
      -- The sprite pixel in front at the pixel of the grid (gx, gy),
      -- whether there is one, and whether its sprite is behind the
      -- foreground
      procedure sprite_at(gx, gy : integer; hit, behind : out boolean; color : out std_logic_vector) is
         variable r_v    : integer;
         variable c_v    : integer;
         variable word_v : std_logic_vector(31 downto 0);
         variable idx_v  : natural;
      begin
         hit    := false;
         behind := false;
         for n in 0 to 127 loop
            if sctl(n)(31) = '1' then
               r_v := gy - to_integer(signed(spos(n)(31 downto 16)));
               c_v := gx - to_integer(signed(spos(n)(15 downto 0)));
               if r_v >= 0 and c_v >= 0 then
                  if sctl(n)(11) = '1' then
                     r_v := r_v / 2;
                  end if;
                  if sctl(n)(10) = '1' then
                     c_v := c_v / 2;
                  end if;
                  if r_v < 32 and c_v < 32 then
                     if sctl(n)(9) = '1' then
                        r_v := 31 - r_v;
                     end if;
                     if sctl(n)(8) = '1' then
                        c_v := 31 - c_v;
                     end if;
                     if sctl(n)(13) = '1' then
                        -- 8 bits a pixel: the two bitmaps from the number
                        -- with bit 0 cleared, the leftmost pixel in the
                        -- low byte, in the colors of the palette
                        word_v := sbm(to_integer(sctl(n)(6 downto 1)) * 256 + r_v * 8 + c_v / 4);
                        idx_v  := to_integer(word_v(8 * (c_v mod 4) + 7 downto 8 * (c_v mod 4)));
                     else
                        word_v := sbm(to_integer(sctl(n)(6 downto 0)) * 128 + r_v * 4 + c_v / 8);
                        idx_v  := to_integer(word_v(31 - 4 * (c_v mod 8) downto 28 - 4 * (c_v mod 8)));
                     end if;
                     if idx_v /= 0 then
                        hit    := true;
                        behind := sctl(n)(12) = '1';
                        if sctl(n)(13) = '1' then
                           color := pal(idx_v);
                        else
                           color := spal(n * 16 + idx_v);
                        end if;
                        return;
                     end if;
                  end if;
               end if;
            end if;
         end loop;
      end procedure sprite_at;

      variable hit_v : boolean;
      variable bhd_v : boolean;
      variable spc_v : std_logic_vector(23 downto 0);
      -- The program's 32 rows, which fill the lines
      constant C_Y0  : natural := (C_MODE.v_visible - 32 * 32) / 2;
      constant C_X0  : natural := (C_MODE.h_visible - 1280) / 2;
      variable row   : natural;
      variable orow  : natural;
      variable col   : natural;
      variable over  : boolean;
      variable word  : std_logic_vector(31 downto 0);
      variable glyph : std_logic_vector(15 downto 0);
      variable fg    : std_logic_vector(11 downto 0);
      variable bg    : std_logic_vector(11 downto 0);
      variable c     : std_logic_vector(11 downto 0);
      variable b     : natural;
   begin
      if x < C_X0 or x >= C_X0 + 1280 or y < C_Y0 or y >= C_Y0 + 32 * 32 then
         return X"000000";
      end if;
      row   := (y - C_Y0) / 32;
      col   := (x - C_X0) / 16;
      -- The overlay's row, rotated by 4 with the strip at the top, and
      -- whether the overlay is shown there
      orow  := row;
      if at_top then
         orow := (row + 28) mod 32;
      end if;
      over  := (orow >= 28 and shown) or (orow < 28 and paged);
      hit_v := false;
      if spr and not over then
         -- A pixel of a sprite is 2x2, in front of the screen, or with the
         -- bit behind where the screen has no foreground
         sprite_at((x - C_X0) / 2, (y - C_Y0) / 2, hit_v, bhd_v, spc_v);
         if hit_v and not bhd_v then
            return spc_v;
         end if;
      end if;
      if over then
         word := ovl(orow * 80 + col);
      elsif chunk then
         -- A pixel of 8x8, the background of its word, and no cursor
         word := scr((disp + (y - C_Y0) / 8 * 160 + (x - C_X0) / 8) mod 2 ** C_SCR_BITS);
         c    := word(31 downto 20);
         if hit_v and c = 0 then
            return spc_v;
         end if;
         return c(11 downto 8) & c(11 downto 8) & c(7 downto 4) & c(7 downto 4) &
                c(3 downto 0) & c(3 downto 0);
      elsif bmp then
         -- A pixel of 4x4, four to a word, the leftmost in bits 7..0, the
         -- color of the palette at its byte
         word := scr((disp + (y - C_Y0) / 4 * 80 + (x - C_X0) / 16) mod 2 ** C_SCR_BITS);
         b    := ((x - C_X0) / 4) mod 4;
         if hit_v and word(8 * b + 7 downto 8 * b) = 0 then
            return spc_v;
         end if;
         return pal(to_integer(word(8 * b + 7 downto 8 * b)));
      elsif hires then
         -- A pixel of 2x2, eight to a word, the leftmost in bits 3..0, one
         -- of the palette's first 16 colors, with no display offset
         word := scr((y - C_Y0) / 2 * 80 + (x - C_X0) / 16);
         b    := ((x - C_X0) / 2) mod 8;
         if hit_v and word(4 * b + 3 downto 4 * b) = 0 then
            return spc_v;
         end if;
         return pal(to_integer(word(4 * b + 3 downto 4 * b)));
      else
         word := scr((disp + row * 80 + col) mod 2 ** C_SCR_BITS);
      end if;
      -- The overlay is always in the ROM
      if ram and not over then
         glyph := fnt(to_integer(word(7 downto 0)) * 32 + (y - C_Y0) mod 32);
      else
         glyph := C_FONT(to_integer(word(7 downto 0)) * 32 + (y - C_Y0) mod 32);
      end if;
      fg    := word(19 downto 8);
      bg    := word(31 downto 20);
      if attrs and not over then
         -- Bit 8 underlines with two lines of the foreground, bit 20 hides
         -- all of it in the off half, and the blues 0 to 7 are 4 bits
         if word(8) = '1' and (y - C_Y0) mod 32 / 2 = 14 then
            glyph := X"FFFF";
         end if;
         if word(20) = '1' and off then
            glyph := X"0000";
         end if;
         fg(3 downto 0) := to_slv(to_integer(fg(3 downto 1)) * 2 + to_integer(fg(3 downto 1)) / 4, 4);
         bg(3 downto 0) := to_slv(to_integer(bg(3 downto 1)) * 2 + to_integer(bg(3 downto 1)) / 4, 4);
      end if;
      if cursor and row = cy and col = cx and not over then
         c  := fg;
         fg := bg;
         bg := c;
      end if;
      if glyph(15 - (x - C_X0) mod 16) = '1' then
         c := fg;
      elsif hit_v then
         return spc_v;
      else
         c := bg;
      end if;
      -- Each 4-bit component n is the byte n * 0x11
      return c(11 downto 8) & c(11 downto 8) & c(7 downto 4) & c(7 downto 4) &
             c(3 downto 0) & c(3 downto 0);
   end function expected;

begin

   clk <= not clk after 10 ns when running; -- 50 MHz
   -- The VGA clock starts when the screen is written, so that the first
   -- frame, which starts at the first visible pixel, shows it all.
   vga_clk <= not vga_clk after 4.63 ns when running and written; -- 108 MHz

   i_text : entity work.text
      generic map (
         G_MODE          => C_MODE,
         G_SCR_ADDR_BITS => C_SCR_BITS,
         G_BITMAP        => true,
         G_SPRITES       => true,
         G_HIRES         => true
      )
      port map (
         clk_i       => clk,
         scr_we_i    => scr_we,
         scr_addr_i  => scr_addr,
         scr_data_i  => scr_data,
         ctl_we_i    => ctl_we,
         cur_x_i     => cur_x,
         cur_y_i     => cur_y,
         cur_mode_i  => cur_mode,
         offs_i      => offs,
         fnt_ram_i   => fnt_ram,
         mode_i      => mode,
         fnt_we_i    => fnt_we,
         fnt_addr_i  => fnt_addr,
         fnt_wdata_i => fnt_wdata,
         fnt_rdata_o => fnt_rdata,
         vid_we_i    => vid_we,
         vid_addr_i  => vid_addr,
         vid_wdata_i => vid_wdata,
         vid_rdata_o => vid_rdata,
         ovl_we_i    => ovl_we,
         ovl_addr_i  => ovl_addr,
         ovl_data_i  => ovl_data,
         strip_i     => strip,
         page_i      => page,
         top_i       => top,
         vga_clk_i   => vga_clk,
         frame_o     => frame,
         vga_hs_o    => hs,
         vga_vs_o    => vs,
         vga_de_o    => de,
         vga_red_o   => red,
         vga_green_o => green,
         vga_blue_o  => blue
      ); -- i_text

   -- The vertical blanks so far. The display counts each frame at its start,
   -- so its count is one more in the visible part of a frame.
   p_frames : process (frame)
   begin
      if frame'event then
         frames <= frames + 1;
      end if;
   end process p_frames;

   p_write : process
      variable cell_v : std_logic_vector(31 downto 0);
      procedure put(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         scr_we   <= '1';
         scr_addr <= to_slv(addr, C_SCR_BITS);
         scr_data <= data;
         model(addr) <= data;
         wait until rising_edge(clk);
         scr_we <= '0';
      end procedure put;

      procedure print(addr : natural; s : string; color : std_logic_vector(23 downto 0)) is
      begin
         for i in s'range loop
            put(addr + i - s'low, color & to_slv(character'pos(s(i)), 8));
         end loop;
      end procedure print;

      procedure put_ovl(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         ovl_we    <= '1';
         ovl_addr  <= to_slv(addr, 12);
         ovl_data  <= data;
         ovl_model(addr) <= data;
         wait until rising_edge(clk);
         ovl_we <= '0';
      end procedure put_ovl;

      procedure print_ovl(addr : natural; s : string; color : std_logic_vector(23 downto 0)) is
      begin
         for i in s'range loop
            put_ovl(addr + i - s'low, color & to_slv(character'pos(s(i)), 8));
         end loop;
      end procedure print_ovl;

      -- A word of the fonts, from the offset of 0xFFFE0000
      procedure put_fnt(addr : natural; data : std_logic_vector(15 downto 0)) is
      begin
         fnt_we    <= '1';
         fnt_addr  <= to_slv(addr, 14);
         fnt_wdata <= data;
         if addr < 8192 then
            fnt_model(addr) <= data;
         end if;
         wait until rising_edge(clk);
         fnt_we <= '0';
      end procedure put_fnt;

      -- Reads the word at the offset addr, and checks it
      procedure check_fnt(addr : natural; data : std_logic_vector(15 downto 0)) is
      begin
         fnt_addr <= to_slv(addr, 14);
         wait until rising_edge(clk);
         wait until rising_edge(clk);
         assert fnt_rdata = data
            report "The font's word " & to_hstring(to_slv(addr, 14)) & " is " &
                   to_hstring(fnt_rdata) & ", not " & to_hstring(data)
            severity failure;
      end procedure check_fnt;

      -- A word of the block for video, at the offset from 0xFFFD0000, or
      -- from 0x8000 on of the high-resolution mode's
      procedure put_vid(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         vid_we    <= '1';
         vid_addr  <= to_slv(addr, 16);
         vid_wdata <= data;
         wait until rising_edge(clk);
         vid_we <= '0';
      end procedure put_vid;

      -- A color of the palette, of which the bus's port keeps 24 bits
      procedure put_pal(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         pal_model(addr) <= data(23 downto 0);
         put_vid(16#2000# + addr, data);
      end procedure put_pal;

      -- Reads the word at the offset addr of the block, and checks it
      procedure check_vid(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         vid_addr <= to_slv(addr, 16);
         wait until rising_edge(clk);
         wait until rising_edge(clk);
         assert vid_rdata = data
            report "The block for video's word " & to_hstring(to_slv(addr, 16)) & " is " &
                   to_hstring(vid_rdata) & ", not " & to_hstring(data)
            severity failure;
      end procedure check_vid;

      -- A bitmap b of 4 bits a pixel, with its pixels from its number
      procedure put_bitmap4(b : natural) is
         variable word_v : std_logic_vector(31 downto 0);
      begin
         -- Pixel k of word w of row r is (b + r + 8w + k) mod 5, so a
         -- fifth of the pixels are transparent
         for i in 0 to 127 loop
            for k in 0 to 7 loop
               word_v(31 - 4 * k downto 28 - 4 * k) := to_slv((b + i / 4 + 8 * (i mod 4) + k) mod 5, 4);
            end loop;
            if i = 0 then
               word_v(31 downto 28) := X"1";  -- the mark of a bitmap written
            end if;
            bm_model(b * 128 + i) <= word_v;
            put_vid(16#4000# + b * 128 + i, word_v);
         end loop;
      end procedure put_bitmap4;

      -- A bitmap b as half of an image of 8 bits a pixel, with its pixels
      -- from its number: a sixth of them transparent, the others of every
      -- value
      procedure put_bitmap8(b : natural) is
         variable word_v : std_logic_vector(31 downto 0);
         variable p_v    : natural;
      begin
         for i in 0 to 127 loop
            for k in 0 to 3 loop
               p_v := b * 128 + i * 4 + k;
               if (p_v * 7 + p_v / 32) mod 6 = 0 then
                  word_v(8 * k + 7 downto 8 * k) := X"00";
               else
                  word_v(8 * k + 7 downto 8 * k) := to_slv((p_v * 37 + 11) mod 255 + 1, 8);
               end if;
            end loop;
            if i = 0 then
               word_v(31 downto 28) := X"1";  -- the mark of a bitmap written
            end if;
            bm_model(b * 128 + i) <= word_v;
            put_vid(16#4000# + b * 128 + i, word_v);
         end loop;
      end procedure put_bitmap8;

      -- Sprite n at (x, y) of the grid with the control word ctl, its
      -- palette's colors from n, and the bitmap of ctl, if it is not yet
      -- written, or both bitmaps of its image of 8 bits a pixel with bit 13
      procedure put_sprite(n : natural; x, y : integer; ctl : std_logic_vector(31 downto 0)) is
         variable b_v : natural;
      begin
         pos_model(n) <= std_logic_vector(to_signed(y, 16)) & std_logic_vector(to_signed(x, 16));
         put_vid(2 * n, std_logic_vector(to_signed(y, 16)) & std_logic_vector(to_signed(x, 16)));
         ctl_model(n) <= ctl and X"8FFFFF7F";
         put_vid(2 * n + 1, ctl);
         for i in 1 to 15 loop
            spal_model(n * 16 + i) <= to_slv(((n * 16 + i) * 40503 + 99) mod 2 ** 24, 24);
            put_vid(16#1000# + n * 16 + i, x"5A" & to_slv(((n * 16 + i) * 40503 + 99) mod 2 ** 24, 24));
         end loop;
         b_v := to_integer(ctl(6 downto 0));
         if ctl(13) = '1' then
            -- A bitmap that one of 4 bits a pixel wrote before stays
            b_v := b_v - b_v mod 2;
            for b in b_v to b_v + 1 loop
               if bm_model(b * 128) = X"00000000" then
                  put_bitmap8(b);
               end if;
            end loop;
         elsif bm_model(b_v * 128) = X"00000000" then
            put_bitmap4(b_v);
         end if;
         wait until rising_edge(clk);
      end procedure put_sprite;

      variable color_v : std_logic_vector(23 downto 0);
      variable code_v  : natural;
      variable row_v   : std_logic_vector(15 downto 0);
   begin
      wait until rising_edge(clk);
      -- The font RAM: the ROM's glyphs, with the 64 codes that ISO 8859-1
      -- has no glyph for as boxes that hold their code twice in the middle
      -- rows
      for i in 0 to 8191 loop
         code_v := i / 32;
         row_v  := C_FONT(i);
         if code_v < 16#20# or (code_v >= 16#80# and code_v < 16#A0#) then
            row_v := X"8001";
            if i mod 32 = 0 or i mod 32 = 31 then
               row_v := X"FFFF";
            elsif i mod 32 >= 8 and i mod 32 < 24 then
               row_v := to_slv(code_v, 8) & to_slv(code_v, 8);
            end if;
         end if;
         put_fnt(i, row_v);
      end loop;
      -- The words read back, and a write to the ROM is dropped
      put_fnt(8192 + 16#41# * 32 + 9, X"5A5A");
      check_fnt(8192 + 16#41# * 32 + 9, C_FONT(16#41# * 32 + 9));
      check_fnt(16#41# * 32 + 9, C_FONT(16#41# * 32 + 9));
      check_fnt(16#80# * 32, X"FFFF");
      check_fnt(16#9F# * 32 + 12, X"9F9F");
      print(0, "NiceMon on the MEGA65: 80x32 characters, white on black.", X"000FFF");
      print(80, "Blue on orange, as in print.nasm", X"F8000F");
      -- The last column of a row, and the last word of the screen
      print(80 + 79, "!", X"000E00");
      print(2559, "#", X"031C00");
      -- The 256 codes, from row 4, in colors from the code and the row
      for i in 0 to 27 * 80 - 1 loop
         color_v := to_slv((i * 40503) mod 2 ** 24, 24);
         put(4 * 80 + i, color_v & to_slv(i mod 256, 8));
      end loop;
      -- Words beyond the screen
      for i in 2560 to 2607 loop
         put(i, X"FFFFFF41");
      end loop;
      -- The rest, for the chunky mode, in colors from the address, with
      -- a character and a foreground that it must not show
      for i in 2608 to 2 ** C_SCR_BITS - 1 loop
         put(i, to_slv((i * 40503) mod 2 ** 12, 12) & X"FFF41");
      end loop;
      -- The page of the overlay: the 256 codes in other colors
      for i in 0 to 2239 loop
         color_v := to_slv((i * 7919 + 12345) mod 2 ** 24, 24);
         put_ovl(i, color_v & to_slv((255 - i) mod 256, 8));
      end loop;
      -- The strip: its first and last columns, and the codes in its last row
      print_ovl(28 * 80, " R0-7   00000000 00000001", X"004FFF");
      print_ovl(29 * 80 + 79, "|", X"004FFF");
      print_ovl(30 * 80, " PAUSED   00001234", X"004FF0");
      for i in 0 to 79 loop
         put_ovl(31 * 80 + i, X"00FFFF" & to_slv(i + 32, 8));
      end loop;
      -- Words beyond the strip
      for i in 32 * 80 to 32 * 80 + 47 loop
         put_ovl(i, X"FFFFFF42");
      end loop;
      -- The palette: colors from the index, with bits 31..24 that it drops
      for i in 0 to 255 loop
         put_pal(i, X"A5" & to_slv((i * 40503 + 777) mod 2 ** 24, 24));
      end loop;
      check_vid(16#2041#, X"00" & pal_model(16#41#));
      check_vid(16#20FF#, X"00" & pal_model(255));
      -- The end of the high-resolution mode's picture, from its word 32768,
      -- with a pixel of 0 in many words
      for i in 32768 to 40959 loop
         cell_v := to_slv((i * 40503) mod 2 ** 16, 16) & to_slv((i * 25173 + 77) mod 2 ** 16, 16);
         model(i) <= cell_v;
         put_vid(i, cell_v);
      end loop;
      check_vid(16#8000#, model(32768));
      check_vid(16#9FFF#, model(40959));
      -- The sprites
      put_sprite(0, -8, -5, X"80000000");
      put_sprite(1, 100, 60, X"F0003081");
      put_sprite(2, 110, 70, X"80000002");
      put_sprite(3, 300, 300, X"00000001");
      put_sprite(5, 200, 2, X"80000001");
      -- Of 8 bits a pixel (issue #233): 1, whose bits 30..28 and 7 are dropped,
      -- with the bitmaps 0 and 1 of 4 bits a pixel, 4 with an odd number,
      -- and 6 past the right edge
      put_sprite(4, 400, 100, X"80002005");
      put_sprite(6, 630, 10, X"80002004");
      for n in 10 to 40 loop
         put_sprite(n, (n - 10) * 20, 200, X"80000000" or to_slv(n mod 3, 32));
      end loop;
      put_sprite(50, -31, 511, X"80000002");
      put_sprite(127, 630, 500, X"80000001");
      check_vid(16#0003#, X"80003001");
      check_vid(16#0002#, pos_model(1));
      check_vid(16#1011#, X"00" & spal_model(16#11#));
      check_vid(16#4081#, bm_model(16#81#));
      written <= true;
      -- The sprites moved when p_check asks, in a vertical blank: 0 and 5
      -- to other places on row 0 of the grid
      wait until move;
      wait until rising_edge(clk);
      put_sprite(0, 3, -20, X"80000000");
      put_sprite(5, 200, -2, X"80000001");
      moved <= true;

      -- The bits of a control word (issue #205). First all 128 sprites on
      -- the same rows of the grid, past its top edge, each magnified in x
      -- and in y, in each combination of the mirrors, every other four of
      -- them behind the foreground, every other eight of 8 bits a pixel
      -- (issue #233), over a bitmap that has a byte of 0 in each second
      -- word
      wait until scene_req = 1;
      wait until rising_edge(clk);
      for i in 20000 to 20000 + 34 * 80 - 1 loop
         if i mod 2 = 0 then
            put(i, to_slv((i * 7919) mod 2 ** 16, 16) & X"0041");
         end if;
      end loop;
      for n in 0 to 127 loop
         put_sprite(n, n * 5 - 30, -3, X"80000C00" or to_slv((n mod 4) * 256, 32) or
                                       to_slv((n / 4) mod 2 * 4096, 32) or
                                       to_slv((n / 8) mod 2 * 8192, 32) or to_slv(n mod 3, 32));
      end loop;
      check_vid(16#00FF#, ctl_model(127));
      put_vid(16#00FF#, X"FFFFFFFF");
      check_vid(16#00FF#, X"8FFFFF7F");
      put_vid(16#00FF#, ctl_model(127));
      scene_done <= 1;

      -- Then sprite n below 32 with the bits n of 12..8; 39 behind the
      -- foreground, in front of 47, which is not; 40 behind the cursor;
      -- and magnified ones past each edge, with one column or row on the
      -- grid or more. The chunky mode's pixels have the color 0 in stripes.
      wait until scene_req = 2;
      wait until rising_edge(clk);
      for i in 2608 to 19999 loop
         if (i / 3) mod 2 = 0 then
            put(i, X"000FFF41");
         end if;
      end loop;
      for n in 0 to 127 loop
         ctl_model(n) <= (others => '0');
         put_vid(2 * n + 1, X"00000000");
      end loop;
      for n in 0 to 31 loop
         put_sprite(n, (n mod 8) * 78 + 5, (n / 8) * 110 + 10,
                    X"80000000" or to_slv(n * 256, 32) or to_slv(n mod 3, 32));
      end loop;
      put_sprite(39, 395, 445, X"80001000");
      put_sprite(40, 30, 470, X"80001001");
      put_sprite(41, -33, 450, X"80000400");
      put_sprite(42, -63, 470, X"80000D02");
      put_sprite(43, 600, 450, X"80000601");
      put_sprite(44, 639, 300, X"80000C02");
      put_sprite(45, 300, -63, X"80000801");
      put_sprite(46, 350, 500, X"80000F00");
      put_sprite(47, 400, 450, X"80000002");
      put_sprite(48, -21, 200, X"80000700");
      put_sprite(49, 500, 511, X"80001C01");
      -- Of 8 bits a pixel (issue #233): each combination of the mirrors
      -- and the magnifies, every other one behind, with the bitmaps 1, 2,
      -- 4, and 5, and magnified ones past the left, right, and bottom
      -- edges
      for n in 51 to 66 loop
         put_sprite(n, ((n - 51) mod 8) * 78 + 40, ((n - 51) / 8) * 220 + 60,
                    X"80002000" or to_slv(((n - 51) mod 16) * 256, 32) or
                    to_slv((n mod 2) * 4096, 32) or to_slv(n mod 4 + 1 + (n mod 4) / 2, 32));
      end loop;
      put_sprite(67, -40, 300, X"80002C05");
      put_sprite(68, 620, 100, X"80002D04");
      put_sprite(69, 200, 490, X"80002E01");
      scene_done <= 2;

      -- The text with its attributes (issue #202): words of every color and
      -- character, which have the bits 8 and 20 in each combination, and a
      -- word that blinks under the cursor
      wait until scene_req = 3;
      wait until rising_edge(clk);
      for i in 0 to 2559 loop
         cell_v := to_slv((i * 40503) mod 2 ** 16, 16) & to_slv((i * 25173 + 77) mod 2 ** 16, 16);
         cell_v(8)  := to_slv(i, 12)(0);
         cell_v(20) := to_slv(i, 12)(1);
         put(i, cell_v);
      end loop;
      put(20 * 80 + 5, X"17F2A141");
      scene_done <= 3;
      wait;
   end process p_write;

   p_check : process
      file     ppm     : text;
      variable l       : line;
      variable errors  : natural := 0;
      variable frame_v : std_logic;

      -- Checks the first n_lines lines of the frame that starts now, with
      -- the display offset disp and, when cursor is true, the cursor at (cx,
      -- cy), and the strip and the page shown when strip_on and page_on are
      -- true, the strip at the top when top_on is true, and the font RAM
      -- selected when ram_on is true, or the chunky
      -- mode when chunk_on is true, or the bitmap mode when bmp_on is true,
      -- or the high-resolution mode when hires_on is true, with the sprites in front when spr_on is true. With all the visible lines it also checks the vertical sync
      -- pulse after them, and returns at its end. The picture goes to the
      -- PPM file when ppm_out is true.
      procedure check_frame(n_lines  : natural;
                            disp     : natural;
                            cursor   : boolean;
                            cx, cy   : natural;
                            strip_on : boolean;
                            page_on  : boolean;
                            top_on   : boolean;
                            ram_on   : boolean;
                            chunk_on : boolean;
                            bmp_on   : boolean;
                            ppm_out  : boolean;
                            spr_on   : boolean := false;
                            attrs_on : boolean := false;
                            off      : boolean := false;
                            hires_on : boolean := false) is
         variable x, y   : natural;
         variable rgb    : std_logic_vector(23 downto 0);
         variable want_v : std_logic_vector(23 downto 0);
         variable hs_len : natural;
         variable vs_len : natural;
      begin
         y := 0;
         loop
            -- One line: the visible pixels, then the blanking
            x := 0;
            wait until rising_edge(vga_clk) and de = '1';
            while de = '1' loop
               rgb    := red & green & blue;
               want_v := expected(model, ovl_model, fnt_model, pal_model, pos_model, ctl_model,
                                  spal_model, bm_model, spr_on, ram_on, x, y, disp,
                                  cursor, cx, cy, strip_on, page_on, top_on, chunk_on, bmp_on,
                                  attrs_on, off, hires_on);
               if y < n_lines and rgb /= want_v then
                  errors := errors + 1;
                  if errors <= 10 then
                     report "Pixel (" & integer'image(x) & ", " & integer'image(y) & ") is " &
                            to_hstring(rgb) & ", not " & to_hstring(want_v)
                        severity error;
                  end if;
               end if;
               if ppm_out then
                  write(l, integer'image(to_integer(red)) & " " & integer'image(to_integer(green)) &
                           " " & integer'image(to_integer(blue)));
                  writeline(ppm, l);
               end if;
               x := x + 1;
               wait until rising_edge(vga_clk);
            end loop;
            assert x = C_MODE.h_visible
               report "Line " & integer'image(y) & " has " & integer'image(x) & " visible pixels"
               severity failure;
            -- The horizontal sync pulse after the line
            wait until rising_edge(vga_clk) and hs = C_MODE.sync_active;
            hs_len := 0;
            while hs = C_MODE.sync_active loop
               hs_len := hs_len + 1;
               wait until rising_edge(vga_clk);
            end loop;
            assert hs_len = C_MODE.h_sync
               report "The horizontal sync pulse is " & integer'image(hs_len) & " pixels"
               severity failure;
            y := y + 1;
            exit when y = n_lines;
         end loop;

         -- The vertical sync pulse, in lines, after the visible lines
         if n_lines = C_MODE.v_visible then
            wait until rising_edge(vga_clk) and vs = C_MODE.sync_active;
            vs_len := 0;
            while vs = C_MODE.sync_active loop
               if hs = C_MODE.sync_active then
                  vs_len := vs_len + 1;
               end if;
               wait until rising_edge(vga_clk);
            end loop;
            assert vs_len = C_MODE.v_sync * C_MODE.h_sync
               report "The vertical sync pulse is " & integer'image(vs_len) & " horizontal sync pixels"
               severity failure;
         end if;

         assert errors = 0
            report integer'image(errors) & " pixels are wrong"
            severity failure;
         report integer'image(n_lines) & " lines of 1280 pixels checked";
      end procedure check_frame;

   begin
      wait until written;
      -- The strip, and the font RAM selected, cross to the VGA clock long
      -- before the first row.
      strip   <= '1';
      fnt_ram <= '1';
      ctl_we  <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';

      if G_PPM_FILE /= "" then
         file_open(ppm, G_PPM_FILE, write_mode);
         write(l, string'("P3 1280 1024 255"));
         writeline(ppm, l);
      end if;
      frame_v := frame;
      check_frame(C_MODE.v_visible, 0, false, 0, 0, true, false, false, true, false, false,
                  G_PPM_FILE /= "");
      if G_PPM_FILE /= "" then
         file_close(ppm);
      end if;
      assert frame /= frame_v
         report "frame_o did not toggle at the vertical blank"
         severity failure;

      -- The registers: scrolled one row, with the cursor shown on row 30,
      -- the ROM selected, and the strip hidden, so that rows 28 to 31 are
      -- the program's. They cross to the VGA clock in a few cycles,
      -- well within the back porch of 38 lines, so the next frame shows
      -- them.
      wait until rising_edge(clk);
      offs     <= to_slv(80, C_SCR_BITS);
      cur_x    <= to_slv(5, 7);
      cur_y    <= to_slv(30, 5);
      cur_mode <= "001";
      fnt_ram  <= '0';
      ctl_we   <= '1';
      strip    <= '0';
      wait until rising_edge(clk);
      ctl_we <= '0';
      frame_v := frame;
      check_frame(C_MODE.v_visible, 80, true, 5, 30, false, false, false, false, false, false, false);
      assert frame /= frame_v
         report "frame_o did not toggle at the second vertical blank"
         severity failure;

      -- The page and the strip at the top, in the ROM while the font RAM
      -- is selected: the strip in rows 0 to 3, and the page's first row in
      -- row 4, from line 0.
      wait until rising_edge(clk);
      strip   <= '1';
      page    <= '1';
      top     <= '1';
      fnt_ram <= '1';
      ctl_we  <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(5 * 32, 80, true, 5, 30, true, true, true, true, false, false, false);

      -- The chunky mode, with the cursor still on, which it hides, and the
      -- strip at the top over the pixels. The third frame was checked only
      -- to its sixth row, so the registers wait for its end first.
      wait until rising_edge(vga_clk) and vs = C_MODE.sync_active;
      wait until rising_edge(clk);
      page   <= '0';
      offs   <= to_slv(20000, C_SCR_BITS);
      mode   <= "00001";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, true, false, true, true, true, false, false);

      -- The bitmap mode, likewise, the frame after
      wait until rising_edge(clk);
      mode   <= "00010";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, true, false, true, true, false, true, false);

      -- The sprites over the bitmap, under the strip at the top, the frame
      -- after
      wait until rising_edge(clk);
      mode   <= "00110";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      frame_v := frame;
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, true, false, true, true, false, true, false,
                  true);
      assert frame /= frame_v
         report "frame_o did not toggle at the sixth vertical blank"
         severity failure;

      -- The sprites moved right after that toggle, as by a program that
      -- waits for the frame counter, and the strip hidden, which covered
      -- row 0 of the grid: the first 32 lines of the next frame show the
      -- sprites where they now are, from the first line on.
      wait until rising_edge(clk);
      strip  <= '0';
      ctl_we <= '1';
      move   <= true;
      wait until rising_edge(clk);
      ctl_we <= '0';
      wait until moved;
      check_frame(32, 20000, true, 5, 30, false, false, true, true, false, true, false, true);

      -- The bits of the sprites' control words, 128 magnified sprites on
      -- the first rows of the grid, over the bitmap. Their words are
      -- written in the rest of the seventh frame.
      scene_req <= 1;
      wait until scene_done = 1;
      if vs /= C_MODE.sync_active then
         wait until vs = C_MODE.sync_active;
      end if;
      check_frame(130, 20000, true, 5, 30, false, false, true, true, false, true, false, true);

      -- Each combination of the bits, and the edges, over the chunky mode
      scene_req <= 2;
      wait until scene_done = 2;
      if vs /= C_MODE.sync_active then
         wait until vs = C_MODE.sync_active;
      end if;
      wait until rising_edge(clk);
      offs   <= (others => '0');
      mode   <= "00101";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 0, true, 5, 30, false, false, true, true, true, false, false, true);

      -- And over the high-resolution mode, which ignores the display offset
      wait until rising_edge(clk);
      offs   <= to_slv(20000, C_SCR_BITS);
      mode   <= "00111";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, false, false, true, true, false, false, false,
                  true, hires_on => true);

      -- And over the text, with the cursor over sprite 40
      wait until rising_edge(clk);
      offs   <= (others => '0');
      mode   <= "00100";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 0, true, 5, 30, false, false, true, true, false, false, false, true);

      -- The attributes of the text, with a steady cursor on a blinking cell
      -- and the overlay's strip, which has no attributes, in the off half
      -- of the blink, which is the first 15 frames
      scene_req <= 3;
      wait until scene_done = 3;
      wait until rising_edge(clk);
      mode   <= "01100";
      cur_y  <= to_slv(20, 5);
      strip  <= '1';
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      assert frames < 14
         report "The off half of the blink is over"
         severity failure;
      check_frame(C_MODE.v_visible, 0, true, 5, 20, true, false, true, true, false, false, false, true,
                  true, true);

      -- And in the on half, the frames 16 to 31
      while frames < 16 loop
         wait until frame'event;
      end loop;
      check_frame(C_MODE.v_visible, 0, true, 5, 20, true, false, true, true, false, false, false, true,
                  true, false);

      running <= false;
      wait;
   end process p_check;

end architecture simulation;
