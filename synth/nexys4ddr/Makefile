# The Digilent Nexys4DDR (Nexys A7-100T)
PART = xc7a100tcsg324-1

BOARD_SRC  = ../../src/kbd_ps2.vhd
BOARD_SRC += ../../src/kbd_ps2_ascii.vhd
BOARD_SRC += ../../src/kbd_ps2_toggle.vhd
BOARD_SRC += ../../src/kbd_ps2_keys.vhd
BOARD_SRC += ../../src/seg7.vhd
BOARD_SRC += ../../src/rgb_pwm.vhd
BOARD_SRC += top.vhd
BOARD_XDC = nexys4ddr.xdc
SYNTH_XDC = nexys4ddr_synth.xdc
FLOW      = timing
# Its ROM has 32K words, so the TLS image at 0x8000 is left out
ROM_CUT   = 00008000

# With FLOW=timing, ExtraTimingOpt missed 90 MHz by 0.010 ns on the path
# from the core's DBUS to the timer after issues #25 and #165;
# AltSpreadLogic_high met it by 0.001 ns. With nice_cpu V4.0 (issue #238),
# AltSpreadLogic_high missed by 0.088 ns, from the core's WRITE to its
# PREPARE, and ExtraTimingOpt met it by 0.016 ns.
PLACE_TIMING = ExtraTimingOpt

include ../Makefile.inc
