-- The part of the top level that is the same on all MEGA65 boards: the clock
-- and reset, the keyboard, the system (src/system.vhd: the NiceMon system and
-- the text display of its screen, with the UART), and the video outputs. The
-- keyboard types into the same input as the UART, and MEGA+HELP toggles the
-- on-board debugger (src/kbd_m65_toggle.vhd, doc/DEBUGGER.md).
-- The keyboard's power LED is green, and its drive LED is green while the
-- core runs, like the user LED.
--
-- The screen is shown as 80x32 characters (src/video/text.vhd) at 1280x1024
-- @ 60 Hz, on the VGA connector and on the HDMI connector. The video, the
-- video DAC, and the HDMI output are as in MandelbrotMEGA65's mega65.vhd:
-- * The VGA output goes through a video DAC with 8 bits per color. The DAC
--   samples on the rising edge of its clock, which is the VGA clock
--   inverted, so in the middle of each pixel. The color and the sync
--   signals are registered in the IOBs, so they all change at the same time,
--   half a clock cycle (4.6 ns) before the DAC samples them.
-- * The HDMI output is HDMI, with the sound, or with G_HDMI_AUDIO false
--   DVI, with neither sound nor InfoFrames. vga_to_hdmi.vhd (in hdmi/, from
--   The Tyto Project) encodes the picture to TMDS symbols, and the
--   serializers send them with the TMDS clock (540 MHz, on both edges).
-- The clocks of the video come from their own MMCM (video_clk.vhd).
--
-- The FPGA's XADC converts its temperature without end, and its samples
-- are the source of noise of the generator of random numbers
-- (synth/common/xadc_noise.vhd, issue #230).
--
-- The Ethernet PHY (U4 = KSZ8081RNDCA) gets its 50 MHz clock from the
-- FPGA, from clk_rst.vhd through an ODDR, and is held in reset as long as
-- the system is: at least 10 ms after the clock starts, which is more than
-- the PHY needs. It then runs with its reset defaults, and negotiates the
-- link on its own. Its RMII pins go to system.vhd, to the Ethernet station
-- there (src/eth/eth.vhd), whose MAC address after reset is G_ETH_MAC, of
-- the board: 02:4E:49:43:45:03 on the R3, and 02:4E:49:43:45:06 on the R6
-- (#124).
--
-- The two SD card slots go to system.vhd in SPI mode: slot 0 is the
-- microSD slot at the back, and slot 1 the full-size slot underneath,
-- whose card detect and write protect G_SD_DETECT may leave out, as the R3
-- needs (#56). The cards' power is always on.
--
-- The I2C bus of FPGA_SCL and FPGA_SDA, which the board pulls up, goes to
-- the I2C master of system.vhd (src/i2c.vhd), open drain: a pin is low
-- while the master's output is 0, and released while it is 1. Its chips
-- are the real-time clock, the R3's ISL12020M at 0x6F or the R6's
-- RV-3032-C7 at 0x51, which the ROM reads at its start (#105), and
-- EEPROMs, which nothing uses.
--
-- The two joystick ports go to system.vhd (#277), port A as joystick 1
-- and port B as joystick 2. Each line has a pull-up on the board, and a
-- closed switch pulls it low. Two registers synchronize the lines, the
-- first in the I/O tile, and nothing debounces them (DEVICES.md section
-- 14). Port B's lines come through one half of a buffer, U9, whose other
-- half drives ATN and RESET of the serial bus, MOTEB and DRVSB of the
-- floppy drives, and two clocks of the expansion port from pins of the
-- FPGA. These are at rest here, as Vivado pulls an unused pin low, and a
-- low RESET would hold the drives on the serial bus in reset. The R6
-- enables the buffer, and the R3 has it on always.
--
-- The sound of system.vhd, the synthesizer and the sample player mixed
-- (#176), plays on the board's audio outputs, which differ between the
-- boards, so both are here, and the board's top level takes its own:
-- * The R3's jack has an RC filter on PWM_L and PWM_R, which a 1-bit
--   modulator drives (src/snd/snd_pdm.vhd), as MiSTer2MEGA65 drives it.
--   The SSM2518 on the R3's I2S pins, a speaker's amplifier, is unused.
-- * The R6's audio DAC, an AK4432VT, takes the samples over I2S
--   (src/snd/snd_i2s.vhd), with its reset defaults. Its control pins are
--   pins of the FPGA of their own, not on the I2C bus above: I2CFIL is
--   low, and SCL and SDA are left alone, as MiSTer2MEGA65 leaves them.
-- * HDMI carries the sound too (#182), at 48 kHz, as vga_to_hdmi.vhd's
--   audio sample packets in the blanking. 1280x1024 is not a CEA-861
--   video mode, so its AVI InfoFrame has a VIC of 0, which many displays
--   accept, as with MiSTer2MEGA65's cores. A display that rejects it
--   needs a build with G_HDMI_AUDIO false, plain DVI. The sample clock is
--   an enable of the system clock, 48000 times a second on average, which
--   takes the mixer's samples; the ACR packets tell the display the rate
--   as N = 6144 and CTS = 108000, the TMDS clock's cycles in N / 128 of a
--   sample, which is exact, as the system clock and the video clock come
--   from the same oscillator (video_clk.vhd). The mixer interpolates its
--   sources on the MEGA65 (src/snd/snd_mix.vhd, #181), as both the DAC
--   and HDMI take its output at rates of their own.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

library unisim;
   use unisim.vcomponents.all;

library work;
   use work.video_pkg.all;
   use work.types_pkg.all;

entity mega65 is
   generic (
      -- The ROM that the core boots from, a .bin file, or "" for a build without a
      -- ROM, whose core waits for the debug link (see src/nicemon.vhd)
      G_ROM_FILE   : string                        := "";
      -- Bit i is '1' when slot i's card detect and write protect are wired,
      -- which slot 1 of the R3 lacks (src/system.vhd)
      G_SD_DETECT  : std_logic_vector(1 downto 0)  := "11";
      -- The Ethernet station's MAC address after reset, one for each board,
      -- so that an R3 and an R6 on one network differ (src/system.vhd)
      G_ETH_MAC    : std_logic_vector(47 downto 0) := X"024E49434506";
      -- The sound on HDMI; false sends plain DVI, for a display that
      -- rejects HDMI's packets with a mode of no VIC
      G_HDMI_AUDIO : boolean                      := true
   );
   port (
      clk_i           : in  std_logic; -- 100 MHz
      reset_button_i  : in  std_logic; -- active high
      uart_rxd_i      : in  std_logic;
      uart_txd_o      : out std_logic;
      kb_io0_o        : out std_logic; -- clock to the keyboard
      kb_io1_o        : out std_logic; -- data to the keyboard
      kb_io2_i        : in  std_logic; -- data from the keyboard
      led_o           : out std_logic; -- on while the core runs

      -- VGA via the video DAC
      vga_red_o       : out std_logic_vector(7 downto 0);
      vga_green_o     : out std_logic_vector(7 downto 0);
      vga_blue_o      : out std_logic_vector(7 downto 0);
      vga_hs_o        : out std_logic;
      vga_vs_o        : out std_logic;
      vdac_clk_o      : out std_logic;
      vdac_sync_n_o   : out std_logic;
      vdac_blank_n_o  : out std_logic;

      -- HDMI
      tmds_data_p_o   : out std_logic_vector(2 downto 0);
      tmds_data_n_o   : out std_logic_vector(2 downto 0);
      tmds_clk_p_o    : out std_logic;
      tmds_clk_n_o    : out std_logic;

      -- Ethernet, RMII
      eth_clk_o       : out std_logic;
      eth_rst_n_o     : out std_logic;
      eth_rxd_i       : in  std_logic_vector(1 downto 0);
      eth_crs_dv_i    : in  std_logic;
      eth_rxer_i      : in  std_logic;
      eth_txd_o       : out std_logic_vector(1 downto 0);
      eth_tx_en_o     : out std_logic;

      -- The SD card slots in SPI mode (src/system.vhd): slot 0 the microSD
      -- slot at the back, slot 1 the full-size slot underneath
      sd_clk_o        : out std_logic_vector(1 downto 0);
      sd_cmd_o        : out std_logic_vector(1 downto 0);
      sd_dat3_o       : out std_logic_vector(1 downto 0);
      sd_dat0_i       : in  std_logic_vector(1 downto 0);
      sd_cd_n_i       : in  std_logic_vector(1 downto 0);
      sd_wp_i         : in  std_logic; -- slot 1's

      -- The I2C bus of the real-time clock (src/system.vhd), FPGA_SCL and
      -- FPGA_SDA, open drain
      i2c_scl_io      : inout std_logic;
      i2c_sda_io      : inout std_logic;

      -- The joystick ports' lines, low while a switch is closed: up, down,
      -- left, right, and fire from bit 0. Port A is joystick 1, and port B
      -- joystick 2 (mega65.vhd).
      joy_a_n_i       : in  std_logic_vector(4 downto 0);
      joy_b_n_i       : in  std_logic_vector(4 downto 0);

      -- Lines of the serial bus, the floppy drives, and the expansion port
      -- at rest, as they share port B's buffer (mega65.vhd)
      iec_atn_n_o     : out std_logic;
      iec_reset_n_o   : out std_logic;
      fdd_moteb_n_o   : out std_logic;
      fdd_drvsb_n_o   : out std_logic;
      cart_dotclock_o : out std_logic;
      cart_phi2_o     : out std_logic;

      -- The sound: the R3's jack, through its RC filters, and the R6's
      -- audio DAC, over I2S
      pwm_l_o         : out std_logic;
      pwm_r_o         : out std_logic;
      audio_mclk_o    : out std_logic;
      audio_bick_o    : out std_logic;
      audio_sdti_o    : out std_logic;
      audio_lrclk_o   : out std_logic;
      audio_pdn_n_o   : out std_logic
   );
end entity mega65;

architecture synthesis of mega65 is

   constant C_CLOCK_HZ : natural := 100_000_000;

   signal clk     : std_logic;
   signal rst     : std_logic;
   signal running : std_logic;

   -- The sound's samples, mixed
   signal snd_left  : std_logic_vector(15 downto 0);
   signal snd_right : std_logic_vector(15 downto 0);

   -- The XADC's samples, the source of noise (xadc_noise.vhd)
   signal noise : std_logic_vector(31 downto 0);

   -- HDMI's audio: 48 kHz, and the clock regeneration's N and CTS for the
   -- TMDS clock of 108 MHz, so that 128 * 48000 / N = 1000 ACR strobes a
   -- second, one every 48 samples
   constant C_PCM_HZ  : natural := 48_000;
   constant C_PCM_N   : natural := 6144;
   constant C_PCM_CTS : natural := 108_000;
   constant C_PCM_ACR : natural := 128 * C_PCM_HZ / C_PCM_N;

   signal pcm_acc   : natural range 0 to C_CLOCK_HZ - 1                := 0;
   signal pcm_count : natural range 0 to C_PCM_HZ / C_PCM_ACR - 1     := 0;
   signal pcm_clken : std_logic                                       := '0';
   signal pcm_acr   : std_logic                                       := '0';
   signal hdmi_dvi  : std_logic;

   constant C_GREEN : std_logic_vector(23 downto 0) := X"00FF00";

   signal kbd_matrix : std_logic_vector(79 downto 0);
   signal kbd_valid  : std_logic;
   signal kbd_ready  : std_logic;
   signal kbd_data   : std_logic_vector(7 downto 0);
   signal kbd_toggle : std_logic;
   signal kbd_keys   : std_logic_vector(255 downto 0);
   signal drive_rgb  : std_logic_vector(23 downto 0);

   signal led_reg : std_logic := '0';

   -- The joystick ports' lines, B above A, the first register in the IOB,
   -- and the switches, 1 while closed
   signal joy_n_meta : std_logic_vector(9 downto 0) := (others => '1');
   signal joy_n_sync : std_logic_vector(9 downto 0) := (others => '1');
   signal joy        : std_logic_vector(9 downto 0);

   attribute async_reg : string;
   attribute async_reg of joy_n_meta : signal is "TRUE";
   attribute async_reg of joy_n_sync : signal is "TRUE";

   -- The I2C master's outputs: 0 pulls a pin low, 1 releases it
   signal i2c_scl : std_logic;
   signal i2c_sda : std_logic;
   -- The pins' levels
   signal i2c_scl_in : std_logic;
   signal i2c_sda_in : std_logic;

   constant C_VIDEO : t_video_mode := C_VIDEO_1280X1024;

   signal vga_clk   : std_logic;
   signal vga_rst   : std_logic;
   signal tmds_clk  : std_logic;
   signal vga_hs    : std_logic;
   signal vga_vs    : std_logic;
   signal vga_de    : std_logic;
   signal vga_red   : std_logic_vector(7 downto 0);
   signal vga_green : std_logic_vector(7 downto 0);
   signal vga_blue  : std_logic_vector(7 downto 0);

   -- The TMDS symbols of the three HDMI data channels
   signal hdmi_tmds : slv_9_0_t(0 to 2);

   -- The registers of the outputs to the DAC, in the IOBs (IOB TRUE on their
   -- ports, in mega65.xdc). keep stops synthesis from merging equal color
   -- registers, which could then not all be in the IOBs.
   signal vdac_red_r   : std_logic_vector(7 downto 0);
   signal vdac_green_r : std_logic_vector(7 downto 0);
   signal vdac_blue_r  : std_logic_vector(7 downto 0);
   signal vdac_hs_r    : std_logic;
   signal vdac_vs_r    : std_logic;

   attribute keep : string;
   attribute keep of vdac_red_r   : signal is "true";
   attribute keep of vdac_green_r : signal is "true";
   attribute keep of vdac_blue_r  : signal is "true";

   signal eth_clk     : std_logic;
   signal eth_pin_clk : std_logic;
   signal eth_rst     : std_logic;

   -- The PHY's reset, in the IOB (IOB TRUE on its port, in mega65.xdc)
   signal eth_rst_n_r : std_logic := '0';

begin

   i_clk_rst : entity work.clk_rst
      port map (
         sys_clk_i      => clk_i,
         reset_button_i => reset_button_i,
         clk_o          => clk,
         rst_o          => rst,
         eth_clk_o      => eth_clk,
         eth_pin_clk_o  => eth_pin_clk,
         eth_rst_o      => eth_rst
      ); -- i_clk_rst

   p_led : process (clk)
   begin
      if rising_edge(clk) then
         led_reg <= running;
      end if;
   end process p_led;

   led_o <= led_reg;

   p_joy : process (clk)
   begin
      if rising_edge(clk) then
         joy_n_meta <= joy_b_n_i & joy_a_n_i;
         joy_n_sync <= joy_n_meta;
      end if;
   end process p_joy;

   joy <= not joy_n_sync;

   iec_atn_n_o     <= '1';
   iec_reset_n_o   <= '1';
   fdd_moteb_n_o   <= '1';
   fdd_drvsb_n_o   <= '1';
   cart_dotclock_o <= '0';
   cart_phi2_o     <= '0';

   drive_rgb <= C_GREEN when running = '1' else X"000000";

   i_kbd_m65 : entity work.kbd_m65
      generic map (
         G_CLOCK_HZ => C_CLOCK_HZ
      )
      port map (
         clk_i       => clk,
         rst_i       => rst,
         matrix_o    => kbd_matrix,
         power_rgb_i => C_GREEN,
         drive_rgb_i => drive_rgb,
         kb_clk_o    => kb_io0_o,
         kb_data_o   => kb_io1_o,
         kb_data_i   => kb_io2_i
      ); -- i_kbd_m65

   i_kbd_m65_ascii : entity work.kbd_m65_ascii
      generic map (
         G_CLOCK_HZ => C_CLOCK_HZ
      )
      port map (
         clk_i        => clk,
         rst_i        => rst,
         matrix_i     => kbd_matrix,
         data_valid_o => kbd_valid,
         data_ready_i => kbd_ready,
         data_o       => kbd_data
      ); -- i_kbd_m65_ascii

   i_kbd_m65_toggle : entity work.kbd_m65_toggle
      generic map (
         G_CLOCK_HZ => C_CLOCK_HZ
      )
      port map (
         clk_i    => clk,
         rst_i    => rst,
         matrix_i => kbd_matrix,
         toggle_o => kbd_toggle
      ); -- i_kbd_m65_toggle

   i_kbd_m65_keys : entity work.kbd_m65_keys
      port map (
         clk_i    => clk,
         rst_i    => rst,
         matrix_i => kbd_matrix,
         keys_o   => kbd_keys
      ); -- i_kbd_m65_keys


   i_video_clk : entity work.video_clk
      port map (
         sys_clk_i  => clk_i,
         vga_clk_o  => vga_clk,
         vga_rst_o  => vga_rst,
         tmds_clk_o => tmds_clk
      ); -- i_video_clk


   i_xadc_noise : entity work.xadc_noise
      port map (
         clk_i    => clk,
         sample_o => noise
      ); -- i_xadc_noise

   i_system : entity work.system
      generic map (
         G_CLOCK_HZ      => C_CLOCK_HZ,
         G_ROM_FILE      => G_ROM_FILE,
         G_ROM_ADDR_BITS => 16,
         G_RAM_ADDR_BITS => 17,
         G_SCR_ADDR_BITS => 15,
         G_VIDEO         => C_VIDEO,
         G_SD_SLOTS      => 2,
         G_SD_DETECT     => G_SD_DETECT,
         G_ETH_MAC       => G_ETH_MAC,
         G_I2C           => true,
         G_SOUND         => 2,
         G_SOUND_INTERP  => true
      )
      port map (
         clk_i        => clk,
         rst_i        => rst,
         uart_rxd_i   => uart_rxd_i,
         uart_txd_o   => uart_txd_o,
         kbd_valid_i  => kbd_valid,
         kbd_ready_o  => kbd_ready,
         kbd_data_i   => kbd_data,
         running_o    => running,
         dbg_toggle_i => kbd_toggle,
         kbd_keys_i   => kbd_keys,
         joy_i        => joy,
         eth_clk_i    => eth_clk,
         eth_rst_i    => eth_rst,
         eth_rxd_i    => eth_rxd_i,
         eth_crs_dv_i => eth_crs_dv_i,
         eth_rx_er_i  => eth_rxer_i,
         eth_txd_o    => eth_txd_o,
         eth_tx_en_o  => eth_tx_en_o,
         sd_clk_o     => sd_clk_o,
         sd_cmd_o     => sd_cmd_o,
         sd_dat3_o    => sd_dat3_o,
         sd_dat0_i    => sd_dat0_i,
         sd_cd_n_i    => sd_cd_n_i,
         sd_wp_i      => sd_wp_i & '0',
         sd_pwr_n_o   => open,
         i2c_scl_o    => i2c_scl,
         i2c_sda_o    => i2c_sda,
         i2c_scl_i    => i2c_scl_in,
         i2c_sda_i    => i2c_sda_in,
         snd_left_o   => snd_left,
         snd_right_o  => snd_right,
         noise_i      => noise,
         vga_clk_i    => vga_clk,
         vga_hs_o     => vga_hs,
         vga_vs_o     => vga_vs,
         vga_de_o     => vga_de,
         vga_red_o    => vga_red,
         vga_green_o  => vga_green,
         vga_blue_o   => vga_blue
      ); -- i_system

   -- The pins are open drain: each buffer drives 0 while the master's
   -- register, its enable, is 0. The buffers are instantiated with their
   -- data tied to 0, as an inferred one takes the register for its data
   -- too, and then the register cannot be in the I/O tile. IOBUF is a
   -- Xilinx primitive, named as in Xilinx's documentation.
-- vsg_off
   i_scl_iobuf : IOBUF
      port map (
         I  => '0',
         T  => i2c_scl,
         O  => i2c_scl_in,
         IO => i2c_scl_io
      ); -- i_scl_iobuf

   i_sda_iobuf : IOBUF
      port map (
         I  => '0',
         T  => i2c_sda,
         O  => i2c_sda_in,
         IO => i2c_sda_io
      ); -- i_sda_iobuf
-- vsg_on


   ---------------------------------------------------------------------------
   -- The sound: the R3's jack and the R6's DAC
   ---------------------------------------------------------------------------

   i_snd_pdm : entity work.snd_pdm
      port map (
         clk_i   => clk,
         left_i  => snd_left,
         right_i => snd_right,
         left_o  => pwm_l_o,
         right_o => pwm_r_o
      ); -- i_snd_pdm

   i_snd_i2s : entity work.snd_i2s
      port map (
         clk_i   => clk,
         rst_i   => rst,
         left_i  => snd_left,
         right_i => snd_right,
         mclk_o  => audio_mclk_o,
         bick_o  => audio_bick_o,
         sdti_o  => audio_sdti_o,
         lrck_o  => audio_lrclk_o,
         pdn_n_o => audio_pdn_n_o
      ); -- i_snd_i2s


   ---------------------------------------------------------------------------
   -- The video DAC
   ---------------------------------------------------------------------------

   p_vdac : process (vga_clk)
   begin
      if rising_edge(vga_clk) then
         vdac_red_r   <= vga_red;
         vdac_green_r <= vga_green;
         vdac_blue_r  <= vga_blue;
         vdac_hs_r    <= vga_hs;
         vdac_vs_r    <= vga_vs;
      end if;
   end process p_vdac;

   vga_red_o   <= vdac_red_r;
   vga_green_o <= vdac_green_r;
   vga_blue_o  <= vdac_blue_r;
   vga_hs_o    <= vdac_hs_r;
   vga_vs_o    <= vdac_vs_r;

   -- The DAC's clock is low in the first half of the VGA clock cycle and high
   -- in the second, the VGA clock inverted. ODDR is a Xilinx primitive, named
   -- as in Xilinx's documentation.
-- vsg_off
   i_vdac_clk : ODDR
      generic map (
         DDR_CLK_EDGE => "SAME_EDGE",
         INIT         => '0',
         SRTYPE       => "SYNC"
      )
      port map (
         Q  => vdac_clk_o,
         C  => vga_clk,
         CE => '1',
         D1 => '0',
         D2 => '1',
         R  => '0',
         S  => '0'
      ); -- i_vdac_clk
-- vsg_on

   vdac_sync_n_o  <= '0';  -- No sync on green
   vdac_blank_n_o <= '1';  -- The color is black outside the visible area


   ---------------------------------------------------------------------------
   -- HDMI, with the sound
   ---------------------------------------------------------------------------

   -- The sample clock: an enable of the system clock, 48000 times a second
   -- on average, by an accumulator that adds 48000 a cycle and wraps at
   -- C_CLOCK_HZ. The ACR strobe is high for the first half of every 48
   -- samples; vga_to_hdmi takes its rising edge into the video clock's
   -- domain. A register drives it, so that it has no glitch.
   p_pcm : process (clk)
   begin
      if rising_edge(clk) then
         pcm_clken <= '0';
         if pcm_acc >= C_CLOCK_HZ - C_PCM_HZ then
            pcm_acc   <= pcm_acc + C_PCM_HZ - C_CLOCK_HZ;
            pcm_clken <= '1';
            if pcm_count = C_PCM_HZ / C_PCM_ACR - 1 then
               pcm_count <= 0;
            else
               pcm_count <= pcm_count + 1;
            end if;
         else
            pcm_acc <= pcm_acc + C_PCM_HZ;
         end if;

         pcm_acr <= '0';
         if pcm_count < C_PCM_HZ / C_PCM_ACR / 2 then
            pcm_acr <= '1';
         end if;

         if rst = '1' then
            pcm_acc   <= 0;
            pcm_count <= 0;
            pcm_clken <= '0';
            pcm_acr   <= '0';
         end if;
      end if;
   end process p_pcm;

   hdmi_dvi <= '0' when G_HDMI_AUDIO else
               '1';

   -- vic is 0, as 1280x1024 is not a CEA-861 video mode, and aspect is "00",
   -- no data. vga_hs and vga_vs already have the output polarity, so the
   -- polarity inputs are tied to '1', which passes them through unchanged.
   -- The audio's side runs on the system clock, and vga_to_hdmi takes its
   -- samples into the video clock's domain.
   i_vga_to_hdmi : entity work.vga_to_hdmi
      port map (
         select_44100 => '0',
         dvi          => hdmi_dvi,
         vic          => X"00",
         aspect       => "00",
         pix_rep      => '0',
         vs_pol       => '1',
         hs_pol       => '1',
         vga_rst      => vga_rst,
         vga_clk      => vga_clk,
         vga_vs       => vga_vs,
         vga_hs       => vga_hs,
         vga_de       => vga_de,
         vga_r        => vga_red,
         vga_g        => vga_green,
         vga_b        => vga_blue,
         pcm_rst      => rst,
         pcm_clk      => clk,
         pcm_clken    => pcm_clken,
         pcm_l        => snd_left,
         pcm_r        => snd_right,
         pcm_acr      => pcm_acr,
         pcm_n        => std_logic_vector(to_unsigned(C_PCM_N, 20)),
         pcm_cts      => std_logic_vector(to_unsigned(C_PCM_CTS, 20)),
         tmds         => hdmi_tmds
      ); -- i_vga_to_hdmi

   gen_hdmi_data : for i in 0 to 2 generate

      i_hdmi_data : entity work.serialiser_10to1_selectio
         port map (
            rst    => vga_rst,
            clk    => vga_clk,
            clk_x5 => tmds_clk,
            d      => hdmi_tmds(i),
            out_p  => tmds_data_p_o(i),
            out_n  => tmds_data_n_o(i)
         ); -- i_hdmi_data

   end generate gen_hdmi_data;

   -- The HDMI clock is the VGA clock: five ones and five zeros per pixel.
   i_hdmi_clk : entity work.serialiser_10to1_selectio
      port map (
         rst    => vga_rst,
         clk    => vga_clk,
         clk_x5 => tmds_clk,
         d      => "0000011111",
         out_p  => tmds_clk_p_o,
         out_n  => tmds_clk_n_o
      ); -- i_hdmi_clk


   ---------------------------------------------------------------------------
   -- The Ethernet PHY
   ---------------------------------------------------------------------------

   -- The PHY's clock is the early copy of the Ethernet clock (clk_rst.vhd),
   -- forwarded through an ODDR, so it leaves the clock network only in the
   -- IOB.
-- vsg_off
   i_eth_clk : ODDR
      generic map (
         DDR_CLK_EDGE => "SAME_EDGE",
         INIT         => '0',
         SRTYPE       => "SYNC"
      )
      port map (
         Q  => eth_clk_o,
         C  => eth_pin_clk,
         CE => '1',
         D1 => '1',
         D2 => '0',
         R  => '0',
         S  => '0'
      ); -- i_eth_clk
-- vsg_on

   p_eth_rst : process (eth_clk)
   begin
      if rising_edge(eth_clk) then
         eth_rst_n_r <= not eth_rst;
      end if;
   end process p_eth_rst;

   eth_rst_n_o <= eth_rst_n_r;

end architecture synthesis;
