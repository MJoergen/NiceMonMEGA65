-- The devices of nice_cpu/hdl/src at 0xFFFFFF08-0F, 20-7F, 88-8F, and A0-CF
-- (src/nicemon.vhd): with G_SOUND > 0 the sound of DEVICES.md §12 at
-- 08-0F, the synthesizer (nice_cpu/hdl/src/opm.vhd) at 08-09 and with
-- G_SOUND = 2 the sample player (nice_cpu/hdl/src/pcm.vhd) at 0A-0C and
-- the reserved words at 0D-0F, which it answers with 0, the
-- math unit (MPU) of DEVICES.md §2 at 20-3F, the performance counters of §3 at 40-5F, but for
-- the clock of the time of day of §10 at 46-49, the word of random
-- numbers of §15 at 52, and the raw sample of its source of noise at 53,
-- the fetch statistics at
-- 60-7F, the floating-point unit (FPU) of §11 at 88-8F
-- (nice_cpu/hdl/src/fpu.vhd), with G_SD_SLOTS > 0 the SD card controller
-- of §5 at A0-AF (src/sd/sd.vhd), the registers of the network station of §6
-- at B0-BF (nice_cpu/hdl/src/net_regs.vhd), and the port for Ethernet
-- frames of §7 at C0-CF (nice_cpu/hdl/src/eth_regs.vhd).
--
-- THEORY OF OPERATION
-- nicemon gives a request here in the cycle that it takes it, the core's
-- with core_stb_i and the link's with link_stb_i, when it is to one of the
-- devices; the address is its low byte, which picks the device. The
-- clock's four words cross a boundary of four, so its decode compares bits
-- 3..0 with 6 to 9 within 40-4F, ahead of the counters, and gives it the
-- word as bits 1..0 xor "10" (tod.vhd, contract a).
--
-- The word of random numbers is that of nice_cpu/hdl/src/random.vhd. Its
-- port gets a read in every cycle, so that random_o has a new word in
-- every cycle, for the station's TCP server (eth/eth_tcp.vhd), and the
-- acknowledge of a request is made here, a cycle after it, when random_o
-- is the word of the request's cycle, as a read of the unit's port would
-- give. The generator has no reset. Each bit of entropy_i, and DAT0 of
-- the SD card slots, is XORed into its state in every cycle: levels that
-- change at times that a peer does not know. So is each of the low 8 bits
-- of noise_i, the board's source of noise (synth/common/xadc_noise.vhd),
-- whose values a peer does not know. 53 reads noise_i as it was in the
-- request's cycle, so that a test sees the source alive (issue #230).
--
-- The core's request goes to its device in that cycle, and the device
-- acknowledges it on core_ack_o, with its word on rdata_o. Each device
-- acknowledges in the cycle after it takes a request, except the MPU, which
-- takes a read of a result that it computes and then stalls until it
-- acknowledges it, the FPU, which registers each request and acknowledges
-- it two cycles after it takes it at the earliest, later while a command
-- runs or a read of X_S or X_W waits for its unit, the synthesizer and
-- the sample player, which take a write to a full FIFO and then stall
-- until a sample makes room for it, up to 1788 cycles and 1 ms, the SD
-- card controller
-- with G_SD_HOLD_ACK, which does so with a write that starts a command,
-- and the port for Ethernet
-- frames with G_ETH_HOLD_ACK, which does so with a write that enables it
-- or sends a frame, until the simulation's station has served it
-- (nice_cpu/hdl/sim/eth_sim.vhd). stall_o is their stall,
-- which holds the core and the link meanwhile, so the core's requests are
-- acknowledged in their order, and at most one is owed (owed_o). The FPU
-- would take a second request before it acknowledges the first, so
-- fpu_wait, a register, adds to stall_o from the cycle after it takes one
-- until its acknowledge.
--
-- The link's request is latched, and the device's port is driven from the
-- latch while busy_o is high, until the device acknowledges it on
-- link_ack_o, with its word on rdata_o. nicemon registers that for the
-- link's acknowledge in the next cycle. A request of the link comes only
-- while no device is busy, owes the core an acknowledge, or stalls, and a
-- request of the core only while none is busy or stalls, so the two never
-- meet at a device. Neither comes in the cycle that the devices are reset
-- when the core starts, which would drop it.
--
-- The devices are reset with the system, and when the core starts, at the
-- end of a hold (hold_i), as the emulator's are when it starts. They are
-- not reset while the core is held, so that the link can read them after
-- a halt. A hold resets the core, and drops what is owed to it; a device
-- that has taken its request may still acknowledge it, while the core is
-- held or in the cycle after. The counters and the fetch statistics
-- count only while run_i is high.
-- The SD card controller's registers are reset when the core starts, but
-- its engine and its pins only with the system (src/sd/sd.vhd), and it
-- runs while the core is held, paused, or halted (DEVICES.md §5). The
-- network station's registers are reset only with the system, not when
-- the core starts, so that a program finds the addresses that an earlier
-- one set, and a host keeps its connection (DEVICES.md §6). The port for
-- Ethernet frames is reset when the core starts, but a frame that is
-- being sent goes on (DEVICES.md §7). The clock of the time of day is reset
-- only with the system, so that it keeps its time through a start, a
-- hold, a pause, and a halt (tod.vhd, contract b), and it counts while the
-- core is held too. It starts at 0, with "set" 0, until a program sets it.
-- The synthesizer and the sample player are reset when the core starts,
-- and run while it is held, paused, or halted (DEVICES.md §12.3). Their
-- samples go to the mixer, snd_mix.vhd, which holds each, or with
-- G_SOUND_INTERP interpolates it, and sums them on snd_left_o and
-- snd_right_o. With G_SOUND = 1, as on the Nexys4DDR, whose
-- block RAMs are too few for the player, the player's words read 0 and
-- take no write, and with G_SOUND = 0, nicemon sends no request to
-- 08-0F, which are memory there, and the outputs are 0. The port's station is eth/eth.vhd, through
-- the eth_q_* and eth_tx_* ports, which the station drives whether or not
-- the port is enabled; the port decides what it takes.
--
-- With G_FORMAL, it states the properties that formal/devices.sby proves:
-- each acknowledge answers a request, the core's and the link's go to the
-- master that made it, with the word of the device that takes it, and
-- each request reaches its device, and no other, the clock's words
-- included. With G_FORMAL or G_FPU_FREE, the synthesizer and the player
-- take their own G_FORMAL, with free stand-ins for the synthesizer's
-- sample clock and engine, FIFOs of 4, and a clock of 1 MHz for the
-- player, so that its samples come within reach. At most one device
-- stalls at a time. Without G_SD_HOLD_ACK,
-- the SD card controller never stalls, and without G_ETH_HOLD_ACK, the
-- port for Ethernet frames never stalls. A start of the core keeps the
-- station's addresses and the clock.
--
-- RESET
-- Synchronous. Reset drops the link's request and what the core is owed,
-- and resets the devices. It sets the station's IP address to 0 and its
-- MAC address to G_ETH_MAC, and the clock to 0, not set.

library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std_unsigned.all;

library work;
   use work.trace_pkg.all;
   use work.pipe_pkg.all;
   use work.bus_pkg.all;

entity devices is
   generic (
      G_CLOCK_HZ     : natural;
      -- The SD card slots, 0 for no controller, and those of src/sd/sd.vhd
      G_SD_SLOTS     : natural range 0 to 2         := 0;
      G_SD_DETECT    : std_logic_vector(1 downto 0) := "11";
      G_SD_POWER     : boolean                      := false;
      G_SD_HOLD_ACK  : boolean                      := false;
      G_SD_SLOW_HZ   : positive                     := 400_000;
      -- Hold the ACK of the port for Ethernet frames, for eth_sim.vhd
      G_ETH_HOLD_ACK : boolean                     := false;
      -- The network station's MAC address after reset
      G_ETH_MAC      : std_logic_vector(47 downto 0) := X"024E49434500";
      -- The sound: 0 none, 1 the synthesizer alone, 2 the synthesizer and
      -- the sample player. The synthesizer needs G_CLOCK_HZ of 24 MHz or
      -- more, but with G_FPU_FREE or G_FORMAL.
      G_SOUND        : natural range 0 to 2         := 0;
      -- The line between each source's samples instead of the held sample
      -- (src/snd/snd_mix.vhd), as on the MEGA65
      G_SOUND_INTERP : boolean                      := false;
      -- The free FPU (formal/fpu_free.vhd) in place of the FPU, and the
      -- sound's formal stand-ins, for formal/nicemon.sby; G_FORMAL implies
      -- it
      G_FPU_FREE     : boolean                      := false;
      -- The properties for formal/devices.sby
      G_FORMAL       : boolean                      := false
   );
   port (
      clk_i             : in  std_logic;
      rst_i             : in  std_logic;
      -- The core: held, running, retiring an instruction, and what FETCH
      -- and DECODE did
      hold_i            : in  std_logic;
      run_i             : in  std_logic;
      instret_i         : in  std_logic;
      events_i          : in  t_fetch_events;
      -- The core's report of each step, and its own data bus requests,
      -- without the link's, for the event counters of perf.vhd
      retire_i          : in  t_retire                      := C_RETIRE_NONE;
      dbus_stb_i        : in  std_logic                     := '0';
      dbus_we_i         : in  std_logic                     := '0';
      dbus_stall_i      : in  std_logic                     := '0';
      -- The core's data bus, and its request for a device, taken in this
      -- cycle
      core_cyc_i        : in  std_logic;
      core_stb_i        : in  std_logic;
      core_we_i         : in  std_logic;
      core_addr_i       : in  std_logic_vector(7 downto 0);
      -- The address is of the SD card's buffer as a block, 0xFFFB0000-7F,
      -- and not of a register at 0xFFFFFF00-FF; the same for the link's
      core_buf_i        : in  std_logic                     := '0';
      core_wdata_i      : in  std_logic_vector(31 downto 0);
      core_ack_o        : out std_logic;
      -- The link's request for a device, taken in this cycle
      link_stb_i        : in  std_logic;
      link_we_i         : in  std_logic;
      link_addr_i       : in  std_logic_vector(7 downto 0);
      link_buf_i        : in  std_logic                     := '0';
      link_wdata_i      : in  std_logic_vector(31 downto 0);
      link_ack_o        : out std_logic;
      -- The word of the device that acknowledges
      rdata_o           : out std_logic_vector(31 downto 0);
      -- The link's request waits, the core is owed an acknowledge, and
      -- a device stalls
      busy_o            : out std_logic;
      owed_o            : out std_logic;
      stall_o           : out std_logic;
      -- The SD card slots' pins (src/sd/sd.vhd)
      sd_clk_o          : out std_logic_vector(1 downto 0);
      sd_cmd_o          : out std_logic_vector(1 downto 0);
      sd_dat3_o         : out std_logic_vector(1 downto 0);
      sd_dat0_i         : in  std_logic_vector(1 downto 0) := "11";
      sd_cd_n_i         : in  std_logic_vector(1 downto 0) := "11";
      sd_wp_i           : in  std_logic_vector(1 downto 0) := "00";
      sd_pwr_n_o        : out std_logic;
      -- The network station (net_regs.vhd): its counts of Ethernet frames
      -- received, good and bad, and sent, a host connected to the link
      -- over TCP, and the port of the link, in the clock domain of clk_i,
      -- and its IP and MAC addresses
      eth_rx_i          : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_rx_bad_i      : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_tx_i          : in  std_logic_vector(31 downto 0) := (others => '0');
      net_on_i          : in  std_logic                     := '0';
      net_port_i        : in  std_logic_vector(15 downto 0) := (others => '0');
      eth_ip_o          : out std_logic_vector(31 downto 0);
      eth_mac_o         : out std_logic_vector(47 downto 0);
      -- The port for Ethernet frames (eth_regs.vhd): the station puts the
      -- frames for its queue, and sends the frame of its send buffer
      -- (eth/eth_frames.vhd). eth_enable_o and eth_enable_done_i are for
      -- G_ETH_HOLD_ACK, the simulation's station.
      eth_enable_o      : out std_logic;
      eth_enable_done_i : in  std_logic                     := '0';
      eth_q_start_i     : in  std_logic                     := '0';
      eth_q_we_i        : in  std_logic                     := '0';
      eth_q_addr_i      : in  std_logic_vector(8 downto 0)  := (others => '0');
      eth_q_data_i      : in  std_logic_vector(31 downto 0) := (others => '0');
      eth_q_done_i      : in  std_logic                     := '0';
      eth_q_len_i       : in  std_logic_vector(10 downto 0) := (others => '0');
      eth_tx_start_o    : out std_logic;
      eth_tx_len_o      : out std_logic_vector(10 downto 0);
      eth_tx_addr_i     : in  std_logic_vector(8 downto 0)  := (others => '0');
      eth_tx_data_o     : out std_logic_vector(31 downto 0);
      eth_tx_done_i     : in  std_logic                     := '0';
      -- The sound's samples, the synthesizer's and the player's held and
      -- summed (snd_mix.vhd), signed, valid in every cycle
      snd_left_o        : out std_logic_vector(15 downto 0);
      snd_right_o       : out std_logic_vector(15 downto 0);
      -- The sources of the generator of random numbers, synchronous to
      -- clk_i (nicemon.vhd), and its word of each cycle, never 0. noise_i
      -- is the board's source of noise, a count in bits 31..16 and a
      -- sample in bits 15..0, or 0 without one.
      entropy_i         : in  std_logic_vector(25 downto 0) := (others => '0');
      noise_i           : in  std_logic_vector(31 downto 0) := (others => '0');
      random_o          : out std_logic_vector(31 downto 0)
   );
end entity devices;

architecture synthesis of devices is

   type t_dev is (
      DEV_PERF, DEV_MPU, DEV_FS, DEV_SD, DEV_NET, DEV_ETH, DEV_TOD, DEV_FPU, DEV_OPM, DEV_PCM,
      DEV_RND
   );

   -- The number of devices, the width of a one-hot
   constant C_DEVS : natural := t_dev'pos(t_dev'high) + 1;

   -- The sound's stand-ins for a formal check
   constant C_SND_FREE : boolean := G_FPU_FREE or G_FORMAL;

   -- a, or with the sound's stand-ins b
   function free_or (
      a : natural;
      b : natural
   ) return natural is
   begin
      if C_SND_FREE then
         return b;
      end if;
      return a;
   end function free_or;

   -- The device of the low byte of a device's address
   function dev_of(addr : std_logic_vector(7 downto 0)) return t_dev is
   begin
      if addr(7 downto 4) = X"4" and addr(3 downto 0) >= X"6" and addr(3 downto 0) <= X"9" then
         return DEV_TOD;
      elsif addr = X"52" or addr = X"53" then
         return DEV_RND;
      elsif addr(7 downto 3) = "00001" and addr(2 downto 1) = "00" then
         return DEV_OPM;
      elsif addr(7 downto 3) = "00001" then
         return DEV_PCM;
      elsif addr(7 downto 5) = "001" then
         return DEV_MPU;
      elsif addr(7 downto 5) = "010" then
         return DEV_PERF;
      elsif addr(7 downto 5) = "011" then
         return DEV_FS;
      elsif addr(7 downto 3) = "10001" then
         return DEV_FPU;
      elsif addr(7 downto 4) = X"A" then
         return DEV_SD;
      elsif addr(7 downto 4) = X"B" then
         return DEV_NET;
      end if;
      return DEV_ETH;
   end function dev_of;

   -- The device of a request: the SD card controller's for its buffer as
   -- a block, or that of the low byte of a register's address
   function dev_at(addr : std_logic_vector(7 downto 0); buf : std_logic) return t_dev is
   begin
      if buf = '1' then
         return DEV_SD;
      end if;
      return dev_of(addr);
   end function dev_at;

   -- The hold in the cycle before, for a pulse when the core starts, and
   -- the devices' reset
   signal hold_d  : std_logic := '1';
   signal dev_rst : std_logic;

   -- The device of the last request taken, whose word rdata_o is, and the
   -- same one-hot, by t_dev'pos, so that rdata_o is one AND-OR of the
   -- devices' words, on the path from a device to the core, which has
   -- little slack (as nicemon.vhd's rd_src)
   signal sel    : t_dev                        := DEV_PERF;
   signal sel_oh : std_logic_vector(C_DEVS - 1 downto 0) := (t_dev'pos(DEV_PERF) => '1', others => '0');

   -- The one-hot bit of a device
   function onehot(dev : t_dev) return std_logic_vector is
      variable res_v : std_logic_vector(C_DEVS - 1 downto 0) := (others => '0');
   begin
      res_v(t_dev'pos(dev)) := '1';
      return res_v;
   end function onehot;

   -- The link's latched request
   signal busy      : std_logic := '0';
   signal lnk_stb   : std_logic := '0';
   signal lnk_sel   : t_dev;
   signal lnk_addr  : std_logic_vector(6 downto 0);
   signal lnk_buf   : std_logic;
   signal lnk_we    : std_logic;
   signal lnk_wdata : std_logic_vector(31 downto 0);

   -- The core is owed an acknowledge
   signal owed : std_logic := '0';

   -- The device of the core's request
   signal core_sel : t_dev;

   -- The devices' ports: the link's latch while it is busy, else the core
   signal io_cyc   : std_logic;
   signal io_we    : std_logic;
   signal io_addr  : std_logic_vector(6 downto 0);
   signal io_buf   : std_logic;
   signal io_wdata : std_logic_vector(31 downto 0);
   signal io_stall : std_logic;   -- the latched device's
   signal io_ack   : std_logic;   -- any device's

   signal mpu_stb    : std_logic;
   signal mpu_stall  : std_logic;
   signal mpu_ack    : std_logic;
   signal mpu_data   : std_logic_vector(31 downto 0);
   signal perf_stb   : std_logic;
   signal perf_stall : std_logic;
   signal perf_ack   : std_logic;
   signal perf_data  : std_logic_vector(31 downto 0);
   signal fs_stb     : std_logic;
   signal fs_stall   : std_logic;
   signal fs_ack     : std_logic;
   signal fs_data    : std_logic_vector(31 downto 0);
   signal sd_stb     : std_logic;
   signal sd_stall   : std_logic;
   signal sd_ack     : std_logic;
   signal sd_data    : std_logic_vector(31 downto 0);
   signal net_stb    : std_logic;
   signal net_stall  : std_logic;
   signal net_ack    : std_logic;
   signal net_data   : std_logic_vector(31 downto 0);
   signal eth_stb    : std_logic;
   signal eth_stall  : std_logic;
   signal eth_ack    : std_logic;
   signal eth_data   : std_logic_vector(31 downto 0);
   signal tod_stb    : std_logic;
   signal tod_stall  : std_logic;
   signal tod_ack    : std_logic;
   signal tod_data   : std_logic_vector(31 downto 0);
   signal tod_addr   : std_logic_vector(1 downto 0);
   signal fpu_stb    : std_logic;
   signal fpu_stall  : std_logic;
   signal fpu_ack    : std_logic;
   signal fpu_data   : std_logic_vector(31 downto 0);
   -- The FPU has taken a request and not yet acknowledged it
   signal fpu_wait : std_logic := '0';
   -- With G_FORMAL, the acknowledges that the free FPU owes
   signal f_fpu_owed : natural range 0 to 3;
   signal opm_stb    : std_logic;
   signal opm_stall  : std_logic;
   signal opm_ack    : std_logic;
   signal opm_data   : std_logic_vector(31 downto 0);
   signal pcm_stb    : std_logic;
   signal pcm_stall  : std_logic;
   signal pcm_ack    : std_logic;
   signal pcm_data   : std_logic_vector(31 downto 0);
   signal rnd_stb    : std_logic;
   signal rnd_ack    : std_logic := '0';
   signal rnd_data   : std_logic_vector(31 downto 0);
   -- The request was to 53, and noise_i in its cycle; the word read
   signal rnd_raw   : std_logic := '0';
   signal rnd_noise : std_logic_vector(31 downto 0) := (others => '0');
   signal rnd_word  : std_logic_vector(31 downto 0);

   -- The sources of the generator: the low byte of noise_i, entropy_i, and
   -- DAT0 of the SD card slots
   signal sd_dat0 : std_logic_vector(1 downto 0);
   signal entropy : std_logic_vector(35 downto 0);

   -- The samples of the synthesizer and of the player
   signal opm_valid : std_logic;
   signal opm_left  : std_logic_vector(15 downto 0);
   signal opm_right : std_logic_vector(15 downto 0);
   signal pcm_valid : std_logic;
   signal pcm_left  : std_logic_vector(15 downto 0);
   signal pcm_right : std_logic_vector(15 downto 0);

   -- The FPU and the free FPU are components, so that each is needed only
   -- where its branch of gen_fpu and gen_fpu_free is taken: the FPU in
   -- synthesis and simulation, and the free FPU in formal/devices.sby.
   component fpu is
      port (
         clk_i      : in  std_logic;
         rst_i      : in  std_logic;
         wb_cyc_i   : in  std_logic;
         wb_stb_i   : in  std_logic;
         wb_stall_o : out std_logic;
         wb_ack_o   : out std_logic;
         wb_we_i    : in  std_logic;
         wb_addr_i  : in  std_logic_vector(2 downto 0);
         wb_data_i  : in  std_logic_vector(31 downto 0);
         wb_data_o  : out std_logic_vector(31 downto 0)
      );
   end component fpu;

   component fpu_free is
      port (
         clk_i      : in  std_logic;
         rst_i      : in  std_logic;
         wb_cyc_i   : in  std_logic;
         wb_stb_i   : in  std_logic;
         wb_stall_o : out std_logic;
         wb_ack_o   : out std_logic;
         wb_we_i    : in  std_logic;
         wb_addr_i  : in  std_logic_vector(2 downto 0);
         wb_data_i  : in  std_logic_vector(31 downto 0);
         wb_data_o  : out std_logic_vector(31 downto 0);
         f_owed_o   : out natural range 0 to 3
      );
   end component fpu_free;

begin

   dev_rst <= rst_i or (hold_d and not hold_i);

   p_latch : process (clk_i)
   begin
      if rising_edge(clk_i) then
         hold_d <= hold_i;

         if core_stb_i = '1' then
            sel    <= core_sel;
            sel_oh <= onehot(core_sel);
         end if;

         if busy = '1' then
            if lnk_stb = '1' and io_stall = '0' then
               lnk_stb <= '0';
            end if;
            if io_ack = '1' then
               busy <= '0';
            end if;
         elsif link_stb_i = '1' then
            busy      <= '1';
            lnk_stb   <= '1';
            lnk_sel   <= dev_at(link_addr_i, link_buf_i);
            lnk_addr  <= link_addr_i(6 downto 0);
            lnk_buf   <= link_buf_i;
            lnk_we    <= link_we_i;
            lnk_wdata <= link_wdata_i;
            sel       <= dev_at(link_addr_i, link_buf_i);
            sel_oh    <= onehot(dev_at(link_addr_i, link_buf_i));
         end if;

         -- Each device acknowledges in the cycle after it takes a request,
         -- or stalls the core until it does, so at most one is owed.
         if core_stb_i = '1' then
            owed <= '1';
         elsif io_ack = '1' then
            owed <= '0';
         end if;

         -- The FPU acknowledges two cycles after it takes a request at
         -- the earliest, and no request reaches it in between.
         if fpu_stb = '1' and fpu_stall = '0' then
            fpu_wait <= '1';
         elsif fpu_ack = '1' then
            fpu_wait <= '0';
         end if;
         if dev_rst = '1' then
            fpu_wait <= '0';
         end if;

         -- A request of the core in reset is dropped.
         if rst_i = '1' or hold_i = '1' then
            owed <= '0';
         end if;

         if rst_i = '1' then
            busy    <= '0';
            lnk_stb <= '0';
         end if;
      end if;
   end process p_latch;

   core_sel <= dev_at(core_addr_i, core_buf_i);

   -- The link's latched request while it is busy, else the core's request,
   -- which goes to a device only in the cycle that takes it
   io_cyc   <= '1' when busy = '1' else core_cyc_i;
   io_we    <= lnk_we when busy = '1' else core_we_i;
   io_addr  <= lnk_addr when busy = '1' else core_addr_i(6 downto 0);
   io_buf   <= lnk_buf when busy = '1' else core_buf_i;
   io_wdata <= lnk_wdata when busy = '1' else core_wdata_i;

   mpu_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_MPU else
                core_stb_i when core_sel = DEV_MPU else
                '0';
   perf_stb <= lnk_stb when busy = '1' and lnk_sel = DEV_PERF else
                core_stb_i when core_sel = DEV_PERF else
                '0';
   fs_stb   <= lnk_stb when busy = '1' and lnk_sel = DEV_FS else
                core_stb_i when core_sel = DEV_FS else
                '0';
   sd_stb   <= lnk_stb when busy = '1' and lnk_sel = DEV_SD else
                core_stb_i when core_sel = DEV_SD else
                '0';
   net_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_NET else
                core_stb_i when core_sel = DEV_NET else
                '0';
   eth_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_ETH else
                core_stb_i when core_sel = DEV_ETH else
                '0';
   tod_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_TOD else
                core_stb_i when core_sel = DEV_TOD else
                '0';
   fpu_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_FPU else
                core_stb_i when core_sel = DEV_FPU else
                '0';
   opm_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_OPM else
                core_stb_i when core_sel = DEV_OPM else
                '0';
   pcm_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_PCM else
                core_stb_i when core_sel = DEV_PCM else
                '0';
   rnd_stb  <= lnk_stb when busy = '1' and lnk_sel = DEV_RND else
                core_stb_i when core_sel = DEV_RND else
                '0';
   io_stall <= mpu_stall when lnk_sel = DEV_MPU else
                perf_stall when lnk_sel = DEV_PERF else
                fs_stall when lnk_sel = DEV_FS else
                sd_stall when lnk_sel = DEV_SD else
                net_stall when lnk_sel = DEV_NET else
                tod_stall when lnk_sel = DEV_TOD else
                fpu_stall when lnk_sel = DEV_FPU else
                opm_stall when lnk_sel = DEV_OPM else
                pcm_stall when lnk_sel = DEV_PCM else
                '0' when lnk_sel = DEV_RND else
                eth_stall;
   io_ack   <= mpu_ack or perf_ack or fs_ack or sd_ack or net_ack or eth_ack or tod_ack or
               fpu_ack or opm_ack or pcm_ack or rnd_ack;

   core_ack_o <= owed and io_ack;
   link_ack_o <= busy and io_ack;
   rdata_o    <= gate(perf_data, sel_oh(t_dev'pos(DEV_PERF))) or
                 gate(mpu_data, sel_oh(t_dev'pos(DEV_MPU))) or
                 gate(fs_data, sel_oh(t_dev'pos(DEV_FS))) or
                 gate(sd_data, sel_oh(t_dev'pos(DEV_SD))) or
                 gate(net_data, sel_oh(t_dev'pos(DEV_NET))) or
                 gate(eth_data, sel_oh(t_dev'pos(DEV_ETH))) or
                 gate(tod_data, sel_oh(t_dev'pos(DEV_TOD))) or
                 gate(fpu_data, sel_oh(t_dev'pos(DEV_FPU))) or
                 gate(opm_data, sel_oh(t_dev'pos(DEV_OPM))) or
                 gate(pcm_data, sel_oh(t_dev'pos(DEV_PCM))) or
                 gate(rnd_word, sel_oh(t_dev'pos(DEV_RND)));
   busy_o     <= busy;
   owed_o     <= owed;
   stall_o    <= mpu_stall or sd_stall or eth_stall or fpu_stall or fpu_wait or opm_stall or
                 pcm_stall;

   i_mpu : entity work.mpu
      port map (
         clk_i      => clk_i,
         rst_i      => dev_rst,
         wb_cyc_i   => io_cyc,
         wb_stb_i   => mpu_stb,
         wb_stall_o => mpu_stall,
         wb_ack_o   => mpu_ack,
         wb_we_i    => io_we,
         wb_addr_i  => io_addr(4 downto 0),
         wb_data_i  => io_wdata,
         wb_data_o  => mpu_data
      ); -- i_mpu

   -- The FPU, and with G_FPU_FREE or G_FORMAL a free FPU
   -- (formal/fpu_free.vhd) that does on its port anything that the FPU's
   -- own proof allows, and says how many acknowledges it owes. Both are
   -- components, as above.
-- vsg_off instantiation_034

   gen_fpu : if not (G_FPU_FREE or G_FORMAL) generate

      i_fpu : component fpu
         port map (
            clk_i      => clk_i,
            rst_i      => dev_rst,
            wb_cyc_i   => io_cyc,
            wb_stb_i   => fpu_stb,
            wb_stall_o => fpu_stall,
            wb_ack_o   => fpu_ack,
            wb_we_i    => io_we,
            wb_addr_i  => io_addr(2 downto 0),
            wb_data_i  => io_wdata,
            wb_data_o  => fpu_data
         ); -- i_fpu

   end generate gen_fpu;

   gen_fpu_free : if G_FPU_FREE or G_FORMAL generate

      i_fpu : component fpu_free
         port map (
            clk_i      => clk_i,
            rst_i      => dev_rst,
            wb_cyc_i   => io_cyc,
            wb_stb_i   => fpu_stb,
            wb_stall_o => fpu_stall,
            wb_ack_o   => fpu_ack,
            wb_we_i    => io_we,
            wb_addr_i  => io_addr(2 downto 0),
            wb_data_i  => io_wdata,
            wb_data_o  => fpu_data,
            f_owed_o   => f_fpu_owed
         ); -- i_fpu

   end generate gen_fpu_free;

-- vsg_on instantiation_034

   i_perf : entity work.perf
      generic map (
         G_CLK_HZ => G_CLOCK_HZ
      )
      port map (
         clk_i        => clk_i,
         rst_i        => dev_rst,
         run_i        => run_i,
         instret_i    => instret_i,
         retire_i     => retire_i,
         dbus_stb_i   => dbus_stb_i,
         dbus_we_i    => dbus_we_i,
         dbus_stall_i => dbus_stall_i,
         wb_cyc_i     => io_cyc,
         wb_stb_i     => perf_stb,
         wb_stall_o   => perf_stall,
         wb_ack_o     => perf_ack,
         wb_we_i      => io_we,
         wb_addr_i    => io_addr(4 downto 0),
         wb_data_i    => io_wdata,
         wb_data_o    => perf_data
      ); -- i_perf

   -- The clock of the time of day, reset only with the system, and its
   -- word: 46 to 49 are 0110, 0111, 1000, and 1001, so bits 1..0 xor "10"
   -- are 0 to 3
   tod_addr <= io_addr(1 downto 0) xor "10";

   i_tod : entity work.tod
      generic map (
         G_CLK_HZ => G_CLOCK_HZ
      )
      port map (
         clk_i      => clk_i,
         rst_i      => rst_i,
         wb_cyc_i   => io_cyc,
         wb_stb_i   => tod_stb,
         wb_stall_o => tod_stall,
         wb_ack_o   => tod_ack,
         wb_we_i    => io_we,
         wb_addr_i  => tod_addr,
         wb_data_i  => io_wdata,
         wb_data_o  => tod_data
      ); -- i_tod

   -- The word of random numbers, never reset. A read in every cycle keeps
   -- random_o new, and a request, which it never stalls, is acknowledged
   -- here in the cycle after it, with the word of its cycle.
   -- Each source is made a 0 or a 1, which is no logic in the FPGA: in a
   -- simulation, an X of the SD card's model would stay in the generator's
   -- state for good.
   p_entropy : process (all)
      variable src_v : std_logic_vector(35 downto 0);
   begin
      src_v   := noise_i(7 downto 0) & sd_dat0 & entropy_i;
      entropy <= (others => '0');

      for i in src_v'range loop
         if src_v(i) = '1' then
            entropy(i) <= '1';
         end if;
      end loop;
   end process p_entropy;

   i_random : entity work.random
      generic map (
         G_ENTROPY_BITS => 36
      )
      port map (
         clk_i      => clk_i,
         rst_i      => '0',
         entropy_i  => entropy,
         wb_cyc_i   => '1',
         wb_stb_i   => '1',
         wb_stall_o => open,
         wb_ack_o   => open,
         wb_we_i    => '0',
         wb_data_o  => rnd_data
      ); -- i_random

   random_o <= rnd_data;
   rnd_word <= rnd_noise when rnd_raw = '1' else
               rnd_data;

   p_random : process (clk_i)
   begin
      if rising_edge(clk_i) then
         rnd_ack <= rnd_stb;
         if rnd_stb = '1' then
            rnd_raw   <= io_addr(0);
            rnd_noise <= noise_i;
         end if;
         if dev_rst = '1' then
            rnd_ack <= '0';
         end if;
      end if;
   end process p_random;

   i_fetch_stats : entity work.fetch_stats
      port map (
         clk_i      => clk_i,
         rst_i      => dev_rst,
         run_i      => run_i,
         events_i   => events_i,
         wb_cyc_i   => io_cyc,
         wb_stb_i   => fs_stb,
         wb_stall_o => fs_stall,
         wb_ack_o   => fs_ack,
         wb_we_i    => io_we,
         wb_addr_i  => io_addr(4 downto 0),
         wb_data_i  => io_wdata,
         wb_data_o  => fs_data
      ); -- i_fetch_stats


   gen_sd : if G_SD_SLOTS > 0 generate

      i_sd : entity work.sd
         generic map (
            G_CLOCK_HZ => G_CLOCK_HZ,
            G_SLOTS    => G_SD_SLOTS,
            G_DETECT   => G_SD_DETECT,
            G_POWER    => G_SD_POWER,
            G_HOLD_ACK => G_SD_HOLD_ACK,
            G_SLOW_HZ  => G_SD_SLOW_HZ,
            G_BUFFER   => X"FFFB0000"
         )
         port map (
            clk_i      => clk_i,
            rst_i      => rst_i,
            dev_rst_i  => dev_rst,
            wb_cyc_i   => io_cyc,
            wb_stb_i   => sd_stb,
            wb_stall_o => sd_stall,
            wb_ack_o   => sd_ack,
            wb_we_i    => io_we,
            wb_addr_i  => io_addr(3 downto 0),
            wb_data_i  => io_wdata,
            wb_data_o  => sd_data,
            wb_buf_i   => io_buf,
            wb_word_i  => io_addr(6 downto 0),
            busy_o     => open,
            sd_clk_o   => sd_clk_o,
            sd_cmd_o   => sd_cmd_o,
            sd_dat3_o  => sd_dat3_o,
            sd_dat0_i  => sd_dat0_i,
            sd_cd_n_i  => sd_cd_n_i,
            sd_wp_i    => sd_wp_i,
            sd_pwr_n_o => sd_pwr_n_o,
            dat0_o     => sd_dat0
         ); -- i_sd

   else generate
      -- No controller: nicemon sends no request here, and the pins rest.
      sd_stall   <= '0';
      sd_ack     <= '0';
      sd_data    <= (others => '0');
      sd_clk_o   <= "00";
      sd_cmd_o   <= "11";
      sd_dat3_o  <= "11";
      sd_pwr_n_o <= '1';
      sd_dat0    <= "00";
   end generate gen_sd;

   -- The network station's registers, which only the system's reset
   -- resets. A write of an address while a host is connected, or while a
   -- reply goes out, breaks it (eth/eth.vhd, contract c), as DEVICES.md §6
   -- allows, so wr_o is not needed.
   i_net_regs : entity work.net_regs
      generic map (
         G_MAC => G_ETH_MAC
      )
      port map (
         clk_i       => clk_i,
         rst_i       => rst_i,
         wb_cyc_i    => io_cyc,
         wb_stb_i    => net_stb,
         wb_stall_o  => net_stall,
         wb_ack_o    => net_ack,
         wb_we_i     => io_we,
         wb_addr_i   => io_addr(3 downto 0),
         wb_data_i   => io_wdata,
         wb_data_o   => net_data,
         rx_good_i   => eth_rx_i,
         rx_bad_i    => eth_rx_bad_i,
         tx_i        => eth_tx_i,
         connected_i => net_on_i,
         port_i      => net_port_i,
         ip_o        => eth_ip_o,
         mac_o       => eth_mac_o,
         wr_o        => open
      ); -- i_net_regs

   -- The port for Ethernet frames, which the core's start resets. Its
   -- busy_o, for an activity light, is not used.
   i_eth_regs : entity work.eth_regs
      generic map (
         G_HOLD_ACK => G_ETH_HOLD_ACK
      )
      port map (
         clk_i         => clk_i,
         rst_i         => dev_rst,
         wb_cyc_i      => io_cyc,
         wb_stb_i      => eth_stb,
         wb_stall_o    => eth_stall,
         wb_ack_o      => eth_ack,
         wb_we_i       => io_we,
         wb_addr_i     => io_addr(3 downto 0),
         wb_data_i     => io_wdata,
         wb_data_o     => eth_data,
         enabled_o     => open,
         enable_o      => eth_enable_o,
         enable_done_i => eth_enable_done_i,
         rx_start_i    => eth_q_start_i,
         rx_we_i       => eth_q_we_i,
         rx_addr_i     => eth_q_addr_i,
         rx_data_i     => eth_q_data_i,
         rx_done_i     => eth_q_done_i,
         rx_len_i      => eth_q_len_i,
         tx_start_o    => eth_tx_start_o,
         busy_o        => open,
         tx_len_o      => eth_tx_len_o,
         tx_addr_i     => eth_tx_addr_i,
         tx_data_o     => eth_tx_data_o,
         tx_done_i     => eth_tx_done_i
      ); -- i_eth_regs


   -- The sound: the synthesizer, at 08-09, and the sample player, at
   -- 0A-0C, each with the reset of a start, as the FPU's. The player
   -- answers the reserved words at 0D-0F too, which read 0, and drops a
   -- write to them. nicemon sends
   -- the requests to 08-0F only with G_SOUND > 0, and with G_SOUND = 1 the
   -- player's words read 0 and take no write, as DEVICES.md §8 allows.

   gen_opm : if G_SOUND > 0 generate

      i_opm : entity work.opm
         generic map (
            G_CLK_HZ    => free_or(G_CLOCK_HZ, 100_000_000),
            G_FIFO_BITS => free_or(6, 2),
            G_FORMAL    => C_SND_FREE
         )
         port map (
            clk_i          => clk_i,
            rst_i          => dev_rst,
            wb_cyc_i       => io_cyc,
            wb_stb_i       => opm_stb,
            wb_stall_o     => opm_stall,
            wb_ack_o       => opm_ack,
            wb_we_i        => io_we,
            wb_addr_i      => io_addr(2 downto 0),
            wb_data_i      => io_wdata,
            wb_data_o      => opm_data,
            sample_valid_o => opm_valid,
            sample_left_o  => opm_left,
            sample_right_o => opm_right
         ); -- i_opm

   else generate
      opm_stall <= '0';
      opm_ack   <= '0';
      opm_data  <= (others => '0');
      opm_valid <= '0';
      opm_left  <= (others => '0');
      opm_right <= (others => '0');
   end generate gen_opm;

   gen_pcm : if G_SOUND > 1 generate

      i_pcm : entity work.pcm
         generic map (
            G_CLK_HZ    => free_or(G_CLOCK_HZ, 1_000_000),
            G_FIFO_BITS => free_or(12, 2),
            G_FORMAL    => C_SND_FREE
         )
         port map (
            clk_i          => clk_i,
            rst_i          => dev_rst,
            wb_cyc_i       => io_cyc,
            wb_stb_i       => pcm_stb,
            wb_stall_o     => pcm_stall,
            wb_ack_o       => pcm_ack,
            wb_we_i        => io_we,
            wb_addr_i      => io_addr(2 downto 0),
            wb_data_i      => io_wdata,
            wb_data_o      => pcm_data,
            sample_valid_o => pcm_valid,
            sample_left_o  => pcm_left,
            sample_right_o => pcm_right
         ); -- i_pcm

   else generate
      -- No player: a request to its words is acknowledged in the cycle
      -- after it, with 0, as a device's.
      p_no_pcm : process (clk_i)
      begin
         if rising_edge(clk_i) then
            pcm_ack <= pcm_stb;
            if dev_rst = '1' then
               pcm_ack <= '0';
            end if;
         end if;
      end process p_no_pcm;

      pcm_stall <= '0';
      pcm_data  <= (others => '0');
      pcm_valid <= '0';
      pcm_left  <= (others => '0');
      pcm_right <= (others => '0');
   end generate gen_pcm;

   i_snd_mix : entity work.snd_mix
      generic map (
         G_INTERP => G_SOUND_INTERP
      )
      port map (
         clk_i       => clk_i,
         rst_i       => dev_rst,
         opm_valid_i => opm_valid,
         opm_left_i  => opm_left,
         opm_right_i => opm_right,
         pcm_valid_i => pcm_valid,
         pcm_left_i  => pcm_left,
         pcm_right_i => pcm_right,
         left_o      => snd_left_o,
         right_o     => snd_right_o
      ); -- i_snd_mix


   gen_formal : if G_FORMAL generate
      -- The stb of each device, by t_dev'pos, and the acknowledge of each
      signal f_stb : std_logic_vector(C_DEVS - 1 downto 0);
      signal f_ack : std_logic_vector(C_DEVS - 1 downto 0);
      -- A device that stalls
      signal f_stall : std_logic;
      -- The core's requests taken and not yet acknowledged, which a hold
      -- drops
      signal f_core_wait : natural range 0 to 3 := 0;
      -- sel, one-hot
      signal f_onehot : std_logic_vector(C_DEVS - 1 downto 0);
      -- No device, the width of a one-hot
      constant C_NONE : std_logic_vector(C_DEVS - 1 downto 0) := (others => '0');
      -- The devices that stall, one bit each
      signal f_stalls : std_logic_vector(5 downto 0);
   begin

      f_onehot <= onehot(sel);

      p_core_wait : process (clk_i)
      begin
         if rising_edge(clk_i) then
            if core_stb_i = '1' and core_ack_o = '0' then
               f_core_wait <= f_core_wait + 1;
            elsif core_stb_i = '0' and core_ack_o = '1' then
               f_core_wait <= f_core_wait - 1;
            end if;
            if rst_i = '1' or hold_i = '1' then
               f_core_wait <= 0;
            end if;
         end if;
      end process p_core_wait;

      f_stb    <= rnd_stb & pcm_stb & opm_stb & fpu_stb & tod_stb & eth_stb & net_stb & sd_stb & fs_stb &
                  mpu_stb & perf_stb;
      f_ack    <= rnd_ack & pcm_ack & opm_ack & fpu_ack & tod_ack & eth_ack & net_ack & sd_ack & fs_ack &
                  mpu_ack & perf_ack;
      f_stall  <= mpu_stall or sd_stall or eth_stall or fpu_stall or fpu_wait or opm_stall or
                  pcm_stall;
      f_stalls <= pcm_stall & opm_stall & fpu_stall & eth_stall & sd_stall & mpu_stall;

      -- psl default clock is rising_edge(clk_i);

      -- Each acknowledge answers a request: the link's that waits, or one
      -- that the core is owed, or one that a hold dropped. A device stalls
      -- only so too. The link and the core never wait at once.
      -- psl f_dev_ack : assert always
      --    rst_i = '0' and io_ack = '1' -> busy = '1' or owed = '1' or hold_d = '1';
      -- psl f_dev_stall : assert always
      --    rst_i = '0' and f_stall = '1' -> busy = '1' or owed = '1' or hold_d = '1';
      -- psl f_one_wait : assert always not (busy = '1' and owed = '1');
      -- psl f_one_ack : assert always (f_ack and (f_ack - 1)) = C_NONE;
      -- One device at most stalls, the one that has the request, also
      -- after a hold has dropped it.
      -- psl f_one_stall : assert always (f_stalls and (f_stalls - 1)) = "000000";

      -- A request reaches its device, and no other: the core's in the
      -- cycle it is taken, the link's from the latch until the device
      -- takes it, with the request that the link made.
      -- psl f_core_stb : assert always
      --    core_stb_i = '1' -> f_stb(t_dev'pos(dev_at(core_addr_i, core_buf_i))) = '1';
      -- psl f_stb_one : assert always (f_stb and (f_stb - 1)) = C_NONE;
      -- psl f_stb_who : assert always f_stb /= C_NONE -> core_stb_i = '1' or lnk_stb = '1';
      -- psl f_link_latch : assert always
      --    {link_stb_i and not busy and not rst_i} |=>
      --    {busy = '1' and lnk_stb = '1' and lnk_sel = prev(dev_at(link_addr_i, link_buf_i)) and
      --     lnk_addr = prev(link_addr_i(6 downto 0)) and lnk_buf = prev(link_buf_i) and
      --     lnk_we = prev(link_we_i) and
      --     lnk_wdata = prev(link_wdata_i)};
      -- psl f_link_stb : assert always
      --    lnk_stb = '1' -> busy = '1' and f_stb(t_dev'pos(lnk_sel)) = '1' and
      --                     io_cyc = '1' and io_we = lnk_we and io_addr = lnk_addr and
      --                     io_buf = lnk_buf and
      --                     io_wdata = lnk_wdata;
      -- psl f_link_fresh : assert always lnk_stb = '1' -> f_stall = '0' and io_ack = '0';
      -- psl f_link_once : assert always
      --    {lnk_stb and not io_stall and not rst_i} |=> {not lnk_stb};

      -- An acknowledge goes to the master that made the request, with the
      -- word of the device that takes it.
      -- psl f_owed_due : assert always owed = '1' -> io_ack = '1' or f_stall = '1';
      -- psl f_busy_due : assert always
      --    busy = '1' and lnk_stb = '0' -> io_ack = '1' or f_stall = '1';
      -- psl f_core_ack : assert always core_ack_o = '1' -> f_core_wait = 1;
      -- psl f_core_owed : assert always f_core_wait <= 1 and (f_core_wait = 1) = (owed = '1');
      -- psl f_ack_who : assert always not (core_ack_o = '1' and link_ack_o = '1');
      -- psl f_sel_link : assert always busy = '1' -> sel = lnk_sel;
      -- psl f_sel_oh : assert always sel_oh = f_onehot;
      -- psl f_sel_mpu : assert always
      --    mpu_stall = '1' and (busy = '1' or owed = '1') -> sel = DEV_MPU;
      -- psl f_sel_fpu : assert always
      --    (fpu_stall = '1' or fpu_wait = '1') and (busy = '1' or owed = '1') -> sel = DEV_FPU;
      -- The FPU owes at most one acknowledge, and fpu_wait says so, so
      -- that no request reaches it while it owes one.
      -- psl f_fpu_wait : assert always (fpu_wait = '1') = (f_fpu_owed = 1) and f_fpu_owed <= 1;
      -- psl f_fpu_one : assert always fpu_wait = '1' -> fpu_stb = '0';
      -- psl f_fpu_alone : assert always
      --    fpu_wait = '1' -> mpu_stall = '0' and sd_stall = '0' and eth_stall = '0' and
      --                      opm_stall = '0' and pcm_stall = '0' and
      --                      (busy = '0' or lnk_sel = DEV_FPU) and (owed = '0' or sel = DEV_FPU);
      -- psl c_fpu_core : cover {core_stb_i and fpu_stb and not rst_i; true; core_ack_o};
      -- psl c_fpu_wait : cover {core_stb_i and fpu_stb and not rst_i; fpu_wait[*3]; core_ack_o};
      -- The link's request reaches the FPU at 88-8F from its latch, with
      -- and without a wait.
      -- psl c_fpu_link : cover
      --    {link_stb_i = '1' and rst_i = '0' and dev_of(link_addr_i) = DEV_FPU; fpu_stb; link_ack_o};
      -- psl c_fpu_link_wait : cover
      --    {link_stb_i = '1' and rst_i = '0' and dev_of(link_addr_i) = DEV_FPU; fpu_stb; fpu_wait[*3];
      --     link_ack_o};
      -- psl f_sel_sd : assert always
      --    sd_stall = '1' and (busy = '1' or owed = '1') -> sel = DEV_SD;
      -- psl f_sel_eth : assert always
      --    eth_stall = '1' and (busy = '1' or owed = '1') -> sel = DEV_ETH;
      -- The synthesizer and the player stall only after they take a
      -- write to a full FIFO, and the request is theirs.
      -- psl f_sel_opm : assert always
      --    opm_stall = '1' and (busy = '1' or owed = '1') -> sel = DEV_OPM;
      -- psl f_sel_pcm : assert always
      --    pcm_stall = '1' and (busy = '1' or owed = '1') -> sel = DEV_PCM;
      -- psl f_rdata : assert always
      --    (core_ack_o = '1' or link_ack_o = '1') ->
      --    (mpu_ack = '1' and rdata_o = mpu_data) or (perf_ack = '1' and rdata_o = perf_data) or
      --    (fs_ack = '1' and rdata_o = fs_data) or
      --    (sd_ack = '1' and rdata_o = sd_data) or (net_ack = '1' and rdata_o = net_data) or
      --    (eth_ack = '1' and rdata_o = eth_data) or (tod_ack = '1' and rdata_o = tod_data) or
      --    (fpu_ack = '1' and rdata_o = fpu_data) or (opm_ack = '1' and rdata_o = opm_data) or
      --    (pcm_ack = '1' and rdata_o = pcm_data) or (rnd_ack = '1' and rdata_o = rnd_word);

      -- The devices are reset when the core starts.
      -- psl f_start : assert always {hold_i; not hold_i} |-> {dev_rst};

      -- The station never stalls, and only the system's reset sets its
      -- addresses: a start of the core keeps them.
      -- psl f_net_no_stall : assert always net_stall = '0';
      -- psl f_net_keep : assert always
      --    {not rst_i and not net_stb} |=> {stable(eth_ip_o) and stable(eth_mac_o)};
      -- psl c_net_core : cover {core_stb_i and net_stb and not rst_i; core_ack_o};
      -- psl c_net_link : cover {link_stb_i and not rst_i; net_stb; link_ack_o};

      -- The clock never stalls, and the core and the link reach it, at
      -- 46 and at 49, the ends of its words.
      -- psl f_tod_no_stall : assert always tod_stall = '0';
      -- psl f_tod_46 : assert always dev_of(X"46") = DEV_TOD and dev_of(X"49") = DEV_TOD and
      --    dev_of(X"45") = DEV_PERF and dev_of(X"4A") = DEV_PERF;
      -- psl c_tod_core : cover {core_stb_i and tod_stb and not rst_i; core_ack_o};
      -- psl c_tod_link : cover {link_stb_i and not rst_i; tod_stb; link_ack_o};

      -- The word of random numbers and the raw sample are at 52 and 53
      -- alone, between the words of the counters, and the core and the
      -- link reach them.
      -- psl f_rnd_52 : assert always dev_of(X"52") = DEV_RND and dev_of(X"53") = DEV_RND and
      --    dev_of(X"51") = DEV_PERF and dev_of(X"54") = DEV_PERF and dev_of(X"42") = DEV_PERF;
      -- A read of 53 gives noise_i of the request's cycle, and one of 52
      -- the generator's word.
      -- psl f_rnd_53 : assert always {rnd_stb = '1' and io_addr(0) = '1' and dev_rst = '0'} |=>
      --    {rnd_ack = '1' and rnd_word = prev(noise_i)};
      -- psl f_rnd_52_word : assert always
      --    rnd_ack = '1' and rnd_raw = '0' -> rnd_word = rnd_data;
      -- psl c_rnd_raw : cover {core_stb_i and rnd_stb and io_addr(0) and not rst_i; core_ack_o};
      -- psl c_rnd_core : cover {core_stb_i and rnd_stb and not rst_i; core_ack_o};
      -- psl c_rnd_link : cover {link_stb_i and not rst_i; rnd_stb; link_ack_o};

      -- psl c_core : cover {core_stb_i and not rst_i; core_ack_o};
      -- psl c_link : cover {link_stb_i and not rst_i; true; link_ack_o};
      -- psl c_mpu_wait : cover {core_stb_i and not rst_i; mpu_stall[*2]; core_ack_o};
      -- psl c_link_wait : cover {link_stb_i and not rst_i; true; mpu_stall[*2]; link_ack_o};
      -- psl c_back : cover {core_stb_i and not rst_i; core_stb_i and core_ack_o; core_ack_o};

      -- psl c_eth_core : cover {core_stb_i and eth_stb and not rst_i; core_ack_o};

      -- The sound's words: 08-09 go to the synthesizer, and 0A-0F to the
      -- player, its own 0A-0C and the reserved 0D-0F, and the core and the
      -- link reach both.
      -- psl f_snd_dev : assert always dev_of(X"08") = DEV_OPM and dev_of(X"09") = DEV_OPM and
      --    dev_of(X"0A") = DEV_PCM and dev_of(X"0F") = DEV_PCM and dev_of(X"07") = DEV_ETH and
      --    dev_of(X"10") = DEV_ETH;
      -- psl c_opm_core : cover {core_stb_i and opm_stb and not rst_i; core_ack_o};
      -- psl c_opm_link : cover {link_stb_i and not rst_i; opm_stb; link_ack_o};
      -- psl c_pcm_core : cover {core_stb_i and pcm_stb and not rst_i; core_ack_o};
      -- psl c_pcm_link : cover {link_stb_i and not rst_i; pcm_stb; link_ack_o};
      -- psl c_eth_link : cover {link_stb_i and not rst_i; eth_stb; link_ack_o};

      gen_formal_eth_ack : if not G_ETH_HOLD_ACK generate
      begin
         -- Without G_ETH_HOLD_ACK, the port for Ethernet frames never
         -- stalls, as it acknowledges each request in the cycle after it
         -- takes it.
         -- psl f_eth_no_stall : assert always eth_stall = '0';
      end generate gen_formal_eth_ack;

      gen_formal_sd_ack : if not G_SD_HOLD_ACK generate
      begin
         -- Without G_SD_HOLD_ACK, the SD card controller never stalls, as
         -- it acknowledges each request in the cycle after it takes it.
         -- psl f_sd_no_stall : assert always sd_stall = '0';
      end generate gen_formal_sd_ack;

      gen_formal_sd : if G_SD_SLOTS > 0 generate
      begin
         -- With the SD card controller, the core and the link reach it.
         -- psl c_sd_core : cover {core_stb_i and sd_stb and not rst_i; core_ack_o};
         -- psl c_sd_link : cover {link_stb_i and not rst_i; sd_stb; link_ack_o};
         -- A request for the buffer as a block goes to the controller
         -- with io_buf high, and one for a register with io_buf low.
         -- psl f_sd_buf : assert always
         --    core_stb_i = '1' and core_buf_i = '1' -> sd_stb = '1' and io_buf = '1';
         -- psl f_sd_reg : assert always
         --    core_stb_i = '1' and core_buf_i = '0' -> io_buf = '0';
         -- psl c_buf_core : cover {core_stb_i and core_buf_i and sd_stb and not rst_i; core_ack_o};
         -- psl c_buf_link : cover
         --    {link_stb_i and link_buf_i and not rst_i; sd_stb and io_buf; link_ack_o};
      end generate gen_formal_sd;

   end generate gen_formal;

end architecture synthesis;
