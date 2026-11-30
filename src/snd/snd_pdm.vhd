-- A 1-bit modulator of the sound, a first-order delta-sigma, for an output
-- whose low-pass filter is on the board: the MEGA65 R3's jack, on PWM_L
-- and PWM_R, and the Nexys4DDR's mono AUD_PWM.
--
-- THEORY OF OPERATION
-- In each cycle, each channel adds its sample, offset to unsigned, 0 to
-- 65535, to an accumulator of 16 bits, and the carry out is the output
-- bit. So the share of 1s is the sample's offset over 65536, and the
-- error of each bit is carried into the next: the noise of the bits lies
-- at high frequencies, which the board's filter removes. At the system's
-- clock, 90 or 100 MHz, the audio band is a tiny part of the rate. The
-- sample comes in valid in every cycle, as snd_mix.vhd gives it, so
-- nothing is resampled.
--
-- The outputs are registered, with nothing between the registers and the
-- pins (IOB TRUE in the board's XDC). keep stops synthesis from merging
-- them.
--
-- RESET
-- None. A sample of 0 gives 1s and 0s in turn, the level of silence.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity snd_pdm is
   port (
      clk_i   : in  std_logic;
      -- The samples, signed, valid in every cycle
      left_i  : in  std_logic_vector(15 downto 0);
      right_i : in  std_logic_vector(15 downto 0);
      -- The bits, for the board's filters
      left_o  : out std_logic;
      right_o : out std_logic
   );
end entity snd_pdm;

architecture synthesis of snd_pdm is

   signal acc_left  : unsigned(15 downto 0) := (others => '0');
   signal acc_right : unsigned(15 downto 0) := (others => '0');
   signal left_r    : std_logic             := '0';
   signal right_r   : std_logic             := '0';

   attribute keep : string;
   attribute keep of left_r  : signal is "true";
   attribute keep of right_r : signal is "true";

   -- A sample, offset to unsigned: its sign bit inverted
   function offset (
      sample : std_logic_vector(15 downto 0)
   ) return unsigned is
   begin
      return unsigned((not sample(15)) & sample(14 downto 0));
   end function offset;

begin

   p_pdm : process (clk_i)
      variable sum_left_v  : unsigned(16 downto 0);
      variable sum_right_v : unsigned(16 downto 0);
   begin
      if rising_edge(clk_i) then
         sum_left_v  := ('0' & acc_left) + ('0' & offset(left_i));
         sum_right_v := ('0' & acc_right) + ('0' & offset(right_i));
         acc_left    <= sum_left_v(15 downto 0);
         acc_right   <= sum_right_v(15 downto 0);
         left_r      <= sum_left_v(16);
         right_r     <= sum_right_v(16);
      end if;
   end process p_pdm;

   left_o  <= left_r;
   right_o <= right_r;

end architecture synthesis;
