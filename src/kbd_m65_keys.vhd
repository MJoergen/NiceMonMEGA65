-- The keys held down on the MEGA65 keyboard, as the bitmap of nice_cpu's
-- doc/DEVICES.md §14 (issue #191): bit n of keys_o is set while the key
-- with the USB HID usage ID n is held.
--
-- THEORY OF OPERATION
-- matrix_i is kbd_m65.vhd's: bit n is set while key n of the keyboard is
-- pressed. A table gives each key its HID ID, by the legend on its cap
-- where a PC keyboard has the same legend on a key of its own, and else by
-- its place:
--   the letters, the digits, RETURN, ESC, SPACE, TAB, the cursor keys, the
--     function keys F1, F3, ... F13, - = ; , . and / are the keys of those
--     legends, INST/DEL Backspace, CLR/HOME Home, NO SCROLL Scroll Lock,
--     RUN/STOP Pause, HELP Help, and CAPS LOCK Caps Lock, whose bit is set
--     while it is locked, as the keyboard reports it
--   + and * are the keypad's, : is ' and @ is [, both right of their
--     neighbors on a PC, the arrow up is ], the pound \, and the arrow
--     left `, the key at the top left
--   CTRL is Left Ctrl, the two SHIFTs Left Shift and Right Shift, ALT Left
--     Alt, and MEGA Left GUI
-- A key sets only its own bit, so CRSR left, key 74, is Left alone, not
-- SHIFT with CRSR right, and the shifted function keys do not exist here.
-- RESTORE and the keyboard's copies of keys 0 and 1 have no bit.
--
-- The bitmap is a register, which follows the matrix a cycle later, so
-- about every 0.45 ms.
--
-- RESET
-- Synchronous. Reset clears the bitmap.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity kbd_m65_keys is
   port (
      clk_i    : in  std_logic;
      rst_i    : in  std_logic;
      -- Bit n is set while key n is pressed (kbd_m65.vhd)
      matrix_i : in  std_logic_vector(79 downto 0);
      -- Bit n is set while the key with the HID ID n is held
      keys_o   : out std_logic_vector(255 downto 0)
   );
end entity kbd_m65_keys;

architecture synthesis of kbd_m65_keys is

   type t_ids is array (0 to 79) of natural range 0 to 255;

   -- The HID ID of each key, 0 for none
   -- vsg_off constant_400 constant_012
   constant C_IDS : t_ids := (
       0 => 16#2A#,  1 => 16#28#,  2 => 16#4F#,  3 => 16#40#,  4 => 16#3A#,
       5 => 16#3C#,  6 => 16#3E#,  7 => 16#51#,  8 => 16#20#,  9 => 16#1A#,
      10 => 16#04#, 11 => 16#21#, 12 => 16#1D#, 13 => 16#16#, 14 => 16#08#,
      15 => 16#E1#, 16 => 16#22#, 17 => 16#15#, 18 => 16#07#, 19 => 16#23#,
      20 => 16#06#, 21 => 16#09#, 22 => 16#17#, 23 => 16#1B#, 24 => 16#24#,
      25 => 16#1C#, 26 => 16#0A#, 27 => 16#25#, 28 => 16#05#, 29 => 16#0B#,
      30 => 16#18#, 31 => 16#19#, 32 => 16#26#, 33 => 16#0C#, 34 => 16#0D#,
      35 => 16#27#, 36 => 16#10#, 37 => 16#0E#, 38 => 16#12#, 39 => 16#11#,
      40 => 16#57#, 41 => 16#13#, 42 => 16#0F#, 43 => 16#2D#, 44 => 16#37#,
      45 => 16#34#, 46 => 16#2F#, 47 => 16#36#, 48 => 16#31#, 49 => 16#55#,
      50 => 16#33#, 51 => 16#4A#, 52 => 16#E5#, 53 => 16#2E#, 54 => 16#30#,
      55 => 16#38#, 56 => 16#1E#, 57 => 16#35#, 58 => 16#E0#, 59 => 16#1F#,
      60 => 16#2C#, 61 => 16#E3#, 62 => 16#14#, 63 => 16#48#, 64 => 16#47#,
      65 => 16#2B#, 66 => 16#E2#, 67 => 16#75#, 68 => 16#42#, 69 => 16#44#,
      70 => 16#68#, 71 => 16#29#, 72 => 16#39#, 73 => 16#52#, 74 => 16#50#,
      others => 0);
   -- vsg_on

begin

   p_keys : process (clk_i)
      variable keys_v : std_logic_vector(255 downto 0);
   begin
      if rising_edge(clk_i) then
         keys_v := (others => '0');
         for n in 0 to 79 loop
            if C_IDS(n) /= 0 and matrix_i(n) = '1' then
               keys_v(C_IDS(n)) := '1';
            end if;
         end loop;
         keys_o <= keys_v;
         if rst_i = '1' then
            keys_o <= (others => '0');
         end if;
      end if;
   end process p_keys;

end architecture synthesis;
