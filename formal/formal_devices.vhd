-- The devices of nice_cpu/hdl/src (src/devices.vhd), with their
-- properties, for SymbiYosys. The inputs are free but for what nicemon
-- promises: the core's request comes only while no device is busy or
-- stalls, and the link's only while no device is busy, is owed, or
-- stalls, and not with the core's. The core's does not come while the
-- core is held, nor in the cycle after a hold, which resets the devices:
-- the core has just left reset then. The hold changes only while the
-- link's request neither comes nor waits, as contract f_hold of
-- formal/debug_link_formal.vhd says. Each request is to a device's
-- address, 0xFFFFFF20-7F, 88-8F, B0-CF, with G_SOUND > 0 08-0F, or,
-- with G_SD_SLOTS > 0, A0-AF, or to the SD card's buffer as a block,
-- with core_buf_i or link_buf_i high. G_SOUND gives the devices the sound, as on
-- the MEGA65 or the Nexys4DDR, with the formal stand-ins of the
-- synthesizer and the sample player (src/devices.vhd).
-- G_SD_SLOTS gives the devices the SD card controller, in the boards'
-- configuration, without G_SD_HOLD_ACK, and its card's pins are free, as
-- are the network station's counts and status. The port for Ethernet
-- frames is in the boards' configuration too, without G_ETH_HOLD_ACK,
-- and its station gives no frame and sends none.
--
-- RESET
-- The first cycle is a reset.

library ieee;
   use ieee.std_logic_1164.all;

library work;
   use work.pipe_pkg.all;

entity formal_devices is
   generic (
      G_SD_SLOTS : natural range 0 to 2 := 0;
      G_SOUND    : natural range 0 to 2 := 2
   );
   port (
      clk_i        : in  std_logic;
      rst_i        : in  std_logic;
      hold_i       : in  std_logic;
      run_i        : in  std_logic;
      instret_i    : in  std_logic;
      core_cyc_i   : in  std_logic;
      core_stb_i   : in  std_logic;
      core_we_i    : in  std_logic;
      core_addr_i  : in  std_logic_vector(7 downto 0);
      core_buf_i   : in  std_logic;
      core_wdata_i : in  std_logic_vector(31 downto 0);
      link_stb_i   : in  std_logic;
      link_we_i    : in  std_logic;
      link_addr_i  : in  std_logic_vector(7 downto 0);
      link_buf_i   : in  std_logic;
      link_wdata_i : in  std_logic_vector(31 downto 0);
      sd_dat0_i    : in  std_logic_vector(1 downto 0);
      sd_cd_n_i    : in  std_logic_vector(1 downto 0);
      sd_wp_i      : in  std_logic_vector(1 downto 0);
      eth_rx_i     : in  std_logic_vector(31 downto 0);
      eth_rx_bad_i : in  std_logic_vector(31 downto 0);
      eth_tx_i     : in  std_logic_vector(31 downto 0);
      net_on_i     : in  std_logic;
      net_port_i   : in  std_logic_vector(15 downto 0);
      noise_i      : in  std_logic_vector(31 downto 0)
   );
end entity formal_devices;

architecture synthesis of formal_devices is

   signal busy  : std_logic;
   signal owed  : std_logic;
   signal stall : std_logic;

   -- Whether a low byte is a device's address
   -- or of the SD card's buffer as a block
   function is_dev(addr : std_logic_vector(7 downto 0); buf : std_logic) return boolean is
   begin
      if buf = '1' then
         return addr(7) = '0' and G_SD_SLOTS > 0;
      end if;
      return (addr(7 downto 3) = "00001" and G_SOUND > 0) or
             (addr(7) = '0' and addr(6 downto 5) /= "00") or
             addr(7 downto 3) = "10001" or
             (addr(7 downto 4) = X"A" and G_SD_SLOTS > 0) or addr(7 downto 4) = X"B" or
             addr(7 downto 4) = X"C";
   end function is_dev;

begin

   -- psl default clock is rising_edge(clk_i);
   -- psl f_initial_reset : assume rst_i;

   -- psl f_core_req : assume always
   --    core_stb_i = '1' -> core_cyc_i = '1' and busy = '0' and stall = '0' and hold_i = '0' and
   --                        prev(hold_i) = '0' and rst_i = '0' and is_dev(core_addr_i, core_buf_i);
   -- psl f_link_req : assume always
   --    link_stb_i = '1' -> busy = '0' and owed = '0' and stall = '0' and core_stb_i = '0' and
   --                        rst_i = '0' and is_dev(link_addr_i, link_buf_i);
   -- psl f_hold : assume always
   --    hold_i /= prev(hold_i) -> busy = '0' and link_stb_i = '0';


   i_devices : entity work.devices
      generic map (
         G_CLOCK_HZ => 100_000_000,
         G_SD_SLOTS => G_SD_SLOTS,
         G_SOUND    => G_SOUND,
         G_FORMAL   => true
      )
      port map (
         clk_i        => clk_i,
         rst_i        => rst_i,
         hold_i       => hold_i,
         run_i        => run_i,
         instret_i    => instret_i,
         events_i     => C_FETCH_EVENTS_NONE,
         core_cyc_i   => core_cyc_i,
         core_stb_i   => core_stb_i,
         core_we_i    => core_we_i,
         core_addr_i  => core_addr_i,
         core_buf_i   => core_buf_i,
         core_wdata_i => core_wdata_i,
         core_ack_o   => open,
         link_stb_i   => link_stb_i,
         link_we_i    => link_we_i,
         link_addr_i  => link_addr_i,
         link_buf_i   => link_buf_i,
         link_wdata_i => link_wdata_i,
         link_ack_o   => open,
         rdata_o      => open,
         busy_o       => busy,
         owed_o       => owed,
         stall_o      => stall,
         sd_clk_o     => open,
         sd_cmd_o     => open,
         sd_dat3_o    => open,
         sd_dat0_i    => sd_dat0_i,
         sd_cd_n_i    => sd_cd_n_i,
         sd_wp_i      => sd_wp_i,
         sd_pwr_n_o   => open,
         eth_rx_i     => eth_rx_i,
         eth_rx_bad_i => eth_rx_bad_i,
         eth_tx_i     => eth_tx_i,
         net_on_i     => net_on_i,
         net_port_i   => net_port_i,
         noise_i      => noise_i,
         eth_ip_o     => open,
         eth_mac_o    => open,
         snd_left_o   => open,
         snd_right_o  => open
      ); -- i_devices

end architecture synthesis;
