-- nice_core of the multi-cycle core, nice_cpu's multicycle.vhd. Built with NICE=multi.

architecture multicycle of nice_core is

begin

   i_core : entity work.multicycle
      generic map (
         G_BREAKS   => G_BREAKS,
         G_WATCHES  => G_WATCHES,
         G_MAP_BASE => G_MAP_BASE,
         G_MAP_MASK => G_MAP_MASK
      )
      port map (
         clk_i         => clk_i,
         rst_i         => rst_i,
         ibus_cyc_o    => ibus_cyc_o,
         ibus_stb_o    => ibus_stb_o,
         ibus_stall_i  => ibus_stall_i,
         ibus_ack_i    => ibus_ack_i,
         ibus_addr_o   => ibus_addr_o,
         ibus_data_i   => ibus_data_i,
         dbus_cyc_o    => dbus_cyc_o,
         dbus_stb_o    => dbus_stb_o,
         dbus_stall_i  => dbus_stall_i,
         dbus_ack_i    => dbus_ack_i,
         dbus_we_o     => dbus_we_o,
         dbus_addr_o   => dbus_addr_o,
         dbus_data_o   => dbus_data_o,
         dbus_data_i   => dbus_data_i,
         pause_i       => pause_i,
         paused_o      => paused_o,
         brk_addr_i    => brk_addr_i,
         brk_en_i      => brk_en_i,
         wch_addr_i    => wch_addr_i,
         wch_en_i      => wch_en_i,
         wch_hit_o     => wch_hit_o,
         wch_pc_o      => wch_pc_o,
         reg_we_i      => reg_we_i,
         reg_idx_i     => reg_idx_i,
         reg_data_i    => reg_data_i,
         halted_o      => halted_o,
         halt_reason_o => halt_reason_o,
         instret_o     => instret_o,
         regs_o        => regs_o,
         retire_o      => retire_o
      ); -- i_core

   -- The multi-cycle core has no fetch events to report
   stats_o <= C_FETCH_EVENTS_NONE;

end architecture multicycle;
