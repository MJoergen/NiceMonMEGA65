-- The driver of the MEGA65 R6's audio DAC, an AK4432VT (U37), on its
-- serial audio interface, with the sound's samples. The DAC runs with its
-- reset defaults, as MiSTer2MEGA65 runs it: 32 bits MSB justified, a
-- master clock of 256 times the sample rate, and no use of its control
-- pins but I2CFIL low.
--
-- THEORY OF OPERATION
-- A counter of 11 bits divides the system's clock of 100 MHz: the master
-- clock, MCLK, is a 1/8 of it, 12.5 MHz, the bit clock, BICK, 1/32, 3.125
-- MHz, and the frame, LRCK, 1/2048, 48828 Hz. LRCK is high for the left
-- channel, the first half of the frame, and low for the right. A frame
-- has 32 bits of each channel, the sample's 16 bits first, MSB first,
-- and 16 bits of 0. A bit starts at a falling edge of BICK, so that the
-- DAC takes it at the rising edge in its middle, and the first bit of
-- each channel starts with the edge of LRCK.
--
-- At the start of a frame, the shift register takes the mixer's samples
-- (snd_mix.vhd), which on the MEGA65 follow the line between each
-- source's last two samples (issue #181). So the rate goes from some
-- 55930 samples a second of the synthesizer, and the player's own, to
-- 48828 without the images that a held sample folds into the audio
-- band, some 20 to 35 dB below a tone.
--
-- The outputs are registered, with nothing between the registers and the
-- pins (IOB TRUE in the board's XDC).
--
-- RESET
-- Synchronous. PDN, the DAC's power-down, is low while rst_i is high, and
-- goes high in the cycle after it. The clocks run through a reset.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity snd_i2s is
   port (
      clk_i   : in  std_logic; -- 100 MHz
      rst_i   : in  std_logic;
      -- The samples, signed, valid in every cycle
      left_i  : in  std_logic_vector(15 downto 0);
      right_i : in  std_logic_vector(15 downto 0);
      -- The DAC's pins
      mclk_o  : out std_logic;
      bick_o  : out std_logic;
      sdti_o  : out std_logic;
      lrck_o  : out std_logic;
      pdn_n_o : out std_logic
   );
end entity snd_i2s;

architecture synthesis of snd_i2s is

   signal count   : unsigned(10 downto 0)         := (others => '0');
   signal shift   : std_logic_vector(63 downto 0) := (others => '0');
   signal mclk_r  : std_logic                     := '0';
   signal bick_r  : std_logic                     := '0';
   signal sdti_r  : std_logic                     := '0';
   signal lrck_r  : std_logic                     := '0';
   signal pdn_n_r : std_logic                     := '0';

   attribute keep : string;
   attribute keep of mclk_r  : signal is "true";
   attribute keep of bick_r  : signal is "true";
   attribute keep of sdti_r  : signal is "true";
   attribute keep of lrck_r  : signal is "true";
   attribute keep of pdn_n_r : signal is "true";

begin

   p_i2s : process (clk_i)
   begin
      if rising_edge(clk_i) then
         count <= count + 1;

         -- A bit lasts 32 cycles, a period of BICK; the frame starts anew
         -- with the mixer's samples.
         if count = 2047 then
            shift               <= (others => '0');
            shift(63 downto 48) <= left_i;
            shift(31 downto 16) <= right_i;
         elsif count(4 downto 0) = "11111" then
            shift <= shift(62 downto 0) & '0';
         end if;

         mclk_r  <= count(2);
         bick_r  <= count(4);
         lrck_r  <= not count(10);
         sdti_r  <= shift(63);
         pdn_n_r <= not rst_i;
      end if;
   end process p_i2s;

   mclk_o  <= mclk_r;
   bick_o  <= bick_r;
   sdti_o  <= sdti_r;
   lrck_o  <= lrck_r;
   pdn_n_o <= pdn_n_r;

end architecture synthesis;
