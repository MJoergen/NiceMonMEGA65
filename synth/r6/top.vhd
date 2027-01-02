-- The top level for the MEGA65 R6 board. The reset button is wired to the
-- FPGA, so it resets the system. This module also drives the pins of the
-- video that the R3 does not have, as MandelbrotMEGA65's mega65_r6.vhd does:
-- * The video DAC has a power save input. It is switched off.
-- * The HDMI outputs can be 50 ohm terminated (HIZ_EN low), and the level
--   shifter (U10 = PTN3363) has an active low output enable. Both are
--   switched on.
-- * EXP_SLOT_EN enables the buffer U9 of joystick port B's lines, which is
--   off without it (#277). It switches the 5 V of the expansion port on
--   too, so a cartridge has power, as on the R3. The buffers of the
--   expansion port's bus stay off, by their pull-ups.
-- * EN_5V_JOY_N, low, is the 5 V of the joystick ports.
-- * The FPGA can pull the lines of the joystick ports low itself, each
--   with an output that is 1 at rest. So are the enables of the serial
--   bus's CLK, DATA, and SRQ, which are active low, where the R3's are
--   active high. Vivado pulls an unused pin low, so all are driven.

library ieee;
   use ieee.std_logic_1164.all;

entity top is
   generic (
      -- The ROM that the core boots from, or "" for a build without one (mega65.vhd)
      G_ROM_FILE : string := ""
   );
   port (
      clk_i           : in  std_logic; -- 100 MHz
      reset_button_i  : in  std_logic; -- active high
      uart_rxd_i      : in  std_logic;
      uart_txd_o      : out std_logic;
      kb_io0_o        : out std_logic;
      kb_io1_o        : out std_logic;
      kb_io2_i        : in  std_logic;
      led_o           : out std_logic;

      -- VGA via the video DAC
      vga_red_o       : out std_logic_vector(7 downto 0);
      vga_green_o     : out std_logic_vector(7 downto 0);
      vga_blue_o      : out std_logic_vector(7 downto 0);
      vga_hs_o        : out std_logic;
      vga_vs_o        : out std_logic;
      vdac_clk_o      : out std_logic;
      vdac_sync_n_o   : out std_logic;
      vdac_blank_n_o  : out std_logic;
      vdac_psave_n_o  : out std_logic;

      -- HDMI
      tmds_data_p_o   : out std_logic_vector(2 downto 0);
      tmds_data_n_o   : out std_logic_vector(2 downto 0);
      tmds_clk_p_o    : out std_logic;
      tmds_clk_n_o    : out std_logic;
      hdmi_hiz_en_o   : out std_logic;
      hdmi_ls_oe_n_o  : out std_logic;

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

      -- The R6's enables of port B and the ports' 5 V, and its outputs to
      -- the joystick ports and the serial bus, 1 at rest
      exp_slot_en_o   : out std_logic;
      joy_5v_en_n_o   : out std_logic;
      joy_a_n_o       : out std_logic_vector(4 downto 0);
      joy_b_n_o       : out std_logic_vector(4 downto 0);
      iec_clk_en_n_o  : out std_logic;
      iec_data_en_n_o : out std_logic;
      iec_srq_en_n_o  : out std_logic;

      -- The audio DAC (U37 = AK4432VT), over I2S (mega65.vhd), and its
      -- I2CFIL, low
      audio_mclk_o    : out std_logic;
      audio_bick_o    : out std_logic;
      audio_sdti_o    : out std_logic;
      audio_lrclk_o   : out std_logic;
      audio_pdn_n_o   : out std_logic;
      audio_i2cfil_o  : out std_logic
   );
end entity top;

architecture synthesis of top is

begin

   i_mega65 : entity work.mega65
      generic map (
         G_ROM_FILE  => G_ROM_FILE,
         G_SD_DETECT => "11",
         G_ETH_MAC   => X"024E49434506"
      )
      port map (
         clk_i           => clk_i,
         reset_button_i  => reset_button_i,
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
         pwm_l_o         => open,
         pwm_r_o         => open,
         audio_mclk_o    => audio_mclk_o,
         audio_bick_o    => audio_bick_o,
         audio_sdti_o    => audio_sdti_o,
         audio_lrclk_o   => audio_lrclk_o,
         audio_pdn_n_o   => audio_pdn_n_o
      ); -- i_mega65

   vdac_psave_n_o  <= '1';              -- Power on
   hdmi_hiz_en_o   <= '0';              -- The HDMI outputs are 50 ohm terminated
   hdmi_ls_oe_n_o  <= '0';              -- Enable the HDMI level shifter
   exp_slot_en_o   <= '1';              -- Enable joystick port B
   joy_5v_en_n_o   <= '0';              -- The joystick ports' 5 V on
   joy_a_n_o       <= (others => '1');  -- Pull no line low
   joy_b_n_o       <= (others => '1');
   iec_clk_en_n_o  <= '1';
   iec_data_en_n_o <= '1';
   iec_srq_en_n_o  <= '1';
   audio_i2cfil_o  <= '0';              -- The DAC's I2C filter, as MiSTer2MEGA65 sets it

end architecture synthesis;
