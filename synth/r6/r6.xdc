## Pins of the MEGA65 R6 board, as in MiSTer2MEGA65 (M2M/MEGA65-R6.xdc).

## The TX pin of the UART has a pull-up, so that the line is idle (high)
## whenever the FPGA does not drive it (#135). During configuration, the
## pull-ups are on only while PUDC_B, the pin of the LED (U22), is low.
set_property -dict {PACKAGE_PIN V13  IOSTANDARD LVCMOS33} [get_ports {clk_i}];          # CLOCK_FPGA_MRCC
set_property -dict {PACKAGE_PIN J19  IOSTANDARD LVCMOS33} [get_ports {reset_button_i}]; # RESET
set_property -dict {PACKAGE_PIN L14  IOSTANDARD LVCMOS33} [get_ports {uart_rxd_i}];     # DBG_UART_RX
set_property -dict {PACKAGE_PIN L13  IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports {uart_txd_o}];     # DBG_UART_TX
set_property -dict {PACKAGE_PIN U22  IOSTANDARD LVCMOS33} [get_ports {led_o}];          # ULED

## The button is asynchronous, and clk_rst.vhd synchronizes it to the system
## clock with two registers, so its path is not timed.
set_false_path -from [get_ports {reset_button_i}]

## The button is registered in clk_rst.vhd. Its register lives in the I/O
## tile, like those of the other slow pins (mega65.xdc).
set_property IOB TRUE [get_ports {reset_button_i}]

## The video DAC (U3 = ADV7125BCPZ170) and the HDMI output, as in
## MandelbrotMEGA65 (mega65-r6.xdc).
set_property -dict {PACKAGE_PIN W11  IOSTANDARD LVCMOS33} [get_ports {vdac_blank_n_o}];         # VDAC_BLANK_N
set_property -dict {PACKAGE_PIN AA9  IOSTANDARD LVCMOS33} [get_ports {vdac_clk_o}];             # VDAC_CLK
set_property -dict {PACKAGE_PIN W16  IOSTANDARD LVCMOS33} [get_ports {vdac_psave_n_o}];         # VDAC_PSAVE_N
set_property -dict {PACKAGE_PIN V10  IOSTANDARD LVCMOS33} [get_ports {vdac_sync_n_o}];          # VDAC_SYNC_N
set_property -dict {PACKAGE_PIN W10  IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[0]}];          # B0
set_property -dict {PACKAGE_PIN Y12  IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[1]}];          # B1
set_property -dict {PACKAGE_PIN AB12 IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[2]}];          # B2
set_property -dict {PACKAGE_PIN AA11 IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[3]}];          # B3
set_property -dict {PACKAGE_PIN AB11 IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[4]}];          # B4
set_property -dict {PACKAGE_PIN Y11  IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[5]}];          # B5
set_property -dict {PACKAGE_PIN AB10 IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[6]}];          # B6
set_property -dict {PACKAGE_PIN AA10 IOSTANDARD LVCMOS33} [get_ports {vga_blue_o[7]}];          # B7
set_property -dict {PACKAGE_PIN Y14  IOSTANDARD LVCMOS33} [get_ports {vga_green_o[0]}];         # G0
set_property -dict {PACKAGE_PIN W14  IOSTANDARD LVCMOS33} [get_ports {vga_green_o[1]}];         # G1
set_property -dict {PACKAGE_PIN AA15 IOSTANDARD LVCMOS33} [get_ports {vga_green_o[2]}];         # G2
set_property -dict {PACKAGE_PIN AB15 IOSTANDARD LVCMOS33} [get_ports {vga_green_o[3]}];         # G3
set_property -dict {PACKAGE_PIN Y13  IOSTANDARD LVCMOS33} [get_ports {vga_green_o[4]}];         # G4
set_property -dict {PACKAGE_PIN AA14 IOSTANDARD LVCMOS33} [get_ports {vga_green_o[5]}];         # G5
set_property -dict {PACKAGE_PIN AA13 IOSTANDARD LVCMOS33} [get_ports {vga_green_o[6]}];         # G6
set_property -dict {PACKAGE_PIN AB13 IOSTANDARD LVCMOS33} [get_ports {vga_green_o[7]}];         # G7
set_property -dict {PACKAGE_PIN W12  IOSTANDARD LVCMOS33} [get_ports {vga_hs_o}];               # HSYNC
set_property -dict {PACKAGE_PIN U15  IOSTANDARD LVCMOS33} [get_ports {vga_red_o[0]}];           # R0
set_property -dict {PACKAGE_PIN V15  IOSTANDARD LVCMOS33} [get_ports {vga_red_o[1]}];           # R1
set_property -dict {PACKAGE_PIN T14  IOSTANDARD LVCMOS33} [get_ports {vga_red_o[2]}];           # R2
set_property -dict {PACKAGE_PIN Y17  IOSTANDARD LVCMOS33} [get_ports {vga_red_o[3]}];           # R3
set_property -dict {PACKAGE_PIN Y16  IOSTANDARD LVCMOS33} [get_ports {vga_red_o[4]}];           # R4
set_property -dict {PACKAGE_PIN AB17 IOSTANDARD LVCMOS33} [get_ports {vga_red_o[5]}];           # R5
set_property -dict {PACKAGE_PIN AA16 IOSTANDARD LVCMOS33} [get_ports {vga_red_o[6]}];           # R6
set_property -dict {PACKAGE_PIN AB16 IOSTANDARD LVCMOS33} [get_ports {vga_red_o[7]}];           # R7
set_property -dict {PACKAGE_PIN V14  IOSTANDARD LVCMOS33} [get_ports {vga_vs_o}];               # VSYNC
set_property -dict {PACKAGE_PIN Y1   IOSTANDARD TMDS_33}  [get_ports {tmds_clk_n_o}];           # TXC_N
set_property -dict {PACKAGE_PIN W1   IOSTANDARD TMDS_33}  [get_ports {tmds_clk_p_o}];           # TXC_P
set_property -dict {PACKAGE_PIN AB1  IOSTANDARD TMDS_33}  [get_ports {tmds_data_n_o[0]}];       # TX0_N
set_property -dict {PACKAGE_PIN AB2  IOSTANDARD TMDS_33}  [get_ports {tmds_data_n_o[1]}];       # TX1_N
set_property -dict {PACKAGE_PIN AB5  IOSTANDARD TMDS_33}  [get_ports {tmds_data_n_o[2]}];       # TX2_N
set_property -dict {PACKAGE_PIN AA1  IOSTANDARD TMDS_33}  [get_ports {tmds_data_p_o[0]}];       # TX0_P
set_property -dict {PACKAGE_PIN AB3  IOSTANDARD TMDS_33}  [get_ports {tmds_data_p_o[1]}];       # TX1_P
set_property -dict {PACKAGE_PIN AA5  IOSTANDARD TMDS_33}  [get_ports {tmds_data_p_o[2]}];       # TX2_P
set_property -dict {PACKAGE_PIN M15  IOSTANDARD LVCMOS33} [get_ports {hdmi_hiz_en_o}];          # HIZ_EN
set_property -dict {PACKAGE_PIN AB8  IOSTANDARD LVCMOS33} [get_ports {hdmi_ls_oe_n_o}];         # LS_OE

## The audio DAC (U37 = AK4432VT), over I2S from registers in the I/O tiles
## (src/snd/snd_i2s.vhd), and its I2CFIL, low (M2M/MEGA65-R6.xdc). Its
## SCL and SDA, on L6 and W9, are left alone. Its clocks and data come
## from the same registers of the 100 MHz clock, a period of BICK is 32 of
## its cycles, and their skew is a few ns, so their paths are not timed.
set_property -dict {PACKAGE_PIN D16  IOSTANDARD LVCMOS33} [get_ports {audio_mclk_o}];           # AUDIO_MCLK
set_property -dict {PACKAGE_PIN E19  IOSTANDARD LVCMOS33} [get_ports {audio_bick_o}];           # AUDIO_BCLK
set_property -dict {PACKAGE_PIN E16  IOSTANDARD LVCMOS33} [get_ports {audio_sdti_o}];           # AUDIO_SDATA
set_property -dict {PACKAGE_PIN F19  IOSTANDARD LVCMOS33} [get_ports {audio_lrclk_o}];          # AUDIO_LRCLK
set_property -dict {PACKAGE_PIN F18  IOSTANDARD LVCMOS33} [get_ports {audio_pdn_n_o}];          # nSD_AUDIO
set_property -dict {PACKAGE_PIN F4   IOSTANDARD LVCMOS33} [get_ports {audio_i2cfil_o}];         # AUDIO1
set_property IOB TRUE [get_ports {audio_mclk_o audio_bick_o audio_sdti_o audio_lrclk_o audio_pdn_n_o}]
set_false_path -to [get_ports {audio_mclk_o audio_bick_o audio_sdti_o audio_lrclk_o audio_pdn_n_o audio_i2cfil_o}]

## Joystick port B's buffer, and the joystick ports' 5 V, and the outputs
## to the joystick ports and the serial bus, all at rest (top.vhd, #277)
set_property -dict {PACKAGE_PIN T21  IOSTANDARD LVCMOS33} [get_ports {exp_slot_en_o}];     # EXP_SLOT_EN
set_property -dict {PACKAGE_PIN D19  IOSTANDARD LVCMOS33} [get_ports {joy_5v_en_n_o}];     # EN_5V_JOY_N
set_property -dict {PACKAGE_PIN G16  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_o[0]}];      # FA_UP_O
set_property -dict {PACKAGE_PIN K14  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_o[1]}];      # FA_DOWN_O
set_property -dict {PACKAGE_PIN K13  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_o[2]}];      # FA_LEFT_O
set_property -dict {PACKAGE_PIN L16  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_o[3]}];      # FA_RIGHT_O
set_property -dict {PACKAGE_PIN J17  IOSTANDARD LVCMOS33} [get_ports {joy_a_n_o[4]}];      # FA_FIRE_O
set_property -dict {PACKAGE_PIN N20  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_o[0]}];      # FB_UP_O
set_property -dict {PACKAGE_PIN M18  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_o[1]}];      # FB_DOWN_O
set_property -dict {PACKAGE_PIN M17  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_o[2]}];      # FB_LEFT_O
set_property -dict {PACKAGE_PIN E18  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_o[3]}];      # FB_RIGHT_O
set_property -dict {PACKAGE_PIN N19  IOSTANDARD LVCMOS33} [get_ports {joy_b_n_o[4]}];      # FB_FIRE_O
set_property -dict {PACKAGE_PIN AA21 IOSTANDARD LVCMOS33} [get_ports {iec_clk_en_n_o}];    # F_SER_CLK_EN
set_property -dict {PACKAGE_PIN Y21  IOSTANDARD LVCMOS33} [get_ports {iec_data_en_n_o}];   # F_SER_DATA_EN
set_property -dict {PACKAGE_PIN AB20 IOSTANDARD LVCMOS33} [get_ports {iec_srq_en_n_o}];    # F_SER_SRQ_EN

## The bitstream's UserID, "M65" and the board revision, which the header of
## top.bit shows, and from which tools/lib/jtag.py tells the R3's
## bitstream from the R6's, as both are for the same part (#125).
set_property BITSTREAM.CONFIG.USERID 32'h4D363506 [current_design]
