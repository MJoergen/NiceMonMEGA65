-- A memory of the block for video at 0xFFFD0000-7FFF of nice_cpu's
-- doc/DEVICES.md §1.12 and §13 (vid_mem.vhd): 2^G_ADDR_BITS words of
-- G_DATA_BITS bits, in block RAM, with a port for the bus in the system
-- clock domain and a read port for the display in the VGA clock domain.
--
-- THEORY OF OPERATION
-- Port A writes a_wdata_i at a_addr_i with a_we_i, and gives the word at
-- a_addr_i on a_rdata_o in the next cycle, as block RAM reads. Port B
-- gives the word at b_addr_i on b_rdata_o in the next cycle of its clock.
-- It is an entity of its own, so that Vivado makes block RAM of it, not
-- LUTRAM, as a memory with two clocks must be (CLAUDE.md).
--
-- RESET
-- None. The memory starts as zeros, and nicemon.vhd's clear zeros it.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

entity vid_ram is
   generic (
      G_ADDR_BITS : natural;
      G_DATA_BITS : natural
   );
   port (
      a_clk_i   : in  std_logic;
      a_we_i    : in  std_logic;
      a_addr_i  : in  std_logic_vector(G_ADDR_BITS - 1 downto 0);
      a_wdata_i : in  std_logic_vector(G_DATA_BITS - 1 downto 0);
      a_rdata_o : out std_logic_vector(G_DATA_BITS - 1 downto 0) := (others => '0');

      b_clk_i   : in  std_logic;
      b_addr_i  : in  std_logic_vector(G_ADDR_BITS - 1 downto 0);
      b_rdata_o : out std_logic_vector(G_DATA_BITS - 1 downto 0) := (others => '0')
   );
end entity vid_ram;

architecture synthesis of vid_ram is

   type t_mem is array (0 to 2 ** G_ADDR_BITS - 1) of std_logic_vector(G_DATA_BITS - 1 downto 0);

   signal mem : t_mem := (others => (others => '0'));

   attribute ram_style : string;
   attribute ram_style of mem : signal is "block";

begin

   p_a : process (a_clk_i)
   begin
      if rising_edge(a_clk_i) then
         if a_we_i = '1' then
            mem(to_integer(a_addr_i)) <= a_wdata_i;
         end if;
         a_rdata_o <= mem(to_integer(a_addr_i));
      end if;
   end process p_a;

   p_b : process (b_clk_i)
   begin
      if rising_edge(b_clk_i) then
         b_rdata_o <= mem(to_integer(b_addr_i));
      end if;
   end process p_b;

end architecture synthesis;
