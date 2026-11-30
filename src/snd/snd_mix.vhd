-- The mixer of the sound (nice_cpu's DEVICES.md §12.3, §12.7): the
-- synthesizer's samples and the sample player's, each held from its strobe
-- until the next, or with G_INTERP on the line between its last two
-- (snd_interp.vhd), and their sum, left and right, saturated to 16 bits.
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
-- With G_INTERP, as on the MEGA65, whose DAC and HDMI take the output at
-- 48828 and 48000 Hz (issue #181), each source goes through snd_interp
-- instead of its register: the output follows the line between the
-- source's last two samples, a period of the source late, and changes
-- every 20 cycles. Taken at another rate, it repeats or drops no
-- samples, whose images would fold into the audio band. The 1-bit
-- modulators of the R3 and the Nexys4DDR run at the system clock, which
-- folds nothing, and the Nexys4DDR's LUTs are few, so it holds.
--
-- The player gives no sample while its rate is 0, so its last sample is
-- held then: a constant, which a listener does not hear but as a click
-- where it starts and ends. A start of the core resets the sound, and
-- rst_i clears both held samples then.
--
-- RESET
-- Synchronous. Reset clears both held samples, so that the output is 0
-- from the cycle after it, or with G_INTERP some 20 cycles after it.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity snd_mix is
   generic (
      -- The line between each source's samples instead of the held sample
      G_INTERP : boolean := false
   );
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

   gen_hold : if not G_INTERP generate

      p_hold : process (clk_i)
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

            if rst_i = '1' then
               opm_left  <= (others => '0');
               opm_right <= (others => '0');
               pcm_left  <= (others => '0');
               pcm_right <= (others => '0');
            end if;
         end if;
      end process p_hold;

   end generate gen_hold;

   gen_interp : if G_INTERP generate
      signal opm_l : std_logic_vector(15 downto 0);
      signal opm_r : std_logic_vector(15 downto 0);
      signal pcm_l : std_logic_vector(15 downto 0);
      signal pcm_r : std_logic_vector(15 downto 0);
   begin

      i_snd_interp_opm : entity work.snd_interp
         port map (
            clk_i   => clk_i,
            rst_i   => rst_i,
            valid_i => opm_valid_i,
            left_i  => opm_left_i,
            right_i => opm_right_i,
            left_o  => opm_l,
            right_o => opm_r
         ); -- i_snd_interp_opm

      i_snd_interp_pcm : entity work.snd_interp
         port map (
            clk_i   => clk_i,
            rst_i   => rst_i,
            valid_i => pcm_valid_i,
            left_i  => pcm_left_i,
            right_i => pcm_right_i,
            left_o  => pcm_l,
            right_o => pcm_r
         ); -- i_snd_interp_pcm

      opm_left  <= signed(opm_l);
      opm_right <= signed(opm_r);
      pcm_left  <= signed(pcm_l);
      pcm_right <= signed(pcm_r);

   end generate gen_interp;

   p_mix : process (clk_i)
   begin
      if rising_edge(clk_i) then
         left_r  <= sat_add(opm_left, pcm_left);
         right_r <= sat_add(opm_right, pcm_right);
      end if;
   end process p_mix;

   left_o  <= std_logic_vector(left_r);
   right_o <= std_logic_vector(right_r);

end architecture synthesis;
