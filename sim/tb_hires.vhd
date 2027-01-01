-- Tests the palettes of the rows of the high-resolution mode (nice_cpu's
-- DEVICES.md §1.13, issue #280) in the display, src/video/text.vhd.
--
-- THEORY OF OPERATION
-- tb_text checks the mode itself, and each of its frames takes minutes. This
-- testbench checks one frame, every pixel of it. p_test writes a picture of
-- random pixels, a quarter of them 0, a palette of random colors, and a
-- table of random palettes for the 512 rows, of which it reads some back.
-- It also shows sprites of one color over the whole width of the picture,
-- in every second band of 127 rows behind the foreground.
--
-- The VGA clock starts then, with bit 10 of the mode word set. The mode
-- word changes in the horizontal blank after some lines, which shows in the
-- next line, so one frame has the cases, but for its first 16 pixels, in
-- which the first mode word still crosses to the VGA clock:
--   lines 0 to 19      the high-resolution mode with the palettes of the rows
--   lines 20 to 119    the bitmap mode with the bit, which does nothing
--   lines 120 to 239   the high-resolution mode without the bit, which shows
--                      the palette 0 whatever the table holds
--   lines 240 to 1023  the mode with the bit again
-- A pixel of value 0 is no foreground in any palette, so a sprite behind
-- shows there, also where the palette of the row is not 0.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;
   use ieee.math_real.all;

library work;
   use work.video_pkg.all;

entity tb_hires is
end entity tb_hires;

architecture simulation of tb_hires is

   constant C_MODE : t_video_mode := C_VIDEO_1280X1024;

   type t_words is array (natural range <>) of std_logic_vector(31 downto 0);

   signal clk     : std_logic := '1';
   signal vga_clk : std_logic := '1';
   signal running : boolean   := true;
   signal written : boolean   := false;

   signal scr_we    : std_logic := '0';
   signal scr_addr  : std_logic_vector(14 downto 0) := (others => '0');
   signal vid_we    : std_logic := '0';
   signal vid_addr  : std_logic_vector(15 downto 0) := (others => '0');
   signal wdata     : std_logic_vector(31 downto 0) := (others => '0');
   signal vid_rdata : std_logic_vector(31 downto 0);
   signal ctl_we    : std_logic := '0';
   signal mode      : std_logic_vector(4 downto 0) := "00000";

   signal de    : std_logic;
   signal red   : std_logic_vector(7 downto 0);
   signal green : std_logic_vector(7 downto 0);
   signal blue  : std_logic_vector(7 downto 0);

begin

   clk     <= not clk after 5 ns when running else
              '1';
   vga_clk <= not vga_clk after 4.63 ns when running and written else
              '1';

   i_text : entity work.text
      generic map (
         G_MODE          => C_MODE,
         G_SCR_ADDR_BITS => 15,
         G_BITMAP        => true,
         G_SPRITES       => true,
         G_HIRES         => true
      )
      port map (
         clk_i       => clk,
         scr_we_i    => scr_we,
         scr_addr_i  => scr_addr,
         scr_data_i  => wdata,
         ctl_we_i    => ctl_we,
         cur_x_i     => (others => '0'),
         cur_y_i     => (others => '0'),
         cur_mode_i  => (others => '0'),
         offs_i      => (others => '0'),
         fnt_ram_i   => '0',
         mode_i      => mode,
         fnt_we_i    => '0',
         fnt_addr_i  => (others => '0'),
         fnt_wdata_i => (others => '0'),
         fnt_rdata_o => open,
         vid_we_i    => vid_we,
         vid_addr_i  => vid_addr,
         vid_wdata_i => wdata,
         vid_rdata_o => vid_rdata,
         ovl_we_i    => '0',
         ovl_addr_i  => (others => '0'),
         ovl_data_i  => (others => '0'),
         strip_i     => '0',
         page_i      => '0',
         top_i       => '0',
         vga_clk_i   => vga_clk,
         frame_o     => open,
         vga_hs_o    => open,
         vga_vs_o    => open,
         vga_de_o    => de,
         vga_red_o   => red,
         vga_green_o => green,
         vga_blue_o  => blue
      ); -- i_text

   p_test : process
      variable seed1  : positive := 280;
      variable seed2  : positive := 266;
      variable m_scr  : t_words(0 to 40959) := (others => (others => '0'));
      variable m_pal  : t_words(0 to 255)   := (others => (others => '0'));
      variable m_rowp : t_words(0 to 511)   := (others => (others => '0'));
      variable word_v : std_logic_vector(31 downto 0);
      variable want_v : std_logic_vector(23 downto 0);
      variable v_v    : natural;
      variable p_v    : natural;
      variable band_v : natural;
      variable spr_v  : natural := 0;
      variable high_v : natural := 0;

      impure function rnd(n : positive) return natural is
         variable r_v : real;
      begin
         uniform(seed1, seed2, r_v);
         return integer(floor(r_v * real(n)));
      end function rnd;

      impure function rnd_word return std_logic_vector is
      begin
         return std_logic_vector(to_unsigned(rnd(65536), 16)) &
                std_logic_vector(to_unsigned(rnd(65536), 16));
      end function rnd_word;

      procedure put_vid(a : natural; data : std_logic_vector(31 downto 0)) is
      begin
         vid_we   <= '1';
         vid_addr <= std_logic_vector(to_unsigned(a, 16));
         wdata    <= data;
         wait until rising_edge(clk);
         vid_we <= '0';
      end procedure put_vid;

      procedure set_mode(value : std_logic_vector(4 downto 0)) is
      begin
         wait until rising_edge(clk);
         mode   <= value;
         ctl_we <= '1';
         wait until rising_edge(clk);
         ctl_we <= '0';
      end procedure set_mode;

   begin
      wait until rising_edge(clk);
      for i in 0 to 40959 loop
         word_v := rnd_word;
         for k in 0 to 7 loop
            if rnd(4) = 0 then
               word_v(4 * k + 3 downto 4 * k) := X"0";
            end if;
         end loop;
         m_scr(i) := word_v;
         if i < 32768 then
            scr_we   <= '1';
            scr_addr <= std_logic_vector(to_unsigned(i, 15));
            wdata    <= word_v;
            wait until rising_edge(clk);
            scr_we <= '0';
         else
            put_vid(i, word_v);   -- at 0xFFFF8000, bit 15 of the offset
         end if;
      end loop;
      for i in 0 to 255 loop
         m_pal(i) := rnd_word;
         put_vid(16#2000# + i, m_pal(i));
      end loop;
      -- The table: random above the 4 bits that it keeps, and each palette
      -- in the first rows
      for i in 0 to 511 loop
         m_rowp(i) := rnd_word;
         if i < 16 then
            m_rowp(i)(3 downto 0) := std_logic_vector(to_unsigned(15 - i, 4));
         end if;
         put_vid(16#3000# + i, m_rowp(i));
      end loop;
      for i in 0 to 511 loop
         vid_addr <= std_logic_vector(to_unsigned(16#3000# + i, 16));
         wait until rising_edge(clk);
         wait until rising_edge(clk);
         assert vid_rdata = X"0000000" & m_rowp(i)(3 downto 0)
            report "The palette of row " & integer'image(i) & " reads " & to_hstring(vid_rdata)
            severity failure;
      end loop;
      -- Sprites of 127x127, of the color 1 of palette n, in 5 columns of 4
      -- rows at a distance of 128, every second row of them behind. They
      -- start at row 1, as the blank before the frame would draw row 0.
      for i in 0 to 127 loop
         put_vid(16#4000# + i, X"11111111");
      end loop;
      for n in 0 to 19 loop
         put_vid(2 * n, std_logic_vector(to_unsigned((n / 5) * 128 + 1, 16)) &
                        std_logic_vector(to_unsigned((n mod 5) * 128, 16)));
         if (n / 5) mod 2 = 0 then
            put_vid(2 * n + 1, X"8FFFD000");
         elsif n mod 5 < 2 then
            put_vid(2 * n + 1, X"8FFFC000");
         end if;
         put_vid(16#1000# + 16 * n + 1, std_logic_vector(to_unsigned(16#A50000# + n, 32)));
      end loop;
      set_mode("10111");
      for i in 1 to 20 loop
         wait until rising_edge(clk);
      end loop;
      written <= true;

      for y in 0 to C_MODE.v_visible - 1 loop
         wait until rising_edge(vga_clk) and de = '1';
         for x in 0 to C_MODE.h_visible - 1 loop
            -- The pixel, its value and the palette of its row
            p_v := 0;
            if mode(1 downto 0) = "10" then
               word_v := m_scr(y / 4 * 80 + x / 16);
               v_v    := to_integer(shift_right(unsigned(word_v), 8 * (x / 4 mod 4)) and X"000000FF");
            else
               word_v := m_scr(y / 2 * 80 + x / 16);
               v_v    := to_integer(shift_right(unsigned(word_v), 4 * (x / 2 mod 8)) and X"0000000F");
               if mode(4) = '1' then
                  p_v := to_integer(unsigned(m_rowp(y / 2)(3 downto 0)));
               end if;
            end if;
            want_v := m_pal(16 * p_v + v_v)(23 downto 0);
            -- The sprite there, in front, or behind where the value is 0
            band_v := y / 256;
            if (x / 2) mod 128 < 127 and (y / 2) mod 128 > 0 and
               ((band_v mod 2 = 0 and v_v = 0) or (band_v mod 2 = 1 and x / 256 < 2)) then
               want_v := std_logic_vector(to_unsigned(16#A50000# + band_v * 5 + x / 256, 24));
               if p_v /= 0 then
                  spr_v := spr_v + 1;
               end if;
            elsif p_v /= 0 then
               high_v := high_v + 1;
            end if;
            -- The first mode word comes with the first cycles of the clock
            assert de = '1' and (red & green & blue = want_v or (y = 0 and x < 16))
               report "Pixel (" & integer'image(x) & ", " & integer'image(y) & ") is " &
                      to_hstring(red & green & blue) & ", not " & to_hstring(want_v)
               severity failure;
            wait until rising_edge(vga_clk);
         end loop;
         case y is
            when 19 =>
               set_mode("10110");
            when 119 =>
               set_mode("00111");
            when 239 =>
               set_mode("10111");
            when others =>
               null;
         end case;
      end loop;

      assert spr_v > 0 and high_v > 0
         report "No pixel had a palette of its row"
         severity failure;
      report "PASS tb_hires: " & integer'image(high_v) & " pixels of the picture and " &
             integer'image(spr_v) & " of a sprite in rows of another palette";
      running <= false;
      wait;
   end process p_test;

end architecture simulation;
