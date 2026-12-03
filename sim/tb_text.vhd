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
-- toggles once in each frame. It stops there, for each frame takes about
-- half a minute to simulate.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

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

   type t_scr is array (0 to 2 ** C_SCR_BITS - 1) of std_logic_vector(31 downto 0);
   type t_ovl is array (0 to 4095) of std_logic_vector(31 downto 0);
   type t_pal is array (0 to 255) of std_logic_vector(23 downto 0);

   signal clk     : std_logic := '1';
   signal vga_clk : std_logic := '1';
   signal running : boolean   := true;

   signal scr_we   : std_logic := '0';
   signal scr_addr : std_logic_vector(C_SCR_BITS - 1 downto 0);
   signal scr_data : std_logic_vector(31 downto 0);
   signal model    : t_scr := (others => (others => '0'));
   signal written  : boolean := false;

   signal ctl_we   : std_logic := '0';
   signal cur_x    : std_logic_vector(6 downto 0) := (others => '0');
   signal cur_y    : std_logic_vector(4 downto 0) := (others => '0');
   signal cur_mode : std_logic_vector(2 downto 0) := (others => '0');
   signal offs     : std_logic_vector(C_SCR_BITS - 1 downto 0) := (others => '0');
   signal fnt_ram  : std_logic := '0';
   signal mode     : std_logic_vector(1 downto 0) := "00";

   signal fnt_we    : std_logic := '0';
   signal fnt_addr  : std_logic_vector(13 downto 0) := (others => '0');
   signal fnt_wdata : std_logic_vector(15 downto 0) := (others => '0');
   signal fnt_rdata : std_logic_vector(15 downto 0);
   signal fnt_model : t_font := (others => (others => '0'));

   signal pal_we    : std_logic := '0';
   signal pal_addr  : std_logic_vector(7 downto 0)  := (others => '0');
   signal pal_wdata : std_logic_vector(23 downto 0) := (others => '0');
   signal pal_rdata : std_logic_vector(23 downto 0);
   signal pal_model : t_pal := (others => (others => '0'));
   signal frame     : std_logic;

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
   -- the palette pal when bmp is true
   function expected(scr    : t_scr;
                     ovl    : t_ovl;
                     fnt    : t_font;
                     pal    : t_pal;
                     ram    : boolean;
                     x, y   : natural;
                     disp   : natural;
                     cursor : boolean;
                     cx, cy : natural;
                     shown  : boolean;
                     paged  : boolean;
                     at_top : boolean;
                     chunk  : boolean;
                     bmp    : boolean) return std_logic_vector is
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
      if over then
         word := ovl(orow * 80 + col);
      elsif chunk then
         -- A pixel of 8x8, the background of its word, and no cursor
         word := scr((disp + (y - C_Y0) / 8 * 160 + (x - C_X0) / 8) mod 2 ** C_SCR_BITS);
         c    := word(31 downto 20);
         return c(11 downto 8) & c(11 downto 8) & c(7 downto 4) & c(7 downto 4) &
                c(3 downto 0) & c(3 downto 0);
      elsif bmp then
         -- A pixel of 4x4, four to a word, the leftmost in bits 7..0, the
         -- color of the palette at its byte
         word := scr((disp + (y - C_Y0) / 4 * 80 + (x - C_X0) / 16) mod 2 ** C_SCR_BITS);
         b    := ((x - C_X0) / 4) mod 4;
         return pal(to_integer(word(8 * b + 7 downto 8 * b)));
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
      if cursor and row = cy and col = cx and not over then
         c  := fg;
         fg := bg;
         bg := c;
      end if;
      if glyph(15 - (x - C_X0) mod 16) = '1' then
         c := fg;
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
         G_BITMAP        => true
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
         pal_we_i    => pal_we,
         pal_addr_i  => pal_addr,
         pal_wdata_i => pal_wdata,
         pal_rdata_o => pal_rdata,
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

   p_write : process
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

      -- A color of the palette, of which the bus's port keeps 24 bits
      procedure put_pal(addr : natural; data : std_logic_vector(31 downto 0)) is
      begin
         pal_we    <= '1';
         pal_addr  <= to_slv(addr, 8);
         pal_wdata <= data(23 downto 0);
         pal_model(addr) <= data(23 downto 0);
         wait until rising_edge(clk);
         pal_we <= '0';
      end procedure put_pal;

      procedure check_pal(addr : natural; data : std_logic_vector(23 downto 0)) is
      begin
         pal_addr <= to_slv(addr, 8);
         wait until rising_edge(clk);
         wait until rising_edge(clk);
         assert pal_rdata = data
            report "The palette's word " & to_hstring(to_slv(addr, 8)) & " is " &
                   to_hstring(pal_rdata) & ", not " & to_hstring(data)
            severity failure;
      end procedure check_pal;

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
      check_pal(16#41#, pal_model(16#41#));
      check_pal(255, pal_model(255));
      written <= true;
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
      -- mode when chunk_on is true, or the bitmap mode when bmp_on is true. With all the visible lines it also checks the vertical sync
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
                            ppm_out  : boolean) is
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
               want_v := expected(model, ovl_model, fnt_model, pal_model, ram_on, x, y, disp,
                                  cursor, cx, cy, strip_on, page_on, top_on, chunk_on, bmp_on);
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
      mode   <= "01";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, true, false, true, true, true, false, false);

      -- The bitmap mode, likewise, the frame after
      wait until rising_edge(clk);
      mode   <= "10";
      ctl_we <= '1';
      wait until rising_edge(clk);
      ctl_we <= '0';
      check_frame(C_MODE.v_visible, 20000, true, 5, 30, true, false, true, true, false, true, false);

      running <= false;
      wait;
   end process p_check;

end architecture simulation;
