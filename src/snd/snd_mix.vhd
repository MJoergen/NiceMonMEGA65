-- The mixer of the sound (nice_cpu's DEVICES.md §12.3, §12.7): the
-- synthesizer's samples and the sample player's, each held from its strobe
-- until the next, and their sum, left and right, saturated to 16 bits.
--
-- THEORY OF OPERATION
-- Each source gives a stereo sample of 16 bits, signed, with a strobe at
-- its own rate: the synthesizer some 55930 times a second, the player at
-- the rate that a program sets. Each sample is held in a register until
-- the next strobe of its source, so that the output changes at the
-- sources' strobes and is valid in every cycle: a sample-and-hold, which
-- converts no rate. The sum of the two held values goes beyond 16 bits
-- only when both are loud, and then saturates to -32768 or 32767, so that
-- a single source plays at its full level. The output is registered.
--
-- The player gives no sample while its rate is 0, so its last sample is
-- held then: a constant, which a listener does not hear but as a click
-- where it starts and ends. A start of the core resets the sound, and
-- rst_i clears both held samples then.
--
-- RESET
-- Synchronous. Reset clears both held samples, so that the output is 0
-- from the cycle after it.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity snd_mix is
   port (
      clk_i       : in  std_logic;
      rst_i       : in  std_logic;
      -- The synthesizer's samples, signed, with a strobe
      opm_valid_i : in  std_logic;
      opm_left_i  : in  std_logic_vector(15 downto 0);
      opm_right_i : in  std_logic_vector(15 downto 0);
      -- The sample player's
      pcm_valid_i : in  std_logic;
      pcm_left_i  : in  std_logic_vector(15 downto 0);
      pcm_right_i : in  std_logic_vector(15 downto 0);
      -- Their sum, signed, valid in every cycle
      left_o      : out std_logic_vector(15 downto 0);
      right_o     : out std_logic_vector(15 downto 0)
   );
end entity snd_mix;

architecture synthesis of snd_mix is

   signal opm_left  : signed(15 downto 0) := (others => '0');
   signal opm_right : signed(15 downto 0) := (others => '0');
   signal pcm_left  : signed(15 downto 0) := (others => '0');
   signal pcm_right : signed(15 downto 0) := (others => '0');
   signal left_r    : signed(15 downto 0) := (others => '0');
   signal right_r   : signed(15 downto 0) := (others => '0');

   -- The sum of two samples, saturated to 16 bits
   function sat_add (
      a : signed(15 downto 0);
      b : signed(15 downto 0)
   ) return signed is
      variable sum_v : signed(16 downto 0);
   begin
      sum_v := resize(a, 17) + resize(b, 17);
      if sum_v > 32767 then
         return to_signed(32767, 16);
      elsif sum_v < -32768 then
         return to_signed(-32768, 16);
      end if;
      return sum_v(15 downto 0);
   end function sat_add;

begin

   p_mix : process (clk_i)
   begin
      if rising_edge(clk_i) then
         if opm_valid_i = '1' then
            opm_left  <= signed(opm_left_i);
            opm_right <= signed(opm_right_i);
         end if;
         if pcm_valid_i = '1' then
            pcm_left  <= signed(pcm_left_i);
            pcm_right <= signed(pcm_right_i);
         end if;

         left_r  <= sat_add(opm_left, pcm_left);
         right_r <= sat_add(opm_right, pcm_right);

         if rst_i = '1' then
            opm_left  <= (others => '0');
            opm_right <= (others => '0');
            pcm_left  <= (others => '0');
            pcm_right <= (others => '0');
         end if;
      end if;
   end process p_mix;

   left_o  <= std_logic_vector(left_r);
   right_o <= std_logic_vector(right_r);

end architecture synthesis;
