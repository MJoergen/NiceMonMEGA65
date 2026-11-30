-- Tests the sound's mixer and the boards' outputs (src/snd/snd_mix.vhd,
-- snd_pdm.vhd, and snd_i2s.vhd, issue #176), and the mixer's
-- interpolation (snd_interp.vhd, issue #181).
--
-- THEORY OF OPERATION
-- 1. The mixer holds the synthesizer's sample and the player's from their
--    strobes, and sums them: 30000 and 10000 saturate to 32767, and
--    -30000 and -10000 to -32768; with the player's 0, the sum is the
--    synthesizer's alone, and a reset makes it 0.
-- 2. The 1-bit modulator gives as many 1s as the sample's offset over
--    65536: in 1024 cycles from a fresh start, 256 for -16384, 512 for
--    0, and 1023 or 1024 for 32767, and the right channel likewise.
-- 3. The I2S driver gives MCLK at an eighth of the clock and BICK at a
--    32nd, and a frame of 2048 cycles, LRCK high for the left channel.
--    The testbench reads SDTI at each rising edge of BICK, as the DAC
--    does, and checks that the first 16 bits of each half are the
--    sample, MSB first, and the other 16 are 0, in two frames with two
--    different samples, and that PDN goes high after the reset.
-- 4. A mixer with G_INTERP gets two ramps: the synthesizer's, 50 a sample
--    at a period of 1789 cycles, and the player's, -30 a sample at 1000,
--    and the right channels the negatives. The output must lie on the
--    sum of the two lines, a period late, as the interpolation computed
--    it some 15 to 45 cycles before, within 2. Then the strobes stop:
--    the output holds the last samples, also after the counters stop,
--    and a strobe then steps to its sample, as a held sample does.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;
   use ieee.math_real.all;

entity tb_snd is
end entity tb_snd;

architecture simulation of tb_snd is

   signal clk : std_logic := '0';
   signal rst : std_logic := '1';

   signal opm_valid : std_logic                     := '0';
   signal opm_left  : std_logic_vector(15 downto 0) := (others => '0');
   signal opm_right : std_logic_vector(15 downto 0) := (others => '0');
   signal pcm_valid : std_logic                     := '0';
   signal pcm_left  : std_logic_vector(15 downto 0) := (others => '0');
   signal pcm_right : std_logic_vector(15 downto 0) := (others => '0');
   signal mix_left  : std_logic_vector(15 downto 0);
   signal mix_right : std_logic_vector(15 downto 0);

   signal pdm_in_l : std_logic_vector(15 downto 0) := (others => '0');
   signal pdm_in_r : std_logic_vector(15 downto 0) := (others => '0');
   signal pdm_l    : std_logic;
   signal pdm_r    : std_logic;

   signal i2s_left  : std_logic_vector(15 downto 0) := X"1234";
   signal i2s_right : std_logic_vector(15 downto 0) := X"8765";
   signal mclk      : std_logic;
   signal bick      : std_logic;
   signal sdti      : std_logic;
   signal lrck      : std_logic;
   signal pdn_n     : std_logic;

   signal iopm_valid : std_logic                     := '0';
   signal iopm_left  : std_logic_vector(15 downto 0) := (others => '0');
   signal iopm_right : std_logic_vector(15 downto 0) := (others => '0');
   signal ipcm_valid : std_logic                     := '0';
   signal ipcm_left  : std_logic_vector(15 downto 0) := (others => '0');
   signal ipcm_right : std_logic_vector(15 downto 0) := (others => '0');
   signal imix_left  : std_logic_vector(15 downto 0);
   signal imix_right : std_logic_vector(15 downto 0);

   -- The cycles since the reset ended
   signal cycle : natural := 0;

   -- The tests of the mixer, the modulator, and the interpolation passed
   signal mix_done    : boolean := false;
   signal pdm_done    : boolean := false;
   signal interp_done : boolean := false;
   -- The interpolation's test asks p_ramps for the strobe after the stop
   signal restart : boolean := false;

   function s16 (n : integer) return std_logic_vector is
   begin
      return std_logic_vector(to_signed(n, 16));
   end function s16;

begin

   clk <= not clk after 5 ns;

   i_snd_mix : entity work.snd_mix
      port map (
         clk_i       => clk,
         rst_i       => rst,
         opm_valid_i => opm_valid,
         opm_left_i  => opm_left,
         opm_right_i => opm_right,
         pcm_valid_i => pcm_valid,
         pcm_left_i  => pcm_left,
         pcm_right_i => pcm_right,
         left_o      => mix_left,
         right_o     => mix_right
      ); -- i_snd_mix

   i_snd_mix_interp : entity work.snd_mix
      generic map (
         G_INTERP => true
      )
      port map (
         clk_i       => clk,
         rst_i       => rst,
         opm_valid_i => iopm_valid,
         opm_left_i  => iopm_left,
         opm_right_i => iopm_right,
         pcm_valid_i => ipcm_valid,
         pcm_left_i  => ipcm_left,
         pcm_right_i => ipcm_right,
         left_o      => imix_left,
         right_o     => imix_right
      ); -- i_snd_mix_interp

   i_snd_pdm : entity work.snd_pdm
      port map (
         clk_i   => clk,
         left_i  => pdm_in_l,
         right_i => pdm_in_r,
         left_o  => pdm_l,
         right_o => pdm_r
      ); -- i_snd_pdm

   i_snd_i2s : entity work.snd_i2s
      port map (
         clk_i   => clk,
         rst_i   => rst,
         left_i  => i2s_left,
         right_i => i2s_right,
         mclk_o  => mclk,
         bick_o  => bick,
         sdti_o  => sdti,
         lrck_o  => lrck,
         pdn_n_o => pdn_n
      ); -- i_snd_i2s


   p_mix : process
      procedure strobe (
         opm   : boolean;
         left  : integer;
         right : integer
      ) is
      begin
         if opm then
            opm_left  <= s16(left);
            opm_right <= s16(right);
            opm_valid <= '1';
         else
            pcm_left  <= s16(left);
            pcm_right <= s16(right);
            pcm_valid <= '1';
         end if;
         wait until rising_edge(clk);
         opm_valid <= '0';
         pcm_valid <= '0';
         opm_left  <= s16(1);              -- not held without a strobe
         pcm_left  <= s16(1);
         wait until rising_edge(clk);
         wait until rising_edge(clk);
      end procedure strobe;

      procedure expect (
         left  : integer;
         right : integer
      ) is
      begin
         assert mix_left = s16(left) and mix_right = s16(right)
            report "tb_snd: the mix is " & integer'image(to_integer(signed(mix_left))) & ", " &
                   integer'image(to_integer(signed(mix_right))) & ", not " &
                   integer'image(left) & ", " & integer'image(right)
            severity failure;
      end procedure expect;

   begin
      wait until rising_edge(clk);
      wait until rising_edge(clk);
      rst <= '0';
      wait until rising_edge(clk);
      wait until rising_edge(clk);
      expect(0, 0);
      strobe(true, 30000, -30000);
      expect(30000, -30000);
      strobe(false, 10000, -10000);
      expect(32767, -32768);
      strobe(false, -40, 40);
      expect(29960, -29960);
      strobe(false, 0, 0);
      expect(30000, -30000);
      rst <= '1';
      wait until rising_edge(clk);
      rst <= '0';
      wait until rising_edge(clk);
      wait until rising_edge(clk);
      expect(0, 0);
      report "tb_snd: the mixer passes";
      mix_done <= true;
      wait;
   end process p_mix;


   p_pdm : process
      variable ones_l : natural;
      variable ones_r : natural;

      procedure count (
         left  : integer;
         right : integer
      ) is
      begin
         pdm_in_l <= s16(left);
         pdm_in_r <= s16(right);
         wait until rising_edge(clk);
         wait until rising_edge(clk);
         ones_l := 0;
         ones_r := 0;
         for i in 1 to 1024 loop
            wait until rising_edge(clk);
            if pdm_l = '1' then
               ones_l := ones_l + 1;
            end if;
            if pdm_r = '1' then
               ones_r := ones_r + 1;
            end if;
         end loop;
      end procedure count;

   begin
      wait for 100 ns;
      count(-16384, 0);
      assert ones_l = 256 and ones_r = 512
         report "tb_snd: the modulator gives " & natural'image(ones_l) & " and " &
                natural'image(ones_r) & " 1s of 1024, not 256 and 512"
         severity failure;
      count(32767, -32768);
      assert ones_l >= 1023 and ones_r <= 1
         report "tb_snd: the modulator gives " & natural'image(ones_l) & " and " &
                natural'image(ones_r) & " 1s of 1024 at full scale"
         severity failure;
      report "tb_snd: the modulator passes";
      pdm_done <= true;
      wait;
   end process p_pdm;


   p_cycle : process (clk)
   begin
      if rising_edge(clk) then
         if rst = '0' then
            cycle <= cycle + 1;
         end if;
      end if;
   end process p_cycle;


   -- The two sources of the interpolation: N samples each, n * step at
   -- cycle C_START + n * period, then no more strobes
   p_ramps : process
      constant C_START : natural := 100;
      constant C_N     : natural := 40;
      variable opm_n_v : natural := 0;
      variable pcm_n_v : natural := 0;
   begin
      wait until rising_edge(clk);
      iopm_valid <= '0';
      ipcm_valid <= '0';
      if opm_n_v < C_N and cycle = C_START + opm_n_v * 1789 then
         iopm_left  <= s16(opm_n_v * 50);
         iopm_right <= s16(-opm_n_v * 50);
         iopm_valid <= '1';
         opm_n_v    := opm_n_v + 1;
      end if;
      if pcm_n_v < C_N and cycle = C_START + pcm_n_v * 1000 then
         ipcm_left  <= s16(-pcm_n_v * 30);
         ipcm_right <= s16(pcm_n_v * 30);
         ipcm_valid <= '1';
         pcm_n_v    := pcm_n_v + 1;
      end if;
      if opm_n_v = C_N and pcm_n_v = C_N then
         wait until rising_edge(clk);
         iopm_valid <= '0';
         ipcm_valid <= '0';
         wait until restart;
         wait until rising_edge(clk);
         iopm_left  <= s16(1000);
         iopm_right <= s16(-1000);
         iopm_valid <= '1';
         wait until rising_edge(clk);
         iopm_valid <= '0';
         wait;
      end if;
   end process p_ramps;


   p_interp : process
      constant C_START : real := 100.0;
      constant C_N     : real := 40.0;
      variable lo_v    : real;
      variable hi_v    : real;
      variable got_v   : integer;
      variable worst_v : real := 0.0;

      -- A ramp's value, as the line between its samples computes it at
      -- cycle c, a period late: step * (c - start) / period - step,
      -- within 0 and step * (N - 1)
      function line (
         c      : real;
         step   : real;
         period : real
      ) return real is
         variable n_v : real;
      begin
         n_v := (c - C_START + 1.0) / period - 1.0;
         if n_v < 0.0 then
            n_v := 0.0;
         elsif n_v > C_N - 1.0 then
            n_v := C_N - 1.0;
         end if;
         return step * n_v;
      end function line;

      -- The sum of the two ramps at cycle c, the bounds over the cycles of
      -- c - 45 to c - 15
      procedure bounds (
         c    : integer;
         sign : real
      ) is
         variable a_v : real;
         variable b_v : real;
      begin
         -- Each ramp is monotonic, but their sum need not be: the bounds
         -- add each ramp's own.
         a_v  := sign * line(real(c - 45), 50.0, 1789.0);
         b_v  := sign * line(real(c - 15), 50.0, 1789.0);
         lo_v := realmin(a_v, b_v);
         hi_v := realmax(a_v, b_v);
         a_v  := sign * line(real(c - 45), -30.0, 1000.0);
         b_v  := sign * line(real(c - 15), -30.0, 1000.0);
         lo_v := lo_v + realmin(a_v, b_v) - 2.0;
         hi_v := hi_v + realmax(a_v, b_v) + 2.0;
      end procedure bounds;

      procedure check (
         got  : std_logic_vector(15 downto 0);
         sign : real;
         name : string
      ) is
      begin
         got_v := to_integer(signed(got));
         bounds(cycle, sign);
         assert real(got_v) >= lo_v and real(got_v) <= hi_v
            report "tb_snd: the interpolated " & name & " is " & integer'image(got_v) &
                   " at cycle " & integer'image(cycle) & ", not within " &
                   integer'image(integer(lo_v)) & " and " & integer'image(integer(hi_v))
            severity failure;
      end procedure check;

      procedure expect (
         left  : integer;
         right : integer
      ) is
      begin
         assert imix_left = s16(left) and imix_right = s16(right)
            report "tb_snd: the interpolated mix is " & integer'image(to_integer(signed(imix_left))) &
                   ", " & integer'image(to_integer(signed(imix_right))) & ", not " &
                   integer'image(left) & ", " & integer'image(right)
            severity failure;
      end procedure expect;

   begin
      wait until rst = '0';
      -- The two ramps, and a while after their last samples
      while cycle < 100 + 39 * 1789 + 2 * 1789 loop
         wait until rising_edge(clk);
         check(imix_left, 1.0, "left");
         check(imix_right, -1.0, "right");
      end loop;
      -- They hold their last samples, 1950 and -1170, also after the
      -- counters stop at 2**18 cycles
      expect(780, -780);
      wait for 2700 us;
      expect(780, -780);
      -- A strobe now steps to its sample.
      restart <= true;
      for i in 1 to 55 loop
         wait until rising_edge(clk);
      end loop;
      expect(-170, 170);
      for i in 1 to 2000 loop
         wait until rising_edge(clk);
      end loop;
      expect(-170, 170);
      report "tb_snd: the interpolation passes";
      interp_done <= true;
      wait;
   end process p_interp;


   p_i2s : process
      variable left_v  : std_logic_vector(31 downto 0);
      variable right_v : std_logic_vector(31 downto 0);
      variable t0_v    : time;

      -- The 32 bits of one half of a frame, read at BICK's rising edges
      procedure half (
         lr   : std_logic;
         bits : out std_logic_vector(31 downto 0)
      ) is
      begin
         for i in 31 downto 0 loop
            wait until rising_edge(bick);
            assert lrck = lr
               report "tb_snd: LRCK is not " & std_logic'image(lr) & " at bit " & integer'image(i)
               severity failure;
            bits(i) := sdti;
         end loop;
      end procedure half;

   begin
      wait until rst = '0';
      wait until rising_edge(clk);
      wait until rising_edge(clk);
      assert pdn_n = '1'
         report "tb_snd: PDN is low after the reset"
         severity failure;

      -- MCLK: 4 cycles high, 4 low
      wait until rising_edge(mclk);
      t0_v := now;
      wait until falling_edge(mclk);
      assert now - t0_v = 40 ns
         report "tb_snd: MCLK is high for " & time'image(now - t0_v) & ", not 4 cycles"
         severity failure;
      wait until rising_edge(mclk);
      assert now - t0_v = 80 ns
         report "tb_snd: MCLK's period is " & time'image(now - t0_v) & ", not 8 cycles"
         severity failure;

      for frame in 1 to 2 loop
         -- The start of a frame: LRCK rises
         wait until rising_edge(lrck);
         half('1', left_v);
         half('0', right_v);
         assert left_v = i2s_left & X"0000" and right_v = i2s_right & X"0000"
            report "tb_snd: the frame has " & to_hstring(left_v) & " and " & to_hstring(right_v)
            severity failure;
         i2s_left  <= X"7FFF";
         i2s_right <= X"0001";
      end loop;
      report "tb_snd: the I2S driver passes";
      if not (mix_done and pdm_done and interp_done) then
         wait until mix_done and pdm_done and interp_done;
      end if;
      report "tb_snd: done";
      std.env.finish;
   end process p_i2s;

end architecture simulation;
