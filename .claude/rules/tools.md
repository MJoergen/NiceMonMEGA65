---
paths:
  - "tools/**"
  - "sim/cosim/**"
---

# The tools and the debug link

## `tools/`

`tools/README.md` describes every tool. `nicemon.py` is the one command
that users run, with the subcommands `load`, `run`, `mon`, `view`, `sd`, `nbd`,
`flash`, and `tftpd`, each a module of `tools/lib/` that it imports when
it runs (#156; V3.1 removed the old names, `load.py` and the others,
#159).

`tools/lib/` is a package of the modules that are not commands (#166),
which its `README.md` lists, imported as `from lib.boardlink import ...`
and `from lib import cli`:

- `cli.py`: the messages on stderr and the exit codes that the
  subcommands share.
- `boardlink.py`: the link, nice_cpu's `debugger/nicelink.py`, on the
  UART or over TCP to `niceemu --link`, the board's Ethernet port, and
  `make cosim`. The tools import it first, as it puts nice_cpu's
  `debugger/` on the path.
- `load.py` (around nice_cpu's `nicebin.py`, with the board's memory),
  `run.py`, and `mon.py` (nice_cpu's `nicedbg.py` with the board's
  hooks).
- `view.py`, the bridge between the link and a web browser, with its
  page in `tools/view/` (`draw.mjs` the drawing, `page.mjs` the rest),
  `websock.py`, its WebSocket, and `screen.py`, the screen's words and
  their reads over the link, which `screenshot.py` shares (#249).
- `flash.py`, with `jtag.py`, the JTAG cable of the board's UART, which
  hwtest shares, and `spiflash.py`, the MEGA65's flash through
  openFPGALoader's bridge with pyftdi, which clears the sectors' DYB
  protection.
- `sdcard.py`: the SD card's files over the link, with FAT32 read and
  written on the host in the ROM's order, which hwtest shares (#61).
  `sdnbd.py`: the whole card as a block device over NBD, with
  sdcard.py's sectors.
- `tftpd.py`: the TFTP server for BASIC's `LOAD` and `DIR`, with
  listings (#95), and with `--write` for its `SAVE` and `BSAVE` (#155).
- `tcppeer.py`: a scripted peer on niceemu's frames (#111),
  `tlspeer.py`, TLS servers on it, of Python's `ssl` and of raw records
  (#235), and `sshpeer.py`, SSH clients and hosts on it, and a bridge
  for OpenSSH's `ssh` and `sshd` (#245, #250).

The other commands in `tools/`:

- The tests: `hwtest.py`, `linktest.py`, `sdtest.py`, `tftptest.py`,
  `tcptest.py` (the monitor's TCP, against `tcppeer.py`), `httptest.py`
  (the monitor's HTTP client), `tlstest.py`
  (the TLS client, against `tlspeer.py`), `sshtest.py` (the SSH server,
  against `sshpeer.py`) and `sshcltest.py` (the SSH client, #250), `weathertest.py` (the weather
  display against `tcppeer.py`, #128), `cosimtest.py`,
  `screenshottest.py` (`screenshot.py` against niceemu's `--snap`), and
  `viewtest.py` (`nicemon.py view`, with `viewtest.nasm` and
  `viewdraw.mjs`).
- The release: `bump.py` and `release.py`.
- The build: `romsize.py` (the tables of the ROM's words in
  `monitor/INTERNALS.md`, `basic/README.md`, and `tls/README.md` and
  the demo's in
  `demo/README.md`, which the tests of the monitor and the demo check),
  `basic_rom.py` (the header of BASIC's image, filled in and checked,
  for the ROM and for a card's file, #153), `basic_help.py` (the lines
  of BASIC's `HELP`, `basic/help.txt`, encoded by pairs for its image),
  and `ram_map.py` (the tables of the monitor's RAM and BASIC's in
  their `INTERNALS.md`, checked against the `.EQU`s).
- `ssh_image.py`: the checksum of `SSH.BIN` (#250).
- `screenshot.py`: a program's screen in niceemu, or a board's over the
  link, as a PNG, in its mode and with its sprites (#199).
- `noise.py`: the raw samples of the board's source of noise, the XADC
  at `0xFFFFFF53`, recorded by `noise.nasm`, and their min-entropy
  (#230).

## The link

`doc/DEBUG_LINK.md` has the link as it is now, and nice_cpu's
`doc/DEBUG.md` §9 its versions.

- A bitstream with a ROM boots from it. The tools hide it with bit 3 of
  the control register (a link write of `0000000D` to `FFFFFFF0` to
  hold, clear, and hide, then `00000008` to run), so a program loads at
  0 as in the emulator.
- While the core runs, the link reaches only its debug registers at
  `FFFFFFD0`–`FF`, and the link reads the console and the read counter
  as 0. A hold of a running core leaves R0–R15 undefined. Bit 4 pauses
  the core (link version 2): the link sends `p`, and reaches everything
  while paused, with R0–R15 defined and the counters stopped. Bits 4
  and 5 step a paused core (version 3): one step, then `p` again, or
  `h`. Version 4 has `G_BREAKS` breakpoints, 4 on every board, at
  `FFFFFFF4`–`FF`: the core pauses on its own before one, and the link
  sends `x` instead of `p`. In version 5 a clear ends the halt: bit 1
  of the control register, the halt reason, and the stop register
  become 0. Version 6 writes R1–R15 while paused, and over Ethernet a
  console byte waits up to 50 ms for room in the full FIFO before it is
  lost. Version 7 starts the registers at `FFFFFFD0`, and has
  `G_WATCHES` watchpoints, 4 on every board, at `FFFFFFD4`–`DB`: the
  core pauses after a step that hit one, and the link sends `w`.
  Version 8 had the NMI request at `FFFFFFD7`. Version `0x10`, major 1,
  from nice_cpu V3.0, drops the hidden state, the wait, and the NMI
  request: `FFFFFFD0`–`D3` and `D7` are reserved and read 0, bits 6 to
  10 of the control register read 0, and the halt reasons 3 and 4 do
  not occur. The tools stop on a board of major 0.
- The tools take `--eth HOST[:PORT]` for the board's link over TCP on
  its Ethernet port, 4510 by default, once 0xFFFFFFB0 gives it an IP
  address. It is the line, as the UART is: no `b` notice at connect,
  and a half-close is a break. While a host is connected, the UART's
  link bytes are dropped. `make hwtest` tests the station last, setting
  its address by typing BASIC's `IP` over the UART. Without `ETH`, or
  when no frame reaches the board, it prints NOT COVERED and still
  exits 0, so read the summary after an Ethernet change.
- The tools take `--tcp PORT` for `niceemu --link PORT` (PORT 0 prints
  the port it picked on stderr). `make linktest` runs `nicemon.py run
  --tcp` against plain `niceemu`, which checks the tools without a
  board.
- The tools take `--cosim PORT` for `make cosim`, the RTL in GHDL at
  about 250 UART bytes a second. That connection is a UART line: no `b`
  notice, and a half-close is a break. hwtest.py's `QUIET` and
  `RUN_TIMEOUT` and boardlink's `COSIM_WAIT` are the waits it needs.
