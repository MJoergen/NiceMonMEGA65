-- The keys held down on the PS/2 keyboard of the Nexys4DDR, as the bitmap
-- of nice_cpu's doc/DEVICES.md §14 (issue #191): bit n of keys_o is set
-- while the key with the USB HID usage ID n is held.
--
-- THEORY OF OPERATION
-- code_i are the bytes of kbd_ps2.vhd, the keyboard's scan codes of set 2:
-- a key's code when it is pressed, again while it repeats, and F0 and the
-- code when it is released, with E0 before the code of some keys. A table
-- gives the HID ID of each code without E0, and another of each code with
-- E0. The Nexys4DDR's PIC24, which turns a USB keyboard into PS/2, sends
-- Left, Down, and Up as the keypad's 4, 2, and 8, 6B, 72, and 75 without
-- E0, so those codes give the IDs of the cursor keys too, whatever Num Lock
-- is, and the IDs of the keypad's 4, 2, and 8 do not occur.
-- A code sets the bit of its ID, or clears it after F0, so a repeat
-- changes nothing. E0 12 and E0 F0 12, which come around a few keys of the
-- E0 codes, have no ID, and Pause, E1 and its 7 bytes, sets and clears
-- Left Ctrl and Num Lock at once. AA, which the keyboard sends after its
-- self-test, when it is plugged in, clears the bitmap, as the keys held
-- before are not released then; the other answers of the keyboard, FA,
-- FE, and EE, have no ID.
--
-- RESET
-- Synchronous. Reset clears the bitmap.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity kbd_ps2_keys is
   port (
      clk_i        : in  std_logic;
      rst_i        : in  std_logic;
      -- The scan codes (kbd_ps2.vhd)
      code_valid_i : in  std_logic;
      code_i       : in  std_logic_vector(7 downto 0);
      -- Bit n is set while the key with the HID ID n is held
      keys_o       : out std_logic_vector(255 downto 0)
   );
end entity kbd_ps2_keys;

architecture synthesis of kbd_ps2_keys is

   type t_ids is array (0 to 255) of natural range 0 to 255;

   -- The HID ID of each code without E0, 0 for none
   -- vsg_off constant_400 constant_012
   constant C_IDS : t_ids := (
      16#01# => 16#42#, 16#03# => 16#3E#, 16#04# => 16#3C#, 16#05# => 16#3A#,
      16#06# => 16#3B#, 16#07# => 16#45#, 16#09# => 16#43#, 16#0A# => 16#41#,
      16#0B# => 16#3F#, 16#0C# => 16#3D#, 16#0D# => 16#2B#, 16#0E# => 16#35#,
      16#11# => 16#E2#, 16#12# => 16#E1#, 16#14# => 16#E0#, 16#15# => 16#14#,
      16#16# => 16#1E#, 16#1A# => 16#1D#, 16#1B# => 16#16#, 16#1C# => 16#04#,
      16#1D# => 16#1A#, 16#1E# => 16#1F#, 16#21# => 16#06#, 16#22# => 16#1B#,
      16#23# => 16#07#, 16#24# => 16#08#, 16#25# => 16#21#, 16#26# => 16#20#,
      16#29# => 16#2C#, 16#2A# => 16#19#, 16#2B# => 16#09#, 16#2C# => 16#17#,
      16#2D# => 16#15#, 16#2E# => 16#22#, 16#31# => 16#11#, 16#32# => 16#05#,
      16#33# => 16#0B#, 16#34# => 16#0A#, 16#35# => 16#1C#, 16#36# => 16#23#,
      16#3A# => 16#10#, 16#3B# => 16#0D#, 16#3C# => 16#18#, 16#3D# => 16#24#,
      16#3E# => 16#25#, 16#41# => 16#36#, 16#42# => 16#0E#, 16#43# => 16#0C#,
      16#44# => 16#12#, 16#45# => 16#27#, 16#46# => 16#26#, 16#49# => 16#37#,
      16#4A# => 16#38#, 16#4B# => 16#0F#, 16#4C# => 16#33#, 16#4D# => 16#13#,
      16#4E# => 16#2D#, 16#52# => 16#34#, 16#54# => 16#2F#, 16#55# => 16#2E#,
      16#58# => 16#39#, 16#59# => 16#E5#, 16#5A# => 16#28#, 16#5B# => 16#30#,
      16#5D# => 16#31#, 16#61# => 16#64#, 16#66# => 16#2A#, 16#69# => 16#59#,
      16#6B# => 16#50#, 16#6C# => 16#5F#, 16#70# => 16#62#, 16#71# => 16#63#, 16#72# => 16#51#,
      16#73# => 16#5D#, 16#74# => 16#5E#, 16#75# => 16#52#, 16#76# => 16#29#,
      16#77# => 16#53#, 16#78# => 16#44#, 16#79# => 16#57#, 16#7A# => 16#5B#,
      16#7B# => 16#56#, 16#7C# => 16#55#, 16#7D# => 16#61#, 16#7E# => 16#47#,
      16#83# => 16#40#,
      others => 0);

   -- The HID ID of each code with E0, 0 for none
   constant C_EXT_IDS : t_ids := (
      16#11# => 16#E6#, 16#14# => 16#E4#, 16#1F# => 16#E3#, 16#27# => 16#E7#,
      16#2F# => 16#65#, 16#4A# => 16#54#, 16#5A# => 16#58#, 16#69# => 16#4D#,
      16#6B# => 16#50#, 16#6C# => 16#4A#, 16#70# => 16#49#, 16#71# => 16#4C#,
      16#72# => 16#51#, 16#74# => 16#4F#, 16#75# => 16#52#, 16#7A# => 16#4E#,
      16#7C# => 16#46#, 16#7D# => 16#4B#,
      others => 0);
   -- vsg_on

   constant C_EXT     : std_logic_vector(7 downto 0) := X"E0";
   constant C_RELEASE : std_logic_vector(7 downto 0) := X"F0";
   constant C_SELF_OK : std_logic_vector(7 downto 0) := X"AA";

   -- The prefixes before the code: E0, and F0, the break code
   signal ext  : std_logic := '0';
   signal rel  : std_logic := '0';
   signal keys : std_logic_vector(255 downto 0) := (others => '0');

begin

   p_keys : process (clk_i)
      variable id_v : natural range 0 to 255;
   begin
      if rising_edge(clk_i) then
         if code_valid_i = '1' then
            if code_i = C_EXT then
               ext <= '1';
            elsif code_i = C_RELEASE then
               rel <= '1';
            elsif code_i = C_SELF_OK and ext = '0' and rel = '0' then
               keys <= (others => '0');
            else
               if ext = '1' then
                  id_v := C_EXT_IDS(to_integer(unsigned(code_i)));
               else
                  id_v := C_IDS(to_integer(unsigned(code_i)));
               end if;
               if id_v /= 0 then
                  keys(id_v) <= not rel;
               end if;
               ext <= '0';
               rel <= '0';
            end if;
         end if;

         if rst_i = '1' then
            ext  <= '0';
            rel  <= '0';
            keys <= (others => '0');
         end if;
      end if;
   end process p_keys;

   keys_o <= keys;

end architecture synthesis;
