-- The linear interpolation of one source of the sound (issue #181): a
-- stereo sample with a strobe at the source's own rate in, and a value in
-- every cycle out, on the straight line between the source's last two
-- samples.
--
-- THEORY OF OPERATION
-- A counter counts the cycles since the last strobe, and stops at its
-- largest value. At a strobe, the last sample becomes the previous one,
-- the new one the last, and the count the period between the two
-- strobes, and the counter starts again at 0. The output follows the
-- line from the previous sample to the last one in the time of a period:
--
--    out = prev + (last - prev) * t / period
--
-- with t the cycles since the last strobe, 1 in the cycle after it. So
-- the output is a period late, and it reaches the last sample just as the
-- next one comes, from which it goes on without a step. The output leaves the rates of the
-- sources, which differ, behind: the outputs take it at their own rates,
-- the R6's DAC at 48828 Hz and HDMI at 48000 Hz, with far smaller images
-- of a tone than a held sample gives.
--
-- A sequence computes the output again and again, in 20 cycles: one to
-- take the count, the period, and the samples, 16 for the fraction t /
-- period, a serial division of a bit a cycle, one for the products, one
-- for the sums, and one for the output, a register. In each step the
-- registers stay as short as the system clock asks. The output is thus a
-- value of some 20 cycles before, which is the same at the rates of
-- audio. Once t reaches the period, the output is the last sample, so a
-- source that stops, such as the sample player at rate 0, holds its last
-- sample, as the mixer holds it without the interpolation. A period of 0,
-- before the first two strobes, gives the last sample too.
--
-- A strobe after the counter stopped, the first of a source that starts
-- again, has no period to go by: it sets the previous sample as well as
-- the last one, so the output steps to the new sample, as a held sample
-- does, and the line starts from there at the next strobe.
--
-- RESET
-- Synchronous. Reset clears both samples, the period, and the count, so
-- that the output is 0 from the end of the sequence after it.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity snd_interp is
   generic (
      -- The counter's width: its largest value, in cycles, is the longest
      -- period that the line follows. 18 bits are 2.6 ms at 100 MHz, the
      -- sample player's period at a rate of 381 Hz.
      G_COUNT_BITS : natural := 18
   );
   port (
      clk_i   : in  std_logic;
      rst_i   : in  std_logic;
      -- The source's samples, signed, with a strobe
      valid_i : in  std_logic;
      left_i  : in  std_logic_vector(15 downto 0);
      right_i : in  std_logic_vector(15 downto 0);
      -- The line between its last two samples, signed, valid in every cycle
      left_o  : out std_logic_vector(15 downto 0);
      right_o : out std_logic_vector(15 downto 0)
   );
end entity snd_interp;

architecture synthesis of snd_interp is

   constant C_COUNT_MAX : unsigned(G_COUNT_BITS - 1 downto 0) := (others => '1');

   -- The source's last two samples, the period between their strobes, and
   -- the count since the last one
   signal prev_l : signed(15 downto 0)                 := (others => '0');
   signal prev_r : signed(15 downto 0)                 := (others => '0');
   signal last_l : signed(15 downto 0)                 := (others => '0');
   signal last_r : signed(15 downto 0)                 := (others => '0');
   signal period : unsigned(G_COUNT_BITS - 1 downto 0) := (others => '0');
   signal count  : unsigned(G_COUNT_BITS - 1 downto 0) := (others => '0');

   -- The sequence's step: 0 takes the values, 1 to 16 divide, 17 forms the
   -- products, 18 the sums, and 19 the output.
   signal step : natural range 0 to 19 := 0;

   -- The values that the sequence took, and its fraction
   signal s_prev_l : signed(15 downto 0)                 := (others => '0');
   signal s_prev_r : signed(15 downto 0)                 := (others => '0');
   signal s_last_l : signed(15 downto 0)                 := (others => '0');
   signal s_last_r : signed(15 downto 0)                 := (others => '0');
   signal s_diff_l : signed(16 downto 0)                 := (others => '0');
   signal s_diff_r : signed(16 downto 0)                 := (others => '0');
   signal s_period : unsigned(G_COUNT_BITS - 1 downto 0) := (others => '0');
   signal s_full   : std_logic                           := '1';
   signal rem_r    : unsigned(G_COUNT_BITS downto 0)     := (others => '0');
   signal frac     : unsigned(15 downto 0)               := (others => '0');
   signal prod_l   : signed(33 downto 0)                 := (others => '0');
   signal prod_r   : signed(33 downto 0)                 := (others => '0');
   signal sum_l    : signed(15 downto 0)                 := (others => '0');
   signal sum_r    : signed(15 downto 0)                 := (others => '0');
   signal left_r   : signed(15 downto 0)                 := (others => '0');
   signal right_r  : signed(15 downto 0)                 := (others => '0');

begin

   -- The samples, the period, and the count
   p_take : process (clk_i)
   begin
      if rising_edge(clk_i) then
         if count /= C_COUNT_MAX then
            count <= count + 1;
         end if;

         if valid_i = '1' then
            last_l <= signed(left_i);
            last_r <= signed(right_i);
            if count = C_COUNT_MAX then
               prev_l <= signed(left_i);
               prev_r <= signed(right_i);
            else
               prev_l <= last_l;
               prev_r <= last_r;
            end if;
            period <= count + 1;
            count  <= (others => '0');
         end if;

         if rst_i = '1' then
            prev_l <= (others => '0');
            prev_r <= (others => '0');
            last_l <= (others => '0');
            last_r <= (others => '0');
            period <= (others => '0');
            count  <= (others => '0');
         end if;
      end if;
   end process p_take;

   -- The sequence: out = prev + (last - prev) * t / period
   p_line : process (clk_i)
      variable rem_v : unsigned(G_COUNT_BITS downto 0);
   begin
      if rising_edge(clk_i) then
         if step = 19 then
            step <= 0;
         else
            step <= step + 1;
         end if;

         case step is

            when 0 =>
               s_prev_l <= prev_l;
               s_prev_r <= prev_r;
               s_last_l <= last_l;
               s_last_r <= last_r;
               s_diff_l <= resize(last_l, 17) - resize(prev_l, 17);
               s_diff_r <= resize(last_r, 17) - resize(prev_r, 17);
               s_period <= period;
               s_full   <= '0';
               if resize(count, G_COUNT_BITS + 1) + 1 >= resize(period, G_COUNT_BITS + 1) then
                  s_full <= '1';
               end if;
               rem_r    <= resize(count, G_COUNT_BITS + 1) + 1;

            -- A bit of t / period a step, MSB first, while t < period
            when 1 to 16 =>
               rem_v := rem_r(G_COUNT_BITS - 1 downto 0) & '0';
               if rem_v >= resize(s_period, G_COUNT_BITS + 1) then
                  rem_r <= rem_v - resize(s_period, G_COUNT_BITS + 1);
                  frac  <= frac(14 downto 0) & '1';
               else
                  rem_r <= rem_v;
                  frac  <= frac(14 downto 0) & '0';
               end if;

            when 17 =>
               prod_l <= s_diff_l * signed('0' & frac);
               prod_r <= s_diff_r * signed('0' & frac);

            -- The sum lies between prev and last, so it fits in 16 bits.
            when 18 =>
               sum_l <= resize(resize(s_prev_l, 18) + prod_l(33 downto 16), 16);
               sum_r <= resize(resize(s_prev_r, 18) + prod_r(33 downto 16), 16);

            when 19 =>
               if s_full = '1' then
                  left_r  <= s_last_l;
                  right_r <= s_last_r;
               else
                  left_r  <= sum_l;
                  right_r <= sum_r;
               end if;

         end case;

         if rst_i = '1' then
            step    <= 0;
            left_r  <= (others => '0');
            right_r <= (others => '0');
         end if;
      end if;
   end process p_line;

   left_o  <= std_logic_vector(left_r);
   right_o <= std_logic_vector(right_r);

end architecture synthesis;
