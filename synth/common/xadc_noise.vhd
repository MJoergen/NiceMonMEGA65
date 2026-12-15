-- The source of noise of the boards' generator of random numbers (issue
-- #230): the Artix-7's XADC, which converts one of its own sensors, the
-- FPGA's temperature by default, without end. The low bits of each
-- conversion are noise: of the sensor, of the supply, and of the ADC.
-- sample_o gives each conversion to the system, which feeds its low byte
-- into the generator (src/devices.vhd) and shows it at 0xFFFFFF53.
--
-- THEORY OF OPERATION
-- The XADC runs in its single-channel mode, continuously, with no
-- averaging, no calibration, and no alarms but the over-temperature
-- alarm, the default, on G_CHANNEL (UG480, table 3-1: 0 the
-- temperature, 1 VCCINT, 2 VCCAUX, 6 VCCBRAM). Its ADC clock is the
-- system clock divided by 4, 25 MHz on the MEGA65 and 22.5 MHz on
-- the Nexys4DDR, within its 26 MHz, so a conversion of 26 ADC clocks
-- takes 104 cycles of clk_i, close to a million a second. At the end of
-- each, EOC reads the channel's status register over the DRP, which
-- runs on clk_i: EOC is DEN, but for JTAG, and CHANNEL, the channel
-- just converted, is the register's address (UG480, figure 4-1). DRDY
-- comes a few cycles later with the result, 16 bits whose top 12 are the
-- conversion's.
-- sample_o is the result in bits 15..0, and a count of the conversions
-- in bits 31..16, so that a reader sees a new one come even when its
-- value is the last one's. The XADC needs no pins for its own sensors:
-- VP and VN, its dedicated input, are left alone. JTAG reaches the same
-- registers, as Vivado's hardware manager does to show the temperature:
-- while JTAGBUSY or JTAGLOCKED says so, an EOC does not read, so that
-- the reads do not collide, and that conversion is lost to the count.
--
-- RESET
-- None. The XADC starts converting at the end of the configuration, and
-- the count and the sample start at 0, so they are 0 until the first
-- conversion, a few microseconds after the start.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

library unisim;
   use unisim.vcomponents.all;

entity xadc_noise is
   generic (
      G_CHANNEL : natural range 0 to 31 := 0 -- the temperature
   );
   port (
      clk_i    : in  std_logic; -- up to 104 MHz, for the ADC clock / 4
      sample_o : out std_logic_vector(31 downto 0)
   );
end entity xadc_noise;

architecture synthesis of xadc_noise is

   -- The configuration registers 40-42 (UG480, tables 3-6 to 3-8). 40:
   -- the channel, with no averaging; 41: the single-channel mode, SEQ =
   -- 3, with every alarm off but the over-temperature alarm (bit 0
   -- clear, its default), and no calibration; 42: the ADC clock divider,
   -- 4, with both ADCs on.
   constant C_CHANNEL : std_logic_vector(15 downto 0) := std_logic_vector(to_unsigned(G_CHANNEL, 16));
   constant C_INIT_40 : bit_vector(15 downto 0)        := to_bitvector(C_CHANNEL);
   constant C_INIT_41 : bit_vector(15 downto 0) := X"3F0E";
   constant C_INIT_42 : bit_vector(15 downto 0) := X"0400";

   signal channel : std_logic_vector(4 downto 0);
   signal eoc     : std_logic;
   signal den     : std_logic;
   signal jbusy   : std_logic;
   signal jlocked : std_logic;
   signal drdy    : std_logic;
   signal do_data : std_logic_vector(15 downto 0);
   signal count   : unsigned(15 downto 0)         := (others => '0');
   signal sample  : std_logic_vector(15 downto 0) := (others => '0');

begin

   -- The Xilinx primitives are components of unisim.vcomponents, and their
   -- generics and ports are named in upper case, as in Xilinx's documentation.
-- vsg_off
   i_xadc : XADC
      generic map (
         INIT_40 => C_INIT_40,
         INIT_41 => C_INIT_41,
         INIT_42 => C_INIT_42
      )
      port map (
         DCLK         => clk_i,
         DEN          => den,
         DWE          => '0',
         DADDR        => "00" & channel,
         DI           => (others => '0'),
         DO           => do_data,
         DRDY         => drdy,
         RESET        => '0',
         CONVST       => '0',
         CONVSTCLK    => '0',
         VP           => '0',
         VN           => '0',
         VAUXP        => (others => '0'),
         VAUXN        => (others => '0'),
         ALM          => open,
         OT           => open,
         MUXADDR      => open,
         CHANNEL      => channel,
         EOC          => eoc,
         EOS          => open,
         BUSY         => open,
         JTAGBUSY     => jbusy,
         JTAGLOCKED   => jlocked,
         JTAGMODIFIED => open
      ); -- i_xadc
-- vsg_on

   -- A read of the result at each EOC, but while JTAG reads or holds the DRP
   den <= eoc and not jbusy and not jlocked;

   p_sample : process (clk_i)
   begin
      if rising_edge(clk_i) then
         if drdy = '1' then
            sample <= do_data;
            count  <= count + 1;
         end if;
      end if;
   end process p_sample;

   sample_o <= std_logic_vector(count) & sample;

end architecture synthesis;

