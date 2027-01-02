## Constraints shared by the MEGA65 boards.

## The board clock, 100 MHz. Vivado derives the 100 MHz MMCM clock from it.
create_clock -period 10.000 -name sys_clk [get_ports {clk_i}]

## The video clocks come from an MMCM of their own (video_clk.vhd). What
## crosses between them and the system clock is the copy of the screen in
## src/video/scr_ram.vhd, a block RAM written on the system clock and read on
## the VGA clock, the fonts of src/video/font.vhd, block RAMs read on both
## clocks, and the screen's registers, through a handshake in
## src/video/text.vhd, whose values are held while they cross. The handshake
## is correct by design, but its multi-bit data paths (cur_x_r, cur_y_r,
## cur_mode_r, offs_r to the *_vga registers) would show a slow route only as
## a wrong offset for one frame. So the relation between the clocks is
## ignored, and each path only has to be shorter than 10 ns, in both
## directions. That is one period of the 100 MHz system clock, and a little
## more than one of the 108 MHz VGA clock (9.26 ns).
set_max_delay -datapath_only \
   -from [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT0]] \
   -to   [get_clocks -of_objects [get_pins {i_mega65/i_video_clk/i_mmcm/CLKOUT0 i_mega65/i_video_clk/i_mmcm/CLKOUT1}]] 10.000
set_max_delay -datapath_only \
   -from [get_clocks -of_objects [get_pins {i_mega65/i_video_clk/i_mmcm/CLKOUT0 i_mega65/i_video_clk/i_mmcm/CLKOUT1}]] \
   -to   [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT0]] 10.000

## The Ethernet clock (CLKOUT1 of the system clock's MMCM) and the system
## clock cross only through synchronizers: the PHY's reset in clk_rst.vhd,
## and in src/eth/ the toggle of the bad frames, the read pointers of the
## FIFOs in Gray code, and their committed pointers, which are stable when
## they are read. Their relation is ignored, and each path only has to be
## shorter than 10 ns, in both directions, as for the video clocks. The
## read pointer of eth_rx_fifo.vhd can change every 20 ns, a period of the
## Ethernet clock, so its Gray code relies on this bound.
set_max_delay -datapath_only \
   -from [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT0]] \
   -to   [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT1]] 10.000
set_max_delay -datapath_only \
   -from [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT1]] \
   -to   [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT0]] 10.000

## The color and sync outputs to the video DAC are registered in the IOBs
## (p_vdac in mega65.vhd), so they all change at the same time, half a VGA
## clock cycle before the DAC samples them. The HDMI outputs are OSERDES and
## the DAC clock an ODDR, which are in the IOBs anyway.
set_property IOB TRUE [get_ports {vga_red_o[*] vga_green_o[*] vga_blue_o[*] vga_hs_o vga_vs_o}]

## The UART, the LED, and the reset button are slow, and synchronized or
## registered in the design.
set_false_path -from [get_ports {uart_rxd_i}]
set_false_path -to   [get_ports {uart_txd_o}]
set_false_path -to   [get_ports {led_o}]

## The keyboard, on the same pins on all boards (M2M/MEGA65-R3.xdc and
## MEGA65-R6.xdc). Its clock is 312.5 kHz, and its input is synchronized.
set_property -dict {PACKAGE_PIN A14  IOSTANDARD LVCMOS33} [get_ports {kb_io0_o}];  # KB_IO1
set_property -dict {PACKAGE_PIN A13  IOSTANDARD LVCMOS33} [get_ports {kb_io1_o}];  # KB_IO2
set_property -dict {PACKAGE_PIN C13  IOSTANDARD LVCMOS33} [get_ports {kb_io2_i}];  # KB_IO3
set_false_path -to   [get_ports {kb_io0_o kb_io1_o}]
set_false_path -from [get_ports {kb_io2_i}]

## The Ethernet PHY (U4 = KSZ8081RNDCA), on the same pins on the R3 and R6
## (M2M/MEGA65-R3.xdc and MEGA65-R6.xdc). It is RMII, clocked by 50 MHz from
## the FPGA on ETH_CLK. MDC and MDIO are left out, as no PHY register needs
## reading or writing, and so are ETH_INT and ETH_LED2. mega65.vhd drives
## the clock and the reset, src/eth/rmii_rx.vhd takes RXD, CRS_DV, and
## RXER, and src/eth/rmii_tx.vhd drives TXD and TX_EN.
set_property -dict {PACKAGE_PIN L4   IOSTANDARD LVCMOS33} [get_ports {eth_clk_o}];    # ETH_CLK
set_property -dict {PACKAGE_PIN K6   IOSTANDARD LVCMOS33} [get_ports {eth_rst_n_o}];  # ETH-RST
set_property -dict {PACKAGE_PIN P4   IOSTANDARD LVCMOS33} [get_ports {eth_rxd_i[0]}]; # ETH_RX_D0
set_property -dict {PACKAGE_PIN L1   IOSTANDARD LVCMOS33} [get_ports {eth_rxd_i[1]}]; # ETH_RX_D1
set_property -dict {PACKAGE_PIN K4   IOSTANDARD LVCMOS33} [get_ports {eth_crs_dv_i}]; # ETH_CRS_DV
set_property -dict {PACKAGE_PIN M6   IOSTANDARD LVCMOS33} [get_ports {eth_rxer_i}];   # ETH_RXER
set_property -dict {PACKAGE_PIN L3   IOSTANDARD LVCMOS33} [get_ports {eth_txd_o[0]}]; # ETH_TX_D0
set_property -dict {PACKAGE_PIN K3   IOSTANDARD LVCMOS33} [get_ports {eth_txd_o[1]}]; # ETH_TX_D1
set_property -dict {PACKAGE_PIN J4   IOSTANDARD LVCMOS33} [get_ports {eth_tx_en_o}];  # ETH_TX_EN
set_property -dict {SLEW SLOW DRIVE 4} [get_ports {eth_txd_o[*] eth_tx_en_o}]
set_property -dict {SLEW FAST}         [get_ports {eth_clk_o}]

## The clock on the pin, forwarded by an ODDR from the MMCM's 50 MHz, for
## the timing of the RMII pins. The PHY's reset is slow, and its register is
## in the I/O tile.
create_generated_clock -name eth_clk_pin -divide_by 1 \
   -source [get_pins i_mega65/i_eth_clk/C] [get_ports {eth_clk_o}]
set_false_path -to [get_ports {eth_rst_n_o}]
set_property IOB TRUE [get_ports {eth_rst_n_o}]

## The KSZ8081RND, with 50 MHz on XI, drives RXD, CRS_DV, and RXER 8 to 13
## ns after the clock's rising edge (tOD, Table 11 of its data sheet, Rev.
## 1.3), and the maximum has 1 ns more for the two traces. Their registers
## are in the I/O tiles.
set_input_delay -clock eth_clk_pin -max 14.000 [get_ports {eth_rxd_i[*] eth_crs_dv_i eth_rxer_i}]
set_input_delay -clock eth_clk_pin -min  8.000 [get_ports {eth_rxd_i[*] eth_crs_dv_i eth_rxer_i}]
set_property IOB TRUE [get_ports {eth_rxd_i[*] eth_crs_dv_i eth_rxer_i}]

## The clock on the pin rises 2.5 ns before the clock inside (clk_rst.vhd),
## so the data of one of its edges is sampled by the second edge inside
## after it, a cycle and 2.5 ns later, and held past the first.
set_multicycle_path -setup 2 -from [get_clocks eth_clk_pin] \
   -to [get_clocks -of_objects [get_pins i_mega65/i_clk_rst/i_mmcm/CLKOUT1]]

## The KSZ8081RND takes TXD and TX_EN with a setup time of 4 ns and a hold
## time of 2 ns to the clock's rising edge (Table 11 of its data sheet), and
## the setup has 1 ns more for the traces. Their registers are in the I/O
## tiles, clocked by the clock inside, so the PHY takes what one of its
## edges sends at the pin's edge 17.5 ns later.
set_output_delay -clock eth_clk_pin -max  5.000 [get_ports {eth_txd_o[*] eth_tx_en_o}]
set_output_delay -clock eth_clk_pin -min -2.000 [get_ports {eth_txd_o[*] eth_tx_en_o}]
set_property IOB TRUE [get_ports {eth_txd_o[*] eth_tx_en_o}]

## The SD card slots (#56), on the same pins on the R3 and R6 (TE0765-03 and
## TE0765-06, and M2M's MEGA65-R3.xdc and MEGA65-R6.xdc). Slot 0 is the
## microSD slot at the back (SD_* on the R3, SD1_* on the R6), and slot 1
## the full-size slot underneath (SD2_*), whose WP is the only one. The
## controller runs them in SPI mode: CLK is the clock, CMD the data to the
## card, DAT3 the chip select, and DAT0 the data from the card. DAT1 and
## DAT2 are left out, so the FPGA never drives them, as the R3's back slot
## needs, whose DAT1 and DAT2 reach the MAX10's JTAG port. Every line has a
## 12.1 kOhm pull-up on the board, and CD is low with a card in.
set_property -dict {PACKAGE_PIN G2   IOSTANDARD LVCMOS33} [get_ports {sd_clk_o[0]}];  # SD_CLK
set_property -dict {PACKAGE_PIN J2   IOSTANDARD LVCMOS33} [get_ports {sd_cmd_o[0]}];  # SD_CMD
set_property -dict {PACKAGE_PIN K2   IOSTANDARD LVCMOS33} [get_ports {sd_dat3_o[0]}]; # SD_D3
set_property -dict {PACKAGE_PIN H2   IOSTANDARD LVCMOS33} [get_ports {sd_dat0_i[0]}]; # SD_D0
set_property -dict {PACKAGE_PIN K1   IOSTANDARD LVCMOS33} [get_ports {sd_cd_n_i[0]}]; # SD_CD
set_property -dict {PACKAGE_PIN B17  IOSTANDARD LVCMOS33} [get_ports {sd_clk_o[1]}];  # SD2_CLK
set_property -dict {PACKAGE_PIN B16  IOSTANDARD LVCMOS33} [get_ports {sd_cmd_o[1]}];  # SD2_CMD
set_property -dict {PACKAGE_PIN B15  IOSTANDARD LVCMOS33} [get_ports {sd_dat3_o[1]}]; # SD2_D3
set_property -dict {PACKAGE_PIN B18  IOSTANDARD LVCMOS33} [get_ports {sd_dat0_i[1]}]; # SD2_D0
set_property -dict {PACKAGE_PIN D17  IOSTANDARD LVCMOS33} [get_ports {sd_cd_n_i[1]}]; # SD2_CD
set_property -dict {PACKAGE_PIN C17  IOSTANDARD LVCMOS33} [get_ports {sd_wp_i}];      # SD2_WP

## The card's clock is at most 25 MHz, a quarter of the system clock, and
## the controller counts its timing in cycles of the system clock, so the
## pins are slow. Their registers are in the I/O tiles (src/sd/sd.vhd).
set_false_path -to   [get_ports {sd_clk_o[*] sd_cmd_o[*] sd_dat3_o[*]}]
set_false_path -from [get_ports {sd_dat0_i[*] sd_cd_n_i[*] sd_wp_i}]
set_property IOB TRUE [get_ports {sd_clk_o[*] sd_cmd_o[*] sd_dat3_o[*]}]
set_property IOB TRUE [get_ports {sd_dat0_i[*] sd_cd_n_i[*] sd_wp_i}]

## The I2C bus of the real-time clock (#105), FPGA_SCL and FPGA_SDA, on the
## same pins on the R3 and R6 (TE0765-03 and TE0765-06), with pull-ups on
## the board: 4.7 kOhm on the R3, and 1 kOhm on the R6. The pins are open
## drain. The bus runs at 100 kHz, and the master counts its timing in
## cycles of the system clock, so the pins are slow. The registers of their
## enables and of their inputs are in the I/O tiles (src/i2c.vhd).
set_property -dict {PACKAGE_PIN A15  IOSTANDARD LVCMOS33} [get_ports {i2c_scl_io}];   # FPGA_SCL
set_property -dict {PACKAGE_PIN A16  IOSTANDARD LVCMOS33} [get_ports {i2c_sda_io}];   # FPGA_SDA
set_false_path -to   [get_ports {i2c_scl_io i2c_sda_io}]
set_false_path -from [get_ports {i2c_scl_io i2c_sda_io}]
set_property IOB TRUE [get_ports {i2c_scl_io i2c_sda_io}]

## The joystick ports (#277), low while a switch is closed, with pull-ups on
## the board. Their registers are in the I/O tiles (mega65.vhd). Port B's
## come through the buffer U9, whose other half drives the lines after them.
set_property -dict {PACKAGE_PIN C14  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_i[0]}];      # FA_UP
set_property -dict {PACKAGE_PIN F16  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_i[1]}];      # FA_DOWN
set_property -dict {PACKAGE_PIN F14  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_i[2]}];      # FA_LEFT
set_property -dict {PACKAGE_PIN F13  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_i[3]}];      # FA_RIGHT
set_property -dict {PACKAGE_PIN E17  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_i[4]}];      # FA_FIRE
set_property -dict {PACKAGE_PIN W19  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_i[0]}];      # FB_UP
set_property -dict {PACKAGE_PIN P17  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_i[1]}];      # FB_DOWN
set_property -dict {PACKAGE_PIN F21  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_i[2]}];      # FB_LEFT
set_property -dict {PACKAGE_PIN C15  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_i[3]}];      # FB_RIGHT
set_property -dict {PACKAGE_PIN F15  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_i[4]}];      # FB_FIRE
set_property -dict {PACKAGE_PIN N17  IOSTANDARD LVCMOS33} [get_ports {iec_atn_n_o}];       # F_SER_ATN
set_property -dict {PACKAGE_PIN AB21 IOSTANDARD LVCMOS33} [get_ports {iec_reset_n_o}];     # F_SER_RESET
set_property -dict {PACKAGE_PIN H15  IOSTANDARD LVCMOS33} [get_ports {fdd_moteb_n_o}];     # F_MOTEB
set_property -dict {PACKAGE_PIN G17  IOSTANDARD LVCMOS33} [get_ports {fdd_drvsb_n_o}];     # F_DRVSB
set_property -dict {PACKAGE_PIN AA19 IOSTANDARD LVCMOS33} [get_ports {cart_dotclock_o}];   # F_C64_CLOCK
set_property -dict {PACKAGE_PIN V17  IOSTANDARD LVCMOS33} [get_ports {cart_phi2_o}];       # F_C64_O2
set_property IOB TRUE [get_ports {joy_a_n_i[*] joy_b_n_i[*]}]
set_false_path -from [get_ports {joy_a_n_i[*] joy_b_n_i[*]}]

## The registers on the slow pins live in the I/O tiles, so that their
## timing does not depend on placement.
set_property IOB TRUE [get_ports {kb_io0_o kb_io1_o kb_io2_i uart_txd_o uart_rxd_i led_o}]

## Configuration from the board's quad SPI flash. CONFIGRATE is the
## configuration clock in MHz, and SPI_32BIT_ADDR makes the FPGA address the
## flash with 32 bits, as a flash of more than 16 MB needs.
set_property CONFIG_VOLTAGE                  3.3   [current_design]
set_property CFGBVS                          VCCO  [current_design]
set_property BITSTREAM.GENERAL.COMPRESS      TRUE  [current_design]
set_property BITSTREAM.CONFIG.CONFIGRATE     66    [current_design]
set_property CONFIG_MODE                     SPIx4 [current_design]
set_property BITSTREAM.CONFIG.SPI_32BIT_ADDR YES   [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH   4     [current_design]
