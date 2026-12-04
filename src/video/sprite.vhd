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
-- Two line buffers hold a row of the grid each: 640 entries of the number
-- of the sprite in front, 7 bits, and the index of its color, 4 bits, 0
-- where no sprite is. While the display shows the row of one, the drawing
-- fills the other with the next row. It starts at the first line of each
-- row of the grid, pix_y_i - C_Y0 even, with the next row, and two lines
-- before the grid's first line with row 0, the last two lines of the
-- vertical blank at 1280x1024. Each buffer is two memories, one of the
-- even and one of the odd entries, so the drawing writes two pixels a
-- clock, one into each.
--
-- Row 0 waits for the end of the blank for the programs. The frame
-- counter counts at the blank's start (text.vhd), 40 lines before the
-- drawing reads the first word of a sprite, some 0.6 ms. So a program
-- that changes its sprites right after a count has them all changed by
-- then, and the display shows no frame half changed (DEVICES.md §13.2).
--
-- The drawing first clears its buffer, 320 clocks, then walks the sprites
-- from 127 down to 0, so that a lower number, written later, ends in front.
-- For each it reads the position and the control word. A sprite that is
-- shown and has the row (0 <= row - y < 32) reads the 4 words of the row
-- of its bitmap, and writes its 32 pixels, two a clock, where the index is
-- not 0 and the column x + c is on the grid; the others take 2 clocks.
-- So a row takes at most 320 + 128 * 19 = 2752 clocks, within the 3376 of
-- two lines, and every sprite may share a row.
--
-- The display reads the buffer of its row at the pixel of stage 0, which
-- pix_x_i and pix_y_i give, with the pipeline of text.vhd:
--   1: the address of the entry, from the column of the grid
--   2: the entry, read; its sprite and index are the address of the
--      color in the sprites' palettes
--   3: the color, read, on color_o, and hit_o '1' when the index is not 0
-- text.vhd shows color_o where hit_o is '1' and the sprites are shown,
-- under the debugger's overlay.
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
      ctl_i       : in  std_logic_vector(7 downto 0);
      spal_addr_o : out std_logic_vector(10 downto 0);
      spal_i      : in  std_logic_vector(23 downto 0);
      bm_addr_o   : out std_logic_vector(13 downto 0);
      bm_i        : in  std_logic_vector(31 downto 0);

      -- Stage 3: a sprite's pixel, and its color
      hit_o       : out std_logic;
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

   -- A buffer's entries: the even or the odd ones of both buffers, at the
   -- buffer and the column / 2
   type t_lb is array (0 to 1023) of std_logic_vector(10 downto 0);

   signal lb_even : t_lb := (others => (others => '0'));
   signal lb_odd  : t_lb := (others => (others => '0'));

   attribute ram_style : string;
   attribute ram_style of lb_even : signal is "block";
   attribute ram_style of lb_odd  : signal is "block";

   -- The drawing
   type t_state is (S_IDLE, S_CLEAR, S_POS, S_CHECK, S_BITMAP, S_PIXELS);

   signal state   : t_state               := S_IDLE;
   signal row     : unsigned(8 downto 0)  := (others => '0');
   signal clr     : unsigned(8 downto 0)  := (others => '0');
   signal num     : unsigned(6 downto 0)  := (others => '0');
   signal spr_x   : signed(16 downto 0)   := (others => '0');
   signal cnt     : unsigned(3 downto 0)  := (others => '0');
   signal shift   : std_logic_vector(23 downto 0) := (others => '0');
   signal bm_addr : unsigned(13 downto 0) := (others => '0');

   -- The writes of the drawing, a cycle later
   signal we_even    : std_logic := '0';
   signal we_odd     : std_logic := '0';
   signal waddr_even : unsigned(9 downto 0) := (others => '0');
   signal waddr_odd  : unsigned(9 downto 0) := (others => '0');
   signal wdata_even : std_logic_vector(10 downto 0) := (others => '0');
   signal wdata_odd  : std_logic_vector(10 downto 0) := (others => '0');

   -- The display's reads
   signal raddr_1 : unsigned(9 downto 0) := (others => '0');
   signal odd_1   : std_logic := '0';
   signal odd_2   : std_logic := '0';
   signal even_2  : std_logic_vector(10 downto 0) := (others => '0');
   signal oddw_2  : std_logic_vector(10 downto 0) := (others => '0');
   signal entry_2 : std_logic_vector(10 downto 0);
   signal hit_3   : std_logic := '0';

begin

   assert G_MODE.h_visible >= 1280 and G_MODE.v_visible >= 1024 and 2 * C_H_TOTAL >= 2800
      report "sprite: the grid needs 1280x1024 pixels, and 2800 clocks for a row"
      severity failure;


   ---------------------------------------------------------------------------
   -- The drawing of a row into its buffer
   ---------------------------------------------------------------------------

   p_draw : process (vga_clk_i)
      variable y_v    : unsigned(10 downto 0);
      variable dy_v   : signed(17 downto 0);
      variable word_v : std_logic_vector(31 downto 0);
      variable px_v   : signed(16 downto 0);
      variable qx_v   : signed(16 downto 0);
      variable on_p_v : boolean;
      variable on_q_v : boolean;
      variable buf_v  : std_logic;
      variable dp_v   : std_logic_vector(10 downto 0);
      variable dq_v   : std_logic_vector(10 downto 0);
      variable wp_v   : std_logic;
      variable wq_v   : std_logic;
   begin
      if rising_edge(vga_clk_i) then
         we_even <= '0';
         we_odd  <= '0';
         buf_v   := row(0);

         case state is
            when S_IDLE =>
               null;

            when S_CLEAR =>
               we_even    <= '1';
               we_odd     <= '1';
               waddr_even <= buf_v & clr;
               waddr_odd  <= buf_v & clr;
               wdata_even <= (others => '0');
               wdata_odd  <= (others => '0');
               clr        <= clr + 1;
               if clr = 319 then
                  num   <= to_unsigned(127, 7);
                  state <= S_POS;
               end if;

            when S_POS =>
               -- spr_addr_o is num; the memories read it now.
               state <= S_CHECK;

            when S_CHECK =>
               -- The row of the sprite's bitmap: row - y, from 0 to 31
               dy_v := signed("000000000" & row) - resize(signed(pos_i(31 downto 16)), 18);
               if ctl_i(7) = '1' and dy_v >= 0 and dy_v < 32 then
                  bm_addr <= unsigned(ctl_i(6 downto 0)) & unsigned(dy_v(4 downto 0)) & "00";
                  spr_x   <= resize(signed(pos_i(15 downto 0)), 17);
                  cnt     <= (others => '0');
                  state   <= S_BITMAP;
               elsif num = 0 then
                  state <= S_IDLE;
               else
                  num   <= num - 1;
                  state <= S_POS;
               end if;

            when S_BITMAP =>
               -- bm_addr_o is the row's first word; the memory reads it now.
               state <= S_PIXELS;

            when S_PIXELS =>
               -- Pixels 2 * cnt and 2 * cnt + 1 of the row, the leftmost in
               -- the top bits of a word. A word comes from the memory at
               -- every fourth count, and the next is read then.
               if cnt(1 downto 0) = "00" then
                  word_v  := bm_i;
                  bm_addr <= bm_addr + 1;
               else
                  word_v := shift & X"00";
               end if;
               shift <= word_v(23 downto 0);
               px_v   := spr_x + signed(resize(cnt & '0', 17));
               qx_v   := px_v + 1;
               on_p_v := px_v >= 0 and px_v < 640;
               on_q_v := qx_v >= 0 and qx_v < 640;
               dp_v   := std_logic_vector(num) & word_v(31 downto 28);
               dq_v   := std_logic_vector(num) & word_v(27 downto 24);
               wp_v   := '0';
               wq_v   := '0';
               if on_p_v and word_v(31 downto 28) /= "0000" then
                  wp_v := '1';
               end if;
               if on_q_v and word_v(27 downto 24) /= "0000" then
                  wq_v := '1';
               end if;
               -- px_v and qx_v differ in bit 0, so one goes to each memory.
               if px_v(0) = '0' then
                  we_even    <= wp_v;
                  waddr_even <= buf_v & unsigned(px_v(9 downto 1));
                  wdata_even <= dp_v;
                  we_odd     <= wq_v;
                  waddr_odd  <= buf_v & unsigned(qx_v(9 downto 1));
                  wdata_odd  <= dq_v;
               else
                  we_odd     <= wp_v;
                  waddr_odd  <= buf_v & unsigned(px_v(9 downto 1));
                  wdata_odd  <= dp_v;
                  we_even    <= wq_v;
                  waddr_even <= buf_v & unsigned(qx_v(9 downto 1));
                  wdata_even <= dq_v;
               end if;
               cnt <= cnt + 1;
               if cnt = 15 then
                  if num = 0 then
                     state <= S_IDLE;
                  else
                     num   <= num - 1;
                     state <= S_POS;
                  end if;
               end if;
         end case;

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

   p_lb : process (vga_clk_i)
   begin
      if rising_edge(vga_clk_i) then
         if we_even = '1' then
            lb_even(to_integer(waddr_even)) <= wdata_even;
         end if;
         if we_odd = '1' then
            lb_odd(to_integer(waddr_odd)) <= wdata_odd;
         end if;
         even_2 <= lb_even(to_integer(raddr_1));
         oddw_2 <= lb_odd(to_integer(raddr_1));
      end if;
   end process p_lb;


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
         raddr_1 <= y_v(1) & x_v(10 downto 2);
         odd_1   <= x_v(1);

         -- Stage 2: the entry, read
         odd_2 <= odd_1;

         -- Stage 3: the color, read
         hit_3 <= '0';
         if entry_2(3 downto 0) /= "0000" then
            hit_3 <= '1';
         end if;
      end if;
   end process p_show;

   entry_2     <= oddw_2 when odd_2 = '1' else
                  even_2;
   spal_addr_o <= entry_2;
   hit_o       <= hit_3;
   color_o     <= spal_i;

end architecture synthesis;
