# BASIC's internals

How BASIC keeps a program in memory: the lines, their tokens, the
variables, and the strings, and every word of BASIC's own RAM. [README.md](README.md) is BASIC for those
who use it, and [doc/BASIC.md](../doc/BASIC.md) has the design and the
reasons for it. The authoritative list of the tokens is the header of
[basic_expr.nasm](basic_expr.nasm), and this file follows it.

- [The memory](#the-memory)
  - [BASIC's RAM](#basics-ram)
  - [The frames](#the-frames)
- [Lines](#lines)
- [Tokens](#tokens)
  - [Keywords](#keywords)
  - [Operators](#operators)
  - [Numbers](#numbers)
  - [Strings, REM, and DATA](#strings-rem-and-data)
  - [Line numbers](#line-numbers)
  - [Names](#names)
- [Variables](#variables)
  - [Arrays](#arrays)
  - [Strings and the heap](#strings-and-the-heap)
- [LIST](#list)
- [A worked example](#a-worked-example)
  - [The loop of the README](#the-loop-of-the-readme)
  - [The other kinds of constant](#the-other-kinds-of-constant)
- [Looking for yourself](#looking-for-yourself)

## The memory

Everything is in words of 32 bits. A program's workspace is the RAM
from `V_PBEG` up to `HIMEM`. `V_PBEG` is `0x40000`, `PROGRAM`, the RAM's
first word, on both boards and in `niceemu`
([doc/SYSTEM.md](../doc/SYSTEM.md#the-ram-under-the-rom), issue #238):

| From | What | Grows |
|---|---|---|
| `V_PBEG` | The program's lines, tokenized | Up, at an edit |
| `V_PEND` | The variables, the table of names | Up, as a program makes them |
| `V_VEND` | The data of the arrays, up to `V_AEND` | Up, at a `DIM` |
| | Free | |
| below the frames | The strings, the heap, from `V_STOP` down to `V_SBOT` | Down |
| below `HIMEM` | The frames of `FOR`, `GOSUB`, `DO`, `PROC`, `FN`, and `LOCAL`, 512 words, from `V_FP` up | Down, within them |

Above the default `HIMEM` is, on the MEGA65, the TLS area of 5K
words ([doc/TLS.md](../doc/TLS.md)), and then on every board the
processor's stack, from SP =
`0xFFFFE000` down, the top of the RAM, whose first 1K words
(`STACK_ROOM`) neither `HIMEM` nor a load may take
([doc/SYSTEM.md](../doc/SYSTEM.md)). The pointers are words of BASIC's
own RAM, which is 4K words at `0xFFFFE000`–`EFFF`, below the monitor's,
and which the next section lists.

The cold start sets `V_PBEG` to `PROGRAM`, and asks the monitor's
`bin_line` for the end of a program's RAM, below the stack's room.

An empty program writes no word at `V_PBEG`, so a `.bin` program
loaded at `0x40000` stays as it is after `NEW`.

### BASIC's RAM

These are all the words of BASIC's RAM, in the order of their
addresses. The authoritative list is the `.EQU`s of the sources, the
file of each word below, and this table follows them, which
`make -C basic test` checks with `tools/ram_map.py`. A range is the
first word and the last. A word that some other word shares, as
`V_BLINE` shares `V_NAME`, follows it. The words marked — are not
used.

| Address | Word | File | What |
|---|---|---|---|
| `0xFFFFE000`–`E007` | `V_SVOICE` | `basic_snd` | The voice of each of the 8 sound channels |
| `0xFFFFE008`–`E0A3` | `V_INST` | `basic_snd` | The voices of the instruments 10 to 15, 26 words (`VOICE`) each |
| `0xFFFFE0A4`–`E0BD` | `V_VOICE` | `basic_snd` | The voice that `INSTRUMENT` makes |
| `0xFFFFE0BE` | `V_PBEG` | `basic_prog` | Where the program starts: `0x40000`, `PROGRAM` (#238) |
| `0xFFFFE0BF` | `V_LTOP` | `basic_prog` | While `LOAD` reads a program's text: the highest number of a line that it stored, or 0 (#234) |
| `0xFFFFE0C0` | `V_PON` | `basic_snd` | `PLAY`: the voices with music, a bit each |
| `0xFFFFE0C1` | `V_PWAIT` | `basic_snd` | `PLAY`: the voices that wait at an `M` for the others |
| `0xFFFFE0C2` | `V_UNIT` | `basic_snd` | The microseconds of a 32nd of a whole note, from `TEMPO` |
| `0xFFFFE0C3` | `V_PCH` | `basic_snd` | The voice that `PLAY`'s notes go to |
| `0xFFFFE0C4` | `V_PACC` | `basic_snd` | The sharp, 1, or the flat, -1, of its next note |
| `0xFFFFE0C5` | `V_PDOT` | `basic_snd` | 1 when its next note or rest is dotted |
| `0xFFFFE0C6` | `V_PNOTE` | `basic_snd` | The voices with a note or a rest since their loop's start, a bit each |
| `0xFFFFE0C7` | `V_SLOAD` | `basic_snd` | The channels that have their voice, a bit each |
| `0xFFFFE0C8`–`E0CF` | `V_SVOL` | `basic_snd` | The volume of each channel, `U`, 0 to 15 |
| `0xFFFFE0D0`–`E0D7` | `V_PHEAD` | `basic_snd` | Each voice's next event in its queue |
| `0xFFFFE0D8`–`E0DF` | `V_PTAIL` | `basic_snd` | Where each voice's next event goes |
| `0xFFFFE0E0`–`E0E7` | `V_POCT` | `basic_snd` | Each voice's octave |
| `0xFFFFE0E8`–`E0EF` | `V_PLEN` | `basic_snd` | The length of each voice's notes, in 32nds of a whole note |
| `0xFFFFE0F0` | `V_SADDR` | `basic_snd` | `SAMPLE`: the next word to play |
| `0xFFFFE0F1` | `V_SLEFT` | `basic_snd` | `SAMPLE`: the words left after it, or a WAV file's samples |
| `0xFFFFE0F2` | `V_SMODE` | `basic_snd` | `SAMPLE`'s format, 0 to 2, so 1 << M samples a word, or 3 for a WAV file |
| `0xFFFFE0F3` | `V_WHAND` | `basic_snd` | The WAV file's handle |
| `0xFFFFE0F4` | `V_WFMT` | `basic_snd` | The WAV file's format, 0 to 3: 2 for 16 bits, and 1 for stereo |
| `0xFFFFE0F5` | `V_WRATE` | `basic_snd` | The WAV file's rate |
| `0xFFFFE0F6` | `V_CPLW` | `basic_comp` | While `COMPILE` walks a function or a procedure: the words of the L frames of the `LOCAL`s so far (#231) |
| `0xFFFFE0F7` | `V_CPLL` | `basic_comp` | While `COMPILE` walks: the line of the last `LOCAL`, or 0, which no `GOTO` may go back to (#231) |
| `0xFFFFE0F8`–`E0FF` | `V_PLOOP` | `basic_snd` | The index in each voice's queue where an `L` goes back to |
| `0xFFFFE100`–`E4FF` | `V_PQ` | `basic_snd` | `PLAY`'s queues of events, 128 words (`PQ_SIZE`) for each voice |
| `0xFFFFE500`–`E6FF` | `V_WBUF` | `basic_snd` | The bytes read from a WAV file, one a word, 512 words |
| `0xFFFFE700`–`E7DB` | `V_CBUF` | `basic_file` | The buffers of the channels 1 and 2, 110 bytes (`CBUF`) each, one a word |
| `0xFFFFE7DC` | `V_PTAB` | `basic_dbg` | `PROFILE`'s table in the heap, or 0 (#229) |
| `0xFFFFE7DD` | `V_TLSCH` | `basic_net` | The TLS channel: the address of its word of `V_TCH`, or 0 for none (#235) |
| `0xFFFFE7DE` | `V_WIN` | `basic_mach` | The `WINDOW`: its left column plus 0x80, its right column times 0x100, its top row times 0x10000, and its bottom row times 0x1000000, or 0 for none (#227) |
| `0xFFFFE7DF` | `V_WCUR` | `basic_mach` | The window's cursor: its column plus its row times 0x10000, on the screen |
| `0xFFFFE7E0`–`E7EF` | `V_CH` | `basic_file` | The channels' states, 8 words (`CH_WORDS`) each: the handle plus 1, the mode, the next byte, the end of the bytes, the buffer, a word not used, and `PRINT#`'s column |
| `0xFFFFE7F0` | `V_DHAND` | `basic_file` | `DIR$`'s folder, its handle plus 1, or 0 |
| `0xFFFFE7F1` | `V_DSIZE` | `basic_file` | The size of the entry that `DIR$` gave last, `LOF(0)` |
| `0xFFFFE7F2`–`E7FF` | `V_DPAT` | `basic_file` | `DIR$`'s pattern, 13 characters (`DPAT_MAX`) and a 0 |
| `0xFFFFE800` | `V_NEXT` | `basic` | The address where the next `DUMP` goes on |
| `0xFFFFE801` | `V_UNEXT` | `basic` | The address where the next `DIS` goes on |
| `0xFFFFE802` | `V_LOUT` | `basic` | The outputs of `mon_out` while `LOAD` reads its lines |
| `0xFFFFE803` | `V_LEND` | `basic` | The last byte that `LOAD` read, for the LF of a CR LF |
| `0xFFFFE804` | `V_LPOS` | `basic` | `LOAD` from a file: the next free word of `V_LINE` |
| `0xFFFFE805` | `V_TLIST` | `basic` | Not 0 for TFTP's listing of `DIR`, which `bin_eol` shows |
| `0xFFFFE806` | `V_LBAS` | `basic` | While `LOAD` reads a program's text: 1 before its first line, 2 after, else 0 |
| `0xFFFFE807` | `V_OPEN` | `basic` | The file that `LOAD` or `SAVE` has open, its handle plus 1, -1 for TFTP's endpoint, -2 for that of a write, -3 for `HTTP$`'s connection, or 0 |
| `0xFFFFE808`–`E80F` | `V_ARGS` | `basic` | A statement's values, the slots 1, 2, 4, and 8 at +0, +1, +3, and +7 |
| `0xFFFFE80A` | `V_UFILE` | `basic` | In `V_ARGS`, between its slots: `DIS` of a file: 1, or 2 once a line gave a word, else 0 (#273) |
| `0xFFFFE80C` | `V_UBIAS` | `basic` | In `V_ARGS`, between its slots: `DIS`: the address shown for a word less where it is, 0 but for a file |
| `0xFFFFE810`–`E816` | `V_LSTATS` | `basic` | `LOAD`: the counts of `bin_line` |
| `0xFFFFE810` | `V_CPRG` | `basic_comp` | In `V_LSTATS`, while `COMPILE` walks a function: how many of its variables are in registers, 0 until they are chosen (#279) |
| `0xFFFFE811` | `V_CPWT` | `basic_comp` | In `V_LSTATS`, the same: what a use of a variable counts, 8 times as much in a loop |
| `0xFFFFE812` | `V_CPLT` | `basic_comp` | In `V_LSTATS`, the same: where the next line goes in the code's table of its lines, or the table's words so far |
| `0xFFFFE813` | `V_CPJ` | `basic_comp` | In `V_LSTATS`, the same: not 0 when the function has a `GOTO` |
| `0xFFFFE814` | `V_CPNF` | `basic_comp` | In `V_LSTATS`, the same: not 0 while the walk writes the FPU's code of an expression of words, whose checks tell nothing |
| `0xFFFFE815` | `V_CPNL` | `basic_comp` | In `V_LSTATS`, the same: the line that the code of words wrote to `V_CUR` last |
| `0xFFFFE816` | `V_CPNA` | `basic_comp` | In `V_LSTATS`, the same: where that code is, or 0 when it may not have run |
| `0xFFFFE817` | `V_CPF` | `basic_comp` | While `COMPILE` walks a function: what the walk found, `CPF_LOOP`, `CPF_MEM`, `CPF_VAR`, and `CPF_FIXED`, an array's place in the code (#279), and after the first walk also the words of the code (#223) |
| `0xFFFFE818`–`E81D` | `V_NET` | `basic` | `IP`, `DHCP`, and `NTP`: the words of `net_config` and `net_servers` |
| `0xFFFFE81E` | `V_WTAB` | `basic_comp` | While a compiled function runs whose variables with `%` are words: their table, else 0 (#223), with bit 31 set while R6 to R12 are stored in it (#279) |
| `0xFFFFE81F` | `V_CPSP` | `basic_comp` | While `COMPILE` walks an expression of words: the SP that it goes back to when something in it is no word (#224), above which are the jumps to the FPU's code and the words that wait on the code's stack (#279) |
| `0xFFFFE820`–`E82C` | `V_BI` | `basic` | The clock: BASIC's block of `common.nasm`'s conversions, 13 words (`CLK_WORDS`): the fields of a date and a time to set, and a 7th word |
| `0xFFFFE826`–`E82C` | `V_BF` | `basic` | In `V_BI`, from its 7th word: the fields of the clock's time, and its days since 1970 |
| `0xFFFFE82D` | `V_BSKIP` | `basic_dbg` | The statement that `CONT` or `STEP` went on at, where no breakpoint stops |
| `0xFFFFE82E` | `V_CPGO` | `basic_comp` | While `COMPILE` walks a function: not 0 once it came to a `GOTO` |
| `0xFFFFE82F` | `V_CPW` | `basic_comp` | While `COMPILE` walks a function: the table of its words less 1, `CPW_COUNT` while it counts them, or 0 for none (#223) |
| `0xFFFFE830`–`E832` | `V_UF` | `basic` | `DIS`: the fields dest, s0, and s1 |
| `0xFFFFE833`–`E835` | `V_UC` | `basic` | `DIS`: their constant words |
| `0xFFFFE836` | `V_UNOPS` | `basic` | `DIS`: the operands of the mnemonic |
| `0xFFFFE837` | `V_NBRK` | `basic_dbg` | The breakpoints of `BREAK`: their count |
| `0xFFFFE838`–`E83F` | `V_BRK` | `basic_dbg` | Their lines' numbers, in the order set, 8 words (`BRK_MAX`) |
| `0xFFFFE840` | `V_ECOL` | `basic` | The screen editor: the color of the characters typed |
| `0xFFFFE841` | `V_ESR` | `basic` | The row where the line's first key came, less the rows scrolled since |
| `0xFFFFE842` | `V_ESC` | `basic` | The column where the line's first key came |
| `0xFFFFE843` | `V_EMOV` | `basic` | Not 0 once a key did more than type at the end of the text |
| `0xFFFFE844` | `V_EKEY` | `basic` | Not 0 once the line's first key came |
| `0xFFFFE845` | `V_ETOK` | `basic` | Not 0 while the line typed is tokenized |
| `0xFFFFE846` | `V_EPOS` | `basic` | Where in `V_LINE` the typed line's error was, for `ed_redo`, or 0 |
| `0xFFFFE847` | `V_AUTO` | `basic` | `AUTO`'s step, or 0 when it is off, after the line `V_LNUM` |
| `0xFFFFE848` | `V_SSP` | `basic_str` | The entries on the strings' stack |
| `0xFFFFE849` | `V_SBOT` | `basic_str` | The bottom of the heap, the first word of its last block |
| `0xFFFFE84A` | `V_STOP` | `basic_str` | The top of the heap, the word after its first block |
| `0xFFFFE84B` | `V_DPTR` | `basic_str` | `READ`: the next item's character in a `DATA`, or 0 |
| `0xFFFFE84C` | `V_DTOK` | `basic_str` | `READ`: the token after which the next `DATA` is looked for, or 0 for the first line |
| `0xFFFFE84D` | `V_EWANT` | `basic` | The screen editor: the position in its line that the cursor keys up and down keep, or -1 |
| `0xFFFFE84E` | `V_ETR` | `basic` | The cursor's row of the text while rows back are shown, below 0 in the scrollback |
| `0xFFFFE84F` | `V_ETC` | `basic` | The cursor's column then |
| `0xFFFFE850`–`E86F` | `V_SSTK` | `basic_str` | The strings' stack, 16 entries (`SSTK_N`) of 2 words |
| `0xFFFFE850`–`E86E` | `V_CPC` | `basic_comp` | In `V_SSTK`, while `COMPILE` walks a function: the uses of each variable, until the seven for the registers are chosen (#279) |
| `0xFFFFE850`–`E864` | `V_CPR` | `basic_comp` | In `V_SSTK`, and after that: for each register its least value, the one past its largest, and where the code checked it, or 0 |
| `0xFFFFE86F` | `V_CPIO` | `basic_comp` | In `V_SSTK`, while `COMPILE` walks a function: where the code of the last `PEEK` of the I/O page is, or 0 (#279) |
| `0xFFFFE870`–`E88F` | `V_SCR` | `basic_str` | The characters of `STR$` and `TIME$`, which `putc` writes |
| `0xFFFFE890` | `V_LISTO` | `basic_prog` | `LISTO`'s bits: 1 indents `LIST`, 2 colors `LIST`, `DIS`, `DUMP`, `DIR`, and `HELP`, 4 puts empty lines between `LIST`'s sections |
| `0xFFFFE891` | `V_LCOL` | `basic_prog` | While they color: the user's color, with bit 0 set, else 0 |
| `0xFFFFE892` | `V_LHUE` | `basic_prog` | The color set now |
| `0xFFFFE893` | `V_LDEP` | `basic_prog` | `LIST`: the depth of the blocks |
| `0xFFFFE894` | `V_LNW` | `basic_prog` | `LIST`: the digits of the last line's number |
| `0xFFFFE895` | `V_UDP` | `basic_net` | UDP: the program's port, or 0 while it is closed |
| `0xFFFFE896`–`E897` | `V_USRC` | `basic_net` | UDP: the last datagram's source, its IP address and port |
| `0xFFFFE898` | `V_UDST` | `basic_net` | `UDP SEND`'s address |
| `0xFFFFE899` | `V_INCH` | `basic_file` | The state of the channel that `INPUT#` reads, or 0 for `INPUT` |
| `0xFFFFE89A` | `V_DON` | `basic_dbg` | Not 0 while the debugger is on: the poll goes to `dbg_poll` |
| `0xFFFFE89B` | `V_PEVERY` | `basic_dbg` | The statements from one poll to the next: `POLL_EVERY`, or 1 |
| `0xFFFFE89C` | `V_DBG` | `basic_dbg` | The debugger's bits: `DBG_TRACE` |
| `0xFFFFE89D` | `V_DSTEP` | `basic_dbg` | The statements until `STEP` stops, or 0 |
| `0xFFFFE89E` | `V_MARK` | `basic_dbg` | For the line shown at a stop: the statement that runs next, or 0 |
| `0xFFFFE89F` | `V_LMARK` | `basic_dbg` | Not 0 while `LIST` writes the mark |
| `0xFFFFE8A0` | `V_TSRV` | `basic` | TFTP: the server's IP address |
| `0xFFFFE8A1` | `V_TTID` | `basic` | TFTP: the server's port, its TID, 0 before its first `DATA` |
| `0xFFFFE8A2` | `V_TBLK` | `basic` | TFTP: the block waited for |
| `0xFFFFE8A3` | `V_TLEN` | `basic` | TFTP: the bytes of the packet at `V_TPKT` |
| `0xFFFFE8A4` | `V_TTIME` | `basic` | TFTP: the microseconds when it was sent |
| `0xFFFFE8A5` | `V_TEND` | `basic` | TFTP: the bytes of the `DATA`'s block, or of an `ERROR` |
| `0xFFFFE8A6` | `V_TPORT` | `basic` | TFTP: the server's port for the RRQ or the WRQ |
| `0xFFFFE8A7` | `V_TOP` | `basic` | TFTP: the request's opcode, 1 for an RRQ or 2 for a WRQ |
| `0xFFFFE8A8` | `V_HBODY` | `basic` | `HTTP$`: the body's first character |
| `0xFFFFE8A9` | `V_HN` | `basic` | `HTTP$`: the body's characters |
| `0xFFFFE8AA` | `V_HCP` | `basic` | `HTTP$`: the code point of a sequence of UTF-8 |
| `0xFFFFE8AB` | `V_HNEED` | `basic` | `HTTP$`: the sequence's bytes still to come |
| `0xFFFFE8AC` | `V_HBLK` | `basic` | `HTTP$`: the address of its session block (#247) |
| `0xFFFFE8AD` | `V_HTIME` | `basic` | `HTTP$`: the microseconds when it was connected |
| `0xFFFFE8AE` | `V_HSTAT` | `basic` | `HTTP$`: the status, or 0 until the headers are read; after a failure of TLS, its alert |
| `0xFFFFE8AF` | `V_HDS` | `basic` | `HTTP$`: the characters of the text for `DS$` at `V_HDST` |
| `0xFFFFE8B0`–`E90F` | `V_TPKT` | `basic` | TFTP and `HTTP$`: the packet sent, a byte a word, 96 words (`TFTP_PKT`), or in a write the one received |
| `0xFFFFE910` | `V_NTPIP` | `basic` | `NTP`: the server's IP address, which `dns_lookup` writes |
| `0xFFFFE911` | `V_SNEXT` | `basic_snd` | The sound: the earliest end of a note, in the low word of `TI` |
| `0xFFFFE912` | `V_SON` | `basic_snd` | The channels whose note has an end, a bit each, and `SND_FEED` while `SAMPLE` has words left |
| `0xFFFFE913` | `V_VOL` | `basic_snd` | `VOL`, 0 to 15 |
| `0xFFFFE914`–`E917` | `V_TCH` | `basic_net` | TCP: the block of each of the 4 channels (`TCH_N`) on the heap, or 0 while it is closed. The block's first word is the monitor's handle, or with SSH the address of the session block, after the rings (#245) |
| `0xFFFFE918`–`E91F` | `V_SEND` | `basic_snd` | The end of each channel's note |
| `0xFFFFE920`–`E923` | `V_ENT` | `basic` | `DIR`: an entry of `fs_readname` |
| `0xFFFFE922` | `DIR_REC` | `basic_cmd` | In `V_ENT`: `DIR`'s record of the entry read, twice its number in the folder, plus 1 for a directory, and its size, with its name after them in `V_NAME` |
| `0xFFFFE924`–`EA23` | `V_NAME` | `basic` | `DIR`: the entry's name, 256 words |
| `0xFFFFE924` | `V_BLINE` | `basic` | In `V_NAME`: for `LOAD` and `SAVE` of a program's text, the name, then a line of the file |
| `0xFFFFE924`–`ECA7` | `V_REQ` | `basic_net` | Over `V_NAME`, `V_FBUF`, and `V_TBUF`: `HTTP$`'s URL, a byte a word, 900 words |
| `0xFFFFE924` | `V_HDST` | `basic_net` | Over `V_NAME`: once `http_open` has the URL, the text of `DS$` for a status |
| `0xFFFFE924` | `FIND_TXT` | `basic_edit` | Over `V_NAME` and `V_FBUF`: the line that `FIND` lists, and that `LIST` measures for its pages, up to `V_FBUF`'s end, where `putc` cuts it |
| `0xFFFFEA24`–`EAA3` | `V_FBUF` | `basic` | `LOAD` and `SAVE`: the bytes of `fs_read` and `fs_write`, 128 words (`FBUF_BYTES`) |
| `0xFFFFEA24`–`ECA9` | `DIR_LIST` | `basic_cmd` | Over `V_FBUF`, `V_TBUF`, and `V_TSRC`: the records that `DIR` sorts, the last one shown first, 646 words |
| `0xFFFFEAA4`–`ECA7` | `V_TBUF` | `basic` | TFTP: a packet that `udp_recv` copied, or in a write the one sent, 516 words (`TFTP_MAX`) |
| `0xFFFFEAA4` | `FIND_PAT` | `basic_edit` | In `V_TBUF`: the text that `FIND` searches and a 0, then `CHANGE`'s new text and a 0 |
| `0xFFFFEAA4`–`EAAB` | `V_UWIN` | `basic` | In `V_TBUF`: `DIS` of a file: its next words, 4 (`UWIN`), and as many of 0 |
| `0xFFFFEAA4`–`EAD3` | `V_NTPQ` | `basic` | In `V_TBUF`: `NTP`'s query |
| `0xFFFFEAAC` | `V_UN` | `basic` | In `V_TBUF`: `DIS` of a file: the number of the words in `V_UWIN` |
| `0xFFFFEAAD` | `V_ULADDR` | `basic` | In `V_TBUF`: `DIS` of a file: the address of the last line |
| `0xFFFFEAAE` | `V_ULWORD` | `basic` | In `V_TBUF`: `DIS` of a file: the word of the last line |
| `0xFFFFEAAF` | `V_UFROM` | `basic` | In `V_TBUF`: `DIS` of a file: the first address to show |
| `0xFFFFEAB0` | `V_UROWS` | `basic` | In `V_TBUF`: `DIS` of a file: the rows of the page left, less 1 |
| `0xFFFFEAD4`–`EB03` | `V_NTPA` | `basic` | In `V_TBUF`: `NTP`'s answer |
| `0xFFFFEBA4`–`EBB7` | `V_TINF` | `basic_net` | In `V_TBUF`: what `ssh_info` writes for `TCPUSER$`, `TCPCOLS`, and `TCPROWS`, 20 words, and `ssh_hostkey` for `SSHKEY$` (#245) and `TCPKEY$` (#250) |
| `0xFFFFECA8`–`ECA9` | `V_TSRC` | `basic` | TFTP: the packet's source, its IP address and port |
| `0xFFFFECAA` | `V_LBEG` | `basic` | `LOAD` from a file: the line, `V_LINE` or `V_BLINE` |
| `0xFFFFECAA` | `DIR_LIM` | `basic_cmd` | Over `V_LBEG`: the end of `DIR_LIST`, which `DIR` does not write |
| `0xFFFFECAB` | `V_LLIM` | `basic` | `LOAD` from a file: the word after the line's last character |
| `0xFFFFECAC` | `V_SPOS` | `basic` | While `SAVE` writes a program's text: the next free word of `V_FBUF`, else 0 |
| `0xFFFFECAD` | `V_SERR` | `basic` | `SAVE`: the error of a write, or 0 |
| `0xFFFFECAE` | `V_RUNF` | `basic` | Not 0 for `RUN "NAME"`, which runs what `LOAD` loads |
| `0xFFFFECAF` | `V_TLIM` | `basic` | The tokenizer: the last word of its tokens less 6, below which a token starts |
| `0xFFFFECB0`–`ED4F` | `V_TOK` | `basic_expr` | The tokens of the line entered, 160 words (`TOK_MAX`) |
| `0xFFFFED50` | `V_TP` | `basic_expr` | The next statement's token |
| `0xFFFFED51` | `V_VEND` | `basic_expr` | The end of the variables, and the start of the arrays' data |
| `0xFFFFED52` | `V_KW` | `basic_expr` | The statement's index in `KEYWORDS` plus 1, or 0 |
| `0xFFFFED53` | `V_TBEG` | `basic_expr` | The tokenizer: the first token |
| `0xFFFFED54`–`ED57` | `V_PNAME` | `basic_expr` | A name, packed |
| `0xFFFFED58` | `V_PEND` | `basic_prog` | The end of the program, and the start of the variables |
| `0xFFFFED59` | `V_CUR` | `basic_prog` | The line that runs, or 0 in direct mode |
| `0xFFFFED5A` | `V_FP` | `basic_prog` | The last frame ([The frames](#the-frames)) |
| `0xFFFFED5B` | `V_HIMEM` | `basic_prog` | `HIMEM`, or 0 for the default |
| `0xFFFFED5C` | `V_CONT` | `basic_prog` | Where `CONT` goes on, the token |
| `0xFFFFED5D` | `V_CONTL` | `basic_prog` | `CONT`'s line, or 0 when it cannot go on |
| `0xFFFFED5E` | `V_STORE` | `basic_prog` | Not 0 while a line to store is tokenized |
| `0xFFFFED5F` | `V_LNUM` | `basic_prog` | The number of the line entered |
| `0xFFFFED60` | `V_LPREV` | `basic_prog` | `LIST`: the token before |
| `0xFFFFED61` | `V_RHEAD` | `basic_prog` | The ring of the keys typed ahead: where the next goes |
| `0xFFFFED62` | `V_RTAIL` | `basic_prog` | The ring: the next to read, `V_RHEAD` when it is empty |
| `0xFFFFED63` | `V_POLL` | `basic_prog` | The statements until the next poll of the break key |
| `0xFFFFED64` | `V_REDO` | `basic_prog` | The token after `INPUT` while `INPUT` reads, else 0 |
| `0xFFFFED65` | `V_AEND` | `basic_prog` | The end of the arrays' data |
| `0xFFFFED66` | `V_FSTMT` | `basic_prog` | The statement that ran before `ON FRAME`'s handler, for `FRAMELINE` |
| `0xFFFFED67` | `V_TTHEN` | `basic_expr` | The tokenizer: the word after the last `THEN`, or 0 |
| `0xFFFFED68` | `V_SBASE` | `basic_prog` | SP where the statements run, `STACK` but in a `FN` over lines |
| `0xFFFFED69` | `V_ELIM` | `basic_prog` | The SP below which an expression is too deep |
| `0xFFFFED6A` | `V_SSB` | `basic_prog` | The strings' stack's entries below them |
| `0xFFFFED6B` | `V_EKW` | `basic_expr` | A Syntax error's keyword where a name goes, or 0 |
| `0xFFFFED6C` | `V_UADDR` | `basic_mach` | The address in `USR`'s `No program` |
| `0xFFFFED6D` | `V_FLINE` | `basic_prog` | The `K_LINE` token of `ON FRAME`'s handler, or 0 for none |
| `0xFFFFED6E` | `V_FLAST` | `basic_prog` | The frame counter when the handler was called last |
| `0xFFFFED6F` | `V_FIN` | `basic_prog` | The handler's frame, while it runs |
| `0xFFFFED70`–`ED8F` | `V_RING` | `basic_prog` | The ring of the keys typed ahead, 32 words (`RING`) |
| `0xFFFFED90` | — | | A 0, no token before `V_ITOK` |
| `0xFFFFED91`–`EE30` | `V_ITOK` | `basic_prog` | The tokens of `INPUT`'s line, and of `str_num`'s number, 160 words (`TOK_MAX`) |
| `0xFFFFEDA1`–`EE30` | `V_NUMC` | `basic_str` | In `V_ITOK`: `str_num`'s characters of a number, 143 (`NUMC_MAX`) and a 0 |
| `0xFFFFEE31` | `V_LREQ` | `basic_prog` | The color that `hue` was asked for last, for `FIND`'s mark |
| `0xFFFFEE32` | `V_FLIT` | `basic_edit` | `FIND_LIT` while `FIND` or `LIST` lists a line into `FIND_TXT`, else 0 |
| `0xFFFFEE33` | `V_FPOS` | `basic_edit` | While `FIND` lists a line on the screen: the word of its next character in `FIND_TXT`, else 0 |
| `0xFFFFEE34` | `V_FBEG` | `basic_edit` | While `FIND` or `CHANGE` searches: the line's first character after its number in `FIND_TXT`, else 0 |
| `0xFFFFEE35` | `V_FEND` | `basic_edit` | `FIND`: the word after the line's last character in `FIND_TXT` |
| `0xFFFFEE36` | `V_FQ` | `basic_edit` | `FIND`: not 0 for the delimiter `"`, for matches in the text of strings, `REM`, and `DATA` alone |
| `0xFFFFEE37` | `V_FMODE` | `basic_edit` | 0 for `FIND`, 1 for `CHANGE`, which asks, and 2 after its `*` |
| `0xFFFFEE38` | `V_FNUM` | `basic_edit` | `FIND`: the number of the next line to search |
| `0xFFFFEE39` | `V_FTO` | `basic_edit` | `FIND`: the number of the range's last line |
| `0xFFFFEE3A` | `V_FDEP` | `basic_edit` | `FIND`: `LIST`'s `V_LDEP` before the line |
| `0xFFFFEE3B` | `V_FLEN` | `basic_edit` | `FIND`: the characters of the text searched |
| `0xFFFFEE3C` | `V_FNEW` | `basic_edit` | `CHANGE`: its new text, in `FIND_PAT` |
| `0xFFFFEE3D` | `V_GMODE` | `basic_mach` | The mode word's bits 7..0 at the last stop, and in bit 8 whether it showed the font RAM, which `CONT` and `STEP` show again (#204, #270) |
| `0xFFFFEE3E`–`EE3F` | `V_RND` | `basic_prog` | The state of `RND`'s generator, low word first, never 0 |
| `0xFFFFEE40`–`EF3E` | `V_LINE` | `basic_prog` | The line typed, 254 characters (`EDIT_MAX`) and a 0, or `LOAD`'s line of a `.bin` file, 76 (`LINE_MAX`), one over, and a 0 |
| `0xFFFFEF3F` | `V_EFR` | `basic_trap` | Not 0 while the frames are those that an error kept, up to the next typed line (#236) |
| `0xFFFFEF40`–`EF90` | `V_SARG1` | `basic_str` | A statement's first string, 80 characters (`SARG_MAX`) and a 0 |
| `0xFFFFEF91`–`EFE1` | `V_SARG2` | `basic_str` | Its second string, likewise |
| `0xFFFFEFE2` | `V_TRAP` | `basic_trap` | The `K_LINE` token of `TRAP`'s line, or 0 for no `TRAP` |
| `0xFFFFEFE3` | `V_ER` | `basic_trap` | `ER`, the last error's number, or 0 |
| `0xFFFFEFE4` | `V_EL` | `basic_trap` | `EL`, its line's number, or -1 |
| `0xFFFFEFE5` | `V_RTOK` | `basic_trap` | The statement that `RESUME` goes back to, or 0 |
| `0xFFFFEFE6` | `V_RLINE` | `basic_trap` | `RESUME`'s line |
| `0xFFFFEFE7` | `V_STMT` | `basic_trap` | The first token of the statement that runs |
| `0xFFFFEFE8` | `V_SFP` | `basic_trap` | `V_FP` at that statement's start |
| `0xFFFFEFE9` | `V_DS` | `basic_trap` | `DS`, the last failure's number, or 0 |
| `0xFFFFEFEA`–`EFFF` | `V_DSS` | `basic_trap` | `DS$`, its text, packed, 22 words (`DSS_WORDS`) |

While a program runs, `V_CUR` is its line and `V_TP` the next
statement's token, where `run` goes on. A statement that jumps sets
both. In direct mode `V_CUR` is 0, and the statements are those of
`V_TOK`.

### The frames

The frames are in the 512 words (`FRAMES`) below `HIMEM`, and grow
down, `V_FP` the last. A frame's first word has its kind in bits
31..24, a letter, and its size in words in bits 23..16, so that a walk
passes over any frame. The kinds are these:

| Kind | Words | After the first word |
|---|---|---|
| `G`, `GOSUB` | 3 | The token after the statement, and its line |
| `G`, `ON FRAME`'s handler | 3, or 5 | As `GOSUB`'s, with `FH_MARK` in the first word, and with `FH_SLEEP` the end of the `SLEEP` that the handler came in, 2 words |
| `F`, `FOR` | 8 | The FPU's command that compares the variable with the limit, in bits 15..0 of the first word; the variable's offset from `V_PEND`, the limit, 2 words, the step, 2 words, the token after the statement, and its line |
| `D`, `DO` | 8 | The token after `DO`, `DO`'s line, the token after the `LOOP` that matches it, and its line, 0 until a `LOOP` went back |
| `P`, `PROC` | 3 | The token after the call, and its line |
| `L`, `LOCAL` and the parameters | 1 + 3 for each | For each variable its offset, with bit 31 for a string's, and its 2 words |
| `N`, `FN` over lines | 8 + 2 for each number | The old `V_SBASE`, `V_CUR`, and `V_SSB`, the function's kind, the count of the numbers that pended on the FPU's stack, the old `V_STMT` and `V_SFP`, and the numbers, the top last |

A frame that a typed line made has the line 0, and its token is in
`V_TOK`. When a later typed line is tokenized over that token,
`typed_gone` sets it to `T_NONE`, a line with no tokens, so that the
frame goes on at `READY.`, and for a `DO` frame it clears the token
after a typed `LOOP`.

The headers of `basic_prog.nasm` and `basic_struct.nasm` say more of
them.

## Lines

A line is tokenized when it is entered. It is stored as words:

1. Its length in words, counting this word and the final 0.
2. Its number, 0 to 65535.
3. Its tokens, each with the words that its kind takes.
4. A 0, the token `T_END`.

The lines follow each other in the order of their numbers, with no
gaps. A search for a line steps from one line to the next by the
length. The program ends at `V_PEND`.

A line is first tokenized into `V_TOK`, which holds 160 words. A line
with more tokens is `Line too long`. A line is stored only once the
whole of it is tokenized, so a line that fails leaves the program as
it was. An edit moves the lines after it, and the variables with them.

The tokens are in the order in which they were typed, infix, not
reverse Polish. The evaluator reads them by recursive descent, by the
precedence of the operators, and pushes the operands on the FPU's
stack, so an operator is one command of the FPU.

## Tokens

A token is a word with its kind in bits 31..24. The other 24 bits, and
the number of words after the token, depend on the kind. The kinds are
the `K_*` constants of `basic_expr.nasm`:

| Kind | Value | Bits 23..0 | Words after |
|---|---|---|---|
| `T_END` | 0 | 0: the end of the line | 0 |
| `K_SMALL` | 1 | A whole number, 0 to `0xFFFFFF` | 0 |
| `K_WORD` | 2 | 0 | 1: a signed word, written in decimal |
| `K_HEX` | 3 | 0, or for a number in binary `HEX_BIN`, bit 23, and the count of its digits typed, up to 32, in bits 5..0 | 1: a signed word, written in hex or in binary |
| `K_NUM` | 4 | The decimal exponent, in bits 15..0 | 4: the double, then 16 digits in BCD |
| `K_STR` | 5 | The length n | n + 1: the characters, one a word, and a 0 |
| `K_VAR` | 6 | The variable's offset from `V_PEND` | 0 |
| `K_OP` | 7 | Bit 23 for a division, the precedence in bits 22..16, and the FPU's command in bits 15..0 | 0 |
| `K_PUNCT` | 8 | The character: `(`, `)`, `,`, `;`, `:`, or `#`; or for `+=` and `-=`, the FPU's `ADD` or `SUB` in bits 23..16 and the two characters in bits 15..0, the first low | 0 |
| `K_FN` | 9 | The function's FPU command, or a code of its own | 0 |
| `K_NOT` | 10 | `NOT`'s FPU command | 0 |
| `K_KW` | 11 | A statement: its index in bits 15..8, its ops in bits 7..0 | 0 |
| `K_PRT` | 12 | 0 for `TAB` and 1 for `SPC`, which only `PRINT` takes | 0 |
| `K_SEP` | 13 | Its number: `THEN` 0, `ELSE` 1, `TO` 2, `STEP` 3, `WHILE` 4, `UNTIL` 5, `OFF` 6, `UDP`'s and `TCP`'s `OPEN` 7, `SEND` 8, and `CLOSE` 9, and `TCP`'s `LISTEN` 10, `TLS` 11, and `SSH` 12 | 0 |
| `K_LINE` | 14 | The line number | 1: the address of the line, 0 until a jump finds it |
| `K_REM` | 15 | The length n | (n + 4) / 4: the characters, four a word, and a 0 byte |
| `K_ARR` | 16 | The array's entry, as an offset from `V_PEND` | 0 |
| `K_SVAR` | 17 | A string variable, as `K_VAR` | 0 |
| `K_SARR` | 18 | An array of strings, as `K_ARR` | 0 |
| `K_SFN` | 19 | A function that gives a string, its index in `SFNS` | 0 |
| `K_SNUM` | 20 | A function of strings that gives a number, its index in `SNUMS` | 0 |
| `K_DATA` | 21 | The length n of `DATA`'s text | (n + 4) / 4, as `K_REM` |
| `K_UFN` | 22 | A function of `DEF FN`, as `K_VAR` | 0 |
| `K_SFNU` | 23 | A function of `DEF FN` that gives a string, as `K_VAR` | 0 |
| `K_BLK` | 24 | 0 for the `THEN` that ends the line of a block `IF`, and 1 for the `ELSE` that starts one | 1: the line where the block goes on, 0 until a run finds it |
| `K_FTXT` | 25 | The length n of the text after `FIND` or `CHANGE` | n + 1, as `K_STR` |

### Keywords

A statement's keyword is a `K_KW` token. Bits 15..8 hold its index in
`KEYWORDS`, the list of keywords in `OPS` in `basic.nasm`. Index 0 is
`SYS`, 25 is `PRINT`, 26 `LET`, 29 `GOTO`, 31 `IF`, 32 `FOR`, and 33
`NEXT`. The `I_*` constants of `basic.nasm` name most of them. Bits 7..0
hold the byte after the keyword in `OPS`, its program of ops: the offset
of its first op, plus `0x20`. The ops say what the scanner expects
after the keyword: a number, a string, a comma, or the end. A
statement that reads its own items, as `PRINT`, `FOR`, and `NEXT` do,
has `0x22`, the end alone.

An assignment has no keyword: a statement that starts with a name is
one, and its `=` is the operator of the comparison. `LET X = 1` has
`LET`'s token, `0x0B001A22`, before the name. `?` is `PRINT`'s token.

A keyword that is no statement, as `AND`, `SIN`, `TO`, or `LEN`, has
the token that `KW_TOK` in `basic_expr.nasm` gives it, of the kind that
it is: an operator, a function, a separator, and so on. A keyword is
a keyword only as a whole name, so `FORM` is a variable.

### Operators

An operator on two numbers is a `K_OP` token. Its precedence decides
how the evaluator groups it, and its FPU command is what runs it:

| Operator | Token | Precedence | FPU command |
|---|---|---|---|
| `OR` | `0x07010061` | 1 | `0x61` |
| `XOR` | `0x07010062` | 1 | `0x62` |
| `AND` | `0x07020060` | 2 | `0x60` |
| `=` | `0x0704021C` | 4 | `0x021C`, `CMP 2` |
| `<>` | `0x0704051C` | 4 | `0x051C`, `CMP 5` |
| `<` | `0x0704011C` | 4 | `0x011C`, `CMP 1` |
| `>` | `0x0704041C` | 4 | `0x041C`, `CMP 4` |
| `<=` | `0x0704031C` | 4 | `0x031C`, `CMP 3` |
| `>=` | `0x0704061C` | 4 | `0x061C`, `CMP 6` |
| `<<` | `0x07050064` | 5 | `0x64` |
| `>>` | `0x07050065` | 5 | `0x65` |
| `+` | `0x07060010` | 6 | `0x10`, `ADD` |
| `-` | `0x07060011` | 6 | `0x11`, `SUB` |
| `*` | `0x07070012` | 7 | `0x12`, `MUL` |
| `/` | `0x07870013` | 7, divides | `0x13`, `DIV` |
| `DIV` | `0x07870066` | 7, divides | `0x66` |
| `MOD` | `0x07870067` | 7, divides | `0x67` |
| `^` | `0x0709004E` | 9 | `0x4E`, `POW` |

A minus is a sign when the token before it ends no operand, so `-7` is
the token of `-` and then 7. No constant is negative in a line.

### Numbers

A constant is stored in one of four ways, the smallest that holds it:

- **`K_SMALL`**: a whole number up to `0xFFFFFF`, 16777215, in the
  token itself. It costs one word.
- **`K_WORD`**: any other whole number that fits a signed word, in the
  word after the token.
- **`K_HEX`**: a number written in hex, such as `0x1F`, in the word
  after the token, whatever its size. It is a kind of its own so that
  `LIST` writes it in hex again.
- **`K_NUM`**: any other number: one with a fraction or an exponent, or
  one too large for a word. The token has the decimal exponent e in
  bits 15..0. The double follows, its low word first, and then the
  digits, 16 in BCD in two words, the low word first and the first digit
  in bits 31..28 of the second, as the FPU's `DIGITS` gives them. The
  value is the digits, read by `FROMBCD`, times 10^(e − 15). The double
  is what a run pushes. The digits are what `LIST` writes, so a line
  that is listed and typed again gives the same double.

The first two are pushed on the FPU's stack in one access.

### Strings, REM, and DATA

A string constant is a `K_STR` token with its length n, then its n
characters, one a word, and then a 0. A program uses the characters
where they are, in the line, with no copy.

`REM`'s text and `DATA`'s text are packed, as no string points into
them. The `K_REM` or `K_DATA` token has the length n, and the n
characters follow four a word, the first in bits 7..0, as `.ASCII_B`
packs them. A 0 byte ends the text, so it takes (n + 4) / 4 words.
`REM " X"`, for example, is `0F000002 00005820`. `DATA`'s text goes
to the end of the line, or to a colon that is not in quotes.

The tokenizer packs the text with shifts. `LIST` and `READ` read it
through the byte window, at `0x20000000 + 4 * W + i` for the byte i of
the word W, as `lt_pack` and `data_item` do, so `V_DPTR` holds an
address of the window. The windows reach only the words below
`0x04000000`, where the program is, and not `V_TOK`. Nothing reads a
packed text in `V_TOK`: a typed `REM` or `DATA` is only passed over.

The text after `FIND` and `CHANGE` goes to the end of the line too,
but it is a `K_FTXT` token, one character a word, as `K_STR`, since
`st_find` parses it where it is, and that is mostly in `V_TOK`.

### Line numbers

A line number after `GOTO`, `GOSUB`, `THEN`, `ELSE`, `RESTORE`, `TRAP`,
`RESUME`, or `RUN`, or in `ON`'s list, is a `K_LINE` token. Its word
after is the address of the line, 0 until the first jump finds it.
Each later jump goes there with no search. Any edit of the program
clears those words in one pass, as the lines move. `RENUMBER` changes
the numbers in the tokens.

A block `IF` is the same: the `THEN` that ends the line, and the
`ELSE` that starts one, are `K_BLK` tokens with the address where the
block goes on, 0 until a run finds it.

### Names

A name is looked up when its line is entered, not when it runs, so
its token holds the offset of the variable's entry from `V_PEND`. The
kind of the token tells what the name is: `K_VAR` for a number,
`K_SVAR` for a string, `K_ARR` and `K_SARR` for arrays, and `K_UFN` and
`K_SFNU` for the functions of `DEF FN`.

A stored line makes an entry for each of its names, never assigned. A
direct line makes one only by an assignment, `INPUT`, `GET`, `READ`,
`RCURSOR`, or `DIM`, so that a typo does not write over a `.bin` program
at `0x40000`, where BASIC's own starts. Any other name with
no entry is a `K_VAR` of `0xFFFFFF`, an `Undefined variable` when it
runs.

## Variables

The table of names starts at `V_PEND`, at the end of the program, and
ends at `V_VEND`. An entry is:

1. The value, a double, in two words, its low word first.
2. The name's length, 1 to 16, in bits 7..0, with flags: `0x100` for an
   array, `0x200` for a string, `0x400` for a function of `DEF FN`,
   and `0x800` for a whole number, with `%`.
3. The name's characters in upper case, packed four to a word as
   `.ASCII_B` packs them, the first in bits 7..0: 1 to 4 words.

So an entry is 4 to 7 words. A token holds the offset of the entry
from the table's start, so the value is read with no step over the
name, and an edit that moves the table changes no token. A name is
found by its length first.

A variable that was never assigned has `0xFFFFFFFF` in the high word
of its double, a NaN, which no variable holds otherwise. `CLR` sets
every entry back to that. The names stay until `NEW`, as the lines
refer to them, also when no line uses one any more.

A variable with `%` holds a whole number in its double, cut toward
zero, which must fit a word.

### Arrays

An array's entry has `0x100` in its length. The low word of its double
is the offset of its data from `V_VEND`, and the high word is
`0xFFFFFFFF` until `DIM` makes it. The data, after the table, is the
two sizes, the second 0 for one dimension, then the elements row by
row: a double each, or a word each for an array of `%`. A new variable
moves the data up, with no change to an offset. `CLR` drops the
arrays by setting `V_AEND` and the entries' high words.

### Strings and the heap

A string variable, or an element of an array of strings, holds the
string's descriptor in the place of the double: the address of its
first character in the low word, and its length in the high word, or
`0xFFFFFFFF` while it was never assigned.

A string constant stays in its line, and `LEFT$`, `MID$`, and `RIGHT$`
point into their string, with no copy. Any other string is a block of
the heap: its characters, one a word, its length, and a back word that
names its owner. The owner is a variable, by its offset, an element of
an array, by its offset with `0x40000000`, or an entry of the stack of
strings while an expression runs, with `0x80000000`. A block of a
channel of TCP has `0xFFFFFFF0` and the channel less 1, and that of a
compiled function `0xE0000000` and the function's offset. The table of
`PROFILE`'s counts has `0xFFFFFFFE`, and `V_PTAB` its address: its
first 14 words are its own, and then each line's counts are at the
line's offset from `V_PBEG`, the cycles in two words and how often the
line was come to in a third. An assignment
keeps a new block as the variable's, and copies any other string, a
constant too, into a block.

The heap grows down from the frames to the end of the arrays. A block is
never freed. When the room runs out, one sweep goes down the heap and
moves each live block up, a block whose owner still points to it, and
sets its owner's address again. The blocks of TCP, of compiled
functions, and of `PROFILE` stay in their place. The room above one is a
dead block, a hole, and the sweep moves the live blocks below into the
top of the longest hole that it has made so far, where they fit exactly
or leave 2 words or more, and the rest of them up as far as the pinned
block. So the room above a pinned block is lost only until the next
sweep, and its own room until a sweep after it is gone. A new channel
of TCP takes the first hole from the top that it fits, after a sweep
that moves no block into a hole. When none fits, it looks again after
a sweep that does, and goes to the heap's bottom only when none fits
then either. `FRE` does not count the holes. `CLR`, `RUN`, `NEW`, and
`HIMEM` empty the heap. An edit keeps it, but drops `PROFILE`'s table.

### Compiled functions

The entry of a function of `DEF FN` has `0x400` in its length. Its low
word is the address of the `DEF`'s token after the name, and its high
word the address of the `DEF`'s line, or `0xFFFFFFFF` until a call
found them. `CLR` and an edit set it back.

`COMPILE` makes a block of the heap and sets the high word to its
address with bit 31 set. The block has the address of the `DEF`'s line,
and then the code. A number is a push on the FPU's stack, a variable
a test for a value and a push, with its address in the code, and an
operator a command of the FPU, with a test for 0 before a division. The
code ends with a jump to `check_flags`, which returns to the call or
raises the error. `basic_comp.nasm` writes it. Its calls, its jumps to an
error, and its jumps back are the instructions of one word, with a
distance, so a block must stay where it was written.

A function over lines runs its code in the FN frame that its lines would
run in, so an error, a `TRAP`, and the break key find what they find in
an interpreted one. The code writes the address of a line to `V_CUR`
where the line changes, for the error's number, but for the code of words
below. It checks the FPU's
flags before each assignment and each jump, and a `LOOP` that goes back
counts `V_POLL` down, as `run` does at each statement, and then calls
`poll_tick`. `IF` and `DO` are jumps, with no frame.

`FOR` has no frame either. Its limit, its step, and the FPU's command
that compares are in six words of the code, before the loop's body, in
the order of a FOR frame's first six, so `for_set` fills either. A
`NEXT` and a `GOTO` that go back poll as a `LOOP` does. `PEEK`, `TI`,
`RND`, `KEY`, and `JOY` are calls of the evaluator's routines.

The code of an array that has its `DIM` at the `COMPILE` has the address
of its data and its sizes as constants (#279). It compares a subscript
with the size, and a constant subscript is checked by `COMPILE` and is
then a plain address. The data of an array moves when a typed line makes
a variable, so a block with such a constant has bit 31 set in its first
word, `CODE_FIXED`, beside the address of the `DEF`'s line, and `var_new`
calls `fn_moved`, which forgets these blocks alone. For an array with no
`DIM` yet, the code calls `as_one`, or `as_row` and `as_col`, with the
array's entry each time, which check the subscripts as `arr_elem` does.

The compiler is the second part of BASIC's image, at `0xE000`,
`COMP_BASE`, above the TLS image, which the Nexys4DDR's ROM does not
reach. `st_compile`, in the first part, jumps to `cp_start` when the
compiler's magic word is there and its key is that of BASIC's header, so
that the two are of one build, and else skips the statement. The routines
that only the compiled code calls, such as `w_in`, are in the second part
too. `w_out` is in the first, as `err` calls it.

In a function with a loop, and with no `PEEK` or `POKE`, the variables
with `%` are words (#223). They are in a table after the code: for each,
the address of its double and its word, and a 0 after the last. The code
starts with a call of `w_in`, which reads the doubles into the words and
keeps the table's address in `V_WTAB`, and ends with one of `w_out`,
which writes them back. `err` and `brk` call `w_out` first too, so
`VARS`, a `TRAP`'s line, and the next statement find the doubles up to
date. Nothing else looks at a variable while the code runs. A variable
with no value keeps the double's mark for it, 0xFFFFFFFF, until the code
gives it one, and `w_out` leaves it alone.

The first seven of the table are in R6 to R12 while the code runs (#279).
`w_in` loads them, and `w_out` stores them first. So the code calls nothing
that changes these registers, but for `poll_tick` and `RDOT`'s routine,
around which `w_poll` and `w_scr` store them and load them again. Bit 31
of `V_WTAB` is set in between, as the break key may end the code there,
and tells `w_out` that they are stored. A function with fewer variables
has zeros for the rest of the seven, so that the two routines end there.

The code of words does not write `V_CUR`, as it would take a cycle or
more in every line. After the table's 0 comes one of the lines: for each,
the address of its code, and that of the line, and a 0 after the last. An
error that the code finds is a `CALL` of a stub, as `ce_word`, and not a
jump. `ce_go` looks up the return address in the table, sets `V_CUR`, and
goes to the error. Before a call of a routine that may fail itself, and
before `w_poll`, the code writes `V_CUR` as before.

`COMPILE` walks the function twice, to count the words and to write
them, and a function of words four times: once as one without, which
tells that it has a loop and no `PEEK`, once to count the uses of each
variable, after which `cp_regs` moves the seven with the most to the
front, once to count the words, and once to write them. The first walk writes a table in the free room after the arrays,
of three words for each line: its address, its place in the code, and
the loop that it is in. The second finds the targets of the `GOTO`s
there, and checks that each is in no loop that the `GOTO` is not in.

`COMPILE` walks the function in such a FN frame too, with `V_CUR` the
line that it reads, so `Can't compile` has that line. A variable that
has a value at the `COMPILE`, a parameter, and one that the function
assigned before, outside every `IF` and loop, need no test for a value.
The walk gives the last two a value in an L frame, as `LOCAL` does,
which goes when the walk ends or fails. After a `GOTO`, which may pass
over an assignment, an assignment no longer counts. When frames are there at the
`COMPILE`, as in a `PROC` or a `FOR`, a value may be a `LOCAL`'s, and
the code keeps every test.

## LIST

`LIST` turns the tokens back into text. It writes the keywords in upper
case, the names from the table, the constants as `PRINT` writes them,
or as hex for `K_HEX`, and the digits of a `K_NUM`. It puts one blank
between two tokens, but none before `)`, `,`, `;`, and `:`, none after
`(` and a sign, and none between a function or an array and its `(`.
So the blanks of a line as typed are not kept. `LISTO` adds an indent,
colors, and the empty lines between sections, which are computed and
never stored.

## A worked example

### The loop of the README

The picture at the top of the project's [README](../README.md) is this
program, which times an empty loop of a million:

    10 START = TI
    20 FOR I = 1 TO 1000000
    30 NEXT I
    40 PRINT (TI - START) / 1000000; " SECONDS"

Typed at `READY.`, before `RUN`, it is these words. The words are what
`DUMP 0x40000, 51` shows in `niceemu` and on both boards.

| Address | Word | What it is |
|---|---|---|
| `40000` | `00000006` | Line 10: its length, 6 words |
| `40001` | `0000000A` | Its number, 10 |
| `40002` | `06000000` | `K_VAR`, offset 0: `START` |
| `40003` | `0704021C` | `K_OP` `=`: precedence 4, `CMP 2` |
| `40004` | `09400000` | `K_FN` `0x400000`: `TI` |
| `40005` | `00000000` | The end of the line |
| `40006` | `00000009` | Line 20: 9 words |
| `40007` | `00000014` | 20 |
| `40008` | `0B002022` | `K_KW`, index `0x20`: `FOR`, with the ops `0x22` |
| `40009` | `06000005` | `K_VAR`, offset 5: `I` |
| `4000A` | `0704021C` | `=` |
| `4000B` | `01000001` | `K_SMALL` 1 |
| `4000C` | `0D000002` | `K_SEP` 2: `TO` |
| `4000D` | `010F4240` | `K_SMALL` 1000000, `0xF4240`, which fits 24 bits |
| `4000E` | `00000000` | The end |
| `4000F` | `00000005` | Line 30: 5 words |
| `40010` | `0000001E` | 30 |
| `40011` | `0B002122` | `K_KW`, index `0x21`: `NEXT` |
| `40012` | `06000005` | `I` |
| `40013` | `00000000` | The end |
| `40014` | `00000016` | Line 40: 22 words |
| `40015` | `00000028` | 40 |
| `40016` | `0B001922` | `K_KW`, index `0x19`: `PRINT` |
| `40017` | `08000028` | `K_PUNCT` `(` |
| `40018` | `09400000` | `TI` |
| `40019` | `07060011` | `K_OP` `-`: precedence 6, `SUB` |
| `4001A` | `06000000` | `START` |
| `4001B` | `08000029` | `)` |
| `4001C` | `07870013` | `K_OP` `/`: divides, precedence 7, `DIV` |
| `4001D` | `010F4240` | 1000000 |
| `4001E` | `0800003B` | `;` |
| `4001F` | `05000008` | `K_STR` of 8 characters |
| `40020`–`40027` | `00000020` … `00000053` | `" SECONDS"`, a character a word |
| `40028` | `00000000` | The string's 0 |
| `40029` | `00000000` | The end of the line, and of the program |
| `4002A` | `00000000 FFFFFFFF` | `V_PEND`, offset 0: `START`'s double, never assigned |
| `4002C` | `00000005` | Its name's length, 5 |
| `4002D` | `52415453` | `STAR`, packed, `S` in bits 7..0 |
| `4002E` | `00000054` | `T` |
| `4002F` | `00000000 FFFFFFFF` | Offset 5: `I`'s double, never assigned |
| `40031` | `00000001` | Its name's length, 1 |
| `40032` | `00000049` | `I` |

`V_VEND` is `0x40033`. The program is 42 words, and its variables 9.
Both variables have entries before `RUN`, as the lines name them. The
line 40 keeps its parentheses and its operators in the order typed,
and the evaluator groups them. After `RUN`, `START` holds the time,
and `I` holds 1000001.

### The other kinds of constant

This program has the other constants, a jump, and a string variable:

    10 A = 2.5: B% = 20000000: C = 0x1F
    20 IF A THEN 40
    30 STOP
    40 A$ = "HI"

After `RUN` it is:

| Address | Word | What it is |
|---|---|---|
| `40000` | `00000014` | Line 10: 20 words |
| `40001` | `0000000A` | 10 |
| `40002` | `06000000` | `A` |
| `40003` | `0704021C` | `=` |
| `40004` | `04000000` | `K_NUM`, exponent 0 |
| `40005` | `00000000 40040000` | The double, 2.5 |
| `40007` | `00000000 25000000` | The digits, `2500000000000000`, times 10^(0 − 15) |
| `40009` | `0800003A` | `:` |
| `4000A` | `06000004` | `B%`, offset 4 |
| `4000B` | `0704021C` | `=` |
| `4000C` | `02000000` | `K_WORD`, as 20000000 is more than `0xFFFFFF` |
| `4000D` | `01312D00` | 20000000 |
| `4000E` | `0800003A` | `:` |
| `4000F` | `06000008` | `C`, offset 8 |
| `40010` | `0704021C` | `=` |
| `40011` | `03000000` | `K_HEX` |
| `40012` | `0000001F` | `0x1F` |
| `40013` | `00000000` | The end |
| `40014` | `00000008` | Line 20: 8 words |
| `40015` | `00000014` | 20 |
| `40016` | `0B001F22` | `K_KW`, index `0x1F`: `IF` |
| `40017` | `06000000` | `A` |
| `40018` | `0D000000` | `K_SEP` 0: `THEN` |
| `40019` | `0E000028` | `K_LINE` 40 |
| `4001A` | `00040020` | The address of line 40, found by the run; 0 before it |
| `4001B` | `00000000` | The end |
| `4001C` | `00000004` | Line 30: 4 words |
| `4001D` | `0000001E` | 30 |
| `4001E` | `0B001622` | `K_KW`, index `0x16`: `STOP` |
| `4001F` | `00000000` | The end |
| `40020` | `00000009` | Line 40: 9 words |
| `40021` | `00000028` | 40 |
| `40022` | `1100000C` | `K_SVAR`, offset 12: `A$` |
| `40023` | `0704021C` | `=` |
| `40024` | `05000002` | `K_STR` of 2 characters |
| `40025` | `00000048 00000049` | `HI` |
| `40027` | `00000000` | The string's 0 |
| `40028` | `00000000` | The end |
| `40029` | `00000000 40040000` | `V_PEND`, offset 0: `A`, 2.5 |
| `4002B` | `00000001 00000041` | The length 1, and `A` |
| `4002D` | `00000000 417312D0` | Offset 4: `B%`, 20000000 as a double |
| `4002F` | `00000801 00000042` | The length 1 with `0x800` for `%`, and `B` |
| `40031` | `00000000 403F0000` | Offset 8: `C`, 31 |
| `40033` | `00000001 00000043` | The length 1, and `C` |
| `40035` | `0005C5FC 00000002` | Offset 12: `A$`, the address of its string and its length, 2 |
| `40037` | `00000201 00000041` | The length 1 with `0x200` for a string, and `A` |

`V_VEND` is `0x40039`. The assignment copied the constant `"HI"` into a
block of the heap, below the frames, which end at `HIMEM`, `0x5C800`:

| Address | Word | What it is |
|---|---|---|
| `5C5FC` | `00000048 00000049` | `HI` |
| `5C5FE` | `00000002` | The length |
| `5C5FF` | `0000000C` | The back word: the owner is the variable at offset 12, `A$` |

A constant too large for a word, as `1E300`, is a `K_NUM` too, with
the exponent `0x12C`, 300, and the digits `1000000000000000`.

## Looking for yourself

`DUMP` shows the words, as in the tables above. `PEEK` reads the
pointers:

    PRINT HEX$(PEEK(0xFFFFED58)), HEX$(PEEK(0xFFFFED51))

prints `V_PEND` and `V_VEND`. In `niceemu`, the program and the `DUMP`
typed as the input show the same words, with the ROM of the tests:

    printf '%s\r' '10 START = TI' 'DUMP 0x40000, 16' HALT > in.txt
    nice_cpu/emulator/zig-out/bin/niceemu -s -i in.txt build/rom_test.bin

On the Nexys4DDR the program, its variables, and its arrays are where
they are here, and the heap is `0xEC00` words lower, below its
default `HIMEM`, `0x4DC00`. The addresses of the heap differ with a
`HIMEM` that is not the default too.
