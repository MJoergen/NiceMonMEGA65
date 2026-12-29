-- Tests the PS/2 keyboard: the receiver and the LEDs (src/kbd_ps2.vhd), the
-- ASCII mapping (src/kbd_ps2_ascii.vhd), and the debugger's Scroll Lock
-- detector (src/kbd_ps2_toggle.vhd), with a model of the keyboard.
--
-- THEORY OF OPERATION
-- ps2_kbd_model.vhd is the keyboard: send() has it send a frame on the two
-- lines, with the clock at 12.5 kHz, as a keyboard drives them, and it takes
-- the host's commands and answers them. p_main sends the scan codes of
-- keys being pressed and released, and checks the bytes that kbd_ps2_ascii
-- sends. It also sends frames with a wrong parity, start, or stop bit, and
-- half a frame, which the receiver must drop. It checks the commands that
-- set the LEDs, ED and the LED byte, at reset, after CAPS LOCK and Num Lock,
-- after the keyboard's AA, with a keyboard that answers late, does not
-- clock ED in, or answers FE, one that hangs after the LED byte, once or in
-- every try, and one that does not answer, also after its AA, which gets
-- all the tries again, and that they wait until no keys have come for 100 ms. p_rx
-- takes the bytes and the detector's pulses, and p_cmds the commands. The
-- system clock is 10 MHz, so that the filter and the timeout of the receiver
-- have their real lengths.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

   use std.env.all;

entity tb_ps2 is
end entity tb_ps2;

architecture simulation of tb_ps2 is

   constant C_CLOCK_HZ : natural := 10_000_000;
   -- Half a period of the keyboard's clock
   constant C_HALF : time := 40 us;

   constant C_ESC : character := character'val(27);
   constant C_CR  : character := character'val(13);
   constant C_DEL : character := character'val(127);

   signal clk : std_logic;
   signal rst : std_logic;

   -- The lines, with their pull-ups, and the host's side of them
   signal ps2_clk      : std_logic;
   signal ps2_data     : std_logic;
   signal ps2_clk_out  : std_logic;
   signal ps2_data_out : std_logic;
   signal leds         : std_logic_vector(2 downto 0);

   -- The keyboard model's frames, and the commands it takes
   signal kbd_send   : std_logic := '0';
   signal kbd_byte   : std_logic_vector(7 downto 0) := X"00";
   signal kbd_bits   : natural range 1 to 11 := 11;
   signal kbd_bad    : std_logic_vector(1 downto 0) := "00";
   signal kbd_sent   : std_logic;
   signal kbd_answer : std_logic := '1';
   signal kbd_delay  : time      := 1 ms;
   signal kbd_hang   : std_logic := '0';
   signal kbd_deaf   : std_logic := '0';
   signal kbd_nak    : std_logic := '0';
   signal kbd_cmd    : std_logic_vector(7 downto 0);
   signal kbd_cmds   : natural;
   signal kbd_errs   : natural;

   type t_cmds is array (natural range <>) of std_logic_vector(7 downto 0);

   signal cmd_log : t_cmds(1 to 128);

   -- From one try of the LEDs to the next, once those at once are used up
   constant C_AGAIN_MS : natural := 700;

   -- The Danish layout (issue #267): the keys of the top row from the one
   -- left of 1, then those right of P, of L, and of M, the one beside the
   -- left SHIFT, and M and A, and their bytes of ISO 8859-1
   constant C_DK_CODES : t_cmds(1 to 24) := (
      X"0E", X"16", X"1E", X"26", X"25", X"2E", X"36", X"3D", X"3E", X"46", X"45", X"4E", X"55",
      X"54", X"5B", X"4C", X"52", X"5D", X"41", X"49", X"4A", X"61", X"3A", X"1C");

   function c(n : natural) return character is
   begin
      return character'val(n);
   end function c;

   constant C_DK_NORMAL : string := c(16#BD#) & "1234567890+" & c(16#B4#) &
                                    c(16#E5#) & c(16#A8#) & c(16#E6#) & c(16#F8#) & "',.-<ma";
   constant C_DK_SHIFT  : string := c(16#A7#) & "!""#" & c(16#A4#) & "%&/()=?`" &
                                    c(16#C5#) & "^" & c(16#C6#) & c(16#D8#) & "*;:_>MA";
   constant C_DK_ALTGR  : string := c(16#BD#) & "1@" & c(16#A3#) & "$56{[]}+|" &
                                    c(16#E5#) & "~" & c(16#E6#) & c(16#F8#) & "',.-\" & c(16#B5#) & "a";
   constant C_DK_CAPS   : string := c(16#BD#) & "1234567890+" & c(16#B4#) &
                                    c(16#C5#) & c(16#A8#) & c(16#C6#) & c(16#D8#) & "',.-<MA";

   -- The layout: 0 for US English, 1 for Danish
   signal danish : std_logic := '0';

   signal code_valid : std_logic;
   signal code       : std_logic_vector(7 downto 0);

   signal valid : std_logic;
   signal ready : std_logic := '1';
   signal data  : std_logic_vector(7 downto 0);

   signal rx_str : string(1 to 256);
   signal rx_len : natural := 0;

   signal toggle  : std_logic;
   signal toggles : natural := 0;

   -- The keys held down, by their HID IDs (kbd_ps2_keys.vhd)
   signal keys : std_logic_vector(255 downto 0);

begin

   p_clk : process
   begin
      clk <= '1', '0' after 50 ns;
      wait for 100 ns;
   end process p_clk;

   i_kbd_ps2 : entity work.kbd_ps2
      generic map (
         G_CLOCK_HZ => C_CLOCK_HZ,
         G_AGAIN_MS => C_AGAIN_MS
      )
      port map (
         clk_i        => clk,
         rst_i        => rst,
         ps2_clk_i    => to_x01(ps2_clk),
         ps2_data_i   => to_x01(ps2_data),
         ps2_clk_o    => ps2_clk_out,
         ps2_data_o   => ps2_data_out,
         leds_i       => leds,
         data_valid_o => code_valid,
         data_o       => code
      ); -- i_kbd_ps2

   i_kbd_ps2_ascii : entity work.kbd_ps2_ascii
      port map (
         clk_i        => clk,
         rst_i        => rst,
         danish_i     => danish,
         code_valid_i => code_valid,
         code_i       => code,
         data_valid_o => valid,
         data_ready_i => ready,
         data_o       => data,
         leds_o       => leds
      ); -- i_kbd_ps2_ascii

   -- The lines are open drain, with pull-ups
   ps2_clk  <= 'H';
   ps2_data <= 'H';
   ps2_clk  <= '0' when ps2_clk_out = '0' else 'Z';
   ps2_data <= '0' when ps2_data_out = '0' else 'Z';

   i_ps2_kbd_model : entity work.ps2_kbd_model
      generic map (
         G_HALF => C_HALF
      )
      port map (
         ps2_clk_io  => ps2_clk,
         ps2_data_io => ps2_data,
         send_i      => kbd_send,
         byte_i      => kbd_byte,
         bits_i      => kbd_bits,
         bad_i       => kbd_bad,
         sent_o      => kbd_sent,
         answer_i    => kbd_answer,
         delay_i     => kbd_delay,
         hang_i      => kbd_hang,
         deaf_i      => kbd_deaf,
         nak_i       => kbd_nak,
         cmd_o       => kbd_cmd,
         cmds_o      => kbd_cmds,
         errs_o      => kbd_errs
      ); -- i_ps2_kbd_model

   p_cmds : process (kbd_cmds)
   begin
      if kbd_cmds > 0 then
         cmd_log(kbd_cmds) <= kbd_cmd;
      end if;
   end process p_cmds;

   i_kbd_ps2_toggle : entity work.kbd_ps2_toggle
      port map (
         clk_i        => clk,
         rst_i        => rst,
         code_valid_i => code_valid,
         code_i       => code,
         toggle_o     => toggle
      ); -- i_kbd_ps2_toggle

   i_kbd_ps2_keys : entity work.kbd_ps2_keys
      port map (
         clk_i        => clk,
         rst_i        => rst,
         code_valid_i => code_valid,
         code_i       => code,
         keys_o       => keys
      ); -- i_kbd_ps2_keys


   p_rx : process (clk)
   begin
      if rising_edge(clk) then
         if valid = '1' and ready = '1' then
            rx_str(rx_len + 1) <= character'val(to_integer(data));
            rx_len             <= rx_len + 1;
         end if;
         if toggle = '1' then
            toggles <= toggles + 1;
         end if;
      end if;
   end process p_rx;


   p_main : process
      variable pos_v     : natural := 0;
      variable cmd_pos_v : natural := 0;

      -- Send the first n bits of a frame of byte b, then a pause. bad flips
      -- the start ("01"), parity ("10"), or stop bit ("11").
      procedure send(b   : std_logic_vector(7 downto 0);
                     n   : natural                      := 11;
                     bad : std_logic_vector(1 downto 0) := "00") is
      begin
         kbd_byte <= b;
         kbd_bits <= n;
         kbd_bad  <= bad;
         kbd_send <= not kbd_send;
         wait for 0 ns;
         wait until kbd_sent = kbd_send;
      end procedure send;

      -- A key pressed and released, with E0 before its code if ext
      procedure tap(c : std_logic_vector(7 downto 0); ext : boolean := false) is
      begin
         if ext then
            send(X"E0");
         end if;
         send(c);
         if ext then
            send(X"E0");
         end if;
         send(X"F0");
         send(c);
      end procedure tap;

      procedure press(c : std_logic_vector(7 downto 0)) is
      begin
         send(c);
      end procedure press;

      procedure lift(c : std_logic_vector(7 downto 0)) is
      begin
         send(X"F0");
         send(c);
      end procedure lift;

      -- The commands that the keyboard took since the last check must be
      -- the bytes of v, which come within 5 s, and no more within 25 ms.
      procedure expect_cmds(v : std_logic_vector) is
         constant C_N : natural := v'length / 8;
         variable v_v : std_logic_vector(v'length - 1 downto 0);
      begin
         v_v := v;
         if kbd_cmds < cmd_pos_v + C_N then
            wait until kbd_cmds >= cmd_pos_v + C_N for 5 sec;
         end if;
         wait for 25 ms;
         assert kbd_cmds = cmd_pos_v + C_N and kbd_errs = 0
            report "tb_ps2: expected " & integer'image(C_N) & " commands, got " &
                   integer'image(kbd_cmds - cmd_pos_v) & ", and " &
                   integer'image(kbd_errs) & " bad ones"
            severity failure;
         for i in 0 to C_N - 1 loop
            assert cmd_log(cmd_pos_v + 1 + i) = v_v(v'length - 1 - 8 * i downto v'length - 8 - 8 * i)
               report "tb_ps2: command " & integer'image(i) & " is " &
                      to_hstring(cmd_log(cmd_pos_v + 1 + i)) & ", not " &
                      to_hstring(v_v(v'length - 1 - 8 * i downto v'length - 8 - 8 * i))
               severity failure;
         end loop;
         cmd_pos_v := kbd_cmds;
      end procedure expect_cmds;

      -- The bytes sent since the last check must be s.
      procedure expect(s : string) is
      begin
         assert rx_len = pos_v + s'length and rx_str(pos_v + 1 to rx_len) = s
            report "tb_ps2: expected """ & s & """, got """ &
                   rx_str(pos_v + 1 to rx_len) & """"
            severity failure;
         pos_v := rx_len;
      end procedure expect;

   begin
      rst <= '1';
      wait for 1 us;
      wait until rising_edge(clk);
      rst <= '0';
      wait for 10 us;

      report "tb_ps2: the LEDs are set off at reset";
      expect_cmds(X"ED00");

      report "tb_ps2: keys";
      tap(X"1C");                    -- A
      tap(X"16");                    -- 1
      tap(X"29");                    -- space
      tap(X"5A");                    -- Enter
      tap(X"66");                    -- Backspace
      expect("a1 " & C_CR & C_DEL);

      report "tb_ps2: SHIFT";
      press(X"12");
      tap(X"2D");                    -- R
      tap(X"16");                    -- 1
      lift(X"12");
      press(X"59");
      tap(X"54");                    -- [
      lift(X"59");
      tap(X"54");
      expect("R!{[");

      report "tb_ps2: CAPS LOCK, which a repeat does not switch back";
      press(X"58");
      press(X"58");
      lift(X"58");
      tap(X"1C");                    -- A
      tap(X"26");                    -- 3
      expect_cmds(X"ED04");          -- the CAPS LOCK LED on
      tap(X"58");
      tap(X"1C");
      expect("A3a");
      expect_cmds(X"ED00");          -- and off

      report "tb_ps2: CTRL, left and right";
      press(X"14");
      tap(X"21");                    -- C
      lift(X"14");
      send(X"E0");
      press(X"14");
      tap(X"1B");                    -- S
      send(X"E0");
      lift(X"14");
      tap(X"21");
      expect(character'val(3) & character'val(19) & "c");

      report "tb_ps2: CTRL with Backspace and Delete keeps DEL";
      press(X"14");
      tap(X"66");                    -- Backspace
      tap(X"71", true);              -- Delete
      lift(X"14");
      expect(C_DEL & C_DEL);

      report "tb_ps2: the cursor keys, Delete, and the keypad with Num Lock off";
      tap(X"75", true);              -- up
      tap(X"72", true);              -- down
      tap(X"74", true);              -- right
      tap(X"6B", true);              -- left
      tap(X"71", true);              -- Delete
      tap(X"6B");                    -- the keypad's 4, or the PIC24's left
      tap(X"4A", true);              -- the keypad's /
      tap(X"7C");                    -- the keypad's *
      expect(C_ESC & "[A" & C_ESC & "[B" & C_ESC & "[C" & C_ESC & "[D" & C_DEL &
             C_ESC & "[D" & "/*");

      report "tb_ps2: the Nexys4DDR's PIC24's up and down, the keypad's 8 and 2";
      tap(X"75");
      tap(X"72");
      tap(X"74");                    -- the keypad's 6
      tap(X"71");                    -- the keypad's dot
      tap(X"69");                    -- the keypad's 1, nothing
      tap(X"73");                    -- the keypad's 5, nothing
      tap(X"70");                    -- the keypad's 0, nothing
      tap(X"16");                    -- 1
      expect(C_ESC & "[A" & C_ESC & "[B" & C_ESC & "[C" & C_DEL & "1");

      report "tb_ps2: Num Lock on gives the keypad's digits, a held one switches once";
      press(X"77");
      press(X"77");                  -- the repeat of a held key
      lift(X"77");
      tap(X"69");
      tap(X"72");
      tap(X"7A");
      tap(X"6B");
      tap(X"73");
      tap(X"74");
      tap(X"6C");
      tap(X"75");
      tap(X"7D");
      tap(X"70");
      tap(X"71");
      tap(X"75", true);              -- up, with E0, stays up
      expect("1234567890." & C_ESC & "[A");
      expect_cmds(X"ED02");          -- the Num Lock LED on

      report "tb_ps2: Pause, CTRL with Num Lock, leaves Num Lock on";
      send(X"E1");
      send(X"14");
      send(X"77");
      send(X"E1");
      send(X"F0");
      send(X"14");
      send(X"F0");
      send(X"77");
      tap(X"6B");
      expect("4");
      expect_cmds("");

      report "tb_ps2: Num Lock again switches it off";
      tap(X"77");
      tap(X"6B");
      expect(C_ESC & "[D");
      expect_cmds(X"ED00");

      report "tb_ps2: the function keys, as xterm sends them";
      tap(X"05");                    -- F1
      tap(X"0C");                    -- F4
      tap(X"03");                    -- F5
      tap(X"83");                    -- F7, the code above 7F
      press(X"12");
      tap(X"78");                    -- F11, also with SHIFT
      lift(X"12");
      tap(X"07");                    -- F12
      expect(C_ESC & "OP" & C_ESC & "OS" & C_ESC & "[15~" & C_ESC & "[18~" &
             C_ESC & "[23~" & C_ESC & "[24~");

      report "tb_ps2: Home, Page Up, and Page Down, and the keypad's 7, 9, and 3";
      tap(X"6C", true);              -- Home
      tap(X"7D", true);              -- Page Up
      tap(X"7A", true);              -- Page Down
      tap(X"6C");                    -- the keypad's 7, Home with Num Lock off
      tap(X"77");                    -- Num Lock on
      tap(X"6C");                    -- the keypad's 7
      tap(X"7D");                    -- the keypad's 9
      tap(X"7A");                    -- the keypad's 3
      tap(X"77");                    -- Num Lock off again
      expect(C_ESC & "[H" & C_ESC & "[5~" & C_ESC & "[6~" & C_ESC & "[H" & "793");
      expect_cmds("");               -- no change after 100 ms

      report "tb_ps2: a key repeats as the keyboard repeats it";
      press(X"22");                  -- X
      press(X"22");
      press(X"22");
      lift(X"22");
      expect("xxx");

      report "tb_ps2: the keys held down, by their HID IDs";
      assert keys = (keys'range => '0')
         report "tb_ps2: keys held with none pressed"
         severity failure;
      press(X"1C");                  -- A
      press(X"1C");                  -- its repeat
      assert keys = (255 downto 5 => '0') & '1' & "0000"
         report "tb_ps2: A is not HID 0x04 alone"
         severity failure;
      press(X"12");                  -- Left Shift
      send(X"E0");
      press(X"6B");                  -- Left, E0 6B
      assert keys(16#04#) = '1' and keys(16#E1#) = '1' and keys(16#50#) = '1' and
             keys(16#5C#) = '0'
         report "tb_ps2: A, Left Shift, and Left are not 0x04, 0xE1, and 0x50"
         severity failure;
      lift(X"1C");
      assert keys(16#04#) = '0' and keys(16#E1#) = '1' and keys(16#50#) = '1'
         report "tb_ps2: A's release did not clear its bit alone"
         severity failure;
      send(X"E0");
      lift(X"6B");
      assert keys(16#50#) = '0' and keys(16#E1#) = '1'
         report "tb_ps2: E0 F0 6B did not release Left"
         severity failure;
      press(X"72");                  -- the PIC24's Down, without E0
      assert keys(16#51#) = '1' and keys(16#5A#) = '0'
         report "tb_ps2: 72 without E0 is not Down, 0x51"
         severity failure;
      lift(X"72");
      press(X"75");                  -- the PIC24's Up
      assert keys(16#52#) = '1' and keys(16#60#) = '0' and keys(16#51#) = '0'
         report "tb_ps2: 75 without E0 is not Up, 0x52, or Down stayed"
         severity failure;
      lift(X"75");
      press(X"6B");                  -- the PIC24's Left
      press(X"59");                  -- Right Shift
      assert keys(16#50#) = '1' and keys(16#E5#) = '1' and keys(16#5C#) = '0' and
             keys(16#52#) = '0'
         report "tb_ps2: 6B without E0 and Right Shift are not 0x50 and 0xE5"
         severity failure;
      send(X"AA");                   -- a keyboard plugged in releases all
      send(X"FA");
      assert keys = (keys'range => '0')
         report "tb_ps2: AA did not clear the keys held"
         severity failure;
      lift(X"12");
      lift(X"6B");
      lift(X"59");
      expect_cmds(X"ED00");          -- the LEDs again, after AA
      expect("aa" & C_ESC & "[D" & C_ESC & "[B" & C_ESC & "[A" & C_ESC & "[D");

      report "tb_ps2: the US layout has no AltGr, and no byte for 61";
      send(X"E0");
      press(X"11");                  -- AltGr
      tap(X"1E");                    -- 2
      send(X"E0");
      lift(X"11");
      tap(X"61");                    -- beside the left SHIFT
      expect("2");

      report "tb_ps2: the Danish layout: each key that differs, and some that do not";
      danish <= '1';
      wait for 1 us;
      for i in C_DK_CODES'range loop
         tap(C_DK_CODES(i));
      end loop;
      expect(C_DK_NORMAL);
      press(X"12");
      for i in C_DK_CODES'range loop
         tap(C_DK_CODES(i));
      end loop;
      lift(X"12");
      expect(C_DK_SHIFT);

      report "tb_ps2: AltGr in the Danish layout";
      send(X"E0");
      press(X"11");
      for i in C_DK_CODES'range loop
         tap(C_DK_CODES(i));
      end loop;
      tap(X"24");                    -- E, the euro sign, nothing
      tap(X"29");                    -- space, as without AltGr
      tap(X"75", true);              -- up, likewise
      send(X"E0");
      lift(X"11");
      tap(X"3E");                    -- 8, after the release
      press(X"11");                  -- the left Alt is no AltGr
      tap(X"3E");
      lift(X"11");
      expect(C_DK_ALTGR & " " & C_ESC & "[A" & "88");

      report "tb_ps2: CAPS LOCK in the Danish layout changes the letters alone";
      tap(X"58");
      for i in C_DK_CODES'range loop
         tap(C_DK_CODES(i));
      end loop;
      tap(X"58");
      expect(C_DK_CAPS);
      expect_cmds("");               -- on and off with no 100 ms without keys

      report "tb_ps2: CTRL in the Danish layout";
      press(X"14");
      tap(X"4C");                    -- ae, nothing
      tap(X"54");                    -- a with a ring, nothing
      tap(X"0E");                    -- one half, nothing
      tap(X"21");                    -- C
      tap(X"75", true);              -- up
      send(X"E0");
      press(X"11");
      tap(X"3E");                    -- AltGr with 8 is [, so ESC
      send(X"E0");
      lift(X"11");
      lift(X"14");
      expect(character'val(3) & C_ESC & "[A" & C_ESC);

      report "tb_ps2: the key beside the left SHIFT, held, is HID 0x64";
      press(X"61");
      assert keys(16#64#) = '1'
         report "tb_ps2: 61 is not 0x64"
         severity failure;
      lift(X"61");
      assert keys(16#64#) = '0'
         report "tb_ps2: 0x64 was not released"
         severity failure;
      expect("<");

      report "tb_ps2: back to the US layout";
      danish <= '0';
      wait for 1 us;
      tap(X"4C");
      expect(";");

      report "tb_ps2: keys without a byte, and answers from the keyboard";
      tap(X"7E");                    -- Scroll Lock
      tap(X"11");                    -- Alt
      tap(X"1F", true);              -- the left Windows key
      send(X"AA");                   -- the self-test passed
      send(X"FA");                   -- acknowledge
      tap(X"1D");                    -- W
      expect("w");
      expect_cmds(X"ED00");          -- the LEDs again, after AA

      report "tb_ps2: a keyboard that answers late gets the LED byte";
      kbd_delay <= 50 ms;
      tap(X"58");                    -- CAPS LOCK on
      expect_cmds(X"ED04");
      tap(X"58");                    -- CAPS LOCK off
      expect_cmds(X"ED00");
      kbd_delay <= 1 ms;

      report "tb_ps2: a keyboard that hangs after the LED byte gets ED again";
      kbd_hang <= '1';
      tap(X"58");                    -- CAPS LOCK on
      wait until kbd_cmds = cmd_pos_v + 2;
      kbd_hang <= '0';
      expect_cmds(X"ED04ED04");
      tap(X"58");                    -- CAPS LOCK off
      expect_cmds(X"ED00");

      report "tb_ps2: a keyboard that does not clock ED in gets it again";
      kbd_deaf <= '1';
      tap(X"58");                    -- CAPS LOCK on
      wait for 250 ms;               -- the first ED has started, and waits
      kbd_deaf <= '0';
      expect_cmds(X"ED04");
      tap(X"58");                    -- CAPS LOCK off
      expect_cmds(X"ED00");

      report "tb_ps2: a keyboard that answers FE gets the change again";
      kbd_nak <= '1';
      tap(X"58");                    -- CAPS LOCK on
      wait until kbd_cmds = cmd_pos_v + 1;
      wait for 10 ms;                -- FE to ED
      kbd_nak <= '0';
      expect_cmds(X"EDED04");
      tap(X"58");                    -- CAPS LOCK off
      expect_cmds(X"ED00");

      report "tb_ps2: a keyboard that hangs in every try is asked until it answers";
      kbd_hang <= '1';
      tap(X"58");                    -- CAPS LOCK on
      wait until kbd_cmds = cmd_pos_v + 10;
      kbd_hang <= '0';
      expect_cmds(X"ED04ED04ED04ED04ED04ED04");
      wait for 2 * C_AGAIN_MS * 1 ms;
      expect_cmds("");               -- the FA ended it
      tap(X"58");                    -- CAPS LOCK off
      expect_cmds(X"ED00");

      report "tb_ps2: a keyboard that has not answered since AA gets ED and " &
             "the LED byte three times a change, and no more";
      kbd_answer <= '0';
      send(X"AA");                   -- plugged in
      expect_cmds(X"ED00ED00ED00");
      wait for 250 ms + 2 * C_AGAIN_MS * 1 ms;
      expect_cmds("");
      tap(X"58");                    -- CAPS LOCK on
      tap(X"1C");                    -- A
      expect_cmds(X"ED04ED04ED04");
      wait for 250 ms;               -- the wait for the last FA ends

      report "tb_ps2: AA after the tries are used up gets all three again";
      tap(X"58");                    -- CAPS LOCK off
      tap(X"1C");
      expect("Aa");
      send(X"AA");
      expect_cmds(X"ED00ED00ED00");
      wait for 250 ms;
      kbd_answer <= '1';

      report "tb_ps2: the LEDs change only after 100 ms without keys";
      tap(X"77");                    -- Num Lock on
      for i in 1 to 8 loop
         wait for 50 ms;
         tap(X"1C");
      end loop;
      expect_cmds("");
      expect("aaaaaaaa");
      expect_cmds(X"ED02");
      tap(X"77");                    -- Num Lock off
      expect_cmds(X"ED00");

      report "tb_ps2: bad frames are dropped";
      send(X"1C", 11, "01");         -- start bit
      send(X"1C", 11, "10");         -- parity
      send(X"1C", 11, "11");         -- stop bit
      tap(X"15");                    -- Q
      expect("q");

      report "tb_ps2: half a frame is dropped after a pause";
      send(X"F0", 5);
      wait for 300 us;
      tap(X"15");
      expect("q");

      report "tb_ps2: the bytes wait while they are not taken";
      ready <= '0';
      tap(X"75", true);              -- up
      tap(X"1C");                    -- A, while they wait, gives nothing
      ready <= '1';
      wait for 10 us;
      expect(C_ESC & "[A");

      report "tb_ps2: Scroll Lock toggles once while held, and not in Ctrl+Break";
      -- The Scroll Lock above made the first pulse.
      assert toggles = 1
         report "tb_ps2: Scroll Lock gave " & integer'image(toggles) & " pulses, not 1"
         severity failure;
      press(X"7E");
      press(X"7E");
      press(X"7E");
      lift(X"7E");
      assert toggles = 2
         report "tb_ps2: a held Scroll Lock gave " & integer'image(toggles - 1) & " pulses, not 1"
         severity failure;
      press(X"14");                  -- CTRL, then Break
      send(X"E0");
      send(X"7E");
      send(X"E0");
      lift(X"7E");
      lift(X"14");
      tap(X"7E");
      assert toggles = 3
         report "tb_ps2: Ctrl+Break toggled, or Scroll Lock after it did not"
         severity failure;
      expect("");

      report "tb_ps2: PASS";
      stop(0);
   end process p_main;

end architecture simulation;
