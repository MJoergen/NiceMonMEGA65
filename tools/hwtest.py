#!/usr/bin/env python3
"""Test the system on the MEGA65 or Nexys4DDR board through its debug UART.

Usage:
    tools/hwtest.py --port DEVICE [--baud 230400]
                    [--bit synth/r6/build/top.bit]
                    [--board mega65|nexys4ddr] [--no-program]
                    [--no-board-check] [--eth HOST[:PORT]]

    Build the bitstream and the examples first, and niceemu
    (make -C nice_cpu/emulator build), or the checks that need it are
    skipped, and the summary names them after a SKIPPED.

    --board says which board it is, for the checks of the RAM's size and
    the board's devices. By default the FPGA tells, when it is programmed:
    an xc7a100t is the Nexys4DDR, and an xc7a200t a MEGA65. With
    --no-program the name of the --bit file tells: a path with nexys4ddr
    in it is the Nexys4DDR, any other is a MEGA65.

    --no-program skips programming and the boot test, the b notice and the
    checks of the ROM, for a board that is already programmed.

    --no-board-check programs a MEGA65 without the check of its flash
    chip (below), for a board whose flash is not the usual one.

    --eth HOST tests the Ethernet station too, with the board's Ethernet
    port on this computer's network: HOST is the IP address the board
    gets, which no other device may have, and PORT the link's TCP port,
    4510 by default.

Programming:
    It finds the JTAG cable on the same USB device as the serial port,
    reads the FPGA's IDCODE through it, and stops unless the FPGA is the
    part the bitstream was built for. The R3 and R6 have the same part, so
    on a MEGA65 it also reads the flash chip through openFPGALoader's
    bridge, and stops unless the chip is that of the bitstream's board: an
    S25FL256S on the R3, and an S25FL512S on the R6 (lib/jtag.py). The
    bitstream names its board by its UserID, or else by its path; when
    neither tells, the check is skipped with a note. The bridge holds the
    UART's TX low, and programming over it sometimes sends a stray byte
    before the b notice (#135), so after the check the bitstream goes in
    once before the port is opened. It then programs the
    FPGA through that cable alone, so with several boards attached it
    programs the board whose UART it tests. openFPGALoader does each step,
    for the MEGA65 and the Nexys4DDR alike. Programming needs Linux, as
    the JTAG cable is found through /sys; with --no-program the script
    runs wherever load.py does.

The serial port:
    On Linux nicelink.py sets the port's low latency mode at every open,
    which turns the latency timer of the board's FTDI chip from 16 ms to
    1 ms (nice_cpu#243). Each request of the link waits for its answer, so
    this halves the whole run: the SD card's sectors alone take 32 round
    trips each. The script checks that the timer is 1 ms, and names the
    mode after NOT COVERED where the system does not show the timer, as
    on macOS (issue #214).

    After the checks on the link and the registers, it sets the UART to
    2000000 baud, the fastest rate of FFFFFF9F, for the rest of the run:
    the SD cards' sectors and the programs that go over the UART take a
    ninth of the time. The
    cleanup at the end sets the host's rate again, --baud, so that the
    board ends as it began. With --baud 2000000 already, or where the
    host has no constant for the rate, the run stays at --baud.

Checks, in this order:
    - the link's b notice, and the ROM when the bitstream has one, with
      the console's bytes up to BASIC's first READY., which may come after
      the monitor's load of a BASIC*.ROM from a card (issue #153)
    Then, with the ROM hidden, the debug link (nice_cpu/doc/DEBUG.md):
    - the I2C master (doc/SYSTEM.md, The I2C bus): an address that no chip
      has gets a NACK; on the Nexys4DDR the temperature sensor's ID reads
      0xCB, and the ROM's start left the clock not set; on the MEGA65 the
      real-time clock answers, its time is printed, and after the ROM's
      start the clock is set and near the host's local time, unless the
      real-time clock says that it lost its time. A time more than five
      minutes off is printed as a WARNING, and does not fail. Then the
      real-time clock is set to the host's local time, as the monitor's
      time sets it, and read back, with the flags that say that it lost
      its time cleared (#105)
    - bad packets are dropped, and nicelink sends a dropped request again
    - sim/echo.nasm loads and runs, and the link reaches only its debug
      registers while it runs
    - a hold and a restart of the core
    - sim/pause.nasm pauses, and the registers, the memory, the counters,
      and the input are checked while paused, after going on, after a
      hold, and after a start paused
    - sim/step.nasm steps to its halt, and the registers after each step
      are compared with niceemu --trace
    - sim/break.nasm stops at breakpoints, and at watchpoints on the
      word that it reads and writes
    - sim/step.nasm, paused, takes writes of R0-R15, and goes on from
      them, compared with the same on niceemu --link; a write while
      halted or held is refused
    - the FPU at 0xFFFFFF88-8F (doc/SYSTEM.md, I/O registers): with the
      core held, the link clears it, divides, reads the quotient through
      each register, and takes the square root; a start resets it; and
      sim/fpusum.nasm, paused three times and stepped to the top of its
      loop, holds the sum of its series each time, with the bits of
      Python's floats. A hold keeps the FPU's values (issue #136)
    - the sound at 0xFFFFFF08-0F (doc/SYSTEM.md, The sound): with the
      core held, the synthesizer's status reads 0x2151 and an empty FIFO,
      and empties it again after a write; on the MEGA65 the sample
      player's rate takes 1000 for 1 and 48000 for more, its FIFO
      counts the samples written while it is stopped, an empty FIFO
      sets the underrun flag at a rate, a write of its status clears the
      flag, and a write with bit 31 resets the player; on the Nexys4DDR
      the player's words read 0 (issue #176). The sound cannot be heard
      here: a listener checks it with a program
    - the memory is cleared
    - 0xFFFFFF9E reads the RAM's words, and the top word of the RAM holds
      a word, apart from the word of a RAM half the size
    - 0xFFFFFF9F reads the UART's rate, --baud, and the link answers at
      every rate the board takes once it is written there, then at --baud
      again
    - what sim/emu.nasm leaves after its halt is read back, and the cycle
      counter stops there; the frame counter at 0xFFFFFF10 counts about 60
      a second while the core is halted, and drops a write, and 0xFFFFFF11
      is memory, as in niceemu (issue #189)
    - the block for input at 0xFFFC0000 reads no key held, as no one types
      at the board's keyboard during the test, and the signature "KEYS";
      its other words read 0, and it drops a write (issue #191)
    - the word of random numbers at 0xFFFFFF52: 64 reads give 64 words,
      none 0, with every bit 0 in some and 1 in others, and a write is
      ignored (issue #211)
    - the clock of the time of day, set to the host's local time, counts as
      the host's clock does, over a start too, and is left at that time
    - the byte windows of nice_cpu's DEVICES.md §9: the link reads bytes
      and halfwords through them and writes them, and sim/bytewin.nasm
      leaves the registers and the words that niceemu leaves (issue #90)
    - the screen's registers are written and read
    - the mode word keeps 1 to 3 and 0x100 to 0x103 on the MEGA65, each
      also with bits 9 and 10, and only 0x200 on the Nexys4DDR; on the
      MEGA65 the palette of the bitmap mode, the palettes of the rows, and
      the sprites' words keep the bits of DEVICES.md, the block's reserved
      words read 0, and a clear makes the mode word and the block 0
      (issues #189, #190, #202, #205, #280, and #281)
    - the fonts (doc/SYSTEM.md, The font): the character ROM holds
      Spleen's A and drops a write, the font RAM keeps bits 15..0 of the
      words of a glyph and leaves the RAM it aliases, the font base is
      kept, and a clear makes the font RAM and the base 0
    - the board's devices are written and read: on the Nexys4DDR the LEDs,
      RGB LEDs, and seven-segment display, and the buttons and switches,
      which only a read can check; on the MEGA65 the block reads 0
    - the SD card controller (doc/SYSTEM.md, The SD card slots): its slots,
      SD_BUFFER, SD_CHUNK, and every word of the buffer, written and read
      through the chunks and as a block at 0xFFFB0000, whose reserved
      words read 0 (issue #215); a slot the board does not have shows no card. Then for each
      slot with a card: Init, its type and last sector, a Read of sector 0,
      twice, and of the last sector, and the sector after the last one out
      of range. Sector 0 ends in 55 AA, and is a FAT boot sector, or an
      MBR whose first partition starts with one. A write-protected card
      refuses a Write with error 6, which writes nothing. Nothing is ever
      written to a card. A slot without a card, a card without 55 AA in
      sector 0, and a card with another file system, exFAT or NTFS, or a
      GPT, are named after NOT COVERED.
    - for each card with a FAT32 file system, as the monitor finds it: the
      monitor in the board's ROM, with DIR SLOT, lists the folder NICE as the
      host lists it from the sectors read over the link (issue #58), and
      TAB after LOAD, a quote, and the start of a name that no other name
      has, of a file or of a directory, completes a file's with the
      closing quote and a blank (issue #147), and a directory's with a /
      (issue #168);
      on a card with NICE, sdcard.py's mkdir finds the folder there
      already, and writes nothing; and when NICE has a folder inside it,
      the host walks to it by its path, reads the smallest file in it,
      of at most 1 MiB, and DIR
      "NAME" lists it as the host does (issue #168); then CD "NAME" makes
      it the current folder, which CD alone names, DIR with no path
      lists the same rows, and CD "/" and DIR list NICE again (issue
      #217). A card without NICE,
      one with no name of a start of its own, and one with no folder
      inside NICE are named after NOT COVERED
    - BASIC's part of the ROM (doc/BASIC_ROM.md, "The tools"): it takes a
      link's write, and the monitor's part does not. When the monitor
      loaded a card's BASIC*.ROM at the configuration, its line names it,
      the ROM holds that file's words, as the host reads them from the
      card, and the banner shows its version; without one, or with
      --no-program, that is named after NOT COVERED. Then that BASIC with
      the version text HWT goes into the ROM with load.py's load_basic(),
      with "keep", and the banner shows HWT, and then the BASIC found goes
      back as it was, which the banner shows too. Nothing is written to
      a card
    - BASIC's programs (#114), on the monitor in the board's ROM: each
      benchmark of basic/bench/ is typed after a NEW, with the cycle
      counter read in a line before and one after it, and LIST and RUN
      print what niceemu prints, but for the cycles. The seconds of each,
      less those of an empty program, are printed as rows of a table
    - BASIC's sound (#178), on the same monitor: a line typed with a
      note of 0.2 seconds, VOL, a SLEEP of 0.3 seconds, and OPM, prints
      no error, and the tick has ended the note in real time, as the
      word of BASIC's notes with an end reads 0
    - BASIC's sprites (#192): MOVSPR, SPRITE N, ON, and SPRITE OFF write
      the sprites' words and bit 8 of the mode word on the MEGA65, and
      give No sprites on the Nexys4DDR; SPRCHAR (#265) writes a full
      block and a blank of the character ROM into a bitmap, and gives
      No sprites there too
    - BASIC's CHAR (#196) writes two characters in yellow on blue, which
      SCRCHR and SCRCOL read back from the screen's words, and SCROLL
      moves a row of two up, with its colors (#226)
    - BASIC's WADD and ROR (#224), and MULH and SAR (#279), of two words
    - BASIC's pictures (#204): GRAPHIC, DOT, RDOT, and PALETTE draw in
      the chunky, the bitmap, and the high-resolution mode (#255) and
      read the pixels and the palette back on the MEGA65, and give No
      graphics on the Nexys4DDR; on both, READY. shows the text again
    - BASIC's FONT and CHARDEF (#270) copy the character ROM to the font
      RAM, write two rows of a glyph there, and choose the font shown
    - BASIC's STR$ with decimals: a line typed prints 0.05 with one
      decimal as 0.1, as C does, the number just below it as 0.0, and a
      true half, 0.5 with none, as 0, which BASIC tells apart by the
      FPU's XMUL and the class of its error
    - BASIC's IP$ and MAC$ (#265): a line typed prints them, and the
      station's registers in hex, whose addresses they are
    - BASIC's COMPILE (#219): a program's function over lines gives the
      same compiled as its lines, at least 4 times as fast, and so does
      a sieve with FOR, an array, and a jump to a line (#222), at least
      3 times as fast, an error in the code has its line, and CTRL-C
      breaks the code of a loop without end; on the Nexys4DDR, which has
      no compiler (#279), the values are the same, and no faster
    - BASIC's ON FRAME GOSUB (#193): a program's handler, which counts,
      is called once for each frame of the board's display, about 30 in
      half a second, while the program waits on FRAME, and while it
      sleeps
    - BASIC's program starts at 0x40000, the RAM's first word, under the
      board's own ROM (#238), with HIMEM 0x5C800 on the MEGA65, below the
      TLS area of its ROM's TLS image (doc/TLS.md), and 0x4DC00 on the
      Nexys4DDR: a typed line is there, and a LOAD of a word at 0x40000
      ends with a NEW
    - BASIC's APPEND# (#186) adds 30 bytes with BPUT# to a file of 500
      on the card in slot 0, which LOF and GET# read back; a card that
      takes no write is not covered
    - the C example examples_c/build/primes.bin runs, and after its halt the
      microsecond counter holds the cycle counter's count over the clock
      in MHz
    Last, programs run with nicemon.py run and with niceemu, and their
    output and exit status are compared:
    - sim/eof.nasm, also for the end of the input, and an input file of
      1536 bytes
    - a program that halts at once although 100 lines of input wait for it
    - the emulator's trapsym.nasm and its label file, for --symbols
    - the emulator's fpustack.nasm, the FPU's stack and flags, with the
      FPU's registers as the link reads them after the halt, and its
      fpudec.nasm, which prints numbers through the decimal commands
    - nice_cpu's benchmark, examples_c/build/bench.bin, and bench_win.bin,
      built for the byte windows, all but their cycles
    Then, under the monitor in the board's own ROM, against niceemu on
    a copy of that ROM, which the link reads (issue #238), as a program's
    RAM at 0x40000 is also the RAM at 0, where a ROM loaded in its place
    would be:
    - the monitor's test program, monitor/test/hello.nasm, with run.py
      --monitor, also with 448 rows of DUMP that are still coming when
      the input ends; BASIC's LOAD, with the 600 lines of hello.bin
      pasted at the UART's full rate, then SYS 0x40000; and the demo,
      demo/build/test/demo_test.bin, with a few keys, and its screen
    - a BASIC program's text, with CR LF, a TAB, blank lines, and a
      letter in UTF-8, with nicemon.py run --bas, against niceemu with
      the lines and RUN typed, the letter as its byte of ISO 8859-1;
      nicemon.py load --bas types one that BASIC reads to its end, and
      refuses a line without its number, a character that ISO 8859-1
      lacks, and a byte that is no character
    - nicemon.py load refuses a word beyond the RAM that 0xFFFFFF9E
      gives, under the monitor and without it
    And the demo's self-test, F11, runs with nicemon.py run --monitor,
    and its three tests must pass, as its instruction counts depend on
    the core. A bitstream without a ROM leaves these after NOT COVERED.
    With --eth, last of all, the Ethernet station, which no failure above
    or here keeps the other checks from:
    - the board's ROM, started with the station's address cleared, gets an
      address from the network's DHCP server on its own, in the
      background, and shows it on the empty line after READY., and ping
      answers there
      (issue #126); when no server answers, the summary names it after
      NOT COVERED instead of failing
    - the board's ROM, started, gets BASIC's IP "A.B.C.D" and CR as console
      bytes over the UART, as from a terminal, and gives the
      station that address, which a pause reads back
    - ping gets its answers, and the station counts the requests and its
      replies; when no frame at all has come, the board has no Ethernet
      connection, and the summary names the rest after NOT COVERED
      instead of failing
    - BASIC's SAVE "HWTEST", "IP:PORT", typed over the UART, writes a
      program of more than 512 bytes to nicemon.py tftpd --write on this
      computer, whose file must be the program's text, as LIST shows it
      with the numbers right-aligned, and LOAD reads it back, which LIST
      must show; BSAVE writes 300 words that a pause
      wrote, whose file must be their lines, and LOAD reads them back
      over the words cleared, which a pause must read (issue #155)
    - BASIC's UDP OPEN and UDP SEND, typed over the UART, send a
      datagram from port 6510 to this computer, which answers it, and
      UDP$, UDPIP$, and UDPPORT show the answer and its source
      (issue #194)
    - BASIC's TCP statements, typed over the UART: a program of TCP
      LISTEN, TCP$, and TCP SEND echoes 3000 bytes that a socket of this
      computer sends to port 6511, and TCPIP$ shows the socket's
      address; and TCP OPEN connects to a socket that listens on this
      computer, sends to it, and TCP$ takes its answer (issue #207)
    - BASIC's SSH server on the MEGA65 (issue #245): SSHKEY$ gives the
      fingerprint of the card's host key, and a program of TCP LISTEN
      with SSH serves ssh of this computer on port 6512, which sees the
      same fingerprint, logs in, gets its keys back, and ends with the
      status 0; a card with no NICE/SSH/HOSTKEY must give No SSH host
      key, and names the login after NOT COVERED, and the Nexys4DDR
      must say that it has no TLS
    - BASIC's SSH client (issue #250): TCP OPEN with SSH connects to
      OpenSSH's sshd, which this computer runs with a key of its own,
      TCPKEY$ gives the key's fingerprint, and DS$ says that sshd refused
      the login; the Nexys4DDR loads SSH.BIN over TFTP first
    - the link over TCP to that address pauses the monitor and reads the
      address, while the monitor still has it
    - sim/udp.nasm, loaded over TCP, answers a UDP datagram to port 4511
      through the port for Ethernet frames, with the addresses and the
      ports swapped, and halts
    - programs run with nicemon.py run --eth and with niceemu, and their
      output and exit status are compared, as above, and so is the
      monitor's test program, with --monitor
    - monitor/test/tcphw.nasm, under the monitor in the board's ROM, connects
      over TCP to a port of this computer, sends 16 KB, which it echoes,
      compares them, and closes (issue #111)
    - the board's ROM, started, gets BASIC's DHCP over the UART, and gets an
      address from the network's DHCP server, which the station then has,
      with the port for Ethernet frames enabled at READY. for the lease's
      renewal, and which ping answers; when no server answers, the summary names DHCP
      after NOT COVERED instead of failing. The board keeps that address
    - then BASIC's NTP, with the offset of the host's local time, sets
      the clock from the time server of DHCP, or from pool.ntp.org, to
      the host's local time within 2 seconds (issue #127); when no time
      server answers, the summary names it after NOT COVERED instead of
      failing
    - then BASIC's HTTP$ fetches https://wttr.in over TLS, which checks
      its certificates with the anchors of the ROM (issue #235); a host
      that cannot be reached, and a BASIC of a card's BASIC*.ROM that
      knows no HTTPS, are named after NOT COVERED, and the Nexys4DDR
      must say that it has no TLS
    Without --eth, the summary names the Ethernet station after NOT
    COVERED.

Exit status:
    0 if every check passed, else 1.

Notes:
    A check that leaves the board in a state in which every later check
    would fail stops the run. Whatever happens, the script ends by
    starting the core from the ROM, shown again, so that the board is left
    with BASIC at READY. (the cleanup says so if the link did
    not answer), and it prints the summary. A bitstream without a ROM is
    left with its core held. Only the Python standard library is used,
    and openFPGALoader when the FPGA is programmed.
"""

import argparse
import calendar
import fcntl
import glob
import math
import os
import re
import select
import shutil
import socket
import struct
import subprocess
import sys
import termios
import tempfile
import termios
import threading
import time
from typing import Callable, NamedTuple, Optional, TypeVar

from lib.jtag import check_board, wait_port
# The SD controller's registers and its sectors, and FAT32 as the
# monitor reads it, as lib/sdcard.py has them
from lib.sdcard import (E_NOFOLDER, FOLDER, SD_BUF, SD_BUFFER, SD_CHUNK, SD_CSR, SD_ERROR,
                        SD_LAST, SD_LBA, SD_SELECT, SD_SLOTS, FileError,
                        Entry, FolderError, Volume, read_buffer, read_chunks, sd_command,
                        to_bytes)
import basic_rom
import screenshot
from lib.load import (BAS_LINE, BAS_RUN, MAX_RAM_WORDS, MON_VARS, PROGRAM,
                      RAM_SIZE, basic_image, load_basic, load_words, read_bas,
                      read_bin, read_part, start)
from lib import screen
from lib.boardlink import (BAUD, BAUDS, BRK_COUNT, BRK_EN, CONTROL,
                           DEFAULT_BAUD, ETH_PORT,
                           FREE, HOLD, NET_IP, NET_RX_GOOD, NET_STATUS, NET_TX,
                           PAUSE, RAM, REGS, STEP, STOP, VERSION, WCH_COUNT,
                           WCH_EN, WCH_PC, WCH_READ, WCH_WRITE, Eth, Link,
                           LinkError, Serial, Tcp, packet)

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, f"{REPO}/nice_cpu/assembler")
import nicedis  # noqa: E402
NICEEMU = f"{REPO}/nice_cpu/emulator/zig-out/bin/niceemu"
# The tools' front end, as the programs run and load with it (issue #156)
NICEMON = [sys.executable, f"{REPO}/tools/nicemon.py"]
# The debug link of the pinned nice_cpu, which the bitstream is built from
DEBUG_LINK = f"{REPO}/nice_cpu/hdl/src/debug_link.vhd"
# The clock of each board, which sets the rate of the microsecond counter
CLOCK_HZ = {"mega65": 100_000_000, "nexys4ddr": 90_000_000}
# The words of the RAM, which 0xFFFFFF9E reads
RAM_WORDS = {"mega65": 0x20000, "nexys4ddr": 0x10000}
# The words at the RAM's top above BASIC's HIMEM at the start: the
# monitor's variables, BASIC's RAM, and the stack's room (basic/README.md),
# and on the MEGA65 the TLS area too, whose ROM has the TLS image
# (doc/TLS.md)
BASIC_TOP = {"mega65": 0x3800, "nexys4ddr": 0x2400}
# The SD card controller's registers (nice_cpu's DEVICES.md §5); A7 is
# reserved
SD_BLOCK = 0xFFFB0000
# The slots of each board (doc/SYSTEM.md)
SD_SLOT_COUNT = {"mega65": 2, "nexys4ddr": 1}
# The UDP port that sim/udp.nasm answers on, through the port for Ethernet
# frames
UDP_PORT = 4511
# The bytes that monitor/test/tcphw.nasm sends over TCP, and gets back
TCP_BYTES = 16384
TCP_LISTEN_PORT = 4600                  # where the board listens in the test of tcp_listen
# The test of BASIC's SAVE and BSAVE to a TFTP server (issue #155): the
# lines of the program, of more than 512 bytes in all, so that the file
# has two blocks, the words of BSAVE at TFTP_ADDR, and the longest that a
# statement of them takes: ARP and 5 sends of a second for each block
TFTP_LINES = 10
TFTP_ADDR = 0x41000
TFTP_WORDS = 300
TFTP_TIME = 30.0
BAS_UDP_PORT = 6510                     # the port of BASIC's UDP OPEN (#194)
BAS_TCP_PORT = 6511                     # the port of BASIC's TCP LISTEN (#207)
BAS_TCP_BYTES = 3000                    # the bytes that BASIC's echo sends back
# The echo of BASIC's TCP test, typed over the UART: it waits for a peer
# on BAS_TCP_PORT, sends back what comes, until the peer closes, and then
# closes
BAS_TCP_ECHO = [
    f"10 TCP LISTEN#1, {BAS_TCP_PORT}",
    "20 DO: S = TCPSTATE(1): LOOP UNTIL S = 2 OR S < 0: N = 0",
    '30 DO: A$ = TCP$(1): N = N + LEN(A$): IF A$ <> "" THEN TCP SEND#1, A$',
    "40 LOOP UNTIL TCPSTATE(1) <> 2",
    '50 PRINT "TCP "; N; " "; TCPIP$(1); " "; TCPSTATE(1): TCP CLOSE#1',
]
# BASIC's SSH server (issue #245), typed over the UART: it greets the
# client by its user's name and sends back what comes, up to a Q, which
# may come with the keys before it in one packet, on
# BAS_SSH_PORT; the user's name and the keys of OpenSSH's ssh, and the
# longest that its login may take, after the 30 s of the server's limit
BAS_SSH_PORT = 6512
BAS_SSH_USER = "hwtest"
BAS_SSH_KEYS = b"hello Q"
BAS_SSH_TIME = 40.0
BAS_SSH_SIZE = (80, 24)                 # the columns and rows of ssh's terminal
BAS_SSH = [
    f"10 TCP LISTEN#1, {BAS_SSH_PORT}, SSH",
    "20 DO: S = TCPSTATE(1): LOOP UNTIL S = 2 OR S < 0",
    '30 TCP SEND#1, "Hello, " + TCPUSER$(1) + CHR$(13) + CHR$(10)',
    '40 DO: A$ = TCP$(1): TCP SEND#1, A$: LOOP UNTIL RIGHT$(A$, 1) = "Q" OR TCPSTATE(1) <> 2',
    '50 PRINT "SSH"; TCPCOLS(1); "X"; TCPROWS(1): TCP CLOSE#1',
]
# OpenSSH's server, and the client's image for the Nexys4DDR (issue #250)
SSHD = "/usr/sbin/sshd"
SSH_BIN = os.path.join(REPO, "tls", "build", "ssh.bin")
# The port's status, 0 while it is disabled
ETH_CSR = 0xFFFFFFC0
# The longest that BASIC's NTP takes: ARP and DNS, 3 sends of
# 2 seconds each, and as many to the time server, and how far its clock
# may be from the host's, which has NTP too
NTP_TIME = 20.0
NTP_SLACK = 2.0
# The fetch over HTTPS from a host of the internet, after NTP (issue #235):
# its URL, its wait, the texts of BASIC's failures of TLS, which fail the
# test, and those of the network, which are a gap in the coverage
HTTPS_HOST, HTTPS_PATH = "https://wttr.in", "/Copenhagen?format=3"
HTTPS_TIME = 30.0
TLS_FAILURES = ("TLS is in use", "TLS protocol error", "TLS alert", "Bad TLS record",
                "No trusted root", "Bad certificate signature", "Wrong host name",
                "Certificate out of date", "Bad certificate")
NET_FAILURES = ("No DNS server", "No such name", "No answer", "Timeout", "No route",
                "Connection", "Clock not set")

# The longest that BASIC's DHCP takes: DHCP_TRIES DISCOVERs, and a
# REQUEST after each, with DHCP_WAIT seconds for each reply (monitor_eth.nasm)
DHCP_TIME = 4 * 2 * 2.0
# The longest wait for the monitor's DHCP in the background after its
# start: its first DISCOVER after 2 seconds, and its second 4 to 5 seconds
# later (monitor_eth.nasm, BG_FIRST and BG_START), and the replies
BG_DHCP_TIME = 10.0
# The line of the address that the monitor's DHCP in the background got,
# on the empty line after BASIC's READY. (issue #126). Until the station
# has an address, the board may print it while a test waits for a line,
# which niceemu, with no server, never does.
BG_DHCP = re.compile(rb"\rIP address (\d+\.\d+\.\d+\.\d+) from DHCP\r\n")
# What BASIC prints when it waits for the next line
READY = b"READY.\r\n"

T = TypeVar("T")

# How long console() and answers() wait for the next byte, run.py's
# --timeout in test_run, and how long i2c() waits for a transaction.
# tools/cosimtest.py makes them longer for the simulation, which runs far
# slower than real time.
QUIET = 0.5
RUN_TIMEOUT = 10.0
I2C_WAIT = 1.0
# The most bytes of a file that inner_folder reads through its path: a
# larger file takes minutes over the link, sector by sector
PATH_FILE_MAX = 1 << 20

results: list[bool] = []
# The checks that could not run, which the summary names
skipped: list[str] = []
# What the run did not test, and why, which the summary names too
uncovered: list[str] = []
# The UART's rate now, which line_fast changes and cleanup sets back
line_baud: list[int] = []
# The console's bytes after the configuration, up to BASIC's first
# READY., with the line of the BASIC that the monitor loaded from a card,
# if any (test_boot), and that file's bytes, which test_sd reads from
# the card (test_basic)
boot_text: list[bytes] = []
boot_file: dict[str, bytes] = {}


def check(name: str, ok: bool, detail: str = "") -> bool:
    results.append(ok)
    print(f"[{'PASS' if ok else 'FAIL'}] {name} {detail}", flush=True)
    return ok


def require(name: str, ok: bool, detail: str = "") -> None:
    """Like check, but stops the run when it fails: the board is then in a
    state in which every later check would fail too."""
    if not check(name, ok, detail):
        sys.exit(f"hwtest.py: stopped, as '{name}' failed")


def cleanup(port: str, baud: int) -> None:
    """Starts the core from the ROM, shown again, so that the board ends
    with BASIC at READY., on the screen and on the serial port,
    as the reset button leaves it. The link holds the core first, which
    it does whether a program runs or not, sets the UART back to the
    host's rate when line_fast changed it, and disables the breakpoints
    and the watchpoints, as a check that stopped early may have left one
    enabled. A bitstream without a ROM reads its ROM bit as 1 still, and
    its core stays held, as at power-up. Nothing here may fail the
    script."""
    try:
        now = line_baud[0] if line_baud else baud
        uart = Serial(port, now)
        link = Link(uart)
        try:
            link.control(HOLD)
            # Back to the host's rate, which the link reaches only held
            if now != baud:
                link.write(BAUD, [baud])
                time.sleep(0.005)
                uart.set_baud(baud)
                line_baud[:] = [baud]
            link.write(BRK_EN, [0])
            link.write(WCH_EN, [0])
            if not link.read_word(CONTROL) & RAM:
                link.control(0)
            done = True
        finally:
            link.close()
    except (OSError, LinkError, SystemExit):
        done = False
    if not done:
        print("  could not start the core from the ROM; press the reset "
              "button", flush=True)


def rd(link: Link, addr: int) -> int:
    return link.read_word(addr)


def wr(link: Link, addr: int, value: int) -> bool:
    """Writes a word; False when the link refuses it."""
    try:
        link.write(addr, [value])
    except LinkError as e:
        print(f"  {e}")
        return False
    return True


def ctl(link: Link) -> str:
    return f"{rd(link, CONTROL):08X}"


def console(link: Link, quiet: float | None = None) -> bytes:
    """The console bytes that arrive until none has for quiet seconds,
    QUIET by default."""
    if quiet is None:
        quiet = QUIET
    end = time.monotonic() + quiet
    while time.monotonic() < end:
        if link.poll(end - time.monotonic()):
            end = time.monotonic() + quiet
    return link.take_console()


def wait_halt(link: Link, timeout: float = 2.0) -> int | None:
    """The reason of the next halt notice, or None."""
    end = time.monotonic() + timeout
    while not link.halts and time.monotonic() < end:
        link.poll(end - time.monotonic())
    return link.halts.pop(0) if link.halts else None


def boot(link: Link) -> None:
    """Clears the memory and starts the core from the board's own ROM, so
    that its monitor boots cold. A ROM loaded at 0 in its place would
    share the RAM with a program at PROGRAM (issue #238). A bitstream
    without a ROM fails."""
    link.halts.clear()
    load_words(link, [], rom=True)
    start(link, rom=True)


# The magic word of the TLS image at 0x8000, NTLS (monitor/common.nasm)
TLS_MAGIC = 0x534C544E
# The TLS area's words, and the entries of the table that has it, 1.12
TLS_WORDS = 0x1400
TLS_ENTRIES = 59


def board_rom(link: Link, tmp: str) -> str | None:
    """A copy of the board's ROM, its image's words to ROM_END, and the
    TLS image's after them where its magic word is (doc/TLS.md), and the
    compiler's, BASIC's second part, where its is, which
    the link reads with the core held and the ROM shown, as a .bin file
    in tmp, for niceemu to run as the board does; or None when the
    bitstream has no ROM. A word of 0 is left out, as niceemu's memory
    starts at 0."""
    link.control(HOLD)
    if link.read_word(CONTROL) & RAM:
        uncovered.append("the tests under the monitor in the board's ROM, "
                         "as the bitstream has none")
        return None
    words: list[int] = []
    for a in range(0, basic_rom.END, 1024):
        words += link.read(a, 1024)
    if link.read_word(basic_rom.END) == TLS_MAGIC:
        # Its length, the header's third word, up to the end of the ROM
        length = min(link.read_word(basic_rom.END + 2), basic_rom.END)
        for a in range(basic_rom.END, basic_rom.END + length, 1024):
            words += link.read(a, min(1024, basic_rom.END + length - a))
    if link.read_word(basic_rom.C_MAGIC) == basic_rom.MAGIC2:
        # BASIC's second part, the compiler (#279), in the MEGA65's ROM
        words += [0] * (basic_rom.BASE2 - len(words))
        for a in range(basic_rom.BASE2, basic_rom.END2, 1024):
            words += link.read(a, 1024)
    path = os.path.join(tmp, "board_rom.bin")
    with open(path, "w") as f:
        f.writelines(f"{a:08X} {w:08X}\n" for a, w in enumerate(words) if w)
    return path


def load(link: Link, path: str) -> int:
    """Clears the memory, writes the words of a .bin file, and starts the
    core."""
    words = read_bin(path)
    link.halts.clear()
    load_words(link, words)
    start(link)
    return len(words)


def instructions(prog: str) -> list[int]:
    """The addresses of the instructions of the .bin file prog, from its
    first word on, as nicedis decodes them: a quick instruction (nice_cpu's
    ISA.md §5.4) is one word, and a long one has its constant words."""
    words = dict(read_bin(prog))
    addr, out = min(words), []
    while addr in words:
        out.append(addr)
        addr += len(nicedis.decode(addr, words.get).words)
    return out


def assemble(src: str, out_dir: str) -> str:
    out = os.path.join(out_dir, os.path.basename(src).replace(".nasm", ".bin"))
    subprocess.run([sys.executable, f"{REPO}/nice_cpu/assembler/niceasm.py",
                    "-o", out, src], check=True)
    return out


def assemble_labels(src: str, out_dir: str) -> tuple[str, dict[str, int]]:
    """Like assemble, and the addresses of the program's labels, from
    niceasm.py --symbols."""
    base = os.path.join(out_dir, os.path.basename(src).replace(".nasm", ""))
    subprocess.run([sys.executable, f"{REPO}/nice_cpu/assembler/niceasm.py",
                    "-o", base + ".bin", "--symbols", base + ".sym", src],
                   check=True)
    with open(base + ".sym") as f:
        return base + ".bin", {
            name: int(addr, 16)
            for addr, name in (line.split() for line in f if line.strip())}


def test_latency(port: str) -> None:
    """nicelink.py's Serial sets the port's low latency mode, which
    ftdi_sio makes a latency timer of 1 ms (issue #214)."""
    name = os.path.basename(os.path.realpath(port))
    try:
        with open(f"/sys/bus/usb-serial/devices/{name}/latency_timer") as f:
            timer = int(f.read())
    except (OSError, ValueError):
        uncovered.append(f"the low latency mode of {port}, as the system "
                         "shows no latency timer for it, so the run may "
                         "be slow")
        return
    check("the serial port's latency timer is 1 ms", timer == 1, f"{timer} ms")


def program(bit: str, cable: list[str]) -> None:
    """Programs the FPGA with openFPGALoader."""
    r = subprocess.run(["openFPGALoader"] + cable + [bit],
                       capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"hwtest.py: openFPGALoader failed:\n{r.stdout}{r.stderr}")


def test_boot(link: Link, bit: str, cable: list[str]) -> bool:
    """Programs the FPGA, and checks the b notice and the ROM. True when
    the core booted from the ROM."""
    program(bit, cable)
    time.sleep(1.0)
    out = console(link, 1.0)
    check("b notice after configuration", link.boots >= 1,
          f"{link.boots} b notices, console {out!r}")
    c = ctl(link)
    if c in ("00000002", "00000000") and READY not in out:
        # The monitor may load BASIC from a card first (#153)
        out += console_until(link, lambda t: READY in t, 20.0)
    boot_text.append(out)
    # Without a ROM the core is held and the ROM bit reads 1; with one the
    # core has booted from it, and has halted or still runs.
    check("core held at power-up, or booted from the ROM",
          c in ("00000009", "00000002", "00000000"),
          f"{c}: {'held, no ROM' if c == '00000009' else 'ROM shown' if c in ('00000002', '00000000') else 'unexpected'}")
    if c in ("00000002", "00000000"):
        link.control(HOLD)
        # The ROM is shown: its first word is the program's, and a write to
        # it is dropped.
        first = rd(link, 0)
        check("ROM at address 0", first != 0, f"{first:08X}")
        check("write to the ROM dropped",
              wr(link, 0, 0x12345678) and rd(link, 0) == first)
        return True
    return False


def link_version() -> int:
    """The version of the link, C_VERSION of the pinned nice_cpu's
    debug_link.vhd."""
    with open(DEBUG_LINK) as f:
        m = re.search(r'constant C_VERSION *: *t_word *:= *'
                      r'X"([0-9A-Fa-f]{8})"', f.read())
    if not m:
        sys.exit(f"hwtest.py: no C_VERSION in {DEBUG_LINK}")
    return int(m.group(1), 16)


def test_link(link: Link) -> None:
    link.control(HOLD | RAM)
    require("hide the ROM", ctl(link) in ("00000009", "0000000B"), ctl(link))
    want = link_version()
    got = rd(link, VERSION)
    check(f"version {want >> 4}.{want & 0xF}, as nice_cpu's debug_link.vhd",
          got == want, f"{got:02X}")
    check("W then R", wr(link, 0x100, 0xDEADBEEF) and
          rd(link, 0x100) == 0xDEADBEEF)
    words = list(range(0x1000, 0x1000 + 600))
    link.write(0x200, words)
    check("W and R of 600 words", link.read(0x200, 600) == words)


def answers(link: Link, quiet: float | None = None) -> list[tuple[str, str]]:
    """The answers that arrive until no byte has for quiet seconds."""
    console(link, quiet)
    return link.take_answers()


def bad_checksum(data: bytes) -> bytes:
    """The packet with another last digit of its checksum."""
    return data[:-1] + (b"0" if data[-1:] != b"0" else b"1")


def corrupt_first(link: Link, call: Callable[[], T]) -> tuple[T, int]:
    """Runs call with the checksum of the first packet that it sends made
    bad, so the system drops it and nicelink must send it again. Returns
    what call returns and the number of writes to the transport."""
    write = link.transport.write
    sent: list[bytes] = []

    def corrupt(data: bytes) -> None:
        sent.append(data)
        write(bad_checksum(data) if len(sent) == 1 else data)

    link.transport.write = corrupt  # type: ignore[method-assign]
    try:
        return call(), len(sent)
    finally:
        del link.transport.write


def test_framing(link: Link, gap: bool = True) -> None:
    """Bad packets (DEBUG.md §5), with the core held: one with a bad
    checksum, one cut short by an ESC, and one with a gap of more than
    100 ms between two bytes are dropped with no answer, and nicelink's
    retry of a request whose first copy was dropped gets its answer. A good
    packet with an unknown tag gets e01, and one with a bad payload e03.
    The same checks run on niceemu --link, in tools/linktest.py, and on the
    simulation, in tools/cosimtest.py, without the gap (gap false): a gap
    in real time is far shorter in simulated time."""
    require("W of the word for the framing checks",
            wr(link, 0x100, 0x0BADC0DE))
    an = f"{0x100:08X}0001"
    good = packet("R", an)
    answer = ("r", f"{an}0BADC0DE")
    link.take_answers()
    link.transport.write(bad_checksum(good))
    got = answers(link)
    check("R with a bad checksum gets no answer", got == [], repr(got))
    # The ESC of the whole request cuts the first copy short.
    link.transport.write(good[:8] + good)
    got = answers(link)
    check("R cut short by an ESC is dropped, and the next one answered",
          got == [answer], repr(got))
    if gap:
        link.transport.write(good[:8])
        time.sleep(0.3)
        link.transport.write(good[8:])
        got = answers(link)
        check("R with a gap of 300 ms gets no answer", got == [], repr(got))
    link.transport.write(packet("Q", an))
    got = answers(link)
    check("unknown tag gets e01", got == [("e", f"{ord('Q'):02X}01")],
          repr(got))
    link.transport.write(packet("R", "0100"))
    got = answers(link)
    check("bad payload gets e03", got == [("e", f"{ord('R'):02X}03")],
          repr(got))
    word, writes = corrupt_first(link, lambda: rd(link, 0x100))
    check("R sent again after a bad checksum", word == 0x0BADC0DE and
          writes == 2, f"{word:08X} after {writes} copies")
    words = [0x13579BDF, 0x2468ACE0]
    _, writes = corrupt_first(link, lambda: link.write(0x100, words))
    got_words = link.read(0x100, 2)
    check("W sent again after a bad checksum", got_words == words and
          writes == 2, f"{' '.join(f'{w:08X}' for w in got_words)} after "
          f"{writes} copies")
    check("a good R after the bad packets",
          rd(link, 0x101) == 0x2468ACE0)


def test_echo(link: Link, echo: str) -> None:
    load(link, echo)
    link.send_console(b"Hello, MEGA65!")
    got = console(link)
    check("echo while running", got == b"Hello, MEGA65!", repr(got))
    # Bytes with bit 7 set, 0xFF as ESC ESC both ways. The core echoes far
    # faster than they arrive, so its input FIFO does not fill up.
    high = bytes(range(0x80, 0x100))
    link.send_console(high)
    got = console(link)
    bad = [f"{s:02X}->{g:02X}" for s, g in zip(high, got) if s != g]
    check("echo of bytes 0x80 to 0xFF", got == high,
          f"{len(got)} of {len(high)} bytes back, {len(bad)} wrong: "
          f"{' '.join(bad[:8])}" if got != high else "")
    # While the core runs, the link reaches its debug registers only.
    check("control register while running", ctl(link) == "00000008",
          ctl(link))
    check("free space while running", rd(link, FREE) == 2048,
          f"{rd(link, FREE)}")
    try:
        link.read(0x100)
        refused = False
    except LinkError as e:
        refused = "error 02" in str(e)
    check("e02 for memory while running", refused)
    link.send_console(b".")
    got = console(link)
    check("echo halts on '.'", got == b".", repr(got))
    require("halt notice", wait_halt(link) == 1)
    c = ctl(link)
    check("halted flag", c == "0000000A", c)
    check("link reaches the memory after the halt",
          wr(link, 0x100, 0x12345678) and rd(link, 0x100) == 0x12345678)


def test_reset(link: Link, echo: str) -> None:
    link.control(HOLD | RAM)
    c = ctl(link)
    check("held, halted flag kept until a start", c == "0000000B", c)
    load(link, echo)
    link.send_console(b"again.")
    got = console(link)
    check("core runs again after a restart", got == b"again.", repr(got))
    require("halt notice after the restart", wait_halt(link) == 1)
    # A hold stops a running program at once.
    load(link, echo)
    link.control(HOLD | RAM)
    c = ctl(link)
    check("hold of a running program", c == "00000009", c)


def test_clear(link: Link) -> None:
    check("W before the clear", wr(link, 0x100, 0xDEADBEEF))
    link.control(HOLD | 4 | RAM)
    c = ctl(link)
    check("held after the clear", c == "00000009", c)
    got = rd(link, 0x100)
    check("memory cleared", got == 0, f"{got:08X}")


def test_ram_size(link: Link, board: str) -> None:
    """The words of the RAM at FFFFFF9E, 128K on the MEGA65 and 64K on the
    Nexys4DDR, which takes no write. The top word of the RAM holds what is
    written to it, and so does the word of a RAM half the size, which is
    another word: the RAM has all the words it says. The address of the
    top word plus the RAM's size reads the top word again, as the RAM
    repeats. The core is held."""
    want = RAM_WORDS[board]
    ram = rd(link, RAM_SIZE)
    check("FFFFFF9E reads the RAM's words", ram == want,
          f"got {ram:08X}, want {want:08X}")
    check("FFFFFF9E takes no write",
          wr(link, RAM_SIZE, 0) and rd(link, RAM_SIZE) == ram)
    top, half = want - 1, want // 2 - 1
    check(f"W {top:08X} and {half:08X}",
          wr(link, top, 0x7A5A0001) and wr(link, half, 0x7A5A0002))
    for addr, value in [(top, 0x7A5A0001), (half, 0x7A5A0002),
                        (top + want, 0x7A5A0001)]:
        got = rd(link, addr)
        check(f"readback {addr:08X}", got == value,
              f"got {got:08X}, want {value:08X}")
    check("the words cleared again", wr(link, top, 0) and wr(link, half, 0))


# The rate of the UART for the run after the checks on the link
FAST_BAUD = 2000000


def line_fast(link: Link, serial: Serial, baud: int) -> int:
    """Sets the UART to FAST_BAUD, the board's and the host's, and
    returns the rate it then runs at: baud where the host has no
    constant for FAST_BAUD. It holds the core, as the link reaches
    FFFFFF9F only then, and the tests after it load programs of their
    own. The write's k comes at the old rate, and the board takes the
    new one after 1 ms with nothing sent."""
    if baud == FAST_BAUD or not hasattr(termios, f"B{FAST_BAUD}"):
        return baud
    link.control(HOLD)
    require(f"the UART to {FAST_BAUD} baud for the rest of the run",
            wr(link, BAUD, FAST_BAUD))
    time.sleep(0.005)
    serial.set_baud(FAST_BAUD)
    line_baud[:] = [FAST_BAUD]
    require(f"the link at {FAST_BAUD} baud",
            rd(link, BAUD) == FAST_BAUD)
    return FAST_BAUD


def test_baud(link: Link, serial: Serial, baud: int) -> None:
    """The UART's baud rate at FFFFFF9F: it reads the rate of the host,
    drops a value it does not take, and the link answers at each rate of
    BAUDS once it is written, then at the host's rate again. The k of
    each write comes at the old rate, and the board takes the new one
    after 1 ms with nothing sent since the write. The core is held."""
    got = rd(link, BAUD)
    require("FFFFFF9F reads the UART's rate", got == baud,
            f"got {got}, want {baud}")
    check("FFFFFF9F drops 1234",
          wr(link, BAUD, 1234) and rd(link, BAUD) == baud)
    now = baud
    try:
        for rate in [r for r in BAUDS if r != baud] + [baud]:
            ok = wr(link, BAUD, rate)
            if ok:
                time.sleep(0.005)
                serial.set_baud(rate)
                now = rate
                try:
                    ok = rd(link, BAUD) == rate and \
                        rd(link, VERSION) == link_version()
                except LinkError as e:
                    print(f"  {e}")
                    ok = False
            check(f"the link at {rate} baud", ok)
            if not ok:
                break
    finally:
        if now != baud:
            # Back to the host's rate, so that the checks after this one run
            wr(link, BAUD, baud)
            time.sleep(0.005)
            serial.set_baud(baud)


def steps(path: str) -> int:
    """The steps niceemu counts for the program."""
    r = subprocess.run([NICEEMU, path], stdin=subprocess.DEVNULL,
                       capture_output=True, check=True)
    m = re.search(rb" after (\d+) steps", r.stdout)
    if not m:
        raise SystemExit(f"hwtest: no step count in niceemu's output for {path}")
    return int(m.group(1))


# The low words of the event counters of DEVICES.md §3: data reads, stores,
# skips, and jumps
EVENTS = (0xFFFFFF4A, 0xFFFFFF4C, 0xFFFFFF4E, 0xFFFFFF50)


def events(path: str) -> dict[int, int]:
    """The low words of the event counters that niceemu counts for the
    program, from its dump of 0xFFFFFF4A-51."""
    r = subprocess.run([NICEEMU, "-d", "0xffffff4a:8", path],
                       stdin=subprocess.DEVNULL, capture_output=True,
                       check=True)
    words: dict[int, int] = {}
    for line in r.stdout.decode().splitlines():
        m = re.match(r"([0-9a-f]{8}):((?: [0-9a-f]{8})+)$", line)
        if m:
            base = int(m.group(1), 16)
            for i, w in enumerate(m.group(2).split()):
                words[base + i] = int(w, 16)
    if any(a not in words for a in EVENTS):
        raise SystemExit(f"hwtest: no event counters in niceemu's dump for {path}")
    return {a: words[a] for a in EVENTS}


def test_readback(link: Link, emu: str) -> None:
    load(link, emu)
    require("halt notice", wait_halt(link) == 1)
    c = ctl(link)
    check("emu.nasm halted", c == "0000000A", c)
    expected = {
        0xFFFFFFF1: 0x00000001,  # halted by HALT
        0xFFFF0000: 0x00000041,  # the screen, column 0 of row 0
        0xFFFF07CF: 0x00000042,  # the screen, column 79 of row 24
        0xFFFFFF03: 0x00001234,  # memory in the I/O range
        0x00000110: 0x00001234,
        0x00000111: 0x00000002,  # the read counter, as the program read it
        0xFFFFFF01: 0x00000000,  # which the link reads as 0 (DEBUG.md §3)
        0xFFFFFFE5: 0x0000CAFE,  # R5
    }
    if os.path.exists(NICEEMU):
        expected[0xFFFFFF42] = steps(emu)  # as niceemu says
        expected.update(events(emu))       # and its event counters
    else:
        skipped.append("readback FFFFFF42")
        skipped.append("readback of the event counters")
    for addr, want in expected.items():
        got = rd(link, addr)
        check(f"readback {addr:08X}", got == want,
              f"got {got:08X}, want {want:08X}")
    regs = link.read(0xFFFFFFE0, 16)
    print("  R0-R15:", " ".join(f"{r:08X}" for r in regs))


def emu_regs(path: str) -> list[int]:
    """R0-R15 as niceemu prints them after the program's halt."""
    r = subprocess.run([NICEEMU, path], stdin=subprocess.DEVNULL,
                       capture_output=True, check=True)
    regs = dict((int(n), int(v, 16)) for n, v in
                re.findall(r"R(\d+) +([0-9a-f]{8})", r.stdout.decode()))
    if sorted(regs) != list(range(16)):
        raise SystemExit(f"hwtest: no registers in niceemu's output for {path}")
    return [regs[i] for i in range(16)]


def test_byte_windows(link: Link, prog: str, board: str) -> None:
    """The byte windows (doc/SYSTEM.md, Address map): a data access at A
    with top nibble 1 to 5 reaches word (A >> 2) AND 0x03FFFFFF, its word,
    a byte, or a halfword. The link's reads and writes take them, at word
    0x100 and at the top word of the RAM, which a window address beyond
    the RAM aliases, as a plain one does. Then sim/bytewin.nasm runs, and
    its registers and words are those of niceemu."""
    word = 0x100
    check("W 00000100 for the windows", wr(link, word, 0x80FF7F01))
    for addr, want in [(0x10000400, 0x80FF7F01), (0x20000401, 0x0000007F),
                       (0x30000403, 0xFFFFFF80), (0x20000402, 0x000000FF),
                       (0x40000402, 0x000080FF), (0x50000402, 0xFFFF80FF),
                       (0x50000400, 0x00007F01)]:
        got = rd(link, addr)
        check(f"window read {addr:08X}", got == want,
              f"got {got:08X}, want {want:08X}")
    check("window writes of a byte and a halfword",
          wr(link, 0x20000400, 0x123456AA) and wr(link, 0x50000402, 0xFFFFBEEF))
    got = rd(link, word)
    check("they leave the rest of the word", got == 0xBEEF7FAA,
          f"got {got:08X}, want BEEF7FAA")
    top = RAM_WORDS[board] - 1
    check(f"window write of the top word, {top:08X}",
          wr(link, 0x10000000 + 4 * top, 0x7A5A0003))
    for addr, want in [(top, 0x7A5A0003),
                       (0x20000000 + 4 * (top + RAM_WORDS[board]) + 3, 0x7A)]:
        got = rd(link, addr)
        check(f"readback {addr:08X}", got == want,
              f"got {got:08X}, want {want:08X}")
    check("the words cleared again", wr(link, word, 0) and wr(link, top, 0))

    load(link, prog)
    require("halt notice", wait_halt(link) == 1)
    expected = {0x202: 0xAB007800, 0x203: 0xCAFE1234, 0x204: 0x11223344}
    if os.path.exists(NICEEMU):
        expected[0xFFFFFF42] = steps(prog)
        for i, r in enumerate(emu_regs(prog)[1:15], 1):
            expected[0xFFFFFFE0 + i] = r
    else:
        skipped.append("bytewin.nasm against niceemu")
    for addr, want in expected.items():
        got = rd(link, addr)
        check(f"bytewin {addr:08X}", got == want,
              f"got {got:08X}, want {want:08X}")


def wait_pause(link: Link, before: int) -> bool:
    """Whether a p notice has come after the first before of them."""
    end = time.monotonic() + 4 * QUIET
    while link.pauses == before and time.monotonic() < end:
        link.poll(end - time.monotonic())
    return link.pauses > before


def test_pause(link: Link, prog: str) -> None:
    """The pause of DEBUG.md §6 on sim/pause.nasm, which counts in R1 and
    stores each count at 0x100: the p notice, bit 4, R0-R15 and the memory
    while paused, the cycle counter stopped, a console byte kept in the
    input buffer, going on, a write of R1 while paused that the count
    goes on from, one while running refused, a hold that keeps the
    registers, and a start paused before the first instruction."""
    load(link, prog)
    n = link.pauses
    link.control(PAUSE | RAM)
    require("pause sends p", wait_pause(link, n))
    check("pause sets bit 4", ctl(link) == "00000018", ctl(link))
    r1, r15 = rd(link, REGS + 1), rd(link, REGS + 15)
    stored = rd(link, 0x100)
    check("R1 and memory agree while paused", r1 - stored in (0, 1),
          f"R1 {r1:08X}, 0x100 {stored:08X}")
    check("R15 at an instruction of the loop while paused",
          r15 in instructions(prog)[1:], f"{r15:08X}")
    cycles = rd(link, 0xFFFFFF40)
    time.sleep(0.2)
    check("paused core does not run",
          rd(link, REGS + 1) == r1 and rd(link, 0x100) == stored)
    check("cycle counter stops while paused", rd(link, 0xFFFFFF40) == cycles,
          f"{cycles:08X}")
    free = link.free()
    link.send_console(b"x", paced=False)
    time.sleep(0.1)
    check("console byte kept while paused", link.free() == free - 1,
          f"{free} before, {link.free()} after")
    link.control(RAM)
    check("go on clears bit 4", ctl(link) == "00000008", ctl(link))
    n = link.pauses
    link.control(PAUSE | RAM)
    require("pause again sends p", wait_pause(link, n))
    later = rd(link, REGS + 1)
    check("count goes on after the pause", later > r1,
          f"{r1:08X}, then {later:08X}")
    # Link version 6: R1-R15 take a write while paused, and the core goes
    # on from it; a write while it runs is refused with e04.
    check("write R1 while paused", wr(link, REGS + 1, 0x40000000) and
          rd(link, REGS + 1) == 0x40000000, f"{rd(link, REGS + 1):08X}")
    link.control(RAM)
    print("  a write of R1 while running, which the link refuses:")
    check("write R1 while running refused", not wr(link, REGS + 1, 0))
    n = link.pauses
    link.control(PAUSE | RAM)
    require("pause after the write sends p", wait_pause(link, n))
    later = rd(link, REGS + 1)
    check("count goes on from the written R1",
          0x40000000 < later < 0x50000000, f"{later:08X}")
    link.control(HOLD | RAM)
    check("hold ends the pause", ctl(link) == "00000009", ctl(link))
    check("hold keeps R1 of the pause", rd(link, REGS + 1) == later)
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    require("start paused sends p", wait_pause(link, n))
    check("start paused stops at address 0", rd(link, REGS + 15) == 0,
          f"{rd(link, REGS + 15):08X}")
    link.control(HOLD | RAM)


# The core's hiding of the ROM: bit 0 BASIC's part, bit 1 the whole ROM
def test_rom_under(link: Link, prog: str, board: str = "") -> None:
    """The RAM under the shown ROM (issue #238), through the link while
    sim/pause.nasm is paused in the RAM, as the link sees what the core
    sees then. A write to the shown ROM writes the RAM under it, and the
    ROM keeps its word. That RAM is at PROGRAM, 0x40000, plus its
    address, a program's, and at the RAM's size plus its address, also
    through the byte windows, and in the top of the address space on the
    Nexys4DDR, whose screen leaves it there (issue #210). A bitstream
    without a ROM is not covered."""
    under, low = basic_rom.BASE, basic_rom.BASE - 1
    load(link, prog)
    n = link.pauses
    link.control(PAUSE | RAM)
    require("rom: pause sends p", wait_pause(link, n))
    prog0 = rd(link, 0)
    keep = rd(link, low)
    check("rom: W the RAM at 2800, with the ROM hidden",
          wr(link, under, 0x5AA51770) and rd(link, under) == 0x5AA51770)
    link.control(PAUSE)
    rom0, rom_basic = rd(link, 0), rd(link, under)
    if rom_basic == 0x5AA51770 and rom0 == prog0:
        uncovered.append("the RAM under the ROM, as the bitstream has none")
        link.control(HOLD | RAM)
        return
    check("rom: a write to the shown ROM writes the RAM under it",
          wr(link, low, 0x0BAD0BAD) and rd(link, low) != 0x0BAD0BAD and
          rd(link, PROGRAM + low) == 0x0BAD0BAD and
          wr(link, PROGRAM + low, keep))
    ram = rd(link, RAM_SIZE)
    for at in (PROGRAM, ram):
        check(f"rom: the RAM under the shown ROM is at {at:08X}",
              rd(link, at) == prog0 and rd(link, at + low) == keep and
              rd(link, at + under) == 0x5AA51770 and
              rd(link, 0x10000000 | (at + under) << 2) == 0x5AA51770)
    check("rom: a write there leaves the ROM",
          wr(link, PROGRAM + under, 0x5AA51771) and
          wr(link, 0x20000000 | (PROGRAM + under) << 2, 0x72) and
          rd(link, ram + under) == 0x5AA51772 and
          rd(link, under) == rom_basic)
    if board == "nexys4ddr":           # whose screen ends at FFFF1FFF
        check("rom: FFFF2800 is the RAM under the ROM",
              rd(link, 0xFFFF0000 | under) == 0x5AA51772)
    link.control(HOLD | RAM)


def trace_regs(path: str) -> list[list[int]]:
    """R0-R15 after each step of the program, from niceemu --trace, which
    prints the registers that each step changes (nice_cpu/emulator/README.md,
    Trace format). R15 is the address of the next step's instruction unless
    the line gives it, and after the halt the PC of the Halted line."""
    r = subprocess.run([NICEEMU, "--max-steps", "1000", "--trace", path],
                       stdin=subprocess.DEVNULL, capture_output=True,
                       check=True, text=True)
    regs = [0] * 16
    regs[14] = 0x01000000  # ISA.md §8.1
    after: list[list[int]] = []
    explicit: list[bool] = []
    for line in r.stdout.splitlines():
        m = re.match(r"([0-9a-f]{8}) [0-9a-f]{8}", line)
        if m:
            if m.group(1) and explicit and not explicit[-1]:
                after[-1][15] = int(m.group(1), 16)
            for n, v in re.findall(r"\bR(\d+)=([0-9a-f]{8})", line):
                regs[int(n)] = int(v, 16)
            after.append(list(regs))
            explicit.append(" R15=" in line)
        m = re.match(r"Halted \(.*\) after \d+ steps, PC=([0-9a-f]{8})", line)
        if m and after:
            after[-1][15] = int(m.group(1), 16)
    return after


def test_step(link: Link, prog: str) -> None:
    """The single step of DEBUG.md §6 on sim/step.nasm: a start paused,
    then a step at a time to its HALT, with R0-R15 after each step compared
    with niceemu --trace, the INT and its routine included. Bit 5 reads 0,
    the instruction counter counts the steps, and a step of a halted core
    does nothing."""
    if not os.path.exists(NICEEMU):
        skipped.append("step")
        return
    want = trace_regs(prog)
    link.halts.clear()
    load_words(link, read_bin(prog))
    n = link.pauses
    link.control(PAUSE | RAM)
    require("step: start paused sends p", wait_pause(link, n))
    first = link.read(REGS, 16)
    check("step: registers at the start", first[:14] == [0] * 14 and
          first[14:] == [0x01000000, 0], " ".join(f"{r:08X}" for r in first))
    wrong = []
    reason = None
    for i, regs in enumerate(want):
        reason = link.step(timeout=4 * QUIET)
        if reason is not None:
            break
        if i == 0:
            check("step: bit 5 reads 0", ctl(link) == "00000018", ctl(link))
        if i == 7:
            count = rd(link, 0xFFFFFF42)
            check("step: instructions counted", count == 8, f"{count:08X}")
        got = link.read(REGS, 16)
        if got != regs:
            wrong.append(f"step {i + 1}: " + " ".join(
                f"R{r}={got[r]:08X}/{regs[r]:08X}" for r in range(16)
                if got[r] != regs[r]))
    check("step: the registers of each step as niceemu --trace",
          not wrong and i == len(want) - 1, "; ".join(wrong) +
          f" ({i + 1} of {len(want)} steps)")
    check("step: the last step halts", reason == 1, str(reason))
    got = link.read(REGS, 16)
    check("step: the registers after the halt", got == want[-1],
          " ".join(f"{r:08X}" for r in got))
    n = link.pauses
    link.control(STEP | PAUSE | RAM)
    check("step of a halted core does nothing",
          not wait_pause(link, n) and ctl(link) == "0000000A", ctl(link))
    # A hold keeps bit 1 until the next start, so start paused and hold, to
    # leave the core held as test_pause does.
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    wait_pause(link, n)
    link.control(HOLD | RAM)


def wait_break(link: Link, before: int) -> int | None:
    """The number of the x notice after the first before of them, or
    None when none has come."""
    end = time.monotonic() + 4 * QUIET
    while len(link.breaks) == before and time.monotonic() < end:
        link.poll(end - time.monotonic())
    return link.breaks[before] if len(link.breaks) > before else None


def test_break(link: Link, prog: str, at: dict[str, int]) -> None:
    """The breakpoints of DEBUG.md §6 on sim/break.nasm, at its labels
    (at): a start paused at a breakpoint, a loop that stops on each pass,
    two breakpoints at one address, which send the lower number, one
    disabled, a skipped instruction, a step that ends at a breakpoint, an
    instruction with a read from memory, the second word of a two-word
    instruction, which does not match, the first instruction of a
    routine that a CALL called and the one after its RET, and a HALT at a
    breakpoint, which halts after a go on. Each stop sends x, never p, with
    R15 at the breakpoint and its number in the stop register, which reads
    0 again after the halt. A system without breakpoints passes this."""
    count = rd(link, BRK_COUNT)
    if count == 0:
        check("break: the system has no breakpoints", True)
        return
    require("break: 4 breakpoints or more", count >= 4, str(count))
    link.halts.clear()
    load_words(link, read_bin(prog))
    pauses, first = link.pauses, len(link.breaks)
    breaks = first

    def stop(name: str, label: str, number: int) -> None:
        nonlocal breaks
        got = wait_break(link, breaks)
        breaks = len(link.breaks)
        r15 = rd(link, REGS + 15)
        stop_reg = rd(link, STOP)
        check(f"break: {name}", got == number and r15 == at[label] and
              stop_reg == 0x100 + number,
              f"x {got}, R15 {r15:08X}, stop {stop_reg:08X}")

    link.set_breaks([at["LOOP"], at["LOOP"], at["TWO"] + 1, at["START"]])
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    stop("start paused at a breakpoint", "START", 3)
    check("break: bit 4 reads 1", ctl(link) == "00000018", ctl(link))
    link.control(RAM)
    stop("the loop's first pass, the lower of two", "LOOP", 0)
    link.control(RAM)
    stop("the loop's second pass", "LOOP", 0)
    link.write(BRK_EN, [0b1110])
    link.control(RAM)
    stop("the loop's third pass, breakpoint 0 disabled", "LOOP", 1)
    link.set_breaks([at["SKIP"], at["READ"], at["TWO"] + 1, at["ROUTINE"]])
    link.control(RAM)
    stop("a skipped instruction", "SKIP", 0)
    reason = link.step()
    check("break: a step sends no h", reason is None, str(reason))
    stop("a step that ends at one", "READ", 1)
    link.control(RAM)
    stop("a routine, past a read and a second word", "ROUTINE", 3)
    link.set_breaks([at["AFTER"], at["DONE"]])
    link.control(RAM)
    stop("the instruction after RET", "AFTER", 0)
    link.control(RAM)
    stop("a HALT", "DONE", 1)
    link.control(RAM)
    reason = wait_halt(link)
    check("break: go on from a HALT halts", reason == 1, str(reason))
    check("break: the stop register reads 0 after the halt",
          rd(link, STOP) == 0, f"{rd(link, STOP):08X}")
    check("break: no p notice",
          link.pauses - pauses == len(link.breaks) - first,
          f"{link.pauses - pauses} stops, {len(link.breaks) - first} x")
    link.write(BRK_EN, [0])
    # A hold keeps bit 1 until the next start, so start paused and hold, to
    # leave the core held as test_pause does.
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    wait_pause(link, n)
    link.control(HOLD | RAM)


def test_watch(link: Link, prog: str, at: dict[str, int]) -> None:
    """The watchpoints of DEBUG.md §6 (link version 7) on sim/break.nasm,
    at the word 0x200 that READ reads and STORE writes: a watchpoint on
    its reads stops after READ, one on its writes after STORE in the
    routine, each with w and its number, R15 at the next
    instruction, the step's address at 0xFFFFFFD6, and 0x200 plus the
    number in the stop register. One on the reads and the writes of a
    word the program never touches does not stop it, and after the halt
    0xFFFFFFD6 and the stop register read 0. A system without
    watchpoints passes this."""
    count = rd(link, WCH_COUNT)
    if count == 0:
        check("watch: the system has no watchpoints", True)
        return
    require("watch: 4 watchpoints or more", count >= 4, str(count))
    link.halts.clear()
    load_words(link, read_bin(prog))
    pauses, first = link.pauses, len(link.watches)
    seen = first

    def stop(name: str, label: str, after: int, number: int) -> None:
        nonlocal seen
        end = time.monotonic() + 4 * QUIET
        while len(link.watches) == seen and time.monotonic() < end:
            link.poll(end - time.monotonic())
        got = link.watches[seen] if len(link.watches) > seen else None
        seen = len(link.watches)
        r15 = rd(link, REGS + 15)
        pc = rd(link, WCH_PC)
        stop_reg = rd(link, STOP)
        check(f"watch: {name}", got == number and r15 == after and
              pc == at[label] and stop_reg == 0x200 + number,
              f"w {got}, R15 {r15:08X}, hit {pc:08X}, stop {stop_reg:08X}")

    link.set_watches([(0x200, WCH_READ), None, (0x300, WCH_READ | WCH_WRITE)])
    link.control(HOLD | RAM)
    link.control(RAM)
    stop("a read, after READ", "READ", at["TWO"], 0)
    check("watch: bit 4 reads 1", ctl(link) == "00000018", ctl(link))
    link.set_watches([None, (0x200, WCH_WRITE)])
    link.control(RAM)
    stop("a write in a routine, after STORE", "STORE",
         at["STORE"] + 1, 1)
    link.write(WCH_EN, [0])
    link.control(RAM)
    reason = wait_halt(link)
    check("watch: disabled, the program runs to its halt", reason == 1,
          str(reason))
    check("watch: 0xFFFFFFD6 and the stop register read 0 after the halt",
          rd(link, WCH_PC) == 0 and rd(link, STOP) == 0,
          f"{rd(link, WCH_PC):08X} {rd(link, STOP):08X}")
    check("watch: no p notice, and no x",
          link.pauses - pauses == len(link.watches) - first,
          f"{link.pauses - pauses} stops, {len(link.watches) - first} w")
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    wait_pause(link, n)
    link.control(HOLD | RAM)


def start_emu(addr: str = "127.0.0.1", options: Optional[list[str]] = None
              ) -> tuple[subprocess.Popen[bytes], str]:
    """niceemu --link on a free port of addr, with options, and that port.
    Its stderr, where it prints the report of each run, is left for the
    caller to read away."""
    emu = subprocess.Popen([NICEEMU, "--link", f"{addr}:0"] + (options or []),
                           stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    assert emu.stderr is not None
    first = emu.stderr.readline().decode(errors="replace")
    m = re.search(r"link: port (\d+)", first)
    if not m:
        emu.terminate()
        emu.wait()
        sys.exit(f"hwtest.py: niceemu --link printed {first!r}, not its "
                 "port")
    return emu, m.group(1)


# The words that write_regs() writes to R0-R15 of sim/step.nasm, paused
# after its first four steps: R0 takes none, R4 is the loop's count, R13
# points where the store goes, R14 has VBASE 1 and bit 24 clear, and R15
# is LOOP, which write_regs() puts in.
REG_WORDS = [0xDEADBEEF] + [0x11111111 * n for n in range(1, 13)]
REG_WORDS[4] = 3
REG_WORDS[13:] = [0x300, 0x00000001]


def write_regs(link: Link, prog: str, at: dict[str, int]) -> list[object]:
    """The writes of R0-R15 of DEBUG.md §6, link version 6, on
    sim/step.nasm, and what follows them, as a list to compare with
    niceemu --link's: a start paused, four steps, a write of all sixteen
    with R15 at LOOP, R0 alone, and R14 alone with bit 24 clear, each
    read back; then breakpoint 0 at LOOP and a go on, which runs LOOP's
    instruction first and stops there on the next pass; then steps to the
    halt, with R0-R15 after each, and the word stored over 0xFFFFFFFF.
    Last, a write
    refused with e04 while halted, and while held, after a write of R0
    alone while paused, which takes."""
    out: list[object] = []
    link.halts.clear()
    load_words(link, read_bin(prog))
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    require("write: start paused sends p", wait_pause(link, n))
    for _ in range(4):
        out.append(link.step(timeout=4 * QUIET))
    words = REG_WORDS[:15] + [at["LOOP"]]
    out.append(wr_words(link, REGS, words))
    out.append(link.read(REGS, 16))
    out.append(wr(link, REGS, 0x12345678))
    out.append(rd(link, REGS))
    out.append(wr(link, REGS + 14, 0x00000001))
    out.append(rd(link, REGS + 14))
    out.append(wr(link, 0x300, 0xFFFFFFFF))
    link.set_breaks([at["LOOP"]])
    breaks = len(link.breaks)
    link.control(RAM)
    out.append(wait_break(link, breaks))
    link.write(BRK_EN, [0])
    out.append(link.read(REGS, 16))
    for _ in range(8):
        why = link.step(timeout=4 * QUIET)
        out.append(why)
        out.append(link.read(REGS, 16))
        if why is not None:
            break
    out.append(rd(link, 0x300))
    print("  writes of R1, halted, then held, which the link refuses:")
    out.append(wr(link, REGS + 1, 0))
    out.append(rd(link, REGS + 1))
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    wait_pause(link, n)
    out.append(wr(link, REGS, 0))
    link.control(HOLD | RAM)
    out.append(wr(link, REGS + 1, 0))
    return out


def wr_words(link: Link, addr: int, words: list[int]) -> bool:
    """Writes the words with one W; False when the link refuses it."""
    try:
        link.write(addr, words)
    except LinkError as e:
        print(f"  {e}")
        return False
    return True


def test_write_regs(link: Link, prog: str, at: dict[str, int]) -> None:
    """write_regs() on the link, with its own checks, and compared with the
    same on niceemu --link: R0 takes no write, R14 keeps bit 24, a write
    of R15 is where the core goes on, a PC set onto a breakpoint runs its
    instruction, and a write while halted or held gets e04."""
    if not os.path.exists(NICEEMU):
        skipped.append("write registers")
        return
    if rd(link, BRK_COUNT) == 0:
        check("write: the system has no breakpoints", True)
        return
    got = write_regs(link, prog, at)
    regs = got[5]
    want = REG_WORDS[:15] + [at["LOOP"]]
    want[0] = 0
    want[14] |= 0x01000000
    check("write: R0-R15 in one W", got[4] is True and regs == want,
          " ".join(f"{r:08X}" for r in regs) if isinstance(regs, list)
          else str(regs))
    check("write: R0 alone takes none", got[6] is True and got[7] == 0,
          f"{got[7]:08X}" if isinstance(got[7], int) else str(got[7]))
    check("write: R14 keeps bit 24", got[8] is True and got[9] == 0x01000001,
          f"{got[9]:08X}" if isinstance(got[9], int) else str(got[9]))
    after = got[12]
    check("write: the PC set onto a breakpoint runs it, and stops there "
          "next", got[11] == 0 and isinstance(after, list) and
          after[4] == 2 and after[15] == at["LOOP"],
          f"x {got[11]}, " + (f"R4 {after[4]:08X}, R15 {after[15]:08X}"
                              if isinstance(after, list) else str(after)))
    check("write: the steps to the halt from the written registers",
          got[-7] == 1 and got[-5] == 0,
          f"halt {got[-7]}, stored {got[-5]!r}")
    check("write: refused while halted, and R1 kept",
          got[-4] is False and got[-3] == want[1])
    check("write: R0 alone while paused at the start", got[-2] is True)
    check("write: refused while held", got[-1] is False)
    emu, port = start_emu()
    try:
        drain = subprocess.Popen(["cat"], stdin=emu.stderr,
                                 stdout=subprocess.DEVNULL)
        ref = Link(Tcp(int(port)))
        try:
            print("  the same on niceemu --link:")
            ref.control(HOLD | RAM)
            exp = write_regs(ref, prog, at)
        finally:
            ref.close()
    finally:
        emu.terminate()
        emu.wait()
    drain.wait()
    diff = [f"{i}: {g!r} / {e!r}" for i, (g, e) in enumerate(zip(got, exp))
            if g != e]
    check("write: all of it as on niceemu --link",
          not diff and len(got) == len(exp), "; ".join(diff) +
          f" ({len(got)} and {len(exp)} results)")


# The floating-point unit of nice_cpu's DEVICES.md section 11
FPU_X_LO = 0xFFFFFF88
FPU_X_HI = 0xFFFFFF89
FPU_X_S = 0xFFFFFF8A
FPU_X_W = 0xFFFFFF8B
FPU_CMD = 0xFFFFFF8C
FPU_STATUS = 0xFFFFFF8D
FPU_REL = 0xFFFFFF8E
# Its commands CLEAR 1, which empties the stack and clears the flags,
# DIV, and SQRT, and the status of an empty stack with no flag, whose
# class is that of the canonical NaN
FPU_CLEAR = 0x101
FPU_DIV = 0x13
FPU_SQRT = 0x14
FPU_EMPTY = 0x00080000
# The word where sim/fpusum.nasm stores the status that it starts with
FPU_FIRST = 0x100


def double_bits(x: float) -> int:
    """The 64 bits of a binary64 value."""
    return int.from_bytes(struct.pack(">d", x), "big")


def fpu_status(depth: int, x: float, flags: int = 0) -> int:
    """FPU_STATUS for the depth, the flags, and a finite X (DEVICES.md
    §11.2): its class says whether X is negative, zero, whole, and fits a
    signed 32-bit integer once rounded toward zero."""
    status = depth | flags << 8
    if math.copysign(1.0, x) < 0:
        status |= 1 << 16
    if x == 0:
        status |= 1 << 17
    if x == math.floor(x):
        status |= 1 << 20
    if -2**31 <= math.trunc(x) < 2**31:
        status |= 1 << 21
    return status


def test_fpu(link: Link, prog: str, at: dict[str, int]) -> None:
    """The floating-point unit at 0xFFFFFF88-8F (doc/SYSTEM.md, I/O
    registers). With the core held, the link clears it, divides 1000 by
    7, and reads the quotient through each of its views, then takes the
    square root, and leaves two values and the four flags. A start resets
    the FPU, so sim/fpusum.nasm stores the status of an empty stack as it
    starts. It sums a series without end. The core is paused in it three
    times, and stepped to the top of its loop, across its accesses of
    the FPU: there the FPU holds the sum of the terms that R1 counts,
    and nothing else, with the bits that Python's binary64 arithmetic
    gives. Last, a hold while it runs keeps the FPU's values, and the
    link clears them. The expected values are Python's, not niceemu's."""
    link.control(HOLD | RAM)
    ok = wr(link, FPU_CMD, FPU_CLEAR)
    status = rd(link, FPU_STATUS)
    check("fpu: CLEAR 1 by the link empties it", ok and status == FPU_EMPTY,
          f"{status:08X}")
    check("fpu: W 1000, 7, and DIV by the link", wr(link, FPU_X_W, 1000) and
          wr(link, FPU_X_W, 7) and wr(link, FPU_CMD, FPU_DIV))
    quotient = 1000 / 7
    views = {
        FPU_X_LO: double_bits(quotient) & 0xFFFFFFFF,
        FPU_X_HI: double_bits(quotient) >> 32,
        FPU_X_S: int.from_bytes(struct.pack(">f", quotient), "big"),
        FPU_X_W: 142,
        FPU_CMD: 0,
        FPU_STATUS: fpu_status(1, quotient),
        FPU_REL: 2,                     # no Y: unordered
        0xFFFFFF8F: 0,
    }
    for addr, want in views.items():
        got = rd(link, addr)
        check(f"fpu: readback {addr:08X}", got == want,
              f"got {got:08X}, want {want:08X}")
    root = math.sqrt(quotient)
    check("fpu: SQRT by the link", wr(link, FPU_CMD, FPU_SQRT))
    got = rd(link, FPU_X_LO) | rd(link, FPU_X_HI) << 32
    check("fpu: the square root", got == double_bits(root),
          f"got {got:016X}, want {double_bits(root):016X}")
    # 3 on top of the root, and the flags: for the start to reset
    check("fpu: W 3 and the four flags", wr(link, FPU_X_W, 3) and
          wr(link, FPU_STATUS, 0x0F00))
    got, rel = rd(link, FPU_STATUS), rd(link, FPU_REL)
    check("fpu: two values, the flags, and Y > X",
          got == fpu_status(2, 3.0, 0xF) and rel == 1,
          f"status {got:08X}, want {fpu_status(2, 3.0, 0xF):08X}, "
          f"FPU_REL {rel:08X}")

    load(link, prog)
    terms, total = 0, 0.0
    counts = []
    for i in range(3):
        if i:
            link.control(RAM)
            time.sleep(0.01)
        n = link.pauses
        link.control(PAUSE | RAM)
        require(f"fpu: pause {i + 1} sends p", wait_pause(link, n))
        steps = 0
        while rd(link, REGS + 15) != at["LOOP"] and steps < 12:
            if link.step(timeout=4 * QUIET) is not None:
                break
            steps += 1
        pc, count = rd(link, REGS + 15), rd(link, REGS + 1)
        got = rd(link, FPU_X_LO) | rd(link, FPU_X_HI) << 32
        status = rd(link, FPU_STATUS)
        if i == 0:
            first = rd(link, FPU_FIRST)
            check("fpu: a start resets the FPU", first == FPU_EMPTY,
                  f"{first:08X}")
        if count < terms:
            terms, total = 0, 0.0
        while terms < count:
            terms += 1
            total += (math.sqrt(terms) * terms - 1.0) / terms
        counts.append(count)
        check(f"fpu: the sum of {count} terms, after {steps} steps",
              pc == at["LOOP"] and got == double_bits(total) and
              status == fpu_status(1, total),
              f"R15 {pc:08X}, X {got:016X}, want {double_bits(total):016X}, "
              f"status {status:08X}, want {fpu_status(1, total):08X}")
    check("fpu: the sum goes on after each pause",
          counts[0] < counts[1] < counts[2], str(counts))
    link.control(RAM)
    time.sleep(0.01)
    link.control(HOLD | RAM)
    status = rd(link, FPU_STATUS)
    check("fpu: a hold keeps the FPU's values",
          status & 0x1F in (1, 2, 3) and status & 0xF00 == 0,
          f"{status:08X}")
    ok = wr(link, FPU_CMD, FPU_CLEAR)
    status = rd(link, FPU_STATUS)
    check("fpu: CLEAR 1 by the link after the hold",
          ok and status == FPU_EMPTY, f"{status:08X}")


# The sound of nice_cpu's DEVICES.md section 12: the synthesizer's two
# words and the sample player's three, the status of an empty
# synthesizer, and that of an empty player of 4096 samples, its underrun
# flag, and its reset, bit 31 of a write of the status
OPM_WRITE = 0xFFFFFF08
OPM_STATUS = 0xFFFFFF09
PCM_DATA = 0xFFFFFF0A
PCM_RATE = 0xFFFFFF0B
PCM_STATUS = 0xFFFFFF0C
OPM_EMPTY = 0x21510000
PCM_EMPTY = 0x10000000
PCM_UNDERRUN = 0x8000
SND_RESET = 0x80000000


def test_sound(link: Link, board: str) -> None:
    """The sound at 0xFFFFFF08-0F (doc/SYSTEM.md, The sound), with the
    core held, as it runs while it is held. The synthesizer's status
    reads 0x2151 and an empty FIFO, and a write, a key off of channel 0,
    which is silent, has left the FIFO a sample later. The MEGA65 has the
    sample player: its rate takes 1000 for 1 and 48000 for more, its FIFO
    keeps the samples written while it is stopped, an empty FIFO at a
    rate sets the underrun flag, a write of the status clears it, and a
    write with bit 31 empties the FIFO and stops the player. The
    Nexys4DDR has none, and its words read 0 there. Last, both are reset,
    so the sound is silent. What the board plays is not checked here."""
    link.control(HOLD | RAM)
    ok = wr(link, OPM_STATUS, SND_RESET) and wr(link, PCM_STATUS, SND_RESET)
    status = rd(link, OPM_STATUS)
    check("sound: the synthesizer's status, 0x2151 and empty",
          ok and status == OPM_EMPTY, f"{status:08X}")
    ok = wr(link, OPM_WRITE, 0x0800)
    time.sleep(0.01)
    status = rd(link, OPM_STATUS)
    check("sound: a sample takes the write from the FIFO",
          ok and status == OPM_EMPTY, f"{status:08X}")
    if board == "nexys4ddr":
        ok = wr(link, PCM_RATE, 8000) and wr(link, PCM_DATA, 0x12345678)
        got = [rd(link, a) for a in (PCM_DATA, PCM_RATE, PCM_STATUS)]
        check("sound: no sample player, its words read 0",
              ok and got == [0, 0, 0], " ".join(f"{g:08X}" for g in got))
        return
    status = rd(link, PCM_STATUS)
    rate = rd(link, PCM_RATE)
    check("sound: the player empty and stopped",
          status == PCM_EMPTY and rate == 0, f"{status:08X} {rate}")
    ok = wr(link, PCM_RATE, 1)
    low = rd(link, PCM_RATE)
    ok = wr(link, PCM_RATE, 50000) and ok
    high = rd(link, PCM_RATE)
    check("sound: the rate from 1000 to 48000 Hz",
          ok and (low, high) == (1000, 48000), f"{low} {high}")
    time.sleep(0.01)
    ok = wr(link, PCM_RATE, 0)
    status = rd(link, PCM_STATUS)
    check("sound: an empty FIFO underruns",
          ok and status == PCM_EMPTY | PCM_UNDERRUN, f"{status:08X}")
    ok = wr(link, PCM_STATUS, 0)
    for word in (0x7FFF8000, 0x00010001, 0xFFFFFFFF):
        ok = wr(link, PCM_DATA, word) and ok
    status = rd(link, PCM_STATUS)
    check("sound: a stopped player keeps 3 samples, the flag cleared",
          ok and status == PCM_EMPTY | 3, f"{status:08X}")
    ok = wr(link, PCM_STATUS, SND_RESET)
    status = rd(link, PCM_STATUS)
    check("sound: bit 31 of the status resets the player",
          ok and status == PCM_EMPTY and rd(link, PCM_RATE) == 0,
          f"{status:08X}")


# The frame counter of nice_cpu's DEVICES.md section 1.11
FRAME_COUNT = 0xFFFFFF10


def test_counters_stop(link: Link) -> None:
    """After a halt the cycle counter does not change, and the frame
    counter counts with the display, about 60 a second, and drops a
    write. 0xFFFFFF11, which the timer had before nice_cpu V3.0, is
    memory, as in niceemu: a word written there reads back."""
    first = rd(link, 0xFFFFFF40)
    t0 = time.monotonic()
    f0 = rd(link, FRAME_COUNT)
    time.sleep(1.0)
    f1 = rd(link, FRAME_COUNT)
    secs = time.monotonic() - t0
    check("cycle counter stops at a halt", rd(link, 0xFFFFFF40) == first,
          f"{first:08X}")
    rate = ((f1 - f0) & 0xFFFFFFFF) / secs
    check("the frame counter counts about 60 a second while halted",
          50 <= rate <= 70, f"{rate:.1f} a second")
    ok = wr(link, FRAME_COUNT, (f1 + 0x12345678) & 0xFFFFFFFF)
    got = rd(link, FRAME_COUNT)
    check("the frame counter drops a write",
          ok and (got - f1) & 0xFFFFFFFF < 1000, f"{got:08X}")
    ok = wr(link, 0xFFFFFF11, 0x12345678)
    got = rd(link, 0xFFFFFF11)
    check("0xFFFFFF11 is memory", ok and got == 0x12345678, f"{got:08X}")


# The block for input of nice_cpu's DEVICES.md section 14: the keys held
# down, 32 to a word, and their signature, "KEYS"
KEYS = 0xFFFC0000
KEYS_SIG = 0xFFFC0008
KEYS_SIGNATURE = 0x4B455953
JOYS = 0xFFFC0010
JOYS_SIG = 0xFFFC0012
JOYS_SIGNATURE = 0x4A4F5953
# MOVE @0x100, @0xFFFC0002; MOVE @0xFFFC0002, 0; MOVE @0x101, @0xFFFC0002;
# HALT, with the keys' third word
KEYS_PROGRAM = list(enumerate([
    0x001C3800, 0x100, KEYS + 2, 0x001C1800, KEYS + 2, 0,
    0x001C3800, 0x101, KEYS + 2, 0x0C000000]))


def test_keys(link: Link) -> None:
    """The keys held down read 0, as no one types at the board during the
    test, and the signature reads "KEYS". The words after it read 0, and
    drop a write, as the signature does. The link's writes to the keys
    hold them, each word its own, and a hold, a start, and a clear keep
    them; a program reads them, and its write is dropped (issue #216). At
    the end none is held, also when the test stops on an exception in
    between, as only a reset would release them then."""
    words = [rd(link, KEYS + n) for n in range(8)]
    check("no key held at 0xFFFC0000-07", words == [0] * 8,
          " ".join(f"{w:08X}" for w in words))
    sig = rd(link, KEYS_SIG)
    check("the keys' signature at 0xFFFC0008 is KEYS",
          sig == KEYS_SIGNATURE, f"{sig:08X}")
    rest = [rd(link, KEYS + n) for n in (0x09, 0x13, 0xFF)]
    check("the reserved words of the block for input read 0",
          rest == [0] * 3, " ".join(f"{w:08X}" for w in rest))
    ok = wr(link, KEYS + 9, 0xFFFFFFFF) and wr(link, KEYS_SIG, 0x12345678)
    got = (rd(link, KEYS + 9), rd(link, KEYS_SIG))
    check("the block for input drops a write to the signature and after it",
          ok and got == (0, KEYS_SIGNATURE), f"{got[0]:08X} {got[1]:08X}")
    held = [0x80000001 + (n << 8) for n in range(8)]
    try:
        link.write(KEYS, held)
        words = link.read(KEYS, 8)
        check("the link's writes hold keys", words == held,
              " ".join(f"{w:08X}" for w in words))
        load_words(link, KEYS_PROGRAM)      # which clears the memory
        kept = link.read(KEYS, 8)
        link.control(RAM)
        reason = wait_halt(link)
        got = (rd(link, 0x100), rd(link, 0x101))
        check("a program reads the link's keys, and its write is dropped; "
              "a clear and a start keep them",
              reason == 1 and got == (held[2], held[2]) and kept == held,
              f"{got[0]:08X} {got[1]:08X}")
    finally:
        link.control(HOLD | RAM)
        link.write(KEYS, [0] * 8)
    words = link.read(KEYS, 8)
    check("the link releases its keys", words == [0] * 8,
          " ".join(f"{w:08X}" for w in words))


# MOVE @0x100, @0xFFFC0010; MOVE @0xFFFC0010, 0; MOVE @0x101, @0xFFFC0010;
# HALT
JOYS_PROGRAM = list(enumerate([
    0x001C3800, 0x100, JOYS, 0x001C1800, JOYS, 0,
    0x001C3800, 0x101, JOYS, 0x0C000000]))


def test_joysticks(link: Link) -> None:
    """The joysticks read 0, as no one holds a switch during the test, and
    their signature reads "JOYS". On the R6, port B's lines float
    while its buffer is off, and may read as held. The link's writes hold switches, bits
    4..0 alone, each joystick its own, which a hold, a start, and a clear
    keep; a program reads them, and its write is dropped (issue #277). At
    the end none is held."""
    words = link.read(JOYS, 2)
    check("no switch of the joysticks held at 0xFFFC0010-11",
          words == [0] * 2, " ".join(f"{w:08X}" for w in words))
    wr(link, JOYS_SIG, 0x12345678)
    sig = rd(link, JOYS_SIG)
    check("the joysticks' signature at 0xFFFC0012 is JOYS, and keeps it",
          sig == JOYS_SIGNATURE, f"{sig:08X}")
    try:
        link.write(JOYS, [0xFFFFFFF1, 0x0000000A])
        words = link.read(JOYS, 2)
        check("the link's writes hold switches, bits 4..0 alone",
              words == [0x11, 0x0A], " ".join(f"{w:08X}" for w in words))
        load_words(link, JOYS_PROGRAM)      # which clears the memory
        link.control(RAM)
        reason = wait_halt(link)
        got = (rd(link, 0x100), rd(link, 0x101))
        check("a program reads the link's switches, and its write is "
              "dropped; a clear and a start keep them",
              reason == 1 and got == (0x11, 0x11),
              f"{got[0]:08X} {got[1]:08X}")
    finally:
        link.control(HOLD | RAM)
        link.write(JOYS, [0] * 2)
    words = link.read(JOYS, 2)
    check("the link releases its switches", words == [0] * 2,
          " ".join(f"{w:08X}" for w in words))


# The clock of the time of day of nice_cpu's DEVICES.md section 10
CLOCK_USEC = 0xFFFFFF46
CLOCK_SEC_LO = 0xFFFFFF47
CLOCK_SEC_HI = 0xFFFFFF48
CLOCK_STATUS = 0xFFFFFF49

# The I2C master of doc/SYSTEM.md: its command, its status, and its data
I2C_CMD = 0xFFFFFF97
I2C_STATUS = 0xFFFFFF98
I2C_DATA = 0xFFFFFF99


def read_clock(link: Link) -> float:
    """The clock's time in seconds: the read of CLOCK_USEC takes the
    snapshot of the seconds that the next two reads return."""
    usec = rd(link, CLOCK_USEC)
    sec = rd(link, CLOCK_SEC_LO) | rd(link, CLOCK_SEC_HI) << 32
    return sec + usec / 1e6


def i2c(link: Link, cmd: int) -> int:
    """A transaction of the I2C master with the command cmd: its status
    when it is done, or with busy set after I2C_WAIT seconds."""
    deadline = time.time() + I2C_WAIT
    while rd(link, I2C_STATUS) & 2 and time.time() < deadline:
        pass
    wr(link, I2C_CMD, cmd)
    while True:
        status = rd(link, I2C_STATUS)
        if not status & 2 or time.time() > deadline:
            return status


def i2c_bytes(link: Link, n: int) -> list[int]:
    """The first n bytes of the I2C master's data."""
    words = [rd(link, I2C_DATA + i) for i in range((n + 3) // 4)]
    return [words[i // 4] >> i % 4 * 8 & 0xFF for i in range(n)]


def i2c_read(chip: int, reg: int, n: int) -> int:
    """The command of a read of n bytes from register reg of chip."""
    return n << 16 | reg << 8 | 0x80 | chip


RANDOM = 0xFFFFFF52
NOISE = 0xFFFFFF53


def test_random(link: Link) -> None:
    """The word of random numbers of DEVICES.md section 15 (issue #211)."""
    words = [rd(link, RANDOM) for _ in range(64)]
    check("RANDOM reads 64 words, none 0 and no two alike",
          0 not in words and len(set(words)) == len(words),
          f"{words[0]:08X} {words[1]:08X}")
    ones = [sum(w >> b & 1 for w in words) for b in range(32)]
    check("each bit of RANDOM reads 0 and 1", 0 < min(ones) and max(ones) < len(words),
          f"1 in {min(ones)} to {max(ones)} of {len(words)} words")
    wr(link, RANDOM, 0x12345678)
    check("RANDOM ignores a write", rd(link, RANDOM) not in (0, 0x12345678))
    # The raw samples of the XADC, the source of noise (issue #230): a
    # count of its conversions in bits 31..16, and the conversion in bits
    # 15..0, whose top 12 bits are the ADC's. A read over the link takes
    # far longer than a conversion, so each read finds a new one. The
    # count wraps several times in 64 reads over the UART, so two reads
    # apart may find the same count: only the reads side by side differ.
    samples = [rd(link, NOISE) for _ in range(64)]
    same = sum(a >> 16 == b >> 16 for a, b in zip(samples, samples[1:]))
    check("NOISE: the XADC converts, a new count at each read",
          same == 0, f"{same} of {len(samples) - 1} reads found the last count")
    low = {w >> 4 & 0xF for w in samples}
    temp = (samples[-1] >> 4 & 0xFFF) * 503.975 / 4096 - 273.15
    check("NOISE: the low 4 bits of the ADC's conversions change",
          len(low) > 1, f"{len(low)} values of 16, {samples[-1]:08X}, {temp:.1f} C")
    wr(link, NOISE, 0x12345678)
    check("NOISE ignores a write", rd(link, NOISE) & 0xFFFF0000 != 0x12340000)
    check("the word after it reads 0", rd(link, NOISE + 1) == 0)


def test_i2c(link: Link, board: str, booted: bool) -> None:
    """The I2C master (#105), as the docstring says. booted is True when
    the core booted from the ROM after the FPGA was programmed, whose
    start sets the clock from the real-time clock."""
    # NACK may be left from the ROM's start, which looked for a real-time
    # clock where none is, as on the Nexys4DDR.
    status = rd(link, I2C_STATUS)
    check("I2C master present, idle", status & 3 == 1, f"{status:08X}")
    status = i2c(link, i2c_read(0x22, 0, 1))
    check("I2C: NACK from 0x22, where no chip is", status == 5,
          f"{status:08X}")
    set_ = rd(link, CLOCK_STATUS)
    if board == "nexys4ddr":
        status = i2c(link, i2c_read(0x4B, 0x0B, 1))
        ident = i2c_bytes(link, 1)[0]
        check("I2C: the ADT7420's ID", status == 1 and ident == 0xCB,
              f"status {status:08X}, ID {ident:02X}")
        if booted:
            check("clock not set at the ROM's start, with no real-time "
                  "clock", set_ == 0, f"{set_:08X}")
        return
    # The R6's RV-3032-C7 has the hundredths, the seconds, and so on from
    # register 0, and its flags at 0x0D; the R3's ISL12020M the seconds
    # from register 0, its hours with bit 7 set in 24-hour mode, and its
    # flags at 7.
    status = i2c(link, i2c_read(0x51, 0, 14))
    if status == 1:
        b = i2c_bytes(link, 14)
        name, lost = "RV-3032-C7 at 0x51", b[13] & 3
        sec, mins, hour, date = b[1], b[2], b[3] & 0x3F, b[5:8]
        flags = b[13]
    else:
        status = i2c(link, i2c_read(0x6F, 0, 8))
        b = i2c_bytes(link, 8)
        name, lost = "ISL12020M at 0x6F", b[7] & 1
        sec, mins, hour, date = b[0], b[1], b[2] & 0x3F, b[3:6]
        flags = b[7]
    if not check("I2C: the real-time clock answers", status == 1,
                 f"{name}, status {status:08X}"):
        return
    print(f"  {name}: 20{date[2]:02X}-{date[1]:02X}-{date[0]:02X} "
          f"{hour:02X}:{mins:02X}:{sec:02X}, status register {flags:02X}"
          f"{', it lost its time' if lost else ''}", flush=True)
    rv = name.startswith("RV")
    if not booted:
        uncovered.append("the clock from the real-time clock at the ROM's "
                         "start, as the FPGA was not programmed, or has no "
                         "ROM")
    elif lost:
        check("clock not set at the ROM's start, as the real-time clock "
              "lost its time", set_ == 0, f"{set_:08X}")
        uncovered.append("the clock from the real-time clock at the ROM's "
                         "start, as it had lost its time; this run sets it, "
                         "so the next one covers it")
    else:
        check("clock set from the real-time clock at the ROM's start",
              set_ == 1, f"{set_:08X}")
        now = time.time()
        off = read_clock(link) - (now + time.localtime(now).tm_gmtoff)
        print(f"  the clock is {off:+.1f} s from the host's local time",
              flush=True)
        if abs(off) > 300:
            print("  WARNING: the real-time clock was more than five "
                  "minutes off; this run sets it", flush=True)
    rtc_set(link, rv)


def bcd(n: int) -> int:
    """n as two BCD digits."""
    return n // 10 << 4 | n % 10


def unbcd(b: int) -> int:
    """The number of two BCD digits."""
    return (b >> 4) * 10 + (b & 15)


def i2c_write(link: Link, chip: int, reg: int, data: list[int],
              at: float = 0.0) -> int:
    """A write of the bytes of data to register reg of chip, started at
    the host's time at, if it is still to come. Its status."""
    for i in range(0, len(data), 4):
        wr(link, I2C_DATA + i // 4,
           sum(b << 8 * j for j, b in enumerate(data[i:i + 4])))
    wait = at - time.time()
    if wait > 0:
        time.sleep(wait)
    return i2c(link, len(data) << 16 | reg << 8 | chip)


def rtc_set(link: Link, rv: bool) -> None:
    """Sets the MEGA65's real-time clock to the host's local time, at the
    start of a second, as BASIC's TIME writes it
    (monitor/monitor_clock.nasm),
    and checks it: the time read back, and the flags that say that it lost
    its time cleared."""
    at = int(time.time()) + 2
    t = time.localtime(at)
    hms = [bcd(t.tm_sec), bcd(t.tm_min), bcd(t.tm_hour)]
    dmy = [bcd(t.tm_mday), bcd(t.tm_mon), bcd(t.tm_year - 2000)]
    wday = (t.tm_wday + 1) % 7         # 0 for Sunday, as the MEGA65 core
    if rv:
        ok = (i2c_write(link, 0x51, 1, hms + [wday] + dmy, at) == 1 and
              i2c_write(link, 0x51, 0x0D, [0]) == 1)
        status = i2c(link, i2c_read(0x51, 0, 14))
        b = i2c_bytes(link, 14)
        lost = b[13] & 3
        got = [b[7], b[6], b[5], b[3], b[2], b[1]]
    else:
        ok = (i2c_write(link, 0x6F, 8, [0x41]) == 1 and
              i2c_write(link, 0x6F, 0, [hms[0], hms[1], hms[2] | 0x80] +
                        dmy + [wday], at) == 1 and
              i2c_write(link, 0x6F, 8, [0x01]) == 1)
        status = i2c(link, i2c_read(0x6F, 0, 8))
        b = i2c_bytes(link, 8)
        lost = b[7] & 1
        got = [b[5], b[4], b[3], b[2] & 0x3F, b[1], b[0]]
    now = time.time()
    try:
        y, mo, d, h, mi, sec = (unbcd(x) for x in got)
        rtc = calendar.timegm((2000 + y, mo, d, h, mi, sec))
        off = rtc - (now + time.localtime(now).tm_gmtoff)
    except (ValueError, OverflowError):
        off = float("inf")
    check("I2C: the real-time clock set to the host's local time",
          ok and status == 1 and abs(off) < 3 and not lost,
          f"{off:+.1f} s, flags {b[-1]:02X}")


def test_clock(link: Link) -> None:
    """The clock of the time of day: set to the host's local time, as the
    clock keeps local time (issue #109), it is set, and counts one second
    in a second of the host, also over a start, which keeps it. It is
    left at the host's local time, which BASIC's TIME shows."""
    now = time.time()
    now += time.localtime(now).tm_gmtoff
    sec = int(now)
    check("W CLOCK_SEC_LO", wr(link, CLOCK_SEC_LO, sec & 0xFFFFFFFF))
    check("W CLOCK_SEC_HI", wr(link, CLOCK_SEC_HI, sec >> 32))
    check("W CLOCK_USEC", wr(link, CLOCK_USEC, int((now - sec) * 1e6)))
    check("clock: set", rd(link, CLOCK_STATUS) == 1,
          f"{rd(link, CLOCK_STATUS):08X}")
    start, board = time.time(), read_clock(link)
    n = link.pauses
    link.control(HOLD | PAUSE | RAM)
    link.control(PAUSE | RAM)
    wait_pause(link, n)
    link.control(HOLD | RAM)
    time.sleep(1.0)
    host = time.time() - start
    ran = read_clock(link) - board
    check("clock: counts as the host's clock, over a start",
          abs(ran - host) < 0.1 and rd(link, CLOCK_STATUS) == 1,
          f"{ran:.3f} s in {host:.3f} s")


def test_screen_registers(link: Link) -> None:
    """Writes the screen's registers and reads them back. On the display the
    cursor shows at the bottom right, and the screen is scrolled one row."""
    for addr, value in [(0xFFFFFF80, 0x460), (0xFFFFFF81, 0x4F),
                        (0xFFFFFF82, 0x18), (0xFFFFFF85, 0x50)]:
        check(f"W {addr:08X}", wr(link, addr, value))
        got = rd(link, addr)
        check(f"readback {addr:08X}", got == value,
              f"got {got:08X}, want {value:08X}")
    got = rd(link, 0xFFFFFF83)
    check("FFFFFF83 is not a register", got == 0, f"{got:08X}")
    check("the display offset off again", wr(link, 0xFFFFFF85, 0))


# The mode word of nice_cpu's DEVICES.md section 1.10: 1 is the chunky
# mode, 2 the bitmap mode of section 1.12, and 3 the high-resolution mode
# of section 1.13, which the MEGA65 has and the Nexys4DDR, with 8192 words
# of the screen, has not; the palette of the last two in the block for
# video; and the last words of the high-resolution mode's picture, which
# follow the screen's 32768 and are its own only on the MEGA65
SCR_MODE = 0xFFFFFF87
VID_BLOCK = 0xFFFD0000
PALETTE = 0xFFFD2000
HIRES_WORDS = 0xFFFF8000
HIRES_COUNT = 0x2000
# The sprites of section 13: positions and control words, palettes, and
# bitmaps
SPR_POS = 0xFFFD0000
SPR_PAL = 0xFFFD1000
SPR_BITMAP = 0xFFFD4000
# The palettes of the rows of the high-resolution mode (section 1.13)
ROW_PALS = 0xFFFD3000
ROW_PALS_COUNT = 512


def test_screen_mode(link: Link, board: str) -> None:
    """The mode word keeps 1, 2, and 3 where the board has the chunky,
    the bitmap, and the high-resolution modes, and 0x100 to 0x103 where it
    has the sprites, each also with bit 9, the attributes of the text,
    which every board has, and with bit 10, the palettes of the rows,
    where the board has the high-resolution mode, and 0
    for any other value, and the clear makes it 0. On the MEGA65 the
    palette, the palettes of the rows, and the sprites' words keep the
    bits of DEVICES.md, the
    block's reserved words read 0, the last 8192 words of the
    high-resolution mode's picture keep all their bits and are not the
    RAM's, and the clear makes the block and those words 0. The
    display shows the screen's words as pixels for a moment."""
    for mode in (m | n for m in range(0, 0x800, 0x100) for n in range(4)
                 if m | n):
        want = mode if board == "mega65" or mode == 0x200 else 0
        check(f"W {SCR_MODE:08X} {mode:X}", wr(link, SCR_MODE, mode))
        got = rd(link, SCR_MODE)
        check(f"the mode word keeps {want:#x} for {mode:#x} on the {board}",
              got == want, f"{got:08X}")
    if board == "mega65":
        colors = [(0xA5000000 | i * 0x010203) & 0xFFFFFFFF for i in range(256)]
        check("W the palette", wr_words(link, PALETTE, colors))
        pal = link.read(PALETTE, 256)
        check("the palette keeps bits 23..0",
              pal == [c & 0xFFFFFF for c in colors],
              " ".join(f"{w:08X}" for w in pal[:4]))
        # The sprites' words (section 13.1): a position and a bitmap's
        # word keep 32 bits, a control word bits 31, 27..8, and 6..0, and a
        # color of a sprite's palette bits 23..0
        words = {SPR_POS: 0xFFF80064, SPR_POS + 0xFE: 0x12345678,
                 SPR_POS + 1: 0xFFFFFFFF, SPR_POS + 0xFF: 0x7FFFFF85,
                 SPR_PAL + 1: 0xAB123456, SPR_PAL + 0x7FF: 0xFFFFFFFF,
                 SPR_BITMAP: 0x89ABCDEF, SPR_BITMAP + 0x3FFF: 0xFEDCBA98}
        kept = {SPR_POS: 0xFFF80064, SPR_POS + 0xFE: 0x12345678,
                SPR_POS + 1: 0x8FFFFF7F, SPR_POS + 0xFF: 0x0FFFFF05,
                SPR_PAL + 1: 0x00123456, SPR_PAL + 0x7FF: 0x00FFFFFF,
                SPR_BITMAP: 0x89ABCDEF, SPR_BITMAP + 0x3FFF: 0xFEDCBA98}
        ok = all(wr(link, a, w) for a, w in words.items())
        got_spr = {a: rd(link, a) for a in kept}
        check("the sprites' words keep the bits of DEVICES.md",
              ok and got_spr == kept,
              " ".join(f"{got_spr[a]:08X}" for a in kept))
        rows = [(0x9E3779B7 * y) & 0xFFFFFFFF for y in range(ROW_PALS_COUNT)]
        ok = wr_words(link, ROW_PALS, rows)
        got_rows = link.read(ROW_PALS, ROW_PALS_COUNT)
        check("the palettes of the rows keep bits 3..0",
              ok and got_rows == [w & 15 for w in rows],
              " ".join(f"{w:08X}" for w in got_rows[:4]))
        reserved = (VID_BLOCK + 0x100, VID_BLOCK + 0xFFF, VID_BLOCK + 0x1800,
                    PALETTE + 0x100, ROW_PALS + ROW_PALS_COUNT,
                    VID_BLOCK + 0x3FFF)
        ok = all(wr(link, a, 0x12345678) for a in reserved)
        other = [rd(link, a) for a in reserved]
        check("the block for video's reserved words read 0",
              ok and not any(other), " ".join(f"{w:08X}" for w in other))
        # The RAM's words that these addresses would alias without the mode
        alias = 0x18000
        ok = wr_words(link, alias, [0x5A5A5A5A] * 2)
        hires = [(0x9E3779B9 * (i + 1)) & 0xFFFFFFFF for i in range(HIRES_COUNT)]
        ok = wr_words(link, HIRES_WORDS, hires) and ok
        check("the high-resolution mode's last words keep their bits",
              ok and link.read(HIRES_WORDS, HIRES_COUNT) == hires)
        ram = link.read(alias, 2)
        check("the high-resolution mode's last words are not the RAM's",
              ram == [0x5A5A5A5A] * 2, " ".join(f"{w:08X}" for w in ram))
    check(f"W {SCR_MODE:08X} 1 again", wr(link, SCR_MODE, 1))
    link.control(HOLD | 4 | RAM)
    got = rd(link, SCR_MODE)
    check("the clear makes the mode word 0", got == 0, f"{got:08X}")
    if board == "mega65":
        pal = link.read(PALETTE, 256)
        check("the clear makes the palette 0", not any(pal),
              " ".join(f"{w:08X}" for w in pal[:4]))
        check("the clear makes the palettes of the rows 0",
              not any(link.read(ROW_PALS, ROW_PALS_COUNT)))
        spr = [rd(link, a) for a in kept]
        check("the clear makes the sprites' words 0", not any(spr),
              " ".join(f"{w:08X}" for w in spr))
        check("the clear makes the high-resolution mode's last words 0",
              not any(link.read(HIRES_WORDS, HIRES_COUNT)))
    check(f"W {SCR_MODE:08X} 4", wr(link, SCR_MODE, 4))
    got = rd(link, SCR_MODE)
    check("the mode word keeps 0 for a mode that is missing", got == 0,
          f"{got:08X}")


# The screen and its registers: the cursor's state, whose bit 10 turns
# the display offset on, and the offset
SCREEN = 0xFFFF0000
SCR_STATE = 0xFFFFFF80
SCR_OFFS = 0xFFFFFF85


def test_screen_offset(link: Link, board: str) -> None:
    """screenshot.py draws the screen from the display offset (issue
    #201). The offset is set near the end of the screen's memory, so
    that the picture wraps there, in the text and, where the board has
    it, in the chunky mode. The picture must be the one of the same
    words at the offset 0, and the offset must be kept. board is
    "mega65", "nexys4ddr", or "emu" for niceemu --link, whose screen's
    words are plain memory, as on the MEGA65. The display shows the
    words for a moment."""
    size = 8192 if board == "nexys4ddr" else 32768
    keep = {a: rd(link, a) for a in (SCR_STATE, SCR_OFFS, FONT_BASE,
                                     SCR_MODE)}
    for mode, n in ((0, 80 * 32), (1, 160 * 128)):
        if mode and board == "nexys4ddr":
            continue
        name = "the chunky mode" if mode else "the text"
        # Words that do not repeat, and an offset that is not a row's
        offs = size - 2 * 80 - 7
        seed, words = 1, []
        for _ in range(n):
            seed = (seed * 1103515245 + 12345) & 0xFFFFFFFF
            words.append(seed)
        ok = (wr(link, SCR_MODE, mode) and wr(link, FONT_BASE, 0)
              and wr_words(link, SCREEN + offs, words[:size - offs])
              and wr_words(link, SCREEN, words[size - offs:])
              and wr(link, SCR_OFFS, offs) and wr(link, SCR_STATE, 0x400))
        check(f"W {name} from the offset {offs:#x}", ok)
        try:
            mem = screen.read_link(link)[0]
            shown = screenshot.picture(mem, None)
        except LinkError as e:
            check(f"screenshot.py reads {name} from the offset", False,
                  str(e))
            continue
        got = rd(link, SCR_OFFS)
        check("screenshot.py keeps the offset", got == offs,
              f"{got:08X}, want {offs:08X}")
        # The same words at 0, with the offset off but not 0
        ok = (wr_words(link, SCREEN, words) and wr(link, SCR_STATE, 0))
        try:
            mem = screen.read_link(link)[0]
            plain = screenshot.picture(mem, None)
        except LinkError as e:
            check(f"screenshot.py reads {name} at 0", False, str(e))
            continue
        check(f"screenshot.py draws {name} from the offset, wrapped",
              ok and shown == plain,
              "" if ok else "the words at 0 not written")
    for addr, value in keep.items():
        wr(link, addr, value)


# The fonts of nice_cpu's DEVICES.md section 1.8
FONT_RAM  = 0xFFFE0000
FONT_ROM  = 0xFFFE2000
FONT_BASE = 0xFFFFFF86


def spleen(code: int) -> list[int]:
    """The 32 rows of the glyph of code in src/video/font_pkg.vhd, which
    lists the rows that are not 0."""
    rows = {int(m.group(1)): int(m.group(2), 2) for m in re.finditer(
        r'(\d+) => "([01]{16})"', open(f"{REPO}/src/video/font_pkg.vhd").read())}
    return [rows.get(32 * code + r, 0) for r in range(32)]


def test_fonts(link: Link) -> None:
    """The character ROM, the font RAM, and the font base. The display
    shows the glyph of 0x80 in the font RAM until the clear at the end."""
    a = spleen(0x41)
    rows = link.read(FONT_ROM + 32 * 0x41, 32)
    check("the character ROM holds Spleen's A", rows == a,
          " ".join(f"{w:04X}" for w in rows))
    # Row 0 of 0x80, the upper half block, which tells a program that the
    # ROM has the blocks and arrows of nice_cpu's DEVICES.md 1.8
    got = rd(link, FONT_ROM + 32 * 0x80)
    check("the character ROM has the blocks", got == 0xFFFF, f"{got:08X}")
    row9 = FONT_ROM + 32 * 0x41 + 9
    check("W to the character ROM", wr(link, row9, 0))
    got = rd(link, row9)
    check("the character ROM drops a write", got == a[9], f"{got:08X}")
    # 0xFFFE1000, the glyph of 0x80, aliases the RAM word 0x1000 on both
    # boards
    alias = 0x5AA5C33C
    check("W of the RAM that the font RAM aliases", wr(link, 0x1000, alias))
    glyph = [0xA5000000 | r * 0x0421 for r in range(32)]
    check("W of a glyph to the font RAM", wr_words(link, FONT_RAM + 32 * 0x80, glyph))
    rows = link.read(FONT_RAM + 32 * 0x80, 32)
    check("the font RAM keeps bits 15..0", rows == [w & 0xFFFF for w in glyph],
          " ".join(f"{w:08X}" for w in rows))
    got = rd(link, 0x1000)
    check("the font RAM leaves the RAM it aliases", got == alias,
          f"{got:08X}")
    check("W of the font base", wr(link, FONT_BASE, FONT_RAM))
    got = rd(link, FONT_BASE)
    check("the font base is kept", got == FONT_RAM, f"{got:08X}")
    link.control(HOLD | 4 | RAM)
    rows = link.read(FONT_RAM + 32 * 0x80, 32)
    check("the clear zeros the font RAM", rows == [0] * 32,
          " ".join(f"{w:04X}" for w in rows))
    got = rd(link, FONT_BASE)
    check("the clear zeros the font base", got == 0, f"{got:08X}")
    got = rd(link, row9)
    check("the clear keeps the character ROM", got == a[9], f"{got:08X}")


def test_board_devices(link: Link, board: str) -> None:
    """On the Nexys4DDR, writes the LEDs, the RGB LEDs, and the display's
    segments at FFFFFF90-94 and reads them back. The LEDs, the RGB LEDs, and
    the display show the patterns until the check clears them. The buttons and switches at FFFFFF95-96 take no write and read
    nothing above their bits, whatever their state. On the MEGA65 the block
    reads 0 and takes no write."""
    if board == "mega65":
        for addr in (0xFFFFFF90, 0xFFFFFF93, 0xFFFFFF95, 0xFFFFFF96):
            check(f"W {addr:08X} is dropped",
                  wr(link, addr, 0xFFFFFFFF) and rd(link, addr) == 0)
        return
    for addr, value in [(0xFFFFFF90, 0x0000A5C3), (0xFFFFFF91, 0x00000121),
                        (0xFFFFFF92, 0x00000102), (0xFFFFFF93, 0x4F5B063F),
                        (0xFFFFFF94, 0x077D6D66)]:
        check(f"W {addr:08X}", wr(link, addr, value))
        got = rd(link, addr)
        check(f"readback {addr:08X}", got == value,
              f"got {got:08X}, want {value:08X}")
    check("W FFFFFF91 drops the bits above the levels",
          wr(link, 0xFFFFFF91, 0xFFFFF121) and rd(link, 0xFFFFFF91) == 0x121)
    buttons = rd(link, 0xFFFFFF95)
    switches = rd(link, 0xFFFFFF96)
    check("buttons read in bits 4..0", buttons < 0x20, f"{buttons:08X}")
    check("switches read in bits 15..0", switches < 0x10000, f"{switches:08X}")
    check("W FFFFFF95 and FFFFFF96 are dropped",
          wr(link, 0xFFFFFF95, 0xFFFFFFFF) and
          wr(link, 0xFFFFFF96, 0xFFFFFFFF) and
          rd(link, 0xFFFFFF95) == buttons and
          rd(link, 0xFFFFFF96) == switches)
    # Leave the devices dark
    for addr in range(0xFFFFFF90, 0xFFFFFF95):
        check(f"W {addr:08X} clears", wr(link, addr, 0) and rd(link, addr) == 0)


def sd_said(got: tuple[int, int] | None) -> str:
    """What sd_command returned, for a check's detail."""
    return "busy too long" if got is None else \
        f"status {got[0]:08X}, error {got[1]}"


def sd_sector(link: Link) -> bytes:
    """The 512 bytes of the buffer, read a chunk at a time."""
    return to_bytes(read_buffer(link))


def sd_read(link: Link, name: str, lba: int) -> bytes | None:
    """Reads a sector into the buffer, and its bytes, or None when the
    Read fails."""
    link.write(SD_LBA, [lba])
    got = sd_command(link, 1, 1.0)
    if not check(f"{name}: Read of sector {lba:#x}",
                 got is not None and got[1] == 0,
                 sd_said(got)):
        return None
    return sd_sector(link)


def fs_kind(sector: bytes) -> str | None:
    """The file system whose boot sector a sector is, or None: FAT, for
    FAT12, FAT16, or FAT32, with a jump, 512 bytes in a sector, the
    type's name where the boot sector of its kind has it, and 55 AA; or
    exFAT or NTFS, by the name after the jump."""
    if sector[510:] != b"\x55\xaa" or sector[0] not in (0xEB, 0xE9):
        return None
    if (sector[11:13] == b"\x00\x02"
            and (sector[54:59] == b"FAT12" or sector[54:59] == b"FAT16"
                 or sector[82:87] == b"FAT32")):
        return "FAT"
    if sector[3:11] == b"EXFAT   ":
        return "exFAT"
    if sector[3:11] == b"NTFS    ":
        return "NTFS"
    return None


def test_sd_fat(link: Link, name: str, first: bytes) -> None:
    """Checks the file system of a card from its sector 0, first, which
    is either a FAT boot sector itself or an MBR whose first partition
    starts with one. A sector 0 without 55 AA is a card that is not
    formatted, and exFAT, NTFS, and a GPT are a file system or a
    partition table the check does not know, as an SDXC card comes with
    exFAT: all are not covered, not failures."""
    if first[510:] != b"\x55\xaa":
        uncovered.append(f"{name}'s file system, as sector 0 has no 55 AA")
        return
    kind = fs_kind(first)
    if kind == "FAT":
        check(f"{name}: sector 0 is a FAT boot sector", True)
        return
    if kind is not None:
        uncovered.append(f"{name}'s file system, as it is {kind}")
        return
    ptype = first[450]
    start = int.from_bytes(first[454:458], "little")
    if ptype == 0xEE:
        uncovered.append(f"{name}'s file system, as its partitions are a GPT")
        return
    if not check(f"{name}: sector 0 is an MBR, partition 1 at {start:#x}",
                 ptype != 0 and start > 0, f"type {ptype:#04x}"):
        return
    boot = sd_read(link, name, start)
    if boot is None:
        return
    kind = fs_kind(boot)
    if kind not in (None, "FAT"):
        uncovered.append(f"{name}'s file system, as partition 1 is {kind}")
        return
    check(f"{name}: sector {start:#x} is a FAT boot sector", kind == "FAT",
          repr(boot[3:11]))


class Unread(Exception):
    """A sector that sd_read could not read, which it has reported."""


class Folder(NamedTuple):
    """What the host reads of a card's folder FOLDER: the rows of BASIC's
    DIR, the names of its files that TAB completes, those without a ?, as
    DIR shows them, and those of its directories, which TAB completes
    too, and for its first folder inside it, if any, its name and the
    rows of DIR "NAME" (issue #168)."""
    rows: list[str]
    names: list[str]
    dirs: list[str]
    sub: tuple[str, list[str]] | None = None


def inner_folder(vol: Volume, listed: list[Entry],
                 name: str) -> tuple[str, list[str]] | None:
    """The first folder inside FOLDER that DIR "NAME" can list, by a name
    with no ?, and not an IP address, which DIR takes as a TFTP server's,
    and the rows of DIR "NAME", which the host walks to as the monitor's
    path does; the smallest file in it that is not empty, or else an
    empty one, is read, as a check of a path to a file, unless it has
    more than PATH_FILE_MAX bytes, which take too long over the link.
    None when the card has no such folder, which is not covered."""
    for e in listed:
        if (e.is_dir and "?" not in e.name and
                not re.match(r"\s*\d+\.\d+\.\d+\.\d+(:|\s*$)", e.name)):
            break
    else:
        uncovered.append(f"{name}: a path to a folder inside {FOLDER}, as "
                         "the card has none")
        return None
    clus, _ = vol.walk(e.name, folder=True)
    inner = vol.listing(clus)
    files = [f for f in inner if not f.is_dir]
    if files:
        f = min(files, key=lambda f: (f.size == 0, f.size))
        path = f"{e.name}/{f.short}"
        if f.size > PATH_FILE_MAX:
            uncovered.append(f"{name}: a read of a file through its path, "
                             f"as the smallest in {FOLDER}/{e.name} has "
                             f"{f.size} bytes")
        else:
            data = vol.contents(vol.find_path(path))
            check(f"{name}: {FOLDER}/{path} reads through its path, "
                  f"{f.size} bytes", len(data) == f.size)
    return e.name, vol.rows(inner, e.name)


def fat32_dir(link: Link, name: str) -> Folder | None:
    """The rows of BASIC's DIR for the card in the selected slot,
    from its folder FOLDER, as lib/sdcard.py reads FAT32 over the link,
    or the monitor's error when the root has no such folder, and the
    names of its files. None when a
    sector cannot be read, and when the card has no FAT32 file system that
    the monitor mounts, which is not covered. It is the host's own reading
    of FAT32, to which the monitor's must come out the same. On a card
    with the folder, sdcard.py's mkdir must find it there already, and
    return before any write, which a write function that only counts
    shows (issue #147); a card without it is not covered, as mkdir
    would write to it."""
    def read(lba: int) -> bytes:
        sector = sd_read(link, name, lba)
        if sector is None:
            raise Unread
        return sector
    try:
        vol = Volume(read, FOLDER)
        listed = vol.listing()
    except Unread:
        return None
    except FileError as e:
        if e.code == E_NOFOLDER:
            uncovered.append(f"{name}: nicemon.py sd mkdir, as the card "
                             f"has no folder {FOLDER}, and it would write "
                             "one")
            return Folder([str(e)], [], [])
        uncovered.append(f"{name}'s files, as BASIC's DIR gives {e}")
        return None
    writes: list[int] = []
    try:
        made = Volume(read, FOLDER, lambda lba, data: writes.append(lba),
                      need=False).mkdir()
        check(f"{name}: nicemon.py sd mkdir finds the folder {FOLDER} there "
              "already, and writes nothing",
              not made and not writes,
              f"made {made}, sectors written {writes}")
    except Unread:
        pass
    except (FileError, FolderError) as e:
        check(f"{name}: nicemon.py sd mkdir finds the folder {FOLDER} there "
              "already", False, str(e))
    files = [e.name for e in listed if not e.is_dir and "?" not in e.name]
    dirs = [e.name for e in listed if e.is_dir and "?" not in e.name]
    try:
        sub = inner_folder(vol, listed, name)
    except Unread:
        sub = None
    except FileError as e:
        check(f"{name}: a folder inside {FOLDER} reads", False, str(e))
        sub = None
    return Folder(vol.rows(listed), files, dirs, sub)


def boot_load() -> tuple[str, int] | None:
    """The name and the slot of the BASIC*.ROM that the monitor loaded at
    the configuration, from its line, NAME from card SLOT, with ", older
    than the core's V" after it when the file's version is below the
    bitstream's BASIC, or None."""
    m = re.search(rb"([^\r\n]+) from card (\d)(?:, older than [^\r\n]*)?\r\n",
                  boot_text[0] if boot_text else b"")
    if m is None:
        return None
    return m.group(1).decode("latin-1"), int(m.group(2))


def card_file(link: Link, name: str, file: str) -> bytes | None:
    """The bytes of file in the folder FOLDER of the card in the selected
    slot, as lib/sdcard.py reads them over the link, or None."""
    def read(lba: int) -> bytes:
        sector = sd_read(link, name, lba)
        if sector is None:
            raise Unread
        return sector
    try:
        vol = Volume(read, FOLDER)
        return vol.contents(vol.find(file))
    except (Unread, FileError) as e:
        check(f"{name}: {file}, which the monitor loaded, reads", False,
              str(e))
        return None


def test_sd(link: Link, board: str) -> dict[int, Folder]:
    """The SD card controller at FFFFFFA0-AF, with the core held, as the
    header says. It only reads the cards. The rows of BASIC's DIR and the
    names of the files for each slot whose card has a FAT32 file system,
    as test_fat_dir checks them."""
    fat: dict[int, Folder] = {}
    slots = SD_SLOT_COUNT[board]
    n = rd(link, SD_SLOTS)
    check("SD_SLOTS", n == slots, f"got {n}, want {slots}")
    check("SD_BUFFER reads FFFB0000 and takes no write",
          wr(link, SD_BUFFER, 0xFFFFFFFF) and rd(link, SD_BUFFER) == SD_BLOCK)
    check("SD_CHUNK takes bits 3..0",
          wr(link, SD_CHUNK, 0x12) and rd(link, SD_CHUNK) == 2)
    # Every word of the buffer, eight at a time
    for c in range(16):
        link.write(SD_CHUNK, [c])
        link.write(SD_BUF, [0x5D000000 + (c << 8) + k for k in range(8)])
    bad = []
    for c in range(16):
        link.write(SD_CHUNK, [c])
        bad += [8 * c + k for k, w in enumerate(link.read(SD_BUF, 8))
                if w != 0x5D000000 + (c << 8) + k]
    check("the SD buffer's 128 words", not bad,
          f"wrong: {bad}" if bad else "")
    # The same words as a block (issue #215)
    link.write(SD_CHUNK, [5])
    words = [0x5D000000 + (n // 8 << 8) + n % 8 for n in range(128)]
    same = link.read(SD_BLOCK, 128) == words
    link.write(SD_BLOCK, [w ^ 0xFFFFFFFF for w in words])
    check("the SD buffer as a block at FFFB0000 is the chunks' words, read "
          "and written, and leaves SD_CHUNK alone",
          same and rd(link, SD_CHUNK) == 5
          and read_chunks(link) == [w ^ 0xFFFFFFFF for w in words])
    check("the block's reserved words read 0 and take no write",
          wr(link, SD_BLOCK + 0x80, 1) and wr(link, SD_BLOCK + 0xFF, 1)
          and not any(link.read(SD_BLOCK + 0x80, 128)))
    # A slot the board does not have
    link.write(SD_SELECT, [5])
    csr = rd(link, SD_CSR)
    got = sd_command(link, 0, 1.0)
    check("SD slot 5: no card, and Init fails with error 1",
          csr & 4 == 0 and got is not None and got[1] == 1,
          f"present {csr >> 2 & 1}, {sd_said(got)}")
    for slot in range(slots):
        name = f"SD slot {slot}"
        link.write(SD_SELECT, [slot])
        csr = rd(link, SD_CSR)
        if csr & 4 == 0:
            got = sd_command(link, 0, 1.0)
            check(f"{name}: no card, Init fails with error 1",
                  got is not None and got[1] == 1, sd_said(got))
            uncovered.append(f"{name}, as it has no card")
            continue
        t0 = time.monotonic()
        got = sd_command(link, 0, 3.0)
        ms = (time.monotonic() - t0) * 1000
        if not check(f"{name}: Init", got is not None and got[1] == 0,
                     f"{sd_said(got)}, {ms:.0f} ms") \
                or got is None:
            continue
        csr = got[0]
        kind = (csr >> 8) & 3
        last = rd(link, SD_LAST)
        check(f"{name}: ready, type {kind}, last sector {last:#x} "
              f"({(last + 1) / 2048 / 1024:.2f} GiB)",
              csr & 0x18 == 0x08 and kind in (1, 2) and last > 0,
              f"status {csr:08X}")
        first = sd_read(link, name, 0)
        if first is not None:
            check(f"{name}: sector 0 reads the same again",
                  sd_read(link, name, 0) == first)
            test_sd_fat(link, name, first)
            folder = fat32_dir(link, name)
            if folder is not None:
                fat[slot] = folder
                loaded = boot_load()
                if loaded is not None and loaded[1] == slot:
                    data = card_file(link, name, loaded[0])
                    if data is not None:
                        boot_file[loaded[0]] = data
        sd_read(link, name, last)
        link.write(SD_LBA, [last + 1])
        got = sd_command(link, 1, 1.0)
        check(f"{name}: Read of sector {last + 1:#x} is out of range",
              got is not None and got[1] == 7, sd_said(got))
        if csr & 0x20:
            # The controller refuses it before anything reaches the card.
            link.write(SD_LBA, [last])
            got = sd_command(link, 2, 1.0)
            check(f"{name}: write-protected, Write fails with error 6",
                  got is not None and got[1] == 6, sd_said(got))
    link.write(SD_SELECT, [0])
    return fat


def test_fetch_statistics(link: Link) -> None:
    """Checks the control word of the fetch statistics at FFFFFF60, and
    that FFFFFF54, a word the performance counters leave at 0, and
    FFFFFF65, one the fetch statistics leave at 0, read 0."""
    check("FS_CTRL runs", rd(link, 0xFFFFFF60) == 1)
    check("FS_CTRL stops", wr(link, 0xFFFFFF60, 0) and rd(link, 0xFFFFFF60) == 0)
    check("FS_CTRL clears and runs", wr(link, 0xFFFFFF60, 3) and
          rd(link, 0xFFFFFF60) == 1)
    check("FFFFFF54 reads 0", rd(link, 0xFFFFFF54) == 0)
    check("FFFFFF65 reads 0", rd(link, 0xFFFFFF65) == 0)


def counter(link: Link, lo: int) -> int:
    """A 64-bit performance counter: the read of its low word takes the
    snapshot that its high word returns."""
    low = rd(link, lo)
    high = rd(link, lo + 1)
    return high << 32 | low


def tab_pick(names: list[str],
             others: list[str]) -> tuple[str, str] | None:
    """A name of names for TAB to complete and the start to type, the
    shortest that no other name shares, of names or of others, in either
    case, and shorter than the name, so that TAB has something to add;
    or None. TAB matches the files and the directories of a folder alike
    (issue #168), so each kind is the others of the other. The line must
    hold LOAD, the name in quotes, and a blank."""
    best: tuple[str, str] | None = None
    folded = [n.casefold() for n in names + others]
    for name in names:
        if len(name) > 60:
            continue
        for k in range(1, len(name)):
            start = name[:k].casefold()
            if sum(f.startswith(start) for f in folded) == 1:
                if best is None or k < len(best[1]):
                    best = (name, name[:k])
                break
    return best


def edited(text: bytes) -> str:
    """The line that the console's echo leaves, with each BS taking back
    the character before it."""
    line: list[str] = []
    for c in text.decode("latin-1"):
        if c == "\b":
            if line:
                line.pop()
        elif " " <= c < "\x7f":
            line.append(c)
    return "".join(line)


def console_until(link: Link, until: Callable[[bytes], bool],
                  timeout: float) -> bytes:
    """The console's bytes until until is true of them, or the timeout."""
    text = b""
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        link.poll(0.1)
        text += link.take_console()
        if until(text):
            break
    return text


def test_tab(link: Link, slot: int, names: list[str],
             dirs: list[str]) -> None:
    """TAB on BASIC's line (issue #137) completes a name of the card that
    DIR SLOT has just mounted: after LOAD, a quote, and a start that no
    other name has, of a file or of a directory, the monitor types the
    rest of a file's name, the closing quote, and a blank, and the rest
    of a directory's and a / (issue #168). Ctrl-C ends the line, so that
    nothing loads. It only reads the card. A folder with no file, or
    with directories and none, of a start of its own is not covered."""
    for kind, mine, others, end in (("file", names, dirs, '" '),
                                    ("directory", dirs, names, "/")):
        pick = tab_pick(mine, others)
        if pick is None:
            if mine or kind == "file":
                uncovered.append(f"SD slot {slot}: TAB of a {kind}, as no "
                                 f"{kind} of {FOLDER} has a start of its own")
            continue
        name, start = pick
        typed = f'LOAD "{start}'
        want = f'LOAD "{name}{end}'
        link.send_console(typed.encode() + b"\t")
        text = console_until(link, lambda t: edited(t).endswith(want), 10.0)
        got = edited(text.rpartition(b"\n")[2])
        check(f"SD slot {slot}: TAB completes {typed} to {want}",
              got == want, f"got {got!r}")
        link.send_console(b"\x03")
        console(link, 1.0)


def basic_rows(link: Link, line: str) -> list[str]:
    """The rows that BASIC prints for line, typed into it, after the
    echo of the line, whose CR BASIC ends with an LF, up to READY."""
    cmd = line.encode("latin-1") + b"\r"
    link.send_console(cmd)
    text = console_until(link, lambda t: READY in t.partition(cmd)[2], 30.0)
    said = text.partition(cmd)[2].decode("latin-1").removeprefix("\n")
    return said.partition("READY.\r\n")[0].split("\r\n")[:-1]


def test_fat_dir(link: Link, fat: dict[int, Folder]) -> None:
    """The monitor in the board's ROM, started, lists the folder
    FOLDER of each card in fat with DIR SLOT as the host listed it, or
    says that the card has none, and TAB then completes a name of it,
    then halts with HALT."""
    if not fat:
        return
    boot(link)
    console(link)                      # the banner
    for slot, folder in fat.items():
        # DIR's header names the slot, which the host's rows do not
        want = folder.rows[:1] if len(folder.rows) == 1 else (
            [f"{folder.rows[0]} in slot {slot}"] + folder.rows[1:])
        cmd = f"DIR {slot}\r".encode()
        link.send_console(cmd)
        text = console_until(link, lambda t: READY in t.partition(cmd)[2], 30.0)
        # The rows after the echo of the statement, whose CR BASIC ends
        # with an LF, up to READY.
        said = text.partition(cmd)[2].decode("latin-1").removeprefix("\n")
        rows = said.partition("READY.\r\n")[0].split("\r\n")[:-1]
        bad = [i for i, (a, b) in enumerate(zip(rows, want)) if a != b]
        what = (f"lists the {len(want) - 2} entries of {FOLDER}"
                if len(want) > 1 else f"finds no folder {FOLDER}")
        check(f"SD slot {slot}: BASIC's DIR {what} as the host reads the card",
              rows == want,
              f"{len(rows)} rows, want {len(want)}"
              + (f"; first difference {rows[bad[0]]!r}, want "
                 f"{want[bad[0]]!r}" if bad else ""))
        if len(want) > 1:
            test_tab(link, slot, folder.names, folder.dirs)
        if folder.sub is not None:
            # DIR "NAME" of the slot that DIR SLOT mounted (issue #168)
            sub, srows = folder.sub
            want = [f"{srows[0]} in slot {slot}"] + srows[1:]
            cmd = f'DIR "{sub}"\r'.encode("latin-1")
            link.send_console(cmd)
            text = console_until(link, lambda t: READY in t.partition(cmd)[2],
                                 30.0)
            said = text.partition(cmd)[2].decode("latin-1").removeprefix("\n")
            rows = said.partition("READY.\r\n")[0].split("\r\n")[:-1]
            check(f"SD slot {slot}: BASIC's DIR \"{sub}\" lists the folder "
                  "inside as the host walks to it", rows == want,
                  f"got {rows[:3]}, want {want[:3]}")
            # The same folder as the current folder (issue #217): CD
            # alone names it, as DIR's header does, and DIR with no path
            # lists it; then CD "/" goes back, and DIR lists FOLDER
            rows = basic_rows(link, f'CD "{sub}"') + basic_rows(link, "CD")
            check(f"SD slot {slot}: BASIC's CD \"{sub}\", and CD names the "
                  "current folder", rows == [f"{FOLDER}/{sub}"], f"got {rows}")
            rows = basic_rows(link, "DIR")
            check(f"SD slot {slot}: BASIC's DIR lists the current folder as "
                  f"DIR \"{sub}\" did", rows == want,
                  f"got {rows[:3]}, want {want[:3]}")
            rows = basic_rows(link, 'CD "/"') + basic_rows(link, "DIR")
            want = [f"{folder.rows[0]} in slot {slot}"] + folder.rows[1:]
            check(f"SD slot {slot}: BASIC's CD \"/\", and DIR lists {FOLDER} "
                  "again", rows == want, f"got {rows[:3]}, want {want[:3]}")
    link.send_console(b"HALT\r")
    console(link, 1.0)


def banner_basic(text: bytes) -> str | None:
    """BASIC's version in the last banner of the console's text,
    NiceMon V2.4, BASIC V2.4, or None."""
    found = re.findall(rb"NiceMon [^\r\n,]+, BASIC ([^\r\n]+)\r\n", text)
    return found[-1].decode("latin-1") if found else None


def image_of(data: bytes, tmp: str) -> dict[int, int] | None:
    """The words of a BASIC*.ROM file, checked, or None."""
    path = os.path.join(tmp, "card_basic.rom")
    with open(path, "wb") as f:
        f.write(data)
    try:
        image = basic_rom.read_image(path)
        basic_rom.check(image)
        return image
    except (basic_rom.ImageError, ValueError):
        return None


def boot_basic(link: Link, image: dict[int, int]) -> bytes:
    """Starts the core from the ROM, with image in BASIC's part, as
    load_basic() wrote it, and returns the console's bytes up to READY."""
    link.take_console()
    start(link, rom=True)
    return console_until(link, lambda t: READY in t, 20.0)


def test_basic(link: Link, fat: dict[int, Folder], programmed: bool,
               tmp: str, board: str) -> None:
    """BASIC's part of the ROM, 0x2800-0x7FFF (issue #153, doc/BASIC_ROM.md,
    "The tools"): it takes a link's write, and the monitor's part does not.
    The BASIC that the monitor started at the configuration is that of the
    card's BASIC*.ROM that its line names, word for word, with its version
    in the banner, or the bitstream's, when no card has one. Then a test
    image, that BASIC with the version text HWT and "keep", goes in with
    load.py's load_basic(), and the banner shows it; then the BASIC found
    goes back as it was, which the banner shows too. The Nexys4DDR's ROM
    takes no writes, as its block RAMs are too few, so there BASIC's part
    must drop a link's write, and the configuration must load no card's
    BASIC."""
    link.control(HOLD)
    if link.read_word(CONTROL) & RAM:
        uncovered.append("BASIC's part of the ROM, as the bitstream has none")
        return
    found = read_part(link)
    last = found[basic_rom.ADDRS.index(0x7FFF)]
    ok = wr(link, 0x7FFF, last ^ basic_rom.MASK) and rd(link, 0x7FFF) == last ^ basic_rom.MASK
    wr(link, 0x7FFF, last)
    if board == "nexys4ddr":
        check("the Nexys4DDR's ROM, read-only, drops a link's write in "
              "BASIC's part", not ok)
        if programmed:
            loaded = boot_load()
            check("the configuration loaded no card's BASIC, as the ROM "
                  "is read-only", loaded is None,
                  "" if loaded is None else f"{loaded[0]} from card {loaded[1]}")
        uncovered.append("the load of BASIC into the ROM, as the "
                         "Nexys4DDR's ROM is read-only")
        return
    if not check("BASIC's part of the ROM takes a link's write", ok,
                 "" if ok else "a bitstream older than V2.3.1"):
        return
    low = rd(link, basic_rom.BASE - 1)
    check("the monitor's part of the ROM drops a link's write",
          wr(link, basic_rom.BASE - 1, low ^ basic_rom.MASK) and rd(link, basic_rom.BASE - 1) == low)
    first = found[0]
    ok = (wr(link, basic_rom.BASE, first ^ basic_rom.MASK) and
          rd(link, basic_rom.BASE) == first ^ basic_rom.MASK)
    check("the first word of BASIC's part takes a link's write", ok,
          "" if ok else "a bitstream older than V3.2, with BASIC at 0x3000")
    wr(link, basic_rom.BASE, first)
    image = {a: w for a, w in zip(basic_rom.ADDRS, found) if w}
    if image.get(basic_rom.H_MAGIC) != basic_rom.MAGIC:
        check("the BASIC in the ROM has its header", False,
              f"{image.get(basic_rom.H_MAGIC, 0):08X} at {basic_rom.H_MAGIC:04X}")
        return
    text = basic_rom.text(image)
    # What the configuration started
    names = [f"{n} on card {slot}" for slot, folder in fat.items()
             for n in folder.names
             if re.fullmatch(r"basic.*\.rom", n, re.IGNORECASE)]
    loaded = boot_load()
    if not programmed:
        uncovered.append("the BASIC that the configuration loads, with "
                         "--no-program")
    elif loaded is not None:
        name, slot = loaded
        data = boot_file.get(name)
        card = image_of(data, tmp) if data is not None else None
        check(f"the configuration loaded {name} from card {slot}, word for "
              "word", card is not None and
              [card.get(a, 0) for a in basic_rom.ADDRS]
              == found, "" if card is not None else "the file is not valid")
        got = banner_basic(boot_text[0])
        check(f"the banner after it shows BASIC {text}", got == text,
              f"BASIC {got}")
    elif names:
        reasons = re.findall(rb"[^\r\n]+ on card \d: [^\r\n]+",
                             boot_text[0] if boot_text else b"")
        uncovered.append("the load of BASIC from a card, as no file of "
                         + ", ".join(names) + " passed: "
                         + "; ".join(r.decode("latin-1") for r in reasons))
    else:
        uncovered.append("the load of BASIC from a card, as no card has "
                         "BASIC*.ROM in its folder " + FOLDER)
    # A test image, then the BASIC found again
    test = dict(image)
    test[test[basic_rom.H_TEXT]] = 0x00545748   # HWT
    load_basic(link, test)
    said = boot_basic(link, test)
    check("load_basic(): the banner shows BASIC HWT, with \"keep\"",
          banner_basic(said) == "HWT" and b" from card " not in said,
          repr(said[-200:]))
    link.control(HOLD)
    load_basic(link, image, keep=False)
    said = boot_basic(link, image)
    check(f"BASIC {text}, which the ROM had, back", banner_basic(said) == text,
          repr(said[-200:]))


def test_primes(link: Link, primes: str, board: str) -> None:
    t0 = time.monotonic()
    n = load(link, primes)
    print(f"  loaded {n} words in {time.monotonic() - t0:.1f} s")
    prompt = console(link, 1.0)
    check("primes prompt", b"Count the primes up to" in prompt, repr(prompt))
    for limit, count in [(1000, 168), (10000, 1229), (20000, 2262)]:
        link.send_console(f"{limit}\r".encode())
        out = console(link, 3.0).decode(errors="replace")
        check(f"primes up to {limit}",
              f"Primes up to {limit}: {count}" in out, repr(out))
    link.send_console(b"0\r")
    console(link, 1.0)
    require("primes halt notice", wait_halt(link) == 1)
    c = ctl(link)
    check("primes halts on 0", c == "0000000A", c)
    # The core ran for seconds, so the counters are far from 0. Both stopped
    # at the halt, so the microseconds are the cycles over the clock in MHz.
    cycles = counter(link, 0xFFFFFF40)
    micros = counter(link, 0xFFFFFF44)
    mhz = CLOCK_HZ[board] // 1_000_000
    check(f"microsecond counter is the cycles over {mhz}",
          micros == cycles // mhz, f"{micros} of {cycles} cycles")


# The keys that test_monitor() types for the demo
DEMO_KEYS = b"Hello\tNICE\r\nabc\x7fd\x1b[Ae\n"


def demo_test() -> str:
    """The demo with the version of its tests, a program at PROGRAM, built
    if need be; its path."""
    subprocess.run(["make", "-s", "-C", f"{REPO}/demo",
                    "build/test/demo_test.bin"], check=True)
    return f"{REPO}/demo/build/test/demo_test.bin"


def rom_test() -> str:
    """The ROM of the tests, the monitor and BASIC, built if need be; its
    path, for niceemu, which has no ROM of its own."""
    subprocess.run(["make", "-s", "-C", REPO, "build/rom_test.bin"], check=True)
    return f"{REPO}/build/rom_test.bin"


def timed(lines: list[str]) -> list[str]:
    """A program of basic/bench/ with the cycle counter read in it: line 0
    keeps it in T9, and a line before the first END, or after the last
    line, prints the cycles since. The cycle counter goes on while BASIC
    waits for a key, so direct lines around RUN would count the line's
    trip over the UART too."""
    nums = [int(ln.split()[0]) for ln in lines]
    ends = [n for n, ln in zip(nums, lines) if ln.split()[1:] == ["END"]]
    last = ends[0] - 1 if ends else nums[-1] + 1
    return (["0 T9 = PEEK(0xFFFFFF40)"] + lines
            + [f"{last} PRINT PEEK(0xFFFFFF40) - T9"])


def rows_after(rows: list[str], cmd: str) -> list[str]:
    """The rows after the last row cmd, up to READY."""
    at = len(rows) - 1 - rows[::-1].index(cmd)
    return rows[at + 1:rows.index("READY.", at)]


def test_programs(link: Link, board: str,
                  rom: str | None) -> list[tuple[str, float]]:
    """BASIC's programs (#114) on the monitor in the board's ROM, rom
    its copy, started: each benchmark of basic/bench/, with the cycle counter read
    in it (timed()), is typed after a NEW, as its lines are, and LIST
    and RUN must print what niceemu prints, but for the cycles. Returns
    each one's name and seconds, less those of an empty program."""
    if not os.path.exists(NICEEMU):
        skipped.append("BASIC's programs against niceemu")
        return []
    if rom is None:
        return []
    boot(link)
    console_until(link, lambda t: READY in t, 10.0)
    paths = sorted(glob.glob(f"{REPO}/basic/bench/*.bas"))
    results = []
    base = 0
    for path in [""] + paths:
        name = os.path.splitext(os.path.basename(path))[0] or "empty"
        lines = []
        if path:
            with open(path) as f:
                lines = [ln.rstrip("\n") for ln in f if ln.strip()]
        keys = ["NEW"] + timed(lines or ["1 REM"]) + ["LIST", "RUN"]
        emu = subprocess.run(
            [NICEEMU, "-n", "100000000", "-i", "-", rom],
            input="\r".join(keys + ["HALT"]) + "\r", capture_output=True,
            text=True, check=False).stdout
        emu_rows = [r.rstrip("\r") for r in emu.split("\n")]
        link.take_console()
        link.send_console("\r".join(keys).encode() + b"\r")
        text = console_until(
            link, lambda t: b"RUN\r\n" in t
            and READY in t.rpartition(b"RUN\r\n")[2], 60.0)
        text = BG_DHCP.sub(b"", text)
        rows = text.decode("latin-1").replace("\r", "").split("\n")
        try:
            got_list, want_list = (rows_after(r, "LIST")
                                   for r in (rows, emu_rows))
            got_run, want_run = (rows_after(r, "RUN")
                                 for r in (rows, emu_rows))
        except ValueError:
            check(f"BASIC's {name}: LIST and RUN end with READY.", False,
                  repr(text[-200:]))
            continue
        cycles = int(got_run[-1]) if got_run and got_run[-1].isdigit() else -1
        same = got_list == want_list and got_run[:-1] == want_run[:-1]
        if not path:
            base = cycles
            check("BASIC's empty program: LIST and RUN as niceemu", same and
                  cycles >= 0, f"{got_list} {got_run}")
            continue
        secs = (cycles - base) / CLOCK_HZ[board]
        check(f"BASIC's {name}: typed, LIST and RUN as niceemu", same and
              cycles >= 0, f"{secs:.4f} s" if same else
              f"LIST {got_list} RUN {got_run}, want {want_list} {want_run}")
        results.append((name, secs))
    return results


# BASIC's word of the channels whose note has an end, V_SON of
# basic/basic_snd.nasm
BASIC_V_SON = 0xFFFFE912
SOUND_LINE = ('SOUND 0, 440, 0.2, 7: ENVELOPE 10, 31, 5, 3, 7: '
              'SOUND 1, 659.26, 0.2, 10: VOL 7: SLEEP 0.3: VOL 15: OPM 8, 0: '
              f'PRINT "SOUND"; PEEK({BASIC_V_SON:#X})')


# 3000 words of four silent 8-bit samples at 0x4B000, free below HIMEM on
# both boards, 12000 samples at 24000 Hz, more than the player's FIFO of
# 4096, and RSAMPLE and the underrun flag in the middle and at the end.
# The flag comes when the next sample is due, up to 42 us after RSAMPLE
# is 0, so the line waits for it.
SAMPLE_LINE = ('FOR I = 0 TO 2999: POKE 0x4B000 + I, 0x80808080: NEXT: '
               'SAMPLE 0x4B000, 3000, 24000, 2: SLEEP 0.25: '
               'PRINT "SAMPLE"; RSAMPLE > 0; " "; PEEK(0xFFFFFF0C) AND 0x8000: '
               'DO WHILE RSAMPLE: LOOP: SLEEP 0.001: '
               'PRINT "END "; PEEK(0xFFFFFF0C) AND 0x8000')


def test_basic_sound(link: Link, board: str) -> None:
    """BASIC's sound (#178), with BASIC at READY. after test_programs:
    SOUND_LINE prints SOUND0, with no error, as the tick in SLEEP ended
    the notes of 0.2 seconds in real time, the organ's and an
    instrument's of ENVELOPE. SAMPLE_LINE, on the MEGA65, prints that
    the samples still play after 0.25 seconds, with no underrun, as the
    tick fed the player in real time, and that it ran out at the end; on
    the Nexys4DDR, which has no sample player, it gives that error.
    What the board plays is not checked here."""
    said = basic_says(link, SOUND_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's sound: SOUND, ENVELOPE, VOL, OPM, and the notes' ends in SLEEP",
          rows[:1] == ["SOUND0"], repr(said))
    said = basic_says(link, SAMPLE_LINE, 10.0)
    rows = [r for r in said.split("\r\n") if r]
    if board == "mega65":
        check("BASIC's SAMPLE: the tick feeds the player, RSAMPLE, the underrun",
              rows[:2] == ["SAMPLE-1 0", "END 32768"], repr(said))
    else:
        check("BASIC's SAMPLE: No sample player on the Nexys4DDR",
              rows[:1] == ["No sample player"], repr(said))


# Sprite 5 moved, shown with bitmap 7, and all hidden again (#192)
SPRITE_LINE = ('MOVSPR 5, 100, 50: SPRITE 5, ON, 7: PRINT "SPRITE "; '
               'HEX$(PEEK(0xFFFD000B)); " "; HEX$(PEEK(0xFFFD000A)); " "; '
               'PEEK(0xFFFFFF87) AND 256: SPRITE OFF: PRINT "OFF "; '
               'HEX$(PEEK(0xFFFD000B)); " "; PEEK(0xFFFFFF87) AND 256')


# A full block and a blank written into bitmap 7 in the color 5: the first
# and the last row of the block, and the blank's first (#265)
SPRCHAR_LINE = ('SPRCHAR 7, 0, 0, CHR$(0x88) + " ", 5: PRINT "SPRCHAR "; '
                'HEX$(PEEK(0xFFFD4380)); " "; HEX$(PEEK(0xFFFD43BC)); " "; '
                'HEX$(PEEK(0xFFFD4381))')


def test_basic_sprites(link: Link, board: str) -> None:
    """BASIC's sprites (#192), with BASIC at READY.: on the MEGA65,
    SPRITE_LINE prints the control word and the position that MOVSPR
    and SPRITE wrote, with bit 8 of the mode word set, and then the
    sprite hidden and bit 8 clear after SPRITE OFF, and SPRCHAR_LINE
    the words of a bitmap that SPRCHAR wrote from the character ROM
    (#265); on the Nexys4DDR, which has no sprites, MOVSPR and SPRCHAR
    give the error No sprites."""
    said = basic_says(link, SPRITE_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    text = basic_says(link, SPRCHAR_LINE, 5.0)
    chars = [r for r in text.split("\r\n") if r]
    if board == "mega65":
        check("BASIC's MOVSPR, SPRITE, and SPRITE OFF write the sprites' words",
              rows[:2] == ["SPRITE 80000007 00320064 256", "OFF 00000007 0"],
              repr(said))
        check("BASIC's SPRCHAR writes a full block and a blank of the "
              "character ROM into a bitmap",
              chars[:1] == ["SPRCHAR 55555555 55555555 00000000"], repr(text))
    else:
        check("BASIC's sprites: No sprites on the Nexys4DDR",
              rows[:1] == ["No sprites"], repr(said))
        check("BASIC's SPRCHAR: No sprites on the Nexys4DDR",
              chars[:1] == ["No sprites"], repr(text))


# A pixel of each mode and a color of the palette, read back (#204)
GRAPHIC_LINE = ('GRAPHIC 1: DOT 3, 100, 0xF80: A = RDOT(3, 100): '
                'GRAPHIC 2, CLR: PALETTE 9, 1, 2, 3: DOT 5, 200, 9: '
                'PRINT "GRAPHIC "; A; " "; RDOT(5, 200); " "; '
                'HEX$(PEEK(0xFFFD2009)); " "; PEEK(0xFFFFFF87)')
# And of the high-resolution mode, on its last row, past the screen's
# 32768 words, with CLR's red (#255)
HIRES_LINE = ('GRAPHIC 3, CLR: DOT 638, 511, 9: PRINT "HIRES "; '
              'RDOT(638, 511); " "; HEX$(PEEK(0xFFFF9FFF)); " "; '
              'HEX$(PEEK(0xFFFD2002)); " "; PEEK(0xFFFFFF87)')


def test_basic_graphic(link: Link, board: str) -> None:
    """BASIC's GRAPHIC, DOT, RDOT, and PALETTE (#204), with BASIC at
    READY.: on the MEGA65, GRAPHIC_LINE prints the color of a pixel of
    the chunky mode, that of one of the bitmap mode, the palette's word
    that PALETTE wrote, and the mode word, 2, and HIRES_LINE
    the same of the high-resolution mode; on the Nexys4DDR, which has no
    pictures, GRAPHIC 1 and PALETTE give the error No graphics.
    Then the mode word reads 0 on both, as READY. shows the text."""
    if board == "mega65":
        said = basic_says(link, GRAPHIC_LINE, 5.0)
        rows = [r for r in said.split("\r\n") if r]
        check("BASIC's GRAPHIC, DOT, RDOT, and PALETTE draw and read back",
              rows[:1] == ["GRAPHIC 3968 9 00010203 2"], repr(said))
        said = basic_says(link, HIRES_LINE, 5.0)
        rows = [r for r in said.split("\r\n") if r]
        check("BASIC's GRAPHIC 3, DOT, and RDOT draw and read back",
              rows[:1] == ["HIRES 9 09000000 00FF0000 3"], repr(said))
    else:
        for cmd in ("GRAPHIC 1", "PALETTE 1, 2, 3, 4"):
            said = basic_says(link, cmd, 5.0)
            rows = [r for r in said.split("\r\n") if r]
            check(f"BASIC's {cmd.split()[0]}: No graphics on the Nexys4DDR",
                  rows[:1] == ["No graphics"], repr(said))
    said = basic_says(link, 'PRINT "MODE "; PEEK(0xFFFFFF87)', 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's READY. shows the text after a picture",
          rows[:1] == ["MODE 0"], repr(said))


# A glyph of the character ROM in the font RAM, two rows of a program's
# own, and the font base of each font (#270)
FONT_LINE = ('FONT CLR: CHARDEF 0xC0, 30, 0xFFFF, 0x8001: FONT ON: '
             'PRINT "FONT "; HEX$(PEEK(0xFFFFFF86)); " "; '
             'PEEK(0xFFFE0829) = PEEK(0xFFFE2829); " "; '
             'HEX$(PEEK(0xFFFE181E)); " "; HEX$(PEEK(0xFFFE181F)): '
             'FONT OFF: PRINT HEX$(PEEK(0xFFFFFF86))')


def test_basic_font(link: Link) -> None:
    """BASIC's FONT and CHARDEF (#270), with BASIC at READY.: FONT_LINE
    prints the font base after FONT ON, whether a row of A is the
    character ROM's after FONT CLR, the two rows that CHARDEF wrote,
    and the font base after FONT OFF."""
    said = basic_says(link, FONT_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's FONT and CHARDEF write the font RAM and the font base",
          rows[:2] == ["FONT FFFE0000 -1 0000FFFF 00008001", "00000000"],
          repr(said))


# Numbers at a half of their last decimal, and beside it: 0.05 is above
# the half of 0.1 in binary, the number below it is not, 0.5 is a half,
# which rounds to the even 0, and 5E-16 takes the largest scale, 10^16
STR_LINE = ('PRINT "STR "; STR$(0.05, 0, 1); " "; STR$(-0.005, 0, 2); " "; '
            'STR$(0.05 - 1E-17, 0, 1); " "; STR$(0.5, 0, 0); " "; '
            'STR$(0.04, 0, 1); " "; STR$(5E-16, 0, 15)')
STR_SAYS = "STR 0.1 -0.01 0.0 0 0.0 0.000000000000001"


def test_basic_str(link: Link) -> None:
    """BASIC's STR$(X, W, D) at a half of its last decimal, with BASIC at
    READY.: STR_LINE prints STR_SAYS, C's results. BASIC takes |X| times
    10^(D+1) with the FPU's XMUL, the product and its error, and rounds
    by the error's class where the product is 5, so the line tests the
    command and the class on the board's FPU, which no other check
    does."""
    said = basic_says(link, STR_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's STR$ rounds a half of its last decimal as C does, by "
          "the FPU's XMUL", rows[:1] == [STR_SAYS], repr(said))


# The station's addresses as text, and its registers, NET_IP, NET_MAC_HI,
# and NET_MAC_LO (#265)
ADDR_LINE = ('PRINT "ADDR "; IP$; " "; MAC$; " "; HEX$(PEEK(0xFFFFFFB0)); '
             'HEX$(PEEK(0xFFFFFFB1)); HEX$(PEEK(0xFFFFFFB2))')


def addr_texts(words: str) -> tuple[str, str]:
    """The IP address and the MAC address of the 24 hex digits of NET_IP,
    NET_MAC_HI, and NET_MAC_LO, as IP$ and MAC$ give them."""
    ip = ".".join(str(int(words[i:i + 2], 16)) for i in range(0, 8, 2))
    return ip, ":".join(words[i:i + 2] for i in range(12, 24, 2))


def test_basic_addr(link: Link) -> None:
    """BASIC's IP$ and MAC$ (#265), with BASIC at READY.: ADDR_LINE
    prints them, and the station's registers in hex, whose addresses
    they must be."""
    said = basic_says(link, ADDR_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    parts = rows[0].split(" ") if rows else []
    check("BASIC's IP$ and MAC$ are the addresses of the station's registers",
          len(parts) == 4 and parts[0] == "ADDR" and len(parts[3]) == 24
          and (parts[1], parts[2]) == addr_texts(parts[3]), repr(said))


# Two characters at column 70 of row 20, yellow on blue, read back (#196)
CHAR_LINE = ('CHAR 70, 20, "HW", 7, 6: PRINT "CHAR "; SCRCHR(70, 20); " "; '
             'SCRCHR(71, 20); " "; HEX$(SCRCOL(71, 20))')
# The same two a row up (#226), on one line, as the typed lines scroll the
# screen, and the functions of words (#224, #279)
SCROLL_LINE = ('CHAR 70, 20, "HW", 7, 6: SCROLL 70, 19, 71, 20: '
               'PRINT "SCROLL "; SCRCHR(70, 19); " "; SCRCHR(71, 20); " "; HEX$(SCRCOL(71, 19))')
WADD_LINE = ('PRINT "WADD "; WADD(0x7FFFFFFF, 1); " "; HEX$(ROR(0x12345678, 8)); " "; '
             'MULH(-65536, 131072); SAR(-16, 2)')


def test_basic_char(link: Link) -> None:
    """BASIC's CHAR, SCRCHR, and SCRCOL (#196), SCROLL (#226), and WADD and
    ROR (#224), and MULH and SAR (#279), with BASIC at READY.:
    CHAR_LINE prints the codes of H and W and the colors of yellow on
    blue, as the screen's words hold them."""
    said = basic_says(link, CHAR_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's CHAR writes the screen's words, which SCRCHR and SCRCOL read",
          rows[:1] == ["CHAR 72 87 0000FFF0"], repr(said))
    said = basic_says(link, SCROLL_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's SCROLL moves a rectangle of the screen up a row, with its colors",
          rows[:1] == ["SCROLL 72 32 0000FFF0"], repr(said))
    said = basic_says(link, WADD_LINE, 5.0)
    rows = [r for r in said.split("\r\n") if r]
    check("BASIC's WADD wraps, ROR rotates, and MULH and SAR keep the sign",
          rows[:1] == ["WADD -2147483648 78123456 -2-4"], repr(said))


# Lines typed with the cursor keys of a terminal (#187), the line that
# BASIC sends again after the moves, and what it prints: CRSR left stops
# at the line's start, and CRSR right at the end of its text
LEFT, RIGHT = b"\x1b[D", b"\x1b[C"
MOVE_LINES = [(b"34" + LEFT * 3 + b"PRINT \r", b"\rPRINT 34", "34"),
              (b"PRINT 5" + LEFT * 2 + RIGHT * 15 + b"6\r", b"\rPRINT 56", "56")]


def test_basic_move(link: Link) -> None:
    """BASIC's cursor keys as vim's (#187), with BASIC at READY.: each of
    MOVE_LINES typed over the UART, after which BASIC sends the line it
    takes again, after a CR, and prints its number."""
    for keys, line, want in MOVE_LINES:
        link.send_console(keys)
        got = console_until(link, lambda t: READY in t.partition(line)[2],
                            5.0)
        said = got.partition(line)[2].decode("latin-1")
        rows = [r for r in said.split("\r\n") if r]
        check(f"BASIC's cursor keys stop at the line's ends: {want}",
              rows[:1] == [want], repr(got[-80:]))


def test_basic_start(link: Link, board: str, wait: float = 10.0) -> None:
    """Where BASIC's program starts, with the board's own ROM shown and
    started: at PROGRAM, 0x40000, the RAM's first word, on both boards
    (#238), with HIMEM the RAM's top below the variables and the stack's
    room, and the TLS area on the MEGA65, BASIC_TOP words, when BASIC's
    header names a table with the TLS area, 1.12 or later. A line typed
    after a NEW has its number in the second word from there, which PEEK
    and the link read, and the link reads the same word through the RAM's next repeat. LOAD of a word at
    0x40000, a .bin program's place, keeps that word and ends with a NEW,
    so LIST shows nothing then. wait is the time for one answer of
    BASIC."""
    link.control(HOLD)
    if link.read_word(CONTROL) & RAM:
        uncovered.append("where BASIC's program starts, as the bitstream "
                         "has no ROM")
        return
    ram = RAM_WORDS[board]
    base = PROGRAM
    himem = PROGRAM + ram - BASIC_TOP[board]
    start(link, rom=True)
    console_until(link, lambda t: READY in t, 20.0 + wait)
    # A BASIC built for a table of fewer than 59 entries, such as a card's
    # BASIC-V4.0.ROM that the configuration loaded, has no TLS area, so
    # its HIMEM is that of a ROM without the TLS image (doc/TLS.md)
    link.control(PAUSE)
    entries = link.read_word(basic_rom.H_IFACE) & 0xFFFF
    link.control(0)
    if board == "mega65" and entries < TLS_ENTRIES:
        himem += TLS_WORDS
    said = basic_says(link, "PRINT HIMEM", wait)
    check(f"BASIC's HIMEM at the start is {himem:#X}",
          said.split()[:1] == [str(himem)], repr(said))
    link.send_console(b"4660 REM\r")
    console_until(link, lambda t: b"4660 REM\r\n" in t, wait)
    said = basic_says(link, f"PRINT PEEK({base + 1})", wait)
    check(f"BASIC's program starts at {base:08X}: PEEK reads its line's number",
          said.split()[:1] == ["4660"], repr(said))
    n = link.pauses
    link.control(PAUSE)                # and not RAM, which hides the ROM
    words = None
    if wait_pause(link, n):
        words = [rd(link, base + 1), rd(link, base + 1 + ram)]
        link.control(0)
    check("the link reads it there, and at the RAM's next repeat",
          words == [4660, 4660], repr(words))
    link.take_console()
    link.send_console(b"LOAD\r40000 9\r\r")
    text = console_until(link, lambda t: READY in t, 2 * wait)
    check("LOAD of a word at 0x40000 in BASIC",
          b"Words loaded: 1, 00040000 to 00040000" in text, repr(text))
    said = basic_says(link, "PRINT PEEK(0x40000)", wait)
    check("the word is at 0x40000", said.split()[:1] == ["9"], repr(said))
    said = basic_says(link, "LIST", wait)
    check("the LOAD ended with a NEW", "4660" not in said and
          "READY." in said, repr(said))


# A program whose handler counts the frames for 30 frames of FRAME, and
# then for a SLEEP of 0.5 seconds, each with its time in 10 ms (#193)
FRAME_PROGRAM = [
    "10 N = 0: ON FRAME GOSUB 100: F = FRAME: T = TI",
    "20 IF FRAME - F < 30 THEN 20",
    '30 ON FRAME OFF: PRINT "FRAME "; N; " "; INT((TI - T) / 1E4)',
    "40 N = 0: ON FRAME GOSUB 100: SLEEP 0.5: ON FRAME OFF",
    '50 PRINT "SLEEP "; N: END',
    "100 N = N + 1: RETURN",
]


def test_basic_frame(link: Link) -> None:
    """BASIC's ON FRAME GOSUB (#193), with BASIC at READY.: FRAME_PROGRAM
    typed after a NEW and run. Its handler is called 29 or 30 times while
    FRAME counts 30, which the display shows in some 0.5 seconds at its
    60 frames a second, and 29 to 31 times in a SLEEP of 0.5 seconds."""
    basic_says(link, "NEW", 5.0)
    for line in FRAME_PROGRAM:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    said = basic_says(link, "RUN", 10.0)
    basic_says(link, "NEW", 5.0)
    rows = [r.split() for r in said.split("\r\n") if r]
    try:
        n, ms10 = int(rows[0][1]), int(rows[0][2])
        sleep_n = int(rows[1][1])
        ok = (rows[0][0] == "FRAME" and rows[1][0] == "SLEEP" and
              29 <= n <= 30 and 45 <= ms10 <= 55 and 29 <= sleep_n <= 31)
    except (IndexError, ValueError):
        ok = False
    check("BASIC's ON FRAME GOSUB: the handler runs once a frame, and in SLEEP",
          ok, repr(said))


# A program that writes 500 bytes to a file of the card in slot 0,
# appends 30 with APPEND# and BPUT#, so that its last sector is read back
# and written again, and reads them back with GET# from byte 495, then
# deletes it (#186). Its TRAP prints a failure of the card.
APPEND_PROGRAM = [
    '10 TRAP 100: DOPEN#1, "HWAPP.TXT", W, 0',
    '20 FOR I = 1 TO 50: PRINT#1, "0123456789";: NEXT: DCLOSE',
    '30 APPEND#1, "HWAPP.TXT": L = LOF(1): FOR I = 1 TO 30: BPUT#1, 65 + I: NEXT: DCLOSE',
    '40 DOPEN#1, "HWAPP.TXT": SEEK#1, 495: A$ = ""',
    '50 GET#1, C$: A$ = A$ + C$: IF C$ <> "" THEN 50',
    '60 N = LOF(1): DCLOSE: DELETE "HWAPP.TXT"',
    '70 PRINT "APPEND "; L; " "; N; " "; A$: END',
    '100 PRINT "FAILED "; DS$: END',
]


def test_basic_append(link: Link, fat: dict[int, Folder]) -> None:
    """BASIC's APPEND#, BPUT#, and GET# on the card in slot 0 (#186), with
    BASIC at READY.: APPEND_PROGRAM typed after a NEW and run. The file
    has 500 bytes before the append and 530 after it, and its bytes from
    495 are 56789 and the 30 that BPUT# wrote. A card that takes no
    write, or has no folder, is not covered."""
    if 0 not in fat:
        uncovered.append("BASIC's APPEND#, as slot 0 has no card")
        return
    basic_says(link, "NEW", 5.0)
    for line in APPEND_PROGRAM:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    said = basic_says(link, "RUN", 20.0)
    basic_says(link, "NEW", 5.0)
    if "FAILED" in said:
        uncovered.append(f"BASIC's APPEND#, as the card failed: {said.strip()!r}")
        return
    # DELETE's line, Deleted HWAPP.TXT, comes before the program's
    want = "APPEND 500 530 56789" + "".join(chr(66 + i) for i in range(30))
    rows = [" ".join(r.split()) for r in said.split("\r\n")]
    check("BASIC's APPEND# writes at a file's end on the card, and GET# reads it",
          want in rows, repr(said))


LOOP_PROGRAM = [
    '10 TEMPO 32: PLAY "O4 Q C D E F", "H C R": A = RPLAY(1): B = RPLAY(2)',
    '20 T = TI: PLAY "V3 I C D E L": SLEEP 1: L = RPLAY(3) > 0',
    '30 PLAY "V3 Q G": DO WHILE RPLAY(3): LOOP: D = INT((TI - T) / 1E4): PLAY',
    '40 PRINT "PLAY "; A; " "; B; " "; L; " "; D',
]


def test_basic_loop(link: Link) -> None:
    """BASIC's loops of PLAY and RPLAY's count (#195), with BASIC at
    READY.: LOOP_PROGRAM typed after a NEW and run. RPLAY counts 4 notes
    on voice 1 and a note and a rest on voice 2, voice 3 still loops
    after a second, and the G after the loop ends the pass that sounds
    then, at 1.125 seconds, and itself at 1.275, 127 hundredths."""
    basic_says(link, "NEW", 5.0)
    for line in LOOP_PROGRAM:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    said = basic_says(link, "RUN", 10.0)
    basic_says(link, "NEW", 5.0)
    rows = [r.split() for r in said.split("\r\n") if r]
    try:
        row = rows[0]
        ok = (row[:4] == ["PLAY", "4", "2", "-1"] and
              125 <= int(row[4]) <= 130)
    except (IndexError, ValueError):
        ok = False
    check("BASIC's PLAY loops until new music, and RPLAY counts the notes",
          ok, repr(said))


# A compiled function over lines (#219): the sum of the iterations of 8
# points of the Mandelbrot set, as its lines and compiled, whether the
# code is at least 4 times as fast, and an error in it, at its line; FNS,
# the primes up to X with FOR, an array, and THEN N (#222), likewise, but
# at least 3 times, as it is 3.8 times on the R6; and FNL, a loop without
# end
COMPILE_PROGRAM = [
    '10 M = 60: DV = 0: TRAP 80: GOSUB 60: A = S: U = T',
    '15 DIM F(500): T = TI: G = FNS(500): V = TI - T',
    '20 COMPILE FNM, FNE, FNL, FNS: GOSUB 60',
    '30 PRINT "COMPILED "; A; " "; S; " "; U > 4 * T',
    '35 T = TI: H = FNS(500): PRINT "SIEVE "; G; " "; H; " "; V > 3 * (TI - T)',
    '40 PRINT FNE(1): END',
    '60 S = 0: T = TI: FOR I = 0 TO 7: S = S + FNM(I / 8 - 0.7, 0.4): NEXT: T = TI - T: RETURN',
    '80 PRINT ER; " "; EL: RESUME NEXT',
    '100 DEF FNM(A, B)',
    '110 X = 0: Y = 0: P = 0: Q = 0: N = 0',
    '120 DO WHILE N < M AND P + Q <= 4',
    '130 Y = 2 * X * Y + B: X = P - Q + A: P = X * X: Q = Y * Y: N += 1',
    '140 LOOP',
    '150 IF P + Q <= 4 THEN = M ELSE = N',
    '200 DEF FNE(X)',
    '210 X = X + 1',
    '220 = X / DV',
    '300 DEF FNL(X)',
    '310 DO: X = X + 1',
    '320 LOOP',
    '400 DEF FNS(X)',
    '410 FOR I = 2 TO X: F(I) = 1: NEXT I: P = 2: K = 0',
    '420 IF F(P) = 0 THEN 450',
    '430 K += 1',
    '440 FOR J = P TO X STEP P: F(J) = 0: NEXT J',
    '450 P += 1: IF P <= X THEN 420',
    '460 = K',
]


def test_basic_compile(link: Link, board: str) -> None:
    """BASIC's COMPILE (#219), with BASIC at READY.: COMPILE_PROGRAM typed
    after a NEW and run. The code gives what the lines give, in less than
    a fourth of their time for the sum, and a third for the 95 primes of
    the sieve, and an error in it has its line; and CTRL-C breaks the code
    of a loop without end. The Nexys4DDR has no compiler (#279), so there
    the lines run after the COMPILE too, with the same values, no faster."""
    fast, times = ("-1", "times as fast") if board == "mega65" else ("0", "times as fast on the MEGA65 alone")
    basic_says(link, "NEW", 5.0)
    for line in COMPILE_PROGRAM:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    said = basic_says(link, "RUN", 10.0)
    rows = [r.split() for r in said.split("\r\n") if r]
    ok = (len(rows) >= 3 and len(rows[0]) == 4 and rows[0][0] == "COMPILED" and
          rows[0][1] == rows[0][2] and rows[0][3] == fast and rows[2] == ["20", "220"])
    check("BASIC's COMPILE: a function's code gives what its lines give, 4 "
          f"{times}, and its error's line", ok, repr(said))
    check("BASIC's COMPILE: a sieve with FOR, an array, and THEN N gives 95 "
          f"primes both ways, 3 {times}",
          len(rows) >= 2 and rows[1] == ["SIEVE", "95", "95", fast], repr(said))
    link.take_console()
    link.send_console(b"PRINT FNL(1)\r")
    console_until(link, lambda t: b"FNL(1)\r\n" in t, 5.0)
    time.sleep(0.2)
    link.send_console(b"\x03")
    text = console_until(link, lambda t: READY in t, 5.0)
    check("CTRL-C breaks the compiled code of a loop without end",
          (b"Break in 310" in text or board != "mega65" and b"Break in 320" in text) and
          READY in text, repr(text))
    basic_says(link, "NEW", 5.0)


def comparisons(tmp: str) -> list[tuple[str, list[str], bool]]:
    """The programs that test_run compares, assembled into tmp, with their
    options and input files."""
    emu = assemble(f"{REPO}/sim/emu.nasm", tmp)
    hello = assemble(f"{REPO}/nice_cpu/doc/intro/examples/hello.nasm", tmp)
    reserved = assemble(f"{REPO}/nice_cpu/emulator/test/reserved.nasm", tmp)
    eof = assemble(f"{REPO}/sim/eof.nasm", tmp)
    trapsym = assemble(f"{REPO}/nice_cpu/emulator/test/trapsym.nasm", tmp)
    fpustack = assemble(f"{REPO}/nice_cpu/emulator/test/fpustack.nasm", tmp)
    fpudec = assemble(f"{REPO}/nice_cpu/emulator/test/fpudec.nasm", tmp)
    # Every byte value, six times over: 1536 bytes, far more than the
    # 16-byte FIFO of the testbench holds
    text = os.path.join(tmp, "input.bin")
    with open(text, "wb") as f:
        f.write(bytes(range(256)) * 6)
    # 100 lines for hello.nasm, which halts without reading them
    lines = os.path.join(tmp, "lines.txt")
    with open(lines, "w") as f:
        f.writelines(f"line {i}\n" for i in range(100))
    return [
        (hello, [], False),
        (hello, ["--input", lines], False),  # halts with unread input
        # Not 0xFFFFFF00-01, which the link reads as 0 (DEBUG.md §3)
        (emu, ["--dump", "0x110:2", "--dump", "0xFFFFFF03:2",
              "--screen"], False),
        (reserved, [], False),
        (eof, [], True),               # no input: it ends at once
        (eof, ["--input", text], True),
        (trapsym, ["--symbols",        # names the halt and the trap
                   f"{REPO}/nice_cpu/emulator/test/trapsym.sym"], False),
        # The FPU's stack and flags, with its registers as the link reads
        # them, and its decimal commands, which print numbers
        (fpustack, ["--dump", "0x200:18", "--dump", "0xFFFFFF88:8"],
         False),
        (fpudec, [], False),
    ]


def test_run(link_args: list[str],
             programs: list[tuple[str, list[str], bool]],
             via: str = "") -> None:
    """Runs each program with run.py and with niceemu, which must print the
    same and exit with the same status. link_args are run.py's options for
    the link. A program is (path, options, polls): when polls is true, the
    program waits for input in a loop, which takes more steps on the board,
    where a read returns 0 until a byte arrives, so the step counts are not
    compared. via, such as " over Ethernet", names the link in the checks.
    The port must be closed meanwhile."""
    if not os.path.exists(NICEEMU):
        print(f"  {NICEEMU} is missing; the comparison with the emulator "
              "is skipped")
        skipped.append("nicemon.py run as niceemu")
        return
    for path, options, polls in programs:
        name = " ".join([os.path.basename(path)] +
                        [os.path.basename(o) for o in options])
        emu = subprocess.run([NICEEMU] + options + [path],
                             stdin=subprocess.DEVNULL, capture_output=True)
        board = subprocess.run([*NICEMON, "run"] +
                               link_args + ["--timeout", f"{RUN_TIMEOUT:g}"] +
                               options + [path],
                               stdin=subprocess.DEVNULL, capture_output=True)
        if polls:
            for r in (emu, board):
                r.stdout = re.sub(rb"after \d+ steps", b"after N steps",
                                  r.stdout)
        board.stdout = BG_DHCP.sub(b"", board.stdout)
        same = (emu.stdout == board.stdout and
                emu.returncode == board.returncode)
        check(f"nicemon.py run {name} as niceemu{via}", same,
              "" if same else f"\n  niceemu (exit {emu.returncode}): "
              f"{emu.stdout!r}\n  nicemon.py run (exit {board.returncode}): "
              f"{board.stdout!r} {board.stderr!r}")


def test_monitor(link_args: list[str], tmp: str, rom: str | None,
                 via: str = "", long: bool = False, demo: bool = False,
                 emu_rom: bool = False) -> None:
    """Runs the monitor's test program, monitor/test/hello.nasm at 0x40000,
    with nicemon.py run --monitor under the monitor in the system's ROM,
    and with niceemu on rom, a copy of that ROM, and the program joined,
    with HALT in the input. The two must print the same and exit with
    the same status, but for the steps, as the monitor waits for input in
    a loop. Then BASIC's LOAD gets the lines of a .bin file pasted, with
    a word of 0 at 0x40000 loaded before, so that the SYS 0x40000 that
    run.py types finds no program, and SYS 0x40000 runs what LOAD wrote:
    a program that returns 0x2A, assembled here, or with long hello.bin
    itself, 600 lines at the full rate of the line. With long, it also
    runs DUMP 0x40000, 0x700 before the HALT, 448 rows, about 20 KB, which
    the board sends while run.py ends the input with a break: the host
    has to read on meanwhile (issue #67). The simulation of make cosim is
    too slow for it. With demo, the demo at 0x40000 runs too, with a few
    keys. rom is None for a bitstream without a ROM, which board_rom()
    has named after NOT COVERED. With emu_rom, run.py loads rom with
    --rom, for niceemu --link, which has no ROM. link_args are run.py's
    options for the link, and via names it in the checks, as for
    test_run. The port must be closed meanwhile."""
    if rom is None:
        return
    subprocess.run(["make", "-s", "-C", f"{REPO}/monitor", "build/hello.bin"], check=True)
    hello = f"{REPO}/monitor/build/hello.bin"

    def joined(prog: str) -> str:
        """The ROM and prog in one file, for niceemu."""
        path = os.path.join(tmp, "rom_" + os.path.basename(prog))
        with open(path, "w") as out:
            for part in (rom, prog):
                with open(part) as src:
                    out.write(src.read())
        return path

    run_py = [*NICEMON, "run"] + link_args + [
        "--timeout", f"{RUN_TIMEOUT:g}", "--monitor"] + (
            ["--rom", rom] if emu_rom else [])
    # The keys, the program run.py loads, and what niceemu runs
    inputs = [("", b"HALT\r", hello, joined(hello))]
    if long:
        inputs.append((" with DUMP 0x40000, 0x700", b"DUMP 0x40000, 0x700\rHALT\r",
                       hello, joined(hello)))
    # LOAD: the lines of a .bin file, each ended by LF, and an empty line, CR,
    # which ends the load. run.py loads a word of 0 at 0x40000, no program,
    # as niceemu has there with the monitor alone.
    none = os.path.join(tmp, "none.bin")
    with open(none, "w") as nf:
        nf.write(f"{PROGRAM:08x} 00000000\n")
    if long:
        paste = hello
    else:
        ret = os.path.join(tmp, "ret.nasm")
        with open(ret, "w") as rf:
            rf.write("; Returns the status 0x2A to the monitor\n"
                    "                .ORG    0x40000\n"
                    "                MOVE    R1, 0x2A\n"
                    "                RET\n")
        paste = assemble(ret, tmp)
    with open(paste, "rb") as pf:
        lines = pf.read()
    inputs.append((f" with LOAD, {os.path.basename(paste)} pasted, and SYS 0x40000",
                   b"LOAD\r" + lines + b"\rSYS 0x40000\rHALT\r", none, rom))
    if demo:
        inputs.append((" with keys", DEMO_KEYS, demo_test(), joined(demo_test())))
    if os.path.exists(NICEEMU):
        for name, keys, prog, emu_prog in inputs:
            board_in = os.path.join(tmp, "monitor_in.txt")
            with open(board_in, "wb") as f:
                f.write(keys)
            emu_in = os.path.join(tmp, "monitor_rin.txt")
            with open(emu_in, "wb") as f:
                f.write(b"SYS 0x40000\r" + keys)
            emu = subprocess.run([NICEEMU, "-i", emu_in, "-s", emu_prog],
                                 stdin=subprocess.DEVNULL, capture_output=True)
            board = subprocess.run(run_py + ["--input", board_in, "--screen", prog],
                                   stdin=subprocess.DEVNULL,
                                   capture_output=True)
            for r in (emu, board):
                r.stdout = re.sub(rb"after \d+ steps", b"after N steps",
                                  r.stdout)
            board.stdout = BG_DHCP.sub(b"", board.stdout)
            same = (emu.stdout == board.stdout and
                    emu.returncode == board.returncode)
            check(f"nicemon.py run --monitor "
                  f"{os.path.basename(prog)}{name} as niceemu{via}", same,
                  "" if same else
                  f"\n  niceemu (exit {emu.returncode}): "
                  f"{emu.stdout[-400:]!r}\n  nicemon.py run "
                  f"(exit {board.returncode}): "
                  f"{board.stdout[-400:]!r} {board.stderr!r}")
    else:
        skipped.append("nicemon.py run --monitor as niceemu")


# A BASIC program for test_bas(), with CR LF and LF, a TAB, lines of
# nothing and of blanks, which read_bas() passes over, and the letter ae
# in UTF-8, which read_bas() types as its byte of ISO 8859-1, 230, and
# what it prints, in part
BAS_PROGRAM = (b'10 A$ = "NICE"\r\n20\tFOR I = 1 TO 3\r\n\r\n   \r\n'
               b'30 PRINT A$; I * 7; ASC("\xc3\xa6")\n40 NEXT I\n50 HALT\n')
BAS_PRINTS = b"NICE21230"


def test_bas(link_args: list[str], tmp: str, rom: str | None,
             via: str = "", emu_rom: bool = False) -> None:
    """Runs a BASIC program's text with nicemon.py run --bas under the
    BASIC in the system's ROM, and with niceemu on rom, a copy of that
    ROM, with the program's lines and RUN as read_bas() types them in
    its input. The two
    must print the same and exit with the same status, but for the steps,
    as BASIC waits for input in a loop. nicemon.py load --bas must type it, and
    wait until BASIC has read it all, and refuse a line without its
    number, a character that ISO 8859-1 lacks, and a byte that is no
    character. read_bas() must give a text of UTF-8 and one of ISO
    8859-1 as the bytes of ISO 8859-1, and drop the blanks around a
    line's number, as BASIC's LOAD does. rom is None for a bitstream
    without a ROM,
    which board_rom() has named after NOT COVERED. With emu_rom, run.py
    and load.py load rom with --rom, for niceemu --link, which has no
    ROM. link_args are run.py's options for the link, and via names it
    in the checks, as for test_run. The port must be closed meanwhile."""
    if rom is None:
        return
    rom_args = ["--rom", rom] if emu_rom else []
    prog = os.path.join(tmp, "prog.bas")
    with open(prog, "wb") as f:
        f.write(BAS_PROGRAM)
    bad = os.path.join(tmp, "bad.bas")
    with open(bad, "wb") as f:
        f.write(b"10 PRINT 1\nPRINT 2\n")
    refused = subprocess.run([*NICEMON, "load"] + link_args + ["--bas", bad],
                             stdin=subprocess.DEVNULL, capture_output=True,
                             text=True)
    ok = (refused.returncode == 1 and
          "bad.bas:2: the line does not start" in refused.stderr)
    check("nicemon.py load --bas refuses a line without its number", ok,
          "" if ok else f"exit {refused.returncode}: {refused.stderr!r}")
    # BASIC's text is ISO 8859-1: a file of UTF-8 is converted, without
    # its byte order mark and with an accent joined to its letter, and a
    # file that is no UTF-8 is typed as it is
    letters = os.path.join(tmp, "letters.bas")
    texts = []
    for data in ('\ufeff10 PRINT "\u00e6e\u0301"\r\n'.encode(),
                 b'10 PRINT "\xe6\xe9"\n'):
        with open(letters, "wb") as f:
            f.write(data)
        try:
            texts.append(read_bas(letters))
        except SystemExit as e:
            texts.append(str(e).encode())
    ok = texts == [b'10 PRINT "\xe6\xe9"\r'] * 2
    check("nicemon.py load --bas types a text of UTF-8, and one of ISO "
          "8859-1, as the bytes of ISO 8859-1", ok, "" if ok else repr(texts))
    for name, data, where, why in (
            ("euro.bas", '10 PRINT 1\n20 PRINT "\u20ac"\n'.encode(),
             "euro.bas:2: the character", "(U+20AC) is not in ISO 8859-1"),
            ("code.bas", b'10 PRINT "\xe6\x85"\n',
             "code.bas:1: the byte", "0x85 is no character")):
        path = os.path.join(tmp, name)
        with open(path, "wb") as f:
            f.write(data)
        denied = subprocess.run(
            [*NICEMON, "load"] + link_args + ["--bas", path],
            stdin=subprocess.DEVNULL, capture_output=True)
        said = denied.stderr.decode(errors="replace")
        ok = denied.returncode == 1 and where in said and why in said
        check(f"nicemon.py load --bas refuses {name}: {why}", ok,
              "" if ok else f"exit {denied.returncode}: {said!r}")
    # A file as SAVE writes it with LIST's indent, whose second line has
    # BAS_LINE characters without the blanks around its number
    long_line = b"20 REM " + b"X" * (BAS_LINE - 7)
    indented = os.path.join(tmp, "indented.bas")
    with open(indented, "wb") as f:
        f.write(b"  10   PRINT 1\n 20    " + long_line[3:] + b"\n")
    try:
        typed = read_bas(indented)
    except SystemExit as e:
        typed = str(e).encode()
    ok = typed == b"10 PRINT 1\r" + long_line + b"\r"
    check("nicemon.py load --bas drops the blanks before a line's number, "
          "and all but one after it, as LOAD does, so that they do not "
          f"count toward its {BAS_LINE} characters", ok, "" if ok else repr(typed[:60]))
    run_py = [*NICEMON, "run"] + link_args + [
        "--timeout", f"{RUN_TIMEOUT:g}", "--bas"] + rom_args
    if os.path.exists(NICEEMU):
        emu_in = os.path.join(tmp, "bas_in.txt")
        with open(emu_in, "wb") as f:
            f.write(read_bas(prog) + BAS_RUN)
        emu = subprocess.run([NICEEMU, "-i", emu_in, "-s", rom],
                             stdin=subprocess.DEVNULL, capture_output=True)
        board = subprocess.run(run_py + ["--screen", prog],
                               stdin=subprocess.DEVNULL, capture_output=True)
        # The registers at BASIC's halt hold the top of its memory, which
        # the RAM's size sets: 128K words in niceemu, 64K on the Nexys4DDR
        for r in (emu, board):
            r.stdout = re.sub(rb"after \d+ steps", b"after N steps", r.stdout)
            r.stdout = re.sub(rb"(?m)^R\d.*\n", b"", r.stdout)
        board.stdout = BG_DHCP.sub(b"", board.stdout)
        same = (emu.stdout == board.stdout and
                emu.returncode == board.returncode == 0 and
                BAS_PRINTS in board.stdout)
        check(f"nicemon.py run --bas prog.bas as niceemu{via}", same, "" if same else
              f"\n  niceemu (exit {emu.returncode}): "
              f"{emu.stdout[-400:]!r}\n  nicemon.py run "
              f"(exit {board.returncode}): "
              f"{board.stdout[-400:]!r} {board.stderr!r}")
    else:
        skipped.append("nicemon.py run --bas as niceemu")
    loaded = subprocess.run([*NICEMON, "load"] + link_args + rom_args +
                            ["--bas", prog], stdin=subprocess.DEVNULL,
                            capture_output=True, text=True)
    ok = loaded.returncode == 0 and "typed the 5 lines" in loaded.stderr
    check(f"nicemon.py load --bas types prog.bas{via}", ok,
          "" if ok else f"exit {loaded.returncode}: {loaded.stderr!r}")


def test_fit(link_args: list[str], tmp: str, ram: int,
             rom: str | None) -> None:
    """load.py refuses a word beyond the RAM of ram words, which it reads
    at 0xFFFFFF9E with the core held (load.py, check_fit): under the
    monitor in the system's ROM, of which rom is a copy, a word at the
    monitor's variables, the first past a program's RAM, and without the
    monitor a word at the RAM's size, on a board whose RAM is smaller
    than the MEGA65's, as read_bin() refuses one beyond that for every
    board. A refused load leaves the core held and the memory cleared,
    as the next load does. Without a ROM, rom is None, and only the case
    without the monitor runs."""
    cases = []
    if rom is not None:
        vars_words = MON_VARS + basic_rom.ram_words(basic_image(read_bin(rom)))
        cases.append((PROGRAM + ram - vars_words, ["--monitor"],
                      " under the monitor"))
    if ram < MAX_RAM_WORDS:
        cases.append((ram, [], ""))
    for addr, options, where in cases:
        beyond = os.path.join(tmp, "beyond.bin")
        with open(beyond, "w") as f:
            f.write(f"{addr:08x} 00000001\n")
        r = subprocess.run([*NICEMON, "load"] +
                           link_args + ["--hold"] + options + [beyond],
                           stdin=subprocess.DEVNULL, capture_output=True,
                           text=True)
        ok = r.returncode != 0 and "beyond" in r.stderr
        check(f"nicemon.py load refuses {addr:08X}{where}", ok,
              "" if ok else f"exit {r.returncode}: {r.stdout!r} {r.stderr!r}")


def test_selftest(link_args: list[str], tmp: str, rom: str | None,
                  emu_rom: bool = False) -> None:
    """Runs the self-test of the demo's F11 with run.py --monitor, under the
    monitor in the board's ROM, unless rom is None, or with emu_rom under
    rom, which run.py loads with --rom for niceemu --link, and checks that
    its three tests pass. One of them depends on the core's pipeline, not
    on the ISA: the instruction counter must count a known sequence. So a
    core that counts otherwise fails here. Below the tests, the screen
    shows the Ethernet station's addresses and counts, which differ from
    board to board, so it is not compared with niceemu. link_args are
    run.py's options for the link. The port must be closed meanwhile."""
    if rom is None:
        return
    keys = os.path.join(tmp, "f11.txt")
    with open(keys, "wb") as f:
        f.write(b"\x1b[23~")
    board = subprocess.run([*NICEMON, "run"] +
                           link_args + ["--timeout", f"{RUN_TIMEOUT:g}",
                                        "--monitor", "--screen", "--input",
                                        keys, demo_test()] +
                           (["--rom", rom] if emu_rom else []),
                           stdin=subprocess.DEVNULL, capture_output=True)
    rows = [line[1:] for line in
            board.stdout.decode(errors="replace").splitlines()
            if line.startswith("|")]
    for name in ("RAM", "Math unit", "Performance counters"):
        row = next((r for r in rows if r.startswith(f"    {name}")), "")
        ok = row[50:54] == "PASS"
        check(f"demo self-test: {name}", ok,
              "" if ok else row.strip() if row else
              f"no row\n  {board.stdout!r} {board.stderr!r}")
    check("demo self-test: all passed", "  All tests passed." in rows)


def test_bench(link_args: list[str], bench: str) -> None:
    """Runs nice_cpu's benchmark, bench.bin or bench_win.bin, with run.py
    and with niceemu, which must print the same and exit with the same
    status, but for the cycles, which the board counts in clock cycles. So
    the steps differ too, since printing other numbers takes other steps.
    The board's table is printed. link_args are run.py's options for the
    link. The port must be closed meanwhile."""
    name = os.path.basename(bench)
    if not os.path.exists(NICEEMU):
        print(f"  {NICEEMU} is missing; the benchmark is skipped")
        skipped.append(f"{name} as niceemu")
        return
    print(f"  {name}:")
    emu = subprocess.run([NICEEMU, bench], stdin=subprocess.DEVNULL,
                         capture_output=True)
    board = subprocess.run([*NICEMON, "run"] +
                           link_args + ["--timeout", "10", bench],
                           stdin=subprocess.DEVNULL, capture_output=True)
    for line in board.stdout.decode(errors="replace").splitlines():
        if line.startswith("Halted"):
            break
        print(f"  {line}")
    # A line of a phase, or the total: its name, instructions, and cycles
    phase = re.compile(rb"^(\S+ +\d+) +\d+", re.MULTILINE)
    for r in (emu, board):
        r.stdout = phase.sub(rb"\1 N", r.stdout)
        r.stdout = re.sub(rb"after \d+ steps", b"after N steps", r.stdout)
    same = emu.stdout == board.stdout and emu.returncode == board.returncode
    check(f"{name} as niceemu, but for the cycles", same,
          "" if same else f"\n  niceemu (exit {emu.returncode}): "
          f"{emu.stdout!r}\n  nicemon.py run (exit {board.returncode}): "
          f"{board.stdout!r} {board.stderr!r}")


def paused(link: Link, addrs: list[int]) -> list[int] | None:
    """The words at addrs, read in a pause of the core running the
    board's ROM, which then goes on with the ROM still shown; None if
    the pause did not come."""
    n = link.pauses
    link.control(PAUSE)
    if not wait_pause(link, n):
        return None
    words = [rd(link, a) for a in addrs]
    link.control(0)
    return words


def test_eth_ip(link: Link, ip: str) -> list[int] | None:
    """Starts the monitor in the board's ROM, and types BASIC's IP "A.B.C.D" and CR, as
    console bytes, which IP writes to the station. Returns the station's
    counts of the good frames received and the frames sent, or None if the address did not come."""
    want = struct.unpack(">I", socket.inet_aton(ip))[0]
    boot(link)
    time.sleep(QUIET)                  # the monitor's banner
    room = link.free()
    link.send_console(b'IP "' + ip.encode() + b'"\r')
    # Until the monitor has taken every key, then the time for the CR
    end = time.monotonic() + 10 * QUIET
    while link.free() < room and time.monotonic() < end:
        link.poll(0.05)
    link.poll(QUIET)
    got = paused(link, [NET_IP, NET_RX_GOOD, NET_TX, NET_STATUS])
    if not check(f"eth: BASIC's IP typed over the UART gives the IP "
                 f"address {ip}",
                 got is not None and got[0] == want,
                 "no pause" if got is None else f"{got[0]:08X}"):
        return None
    assert got is not None
    check(f"eth: NET_STATUS has the port {ETH_PORT} and no host",
          got[3] == ETH_PORT, f"{got[3]:08X}")
    return got[1:3]


def paused_write(link: Link, addr: int, words: list[int]) -> bool:
    """words written at addr in a pause of the core running the board's
    ROM, which then goes on with the ROM still shown; False if the pause
    did not come or the link refused."""
    n = link.pauses
    link.control(PAUSE)
    if not wait_pause(link, n):
        return False
    ok = wr_words(link, addr, words)
    link.control(0)
    return ok


def paused_read(link: Link, addr: int, n: int) -> list[int] | None:
    """n words from addr, read in a pause of the core running the
    board's ROM, which then goes on with the ROM still shown; None if the
    pause did not come."""
    count = link.pauses
    link.control(PAUSE)
    if not wait_pause(link, count):
        return None
    words = link.read(addr, n)
    link.control(0)
    return words


def basic_says(link: Link, cmd: str, timeout: float) -> str:
    """cmd typed over the UART, and the console's text after its echo up
    to READY., or the timeout."""
    text = cmd.encode()
    link.send_console(text + b"\r")
    got = console_until(link, lambda t: READY in t.partition(text)[2], timeout)
    return got.partition(text)[2].decode("latin-1")


def test_eth_tftp(link: Link, ip: str, tmp: str) -> None:
    """BASIC's SAVE and BSAVE to nicemon.py tftpd --write on this
    computer, typed over the UART into the monitor at READY. with the
    address ip, and LOAD of their files back (issue #155)."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect((ip, 9))
        mine = probe.getsockname()[0]
    folder = os.path.join(tmp, "tftp")
    os.makedirs(folder, exist_ok=True)
    server = subprocess.Popen(
        [*NICEMON, "tftpd", "--dir", folder, "--listen", f"{mine}:0", "--write"],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE, text=True)
    try:
        assert server.stderr is not None
        port = int(server.stderr.readline().split()[-1])
        # The reports of the transfers, which would fill the pipe
        threading.Thread(target=server.stderr.read, daemon=True).start()
        srv = f'"{mine}:{port}"'
        hint = f"; a firewall of this computer may block UDP from {ip}"
        lines = [f"{10 * (n + 1)} REM {n} NICEMON {'X' * 50}" for n in range(TFTP_LINES)]
        width = len(str(10 * TFTP_LINES))  # LIST right-aligns the numbers (#174)
        listed_lines = [line.rjust(len(line) + width - len(line.split()[0])) for line in lines]
        basic_says(link, "NEW", TFTP_TIME)
        for line in lines:
            text = line.encode()
            link.send_console(text + b"\r")
            console_until(link, lambda t: text + b"\r\n" in t, 5.0)
        said = basic_says(link, f'SAVE "HWTEST", {srv}', TFTP_TIME)
        path = os.path.join(folder, "HWTEST.BAS")
        got = open(path, "rb").read() if os.path.exists(path) else None
        want = "".join(f"{line}\n" for line in listed_lines).encode()
        check(f"eth: BASIC's SAVE writes a program of {len(want)} bytes to "
              f"nicemon.py tftpd --write at {mine}", got == want,
              f"{said!r}{hint}" if got is None else f"{got[:80]!r}")
        basic_says(link, "NEW", TFTP_TIME)
        said = basic_says(link, f'LOAD "HWTEST", {srv}', TFTP_TIME)
        listed = basic_says(link, "LIST", TFTP_TIME)
        rows = [r for r in listed.split("\r\n") if r]
        check("eth: LOAD reads the program back from the server, and LIST "
              "shows it", rows[:len(lines)] == listed_lines and READY.decode().strip() in rows,
              f"{said!r} {listed[-200:]!r}")
        basic_says(link, "NEW", TFTP_TIME)
        words = [(0x9E3779B9 * (i + 1)) & 0xFFFFFFFF for i in range(TFTP_WORDS)]
        if not check("eth: a pause writes the words for BSAVE",
                     paused_write(link, TFTP_ADDR, words)):
            return
        last = TFTP_ADDR + TFTP_WORDS - 1
        said = basic_says(link, f'BSAVE "HWWORDS", {TFTP_ADDR:#x}, {TFTP_WORDS}, {srv}',
                          TFTP_TIME)
        path = os.path.join(folder, "HWWORDS.BIN")
        got = open(path, "rb").read() if os.path.exists(path) else None
        want = "".join(f"{TFTP_ADDR + i:08x} {w:08x}\n"
                       for i, w in enumerate(words)).encode()
        summary = f"{TFTP_WORDS}, {TFTP_ADDR:08X} to {last:08X}"
        check(f"eth: BASIC's BSAVE writes {TFTP_WORDS} words, {len(want)} "
              "bytes, to the server",
              got == want and f"Words saved: {summary}" in said,
              f"{said!r}{hint}" if got is None else f"{said!r} {got[:80]!r}")
        if not check("eth: a pause clears the words",
                     paused_write(link, TFTP_ADDR, [0] * TFTP_WORDS)):
            return
        said = basic_says(link, f'LOAD "HWWORDS.BIN", {srv}', TFTP_TIME)
        back = paused_read(link, TFTP_ADDR, TFTP_WORDS)
        check("eth: LOAD reads the words back from the server, which a "
              "pause reads", f"Words loaded: {summary}" in said and back == words,
              f"{said!r}" + ("" if back is None else
                             f", {sum(a != b for a, b in zip(back, words))} words differ"))
    finally:
        server.terminate()
        server.wait()


def test_eth_udp(link: Link, ip: str) -> None:
    """BASIC's UDP statements (issue #194), typed over the UART: UDP OPEN
    on BAS_UDP_PORT and UDP SEND of a datagram to a socket of this
    computer, which answers it, and UDP$, UDPIP$, and UDPPORT of the
    answer, then UDP CLOSE."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect((ip, 9))
        mine = probe.getsockname()[0]
    hint = f"; a firewall of this computer may block UDP from {ip}"
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind((mine, 0))
        sock.settimeout(5.0)
        port = sock.getsockname()[1]
        said = basic_says(link, f'UDP OPEN {BAS_UDP_PORT}: UDP SEND "{mine}", {port}, "HWTEST"',
                          TFTP_TIME)
        try:
            data, addr = sock.recvfrom(2048)
        except socket.timeout:
            check("eth: BASIC's UDP SEND sends a datagram to this computer", False,
                  f"{said!r}{hint}")
            basic_says(link, "UDP CLOSE", TFTP_TIME)
            return
        check("eth: BASIC's UDP SEND sends a datagram to this computer, "
              f"from port {BAS_UDP_PORT}",
              data == b"HWTEST" and addr == (ip, BAS_UDP_PORT), f"{data!r} {addr}")
        sock.sendto(b"BACK", (ip, BAS_UDP_PORT))
    said = basic_says(link, 'N = 0: DO: M$ = UDP$: N = N + 1: LOOP UNTIL M$ <> "" OR '
                      'N > 100000: PRINT "UDP "; M$; " "; UDPIP$; " "; UDPPORT: UDP CLOSE',
                      TFTP_TIME)
    rows = [r for r in said.split("\r\n") if r]
    check("eth: BASIC's UDP$ takes the answer, and UDPIP$ and UDPPORT its "
          "source", rows[:1] == [f"UDP BACK {mine} {port}"], repr(said))


def test_eth_basic_tcp(link: Link, ip: str) -> None:
    """BASIC's TCP statements (issue #207), typed over the UART: the echo
    of BAS_TCP_ECHO, which a socket of this computer connects to, sends
    BAS_TCP_BYTES to, reads them back from, and closes; and TCP OPEN
    from a line typed to a socket that listens on this computer, which
    answers what it gets."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect((ip, 9))
        mine = probe.getsockname()[0]
    basic_says(link, "NEW", TFTP_TIME)
    for line in BAS_TCP_ECHO:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    link.send_console(b"RUN\r")
    console_until(link, lambda t: b"RUN\r\n" in t, 5.0)
    payload = bytes((i * 7 + 3) % 256 for i in range(BAS_TCP_BYTES))
    back = b""
    failure = ""
    try:
        with socket.create_connection((ip, BAS_TCP_PORT), timeout=5.0) as sock:
            sock.settimeout(10.0)
            sock.sendall(payload)
            while len(back) < len(payload):
                chunk = sock.recv(4096)
                if not chunk:
                    break
                back += chunk
            sock.shutdown(socket.SHUT_WR)
            while sock.recv(4096):
                pass
    except OSError as e:
        failure = f"{e!r}"
    said = console_until(link, lambda t: READY in t, TFTP_TIME).decode("latin-1")
    check(f"eth: BASIC's TCP LISTEN, TCP$, and TCP SEND echo {BAS_TCP_BYTES} "
          "bytes from this computer", not failure and back == payload,
          failure or f"{len(back)} bytes back, "
          f"{sum(a != b for a, b in zip(back, payload))} differ, {said!r}")
    rows = [r for r in said.split("\r\n") if r]
    check("eth: TCPIP$ is this computer, and TCPSTATE 3 after its close",
          f"TCP {BAS_TCP_BYTES} {mine} 3" in rows, repr(said))
    basic_says(link, "NEW", TFTP_TIME)
    hint = f"; a firewall of this computer may block TCP from {ip}"
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as server:
        server.bind((mine, 0))
        server.listen(1)
        server.settimeout(TFTP_TIME)
        port = server.getsockname()[1]
        link.send_console(
            f'TCP OPEN#2, "{mine}", {port}: DO: LOOP UNTIL TCPSTATE(2) <> 1: '
            'TCP SEND#2, "HWTEST": DO: A$ = TCP$(2): LOOP UNTIL A$ <> "" OR '
            'TCPSTATE(2) <> 2: PRINT "TCP "; A$; " "; TCPIP$(2): TCP CLOSE#2\r'.encode())
        got = b""
        try:
            conn, _ = server.accept()
            with conn:
                conn.settimeout(10.0)
                while len(got) < 6:
                    chunk = conn.recv(64)
                    if not chunk:
                        break
                    got += chunk
                conn.sendall(b"BACK")
                while conn.recv(64):
                    pass
        except OSError as e:
            failure = f"{e!r}{hint}"
        said = console_until(link, lambda t: READY in t, TFTP_TIME).decode("latin-1")
    check("eth: BASIC's TCP OPEN connects to this computer and TCP SEND "
          "sends", not failure and got == b"HWTEST", failure or f"{got!r} {said!r}")
    rows = [r for r in said.split("\r\n") if r]
    check("eth: BASIC's TCP$ takes the answer, and TCPIP$ is this computer",
          f"TCP BACK {mine}" in rows, repr(said))


def test_eth_ssh(link: Link, ip: str, board: str, tmp: str) -> None:
    """BASIC's SSH server (issue #245), typed over the UART. With a host
    key on the card, SSHKEY$ gives its fingerprint, BAS_SSH serves
    OpenSSH's ssh of this computer, which must see the same fingerprint,
    log in, and get back the greeting and its keys, and the session ends
    with the status 0. A card with no key must give No SSH host key, and
    leaves the login uncovered, as does a computer with no ssh, or a
    card's BASIC*.ROM that knows no SSH. The Nexys4DDR must say that it
    has no TLS."""
    if board == "nexys4ddr":
        said = basic_says(link, f"TCP LISTEN#1, {BAS_SSH_PORT}, SSH", 5.0)
        check("eth: BASIC's TCP LISTEN with SSH says that the board has no TLS",
              "No TLS or SSH on this board" in said, repr(said))
        return
    said = basic_says(link, 'PRINT "["; SSHKEY$; "]"', 10.0)
    loaded = boot_load()
    if loaded is not None and "Syntax error" in said:
        print(f"  BASIC is {loaded[0]} of card {loaded[1]}, which knows no "
              "SSH", flush=True)
        uncovered.append(f"SSH, as BASIC is {loaded[0]} of card {loaded[1]}")
        return
    if "No SSH host key" in said:
        said = basic_says(link, f"TCP LISTEN#1, {BAS_SSH_PORT}, SSH", 10.0)
        check("eth: BASIC's TCP LISTEN with SSH says that the card has no host key",
              "No SSH host key" in said, repr(said))
        uncovered.append("an SSH login, as the card has no NICE/SSH/HOSTKEY")
        return
    key = re.search(r"\[(SHA256:[A-Za-z0-9+/]{43})\]", said)
    if not check("eth: BASIC's SSHKEY$ gives the fingerprint of the card's "
                 "host key", key is not None, repr(said)):
        return
    assert key is not None
    if shutil.which("ssh") is None:
        uncovered.append("an SSH login, as this computer has no ssh")
        return
    basic_says(link, "NEW", TFTP_TIME)
    for line in BAS_SSH:
        text = line.encode()
        link.send_console(text + b"\r")
        console_until(link, lambda t: text + b"\r\n" in t, 5.0)
    link.send_console(b"RUN\r")
    console_until(link, lambda t: b"RUN\r\n" in t, 5.0)
    known = os.path.join(tmp, "ssh_known_hosts")
    if os.path.exists(known):
        os.remove(known)
    out, log, rc, took = ssh_session(ip, known)
    said = console_until(link, lambda t: READY in t, TFTP_TIME).decode("latin-1")
    seen = re.search(r"Server host key: ssh-ed25519 (SHA256:\S+)", log)
    check("eth: ssh of this computer sees the fingerprint of SSHKEY$",
          seen is not None and seen[1] == key[1],
          f"{seen[1] if seen else None} {key[1]}")
    want = f"Hello, {BAS_SSH_USER}\r\n".encode() + BAS_SSH_KEYS
    tail = "\n".join(log.splitlines()[-5:])
    check(f"eth: BASIC's TCP LISTEN with SSH serves ssh, which logs in, "
          f"gets its keys back, and ends with the status 0, in {took:.1f} s",
          rc == 0 and out.startswith(want), f"{rc} {out!r} {tail!r} {said!r}")
    rows = [r for r in said.split("\r\n") if r]
    size = [tuple(int(x) for x in m.groups())
            for m in (re.fullmatch(r"SSH *(\d+) *X *(\d+) *", r) for r in rows) if m]
    check(f"eth: TCPCOLS and TCPROWS give the size of ssh's terminal, "
          f"{BAS_SSH_SIZE[0]} by {BAS_SSH_SIZE[1]}", size == [BAS_SSH_SIZE], repr(said))


def test_eth_sshcl(link: Link, ip: str, board: str, tmp: str) -> None:
    """BASIC's SSH client (issue #250), typed over the UART: TCP OPEN with
    SSH to OpenSSH's sshd, which this computer runs for it with a key of
    its own. TCPKEY$ must give the key's fingerprint, and sshd, which
    takes no login without a password, must refuse the login, as DS$ then
    says. The Nexys4DDR loads the client, SSH.BIN, from nicemon.py tftpd on
    this computer first. A computer with no sshd, or a card's BASIC*.ROM
    that knows no such client, leaves it uncovered."""
    if not os.path.exists(SSHD) or shutil.which("ssh-keygen") is None:
        uncovered.append("BASIC's SSH client, as this computer has no sshd")
        return
    try:
        from lib.sshpeer import Sshd
    except ImportError as e:
        uncovered.append(f"BASIC's SSH client, as this computer lacks a module: {e}")
        return
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect((ip, 9))
        mine = probe.getsockname()[0]
    himem = basic_says(link, "PRINT HIMEM", 5.0).split()[0]
    if board == "nexys4ddr" and not load_ssh(link, mine, tmp):
        return
    folder = os.path.join(tmp, "sshd")
    os.makedirs(folder, exist_ok=True)
    key = os.path.join(folder, "hostkey")
    if not os.path.exists(key):
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", key], check=True)
    fp = subprocess.run(["ssh-keygen", "-l", "-E", "sha256", "-f", key], check=True,
                        capture_output=True, text=True).stdout.split()[1]
    sshd = Sshd(folder, key, mine)
    said = basic_says(link, f'T = TI: TCP OPEN#1, "hwtest@{mine}", {sshd.port}, SSH: '
                      'DO: K$ = TCPKEY$(1): LOOP UNTIL K$ <> "" OR TCPSTATE(1) < 1: '
                      'PRINT "["; K$; "] "; (TI - T) / 1000; " ms": '
                      'DO: LOOP UNTIL TCPSTATE(1) < 1', TFTP_TIME)
    sshd.stop()
    basic_says(link, f"TCP CLOSE: HIMEM = {himem}", 5.0)
    loaded = boot_load()
    if loaded is not None and "Syntax error" in said:
        uncovered.append(f"BASIC's SSH client, as BASIC is {loaded[0]} of card {loaded[1]}")
        return
    found = re.search(r"\[(SHA256:\S+)\] *(\S+) ms", said)
    took = found[2] if found else "?"
    check(f"eth: BASIC's TCP OPEN with SSH checks the key of sshd at {mine}, in {took} ms",
          found is not None and found[1] == fp,
          f"{fp} {said!r}; a firewall of this computer may block TCP from {ip}")
    check("eth: DS$ says that sshd refused the login", "SSH login refused" in said, repr(said))


def load_ssh(link: Link, mine: str, tmp: str) -> bool:
    """SSH.BIN loaded by BASIC from nicemon.py tftpd at mine"""
    folder = os.path.join(tmp, "sshbin")
    os.makedirs(folder, exist_ok=True)
    shutil.copy(SSH_BIN, os.path.join(folder, "SSH.BIN"))
    server = subprocess.Popen(
        [*NICEMON, "tftpd", "--dir", folder, "--listen", f"{mine}:0"],
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    try:
        assert server.stderr is not None
        port = int(server.stderr.readline().split()[-1])
        threading.Thread(target=server.stderr.read, daemon=True).start()
        said = basic_says(link, f'HIMEM = 0x4C400: LOAD "SSH.BIN", "{mine}:{port}"', TFTP_TIME)
    finally:
        server.terminate()
        server.wait()
    with open(SSH_BIN) as f:
        n = len(f.readlines())
    return check("eth: BASIC loads SSH.BIN at 0x4C400", f"Words loaded: {n}" in said, repr(said))


def ssh_session(ip: str, known: str) -> tuple[bytes, str, int | None, float]:
    """OpenSSH's ssh to BAS_SSH_PORT of ip as BAS_SSH_USER, on a terminal
    of its own of BAS_SSH_SIZE, a pseudo-terminal, which takes
    BAS_SSH_KEYS once the greeting has come: what the terminal showed,
    ssh's log, its exit status, or None when it did not end within
    BAS_SSH_TIME, and the seconds that it took."""
    master, slave = os.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ,
                struct.pack("HHHH", BAS_SSH_SIZE[1], BAS_SSH_SIZE[0], 0, 0))
    start = time.monotonic()
    proc = subprocess.Popen(
        ["ssh", "-F", "/dev/null", "-v", "-p", str(BAS_SSH_PORT),
         "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=accept-new",
         "-o", f"UserKnownHostsFile={known}",
         "-o", "GlobalKnownHostsFile=/dev/null",
         "-o", "IdentitiesOnly=yes", "-o", "IdentityFile=/dev/null",
         f"{BAS_SSH_USER}@{ip}"],
        stdin=slave, stdout=slave, stderr=subprocess.PIPE, start_new_session=True)
    os.close(slave)
    out = b""
    sent = False
    end = start + BAS_SSH_TIME
    while time.monotonic() < end:
        ready, _, _ = select.select([master], [], [], 0.1)
        if ready:
            try:
                chunk = os.read(master, 4096)
            except OSError:             # the terminal's end, once ssh is gone
                break
            if not chunk:
                break
            out += chunk
        if not sent and b"\r\n" in out:
            os.write(master, BAS_SSH_KEYS)
            sent = True
        if proc.poll() is not None and not ready:
            break
    took = time.monotonic() - start
    try:
        rc: int | None = proc.wait(timeout=max(end - time.monotonic(), 0.1))
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()
        rc = None
    os.close(master)
    assert proc.stderr is not None
    return out, proc.stderr.read().decode("latin-1"), rc, took


def test_eth_frames(link: Link, udp: str, ip: str) -> None:
    """Loads sim/udp.nasm, which answers one UDP datagram to UDP_PORT
    through the port for Ethernet frames, sends it one, up to three times
    if no answer comes, and checks the answer and the halt after it."""
    load(link, udp)
    payload = b"NiceMon " + os.urandom(8).hex().encode()
    got: tuple[bytes, tuple[str, int]] | None = None
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.settimeout(1.0)
        for _ in range(3):
            sock.sendto(payload, (ip, UDP_PORT))
            try:
                data, addr = sock.recvfrom(2048)
            except socket.timeout:
                continue
            got = (data, (addr[0], addr[1]))
            break
    check("eth: a program answers a UDP datagram through the port for "
          "Ethernet frames",
          got is not None and got == (payload, (ip, UDP_PORT)),
          "no answer" if got is None else repr(got))
    check("eth: the program halts after its answer", wait_halt(link) == 1)


def test_eth_tcp(eth: str, ip: str, tmp: str, listen: bool = False) -> None:
    """Runs monitor/test/tcphw.nasm with nicemon.py run --eth --monitor
    under the monitor in the board's ROM: the program connects to a socket
    of this computer, or with listen, listens on TCP_LISTEN_PORT, where
    this computer connects; then it sends TCP_BYTES, which the computer
    echoes, compares them, closes, and returns 0 once its handle is free
    (issue #111)."""
    subprocess.run(["make", "-s", "-C", f"{REPO}/monitor", "build/tcphw.bin"], check=True)
    # This computer's address on the board's network
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.connect((ip, 9))
        mine = probe.getsockname()[0]
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    if not listen:
        server.bind((mine, 0))
        server.listen(1)
        server.settimeout(RUN_TIMEOUT + 10)
    port = TCP_LISTEN_PORT if listen else server.getsockname()[1]
    got = bytearray()
    eof = [False]
    error = [""]

    def accept() -> Optional[socket.socket]:
        """The connection: the board's to the server, or this computer's
        to the board, tried again until the board listens."""
        if not listen:
            try:
                return server.accept()[0]
            except OSError as e:
                error[0] = f"no connection: {e}; a firewall may block it"
                return None
        end = time.monotonic() + RUN_TIMEOUT
        while time.monotonic() < end:
            try:
                return socket.create_connection((ip, port), timeout=2)
            except OSError as e:
                error[0] = f"no connection to {ip}:{port}: {e}"
                time.sleep(0.2)
        return None

    def echo() -> None:
        conn = accept()
        if conn is None:
            return
        with conn:
            conn.settimeout(RUN_TIMEOUT + 10)
            try:
                while True:
                    data = conn.recv(4096)
                    if not data:
                        eof[0] = True
                        break
                    got.extend(data)
                    conn.sendall(data)
            except OSError as e:
                error[0] = str(e)

    thread = threading.Thread(target=echo, daemon=True)
    thread.start()
    prog = os.path.join(tmp, "tcphw_args.bin")
    with open(prog, "w") as f, open(f"{REPO}/monitor/build/tcphw.bin") as g:
        f.write(g.read())
        addr = struct.unpack(">I", socket.inet_aton(mine))[0]
        if listen:
            addr = 0
        f.write(f"00041000 {addr:08X}\n00041001 {port:08X}\n"
                f"00041002 {TCP_BYTES:08X}\n")
    halt = os.path.join(tmp, "h.txt")
    with open(halt, "wb") as hf:
        hf.write(b"HALT\r")
    board = subprocess.run(
        [*NICEMON, "run", "--eth", eth, "--timeout",
         f"{RUN_TIMEOUT + 20:g}", "--monitor", "--input", halt, prog],
        stdin=subprocess.DEVNULL, capture_output=True)
    thread.join(RUN_TIMEOUT + 20)
    server.close()
    want = bytes((7 * i + (i >> 8)) & 0xFF for i in range(TCP_BYTES))
    ok = b"Returned 00000000" in board.stdout
    how = (f"listens on port {port}, {mine} connects" if listen
           else f"connects to {mine}:{port}")
    check(f"eth: a program under the monitor {how}, "
          f"and {TCP_BYTES} bytes come back", ok,
          "" if ok else f"exit {board.returncode}: "
          f"{board.stdout[-300:]!r} {board.stderr[-300:]!r} {error[0]}")
    check("eth: this computer received the bytes, then the board's FIN",
          bytes(got) == want and eof[0],
          f"{len(got)} bytes, end {eof[0]} {error[0]}")


def test_eth_bg_dhcp(link: Link) -> None:
    """Clears the station's address, starts the monitor in the board's
    ROM, and waits for the line of the address that its DHCP in the
    background gets (issue #126). The station must have that address,
    and ping must reach the board there. No line is a gap in the
    coverage."""
    link.control(HOLD)
    if not check("eth: the station's address cleared for the DHCP in the "
                 "background", wr(link, NET_IP, 0)):
        return
    boot(link)
    text = b""
    end = time.monotonic() + BG_DHCP_TIME
    while time.monotonic() < end:
        link.poll(0.1)
        text += link.take_console()
        if BG_DHCP.search(text):
            break
    got = BG_DHCP.search(text)
    if got is None:
        print("  no DHCP server answered the monitor's DHCP in the "
              "background", flush=True)
        uncovered.append("the monitor's DHCP in the background, as no "
                         "DHCP server answered on the board's network")
        return
    addr = got[1].decode()
    words = paused(link, [NET_IP])
    want = struct.unpack(">I", socket.inet_aton(addr))[0]
    check(f"eth: the monitor's DHCP in the background shows {addr}, and "
          "the station has it", words == [want],
          "no pause" if words is None else f"{words[0]:08X}")
    ping = subprocess.run(["ping", "-c", "3", "-W", "2", addr],
                          capture_output=True, text=True)
    check(f"eth: ping answered at {addr}, the address of the DHCP in the "
          "background", ping.returncode == 0,
          "" if ping.returncode == 0 else repr(ping.stdout + ping.stderr))


def test_eth_dhcp(port: str, baud: int, board: str) -> None:
    """Starts the monitor in the board's ROM, and types its DHCP over the UART. When a
    server answers, the address shown must be the station's, the port
    for Ethernet frames enabled for the lease's renewal at READY.,
    and ping must reach the board there. No answer is a gap in the coverage."""
    link = Link(Serial(port, baud))
    try:
        boot(link)
        console(link)                  # the banner
        link.send_console(b"DHCP\r")
        text = b""
        end = time.monotonic() + DHCP_TIME + 10 * QUIET
        while time.monotonic() < end:
            link.poll(0.1)
            text += link.take_console()
            if READY in text.partition(b"DHCP\r")[2]:
                break                  # READY. after the answer
        said = text.partition(b"DHCP\r")[2].decode("latin-1")
        if "No answer from a DHCP server" in said:
            print("  no DHCP server answered BASIC's DHCP",
                  flush=True)
            uncovered.append("BASIC's DHCP, as no DHCP server "
                             "answered on the board's network")
            return
        dotted = r"(\d+\.\d+\.\d+\.\d+)"
        got = re.search(rf"IP address {dotted}\r\nMask {dotted}\r\n"
                        rf"Gateway {dotted}\r\nDNS server {dotted}\r\n"
                        rf"DHCP server {dotted}", said)
        if not check("eth: BASIC's DHCP gets an address from the "
                     "network's DHCP server", got is not None,
                     repr(said) if got is None else
                     f"{got[1]}, mask {got[2]}, gateway {got[3]}, "
                     f"DNS server {got[4]}, server {got[5]}"):
            return
        assert got is not None
        addr = got[1]
        words = paused(link, [NET_IP, ETH_CSR])
        want = struct.unpack(">I", socket.inet_aton(addr))[0]
        # Back at READY., the monitor keeps the port enabled to renew
        # the lease (issue #126); a server's lease that never ends, which
        # it does not keep, would leave it disabled. It keeps broadcasts
        # out of the queue, bit 3 (issue #213); bit 1, a frame that waits,
        # does not count
        check("eth: the station has the address of DHCP, and the port is "
              "enabled for the lease at READY., with no broadcasts",
              words is not None and [words[0], words[1] & ~2] == [want, 9],
              "no pause" if words is None else
              f"{words[0]:08X} {words[1]:08X}")
        ping = subprocess.run(["ping", "-c", "3", "-W", "2", addr],
                              capture_output=True, text=True)
        check(f"eth: ping answered at {addr}, the address of DHCP",
              ping.returncode == 0,
              "" if ping.returncode == 0 else
              repr(ping.stdout + ping.stderr))
        test_eth_ntp(link)
        test_eth_https(link, board)
    finally:
        link.close()


def test_eth_ntp(link: Link) -> None:
    """Types BASIC's NTP over the UART, after DHCP, with the
    offset of the host's local time, and the server that the monitor
    picks: DHCP's, or pool.ntp.org (issue #127). The clock it sets must be
    the host's local time within NTP_SLACK seconds. No server, no DNS
    server, or no such name is a gap in the coverage."""
    now = time.time()
    gmtoff = time.localtime(now).tm_gmtoff
    sign, hm = "+" if gmtoff >= 0 else "-", abs(gmtoff) // 60
    zone = f"{sign}{hm // 60:02d}:{hm % 60:02d}"
    cmd = f'NTP "", "{zone}"'.encode()
    link.send_console(cmd + b"\r")
    text = b""
    end = time.monotonic() + NTP_TIME
    while time.monotonic() < end:
        link.poll(0.1)
        text += link.take_console()
        if READY in text.partition(cmd)[2]:
            break                      # READY. after the answer
    said = text.partition(cmd)[2].decode("latin-1")
    got = re.search(r"Clock set (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) from (\S+?)[,\r]", said)
    if got is None and re.search(r"No answer from the|No DNS server|No such name", said):
        print(f"  BASIC's NTP found no time server: {said.split(chr(13))[0]!r}",
              flush=True)
        uncovered.append("BASIC's NTP, as no time server answered")
        return
    if not check("eth: BASIC's NTP sets the clock", got is not None, repr(said)):
        return
    assert got is not None
    # The read of CLOCK_USEC takes the snapshot of the seconds
    words = paused(link, [CLOCK_USEC, CLOCK_SEC_LO, CLOCK_STATUS])
    host = time.time() + gmtoff
    off = 0.0 if words is None else words[1] + words[0] / 1e6 - host
    check(f"eth: NTP, from {got[2]}, gives the host's local time "
          f"within {NTP_SLACK} s", words is not None and words[2] == 1
          and abs(off) < NTP_SLACK, "no pause" if words is None else f"{off:+.2f} s")


def test_eth_https(link: Link, board: str) -> None:
    """Types BASIC's HTTP$ of HTTPS_HOST over the UART, after DHCP and
    NTP, as a TLS connection of the TLS image checks the host's
    certificates with the anchors of the ROM, and the clock (issue
    #235). An answer, or an HTTP status that is not 200, is the TLS
    connection made; a failure of TLS is a failure, and one of the
    network, or no clock, a gap in the coverage, and so is a BASIC of a
    card's BASIC*.ROM that knows no HTTPS. The Nexys4DDR has no TLS
    image, and says so."""
    cmd = f'PRINT "["; HTTP$("{HTTPS_HOST}", "{HTTPS_PATH}"); "]"'.encode()
    link.send_console(cmd + b"\r")
    text = b""
    end = time.monotonic() + HTTPS_TIME
    start = time.monotonic()
    while time.monotonic() < end:
        link.poll(0.1)
        text += link.take_console()
        if READY in text.partition(cmd)[2]:
            break
    took = time.monotonic() - start
    said = text.partition(cmd)[2].decode("utf-8", "replace")
    if board == "nexys4ddr":
        check("eth: BASIC's HTTP$ of https:// says that the board has no TLS",
              "No TLS or SSH on this board" in said, repr(said))
        return
    rows = [r for r in said.split("\r\n") if r and r != "["]
    first = rows[0] if rows else ""
    loaded = boot_load()
    if loaded is not None and re.search(r"Illegal quantity|Syntax error", said):
        print(f"  BASIC is {loaded[0]} of card {loaded[1]}, which knows no "
              "HTTPS", flush=True)
        uncovered.append(f"HTTP$ over HTTPS, as BASIC is {loaded[0]} of card {loaded[1]}")
        return
    tls = [t for t in TLS_FAILURES if t in said]
    if not tls and any(t in said for t in NET_FAILURES):
        print(f"  BASIC's HTTP$ reached no host: {first!r}", flush=True)
        uncovered.append(f"HTTP$ over HTTPS, as {HTTPS_HOST} gave {first!r}")
        return
    answer = re.search(r"\[([^\r\n]+)\]", said)
    check(f"eth: BASIC's HTTP$ fetches {HTTPS_HOST}{HTTPS_PATH} over TLS, its "
          f"certificates checked, in {took:.1f} s",
          not tls and (answer is not None or "HTTP status" in said),
          repr(said) if answer is None else repr(answer[1]))


def test_eth(port: str, baud: int, eth: str,
             programs: list[tuple[str, list[str], bool]], rom: str | None,
             udp: str, tmp: str, board: str) -> None:
    """The Ethernet station, last of all: BASIC's IP gives it the IP
    address of eth's HOST from keys over the UART, ping gets the answers,
    the link over TCP reaches the monitor, and the programs run over it as
    over the UART. A board that receives no frame at all is not connected,
    which is not a failure but a gap in the coverage, and so is a
    bitstream without a ROM, whose monitor would give the address; rom
    is a copy of the ROM. A failure here is counted, and ends this test
    alone."""
    if rom is None:
        uncovered.append("the Ethernet station, as the bitstream has no ROM")
        return
    host, _, tcp = eth.partition(":")
    try:
        ip = socket.gethostbyname(host)
        want = struct.unpack(">I", socket.inet_aton(ip))[0]
        link = Link(Serial(port, baud))
        try:
            test_eth_bg_dhcp(link)
            counts = test_eth_ip(link, ip)
            if counts is None:
                return
            ping = subprocess.run(["ping", "-c", "3", "-W", "2", ip],
                                  capture_output=True, text=True)
            after = paused(link, [NET_RX_GOOD, NET_TX])
            if after is None:
                check("eth: pause after the ping", False)
                return
            frames = (after[0] - counts[0]) & 0xFFFFFFFF
            replies = (after[1] - counts[1]) & 0xFFFFFFFF
            if ping.returncode != 0 and frames == 0:
                print(f"  no frame came to the station during the ping of "
                      f"{ip}: no Ethernet connection, or {ip} is not on "
                      "this computer's network, so the rest of the "
                      "Ethernet test is not run", flush=True)
                uncovered.append(f"the Ethernet station past its address, "
                                 f"as no frame came from {ip}'s network")
                return
            check("eth: ping answered", ping.returncode == 0,
                  "" if ping.returncode == 0 else
                  repr(ping.stdout + ping.stderr))
            # Three echo replies, and an ARP reply unless the host knew the
            # MAC
            check("eth: the replies counted", replies >= 3, str(replies))
            check("eth: the requests counted", frames >= 3, str(frames))
            test_eth_tftp(link, ip, tmp)
            test_eth_udp(link, ip)
            test_eth_basic_tcp(link, ip)
            test_eth_ssh(link, ip, board, tmp)
            test_eth_sshcl(link, ip, board, tmp)
        finally:
            link.close()
        # The UART's link bytes are dropped while this connection is open
        tcp_link = Link(Eth(int(tcp) if tcp else ETH_PORT, ip))
        try:
            got = paused(tcp_link, [NET_IP, NET_STATUS])
            check("eth: the link over TCP pauses the monitor and reads the "
                  "IP address", got is not None and got[0] == want,
                  "no pause" if got is None else f"{got[0]:08X}")
            if got is not None:
                check("eth: NET_STATUS has a host connected",
                      got[1] == 0x80000000 | ETH_PORT, f"{got[1]:08X}")
            test_eth_frames(tcp_link, udp, ip)
        finally:
            tcp_link.close()
        test_run(["--eth", eth], programs, " over Ethernet")
        test_monitor(["--eth", eth], tmp, rom, " over Ethernet", long=True)
        test_bas(["--eth", eth], tmp, rom, " over Ethernet")
        test_eth_tcp(eth, ip, tmp)
        test_eth_tcp(eth, ip, tmp, listen=True)
        test_eth_dhcp(port, baud, board)
    except (LinkError, OSError) as e:
        check(f"eth: {e}", False)
    except SystemExit as e:
        # fail() and require() exit with a message
        if e.code not in (0, None):
            check(f"eth: {e.code}", False)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--port", required=True, metavar="DEVICE",
                        help="the serial device of the board's debug UART, "
                        "such as /dev/ttyUSB1")
    parser.add_argument("--baud", type=int, default=DEFAULT_BAUD,
                        help="the UART's baud rate (default %(default)s)")
    parser.add_argument("--bit", default=f"{REPO}/synth/r6/build/top.bit",
                        help="the bitstream to program (default "
                        "%(default)s)")
    parser.add_argument("--board", choices=["mega65", "nexys4ddr"],
                        help="default: nexys4ddr if --bit has it in its path")
    parser.add_argument("--no-program", action="store_true",
                        help="do not program the FPGA, and skip the boot "
                        "test")
    parser.add_argument("--no-board-check", action="store_true",
                        help="do not check that a MEGA65's flash chip is "
                        "that of the bitstream's board")
    parser.add_argument("--eth", metavar="HOST[:PORT]",
                        help="test the Ethernet station too, giving it the "
                        "IP address HOST")
    args = parser.parse_args()

    board = args.board or ("nexys4ddr" if "nexys4ddr" in args.bit
                           else "mega65")
    primes = f"{REPO}/examples_c/build/primes.bin"
    benches = [f"{REPO}/examples_c/build/{b}.bin"
               for b in ("bench", "bench_win")]
    for path in [primes] + benches:
        if not os.path.exists(path):
            sys.exit(f"hwtest.py: {path} is missing; run 'make examples'")
    if not args.no_program and not os.path.exists(args.bit):
        sys.exit(f"hwtest.py: {args.bit} is missing; build it, or give --bit")

    with tempfile.TemporaryDirectory() as tmp:
        echo = assemble(f"{REPO}/sim/echo.nasm", tmp)
        pause = assemble(f"{REPO}/sim/pause.nasm", tmp)
        step = assemble(f"{REPO}/sim/step.nasm", tmp)
        brk, brk_at = assemble_labels(f"{REPO}/sim/break.nasm", tmp)
        step_at = assemble_labels(f"{REPO}/sim/step.nasm", tmp)
        emu = assemble(f"{REPO}/sim/emu.nasm", tmp)
        bytewin = assemble(f"{REPO}/sim/bytewin.nasm", tmp)
        fpusum = assemble_labels(f"{REPO}/sim/fpusum.nasm", tmp)

        opened = False
        try:
            # Before the port is opened, as openFPGALoader takes the FTDI chip
            cable: list[str] = []
            primed = False
            if not args.no_program:
                if not sys.platform.startswith("linux"):
                    sys.exit("hwtest.py: programming needs Linux; program "
                             "the FPGA yourself and give --no-program")
                cable, args.port, model = check_board(
                    args.port, args.bit, not args.no_board_check)
                if not args.board:
                    board = "nexys4ddr" if model.startswith("xc7a100") \
                        else "mega65"
                # The flash check leaves openFPGALoader's bridge in the
                # FPGA, which holds the UART's TX low. Programming over
                # it sometimes sends the host a stray byte before the b
                # notice, and a stray 0xFF makes the notice's ESC an ESC
                # ESC (#135). So the bitstream goes in once before the
                # port is opened, and test_boot programs it over itself.
                # The bytes of the first one may still arrive once the
                # port is open, and are dropped.
                primed = model.startswith("xc7a200") and \
                    not args.no_board_check
                if primed:
                    program(args.bit, cable)
                    wait_port(args.port)
            uart = Serial(args.port, args.baud)
            line_baud[:] = [args.baud]
            test_latency(args.port)
            link = Link(uart)
            opened = True
            try:
                if primed:
                    console(link, 1.0)
                    link.boots = 0
                booted = False
                if not args.no_program:
                    booted = test_boot(link, args.bit, cable)
                test_link(link)
                test_i2c(link, board, booted)
                test_framing(link)
                test_echo(link, echo)
                test_reset(link, echo)
                test_pause(link, pause)
                test_rom_under(link, pause, board)
                test_step(link, step)
                test_break(link, brk, brk_at)
                test_watch(link, brk, brk_at)
                test_write_regs(link, *step_at)
                test_fpu(link, *fpusum)
                test_sound(link, board)
                test_clear(link)
                test_ram_size(link, board)
                test_baud(link, uart, args.baud)
                test_readback(link, emu)
                test_byte_windows(link, bytewin, board)
                test_counters_stop(link)
                test_keys(link)
                test_joysticks(link)
                test_random(link)
                test_clock(link)
                test_screen_registers(link)
                test_screen_mode(link, board)
                test_screen_offset(link, board)
                test_fonts(link)
                test_board_devices(link, board)
                baud = line_fast(link, uart, args.baud)
                fat = test_sd(link, board)
                test_fetch_statistics(link)
                test_primes(link, primes, board)
                test_fat_dir(link, fat)
                test_basic(link, fat, not args.no_program, tmp, board)
                rom = board_rom(link, tmp)
                for name, secs in test_programs(link, board, rom):
                    print(f"  | {name} | {secs:.4f} |")
                test_basic_sound(link, board)
                test_basic_sprites(link, board)
                test_basic_frame(link)
                test_basic_char(link)
                test_basic_graphic(link, board)
                test_basic_font(link)
                test_basic_str(link)
                test_basic_addr(link)
                test_basic_loop(link)
                test_basic_compile(link, board)
                test_basic_append(link, fat)
                test_basic_move(link)
                test_basic_start(link, board)
            finally:
                link.close()
            serial = ["--port", args.port, "--baud", str(baud)]
            test_run(serial, comparisons(tmp))
            test_monitor(serial, tmp, rom, long=True, demo=True)
            test_bas(serial, tmp, rom)
            test_fit(serial, tmp, RAM_WORDS[board], rom)
            for bench in benches:
                test_bench(serial, bench)
            test_selftest(serial, tmp, rom)
            if not args.eth:
                uncovered.append("the Ethernet station, without --eth")
            else:
                test_eth(args.port, baud, args.eth, comparisons(tmp),
                         rom, assemble(f"{REPO}/sim/udp.nasm", tmp),
                         tmp, board)
        except LinkError as e:
            print(f"hwtest.py: {e}", file=sys.stderr, flush=True)
            results.append(False)
        except SystemExit as e:
            # fail() and require() exit with a message; keep going to the
            # cleanup and the summary
            if e.code not in (0, None):
                print(e.code, file=sys.stderr, flush=True)
                if all(results):  # else a failed check is already counted
                    results.append(False)
        finally:
            if opened:
                cleanup(args.port, args.baud)

    passed = sum(results)
    print(f"\n{passed}/{len(results)} passed")
    if skipped:
        print(f"SKIPPED, as {NICEEMU} is missing: {', '.join(skipped)}")
    for gap in uncovered:
        print(f"NOT COVERED: {gap}")
    sys.exit(0 if passed == len(results) else 1)


if __name__ == "__main__":
    main()
