# The monitor's internals

What the ROM has for itself, behind the dispatch table of
[README.md](README.md): the routines with no entries, which only the
monitor itself calls, FAT32, the scrollback, every word of its RAM,
the ROM's words, and the build and the tests. A program does not call
these routines, as they have no entries and their addresses change
with every build; it calls the entries, or drives the registers
itself.

- [The sector routines](#the-sector-routines)
- [The frame routines](#the-frame-routines)
- [The scrollback](#the-scrollback)
- [The RAM under the ROM](#the-ram-under-the-rom)
- [The loader of BASIC](#the-loader-of-basic)
- [FAT32](#fat32)
- [The monitor's RAM](#the-monitors-ram)
- [The ROM's words](#the-roms-words)
  - [Keeping the tables](#keeping-the-tables)
- [Building and testing](#building-and-testing)
  - [What the build needs](#what-the-build-needs)
  - [The build](#the-build)
  - [The tests](#the-tests)
  - [The cards of the tests](#the-cards-of-the-tests)
  - [The expected files](#the-expected-files)
  - [On a board](#on-a-board)

## The sector routines

The ROM has three sector routines of its own, with no entries in the
dispatch table ([doc/SDCARD.md](../doc/SDCARD.md), "The ROM"). They drive
the controller's registers at `0xFFFFFFA0`, which [nice_cpu's DEVICES.md §5](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#5-sd-card)
specifies, the same on every board and in `niceemu`. They follow the C
ABI, wait for busy before the command and after it, and return 0, or the
negative of `SD_ERROR`:

| Routine | Arguments | What it does |
|---|---|---|
| `sd_init` | R1 the slot | Selects the slot, and starts its card up |
| `sd_read` | R1 the sector, R2 a buffer of 128 words | Reads the sector into the buffer |
| `sd_write` | R1 the sector, R2 a buffer of 128 words | Writes the buffer to the sector |

- `sd_read` and `sd_write` use the selected slot, the slot of the last
  `sd_init`. The controller has one "ready" for both slots, so a change
  of slot costs an Init, up to hundreds of milliseconds on a board.
- The buffer is in RAM, 4 bytes a word, little-endian, as the
  controller's is: byte 4n of the sector is bits 7..0 of word n. The
  routines copy it through `SD_CHUNK` and `SD_BUF0`–`SD_BUF7`.
- FAT32 (README.md, "Files") calls the routines, and its file API is
  the table's entries for the card. A program that wants sectors drives
  the registers itself, and calls `fs_mount` before it uses the files
  again.

## The frame routines

The ROM has frame routines of its own, with no entries in the dispatch
table, as the sector routines have none. They drive the port for
Ethernet frames at `0xFFFFFFC0`, which [nice_cpu's DEVICES.md §7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#7-ethernet-frames)
specifies, the same on every board and in `niceemu`, and follow the C
ABI. A frame is in RAM as the port's buffers have it: from byte 2 of its
buffer, 4 bytes a word, big-endian, so that the fields fall on the words
of [DEVICES.md §7](https://github.com/MJoergen/nice_cpu/blob/main/doc/DEVICES.md#7-ethernet-frames).

| Routine | Arguments | What it does |
|---|---|---|
| `eth_on` | | Enables the port, with its queue emptied, and then does `eth_mode` |
| `eth_mode` | | Keeps the broadcasts out of the queue of the enabled port, or lets them in, by the state of the network (below) |
| `eth_recv` | R1 a buffer of 380 words | Copies the frame at the head of the queue to the buffer, and releases it. R1 is its length in bytes, 0 when the queue is empty |
| `eth_send` | R1 a frame, R2 its length in bytes | Waits while the port is busy, then copies the frame to the send buffer and sends it |
| `arp_resolve` | R1 an IP address | R1 is 0, and R2 and R3 its MAC address as `NET_MAC_HI` and `NET_MAC_LO` have it; or R1 is -1 when no reply came |

- `arp_resolve` looks in the ARP cache, 4 entries at `0xFFFFF100`, which
  the cold start empties. Else it broadcasts a request, up to 3 times,
  waits a second for each reply, and puts the reply into the cache. An
  entry is kept about a minute, and a new one takes the entry of its
  address, or else the next in turn. It polls while it waits, as below.
  The port must be enabled. The station answers the requests for its
  own address itself.
- **The poll** (issue #111), `net_step`, which `net_poll` is too, takes
  the frames that wait, up to `NET_TAKE`, 16, where they go, and releases
  each. A poll that takes 16 ARP replies is about 1900 steps. It
  copies the first 16 words of a frame, its headers, to `0xFFFFF390`,
  and decides from them. An ARP reply, to anyone, is
  learned from there, in place, so ARP never touches the buffer of a
  frame received, `V_RXF` at `0xFFFFF180`. A datagram for the endpoint
  is copied to `V_RXF`, and held there for `udp_recv`, and the poll
  stops there, so the frames after it wait; `udp_recv` polls only when
  none is held. A poll of another entry that finds a datagram for the
  endpoint while one is held drops it. A datagram to the port of the ROM's
  own wait, 68 while `DHCP` or `net_dhcp` waits, or `getline` while
  DHCP runs in the background, or the query's port while `dns_lookup`
  waits, is copied to `V_RXF` too, in place of a datagram held, which is lost, and the poll stops
  there, so that the wait parses it. Every other frame is released
  unread. The UDP entries, `arp_resolve`, and the waits of DHCP and DNS
  poll.
- **The network is on** while the endpoint is open, a TCP handle is
  taken, or `net_dhcp` or
  `dns_lookup` runs, and while `getline` waits for the first key of a
  line with DHCP in the background or a lease kept. `getline` disables
  the port again when the key comes. `con_key` enables it too, with
  DHCP in the background or a lease kept, at a call that finds no key,
  and leaves it enabled, so that no frame is lost between two calls.
  `net_on` enables the port only if it is disabled, so it does not empty
  the queue of an open endpoint, and `net_off` disables it only when the
  endpoint is closed, no wait of the ROM's own runs, and no TCP handle
  is taken. The cold start and `mon_exit` close it all with
  `net_close`.
- **Broadcasts.** `eth_mode` sets bit 3 of `ETH_CSR`, "no broadcasts",
  unless the endpoint is open (`V_UPORT`), DHCP runs in the background
  (`V_BSTATE`), or `net_dhcp` waits (`V_NWAIT` is 68). The endpoint takes
  datagrams to 255.255.255.255, and DHCP asks its server to answer to
  everyone. `net_on` and `net_off` do `eth_mode`, so a routine sets those
  variables before it calls them. With broadcasts out, the ROM misses the
  NAK of a lease's renewal, which a server sends to everyone, and then
  forgets the lease at its end, and an ARP reply to everyone, which it
  finds out within a minute, as an entry of the ARP cache lasts no
  longer. The ACK of a renewal comes to the board's address, as its
  REQUEST has the address in `ciaddr` and the broadcast flag clear
  (RFC 2131 §4.1). A server or a relay that sends that ACK to everyone
  all the same is not heard, so the lease is not renewed, and is
  forgotten at its end, with the address kept. `DHCP` gets a new lease
  then.
- **The clocks.** The fine clock, `net_clock`, is the microsecond
  counter plus `0xFFC2F700`, so that it wraps 4 seconds after reset, and
  every run crosses a wrap. A deadline on it is due when the signed
  difference of the clock and the deadline is not negative. The poll
  checks the nearest deadline only while a flag says it is armed, so a
  stale one is never due. TCP's connections arm theirs (below), and
  so does the lease. The coarse clock is `arp_tick`, 2^20
  microseconds, about a second.
- **The random numbers** (issue #211). `net_random` gives the word at
  `0xFFFFFF52`, or the microseconds where that reads 0, as in `niceemu`
  with `--no-cycle-counter`, and `net_port` a port from 49152 to 65535
  of it. They give a TCP connection its initial sequence number, the
  ports of a DNS query and of `udp_open`, the first port of TCP, the ID
  of a DNS query, and, XOR the low word of the MAC address, DHCP's
  transaction number, so that two boards that start at once differ in
  it. The sequence number is the word alone, where RFC 6528 adds a
  clock to a keyed hash of the two addresses and the two ports, so
  that the numbers of two connections between the same addresses and
  ports grow from one to the next. Here they do not, and a peer that
  still keeps the first connection, in its TIME-WAIT, may pass over the
  SYN of the second, until a later try or the end of that wait. It
  matters little: `tcp_lport` takes the next local port for each
  `tcp_open`, so the same ports come again after 16384 connections, or
  by chance after a cold start. A connection that the board accepts is
  not concerned, as its peer picks the port, and so the station's own
  server of the debug link is not.
- **The lease** (issue #111). `net_dhcp` and `DHCP` keep the lease of
  the ACK: its server, the MAC address that the ACK came from, and T1,
  T2, and the end, options 58, 59, and 51, on the coarse clock. Without
  T1 and T2 they are half and 7/8 of the lease. A lease of
  `0xFFFFFFFF` is not kept. While the network is on, a housekeeping
  deadline on the fine clock stands for the next REQUEST, at most 2^30
  microseconds ahead, and the poll checks the coarse clock when it is
  due. From T1 a REQUEST goes to the server by unicast every 60 ticks,
  and from T2 it is broadcast, until the end. It comes from the board's
  address, with it in `ciaddr`, no options 50 and 54, and the broadcast
  flag clear (RFC 2131 §4.3.2). The poll gives a reply to the lease's
  transaction to `lease_reply` in `V_RXF`. An ACK starts the lease
  again, and writes `NET_IP` if its address is another. A NAK, or the
  end, forgets the lease, and the address stays. A REQUEST that is due
  while `net_dhcp` or `dns_lookup` waits goes a tick later, as they use
  `V_TXF`. `net_set`, `IP "A.B.C.D"`, and the cold start forget the
  lease.
- **DHCP in the background** (issue #126). The cold start begins it
  with `bg_start` when `NET_IP` is 0, with a transaction of its own.
  `getline_wait`, while it waits for the first key of a line, enables
  the port, polls with `V_NWAIT` at 68, and gives the frame to
  `bg_step`. `con_key` does the same at each call that finds no key,
  once without a wait, and BASIC calls it for the keys of its line and
  every 64 statements of a program, so the exchange goes on while a
  BASIC program runs too. `V_BSTATE` is the reply that it waits for,
  an OFFER or an ACK, and `V_BDUE` the time of the next DISCOVER on
  the fine clock,
  which waits `V_BWAIT` microseconds after it, doubled each time. It
  shares `dhcp_send`, `dhcp_parse`, and `dhcp_commit` with `net_dhcp`.
  An ACK sets the address and keeps the lease, and `bg_show` prints the
  line on the empty line after `READY.`, from the start of the cursor's
  row, so BASIC's line asks for it, with bit 1 of `con_key`'s flags,
  only while the cursor's line has no text. `IP`, `net_set`, and `net_dhcp` end it, and so
  does an address that a host writes, as `bg_step` stops when `NET_IP`
  is not 0.
- **DNS** (issue #111), `dns_lookup`, entry 25, builds its query in
  `V_TXF` at `0xFFFFF120`, the name packed from byte 56, with one
  question, type A, class IN, and RD set. Its ID, at `0xFFFFF388`, and
  its local port, 49152 to 65535 and not the endpoint's, come from
  `net_random` and `net_port` (the random numbers, above). The next hop's ARP, by `net_hop`, as `udp_send` finds it,
  writes only the first 11 words of `V_TXF`, below the message, so the
  name is checked and packed before the ARP, and a bad name sends
  nothing. The query goes again after 2 seconds, 3 times in all, with
  the same ID and port. `dns_parse` skips a name up to its 0 byte or its
  first compression pointer, which ends it: the names are never compared,
  so no pointer is followed, and a loop of pointers costs nothing.
- **TCP** (issue #111), `monitor_tcp.nasm`, entries 26 to 31, keeps
  each connection in the program's control block: 32 words, a check
  word first, then the rings, received and sent, packed 4 bytes to a
  word. `V_TCB` at `0xFFFFF3A0` has the plain address of each handle's
  block, 0 when it is free. A connection's one deadline, `CB_DUE`, is
  on the fine clock: the SYN's or a segment's timeout, or the end of
  FIN-WAIT-2. It is never later than the time to give up, so the
  connection ends in `E_TTIMEOUT` on time. `tcp_rearm` gives the poll
  the nearest deadline of all. A segment that wants an ACK sets a flag,
  and the poll sends one ACK for all of them, by `tcp_work`. The
  checksum of a segment's data is summed in a pass of its own over the
  ring, not as the bytes are copied, so the copy stays simple.
- **Listening.** A handle of `tcp_listen` has the flag `TF_PASSIVE`
  for its whole life, and waits in the state LISTEN. A SYN that fits no
  connection goes to the first handle in LISTEN on its port, which
  takes the peer's address and port, and the MAC address of the frame's
  source, so no ARP is sent. When the port has handles of `tcp_listen`,
  but none in LISTEN, the SYN is passed over, with no RST, and the peer
  sends it again. A failed handshake, by a RST, 15 seconds with no ACK,
  or a new IP address, goes through `tcp_fail`, which puts a handle in
  SYN-RECEIVED back in LISTEN, with the bytes that `tcp_send` took.
- **The identification** of each IPv4 packet sent, of UDP, DHCP, and
  DNS, counts up by one from the fine clock at the cold start, with the
  "don't fragment" bit clear (RFC 6864).
- `DHCP` (README.md, "The network") uses the frame routines, and
  `NTP` and TFTP the UDP entries, as a program does (#152), with their
  buffers at `V_TBUF`, which `udp_recv` fills a byte a word. `udp_send` calls `arp_resolve` for the MAC address of a
  datagram's host, or of the gateway. Programs do not call them: they
  have no entries, so their addresses change with every build.
  `test/arp.nasm` calls `arp_resolve` by its label, as `test/sd.nasm`
  calls the sector routines, as both are assembled after the monitor's
  sources (Building and testing below).

## The scrollback

The history is a ring of rows in the screen's memory, from the top of
the memory down to the end of the 20480 words of a picture of the chunky
mode or the bitmap mode, so that a picture leaves it (issue #204). A
picture of the high-resolution mode takes the history's words too (issue
#255). While the mode word shows that mode, `hist_check` says so, and
the monitor leaves those words alone: `mon_putc` keeps no row that
leaves the screen, and `scr_back` shows no history. A memory with room
for a picture has a mark, `HIST_MAGIC`, at `HIST_MARK`, `0xFFFF5000`,
below the history's last row, and `hist_check` empties the history when
the mark is gone. The mode word alone would not tell, as a program may
hide its picture before it ends. `mon_putc` calls `hist_check` before a
row goes into the history, and writes the mark with that row, and
`scr_back` calls it before it shows the history. So a picture that is
hidden keeps its words until a row leaves the screen. BASIC's
`GRAPHIC 3` clears the mark, also for a picture of a few pixels. On a
memory too small for a picture, the history goes down to the end of the
screen's 2560 words.
Before `mon_putc` moves the rows up, it copies row 0 into the ring. The
cold start finds the size of the memory from the display offset, which a
board keeps only in the bits that address the memory: 32768 words on the
MEGA65, with 153 rows of history, and 8192 on the Nexys4DDR, with 70, so
one ROM serves every board. `k` rows back is the display offset `size -
80k`, which wraps to row 0 of the screen. The cursor moves `k` rows down
the display with its row, and is off when that row is below the screen
(issue #173). The first key that scrolls back turns the ring so that its
newest row is the last of the memory. In `niceemu` the display offset is
plain memory, so all its bits are kept: the history has 153 rows there,
which `DUMP` and `--dump` read.

## The RAM under the ROM

A program is at `0x40000`, `PROGRAM`, which is the RAM's first word on
both boards, as the RAM repeats through the address space and the ROM
is in front of it at 0 alone (issue #238). So the words under the ROM
are the program's. A write to the ROM's addresses lands in them, and
the monitor writes there only what it puts back: the lock's write at
the end of `mon_reset` saves and restores the word at `0x40000`, and the
probe of `bas_load` the one under BASIC's last word. `bin_line` writes
from `0x40000` up to the TLS area below the stack's room, `0x5C800`, on
the MEGA65, whose ROM has the TLS image, and up to the stack's room,
`0x4DC00`, on the Nexys4DDR, and its 7th word is that end.

## The loader of BASIC

`monitor_basic.nasm` is the loader of BASIC's image from a card
(doc/BASIC_ROM.md, "The cold start"), `bas_load`, which `mon_reset`
calls before it locks BASIC's part and jumps to BASIC. It keeps no
list of the files: each choice lists the folders of both slots again,
and takes the highest key, the version and then the file's place,
below that of the file that failed. Its state is in the monitor's RAM
from `0xFFFFF400` to `0xFFFFF70D`, which nothing else uses: a line of
the file, the bytes of a read, an entry, the header, two names, the
keys, and `BL_BUSY`. It reads a line as `LOAD` does, and parses it with
`bin_parse`, which `bin_line` shares. The staging area is the
program's RAM from `0x40000`, `PROGRAM`, 65536 words, `COMP_END`: a
file's words, each as far from `PROGRAM` as its place in the ROM from 0,
and the RAM under the ROM that the copy writes. It is zeroed before each
file and after the last. A file may have a second part, BASIC's compiler
at `0xE000` (#279), as a flag of its header says. `bl_whole` then checks
its magic word, its key, which must be the one in BASIC's header, and its
checksum. The copy writes the compiler first, and BASIC from its end
down, so that its header comes last.

The loader does not load over a program. When the staging area is not
all zeros at its start, a host has loaded a program there while the
ROM was open: it stays, and the BASIC in the ROM runs it, when that
BASIC is whole, which `bl_whole` checks, by its header and its
checksum. `BL_BUSY` is not 0 while the staging area or the ROM has
part of a load. A reset keeps it, and the loader then zeroes the
staging area and loads again; a host's clear zeroes it.

## FAT32

`monitor_fat.nasm` is FAT32 (README.md, "Files"), in NICE assembly, as
all of the ROM is. The order of its sector writes is in its header, and
the tests pin it (The tests, below).

- **Entries.** The entries 9 to 15, 20, and 42 to 45 of the dispatch
  table jump to `fs_mount` to `fs_delete`, `fs_readname`, `fs_seek`,
  `fs_size`, `fs_chdir`, and `fs_cwd`. BASIC's `DIR`, `LOAD`, `SAVE`,
  `DELETE`, and `CD`, and its data files, are BASIC's, on these
  entries, as a program's files are. The monitor's TAB, in `con_getline` and `fs_complete`, entry
  40, calls `fat_complete` by its label. Each sets R6 to its body
  and goes to `fat_call`, which saves R7-R12 and SP, so the body uses
  every register; but `fs_cwd`, which copies the text and reads no
  card.
- **Errors.** A routine that meets an error jumps to `fat_fail` with
  the negative error in R1, which takes SP back to that of `fat_call`
  and returns R1 from the entry. So no routine checks the result of
  the one it called, and the state is as the error left it. An error
  of the SD controller other than 6, write-protected, and 7, a sector
  after the last, drops the mount and closes the files first (`chk`),
  as the card's state is not known: on the R3's slot 1, which has no
  card detect, a swapped card stays "ready" and times out until the
  next start-up. `fat_call` then runs the routine once more, with its
  R1-R4, when a mount stood and no file was open at the start, so the
  retry mounts again; with a file open, its handle is gone, and the
  error goes to the caller.
- **The current folder** (issue #217) is text in `CWD`, 256 words,
  its path inside `NICE`, a character a word, with no `/` at its start
  or its end, and empty for `NICE` itself. `path` walks its parts, each
  a directory, before those of a name with no leading `/`, with R5
  negative, so that a part that is not there, or is a file, is error
  -33 (`path_no`), and not the -21 or -22 of the name's own parts.
  `fs_chdir`, `chdir_b`, checks the new text's length, walks the path
  with `path` in mode 2, and only then writes the text: the path
  after the current text and a `/`, or in its place for a leading
  `/`. `..` alone, `chdir_up`, cuts the text at its last `/`, and
  reads no card. The entry `fs_mount` is `mount_b`, which clears the
  text when the system has the slot, and goes on into `mount`; the
  mounts of `mounted`, the ROM's own, come to `mount`, and keep it.
  It is text, and not the folder's cluster, as a cluster dies with
  the mount ([doc/SDCARD.md](../doc/SDCARD.md), "The file system").
- **The RAM.** The state is in the variables from `FAT_RAM`,
  `0xFFFFF880`, up to below the I/O page
  ([The monitor's RAM](#the-monitors-ram)): the mounted
  volume, the sector of the FAT in `FATBUF`, a sector `SEC`, the names
  `LNAME` and `WANT`, a character a word, the current folder's text,
  `CWD`, and the folder `DIRF` and the two files, each with its
  sector. Only the cold start clears it, with `fat_reset`, so a
  program's return keeps the mount, the open files, and the current
  folder.
- **The stack.** The entries run on the caller's stack. The deepest
  of the file entries, `fs_open` of a name down a path, takes 28 words
  of it with the return address, as measured in `niceemu`, the 6 that
  `fat_call` keeps for a retry among them. TAB, `fs_complete`, takes
  36 for a name down a path, and `fs_chdir` 29. A current folder adds
  nothing to them, as `path` keeps the name and its mode in `V_PNAME`
  and `V_PMODE`, and not on the stack, while it walks the folder's
  text.

## The monitor's RAM

The monitor's variables are in 3840 words at `0xFFFFF000`–`FEFF`
(`MON_RAM`), below the I/O page, and BASIC's in the 4K words below
them ([basic/INTERNALS.md](../basic/INTERNALS.md#basics-ram)). These
are all the words of the monitor's RAM, in the order of their
addresses. The authoritative list is the `.EQU`s of the sources, the
file of each word below, and this table follows them, which
`make -C monitor test` checks with `tools/ram_map.py`. A range is the
first word and the last. A word that shares the words of another, as
`V_F` shares `V_I`'s, follows it. The words marked — are not used.

| Address | Word | File | What |
|---|---|---|---|
| `0xFFFFF000` | `V_COL` | `monitor` | The cursor's column, 0 to 79 |
| `0xFFFFF001` | `V_ROW` | `monitor` | The cursor's row, 0 to `ROWS`-1 |
| `0xFFFFF002` | `V_COLOR` | `monitor` | The color of the characters put, bits 31..8 |
| `0xFFFFF003` | `V_OUT` | `monitor` | The outputs: bit 0 the line, bit 1 the screen |
| `0xFFFFF004` | `V_LINKS` | `monitor` | The rows that go on from the row above, bit r for row r (`scr_links`) |
| `0xFFFFF005` | `V_HSIZE` | `monitor` | The words of the screen's memory |
| `0xFFFFF006` | `V_HCAP` | `monitor` | The rows of the scrollback, after the words of a picture, `PIC_WORDS`, or the `ROWS` of the screen |
| `0xFFFFF007` | `V_HHEAD` | `monitor` | The slot of the next row, slot i at `SCREEN` + `V_HSIZE` - 80 (i + 1) |
| `0xFFFFF008` | `V_HCOUNT` | `monitor` | The rows kept, up to `V_HCAP` |
| `0xFFFFF009` | `V_BACK` | `monitor` | The rows shown back, 0 for the screen |
| `0xFFFFF00A` | `V_CTL` | `monitor` | `SCR_CTL` while the scrollback is shown |
| `0xFFFFF00B` | `V_WRAP` | `monitor` | The row that a wrap left the cursor in, until a character goes to a column 0, `scr_moveto` moves the cursor, or a program ends, or 0 |
| `0xFFFFF00C`–`F067` | — | | |
| `0xFFFFF068`–`F074` | `V_I` | `monitor` | The clock: the monitor's block of `common.nasm`'s conversions, 13 words (`CLK_WORDS`): the fields of a date and a time to set, and a 7th word |
| `0xFFFFF06E`–`F073` | `V_F` | `monitor` | In `V_I`, from its 7th word: the fields of the clock's time |
| `0xFFFFF074` | `V_DAYS` | `monitor` | In `V_I`: the time's days since 1970 |
| `0xFFFFF075`–`F0FF` | — | | |
| `0xFFFFF100`–`F10F` | `V_ARP` | `monitor` | The ARP cache, 4 entries (`ARP_SLOTS`) of an IP address, 0 for none, the MAC address as `E_MACH` and `E_MACL` have it, and the time of `arp_tick` it was learned |
| `0xFFFFF110` | `V_ARPNEXT` | `monitor` | The entry that `arp_learn` takes next, 4 times its number |
| `0xFFFFF111` | `V_XID` | `monitor` | DHCP: the transaction's number |
| `0xFFFFF112` | `V_DIP` | `monitor` | DHCP: the address of the OFFER or the ACK |
| `0xFFFFF113` | `V_DSRV` | `monitor` | DHCP: its server |
| `0xFFFFF114` | `V_DMASK` | `monitor` | DHCP: its mask |
| `0xFFFFF115` | `V_DGW` | `monitor` | DHCP: its gateway |
| `0xFFFFF116` | `V_PIP` | `monitor` | DHCP: the address of the last reply that `dhcp_parse` took |
| `0xFFFFF117` | `V_PSRV` | `monitor` | DHCP: its server |
| `0xFFFFF118` | `V_PMASK` | `monitor` | DHCP: its mask |
| `0xFFFFF119` | `V_PGW` | `monitor` | DHCP: its gateway |
| `0xFFFFF11A`–`F11F` | — | | |
| `0xFFFFF120`–`F17F` | `V_TXF` | `monitor` | A frame to send, from byte 2, as the send buffer has it, 96 words (`DHCP_WORDS`) |
| `0xFFFFF180`–`F2FB` | `V_RXF` | `monitor` | A frame received, from byte 2, as the queue's buffer has it, 380 words |
| `0xFFFFF2FC`–`F301` | — | | |
| `0xFFFFF302` | `V_MASK` | `monitor` | The network's mask, from DHCP, 0 for none |
| `0xFFFFF303` | `V_GW` | `monitor` | The network's gateway, 0 for none |
| `0xFFFFF304` | `V_UPORT` | `monitor` | The local port of the UDP endpoint, 0 while it is closed |
| `0xFFFFF305`–`F30F` | `V_UHDR` | `monitor` | `udp_send`: the headers, as the send buffer has them, 11 words (`UDP_HDR`) |
| `0xFFFFF310`–`F37F` | — | | |
| `0xFFFFF380` | `V_DNS` | `monitor` | The DNS server, from DHCP or `net_set`, 0 for none |
| `0xFFFFF381` | `V_ULEN` | `monitor` | The bytes of the datagram held for the endpoint at `V_RXF`, 0 for none |
| `0xFFFFF382` | `V_NWAIT` | `monitor` | The local UDP port of the ROM's own wait, whose frames `net_step` copies to `V_RXF`, 0 for none |
| `0xFFFFF383` | `V_NARM` | `monitor` | Not 0 while the nearest deadline, `V_NDUE`, is armed |
| `0xFFFFF384` | `V_NDUE` | `monitor` | The nearest deadline, on the fine clock of `net_clock` |
| `0xFFFFF385` | `V_IPID` | `monitor` | The identification of the next IPv4 packet sent, in bits 15..0 |
| `0xFFFFF386` | `V_DDNS` | `monitor` | DHCP: the DNS server of the OFFER or the ACK |
| `0xFFFFF387` | `V_PDNS` | `monitor` | DHCP: the DNS server of the last reply that `dhcp_parse` took |
| `0xFFFFF388` | `V_QID` | `monitor` | The ID of the query of `dns_lookup`, in bits 15..0; its port is `V_NWAIT` |
| `0xFFFFF389` | `V_TCPORT` | `monitor` | The local port of the last TCP connection opened |
| `0xFFFFF38A` | `V_SSHRAM` | `monitor_tls` | The address of the image in RAM that `ssh_image` took, 0 for none |
| `0xFFFFF38B` | `V_TCWORK` | `monitor` | Not 0 when a TCP connection may have something to send, for `net_step` |
| `0xFFFFF38C` | `V_SDATA` | `monitor` | The word of the queue's buffer where the data of the segment taken starts |
| `0xFFFFF38D`–`F38F` | — | | |
| `0xFFFFF390`–`F39F` | `V_NHDR` | `monitor` | The first 16 words of the frame at the head of the queue, from byte 2 (`NHDR_CHUNKS` of 8) |
| `0xFFFFF3A0`–`F3A4` | `V_TCB` | `monitor` | The plain address of each TCP handle's control block, 0 for a free one, 4 (`TCP_HANDLES`), and a word of 0 after them |
| `0xFFFFF3A5`–`F3A7` | — | | |
| `0xFFFFF3A8`–`F3AF` | `V_TCR` | `monitor` | A RST to a segment of no connection: words 3 to 7 as a control block has them |
| `0xFFFFF3B0`–`F3BE` | `V_TCH` | `monitor` | The headers of a TCP segment to send, as the send buffer has them, 15 words |
| `0xFFFFF3BF` | — | | |
| `0xFFFFF3C0` | `V_LEASE` | `monitor` | Not 0 while a DHCP lease is kept, which `net_poll` renews |
| `0xFFFFF3C1` | `V_LARM` | `monitor` | Not 0 while the lease's housekeeping deadline, `V_LDUE`, is armed |
| `0xFFFFF3C2` | `V_LDUE` | `monitor` | That deadline, on the fine clock of `net_clock` |
| `0xFFFFF3C3` | `V_LNEXT` | `monitor` | The lease's next REQUEST, on the coarse clock of `arp_tick` |
| `0xFFFFF3C4` | `V_LT2` | `monitor` | The lease's T2, from which the REQUESTs are broadcast |
| `0xFFFFF3C5` | `V_LEXP` | `monitor` | The lease's end |
| `0xFFFFF3C6` | `V_LSRV` | `monitor` | The lease's server |
| `0xFFFFF3C7` | `V_LMACH` | `monitor` | The server's MAC address, as `E_MACH` has it |
| `0xFFFFF3C8` | `V_LMACL` | `monitor` | And as `E_MACL` has it |
| `0xFFFFF3C9` | `V_PLEASE` | `monitor` | DHCP, of the last reply that `dhcp_parse` took: the lease, option 51 |
| `0xFFFFF3CA` | `V_PT1` | `monitor` | Its T1, option 58, in seconds, 0 without it |
| `0xFFFFF3CB` | `V_PT2` | `monitor` | Its T2, option 59, in seconds, 0 without it |
| `0xFFFFF3CC` | `V_PMACH` | `monitor` | The MAC address that its frame came from, as `E_MACH` has it |
| `0xFFFFF3CD` | `V_PMACL` | `monitor` | And as `E_MACL` has it |
| `0xFFFFF3CE` | `V_BSTATE` | `monitor` | DHCP in the background: the reply it waits for, `DHCP_OFFER` or `DHCP_ACK`, 0 for none |
| `0xFFFFF3CF` | `V_BDUE` | `monitor` | When it sends the next DISCOVER, on the fine clock of `net_clock` |
| `0xFFFFF3D0` | `V_BWAIT` | `monitor` | The microseconds it waits after that one |
| `0xFFFFF3D1` | `V_NTP` | `monitor` | The NTP server, the first of DHCP's option 42, 0 for none |
| `0xFFFFF3D2` | `V_DNTP` | `monitor` | DHCP: the NTP server of the OFFER or the ACK |
| `0xFFFFF3D3` | `V_PNTP` | `monitor` | DHCP: the NTP server of the last reply that `dhcp_parse` took |
| `0xFFFFF3D4`–`F3FF` | — | | |
| `0xFFFFF400`–`F44C` | `BL_LINE` | `monitor_basic` | The loader of BASIC: a line of the file, one character a word, 76 (`BL_LMAX`) and a 0 word |
| `0xFFFFF44D`–`F45F` | — | | |
| `0xFFFFF460`–`F4DF` | `BL_BUF` | `monitor_basic` | The bytes of `fs_read`, one a word, 128 words (`BL_BUFN`) |
| `0xFFFFF4E0`–`F4E3` | `BL_ENT` | `monitor_basic` | An entry of `fs_readname` |
| `0xFFFFF4E4`–`F4EF` | `BL_HDR` | `monitor_basic` | The header of a file, 12 words (`BAS_H_WORDS`) |
| `0xFFFFF4F0`–`F4FF` | — | | |
| `0xFFFFF500`–`F5FF` | `BL_NAME` | `monitor_basic` | The name of an entry |
| `0xFFFFF600`–`F6FF` | `BL_BEST` | `monitor_basic` | The name of the file chosen |
| `0xFFFFF700` | `BL_H` | `monitor_basic` | The handle of the file read |
| `0xFFFFF701` | `BL_N` | `monitor_basic` | The bytes of `BL_BUF` left |
| `0xFFFFF702` | `BL_P` | `monitor_basic` | The next of them |
| `0xFFFFF703` | `BL_DIR` | `monitor_basic` | The handle of the folder |
| `0xFFFFF704` | `BL_SLOT` | `monitor_basic` | The slot listed |
| `0xFFFFF705` | `BL_ORD` | `monitor_basic` | The ordinal of the entry |
| `0xFFFFF706` | `BL_TRIED` | `monitor_basic` | Not 0 once a file failed, whose key follows |
| `0xFFFFF707` | `BL_LV` | `monitor_basic` | The failed file's version |
| `0xFFFFF708` | `BL_LO` | `monitor_basic` | The failed file's ordinal |
| `0xFFFFF709` | `BL_FOUND` | `monitor_basic` | Not 0 when a file was chosen, whose key follows |
| `0xFFFFF70A` | `BL_BV` | `monitor_basic` | The chosen file's version |
| `0xFFFFF70B` | `BL_BO` | `monitor_basic` | The chosen file's ordinal |
| `0xFFFFF70C` | `BL_BSLOT` | `monitor_basic` | The chosen file's slot |
| `0xFFFFF70D` | `BL_BUSY` | `monitor_basic` | Not 0 while the staging area or the ROM has part of a load |
| `0xFFFFF70E`–`F87F` | — | | |
| `0xFFFFF880`–`FEFF` | `FAT_RAM` | `monitor` | Over `CWD` to `V_T`: FAT32's state, which `fat_reset` clears at the cold start |
| `0xFFFFF880`–`F97F` | `CWD` | `monitor` | The current folder's path inside `FOLDER`, a character a word, up to a 0 word, with no `/` at its start or its end, and empty for `FOLDER` itself (#217) |
| `0xFFFFF980` | `V_MOUNTED` | `monitor` | Not 0 while a card is mounted, in the slot `V_SLOT` |
| `0xFFFFF981` | `V_EVER` | `monitor` | Not 0 once a mount was tried since the cold start |
| `0xFFFFF982` | `V_SLOT` | `monitor` | The slot of the mount |
| `0xFFFFF983` | `V_FAT` | `monitor` | The first sector of the first FAT |
| `0xFFFFF984` | `V_DATA` | `monitor` | The first sector of cluster 2 |
| `0xFFFFF985` | `V_BYTES` | `monitor` | The bytes of a cluster, 512 << `V_LOG` |
| `0xFFFFF986` | `V_LOG` | `monitor` | log2 of the sectors of a cluster |
| `0xFFFFF987` | `V_ROOT` | `monitor` | The first cluster of the root directory |
| `0xFFFFF988` | `V_DIR` | `monitor` | The first cluster of the folder `FOLDER` |
| `0xFFFFF989` | `V_TOP` | `monitor` | The cluster after the last |
| `0xFFFFF98A` | `V_NFATS` | `monitor` | The copies of the FAT |
| `0xFFFFF98B` | `V_FATSZ` | `monitor` | The sectors of each |
| `0xFFFFF98C` | `V_END` | `monitor` | The sector after the partition |
| `0xFFFFF98D` | `V_FSINFO` | `monitor` | The sector of FSInfo, 0 for none |
| `0xFFFFF98E` | `V_HINT` | `monitor` | The cluster to search for a free one from, 0 for FSInfo's |
| `0xFFFFF98F` | `V_UNKNOWN` | `monitor` | Not 0 once FSInfo's free count is unknown since the mount |
| `0xFFFFF990` | `V_CHANGED` | `monitor` | Not 0 once the FAT changed since FSInfo was written |
| `0xFFFFF991` | `V_FATLBA` | `monitor` | The sector in `FATBUF`, ~0 for none |
| `0xFFFFF992` | `V_FSP` | `monitor` | SP in a file entry, where an error goes back to |
| `0xFFFFF993` | `V_LASCII` | `monitor` | 0 when `LNAME` has a ? for a character outside ASCII |
| `0xFFFFF994` | `V_WLEN` | `monitor` | The characters in `WANT` |
| `0xFFFFF995` | `V_BYLONG` | `monitor` | Not 0 when `find` matches long names too |
| `0xFFFFF996`–`F998` | `V_N` | `monitor` | An 8.3 name, as an entry's first 11 bytes, 0 for none |
| `0xFFFFF999` | `V_LOWER` | `monitor` | The lower-case flags of its byte 12 |
| `0xFFFFF99A` | `V_NL` | `monitor` | The long-name entries of a new one |
| `0xFFFFF99B` | `V_FOLD` | `monitor` | The first cluster of the folder of a name's last part, which `path` walks to from `V_DIR` |
| `0xFFFFF99C` | `V_PNAME` | `monitor` | `path`'s name and its mode, while it walks the current folder's text, |
| `0xFFFFF99D` | `V_PMODE` | `monitor` | kept here, and not on the stack, which the entries take no more of for it |
| `0xFFFFF99E`–`F9AF` | — | | |
| `0xFFFFF9B0`–`FA2F` | `FATBUF` | `monitor` | A sector of the FAT, 128 words |
| `0xFFFFFA30`–`FB2F` | `SEC` | `monitor` | A sector for FSInfo, an entry, or zeros, and TAB's and `LOAD`'s line, 256 words |
| `0xFFFFFB30`–`FC2F` | `LNAME` | `monitor` | The name of the entry found last, a character a word, up to a 0 |
| `0xFFFFFC30`–`FD2F` | `WANT` | `monitor` | The name sought, a character a word |
| `0xFFFFFD30`–`FDBA` | `DIRF` | `monitor` | The folder that lookups and TAB read, a file structure of 139 words (`F_WORDS`) |
| `0xFFFFFDBB`–`FE45` | `FILE0` | `monitor` | The file of handle 0, a file structure |
| `0xFFFFFE46`–`FED0` | `FILE1` | `monitor` | The file of handle 1, a file structure |
| `0xFFFFFED1`–`FEDF` | — | | |
| `0xFFFFFEE0`–`FEF7` | `V_T` | `monitor` | TAB's state: the cursor, the end, the start typed and its length, the quote, the matches and their shared start, and the folder's part |
| `0xFFFFFEF8`–`FEFF` | — | | |

A file structure is the fields `F_POS` to `F_LFN` of
`monitor_fat.nasm`, 11 words, and the sector at `F_BUF`, 128 words.

## The ROM's words

The ROM's image is three images, assembled apart (#152): the monitor's
from 0, BASIC's from `0x2800`, `BASIC_BASE` of `common.nasm`, both to
`0x7FFF`, and the TLS image's from `0x8000`, `TLS_BASE`, to `0xDFFF`, which
only the MEGA65's ROM of 64K words has. BASIC's image has a second part,
the compiler of `COMPILE`, from `0xE000`, `COMP_BASE`, to `0xFFFF`, in that
ROM alone too (#279) ([tls/README.md](../tls/README.md#its-words)
counts its words). The demo is not in it: it is a program,
`demo.bin`, whose words
[demo/README.md](../demo/README.md#its-words) counts.

<!-- romsize layout -->
| Part | Address | Words |
|---|---|---:|
| The monitor | `0x0000`–`0x1FDC` | 8157 |
| Free | `0x1FDD`–`0x27FF` | 2083 |
| BASIC | `0x2800`–`0x77DF` | 20448 |
| Free | `0x77E0`–`0x7FFF` | 2080 |
| TLS, the MEGA65's alone | `0x8000`–`0xAD4A` | 11595 |
| Free | `0xAD4B`–`0xDFFF` | 12981 |
| BASIC's compiler, the MEGA65's alone | `0xE000`–`0xEB2A` | 2859 |
| Free | `0xEB2B`–`0xFFFF` | 5333 |
<!-- /romsize layout -->

The monitor's words, by the source they come from, in the order
the Makefile joins them. The column "Text" counts the words of the
texts, which are part of "Words". They are packed, four characters a
word, with `.ASCII_B`, and a `.DAT 0` after a text whose length is a
multiple of 4 ends it (#131), which `test/texts.py` checks whenever the
ROM is built:

<!-- romsize monitor -->
| Source | What it is | Words | Text |
|---|---|---:|---:|
| `monitor.nasm` | The dispatch table, the HAL, and the cold start | 851 | 0 |
| `monitor_sd.nasm` | The sector routines | 48 | 0 |
| `monitor_fat.nasm` | FAT32, the file entries, and TAB | 2062 | 0 |
| `monitor_eth.nasm` | The network, and its entries | 1538 | 10 |
| `monitor_tcp.nasm` | TCP | 1588 | 0 |
| `monitor_clock.nasm` | The clock: `clock_set`, the dates of files, and the real-time clock | 220 | 0 |
| `monitor_basic.nasm` | The loader of BASIC's image from a card | 544 | 51 |
| `monitor_tls.nasm` | The entries of TLS, which go to the TLS image | 116 | 0 |
| `monitor_http.nasm` | The HTTP client | 861 | 37 |
| `common.nasm` | What the images share: texts, IP addresses, and dates | 152 | 3 |
| `monlib.nasm` | The routines that programs join, in BASIC's image without `_io_gets` | 171 | 0 |
| `mon.nasm` | Of the stubs of the entries, that of `mon_putc` alone | 1 | 0 |
| `build/folder.nasm` | The folder's name | 3 | 3 |
| `build/version_test.nasm` | The version in the banner, the tests' `V9.9` | 2 | 2 |
| In all | | 8157 | 106 |
<!-- /romsize monitor -->


- `build/folder.nasm` is the folder's 8.3 name, of 11 characters, and
  the version always ends with a `.DAT 0`, as the Makefile does not
  count its characters.
- The version is that of the tests, `V9.9`, so that the tables do not
  change with every commit. A release's version, such as `V4.1`, has
  as many words.

### Keeping the tables

`tools/romsize.py` writes the tables above, and BASIC's in
[basic/README.md](../basic/README.md#its-words). It joins the sources as
the Makefiles do, with a label in front of each part and of each
run of texts, assembles them with `niceasm.py --symbols`, and
takes each part's words from the labels' addresses. The words it
assembles must be those of the build, so a label never moves one.
`make -C monitor test` checks the tables of the ROM, the monitor, and BASIC,
and `make -C demo test` the demo's, in `demo/README.md`. Each fails when
a table differs from the build. `make romsize` writes the new tables.

## Building and testing

### What the build needs

- **For the monitor:** Python 3, for nice_cpu's assembler. The ROM is
  assembly only, so a bitstream with the monitor in its ROM needs no
  more.
- **For the tests:** nice_cpu's `niceemu`; `mkfs.fat`, `sfdisk`, and
  mtools, from the `dosfstools`, `fdisk`, and `mtools` packages on
  Debian and Ubuntu, for the images of the SD cards; and clang with the
  wasm32 target, `wasm-ld`, and `llvm-ar`, from the `clang`, `lld`, and
  `llvm` packages, for the test programs in C.

### The build

The ROM is three images, assembled apart (#152), which `../rom.mk` joins
into `build/rom.bin` at the top, with `make rom`: the monitor's,
`build/monitor_image.bin`, which `make -C monitor` writes, at 0,
BASIC's, `../basic/build/basic_image.bin`, which `make -C ../basic`
writes, at `0x2800`, with its compiler at `0xE000`, and the TLS image, `../tls/build/tls_image.bin`,
which `make -C ../tls` writes, at `0x8000`
([tls/README.md](../tls/README.md#build-and-tests)). `rom.mk` has the sources
of all three, `VERSION`, and
`FOLDER`, which the top Makefile passes on to them. The assembler
has no include, so each Makefile joins the sources of its image with
`cat` and assembles the result with `niceasm`. The monitor's, in this
order:

1. `monitor.nasm`, `monitor_sd.nasm`, `monitor_fat.nasm`,
   `monitor_eth.nasm`, `monitor_tcp.nasm`, `monitor_clock.nasm`,
   `monitor_basic.nasm`, `monitor_tls.nasm`, `monitor_http.nasm`,
   `common.nasm`, `monlib.nasm`, and the
   monitor's part of `mon.nasm`.
2. `build/folder.nasm`, the card's folder (README.md, "Files"), as an
   8.3 name.
3. `build/version.nasm`, which defines `VERSION`, the text of the
   banner and of DHCP's request: `git describe` of the tree, or the
   `VERSION=` of the command line.

BASIC's, in this order:

1. `../basic/basic.nasm`, which starts with the two vectors at
   `0x2800`, `basic_expr.nasm`, `basic_prog.nasm`, `basic_cmd.nasm`,
   `basic_net.nasm`, `basic_time.nasm`, `basic_dis.nasm`,
   `basic_edit.nasm`, `basic_str.nasm`, `basic_struct.nasm`,
   `basic_mach.nasm`, `basic_trap.nasm`, `basic_snd.nasm`,
   `basic_file.nasm`, `basic_dbg.nasm`, and `basic_comp.nasm`, then
   `common.nasm`, and BASIC's parts of `monlib.nasm` and `mon.nasm`.
2. `../basic/build/basic_help.nasm`, the lines of `HELP`, which
   `tools/basic_help.py` encodes from `../basic/help.txt`
   ([basic/README.md](../basic/README.md#building)).
3. `../basic/build/basic_folder.nasm`, the texts with the folder's name,
   of `DIR` and of error 29.
4. `../basic/build/version.nasm`.

A program joins `monlib.nasm` and `mon.nasm` whole. An image joins the
part of each that it calls, the lines up to the comment "The ROM's part
ends here", which `rom.mk` copies to `build/rom/` of the image. Of
`mon.nasm` that is the names of the entries and the stub `_mon_putc`,
which the routines of `monlib.nasm` call, and none of the other stubs,
as an image calls the entries by their addresses. Of `monlib.nasm` it
is all but `_io_gets`, which BASIC does not call. The monitor joins
`monlib.nasm` whole, as `con_getline` is `_io_gets`.

The generated files are written only when they change, so that the
ROM, and a bitstream with it, is not built again for nothing. The build
fails if the monitor reaches `0x2800`, or BASIC `ROM_END`, `0x8000`, or
its compiler the ROM's end. Neither image has a label of the other, so a use of
one in the other fails the assembly: BASIC calls the monitor through the
entries of `mon.nasm` alone, and the monitor jumps to BASIC through its
vectors, `BAS_COLD` and `BAS_WARM` of `common.nasm`, alone. Each side has a RAM
of its own: the monitor's at `0xFFFFF000` (`monitor.nasm`), and
BASIC's 4K words below it at `0xFFFFE000` (`basic.nasm`), where the
stack starts (`STACK`, `common.nasm`). The conversions of dates in
`common.nasm` work on a block of the caller's, whose address is in R8,
so that each side has its own.

### The tests

`make -C monitor test` runs the tests of the monitor's code in
`niceemu`, with no board: the HAL, the line, the scrollback, TAB, the
cards and FAT32, the network, TCP, and the clock. `make -C ../basic
test` runs those of BASIC's statements ([basic/README.md](../basic/README.md)).
Both run the ROM of the tests, `../build/rom_test.bin`, which joins the
images of the tests, with the version `V9.9`, so that the expected
output does not change with every commit. The tests of FAT32 type
BASIC's `DIR`, `LOAD`, `SAVE`, and `DELETE`, but they are here, as they
test FAT32. The test needs `FOLDER=NICE`, the default. It has these
steps, side by side with `make -C monitor -j test`, and
`make -C monitor test-fatw` runs the test `fatw` alone:

1. **The layout.** nice_cpu's `nicefmt` checks the sources and the
   tests' `.nasm` files. `tools/ram_map.py` checks the table of
   [the monitor's RAM](#the-monitors-ram) against the `.EQU`s of the
   sources: each word of the RAM has a row with its address and its
   file, and the rows cover its 3840 words with no gap and no
   overlap.
2. **The scrollback.** `test/ring.py` checks the ring of the history at
   three sizes of the screen's memory: 32768 words, as in `niceemu` and
   on the MEGA65, with 153 rows after a picture's words, 8192, as on
   the Nexys4DDR, with 70, and 4096, the fewest that a board can have,
   with room for 19 rows. With 32768 words, it checks that BASIC's
   pictures leave the history, but for those of the high-resolution
   mode, which empty it, and that such a picture, once hidden, keeps its
   words until a row leaves the screen. For each size, it checks that
   such a picture keeps its words below the text's while it shows,
   through rows that scroll, `CLS`, and Page Up at `INPUT`. And
   it reads the
   rows a board would show from a dump of the memory, and compares
   them with the console output. It does this
   with the history partly filled and gone round, and after Page Up, Page
   Down, and a key that shows the screen again. It does it too with the
   cursor keys of BASIC's editor, which move the history a row at a
   time from the top row (issue #173).
3. **DHCP.** `test/dhcp.py` runs `DHCP` with `--step-time`, so that
   each run takes the same steps. A first run with no server gives the
   transaction's number. Then it builds the OFFER and the ACK, among
   frames that are not for the monitor, an OFFER without an address, and
   a NAK. Two more runs call `net_dhcp`, entry 23, from
   `test/netdhcp.nasm`, with the endpoint open: with no server, and with
   one, and an ARP reply that is learned while it waits. It compares the
   output and the frames sent with `test/dhcp.expected`, and checks the
   IPv4 checksums, the identification, which counts up by one, and that
   DF is clear. The transaction, the identification, and the checksum
   change with the steps of the code, so the expected file has them as
   `xx`, `ii`, and `cc`.
   `test/bgdhcp.py` runs the monitor with no input, so that `getline`
   waits and carries DHCP on in the background: the times of the
   DISCOVERs, an `IP` that ends it, an OFFER and an ACK, with the line
   shown after `READY.` and the lease's first REQUEST at T1, and a NAK.
4. **DNS.** `test/dns.py` runs `test/dns.nasm`, which calls
   `dns_lookup` with its names packed from an odd byte, under the
   monitor with `--step-time`. A query's ID and port change with the
   steps of the code, so the script learns them from a run, adds the
   answer after the frame of the query, and runs again, until every
   frame that wants an answer has one; a run stops after a million
   steps, doubled while no new frame comes, so the runs take about 2
   seconds in all. It covers a dotted address, each error, names too
   long and with empty labels, datagrams that are passed over, CNAMEs,
   compression pointers, a loop of them, records of other types and
   classes, an answer cut short, a second query, the gateway, no answer
   to ARP, and no answer. It compares the output and the frames sent
   with `test/dns.expected`, with the ID and the port as `qq` and `pp`.
5. **The lease.** `test/lease.py` runs `test/lease.nasm`, which takes
   a lease with `net_dhcp`, opens the endpoint, and polls, under the
   monitor with `--step-time`. Between its polls it writes the time to
   the next one to `TIME_SKIP`, `0xFFFFFF5F`, so minutes of the clock
   take a second, and notes when a frame goes.
   The script answers the frames of a run, and runs it again, until no
   new answer is needed. It covers the REQUESTs by unicast from T1 and
   broadcast from T2, 60 ticks apart, the lease's end, an ACK that
   starts the lease again, an ACK of another address, a NAK, a T1 past
   the housekeeping deadline, and a lease forever.
6. **The real-time clock.** `test/rtc.py` starts the monitor on the
   words of an I2C master, which are memory in `niceemu`: a status that
   says that a master is present, and data that are the registers of the
   R6's real-time clock. With `--step-time` the clock is not set, so the
   cold start reads them, and `TIME` shows the result. It covers dates
   and times that the chip holds, the chip's flags that say that it lost
   its time, no master, a digit over 9 in each register, and numbers
   that are no date or time. Then it types `TIME` with a date and a
   time, and checks the master's command: left alone without a master,
   and in a year that the chip does not hold. A cold start with the
   clock set leaves it alone. The R3's chip is read only when the R6's
   does not answer, which memory cannot do, so the script then runs
   `niceemu --link` with `--no-cycle-counter`, so that the clock's words
   are memory too. A watchpoint stops the core at each command of the
   master, and the script answers it as the R6's chip, the R3's, or no
   chip would. It checks the transactions, and the seconds and the
   microseconds that the cold start writes: the R3's chip in 24-hour and
   12-hour mode, its flag that says that it lost its time, digits over
   9, and no chip at all. Then it types `TIME`, and checks each
   transaction with its data, for each chip.
7. **The suites of FAT32.** `test/fat_runs.py` runs the suites of
   `FAT_SUITES`, each a few runs of the monitor with `--step-time` on
   copies of the cards below, and compares each with
   `test/SUITE.expected`. A run types its input, and may run a program
   that `test/fat_tool.py` builds from a file of `fs_*` calls,
   `test/SUITE.ops`: its output has each call with its arguments and its
   result. Then it shows what each card holds that its image did not
   (`fat_tool.py diff`, below), and, for some runs, `fsck.fat -n` and
   the order of the sector writes (`fat_tool.py order`). The runs that
   check the fixes of issue #151 name it and the item, B1 to B9, in
   their titles and the `.ops` files.
   The suites are in the table below the next one.
8. **The runs.** The monitor runs once for each test below, with its
   keystrokes from an input file that ends with `HALT`, so that the run
   halts. Some runs add a program at `0x40000`, SD card images, or
   Ethernet frames.

Each run's console output, a few memory words, and the screen are
compared with `test/NAME.expected`:

| Test | What runs | What it checks |
|---|---|---|
| `scroll` | The monitor alone | 448 rows of `DUMP`, which go round the history, and Page Up and Page Down. |
| `sd_write` | `test/sd.nasm`, with a card of 4 sectors in slot 0 and none in slot 1 | `sd_init`, `sd_read`, and `sd_write`: the empty slot, a sector read and written, and the sector past the end. The card must then equal the image of `test/sd_image.py --written`. |
| `arp` | `test/arp.nasm`, with the frames of `test/arp.eth` | `arp_resolve`: a reply after other frames, the cache, no reply, an entry aged out, and the cache filled and gone round. The frames sent are compared too. |
| `udp` | `test/udp.nasm`, with the frames of `test/udp.eth` | The UDP entries: each error, a datagram sent after ARP, a broadcast, datagrams received among other frames, one cut short, and one sent through the gateway. The frames sent are compared too. |
| `nobc` | `test/nobc.nasm`, with the frames of `test/nobc.eth` | Bit 3 of `ETH_CSR`, "no broadcasts", with a TCP handle open, with the UDP endpoint open too, and after each is closed, a broadcast kept out and not counted, and 20 frames that wait, taken in order by two polls. |
| `net` | `test/net.nasm`, with the frames of `test/net.eth` | The poll and the IP settings of issue #111: `net_config` at a word-window address and a plain one, `net_set`, `net_poll`, a datagram held, at which the poll stops, the next one read by the next `udp_recv`, and one dropped by another entry's poll while one is held, an ARP reply learned in place, so that no request goes, and one that waits behind a datagram held, so that a request goes, a TCP segment released, and a deadline armed, not due, and due. The frames sent are compared too. |
| `fpu` | `test/fpu.nasm` | The FPU and the sound at a program's end (issues #141 and #176): each run leaves 10 values and the four flags on the FPU, and 5 samples in the sample player's FIFO, stopped, and the next one, after a return, `mon_exit`, or a jump to 0, the cold start, finds the FPU empty with no flag, and the player empty with its rate 0. |
| `fs` | `test/fs.nasm`, with FAT images in both slots | The file entries, through `mon.nasm`'s stubs: handles, reads across the fragments of a file and at its end, the folder's entries, mounts, each error a program can cause, and `fs_readname`'s long name and 8.3 name in lower case, and a file opened by its long name. |
| `fsw` | `test/fsw.nasm`, with a copy of the card with partitions, one file read-only, and a write-protected card | The entries that write: a file written in pieces across clusters and read back, truncated, a file of ten clusters, deletions, one of a long name, a folder that grows a cluster, a mount that drops an open file, and each error. |
| `hal17` | `test/hal17.nasm`, with `ab` typed after `SYS`, and `super.img` | The entries of table 1.7, through `mon.nasm`'s stubs: `mon_build`'s text, `con_key` with a wait, without, and with no key, `scr_back` back, forward, and past either end after 40 rows, and `fs_complete` on a line, plainly and through the word window, as a C stub calls it. |
| `hal18` | `test/hal18.nasm` | The entry of table 1.8, `scr_links`, through `mon.nasm`'s stub: the word after `scr_cls`, after a wrap, a CR LF, a wrap and a LF at the last row, which scroll, and a TAB at its last column, the bits that a write drops, and a row written again from its column 0, after `scr_moveto` and after a CR, which is a line of its own, where one written from column 1, or right after a wrap, is not; after a wrap and `scr_moveto` to where it left the cursor, it is one too. |
| `links` | `test/links.nasm`, three programs that `SYS` runs | The word of `scr_links` after a program, as `DUMP` shows it: kept after one that wraps a line and returns, 0 after one that moves the cursor through its registers, and 0 after one whose wrap left the cursor at the start of the row where the status goes. |
| `hal16` | `test/hal16.nasm`, with a line typed after `SYS` | The entries of table 1.6, through `mon.nasm`'s stubs: `con_getline` with a DEL, a full line, and TAB with no card, `bin_line`'s results and counts, `clock_set` and the clock it set, `net_servers` with none, and `mon_restore` after a program that stopped the cursor, set F1, F0, and U of the SR, and moved the cursor off the screen. |
| `fat` | The monitor, with FAT images in both slots | `DIR` and `LOAD`: the fragmented `FRAG.BIN`, a text file, bad arguments, and `HELLO.BIN` loaded and run. |
| `fatw` | The monitor, with a copy of the card without partitions, and one that a write fills | `SAVE`, `LOAD`, `DIR`, and `DELETE`: a program saved and loaded back, a file truncated and deleted, bad arguments, and a full card, error 30, which has room again after `DELETE`. |
| `fatl` | The monitor, with `lfn.img`, long names that mtools wrote | `DIR` and `LOAD` by long names, in quotes and in either case, and by 8.3 names: a long name with a blank, one in mixed case, one of 255 characters, one outside ASCII, an 8.3 name with the lower-case flags, sets of long-name entries across a sector and across a cluster, and one with a wrong checksum, which only its 8.3 name reaches. |
| `tab` | The monitor, with `lfn.img` | TAB in the line: a unique name with an opening quote, with BS, and in quotes; a shared start, a TAB that lists, and the case of the card's name; nothing in the keyword, with no match, for a name outside ASCII, for a directory, for a name that does not fit, and with no card. |
| `fatlw` | The monitor, with a copy of `lfn.img` | `SAVE` of long names: the aliases with no tail, `~1`, and `~3`, by the 8.3 names that mtools left, a name in lower case with byte 12's flags, a truncation by the 8.3 name, names that are not valid, and a long name in the run of entries that two deletions freed; `fsck.fat -n`, `mdir`, and `mtype` check the card. |
| `fatbad` | The monitor, with a FAT16 card and an exFAT card | `DIR` rejects each. |
| `fat1` | The monitor, with no card in slot 0 | `DIR` mounts slot 1. |
| `fatnone` | The monitor, with a card without the folder `NICE`, and one whose `NICE` is a file | `DIR` and `LOAD` fail with error 29. |
| `clock` | The monitor, with `--no-cycle-counter`, so that the clock's words are memory, set to a time with 999999 microseconds, and a copy of the card without partitions | The dates and the times of `SAVE` to the hundredths, which `test/fat_check.py --stamps` shows: the most hundredths, 0, the first second of 1980, and the fixed date before it; and the clock's words that `TIME` writes. |
| `clockpast` | The same, with 2^32 seconds | `TIME` shows that the clock is past 2106, and `SAVE` writes the fixed date. |
| `hello` | `test/hello.nasm`, under nice_cpu's `start_mon.nasm` | A program in assembly, run with `SYS 0x40000`, that returns to the monitor. |
| `reset` | The same | `SYS 0`, the cold start, and `SYS 0x40000` again. |
| `hello_c` | `test/hello.c`, built with `nicebuild.py --monitor --asm mon.nasm` | A program in C. |

`sd_write`, `arp`, `udp`, and `net` call the monitor's routines or
reach its variables by their labels, so they are assembled after the
monitor's sources, and only their words from `0x40000` are kept. `fs`,
`fsw`, `hello`, and `hello_c` call the entries through `mon.nasm`'s
stubs, as any program does, and so do `udp` and `net`. `arp`, `udp`, and
`net` run with `--step-time`, as their timeouts count steps, and
`fsw`, `fatw`, and `fatlw` too, so that the clock starts at 0,
not set, and counts the same each time, and the files they write have
the fixed date, 2026-01-01 at 00:00:00. `clock` and `clockpast` run with
`--no-cycle-counter`, so that their clock stands still.

A test that writes to a card, `fsw`, `fatw`, `fatlw`, `clock`, and
`clockpast`, runs on a fresh copy of its image, and its output ends
with what each card holds that the image did not, from `test/fat_tool.py
diff`, and the order of the sector writes, from a second run with `-t`
and `test/fat_tool.py order`. The card is so checked byte for byte:
every byte that differs is shown, decoded, and every other byte is the
image's. `fsw`'s slot 1 is write-protected, and is
compared with `cmp`.

The suites of `test/fat_runs.py`, step 7:

| Suite | What it checks |
|---|---|
| `fatstate` | What `SYS 0` and a program's return keep: a handle across the cold start, both handles left open, so that `LOAD`, `SAVE`, and `DIR` give error 23 while TAB works, the mount of slot 1 forgotten, and `DIR 0`, which mounts again and closes a program's handle. |
| `fatload` | `LOAD`'s lines (`lines.img`): CR LF, blank lines only, a chain cut after its second cluster, whose summary comes before the error, and lines of every kind, with bytes that are not printable ASCII and blanks and text after 76 characters, and the words of `V_LSTATS`. |
| `fattab` | TAB: after a quote, in either case, an alias, words after blanks and strings, a list of 23 names; with slot 1 mounted (`tab1.img`), a directory, with a `/`, names that end at the line's end or past it, and a list of 36 names, more than the screen's 32 rows; and after `SAVE` and `DELETE` (issue #145). And in the current folder, after `CD`: a file and a folder of it, a name of `NICE` after a `/`, and nothing on a card without the folder (`path.img` and `cwd.img`, issue #217). |
| `fatdrop` | The mount dropped under open files when `SD_SELECT` changes, and `fs_mount` under a file open to write. |
| `fatchain` | Damaged chains (`chains.img`): a chain cut, a size past the chain, cluster 0, the last cluster, one past it, a bad mark, a loop; their reads, deletes, and a `SAVE` over one. |
| `fatlfn` | Long names of 13 and 26 characters; damaged entries (`lfnx.img`): 0x05, orphans, a label, a broken set, a name of 256 characters; and deletes of long names across a sector and a cluster. |
| `fatmount` | `DIR` of 31 cards that are not FAT32 or are damaged (`m_*.img`), each check of the MBR and the boot sector, the bounds of FAT12, FAT16, and FAT32, FATs whose count of entries wraps to 0, an empty folder, a folder whose chain breaks, no card, and slots from 2^31. |
| `fatgeo` | `SAVE`, `LOAD`, `DIR`, and `DELETE` on clusters of 8 and 64 sectors, and on a card with one FAT. |
| `fatinfo` | FSInfo: its hint, at the last cluster, free and in use, and 0xFFFFFFFF; no signature; no FSInfo in the boot sector; free entries with their top 4 bits set; and a volume larger than its FATs. |
| `fatfull` | `fs_write` on a card with 3 free clusters, and a folder of 65536 entries. |
| `fatrows` | `DIR`'s rows: names of 23 to 26 characters, hidden and system files, a directory, and a size of 10 digits. |
| `fatapi` | The entries' small cases: names and modes, reads of 0 bytes, a file open twice, words above 0xFF written, a directory handle's sector, a directory in mode 1, the order of the errors, and `fs_delete` of a file open to write. |
| `fatpath` | Paths to the folders inside `NICE` (`path.img`, issue #168): `fs_open`, `fs_delete`, and mode 2 two levels deep, in either case, with long names and their 8.3 names, and the errors -20, -21, and -22 of each kind of bad path; BASIC's `DIR`, `LOAD`, `SAVE`, `BSAVE`, `RUN`, and `DELETE` through paths, `SAVE` into `V2.0`, which gets `.BAS`, and names with an empty last part, such as `SAVE "GAMES/"`, which get no extension and are error 20; and TAB down a path, with none after `//`, which is no path. |
| `fatseek` | `fs_seek` and `fs_size` (`seek.img`, issue #184), in files whose bytes tell their positions: seeks on, back, to 0, to the last byte, to the size, past it, and to `0xFFFFFFFF`, across a sector and a cluster, in a file of 293 clusters in a row and in one with the same clusters linked in another order, which crosses the FAT's sectors, at `F_CPOS` and the byte before it; a file of whole clusters, an empty file, and a chain that breaks before the size, which is error -26 at the read; error -24 for a folder, a file opened to write, and no handle; two files at once; and -28 when the mount was dropped. |
| `fatappend` | Mode 3 of `fs_open`, to append, and `fs_size` of a file opened to write (`lfn.img` and `seek.img`, issue #186): appends to a new file, inside a sector, at a sector's end inside a cluster, at a cluster's end, and of nothing, `fs_size` while it is written, and the errors; and appends to a file of 293 clusters, to whole clusters, to an empty file, to a broken chain, and to a chain in another order. |
| `fatcwd` | The current folder (`path.img`, with `cwd.img`, whose `GAMES` is a file, in slot 1, issue #217): `fs_chdir` down one level and two, with and without a leading `/`, with a `/` at its end, by a long name and by its 8.3 name, `..` up, and -20 in `NICE`; `fs_cwd`'s text and length after each; files opened, written, appended, and deleted by plain names, and those of `NICE` by `/NAME`; the empty name of mode 2; the errors -20, -21, and -22, and a text that would pass 255 characters, which keep the folder; `fs_mount`, which sets `NICE`, also of a slot with no card, and of a slot that is not there, which keeps the folder; a mount that the ROM does on its own, which keeps it; and a card without the folder, -33, with `/NAME` and `fs_chdir` of `/` working. |

`make test-fatapi` runs one suite, and `make test FAT_SUITES=` none.

`test/basload.py` tests the loader of BASIC's image from a card,
`monitor_basic.nasm`, on the ROM of the tests with "keep" cleared, as a
release's is. Its files are BASIC's image with another version and
another text of it, so that the banner shows which one runs, made
valid or broken on purpose, on cards that `mkfs.fat` and mtools make.
First the host's check of an image, `tools/basic_rom.py`, gets the
same files, and must take the whole ones and refuse each broken one,
so that the tools and the loader agree on a file.
It runs a card with no `BASIC*.ROM`, a newer and an older file, a name
in lower case with CR LF, TABs, blank lines, and a line of 76
characters, the ROM's "keep",
each reason of a file that fails, a file with no line for a word of
the header that is 0, words written as Python takes them, with `0x`,
a sign, an underscore, or 9 digits, a line of 77 characters, three
versions, the newest broken,
all broken, the same version on both slots, a newer one on slot 1,
slot 1 only, `SYS 0` with and without "keep" in the file, and BASIC's
RAM at 8K words and 2K words, with `mon_exit`'s stack and `LOAD`'s end
after each. It runs a file of BASIC alone, whose `COMPILE` does nothing,
and files whose compiler is missing, broken, or of another build, which
it must refuse. Then it runs a program at `0x50000`, and a word at `0x4FFFF`
alone, which keep the ROM's BASIC, the program with a BASIC in the ROM
that is not whole, with a card and without one, and `BL_BUSY` set with
words in the staging area, with a card and without one. Its output is
compared with `test/basload.expected`.

`niceemu` has no I2C master: its status word is memory, which reads 0,
so the cold start of every run finds none, and `TIME` shows that the
clock is not set. `test/rtc.py` alone sets that memory, as step 6 says.
The I2C bus and the chip are tested in the simulated
system, whose bus has a model of the R6's real-time clock: `make
cosimtest` runs the monitor's cold start there, and checks the clock
after it, and then types `TIME` with a date and a time, and reads the
model back (CONTRIBUTING.md).

The comments above each input in the Makefile say what each keystroke
tests.

### The cards of the tests

`test/fat_image.py` makes the FAT images with `mkfs.fat`, `sfdisk`, and
mtools, so that the monitor's FAT32 is tested against those tools:

- `fat32.img`: an MBR with a FAT16 partition and a FAT32 one. Its root
  has a volume label, another core's folder, a `HELLO.BIN` that is not
  NiceMon's, and the folder `NICE`. `NICE` has a subdirectory, a long
  name, a name in lower case, 20 more files past its first cluster,
  deleted entries, and `FRAG.BIN`, whose clusters are not contiguous.
- `super.img`: FAT32 on the whole card, with no partition table.
- `nonice.img`, without the folder `NICE`, and `nicefile.img`, whose
  `NICE` is a file.
- `fat16.img` and `exfat.img`.
- `full.img`: FAT32 with all free clusters marked bad but three, so
  that a write fills it.
- `lfn.img`: long names, written by mtools.

The images do not depend on the host's time or its time zone: the tools
run with `SOURCE_DATE_EPOCH` and `TZ=UTC`, so that every date is
2025-06-15 12:34:56, and the disk's and the volume's IDs are fixed. So
`fat_tool.py diff` can show the entries that a test did not write, too.

The suites of `test/fat_runs.py` have more images, which
`test/fat_image.py` makes from those with `test/fat_tool.py`, by
changing bytes: `lines.img`, `tab1.img`, `chains.img`, `lfnx.img`,
`rows.img`, `bigdir.img`, `path.img`, `cwd.img`, the 31 `m_*.img` of `fatmount`, the `i_*.img`
of `fatinfo`, and `spc8.img`, `spc64.img`, and `fat1.img`, which
`mkfs.fat` makes with those geometries. The comments in
`test/fat_image.py` say what each holds.

After `fsw` and `fatw`, `test/fat_check.py` checks the cards that were
written: `fsck.fat -n`, the folder with `mdir`, and the files written
with `mtype`. After `clock` and `clockpast`, it reads the dates and the
times of the files written from their entries, as `mdir` shows no
seconds and no hundredths.

### The expected files

The expected files were checked by hand. After a change that alters an
expected output, check the new output the same way before you copy it
from `build/` to `test/`. The `Halted` line and the registers are left
out, as they change with the code, except for U, bits 23 to 0 of R14, which must be 0
after every run.

A change of `monitor_fat.nasm` that is not meant to change its behavior
must leave the outputs of the tests of FAT32 as they are, the cards
and the order of the writes too. What changes with no fault is
elsewhere: BASIC's `cmds` shows the addresses of the dispatch
table, and the table of "The ROM's words" changes with the code, which
`make romsize` writes again. To run one test or one suite, run
`make test-NAME`, whose output is `build/NAME.out`. A suite's output is
the new expected file as it stands: check it, then copy it to
`test/NAME.expected`.

`make tftptest`, in the repository's root, runs the monitor against
`tools/nicemon.py tftpd`, and `make tcptest` runs `test/tcp.nasm`,
`test/tcpt.nasm`, `test/tcp_c.c`, and `test/tcphw.nasm` against
`tools/lib/tcppeer.py`, and `make httptest` runs `test/http_c.c`
(CONTRIBUTING.md).

### On a board

`make r6` builds a bitstream that boots the ROM, the monitor and BASIC.
`make hwtest` runs the demo at `0x40000` under the monitor in the
board's ROM, with `nicemon.py run --monitor`, and compares it with
`niceemu` on a copy of that ROM, which it reads over the link
([demo/](../demo/README.md), and README.md, "The demo").

What `niceemu` cannot show about the SD cards is checked by hand, with
the monitor in the ROM, after a change to `monitor_fat.nasm`. Each
step needs a card prepared on a PC with a folder `NICE` that holds
`HELLO.BIN`:

1. **A card pulled out and pushed in.** `DIR` lists it. Push another
   card in, with another `NICE`: `DIR` lists the new card, with no
   error. Pull it out: `DIR` gives `SD error 1 in slot 0, no card`, on
   the MEGA65 with slot 1 empty. Push it in: `LOAD "HELLO.BIN"` and
   `SYS 0x40000` run it.
2. **A card changed under an open file.** A program opens `HELLO.BIN`,
   reads 100 bytes, waits for a key, and reads again. Swap the card
   while it waits: the second read gives -28, a third -24.
3. **A write-protected card**, by the switch of a full-size card, or of
   an adapter, in slot 1 of an R6, the only slot with write protect (the
   R3's slot 1 has none): `DIR 1` and `LOAD` work, and `BSAVE "X",
   0x40000, 1` and `DELETE "HELLO.BIN"` give `SD error 6 in slot 1, the
   card is write-protected`. The PC finds the card unchanged.
4. **SDSC and SDHC.** On a card of 2 GB or less and one of 4 to 32 GB:
   `BSAVE "BIG", 0x40000, 4000`, `LOAD "BIG.BIN"`, `DIR`, and `DELETE
   "BIG.BIN"`. Then `fsck.fat -n` on the PC reports only the free count,
   as not known. On a card of 32 GB, half full, time a `SAVE`, as the
   search for a free cluster starts at the hint.
5. **Slot 1 of the MEGA65.** With no card in slot 0, `DIR` lists slot 1
   after a reset. With cards in both, `DIR` lists slot 0, `DIR 1` slot 1,
   `LOAD "` and TAB complete the names of slot 1, and `DIR 0` goes back.
6. **The Nexys4DDR's one slot.** With no card, `DIR` gives `SD error 1
   in slot 0, no card`, and `DIR 1` gives `File error 27, no such slot`.
7. **Cards formatted by Windows and macOS**: `DIR`, `SAVE`, `LOAD`, and
   `DELETE`, then the PC's check. An exFAT card, as SDXC cards are sold,
   gives `File error 19, exFAT, which is not supported`.
8. **A reset during a write.** Reset during `BSAVE "BIG", 0x40000, 20000`:
   `fsck.fat -n` reports at most lost clusters, orphan long-name
   entries, and the free count.
9. **A card from a camera or a phone**, with names outside ASCII: `DIR`
   shows `?` for each such character, and `DELETE` with the name as
   `DIR` shows it, with the `?`, deletes such a file.
10. **The current folder across a swap** (issue #217), which the
    tests model with a poke of `V_SLOT`. On a card with `NICE/GAMES`,
    `CD "GAMES"`, and `DIR` lists the folder. Push in a card without
    it: `DIR` gives `File error 33, the current folder is not on the
    card`, `DIR "/"` lists `NICE`, and after `CD "/"`, `DIR` does too.
    With the first card in again, and `CD "GAMES"`, `make sdcard
    CMD="put FILE GAMES/"` writes a file over the link, and `LOAD` of
    its plain name finds it.
