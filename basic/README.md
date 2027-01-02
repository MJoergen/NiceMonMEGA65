# BASIC

- [The statements](#the-statements)
- [Numbers](#numbers)
- [Programs](#programs)
- [How listings look](#how-listings-look)
- [Errors in a program](#errors-in-a-program)
- [Strings](#strings)
- [Data files](#data-files)
- [The screen and the time](#the-screen-and-the-time)
- [Sound](#sound)
- [The disassembler](#the-disassembler)
- [Loading without a host](#loading-without-a-host)
- [Building](#building)
- [Testing](#testing)
- [Its words](#its-words)

The BASIC of the ROM, whose `READY.` the boards show at power-up. Its
design is in [doc/BASIC.md](../doc/BASIC.md), how it keeps a program in
memory, its lines, tokens, and variables, in
[INTERNALS.md](INTERNALS.md), and the monitor that it runs on, with the files, the network, and the
programs at `0x40000`, in [monitor/README.md](../monitor/README.md).

BASIC is an image of its own in the ROM, at `0x2800`, assembled apart
from the monitor's at `0x0000`. It calls the monitor through the entries
of the [dispatch table](../monitor/README.md#the-dispatch-table) alone,
as a program at `0x40000` does, so everything that BASIC does, a program
can do too. The monitor knows of BASIC only its two vectors, at
`0x2800`, the cold start, and `0x2802`, the warm start, after a program.
BASIC's own state is in 4K words of its own at `0xFFFFE000`, below the
monitor's, and the stack starts below them. BASIC's programs, their
variables, and their arrays are in the program's RAM, from `0x40000`
(Programs below).

## The statements

The ROM's user interface is BASIC. This section has the statements
that are typed at `READY.`: those for the files, the memory, the
network, and the clock. The sections below have the rest: the numbers,
with expressions, variables, `PRINT`, `LET`, `POKE`, and `PEEK`
(Numbers); the lines with numbers, which BASIC keeps and runs, with
loops, functions, and procedures (Programs); the errors and `TRAP`
(Errors in a program); the strings, with `HTTP$`, UDP, and TCP (Strings); the files
that a program reads and writes (Data files); the colors, the cursor,
and the time (The screen and the time); and the sound (Sound).

At the cold start the ROM clears the screen, prints its banner,
`NiceMon` and the version, then `HELP lists the statements` and
`READY.`, on the screen and on the debug link. It reads a line from the
console: the keyboard and the debug link, which the hardware merges,
with the screen editor below. CTRL-C empties the line, and the function
keys, the other control codes, and the bytes `0x80` to `0x9F` do
nothing. Keys typed while a program runs wait for the next line,
`INPUT`, or `GET`, up to 31 of them, and those after are lost. RETURN
runs the line, and BASIC prints `READY.` after it. A line of blanks only
runs nothing and gets no `READY.`. A break on the UART, or a host's
half-close over Ethernet, ends the debug link's input and not the
keyboard's, and the next host to connect over Ethernet can type again
([SYSTEM.md](../doc/SYSTEM.md#io-registers), `0xFFFFFF00`).

A line has one statement or more, with colons between them, such as
`A = 5: PRINT A * 2`. A statement is a keyword, in either case, and its
arguments, with commas between them, or an assignment. A keyword is a
whole name: `LOADX` is no `LOAD`, but a variable. An argument is a
number, which is an expression (Numbers below), such as `SYS 0x40000`
or `DUMP A + 4, 2`, or a string, which is a string expression of up
to 80 characters (Strings below), such as `LOAD "HELLO.BIN"` or
`LOAD N$ + ".BIN"`. A string that the line ends without its closing
quote ends with the line. A number for an address, a count, or a word
must fit a signed word, -2147483648 to 2147483647, and is rounded
toward zero, so `SYS 0xFFFF0000` and `SYS -65536` are the same, and
`SYS 4294901760` is an `Illegal quantity`. An address from
`0x80000000` up is a negative number.

A line that is no statement prints `Syntax error` and the lines of
`HELP` of its statement, or `Syntax error; HELP lists the statements`
when it starts with no keyword. A keyword where a variable's name
goes is named, as in `Syntax error; TI is a keyword in 10` for `10 TI =
5` or `10 FOR TI = 1 TO 2`: a name that is a keyword cannot be a
variable. The other errors print their message,
such as `Division by zero`, and the statements after it do not run.
The line is read from the left, and the first error decides:
`SAVE "X", "Y", 1/0` is a `Syntax error`, as `SAVE` with an IP address
takes nothing after it, but `SYS 1/0` is a `Division by zero`. `0x`
without digits is no number.

The cursor keys move as they do in vim. CRSR← and CRSR→ move within
the line that the cursor is in, over all its rows, and stop at its
start and at the end of its text. CRSR↑ and CRSR↓ go to the line above
or below, a line of several rows in one step. They keep the column
that CRSR← and CRSR→ set last, and on a shorter line the cursor stops
at the end of its text. CRSR↓ at the screen's last line does nothing;
RETURN makes a new row. HOME moves the cursor to the top left. A key
inserts its character at the cursor, and DEL and backspace delete the
character before it, and close the gap. RETURN takes the line that the
cursor is in, wherever the cursor is in it, so a line that `LIST`
showed can be changed and entered again: the cursor up to it, the
change, and RETURN. A line goes on into the rows below it, up to four,
and takes up to 254 characters; a line that `PRINT` or `LIST` wraps is
one line too. A key typed into a line of 254 characters does nothing.
The blanks before a line's number, and all but one after it, do not
count, so the indent of `LIST` (How listings look below) takes no room.
`LIST` may show a line with more, as it writes `?` as `PRINT` and adds
blanks: RETURN on such a line is `Line too long`, and the line stays
as it was stored. A shorter line is `Line too long` as well when it
has too many tokens. BASIC keeps a line as tokens, 160 words of them
at most: a word for each keyword, name, operator, and whole number
up to 16777215, two to five for another number, one for each
character of a string, and one for each four characters of the text
of `REM` and `DATA`. So a line of short tokens with no blanks, such as
`A=1+1+1+1`, is too long from 154 characters, but a `REM` or a `DATA`
of 254 characters fits.
When a line grows into a row that holds other text,
that row and those below it move down. At `INPUT` the answer starts
after the prompt, and CRSR← stops there. There is no INST key and no quote mode.

RETURN takes what the screen shows, so the row that a line starts on
must not hold text from before. After `READY.`, after `INPUT`'s
prompt, and after `AUTO`'s number, BASIC blanks the rest of the row,
so what a program, a `POKE`, or an older line left there is no part
of the line. Only after a line that was stored does the next row keep
its text: it is the next line of a listing, and RETURN enters it
again.

A line that the tokenizer refuses, such as `10 PRINT 1 @ 2`, is not
stored. After the error and `READY.`, the line is shown again with the
cursor at the error, so that it can be fixed and entered with RETURN.
This happens only when no key waits: the lines that a host pastes come
one after the other, and the next would land in this one, so they get
the error alone. The errors that only running a line finds are shown
when it runs.

A terminal on the debug link sees what is typed at the end of a line.
After a move of the cursor, or a RETURN on a line that was on the screen
already, it gets the whole line again, after a CR, as BASIC takes it.

The rows that left the top of the screen are the history, and the
cursor keys move through it as vim moves through a file. CRSR↑ at the
top line scrolls back one row, and the cursor stays on the top row.
Page Up shows the rows 30 back, a page less two, so the eye keeps its
place, with the cursor on the bottom row, and Page Down 30 forward,
with the cursor on the top row. On the MEGA65 Page Up and Page Down
are CTRL and MEGA with CRSR↑ and CRSR↓. While older rows are shown,
the cursor moves a row at a time, and stays in the rows shown: the
view scrolls with it. A row of the history cannot be changed or
entered. Any key but these moves shows the screen again, with the
cursor where it was, and goes on to the line, RETURN too. So does
Page Down back to the screen. Page Down on the screen moves the cursor
to its last row. The history has 153 rows on
the MEGA65 and 70 on the Nexys4DDR. `CLS` leaves it, as `clear` in a
terminal does, and the cold start empties it, as does `GRAPHIC 3`,
whose picture takes its memory ([Pictures](#pictures)). `niceemu` has
no display offset, so there the history is kept but not shown.

TAB completes the name of a file of the card's current folder, which
is the folder `NICE` until a `CD` sets another, as Bash does, in the word before the cursor when it is not the keyword
itself. A name not yet in quotes gets its opening quote. When one
file matches, the rest of its name follows, then the closing quote and
a blank. When several match, the word goes on to the start that they
all share, and a TAB that adds nothing lists them and shows the line
again. Names match in either case, and the word takes the case of the
card's name. Directories, names outside ASCII, and a name that does not
fit the line are left out. With no match, no card, or a card that
fails, TAB does nothing.

| Statement | What it does |
|---|---|
| `SYS A` | Calls the program at `A` ([Programs](../monitor/README.md#programs)), and prints its status when it returns: `Returned 0000002A`. The variables stay, so a program that wrote over them leaves them broken. A word of 0 at `A` is no program, and `SYS` says so: `No program at 00040000`. `SYS 0` runs entry 0 of the dispatch table, the cold start, so it restarts BASIC and leaves the RAM from `0x40000` alone. |
| `DUMP [A] [, N]` | Shows `N` words from `A`, 4 to a row with the row's address first, all in hex. Without `A`, the words after the last shown; without `N`, 32 words. The address and the words have colors of their own (How listings look below). |
| `DIS [A] [, N]` | Disassembles `N` instructions from `A`, a row each: the address, the instruction's 1 to 4 words, and its text, all in hex (The disassembler below). Without `A`, the instructions after the last shown; without `N`, 20. The address, the numbers, and the registers have colors of their own (How listings look below). |
| `DIS "NAME" [, A [, N]]` | Disassembles the `.bin` file `NAME.BIN` of the card's current folder, or `NAME` when it has a dot, in the same rows, and loads nothing, so the program in memory stays ([The disassembler](#the-disassembler)). It starts at the address `A`, and shows `N` instructions. Without `A` it starts at the file's first line, and without `N` it goes to the file's end. Typed at `READY.`, it stops after each page (Pages below). It takes no slot: `DIR 1` mounts the other card first. |
| `CLS` | Clears the screen. |
| `VER` | The versions of the monitor and of BASIC, and of the dispatch table: `NiceMon V4.1.1, BASIC V4.1.1, dispatch table 1.16`. |
| `IP ["A.B.C.D"]` | Shows the Ethernet station's IP address, `IP address 192.168.1.65`, or writes it first: four decimal numbers of 0 to 255 with dots between them, such as `IP "192.168.1.65"`. Anything else is no address, and `IP` says so and writes nothing. It sets the address with `net_set`, with no mask, no gateway, and no DNS server, and writes `0xFFFFFFB0`, `NET_IP` ([SYSTEM.md](../doc/SYSTEM.md#the-ethernet-station)), when the address is another, so a host connected over TCP loses its connection; the same address again changes nothing there. In `niceemu` it is a register that keeps what is written. `IP$` gives the address to a program ([Strings](#strings)). |
| `DHCP` | Gets the IP address from the network's DHCP server and writes it, as `IP` does, then shows it, with the mask, the gateway, the DNS server, the DHCP server, and the NTP server, if it gives one, a line each ([The network](../monitor/README.md#the-network)). Without an answer, it prints `No answer from a DHCP server` after about 8 seconds, and leaves the address as it was. |
| `MAC ["MAC"]` | Shows the station's MAC address, `MAC address 02:4E:49:43:45:06`, or writes it first: six bytes of one or two hex digits, in either case, with colons between them, such as `MAC "02:4E:49:43:45:01"`. The first byte must be even, as an odd one makes a group address. Anything else, an empty string too, is no address, and `MAC` says so and writes nothing. It writes `0xFFFFFFB1` and `B2`, so a host connected over TCP loses its connection. Each kind of board has its own after reset: `02:4E:49:43:45:03` on the R3, `02:4E:49:43:45:06` on the R6, and `02:4E:49:43:45:0A` on the Nexys4DDR. Two boards of the same kind on one network need different MAC addresses. In `niceemu` they are registers too, `02:4E:49:43:45:00` after reset. `MAC$` gives the address to a program ([Strings](#strings)). |
| `TIME ["YYYY-MM-DD HH:MM:SS"]` | Shows the clock of the time of day, `2026-11-11 14:30:00`, or sets it first to the date and the time given, two digits for each part but the year, in the years 1970 to 2105, such as `TIME "2026-11-11 14:30:00"`. The clock keeps local time, as the MEGA65's real-time clock does, and knows no time zones. After a reset of the system it is not set. The cold start sets it from the MEGA65's real-time clock, unless the real-time clock lost its time ([SYSTEM.md](../doc/SYSTEM.md#the-i2c-bus)), and leaves a clock that is set already. On the MEGA65, `TIME` with a date and a time in the years 2000 to 2099 sets the real-time clock too, so that later starts, and the MEGA65's other cores, have the time. Until the clock is set, as on the Nexys4DDR, which has no real-time clock, `TIME` prints `Clock not set`; a program, a host, `TIME`, or `NTP` sets it. A start of a program keeps it. Anything else is no time, and `TIME` says so and sets nothing. A clock that a program set past 2106-02-07 shows as `Clock past 2106`. In `niceemu` the clock is the host's time in UTC from the start. |
| `NTP ["SERVER"] [, "+HH:MM"]` | Sets the clock from a time server on the network, and on the MEGA65 the real-time clock too, as `TIME` with a date does, and shows the time it set, the server, and how far the clock was off, such as `Clock set 2026-11-14 12:30:05 from 192.168.1.1, was 7 s behind`. SERVER is a name, such as `"pool.ntp.org"`, or an IP address. Without it, or with `""`, the server is the NTP server that `DHCP` got, or else `pool.ntp.org`. A time server gives UTC, and the clock keeps local time, so the offset is local time less UTC, `"+HH:MM"` or `"-HH:MM"` from `-12:00` to `+14:00`, such as `NTP "", "+01:00"` for Central European Time and `"+02:00"` for its summer time; without it the clock is set to UTC. It needs an IP address, and for a name a DNS server, from `DHCP`. Its errors are a line each: no IP address, no answer to ARP from the server or the gateway, no DNS server, no such name, an error of the DNS server, no answer from the DNS server or the time server after 3 tries of 2 seconds, a server that refused, and an answer that is not to be trusted ([The network](../monitor/README.md#the-network)). |
| `BAUD [RATE]` | Shows the UART's baud rate, `Baud rate 230400`, or writes it first: 115200, 230400, 460800, 921600, 1000000, 1500000, or 2000000, such as `BAUD 921600`. Anything else is no rate, and `BAUD` says so and writes nothing. It writes `0xFFFFFF9F` ([DEBUG_LINK.md](../doc/DEBUG_LINK.md#the-baud-rate)), as the on-board debugger's settings page does. The UART takes the new rate once it has sent nothing for 1 ms, so the answer and `READY.` still come at the old rate, and a terminal on the UART then changes to the new one; only a reset brings back 230400. Over Ethernet the rate does not matter. In `niceemu` the word is memory, which reads 0 after a clear. |
| `LOAD` | Enters words into the RAM from lines of `ADDR WORD` in hex, as a `.bin` file has them (Loading without a host below), up to an empty line, and prints the words written and the lines skipped: `Words loaded: 600, 00040000 to 00040257`. A `LOAD` that writes a word below `HIMEM` (Programs below) may write over BASIC's program and its variables, so it ends with a `NEW`, and at `READY.`, also in a program. One that writes above `HIMEM` alone keeps them, and the line goes on, so that a program may load a routine of machine code there and call it with `SYS` (Machine code beside a program below). One that writes no word ends the line. |
| `DIR [SLOT]` | Lists the current folder of the SD card's FAT32 file system ([Files](../monitor/README.md#files)), which is the folder `NICE` until a `CD` sets another: `Directory of NICE in slot 0`, with the slot of the card mounted, then a row for each file, its name in 24 columns, the long name where it has one or else the 8.3 name, and its size in decimal, and for each directory, its name and `<DIR>`, then `Files: 25, directories: 1`. The directories come first, then the files, each in alphabetical order, with a letter the same in either case. Sorting takes no room of the program or its variables. Instead, `DIR` reads the folder once for each 40 names or so, a pass, and lists them, so its time grows with the square of the number of names: in `niceemu`, 250 names take 5 million steps, 1000 take 49 million, and 4000 take 664 million. CTRL-C between two passes stops the listing. When a read of the card fails, the pass ends there, the passes after it go on, and the listing ends with the error and without the counts, as it may lack names. A name of 24 characters or more has a row of its own, and the size is on the next. With `SLOT`, it mounts the card in it first, which sets the current folder to `NICE`, as another card has other folders, so `DIR 0` lists `NICE`; a slot that the board does not have is `File error 27`, and changes nothing. Without, it lists the card mounted, which the first `DIR` or `LOAD` after reset mounts. `LOAD`, `SAVE`, `BSAVE`, `DELETE`, `TYPE`, and `RUN` of a file take a `SLOT` too, as their last argument, a number, and mount it the same way, so with a `SLOT` each looks in `NICE`, and leaves the current folder there, or, for a program that `LOAD` or `RUN` found by a path, in its folder. The slot stays mounted for the statements after it, also when its card fails, until another `SLOT` or a reset. It reads the folder through a handle, as a program does, so after a program that left both handles open it is `File error 23`, as `LOAD` and `SAVE` are; `DIR 0` mounts again, which closes them. On the screen, the names have [colors](#how-listings-look) by their kind. An error is shown with its number and meaning: `File error 18, FAT16, which is not supported`. |
| `DIR "PATH"` | Lists a folder by its path from the current folder, such as `DIR "GAMES"` or `DIR "GAMES/OLD"`, as `DIR` lists the current folder, with the folder's whole path in its first row: `Directory of NICE/GAMES in slot 0`. A path with a leading `/` starts in `NICE`, so `DIR "/"` lists `NICE` itself, and a `/` at the end is taken, as TAB puts one after a directory. A string that is an IP address, with `:PORT` or not, or that has a pattern after it, is a TFTP server's (`DIR "IP"` below), so a folder whose name is an IP address, such as `10.0.0.1`, cannot be listed. A folder that is not there is `File error 21`, and a file is `File error 22`. |
| `CD "PATH"` | Sets the current folder of the card, which `DIR` lists, and where the names of `LOAD`, `SAVE`, and the other statements of files start: `CD "GAMES"` goes into the folder `GAMES` of the current folder, `CD "GAMES/OLD"` two folders down, `CD ".."` to the folder above, and `CD "/"` back to `NICE`. A path with a leading `/`, such as `CD "/GAMES/OLD"`, starts in `NICE`. It prints nothing. It runs in a program too, and the folder stays after the program ends, and over `NEW`, `RUN`, and `CLR`. A reset, `SYS 0`, and a statement with a `SLOT` set `NICE` again, and `LOAD "GAMES/CHESS"` and `RUN "GAMES/CHESS"` go into `GAMES`, as `CD "GAMES"` does. A folder that is not there is `File error 21`, a file is `File error 22`, and `CD ".."` in `NICE` is `File error 20`, as the current folder is never above `NICE`. After an error the current folder is as it was. |
| `CD` | Prints the current folder, as `DIR`'s first row names it, such as `NICE/GAMES/OLD`, in the letters that `CD "PATH"` got. |
| `LOAD "NAME.BIN" [, SLOT]` | Loads the `.bin` file `NAME.BIN` of the card's current folder as `LOAD` loads lines, and prints the same summary, so a program copied to the card on a PC loads with no host. Unlike the lines typed, an empty line is passed over, the end of the file ends the load, and a skipped line is counted from the first line of the file. A line with a byte that is not printable ASCII, a control code other than TAB, CR, or LF, DEL, or a byte from `0x80`, is skipped, as `niceemu` rejects it, so that no byte is dropped from the middle of a number. An error in the middle of the file, such as `File error 26, the FAT is damaged`, comes after the summary of the lines before it, whose words are in the RAM. The name is the long name or the 8.3 name, in either case, such as `LOAD "my prog.bin"`. A path, `LOAD "GAMES/PONG.BIN"`, leaves the current folder as it is. Any other name is a BASIC program, `LOAD "NAME"` below. |
| `LOAD "NAME" [, SLOT]` | Loads the BASIC program `NAME.BAS` of the card's current folder, or `NAME` when it has a dot, such as `LOAD "CHESS"` or `LOAD "game.txt"`. It reads the lines as if they were typed, after a `NEW` at the first, so a program written on a PC loads too: CR LF, LF, and CR end a line, a TAB is a blank, the keywords are in either case, and a line of blanks is passed over. The blanks before a line's number, and all but one after it, as `SAVE` writes the indent of `LIST`, do not count toward its 254 characters. The text is ISO 8859-1, a byte for each character, such as `E6` for `æ`, as `SAVE` writes it. An editor on a PC may save UTF-8 instead, whose `æ` loads as the two characters `Ã¦`. The first line that cannot be stored ends the load, with its error and the line itself, and the lines before it stay: `Line without a number`; `Line too long`, of more than 254 characters, or with more tokens than the 160 words of a line; `A byte that is no character`, a control code, DEL, or a byte from `0x80` to `0x9F`; and the tokenizer's `Syntax error`. A file that is not there, or that has no line, keeps the program, as the `NEW` comes only with the first line stored. A path, `LOAD "GAMES/CHESS"`, goes into the folder of the file, once the file is found, so `SAVE "CHESS"` writes the same file. A second `LOAD "GAMES/CHESS"`, from `GAMES`, is then `File error 21`, as the path starts in the current folder, but `LOAD "/GAMES/CHESS"`, with a leading `/`, starts in `NICE` and loads it from any folder. It ends at `READY.`, also in a program. |
| `SAVE "NAME" [, SLOT]` | Writes the program to the file `NAME.BAS` of the card's current folder, or `NAME` when it has a dot, as the text that `LIST` shows, with its indent but no colors, each line ended by LF, so that `LOAD "NAME"` reads it back and an editor on a PC opens it. The text of a line may be longer than the line typed, as `LIST` adds blanks and writes `?` as `PRINT`; `LOAD` takes 254 characters. It makes the file, or truncates it, as `BSAVE` does, and prints nothing. When the card fills up, it prints error 30. CTRL-C stops it, and the file keeps the lines before. `SAVE "NAME", "IP"` writes it to a TFTP server instead, below. |
| `BSAVE "NAME", A, N [, SLOT]` | Writes `N` words from `A` to the file `NAME` of the card's current folder as a `.bin` file, a line of `ADDR WORD` in hex for each, and prints `Words saved: 600, 00040000 to 00040257`. A name with no extension gets `.BIN`: `BSAVE "PROG", 0x40000, 600` writes `PROG.BIN`. It makes the file, or truncates it when it is there, and `LOAD` reads it back. When the card fills up, the file keeps what fitted, and `BSAVE` prints error 30. |
| `DELETE "NAME" [, SLOT]` | Deletes the file `NAME` of the card's current folder, its long name or its 8.3 name, as for `LOAD`, with its long-name entries, if it has them, and prints `Deleted NAME`. |
| `TYPE "NAME" [, SLOT]` | Shows the text file `NAME.BAS` of the card's current folder, or `NAME` when it has a dot, such as `TYPE "CHESS"` or `TYPE "readme.txt"`, and loads nothing: the program and the variables stay, and so does the current folder, unless a `SLOT` mounts a card, as for `DIR`. Typed at `READY.`, it stops after each page (Pages below). CR LF, LF, and CR end a line, a TAB goes to the next column of 8, and a line longer than the screen goes on in the next row. The text is ISO 8859-1, as for `LOAD`, and a byte that is no character is not shown. |
| `LOAD "NAME", "IP"` | Loads the `.bin` file `NAME.BIN`, or the BASIC program `NAME.BAS`, from the TFTP server at the IP address `IP`, such as `LOAD "HELLO.BIN", "192.168.1.10"`, as `LOAD` loads one from the card, and prints the same summary for a `.bin` file ([The network](../monitor/README.md#the-network)). `"IP:PORT"` sends the request to `PORT` instead of 69. It needs an IP address, from `IP` or `DHCP`. Without an answer, it prints `No answer from the TFTP server` after about 5 seconds; an error of the server is shown with its code and its message: `TFTP error 1, File not found`. A file that is not there keeps the program, as from the card. |
| `SAVE "NAME", "IP"`, `BSAVE "NAME", A, N, "IP"` | Writes the program's text, or the words, as to the card, to the file `NAME.BAS`, or `NAME.BIN`, of the TFTP server at `IP`, such as `SAVE "CHESS", "192.168.1.10"`, with `"IP:PORT"` as for `LOAD` ([The network](../monitor/README.md#the-network)). `BSAVE` prints the same summary as to the card. The server must take writes, as `tools/nicemon.py tftpd --write` does; without `--write` it answers `TFTP error 2, Writing is not allowed: tftpd --write allows it`. It needs an IP address, from `IP` or `DHCP`. Without an answer, it prints `No answer from the TFTP server` after about 5 seconds, and an error of the server ends it with its code and its message. CTRL-C stops `SAVE`, and sends the server an ERROR, so that it drops the file. `tools/nicemon.py tftpd` writes a file only when all of it came, so a write that fails leaves the file that was there. |
| `DIR "IP" [, "PAT"]` | Lists the files of the server `tools/nicemon.py tftpd` at `IP`, an IP address, with `:PORT` or not, whose names match the pattern `PAT`, with `*` and `?`, such as `DIR "192.168.1.10", "*.BIN"`, a line each with the name and the size; without `PAT`, all of them. A byte of a name that is not printable ASCII is left out, and a line shows its first 77 characters. The names have the same colors as those of the card. Another server answers with an error. |
| `PRINT [X] [; X] [, X]`, `? ...` | Prints its items, numbers and strings in quotes, such as `PRINT "A ="; A, B`. `;` joins two items, and `,` goes to the next column of 8. `TAB(N)` goes to column `N`, unless the cursor is past it, and `SPC(N)` prints `N` blanks, for an `N` of 0 to 255. Items with nothing between them are joined too. A line ends with CR LF, but for a `;` or a `,` at its end, which leaves the cursor there; `READY.` then starts a row of its own. `?` is `PRINT`. |
| `[LET] V = X` | Sets the variable `V` to the number `X`, such as `LET TOTAL = TOTAL + 1` or `TOTAL = TOTAL + 1`. |
| `[LET] V += X`, `V -= X` | Adds `X` to `V`, or subtracts it, so `TOTAL += 1` is `TOTAL = TOTAL + 1`. `V` may be an element of an array, whose subscripts are evaluated once, and a `V` with `%` is cut toward zero, as an assignment does. `A$ += B$` adds `B$` to the end of `A$`, and `-=` of a string is a `Type mismatch`. A `V` with no value is an `Undefined variable`. |
| `SWAP V, W` | Exchanges the values of `V` and `W`: two numbers, each stored as an assignment stores it, so a `%` is cut, or two strings, which are not copied. Variables and elements of arrays alike; one of each type is a `Type mismatch`, and a variable with no value an `Undefined variable`. |
| `POKE A, X` | Writes the word `X` to the address `A`, such as `POKE 0x41000, -1`. `PEEK(A)` reads it (Numbers below). |
| `HALT` | Halts the core, which the reset button, or a host over the link, starts again. The tests end with it. |
| `HELP` | Lists the statements, and the keys of the history. Typed at `READY.`, it stops after each page (Pages below). |

**Pages.** `LIST`, `TYPE`, `DIS "NAME"`, and `HELP`, typed at `READY.`,
fill the screen once, and then wait with `SPACE page, RETURN line, Q
quit` in the last row:

| Key | What it does |
|---|---|
| Space bar | Shows the next page. |
| RETURN | Shows the next row, or `LIST`'s next line. |
| Q | Ends the statement. |
| CTRL-C | Ends the line, as the break key does elsewhere. |

Any other key does nothing. The rows that left the screen are in the
history, which Page Up shows after the end. `LIST` never splits a line
between two pages, and an empty line before a section goes with the
section. In a program none of the four waits for a key, and CTRL-C stops
the program, as elsewhere. They
do not wait while a `WINDOW` is set either. `TYPE` is a keyword, so it
is no name of a variable.

The `NAME` of `LOAD`, `RUN`, `SAVE`, `BSAVE`, `DELETE`, `TYPE`, and
`DIS` on the card is a file of the current folder: `NICE` after a
reset, and then the folder that `CD` set. It may be a path of the
folders inside it, such as `LOAD "GAMES/CHESS"` or
`DELETE "GAMES/OLD/PONG.BIN"`, as
[Files](../monitor/README.md#files) has it, and a path with a leading
`/` starts in `NICE`, wherever the current folder is:
`LOAD "/GAMES/CHESS"`. `LOAD` and `RUN` of a BASIC program by a path,
and `RUN` of a `.bin` file by one, set the current folder to the
file's, once the file is found. So a program that loads a file by its
name alone, such as `LOAD "SIEVE.BIN"`, finds the file beside it, in
whatever folder the two are. `LOAD` of a `.bin` file, the other
statements, and a file of a TFTP server leave the current folder as it
is. A second path starts in the folder that the first went into: after
`RUN "GAMES/CHESS"`, `RUN "GAMES/PONG"` looks for a folder `GAMES`
inside `GAMES`, and is `File error 21`, while `RUN "PONG"` and
`RUN "/GAMES/PONG"` work. When the path of the file's folder would pass
255 characters, the `LOAD` is `File error 20`, and the program and the
current folder stay. A path takes no
`..`: `LOAD "../CHESS"` is `File error 20`. When another card went in,
and it has no folder of the current folder's path, a name with no
leading `/` is `File error 33, the current folder is not on the card`,
and `DIR` too, until `CD "/"`. The `.BAS` or
`.BIN` that they add goes on its last part, when that part has no dot:
`SAVE "V2.0/PROG"` writes `PROG.BAS` in the folder `V2.0`. A name with
nothing after its last `/`, such as `SAVE "GAMES/"`, and an empty name
get none, and are `File error 20, not a valid name`. TAB completes
a path a folder at a time, with a `/` after a directory. The ROM makes
no folder: one is made on a PC, or with `make sdcard CMD="mkdir GAMES"`,
and `CMD="rmdir GAMES"` deletes an empty one.

The on-board debugger, which MEGA+HELP brings up, and the tools on a
PC have pause, step, and inspect for machine code, so BASIC adds only
`LOAD` with no name, which loads a program with no host's tools and no
storage, `DIS`, which reads code with no host, and `TYPE`, which reads
a text. `DIR` and `LOAD` read programs from a card's FAT32 file system,
and `SAVE`, `BSAVE`, and `DELETE` write it. `TIME` shows the clock, which the dates of the files come from.
`DHCP` gives a board on a network an address with no host, and `LOAD`
with a server loads a program from a server on it.

## Numbers

A number is a double, IEEE 754 binary64, on nice_cpu's FPU, and BASIC
has no other kind ([doc/BASIC.md](../doc/BASIC.md#numbers)). A double
holds every whole number up to 2^53, so an address and a word are
exact.

- **Constants** are decimal, such as `5`, `-0.25`, `.5`, `5.`, and
  `1E3`, `1.5E-3`, or `2e+10`, or hex after `0x`, such as `0x1F`,
  which is a signed word, so `0xFFFFFFFF` is -1, or binary after `0b`,
  such as `0b00111100`, up to 32 significant digits, also a signed word.
  `LIST` shows a binary constant with as many digits as were typed, up
  to 32, so the rows of a font or a sprite line up. A decimal constant
  keeps 16 significant digits, and the 17th rounds the 16th. A letter,
  a digit, or a point right after a constant is a `Syntax error`, and
  one too large for a double an `Overflow`. A constant too small for
  one is 0.
- **The operators**, from the one that binds most: `^`, the power;
  the signs `-` and `+`; `*`, `/`, `DIV`, and `MOD`; `+` and `-`; `<<`
  and `>>`; the comparisons `=`, `<>`, `<`, `>`, `<=`, and `>=`; `NOT`;
  `AND`; and `OR` and `XOR`. Those of one level group to the left, and
  parentheses group as they do in arithmetic. So `-2^2` is -4, and
  `2^3^2` is 64. `/` divides as doubles do, so `PRINT 1/3` prints
  `0.333333333333333`.
- **`^`** multiplies when the power is a whole number, so `10^2` is
  100 and `(-2)^3` is -8. A negative number to a power that is not
  whole is an `Illegal quantity`, and `0^0` is 1.
- **The word operators**, `DIV`, `MOD`, `AND`, `OR`, `XOR`, `NOT`,
  `<<`, and `>>`, take their operands rounded toward zero, and each
  must fit a signed word, or it is an `Illegal quantity`. `DIV` and
  `MOD` divide toward zero, and `MOD` has the sign of its left
  operand. `>>` shifts 0 in, and a shift by 32 or more gives 0.
- **A comparison** gives -1 when it holds, and 0 when not, so `NOT`,
  `AND`, and `OR` join comparisons, as in `A > 0 AND A < 10`.
- **The functions** are `ABS(X)`, `SGN(X)`, -1, 0, or 1, `INT(X)`,
  rounded down, so `INT(-2.5)` is -3, `SQR(X)`, the square root, and
  `PEEK(A)`, the word at the address `A`, as a signed word, and
  `USR(A, X, ...)`, the result of a routine of machine code (Machine
  code beside a program below). Then the
  FPU's: `SIN(X)`, `COS(X)`, and `TAN(X)` of `X` in radians;
  `ASIN(X)` and `ACOS(X)` of `X`
  from -1 to 1, and `ATAN(X)`; `LOG(X)`, the natural logarithm, and
  `LOG2(X)` and `LOG10(X)`; `EXP(X)`, e to the power `X`;
  `HYPOT(Y, X)`, the square root of `Y * Y + X * X`, which does not
  overflow on the way; and `ATAN2(Y, X)`, the angle of the point
  (`X`, `Y`) from -π to π, as in C, so `ATAN2(1, -1)` is 3π/4 and
  `ATAN2(0, 0)` is 0. Both take `Y` first. Each is
  within 1 unit of the last place of the double, and gives the same
  bits on the board as in `niceemu`. `PI` is π, with no parentheses.
- **`MIN(A, B)` and `MAX(A, B)`** are the smaller and the larger of
  two numbers, so `MAX(L, MIN(R, X))` keeps `X` between `L` and `R`.
  They take two numbers, and no list. Each is one command of the FPU.
- **`WADD(A, B)`** is the sum of two words of 32 bits, modulo 2^32, as
  a signed word: a sum past the largest word goes on from the smallest,
  so `WADD(0x7FFFFFFF, 1)` is -2147483648. **`ROR(X, N)`** is the word
  `X` rotated right by `N` bits: the bits that leave at the right come
  back at the left. `N` counts modulo 32, so `ROR(X, 32 - N)` rotates
  left by `N`. Checksums, hashes, and generators of random numbers are
  made of these two. Both take their numbers as the word operators do:
  rounded toward zero, and an `Illegal quantity` if one does not fit a
  signed word. `WADD` and `ROR` are keywords, so they are no names of
  variables.
- **`MULH(A, B)`** is the high word of the product of two signed words,
  which has 64 bits: `A * B` divided by 2^32 and rounded down, so
  `MULH(-1, 1)` is -1. It multiplies numbers in fixed point: with `K%`
  a fraction times 2^31, `MULH(X%, K%) << 1` is `X%` times that
  fraction. **`SAR(X, N)`** is the word `X` shifted right by `N` bits
  with its sign kept, so `SAR(-16, 2)` is -4, where `-16 >> 2` shifts
  zeros in. That divides by 2^N and rounds down. From 32 bits on, it is
  0, or -1 for an `X` below 0, and an `N` below 0 is an `Illegal
  quantity`, as for `>>`. Both take their numbers as `WADD` does, and
  are keywords too.
- **`FRAC(X)`** is the part of `X` after its point, with the sign of
  `X`: `FRAC(2.75)` is 0.75, and `FRAC(-2.75)` is -0.75. It is exact.
- **`FRE(X)`** is the words that are free for the variables, the
  arrays, and the strings, after a sweep of the strings that no
  variable holds any more. An element of an array takes two words, or
  one with `%`, and a string its characters and two more. `X` is not
  used, so `FRE(0)` is the usual form. The sweep comes first, so a
  game calls `FRE` at a quiet moment, and not in the middle of a frame.
  While channels of TCP are open, some free room may lie between them
  and the strings: what a closed channel or old strings left. The next
  channel and the strings that fit it take it, but `FRE` does not count
  it.
- **`RND(X)`** is a random number from 0 to below 1, with 53 random
  bits, all a double holds: each multiple of 2^-53 in that range is as
  likely as the others. `RND` of a positive `X` gives the next number. A negative `X`
  starts the numbers again from `X`, so `RND(-1)` and the numbers after
  it are the same each time, and `RND(0)` starts them from the board's
  [random numbers](../doc/SYSTEM.md#random-numbers), so where they
  start differs from run to run and cannot be predicted from outside.
  For a secret, such as a salt, read that word itself,
  `PEEK(0xFFFFFF52)`, each time: who sees enough numbers of `RND` can
  compute the next. After a cold start they are
  the same each time.
- **A variable** has a name of up to 16 letters and digits, the first
  a letter, every one significant, in either case, so `Total` and
  `TOTAL` are one variable. A keyword is no name, but a name may start
  with one, as `TOTAL` starts with `TO`. A name that starts with `FN`
  or `PROC` and goes on, such as `FNORD` or `PROCESS`, is a function's
  or a procedure's, and no variable (Programs below). A `$` after a
  name makes a string's name (Strings below), and a `%` a whole
  number's (below). An
  assignment, `INPUT`, `GET`, and `RCURSOR` make the variable in a line typed,
  and a line of a program makes each of its names. A variable that
  none of them set is an `Undefined variable`. A variable is its
  double and its name, 4 to 7 words, after the program's lines (Programs
  below). When the variables and the arrays reach the frames below
  `HIMEM`, a variable more is `Out of memory`. `CLR` and `RUN` clear
  them, and `NEW` drops them.
- **A whole number's name** ends with `%`, such as `COUNT%`, and
  `A%(` is an array of whole numbers. `A`, `A%`, and `A$` are three
  variables. A number stored in one is cut toward zero, so `A% = 2.7`
  sets 2 and `A% = -1.5` sets -1, the way `POKE` cuts its value. A
  number below -2147483648 or above 2147483647 is an `Illegal
  quantity`. Each element of an array of whole numbers takes one word,
  where an element of numbers takes two, so `DIM F%(8191)` takes half
  the room of `DIM F(8191)`. A `%` variable takes the room of any
  other. The arithmetic is the same for all numbers, so `A% / 2` is
  1.5 when `A%` is 3. A `FOR` of a `%` variable cuts each value too:
  `FOR I% = 1 TO 2 STEP 0.5` never ends, as `I%` stays 1. A function's
  or a procedure's name has no `%`, but their parameters may.
- **`PRINT`** shows a number as C's `%.15G` does: its first 15
  significant digits, with the trailing zeros dropped, in fixed
  notation while the number is from 1E-4 to below 1E15, with a 0
  before the point, and else in E notation, with a sign and at least
  two digits in the exponent. So `1/3` is `0.333333333333333`, `0.1 +
  0.2` is `0.3`, `1E15` is `1E+15`, and `0.00001` is `1E-05`. A
  negative number has its `-`, -0 is `0`, and no blank comes before or
  after a number.

An expression's errors are `Division by zero`, of `/`, `DIV`, and
`MOD`, `LOG(0)`, and 0 to a negative power; `Overflow`, a result too
large for a double, such as `EXP(710)`; `Illegal quantity`, a number
that a function does not take, such as `SQR(-1)`, `LOG(-1)`,
`ASIN(2)`, or a word operator's operand that does not
fit; and `Formula too complex`, more than 16 values that wait for
the FPU, more than 16 strings that wait, or parentheses and signs
nested too deep for the stack. A
program never sees an infinity or a NaN.

## Programs

A line that starts with a number, 0 to 65535, is kept as a line of the
program, in the order of the numbers, and replaces the line of that
number; a number alone deletes its line. `LIST` shows the lines, and
`RUN` runs them, from the first. The line is tokenized as it is entered,
so a `Syntax error` of a constant or a name comes then, with no line
kept, and the other errors when the line runs, as `Syntax error in 20`,
with the number of the line, after which the program stops. A program
pasted over the debug link is entered line by line. An edit keeps the
variables, but `CONT` cannot go on after it. From a PC,
`tools/nicemon.py load --eth 192.168.1.65 --bas prog.bas` types a
program's text into BASIC and runs it, with no card
([tools/](../tools/README.md#running-a-basic-program)).

| Statement | What it does |
|---|---|
| `RUN [N]` | Runs the program, from line `N` or from its first, after a `CLR`. |
| `RUN "NAME" [, "IP"]`, `RUN "NAME", SLOT` | Loads `NAME` as `LOAD "NAME"` does, from the card, the one in `SLOT`, or from the TFTP server at `IP`, and runs it: a BASIC program as `RUN` runs it, and a `.bin` file as `SYS 0x40000` calls it, so `RUN "CHESS.BIN"` starts nice_chess. A program may load and run the next this way. A path on the card, `RUN "GAMES/CHESS"` or `RUN "GAMES/PONG.BIN"`, goes into the folder of the file, so the program finds the files beside it by their names alone, and the folder stays after it ends. A path starts in the current folder, so a second `RUN "GAMES/CHESS"`, from `GAMES`, looks for `GAMES/GAMES/CHESS` and is `File error 21`; one with a leading `/`, `RUN "/GAMES/CHESS"`, starts in `NICE`, so it runs the program from any folder, as often as it is typed. A file that is not there, or that has no line, runs nothing and keeps the program. |
| `LIST [N] [- [M]]` | Lists the lines from `N` to `M`: `LIST 100`, `LIST 100-200`, `LIST -200`, and `LIST 100-`. The keywords are in upper case, with a blank between two tokens, but before `)`, `,`, `;`, and `:`, after `(` and a sign, and between a function or an array and its `(`. A constant is shown as `PRINT` shows it, a hex one in hex, and a binary one with its digits as typed. The lines in a loop or a block are indented, and the parts of a line have colors (How listings look below). Typed at `READY.`, it stops after each page (Pages above). CTRL-C stops it. |
| `LISTO N` | Sets how `LIST` shows the lines, `N` 0 to 7, the sum of 1, which indents them, 2, which colors them, and the output of `DIS`, `DUMP`, `DIR`, and `HELP`, and 4, which puts an empty line between the sections of the program (How listings look below). 7 is the default, and 0 shows them plain. Any other `N` is an `Illegal quantity`. |
| `NEW` | Deletes the program and its variables and arrays. |
| `DELETE N [- M]` | Deletes the lines from `N` to `M`, as `LIST` takes them: `DELETE 100`, `DELETE 100-200`, `DELETE -200`, and `DELETE 100-`. `DELETE` with a string deletes a file instead (The statements above). |
| `RENUMBER [N] [, S]` | Numbers the lines from `N`, by `S`, 10 and 10 when not given, and changes the line numbers after `GOTO`, `GOSUB`, `RUN`, `THEN`, `ELSE`, `RESTORE`, `TRAP`, and `RESUME`, and those of `ON`'s lists, with them. A number of no line is kept. A marked line, `REM` and 1 to 4 hashtags, gets the next multiple of 10, 100, 1000, or 10000, so that the sections of a program keep round numbers (How listings look below). When a line would be past 65535, or `S` is 0, it is an `Illegal quantity`, and nothing changes. |
| `AUTO [N] [, S]` | Types the number of each line before it: `N` first, then that of the line stored last plus `S`, 10 and 10 when not given. A line with nothing after its number ends `AUTO` and deletes no line, and so does CTRL-C, an empty line, a statement typed with no number, and an error. |
| `FIND /T/ [, N - M]` | Lists the lines that hold the text `T`, with `T` reversed on the screen, from `N` to `M` as `LIST` takes them. `T` is looked for in each line as `LIST` shows it, with its blanks, so `FIND /A = 1/` finds `A=1` however it was typed, and `FIND /A=1/` finds nothing. The first character after `FIND` is the delimiter, which ends `T`, so `FIND !A / B!` finds `A / B`. A letter matches in either case, but in the text of a string, a `REM`, or a `DATA`, where it matches exactly. With the delimiter `"`, `T` matches only in that text: `FIND "Hello"` finds `PRINT "Hello"` but no variable `HELLO`. The line's number is no part of the text. CTRL-C stops it. |
| `CHANGE /T/ TO /U/ [, N - M]` | Replaces `T` with `U` in the lines from `N` to `M`, `T` found as `FIND` finds it. It lists each line that holds `T`, with `T` reversed, and asks `Change (Y, N, *)?`: `Y` changes the line, `N` passes it, `*` changes it and the lines after it with no question, and any other key stops. Each `T` in the line changes, from the left. The changed line is entered as if it were typed, so `CHANGE /PRINT/ TO /?/` changes nothing that `LIST` shows, and a line that becomes empty is deleted. A change that cannot be entered, as one past 254 characters, `Line too long`, stops `CHANGE` with its error, and the lines before it stay changed. `CHANGE` ends at `READY.`, also in a program, and `CONT` cannot go on. |
| `CLR` | Clears the variables, drops the arrays, and ends the loops and subroutines. |
| `GOTO N` | Goes on at line `N`. |
| `GOSUB N`, `RETURN` | Goes on at line `N`, and after the `GOSUB` at `RETURN`. |
| `IF X THEN S [ELSE T]` | Runs the statements `S` when `X` is not 0, else `T`. A line number after `THEN` or `ELSE` is a `GOTO`, and `IF X GOTO N` is one too. `ELSE` belongs to the last `IF` before it that has none, and the statements after `S` and `T` are theirs, up to the end of the line. |
| `IF X THEN`, `ELSE`, `ENDIF` | A block over lines: an `IF` whose `THEN` ends its line runs the lines after it when `X` is not 0, up to an `ELSE` at the start of a line, and else the lines after that `ELSE`, up to an `ENDIF` at the start of a line. `ELSE` may be left out, and blocks nest. A block with no `ENDIF` is `Missing ENDIF`. |
| `DO [WHILE X]`, `LOOP [UNTIL X]`, `EXIT` | Runs the statements between `DO` and `LOOP` again, while `X` is not 0 after `WHILE`, or until it is after `UNTIL`, which either may have, or until `EXIT`, which goes on after the `LOOP` of the latest `DO`. With no `WHILE` or `UNTIL` it loops until an `EXIT`. A `DO` whose `WHILE` fails at once goes on after its `LOOP`, and `Missing LOOP` when there is none. `EXIT` in a `FOR` loop in a `DO` leaves both. |
| `FOR V = X TO Y [STEP Z]`, `NEXT [V] [, W]` | Runs the statements up to `NEXT` with `V` from `X` to `Y`, by `Z` or by 1. The body runs once at least, as in Microsoft's BASIC. `NEXT` with no name ends the last loop, and `NEXT I, J` two. A `FOR` of a variable that has a loop ends that loop and those after it. |
| `END`, `STOP` | Ends the program. `STOP` prints `Break in 20` and the line, and `END` nothing. |
| `CONT` | Goes on after `STOP`, `END`, and the break key, unless the program was edited or an error came since: then it is `Can't continue`. |
| `REM TEXT` | A remark, the rest of the line, which `LIST` shows as it was typed. |
| `INPUT ["P";] V [, W$]` | Prints `? `, or `P` and `? `, and reads a number into `V` and a string into `W$`, with commas between them. A string is the text up to a comma or the end, without the blanks around it, or one in quotes, which may have commas. A line that has no number where one goes, a number in quotes, or text after a closing quote, is `Redo from start`, and `INPUT` asks again, as it does for a number too large, or one past a whole number's range for a name with `%`. An error in the subscripts of an array's element, such as a `Bad subscript`, is an error as in any statement, after the line is typed. Too few ask for the rest with `?? `, and too many print `Extra ignored`. A number may have a sign; an expression is not taken. CTRL-C is the break key. |
| `GET V`, `GET V$` | Sets `V` to the code of the next key typed, or 0 when there is none, and `V$` to the key, or `""`. It does not wait. |
| `GETKEY V`, `GETKEY V$` | Waits for a key, and sets `V` to its code, or `V$` to the key; a key typed ahead is taken at once. While it waits, the sound plays on and `ON FRAME GOSUB`'s handler runs, as in `SLEEP`, and it shows no cursor. CTRL-C is the break key, and `CONT` waits again. |
| `DIM A(N) [, B(N, M)]` | Makes the array `A` of `N + 1` elements, `A(0)` to `A(N)`, and `B` of `N + 1` rows of `M + 1`, each element 0. `DIM A$(N)` makes an array of strings, each element `""`, and `DIM A%(N)` one of whole numbers, a word each. `A` and `A(` are two names. An array that no `DIM` made is `Undefined array`, a subscript outside or one too many or too few `Bad subscript`, and a second `DIM` `Redimensioned array`. |
| `ON X GOTO N, M`, `ON X GOSUB N, M` | Goes to the line of the X-th number, as `GOTO` and `GOSUB` do: `ON 2 GOTO 100, 200` goes to 200. `X` is rounded toward zero. An `X` of 0 or past the list goes on after the statement, and below 0 it is an `Illegal quantity`. A `GOSUB` comes back after the statement. `ON FRAME GOSUB N` is a handler of the frames (The screen and the time below). |
| `DEF FNA(X, Y$) = E` | Defines the function `FNA` of the parameters `X` and `Y$`, with the value of the expression `E`, which `FNA(1, "S")` gives, `E` with `X` 1 and `Y$` `"S"`. `DEF FNP = 3.14` has no parameters, and `FNP` calls it. `DEF FNA$(X) = ...` gives a string. The parameters are variables of numbers or strings, which have their own values again after the call, and the other variables are the program's. A name that starts with `FN` is a function's, and a call finds its `DEF` anywhere in the program; with none it is an `Undefined function`, with another count of arguments a `Syntax error`, and with an argument of the other kind a `Type mismatch`. A `DEF` that runs does nothing, as `REM`. |
| `DEF FNA(X)`, `= E` | A function over lines: with no `=` after its parameters, a call runs the statements after them up to a statement `= E`, whose `E` is its value, as `IF N < 2 THEN = 1`. A function calls itself about 30 deep, as its calls have 512 words of the processor's stack, past which it is `Formula too complex`. A `DEF` that runs does nothing, so a program that reaches one runs on into the function's lines: they go after the program's `END`. The program's end in one is `FN without =`, and `=` with no function running is `= without FN`. |
| `COMPILE FNA [, PROCB ...]` | Turns a function of numbers, on one line or over lines, or a procedure, into machine code, which its calls then run. The results stay the same, and one with a loop runs many times as fast (Compiled functions and procedures below). On the Nexys4DDR, whose ROM has no room for the compiler, it does nothing. |
| `DEF PROCA(X, Y$)`, `ENDPROC` | Defines the procedure `PROCA`, a statement, which `PROCA(1, "S")` calls: it runs the statements after the parameters up to `ENDPROC`, which goes on after the call. Its parameters are as a function's, and it calls itself as deep as the frames have room, 73 deep with one parameter. A procedure's lines go after the program's `END` too, as a `DEF` that runs does nothing. With no `DEF` it is an `Undefined procedure`, and `ENDPROC` with no procedure running is `ENDPROC without PROC`. |
| `LOCAL X, Y$` | In a procedure or a function, keeps the values of `X` and `Y$`, and sets them to 0 and an empty string, until the `ENDPROC` or `=`. It comes before the loops of the procedure, whose `NEXT` or `LOOP` it would hide. With no procedure or function running it is `LOCAL without PROC`. |
| `HIMEM = A` | Sets the top of BASIC's memory, and does a `CLR`. `A` is from the end of the variables plus 512 words up to the default, as below; outside them it is `Out of memory`. `HIMEM` in an expression reads it, such as `PRINT HIMEM`. |

CTRL-C is the break key. A program polls it every 64 statements, and
stops with `Break in 20` and the line, after which `CONT` goes on. `GOTO` and
`GOSUB` take a line number, which keeps the address of its line once
it is found, and is no expression. A loop and a subroutine take a
frame each, 8 and 3 words, a `DO` 8, and a procedure 4 and 3 for each
parameter, of the 512 words below `HIMEM`, so a `GOSUB` that never
returns is `Out of memory` after 170 of them. The errors of the
programs are `Undefined line`, `NEXT without FOR`, `RETURN without
GOSUB`, `LOOP without DO`, `EXIT without DO`, `Missing LOOP`, `Missing
ENDIF`, `ENDPROC without PROC`, `= without FN`, `FN without =`, `LOCAL
without PROC`, `Can't continue`, `Undefined array`, `Bad subscript`,
and `Redimensioned array`. A program can catch them with `TRAP` (Errors
in a program below).

The program's lines start at `0x40000`, a word for each token and
constant, and the variables follow them, then the arrays, each element
a double, and the frames. `HIMEM` is the top of them, by default the
top of the RAM less the room of BASIC's RAM and its stack, and on the
MEGA65 the TLS area of HTTPS too, so that a
routine that `SYS` calls may live above a lower `HIMEM`, as in BBC
BASIC. `HIMEM = A` takes an `A` from the end of the variables plus the
frames' 512 words up to that default, 378880 (`0x5C800`) on the
MEGA65 and 318464 (`0x4DC00`) on the Nexys4DDR. An `A` outside them, a negative one too, is `Out of memory`, and
`HIMEM` stays. The arrays do not count, as its `CLR` frees them, so a
`HIMEM` may go below them. A lower `HIMEM` may be raised again, but not
above the default. An empty program writes no word where the lines
start, so after `NEW` a `.bin` program there stays as it was.

So a program, its variables, and its arrays have 114K words on the
MEGA65, and 55K on the Nexys4DDR. `0x40000` is the RAM's first word,
which is under the ROM at 0 too
([doc/SYSTEM.md](../doc/SYSTEM.md#the-ram-under-the-rom)). Two things
follow. A `.bin` file loaded at `0x40000` writes into BASIC's memory,
below `HIMEM`, so the `LOAD` ends with `NEW`. And a write to the ROM's
addresses, such as `POKE 0x100, 1`, writes the RAM under it, which is
the program: it changes the program in memory. In `niceemu`, which has
no ROM and no RAM under it, the write changes word `0x100` alone; the
program is at `0x40000`, and `HIMEM` is 378880, as on the MEGA65.

### Finding mistakes

`TRACE ON` prints the number of each line as the program comes to it,
in brackets, `[20]`, among the program's own output. `STEP` runs a
stopped program one statement at a time, `BREAK` stops it at a line,
`VARS` lists its variables, and `WHERE` the subroutines and loops it
is in.

| Statement | What it does |
|---|---|
| `TRACE ON`, `TRACE OFF` | Prints `[N]` as the first statement of line `N` runs, or stops doing so. It may be in the program, around the lines to watch. `RUN` and `NEW` keep it. |
| `STEP` | After a stop that `CONT` goes on after, runs one statement and stops again before the next. It is typed alone, or last on a line. Where `CONT` cannot go on, it is `Can't continue`. In a program it is a `Syntax error`. |
| `VARS` | Lists the variables that have a value, one a row, as `LET` writes them, the arrays that `DIM` made, as `DIM` writes them, and the compiled functions and procedures, as `COMPILE FNA` and `COMPILE PROCB`. It may be in the program too. CTRL-C stops it. |
| `BREAK N` | Sets a breakpoint at line `N`: the program stops before the line's first statement, as `STOP` stops it, with `Break in N`, and `CONT` and `STEP` go on. There may be 8; a 9th is `Out of memory`, and a line that is not there `Undefined line`. |
| `BREAK` | Lists the lines that have a breakpoint, on a row, in the order they were set. |
| `BREAK OFF [N]` | Removes the breakpoint at line `N`, or all of them. |
| `WHERE` | Lists the `GOSUB`s, `PROC`s, functions over lines, `FOR` loops, and `DO` loops that the program is in, the last first, one a row. It may be in the program too. CTRL-C stops it. |

Each stop that `CONT` goes on after, `STOP`, CTRL-C, a breakpoint,
and `STEP`'s, shows the line where it stopped as `LIST` shows it. On
the screen, the statement that runs next has its colors reversed:

    RUN
    Break in 20
    20 A = A + 1: B = B * 2: PRINT A
    READY.
    STEP
    20 A = A + 1: B = B * 2: PRINT A

Here `B = B * 2` is reversed after the `STEP`. A program that stops at
the end of a line shows that line with nothing reversed, and goes on
with the next.

Between a stop and `STEP` or `CONT`, statements typed without a number
print and set the variables, such as `PRINT A` or `A = 5`. An edit of
the program, or an error, means that `CONT` and `STEP` cannot go on.

`STEP` goes into a `GOSUB`, a `PROC`, and a `TRAP`'s handler, as their
lines are the program's. It passes over a function over lines, which
runs whole within the statement that calls it, and `TRACE` shows none
of its lines. The handler of `ON FRAME GOSUB` runs between two steps,
unseen, and `TRACE` does not show its lines either.

`VARS` shows the variables in the order in which the program, or a line
typed, first named them. A string is in quotes, and one too long for its
row is cut, with `...` before its closing quote. A name with no value
yet, such as one after `CLR`, is left out, and so are the functions of
`DEF FN` that are not compiled. With `LISTO`'s colors, the names, the
numbers, and the strings have those of `LIST`:

    VARS
    A = 3.5
    I% = 7
    N$ = "HELLO"
    B(10, 5)
    C$(20)

`WHERE` shows a `GOSUB`, a `PROC`, and a function over lines with the
line that called it, and a `FOR` loop, with its variable, and a `DO`
loop with the line where it starts. The handler of `ON FRAME GOSUB`
shows as `ON FRAME`, and one started by a line typed has no line.
Here a function over lines fails in line 310, called in line 210 of a
`PROC`, which a `DO` loop calls, in a subroutine that a `FOR` loop
calls:

    RUN
    Division by zero in 310
    READY.
    WHERE
    PROC from 100
    DO in 100
    GOSUB from 10
    FOR I in 10

After an error, `WHERE` still shows where the program was. The next
typed line drops these frames, and each `LOCAL` gets its value back,
unless the line starts with `WHERE` or `VARS`, which show them, or with
`RETURN`, `NEXT`, `ENDPROC`, or `LOOP`, which go on with them. `RUN`,
`CLR`, `NEW`, and an edit drop them too. What the failing statement itself
had started is gone, as for a `TRAP`'s handler, and so is a function
over lines that failed: `WHERE` shows the statement that called it.
`CONT` cannot go on after an error, but a typed `RETURN` or `NEXT`
goes on with what `WHERE` shows, as after `STOP`.

A typed line makes frames too: after `GOSUB 100: PRINT "BACK"`, the
`RETURN` of the subroutine goes on with `PRINT "BACK"`. BASIC keeps one
typed line, and the next one is written over it from its start. So
after a stop or an error in the subroutine, a short line, such as
`CONT`, leaves `PRINT "BACK"` as it was, and the `RETURN` still goes on
there. A line that is long enough to reach it takes its place, and the
`RETURN` then ends at `READY.`. `NEXT`, `ENDPROC`, and `LOOP` go back
to a typed line in the same way.

A breakpoint belongs to the line's number: `LIST` and `SAVE` do not
show it, `RENUMBER` changes it with its line, and `RUN` keeps it. A
line deleted or typed again keeps its breakpoint, until `RENUMBER`,
which removes the breakpoint of a line that is not there, as another
line may get its number. `NEW` and `LOAD` of a program remove them
all. A breakpoint in a function over lines
does not stop, as `STEP` passes over such a function, and neither does
one in the handler of `ON FRAME GOSUB`. `BREAK` may be in the program
too, as in `5 BREAK 200`.

`TRACE`, `BREAK`, `VARS`, and `WHERE` are keywords, and so are `FIND`
and `CHANGE`, so they are no names of variables.

A program that has `TRACE` on or a breakpoint, or that runs after
`STEP`, polls the
keyboard at each statement. So the keys typed while it runs go into the
keys typed ahead at once, and CTRL-C stops it at the next statement.

### Measuring performance

A program that is too slow usually spends most of its time in a few
lines. Find them first: they are the ones worth making faster.

**`TI` around a part.** `TI` is the time in microseconds, so its value
before and after a part gives the part's time:

```
10 T = TI
20 FOR I = 1 TO 1000: A = SQR(I): NEXT
30 PRINT (TI - T) / 1000; " MS"
```

This needs a guess of where to look. Around the body of a `PROC` that
calls itself, the time of the inner calls is in the outer one's too,
so a sum of such times counts them twice.

**`PROFILE`** measures every line at once, on the board alone, with no
change to the program. It counts the cycles of the clock that each line
takes, so the time of the floating-point unit counts as it is.

| Statement | What it does |
|---|---|
| `PROFILE ON` | Clears the counts, and counts from the next statement on. It may be typed before `RUN`, or be in the program, around the part to measure. `RUN` keeps it on, as it keeps `TRACE`. |
| `PROFILE OFF` | Stops counting, and keeps the counts. |
| `PROFILE` | Lists the routines and the lines that took the most time, the most first. CTRL-C stops it. |

Here `chess.bas`, before it compiled its generator of the moves,
played itself for four half-moves on the MEGA65 R6,
with `THINKSECONDS = 2`, a line `55 PROFILE ON`, and `PROFILE` after
the fourth:

```
 58.3%    1622 ms           3740 DEF PROCGENERATE
 13.8%     385 ms           4110 DEF PROCPAWNMOVES
  8.5%     237 ms           2930 DEF PROCSEARCH
  6.5%     181 ms           5220 DEF PROCMAKEMOVE(CODE)
  4.3%     119 ms           5610 DEF PROCUNMAKEMOVE

 14.3%     398 ms    23864  3890 IF TARGET THEN EXIT
 11.2%     311 ms    20016  3920 IF TARGET * SIDE < 0 AND TARGET <> 7 THEN PROC
  8.5%     238 ms    23864  3880 TOSQUARE += RAYSTEP: TARGET = BOARD%(TOSQUARE)
  6.3%     175 ms    20016  3860 RAYSTEP = DIRECTION%(RAY): TOSQUARE = FROMSQUA
  4.8%     133 ms     6680  4250 IF TARGET * SIDE < 0 AND TARGET <> 7 THEN IF T
  2.6%      71 ms    20016  3870 DO
  2.4%      67 ms     6806  3900 IF CAPTURESONLY = 0 THEN PROCADDMOVE(FROMSQUAR
  2.4%      66 ms    20016  3930 NEXT RAY
  1.6%      45 ms     3340  4270 IF ENPASSANT THEN IF ABS(ENPASSANT - FROMSQUAR
  1.6%      45 ms     6682  3800 PIECE = BOARD%(FROMSQUARE) * SIDE
```

Each row has the share of the time of all the lines counted, the time
in milliseconds, how often the line was come to, and the line as `LIST`
shows it, cut to the row. A line is come to when its first statement
runs, so a loop within one line counts once. A routine is the lines
from a `DEF PROC`, or the `DEF FN` of a function over lines, up to the
next such `DEF`, and its row shows the `DEF`. The lines before the first
one are a routine too, shown by the program's first line. Up to 5
routines come first, when the program has such a `DEF`, and then up to
10 lines. A line that took no time is left out.

Here `PROCGENERATE` takes more than half of the time, and its loop over
the rays, lines 3860 to 3930, most of that. These lines are the ones to
make faster: with variables with `%`, which are whole numbers
([Numbers](#numbers)), or as a function for `COMPILE` ([Compiled
functions and procedures](#compiled-functions-and-procedures), and [The
speed of compiled code](#the-speed-of-compiled-code)). `chess.bas` now
compiles them, with the pawns' moves, as `PROCGENPIECES`, which makes
its search 2.6 times as fast in `niceemu`
([Chess in BASIC](../examples_basic/README.md#chess-in-basic)).

What the numbers do not say:

- The time of a function of `DEF FN` on one line, and of a compiled
  function or procedure, counts for the line that calls it. The lines
  of a function over lines count on their own, and so do those of the
  handler of `ON FRAME GOSUB`.
- A wait counts for the line that waits, such as that of `INPUT`,
  `GETKEY`, or `SLEEP`. A stop does not count: the time from `STOP`,
  CTRL-C, a breakpoint, or an error up to `CONT` counts for no line.
- `PROFILE` leaves its own time out, but it makes the program slower on
  the clock, by some 15 percent in `chess.bas`. So a program that keeps
  to the clock does less: `chess.bas` searches fewer moves in its
  seconds, and the handler of `ON FRAME GOSUB`, which runs once a
  frame, has a larger share than without `PROFILE`.
- Compiled code looks for CTRL-C in every round of a loop while
  `PROFILE` counts, not in every 64th. A short loop with `%` on its
  variables may take 6 times as long then, so its share is too large.
  To time such a function, take `TI` before and after its call, without
  `PROFILE`.

The counts take as many words as the program, from the room of the
strings, so `FRE` shows that much less. They are made when the first
line runs after `PROFILE ON`, or after `RUN`, which starts them from 0
again, as `CLR` does. An edit of the program, `NEW`, `LOAD`, and
`HIMEM` drop them, and `PROFILE` then lists nothing. Where there is no
room for them, the line is `Out of memory`.

The handler of [Once a frame](#once-a-frame) shows another way, with
`FRAMELINE`: it samples the line that runs, 60 times a second, and
needs no room for the counts, but gives shares, not times, and only
after some seconds of a run.

`PROFILE` is a keyword, so it is no name of a variable.

### Compiled functions and procedures

`COMPILE` turns a function of `DEF FN` into machine code, in the memory
of the program, and every call after it runs the code:

```
10 COMPILE FNG
20 PRINT FNG(1071, 462)
30 END
40 DEF FNG(A, B)
50  DO WHILE B > 0
60   T = A MOD B: A = B: B = T
70  LOOP
80 = A
```

The program prints the same without line 10. Each value is the same to
the last bit, and so are the errors. The gain is in the loops inside the
function, as the call itself takes the same time as before: the loop of
[mandelfn.bas](../examples_basic/README.md#the-mandelbrot-set-compiled)
runs about 14 times as fast in `niceemu`, and a function on one line
takes between a third and four fifths of its time.
[The speed of compiled code](#the-speed-of-compiled-code), below, has
the gain of each statement on the board, and the code itself.

The compiler is in the ROM of the MEGA65 alone. On the Nexys4DDR
`COMPILE` does nothing, so a program runs as its lines there, slower and
with the same results.

`COMPILE` takes a procedure of `DEF PROC` as well, `COMPILE PROCA`,
and every call of it after that runs the code:

```
10 COMPILE PROCSUM
20 PROCSUM(100): PRINT S
30 END
40 DEF PROCSUM(N)
50  LOCAL I
60  S = 0: FOR I = 1 TO N: S = S + I: NEXT
70 ENDPROC
```

`COMPILE` takes a function or a procedure with these statements:

- `V = X`, `LET`, `V += X`, and `V -= X`, with a variable of a number,
  also one with `%`, the program's or a parameter,
- `IF` with `THEN` and `ELSE`, on one line, and over lines up to
  `ENDIF`,
- `DO` and `LOOP` with `WHILE` and `UNTIL`, and `EXIT`,
- `FOR` and `NEXT`, with or without `STEP` and the variable after
  `NEXT`, also `NEXT J, I`,
- `GOTO N`, `THEN N`, `ELSE N`, and `IF X GOTO N`, to a line of the
  function after its `DEF`,
- `POKE`,
- `= X` in a function and `ENDPROC` in a procedure, also in an `IF` or
  a loop,
- `LOCAL` of variables of numbers, also those with `%`, outside every
  `IF` and loop, and not after a `GOTO`, nor on a line that a `GOTO`
  goes back to, so that it runs once,
- `REM`.

An element of an array of numbers may stand where a variable does, but
as the variable of a `FOR`.

A function ends at the first `= X` outside every `IF` and loop, or
before the next line that starts with `DEF`. A procedure ends at the
first `ENDPROC` outside every `IF` and loop, and one with no `ENDPROC`
there does not compile, nor does one with `= X`, nor a function with
`ENDPROC`. Each `LOOP`, `NEXT`, and
`ENDIF` closes the `DO`, `FOR`, or `IF` before it in the text, so `IF A
THEN LOOP` and `IF A THEN NEXT` do not compile.

A `GOTO` may go back, on, and out of loops, but not into a loop. When it
leaves a loop and is still in another one, two rules hold, as the
interpreter keeps the loop that the `GOTO` left:

- It may leave a `FOR`, but not a `DO`. `EXIT` leaves a `DO`.
- The `NEXT` of the `FOR` that it is still in names its variable.

So this function compiles with `NEXT I` in line 60, and not with `NEXT`
alone, which would go on with the loop of `J`:

```
10 DEF FNA(N): S = 0
20 FOR I = 1 TO N
30  FOR J = 1 TO N
40   IF I * J > 10 THEN 60
50  S = S + J: NEXT J
60 NEXT I
70 = S
```

An expression may have only:

- numbers, `PI`, variables of numbers, also those with `%`, and elements
  of arrays of numbers,
- the operators, the comparisons, `NOT`, the signs, and the
  parentheses,
- `ABS`, `SGN`, `INT`, `FRAC`, `SQR`, `SIN`, `COS`, `TAN`, `ASIN`,
  `ACOS`, `ATAN`, `LOG`, `LOG2`, `LOG10`, `EXP`, `MIN`, `MAX`,
  `HYPOT`, `ATAN2`, `WADD`, `ROR`, `MULH`, and `SAR`,
- `PEEK`, `TI`, `RND`, `KEY`, `JOY`, `SCRCHR`, `SCRCOL`, and
  `RDOT`.

Anything else is the error 121, `Can't compile`, with the line of the
function or the procedure where it is: another statement, such as
`PRINT` or `GOSUB`, a call of a procedure, a `LOCAL` of a string, a
function that gives a string, and an expression with a string, another
function of `DEF FN`, or a function such as `LEN`, `FRE`, `FRAME`, or
`FRAMELINE`. It then runs as its lines, as before. When the code does
not fit, it is `Out of memory`, and it runs as its lines too.

An array may get its `DIM` before or after the `COMPILE`, and the code
checks each subscript, as the function's lines do. The code is faster
when the `DIM` comes first, as it then has the array's place and size
in it. A typed line that makes a new name of a variable moves the
arrays, so it drops such code, as an edit does, and the function runs as
its lines until the next `COMPILE`. The lines of a program never do
that, as their names are made when they are typed or loaded.

While the code runs, CTRL-C stops it within 64 rounds of a loop, with no
`CONT` after it, as in any function over lines. The notes of `SOUND` and
`PLAY` end and go on as often. The handler of `ON FRAME GOSUB` waits
until the function returns.

A compiled procedure runs as a function over lines does, so a few
things differ from its lines:

- `TRACE`, `STEP`, and `BREAK` do not see its lines, and CTRL-C has
  no `CONT` after it.
- An error in it is the call's. The handler of `TRAP`, and the program
  after an error that no `TRAP` takes, find its parameters and its
  `LOCAL`s as they were before the call. `RESUME` runs the call again,
  and `RESUME NEXT` goes on after it.
- In an expression, such as `X = PROCA`, it runs up to its `ENDPROC`,
  which is then `ENDPROC without PROC`, as for its lines.

The code takes 3 to 11 words for each number, variable, and operator,
about 11 more for the subscript of an element, about 10 for a store in
one, and about 100 for a `FOR`
with its `NEXT`, the function of `mandelfn.bas` 382 in all,
and `FRE` shows what is left. `VARS` lists the compiled functions and procedures. `RUN`, `CLR`,
`NEW`, `HIMEM`, and an edit of the program, `RENUMBER` too, drop the
code, so `COMPILE` goes at the program's start. A second `COMPILE` of
the same function does nothing. `COMPILE` is a keyword, so no variable
may be named `COMPILE`.

### The speed of compiled code

The gain of `COMPILE` depends on what the function does. On the MEGA65,
a `GOTO` or an `IF` gains 10 times and more, sums and products 6 to 10
times, the elements of arrays 5 to 7 times, and `SIN` less than 2 times.
With `%` on the variables, sums and comparisons gain 50 to 300 times,
and the elements of arrays with `%` 30 to 200 times. The values never change. This section shows
the code and where its time goes. You need none of it to use `COMPILE`.

**What goes away.** Without `COMPILE`, BASIC reads a statement again
each time it runs. It finds out what each word is, which operator comes
first, and where the statement ends. `COMPILE` does that once, and
leaves the instructions that do the work. These are all 11 for `K = K +
P`, with `K` and `P` for the addresses of the two variables. The `FPU_`
names are registers of the FPU, the floating-point unit, which computes
with BASIC's numbers:

```
                MOVE    @V_CUR, 0x8067          ; the line, for an error
                MOVE    @FPU_X_LO, @K           ; K to the FPU, two words
                MOVE    @FPU_X_HI, @K+1
                MOVE    @FPU_X_LO, @P           ; P to the FPU
                MOVE    @FPU_X_HI, @P+1
                MOVE    @FPU_CMD, ADD           ; add them
                AND[M]  R0, @FPU_STATUS, 0xF00  ; an error, as Overflow?
        ?!Z     CALL    check_flags             ; then report it
                MOVE    @K, @FPU_X_LO           ; the sum to K
                MOVE    @K+1, @FPU_X_HI
                MOVE    @FPU_CMD, DROP          ; and off the FPU's stack
```

As a line of BASIC, such a statement takes about 150 instructions.

**What stays.** Four things take the same time, or nearly so, in
compiled code:

- *The FPU.* Every number of BASIC is a double of 64 bits. The FPU adds
  or multiplies two in about 15 cycles of the clock, and divides in
  about 40, but a `SIN` or an `EXP` takes some hundreds. The code waits
  for it as BASIC does.
- *The checks.* The code finds the same errors, in the same line, as
  the function's lines do, and no switch turns that off.
- *The variables' places.* A variable without `%` stays in memory. The
  code keeps none of these in a register, so it writes `K` at the end of
  one statement and reads it again in the next.
- *The call.* BASIC still runs the statement that calls the function,
  and passes its parameters.

**Why arrays gain less.** `F%(K) = 0` is 14 instructions of its own, and
it calls a routine of the ROM, which turns the subscript into a whole
number:

```
                MOVE    @FPU_X_LO, @K           ; the subscript to the FPU
                MOVE    @FPU_X_HI, @K+1
                CALL    flag_word               ; K as a whole number, in R1
                CMP     R1, 10                  ; the size of DIM F%(9)
        ?!C     CALL    err_subscript           ; not 0 to 9
                PUSH    R1                      ; keep the subscript
                MOVE    @FPU_X_W, 0             ; the value to the FPU
                AND[M]  R0, @FPU_STATUS, 0xF00  ; an error?
        ?!Z     CALL    check_flags
                AND[M]  R0, @FPU_STATUS, FITS   ; too large for a word?
        ?Z      CALL    err_quant
                POP     R1
                MOVE    @F%[R1], @FPU_X_W       ; store it as a word
                MOVE    @FPU_CMD, DROP
```

Here `F%` is the address of the array's first element. The code checks
that the subscript is in range, and a store in an array with `%` also
that the value is a whole number that fits. A routine in assembly does
the same with `CLR @R2`, one instruction, because its author knows all
that. A subscript that is a constant, as in `F%(3)`, needs no check while
the function runs, as `COMPILE` made it. When the array has no `DIM` yet
at the `COMPILE`, the code calls a routine for each element, which looks
up where the array is.

**Whole numbers are the fastest.** A variable with `%` always holds a
whole number that fits a word of 32 bits. So the code of a function with
a loop computes on it with the processor, and not the FPU. `K% = K% +
P%` is then three instructions:

```
                ADD[M]  R1, K, P
        ?V      CALL    word_err                ; too large: Illegal quantity
                MOVE    K, R1
```

`K` and `P` are registers of the processor here. The code has seven for
the variables, and gives them to those that the function uses most, where
a use in a loop counts 8 times as much as one outside it, and one in a
loop inside that 64 times. The other variables with `%` are words in
memory, and each use of one takes a little longer.

It does so for:

- an assignment to a variable with `%`, or to an element of an array with
  `%`, of `A`, `A + B`, or `A - B`, and `+=` and `-=`
- such an assignment with `=` of any expression of `+`, `-`, `WADD`,
  `ROR`, `MULH`, `SAR`, `AND`, `OR`, `XOR`, `NOT`, `<<`, `>>`, and
  parentheses, as `ROR(A%, 6) XOR ROR(B%, 11)` or
  `SAR(MULH(A%, B%) + C%, N%)`
- a comparison of two values, as the whole condition of an `IF`, a
  `WHILE`, or an `UNTIL`
- a subscript of one of these forms
- a `FOR` of a variable with `%`, when its limit is one of these, and its
  `STEP`, if any, a whole constant or a variable with `%`

`A` and `B` are variables with `%`, whole constants, and, but in a
subscript, elements of arrays with `%`. Anything else, as `I% * 2`, takes
the FPU as before, and gives the same. `I% << 1` stays with the
processor.

`PEEK` and `POKE` take one instruction or two when the address is a
constant in hex in the I/O page, `0xFFFFFF00` to `0xFFFFFFFF`, such as
`POKE 0xFFFFFF0A, A%`, which plays a sample. A `PEEK` there may stand
where `A` does, and a register that changes as it is read is read once
for each `PEEK`, in the order of the text. A function with any other
`PEEK` or `POKE` computes on doubles alone. That includes one with the
registers of the math unit, `0xFFFFFF20` to `0xFFFFFF3F`, or of the FPU,
`0xFFFFFF88` to `0xFFFFFF8F`, which compiled code uses itself.

**A subscript is checked once.** `A%(I%)` and `A%(I% + 3)`, with `I%` in
a register, each compare the subscript with the size of the array, and
the element is then an operand of the next instruction. After `A%(I% + 3)`
the code knows that `I%` is not too large for `A%(I% + 2)`, and after
`A%(I%)` also that it is not below 0, so a later element of a smaller
subscript needs no check. The code forgets this when `I%` gets a new
value, where a loop starts and ends, for what it checked in an `IF` after
that, and, in a function with a `GOTO`, at each line. So use the element
with the largest subscript, and that with the smallest, first.

A sum may pass a word on the way to a value that fits, as `A% + B% - C%`
may. The value is right then too: the code of such an expression has a
second part, which computes it again on the FPU when a sum passes a word
or a count is below 0. So it takes about twice the memory of its words,
and `WADD`, which never passes a word, takes less.

**The gain of each statement.** These are cycles of the clock on the
MEGA65 R6, 100 for a microsecond, in a loop inside the function and
less those of the empty loop. `I`, `J`, and `X` are variables, and the
subscript `L` is one too:

| Statement | As its line | Compiled | Gain |
|---|---:|---:|---:|
| `GOTO`, to the next line | 159 | 6 | 27 times |
| `IF I < 0 THEN X = J`, not true | 517 | 39 | 13 times |
| `IF I > 0 THEN X = J`, true | 627 | 60 | 10 times |
| `X = J` | 298 | 31 | 10 times |
| `X = I + J` | 412 | 54 | 8 times |
| `X = I * J` | 413 | 55 | 8 times |
| `X = I * J + J * J - I` | 775 | 120 | 6 times |
| `POKE 0x1F000, L` | 664 | 91 | 7 times |
| `K% = J` | 377 | 61 | 6 times |
| `X = SQR(J)` | 429 | 68 | 6 times |
| `X = PEEK(0x40000)` | 465 | 77 | 6 times |
| `X = I / J` | 427 | 88 | 5 times |
| `X = A(L)` | 520 | 78 | 7 times |
| `X = A%(L)` | 524 | 72 | 7 times |
| `A(L) = J` | 517 | 83 | 6 times |
| `A%(L) = L` | 558 | 89 | 6 times |
| `X = M(L, L)` | 698 | 137 | 5 times |
| `FOR` and `NEXT`, a round of the empty loop | 340 | 94 | 4 times |
| `X = EXP(J)` | 820 | 459 | 1.8 times |
| `X = SIN(J)` | 857 | 497 | 1.7 times |

The same with `%` on every simple variable, in a loop of `I%`:

| Statement | As its line | Compiled | Gain |
|---|---:|---:|---:|
| `IF I% > 0 THEN K% = L%`, true | 688 | 4 | 172 times |
| `IF I% < 0 THEN K% = L%`, not true | 510 | 11 | 46 times |
| `K% += 1` | 473 | 3 | 158 times |
| `K% = I% + L%` | 481 | 3 | 160 times |
| `K% = L%` | 367 | 1 | 367 times |
| `K% = WADD(I%, L%)` | 668 | 2 | 334 times |
| `K% = ROR(L%, 6)` | 654 | 2 | 327 times |
| `A%(3) = K%` | 524 | 1 | 524 times |
| `A%(L%) = K%` | 549 | 3 | 183 times |
| `K% = A%(3)` | 561 | 2 | 280 times |
| `K% = A%(L%)` | 582 | 5 | 116 times |
| `K% = A%(L% + 1)` | 672 | 7 | 96 times |
| `FOR` and `NEXT`, a round of the empty loop | 359 | 15 | 24 times |
| `K% = M%(L%, L%)` | 761 | 21 | 36 times |
| `X = A(L%)` | 517 | 38 | 14 times |
| `A(L%) = 1` | 494 | 37 | 13 times |
| `X% = L% * I%` | 483 | 59 | 8 times |

Here every variable is in a register. In a function with more than seven,
a statement takes a few cycles more for each one that is not.

A call from a line of BASIC, `Y = FNA(I)`, less `Y = I`, with a function
on one line:

| The function's value | As its line | Compiled | Gain |
|---|---:|---:|---:|
| `X` | 701 | 579 | 1.2 times |
| `X * X + 1` | 915 | 625 | 1.5 times |
| `((X + 1) * X - 3) * X + SQR(X * X + 4) / 2` | 1829 | 823 | 2.2 times |
| `SIN(X)` | 1370 | 1159 | 1.2 times |

**Two whole programs.** The sieve is
[sieve.bas](../examples_basic/README.md#basic-with-machine-code), with
its loops in a function, and the assembly is the routine that it loads.
The picture is
[mandelfn.bas](../examples_basic/README.md#the-mandelbrot-set-compiled):

| On the MEGA65 R6 | As lines | Compiled | Machine code |
|---|---:|---:|---:|
| The sieve, 1899 primes, with `%` on its variables | 319 ms | 9 ms | 3.9 ms, in assembly |
| The same, without `%` | 299 ms | 59 ms | |
| The Mandelbrot set | 8101 ms | 1611 ms | 1280 ms, from C |

The sieve gains over 30 times, and without `%` 5 times, as the compiled code
keeps a variable with `%` in a register, and counts without the FPU. As
lines it is a little slower with `%`, as each value of such a variable
becomes a double. Assembly is about twice as fast again, as it checks
nothing. The picture is
mostly sums and products of doubles, which every version gives to the
same FPU, so the C gains little more than `COMPILE`.

**Two games.** [connect4.bas](../examples_basic/README.md#connect-four-in-basic)
and [gomoku.bas](../examples_basic/README.md#gomoku-in-basic) compile the
procedures that play a move and take it back, and Gomoku also the one
that scores the free cells. A game of the computer against itself, with
the same moves either way:

| On the MEGA65 R6 | As lines | Compiled |
|---|---:|---:|
| Connect Four, 6 moves ahead, 39 moves, with no pictures | 56.5 s | 18.7 s |
| Gomoku, 3 moves ahead, 32 moves | 34.8 s | 6.1 s |

These procedures have few variables with `%`, so they gain less than the
sieve.

**In `niceemu`** the gains look different, 19 times for the sieve, when
you count instructions or use `--step-time`. There an instruction is one
step, whatever it does. On the board, BASIC's own instructions take 3.2
cycles on average, as many of them wait for the FPU, and those of the
compiled sieve 2.5.

**To gain the most:**

- Put the loop inside the function, not the call inside a loop. A short
  function gains little, as the call is most of its time.
- Take out of a loop what is the same in each round, above all `SIN`,
  `EXP`, and a division.
- Copy an element to a variable when you use it more than once: `E =
  A(I)`, and then `E`.
- Put the `DIM` of each array before the `COMPILE`.
- Give every variable a value before the `COMPILE`, as `I% = 0: K% = 0`,
  and put the `COMPILE` outside every loop, function, and procedure. The
  code otherwise tests at most uses of a variable whether it has a value
  yet. This matters most for variables with `%`: a decoder of MP3 files
  took 1.5 times as long without it.
- Use few variables with `%` in the innermost loop, seven at most.
- Write the address of a `PEEK` or a `POKE` of the I/O page as a constant
  in hex, and put one of another address in a function of its own.
- Write `%` on every variable that counts, or that is a subscript, and on
  the function's parameters too, `DEF FNS(N%)`. Without `COMPILE`, a `%`
  costs a little time.
- When whole numbers and arrays are all that a loop does, and it must be
  faster than this, write it as
  [machine code](#machine-code-beside-a-program).

### Machine code beside a program

A BASIC program may load a routine of machine code and call it, for
what BASIC is too slow for, or for what only the hardware does. The
routine lives above a lower `HIMEM`, where BASIC never writes:

```
10 HIMEM = 0x4C000
20 LOAD "FAST.BIN"
30 SYS 0x4C000
40 PRINT "BACK"
```

`HIMEM = 0x4C000` comes first, as it clears the variables. It leaves
the 7K words from `0x4C000` up to `0x4DBFF` to the routine on the
Nexys4DDR, and more on the MEGA65, up to `0x5C7FF`, so the program runs
on both. The routine is assembled for its place, with `.ORG 0x4C000`,
and not for the start of BASIC's program:

```
                .ORG    0x4C000
                MOVE    R1, 42          ; the status that SYS prints
                RET
```

`LOAD` of a `.bin` file in a program goes on with the next statement
only when every word it wrote is at `HIMEM` or above. A word below
`HIMEM` may be over the program or its variables, so the `LOAD` ends
with `NEW`, and at `READY.`. A file that writes no word ends the
program too. A word from the default `HIMEM` up is the stack's, and is skipped
(Loading without a host below).

`SYS` calls the routine on BASIC's stack, and prints `Returned` and the
status in R1 when it returns with `RET`; the program then goes on.
`mon_exit` goes back to `READY.` instead, and stops the program. The
routine may call the monitor's entries ([monitor/README.md](../monitor/README.md#the-dispatch-table)),
and keeps away from the RAM below `HIMEM`, which is BASIC's. It stays
loaded until something writes over it, so a program that runs again
can test for it with `PEEK` before it loads it.
[examples_basic/README.md](../examples_basic/README.md#basic-with-machine-code)
has a whole example, `sieve.bas`, which compares the two.

`USR(A [, X1 [, X2 [, X3 [, X4]]]])` calls a routine in an expression,
quietly, for a program that calls it many times a second:

```
50 N = USR(0x4C000, 3, 4)
60 PRINT 1 + USR(0x4C000, N, 2) * 3
```

| | `SYS A` | `USR(A, X, ...)` |
|---|---|---|
| Is | A statement | A function, in any expression |
| Passes | R1 the entry of `mon_putc`, R2 and R3 0 | Up to four numbers in R1 to R4, each rounded toward zero to a word, and 0 for those not given |
| Gives | Nothing; prints `Returned` and R1 | R1, as a signed word, -2147483648 to 2147483647; prints nothing |
| After the return | Clears the FPU, the sound, the font base, and the mode word, closes the network, and shows the cursor again, blinking, with the display offset off, as after a program (`mon_restore`) | Leaves the screen, the sound, the font, the mode word, and the network as the routine left them |
| No program at `A` | Prints `No program at 0004C000` | The error 114, `No program`, which a `TRAP` takes |

So the routine of `USR` is a C function of nice_cpu's
[ABI.md](../nice_cpu/runtime/ABI.md): `int f(int a, int b)` is called
as it is, and a routine in assembly follows the same rules. It may
change R1 to R6 and the FPU's flags, and keeps R7 to R13, F1, F0, and
U of the SR. BASIC keeps its own registers across the call too, and
moves the numbers of the expression that wait on the FPU's stack aside
meanwhile, so the routine has all 16 values of the FPU's stack, and
whatever it leaves there is cleared. A number that is no word, such as
`1E10`, is an `Illegal quantity`, and more than four numbers are a
`Syntax error`.

`POINTER(V)` is the address of the value of the variable `V`, which a
program passes to the routine, so that the routine works on BASIC's
own variables and arrays:

```
60 DIM F%(8190)
240 C = USR(0x4C000, POINTER(F%(0)), 8190)
```

- `POINTER(A%(0))` is the address of the first element of an array
  with `%`, a word each, row by row, and `POINTER(A(0))` that of an
  element's double, two words, the low first.
- `POINTER(A)` and `POINTER(A%)` are the address of the variable's
  double: a variable with `%` holds its whole number in a double too.
- `POINTER(A$)` is the address of the string's first character, one a
  word, and `LEN(A$)` their count.
- A variable with no value is an `Undefined variable`, and an array
  that no `DIM` made an `Undefined array`.

The address of a number, or of an array's element, holds while the
program runs: an edit, and a new name in a line typed, move the
variables and the arrays. The address of a string's characters holds
until the program makes a string, as a sweep of the strings moves
them. So a program passes `POINTER` in the call of `USR`, and does not
keep it. A routine in C takes a byte offset into its module's memory
for a pointer, so its entry in assembly turns the address into one
(`monitor/mon_c.nasm`). CTRL-C is not seen while the routine runs, as for
`SYS`; the keys typed meanwhile wait for `GET`. A routine that ends
with `mon_exit` goes back to `READY.`, as from `SYS`. `USR` is a
keyword, so no variable may be named `USR`.

## How listings look

`LIST` indents the lines inside a loop or a block, one blank for each
level, and right-aligns the line numbers, so that the indents line up:

```
  5 FOR I = 1 TO 2
 10  IF I = 1 THEN
 20   PRINT "ONE"
 30  ELSE
 40   PRINT "TWO"
 50  ENDIF
 60 NEXT
100 DEF PROCA(X)
110  PRINT X
120 ENDPROC
```

These open a level: `FOR`, `DO`, an `IF` whose `THEN` ends its line,
and the `DEF` of a procedure or of a function over lines. These close
one: `NEXT`, and one more for each name after the first in `NEXT J, I`,
`LOOP`, `ENDIF`, `ENDPROC`, and an `=` that starts a line, which ends a
function over lines. An `ENDPROC` after an `IF` on the same line leaves
the procedure early, and closes none. An `ELSE` that starts a line is
one level out. A
line that closes a level before it opens one is one level out, so
`NEXT` lines up with its `FOR`. A loop on one line, such as `FOR I = 1
TO 3: PRINT I: NEXT`, changes nothing. The indent is at most 16 blanks,
and a program that jumps out of a loop, with two `NEXT`s for one `FOR`,
or that has an `ENDPROC` on a line of its own inside a block `IF`, may
show some lines a level too far out, but never less than none. A
procedure whose last `ENDPROC` follows an `IF` on its line leaves the
lines after it a level too far in.

The indent is only for the eye. BASIC drops the blanks before a line's
number and after it when the line is entered, so a listed line that is
changed and entered again, or a program that `SAVE` wrote with its
indent and `LOAD` reads back, is stored as before.

On the screen, `LIST` shows the parts of a line in colors of their own:
line numbers in gray, names of variables, functions, and procedures in
light blue, numbers in light green, strings and `DATA` in yellow, and
`REM` in cyan. The keywords and the rest are in the color of
`FOREGROUND`. A color that is the background's is shown in the color of
`FOREGROUND` instead, so that nothing disappears. `DUMP` and `DIS` show
their addresses in gray and their numbers in light green, and `DIS` its
registers in light blue; `HELP` shows the names in its statements in
light blue and the strings in yellow. `DIR` shows the names by their
kind, with the extension in either case: folders, with their `<DIR>`,
in light blue, `.BAS` in light green, `.BIN` in yellow, `.ROM` in light
magenta, `.WAV` in cyan, and the other names and all sizes in the color
of `FOREGROUND`. After a listing, and after
CTRL-C or an error in one, the colors are those of `FOREGROUND` and
`BACKGROUND` again. Only the screen has the colors: a host on the debug
link, and a file of `SAVE`, get the text alone.

`LISTO N` turns the two off and on: 1 indents, 2 colors, 3 does both,
and 0 neither. The colors of `DIS`, `DUMP`, `DIR`, and `HELP` go off and
on with those of `LIST`. A cold start sets 7, and `NEW` keeps it.

`LISTO 7`, the default, also shows the sections of a long program, with
an empty line before each, `LISTO 4` to `6` do with less of the rest, and
`LISTO 3` shows no sections, as by default before V4.2. A section
starts where the line numbers jump, by more than 10, and at a line
that is marked with hashtags:

```
LIST 180-
180 GOSUB 300
190 END

200 REM ## THE TITLE
210 PRINT "SECTIONS"
220 RETURN

300 REM ## THE GAME
310 GOSUB 200
```

A marked line starts with `REM`, then 1 to 4 hashtags, and then a blank
or the end of the line, so `REM #195: A FIX` and `REM ##########` are no
marks. `RENUMBER` closes the gaps in the numbers, but rounds the number
of a marked line up: to a multiple of 10 for `#`, of 100 for `##`, of
1000 for `###`, and of 10000 for `####`. The lines after it go on from
there, and the first line of the program gets `N`, marked or not. `##`
suits most programs, as the numbers end at 65535, which leaves room for
65 sections with `###`.

The empty lines are only between two lines that are listed, so `LIST
200-290` starts and ends with none, and they are no part of the program.
`SAVE` writes them to the file, as it writes the indent, and `LOAD`
passes over them. In a program numbered by more than 10, each line has
one before it, until `RENUMBER`.

### In Vim

`nicebasic.vim`, in this folder, is a Vim syntax file for `.bas` files.
It shows the parts of a line in colors of their own, as `LIST` does, and
the functions too. Copy it to
`~/.vim/syntax/nicebasic.vim` and add this line to `~/.vimrc`, after any
`filetype on`, because Vim takes `*.bas` for other BASICs:

```
autocmd BufRead,BufNewFile *.bas,*.BAS set filetype=nicebasic
```

## Errors in a program

An error stops a program, unless the program has a `TRAP`. Then the
error goes on at a line of the program instead, the handler, which can
look at the error, and go back with `RESUME`. The names are those of
BASIC 65, the MEGA65's own BASIC.

| Statement | What it does |
|---|---|
| `TRAP N` | From now on, an error while the program runs goes on at line `N`, and does not stop the program. `TRAP` alone turns this off. |
| `RESUME` | In the handler: runs the statement of the error again, such as after the handler fixed its cause. |
| `RESUME NEXT` | In the handler: goes on at the statement after the one of the error. After an error in an `IF`, that is the next line. |
| `RESUME N` | In the handler: goes on at line `N`. A line `N` that is not there is an error in the handler. |
| `ER`, `EL` | The number of the last error, and the number of its line. Both are numbers in an expression with no parentheses, as `TI` is. Before any error, `ER` is 0 and `EL` is -1, and after an error in a line typed `EL` is -1. |
| `ERR$(N)` | The message of the error number `N`: `ERR$(20)` is `Division by zero`, and `ERR$(0)` is `""`. A number of no error is an `Illegal quantity`. |

A program that asks again when the input is wrong:

```
10 TRAP 100
20 INPUT "DIVIDE BY"; D
30 PRINT 100 / D
40 END
100 PRINT ERR$(ER); " in "; EL
110 RESUME 20
```

The handler keeps the loops, the subroutines, and the procedures that
were running, so a `RESUME` goes back into them. What the statement of
the error had started is dropped, such as the subroutine of a `GOSUB`
to a line that is not there.

An error in the handler, before its `RESUME`, stops the program with
its message, so a handler that fails does not run again and again. A
`TRAP` in the handler ends the handler too, so a handler may go on with
`GOTO` instead of `RESUME`, when the program runs a `TRAP` again.
`RESUME` with no error to go back to is `Can't resume`.

An error in a function, on one line or over lines, cannot go back
into the function. `RESUME` runs the statement again that called the
function, and `RESUME NEXT` goes on after that statement, so the rest
of that statement is dropped, such as the rest of a `PRINT`. `EL` is
still the line in the function.

Only a running program goes to its `TRAP`: an error in a line typed
prints its message. `RUN`, `CLR`, `NEW`, an edit of the program, and an
error that stops the program turn the `TRAP` off. CTRL-C is no error:
it stops a program with a `TRAP` too, and `CONT` goes on.

### Failures of the files and the network

A statement of the card or the network that fails, such as `LOAD` of a
file that is not there, or `DIR` of a TFTP server that does not answer,
is an error too. Without a `TRAP` it stops the program, and prints the
line that tells what failed, such as `File error 21, no such file in
20`. In a line typed it prints the same line, without the line number.
With a `TRAP` the program goes to the handler, and these tell what
failed, as BASIC 65's disk status does:

| Function | What it gives |
|---|---|
| `DS` | The number of the last failure, or 0 before the first. |
| `DS$` | The line of the last failure, such as `File error 21, no such file`, or `""` before the first. It keeps 87 characters at most. |

`ER` is one of four errors, by the kind of failure:

| `ER` | Message | When |
|---:|---|---|
| 4 | `File not found` | The file is not on the card (`DS` 21), the TFTP server has no such file (`DS` 64, `TFTP error 1`), or the web server has no such page (`DS` 69, `HTTP status 404`). |
| 5 | `Device not present` | No card in the slot, no such slot, no IP address, no DNS server, or no answer to ARP, from the DHCP server, the DNS server, the time server, or the TFTP server. |
| 112 | `File error` | Any other failure of the card or a file, with `DS` below 40. |
| 113 | `Network error` | Any other failure of the network. |

`DS` is the number of the error that the monitor gives: 1 to 8 are the
SD card's, 16 to 33 the files', and 40 to 57 the network's. BASIC's own
are 60 to 62 for `NTP`, 63 and 64 for TFTP, no answer and an error of
the server, 65 for a TFTP server that is no `IP[:PORT]`, 66 for an
offset of `NTP` that is no `+HH:MM` or `-HH:MM`, 67 to 69 for
`HTTP$` ([HTTP](#http)), 70 to 80 for TLS ([TCP](#tcp)), and 81 to 88
for SSH ([Failures of SSH](#failures-of-ssh)).

A program that tries a second server when the first does not answer:

```
10 TRAP 100
20 LOAD "GAME.BIN", "192.168.1.10"
30 END
100 IF ER <> 5 THEN PRINT DS$: END
110 TRAP: LOAD "GAME.BIN", "192.168.1.11"
```

A `TRAP` takes a failure of `LOAD` and `RUN` of a program's text that
comes before the `NEW`, at the file's first line with a number, such
as no card, a file that is not there, a TFTP server that does not
answer, or a first line without a number, and the program stays whole.
From the `NEW` on, the load replaces the program, so a `TRAP` does not
take its errors, such as a `Line without a number` after it. A
`LOAD` of a `.bin` file that wrote a word below `HIMEM` before it
failed ends the program too, with `NEW`.

The numbers are those of BASIC 65 for the errors that BASIC 65 has,
and from 100 on for the others:

| `ER` | Message | `ER` | Message |
|---:|---|---:|---|
| 2 | `File open` | 32 | `Missing LOOP` |
| 3 | `File not open` | 33 | `LOOP without DO` |
| 4 | `File not found` | 100 | `Undefined variable` |
| 5 | `Device not present` | 101 | `Undefined array` |
| 6 | `Not input file` | 102 | `Undefined procedure` |
| 7 | `Not output file` | 103 | `= without FN` |
| 10 | `NEXT without FOR` | 104 | `FN without =` |
| 11 | `Syntax error` | 105 | `ENDPROC without PROC` |
| 12 | `RETURN without GOSUB` | 106 | `LOCAL without PROC` |
| 13 | `Out of data` | 107 | `EXIT without DO` |
| 14 | `Illegal quantity` | 108 | `Missing ENDIF` |
| 15 | `Overflow` | 109 | `Line too long` |
| 16 | `Out of memory` | 110 | `Line without a number` |
| 17 | `Undefined line` | 111 | `A byte that is no character` |
| 18 | `Bad subscript` | 112 | `File error` |
| 19 | `Redimensioned array` | 113 | `Network error` |
| 20 | `Division by zero` | 114 | `No program` |
| 22 | `Type mismatch` | 115 | `No sound` |
| 23 | `String too long` | 116 | `No sample player` |
| 24 | `File data` | 117 | `Bad WAV file` |
| 25 | `Formula too complex` | 118 | `Input past end` |
| 26 | `Can't continue` | 119 | `No sprites` |
| 27 | `Undefined function` | 120 | `No graphics` |
| 31 | `Can't resume` | 121 | `Can't compile` |

`Syntax error; HELP lists the statements` is 11 too. 109 to 111 come
from `LOAD` of a program's text alone, which is no running program. `TRAP`, `RESUME`, `ER`, `EL`, `ERR$`, `DS`, and
`DS$` are keywords, so `ER`, `EL`, and `DS` are no names of
variables.

## Strings

A string has 0 to 255 characters, bytes from 0 to 255, such as
`"HELLO"`. A name with `$` after it, `A$`, is a string variable, and
`A$(I)` an element of an array of strings, so `A`, `A$`, `A(`, and
`A$(` are four names. `A$ = "X"` and `LET A$ = "X"` assign one, and
`PRINT` prints one as it is.

`+` joins two strings, and `=`, `<>`, `<`, `<=`, `>`, and `>=` compare
them, byte by byte, a string before a longer one that it starts, and
give -1 or 0, as with numbers, so `IF A$ = "Y" AND N > 0 THEN ...`
works. A comparison of strings starts with a string, not with a `(`.
A string where a number goes, or a number where a string goes, is a
`Type mismatch`, longer than 255 characters `String too long`.

| Function | What it gives |
|---|---|
| `LEN(A$)` | The number of characters of `A$`. |
| `ASC(A$)` | The code of the first character of `A$`. `ASC("")` is an `Illegal quantity`. |
| `VAL(A$)` | The number at the start of `A$`, after blanks, as `INPUT` reads it, such as `VAL("0x1F")`, `VAL("0b101")`, and `VAL("-3E2X")`, or 0 when there is none. |
| `INSTR(A$, B$ [, N])` | The position of the first `B$` in `A$`, from 1, or 0 when there is none, looked for from position `N` or 1. An empty `B$` is found at `N`. |
| `RINSTR(A$, B$ [, N])` | The position of the last `B$` in `A$` that starts at position `N` or before it, from 1, or 0 when there is none. Without `N` it looks from the end. `RINSTR(A$, " ", W + 1)` is the blank at which a text breaks for a line of `W` characters. An empty `B$` is found at `N`, or after the last character when `N` is past it. |
| `PACK(A$ [, N])` | The four characters of `A$` from position `N`, or from 1, as a signed word, the first in bits 31..24: `PACK("ABCD")` is `0x41424344`. A character past the end counts as 0, so `PACK("A")` is `0x41000000` and `PACK("")` is 0. Hashes, such as SHA-256, and network protocols take text so. The order is the opposite of `BGET`'s and `BPUT#`'s, which put the first byte lowest. |
| `CHR$(N)` | The character of code `N`, from 0 to 255. `CHR$(0x80)` to `CHR$(0x99)` print blocks and arrows, which the editor gives no key for: ▀ at `0x80`, ▄ at `0x84`, █ at `0x88`, ▌ at `0x8C`, and ← ↑ → ↓ at `0x90` to `0x93` ([SYSTEM.md](../doc/SYSTEM.md#the-font) has them all). |
| `STR$(X [, W [, D]])` | The number `X` as `PRINT` shows it, such as `0.333333333333333`. With `W`, from 0 to 255, blanks before it up to `W` characters, so `STR$(7, 3)` is `"  7"`; a longer text stays whole. With `D`, from 0 to 15, `X` rounded to `D` decimals and shown with all of them, as C's `printf` shows it with `%.Df`, so `STR$(3.14159, 8, 2)` is `"    3.14"` and `STR$(2, 0, 2)` is `"2.00"`. A result of 0 has no sign, and a number of more than 15 digits before the point and after it is shown as `PRINT` shows it. |
| `HEX$(X)` | The word `X` as 8 hex digits in upper case, such as `000000FF`. |
| `UNPACK$(X)` | The word `X` as four characters, the first from bits 31..24, so `UNPACK$(0x41424344)` is `ABCD` and `PACK(UNPACK$(X))` is `X`. `X` is taken as the word operators take it. |
| `BIN$(X [, N])` | The word `X` in binary, from its first 1, such as `BIN$(5)`, `101`, and `0` for 0; with `N`, from 1 to 32, its low `N` digits with the zeros in front, so `BIN$(5, 8)` is `00000101`. |
| `LEFT$(A$, N)`, `RIGHT$(A$, N)` | The first and the last `N` characters of `A$`, or all of them when it has fewer. |
| `MID$(A$, N [, M])` | `M` characters of `A$` from position `N`, from 1, or all of them from `N` on. A position past the end gives `""`. |
| `TRIM$(A$)` | `A$` without the blanks at its start and at its end, and without the other characters from 0 to 32, such as TAB, CR, and LF. |
| `STRING$(N, A$)` | `N` times `A$`, one after the other, so `STRING$(40, " ")` is 40 blanks and `STRING$(3, "AB")` is `ABABAB`. |
| `UPPER$(A$)`, `LOWER$(A$)` | `A$` with its letters in upper case, or in lower case: `A` to `Z`, and the letters of ISO 8859-1, `À` to `Þ` and `à` to `þ`, but `×` and `÷`. |
| `URL$(A$)` | `A$` encoded for the path of a URL, such as `URL$("New York")`, `New%20York` ([HTTP](#http)). |
| `HTTP$(H$, P$)` | The page at `http://H$P$`, from a web server ([HTTP](#http)). |
| `IP$` | The Ethernet station's IP address, as `IP` shows it, such as `192.168.1.65`, or `0.0.0.0` while it has none. |
| `MAC$` | The station's MAC address, as `MAC` shows it, such as `02:4E:49:43:45:06`: six bytes of two hex digits, in capitals, with colons between them. Two of them compare as their bytes do. |
| `TIME$` | The clock's date and time, as `YYYY-MM-DD HH:MM:SS`, or `""` when it is not set. `TIME$ = A$` sets the clock, as `TIME` does, and a string that it does not take is an `Illegal quantity`. |

A position below 1 and a negative count are an `Illegal quantity`.
`PACK`, `UNPACK$`, `IP$`, and `MAC$` are keywords, so they are no names
of variables.

| Statement | What it does |
|---|---|
| `DATA 1, "A,B", TEXT` | Items that `READ` reads: numbers, strings in quotes, and strings without, without the blanks around them, with commas between them, up to the end of the line or a `:`. `LIST` shows them as they were typed. A `DATA` that runs does nothing. |
| `READ V, W$` | Reads the next items of the `DATA` of the program into `V` and `W$`, in the order of the lines. A string read into a number, also one in quotes such as `"7"`, is a `Syntax error`, and past the last item it is `Out of data`. |
| `RESTORE [N]` | Makes `READ` read from the first `DATA` again, or from that of line `N` on. `RUN` and `CLR` do so too. |

The characters of a string are one to a word, as on the screen. A
string in quotes stays in its line, and `LEFT$`, `MID$`, `RIGHT$`,
and `TRIM$` point into their string, but a new string, of `+`,
`CHR$`, `STR$`, `HEX$`, `UNPACK$`, `STRING$`, `UPPER$`, `LOWER$`, `TIME$`,
`URL$`, `HTTP$`, `INPUT`, `READ`, and `GET`, takes a block of the heap
below the frames: its characters and 2 words. An assignment that
replaces a string leaves its old block unused. When a new block does
not fit above the arrays, BASIC moves the blocks in use up over those
that are not, once, and the rest is `Out of memory`. So a program
never runs out of room for strings while its strings in use fit.
`CLR`, `RUN`, `NEW`, and `HIMEM` drop the strings, and an edit keeps
them, as it keeps the variables.

### HTTP

`HTTP$(H$, P$)` fetches the page at `http://H$P$` from a web server,
or, with `https://` before the server, at `https://H$P$`, and gives its text,
the body of the answer:

```
10 IF IP$ = "0.0.0.0" THEN DHCP
20 PRINT HTTP$("wttr.in", "/" + URL$("New York") + "?format=3")
```

- `H$` is the server: a name, such as `"wttr.in"`, or an IP address,
  with `:PORT` after it or not, 80 when not. A name needs a DNS server,
  as `NTP` does, which `DHCP` gets; `IP` sets none, and is enough for
  an IP address.
- With `https://` before the server, in capitals or not, as in
  `HTTP$("https://feeds.bbci.co.uk", "/news/rss.xml")`, the connection
  is encrypted with TLS, and the port is 443 when none follows. Port
  443 has TLS without `https://` too. TLS is on the MEGA65 alone, for
  one connection at a time, `HTTP$`'s or a channel's ([TCP](#tcp)).
  TLS checks that the server is the one named, by its certificates
  ([TCP](#tcp) has how), so the clock must be set.
- `P$` is the path, with its query, and goes as it is. It starts with
  a `/`, or it is an `Illegal quantity`. `URL$` encodes a part of it,
  such as a name with blanks.
- The request is `GET` with HTTP/1.0, with the headers `Host`,
  `User-Agent: NiceMon/` and the version, and `Connection: close`.
  `Host` has the server without `https://`.
- A redirect is followed, up to 5 of them, so a page that moved, or a
  server that answers `http://` with its `https://`, gives the page
  itself. One from `https://` to `http://` is not followed, nor one to
  another scheme, such as `ftp://`.
- The text is decoded from UTF-8 to the characters of the screen: ISO
  8859-1 as it is, the arrows ← to ↙ and the blocks ▀ to ▏ as the codes
  `0x90` to `0x99` and `0x80` to `0x8F` of their glyphs
  ([SYSTEM.md](../doc/SYSTEM.md#the-font)), and a `?` for anything
  else. A line end at the end of the text is dropped, and those inside
  it stay.
- The text has 255 characters at most, or it is `String too long`.
- `HTTP$` waits 20 seconds for the whole answer at most, and CTRL-C
  stops it. A name that needs a lookup, and the server's address, may
  take up to 12 seconds more, and TLS up to 10, which CTRL-C does not
  stop. So may those of each redirect.
- It needs 866 words of the heap while it runs, beside the 259 of its
  result.

A failure is an error, with `DS` and `DS$`
([Failures](#failures-of-the-files-and-the-network)), so a `TRAP`
takes it:

| `DS` | `DS$` | When |
|---:|---|---|
| 53 | `The server refused the connection` | Nothing listens on the port. |
| 55 | `No answer from the server` | No answer within 20 seconds. |
| 67 | `Not an HTTP server` | The answer is not HTTP. |
| 68 | `The answer of the server was cut short` | The server closed before the end of the headers, of `Content-Length`, or of the chunks. |
| 69 | `HTTP status 404, No such page` | A status other than 200, with the `Location` of a redirect that was not followed, or the first line of the text. 404 is `ER` 4, `File not found`, and the others are 113. |
| 70 to 80 | The failures of TLS | `https://` or port 443, as [TCP](#tcp)'s table shows. |

Many servers answer plain HTTP with a redirect to `https://`. On the
Nexys4DDR that is `DS` 70, `No TLS or SSH on this board`. A program that runs on an older core, whose character
ROM has no blocks and arrows, reads `PEEK(0xFFFE3000)`, which is 0
there, and draws them in the font RAM.

`URL$(A$)` encodes `A$` for a path: a letter, a digit, and `-._~` stay,
a character from 128 on becomes the two bytes of its UTF-8, each as
`%XX`, and any other character `%XX`, so a blank is `%20`, and `ü` is
`%C3%BC`.

### UDP

A program sends and takes UDP datagrams, small messages that need no
connection, such as the keys of a game of two boards, each frame:

```
10 UDP OPEN 6510
20 UDP SEND "192.168.1.66", 6510, CHR$(N) + CHR$(KEYS)
30 DO: M$ = UDP$: LOOP UNTIL M$ <> ""
40 PRINT ASC(M$); " from "; UDPIP$; " "; UDPPORT
```

| Statement or function | What it does |
|---|---|
| `UDP OPEN [P]` | Opens the endpoint on the local port `P`, or on a free one from 49152 without it. A second `UDP OPEN` opens it on the new port. |
| `UDP` | Shows the port, or 0 while the endpoint is closed. |
| `UDP SEND A$, P, D$` | Sends the characters of `D$`, a byte each, as one datagram to port `P` of `A$`: an IP address, such as `"192.168.1.66"`, or a name, which needs a DNS server. |
| `UDP$` | The next datagram that came, as a string, or `""` when none waits. It does not wait. A datagram of more than 255 bytes is cut to 255. |
| `UDPIP$`, `UDPPORT` | The source of the datagram that `UDP$` gave last, its IP address and its port, so a program answers it. Before the first, `0.0.0.0` and 0. |
| `UDP CLOSE` | Closes the endpoint. |

- There is one endpoint, the monitor's. `RUN`, `CLR`, `NEW`, `END`,
  the end of a program, CTRL-C, an error that no `TRAP` takes, and an
  edit of the program close it, as they close the files, and so does
  `SYS`, whose program's return closes it.
- `NTP`, and `LOAD`, `SAVE`, and `DIR` with a TFTP server, use the
  same endpoint, on a port of their own, and open it again on the
  program's port after. A datagram that comes for the program
  meanwhile is lost.
- The datagrams that came wait in the queue of the Ethernet port,
  which holds a few frames, so a program reads `UDP$` often, or loses
  some. `HTTP$` and the other statements of the network drop the one
  that `UDP$` would give next.
- `UDP SEND` takes one datagram from that queue for the next `UDP$`, and
  drops the others that wait when it already has one. So a program that
  wants them all reads `UDP$` until it is `""` before each `UDP SEND`:
  `DO: M$ = UDP$: IF M$ = "" THEN EXIT`, then the work on `M$`, and
  `LOOP`.

A failure is an error, with `DS` and `DS$`
([Failures](#failures-of-the-files-and-the-network)):

| `DS` | `DS$` | When |
|---:|---|---|
| 40 | `No IP address; IP or DHCP sets one` | `UDP OPEN` before `IP` or `DHCP`. |
| 41 | `Not a port: 1 to 65535` | `UDP OPEN` past 65535, or `UDP SEND` to port 0 or past 65535. |
| 42 | `UDP is not open; UDP OPEN opens it` | `UDP SEND` or `UDP$` while the endpoint is closed. |
| 44 | `No answer to ARP from the server, or from the gateway` | The host, or the gateway for an address of another network, did not answer. |

### TCP

A program talks to another computer over TCP, a connection that brings
every byte, in order, such as a chat with a PC or a server of its own.
A connection is on a channel, 1 to 4. This program waits for a peer on
port 6510, then sends back each line that comes, until the peer closes:

```
10 TCP LISTEN#1, 6510
20 DO: LOOP UNTIL TCPSTATE(1) = 2
30 PRINT "FROM "; TCPIP$(1)
40 DO: A$ = TCP$(1): TCP SEND#1, A$: LOOP UNTIL TCPSTATE(1) <> 2
50 TCP CLOSE#1
```

On a PC, `nc 192.168.1.66 6510` is such a peer.

| Statement or function | What it does |
|---|---|
| `TCP LISTEN#N, P [, R, S]` | Makes channel `N` wait for a peer on the local port `P`. The first peer that connects takes it. It does not wait. |
| `TCP LISTEN#N, P [, R, S], SSH` | The same, for a client of SSH ([SSH](#ssh)). |
| `TCP OPEN#N, H$, P [, R, S]` | Opens channel `N` to port `P` of `H$`: an IP address, such as `"192.168.1.66"`, or a name, which needs a DNS server. It does not wait for the peer's answer. |
| `TCP OPEN#N, H$, P [, R, S], TLS` | The same, encrypted with TLS, for a server of HTTPS on port 443 and others. It waits for the connection and TLS's handshake, up to 10 seconds. |
| `TCP OPEN#N, "USER@HOST", P [, R, S], SSH` | The same, encrypted with SSH, for a host of SSH, such as another board ([below](#calling-a-host)). It does not wait. |
| `TCP SEND#N, A$` | Sends the characters of `A$`, a byte each. It waits while they do not all fit, and after 10 seconds in which the peer takes none, it resets the connection. |
| `TCP SEND#N, A$, K` | Sends what fits now, and `K` is the number of bytes taken. It does not wait. |
| `TCP$(N [, M])` | Up to `M` bytes that came, 0 to 255, or 255 without `M`, as a string, or `""` when none wait. It does not wait. |
| `TCPSTATE(N)` | The state of the channel, below. |
| `TCPIP$(N)` | The IP address of the peer, or `0.0.0.0` while the channel is closed or listens. |
| `TCP CLOSE#N` | Sends what waits, then closes the connection. |
| `TCP CLOSE#N, 1` | Resets the connection, at once. |
| `TCP CLOSE` | Closes every channel. |

| `TCPSTATE` | The channel |
|---:|---|
| 0 | Is closed. |
| 1 | Connects. Bytes sent now go after the handshake. A channel that listens is in this state too while a peer connects, with SSH as without, and goes back to 5 if the peer does not answer. |
| 2 | Is open: it sends and receives. |
| 3 | Has a peer that closed: `TCP$` gives the bytes that are left. |
| 4 | Closes, after `TCP CLOSE`. |
| 5 | Listens. Bytes sent now go to the peer once it connects. |
| 6 | Has a client of SSH that connects, until its shell is open. |
| Negative | Failed: the number is that of the failure, negative, such as -54 when the peer reset the connection. `TCP CLOSE` closes the channel. |

- `R` and `S` are the sizes in bytes of the channel's two rings, for
  the bytes received and those to send, 64 to 65535 each, both or
  none. Without them, each is 512. The rings are in the program's
  memory, with the strings, so `FRE(0)` gives less while the channel
  is open.
- A channel that is closed is no error: `TCP SEND` sends nothing, and
  `TCP$` gives `""`. `TCP LISTEN` and `TCP OPEN` on a channel that is
  not closed, in state 4 too, are a `File open`.
- The network moves only while BASIC looks at it: while a channel is
  open, BASIC does so between statements, and while it waits for a
  key, as for `INPUT`.
- `RUN`, `CLR`, `NEW`, `END`, the end of a program, CTRL-C, an error
  that no `TRAP` takes, an edit of the program, and `SYS` reset every
  channel, as they close the files. `STOP` keeps them, for `CONT`.
- The monitor has 4 connections, which `HTTP$` uses too: with 4
  channels open, `HTTP$` fails, with `DS` 51.
- Port 4510 is the debug link's, and no channel listens on it.
- `TLS` is on the MEGA65 alone, for one connection at a time, a
  channel's or `HTTP$`'s, and for a client, so not after `TCP LISTEN`.
  Its channel's `TCP SEND`, `TCP$`, and `TCPSTATE` are as those of
  another, but the bytes are encrypted on the way, and `TCPSTATE` is 3
  once the server ended TLS. The program sends its own request, as
  this one does:

```
10 TCP OPEN#1, "feeds.bbci.co.uk", 443, TLS
20 N$ = CHR$(13) + CHR$(10)
30 TCP SEND#1, "GET /news/rss.xml HTTP/1.0" + N$ + "Host: feeds.bbci.co.uk" + N$ + N$
40 DO: PRINT TCP$(1);: LOOP UNTIL TCPSTATE(1) <> 2
50 TCP CLOSE#1
```

A failure is an error, with `DS` and `DS$`
([Failures](#failures-of-the-files-and-the-network)). A failure of the
connection later is no error: `TCPSTATE` gives it. But a failure of TLS
later, in `TCP SEND`, `TCP$`, or `TCPSTATE`, is an error, `DS` 72 to
75, and resets the channel.

| `DS` | When |
|---:|---|
| 40 | `TCP LISTEN` or `TCP OPEN` before `IP` or `DHCP`. |
| 41 | A port that is 0 or past 65535, or `TCP LISTEN` on port 4510. |
| 44 | `TCP OPEN` to a host, or a gateway, that does not answer ARP. |
| 46 | `TCP OPEN` to a name with no DNS server. |
| 51 | Every connection of the monitor in use. |
| 53 | Refused: the peer has no program on the port (`TCPSTATE` only). |
| 54 | Reset by the peer, or by `TCP SEND` after its wait (`TCPSTATE` only). |
| 55 | No answer from the peer: 15 seconds for `TCP OPEN`, 2 minutes for bytes sent (`TCPSTATE` only). |

TLS checks the server's certificates before the first byte goes: they
must lead to a root that the board trusts, each signed by the next, be
for the name of `H$`, be valid at the time of the clock, and the
server's be meant for a server. So the
clock must be set, by the real-time clock, `TIME`, or `NTP`. The ROM
trusts ten roots, which most servers of the Internet lead to: ISRG
Root X1 and X2, GlobalSign Root R46, GTS Root R4, Amazon Root CA 1,
DigiCert Global Root G2 and G3, USERTrust RSA and ECC, and SSL.com TLS
ECC Root CA 2022. A server with another root fails with `No trusted
root`. Its root, a file of DER for each, in the card's folder
`ROOTS`, inside `NICE`, is trusted too: `openssl x509 -in ROOT.pem
-outform DER -out ROOT.DER` makes one of a root in PEM, and
`nicemon.py sd mkdir ROOTS` and `nicemon.py sd put ROOT.DER
ROOTS/ROOT.DER` put it there. A certificate's key is RSA's, or ECDSA's
on the curve P-256 or P-384.

The failures of TLS, of `TCP OPEN` with `TLS` and of `HTTP$`:

| `DS` | `DS$` | When |
|---:|---|---|
| 70 | `No TLS or SSH on this board` | The Nexys4DDR, whose ROM has no TLS. |
| 71 | `TLS is in use` | Another channel, or `HTTP$`, has the connection of TLS. |
| 72 | `Clock not set` | The clock has no time, which the certificates' dates need. |
| 73 | `TLS protocol error` | The server broke TLS's rules, or has no cipher or group in common. |
| 74 | `TLS alert N` | The server sent alert `N`, such as 40 when it refused the handshake. |
| 75 | `Bad TLS record` | A record did not decrypt, as when it changed on the way. |
| 76 | `No trusted root` | The certificates lead to no root that the board trusts. |
| 77 | `Bad certificate signature` | A certificate's signature, or the server's of the handshake, does not fit. |
| 78 | `Wrong host name` | The certificate is for another name. |
| 79 | `Certificate out of date` | A certificate is not valid at the time of the clock, with 14 hours either way, as the clock keeps local time. |
| 80 | `Bad certificate` | A certificate that cannot be read, or with a critical extension that the client does not know, or whose key is neither RSA's nor ECDSA's on P-256 or P-384, or has more than 4096 bits; a server's certificate that is not for signatures or not for a server, by its `keyUsage` or `extendedKeyUsage`; or certificates of more than 15 KB in all. |

### SSH

SSH is TCP with every byte encrypted, so that nobody on the way reads or
changes it. With `SSH` after `TCP LISTEN`, a program serves the client
`ssh` of a PC, or PuTTY, which shows the program's bytes on its terminal
and sends the keys typed there. This is on the MEGA65 alone. With `SSH`
after `TCP OPEN`, a program is the client itself, on both boards
([below](#calling-a-host)).

The board needs a host key, by which a client knows it again. Make one on
a PC, and put it on the board's card, as `SSH/HOSTKEY` inside `NICE`:

```
ssh-keygen -t ed25519 -N "" -f HOSTKEY
tools/nicemon.py sd --eth 192.168.1.67 mkdir SSH
tools/nicemon.py sd --eth 192.168.1.67 put HOSTKEY SSH/HOSTKEY
```

Whoever has the file can pass for the board, so keep it to yourself. This
program greets a client by its name, and sends back the keys that it
types, up to a `Q`:

```
10 TCP LISTEN#1, 2222, SSH
20 DO: LOOP UNTIL TCPSTATE(1) = 2
30 TCP SEND#1, "Hello, " + TCPUSER$(1) + CHR$(13) + CHR$(10)
40 DO: A$ = TCP$(1): TCP SEND#1, A$: LOOP UNTIL RIGHT$(A$, 1) = "Q" OR TCPSTATE(1) <> 2
50 TCP CLOSE#1
```

On the PC, `ssh -p 2222 anna@192.168.1.67` is a client. At its first
connection it shows the board's fingerprint, which `PRINT SSHKEY$` shows
on the board.

| Function | What it is |
|---|---|
| `TCPUSER$(N)` | The user's name that the client of channel `N` logged in with, `anna` above, up to 64 characters, or `""` before the login. |
| `TCPCOLS(N)`, `TCPROWS(N)` | The columns and the rows of its terminal, or 0 while the client gave none. They change when its window does. |
| `SSHKEY$` | The fingerprint of the host key on the card, `SHA256:` and 43 characters, as `ssh-keygen -l -f HOSTKEY` prints it. |

The first two give `""` and 0 for a channel without SSH.

- `TCP SEND`, `TCP$`, `TCPSTATE`, `TCPIP$`, and `TCP CLOSE` work as on
  another channel. All 4 channels may have SSH.
- `TCPSTATE` is 1 for a moment as a client connects, then 6 until its
  shell is open, and then 2. Some peers never finish connecting, such as
  a scan of the ports, and the channel then goes from 1 back to 5. The client connects only as the program looks at the
  channel: each `TCPSTATE`, `TCP$`, or `TCP SEND` of the channel does a
  small part of the work, and returns. So a program with more channels
  goes round them, and none waits for another. A client that is not done
  after 30 seconds fails. On the R6, `ssh` has its shell about a quarter
  of a second after it connects, and each look at a channel takes at
  most 25 ms.
- Every client gets in, with any name and no password. The program asks
  for a password itself, if it wants one.
- `TCP CLOSE#N` sends what waits, and ends the client's `ssh` with the
  status 0. It does not wait: the channel is in state 4 until the client
  has closed too, and each `TCPSTATE` of the channel takes the close a
  step further, until it is 0. So a program with more channels goes on
  with the others, and listens again on this one once it is 0. A client
  that leaves the channel in state 4 for too long does not answer: reset
  it with `TCP CLOSE#N, 1`.
- A program may end right after its `TCP CLOSE`: `END`, the end of a
  program, and the end of a line typed at `READY.` go on with such a
  close themselves, for up to 3 seconds, and reset a client that has not
  closed by then. CTRL-C, an error, `RUN`, `CLR`, `NEW`, an edit of the
  program, and `SYS` reset it at once. So a program that goes on with
  `RUN "NAME"` after its `TCP CLOSE` waits for `TCPSTATE` 0 first.
- `TCP SEND` before the shell is open waits for it, but sends nothing
  while the channel listens.
- The client's terminal sends each key as it is typed, and shows only
  what the program sends: a new line is `CHR$(13) + CHR$(10)`, and Enter
  comes as `CHR$(13)`.
- A channel with SSH takes 2284 words more of the program's memory than
  another, or 2301 for one of `TCP OPEN`, and `SSHKEY$` needs 2284 for a
  moment.
- `SSH`, `TCPUSER$`, `TCPCOLS`, `TCPROWS`, `SSHKEY$`, and `TCPKEY$` are
  keywords, so they are no names of variables.

#### Calling a host

`TCP OPEN` with `SSH` calls a host, such as the program above on another
board. The text before the `@` is the user's name for the login, up to 64
characters:

```
10 IF HIMEM < 0x50000 THEN HIMEM = 0x4C400: LOAD "SSH.BIN"
20 TCP OPEN#1, "anna@192.168.1.67", 2222, SSH
30 DO: S = TCPSTATE(1): LOOP WHILE S = 1 OR S = 6
40 IF S <> 2 THEN PRINT "No connection": END
50 PRINT TCPKEY$(1)
60 DO: PRINT TCP$(1);: GET A$: TCP SEND#1, A$: LOOP UNTIL TCPSTATE(1) <> 2
```

- **`SSH.BIN`** is for the Nexys4DDR, whose ROM has no room for SSH. It
  comes with each release, as `SSH-` and the version. Copy it into `NICE`
  on the card as `SSH.BIN`, or load it from a TFTP server. It must be of
  the version of the core, so copy the new file when you update the core.
  Line 10 loads it below the end of the memory, and `HIMEM` keeps it
  there. The MEGA65 needs none, and passes over the line.
- **`TCPKEY$(N)`** is the fingerprint of the host's key, as the host's
  `SSHKEY$` shows it. It is `""` until the host has proved that the key is
  its own, so it is there in state 2, and `""` on a channel of
  `TCP LISTEN`. Compare it with the one that you know before you send a
  password: another key means another host.
- **The login** has no password. The program above and the bulletin
  boards of this system take that, and ask for a password themselves. The
  `sshd` of a PC refuses it, with `DS` 87.
- The host sees a terminal of 80 columns and 32 rows, and `TCPUSER$`,
  `TCPCOLS`, and `TCPROWS` give what the client sent.
- From the Nexys4DDR to the R6, the shell is open after about 0.55 seconds.

#### Failures of SSH

A client that breaks off is no error, as on another channel. But the
failures below are errors, `ER` 113, for `TRAP`. 70 comes from the
statement that opens the channel and from `SSHKEY$`, and 81 from
`TCP LISTEN` and `SSHKEY$`. The others come from the `TCPSTATE`, `TCP$`,
or `TCP SEND` that meets them, which then closes the channel, and does
not wait for the client: it can listen again once `TCPSTATE` is 0.

| `DS` | `DS$` | When |
|---:|---|---|
| 70 | `No TLS or SSH on this board` | On the Nexys4DDR, `TCP LISTEN` and `SSHKEY$` always, and `TCP OPEN` when `SSH.BIN` is not loaded, `HIMEM` is above `0x4C400`, or the file is damaged or of another version than the core. |
| 81 | `No SSH host key` | The card has no `SSH/HOSTKEY`, or it is no Ed25519 key, or has a passphrase. |
| 82 | `SSH protocol error` | The other side broke SSH's rules, or speaks no SSH. |
| 83 | `No SSH algorithm in common` | The other side does not know, or its settings leave out, `curve25519-sha256`, `ssh-ed25519`, or `chacha20-poly1305@openssh.com`. |
| 84 | `Bad SSH packet` | A packet did not decrypt, as when it changed on the way. |
| 85 | `SSH handshake too slow` | The shell was not open, or the other side was not done with new keys, within 30 seconds. |
| 86 | `Bad SSH host signature` | The host could not prove that its key is its own, or changed the key later. |
| 87 | `SSH login refused` | The host takes no login without a password, or gave no terminal or shell. |
| 88 | `No strict SSH key exchange` | The other side is too old, before OpenSSH 9.6 or PuTTY 0.80, whose connections an attacker on the way can tamper with, the Terrapin attack. |

## Data files

A program reads and writes files of its own on the card, text and
bytes, such as its settings, a table of high scores, or a list made on
a PC, and reads the names in a folder. A file is open as a channel, 1
or 2, a number that the statements after it name with `#`. The names
are BASIC 65's.

| Statement or function | What it does |
|---|---|
| `DOPEN#N, "NAME" [, W] [, S]` | Opens the file `NAME` of the card's current folder, or a path inside it as `LOAD` takes it, as channel `N`: to read, or with `W` to write, which makes the file, or empties it when it is there. No extension is added. With `S`, a number, the card in slot `S` is mounted first, as `DIR SLOT` mounts it. A channel that is open is `File open`, and a file that is not there is `File not found`, as for `LOAD`. |
| `APPEND#N, "NAME" [, S]` | Opens the file `NAME` as channel `N` to write at its end, so that what `PRINT#` writes comes after the bytes that the file has. A file that is not there is made, as `DOPEN#` with `W` makes it. `S` is a slot, as for `DOPEN#`. |
| `DCLOSE#N`, `DCLOSE` | Closes channel `N`, or every channel and the listing of `DIR$`. A file written is finished only then: its last bytes and its size go to the card. A channel that is not open stays closed. |
| `PRINT#N, X; "T"; ...` | Writes the items to the file of channel `N`, as `PRINT` writes them on the screen, and a LF after them, unless a `;` or a `,` ends them. `PRINT#N` alone writes a LF. A string's bytes go into the file as they are, control codes too. A `,`, `TAB(N)`, and `SPC(N)` write blanks, as on a screen of 80 columns: the channel counts its column from 0 after each LF or CR, and from 0 again after 80. |
| `INPUT#N, V, W$, ...` | Sets the variables to the items of the next line of the file of channel `N`, with commas between them, as `INPUT` takes a line typed: a number for a number's variable, and any text, or one in quotes, for a string's. Too few items on a line take the next line, empty lines are passed over, and the items left on the last line are dropped. An item that is no number where one goes is `File data`, and the end of the file `Input past end`. |
| `LINE INPUT#N, A$` | Sets `A$` to the next line of the file of channel `N`: its characters up to a CR, a LF, or a CR LF, without them. A line of more than 255 characters comes as 255, and the rest as the next line. At the end of the file it is `Input past end`. |
| `GET#N, A$` | Sets `A$` to the next byte of the file of channel `N`, as a string of one character, `CHR$(0)` too. At the end of the file `A$` is `""`. |
| `GET#N, A%(I), C%` | Reads up to `C%` bytes of the file of channel `N` into the array `A%`, one byte, 0 to 255, in each element from `A%(I)` on, and sets `C%` to the number read: fewer at the end of the file, and 0 there. It is much faster than a `BGET` for each byte. `A%` is an array with `%`, and one of two dimensions is filled row by row. `C%` is a variable of a number, no element. When the array has fewer than `C%` elements from `A%(I)` on, it is a `Bad subscript`, a negative `C%` is an `Illegal quantity`, and nothing is read. |
| `BPUT#N, X [, K]` | Writes `X` as `K` bytes to the file of channel `N`, 1 to 4, and 1 without `K`, the lowest first, as `BGET` reads them: `BPUT#1, 65` writes `A`, and `BPUT#1, -1, 2` the bytes FF FF. Another `K` is an `Illegal quantity`. |
| `SEEK#N, P` | Sets where the next read of channel N starts: at its byte `P`, the first being 0, so that `BGET` and `LINE INPUT#` read from there. A `P` past the file's end is its end, where `EOF` is -1. It reads nothing from the card, so a jump in a long file is quick. `P` is at most 2147483647, so `SEEK#` reaches the first 2 GiB of a file. A channel open to write is `Not input file`, and a negative `P` or one above that an `Illegal quantity`. |
| `BGET(N [, K])` | Reads `K` bytes of channel `N`, 1 to 4, and 1 without `K`, as a number, the first byte the lowest: `BGET(1)` is 0 to 255, and `BGET(1, 2)` is 0 to 65535. For `K` 4 the number is signed, as `PEEK` gives a word, so the bytes FF FF FF FF are -1. Past the end of the file it is `Input past end`. |
| `EOF(N)` | -1 at the end of the file of channel `N`, and 0 before it. |
| `DIR$("PATH" [, "PAT"] [, S])`, `DIR$` | The name of the first file or folder in the folder `PATH`, a path as `DIR` takes it, or the current folder for `""`. Then `DIR$` alone gives the next name, and `""` after the last. The names come in the order of the folder, not sorted as `DIR` lists them. A folder's name has a `/` after it, and `.` and `..` are left out. A new `DIR$("PATH")` ends the listing before it. With a pattern `PAT`, only the names that match it come: a `*` matches any characters, none too, a `?` any one, and a letter the same letter in either case, so `"*.txt"` matches `NOTES.TXT`. A pattern has 13 characters at most. `S` is a slot, as for `DOPEN#`. |
| `LOF(N)` | The size in bytes of the file of channel `N`. For a channel open to write, it is the bytes written so far, those that the file had before `APPEND#` too. |
| `LOF(0)` | The size in bytes of the file whose name `DIR$` gave last, and 0 for a folder. |

A channel other than 1 or 2 is an `Illegal quantity`, and one that is
not open is `File not open`. A read of a channel open to write is `Not
input file`, and a write of one open to read is `Not output file`. A
write that does not fit on the card is `File error 30, the card or the
folder is full`. A failure of a channel's file, such as this one,
closes the channel. A slot that no board has is `File error 27, no
such slot`.

The monitor has two handles of files, which the whole system shares.
A channel takes one while it is open, and `DIR$` one from its first
name to its `""`, as does `SAMPLE` of a WAV file while it plays
([Samples](#samples)). With both taken, `LOAD`, `SAVE`, `BSAVE`, `TYPE`,
`DIS "NAME"`, `DIR`, `RUN` of a file, another `DOPEN#`, and `DIR$` are
`File error 23, too many open files`. So a program that copies a file has no listing of
`DIR$` while it does.

`RUN`, `CLR`, `NEW`, `LOAD` of a program, an edit of the program,
`END`, the end of the program, CTRL-C, and an error that no `TRAP`
takes close the channels and the listing of `DIR$`, and finish each
file written, so a program that stops leaves no file broken. `STOP`
keeps them, so that `CONT` goes on. After CTRL-C, `CONT` goes on with
the channels closed, and the next statement of a channel is `File not
open`. A `SLOT` and `DIR SLOT` close them too, as the mount of a card
closes its files, and so does the slot of `DOPEN#`, `APPEND#`, and
`DIR$`, the other channel too. In lines typed, a channel stays open from line to
line, up to one of these.

The lines of a playlist, without its remarks:

```
10 DOPEN#1, "MUSIC/JAZZ.M3U"
20 DO UNTIL EOF(1)
30   LINE INPUT#1, L$
40   IF LEFT$(L$, 1) <> "#" THEN PRINT L$
50 LOOP
60 DCLOSE#1
```

The files of a folder, and their sizes:

```
10 F$ = DIR$("MUSIC")
20 DO WHILE F$ <> ""
30   PRINT F$, LOF(0)
40   F$ = DIR$
50 LOOP
```

A table of high scores, written and read back:

```
10 DOPEN#1, "SCORES.TXT", W
20 FOR I = 1 TO 3: PRINT#1, "PLAYER"; I; ","; 100 * I: NEXT
30 DCLOSE#1
40 DOPEN#1, "SCORES.TXT"
50 DO UNTIL EOF(1)
60   LINE INPUT#1, L$: P = INSTR(L$, ",")
70   PRINT LEFT$(L$, P - 1), VAL(MID$(L$, P + 1))
80 LOOP
90 DCLOSE#1
```

A log that grows by a line each run, with the time:

```
10 APPEND#1, "LOG.TXT"
20 PRINT#1, TIME$, "STARTED"
30 DCLOSE#1
```

The numbers of a line of a file, `3, 4.5, 6`, read with `INPUT#`:

```
10 DOPEN#1, "NUMBERS.TXT"
20 INPUT#1, A, B, C
30 PRINT A + B + C
40 DCLOSE#1
```

The sample rate of a WAV file, the 4 bytes from its byte 24, and the
seconds that its data last, for 16-bit stereo:

```
10 DOPEN#1, "SOUND.WAV"
20 SEEK#1, 24: R = BGET(1, 4)
30 PRINT R; " Hz,"; (LOF(1) - 44) / (4 * R); " s"
40 DCLOSE#1
```

The sum of all the bytes of a file, read 1000 at a time:

```
10 DIM B%(999): S = 0
20 DOPEN#1, "SOUND.WAV"
30 DO: N% = 1000: GET#1, B%(0), N%
40   FOR I% = 0 TO N% - 1: S = S + B%(I%): NEXT
50 LOOP UNTIL N% = 0
60 DCLOSE#1: PRINT S
```

`DOPEN`, `APPEND`, `DCLOSE`, `LINE`, `SEEK`, `BPUT`, `BGET`, `EOF`,
`LOF`, and `DIR$` are keywords, so they are no names of variables, and
neither is `CD`.

## The screen and the time

These statements change the colors and the cursor, and wait. Their
names are those of BASIC 65, the MEGA65's own BASIC.

| Statement | What it does |
|---|---|
| `FOREGROUND N` | Sets the color of the characters that are printed from now on, `N` one of the 16 colors below. |
| `FOREGROUND R, G, B` | The same, with the color given as its red, green, and blue, each 0 to 15, so that any of 4096 colors is possible: `FOREGROUND 15, 6, 0` is orange. |
| `BACKGROUND N`, `BACKGROUND R, G, B` | Sets the background of the characters that are printed from now on, as `FOREGROUND` does. |
| `CURSOR ON`, `CURSOR OFF` | Shows the cursor, or hides it. |
| `CURSOR C, R [, S]` | Moves the cursor to column `C` and row `R`, both from 0, so that the next `PRINT` prints there. `CURSOR ON, C, R` and `CURSOR OFF, C, R` show or hide it too. A column past 79 is 79, and a row past 31 is 31. `S` is the cursor's style: 0 solid, 1 blinking, and 2 and 3 the same, but small. |
| `RCURSOR C, R` | Sets the variables `C` and `R` to the cursor's column and row. |
| `CHAR C, R, A$ [, F [, B]]` | Writes `A$` at column `C` and row `R`, in the foreground color `F` and the background `B`, each 0 to 15, by default those of `FOREGROUND` and `BACKGROUND`. The cursor stays where it is, and the screen does not scroll. Only the characters that land in columns 0 to 79 of a row 0 to 31 are written, so `C` and `R` may be off the screen. A control character, such as `CHR$(13)`, is written as its picture. |
| `SCRCHR(C, R)` | The code of the character at column `C` and row `R`. |
| `SCRCOL(C, R)` | Its colors: the background's red, green, and blue times 4096, plus the foreground's, so that `HEX$` shows `0000FFF0` for yellow on blue. |
| `SCROLL C1, R1, C2, R2` | Moves the characters of a rectangle of the screen up by one row, with their colors, and fills its last row with blanks in the colors of `FOREGROUND` and `BACKGROUND`. `C1, R1` is its top left corner and `C2, R2` its bottom right, both in it. The cursor stays where it is. |
| `WINDOW C1, R1, C2, R2` | Keeps the output of `PRINT` inside a rectangle of the screen, a window, with `C1, R1` its top left corner and `C2, R2` its bottom right, both in it. `PRINT` starts at the top left corner, as the text after this table has it. `WINDOW` alone gives the whole screen to `PRINT` again. |
| `SLEEP S` | Waits `S` seconds, such as `SLEEP 0.5`. CTRL-C stops it, and `CONT` goes on after it. `ON FRAME`'s handler runs while it waits (Once a frame below). |

A color's number, or the number past 15 of a part, or a negative
column or row of `CURSOR`, is an `Illegal quantity`, and so is a
column or row off the screen of `SCRCHR`, `SCRCOL`, `SCROLL`, and
`WINDOW`, or a second corner of `SCROLL` or `WINDOW` that is left of
the first or above it. The colors stay after a
program ends, and `CLS` clears the screen in them. `READY.` shows the
cursor again, blinking, as a program may have hidden it.

The cold start sets `FOREGROUND 15, 15, 12`, a white with a little less
blue, which is easier on the eyes at night than color 1, on black.

The 16 colors are those of BASIC 65, with their red, green, and blue:

| N | Color | R, G, B | N | Color | R, G, B |
|---:|---|---|---:|---|---|
| 0 | black | 0, 0, 0 | 8 | orange | 15, 6, 0 |
| 1 | white | 15, 15, 15 | 9 | brown | 10, 4, 0 |
| 2 | red | 15, 0, 0 | 10 | light red | 15, 7, 7 |
| 3 | cyan | 0, 15, 15 | 11 | dark gray | 5, 5, 5 |
| 4 | purple | 15, 0, 15 | 12 | gray | 8, 8, 8 |
| 5 | green | 0, 15, 0 | 13 | light green | 9, 15, 9 |
| 6 | blue | 0, 0, 15 | 14 | light blue | 9, 9, 15 |
| 7 | yellow | 15, 15, 0 | 15 | light gray | 11, 11, 11 |

`TI` is the time since the board started, in microseconds, a number
in an expression with no parentheses, as `PI` is. It is real time on
the board and in `niceemu`, and it cannot be set. So a program times
itself with it:

```
10 T = TI
20 FOR I = 1 TO 1000: NEXT
30 PRINT (TI - T) / 1000; " ms"
```

`CHAR` suits a game that draws a score or the blocks of a court at
fixed places, with no `CURSOR OFF` and no `;` at the end of a `PRINT`:

```
10 CLS: FOR X = 0 TO 79: CHAR X, 0, CHR$(0x88), 6: CHAR X, 27, CHR$(0x88), 6: NEXT
20 FOR S = 0 TO 99: CHAR 35, 1, "SCORE " + STR$(S), 7: SLEEP 0.05: NEXT
```

With `SCROLL`, a part of the screen is a panel of its own, here of 20
columns and 10 rows, whose new lines come in at the bottom:

```
10 CLS: FOR N = 1 TO 30
20 SCROLL 50, 5, 69, 14: CHAR 50, 14, "LINE " + STR$(N): SLEEP 0.1
30 NEXT
```

In a window, `PRINT` works as on the whole screen, but inside it:

- A line goes on at the window's left edge past its right edge, in the
  middle of a word, as on the screen. `RINSTR` finds the blank to break
  a text at.
- At its last row, only the window scrolls, and the rows that leave it
  are lost, as no history keeps them.
- The commas, `TAB`, and `SPC` count the columns from the window's left
  edge.
- `CLS` clears the window alone.
- The window has a cursor of its own, so `CURSOR` and `INPUT` do not
  move it. `INPUT`, `CURSOR`, `RCURSOR`, `CHAR`, `SCRCHR`, and `SCRCOL`
  keep the whole screen, so a program asks below its window, and draws
  beside it.
- The window ends when the program ends or stops, so `CONT` goes on
  without it, and at `RUN`, `CLR`, `NEW`, and `GRAPHIC`. A window typed
  in direct mode ends at `READY.`.

Here the game's messages go into a window of 30 columns and 6 rows on
the right, while the move is asked below the board:

```
10 CLS: WINDOW 50, 2, 79, 7
20 FOR N = 1 TO 20: PRINT "MOVE"; N; " IS E2E4, A LONG MESSAGE": NEXT
30 CURSOR 0, 20: INPUT "YOUR MOVE"; M$: PRINT "YOU PLAY "; M$
```

`TI`, `OFF`, `CHAR`, `SCRCHR`, `SCRCOL`, `SCROLL`, and `WINDOW` are
keywords, so they are no names of variables.
`TIME$` is the time of day (Strings above).

### The keys held down

`KEY(N)` is -1 while the key `N` is held down, and else 0. So a game
moves while a key is held, and sees two keys held at once, which `GET`
cannot tell. A key's number is its USB HID ID, the number that a USB
keyboard sends for it, the same on every board and layout. `N` is 0 to
255, or it is an `Illegal quantity`. `GET` and the break key work as
before.

```
10 X = 40
20 IF KEY(0x50) AND X > 0 THEN X = X - 1
30 IF KEY(0x4F) AND X < 79 THEN X = X + 1
40 CURSOR X, 15: PRINT "*";: SLEEP 0.02: CURSOR X, 15: PRINT " ";
50 IF KEY(0x29) = 0 THEN 20
```

This moves a star with the keys left and right, until ESC. The IDs of
common keys:

| Key | ID | Key | ID |
|---|---|---|---|
| `A` to `Z` | 0x04 to 0x1D | Right, Left | 0x4F, 0x50 |
| `1` to `9`, `0` | 0x1E to 0x26, 0x27 | Down, Up | 0x51, 0x52 |
| RETURN | 0x28 | F1, F3, F5, F7 | 0x3A, 0x3C, 0x3E, 0x40 |
| ESC | 0x29 | CTRL | 0xE0 |
| INST/DEL, Backspace | 0x2A | left SHIFT | 0xE1 |
| TAB | 0x2B | ALT | 0xE2 |
| SPACE | 0x2C | right SHIFT | 0xE5 |

The MEGA65's other keys are in
[SYSTEM.md](../doc/SYSTEM.md#the-keys-held-down). In `niceemu`, the
keys of its window are held, and without the window none is. `KEY` is
a keyword, so it is no name of a variable.

### The joysticks

`JOY(N)` shows the switches of joystick `N` that are closed, 1 or 2, as
the sum of their bits, and 0 with none. Any other `N` is an `Illegal
quantity`. On the MEGA65, joystick 1 is port A and joystick 2 port B.
The Nexys4DDR has no joystick ports, so both are 0 there.

| Bit | Switch |
|---|---|
| 1 | Up |
| 2 | Down |
| 4 | Left |
| 8 | Right |
| 16 | Fire |

`AND` picks out a switch, so a stick held to a corner gives two
directions:

```
10 X = 40: Y = 15
20 J = JOY(2)
30 IF J AND 4 AND X > 0 THEN X = X - 1
40 IF J AND 8 AND X < 79 THEN X = X + 1
50 IF J AND 1 AND Y > 0 THEN Y = Y - 1
60 IF J AND 2 AND Y < 30 THEN Y = Y + 1
70 CURSOR X, Y: PRINT "*";: SLEEP 0.02: CURSOR X, Y: PRINT " ";
80 IF (J AND 16) = 0 THEN 20
```

This moves a star with joystick 2, until its fire button. In `niceemu`,
the game controllers of its window are the joysticks. `JOY` is a keyword,
so it is no name of a variable.

### Characters of your own

The screen draws its characters from one of two fonts of 256: the
character ROM, whose characters never change, and the font RAM, whose
characters a program draws, such as the pieces of a game. Every board
has both.

| Statement | What it does |
|---|---|
| `FONT ON` | Shows the font RAM. |
| `FONT OFF` | Shows the character ROM. |
| `FONT CLR` | Copies the ROM's characters to the font RAM, all 256. It does not change which font is shown. |
| `CHARDEF C, R, N [, N ...]` | Sets row `R`, 0 to 31 from the top, of character `C`, 0 to 255, in the font RAM. The bits of `N`, 0 to `0xFFFF`, are its 16 pixels, the leftmost in bit 15: 1 is the foreground color and 0 the background. Each further `N` sets the next row. |

The font RAM is empty at power-up, and `FONT ON` alone then shows a
blank screen, so a program starts with `FONT CLR`, and then changes the
characters it wants. This draws a triangle and a box, and shows them:

```
10 FONT CLR
20 FOR R = 0 TO 31: CHARDEF 0xC0, R, 0xFFFF >> (R DIV 2): NEXT R
30 CHARDEF 0xC1, 0, 0xFFFF, 0x8001, 0x8001, 0xFFFF
40 FONT ON: PRINT CHR$(0xC0); CHR$(0xC1): SLEEP 5
```

Line 30 sets the top 4 rows of the character, and the others keep those
of the ROM's `Á`. The codes from `0xC0` on are letters such as `À`, which
few programs print.

A number past its limits, and a row past 31, is an `Illegal quantity`,
and then `CHARDEF` sets no row at all. A set bit 31, as `NOT X` gives,
is past the limits too: `NOT X AND 0xFFFF` is not. A character that is
on the screen changes with its `CHARDEF`.

When a program ends, stops, or has an error, BASIC shows the character
ROM, so that its message can be read. So a program needs no `FONT OFF`
at its end, and what it printed with its own characters shows as the
ROM's from then on. The font RAM keeps its characters: `CONT` and `STEP`
show the font of the stop again, and `FONT ON` typed at `READY.` shows
the font RAM, until an error or the end of the next program.

`COMPILE` takes neither statement, so a compiled procedure writes the
font RAM with `POKE` ([SYSTEM.md](../doc/SYSTEM.md#the-font)). `FONT` and
`CHARDEF` are keywords.

### Pictures

Besides the text, the MEGA65 shows three kinds of picture: the chunky
mode, 160 by 128 pixels in any of 4096 colors; the bitmap mode, 320 by
256 pixels in the 256 colors of a palette, a table of colors that a
program sets; and the high-resolution mode, 640 by 512 pixels in the
first 16 colors of that palette. The Nexys4DDR has none of them: there
`GRAPHIC 1` to `GRAPHIC 3`, and `PALETTE`, are the error 120, `No
graphics`.

| Statement | What it does |
|---|---|
| `GRAPHIC N [, CLR]` | Shows the text for `N` 0, the chunky mode for 1, the bitmap mode for 2, and the high-resolution mode for 3. With `CLR`, the picture becomes black, and in the modes 2 and 3 colors 0 to 15 of the palette become the 16 colors of `FOREGROUND N`, so that `DOT X, Y, 2` is red with no `PALETTE`. `GRAPHIC 0` clears the text when it leaves a picture, and with `CLR` always. |
| `DOT X, Y, C` | Sets the pixel in column `X` and row `Y`, both from 0 at the top left, to the color `C`. In the chunky mode, `C` is a number `0xRGB`, with red, green, and blue each 0 to 15, so that `0xF80` is orange; it is not one of the 16 colors of `FOREGROUND N`. In the bitmap mode, `C` is a color of the palette, 0 to 255, and in the high-resolution mode 0 to 15. A pixel off the picture is not set, so a shape may lie partly off it. |
| `RDOT(X, Y)` | The color of the pixel in column `X` and row `Y`, as `DOT` takes it. |
| `PALETTE I, R, G, B` | Sets color `I`, 0 to 255, of the palette, with red, green, and blue each 0 to 255. The high-resolution mode shows colors 0 to 15. It works while the text shows, so a program sets its colors before it shows the picture. The palette is black at power-up. |

A mode or a color past its limits, and a pixel of `RDOT` off the
picture, are an `Illegal quantity`. `DOT` and `RDOT` while the text
shows are the error 120, `No graphics`.

A picture and the text share the screen's memory: the text is the top
16 rows of the chunky mode's pixels, and the top 32 of the other two
modes'. So `PRINT` while a picture shows writes into the top of the
picture, and so do `TRACE` and `INPUT`. When a program ends, stops, or
has an error, BASIC shows the text and clears it before it prints its
message, so that the message can be read. `CONT` and `STEP` show the
picture again, with the message in its top rows. A line typed without
a number shows its picture only until `READY.`. `GRAPHIC` leaves the
sprites as they are, and the attributes of the text, bit 9 of the mode
word, which a program turns on with a `POKE`
([SYSTEM.md](../doc/SYSTEM.md#underline-and-blink)).

A picture of the high-resolution mode takes the memory of the rows that
have left the screen too, so after `GRAPHIC 3` there are none to scroll
back to. While the picture shows, the rows that scroll off the text are
not kept. When the text shows again, they are kept again, in that
memory. So after a stop, the rows that leave the screen before `CONT`
show in the picture, in its rows 256 to 409.

This draws a red line in the bitmap mode, and shows the text again
when a key is pressed. A board without the mode goes to line 100:

```
10 TRAP 100: GRAPHIC 2, CLR: TRAP
20 FOR I = 0 TO 255: DOT I, I, 2: NEXT
30 GETKEY K$: GRAPHIC 0: END
100 PRINT "NO BITMAP MODE"
```

The words of the pictures are in
[SYSTEM.md](../doc/SYSTEM.md#the-chunky-mode), for `POKE`. `GRAPHIC`,
`DOT`, `RDOT`, and `PALETTE` are keywords.

### Sprites

A sprite is a small picture of 32 by 32 pixels that moves over the
screen, in front of the text, without changing it. There are 128
sprites, 0 to 127, and 128 bitmaps, the pictures they show, also 0 to
127. A pixel has one of 15 colors of the sprite's own palette, or is
clear. A sprite of 255 colors has those of `PALETTE` instead, and takes
two bitmaps. Only the MEGA65 has them: on the Nexys4DDR each of these
statements is the error 119, `No sprites`.

| Statement | What it does |
|---|---|
| `SPRITE N, ON [, B]` | Shows sprite `N` with bitmap `B`, by default bitmap `N`. |
| `SPRITE N, ON, B, P, EX, EY, MX, MY, C` | Shows it behind the text, larger, mirrored, or in 255 colors, as the table below says. The last of them can be left out, and are then 0. |
| `SPRITE N, OFF` | Hides sprite `N`. |
| `SPRITE OFF` | Hides all the sprites. |
| `MOVSPR N, X, Y` | Puts sprite `N`'s top left corner at `X`, `Y`, on a grid of 640 by 512 over the screen, two of its pixels to one of a sprite. `X` and `Y` are -32768 to 32767, so a sprite can be partly or wholly off the screen. |
| `SPRCOLOR N, I, R, G, B` | Sets color `I`, 1 to 15, of sprite `N`'s palette, with red, green, and blue each 0 to 255. |
| `SPRDEF B, R, A$` | Sets row `R`, 0 to 31 from the top, of bitmap `B`, from `A$`: 32 characters, one a pixel from the left, each a hex digit `0` to `F`, the pixel's color, or `.`, which is `0`, clear. |
| `SPRDEF B, R, A$` | With 64 characters, two a pixel, sets row `R` of a picture of 255 colors: each pair is a color of `PALETTE`, `01` to `FF`, or `00` or `..`, clear. |
| `SPRCHAR B, C, R, A$ [, I]` | Writes the characters of `A$` into bitmap `B` as text, from column `C`, 0 to 3, of row `R`, 0 or 1, in color `I`, 1 to 15, by default 1 ([Text in a sprite](#text-in-a-sprite)). |

A number past its limits, or a string of `SPRDEF` that is not 32 or 64
such characters, is an `Illegal quantity`, and the row stays as it was. A
sprite with a lower number is in front of one with a higher number.

Each of the last six numbers of `SPRITE` is 0 for no, and any other
number, such as 1, for yes:

| Number | What it does |
|---|---|
| `P` | Puts the sprite behind the characters of the text, so that it shows only in their background. In the chunky mode of `GRAPHIC` it shows only where the pixels are color 0, and in the bitmap mode and the high-resolution mode where they are color number 0. |
| `EX`, `EY` | Makes the sprite twice as wide, and twice as high. Its top left corner stays at `X`, `Y`. |
| `MX`, `MY` | Mirrors the sprite, left to right, and top to bottom, so that one bitmap serves a figure that walks both ways. |
| `C` | Gives the sprite 255 colors, those of `PALETTE`, in every mode of `GRAPHIC`. Its picture is two bitmaps, `B` and `B + 1` for an even `B`, or `B - 1` and `B` for an odd one, and `SPRDEF` sets its rows with 64 characters. |

`SPRITE 0, ON, 5, 0, 1, 1` shows bitmap 5 at twice its size. Each
`SPRITE N, ON` sets all of them again, so `SPRITE 0, ON, 5` ends them.
`SPRITE 0, ON, 4, 0, 0, 0, 0, 0, 1` shows bitmaps 4 and 5 as one picture
of 255 colors. The palette is black at power-up, so a program sets its
colors with `PALETTE` first.

This draws a ball, and moves it across the screen:

```
10 FOR R = 0 TO 7: READ A$: SPRDEF 0, R + 12, A$: NEXT
20 DATA "............1111111.............", "..........11111111111..........."
30 DATA ".........1111111111111..........", ".........1111111111111.........."
40 DATA ".........1111111111111..........", ".........1111111111111.........."
50 DATA "..........11111111111...........", "............1111111............."
60 SPRCOLOR 0, 1, 255, 128, 0: SPRITE 0, ON
70 FOR X = -32 TO 640 STEP 2: MOVSPR 0, X, 240: SLEEP 0.01: NEXT
80 SPRITE OFF
```

The sprites stay on the screen after a program ends, stops, or has an
error, so that it can be looked at, until `SPRITE OFF`. A program that
`SYS` runs, and its return to BASIC, hide them. The words of the
sprites are in [SYSTEM.md](../doc/SYSTEM.md#the-sprites), for `POKE`.
`SPRITE`, `MOVSPR`, `SPRCOLOR`, `SPRDEF`, and `SPRCHAR` are keywords.

#### Text in a sprite

`SPRCHAR` writes text into a bitmap, in the size of the text on the
screen. A pixel of a sprite is two of the screen's each way, so a
character takes 8 by 16 pixels of a bitmap, and a bitmap holds 2 rows
of 4 characters:

- `C` is the column of the first character, 0 to 3, and `R` its row, 0
  or 1. The characters go on to the right, and those past column 3 are
  dropped, as `CHAR` drops those past the screen's edge.
- A pixel of a character gets color `I` of the sprite's palette, and
  the pixels around it become clear. So all 8 by 16 pixels of each
  character are written, and a blank erases what was there.
- The characters look as those on the screen do: they come from the
  font that the screen shows
  ([SYSTEM.md](../doc/SYSTEM.md#the-font)), every other row and every
  other pixel of each.
- It is for a sprite of 15 colors. A sprite of 255 colors reads its
  bitmaps as 8 bits a pixel, so the text does not show there.

This writes two words into bitmap 0, the second in red, and lets them
fall to the middle of the screen:

```
10 SPRCHAR 0, 0, 0, "GAME": SPRCHAR 0, 0, 1, "OVER", 2
20 SPRCOLOR 0, 1, 255, 255, 255: SPRCOLOR 0, 2, 255, 0, 0: SPRITE 0, ON
30 FOR Y = -32 TO 240: MOVSPR 0, 288, Y: SLEEP 0.01: NEXT
```

A text that moves by the pixel, such as the news of
[weather.bas](../examples_basic/README.md), is a row of sprites, each
with 4 characters of it.

### Once a frame

The screen shows about 60 frames a second. A game moves its sprites
once a frame, so that they move smoothly, while the rest of the
program does work that may take longer than a frame.

| Statement | What it does |
|---|---|
| `ON FRAME GOSUB N` | Makes line `N` the handler. Before each statement of the program, BASIC checks whether a new frame has begun since it last called the handler. If one has, it calls line `N`, as `GOSUB N` would, before that statement. The handler ends with `RETURN`. |
| `ON FRAME OFF` | No handler. |
| `FRAME` | The number of frames that the screen has shown since the board started, a number in an expression with no parentheses, as `TI` is. |
| `FRAMELINE` | In the handler, the number of the line that ran just before it, or that waits in `SLEEP`. Outside the handler it is -1. It takes no parentheses either. |

The handler is not called again while it runs. When it takes longer
than a frame, it is called once more after its `RETURN`, once the
statement it came before has run, and the frames in between are
missed: `FRAME` tells how many. While `SLEEP` waits, the handler is
called too, and the wait goes on after its `RETURN`. While `INPUT`,
`GET`, or `PLAY` waits, it is not.

An error in the handler goes to `TRAP`, as any other error does, with
`EL` the handler's line. `ON FRAME OFF`, `END`, `RUN`, `CLR`, `NEW`,
an edit of the program, and an error that no `TRAP` takes, turn the
handler off. `STOP` and the break key keep it, and `CONT` goes on with
it. A line typed without a number has no handler, and `ON FRAME GOSUB`
in it does nothing.

This moves the ball of the sprites above in its handler, at 60 steps a
second, while line 80 counts:

```
10 FOR R = 0 TO 7: READ A$: SPRDEF 0, R + 12, A$: NEXT
20 DATA "............1111111.............", "..........11111111111..........."
30 DATA ".........1111111111111..........", ".........1111111111111.........."
40 DATA ".........1111111111111..........", ".........1111111111111.........."
50 DATA "..........11111111111...........", "............1111111............."
60 SPRCOLOR 0, 1, 255, 128, 0: SPRITE 0, ON
70 X = -32: ON FRAME GOSUB 100
80 FOR I = 1 TO 100000: NEXT: ON FRAME OFF: SPRITE OFF: END
100 X = X + 4: IF X > 640 THEN X = -32
110 MOVSPR 0, X, 240: RETURN
```

Without a handler, a program waits for the next frame with
`F = FRAME: DO WHILE FRAME = F: LOOP`. `FRAME` and `FRAMELINE` are
keywords, so they are no names of variables. The check before each statement makes a
program about 1.5 percent slower, and with a handler some 7 percent.

`FRAMELINE` finds the lines that take the most time. The handler counts
the line that it finds, 60 times a second, and a line that takes a
tenth of the time gets about a tenth of the counts. This program counts
in `HITS`, an element for each line number divided by 10:

```
10 DIM HITS(99): ON FRAME GOSUB 900
20 FOR I = 1 TO 2000
30 A = SIN(I) * COS(I) + SQR(I)
40 B = I
50 NEXT: ON FRAME OFF
60 FOR I = 0 TO 99: IF HITS(I) THEN PRINT 10 * I, HITS(I)
70 NEXT: END
900 HITS(FRAMELINE DIV 10) += 1: FOR J = 1 TO RND(1) * 8: NEXT: RETURN
```

It prints counts such as these, for each line that got any:

```
30      49
40      14
50      14
```

Line 30 takes about two thirds of the time, and lines 40 and 50 a sixth
each. The loop of `J` in the handler waits a random time. Without it, a
loop whose every pass takes the same time can meet each frame at the
same point, and nearly all the counts go to one line, which need not be
the slow one. The wait uses up numbers of `RND`, so a program that needs
the same numbers of `RND` in each run gets other ones.

The counts are samples, so let the program run for some seconds, and do
not trust small differences. The time of a function of `DEF FN` on one
line, and of a compiled function or procedure, counts for the line that calls it. The
wait of `INPUT`, `GET`, and `PLAY`, in which the handler does not run,
counts once at most.

## Sound

The board has an FM synthesizer with the registers of Yamaha's
YM2151, the sound chip of many arcade games: 8 channels, numbered 0
to 7, which each play one note at a time. These statements play it.
They do not wait for a note to end: the program goes on at once, and
BASIC ends the note at its time.

| Statement | What it does |
|---|---|
| `SOUND C, F, D [, I]` | Plays `F` Hz on channel `C` for `D` seconds, such as `SOUND 0, 440, 0.5` for half a second of A. `F` is from 17.33 to 4430, and `D` up to 2147. `D` 0 holds the note until it is released. A new note on a channel ends the one before it. `I` is the instrument, 0 to 19; with no `I` the note is a plain tone, a sine. |
| `SOUND C, 0` | Releases the note of channel `C`. |
| `SOUND` | Releases the notes of every channel. |
| `VOL N` | Sets the volume, from 0, silent, to 15, the loudest, in steps of 3 dB, for the notes that sound and those to come. It starts at 15. |
| `ENVELOPE N, A, D, S, R [, CON, FB]` | Changes the instrument `N`, 10 to 15: the attack `A` and the decay `D`, each 0 to 31, the larger the faster, the sustain `S`, 0 to 15, the larger the softer, and the release `R`, 0 to 15, the larger the faster. `CON`, 0 to 7, is how its 4 operators connect, and `FB`, 0 to 7, the feedback of the first. |
| `INSTRUMENT N, P()` | Sets the instrument `N`, 10 to 15, from the first 46 elements of the array `P`, of one dimension, made by `DIM`: for each operator, M1, M2, C1, and C2, its DT1, MUL, TL, KS, AR, AMS-EN, D1R, DT2, D2R, D1L, and RR, then CON and FB, the fields of nice_cpu's DEVICES.md §12.2. A value outside its field is an `Illegal quantity`, and the instrument does not change. |
| `OPM R, V` | Writes `V` to the register `R` of the synthesizer, each 0 to 255, as nice_cpu's DEVICES.md §12.2 lists them. It reaches all of the chip: the 4 operators of each channel, their connections, the LFO, and the noise. |

A released plain tone fades out in about 0.15 seconds. A number
outside its range is an `Illegal quantity`. On a board with no sound
each of these statements is the error 115, `No sound`.

BASIC ends a note between two statements, when it waits for a key, in
`SLEEP`, and in `INPUT`. So a note sounds on while a program runs.
`LOAD`, `SAVE`, `DIR`, `DHCP`, and a routine that `SYS` or `USR` calls
hold the ends while they run, so a note may sound longer then:

```
10 FOR I = 0 TO 7
20 SOUND I, 261.63 * 2 ^ (I / 12), 0.2
30 SLEEP 0.25
40 NEXT
```

CTRL-C, an error that no `TRAP` takes, `RUN`, and `NEW` silence the
sound at once. `END` and `STOP` let the notes play to their ends. A
program that `SYS` runs ends with the sound silent.

### Instruments

The instruments 0 to 9 are in the ROM: 0 piano, 1 accordion, 2
calliope, 3 drum, 4 flute, 5 guitar, 6 harpsichord, 7 organ, 8
trumpet, and 9 xylophone. 10 to 15 are the program's, which
`ENVELOPE` and `INSTRUMENT` change. They start as the plain tone,
and `NEW` sets them back to it; `RUN` keeps them. 16 to 19 are the
ROM's effects for games: 16 a blip, 17 a click, 18 noise, and 19 a
laser, which falls. Each fades to silence on its own, so a short
`SOUND` plays it whole, such as `SOUND 7, 100, 0.5, 18` for an
explosion. The chip has noise on channel 7 alone, so 18 is noise
there, and a rough tone on the other channels. An instrument of
the program's in `DATA`:

```
10 DIM P(45)
20 FOR I = 0 TO 45: READ P(I): NEXT
30 INSTRUMENT 10, P()
40 SOUND 0, 440, 1, 10
100 DATA 0, 2, 30, 0, 31, 0, 8, 0, 4, 3, 8
110 DATA 0, 1, 127, 0, 0, 0, 0, 0, 0, 0, 15
120 DATA 0, 1, 0, 0, 31, 0, 6, 0, 3, 4, 7
130 DATA 0, 1, 127, 0, 0, 0, 0, 0, 0, 0, 15
140 DATA 4, 3
```

Lines 100 to 130 are the operators M1, M2, C1, and C2, and 140 the
connection 4, where M1 plays into C1 and M2 into C2, and the feedback
3. M2 and C2 have the largest TL, 127, which silences them. So the
instrument is M1 at twice the note's frequency, `MUL` 2, into C1 at
the note's.

### Music

`PLAY` plays music written as text, in the language of BASIC 65 and
the C128's BASIC 7. Each of its strings is a voice, so up to 8 voices
play together, voice 1 on channel 0, voice 2 on channel 1, and so on.
`PLAY` returns at once, and the music plays while the program goes on.

| Statement | What it does |
|---|---|
| `PLAY "S1" [, "S2", ...]` | Plays the string `S1` on voice 1, `S2` on voice 2, and so on, after the music that each voice still has to play. |
| `PLAY` | Stops the music of every voice. |
| `TEMPO N` | Sets the tempo, 1 to 255, for the notes to come. A whole note lasts 19.22 / `N` seconds. It starts at 8, 2.4 seconds, and `NEW` sets it back. |
| `RPLAY(V)` | The notes and rests that the voice `V`, 1 to 8, has still to play, the one that sounds among them, and 0 when it has no music. It is at least 1 while the voice waits at an `M`. |

These are the letters of a string, in either case. Blanks are passed
over, and any other letter is a `Syntax error`:

| Letter | What it does |
|---|---|
| `C`, `D`, `E`, `F`, `G`, `A`, `B` | Plays the note in the current octave, with the current length. |
| `#`, `$` | Makes the next note a sharp or a flat. |
| `W`, `H`, `Q`, `I`, `S` | Sets the length of the notes that follow: a whole note, a half, a quarter, an eighth, and a sixteenth. |
| `.` | Makes the next note or rest dotted, half as long again. |
| `R` | A rest, with the current length. |
| `O` | `O0` to `O7` set the octave. The lowest note is C#0, and the highest C8. |
| `T` | `T0` to `T19` set the instrument. |
| `U` | `U0` to `U15` set the volume of the voice, 3 dB a step, with 0 silent. |
| `V` | `V1` to `V8` send the letters that follow to another voice. |
| `M` | Waits until every voice that plays has come to its `M`, so that the voices keep together. |
| `L` | Plays the voice's music of this `PLAY` again from its start, over and over. A note or a rest must come before it, and at most 126 notes, rests, `T`s, `U`s, and `M`s, so that the voice holds the whole loop; else it is an `Illegal quantity`. |
| `X` | `X0` and `X1` are taken, and do nothing, as the chip has no filter. |

Each voice starts at octave 4, quarter notes, instrument 0, and `U15`,
and keeps them from one `PLAY` to the next. A voice holds 127 notes
and changes; when one is full, `PLAY` waits for room. This plays a
tune on two voices, and waits for its end:

```
10 TEMPO 16
20 PLAY "T7 O4 Q C D E F M H G G", "T0 O3 H C E M W C"
30 DO WHILE RPLAY(1) OR RPLAY(2): LOOP
```

A `SOUND` on a channel that `PLAY` uses ends that voice's music, and
plays at the volume of `VOL` alone, with no `U`. `RUN`,
`NEW`, CTRL-C, and an error that no `TRAP` takes stop the music, and
set each voice back to its start. `END` and `STOP` let it play on.

`L` makes music that loops, such as a game's tune, which plays on
while the program runs. `PLAY` alone, a `SOUND` on its channel, and
the other ways above stop it. New music for a voice that loops plays
when the loop comes to its end, so one tune follows another with no
gap. A voice holds 127 notes and changes, the `L` among them, so a
loop has at most 126 before its `L`. With an `M` in each loop, the
voices loop together:

```
10 TEMPO 24
20 PLAY "O4 I C E G E M L", "O2 Q C G M L"
30 GET K$: IF K$ = "" THEN 30
40 PLAY "V1 W C", "V2 W C"
```

The loops play until a key is pressed, and then end with a C on each
voice. A program may also queue the next phrase when `RPLAY` shows few
notes left.

### Samples

The MEGA65 also has a sample player, which plays recorded sound, such
as a voice or a drum, from samples in memory. A sample is the level of
the sound at one moment, and the player plays a given number of them
each second, its rate. The Nexys4DDR has no sample player, and
`SAMPLE` there is the error 116, `No sample player`.

| Statement | What it does |
|---|---|
| `SAMPLE A, N, R [, M]` | Plays the `N` words from the address `A` at `R` samples a second, 1000 to 48000. `M` is how a word holds its samples: 0, the default, one sample with the left side in bits 31..16 and the right in bits 15..0; 1, two samples of 16 bits, the first in bits 15..0, each on both sides; and 2, four samples of 8 bits, the first in bits 7..0, each on both sides, unsigned, so 128 is silence, as in a WAV file. A new `SAMPLE` ends the one before it. |
| `SAMPLE "NAME" [, SLOT]` | Plays the WAV file `NAME` of the card's current folder, with `.WAV` added when the name has no dot, from the card in `SLOT`, or the card mounted. It is read while it plays, so it may be longer than the memory. |
| `SAMPLE` | Stops the sample player. |
| `RSAMPLE` | The number of samples left to play, 0 at the end, with no parentheses, as `TI`. |

A WAV file holds samples of 8 or 16 bits, mono or stereo, and its
rate, from 1000 to 48000 Hz. A file in another format, such as one of
24 bits or of floating point, is the error 117, `Bad WAV file`, and one
that is not there is a file error, as for `LOAD`. A tool such as `sox`
converts a file to a format that plays:

```
sox in.wav -b 16 -r 22050 TUNE.WAV
```

`SAMPLE` returns at once, and BASIC feeds the player while the program
runs, as it plays the notes. A WAV file of 16-bit stereo at 44100 Hz
reads 176400 bytes from the card each second. BASIC keeps up with it,
but feeding it takes about half of BASIC's speed while it plays, so a
program runs at about half its speed then. A lower rate, mono, or 8
bits reads fewer bytes, and takes less. `LOAD`, `SAVE`, `DIR`, `DHCP`, and a
routine that `SYS` or `USR` calls hold the feed, so a long sample may
fall silent then, once the player's 4096 samples have run out. This
plays a square wave of 1000 Hz for a second, 8000 samples of 8 bits:

```
10 FOR I = 0 TO 1999 STEP 2: POKE 0x4B000 + I, 0xFFFFFFFF: POKE 0x4B001 + I, 0: NEXT
20 SAMPLE 0x4B000, 2000, 8000, 2
30 DO WHILE RSAMPLE: LOOP
```

`RUN`, `NEW`, CTRL-C, and an error that no `TRAP` takes stop the
player, and close a WAV file. A WAV file keeps one of the two files
that may be open, and `DIR` and `LOAD` use the other; `DIR SLOT` and
`LOAD "NAME", SLOT` mount the card again, which ends the WAV file. `END` and `STOP` let it play on, and `SOUND` alone does not stop it.

`OPM`, `SOUND`, `VOL`, `ENVELOPE`, `INSTRUMENT`, `PLAY`, `TEMPO`,
`RPLAY`, `SAMPLE`, and `RSAMPLE` are keywords, so they are no names of
variables.

## The disassembler

`DIS` shows each instruction as nice_cpu's `assembler/nicedis.py` and
`nicemon.py mon` do, so the three disassemblers agree, but for the
pseudo-instructions below, which only `DIS` shows:

    DIS 0x40000, 7
    00040000 0cc00122                             CALL 0x40123
    00040001 0003f680                             RET
    00040002 0d220020                             CMP R1, 0x20
    00040003 3c9ffffc                             ?Z JMP 0x40000
    00040004 0c200000                             .DAT 0x0c200000 ; reserved control word
    00040005 0077580f 00000001 0003c080           CALL R1
    00040008 022000b0 00000020                    SUB[M] R0, R1, 0x20

- The text has the condition, the mnemonic with `[C]` and `[M]`, the
  SHIFT aliases, such as `SHL` and `ROR`, and the operands in the syntax
  of [nice_cpu's ISA.md §10.2](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#102-operands). Constants are in lower-case hex without
  leading zeros. `JMP`, `JMPR`, and `CALL` of one word show their
  target, the address that the distance gives, in hex, as in `JMP 0x40000`,
  and the conditions F0 and F1 are `?F0` and `?F1`.
- A quick instruction, one word with a small constant in it ([nice_cpu's ISA.md §5.4](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#54-quick-instructions)),
  is shown as the instruction that it stands for, as `0d020005` is
  `MOVE R1, 0x5`. Only its one word tells it from the long form, which
  has the constant in a word of its own.
- A reserved control word, and an instruction with a field that its
  mnemonic does not use and that is not R0, are a `.DAT` of their words,
  with what they would do as a comment, as nicedis.py writes them:
  `.DAT 0x00000001 ; MOVE R0, R0 (s1: R1)`. So is a quick instruction
  for which `niceasm` writes another word, with `(quick)` at the end:
  one whose dest is R15, as `.DAT 0x0d1e0005 ; MOVE R15, 0x5 (quick)`,
  and one with Ry R0, which has a form without Ry.
- `ADD @--R13, n, R15` followed by `MOVE R15, target`, where `n` is the
  number of words of the `MOVE` and `target` is not a constant alone, is one row, `CALL target`, and
  `MOVE R15, @R13++` is `RET`: pseudo-instructions of [ISA.md §10.1](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#101-statements),
  which `niceasm` assembles back to the same words. A condition applies
  to both instructions of a `CALL`, so the two must have the same one,
  as in `?Z CALL R7`. A pair with two conditions, an `ADD` with a
  modifier, an `n` that is not the length of the `MOVE`, or a `MOVE`
  with a modifier, is two rows, and so is a pair whose `target` is a
  constant alone. `MOVE R15, 0x8123` is shown as it is, as `JMP 0x8123`
  and `CALL 0x8123` mean the one-word forms.
- The other pseudo-instructions of §10.1 are one instruction each, and
  are shown in its place. Some words match two of them, and the first
  that matches, in this order, is shown:

  | Words | Shown as |
  |---|---|
  | `MOVE R0, R0`, the word 0, also of empty RAM | `NOP`, not `CLR R0` |
  | `MOVE R15, @R13++` | `RET`, not `POP R15` or `JMP @R13++` |
  | `ADD @--R13, n, R15` and `MOVE R15, target` | `CALL target`, whose `MOVE` is no `JMP`, and no constant alone |
  | `MOVE R15, target`, with a target that is not a constant alone | `JMP target`, so `MOVE R15, R0` is `JMP R0`, not `CLR R15` |
  | `MOVE @--R13, x` | `PUSH x`, so `MOVE @--R13, R0` is `PUSH R0` |
  | `MOVE x, @R13++` | `POP x` |
  | `MOVE x, R0` | `CLR x` |
  | `MOVE[M] R0, a` | `TST a` |
  | `SUB[M] R0, a, b` | `CMP a, b` |

  `CLR`, `TST`, and `CMP` have quick forms, `CLR @0x10` and `CMP R1,
  0x20` among them, which `niceasm` writes for them. So the long form
  of one of these, with a constant that a quick form takes, is shown as
  the plain instruction, as `022000b0 00000020` is `SUB[M] R0, R1,
  0x20` above. A constant out of that range, as in `CMP R1, 0x10000`, keeps
  the pseudo-instruction.

  As with `CALL` and `RET`, a condition is shown, as in `?Z JMP 0x40000`,
  and any other modifier makes the plain instruction: `MOVE[C] R15, R1`
  and `SUB[CM] R0, R1, R2` stay as they are, and so do `MOVE[M]` and
  `SUB[M]` with a dest that is not R0. A field that the `MOVE` does not
  use and that is not R0 makes a `.DAT`, as before. `niceasm` assembles
  each back to the same word. nicedis.py and `nicemon.py mon`, and the
  debugger's decode of row 30, show the plain instructions.
- An instruction of 4 words, with constants in all three fields, has a
  text longer than the 34 columns left, and goes on in the next row of
  the screen.

### A file of the card

`DIS "NAME"` shows a `.bin` file of the SD card in the same way, without
loading it. So it does not matter which addresses the file has: a program
for address 0, where the ROM is, can be read too:

    DIS "PRIMES", 0, 3
    00000000 0d1bff00                             MOVE R13, 0xffffff00
    00000001 0cc00006                             CALL 0x8
    00000002 00004000                             CLR R1

- The words are shown in the order of the file's lines. Where the
  addresses do not go on from one line to the next, an empty row
  separates the two blocks.
- Data in the file is shown as instructions, as in memory.
- An instruction whose last words are not in the file is a `.DAT`, with
  `cut off` as a comment.
- Lines that are no `ADDR WORD` are passed over, and counted at the end,
  such as `Lines skipped: 2, first line 1`.
- `DIS` alone goes on where the last `DIS` of the memory ended, not that
  of a file.

## Loading without a host

`LOAD` with no name loads a program that is typed on the keyboard, or
pasted into a terminal on the debug link, with no tools on the host and
no storage. It reads lines of `ADDR WORD`, two hex numbers of 1 to 8
digits with blanks or tabs between them, which is what a `.bin` file has
([nice_cpu's ISA.md
§10.4](https://github.com/MJoergen/nice_cpu/blob/main/doc/ISA.md#104-object-format)),
and writes each word. CR, LF, and CR LF end a line, the `LOAD` line
itself too. An empty line ends the load, and so does CTRL-C, which drops
the line it is in; a line of blanks only is passed over, as `niceemu`
passes it. DEL and backspace delete, and the cursor and function keys do
nothing. A line keeps 76 characters: blanks after them are dropped, as
`niceemu` ignores them, and anything else after them skips the line. A
line with anything else, or one with an address outside a program's RAM,
`0x40000` to `0x5C7FF` on the MEGA65 and `0x40000` to `0x4DBFF` on the
Nexys4DDR ([Programs](../monitor/README.md#programs)), is skipped: the
RAM repeats through the address space, so another address could reach
the variables or the stack. The words above that range, up to `0x5DFFF`,
and to `0x4DFFF` on the Nexys4DDR, are the stack's, which `LOAD` and
`SYS` run on, and on the MEGA65 the TLS area below them
([TLS](../monitor/README.md#tls)), so a load leaves them, as `HIMEM`
does. A second line for an address writes its word over the first's,
where `niceemu` rejects the file. In `niceemu`, where `0xFFFFFF9E` reads
0, the program's RAM goes up to the screen, `0xFFFEFFFF`. Its font RAM
at `0xFFFE0000`–`0xFFFE1FFF` keeps only bits 15..0 of a word, and its
character ROM at `0xFFFE2000`–`0xFFFE3FFF` drops one, so a program there
does not read back as loaded. At the end `LOAD` prints the number of
words written, with the lowest and the highest address, and the number
of lines skipped, with the first of them and the last address that a
line may have:

    Words loaded: 601, 00040000 to 00041000
    Lines skipped: 4, first line 2; ADDR WORD in hex, ADDR 00040000 to 0005C7FF

The lines are shown in one row of the screen, which each line clears,
and not on the debug link, so the screen does not scroll, and a paste
over the UART at 2 Mbaud keeps up: a line takes about 1400 instructions,
and arrives in about 90 µs. On the R6, 20600 lines pasted at full speed,
in LF lines and in CR LF lines, were all written, with no byte lost.

Over Ethernet, a paste into a plain client, such as
`nc 192.168.1.65 4510`, keeps up too. The station takes the host's
bytes at 100 Mbit/s, faster than `LOAD` reads them, but a byte that finds
the core's input FIFO of 2048 bytes full waits up to 50 ms for room,
and TCP holds the host back meanwhile. A byte is lost, with the link's
`o`, only when the program reads nothing for 50 ms. On the R6, 20600
lines pasted at full speed over TCP, in LF lines and in CR LF lines,
and through `nc`, were all written, with no byte lost, in about 0.7 s.
`tools/nicemon.py load --eth 192.168.1.65 --monitor prog.bin` ([Remote control](../monitor/README.md#remote-control))
is faster, as it writes the words into the memory.

## Building

`make -C basic` builds BASIC's image, `build/basic_image.bin`, and
`make rom` at the top joins it with the monitor's into the ROM,
`build/rom.bin` ([rom.mk](../rom.mk)). Both write the image as a file
for a card too, `build/basic.rom`
([doc/BASIC_ROM.md](../doc/BASIC_ROM.md)). The image is the cat of
`basic.nasm`, `basic_expr.nasm`, `basic_prog.nasm`, `basic_cmd.nasm`,
`basic_net.nasm`, `basic_time.nasm`, `basic_dis.nasm`,
`basic_edit.nasm`, `basic_str.nasm`, `basic_struct.nasm`,
`basic_mach.nasm`, `basic_trap.nasm`, `basic_snd.nasm`,
`basic_file.nasm`, `basic_dbg.nasm`, and `basic_comp.nasm`, BASIC's copies of the
monitor's `common.nasm`, and of the parts of `monlib.nasm` and
`mon.nasm` that it calls ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-build)),
the lines of `HELP`, the version, and the texts with the card's folder.
`basic.nasm`'s header says what each file has, and "Its words" below
has the words of each.

The lines of `HELP` are in `help.txt`, a line each, as they are shown,
in `HELP`'s order, and that is the file to edit. They are the largest
text of the image, so `../tools/basic_help.py` encodes them by pairs
into `build/basic_help.nasm`, in little more than half their bytes: a
byte of a line is a character, or a pair of two such bytes, which is
again a character or a pair, and the script makes a pair of the two
that most often stand side by side, 160 times. `help_lines` of
`basic.nasm` decodes a line into words of the stack, and shows it.
The script fails when a line takes more than 79 columns as it is shown,
with its text from column 20, when it has a character that is not
printable ASCII, or when its bytes do not decode to the lines.

The image starts with its header, after the two vectors: a magic word,
the interface, the length, a checksum, the address of the version
text, the version as a number, the flags, and the words of BASIC's
RAM ([doc/BASIC_ROM.md](../doc/BASIC_ROM.md#the-image)). The assembler
writes `build/basic_asm.bin`, with 0 for the length, the checksum, the
version as a number, and the flags, and `../tools/basic_rom.py fill`
fills them in. The tests' image has the flag "keep", and the version
`V9.9`, `0x09090000`. `tools/basic_rom.py check FILE` checks an image,
and prints its header. It takes the file's lines as the monitor takes
them from a card, so a file that passes is not refused there for its
lines: each is an address and a word of 1 to 8 hex digits, with
blanks or TABs around them, in at most 76 characters, and the
header's 12 words, `0x2800` to `0x280B`, each have a line, also one
that is 0. After the header, a word with no line is 0. Only the
monitor knows whether the image's interface is its own.

To try a build on the board, copy `build/basic.rom` to a card's folder
as a `BASIC*.ROM` file, which the monitor loads when the board is
switched on ([README.md](../README.md#a-new-basic)), or put it into the
ROM at once with `make load FILE=basic/build/basic.rom ETH=IP
ARGS=--basic` ([tools/README.md](../tools/README.md#loading-basic-into-the-rom)).

## Testing

`make -C basic test` runs the tests of BASIC's statements in `niceemu`,
with no board, on the ROM of the tests, `../build/rom_test.bin`, which
has the version `V9.9`. The tests of the monitor's code are those of
`make -C monitor test` ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-tests)),
which builds what these share with them: `hello.bin`, the cards'
images, and the scripts of `monitor/test`. The test needs `FOLDER=NICE`,
the default.

Each test is a target of its own, `test-NAME`, so `make -C basic -j
test` runs them side by side, in the time of the longest, `ntp`, and
`make -C basic test-dbg` runs one alone. The names are `header`, `dis`,
`disfile`, `numbers`, `functions`, `compiled`, `bench`, `ntp`, `tftp`,
`web`, `udp`, `tcp`, `tcprace`, `tcpstates`, and `dirfail` for steps 2 to
14 below, and those of the table for step 15. Step 1 is
`make -C basic fmt`. After a test that fails, the others still run, and
make names the target that failed. These are the steps:

1. **The layout.** nice_cpu's `nicefmt` checks the sources and
   `test/dis.nasm`. `tools/ram_map.py` checks the table of
   [BASIC's RAM](INTERNALS.md#basics-ram) against the `.EQU`s of the
   sources: each word of the RAM has a row with its address and its
   file, and the rows cover the 4K words with no gap and no overlap.
2. **The header.** `tools/basic_rom.py check` reads the header of
   the tests' image of BASIC, `build/basic_image_test.bin`, and must
   show its version, 9.9.0, the layout, the 80 entries of the
   dispatch table that it needs, its RAM of 4096 words, and the flag
   "keep" ([doc/BASIC_ROM.md](../doc/BASIC_ROM.md)).
3. **The disassembler.** `test/dis.py` runs `DIS` over `test/dis.nasm`,
   which has every opcode, operand mode, condition, and modifier, the
   control instructions, the reserved words, each quick instruction,
   and each pseudo-instruction with its near-misses. It compares each
   row with the text of `nicedis.py`, rewritten by the rules of "The
   disassembler" above, for a pseudo-instruction. It assembles each row again
   and compares the words. `test/disfile.py` checks `DIS "NAME"` with the
   same program on a card: all of it, from an address, and a number of
   instructions, a page at a time with each key, a file with gaps and
   with lines that are no `ADDR WORD`, one from address 0, and the errors.
4. **The numbers.** `test/print_numbers.py` types `?` with 515
   numbers: 510 from a fixed seed, constants of 1 to 20 significant
   digits, with a point, an exponent, or neither, from 1E-300 to
   1E300; `+`, `-`, `*`, and `/` of two of them, with signs; the word
   operators on signed words; the comparisons; and the functions. Five
   more are fixed, those whose last digit was wrong while the FPU's
   `DIGITS` rounded twice
   ([nice_cpu#200](https://github.com/MJoergen/nice_cpu/issues/200)).
   What `PRINT` shows must be Python's double of the number, as
   `%.15G` writes it, digit for digit.
5. **The functions.** `test/functions.py` writes the bits of `X`, and
   of `Y`, with `POKE`, computes `A = SIN(X)` or `A = X^Y`, and reads
   `A`'s two words with `PEEK`, for 431 cases from a fixed seed: each
   function, of numbers in the range it takes, and `^` of positive
   numbers, of negative ones to whole powers, and whole powers, which
   are exact. Each must be within 1 ulp of Python's, as nice_cpu's
   FPU is within 1 ulp of the exact value. `PI` must be Python's
   `math.pi`, and `RND` the numbers of a model of its generator, bit
   for bit, after the cold start and after a negative argument.
   `test/compile.py`, the test `compiled`, calls 500 functions with
   random expressions, from a fixed seed, as their lines and after
   `COMPILE`, with the same arguments. Both must give the same two
   words, or the same error. It calls 200 random functions over lines
   as well, of assignments, `IF`s, and loops, and 160 that also have
   `FOR`, arrays, `GOTO`, `PEEK`, `RND`, and `KEY`, and compares the
   variables, and the arrays, after each call too. Last come 160
   functions on whole numbers, and 400 procedures with `LOCAL`s like
   them, each run in two machines, of which one compiles them. Half of
   these use elements whose subscripts change between two uses, to find
   a check that is left out where it is needed. Some have `PEEK` and
   `POKE` of the I/O page, one of a register that counts its reads. It runs
   half as many `niceemu`s at a time as the host has CPUs, and at most 8.
6. **The benchmarks.** `test/bench.py` types Rugg/Feldman's
   benchmarks 1 to 8, the sieve, and `str.bas`, which fills the heap
   with strings until it is swept, in `bench/`, and checks their
   output. Their steps, which it prints, are those of the instruction
   counter, read by `PEEK` before and after `RUN`, less those of an
   empty program. `make -C basic bench` prints them as the rows of the
   table in [doc/BASIC.md](../doc/BASIC.md#the-benchmarks).
7. **NTP.** `test/ntp.py` types `NTP` and `DHCP` with `--step-time`,
   and learns the frames of each run as the monitor's `test/dns.py`
   does, with the frames of DHCP and DNS of the monitor's
   `test/dhcp.py` and `test/dns.py`. DHCP gives the DNS server and an
   NTP server in option 42. It covers no IP address, DHCP's server, a
   server by name and by address, an offset east and west, a time of
   era 1, datagrams that are passed over, a kiss-o'-death, a leap
   indicator of 3, a stratum of 16, a time before 1970, no answer, an
   answer to the second send, no such name, and offsets that are not.
   It covers the edges of the eras too: the last second of era 0
   before 1970, and the last second of era 1 that the clock takes, and
   the next; the largest offsets east and west, and a clock 0 s off.
   It compares the output and the frames sent with `test/ntp.expected`,
   with a query's port as `pp` and its transmit timestamp as `tt`. It
   runs on an I2C master that is present and never busy, as the
   monitor's `test/rtc.py` has it, and checks that `NTP` writes the
   real-time clock: the master's last command is the cold start's read
   while no time is set, and the write of the chip's status after the
   times of the run.
8. **TFTP.** `test/tftp.py` runs `LOAD` and `DIR` from a TFTP server
   the same way, against `test/tftp.expected`. It covers a file of two
   blocks among packets of other hosts and ports, lost packets, an
   ERROR, an ERROR after the first block, whose summary comes first,
   files of 512 and 0 bytes, a listing, with names that have bytes
   that are not printable ASCII, which are dropped, and a line of more
   than 77 characters, a port given as `"IP:PORT"`,
   a BASIC program's text, listed and run, one with a line without a
   number, bad arguments, and no answer to ARP. The writes of `SAVE`
   and `BSAVE` send files of 0, 512, and 1024 bytes, the
   last with a lost DATA and ACKs of another port and of the block
   before, and get an ERROR after the first block, an ERROR to the
   WRQ, as a server without `--write` sends it, and no answer; and
   CTRL-C ends a `SAVE` with an ERROR to the server. A `DIR` that
   fails after a `LOAD` of a word below `HIMEM` keeps the program. A
   program's `TRAP` takes an ERROR 1, File not found, with a message
   of 116 characters, of which `DS$` keeps 87.
9. **HTTP.** `test/web.py` runs `HTTP$` and `URL$` against the web
   server of `tools/lib/tcppeer.py`, which answers each path with an
   answer of its own, in real time, not with `--step-time`. A program
   typed before its `RUN` fetches them, as keys typed while `HTTP$`
   waits would go to the keys typed ahead. It covers a body with
   UTF-8, the arrows, and the blocks, `Content-Length`, also one with
   no digits, line ends inside the body and at its end, a body of 255 characters and two
   longer, the statuses 404 and 500, redirects that are followed, and two that
   are not, chunks, answers
   that are not HTTP or are cut short, bytes that are no UTF-8, an
   empty body, a refused port, a name with no DNS server, and a path
   and a port that are an `Illegal quantity`, each through a `TRAP`,
   and the request that the server got. Its connections, more than
   the 4 handles of TCP, show that each frees its handle.
10. **UDP.** `test/udp.py` runs `UDP OPEN`, `UDP SEND`, `UDP CLOSE`,
    `UDP$`, `UDPIP$`, and `UDPPORT` against the peer of
    `tools/lib/tcppeer.py`, which echoes the datagrams, in real time. A
    program typed before its `RUN` sends a text, every byte from 0 to
    254, an empty datagram, and one that comes back with 300 bytes,
    which `UDP$` cuts to 255. It sends to a host that does not answer
    ARP, to port 0, and to a name with no DNS server, opens port
    70000, and loads over TFTP, after which the endpoint is on its
    port again. It opens a free port, and takes and sends with the
    endpoint closed. `END` and `NEW` close it. The checks read what it
    prints, and the ports that the datagrams came from.
11. **TCP.** `test/tcp.py` runs `TCP LISTEN`, `TCP OPEN`, `TCP SEND`,
    `TCP CLOSE`, `TCP$`, `TCPSTATE`, and `TCPIP$` against the peers of
    `tools/lib/tcppeer.py`, in real time, which connect, send, and
    close when the program asks them with a datagram, as the echo on
    port 7 waits for one before it accepts. It covers a
    banner sent before a peer connects, `TCP$`'s `M`, two channels on
    one port, a close by the peer, a reset by the peer, a refused
    port, an echo on port 7, every error of the arguments, a full
    ring with `K`, the wait of 10 seconds on a peer that takes nothing,
    which ends in a reset, a sweep of the strings while a channel is
    open, two channels that close and listen again by turns in the
    same room of the heap (#237), all four channels open with `HTTP$`,
    `TCP CLOSE` alone, and the closes of `END`, `CLR`, `HIMEM`, and an
    edit. `test/tls.py` does the same with TLS, `TCP OPEN`'s `TLS` and
    `HTTP$`'s `https://`, against the TLS servers of
    `tools/lib/tlspeer.py`, with each failure's `DS`, and on the ROM
    without TLS. It needs Python's `cryptography`, so `make tlstest` at
    the top runs it, and not `make -C basic test`. `test/ssh.py` tests
    `TCP LISTEN` with `SSH`, against SSH clients of raw packets and
    OpenSSH's `ssh`, with each failure's `DS`, a `TCP CLOSE` and a
    failure that do not wait for a client that keeps its side of TCP
    open, the closes that `END`, a program's end, and a typed line's
    end go on with (#271), a card without a host key, and the ROM
    without TLS, and `make sshtest` runs it.
    `test/sshcl.py` tests `TCP OPEN` with `SSH` and `TCPKEY$` on both
    ROMs, with `SSH.BIN` from the card on the one without TLS, against
    hosts of raw packets, and between two `niceemu`s, a client and our
    own server.
12. **The race of a handle.** `test/tcprace.py` makes the race of #243
    happen each time. Channel 1 waits in LAST-ACK for the peer's ACK of
    its FIN, which the peer holds. The test runs `niceemu --link`, and
    stops the processor with a breakpoint at the monitor's entry that
    gives a handle, after `TCP LISTEN` or `TCP OPEN` closed the
    channels whose handles were free. There the peer sends its ACK, so
    that the entry's poll frees channel 1's handle and gives it out
    again. Channel 1 must then be closed, and not report the new
    channel's state. It does the same with `HTTP$`.
13. **The states.** `test/tcpstates.py` reaches the states and events
    that the monitor's tests of TCP do not: both ends closing at once,
    through CLOSING; a reset from the peer in LAST-ACK, FIN-WAIT-2, and
    CLOSE-WAIT; and a new SYN on an open connection, which the board
    answers with an ACK, and keeps the connection. It checks the states
    that `TCPSTATE` shows, and what the peer got.
14. **A read that fails once.** `test/dirfail.py` lists a folder that
    `DIR` reads in several passes, on `niceemu --link`. It stops the
    processor at each entry that the first pass reads, and after 55 of
    them it closes the folder's handle in the monitor's RAM, so that
    the next read fails. The later passes open the folder again and
    read all of it. The listing must go on, and end with `File error
    24` and not with the counts, as it lacks names.
15. **The runs.** The ROM runs once for each test below, with its
    keystrokes from an input file that ends with `HALT`, so that the run
    halts. Each run's console output, a few memory words, and the screen
    are compared with `test/NAME.expected`:

| Test | What runs | What it checks |
|---|---|---|
| `cmds` | The ROM alone | Every statement, its bad arguments, keywords in either case, numbers that do not fit, and the edits of a line. |
| `basic` | The ROM alone, with no card and no IP address | The scanner of a statement: keywords glued to a letter or a digit, which are names, the HELP lines of each statement's Syntax error, numbers at the limits of a signed word, `0x` without digits, which is no number, a name in a number's place, strings without a closing quote, too few or too many arguments, and four statements that fail with no card or no IP address, whose tokens `trap` dumps. |
| `expr` | The ROM alone | The numbers: the operators and their order, the word operators, the comparisons, the functions, the constants, `PRINT`'s format and its items, the variables, `LET`, the colons, the errors, the depth of an expression, `PEEK` and `POKE`, a statement with expressions, a `LOAD` that writes no word, a broken table of variables, and `Out of memory`. |
| `funcs` | The ROM alone | The functions: their values, in either case, `PI`, the order of `^` and the signs, `RND`'s range and its numbers again after a negative argument, names that start with a function's, `LIST` of each function and of the keywords after them, and the errors of an argument a function does not take, `LOG(0)`, an overflow, and a function without its parentheses. |
| `prog` | The ROM alone, with `test/prog.bas` typed | The lines: their entry, edits, and deletion, the numbers at the limits, `LIST` and its blanks, `RUN`, `NEW`, the variables an edit keeps, the tokens in memory, `FOR` with steps, nested, and once, `GOSUB` in loops, `IF` with `ELSE`, nested, `STOP`, `END`, `CONT`, and the errors in a program, with its line's number, and a typed `NEXT` after one, which ends the `FOR` loop the error kept. |
| `edit` | The ROM alone | The screen editor: a character that `POKE` left on the row of the next line, after `READY.`, `INPUT`'s prompt, and `AUTO`'s number, which is no part of the line; `READY.` after a program whose output filled a row, which is a line of its own; a listed line changed and entered again, a line that grows into the row below, `INPUT`'s answer after its prompt, DEL in the middle and at the prompt, a line of two rows entered from three lines below, CTRL-C, and the cursor key down at the last line, which does nothing. The screen at the end is compared too. |
| `long` | The ROM alone | The editor's limit: a listed line of 254 characters, right-aligned in 255 columns, changed at its last character and entered again, and one of 255, which is `Line too long` and stays as it was. |
| `move` | The ROM alone | The cursor keys as vim's: CRSR← at a line's start and after `INPUT`'s prompt, CRSR→ at the end of a line's text, CRSR↑ and CRSR↓ over a line of three rows and a short line with the column kept, CRSR↑ from a line's second row, and CRSR↓ at the screen's last line. |
| `view` | The ROM alone | The history as vim's buffer: Page Up and Page Down back to the screen, a key and RETURN after Page Up, which go back to the cursor's place, CRSR↑ from the screen into the history and CRSR↓ back, and Page Up to the history's first row, where CRSR↑ does nothing. It ends at the step limit, with the cursor's registers and the display offset dumped. |
| `listo` | The ROM alone, with `test/listo.bas` typed | `LISTO` 0 to 3 and its errors, 8 among them; the indent of `FOR`, `NEXT J, I`, `DO`, `LOOP`, block `IF`s with `ELSE`, `DEF PROC`, `ENDPROC`, also after an `IF` on its line, and a `FN` over lines with its `=`, from the start and from a line in the middle; a `FOR` with two `NEXT`s; and the colors of `LIST`, `DUMP`, `DIS`, and `HELP`, read back from the screen's words, with `LEN`, `HEX$`, and `SIN` as keywords, not names, with a background of a syntax color, and with the colors off; and an answer of `INPUT` that keeps the blanks after its number. |
| `sect` | The ROM, with a copy of the card without partitions, and `test/sect.bas` typed | The sections: the empty lines of `LISTO` 4 to 7, after a jump of 11 and not of 10, and at neither end of a range; lines marked with 1 to 4 hashtags, and those that are no marks; `RENUMBER` of them, with the jumps, the breakpoints, a marked first line, `N` and `S`, and an overflow by the rounding alone, which changes nothing; `FIND` with no empty lines; `SAVE`, the file, and `LOAD`; and no program. |
| `lines` | The ROM alone | `DELETE` of a range, a line, and up to a line, `RENUMBER` with the jumps forward and back, a target that is no line, the overflow and a step of 0, and `AUTO`, ended by a number alone and by CTRL-C. |
| `redo` | The ROM alone | The check at entry: a line of two rows that the tokenizer refuses is shown again after `READY.`, with the cursor at the error, as the input ends there and no key waits; it runs until the step limit. |
| `keys` | The ROM alone | `INPUT` with too few, too many, and bad numbers, a prompt, and CTRL-C; `GET`; the break key in a loop, in `CONT`, and in `LIST`; and the keys typed ahead, of which the ring keeps 31. |
| `struct` | The ROM alone, with `test/struct.bas` typed | `DEF FN` with no, one, and two parameters, of a string, calling others and defined after its call, with its parameters kept; `ON ... GOTO` and `ON ... GOSUB` with each line, 0, past the list, a fraction, and after `THEN`; their errors and those of a `DEF`, `CLR` and an edit before a call, `LIST`, and `RENUMBER` of `ON`'s lists; `DO` and `LOOP` with `WHILE` and `UNTIL` at either end, on one line and over lines, nested, with `FOR` inside, `EXIT`, a `GOTO` back to a `DO`, and a `RETURN` out of one; block `IF`s nested, with and without `ELSE`, a number like `THEN`'s token before one, and their errors, `LIST`, and `RENUMBER`. |
| `proc` | The ROM alone, with `test/proc.bas` typed | `PROC` with parameters of numbers and strings and `LOCAL`s, the program's variables of their names kept; `FN` over lines calling itself, with `LOCAL`s and a `FOR` loop, and one on one line with `IF` and `ELSE`; `FN`s in expressions with numbers and strings pending; a `PROC` calling itself, `ENDPROC` in an `IF`, and a `GOSUB` in a `PROC`; strings that frames keep over sweeps of a small heap; the errors of `ENDPROC`, `=`, and `LOCAL`, of the calls, and of a `FN` with no `=`, after which `CONT` cannot go on; `ENDPROC` and `=` in a subroutine; and a `FN` 30 and 31 deep. |
| `str` | The ROM, with `--step-time` and `test/str.bas` typed | The strings: variables, `+`, each function and the edges of its arguments, the comparisons, alone and in `IF`, the errors, arrays of strings, `IP` with a string expression, `IP$` and `MAC$`, `TIME$`, `GET`, `READ`, `DATA`, and `RESTORE`, with a quoted comma and empty items, `LIST` of their tokens, `INPUT` of strings, and a program that fills a small heap until it is swept, again and again. |
| `mach` | The ROM, with `--step-time` and `test/mach.bas` typed | `TI`; `FOREGROUND` and `BACKGROUND` by number and by red, green, and blue, read back from the screen's words; `CURSOR` to a place, its limits, `ON`, `OFF`, and the styles; `RCURSOR`; their errors and `LIST`; `KEY`, its errors, and the signature of the keys; and `SLEEP`, timed with `TI`, broken by CTRL-C and gone on with `CONT`. |
| `dbg` | The ROM, with `--step-time` and `test/dbg.bas` typed | `TRACE ON` over `FOR`, `GOSUB`, and `STOP`, and `CONT`; `STEP` after a `STOP`, into a `GOSUB`, up to an error and `Can't continue`, and after a line typed before it; `TRACE` and `STEP`'s errors; `TRACE` with `STEP`; the reversed statement on the screen, read with `PEEK`, in `LIST`'s colors and with `LISTO 1`, and in the screen's last row, up to the line's end and over a wrap, with the cells after it not reversed; `STEP` into a `PROC` and a `TRAP`'s handler, and over a function over lines; `STOP` in a function over lines, with no line shown; the break key and `STEP`; and `ON FRAME`'s handler between the steps; `VARS` with no variables, in a program, and after a stop, with each kind, a never-assigned name and a function's parameter left out, and a long string cut, its colors with `LISTO 3` and `LISTO 1`, `VARS 1`'s `Syntax error`, and `VARS` after `CLR`; `WHERE` with no frames, in a program, in a function over lines, after an error there, with the variables of the `PROC` it shows, `RETURN` and `CONT` after it, after a typed error, with a typed `FOR`, `WHERE 1`'s `Syntax error`, after `CLR` and an edit, in a `TRAP`'s handler, and in `ON FRAME`'s handler; the frames of an error in a `PROC` that a typed line called, 40 times with no `Out of memory`, kept for `WHERE` and `VARS`, dropped by the next line with the `LOCAL`s set back, and gone on with by `ENDPROC` (#236); the frames of a typed line, with `RETURN` and `NEXT` after a typed line that took its place, or that the tokenizer did not end, and after a short one, and a typed `PROC` and a typed `LOOP` of the program's `DO`; `BREAK` set, set again, listed, and removed, at a line that is not there, a 9th, with `CONT` and `STEP` from its stop, in a `PROC` and a function over lines, with `TRACE`, after `RENUMBER` and an edit, with no number, in a program, after `NEW`, and of a deleted line, which `RENUMBER` removes. |
| `prof` | The ROM, with `--step-time` and `test/prof.bas` typed | `PROFILE` with no counts, and its `Syntax error`s; `PROFILE ON` before `RUN`, with a function on one line, a function over lines, a `PROC`, and a `GOTO`, listed as routines and lines; the counts kept by `PROFILE OFF`, and cleared by `PROFILE ON`; the debugger's words of `PROFILE ON` and `OFF`; no counts after an edit; `PROFILE ON` and `OFF` in a program, and its counts after `CLR`, with no routines; the handler of `ON FRAME GOSUB`; a line cut to the row, and one after a `GOTO`; `PROFILE` with `TRACE`; and no time counted from a `STOP` to `CONT`. |
| `find` | The ROM alone, with `test/find.bas` typed | `FIND` with no program; by a keyword in either case, in a `REM`, a `DATA`, and a string, with the delimiter `"` too, which matches exactly; with another delimiter, of a quote; a constant in hex; each form of the range, and no match; the `Syntax error`s of `FIND` and `CHANGE`; the reversed matches on the screen, read with `PEEK`, in `LIST`'s colors, over a colon, and with `LISTO 1` in the user's, and `LIST` plain after them, and a match at a line's end in the screen's last row, with the row after it not reversed; `CHANGE` answered `Y`, `N`, another key, and `*`; a change of a name, of a string's text, of a constant in hex, one that fails at its entry, and one that empties a line; `FIND` in a program, which goes on, and `CHANGE` there, which ends at `READY.` with no `CONT`; a change to fewer than 255 characters and one past them; a line longer than `FIND`'s buffer; and the break key after `CHANGE`. |
| `getarr` | The card's image, with `test/getarr.bas` typed | `GET#` into an array (#279): a file of 1000 bytes at once, and in pieces of 1 to 512 bytes across the channel's buffer, each after a `BGET`; the end of the file, and an empty one; after `SEEK#`; no bytes; the elements beside those read; two dimensions; a count with no `%`; both channels; and each error, after which the file's next byte is the same. |
| `pack` | The card's image, with `test/pack.bas` typed | The text of `REM` and `DATA`, packed four characters a word: texts of 0 to 5 characters, their `LIST`, and their words, read with `PEEK`; `READ` of items in quotes with commas and colons, of a last item that ends at a word's boundary, of an empty `DATA`, and after `RESTORE`; `FIND` and `CHANGE` in that text, and `FIND` in a program; `SAVE` and `LOAD` of the program; a `REM` and a `DATA` of 254 characters; and a `DATA` with characters above `0x7F`. |
| `frame` | The ROM, with `--step-time` and `test/frame.bas` typed | `FRAME`; `ON FRAME GOSUB`'s handler, counted per frame, `ON FRAME OFF`, in `SLEEP`, past a program's `GOSUB`, slower than a frame, and after `STOP` and `CONT`; an error in it, with `TRAP` and without; its errors; `FRAMELINE`, which counts a slow line and not the one after it, in `SLEEP`, in a `PROC` of the handler, outside the handler, and after `STOP` and `CONT`. |
| `usr` | The ROM, with the routines of `test/usr.nasm` at `0x50000` and `test/usr.bas` typed | `USR` with two, one, and no words, rounded toward zero; a routine on all 16 values of the FPU's stack in an expression whose numbers wait, with a `USR` in its argument; -1 and the least word; a routine that breaks the rules of ABI.md, after which the expression, `PRINT`, and a `FOR` loop go on; the cursor that `CURSOR OFF` hid stays hidden; `No program`, a number that is no word, five numbers, a string, and no parentheses; 100 calls in a program, which print nothing, `USR` in a `DEF FN`, and `No program` trapped as 114. |
| `trap` | The ROM alone, with `test/trap.bas` typed | `ER`, `EL`, and `ERR$` before any error; each error that a program can come to, trapped once, with its number, its line, and its message, and `RESUME NEXT` after it: after `THEN`, a block `IF`, and a `DO`, in a `FOR` loop, which goes on, in a subroutine, whose `GOSUB` to no line is dropped, in a `FN` over lines, after which its caller goes on with its parameter set again, and in a `PROC`; `RESUME` after a fix, `RESUME N`, `ERR$` of 0 to 113, an error in the handler, `TRAP` alone, `RENUMBER` and `LIST` of the lines; `DS` and `DS$` before any failure, the failures with no card and no IP address, of a server and an offset that are not, and of a slot that is not, trapped, with the dump of the program's tokens, with the 0 after each string, which `BSAVE` leaves as they were, a failure with no `TRAP`, and `LOAD` and `RUN` of a program's text with no card, trapped; the `Bad subscript` of `INPUT`'s element, trapped, and a `RESUME` to no line in the handler, which stops the program; a handler that goes on with `GOTO` and a `TRAP`, and CTRL-C, which a `TRAP` does not take. |
| `type` | The ROM, with two cards and `test/type.in` typed | `TYPE` (#272): its pages and their keys; the ends of lines, long lines, TABs, and the bytes 0 to 255; a path, the slots, and the errors; the program and the folder kept; in a program, with a `WINDOW`, and with data files open; and the pages of `HELP`. |
| `snd` | The ROM, with `--step-time`, `--wav`, and `test/snd.bas` typed | The sound: `OPM`, `VOL`, and `SOUND` and their errors; a note's end by the statements of a loop, `SLEEP`, the wait for a key, and after `END`; `VOL` on a held note; `SOUND` alone; the lowest and highest notes; a note of `OPM`'s writes; and the silence of CTRL-C, an error, `NEW`, and `RUN`. `test/wav.py` shows the samples as the peak and frequency of each 50 ms. |
| `inst` | The ROM, with `--step-time`, `--wav`, and `test/inst.bas` typed | The instruments: `ENVELOPE`, `INSTRUMENT`, and `SOUND`'s instrument, and their errors, with arrays too small, of two dimensions, and of strings; the voices that they make, with every field at its largest; `NEW`, which sets the program's instruments back; a note of each instrument of the ROM; and a note after an `ENVELOPE` of its instrument. |
| `play` | The ROM, with `--step-time`, `--wav`, and `test/play.bas` typed | The music: `PLAY`, `TEMPO`, and `RPLAY`, and their errors, with letters that are no commands, numbers outside, a note outside the 8 octaves, and a ninth string; two voices that keep together at an `M`, in either case, timed; `U`, `X`, a dotted note, a sharp, a flat, and a rest, timed; `PLAY` alone; a `SOUND` that ends a voice's music, and one that sets its channel back to `U15`; an `M` that waits for a voice that `SOUND` alone ends; 200 notes, more than a queue holds, timed; and the lowest and the highest notes. |
| `loop` | The ROM, with `--step-time`, `--wav`, and `test/loop.bas` typed | The loops, the counts, and the effects: an `L` with no note or rest before it, a second `L` right after one, a `T` past 19, and a `SOUND` of instrument 20; `RPLAY`'s counts of the notes and rests to play; a loop, which goes on until music after it ends it at the end of its pass, timed; two voices that loop together at an `M`; `PLAY` alone and a `SOUND`, which end loops; the effects 16 to 19, and the noise on channel 7; a loop of 126 notes, which fills a voice and goes on, and loops of 127 and 200 notes, which are an `Illegal quantity`, trapped, and play once. |
| `sample` | The ROM, with `--step-time`, `--pcm-wav`, and `test/sample.bas` typed | The sample player: `SAMPLE` and `RSAMPLE`, and their errors, with numbers outside and the wrong arguments; a square wave of 8-bit samples, longer than the player's FIFO, which BASIC feeds, timed, with no underrun until its end; squares of 16-bit and of stereo samples; `SAMPLE` alone; a `SAMPLE` that replaces another; and one that plays on after `END`, which `RUN` stops. |
| `wav` | The ROM, with `--step-time`, `--pcm-wav`, and `test/wav.bas` typed, on a card with the files of `test/wav_card.py` | WAV files: one that is not there, one that is no WAV file, and ones of a rate below 1000, of floats, of 24 bits, and with no data, each an error; 8-bit mono longer than the FIFO, timed, with no underrun until its end; 8-bit stereo, 16-bit mono in a slot, and 16-bit stereo after another chunk, with `DIR` while it plays; 8-bit mono whose `fmt` chunk has an odd size, and so a pad byte; a file shorter than its data says; `SAMPLE` alone; `SAMPLE`s that replace one another, with no handle left open; an error that `TRAP` takes; and a file that plays on after `END`. |
| `snd_none` | The ROM alone, with `--no-sound` | The error `No sound` of `OPM`, `SOUND`, `VOL`, and `ENVELOPE`, typed and trapped. |
| `int` | The ROM alone, with `test/int.bas` typed | The names with `%`: a value cut toward zero, the largest and smallest word, and a value past them; `%` in a function's and a procedure's name; arrays with `%` of one and two dimensions, and their errors; `INPUT`, with a value past a word and a subscript outside, `GET`, `FOR`, `RCURSOR`, `READ`, `LOCAL`, and the parameters into them; `A`, `A%`, and `A$` side by side, `LIST`, and the layout of an array with `%` in memory. |
| `spr` | The ROM alone, with `test/spr.bas` typed | `MOVSPR`, `SPRITE`, `SPRCOLOR`, `SPRDEF`, and `SPRITE OFF`, each read back from the words of the block for video and the mode word; `SPRCHAR` with characters of the ROM and of the font RAM, in each column and row, those past column 3, a blank, and an empty string, read back from the bitmaps; their errors, which leave the words as they were; and a program whose `END` leaves its sprite shown. |
| `char` | The ROM, with `test/char.bas` typed | `CHAR` with `CHR$(0)` and `CHR$(13)`, the cursor left where it was, its colors, the columns and rows off the screen, and the last row, which does not scroll; `SCRCHR` and `SCRCOL`; `SCROLL` of a rectangle, whose colors move too, with what is around it, the cursor kept, one cell, and the last column; their errors and `LIST`. |
| `window` | The ROM, with `test/window.bas` typed | `WINDOW` (#227): a line past the right edge, the scroll of the window alone, the commas, `TAB`, `SPC`, `CHR$(9)`, and `CHR$(8)` in it, `CURSOR` and `INPUT` outside it, which leave its cursor alone, `CLS` of the window in a color, `WINDOW` alone, the end at `STOP` with no window after `CONT`, the end at `READY.`, the errors of the corners and the arguments, and `LIST`. The screen at the end is compared too. |
| `graphic` | The ROM, with `test/graphic.bas` typed | `GRAPHIC`, `DOT`, `RDOT`, and `PALETTE` in each mode, to the last row of the high-resolution mode, read back from the screen's words, the palette, and the mode word; `GRAPHIC 2, CLR`'s palette; the pixels off the picture; the sprites' bit and the attributes' kept; the text at `READY.`; their errors; a program that stops in the chunky mode, `CONT`, `END` in the bitmap mode, and `LIST`; a picture of the high-resolution mode, whose words below the text's stay through rows that scroll, `CLS`, a stop, `CONT`, and `GRAPHIC 3` again; an error that `TRAP` takes, which keeps the picture; and CTRL-C in a picture. |
| `font` | The ROM, with `test/font.bas` typed | `FONT CLR`, `FONT ON`, and `FONT OFF`, and `CHARDEF` of one, three, and all 32 rows, read back from the font RAM and the font base; their errors, which write no row; the character ROM after an error, `STOP`, `END`, CTRL-C, a program with no `END`, and one that ends in `NEW` or `CHANGE`; the font of the stop after `CONT` and `STEP`; an error that `TRAP` takes, which keeps the font; and a `FONT ON` typed, which stays. |
| `kw` | The ROM alone, with `test/kw.bas` typed | A keyword where a variable's name goes, named in its `Syntax error`, at the start of a statement, in a direct line and in a program, and in `FOR`, `NEXT`'s list, `READ`, `INPUT`, `DIM`, `GET`, `LET`, `RCURSOR`, a `DEF`'s parameters, and `LOCAL`; a number, a `+`, and an item of `DATA` that does not fit, which name none; and one trapped, as error 11. |
| `sfn` | The ROM alone, with `test/sfn.bas` typed | `STRING$`, `UPPER$`, `LOWER$`, `TRIM$`, and `STR$` with a width and decimals, rounded as C's `printf`, with 0.05 to one decimal, which is above the half in binary, their errors, `LIST` of them, and a loop under a low `HIMEM` whose sweeps come while they make their strings. |
| `swap` | The ROM, with `--step-time` and `test/swap.bas` typed | `+=` and `-=` of numbers, elements, and strings, `SWAP` of each, their errors, a sweep after `SWAP`, a loop of both under a low `HIMEM`, `LIST` of them, and `GETKEY`, typed ahead and with a wait, in which `ON FRAME`'s handler runs and CTRL-C breaks, after which `CONT` waits again. |
| `compile` | The ROM, with `--step-time` and `test/compile.bas` typed | `COMPILE` (#219): each kind of number, operator, and function, with up to four parameters, before and after it; the code's words and its steps; each error both ways under a `TRAP`; what does not compile; its own errors; `VARS`, after a new variable, an edit, `RENUMBER`, `CLR`, `HIMEM`, `RUN`, and `NEW`; the words that an edit gives back; `Out of memory`; and a loop of strings whose sweeps leave the code in its place. |
| `compile2` | The ROM, with `--step-time`, `--wav`, and `test/compile2.bas` typed | `COMPILE` of functions over lines: each statement, every form of `IF` and `DO`, as lines and compiled, with the variables that they set; each error in the middle of a function, with its line, the variables, and the parameter set back; `RESUME` and `RESUME NEXT`; what does not compile, with its line; calls from a function, a `FOR`, a `PROC`, an argument, and with 12 numbers pending; `COMPILE` in a `PROC` with a `LOCAL`; `ON FRAME`'s handler, which waits; a note that ends while the code runs; and CTRL-C in a loop without end. |
| `compile3` | The ROM, with `--step-time` and `test/compile3.bas` typed | `COMPILE` of `FOR`, arrays, `GOTO`, `PEEK`, `POKE`, `TI`, `KEY`, and `RND`, as lines and compiled: each sign of the step, a fraction, a limit passed before the loop, nested loops, and the variable after the loop; elements of one and two dimensions, with and without `%`, also after a new variable moved them, which drops the code; a `GOTO` back, on, out of loops, and into an `IF`, and a variable that one passes over; each error, with its line; what does not compile, with its line; the sieve, in less than a third of the steps; no room for the code, and for the table of the lines; and CTRL-C in a loop without end. |
| `compile4` | The ROM, with `--step-time` and `test/compile4.bas` typed | `COMPILE` of functions whose variables with `%` are words (#223): limits, steps, sums, and comparisons at the ends of a word, as lines and compiled; a `FOR` whose `STEP` is a variable with `%`, above 0, below, and 0, read once, and past a word up and down, and one whose `STEP` has no `%` (#241); each error, trapped, with the variables that it leaves, and `RESUME`; a `LOCAL` around the call, `PEEK` and `POKE`, the sieve in fewer steps, and CTRL-C in a loop without end. |
| `compile5` | The ROM, with `--step-time` and `test/compile5.bas` typed | `COMPILE` of procedures (#231): `ENDPROC` in an `IF`, a `DO`, and a `FOR`, and `LOCAL` with and without `%`, also after an assignment, as lines and compiled; an error, trapped, with `RESUME` and `RESUME NEXT`, and the parameter and the `LOCAL` set back; calls from a function, a `FOR`, and an expression; what does not compile, with its line; a procedure in fewer steps; and CTRL-C in a loop without end, with the `LOCAL` set back. |
| `wadd` | The ROM, with `--step-time` and `test/wadd.bas` typed | `WADD` and `ROR` (#224): sums past a word, counts of 0, 32, 64, and below 0, rounding, their errors, and `LIST`; `PACK` and `UNPACK$` (#225): strings of 0 to 5 characters, a position at and past the end, the characters 0, 128, and 255, the largest and the smallest word, the round trip both ways, and their errors; SHA-256 of `abc`, as lines and compiled, which must take less than a tenth of the steps; and expressions whose operands wait on the stack or go through the FPU, and errors, as lines and compiled. |
| `page` | The ROM, with `--step-time` and `test/page.bas` typed | The pages of `LIST`: lines of one and two rows, and of 80 characters, an empty line before a section at the end of a page, the space bar, RETURN, Q, and another key, a list that fits, and no wait in a program |
| `joy` | The ROM, with `--step-time`, the switches of `test/joy.keys`, and `test/joy.bas` typed | `JOY` (#277): each switch of both joysticks, two at once, and a program that moves with them, the same compiled, and the errors |
| `mulh` | The ROM, with `--step-time` and `test/mulh.bas` typed | `MULH` and `SAR` (#279): products at the ends of a word, counts of 0, 31, and more, rounding, their errors, and `LIST`; sums that pass a word and come back, also in a subscript and in the limit of a `FOR`, the sign of the smallest word, shifts by a variable, a count below 0, and which error comes first, as lines and compiled; and a loop of an MP3 decoder, which must take less than a twelfth of the steps. |
| `fixed` | The ROM, with `--step-time` and `test/fixed.bas` typed | `COMPILE` of the elements of arrays at their place (#279), as lines and compiled: subscripts that are constants, a variable plus or minus one, an element, and one that changes in its loop, doubles, and two dimensions; each error in a loop under a `TRAP`, which reads the variables after it; a name that a typed line makes, which drops the code with an array's place and no other; a `DIM` after the `COMPILE`; and an edit, which drops all. |
| `regs` | The ROM, with `--step-time` and `test/regs.bas` typed | `COMPILE` with variables in registers (#279), as lines and compiled: more variables than registers; elements before and after their subscript changes, and after an `IF`; a `LOCAL` before a loop; a limit and a step of variables; products of products; `RDOT`; and each error in a loop, with its line and the variables after it. |
| `ports` | The ROM, with `--step-time` and `test/ports.bas` typed | `COMPILE` with `PEEK` and `POKE` of the I/O page (#279), as lines and compiled: a register that counts its reads, which each `PEEK` must read once, also where a sum passes a word after it; the errors; `PEEK` in an expression of doubles, in a limit, and in a subscript; addresses that are no constant; and the loop that plays sound, in less than 30 steps a sample. |
| `heap` | The ROM alone, with `test/heap.bas` typed | The room above a pinned block (#239): 41 strings of 200 characters, a channel of TCP below them, and the strings assigned again four times, then the channel closed, a function compiled below them, and the strings again, with `FRE` the same after each round. The holes (#257), which a second program finds with `PEEK`: strings below two channels that go into the longer of the holes above them; a channel that closes and listens again, with strings below it, which takes its room again; a channel that fits no hole, which goes below the strings that the sweep moved into the hole first; and a channel that fits a hole once the sweep moved the string above it into a hole higher up. |
| `arr` | The ROM alone, with `test/arr.bas` typed | `DIM`, the elements, their errors, `LET`, `INPUT`, and `GET` of an element, `INPUT` of an element outside, `CLR` and an edit with arrays, `HIMEM` read and set, too low and too high, and below the arrays, which its `CLR` frees, the layout of an array in memory, and `LOAD` below and above `HIMEM`, in a line and in a program. |
| `load` | The ROM, with 128K words of RAM, as on the MEGA65 | `LOAD` with the monitor's `build/hello.bin` pasted: CR LF and LF line ends, tabs, blank lines, skipped lines, a line too long, blanks after a line's 76 characters, a DEL that takes back the key after them, an address given twice, and CTRL-C. Then `SYS 0x40000` runs it. |
| `load_64k` | The ROM, with 64K words, as on the Nexys4DDR | `HIMEM`, a line at `0x40000`, `LOAD` at the ends of that RAM's range, with the addresses that it skips, and its `NEW` after a word at `0x40000`, but not after one above a lower `HIMEM`. |
| `arr_64k`, `prog_64k`, `str_64k`, `int_64k`, `trap_64k`, `proc_64k`, `pack_64k`, `swap_64k`, `sfn_64k`, and `compile_64k` | As the test of that name, with 64K words, as on the Nexys4DDR | The same input. The program is at `0x40000` there too, and its RAM ends lower. The expected file has only the lines that differ from the other test's: `HIMEM`, `FRE`, and the like. `niceemu`'s memory does not repeat, so `make hwtest` and `make cosimtest` check the RAM under the ROM. |
| `load_emu` | The ROM, with `0xFFFFFF9E` reading 0, as in `niceemu` | `LOAD` up to the screen. |
| `files` | The ROM, with `--step-time` and a copy of the card without partitions, with the files of `test/files_card.py`, and `test/files.in` typed | `SAVE "NAME"` and `LOAD "NAME"` of a program with each kind of token, and of one with letters of ISO 8859-1, and `RUN "NAME"`; a file written on a PC, with CR LF, lower case, a TAB, and lines of blanks; the lines that end a load: one without a number, one with too many tokens, one too long, and one with the byte `0x9F`, with the lines before them kept; a file that is not there, to `LOAD` and to `RUN`, which keep the program; a name with a dot, an empty program, `RUN "HELLO.BIN"`, a `SLOT` with no card, one that the board does not have, and slot 0 again for `LOAD`, `SAVE`, `BSAVE`, and `DELETE`, a program that runs the next, and the failures of the files as errors: `BSAVE` to a slot with no card, and `LOAD` and `DELETE` of a file that is not there, trapped, a failure with no `TRAP`, `LOAD` and `RUN` of a program's text that is not there, trapped, with the program kept, a `LOAD` whose first line that is not blank has no number, trapped too, and a `LOAD` that fails after the file's first line with a number, which a `TRAP` does not take; and a program with an indent saved and loaded again, with a line of 257 characters in the file. Its output ends with `fsck.fat` on the card, and the files that it wrote, as `od -c` shows them. |
| `dir` | The ROM, with a copy of the card without partitions, with the files of `test/dir_card.py`, and `test/dir.bas` typed | The colors of `DIR`, read back from the screen's words: a folder whose name ends in `.BAS`, each extension with a color, in either case, names with none, and one with a row of its own; with `LISTO 1`, with a background of a kind's color, and the color after a `DIR`; the order of the names, with the folders first, also in a folder with more of them than one pass sorts, with names of 200 characters and two that `DIR` shows alike; a folder that is not there; and CTRL-C typed ahead, which ends the listing of the large folder after its first pass. |
| `data` | The ROM, with a copy of the card without partitions, with the files of `test/data_card.py`, in slot 0, a card with 3 clusters free in slot 1, and `test/data.in` typed | The data files: `PRINT#` with `;`, read back with `LINE INPUT#` and `EOF`; files with CR LF, LF, and CR, a line of 300 characters, one of 256, and lines of 255, each one line; every byte with `PRINT#` and `CHR$`, and with `BGET`; `BGET` of 1 to 4 bytes, and past the end; `SEEK#` back, on, into the buffer and past it, to the end, and past it, before `LINE INPUT#` too; `LOF` of channels to read and to write, before and after their buffer is written; `DIR$` of folders, long names, an empty folder, and one that is not there, with `LOF(0)`; `PRINT#`'s `,`, `TAB`, and `SPC`, past column 80 too; `APPEND#` to a file and to a new one, with `LOF`; `BPUT#` of 1 to 4 bytes; `GET#` to the end; `INPUT#` of numbers and strings, over an empty line, with items left, `File data`, and past the end; `DIR$`'s patterns; the slots of `DOPEN#` and `DIR$`, which close the other channel; the errors, trapped, among them `File error 23` with both handles taken; the `Syntax error`s; `LIST`; the closes of an error, `END`, `CLR`, `NEW`, `RUN`, CTRL-C, and a mount, and `STOP` and `CONT`, which keep the channel; and a full card. Its output ends with `fsck.fat` on both cards, and the files that it wrote. |
| `cd` | The ROM, with `--step-time`, a copy of the card with folders, `path.img`, in slot 0, a card whose `GAMES` is a file, `cwd.img`, in slot 1, and `test/cd.in` typed | The current folder (#217): `CD` alone, `CD` down, up, to `/`, by a path with a `/` at its end, by a long name, and by a string expression; `DIR`, `DIR "OLD"`, and `DIR "/"` with their headers; `LOAD`, `SAVE`, `RUN`, `BSAVE`, and `DELETE` by plain names, and by `/NAME`; a `..` in a path, and `CD ".."` in `NICE`, `File error 20`; the `Syntax error`s, and `CDX` as a name; a program with `DOPEN#`, `APPEND#`, and `DIR$` in the folder, which stays after `END`, `NEW`, `CLR`, and `RUN`; the errors 21, 22, and 20, trapped, which keep the folder; `File error 33` on the card without the folder, with `DIR "/"` and `CD "/"` working; `DIR 0` and `LOAD "NAME", 0`, which set `NICE`, and `DIR 5`, which keeps the folder; and `SYS 0`, after which `CD` is `NICE`. Its output ends with `fsck.fat` on the card, and what the card holds that the image did not. |
| `enter` | The ROM, with `--step-time`, a copy of the card with folders, `path.img`, in slot 0, one of the card without partitions in slot 1, both with the files of `test/enter_card.py`, and `test/enter.in` typed | `LOAD` and `RUN` of a path, which go into its folder (#218): `LOAD "GAMES/X"`, after which `SAVE "X"` writes the file of `GAMES`; `LOAD "/X"`, which goes into `NICE`; `RUN "GAMES/X"` twice, the second `File error 21`, and `RUN "/GAMES/X"` twice; a file that is not there, and `LOAD "GAMES/R.BIN"`, which keep the folder, in a program too; `RUN "GAMES/P.BIN"`, and a `LOAD` that ends at a line without a number, which go into it; `SAVE`, `BSAVE`, `DIR`, `DOPEN#`, `DIR$`, and `DELETE` of a path, which keep it; a folder whose path would pass 255 characters, `File error 20`, of a `RUN` that a `TRAP` takes, whose line `LIST` shows whole, and of a `LOAD`; a `SLOT`; and `LOAD "/GAMES/X"` on a card without the current folder. Its output ends with `fsck.fat` on the card, and its two programs `X.BAS`. |
| `time` | The ROM, with `--step-time` and a copy of the card without partitions | `TIME` not set, set, and shown; dates that are not, such as leap days of years without one, fields of one digit, month 0, day 0, letters, wrong separators, and 2106, and the clock left alone after them; the edges that are, 2000-02-29, 2100-03-01, 2104-02-29, 2^31 seconds, 2105-12-31, the last day of a leap year, and blanks in the quotes; and the dates of `SAVE`, from the clock and while it is not set or before 1980, which `mdir` shows. |

`time` runs with `--step-time`, so that the clock starts at 0, not
set, and counts the same each time, and the files that it writes while
the clock is not set have the fixed date, 2026-01-01 at 00:00:00. It
writes to a fresh copy of the monitor's `super.img`, and its output ends
with what the card holds that the image did not, from the monitor's
`test/fat_tool.py diff`, with the times as `**`, as the clock's seconds
count steps, and the order of the sector writes, from a second run with
`-t` and `test/fat_tool.py order`.

The comments above each input in the Makefile say what each keystroke
tests. The expected files were checked by hand: after a change that
alters an expected output, check the new output the same way before you
copy it from `build/` to `test/`. `cmds` shows the addresses of the
dispatch table, which change with the monitor's code.

`make -C basic ecma55`, or `make ecma55` at the top, runs the ECMA-55
conformance suite, NBS SP 500-70, apart from `make test`, as it needs
the network once. `test/ecma55.py` fetches bas55 2.0's 208 programs
into `build/ecma55` the first time, and checks the tarball's SHA-256.
It types each program after a `NEW`, runs it, and writes one line of
`build/ecma55.out` for it: `same`, when the output is bas55's but for
blanks and the digits of numbers, `differs`, `failed`, when it printed
its own `TEST FAILED`, `error:` and BASIC's error, `refused:` and a
line that BASIC did not take, or `noend`, when it waits for `INPUT`,
with `; bas55 stops` after it when bas55 reports an error. It compares
the lines with `test/ecma55.expected`, and prints those that changed.

`make -C basic tcpsoak`, or `make tcpsoak` at the top, runs the soak
test of TCP's channels, `test/tcpsoak.py`, apart from `make test`, as
it takes about half a minute. Its program is an echo server on three
channels of one port. The peer of `tools/lib/tcppeer.py` makes `CONNS`
connections, 2000 by default, in phases of one caller at a time and of
up to four at once. Each sends lines of its own, and ends with its FIN,
a reset, or a line that asks BASIC to close first. The program keeps
40 strings that change between the connections. After each `TCP
LISTEN`, it checks with `PEEK` that no two channels have one handle,
and that each handle that the monitor has in use is in the block of
one open channel. The test checks that each connection got back its
own bytes, that `FRE(0)` does not fall, and that the holes of the
heap after a sweep stay small, both their median and the most that
they were. `SEED` chooses the connections, 1 by default. It caught the
bugs of #237, #239, #243, and #257 on the ROMs from before their fixes,
and `tools/release.py` runs it.

## Its words

BASIC's image is in two parts: `0x2800`–`0x7FFF`, 22528 words, and, in the
MEGA65's ROM alone, the compiler at `0xE000`–`0xFFFF`, 8192 words, of which the
table of the ROM in [monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words)
has those in use and those free. These are its words, by the source
they come from, in the order that the Makefile joins them. The column
"Text" counts the words of the texts, which are part of "Words", packed
four characters a word with `.ASCII_B`. `common.nasm`, `monlib.nasm`,
and `mon.nasm` are BASIC's copies of the monitor's files, the last two
of the parts that it calls, the words of `build/basic_help.nasm` are
all text, the encoded lines of `HELP` and their pairs, and the version
is that of the tests, `V9.9`. `make -C monitor test` checks the
table, and `make romsize` writes it again.

<!-- romsize basic -->
| Source | What it is | Words | Text |
|---|---|---:|---:|
| `basic.nasm` | The vectors, the header, the main loop, the scanner, the keywords, the messages, and the decoder of `HELP`'s lines | 1077 | 321 |
| `basic_expr.nasm` | The numbers: the tokenizer, the expressions, the functions, the variables, the errors, `PRINT`, `LET`, and `POKE` | 1741 | 39 |
| `basic_prog.nasm` | The programs: the lines, `LIST`, `RUN`, the jumps, the loops, the break key, `INPUT`, `GET`, the arrays, and `HIMEM` | 1943 | 52 |
| `basic_cmd.nasm` | The routines of the statements that were the commands | 1574 | 316 |
| `basic_net.nasm` | `DHCP`, `NTP`, TFTP, `HTTP$`, `URL$`, UDP, and TCP | 2155 | 329 |
| `basic_time.nasm` | `TIME`, and the clock's side of `NTP` | 192 | 44 |
| `basic_dis.nasm` | The disassembler of `DIS` | 963 | 83 |
| `basic_edit.nasm` | The screen editor, `AUTO`, `RENUMBER`, `FIND`, and `CHANGE` | 1164 | 5 |
| `basic_str.nasm` | The strings: the heap, its sweep, the functions of strings, `DATA`, `READ`, and `TIME$` | 1378 | 11 |
| `basic_struct.nasm` | The structure: `ON ... GOTO`, `ON ... GOSUB`, `DEF FN`, `DEF PROC`, `LOCAL`, `DO`, `LOOP`, `EXIT`, and the block `IF` | 949 | 49 |
| `basic_mach.nasm` | The machine: `TI`, `SLEEP`, `FOREGROUND`, `BACKGROUND`, `CURSOR`, `RCURSOR`, `CHAR`, `USR`, and the sprites | 1247 | 11 |
| `basic_trap.nasm` | The errors in a program: `TRAP`, `RESUME`, `ER`, `EL`, and `ERR$`, and the failures, with `DS` and `DS$` | 500 | 20 |
| `basic_snd.nasm` | The sound: `OPM`, `SOUND`, `VOL`, `ENVELOPE`, `INSTRUMENT`, `PLAY`, `TEMPO`, `RPLAY`, `SAMPLE`, `RSAMPLE`, and the tick | 1950 | 14 |
| `basic_file.nasm` | The data files: `DOPEN#`, `APPEND#`, `DCLOSE`, `PRINT#`, `INPUT#`, `LINE INPUT#`, `GET#`, `BPUT#`, `SEEK#`, `BGET`, `EOF`, `LOF`, and `DIR$` | 795 | 22 |
| `basic_dbg.nasm` | The debugger: `TRACE`, `STEP`, the line shown at a stop, `BREAK`, `VARS`, `WHERE`, and `PROFILE` | 927 | 19 |
| `common.nasm` | What the images share: texts, IP addresses, and dates | 152 | 3 |
| `monlib.nasm` | The routines that programs join, in BASIC's image without `_io_gets` | 87 | 0 |
| `mon.nasm` | Of the stubs of the entries, that of `mon_putc` alone | 1 | 0 |
| `build/basic_help.nasm` | The lines of `HELP`, encoded by pairs from `help.txt` | 1637 | 1637 |
| `build/basic_folder.nasm` | The texts with the folder's name: `DIR`'s, and the error of a card without it | 14 | 14 |
| `build/version_test.nasm` | The version in the banner, the tests' `V9.9` | 2 | 2 |
| `basic_comp.nasm` | The compiler, `COMPILE`, the image's second part, in the MEGA65's ROM alone | 2859 | 0 |
| In all | | 23307 | 2991 |
<!-- /romsize basic -->
