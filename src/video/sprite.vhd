-- The sprites of nice_cpu's doc/DEVICES.md §13 (issue #190): 128 images of
-- 32x32 pixels, which the display (text.vhd) draws over the screen in each
-- of its modes. It draws them a row at a time into line buffers, and gives
-- the color of the sprite in front at each pixel of the display, in the
-- VGA clock domain.
--
-- THEORY OF OPERATION
-- A pixel of a sprite is 2x2 pixels of the display, on a grid of 640x512
-- over the 1280x1024 of the text, so a row of the grid is two lines of the
-- display, 2 * 1688 clocks of the VGA clock at 1280x1024. The sprites'
-- memories are in vid_mem.vhd: the positions, the control words, the
-- palettes, and the bitmaps, each with a read port in the VGA clock
-- domain, which gives the word at its address a cycle later.
--
-- A control word, ctl_i as vid_mem.vhd keeps it, has the bits of §13.1
-- beside the bitmap's number: the sprite is shown, it has 8 bits a pixel
-- (issue #233), it is behind the foreground of the screen, and it is
-- magnified and mirrored in y and in x (issue #205). It also has a width
-- and a height, 7 bits each, in columns and rows of the grid, or 0 for a
-- sprite without one (issue #281). A sprite of 4 bits a
-- pixel has its bitmap, 4 words a row, and the colors of its own palette.
-- One of 8 bits a pixel has the two bitmaps from its number with bit 0
-- cleared, 8 words a row, the leftmost pixel of a word in its low byte,
-- and the colors of the bitmap mode's palette, of which vid_mem.vhd keeps
-- a copy for the sprites.
--
-- Two line buffers hold a row of the grid each: 640 entries of the bit
-- behind of the sprite in front, the bit of its kind, 1 for 8 bits a
-- pixel, and 11 bits: for 4 bits a pixel its number, 7 bits, and the index
-- of its color, 4 bits, and for 8 bits a pixel the pixel's value, in the
-- low 8. An entry is 0 where no sprite is. While the display shows the row of one, the drawing
-- fills the other with the next row. It starts at the first line of each
-- row of the grid, pix_y_i - C_Y0 even, with the next row, and two lines
-- before the grid's first line with row 0, the last two lines of the
-- vertical blank at 1280x1024. The entries of both are in four memories,
-- by the column modulo 4, so the drawing writes 4 columns a clock, one into
-- each.
--
-- Row 0 waits for the end of the blank for the programs. The frame
-- counter counts at the blank's start (text.vhd), 40 lines before the
-- drawing reads the first word of a sprite, some 0.6 ms. So a program
-- that changes its sprites right after a count has them all changed by
-- then, and the display shows no frame half changed (DEVICES.md §13.2).
--
-- The drawing first clears its buffer, 160 clocks, then walks the sprites
-- from 127 down to 0, so that a lower number, written later, ends in front.
-- For each it reads the position and the control word. A sprite that is
-- shown and has the row (0 <= row - y < 32, or < 64 magnified in y, or
-- less than its height) reads
-- the words of a row of its image, and writes its 32 columns, or 64
-- magnified in x, 4 a clock, where the value is not 0 and the column is on
-- the grid; the others take 2 clocks. The row of the image is row - y,
-- halved if the sprite is magnified in y, and taken from 31 if it is
-- mirrored in y. Mirrored in x, the words and the pixels in them are read
-- from the right. A word of 4 bits a pixel lasts 2 clocks, or 4 magnified
-- in x, and one of 8 bits a pixel a clock, or 2 magnified. The memory
-- gives a word 2 clocks after its address is set, so for a word a clock
-- the address of the second word is set in S_BITMAP. A register holds the
-- 4 pixels before they are turned to their memories, so the writes come 2
-- clocks after the state S_PIXELS.
--
-- A sprite of width W shows in its column k the column 32k / W of the
-- image, rounded down, and one of height H likewise in its row. Without a
-- divider, that is (k * R) / 2^14 with R = 2^19 / W rounded up, from the
-- table C_RECIP: exact for every k < W <= 127, where 13 bits in place of
-- the 14 are not. Mirrored, the sprite shows in column k what it shows in
-- column W - 1 - k without, which is not the image's column 31 - 32k / W.
-- The same holds for the rows.
--   The height takes a clock more, S_SCALE, for the product of the row, or
-- of H - 1 less it if mirrored, and R. Magnify y is ignored.
--   With a width, S_LOAD reads the whole row of the image, 4 words or 8,
-- a word a clock, into the register img. S_WIDE then draws 4 columns a
-- clock, each a pixel of img by its own sum of R, acc, so no product is
-- needed. Mirrored, it draws the same columns from the right end to the
-- left. Magnify x is ignored.
--
-- A sprite without a width takes 11 clocks, or 19 magnified in x, and one
-- with a width 3 + 4 or 8 + W / 4, rounded up, and each a clock more with
-- a height. DEVICES.md §13.2 lets all 128 sprites share a row, with widths
-- that sum to at most 2048 columns. The longest such row has 111 sprites
-- magnified in x, and 17 of 8 bits a pixel with the 2048 columns, all with
-- a height: 160 + 111 * 20 + 17 * 12 + 524 = 3108 clocks, within the 3376
-- of two lines.
--
-- The display reads the buffer of its row at the pixel of stage 0, which
-- pix_x_i and pix_y_i give, with the pipeline of text.vhd:
--   1: the address of the entry, from the column of the grid
--   2: the entry, read; its sprite and index are the address of the
--      color in the sprites' palettes, and its low 8 bits that in the copy
--      of the bitmap mode's palette
--   3: the color, read, on color_o, of the palette of the entry's kind,
--      hit_o '1' when the index, or the value of 8 bits, is not 0, and
--      behind_o, the bit behind of the sprite
-- text.vhd shows color_o where hit_o is '1' and the sprites are shown,
-- under the debugger's overlay, and where behind_o is '1' only where the
-- screen has no foreground.
--
-- RESET
-- None. The buffers start as zeros, and the drawing waits for the first
-- row.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

library work;
   use work.video_pkg.all;

entity sprite is
   generic (
      G_MODE : t_video_mode
   );
   port (
      vga_clk_i   : in  std_logic;
      -- The pixel of stage 0 (pix.vhd)
      pix_x_i     : in  std_logic_vector(10 downto 0);
      pix_y_i     : in  std_logic_vector(10 downto 0);

      -- The sprites' memories (vid_mem.vhd): the position and control word
      -- of a sprite, a color of its palette, and a word of a bitmap
      spr_addr_o  : out std_logic_vector(6 downto 0);
      pos_i       : in  std_logic_vector(31 downto 0);
      ctl_i       : in  std_logic_vector(27 downto 0);
      spal_addr_o : out std_logic_vector(10 downto 0);
      spal_i      : in  std_logic_vector(23 downto 0);
      bm_addr_o   : out std_logic_vector(13 downto 0);
      bm_i        : in  std_logic_vector(31 downto 0);
      -- A color of the bitmap mode's palette, for 8 bits a pixel
      bpal_addr_o : out std_logic_vector(7 downto 0);
      bpal_i      : in  std_logic_vector(23 downto 0);

      -- Stage 3: a sprite's pixel, whether it is behind the foreground,
      -- and its color
      hit_o       : out std_logic;
      behind_o    : out std_logic;
      color_o     : out std_logic_vector(23 downto 0)
   );
end entity sprite;

architecture synthesis of sprite is

   constant C_X0 : natural := (G_MODE.h_visible - 1280) / 2;
   constant C_Y0 : natural := (G_MODE.v_visible - 1024) / 2;

   constant C_H_TOTAL : natural := G_MODE.h_visible + G_MODE.h_front + G_MODE.h_sync +
                                   G_MODE.h_back;
   constant C_V_TOTAL : natural := G_MODE.v_visible + G_MODE.v_front + G_MODE.v_sync +
                                   G_MODE.v_back;

   -- The line where the drawing of row 0 starts, two before the grid's
   -- first: the drawing takes up to two lines.
   constant C_ROW0_LINE : natural := (C_Y0 + C_V_TOTAL - 2) mod C_V_TOTAL;

   -- The bits of ctl_i above the bitmap's number
   constant C_CTL_MIRROR_X  : natural := 7;
   constant C_CTL_MIRROR_Y  : natural := 8;
   constant C_CTL_MAGNIFY_X : natural := 9;
   constant C_CTL_MAGNIFY_Y : natural := 10;
   constant C_CTL_BEHIND    : natural := 11;
   constant C_CTL_BIT8      : natural := 12;
   constant C_CTL_SHOW      : natural := 27;

   subtype r_ctl_width is natural range 19 downto 13;

   subtype r_ctl_height is natural range 26 downto 20;

   -- 2^19 / n, rounded up, for a width or a height n, and 0 for none
   type t_recip is array (0 to 127) of unsigned(19 downto 0);

   function recip return t_recip is
      variable res_v : t_recip := (others => (others => '0'));
   begin
      for n in 1 to 127 loop
         res_v(n) := to_unsigned((2 ** 19 + n - 1) / n, 20);
      end loop;
      return res_v;
   end function recip;

   constant C_RECIP : t_recip := recip;

   -- An entry of the line buffers, and four side by side: the bit behind,
   -- the kind, and the sprite's number and the color's index, or the value
   -- of 8 bits
   constant C_E_BEHIND : natural := 12;
   constant C_E_BIT8   : natural := 11;

   subtype t_entry is std_logic_vector(12 downto 0);

   type t_entries is array (0 to 3) of t_entry;

   -- The entries of the columns that are m modulo 4 of both buffers, at the
   -- buffer and the column / 4
   type t_lb is array (0 to 511) of t_entry;

   type t_lb_addrs is array (0 to 3) of unsigned(8 downto 0);

   -- The drawing
   type t_state is (S_IDLE, S_CLEAR, S_POS, S_CHECK, S_SCALE, S_BITMAP, S_PIXELS, S_LOAD, S_WIDE);

   signal state : t_state               := S_IDLE;
   signal row   : unsigned(8 downto 0)  := (others => '0');
   signal clr   : unsigned(7 downto 0)  := (others => '0');
   signal num   : unsigned(6 downto 0)  := (others => '0');
   -- The column of the next 4 pixels
   signal draw_x    : signed(16 downto 0)   := (others => '0');
   signal mirror_x  : std_logic := '0';
   signal magnify_x : std_logic := '0';
   signal behind    : std_logic := '0';
   signal bit8      : std_logic := '0';
   signal cnt       : unsigned(4 downto 0)  := (others => '0');
   signal bm_addr   : unsigned(13 downto 0) := (others => '0');

   -- The row in a sprite with a height, and R of the height
   signal hgt_row   : unsigned(6 downto 0)  := (others => '0');
   signal hgt_recip : unsigned(19 downto 0) := (others => '0');

   -- A sprite with a width: the width - 1, R, and the sums k * R of the 4
   -- columns that S_WIDE draws. A column past the width is not drawn, so
   -- its sum may overflow.
   type t_accs is array (0 to 3) of unsigned(19 downto 0);

   signal wide      : std_logic := '0';
   signal wid_last  : unsigned(6 downto 0)  := (others => '0');
   signal wid_recip : unsigned(19 downto 0) := (others => '0');
   signal acc       : t_accs := (others => (others => '0'));

   -- The row of its image, the leftmost pixel at 0
   type t_img is array (0 to 31) of std_logic_vector(7 downto 0);

   signal img : t_img := (others => (others => '0'));

   -- The 4 pixels of S_PIXELS or S_WIDE, a cycle later: their values, 4
   -- bits or 8, the leftmost at 0, and its column
   type t_values is array (0 to 3) of std_logic_vector(7 downto 0);

   signal px_valid  : std_logic := '0';
   signal px_x      : signed(16 downto 0) := (others => '0');
   signal px_value  : t_values := (others => (others => '0'));
   signal px_num    : unsigned(6 downto 0) := (others => '0');
   signal px_behind : std_logic := '0';
   signal px_bit8   : std_logic := '0';

   -- The writes of the drawing, a cycle later still
   signal lb_we    : std_logic_vector(3 downto 0) := (others => '0');
   signal lb_waddr : t_lb_addrs := (others => (others => '0'));
   signal lb_wdata : t_entries  := (others => (others => '0'));

   -- The display's reads
   signal raddr_1  : unsigned(8 downto 0) := (others => '0');
   signal lane_1   : unsigned(1 downto 0) := (others => '0');
   signal lane_2   : unsigned(1 downto 0) := (others => '0');
   signal lb_q_2   : t_entries := (others => (others => '0'));
   signal entry_2  : t_entry;
   signal hit_3    : std_logic := '0';
   signal behind_3 : std_logic := '0';
   signal bit8_3   : std_logic := '0';

begin

   assert G_MODE.h_visible >= 1280 and G_MODE.v_visible >= 1024 and 2 * C_H_TOTAL >= 3112
      report "sprite: the grid needs 1280x1024 pixels, and 3112 clocks for a row"
      severity failure;


   ---------------------------------------------------------------------------
   -- The drawing of a row into its buffer
   ---------------------------------------------------------------------------

   p_draw : process (vga_clk_i)
      variable y_v     : unsigned(10 downto 0);
      variable dy_v    : signed(17 downto 0);
      variable line_v  : unsigned(4 downto 0);
      variable hgt_v   : unsigned(6 downto 0);
      variable wid_v   : unsigned(6 downto 0);
      variable first_v : std_logic;
      variable has_v   : boolean;
      variable prod_v  : unsigned(26 downto 0);
      variable last_v  : boolean;
      variable i_v     : unsigned(2 downto 0);
      variable j_v     : unsigned(1 downto 0);
      variable sh_v    : unsigned(31 downto 0);
      variable low_v   : unsigned(1 downto 0);
      variable g_v     : unsigned(1 downto 0);
      variable group_v : signed(14 downto 0);
   begin
      if rising_edge(vga_clk_i) then
         px_valid <= '0';
         lb_we    <= "0000";
         last_v   := false;

         case state is
            when S_IDLE =>
               null;

            when S_CLEAR =>
               lb_we    <= "1111";
               lb_waddr <= (others => row(0) & clr);
               lb_wdata <= (others => (others => '0'));
               clr      <= clr + 1;
               if clr = 159 then
                  num   <= to_unsigned(127, 7);
                  state <= S_POS;
               end if;

            when S_POS =>
               -- spr_addr_o is num; the memories read it now.
               state <= S_CHECK;

            when S_CHECK =>
               -- The row of the sprite: row - y, from 0 to 31, or to 63 and
               -- halved if it is magnified in y
               dy_v  := signed(resize(row, 18)) - resize(signed(pos_i(31 downto 16)), 18);
               hgt_v := unsigned(ctl_i(r_ctl_height));
               wid_v := unsigned(ctl_i(r_ctl_width));
               -- With a height, from 0 to the height - 1, for S_SCALE
               if ctl_i(C_CTL_MIRROR_Y) = '1' then
                  hgt_row <= hgt_v - 1 - unsigned(dy_v(6 downto 0));
               else
                  hgt_row <= unsigned(dy_v(6 downto 0));
               end if;
               hgt_recip <= C_RECIP(to_integer(hgt_v));
               has_v     := dy_v >= 0 and dy_v < signed(resize(hgt_v, 18));
               if hgt_v = 0 then
                  if ctl_i(C_CTL_MAGNIFY_Y) = '1' then
                     dy_v := shift_right(dy_v, 1);
                  end if;
                  has_v := dy_v >= 0 and dy_v < 32;
               end if;
               line_v    := unsigned(dy_v(4 downto 0)) xor (4 downto 0 => ctl_i(C_CTL_MIRROR_Y));
               mirror_x  <= ctl_i(C_CTL_MIRROR_X);
               magnify_x <= ctl_i(C_CTL_MAGNIFY_X);
               behind    <= ctl_i(C_CTL_BEHIND);
               bit8      <= ctl_i(C_CTL_BIT8);
               draw_x    <= resize(signed(pos_i(15 downto 0)), 17);
               cnt       <= (others => '0');
               first_v   := ctl_i(C_CTL_MIRROR_X);
               wide      <= '0';
               wid_last  <= wid_v - 1;
               wid_recip <= C_RECIP(to_integer(wid_v));
               if wid_v /= 0 then
                  wide    <= '1';
                  first_v := '0';
                  if ctl_i(C_CTL_MIRROR_X) = '1' then
                     -- The last 4 columns
                     draw_x <= resize(signed(pos_i(15 downto 0)), 17) +
                               signed(resize(wid_v, 17)) - 4;
                  end if;
               end if;
               if ctl_i(C_CTL_SHOW) = '1' and has_v then
                  -- The first word of the row, or the last if mirrored in
                  -- x with no width; S_SCALE gives the row with a height
                  if ctl_i(C_CTL_BIT8) = '1' then
                     bm_addr <= unsigned(ctl_i(6 downto 1)) & line_v & (2 downto 0 => first_v);
                  else
                     bm_addr <= unsigned(ctl_i(6 downto 0)) & line_v & (1 downto 0 => first_v);
                  end if;
                  if hgt_v /= 0 then
                     state <= S_SCALE;
                  else
                     state <= S_BITMAP;
                  end if;
               else
                  last_v := true;
               end if;

            when S_SCALE =>
               -- The image's row of a sprite with a height
               prod_v := hgt_row * hgt_recip;
               if bit8 = '1' then
                  bm_addr(7 downto 3) <= prod_v(18 downto 14);
               else
                  bm_addr(6 downto 2) <= prod_v(18 downto 14);
               end if;
               state <= S_BITMAP;

            when S_BITMAP =>
               -- bm_addr_o is the row's first word; the memory reads it now.
               -- For a word a clock, with a width, or 8 bits a pixel not
               -- magnified in x, the second word's address is set here.
               acc(0) <= (others => '0');
               acc(1) <= wid_recip;
               acc(2) <= shift_left(wid_recip, 1);
               acc(3) <= shift_left(wid_recip, 1) + wid_recip;
               if wide = '1' then
                  bm_addr(2 downto 0) <= bm_addr(2 downto 0) + 1;
               elsif bit8 = '1' and magnify_x = '0' then
                  if mirror_x = '1' then
                     bm_addr(2 downto 0) <= bm_addr(2 downto 0) - 1;
                  else
                     bm_addr(2 downto 0) <= bm_addr(2 downto 0) + 1;
                  end if;
               end if;
               if wide = '1' then
                  state <= S_LOAD;
               else
                  state <= S_PIXELS;
               end if;

            when S_LOAD =>
               -- bm_i is the word cnt of the row: 8 pixels of 4 bits, the
               -- leftmost in the top bits, or 4 of 8 bits, the leftmost in
               -- the low byte
               for p in 0 to 31 loop
                  if bit8 = '1' then
                     if p / 4 = to_integer(cnt) then
                        img(p) <= bm_i(8 * (p mod 4) + 7 downto 8 * (p mod 4));
                     end if;
                  elsif p / 8 = to_integer(cnt) then
                     img(p) <= "0000" & bm_i(31 - 4 * (p mod 8) downto 28 - 4 * (p mod 8));
                  end if;
               end loop;
               bm_addr(2 downto 0) <= bm_addr(2 downto 0) + 1;
               cnt                 <= cnt + 1;
               if cnt = 7 or (cnt = 3 and bit8 = '0') then
                  cnt   <= (others => '0');
                  state <= S_WIDE;
               end if;

            when S_WIDE =>
               -- The columns 4 * cnt to 4 * cnt + 3 of the sprite, counted
               -- from the right if mirrored, and those past the width as
               -- transparent
               for g in 0 to 3 loop
                  g_v := to_unsigned(g, 2) xor (1 downto 0 => mirror_x);
                  if cnt < wid_last(6 downto 2) or g <= wid_last(1 downto 0) then
                     px_value(to_integer(g_v)) <= img(to_integer(acc(g)(18 downto 14)));
                  else
                     px_value(to_integer(g_v)) <= X"00";
                  end if;
                  acc(g) <= acc(g) + shift_left(wid_recip, 2);
               end loop;
               px_valid  <= '1';
               px_x      <= draw_x;
               px_num    <= num;
               px_behind <= behind;
               px_bit8   <= bit8;
               if mirror_x = '1' then
                  draw_x <= draw_x - 4;
               else
                  draw_x <= draw_x + 4;
               end if;
               cnt    <= cnt + 1;
               last_v := cnt = wid_last(6 downto 2);

            when S_PIXELS =>
               -- The columns 4 * cnt to 4 * cnt + 3 of the sprite, g_v of
               -- them here. They show the pixels 4 * cnt + g_v of the row,
               -- or (4 * cnt + g_v) / 2 magnified in x. With 4 bits a
               -- pixel, 8 are in a word, the leftmost in its top bits, so a
               -- word lasts 2 clocks or 4, and i_v is the pixel in the
               -- word. With 8 bits, 4 are in a word, the leftmost in its
               -- low byte, so a word lasts 1 clock or 2, and j_v is the
               -- pixel in the word. Both are counted from the right if
               -- mirrored.
               for g in 0 to 3 loop
                  g_v := to_unsigned(g, 2);
                  if magnify_x = '1' then
                     i_v := cnt(1 downto 0) & g_v(1);
                     j_v := cnt(0) & g_v(1);
                  else
                     i_v := cnt(0) & g_v;
                     j_v := g_v;
                  end if;
                  i_v := i_v xor (2 downto 0 => mirror_x);
                  j_v := j_v xor (1 downto 0 => mirror_x);
                  -- A shift, not a slice by a variable, which GHDL 4.1 cannot synthesize
                  if bit8 = '1' then
                     sh_v        := shift_right(unsigned(bm_i), 8 * to_integer(j_v));
                     px_value(g) <= std_logic_vector(sh_v(7 downto 0));
                  else
                     sh_v        := shift_right(unsigned(bm_i), 28 - 4 * to_integer(i_v));
                     px_value(g) <= "0000" & std_logic_vector(sh_v(3 downto 0));
                  end if;
               end loop;
               px_valid  <= '1';
               px_x      <= draw_x;
               px_num    <= num;
               px_behind <= behind;
               px_bit8   <= bit8;
               -- The memory gives a word 2 clocks after its address is set
               -- here, when the one before is done, or for a word a clock
               -- the one before that.
               if bit8 = '1' and (magnify_x = '0' or cnt(0) = '0') then
                  if mirror_x = '1' then
                     bm_addr(2 downto 0) <= bm_addr(2 downto 0) - 1;
                  else
                     bm_addr(2 downto 0) <= bm_addr(2 downto 0) + 1;
                  end if;
               elsif bit8 = '0' and ((magnify_x = '0' and cnt(0) = '0') or
                                     (magnify_x = '1' and cnt(1 downto 0) = "10")) then
                  if mirror_x = '1' then
                     bm_addr(1 downto 0) <= bm_addr(1 downto 0) - 1;
                  else
                     bm_addr(1 downto 0) <= bm_addr(1 downto 0) + 1;
                  end if;
               end if;
               draw_x <= draw_x + 4;
               cnt    <= cnt + 1;
               last_v := cnt = 15 or (cnt = 7 and magnify_x = '0');
         end case;

         -- The next sprite, when this one is done
         if last_v then
            if num = 0 then
               state <= S_IDLE;
            else
               num   <= num - 1;
               state <= S_POS;
            end if;
         end if;

         -- The 4 pixels into the memories of their columns. The memory m
         -- takes the pixel m - px_x modulo 4, and its column / 4 is that of
         -- px_x, or the next one where the columns pass a multiple of 4.
         if px_valid = '1' then
            low_v := unsigned(px_x(1 downto 0));
            for m in 0 to 3 loop
               g_v     := to_unsigned(m, 2) - low_v;
               group_v := px_x(16 downto 2);
               if m < low_v then
                  group_v := group_v + 1;
               end if;
               if group_v >= 0 and group_v < 160 and px_value(to_integer(g_v)) /= X"00" then
                  lb_we(m) <= '1';
               end if;
               lb_waddr(m) <= row(0) & unsigned(group_v(7 downto 0));
               if px_bit8 = '1' then
                  lb_wdata(m) <= px_behind & '1' & "000" & px_value(to_integer(g_v));
               else
                  lb_wdata(m) <= px_behind & '0' & std_logic_vector(px_num) &
                                 px_value(to_integer(g_v))(3 downto 0);
               end if;
            end loop;
         end if;

         -- The next row, at the start of the first line of a row of the
         -- grid, and row 0 two lines before the grid's first, at the end
         -- of the vertical blank, after a program's changes
         y_v := unsigned(pix_y_i) - C_Y0;
         if unsigned(pix_x_i) = 0 then
            if y_v < 1022 and y_v(0) = '0' then
               row   <= y_v(9 downto 1) + 1;
               clr   <= (others => '0');
               state <= S_CLEAR;
            elsif unsigned(pix_y_i) = C_ROW0_LINE then
               row   <= (others => '0');
               clr   <= (others => '0');
               state <= S_CLEAR;
            end if;
         end if;
      end if;
   end process p_draw;

   spr_addr_o <= std_logic_vector(num);
   bm_addr_o  <= std_logic_vector(bm_addr);


   ---------------------------------------------------------------------------
   -- The line buffers: written by the drawing, read by the display
   ---------------------------------------------------------------------------

   gen_lb : for m in 0 to 3 generate
      signal lb : t_lb := (others => (others => '0'));

      attribute ram_style : string;
      attribute ram_style of lb : signal is "block";
   begin

      p_lb : process (vga_clk_i)
      begin
         if rising_edge(vga_clk_i) then
            if lb_we(m) = '1' then
               lb(to_integer(lb_waddr(m))) <= lb_wdata(m);
            end if;
            lb_q_2(m) <= lb(to_integer(raddr_1));
         end if;
      end process p_lb;

   end generate gen_lb;


   ---------------------------------------------------------------------------
   -- The display's pipeline
   ---------------------------------------------------------------------------

   p_show : process (vga_clk_i)
      variable x_v : unsigned(10 downto 0);
      variable y_v : unsigned(10 downto 0);
   begin
      if rising_edge(vga_clk_i) then
         -- Stage 1: the column of the grid is x / 2, its row y / 2, whose
         -- bit 0 is the buffer.
         x_v     := unsigned(pix_x_i) - C_X0;
         y_v     := unsigned(pix_y_i) - C_Y0;
         raddr_1 <= y_v(1) & x_v(10 downto 3);
         lane_1  <= x_v(2 downto 1);

         -- Stage 2: the entry, read
         lane_2 <= lane_1;

         -- Stage 3: the color, read, from the palette of the entry's kind
         hit_3 <= '0';
         if entry_2(3 downto 0) /= "0000" or
            (entry_2(C_E_BIT8) = '1' and entry_2(7 downto 4) /= "0000") then
            hit_3 <= '1';
         end if;
         behind_3 <= entry_2(C_E_BEHIND);
         bit8_3   <= entry_2(C_E_BIT8);
      end if;
   end process p_show;

   entry_2     <= lb_q_2(to_integer(lane_2));
   spal_addr_o <= entry_2(10 downto 0);
   bpal_addr_o <= entry_2(7 downto 0);
   hit_o       <= hit_3;
   behind_o    <= behind_3;
   color_o     <= bpal_i when bit8_3 = '1' else
                  spal_i;

end architecture synthesis;
