-- The top level for the MEGA65 R3 and R3A boards. On these boards the reset
-- button is not wired to the FPGA, but to the MAX10, a small FPGA on the
-- board, which sends it to the FPGA over a serial link. max10.vhd drives the
-- link, clocked by the 100 MHz board clock. Its reset output is low (active)
-- only once the button has been pressed for 256 clock cycles. clk_rst.vhd
-- synchronizes it, so the button resets the system as on the R6.
--
-- The HDMI level shifter (U10 = TPD12S016) differs from the R6's: the +5V
-- supply of the HDMI connector (CT_HPD) and the output enable of the level
-- shifter (LS_OE, active high) are switched on, as in MandelbrotMEGA65's
-- mega65_r3.vhd and the MiSTer2MEGA65 framework.
--
-- The full-size SD slot underneath, SD slot 1, has no card detect and no
-- write protect, as the common pin of its switches is not connected to GND
-- (#56), so G_SD_DETECT leaves them out. The R3A fixes it, but one core
-- serves both.

library ieee;
   use ieee.std_logic_1164.all;

entity top is
   generic (
      -- The ROM that the core boots from, or "" for a build without one (mega65.vhd)
      G_ROM_FILE : string := ""
   );
   port (
      clk_i              : in  std_logic; -- 100 MHz

      -- The serial link to the MAX10, which reads the reset button
      max10_tx_i         : in  std_logic;
      max10_rx_o         : out std_logic;
      max10_clkandsync_o : out std_logic;

      uart_rxd_i         : in  std_logic;
      uart_txd_o         : out std_logic;
      kb_io0_o           : out std_logic;
      kb_io1_o           : out std_logic;
      kb_io2_i           : in  std_logic;
      led_o              : out std_logic;

      -- VGA via the video DAC
      vga_red_o          : out std_logic_vector(7 downto 0);
      vga_green_o        : out std_logic_vector(7 downto 0);
      vga_blue_o         : out std_logic_vector(7 downto 0);
      vga_hs_o           : out std_logic;
      vga_vs_o           : out std_logic;
      vdac_clk_o         : out std_logic;
      vdac_sync_n_o      : out std_logic;
      vdac_blank_n_o     : out std_logic;

      -- HDMI
      tmds_data_p_o      : out std_logic_vector(2 downto 0);
      tmds_data_n_o      : out std_logic_vector(2 downto 0);
      tmds_clk_p_o       : out std_logic;
      tmds_clk_n_o       : out std_logic;
      hdmi_ct_hpd_o      : out std_logic;
      hdmi_ls_oe_o       : out std_logic;

      -- Ethernet, RMII
      eth_clk_o          : out std_logic;
      eth_rst_n_o        : out std_logic;
      eth_rxd_i          : in  std_logic_vector(1 downto 0);
      eth_crs_dv_i       : in  std_logic;
      eth_rxer_i         : in  std_logic;
      eth_txd_o          : out std_logic_vector(1 downto 0);
      eth_tx_en_o        : out std_logic;

      -- The SD card slots in SPI mode (src/system.vhd): slot 0 the microSD
      -- slot at the back, slot 1 the full-size slot underneath
      sd_clk_o           : out std_logic_vector(1 downto 0);
      sd_cmd_o           : out std_logic_vector(1 downto 0);
      sd_dat3_o          : out std_logic_vector(1 downto 0);
      sd_dat0_i          : in  std_logic_vector(1 downto 0);
      sd_cd_n_i          : in  std_logic_vector(1 downto 0);
      sd_wp_i            : in  std_logic; -- slot 1's

      -- The I2C bus of the real-time clock (src/system.vhd), FPGA_SCL and
      -- FPGA_SDA, open drain
      i2c_scl_io         : inout std_logic;
      i2c_sda_io         : inout std_logic;

      -- The joystick ports' lines, low while a switch is closed: up, down,
      -- left, right, and fire from bit 0. Port A is joystick 1, and port B
      -- joystick 2 (mega65.vhd).
      joy_a_n_i          : in  std_logic_vector(4 downto 0);
      joy_b_n_i          : in  std_logic_vector(4 downto 0);

      -- Lines of the serial bus, the floppy drives, and the expansion port
      -- at rest, as they share port B's buffer (mega65.vhd)
      iec_atn_n_o        : out std_logic;
      iec_reset_n_o      : out std_logic;
      fdd_moteb_n_o      : out std_logic;
      fdd_drvsb_n_o      : out std_logic;
      cart_dotclock_o    : out std_logic;
      cart_phi2_o        : out std_logic;

      -- The jack's two channels, through their RC filters (mega65.vhd)
      pwm_l_o            : out std_logic;
      pwm_r_o            : out std_logic;
      -- The SSM2518's shutdown, low: the speaker's amplifier is unused
      audio_pdn_n_o      : out std_logic
   );
end entity top;

architecture synthesis of top is

   signal reset_button_n : std_logic;

begin

   i_max10 : entity work.max10
      port map (
         pixelclock        => clk_i,
         cpuclock          => clk_i,
         led               => open,
         max10_rx          => max10_rx_o,
         max10_tx          => max10_tx_i,
         max10_clkandsync  => max10_clkandsync_o,
         max10_fpga_commit => open,
         max10_fpga_date   => open,
         reset_button      => reset_button_n,
         dipsw             => open,
         j21in             => open,
         j21ddr            => (others => '0'),
         j21out            => (others => '0')
      ); -- i_max10

   i_mega65 : entity work.mega65
      generic map (
         G_ROM_FILE  => G_ROM_FILE,
         G_SD_DETECT => "01",
         G_ETH_MAC   => X"024E49434503"
      )
      port map (
         clk_i           => clk_i,
         reset_button_i  => not reset_button_n,
         uart_rxd_i      => uart_rxd_i,
         uart_txd_o      => uart_txd_o,
         kb_io0_o        => kb_io0_o,
         kb_io1_o        => kb_io1_o,
         kb_io2_i        => kb_io2_i,
         led_o           => led_o,
         vga_red_o       => vga_red_o,
         vga_green_o     => vga_green_o,
         vga_blue_o      => vga_blue_o,
         vga_hs_o        => vga_hs_o,
         vga_vs_o        => vga_vs_o,
         vdac_clk_o      => vdac_clk_o,
         vdac_sync_n_o   => vdac_sync_n_o,
         vdac_blank_n_o  => vdac_blank_n_o,
         tmds_data_p_o   => tmds_data_p_o,
         tmds_data_n_o   => tmds_data_n_o,
         tmds_clk_p_o    => tmds_clk_p_o,
         tmds_clk_n_o    => tmds_clk_n_o,
         eth_clk_o       => eth_clk_o,
         eth_rst_n_o     => eth_rst_n_o,
         eth_rxd_i       => eth_rxd_i,
         eth_crs_dv_i    => eth_crs_dv_i,
         eth_rxer_i      => eth_rxer_i,
         eth_txd_o       => eth_txd_o,
         eth_tx_en_o     => eth_tx_en_o,
         sd_clk_o        => sd_clk_o,
         sd_cmd_o        => sd_cmd_o,
         sd_dat3_o       => sd_dat3_o,
         sd_dat0_i       => sd_dat0_i,
         sd_cd_n_i       => sd_cd_n_i,
         sd_wp_i         => sd_wp_i,
         i2c_scl_io      => i2c_scl_io,
         i2c_sda_io      => i2c_sda_io,
         joy_a_n_i       => joy_a_n_i,
         joy_b_n_i       => joy_b_n_i,
         iec_atn_n_o     => iec_atn_n_o,
         iec_reset_n_o   => iec_reset_n_o,
         fdd_moteb_n_o   => fdd_moteb_n_o,
         fdd_drvsb_n_o   => fdd_drvsb_n_o,
         cart_dotclock_o => cart_dotclock_o,
         cart_phi2_o     => cart_phi2_o,
         pwm_l_o         => pwm_l_o,
         pwm_r_o         => pwm_r_o,
         audio_mclk_o    => open,
         audio_bick_o    => open,
         audio_sdti_o    => open,
         audio_lrclk_o   => open,
         audio_pdn_n_o   => open
      ); -- i_mega65

   hdmi_ct_hpd_o <= '1';  -- Supply +5V to the HDMI connector
   hdmi_ls_oe_o  <= '1';  -- Enable the HDMI level shifter
   audio_pdn_n_o <= '0';  -- Shut the speaker's amplifier down

end architecture synthesis;
