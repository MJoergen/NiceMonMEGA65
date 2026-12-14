-- The memory of the NiceMon system (src/mem.vhd), with its properties, for
-- SymbiYosys. The inputs are free but for what nicemon promises: a clear
-- starts only while none runs or ends, and meets no request (f_clr_alone
-- of src/nicemon.vhd), no request is taken while the memory is
-- cleared, and none in the cycle after a write to the ROM. The RAM has 16 words, the ROM 4, formal/rom.bin, and the screen
-- 8, so that a clear takes 16 cycles; the properties do not depend on the
-- sizes. The RAM starts with any words, as in formal/nicemon.sby.
--
-- With G_MODEL, it also checks the words read against a model: one word of
-- the RAM and one of the screen, each at an address that the solver picks,
-- and the ROM, with the words of rom.bin. A read of a model's word returns
-- the word last written there, or 0 after a clear, through port B and port
-- A alike, also a write to the ROM's range while the ROM was shown, as it
-- writes the RAM under it, which a read at another address of the word
-- returns while the ROM is shown (issue #210); the link's rom_hidden_i and the core's
-- rom_hide_i, both free, hide the ROM, or BASIC's part of it, word 3
-- (issue #177). A read of the ROM while it is shown returns the ROM's word, of
-- rom.bin in the monitor's part, words 0 to 2, and in BASIC's part, word
-- 3, the word last written there by the link, or by the core before its
-- write to the monitor's part, the lock; a fetch in
-- the I/O page returns 0, and a clear ends in 16 cycles. The byte windows
-- of nice_cpu's DEVICES.md §9 reach the model's words too: a write changes
-- the byte or the halfword of its window, and a read returns it, zero- or
-- sign-extended. A word is known when each of its bytes is. k-induction
-- cannot relate the model's words to the memory's, so "model" proves these
-- with PDR instead.
--
-- RESET
-- The first cycle is a reset.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

entity formal_mem is
   generic (
      G_MODEL : boolean := false
   );
   port (
      clk_i        : in  std_logic;
      rst_i        : in  std_logic;
      rom_hidden_i : in  std_logic;
      rom_hide_i   : in  std_logic_vector(1 downto 0);
      link_i       : in  std_logic;
      core_rst_i   : in  std_logic;
      ibus_cyc_i   : in  std_logic;
      ibus_stb_i   : in  std_logic;
      ibus_addr_i  : in  std_logic_vector(30 downto 0);
      stb_i        : in  std_logic;
      we_i         : in  std_logic;
      addr_i       : in  std_logic_vector(31 downto 0);
      wdata_i      : in  std_logic_vector(31 downto 0);
      clear_i      : in  std_logic
   );
end entity formal_mem;

architecture synthesis of formal_mem is

   constant C_RAM_BITS : natural := 4;
   constant C_SCR_BITS : natural := 3;
   constant C_ROM_BITS : natural := 2;
   -- BASIC's part of the ROM, from word 3, which no single address bit
   -- marks, as BASIC_BASE does not on the boards
   constant C_ROM_BASIC : natural := 3;

   signal ibus_data  : std_logic_vector(63 downto 0);
   signal rdata      : std_logic_vector(31 downto 0);
   signal rdata_win  : std_logic_vector(31 downto 0);
   signal clearing   : std_logic;
   signal clear_done : std_logic;
   signal rom_wr     : std_logic;

begin

   -- psl default clock is rising_edge(clk_i);
   -- psl f_initial_reset : assume rst_i;

   -- psl f_clear_req : assume always
   --    clear_i = '1' -> clearing = '0' and clear_done = '0' and stb_i = '0';
   -- psl f_req : assume always stb_i = '1' -> clearing = '0';
   -- psl f_rom_wait : assume always {rom_wr} |=> {not stb_i};


   i_mem : entity work.mem
      generic map (
         G_RAM_ADDR_BITS => C_RAM_BITS,
         G_SCR_ADDR_BITS => C_SCR_BITS,
         G_ROM_FILE      => "rom.bin",
         G_ROM_ADDR_BITS => C_ROM_BITS,
         G_ROM_BASIC     => C_ROM_BASIC,
         G_FORMAL        => true
      )
      port map (
         clk_i        => clk_i,
         rst_i        => rst_i,
         rom_hidden_i => rom_hidden_i,
         rom_hide_i   => rom_hide_i,
         link_i       => link_i,
         rom_wr_o     => rom_wr,
         core_rst_i   => core_rst_i,
         ibus_cyc_i   => ibus_cyc_i,
         ibus_stb_i   => ibus_stb_i,
         ibus_addr_i  => ibus_addr_i,
         ibus_ack_o   => open,
         ibus_data_o  => ibus_data,
         stb_i        => stb_i,
         we_i         => we_i,
         addr_i       => addr_i,
         wdata_i      => wdata_i,
         rdata_o      => rdata,
         rdata_win_o  => rdata_win,
         clear_i      => clear_i,
         clearing_o   => clearing,
         clear_done_o => clear_done,
         scr_we_o     => open,
         scr_addr_o   => open,
         scr_data_o   => open
      ); -- i_mem

   gen_model : if G_MODEL generate

      -- The words of rom.bin
      type     t_rom is array (0 to 2 ** C_ROM_BITS - 1) of std_logic_vector(31 downto 0);
      constant C_ROM : t_rom := (X"A0000001", X"B0000002", X"C0000003", X"D0000004");

      -- The ROM's words, and the lock of BASIC's part, and a
      -- write to the ROM in the cycle before, which reaches it in this one
      signal f_rom    : t_rom     := C_ROM;
      signal f_lock   : std_logic := '0';
      signal f_rom_wr : std_logic := '0';

      -- Where an address lands, decided here apart from mem.vhd
      type t_where is (W_RAM, W_ROM, W_SCR);

      -- The window of a data address, 1 to 5, or 0 for none, and the word
      -- that it reaches (DEVICES.md §9)
      function window(addr : std_logic_vector(31 downto 0)) return natural is
      begin
         if addr(31 downto 28) >= 1 and addr(31 downto 28) <= 5 then
            return to_integer(addr(31 downto 28));
         end if;
         return 0;
      end function window;

      function word(addr : std_logic_vector(31 downto 0)) return std_logic_vector is
      begin
         if window(addr) = 0 then
            return addr;
         end if;
         return "000000" & addr(27 downto 2);
      end function word;

      -- The bytes of a word, byte 0 first
      type t_bytes is array (0 to 3) of std_logic_vector(7 downto 0);

      function bytes(w : std_logic_vector(31 downto 0)) return t_bytes is
      begin
         return (w(7 downto 0), w(15 downto 8), w(23 downto 16), w(31 downto 24));
      end function bytes;

      -- Whether a write through window n at addr changes byte i
      function changes(n : natural; addr : std_logic_vector(31 downto 0); i : natural) return boolean is
      begin
         if n = 2 or n = 3 then
            return to_integer(addr(1 downto 0)) = i;
         elsif n = 4 or n = 5 then
            return to_integer(addr(1 downto 1)) = i / 2;
         end if;
         return true;
      end function changes;

      -- What a write of value through window n at addr leaves in w
      function written(n    : natural; addr : std_logic_vector(31 downto 0);
                       w, value : std_logic_vector(31 downto 0)) return std_logic_vector is
         variable b_v : t_bytes := bytes(w);
         variable v_v : t_bytes := bytes(value);
      begin
         for i in 0 to 3 loop
            if changes(n, addr, i) then
               if n = 2 or n = 3 then
                  b_v(i) := v_v(0);
               elsif n = 4 or n = 5 then
                  b_v(i) := v_v(i mod 2);
               else
                  b_v(i) := v_v(i);
               end if;
            end if;
         end loop;
         return b_v(3) & b_v(2) & b_v(1) & b_v(0);
      end function written;

      -- What a read through window n at addr returns of w
      function read(n : natural; addr : std_logic_vector(31 downto 0);
                    w : std_logic_vector(31 downto 0)) return std_logic_vector is
         variable b_v : t_bytes := bytes(w);
         variable x_v : t_bytes := b_v;
         variable s_v : std_logic;
      begin
         if n = 2 or n = 3 then
            x_v(0) := b_v(to_integer(addr(1 downto 0)));
            s_v    := '0';
            if n = 3 then
               s_v := x_v(0)(7);
            end if;
            x_v(1 to 3) := (others => (others => s_v));
         elsif n = 4 or n = 5 then
            x_v(0) := b_v(2 * to_integer(addr(1 downto 1)));
            x_v(1) := b_v(2 * to_integer(addr(1 downto 1)) + 1);
            s_v    := '0';
            if n = 5 then
               s_v := x_v(1)(7);
            end if;
            x_v(2 to 3) := (others => (others => s_v));
         end if;
         return x_v(3) & x_v(2) & x_v(1) & x_v(0);
      end function read;

      function where(addr   : std_logic_vector(31 downto 0); hidden : std_logic;
                     hide   : std_logic_vector(1 downto 0)) return t_where is
      begin
         if addr(31 downto 16) = X"FFFF" and addr(15 downto C_SCR_BITS) = 0 then
            return W_SCR;
         elsif hidden = '0' and hide(1) = '0' and addr(31 downto C_ROM_BITS) = 0 and
               not (hide(0) = '1' and to_integer(addr(C_ROM_BITS - 1 downto 0)) >= C_ROM_BASIC) then
            return W_ROM;
         end if;
         return W_RAM;
      end function where;

      -- The model's addresses, which the solver picks, their words, and
      -- whether those are known: after a write, or a clear
      signal f_ram_addr : std_logic_vector(C_RAM_BITS - 1 downto 0);
      signal f_scr_addr : std_logic_vector(C_SCR_BITS - 1 downto 0);
      signal f_ram_word : std_logic_vector(31 downto 0);
      signal f_scr_word : std_logic_vector(31 downto 0);
      signal f_ram_ok   : std_logic_vector(3 downto 0) := "0000";
      signal f_scr_ok   : std_logic := '0';

      attribute anyconst : boolean;
      attribute anyconst of f_ram_addr : signal is true;
      attribute anyconst of f_scr_addr : signal is true;

      -- The word that port B must return in this cycle, and that port A
      -- must return in the low or the high half of its pair, when known
      signal f_b_chk  : std_logic := '0';
      signal f_b_word : std_logic_vector(31 downto 0);
      -- The whole word that rdata_o returns with it, when known
      signal f_b_full : std_logic := '0';
      signal f_b_raw  : std_logic_vector(31 downto 0);
      signal f_a_chk  : std_logic := '0';
      signal f_a_high : std_logic;
      signal f_a_word : std_logic_vector(31 downto 0);
      -- A fetch of the ROM, or of the I/O page
      signal f_a_rom  : std_logic := '0';
      signal f_a_pair : std_logic_vector(63 downto 0);
      signal f_a_io   : std_logic := '0';

      signal f_ibus_word : std_logic_vector(31 downto 0);

      -- A write through window 2 to the model's word of the RAM, and a
      -- checked read of it through window 5
      signal f_win_wr : std_logic := '0';
      signal f_win_rd : std_logic := '0';

      -- The cycles of the clear so far, which ends after 2^C_RAM_BITS
      signal f_clr_len : natural range 0 to 2 ** C_RAM_BITS := 0;
   begin

      f_ibus_word <= ibus_addr_i & '0';

      p_clr_len : process (clk_i)
      begin
         if rising_edge(clk_i) then
            if clearing = '1' and f_clr_len < 2 ** C_RAM_BITS then
               f_clr_len <= f_clr_len + 1;
            elsif clearing = '0' then
               f_clr_len <= 0;
            end if;
         end if;
      end process p_clr_len;

      p_model : process (clk_i)
         -- The model's word of the RAM, and its known bytes, after a clear
         -- that ends in this cycle
         variable ram_word_v : std_logic_vector(31 downto 0);
         variable ram_ok_v   : std_logic_vector(3 downto 0);
      begin
         if rising_edge(clk_i) then
            f_b_chk  <= '0';
            f_b_full <= '0';
            f_a_chk <= '0';
            f_a_rom <= '0';
            f_a_io  <= '0';
            f_win_wr <= '0';
            f_win_rd <= '0';
            f_rom_wr <= rom_wr;

            -- A clear makes the words unknown until it ends, and then 0. A
            -- write in the cycle that it ends comes after it.
            if clear_i = '1' then
               f_ram_ok <= "0000";
               f_scr_ok <= '0';
            end if;
            ram_word_v := f_ram_word;
            ram_ok_v   := f_ram_ok;
            if clear_done = '1' then
               ram_word_v := (others => '0');
               ram_ok_v   := "1111";
               f_ram_word <= (others => '0');
               f_scr_word <= (others => '0');
               f_ram_ok   <= "1111";
               f_scr_ok   <= '1';
            end if;

            -- Port B, at the word that the address or its window reaches. A
            -- write to the RAM, or to the shown ROM, writes the RAM.
            if stb_i = '1' and we_i = '1' and
               where(word(addr_i), rom_hidden_i, rom_hide_i) /= W_SCR and
               word(addr_i)(C_RAM_BITS - 1 downto 0) = f_ram_addr then
               f_ram_word <= written(window(addr_i), addr_i, ram_word_v, wdata_i);
               if window(addr_i) = 2 then
                  f_win_wr <= not rst_i;
               end if;
               for i in 0 to 3 loop
                  f_ram_ok(i) <= ram_ok_v(i);
                  if changes(window(addr_i), addr_i, i) then
                     f_ram_ok(i) <= '1';
                  end if;
               end loop;
            end if;

            if stb_i = '1' then

               case where(word(addr_i), rom_hidden_i, rom_hide_i) is
                  when W_RAM =>
                     if word(addr_i)(C_RAM_BITS - 1 downto 0) = f_ram_addr then
                        if we_i = '0' then
                           f_b_chk  <= and(f_ram_ok);
                           f_b_word <= read(window(addr_i), addr_i, f_ram_word);
                           f_b_full <= '1';
                           f_b_raw  <= f_ram_word;
                           if window(addr_i) = 5 then
                              f_win_rd <= and(f_ram_ok);
                           end if;
                        end if;
                     end if;

                  when W_SCR =>
                     if addr_i(C_SCR_BITS - 1 downto 0) = f_scr_addr then
                        if we_i = '1' then
                           f_scr_word <= wdata_i;
                           f_scr_ok   <= '1';
                        else
                           f_b_chk  <= f_scr_ok;
                           f_b_word <= f_scr_word;
                        end if;
                     end if;

                  when W_ROM =>
                     if we_i = '0' then
                        f_b_chk  <= '1';
                        f_b_word <= read(window(addr_i), addr_i,
                                         f_rom(to_integer(word(addr_i)(C_ROM_BITS - 1 downto 0))));
                     elsif to_integer(word(addr_i)(C_ROM_BITS - 1 downto 0)) < C_ROM_BASIC then
                        if link_i = '0' then
                           f_lock <= '1';
                        end if;
                     elsif link_i = '1' or f_lock = '0' then
                        f_rom(to_integer(word(addr_i)(C_ROM_BITS - 1 downto 0))) <= written(window(addr_i), addr_i,
                                                                                            f_rom(to_integer(word(addr_i)(C_ROM_BITS - 1 downto 0))), wdata_i);
                     end if;
               end case;

            end if;

            -- Port A, the pair of the word f_ibus_word
            if and(f_ibus_word(31 downto 8)) = '1' then
               f_a_io <= '1';
            else

               case where(f_ibus_word, rom_hidden_i, rom_hide_i) is
                  when W_RAM =>
                     if f_ibus_word(C_RAM_BITS - 1 downto 1) = f_ram_addr(C_RAM_BITS - 1 downto 1) then
                        f_a_chk  <= and(f_ram_ok);
                        f_a_high <= f_ram_addr(0);
                        f_a_word <= f_ram_word;
                     end if;

                  when W_SCR =>
                     if f_ibus_word(C_SCR_BITS - 1 downto 1) = f_scr_addr(C_SCR_BITS - 1 downto 1) then
                        f_a_chk  <= f_scr_ok;
                        f_a_high <= f_scr_addr(0);
                        f_a_word <= f_scr_word;
                     end if;

                  when W_ROM =>
                     -- A fetch in the cycle that a write reaches the ROM may
                     -- read either word
                     f_a_rom  <= not f_rom_wr;
                     f_a_pair <= f_rom(to_integer(f_ibus_word(C_ROM_BITS - 1 downto 1) & '1')) &
                                 f_rom(to_integer(f_ibus_word(C_ROM_BITS - 1 downto 0)));
               end case;

            end if;
         end if;
      end process p_model;

      -- psl f_model_b : assert always f_b_chk = '1' -> rdata_win = f_b_word;
      -- psl f_model_b_word : assert always f_b_chk = '1' and f_b_full = '1' -> rdata = f_b_raw;
      -- psl f_model_a : assert always
      --    f_a_chk = '1' -> (f_a_high = '0' and ibus_data(31 downto 0) = f_a_word) or
      --                     (f_a_high = '1' and ibus_data(63 downto 32) = f_a_word);
      -- psl f_model_rom : assert always f_a_rom = '1' -> ibus_data = f_a_pair;
      -- psl f_model_io : assert always f_a_io = '1' -> ibus_data = 0;
      -- psl f_model_clr : assert always clearing = '1' -> f_clr_len < 2 ** C_RAM_BITS;

      -- psl c_model_clear : cover {clear_done; f_b_chk[->1]};
      -- A byte written to the model's word of the RAM through window 2,
      -- and a checked read of it through window 5 later
      -- psl c_model_win : cover {f_win_wr; f_win_rd[->1]};
      -- A word of BASIC's part written by the core, the lock, and a read
      -- of a word that the link wrote there after it
      -- A word written under the shown ROM, and read back from the RAM
      -- once bit 0 hides BASIC's part
      -- psl c_model_under : cover
      --    {stb_i = '1' and we_i = '1' and rst_i = '0' and rom_hide_i = "00" and rom_hidden_i = '0' and
      --     word(addr_i)(C_RAM_BITS - 1 downto 0) = f_ram_addr and f_ram_addr = 3 and window(addr_i) = 0;
      --     true[*]; f_b_chk = '1' and f_b_full = '1' and rom_hide_i = "01"};
      -- psl c_model_rom : cover
      --    {f_lock = '0' and rom_wr = '1' and link_i = '0' and rst_i = '0'; true[*]; f_lock = '1';
      --     true[*]; rom_wr = '1' and link_i = '1'; true[*]; f_b_chk = '1' and f_lock = '1'};
   end generate gen_model;

end architecture synthesis;
