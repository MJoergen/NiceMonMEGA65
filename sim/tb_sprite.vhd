-- Tests the sprites (src/video/sprite.vhd) with their memories
-- (src/video/vid_mem.vhd), a row of the grid at a time, against the rules
-- of nice_cpu's DEVICES.md §13: every width and height (issue #281).
--
-- THEORY OF OPERATION
-- tb_text checks the sprites in whole frames of the display, which take
-- over a minute each. This testbench makes the pixel coordinates itself, so
-- it goes to any row of the grid: two lines for the drawing of the row, and
-- the two lines that show it, in which the drawing makes the next row. It
-- compares hit_o, behind_o, and color_o in every pixel with a model, which
-- divides as §13.2 does, where the sprite has a table of reciprocals.
--
-- The scenes, with pixels of random values, a fifth of them transparent:
--   1: every width from 1 to 127, with 4 and 8 bits a pixel, with and
--      without mirror x, and every second one with magnify x, which a width
--      ignores, side by side on two rows
--   2: every height from 1 to 127, likewise with mirror y and magnify y,
--      in sprites 5 columns wide side by side, and each of their rows
--   3: the longest row that §13.2 allows, 2048 columns of 17 sprites with a
--      width and 111 without one, magnified in x, all of 8 bits a pixel and
--      with a height, and the clocks that its drawing takes; and 128
--      sprites without a width, magnified in x and with a height
--   4: random sprites, with any fields, bits, and places, also past the
--      edges of the grid, and with widths that sum to at most 2048
-- G_PART = 1 runs the scenes 1 and 3, 2 the scene 2, and 3 the scene 4, so
-- that they can run side by side, and 0 runs all of them.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;
   use ieee.math_real.all;

library work;
   use work.video_pkg.all;

entity tb_sprite is
   generic (
      G_PART   : natural := 0;    -- 0: all of the scenes, 1 to 3: a part
      G_SCENES : natural := 120   -- of the random sprites
   );
end entity tb_sprite;

architecture simulation of tb_sprite is

   constant C_MODE  : t_video_mode := C_VIDEO_1280X1024;
   constant C_LINE  : natural      := h_total(C_MODE);
   constant C_LINES : natural      := v_total(C_MODE);

   type t_words is array (natural range <>) of std_logic_vector(31 downto 0);

   signal clk     : std_logic := '1';
   signal running : boolean   := true;

   signal pix_x : std_logic_vector(10 downto 0) := std_logic_vector(to_unsigned(1, 11));
   signal pix_y : std_logic_vector(10 downto 0) := std_logic_vector(to_unsigned(1030, 11));

   signal we    : std_logic := '0';
   signal addr  : std_logic_vector(15 downto 0) := (others => '0');
   signal wdata : std_logic_vector(31 downto 0) := (others => '0');
   signal rdata : std_logic_vector(31 downto 0);

   signal spr_addr  : std_logic_vector(6 downto 0);
   signal pos       : std_logic_vector(31 downto 0);
   signal ctl       : std_logic_vector(27 downto 0);
   signal spal_addr : std_logic_vector(10 downto 0);
   signal spal      : std_logic_vector(23 downto 0);
   signal bm_addr   : std_logic_vector(13 downto 0);
   signal bm        : std_logic_vector(31 downto 0);
   signal bpal_addr : std_logic_vector(7 downto 0);
   signal bpal      : std_logic_vector(23 downto 0);

   signal hit    : std_logic;
   signal behind : std_logic;
   signal color  : std_logic_vector(23 downto 0);

begin

   clk <= not clk after 5 ns when running else
          '1';

   i_vid_mem : entity work.vid_mem
      generic map (
         G_SPRITES => true
      )
      port map (
         clk_i       => clk,
         we_i        => we,
         addr_i      => addr,
         wdata_i     => wdata,
         rdata_o     => rdata,
         vga_clk_i   => clk,
         pal_addr_i  => X"00",
         pal_o       => open,
         spr_addr_i  => spr_addr,
         pos_o       => pos,
         ctl_o       => ctl,
         spal_addr_i => spal_addr,
         spal_o      => spal,
         bm_addr_i   => bm_addr,
         bm_o        => bm,
         bpal_addr_i => bpal_addr,
         bpal_o      => bpal,
         hi_addr_i   => (others => '0'),
         hi_o        => open,
         rowp_addr_i => (others => '0'),
         rowp_o      => open
      ); -- i_vid_mem

   i_sprite : entity work.sprite
      generic map (
         G_MODE => C_MODE
      )
      port map (
         vga_clk_i   => clk,
         pix_x_i     => pix_x,
         pix_y_i     => pix_y,
         spr_addr_o  => spr_addr,
         pos_i       => pos,
         ctl_i       => ctl,
         spal_addr_o => spal_addr,
         spal_i      => spal,
         bm_addr_o   => bm_addr,
         bm_i        => bm,
         bpal_addr_o => bpal_addr,
         bpal_i      => bpal,
         hit_o       => hit,
         behind_o    => behind,
         color_o     => color
      ); -- i_sprite

   p_test : process

      -- A pixel of a row: whether a sprite has it, its bit behind, and its
      -- color
      type t_shown is record
         hit    : std_logic;
         behind : std_logic;
         color  : std_logic_vector(23 downto 0);
      end record t_shown;

      type t_row is array (0 to 639) of t_shown;

      variable m_spr  : t_words(0 to 255)   := (others => (others => '0'));
      variable m_spal : t_words(0 to 2047)  := (others => (others => '0'));
      variable m_pal  : t_words(0 to 255)   := (others => (others => '0'));
      variable m_bm   : t_words(0 to 16383) := (others => (others => '0'));

      variable seed1    : positive := 281;
      variable seed2    : positive := 267;
      variable n_pixels : natural  := 0;
      variable n_hits   : natural  := 0;
      variable clocks   : natural  := 0;
      variable x_v      : integer;
      variable n_v      : natural;
      variable w_v      : natural;
      variable left_v   : natural;
      variable ctl_v    : std_logic_vector(31 downto 0);

      -- A number from low to high
      impure function rnd(low, high : integer) return integer is
         variable r_v : real;
      begin
         uniform(seed1, seed2, r_v);
         return low + integer(floor(r_v * real(high - low + 1)));
      end function rnd;

      impure function rnd_bits(n : natural) return std_logic_vector is
         variable res_v : std_logic_vector(n - 1 downto 0);
      begin
         for i in res_v'range loop
            res_v(i) := '1' when rnd(0, 1) = 1 else
                        '0';
         end loop;
         return res_v;
      end function rnd_bits;

      procedure put(a : natural; data : std_logic_vector(31 downto 0)) is
      begin
         we    <= '1';
         addr  <= std_logic_vector(to_unsigned(a, 16));
         wdata <= data;
         wait until rising_edge(clk);
         we <= '0';
      end procedure put;

      -- Sprite n at (x, y) with the width w, the height h, the bits 13..8
      -- of its control word, and a random bitmap
      procedure put_sprite(n : natural; x, y : integer; w, h : natural;
                           bits : std_logic_vector(5 downto 0)) is
      begin
         m_spr(2 * n)     := std_logic_vector(to_signed(y, 16)) & std_logic_vector(to_signed(x, 16));
         m_spr(2 * n + 1) := "1000" & std_logic_vector(to_unsigned(h, 7)) &
                             std_logic_vector(to_unsigned(w, 7)) & bits & '0' & rnd_bits(7);
         put(2 * n, m_spr(2 * n));
         put(2 * n + 1, m_spr(2 * n + 1));
      end procedure put_sprite;

      procedure hide_all is
      begin
         for n in 0 to 127 loop
            m_spr(2 * n + 1) := (others => '0');
            put(2 * n + 1, m_spr(2 * n + 1));
         end loop;
      end procedure hide_all;

      -- The image's column or row that the column or row k of a sprite
      -- shows, with the field f, a width or a height, or 0; -1 outside of it
      function image_at(k : integer; f : natural; magnify, mirror : std_logic) return integer is
         variable k_v : integer := k;
      begin
         if f /= 0 then
            if k < 0 or k >= f then
               return -1;
            end if;
            if mirror = '1' then
               k_v := f - 1 - k;
            end if;
            return 32 * k_v / f;
         end if;
         if magnify = '1' and k >= 0 then
            k_v := k / 2;
         end if;
         if k_v < 0 or k_v > 31 then
            return -1;
         end if;
         if mirror = '1' then
            return 31 - k_v;
         end if;
         return k_v;
      end function image_at;

      -- The row g of the grid, by the rules
      impure function model(g : natural) return t_row is
         variable res_v  : t_row := (others => ('0', '0', (others => '0')));
         variable c_v    : std_logic_vector(31 downto 0);
         variable x0_v   : integer;
         variable r_v    : integer;
         variable i_v    : integer;
         variable word_v : std_logic_vector(31 downto 0);
         variable idx_v  : natural;
      begin
         for n in 127 downto 0 loop
            c_v := m_spr(2 * n + 1);
            r_v := image_at(g - to_integer(signed(m_spr(2 * n)(31 downto 16))),
                            to_integer(unsigned(c_v(27 downto 21))), c_v(11), c_v(9));
            if c_v(31) = '1' and r_v >= 0 then
               x0_v := to_integer(signed(m_spr(2 * n)(15 downto 0)));
               for k in 0 to 126 loop
                  i_v := image_at(k, to_integer(unsigned(c_v(20 downto 14))), c_v(10), c_v(8));
                  if i_v >= 0 and x0_v + k >= 0 and x0_v + k < 640 then
                     if c_v(13) = '1' then
                        word_v := m_bm(to_integer(unsigned(c_v(6 downto 1))) * 256 + 8 * r_v + i_v / 4);
                        idx_v  := to_integer(unsigned(word_v(8 * (i_v mod 4) + 7 downto 8 * (i_v mod 4))));
                     else
                        word_v := m_bm(to_integer(unsigned(c_v(6 downto 0))) * 128 + 4 * r_v + i_v / 8);
                        idx_v  := to_integer(unsigned(word_v(31 - 4 * (i_v mod 8) downto 28 - 4 * (i_v mod 8))));
                     end if;
                     if idx_v /= 0 then
                        res_v(x0_v + k).hit    := '1';
                        res_v(x0_v + k).behind := c_v(12);
                        if c_v(13) = '1' then
                           res_v(x0_v + k).color := m_pal(idx_v)(23 downto 0);
                        else
                           res_v(x0_v + k).color := m_spal(16 * n + idx_v)(23 downto 0);
                        end if;
                     end if;
                  end if;
               end loop;
            end if;
         end loop;
         return res_v;
      end function model;

      -- A line of the display, in which the row g of the grid is checked
      -- when it is not negative. clocks is when the drawing, started in the
      -- first line of a row, comes to sprite 0.
      procedure line(y : natural; g : integer) is
         variable want_v : t_row;
         variable at_v   : integer;
         variable num_v  : std_logic_vector(6 downto 0);
      begin
         if g >= 0 then
            want_v := model(g);
         end if;
         for x in 0 to C_LINE - 1 loop
            pix_x <= std_logic_vector(to_unsigned(x, 11));
            pix_y <= std_logic_vector(to_unsigned(y, 11));
            num_v := spr_addr;
            wait until rising_edge(clk);
            if spr_addr = "0000000" and num_v /= spr_addr then
               clocks := (y mod 2) * C_LINE + x;
            end if;
            -- Stage 3 has the pixel of 3 clocks ago
            at_v := x - 3;
            if g >= 0 and at_v >= 0 and at_v < 1280 then
               n_pixels := n_pixels + 1;
               if want_v(at_v / 2).hit = '1' then
                  n_hits := n_hits + 1;
               end if;
               assert hit = want_v(at_v / 2).hit and
                      (hit = '0' or (behind = want_v(at_v / 2).behind and color = want_v(at_v / 2).color))
                  report "Row " & integer'image(g) & ", column " & integer'image(at_v / 2) & ": hit " &
                         std_logic'image(hit) & ", color " & to_hstring(color) & ", not hit " &
                         std_logic'image(want_v(at_v / 2).hit) & ", color " &
                         to_hstring(want_v(at_v / 2).color)
                  severity failure;
            end if;
         end loop;
      end procedure line;

      -- Checks n rows of the grid from row g
      procedure check_rows(g, n : natural) is
      begin
         -- The two lines that draw row g: those before its own, or for
         -- row 0 the last two of the vertical blank
         line((2 * g + C_LINES - 2) mod C_LINES, -1);
         line((2 * g + C_LINES - 1) mod C_LINES, -1);
         for i in g to g + n - 1 loop
            line(2 * i, i);
            line(2 * i + 1, i);
         end loop;
      end procedure check_rows;

   begin
      wait until rising_edge(clk);
      for i in 0 to 16383 loop
         -- A fifth of the pixels are 0, those of 4 bits and of 8
         for b in 0 to 3 loop
            if rnd(0, 4) /= 0 then
               m_bm(i)(8 * b + 7 downto 8 * b) := std_logic_vector(to_unsigned(rnd(1, 255), 8));
            end if;
         end loop;
         put(16#4000# + i, m_bm(i));
      end loop;
      for i in 0 to 2047 loop
         m_spal(i) := X"00" & rnd_bits(24);
         put(16#1000# + i, m_spal(i));
      end loop;
      for i in 0 to 255 loop
         m_pal(i) := X"00" & rnd_bits(24);
         put(16#2000# + i, m_pal(i));
      end loop;

      -- 1: every width, as many side by side as the grid has room for
      for kind in 0 to 3 loop
         exit when G_PART > 1;
         w_v := 1;
         while w_v <= 127 loop
            hide_all;
            x_v := 0;
            n_v := 0;
            while w_v <= 127 and x_v + w_v <= 640 and n_v < 128 loop
               ctl_v := std_logic_vector(to_unsigned(kind, 32));
               put_sprite(n_v, x_v, 20 - w_v mod 30, w_v, 0,
                          ctl_v(1) & "00" & std_logic(to_unsigned(w_v / 2, 7)(0)) & '0' & ctl_v(0));
               x_v := x_v + w_v;
               n_v := n_v + 1;
               w_v := w_v + 1;
            end loop;
            check_rows(20, 2);
         end loop;
      end loop;

      -- 2: every height
      for kind in 0 to 3 loop
         exit when G_PART /= 0 and G_PART /= 2;
         hide_all;
         for h in 1 to 127 loop
            ctl_v := std_logic_vector(to_unsigned(kind, 32));
            put_sprite(h, (h - 1) * 5, 3, 5, h,
                       ctl_v(1) & '0' & std_logic(to_unsigned(h / 2, 7)(0)) & '0' & ctl_v(0) & '0');
         end loop;
         check_rows(2, 130);
      end loop;

      -- 3: the longest rows
      for kind in 0 to 1 loop
         exit when G_PART > 1;
         for n in 0 to 127 loop
            if kind = 0 and n mod 7 = 6 and n / 7 < 17 then
               w_v := 125;
               if n / 7 = 16 then
                  w_v := 48;   -- 16 * 125 + 48 = 2048
               end if;
               put_sprite(n, rnd(-40, 560), 100, w_v, 90, "10000" & std_logic(to_unsigned(n, 7)(0)));
            else
               put_sprite(n, rnd(-40, 600), 100, 0, 90, "1001" & rnd_bits(2));
            end if;
         end loop;
         check_rows(101, 3);
         -- Sprite 0 takes 20 clocks more, and the writes 2
         report "The drawing of a row takes " & integer'image(clocks + 20) & " of " &
                integer'image(2 * C_LINE) & " clocks";
         assert clocks + 20 + 2 < 2 * C_LINE
            report "The drawing of a row is not done in two lines"
            severity failure;
      end loop;

      -- 4: random sprites
      for scene in 1 to G_SCENES loop
         exit when G_PART /= 0 and G_PART /= 3;
         left_v := 2048;
         for n in 0 to 127 loop
            w_v := rnd(0, 127);
            if rnd(0, 2) = 0 or w_v > left_v then
               w_v := 0;
            end if;
            left_v := left_v - w_v;
            n_v    := rnd(0, 127);
            if rnd(0, 2) = 0 then
               n_v := 0;
            end if;
            put_sprite(n, rnd(-130, 645), rnd(-130, 515), w_v, n_v, rnd_bits(6));
            if rnd(0, 9) = 0 then
               m_spr(2 * n + 1)(31) := '0';
               put(2 * n + 1, m_spr(2 * n + 1));
            end if;
         end loop;
         case scene mod 4 is
            when 0 =>
               check_rows(0, 2);
            when 1 =>
               check_rows(510, 2);
            when others =>
               check_rows(rnd(1, 508), 3);
         end case;
      end loop;

      report "PASS tb_sprite: " & integer'image(n_pixels) & " pixels, " & integer'image(n_hits) &
             " of them of a sprite";
      running <= false;
      wait;
   end process p_test;

end architecture simulation;
