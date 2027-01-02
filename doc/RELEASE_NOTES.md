# Release notes

The releases of NiceMonMEGA65, newest first: the versions from `V1.0` on,
and the release candidates `RC02` to `RC06` before them. Each section lists
the changes since the one before that a user of the bitstreams, the boards,
or the tools can see. The git log has the full story, and
[nice_cpu's release notes](https://github.com/MJoergen/nice_cpu/blob/main/RELEASE_NOTES.md) have the changes to
the cores, the emulator, and the tools that come with the submodule.

From `V1.0` on, a release here has the name of the nice_cpu tag it pins,
and a release that leaves the submodule alone adds a third number:
`V1.0.1` and `V1.0.2` pin `V1.0` ([RELEASE.md](RELEASE.md#version-names)).
The release candidates pinned these:

| NiceMonMEGA65 | nice_cpu |
|---|---|
| `RC06` | `RC06` |
| `RC05` | `RC05` |
| `RC04` | `RC04` |
| `RC02` | `4cd869e`, a commit before nice_cpu's `RC02` |

nice_cpu's `RC01` and `RC03` have no tag here.

## V4.2 (unreleased)

**Upgrade notes.**

- On the MEGA65, a write to the screen's mode word at `0xFFFFFF87` with
  bit 10 and a mode that the board has, such as `0x403`, keeps the value,
  where it wrote 0. A program that wrote one to get the text writes 0
  instead ([#280](https://github.com/MJoergen/NiceMonMEGA65/issues/280)).
- On the MEGA65, bits 27..14 of a sprite's control word are kept, and give
  it a width and a height, where they read 0. A program that wrote other
  bits there writes 0 instead
  ([#281](https://github.com/MJoergen/NiceMonMEGA65/issues/281)).
- BASIC starts with `LISTO 7`, where it started with `LISTO 3`, so `LIST`
  shows an empty line before each section of a program, and `SAVE` writes
  these lines too, which `LOAD` passes over. `LISTO 3` lists and saves as
  before ([basic/README.md](../basic/README.md#how-listings-look)).
- On the MEGA65's keyboard, SHIFT with `=` types `_`, where it typed `}`.
  `}` is MEGA with `;`, and `{` is MEGA with `:`, or SHIFT with `0` as
  before, all as on the MEGA65 itself
  ([SYSTEM.md](SYSTEM.md#the-keyboard)).
- `LIST`, typed at `READY.`, waits for a key after each page, so a script
  that types `LIST` of a long program sends blanks for the pages, or Q.
- `JOY` is a new keyword of BASIC, so a saved program with a variable or
  an array of this name gets a `Syntax error`.

**New.**

- BASIC's `LIST` stops after each page, as `HELP` and `TYPE` do: the
  space bar shows the next page, RETURN the next line, and Q ends it
  ([basic/README.md](../basic/README.md#the-statements)). In a program it
  does not wait.
- The MEGA65's two joystick ports are at `0xFFFC0010` and `11`, with the
  signature "JOYS" at `0xFFFC0012`
  ([SYSTEM.md](SYSTEM.md#the-joysticks),
  [#277](https://github.com/MJoergen/NiceMonMEGA65/issues/277)).
  BASIC's `JOY(N)` reads joystick 1 or 2
  ([basic/README.md](../basic/README.md#the-joysticks)). On the
  Nexys4DDR, which has no joystick ports, both read 0.
- On the MEGA65, each row of the high-resolution mode may have 16 colors
  of its own, among 256, with bit 10 of the mode word and a table at
  `0xFFFD3000` ([SYSTEM.md](SYSTEM.md#the-high-resolution-mode),
  [#280](https://github.com/MJoergen/NiceMonMEGA65/issues/280)).
- On the MEGA65, a sprite may have any width and height, 1 to 127 columns
  and rows of the grid ([SYSTEM.md](SYSTEM.md#the-sprites),
  [#281](https://github.com/MJoergen/NiceMonMEGA65/issues/281)).

**Changed.**

- nice_cpu is at `V4.2`. Its emulator is about twice as fast, and has two
  joysticks, the game controllers of its window.
- `tools/screenshot.py` and `nicemon.py view` draw sprites of any width
  and height, and the palettes of the rows, as the emulator of `V4.2`
  does.

## V4.1.1 (2027-01-02)

**Upgrade notes.**

- `MULH` and `SAR` are new keywords of BASIC, so a saved program with a
  variable or an array of such a name gets a `Syntax error`.
- On the Nexys4DDR, `COMPILE` does nothing now, as its ROM has no room
  for the compiler. Programs give the same results, and run as their lines.
- BASIC's file for a card has the compiler as a second part. The monitor of
  `V4.1` and before refuses `BASIC-V4.1.1.ROM` and runs its own BASIC, so
  the file needs a core from `V4.1.1` on. The older files still load.
- A typed line that makes a new variable now drops compiled code that uses
  an array, as an edit does, until the next `COMPILE`. A program's lines
  never do.
- An SSH connection to a peer with no strict key exchange fails with the
  new `DS` 88, `No strict SSH key exchange`, and no longer with 83. A
  program that compares `DS` with 81 to 87 for the failures of SSH must
  take 88 too. In C and assembly the error is `MON_E_SSHSTRICT`, -79.
  A card's BASIC of `V4.1` or before does not know it: there `TCPSTATE` is
  -79 then, with no error
  ([#278](https://github.com/MJoergen/NiceMonMEGA65/issues/278)).
- A listening channel with SSH is in state 1, no longer 6, while a client's
  TCP connection is half open. A program that waits for a client with
  `LOOP UNTIL S <> 5 AND S <> 6` must take 1 as well, and so must one that
  takes every state but 2, 5, and 6 for the session's end. One in C that
  waits on `mon_ssh_state` must take `MON_TCP_CONNECTING`
  ([#282](https://github.com/MJoergen/NiceMonMEGA65/issues/282)).

**New.**

- BASIC's `MULH(A, B)` is the high word of the product of two words, for
  numbers in fixed point, and `SAR(X, N)` shifts a word right and keeps
  its sign ([basic/README.md](../basic/README.md#numbers)).
- `COMPILE` computes `+` and `-` at any place in an expression of whole
  numbers, and `<<` and `>>` by a variable, with the processor and not
  the FPU ([basic/README.md](../basic/README.md#the-speed-of-compiled-code)).
- Compiled code is faster with the elements of arrays whose `DIM` comes
  before the `COMPILE`, and a game of `gomoku.bas` against itself takes
  6 seconds on the MEGA65 R6, where it took 7.6.
- Compiled code keeps the seven variables with `%` that a function uses
  most in the processor's registers, and checks a subscript once until it
  changes. Statements on these take 1 to 7 cycles of the clock, where they
  took 13 to 47, and the sieve of `sieve.bas` 9 ms on the R6, where it took
  26 ([basic/README.md](../basic/README.md#the-speed-of-compiled-code)).
- `GET#N, A%(I), C%` reads up to `C%` bytes of a file into an array, one in
  each element, and sets `C%` to those read
  ([basic/README.md](../basic/README.md#data-files)).
- A compiled function with `PEEK` or `POKE` of a constant address in the
  I/O page, as `POKE 0xFFFFFF0A, A%`, which plays a sample, keeps its
  variables with `%` in registers too.

**Fixed.**

- `HELP` had no line for `DIV`, `MOD`, `AND`, `OR`, `XOR`, and `NOT`, nor
  for `SPC`. It has three more lines: one for `TAB(N)` and `SPC(N)` of
  `PRINT`, one for `DIV` and `MOD`, and one for the other four.
- `TCPSTATE`, and the monitor's `ssh_state`, gave 6 for a listening channel
  with SSH from the client's first packet on, so a program took a peer that
  never finished connecting for a client. It is 1 until TCP is connected, as
  without SSH
  ([#282](https://github.com/MJoergen/NiceMonMEGA65/issues/282)).

## V4.1 (2026-12-30)

**Upgrade notes.**

- `TCP CLOSE#N` on a channel with SSH no longer waits for the client:
  the channel is in state 4 until a later `TCPSTATE` finds it closed, as
  on a channel without SSH. A program that listens again on the channel
  must first wait for `TCPSTATE` 0, where the wait of up to 3 seconds
  mostly did that for it. So must a program that goes on with `RUN`,
  `RUN "NAME"`, `CLR`, `NEW`, or `SYS` after its `TCP CLOSE`, as they
  reset the channel at once, and the client may lose the last output. A
  program that ends after its `TCP CLOSE` needs no change: `END`, the
  end of a program, and the end of a typed line go on with the close,
  for up to 3 seconds
  ([#271](https://github.com/MJoergen/NiceMonMEGA65/issues/271)).
- `TYPE` is a new keyword of BASIC, so a saved program with a variable of
  that name gets a `Syntax error`
  ([#272](https://github.com/MJoergen/NiceMonMEGA65/issues/272)).
- On the MEGA65, a write of 3 to the screen's mode word at `0xFFFFFF87`
  keeps 3, and so do `0x103`, `0x203`, and `0x303`, where they wrote 0.
  A program that wrote one of them to get the text writes 0 instead
  ([#255](https://github.com/MJoergen/NiceMonMEGA65/issues/255)).

**New.**

- The MEGA65 has the high-resolution mode of nice_cpu's `V4.1`, 640×512
  pixels of 16 colors: mode 3 of the mode word at `0xFFFFFF87`, with its
  picture at `0xFFFF0000`–`9FFF`. BASIC shows it with `GRAPHIC 3`, and
  `DOT` and `RDOT` set and read its pixels. `tools/screenshot.py` and
  `nicemon.py view` draw it. The picture takes the memory of the rows
  that have left the screen, so there are none to scroll back to after
  it. The mode is in the core: with `BASIC-V4.1.ROM` on a core of
  `V4.0.2`, `GRAPHIC 3` is the error `No graphics`. The Nexys4DDR does
  not have the mode
  ([#255](https://github.com/MJoergen/NiceMonMEGA65/issues/255)).
- `nicemon.py sd rmdir GAMES`, and `make sdcard CMD="rmdir GAMES"`,
  delete an empty folder inside `NICE` on the board's SD card.
- `TYPE "NAME"` shows a text file of the SD card, such as a BASIC program,
  a page at a time, and loads nothing: the space bar shows the next page,
  RETURN the next row, and Q ends it
  ([#272](https://github.com/MJoergen/NiceMonMEGA65/issues/272)).
- `DIS "NAME"` disassembles a `.bin` file of the SD card, a page at a
  time, and loads nothing. `DIS "NAME", A, N` shows `N` instructions from
  the address `A`
  ([#273](https://github.com/MJoergen/NiceMonMEGA65/issues/273)).
- `HELP`, typed at `READY.`, stops after each page too, with the same
  keys. A host that types `HELP` over the link must send them
  ([#272](https://github.com/MJoergen/NiceMonMEGA65/issues/272)).
- `examples_basic/hex.bas` plays Hex on a board of 11 by 11 hexagons, for
  two players, a player against the computer, or the computer against
  itself, with the swap of the first stone
  ([examples_basic/README.md](../examples_basic/README.md#hex-in-basic)).
- The large digits of the clock in the weather displays, `weather.bas`
  and `weather.bin`, are smoother: 10×14 dots, where they were 5×7 in
  the same size. The programs draw them in the font RAM.
- `examples_basic/tennis.bas` plays online across the Internet too: one
  player forwards UDP port 6510 to the board and presses O, and the other
  presses J and types the address
  ([Playing across the Internet](../examples_basic/README.md#playing-across-the-internet)).

**Changed.**

- nice_cpu is at `V4.1`.
- BASIC's `DIR` of the SD card lists the folders first and then the
  files, each in alphabetical order, in either case, instead of the
  order of the folder, and so do
  `nicemon.py sd ls` and `make sdcard CMD=ls`. `DIR$` still gives them in
  the order of the folder. `DIR` reads a folder of more than about 40
  names once for each 40 names or so, so a folder of thousands of names
  takes much longer than it did, and CTRL-C stops the listing between
  two reads.
- The text is a white with a little less blue, `FOREGROUND 15, 15, 12`,
  where it was the full white of `FOREGROUND 1`, so that it is easier on
  the eyes at night. `FOREGROUND 1` gives the full white, as before.
- `examples_basic/weather.bas` shows the weather of Hundested, where it
  showed Copenhagen's. Its line 90 names the place.

**Fixed.**

- A BASIC program that served several clients of SSH stood still for up
  to 3 seconds when one of them did not close its side of the
  connection: in `TCP CLOSE#N`, and in the `TCPSTATE`, `TCP$`, or
  `TCP SEND` that met a failed session, such as a bad packet from a
  caller who had not logged in. `TCP CLOSE` of every channel waited for
  each in turn. None of them waits now
  ([#271](https://github.com/MJoergen/NiceMonMEGA65/issues/271)).
- Twelve lines of `HELP` ran past the last column of the screen, or
  ended in it, which left an empty row after each. They are shorter
  now.
- `TCP OPEN` with `SSH` told the host a terminal of 80 columns and 28
  rows. It tells the screen's size now, 80 by 32.

## V4.0.2 (2026-12-29)

**Upgrade notes.**

- `SSH`, `TCPUSER$`, `TCPCOLS`, `TCPROWS`, `SSHKEY$`, and `TCPKEY$` are new
  keywords of BASIC, so a saved program with a variable of one of those
  names gets a `Syntax error`
  ([#245](https://github.com/MJoergen/NiceMonMEGA65/issues/245)).
- `IP$`, `MAC$`, and `SPRCHAR` are new keywords of BASIC too, with the
  same effect on a variable of one of those names
  ([#265](https://github.com/MJoergen/NiceMonMEGA65/issues/265)).
- `FONT` and `CHARDEF` are new keywords of BASIC as well, with the same
  effect. When a program ends or stops, BASIC now shows the character
  ROM, where a program that wrote the font base with `POKE` left its own
  font on the screen
  ([#270](https://github.com/MJoergen/NiceMonMEGA65/issues/270)).
- `BASIC-V4.0.2.ROM` calls the monitor's new entries, so it needs a core
  of V4.0.2: an older core passes over it and runs its own BASIC. A
  card's `BASIC-V4.0.1.ROM` replaces the BASIC of a core of V4.0.2, and
  knows no SSH: replace it, or delete it.
- `HTTP$` follows a redirect, where it failed with `HTTP status 301`
  before. Its `User-Agent` is `NiceMon/` and the version, where it was
  `NiceMon-BASIC/`, and it needs 866 words of the heap while it runs,
  where it needed 226
  ([#247](https://github.com/MJoergen/NiceMonMEGA65/issues/247)).
- `weather.bin` needs a core of V4.0.2, as it calls the monitor's new HTTP
  client.

**New.**

- A BASIC program on the MEGA65 serves clients of SSH, such as OpenSSH's
  `ssh` and PuTTY: `TCP LISTEN#N, P, SSH` listens for one, and the TCP
  statements then work on its channel, encrypted, on up to 4 channels at
  once. `TCPSTATE` is 6 until the client's shell is open. `TCPUSER$`
  gives the name that the client logged in with, `TCPCOLS` and `TCPROWS`
  the size of its terminal, and `SSHKEY$` the fingerprint of the board's
  host key. The key is a file of `ssh-keygen -t ed25519` on the card, as
  `NICE/SSH/HOSTKEY`. Every client gets in with no password, so a program
  that wants one asks for it. The failures are `DS` 81 to 85, such as `No
  SSH host key`. A client needs strict key exchange, as OpenSSH has since
  9.6 and PuTTY since 0.80. A program in C or assembly reaches the server
  through the monitor's new entries 63 to 69, table 1.14, and its pieces,
  SHA-512 and Ed25519's signature, through 70 to 72, and Ed25519's check
  through 79, table 1.16. The Nexys4DDR has no SSH server
  ([#245](https://github.com/MJoergen/NiceMonMEGA65/issues/245)).
- A BASIC program calls a host of SSH, such as another board:
  `TCP OPEN#N, "USER@HOST", P, SSH`. `TCPKEY$` gives the fingerprint of
  the host's key, which the program compares with the one it knows. The
  login has no password, which this system's server takes, and OpenSSH's
  `sshd` refuses. The new failures are `DS` 86 and 87. It works on the
  Nexys4DDR too, with the new file `SSH-V4.0.2.BIN` on the card as
  `NICE/SSH.BIN`, which the program loads below `HIMEM`. `DS` 70 now reads
  `No TLS or SSH on this board`. A program in C or assembly uses the
  monitor's new entries 77, `ssh_connect`, and 78, `ssh_image`
  ([#250](https://github.com/MJoergen/NiceMonMEGA65/issues/250)).
- The monitor has an HTTP client, for BASIC and for programs in C and
  assembly: the new entries 73 to 76, table 1.15, `http_open` to
  `http_close`, fetch a URL of `http://`, or on the MEGA65 of `https://`,
  follow up to 5 redirects, take a body in chunks, and give it in pieces
  of any size. BASIC's `HTTP$` is built on it, so it fetches a page that
  moved, such as to `https://`. The weather display `weather.bin` is too,
  so it follows wttr.in to HTTPS, and takes `https://` in its `server`
  setting. [HTTP.md](HTTP.md) has the design
  ([#247](https://github.com/MJoergen/NiceMonMEGA65/issues/247)).
- The release has the ROM as a file, `rom_test-V4.0.2.bin`, so that
  another repository can test a program for the monitor in `niceemu`,
  its files on a card's image among them, with no checkout of this one.
  [PROGRAMMING.md](PROGRAMMING.md#programs-under-the-monitor) says how. It is not for
  a board
  ([#252](https://github.com/MJoergen/NiceMonMEGA65/issues/252)).
- `examples_basic/billiard.bas` is a billiard table for the MEGA65, with
  16 balls and physics alone, a port of a game in Ruby. The cursor keys
  turn the aim, and SPACE, held and released, shoots
  ([#259](https://github.com/MJoergen/NiceMonMEGA65/issues/259)).
- BASIC's `IP$` gives the board's IP address as text, such as
  `192.168.1.65`, and `0.0.0.0` while it has none, and `MAC$` its MAC
  address, such as `02:4E:49:43:45:06`, so a program needs no `PEEK`
  for them: `IF IP$ = "0.0.0.0" THEN DHCP`. `SPRCHAR B, C, R, A$ [, I]`
  writes text into a sprite's bitmap, in the size of the text on the
  screen, 2 rows of 4 characters to a bitmap, for a score that moves
  with a sprite, or a line of text that scrolls by the pixel.
  `examples_basic/weather.bas` now has no `PEEK` and no `POKE`: its
  ticker is written with `SPRCHAR` and moved with `MOVSPR`. It needs
  V4.0.2 or later
  ([#265](https://github.com/MJoergen/NiceMonMEGA65/issues/265)).
- `examples_basic/weather.bas` and `weather.bin` have softer colors,
  orange, brown, and yellow with little blue, which are easy on the eyes
  at night.
  `examples_basic/chess.bas` has light yellow for white's pieces and the
  text, on darker brown squares, `connect4.bas` a brown board in place
  of the blue one, and `gomoku.bas` light yellow stones for white, both
  with light yellow text. `maze.bas` has levels in sand, orange, and red,
  and `tennis.bas` a brown court, a light yellow net, and players in
  orange and red. `billiard.bas` has a brown cloth in a dark room.
  `mandelbrot.bas`, `mandelfn.bas`, and `mandelc.bas` go from dark red
  through orange to light yellow.
- `examples_basic/maze.bas` hides the cursor, which blinked in a corner
  of the screen from the first maze on, and its player holds a torch with
  a straight handle. It clears the whole of the player's sprite, which
  showed half a ball beside the player after `tennis.bas`.
- `examples_basic/tunes.bas` has a bass drum on every second beat, its
  two tunes are equally loud, and its notes fade, so that two of the same
  pitch in a row are heard as two. `examples_basic/twinkle.bas` has the
  drum and the fading notes too.
- `examples_basic/chess.bas` has a broader opening book: 8 first moves
  for white, where it had 4, and replies to all 20 of white's first
  moves, where it had replies to 4.
- A BASIC program draws its own characters without `POKE`, on every
  board. `FONT CLR` copies the character ROM to the font RAM, `CHARDEF
  C, R, N [, N ...]` sets rows of 16 pixels of character `C`, from row
  `R` on, and `FONT ON` and `FONT OFF` choose the font shown. At the end
  of a program, at a stop, and at an error, BASIC shows the character
  ROM again, so that its messages can be read, and `CONT` shows the
  program's font. `chess.bas`, `connect4.bas`, `gomoku.bas`,
  `maze.bas`, and `tennis.bas` of `examples_basic` use them, so all five
  need V4.0.2 or later
  ([basic/README.md](../basic/README.md#characters-of-your-own),
  [#270](https://github.com/MJoergen/NiceMonMEGA65/issues/270)).
- In `examples_basic/tennis.bas`, you jump with W or the cursor key up,
  and the computer jumps too
  ([#254](https://github.com/MJoergen/NiceMonMEGA65/issues/254)). The
  key 2 starts a game of two players on one keyboard, with A, D, and W,
  and the cursor keys, and 1 a game against the computer
  ([#253](https://github.com/MJoergen/NiceMonMEGA65/issues/253)). O on
  two boards on one network starts an online game between them, with
  no address to type. Two boards of one kind need different MAC
  addresses, which the game says
  ([#260](https://github.com/MJoergen/NiceMonMEGA65/issues/260)). The
  game now needs V4.0.2 or later, as it reads the board's addresses
  with `IP$` and `MAC$`. It runs on the Nexys4DDR too, which draws the
  ball and the players with the font RAM, as it has no sprites
  ([#264](https://github.com/MJoergen/NiceMonMEGA65/issues/264)). A
  player that moves into the ball gives it half as much speed as before.
- `tools/nicemon.py view` shows the board's screen in a web browser of a
  PC, the text and the graphics with the sprites, and types on the board
  from there. It needs no new core. It pauses the program for 5% of the
  time to read the screen, or 50% over the serial port, which `--share`
  changes, and plays no sound.
  [tools/README.md](../tools/README.md#nicemonpy-view) has the rest
  ([#249](https://github.com/MJoergen/NiceMonMEGA65/issues/249)).
- On the Nexys4DDR, the USB keyboard has a Danish layout while switch 15,
  the leftmost, is up, with `æ`, `ø`, and `å` in ISO 8859-1 and the
  symbols of AltGr, such as `@`, `{`, and `[`. With the switch down, the
  layout is US English, as before
  ([SYSTEM.md](SYSTEM.md#the-danish-layout)). `KEY(0x64)` shows the
  `<` `>` key beside the left SHIFT, in both layouts
  ([#267](https://github.com/MJoergen/NiceMonMEGA65/issues/267)).
- `basic/nicebasic.vim` is a Vim syntax file for BASIC programs, `.bas`
  files. [basic/README.md](../basic/README.md#in-vim) says how to
  install it.

**Fixed.**

- The news ticker of `examples_basic/weather.bas` no longer has stray
  letters in its headlines, such as `criceket` for `cricket`. They came
  when the ticker moved while the clock was drawn.
- On the Nexys4DDR, `KEY(N)` and the keys held down at `0xFFFC0000` show
  the cursor keys left, up, and down. Before, they showed the keypad's
  4, 8, and 2 in their place, so the cursor keys but right did nothing
  in a game such as `examples_basic/tennis.bas`. The keypad's own 4, 8,
  and 2 now show as the cursor keys.
- With 3 or 4 TCP connections at once, one whose ring received has more
  than about 2 KB now receives data. Before, the board kept its window
  shut, so the peer could send it nothing.
- A PC with Linux sends quickly to a TCP connection whose ring received
  has 536 bytes or fewer, as a BASIC channel has without `R` and `S`.
  Before, it sent the ring's bytes once every 200 ms at most, after the
  first bytes, as the board asked for segments as long as its ring.
- At the end of a TCP connection that both sides close at once, the
  board acknowledges the peer's FIN. Before, the peer could get a RST.
- A BASIC program with open TCP channels gets back the room of the
  strings that it replaces. Before, a short gap above one channel's
  block, too short for the program's strings, could keep the sweep from
  the longer room above the next channel's block. `FRE` then fell by
  the size of the strings that the program replaced, about 5000 words
  for a BBS with a log of 100 lines, until two connections overlapped,
  and a program with more strings could end with `Out of memory`. And
  a channel that closes and listens again takes its old room, also
  with strings below it. Before, its block could go below them, which
  cost up to the block's size
  ([#257](https://github.com/MJoergen/NiceMonMEGA65/issues/257)).
- On the Nexys4DDR, the USB keyboard types again within seconds when the
  board's PIC24 stops after CAPS LOCK or Num Lock. Before, the board gave
  up after three tries to set the keyboard's LEDs, and the keyboard could
  stay dead until CPU RESET
  ([#269](https://github.com/MJoergen/NiceMonMEGA65/issues/269)).
- `LOAD` and `RUN` take a BASIC program with letters such as `æ`, `ø`,
  and `é`, from the card and from a TFTP server. Before, `SAVE` wrote
  such a program, and `LOAD` refused it with `A byte that is no
  character`. The text is ISO 8859-1, so an editor on a PC must save it
  so, not as UTF-8
  ([#268](https://github.com/MJoergen/NiceMonMEGA65/issues/268)).
- `tools/nicemon.py load --bas`, `run --bas`, and `view --bas` type a
  BASIC program with such letters too. A file that the editor saved as
  UTF-8 is converted to ISO 8859-1 first, and a character that ISO
  8859-1 lacks, such as `€`, is refused. Before, they refused every
  byte that is no printable ASCII
  ([tools/README.md](../tools/README.md#running-a-basic-program)).
- `HELP` shows the texts of `SOUND C, F, D [, I]` and of `SAMPLE A, N,
  R [, M]` as texts. Before, it took each of the two lines for syntax to
  its end, and gave the words of the text the color of a name.

## V4.0.1 (2026-12-19)

**Upgrade notes.**

- `PROFILE` is a new keyword of BASIC
  ([#229](https://github.com/MJoergen/NiceMonMEGA65/issues/229)), so a
  saved program with a variable of that name gets a `Syntax error`.
  `TLS`, of `TCP OPEN`, is a new keyword too
  ([#235](https://github.com/MJoergen/NiceMonMEGA65/issues/235)).
- On the MEGA65, BASIC's default `HIMEM` is `0x5C800`, 5K words lower,
  as the TLS area of the client is below the stack's room, at
  `0x5C800`–`0x5DBFF`. A program that set `HIMEM` above it may break a
  connection of HTTPS. A card's `BASIC-V4.0.ROM`, which replaces the
  ROM's BASIC at the cold start, knows no TLS and keeps the old `HIMEM`:
  replace it with this release's `BASIC-V4.0.1.ROM`, or delete it
  ([#235](https://github.com/MJoergen/NiceMonMEGA65/issues/235)).
  `BASIC-V4.0.1.ROM` calls the monitor's new entries, so it needs a core
  of V4.0.1: a core of V4.0 passes over it and runs its own BASIC.

**New.**

- HTTPS on the MEGA65: a TLS 1.3 client in the ROM, in an image of its
  own at `0x8000`, with ChaCha20-Poly1305, X25519, and certificates of
  RSA and of ECDSA, on P-256 and P-384. It checks the server's
  certificates against the ten roots of the ROM, ISRG Root X1 and X2,
  GlobalSign Root R46, GTS Root R4, Amazon Root CA 1, DigiCert Global
  Root G2 and G3, USERTrust RSA and ECC, and SSL.com TLS ECC Root CA
  2022, and against DER files in the card's folder `NICE/ROOTS`, with
  the host's name and the dates, so the clock must be set, and with the
  uses that a certificate allows its key, so that one for a client
  alone does not pass
  ([#248](https://github.com/MJoergen/NiceMonMEGA65/issues/248)). BASIC's
  `HTTP$` fetches `https://` pages, and `TCP OPEN#N, H$, P, TLS` opens a
  channel with TLS for the TCP statements. Its failures are `DS` 70 to
  80, such as `No trusted root` and `Clock not set`. `weather.bas` shows
  the BBC's headlines under the weather, in a ticker of sprites that
  scrolls by. A program reaches the client and its pieces, SHA-256,
  SHA-384, the AEAD, X25519, the checks of RSA and ECDSA, and random
  words of the board's noise, through the monitor's new entries 46 to
  62, table 1.13, which `mon.h` declares for C. The Nexys4DDR has no
  HTTPS
  ([#235](https://github.com/MJoergen/NiceMonMEGA65/issues/235),
  [#246](https://github.com/MJoergen/NiceMonMEGA65/issues/246)).
- BASIC's `PROFILE ON` counts the time of each line of a program, on
  the board alone, and `PROFILE` lists the routines and the lines that
  took the most, with their share, their milliseconds, and how often a
  line was come to. `basic/README.md` has a new section, "Measuring
  performance", on finding the slow lines with it and with `TI`
  ([#229](https://github.com/MJoergen/NiceMonMEGA65/issues/229)).
- `examples_basic/chess.bas` compiles its generator of the moves,
  `PROCGENPIECES`, so its search is 2.6 times as fast. A game ends in a
  draw at a threefold repetition, which it did not before, and the
  search scores a draw as `CONTEMPT`, 25 centipawns, less than even for
  its own side, so it plays a slightly worse move rather than repeat
  the position.

**Fixed.**

- Two TCP channels in BASIC no longer get the same connection. When a
  channel's close ended just as `TCP LISTEN` or `TCP OPEN` ran, the
  new channel could get the closed channel's connection number. The
  closed channel then reported the new connection's state in
  `TCPSTATE`, and `TCP$` took its bytes. Now the closed channel is
  closed in BASIC too, and `TCPSTATE` gives 0 for it
  ([#243](https://github.com/MJoergen/NiceMonMEGA65/issues/243)).

## V4.0 (2026-12-17)

**Upgrade notes.**

- nice_cpu is at `V4.0`, which moves a program under a monitor from
  `0x8000` to `0x40000`, the RAM's first word
  ([nice_cpu#257](https://github.com/MJoergen/nice_cpu/issues/257),
  [#238](https://github.com/MJoergen/NiceMonMEGA65/issues/238)). So
  every `.bin` file for the monitor is built again, with the start-up
  files or `nicebuild.py --monitor` of `V4.0`: one of `V3.5` or before
  starts at `0x8000`, where this monitor's `SYS` and `RUN` do not call
  it, and this release's programs do not run under an older monitor.
  `demo.bin`, `weather.bin`, and the examples are built again. A
  program at 0 runs unchanged.
- A BASIC program that names an address of the program's RAM is
  changed by hand: `SYS 0x8000` is `SYS 0x40000`, and a routine above
  `HIMEM` at `0x1B000` moves to `0x4B000`, with its `HIMEM`, its `USR`,
  and its `.ORG`, as `examples_basic/sieve.bas` has it.
- The program's RAM is `0x40000`–`0x5DFFF` on the MEGA65, 120K words,
  and `0x40000`–`0x4DFFF` on the Nexys4DDR, 56K, the words under the
  ROM first. BASIC's default `HIMEM` is `0x5DC00` and `0x4DC00`.
  A write to the ROM's addresses writes the program's first words
  ([SYSTEM.md](SYSTEM.md#the-ram-under-the-rom)).
- The register `0xFFFFFF9D`, which hid the ROM, is gone, and reads 0.
  Bit 3 of the link's control register still hides the ROM for a
  program at 0. The monitor's layout is 5, so a card's `BASIC*.ROM` of
  `V3.5` or before is passed over.
- `nicemon.py load --rom` and `run --rom` run in `niceemu` only, as a
  board's RAM at 0 is the program's too. On a board, `make r6
  ROMPATCH=f.bin` puts another ROM into the bitstream, and
  `nicemon.py load --basic` another BASIC.

**New.**

- The ROM is 64K words on the MEGA65, where it was 32K, so a ROM
  image of a core file may grow to `0xFFFF`. The ROM of this
  repository still ends at `0x7FFF`. The Nexys4DDR's stays at 32K.
- `chess.bas`, `connect4.bas`, and `gomoku.bas` print the text beside
  the drawn board in a `WINDOW`, so it also goes out on the debug link.
  The Mandelbrot programs wait for a key with `GETKEY`. `sieve.bas`
  strikes out the multiples with a `FOR` loop, and its variables are
  whole numbers, with `%`, which make its compiled sieve 2.5 times as
  fast, 26 ms on the R6 where it took 67
  ([#240](https://github.com/MJoergen/NiceMonMEGA65/issues/240)).
- `COMPILE` makes a `FOR` of a variable with `%` a loop of words when
  its `STEP` is a variable with `%` too, as `STEP P%`, and not only
  when it is a whole constant. Before, such a loop counted in doubles,
  and was slower than the same loop of `GOTO`s
  ([#241](https://github.com/MJoergen/NiceMonMEGA65/issues/241)).

**Fixed.**

- `tools/screenshot.py` draws a board's screen from the display offset
  when bit 10 of `0xFFFFFF80` turns it on, wrapped at the end of the
  screen's memory, as the display shows it. Before, it drew the first
  words of the screen, so a picture of the monitor's scrollback, or of
  a program that scrolls with the offset, was wrong
  ([#201](https://github.com/MJoergen/NiceMonMEGA65/issues/201)).
- A TCP channel that opens below a program's strings no longer traps
  the room of those strings for as long as it stays open. The heap lost
  their size, thousands of words for a program with many strings,
  until the channel closed. So did the code of `COMPILE`. The sweep now
  moves the strings up past the channel's block, into that room
  ([#239](https://github.com/MJoergen/NiceMonMEGA65/issues/239)).
- `basic/README.md` says that an error in a function on one line, as
  in one over lines, cannot go back into the function: `RESUME` runs
  the calling statement again, and `RESUME NEXT` goes on after it, so
  the rest of that statement, such as the rest of a `PRINT`, is
  dropped. Before, it said so only of a function over lines
  ([#242](https://github.com/MJoergen/NiceMonMEGA65/issues/242)).

## V3.5 (2026-12-16)

**Upgrade notes.**

- nice_cpu is at `V3.5`, whose quick instructions hold a small constant
  in the instruction word, so that an instruction like `MOVE R1, 5` or
  `ADD R2, R3, -1` takes one word, not two
  ([nice_cpu#252](https://github.com/MJoergen/nice_cpu/issues/252),
  [#232](https://github.com/MJoergen/NiceMonMEGA65/issues/232)). The ROM
  is built with them, so the bitstream and the ROM go together: this
  ROM halts on the core of `V3.4` with "reserved control instruction",
  and so does a program that nice_cpu's tools of `V3.5` build. A
  program for a board with an older bitstream is built with `niceasm
  --long` or `nicebuild.py --long`. A program of `V3.4` runs unchanged.
- A card's `BASIC-V3.5.ROM` halts on a bitstream of `V3.4` or before,
  for the same reason.
- `PACK` and `UNPACK$` are new keywords of BASIC
  ([#225](https://github.com/MJoergen/NiceMonMEGA65/issues/225)), so a
  saved program with a variable of either name gets a `Syntax error`.
  So is `WINDOW`
  ([#227](https://github.com/MJoergen/NiceMonMEGA65/issues/227)).

**New.**

- The ROM is smaller with the quick instructions: the monitor has 7035
  words, where it had 8469, and BASIC 19741, where it had 22288, so
  2787 were free for BASIC. With this release's additions, BASIC has
  20225 words, and 2303 are free.
- `COMPILE PROCA` turns a procedure of `DEF PROC` into machine code, as
  it does a function, and `LOCAL` of numbers compiles, in procedures and
  in functions. An error in a compiled procedure is its call's, so its
  parameters and its `LOCAL`s are set back, and `RESUME` runs the call
  again ([#231](https://github.com/MJoergen/NiceMonMEGA65/issues/231),
  [basic/README.md](../basic/README.md#compiled-functions-and-procedures)).
- `examples_basic/gomoku.bas` compiles `PROCPLAY`, `PROCUNPLAY`, and
  `PROCCANDIDATES`, and `connect4.bas` `PROCPLAY` and `PROCUNPLAY`, so
  a game of the computer against itself takes 7.6 seconds on the
  MEGA65 R6, where it took 35, and 20, where it took 56.
- `DIS` shows a quick instruction as the instruction that it stands
  for, and a quick one that `niceasm` writes as another word as a
  `.DAT`, as nicedis.py does. A long `CLR`, `TST`, or `CMP` that has a
  quick form is the plain instruction, as `SUB[M] R0, R1, 0x20`
  ([basic/README.md](../basic/README.md#the-disassembler)).
- The debugger's row 30 decodes a quick instruction as the instruction
  that it stands for ([DEBUGGER.md](DEBUGGER.md)).
- A sprite on the MEGA65 may have 8 bits a pixel, by bit 13 of its
  control word: its image is two bitmaps, 32×32 bytes, in the colors of
  the bitmap mode's palette, in every mode of the screen, as in nice_cpu
  `V3.5` ([#233](https://github.com/MJoergen/NiceMonMEGA65/issues/233),
  [SYSTEM.md](SYSTEM.md#the-sprites)).
- `SPRITE`'s ninth number, `C`, gives a sprite 255 colors, those of
  `PALETTE`, and `SPRDEF` with 64 hex digits, two a pixel, sets a row
  of its picture of two bitmaps
  ([#233](https://github.com/MJoergen/NiceMonMEGA65/issues/233),
  [basic/README.md](../basic/README.md#sprites)).
- `tools/screenshot.py` draws a sprite of 8 bits a pixel as niceemu
  does, in the colors of the bitmap mode's palette.
- BASIC's `PACK(A$ [, N])` is four characters of `A$` as a word, the
  first in the highest byte, as a hash such as SHA-256 takes text, and
  `UNPACK$(X)` the word `X` as four characters again
  ([#225](https://github.com/MJoergen/NiceMonMEGA65/issues/225),
  [basic/README.md](../basic/README.md#strings)).
- BASIC's `WINDOW C1, R1, C2, R2` keeps `PRINT` inside a rectangle of
  the screen, which scrolls alone, while the rest of the screen stays,
  until the program ends
  ([#227](https://github.com/MJoergen/NiceMonMEGA65/issues/227),
  [basic/README.md](../basic/README.md#the-screen-and-the-time)).

- `examples_basic/chess.bas` shows the move that it plays when its time
  runs out in the middle of a depth, on a line marked `IN PART`, where
  it showed the move of the depth before.
- `examples_basic/maze.bas` is a game in a maze, after `maze2d.c` of
  QNICE-FPGA, in three levels, against the clock. Compiled functions
  carve the maze and draw it, the player is a sprite that `ON FRAME
  GOSUB` moves, and the walls are bricks of the font RAM
  ([examples_basic/README.md](../examples_basic/README.md#a-maze-in-basic)).

**Fixed.**

- An error in a procedure that a typed line called no longer leaves the
  procedure's frames behind. After a few dozen such errors, every line
  that made a frame was `Out of memory`. The next typed line now drops
  the frames, and each `LOCAL` gets its value back, unless the line
  starts with `WHERE` or `VARS`, which show them, or with `RETURN`,
  `NEXT`, `ENDPROC`, or `LOOP`, which go on with them
  ([#236](https://github.com/MJoergen/NiceMonMEGA65/issues/236),
  [basic/README.md](../basic/README.md#finding-mistakes)).
- A program that serves callers on more than one TCP channel no longer
  runs out of memory. Each new connection took a block of the heap for
  good, 289 words with rings of 512 bytes. A new channel's block now
  takes the room that a closed channel left
  ([#237](https://github.com/MJoergen/NiceMonMEGA65/issues/237)).
- `FRAMELINE` in `ON FRAME`'s handler no longer gives the handler's own
  line, the line of its `RETURN`, when the frame came as a `SLEEP` that
  had called the handler ended. It gives the `SLEEP`'s line.

## V3.4 (2026-12-15)

**Upgrade notes.**

- `RENUMBER` gives a line that starts with `REM` and 1 to 4 hashtags,
  then a blank or the end of the line, a round number
  ([#221](https://github.com/MJoergen/NiceMonMEGA65/issues/221)). A
  program that has such a line already gets other numbers than before.
- `COMPILE` is a new keyword of BASIC
  ([#219](https://github.com/MJoergen/NiceMonMEGA65/issues/219)), so a
  saved program with a variable named `COMPILE` gets a `Syntax error`.
  So are `SCROLL` and `RINSTR`
  ([#226](https://github.com/MJoergen/NiceMonMEGA65/issues/226)), and
  `WADD` and `ROR`
  ([#224](https://github.com/MJoergen/NiceMonMEGA65/issues/224)).
- `FRAMELINE` is a new keyword of BASIC too
  ([#228](https://github.com/MJoergen/NiceMonMEGA65/issues/228)).
- On the Nexys4DDR, BASIC's program starts at `0x10000`, where it
  started at `0x8000`, and its default `HIMEM` is 121856 (`0x1DC00`),
  where it was 56320 (`0xDC00`), as it already was on the MEGA65
  ([#212](https://github.com/MJoergen/NiceMonMEGA65/issues/212)). A
  program that sets a `HIMEM` below `0x10000` for that board, such as
  `HIMEM = 0xC000`, stops with `Out of memory`: move its machine code to
  `0x1C000`. `examples_basic/`'s `sieve.bas` and `mandelc.bas` load
  their routines at `0x1B000` on both boards, where they loaded them at
  `0xB000`, so take the new `.bin` files with the new programs.
- A write to the ROM's addresses, such as `POKE 0x100, 1`, changes the
  BASIC program in memory on the Nexys4DDR, as the program is in the RAM
  under the ROM there.
- The ROM is at `0x0000`–`0x7FFF` alone, and no longer repeats with the
  RAM. A program that read the ROM at another address, such as
  `0x20000` on the MEGA65, reads the RAM under it there.
- `0xFFFFFF52`, which read 0, is nice_cpu's word of random numbers,
  `0xFFFFFF53` the raw sample of its source of noise, and the reserved
  words from `0xFFFFFF54` to `0xFFFFFF5E` read 0.
- `0xFFFB0000`–`0xFFFB00FF`, which was RAM, is the block for storage.

**New.**

- nice_cpu is at `V3.4`. The queue of the port for Ethernet frames
  holds 256 chunks of 8 words, where it held 4 frames, so it holds 5
  frames of 1514 bytes or 128 of 60, and drops fewer.
- A BASIC program, its variables, and its arrays have 55K words on the
  Nexys4DDR, where they had 23K: they use the RAM under the ROM too.
  `HIMEM` is the same on both boards, so one program with machine code
  runs on both, and `LOAD` takes the addresses `0x10000`–`0x1DBFF`
  there ([#212](https://github.com/MJoergen/NiceMonMEGA65/issues/212),
  [basic/README.md](../basic/README.md#programs)).
- The RAM under the ROM, 32K words, is there for a program while the ROM
  is shown, at `0x20000`–`0x27FFF` on the MEGA65 and
  `0x10000`–`0x17FFF` on the Nexys4DDR
  ([#210](https://github.com/MJoergen/NiceMonMEGA65/issues/210),
  [SYSTEM.md](SYSTEM.md#the-ram-under-the-rom)).
- On the MEGA65 a sprite can be mirrored and magnified twice, in x and
  in y, and put behind the characters or the picture, with bits 8 to 12
  of its control word. BASIC's `SPRITE N, ON, B` takes them as five more
  numbers, `P, EX, EY, MX, MY`
  ([#205](https://github.com/MJoergen/NiceMonMEGA65/issues/205),
  [SYSTEM.md](SYSTEM.md#the-sprites),
  [basic/README.md](../basic/README.md#sprites)).
- Text can be underlined and can blink on every board, with bits 8 and
  20 of a character's word, once a program sets bit 9 of the mode word at
  `0xFFFFFF87`. BASIC's `GRAPHIC` keeps the bit, as it keeps the
  sprites'. `tools/screenshot.py` draws the underline
  ([#202](https://github.com/MJoergen/NiceMonMEGA65/issues/202),
  [SYSTEM.md](SYSTEM.md#underline-and-blink)).
- Every tool sets the low latency mode of the serial port on Linux, which
  only `make hwtest` did, so a request of the link takes about 4 ms with
  an FTDI cable, where it took 17
  ([#214](https://github.com/MJoergen/NiceMonMEGA65/issues/214)).
- A host on the debug link holds keys down with a write to
  `0xFFFC0000`–`07`, so a script can play a game that reads them, such
  as BASIC's `KEY(N)`. `examples_basic/test/tennis.py` plays
  `tennis.bas` so in `niceemu`, and wins
  ([#216](https://github.com/MJoergen/NiceMonMEGA65/issues/216),
  [SYSTEM.md](SYSTEM.md#the-keys-held-down)).
- The SD card's buffer is also a block of 128 words at `0xFFFB0000`, so
  the tools move a sector with a few requests, where they took 32.
  `nicemon.py sd` reads about 500 KB a second over Ethernet, where it
  read 115, and about 8 KB on the serial port, where it read 0.9 in
  V3.3.1
  ([#215](https://github.com/MJoergen/NiceMonMEGA65/issues/215),
  [tools/README.md](../tools/README.md#nicemonpy-sd)).
- The monitor keeps broadcasts out of the queue of the port for Ethernet
  frames, except during DHCP and while the UDP endpoint is open, so
  that other hosts' ARP requests take no room from a program's
  connections. A poll takes up to 16 frames, where it took 4
  ([#213](https://github.com/MJoergen/NiceMonMEGA65/issues/213),
  [monitor/README.md](../monitor/README.md#the-network)).
- `0xFFFFFF52` is a word of random numbers on every board, which is
  hard to guess from outside, as it mixes in the noise of the FPGA's
  temperature sensor, read by its XADC about a million times a second,
  and the times of the keys, the frames, and the UART. Even its first
  words after power-on have more noise in them than its state holds.
  `0xFFFFFF53` reads the sensor's raw readings, and `tools/noise.py`
  records them for NIST's tool of SP 800-90B
  ([#230](https://github.com/MJoergen/NiceMonMEGA65/issues/230)). The numbers of the network come
  from it: TCP's initial sequence numbers, in the monitor and in the
  debug link's own server, DHCP's and DNS's IDs, and the ports. They
  came from clocks, which a peer could guess more easily. `RND(0)`
  starts from it too, and `PEEK(0xFFFFFF52)` reads it
  ([#211](https://github.com/MJoergen/NiceMonMEGA65/issues/211),
  [SYSTEM.md](SYSTEM.md#random-numbers)).
- BASIC's `COMPILE FNA` turns a function of `DEF FN` into machine code,
  which its calls then run, with the same values and the same errors. It
  takes functions of numbers, on one line or over lines, with
  assignments, `IF`, `DO` and `FOR` loops, `GOTO`, `POKE`, and the
  elements of arrays, and anything else is `Can't compile`. `VARS` lists
  the compiled functions. Loops on variables with `%` gain the most: the
  sieve of `sieve.bas` takes 25 ms on the MEGA65 R6 with them, and 414 ms
  as its lines.
  `examples_basic/mandelfn.bas` is `mandelbrot.bas` with its inner loop
  compiled, and draws the picture in 1.6 s on the MEGA65 R6, not 8.1
  ([#219](https://github.com/MJoergen/NiceMonMEGA65/issues/219),
  [#222](https://github.com/MJoergen/NiceMonMEGA65/issues/222),
  [#223](https://github.com/MJoergen/NiceMonMEGA65/issues/223),
  [basic/README.md](../basic/README.md#compiled-functions-and-procedures)).
- BASIC's `WADD(A, B)` adds two words modulo 2^32, and `ROR(X, N)`
  rotates one, as hashes and checksums need. In a compiled loop on
  variables with `%` they stay in the processor, and so do `AND`, `OR`,
  `XOR`, `NOT`, and shifts by a constant. A block of SHA-256 takes
  0.43 ms on the MEGA65 R6, where it took 1.75 without the two
  ([#224](https://github.com/MJoergen/NiceMonMEGA65/issues/224),
  [basic/README.md](../basic/README.md#the-speed-of-compiled-code)).
- BASIC's `SCROLL C1, R1, C2, R2` moves a rectangle of the screen up by
  a row, for a panel of messages beside a game, and `RINSTR(A$, B$ [,
  N])` finds the last `B$` in `A$`. `chess.bas`, `connect4.bas`, and
  `gomoku.bas` use them
  ([#226](https://github.com/MJoergen/NiceMonMEGA65/issues/226),
  [basic/README.md](../basic/README.md#the-screen-and-the-time)).
- BASIC's `LIST` shows the sections of a program, with an empty line
  before each, after `LISTO 7`. A section starts where the line numbers
  jump by more than 10, and at a line marked as `REM ## THE TITLE`.
  `RENUMBER` gives a marked line the next multiple of 10, 100, 1000, or
  10000, by its 1 to 4 hashtags, so the sections stay. It is off by
  default
  ([#221](https://github.com/MJoergen/NiceMonMEGA65/issues/221),
  [basic/README.md](../basic/README.md#how-listings-look)).
- BASIC's `FRAMELINE` is, in the handler of `ON FRAME GOSUB`, the line
  that ran before it, so a handler can count the lines of a program that
  take the most time
  ([#228](https://github.com/MJoergen/NiceMonMEGA65/issues/228),
  [basic/README.md](../basic/README.md#once-a-frame)).
- A routine in C for a BASIC program's `USR` takes one command,
  nice_cpu's `nicebuild.py --entries`, and may use variables that keep
  their values and the C library. `mandelc.bin` of
  `examples_basic/mandelc.bas` is built so
  ([#203](https://github.com/MJoergen/NiceMonMEGA65/issues/203),
  [examples_basic/README.md](../examples_basic/README.md#your-own-routine-in-c)).
- The examples in BASIC have their sections marked with `##`, and new
  line numbers. The lines with the settings of `weather.bas`,
  `chess.bas`, `connect4.bas`, and `gomoku.bas` keep theirs.
- The examples in BASIC use `+=`, `-=`, `MIN`, `MAX`, `UPPER$`, and
  `STRING$` where they spelled them out. `chess.bas`, `connect4.bas`,
  and `gomoku.bas` copy the character ROM to the font RAM with a
  function that `COMPILE` turns into machine code, 8 times as fast, and
  `chess.bas` and `gomoku.bas` compile the functions of their searches
  that compute with numbers alone. `sieve.bas` counts the primes a third
  time, with its lines in BASIC as a compiled function, about 6 times as fast
  as BASIC. `weather.bas` writes its texts with `CHAR`, and needs V3.3.1
  or later, and `tennis.bas` names V3.3.1, which it needed already.
  `sieve.bas`, `chess.bas`, `connect4.bas`, `gomoku.bas`, and
  `mandelfn.bas` use `COMPILE`, so they need V3.4
  ([examples_basic/README.md](../examples_basic/README.md)).

**Fixed.**

- The chunky mode shows all 128 rows of its picture. Since `V2.3` the 25
  rows at the bottom, from row 103 on, showed the rows at the top again.
- `chess.bas` breaks a word that is longer than its panel at the panel's
  width, where it called itself until `Out of memory`.
- The parameters of a function over lines have their own values again
  after CTRL-C, `STOP`, or `END` in it. They kept those of the call.
- `LIST` no longer ends the indent of a procedure at an early exit, as
  in `IF A = 0 THEN ENDPROC`. That line and those after it were one
  level too far out, also in a file that `SAVE` wrote.
- `LOAD` and `RUN` of a program's text take a time that grows with the
  program's length, not with its square
  ([#234](https://github.com/MJoergen/NiceMonMEGA65/issues/234)). A
  program of 2000 lines loads in 92 million steps instead of 340.

## V3.3.1 (2026-12-13)

**Upgrade notes.**

- `MIN`, `MAX`, `FRAC`, `FRE`, `STRING$`, `UPPER$`, `LOWER$`,
  `TRIM$`, `GETKEY`, `SWAP`, `BIN$`, and `POINTER` are new keywords
  of BASIC
  ([#206](https://github.com/MJoergen/NiceMonMEGA65/issues/206)), so a
  saved program with a variable of one of these names, with `%` or
  not, gets a `Syntax error`. `MIN$` and `MAX$` stay names of strings,
  and `STRING`, `UPPER`, `LOWER`, `TRIM`, and `BIN` names of numbers.
- A number typed as `0b` and binary digits, which was a `0` and the
  name of a variable such as `B101`, is a constant in binary.
- `TCP`, `LISTEN`, `TCP$`, `TCPSTATE`, and `TCPIP$` are new keywords
  of BASIC
  ([#207](https://github.com/MJoergen/NiceMonMEGA65/issues/207)), so a
  saved program with a variable named `TCP` or `LISTEN` gets a `Syntax
  error`.
- `GRAPHIC`, `DOT`, `RDOT`, and `PALETTE` are new keywords of BASIC
  ([#204](https://github.com/MJoergen/NiceMonMEGA65/issues/204)), so a
  saved program with a variable of one of these names gets a `Syntax
  error`.
- When a BASIC program that showed a picture ends, stops, or has an
  error, BASIC shows the text again, cleared, before its message, also
  when the program set the mode word with `POKE`.
- `CD` is a new keyword of BASIC
  ([#217](https://github.com/MJoergen/NiceMonMEGA65/issues/217)), so a
  saved program with a variable named `CD` gets a `Syntax error`.
- A statement of BASIC with a slot, such as `DIR 0` or `LOAD "X.BIN",
  0`, sets the current folder of the card back to `NICE`. Until a
  `CD`, or a `LOAD` or `RUN` of a path, nothing changes: the current
  folder is `NICE`, where the names were looked up before.
- `LOAD` and `RUN` of a BASIC program by a path, such as
  `RUN "GAMES/CHESS"`, and `RUN` of a `.bin` file by one, go into its
  folder
  ([#218](https://github.com/MJoergen/NiceMonMEGA65/issues/218)), and
  the names after it start there. A program in a folder that names a
  file of `NICE`, and a second `RUN "GAMES/CHESS"`, need a `/` before
  the name now: `RUN "/GAMES/CHESS"`.
- The dispatch table is 1.11, with 46 entries. A card's `BASIC*.ROM`
  of this release counts them, so an older core passes it over and
  starts its own BASIC. A program built with `mon.nasm` is 2 words
  longer.
- The monitor's history of the rows that left the screen keeps 153
  rows on the MEGA65, where it kept 377, as a picture of the chunky
  mode or the bitmap mode no longer writes over it. The Nexys4DDR keeps
  70, as before.
- `examples_basic/chess.bas` draws its board as a picture, and lists
  the moves to the right of it, on the screen alone. Line 50,
  `DRAWN = 0`, prints the board as text, as before, for a terminal on
  the debug link. Copy `chess.bas` to the card again.
- While `chess.bas` runs, the letters `À` to `ï`, the codes `0xC0` to
  `0xEF`, show as its pieces, and so they do after CTRL-C, until `POKE
  0xFFFFFF86, 0` shows the character ROM again.

**New.**

- `examples_basic/chess.bas` draws the board with pieces of a font of
  its own, 64 by 64 pixels, drawn from the chess symbols of DejaVu
  Sans, which it writes into the font RAM. The two squares of the last
  move are yellow, and black is at the bottom when you play black
  ([examples_basic/README.md](../examples_basic/README.md#chess-in-basic)).
  It runs on the Nexys4DDR too, and its test checks that it fits in
  that board's memory.
- `examples_basic/connect4.bas` plays Connect Four, in BASIC alone, for
  two players, or a player against the computer, or the computer
  against itself, on a board drawn with a disc of a font of its own,
  or as text. The computer looks 6 moves ahead, which line 30 changes
  ([examples_basic/README.md](../examples_basic/README.md#connect-four-in-basic)).
  It runs on the Nexys4DDR too.
- `examples_basic/gomoku.bas` plays Gomoku, five in a row on a board
  of 15 by 15, in BASIC alone, for two players, or a player against
  the computer, or the computer against itself, on a board drawn with
  stones and lines of a font of its own, where the cursor keys choose
  a move, or as text, where a move is typed, such as `H8`. The
  computer looks 3 moves ahead at the 8 best cells of each position,
  which lines 30 and 40 change, and takes 1.1 seconds a move on the
  R6
  ([examples_basic/README.md](../examples_basic/README.md#gomoku-in-basic)).
  It runs on the Nexys4DDR too.
- BASIC has `MIN(A, B)` and `MAX(A, B)`, the smaller and the larger of
  two numbers, `FRAC(X)`, the part of `X` after its point, with the
  sign of `X`, and `FRE(X)`, the words free for the variables, the
  arrays, and the strings
  ([#206](https://github.com/MJoergen/NiceMonMEGA65/issues/206)).
- BASIC has `STRING$(N, A$)`, `N` times `A$`, `UPPER$(A$)` and
  `LOWER$(A$)`, `A$` in upper case and in lower case, with the letters
  of ISO 8859-1, and `TRIM$(A$)`, `A$` without its blanks at both
  ends. `STR$(X, W, D)` shows `X` in `W` columns with `D` decimals, as
  C's `%W.Df`, so `STR$(3.14159, 8, 2)` is `"    3.14"`
  ([#206](https://github.com/MJoergen/NiceMonMEGA65/issues/206)).
- BASIC's `HELP` has a line on `STR$(X, W, D)` and the new functions
  of strings.
- BASIC has `GETKEY V` and `GETKEY V$`, which wait for a key, while the
  sound plays on and `ON FRAME GOSUB`'s handler runs, `SWAP V, W`,
  which exchanges two numbers or two strings, and `V += X` and
  `V -= X`, and `A$ += B$`
  ([#206](https://github.com/MJoergen/NiceMonMEGA65/issues/206)).
- BASIC takes constants in binary, `0b00111100`, which `LIST` shows
  with their digits as typed, and `VAL` and `INPUT` take them too.
  `BIN$(X [, N])` is `X` in binary. `POINTER(V)` is the address of a
  variable's value, or of an array's element, or of a string's
  characters, for `USR`
  ([#206](https://github.com/MJoergen/NiceMonMEGA65/issues/206)).
- `HELP` has a line on `POINTER`, and `BIN$` in its line of strings.
- The BASIC examples use the new functions and statements: `chess.bas`,
  `connect4.bas`, and `gomoku.bas` wait for a key with `GETKEY` and
  build their blanks with `STRING$`, `gomoku.bas` pads its numbers with
  `STR$(X, W)`, `tennis.bas` keeps the rackets on the court with `MIN`
  and `MAX`, and `weather.bas` trims its lines with `TRIM$`.
  `chess.bas` sorts its moves with `SWAP`, the statement, where it had
  a variable of that name.
- BASIC keeps the text of `REM` and `DATA` four characters a word,
  where it took a word for each, so a program with comments takes less
  memory: `chess.bas` takes 5093 words less, and has about 6500 to
  spare on the Nexys4DDR, where it had 1400. A line with a `REM` or a
  `DATA` of up to 254 characters fits, where one of more than about
  150 was `Line too long`
  ([#209](https://github.com/MJoergen/NiceMonMEGA65/issues/209)).
- BASIC talks TCP, on four channels: `TCP LISTEN#N, P` waits for a
  peer on port `P`, `TCP OPEN#N, H$, P` connects to one, `TCP SEND#N,
  A$` sends, `TCP$(N)` gives what came, `TCPSTATE(N)` and `TCPIP$(N)`
  tell the state and the peer, and `TCP CLOSE#N` closes. A program
  serves a PC's `nc` or talks to a server of its own
  ([basic/README.md](../basic/README.md#tcp),
  [#207](https://github.com/MJoergen/NiceMonMEGA65/issues/207)).
- `HELP` has five lines on TCP.
- BASIC shows the chunky mode and the bitmap mode of the MEGA65 with
  `GRAPHIC 1` and `GRAPHIC 2`, sets a pixel with `DOT X, Y, C`, reads
  one with `RDOT(X, Y)`, and sets the bitmap mode's colors with
  `PALETTE I, R, G, B`. `GRAPHIC 2, CLR` clears the picture and gives
  it the 16 colors of `FOREGROUND`. On the Nexys4DDR, which has no
  pictures, `GRAPHIC 1` is the error 120, `No graphics`, which a
  `TRAP` takes ([basic/README.md](../basic/README.md#pictures),
  [#204](https://github.com/MJoergen/NiceMonMEGA65/issues/204)).
- `HELP` has four lines on the pictures.
- BASIC's `DIR` shows the names in colors by their kind, of the SD card
  and of a TFTP server: folders in light blue, `.BAS` in light green,
  `.BIN` in yellow, `.ROM` in light magenta, and `.WAV` in cyan.
  `LISTO 1` turns the colors off, with those of `LIST`
  ([basic/README.md](../basic/README.md#how-listings-look)).
- `examples_basic/mandelbrot.bas` and `mandelc.bas` draw with `GRAPHIC`
  and `DOT`, where they wrote the screen's words with `POKE`.
  `chess.bas`, `connect4.bas`, and `gomoku.bas` have `DRAWN = 0` for
  the board as text, where they had `GRAPHIC = 0`.
- A program that uses the monitor's TCP may read the local port, the
  peer's port, and the peer's IP address from words 3 to 5 of the
  control block, `MON_TCP_CB_LPORT`, `MON_TCP_CB_RPORT`, and
  `MON_TCP_CB_RIP` of `mon.h`
  ([monitor/README.md](../monitor/README.md#tcp-and-dns)).
- The SD card has a current folder
  ([#217](https://github.com/MJoergen/NiceMonMEGA65/issues/217)).
  BASIC's `CD "GAMES"` goes into a folder inside `NICE`, `CD ".."`
  back out, `CD "/"` back to `NICE`, and `CD` alone prints where you
  are, such as `NICE/GAMES`. `DIR`, `LOAD`, `RUN`, `SAVE`, `BSAVE`,
  `DELETE`, `DOPEN#`, `APPEND#`, `DIR$`, and `SAMPLE` then work in
  that folder, and TAB completes its names. A name that starts with a
  `/`, such as `LOAD "/GAMES/CHESS"`, starts in `NICE`, wherever you
  are ([basic/README.md](../basic/README.md#the-statements)).
- `LOAD` and `RUN` of a program by a path go into its folder
  ([#218](https://github.com/MJoergen/NiceMonMEGA65/issues/218)), so a
  program in a folder of its own finds the files beside it: with the
  examples in `NICE/EXAMPLES`, `RUN "EXAMPLES/MANDELC"` runs
  `mandelc.bas`, which loads `MANDELC.BIN` by its name alone. After
  `LOAD "GAMES/CHESS"`, `SAVE "CHESS"` writes the file that was
  loaded. `LOAD "GAMES/PONG.BIN"` and the other statements stay in the
  folder where they were.
- `DIR`'s first row names the folder that it lists with its whole
  path, `Directory of NICE/GAMES/OLD in slot 0`, also for
  `DIR "OLD"` in `GAMES`.
- When another card went in, and it has no folder of the current
  folder's path, the statements of files give `File error 33, the
  current folder is not on the card`, until `CD "/"`.
- `HELP` has a line on `CD`.
- The dispatch table has entry 44, `fs_chdir`, which sets the current
  folder, and entry 45, `fs_cwd`, which gives its path. `fs_open`,
  `fs_delete`, and `fs_complete` start a name with no leading `/` in
  the current folder, and the empty name of `fs_open`'s mode 2 is the
  current folder, where it was `NICE`. `fs_mount` sets `NICE`
  ([monitor/README.md](../monitor/README.md#files)).
- The README's steps for the examples copy them into a folder of
  their own, `NICE/EXAMPLES`, and run one with
  `RUN "EXAMPLES/CHESS"`.

## V3.3 (2026-12-10)

**Upgrade notes.**

- nice_cpu is at `V3.3`. Its FPU computes the same results and flags
  in fewer cycles: the functions take 35 to 53% fewer, and `MUL`,
  `DIV`, and `SQRT` some 30 to 40% fewer. So BASIC's arithmetic and
  functions are faster, and a program that times them sees it:
  Rugg/Feldman 8, with `K^2`, `LOG(K)`, and `SIN(K)`, takes 0.031 s on
  the R6, where it took 0.039 s with V2.4
  ([doc/BASIC.md](BASIC.md#the-benchmarks)). The FPU takes 8 DSPs,
  where 5.
- A C program built with the runtime of `V3.3` is some 1 to 2% larger,
  as the runtime puts the entries of routines and the heads of loops at
  even addresses.
- The folder `examples/` is split into three, each with a README that
  says how to build and run its programs, and where to read about
  writing such programs: `examples_c/`, the programs in C, with the
  weather display, `weather.c`; `examples_nasm/`, those in NICE
  assembly, `sound.nasm` and `hightone.nasm`; and `examples_basic/`,
  those in BASIC, with `sieve.nasm`, the routine of machine code of
  `sieve.bas`, the example of BASIC with assembly. The programs are the
  same.
- `sieve.bas` calls its routine with `USR(0xB000, SIZE)`, which passes
  the size in R1 and gives the count, where it was `POKE`, `SYS 0xB002`,
  and `PEEK`. So `sieve.bin` starts at `0xB000`, and no longer prints
  `Returned 00000000`. Copy both files to the card again.
- `make examples` builds each folder in its own `build/`, and gathers
  the `.bin` files with the `.bas` files of `examples_basic/` in
  `build/examples/`. `make tftpd` serves
  that folder, where it served `examples/build`. The release's
  `examples-TAG.zip` has those files alone, and no longer the files
  of the C build's steps, such as the `.wasm` and the `.nasm` files.
- `TRACE`, `BREAK`, `VARS`, and `WHERE` are new keywords of BASIC
  ([#200](https://github.com/MJoergen/NiceMonMEGA65/issues/200)), and
  so are `FIND` and `CHANGE`
  ([#162](https://github.com/MJoergen/NiceMonMEGA65/issues/162)), so a
  saved program with a variable of one of those names gets a
  `Syntax error`.
- After an error, BASIC keeps the `GOSUB`s, `PROC`s, and loops that
  the program was in, for `WHERE`, until the next `RUN`, `CLR`,
  `NEW`, or edit. So a typed `RETURN` or `NEXT` goes on with them, as
  after `STOP`, where it was `RETURN without GOSUB` or `NEXT without
  FOR` before.
- A `RETURN`, a `NEXT`, an `ENDPROC`, or a `LOOP` that goes back to a
  typed line, as after `GOSUB 100: PRINT 1`, ends at `READY.` when a
  line typed since took that line's place, where it ran what was
  there. After a short line, such as `CONT`, it still goes on in the
  line.
- BASIC's `STOP` and CTRL-C print the line where the program stopped
  after `Break in 20`, as `LIST` shows it.
- BASIC's `RND` has 53 random bits, every bit of a double, where it
  had 32: its generator is a xorshift of 64 bits, and its numbers are
  each multiple of 2^-53 from 0 to below 1. So `RND` gives other
  numbers than before, after a cold start and after `RND(-X)` alike.

**New.**

- BASIC has a debugger
  ([#200](https://github.com/MJoergen/NiceMonMEGA65/issues/200)).
  `TRACE ON` prints `[20]` as line 20 starts to run, and `TRACE OFF`
  stops it. `STEP`, after `STOP`, CTRL-C, or another `STEP`, runs one
  statement and stops again. Each such stop shows its line, with the
  statement that runs next in reversed colors on the screen. `BREAK
  N` stops the program before line `N`, up to 8 lines. `VARS`
  lists the variables with their values, and the arrays with their
  sizes, and `WHERE` the `GOSUB`s, `PROC`s, functions, and loops that
  the program is in, also after an error.
- BASIC's `FIND /TEXT/` lists the lines that hold `TEXT`, with it
  reversed on the screen, and `CHANGE /OLD/ TO /NEW/` replaces it,
  asking for each line, as BASIC 65 does
  ([#162](https://github.com/MJoergen/NiceMonMEGA65/issues/162)).
  Both take a range of lines as `LIST` does, and with the delimiter
  `"` they search only the text of strings, `REM`, and `DATA`.
- The README is written for BASIC first: its picture is BASIC's
  `READY.` after a program that times a loop, its quick start ends
  with the examples in BASIC, and the programs it runs from the card
  and the network are `.BAS` files. The demo is no longer in it, and
  the worked example of `nicemon.py mon` moved to tools/README.md.
- `tools/screenshot.py --eth`, `--port`, `--tcp`, and `--cosim` draw
  the screen of a board, read over the debug link, and with
  `--debugger` the on-board debugger's strip over it, from the
  registers at a pause. The README's two pictures are drawn so on the
  R6, with its own time.
- `tools/screenshot.py` draws the chunky mode, the bitmap mode, and
  the sprites, as the mode word at `0xFFFFFF87` shows them, in niceemu
  and on a board, where it drew the text alone
  ([#199](https://github.com/MJoergen/NiceMonMEGA65/issues/199)). Its
  picture of a program in niceemu is the one that `niceemu --snap`
  writes, which the new `make screenshottest` checks.
- The on-board debugger's strip shows `RESET` where it showed `HELD`,
  while the processor is held in reset.
- The README names the boards' MAC addresses after reset, and lists
  F8 among the debugger's keys. Its setup of the tools moved to
  tools/README.md.
- `examples_basic/mandelbrot.bas` draws the Mandelbrot set in the
  chunky mode with `POKE`, in 8.1 s on the R6, and
  `examples_basic/mandelc.bas` the same picture in 1.3 s, with its inner
  loop in C, `mandelc.bin`, built from `mandelc.c` through WebAssembly,
  which it calls with `USR`.
- `examples_basic/tennis.bas` is a tennis game against the computer,
  with sprites, `KEY(N)`, and sound, which was nice_tennis.

**Tests.**

- `make hwtest` takes 290 s on the R6, where it took 828 s. On Linux it
  sets the low latency mode of the serial port, which makes the
  latency timer of the cable's FTDI chip 1 ms, where 16 ms, until the
  cable is plugged in again. After its checks on the link it sets the
  UART to 2000000 baud for the programs that it loads, and sets the
  rate back at its end.

## V3.2 (2026-12-04)

**Upgrade notes.**

- nice_cpu is at `V3.2`. Its screen has 32 rows, 2560 words,
  `0xFFFF0000`–`0xFFFF09FF`, and its chunky mode 160×128 pixels. A C
  program that uses `NICE_SCREEN_ROWS` is built again with the runtime
  of `V3.2`. `examples/weather.c` and `weather.bas` put their keys on
  row 31.
- The board shows all 32 rows, in the whole 1280×1024 picture
  ([#183](https://github.com/MJoergen/NiceMonMEGA65/issues/183)), and
  its chunky mode all 128 rows of pixels. The cursor's row goes to 31.
  A program written for 28 rows runs unchanged, and leaves the last 4
  blank.
- The on-board debugger's strip is drawn over the program's last 4
  rows, where it was under them, and F8 in Focus moves it to the top 4
  rows and back. The page covers the other 28 rows. The program's rows
  under the strip are hidden while it is shown.
- The monitor's history has 377 rows on the MEGA65, and 70 on the
  Nexys4DDR, where it had 381 and 74. Page Up and Page Down move 31
  rows. `scr_links` keeps bits 1 to 31.
- BASIC's image has layout version 4, for the 32 rows, so a core of
  V3.2 passes over a card's `BASIC*.ROM` of an older version, as it does
  for the move below.
- The MEGA65 has nice_cpu's bitmap mode, 320×256 pixels of a byte each,
  with its palette of 256 colors at `0xFFFD2000`, and every board has
  the frame counter at `0xFFFFFF10`, which counts the frames of the
  display ([#189](https://github.com/MJoergen/NiceMonMEGA65/issues/189),
  [SYSTEM.md](SYSTEM.md#the-bitmap-mode)). The reserved words of
  `0xFFFD0000`–`7FFF` read 0 on the MEGA65. `0xFFFFFF10` is no longer
  memory.
- The MEGA65 has nice_cpu's 128 sprites of 32×32 pixels, which bit 8 of
  the mode word shows over each mode, with their positions, control
  words, palettes, and bitmaps in `0xFFFD0000`–`7FFF`
  ([#190](https://github.com/MJoergen/NiceMonMEGA65/issues/190),
  [SYSTEM.md](SYSTEM.md#the-sprites)). The debugger's strip and page are
  in front of them.
- Every board has nice_cpu's keys held down at `0xFFFC0000`–`07`, by
  their USB HID IDs, with their signature at `0xFFFC0008`
  ([#191](https://github.com/MJoergen/NiceMonMEGA65/issues/191),
  [SYSTEM.md](SYSTEM.md#the-keys-held-down)). `0xFFFC0000`–`00FF` are no
  longer memory: the block takes no write, and its other words read 0.
- BASIC's part of the ROM starts at `0x2800`, where it started at
  `0x3000`, so BASIC has 2048 words more
  ([#198](https://github.com/MJoergen/NiceMonMEGA65/issues/198)). A
  BASIC file for a card, `BASIC*.ROM`, of V3.2 fits only the cores from
  V3.2 on, and a core of V3.2 passes over the files of V2.4 to V3.1
  and runs its own BASIC. `MON_HIDE_BASIC` now gives a program 22K
  words of RAM under the ROM, at `0x2800`–`0x7FFF`.
- `HYPOT` and `ATAN2` are new keywords of BASIC
  ([#197](https://github.com/MJoergen/NiceMonMEGA65/issues/197)), so a
  saved program with a variable of one of these names gets a `Syntax
  error`. So does one named `KEY`
  ([#191](https://github.com/MJoergen/NiceMonMEGA65/issues/191)), or
  `SPRITE`, `MOVSPR`, `SPRCOLOR`, or `SPRDEF`
  ([#192](https://github.com/MJoergen/NiceMonMEGA65/issues/192)), or
  `FRAME` ([#193](https://github.com/MJoergen/NiceMonMEGA65/issues/193)),
  or `CHAR`, `SCRCHR`, or `SCRCOL`
  ([#196](https://github.com/MJoergen/NiceMonMEGA65/issues/196)), or
  `UDP`, `OPEN`, `SEND`, `CLOSE`, or `UDPPORT`
  ([#194](https://github.com/MJoergen/NiceMonMEGA65/issues/194)), or
  `BPUT` or `APPEND`
  ([#186](https://github.com/MJoergen/NiceMonMEGA65/issues/186)).
- BASIC's `PRINT#` with a `,`, `TAB`, or `SPC` writes blanks, where it
  was a `Syntax error`, and `DOPEN#`'s third item, when it is no `W`,
  is a slot, so `DOPEN#1, "F", Q` takes `Q` as one.
- The dispatch table is 1.10: `fs_open` has mode 3, to append, and
  `fs_size` takes a file opened to write. Mode 3 was error -25.

**Changes.**

- BASIC has the rest of BASIC 65's data files: `INPUT#N, V, W$`,
  `GET#N, A$`, which gives `""` at the end, `BPUT#N, X [, K]`,
  `APPEND#N, "NAME"`, which writes at a file's end, `PRINT#` with `,`,
  `TAB`, and `SPC`, a pattern of `DIR$`, `DIR$("", "*.TXT")`, and a
  slot of `DOPEN#`, `APPEND#`, and `DIR$`
  ([#186](https://github.com/MJoergen/NiceMonMEGA65/issues/186)). The
  new error 24 is `File data`. The monitor's `fs_open` has mode 3 for
  `APPEND#`, which reads a file's last sector back.
- BASIC has UDP for programs, such as a game of two boards:
  `UDP OPEN [P]`, `UDP SEND A$, P, D$`, `UDP CLOSE`, and `UDP` alone,
  which shows the port, and `UDP$`, the next datagram or `""`, which
  does not wait, with its source in `UDPIP$` and `UDPPORT`
  ([#194](https://github.com/MJoergen/NiceMonMEGA65/issues/194)).
- BASIC's cursor keys move as vim's: CRSR← and CRSR→ stay in the
  line, CRSR↑ and CRSR↓ go a whole line and keep the column, CRSR↓ at
  the last line no longer scrolls, and Page Up and Page Down move 30
  rows with the cursor in the rows shown
  ([#187](https://github.com/MJoergen/NiceMonMEGA65/issues/187)).
- BASIC's `PLAY` has `L`, which loops a voice's music until new music
  or `PLAY` alone ends it, `RPLAY(V)` gives the notes and rests a
  voice has still to play, and the instruments 16 to 19 are effects for
  games, a blip, a click, noise, and a laser
  ([#195](https://github.com/MJoergen/NiceMonMEGA65/issues/195)).
- BASIC has `CHAR C, R, A$ [, F [, B]]`, which writes text at a place
  in colors 0 to 15 without moving the cursor or scrolling, and
  `SCRCHR(C, R)` and `SCRCOL(C, R)`, which read a cell's character and
  colors ([#196](https://github.com/MJoergen/NiceMonMEGA65/issues/196)).
- BASIC has `ON FRAME GOSUB N`, which calls line `N` once a frame,
  before a statement or during `SLEEP`, `ON FRAME OFF`, and `FRAME`,
  the frame counter
  ([#193](https://github.com/MJoergen/NiceMonMEGA65/issues/193)). The
  check before each statement makes BASIC's programs some 1.5 percent
  slower.
- BASIC has statements for the sprites: `SPRITE N, ON [, B]`,
  `SPRITE N, OFF`, `SPRITE OFF`, `MOVSPR N, X, Y`, `SPRCOLOR N, I, R,
  G, B`, and `SPRDEF B, R, A$`, whose row is 32 hex digits or dots
  ([#192](https://github.com/MJoergen/NiceMonMEGA65/issues/192)). On
  the Nexys4DDR they give the new error 119, `No sprites`.
- BASIC's `HELP` has `KEY`.
- BASIC has `KEY(N)`, -1 while the key with the HID ID `N` is held,
  and else 0, for games
  ([#191](https://github.com/MJoergen/NiceMonMEGA65/issues/191)).
- BASIC has `HYPOT(Y, X)`, the square root of `Y * Y + X * X`, and
  `ATAN2(Y, X)`, the angle of the point (`X`, `Y`) from -π to π, as
  C's `hypot` and `atan2`, each one command of the FPU
  ([#197](https://github.com/MJoergen/NiceMonMEGA65/issues/197)).
- `HELP` and the lines of `HELP` after a `Syntax error` show the
  line that explains `S`, a card's slot, at column 20, under the texts
  of the lines above it.
- A write to `0xFFFFFF9D`, which hides or shows the ROM, takes effect
  for the next instruction, which may jump or call into the RAM under
  the ROM at once. Before, a program waited six instructions
  ([#188](https://github.com/MJoergen/NiceMonMEGA65/issues/188)).
- `nicemon.py sd ls` and `get` read the card after a `put`, `del`, or
  `mkdir` on a running core, where they refused it as not ready until
  a `DIR` on the board or `--hold`.

## V3.1 (2026-12-01)

**Upgrade notes.**

- nice_cpu is at `V3.1`. Its FPU reduces the argument of `SIN`, `COS`,
  and `TAN` by π/2 to any size
  ([nice_cpu#185](https://github.com/MJoergen/nice_cpu/issues/185)),
  so BASIC's `SIN(1E7)` is 0.420547793190783, where it was an
  `Illegal quantity` beyond 2^20 · π/2, and its commands take fewer
  cycles. A C program that calls `sin`, `cos`, or `tan` is built again
  with the C library of `V3.1`. The debug link stays version `0x10`.
- The board has sound
  ([#176](https://github.com/MJoergen/NiceMonMEGA65/issues/176)):
  nice_cpu's FM synthesizer, with the registers of Yamaha's YM2151,
  and its sample player, at `0xFFFFFF08`–`0xFFFFFF0F`, as in
  `niceemu` (nice_cpu's DEVICES.md §12). Their samples are summed and
  played on the audio jack, on the R6 through its audio DAC, and on the
  R3 by a 1-bit modulator, and on both MEGA65 boards over HDMI too.
  The MEGA65 draws a line between each source's samples, so that the
  DAC and HDMI, at rates of their own, add no false tones
  ([#181](https://github.com/MJoergen/NiceMonMEGA65/issues/181)).
  The Nexys4DDR has the synthesizer alone, on its mono jack, and the
  player's words read 0 there. These words were memory before, as on
  other boards and in `niceemu --no-sound`.
- The MEGA65's HDMI output is HDMI now, with the sound at 48 kHz, where
  it was DVI, with the picture alone
  ([#182](https://github.com/MJoergen/NiceMonMEGA65/issues/182)). A
  display gets the sound in audio packets between the lines, and an
  AVI InfoFrame with a VIC of 0, as 1280×1024 is not one of the video
  modes of the HDMI standard. A display on the R6 shows the picture
  and plays the sound. A display that rejects a VIC of 0 may show no
  picture, or play no sound: a core built with `G_HDMI_AUDIO` false in
  `synth/mega65/mega65.vhd` sends DVI, as before.
- BASIC's own RAM is 4K words, where it was 2K
  ([#178](https://github.com/MJoergen/NiceMonMEGA65/issues/178)), for
  the sound's instruments and queues. So a program at `0x8000` has 2K
  words less: 88K on the MEGA65, up to `0x1DFFF`, and 24K on the
  Nexys4DDR, up to `0xDFFF`. The stack starts at `0xFFFFE000`, and
  `LOAD` takes words below `0x1DC00` or `0xDC00`, BASIC's default
  `HIMEM`. A program that used the 2K words below `0xFFFFE800` moves
  down. `examples/sieve.bas` and `sieve.bin` moved from `0xC000` to
  `0xB000` for it.
- The monitor resets the sound at its start and when a program
  returns, as it clears the FPU, so a note that a program leaves
  sounding stops at the prompt.
- `USR` is a new keyword of BASIC
  ([#179](https://github.com/MJoergen/NiceMonMEGA65/issues/179)), and
  so are `OPM`, `SOUND`, `VOL`, `ENVELOPE`, `INSTRUMENT`, `PLAY`,
  `TEMPO`, `RPLAY`, `SAMPLE`, and `RSAMPLE`
  ([#178](https://github.com/MJoergen/NiceMonMEGA65/issues/178)), and
  `DOPEN`, `DCLOSE`, `LINE`, `SEEK`, `BGET`, `EOF`, `LOF`, and `DIR$`
  ([#180](https://github.com/MJoergen/NiceMonMEGA65/issues/180)), so a
  saved program with a variable of one of these names gets a `Syntax
  error`.
- The tools' old names, `tools/load.py`, `run.py`, `mon.py`,
  `sdcard.py`, `sdnbd.py`, `flash.py`, and `tftpd.py`, are gone, and
  so are the old names of the options that V2.4.1 renamed
  ([#159](https://github.com/MJoergen/NiceMonMEGA65/issues/159)).
  `tools/nicemon.py` runs each as a subcommand, and the notes of
  [V2.4.1](#v241-2026-11-21) have the table of the renamed options.

**New.**

- A program can hide BASIC's part of the ROM, `0x3000`–`0x7FFF`, or the
  whole ROM, so that the RAM under it is there instead: 20K or 32K
  words more for a program in assembly on the MEGA65
  ([#177](https://github.com/MJoergen/NiceMonMEGA65/issues/177)). Bit 0
  of `0xFFFFFF9D` hides BASIC's part, and bit 1 the whole ROM, and
  `mon.nasm` and `mon.h` name them. A write to the ROM's addresses now
  also writes the RAM under it, while the ROM is shown too, so a
  program fills it first, and cannot harm the ROM. The monitor shows the
  ROM again when the program returns, and so do a reset, a start, and a
  clear. `0xFFFFFF9D` read 0 and took no write before, and the I2C
  master's words end at `0xFFFFFF9C`, as before. doc/PROGRAMMING.md,
  "Hiding the ROM", has the rules.
- BASIC's `USR(A, X1, ...)` calls a routine of machine code in an
  expression, with up to four numbers in R1 to R4, and gives its R1,
  such as `N = USR(0x1C000, 3, 4)`. Unlike `SYS`, it prints nothing,
  and leaves the screen, the cursor, the font, the sound, and the
  network as the routine left them, so a program may call it many
  times a second. A word of 0 at `A` is the error 114, `No program`,
  which a `TRAP` takes. `basic/README.md`, "Machine code beside a
  program", compares the two.
- BASIC plays the sound
  ([#178](https://github.com/MJoergen/NiceMonMEGA65/issues/178)):
  `SOUND C, F, D` plays `F` Hz on channel `C`, 0 to 7, for `D`
  seconds, and the program goes on at once, as BASIC ends the note
  between statements and while it waits. `D` 0 holds the note, and
  `SOUND C, 0` and `SOUND` release it. `VOL N` sets the volume, 0 to
  15, and `OPM R, V` writes any register of the synthesizer. CTRL-C,
  an error, `RUN`, and `NEW` silence it. A board with no sound gives
  the new error 115, `No sound`. `SOUND C, F, D, I` plays the
  instrument `I`: 0 to 9 are in the ROM, the piano, the accordion, the
  calliope, the drum, the flute, the guitar, the harpsichord, the organ,
  the trumpet, and the xylophone, and 10 to 15 are the program's, which
  `ENVELOPE N, A, D, S, R [, CON, FB]` changes, or `INSTRUMENT N, P()`
  sets from the 46 elements of an array. With no `I` the note is a
  plain tone. `PLAY "S1", "S2", ...` plays music on up to 8 voices, in
  the language of BASIC 65 and BASIC 7, while the program goes on, such
  as `PLAY "O4 Q C D E F M H G G", "O3 H C E M W C"`. `TEMPO N` sets
  its tempo, `RPLAY(V)` tells whether a voice still plays, and `PLAY`
  alone stops the music. On the MEGA65, `SAMPLE A, N, R [, M]` plays
  `N` words of samples from the address `A` at `R` Hz, stereo, 16-bit,
  or 8-bit mono, and `RSAMPLE` counts the samples left; the Nexys4DDR
  gives the new error 116, `No sample player`. `SAMPLE "NAME"` plays
  the card's WAV file `NAME.WAV` as it reads it, PCM of 8 or 16 bits,
  mono or stereo, or gives the new error 117, `Bad WAV file`. A
  program's statements take 1.5 to 2 percent longer, for the check of
  a note's end. `basic/README.md`, "Sound", has the rules.
- BASIC reads and writes data files on the card
  ([#180](https://github.com/MJoergen/NiceMonMEGA65/issues/180)), with
  BASIC 65's names: `DOPEN#N, "NAME" [, W]` opens a file as channel 1
  or 2, to read or to write, `PRINT#N` writes to it, `LINE INPUT#N,
  A$` reads a line, `BGET(N [, K])` reads 1 to 4 bytes as a number,
  `SEEK#N, P` moves to the byte `P`, `EOF(N)` tells the end, `LOF(N)`
  the size, and `DCLOSE` closes it. `DIR$("PATH")` gives the first name
  in a folder, `DIR$` the next, and `LOF(0)` the size of that file. The new errors are 2, `File open`, 3, `File not open`, 6,
  `Not input file`, 7, `Not output file`, and 118, `Input past end`.
  `RUN`, `NEW`, `END`, CTRL-C, and an error that stops the program
  close the files. `basic/README.md`, "Data files", has the rules.
- A program can move in a file that it reads
  ([#184](https://github.com/MJoergen/NiceMonMEGA65/issues/184)): the
  dispatch table is 1.9, with entry 42, `fs_seek`, which sets the
  position where the next `fs_read` reads, and entry 43, `fs_size`,
  which gives the position and the size. A seek reads nothing from the
  card, so going back or on in a long file is as fast as a short read.
  A card's `BASIC*.ROM` of `V3.1` counts 44 entries, so a core of
  `V3.0`, whose table has 42, passes it over and starts its own BASIC.
- `nicemon.py sd put`, `del`, and `mkdir` leave the board running
  ([#185](https://github.com/MJoergen/NiceMonMEGA65/issues/185)), where
  they started it again from reset: a BASIC program being typed stays
  in memory, and the monitor's next `DIR` or `LOAD` reads the card
  again, as after a card taken out and put back. A file that a program
  had open is closed, and its next use is error 28. `--hold` starts the
  core again from reset, as before, and `format` and a writable
  `nicemon.py nbd` still do.
- `examples/twinkle.bas` plays Twinkle, Twinkle, Little Star, and
  `examples/tunes.bas` The Wellerman and Ievan Polkka, each on two
  voices with `PLAY`. The release's zip of the examples has them.

## V3.0 (2026-11-26)

**Upgrade notes.**

- nice_cpu is at `V3.0`, and NICE has no interrupts
  ([#169](https://github.com/MJoergen/NiceMonMEGA65/issues/169),
  [nice_cpu#162](https://github.com/MJoergen/nice_cpu/issues/162)):
  no IRQ, NMI, `INT`, `RTI`, or `WAIT`, and no timer. The words of
  `INT`, `RTI`, and `WAIT` are reserved control words, which halt the
  core with reason 2. Bits 31, 30, and 23..0 of the SR are F1, F0,
  and U, storage for software, with the conditions `?F1` and `?F0`.
  A program that used the timer polls the microsecond counter instead.
- `0xFFFFFF10`–`0xFFFFFF1F`, where the timer was, are memory, as in
  `niceemu`. The interrupt counter at `0xFFFFFF52` reads 0, and the
  fetch statistics have 14 causes, with OTHER at `0xFFFFFF7D`.
- `JMP`, `JMPR`, and `CALL` to an address are one word
  ([#172](https://github.com/MJoergen/NiceMonMEGA65/issues/172),
  [nice_cpu#192](https://github.com/MJoergen/nice_cpu/issues/192)),
  and `CALL` pushes through R13 in one step. The monitor is 22%
  smaller, 8427 words, and BASIC 23%, 13692 words, and BASIC takes
  6% fewer steps in `examples/sieve.bas`. A program that niceasm of `V3.0` assembles halts on
  a board of `V2.6` or older at its first such jump or call.
- The dispatch table keeps two words an entry, each now
  `MOVE PC, routine`, so a program built for an older table runs
  unchanged.
- A `BASIC*.ROM` on a card from before this release is refused, `for
  another monitor`, and one of this release on an older core too, as
  the version of the layout in its header is now 3
  ([BASIC_ROM.md](BASIC_ROM.md#the-image)): an older core would halt
  at its first jump. Each core then runs the BASIC in its own ROM.
- The debug link is version `0x10`, major 1: `0xFFFFFFD0`–`D3` and
  `0xFFFFFFD7` read 0, bits 6 to 10 of the control register read 0,
  and the reset notice is `b10`. The tools of `V3.0` stop on a board
  of `V2.6` or older, and those of `V2.6` on a board of `V3.0`.
- At a cold start and after a program, the monitor clears F1, F0, and
  U of the SR, where it cleared E and VBASE and stopped the timer.
- BASIC's `DIS` shows `JMP`, `JMPR`, and `CALL` of one word with
  their target, the conditions 6 and 7 as `?F0` and `?F1`, and the
  former `INT`, `RTI`, and `WAIT` as reserved control words. A
  `MOVE R15` of a constant alone is no longer shown as `JMP`, as that
  is now the one-word form, nor is the long form of a call to a
  constant shown as `CALL`.
- The on-board debugger has no states WAITING and PAUSED W, and its
  row 30 decodes `JMP`, `JMPR`, and `CALL` with their target.
- The demo's self-test has three tests, without the timer's.

## V2.6 (2026-11-24)

**Upgrade notes.**

- nice_cpu is at `V2.6`, and the character ROM has blocks and arrows
  at `0x80`–`0x99`, which were blank, as in its emulator
  ([#171](https://github.com/MJoergen/NiceMonMEGA65/issues/171),
  [nice_cpu#204](https://github.com/MJoergen/nice_cpu/issues/204),
  [SYSTEM.md](SYSTEM.md#the-font)). The code of each is the low byte
  of its Unicode code point: the blocks U+2580–U+258F at
  `0x80`–`0x8F`, and the arrows U+2190–U+2199 at `0x90`–`0x99`.
  `0x9A`–`0x9F` stay blank. A program that copies the ROM into the
  font RAM and draws its own glyphs there shows the same as before.
- The word at `0xFFFE3000`, row 0 of `0x80`, reads `0xFFFF` in this
  ROM, and 0 in that of an older core, so a program can tell the two
  apart. A BASIC from a card runs on an older core too, where
  `PEEK(0xFFFE3000)` reads 0.
- The font is in the FPGA, so it needs this release's bitstream or
  core file. A new ROM alone, with `make r6 ROMPATCH=`, keeps the old
  font.
- The weather display, `weather.bin`, shows the ROM's blocks and
  arrows, and no longer draws its own in the font RAM. So it needs
  this release's core, and says so on an older one.
- `HTTP$`, `URL$`, and `LISTO` are keywords of BASIC, and no names of
  variables any more: `URL$ = "X"` is `Syntax error; URL$ is a keyword`.
- `LIST` indents and right-aligns its lines, and `SAVE` writes them so
  ([#174](https://github.com/MJoergen/NiceMonMEGA65/issues/174)). A
  script that reads `LIST` over the line, or a file of `SAVE`, sees the
  blanks; `LISTO 0` lists as before. `LOAD` drops the blanks around a
  line's number, so they do not count toward its 254 characters.

**New.**

- BASIC's `LIST` indents the lines in loops, blocks, and procedures,
  and shows the parts of a line in colors on the screen: line numbers,
  names, numbers, strings, and remarks. `DIS`, `DUMP`, and `HELP` have
  colors too. `LISTO N` turns them on and off: 1 indents, 2 colors,
  and 3, the default, does both
  ([#174](https://github.com/MJoergen/NiceMonMEGA65/issues/174),
  [basic/README.md](../basic/README.md#how-listings-look)).
- BASIC reads web pages: `HTTP$(H$, P$)` fetches `http://H$P$` and
  gives its text, decoded from UTF-8, and `URL$(A$)` encodes a part of
  a path ([#170](https://github.com/MJoergen/NiceMonMEGA65/issues/170),
  [basic/README.md](../basic/README.md#http)). A failure is an error
  with `DS` and `DS$`, such as `HTTP status 404, No such page`, which a
  `TRAP` takes. It is plain HTTP alone, and the text has 255
  characters at most. `PRINT HTTP$("wttr.in",
  "/Copenhagen?format=3")` shows the weather.
- `examples/weather.bas` is the weather display rewritten in BASIC,
  which fetches with `HTTP$`. The examples' zip has it
  (`examples/README.md`, "The weather display in BASIC").
- `examples/chess.bas` is a very simple chess program in BASIC alone,
  after nice_chess, which plays a legal game against a player or
  against itself. The examples' zip has it (`examples/README.md`,
  "Chess in BASIC").
- BASIC's `CHR$(0x80)` to `CHR$(0x99)` print the blocks and the
  arrows ([basic/README.md](../basic/README.md)).
- The cursor key up at the top row of the screen scrolls back one row
  through the rows that left the top
  ([#173](https://github.com/MJoergen/NiceMonMEGA65/issues/173),
  [basic/README.md](../basic/README.md#the-statements)). While they
  are shown, the cursor keys up and down move a row further back or
  forward, down to the screen again, with the cursor on its row. Page
  Up and Page Down still move 27 rows, and `HELP` has a line for the
  keys.
- `make -C sim check-font`, part of `make test`, checks that the
  board's font is niceemu's, word for word. `font/gen_font_pkg.py`
  makes it from niceemu's font, not from Spleen's file. `make hwtest`
  checks that the board's character ROM has the blocks.

**Fixed.**

- `nicemon.py load --bas` and `run --bas` refused a line of a file
  that `SAVE` wrote when its indent took it past 254 characters, though
  `LOAD "NAME"` reads it. They now drop the blanks before a line's
  number, and all but one after it, as `LOAD` does
  ([tools/README.md](../tools/README.md#running-a-basic-program)).

## V2.5.1 (2026-11-23)

**Upgrade notes.**

- `BASIC-V2.5.1.ROM` on a card runs on the core of `V2.5` too, but
  its paths, below, need this release's core, whose monitor walks
  them. On the core of `V2.5`, a name with a `/`, such as
  `LOAD "GAMES/CHESS.BIN"`, and `DIR "GAMES"` are `File error 20, not
  a valid name` ([README.md](../README.md#a-new-basic)).
- The modules of the host tools that are not commands are in
  `tools/lib/`
  ([#166](https://github.com/MJoergen/NiceMonMEGA65/issues/166),
  [tools/lib/README.md](../tools/lib/README.md)). The commands and
  their options are as they were. A script of your own that imports
  one, such as `boardlink`, imports it as `from lib.boardlink import
  ...`.

**New.**

- The folders inside `NICE` are reached by paths
  ([#168](https://github.com/MJoergen/NiceMonMEGA65/issues/168),
  [monitor/README.md](../monitor/README.md#files)). `LOAD
  "GAMES/CHESS.BIN"` loads a file of the folder `GAMES`, `RUN`,
  `SAVE`, `BSAVE`, and `DELETE` take such a name too, and `DIR
  "GAMES"` lists the folder. TAB ends a directory's name with a `/`,
  and then completes the names inside it. A leading `/` is `NICE`
  itself, and a part that is empty, `.`, or `..` is `File error 20`,
  so a path never leaves `NICE`. A program's `fs_open` and `fs_delete`
  take the same paths. The ROM makes no folder: a PC makes one, or
  `nicemon.py sd mkdir GAMES` over the link, and `nicemon.py sd`'s
  `ls`, `get`, `put`, and `del` take paths too
  ([tools/README.md](../tools/README.md#the-files)). `make hwtest`
  checks a path on a card that has a folder inside `NICE`.
- `nicemon.py load --bas prog.bas` types a BASIC program's text into
  the board's BASIC from the PC, and then `RUN`, with no card and no
  TFTP server
  ([#167](https://github.com/MJoergen/NiceMonMEGA65/issues/167),
  [tools/README.md](../tools/README.md#running-a-basic-program)):
  `make load FILE=prog.bas ETH=IP ARGS=--bas`. `nicemon.py run --bas`
  runs it so too, and prints what `niceemu` prints.
- The examples have a BASIC program that calls a routine of machine
  code: `sieve.bas` loads `sieve.bin` above a lower `HIMEM`, calls it
  with `SYS`, and prints how long the sieve took in each
  ([examples_basic/README.md](../examples_basic/README.md#basic-with-machine-code)).
  Both files are in the examples' zip.
- The Nexys4DDR's USB keyboard shows CAPS LOCK and Num Lock on its
  LEDs, set by the board with no program
  ([#25](https://github.com/MJoergen/NiceMonMEGA65/issues/25)).

**Fixed.**

- Up, Down, and Left on the Nexys4DDR's USB keyboard typed 8, 2, and
  4. The board's PIC24, which turns the keyboard into PS/2, sends them
  as the keypad's keys. The keypad now follows Num Lock, which is off
  at the start, so these keys move the cursor. Num Lock gives the
  keypad's digits
  ([#165](https://github.com/MJoergen/NiceMonMEGA65/issues/165)).
- A `LOAD` of a `.bin` file with a word in the stack's first 1K words
  wrote over the stack that the `LOAD` ran on. Such a line is now
  skipped, as one outside a program's RAM is, which ends at `0x1E3FF`
  on the MEGA65 and at `0xE3FF` on the Nexys4DDR
  ([basic/README.md](../basic/README.md#loading-without-a-host)).
- A `TRAP` takes a failure of `LOAD "NAME"` and `RUN "NAME"` of a
  BASIC program's text that comes before the file's first line with a
  number, such as no card, a file that is not there, or a first line
  without a number, as the program is still whole. The program
  stopped at each of them. From that line on, the load replaces the
  program, and a `TRAP` does not take its errors
  ([basic/README.md](../basic/README.md#failures-of-the-files-and-the-network)).
- `SAVE ""` is `File error 20, not a valid name`. It wrote a file
  named `.BAS`, as the extension went onto the empty name.

## V2.5 (2026-11-22)

**Upgrade notes.**

- nice_cpu is at `V2.5`, and the screen has 80×28 characters, where
  it had 80×25, as in its emulator
  ([#157](https://github.com/MJoergen/NiceMonMEGA65/issues/157),
  [nice_cpu#203](https://github.com/MJoergen/nice_cpu/issues/203)).
  With the debugger's strip under them, the 32 rows fill the
  1280×1024 picture, with no black lines above and below. The cursor's
  row goes to 27, and so do `CURSOR` and `scr_moveto`, and the chunky
  mode has 160×112 pixels, where it had 160×100.
- The scrollback has 381 rows on the MEGA65 and 74 on the
  Nexys4DDR, where it had 384 and 77, and Page Up and Page Down move
  27 rows.
- A `BASIC*.ROM` on a card from before this release is refused, `for
  another monitor`, as its screen editor counts 25 rows: the version
  of the layout in its header is now 2
  ([BASIC_ROM.md](BASIC_ROM.md#the-image)).
- The debugger's page shows 25 rows of memory, where it showed 22, and
  Page Up and Page Down move its window 200 words. The strip is rows 28
  to 31.
- The old names of the host tools, `load.py`, `run.py`, `mon.py`,
  `sdcard.py`, `sdnbd.py`, `flash.py`, and `tftpd.py`, and their old
  options, stay until V3.1, and not until V2.5, as the notes of V2.4.1
  said ([#159](https://github.com/MJoergen/NiceMonMEGA65/issues/159)).
- A statement of the card or the network that fails, such as `LOAD`
  of a file that is not there, now stops the program, where the
  program went on after its message. A `TRAP` takes it, with `ER` 4,
  5, 112, or 113, and `DS` and `DS$` tell what failed
  ([#158](https://github.com/MJoergen/NiceMonMEGA65/issues/158)). A
  line typed prints the same message as before, but stops there, so
  the statements after it on the line do not run.
- BASIC has new keywords, which are no longer names of variables:
  `TRAP`, `RESUME`, `ER`, `EL`, `ERR$`, `DS`, `DS$`, `TI`, `SLEEP`,
  `FOREGROUND`, `BACKGROUND`, `CURSOR`, `RCURSOR`, and `OFF`. A saved
  program with a variable of one of these names still loads, but the
  statement that sets the variable is a `Syntax error` when it runs,
  such as `Syntax error; TI is a keyword in 10`
  ([#164](https://github.com/MJoergen/NiceMonMEGA65/issues/164)),
  and runs once the variable is renamed. No names are reserved for
  later keywords
  ([#160](https://github.com/MJoergen/NiceMonMEGA65/issues/160)).

**New.**

- BASIC has whole numbers: a name with `%`, such as `COUNT%`, and
  arrays of them, `DIM F%(N)`, whose elements take one word each,
  half the room of numbers
  ([#161](https://github.com/MJoergen/NiceMonMEGA65/issues/161),
  [basic/README.md](../basic/README.md#numbers)). A number stored in
  one is cut toward zero, as `POKE` cuts it, and one past a signed
  word is an `Illegal quantity`. A `%` in a name was a `Syntax error`.

**Fixed.**

- `nicemon.py mon --help` has the same form as the other subcommands'
  help, with `mon` in its usage line
  ([nice_cpu#202](https://github.com/MJoergen/nice_cpu/issues/202)).
- `INPUT` of an array's element with a subscript outside, such as
  `INPUT A(99)`, is a `Bad subscript`, as in any statement. It was
  `Redo from start`, again and again, until CTRL-C. A number that the
  variable cannot take is `Redo from start` as before.

## V2.4.1 (2026-11-21)

**Upgrade notes.**

- The host tools are one command, `tools/nicemon.py`, with a
  subcommand for each: `load`, `run`, `mon`, `sd`, `nbd`, `flash`, and
  `tftpd` ([#156](https://github.com/MJoergen/NiceMonMEGA65/issues/156),
  [tools/README.md](../tools/README.md)). The link's options go after
  the subcommand: `tools/load.py --eth IP prog.bin` is
  `tools/nicemon.py load --eth IP prog.bin`. The `make` targets keep
  their names.
- Each option has one meaning in all subcommands, and each idea one
  name: `--hold` holds the core, which `load` then leaves held, and
  `sd` and `nbd` start again from reset at their end. So these options
  are renamed:

  | Old | New |
  |---|---|
  | `load.py --no-run` | `nicemon.py load --hold` |
  | `run.py -i`, `-d`, `-s` | `nicemon.py run --input`, `--dump`, `--screen` |
  | `run.py -2004` | `nicemon.py run --ide2004` |
  | `flash.py --slot N` | `nicemon.py flash --flash-slot N` |
  | `tftpd.py --addr A --port P` | `nicemon.py tftpd --listen A:P` |
  | `tftpd.py --timeout` | `nicemon.py tftpd --retry-wait` |

  `make flash SLOT=N` and `make tftpd TFTP_PORT=P` are as they were.
- The old names, `load.py`, `run.py`, `mon.py`, `sdcard.py`,
  `sdnbd.py`, `flash.py`, and `tftpd.py`, still run and call
  `nicemon.py`. They take the old options too, with a warning that
  names the new one. V2.5 removes them.
- The subcommands print their errors, warnings, and progress on
  stderr, after `nicemon.py SUBCOMMAND: `, so stdout carries only the
  console and the data: `load`'s progress, `sd`'s `put`, `del`,
  `mkdir`, and `format` reports, and `tftpd`'s transfers among them.
  `flash` reports without `[PASS]` and `[FAIL]`. The exit status is
  1 for an error, 2 for one of the command line, 130 after Ctrl-C, and
  141 when stdout closes early; `run` keeps the program's status
  ([tools/README.md](../tools/README.md)).
- `DATA`, `READ`, `RESTORE`, `DEF`, `ON`, `DO`, `LOOP`, `EXIT`,
  `ENDIF`, `ENDPROC`, `LOCAL`, `WHILE`, `UNTIL`, `LEN`, `ASC`, `VAL`,
  and `INSTR` are keywords, and no names of variables any more.
- A name that starts with `FN` or `PROC` and goes on, such as `FNORD`
  or `PROCESS`, is a function's or a procedure's, and no variable:
  `PROCESS = 2` is an `Undefined procedure`
  ([basic/README.md](../basic/README.md#numbers)).
- An `IF X THEN` that ends its line starts a block of lines, up to an
  `ENDIF`, where it did nothing. Without the `ENDIF` it is a `Missing
  ENDIF`.
- A card's `BASIC-V2.4.ROM` fits this core, so the monitor still takes
  it, with `older than the core's V2.4.1`, in place of the core's own
  BASIC. The board then runs the BASIC of V2.4, which has no strings.
  Copy `BASIC-V2.4.1.ROM` beside it, or remove it with
  `DELETE "BASIC-V2.4.ROM"` ([README.md](../README.md#a-new-basic)).

**New.**

- BASIC has strings
  ([#116](https://github.com/MJoergen/NiceMonMEGA65/issues/116),
  [basic/README.md](../basic/README.md#strings)): the variables `A$`
  and the arrays `A$(I)`, of up to 255 characters, `+`, the
  comparisons, and the functions `LEN`, `ASC`, `VAL`, `INSTR`, `CHR$`,
  `STR$`, `HEX$`, `LEFT$`, `MID$`, and `RIGHT$`. `TIME$` is the
  clock's date and time, and an assignment sets it. `INPUT` and `GET`
  read strings, and `DATA`, `READ`, and `RESTORE` keep a program's
  numbers and strings in its lines. A string in a statement is a
  string expression, as in `LOAD N$ + ".BIN"`. `Type mismatch`,
  `String too long`, and `Out of data` are new errors.
- BASIC has structure
  ([#119](https://github.com/MJoergen/NiceMonMEGA65/issues/119),
  [basic/README.md](../basic/README.md#programs)): `ON X GOTO` and
  `ON X GOSUB`; the functions of `DEF FNA(X, Y$) = E`, on one line or
  over lines up to `= E`; the procedures of `DEF PROCA(X, Y$)`, up to
  `ENDPROC`, with parameters and `LOCAL` variables, which call
  themselves; `DO` and `LOOP`, with `WHILE`, `UNTIL`, and `EXIT`; and
  `IF`, `ELSE`, and `ENDIF` over lines.
- `nicemon.py --version` prints the tags of the repository and of
  nice_cpu, and `nicemon.py help SUBCOMMAND` a subcommand's help, in
  which the link's options are a group of their own.
- BASIC's `SAVE "NAME", "IP"` and `BSAVE "NAME", A, N, "IP"` write the
  program, or the words, to a TFTP server, as `LOAD "NAME", "IP"`
  reads them, so a board with no card saves to a PC
  ([#155](https://github.com/MJoergen/NiceMonMEGA65/issues/155),
  [basic/README.md](../basic/README.md)). `SAVE "NAME", "IP"` was an
  error. CTRL-C stops `SAVE`, and tells the server to drop the file.
- `nicemon.py tftpd --write`, and `make tftpd ARGS=--write`, take
  these files, which replace those of the same name. Without
  `--write` the server refuses them, as TFTP has no login. A file is
  written to a temporary name and renamed at the end, so a transfer
  that fails leaves no half file
  ([tools/README.md](../tools/README.md#nicemonpy-tftpd)).

**Fixed.**

- `DIR "IP"` that failed, with no IP address or no answer, after a
  `LOAD` that wrote a word below `HIMEM`, did a `NEW`, and so lost the
  program typed since.
- A character that a program or a `POKE` left on the row where the
  next line is typed was part of that line at RETURN, and so a
  `Syntax error` that the line did not explain. BASIC blanks the rest
  of the row after `READY.`, `INPUT`'s prompt, and `AUTO`'s number
  ([basic/README.md](../basic/README.md)).
- After output that filled a row to its last column, what came next
  at the start of the row below, `READY.` or the status of `SYS`, was
  part of that line for the editor, and so was a row that a program
  wrote from its start after `scr_moveto` to where the wrap left the
  cursor. `scr_moveto` and the end of a program now end the line
  ([monitor/README.md](../monitor/README.md#the-dispatch-table)). The
  fix is in the monitor, whose dispatch table is still 1.8, so it
  comes with the new core: `BASIC-V2.4.1.ROM` on a core of V2.4 runs
  without it.

**Tests.**

- `make ecma55` runs the ECMA-55 conformance suite, the 208 programs
  that bas55 2.0 ships, on BASIC in `niceemu`, and compares each
  program's outcome with `basic/test/ecma55.expected`. It fetches the
  programs the first time, so CI does not run it
  ([basic/README.md](../basic/README.md#testing)).
- `make -C basic test` has the runs `str`, `struct`, and `proc`, of
  the strings and the structure, and the benchmark `str.bas`, which
  fills the heap with strings until it is swept.
- `basic/test/tftp.py` runs the writes against scripted frames, and
  `make tftptest` against `nicemon.py tftpd --write`, with `curl -T`
  as a standard client of the server.
- `make hwtest ETH=IP` saves a program and words with `SAVE` and
  `BSAVE` to `nicemon.py tftpd --write` on this computer, and loads
  them back.

## V2.4 (2026-11-20)

**Upgrade notes.**

- nice_cpu is at `V2.4`. Its FPU's `DIGITS` rounds once, so `PRINT`
  writes the digits of C's `%.15G`, where about one number in a
  hundred had another last digit
  ([#154](https://github.com/MJoergen/NiceMonMEGA65/issues/154),
  [nice_cpu#200](https://github.com/MJoergen/nice_cpu/issues/200)).
  `-41610939429.7131` was `-41610939429.713`.
- BASIC starts at `0x3000` in the ROM, where it started at `0x4000`,
  so that it has room for its next stages. A card's `BASIC*.ROM` from
  before V2.4 does not fit this core, nor a V2.4 file an older core:
  the monitor passes over it, "not a BASIC image", and runs the core's
  own BASIC. The link's writes reach the ROM from `0x3000` on
  ([doc/BASIC_ROM.md](BASIC_ROM.md#basics-part-from-0x3000)).
- The demo's F11 tests the RAM from `0xB000` to `0xCFFF`, where it
  tested up to `0xDFFF`, and its screen says so.
- `SAVE "NAME", A, N`, which wrote words as a `.bin` file, is now
  `BSAVE "NAME", A, N`, and the old form is a `Syntax error`.
  `SAVE "NAME"` still writes the program as text.
- A number after the name of `LOAD`, `SAVE`, and `RUN` is a slot,
  where it was a `Syntax error`.
- The tokens of the statements from `BSAVE` on changed. A program
  keeps its text on a card, so only a dump of the tokens shows it.
- `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`, `ATAN`, `LOG`, `LOG2`, `LOG10`,
  `EXP`, `RND`, `PI`, `BSAVE`, `AUTO`, and `RENUMBER` are keywords, so
  a program with a variable of one of these names is a `Syntax error`
  at that line.

**New.**

- BASIC has the functions `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`,
  `ATAN`, `LOG`, `LOG2`, `LOG10`, and `EXP`, the power `^`, `PI`, and
  `RND`, on the FPU's functions of nice_cpu's `V2.4`
  ([#117](https://github.com/MJoergen/NiceMonMEGA65/issues/117),
  [basic/README.md](../basic/README.md#numbers)). Each is within 1 ulp
  and gives the same bits on the board as in `niceemu`. `RND(-1)`
  repeats its numbers, and `RND(0)` takes them from the cycle counter.
- `sdcard.py format`, and `make sdcard CMD="--slot N format"`, erase
  the card in a slot and write a new FAT32 with the folder `NICE`, with
  no PC slot ([#142](https://github.com/MJoergen/NiceMonMEGA65/issues/142)).
  It asks for the slot's number to be typed, and refuses a
  write-protected card, one that is not blank without `--force`, and
  the MEGA65's card with its system partition without `--system`
  ([tools/README.md](../tools/README.md#nicemonpy-sd)).
- BASIC has a screen editor, as the C64's: the cursor keys move over
  the screen, typing inserts, DEL closes the gap, and RETURN takes the
  line the cursor is in, of up to four rows and 254 characters, so a
  listed line can be changed and entered again
  ([#118](https://github.com/MJoergen/NiceMonMEGA65/issues/118),
  [basic/README.md](../basic/README.md)). The cursor keys up and down
  no longer scroll back; Page Up and Page Down still do. A line that
  the tokenizer refuses is shown again after the error, with the
  cursor at it, when no key waits. `DELETE N-M` deletes lines,
  `RENUMBER` numbers them again with their jumps, and `AUTO` types
  the numbers of the lines.
- The dispatch table is 1.8, with entry 41, `scr_links`: the rows of
  the screen that go on from the row above, which `mon_putc` keeps as
  it wraps, ends, and scrolls the rows, for BASIC's screen editor
  ([#118](https://github.com/MJoergen/NiceMonMEGA65/issues/118),
  [monitor/README.md](../monitor/README.md#the-dispatch-table)).
- `DIR` shows the slot of the card that it lists:
  `Directory of NICE in slot 0`.
- `LOAD "NAME", SLOT`, `SAVE "NAME", SLOT`, `BSAVE "NAME", A, N, SLOT`,
  `DELETE "NAME", SLOT`, and `RUN "NAME", SLOT` mount the card in
  `SLOT` first, as `DIR SLOT` does, and the statements after them use
  that card.

## V2.3.2 (2026-11-19)

**Upgrade notes.**

- A number in a statement is an expression, and must fit a signed
  word, -2147483648 to 2147483647. `SYS 4294967040`, `DIR 4294967295`,
  and the other numbers of 2^31 and more are an `Illegal quantity`,
  where stage 1 took them as words: write `SYS 0xFFFFFF00` or
  `SYS -256` instead. A letter or a point right after a number is a
  `Syntax error`, and `SYS 1E3` and `SYS 32768.` are numbers
  ([#113](https://github.com/MJoergen/NiceMonMEGA65/issues/113)).
- A name glued to a keyword, such as `SYS0X8000`, is a variable, and
  no statement.
- BASIC's program starts at `0x8000`, and its variables and arrays
  follow it. A `LOAD` of a `.bin` file that writes below `HIMEM`, as
  one at `0x8000` does, ends with a `NEW`, and at `READY.`; one that
  writes no word ends its line
  ([#114](https://github.com/MJoergen/NiceMonMEGA65/issues/114)).
- `INPUT`, `GET`, `DIM`, `HIMEM`, and the other keywords of stage 3
  are no names of variables any more.
- `LOAD "NAME"` with a name that does not end in `.BIN` loads BASIC's
  program `NAME.BAS`, where it was an error, and `SAVE "NAME"` with no
  address writes it, where it was a `Syntax error`
  ([#60](https://github.com/MJoergen/NiceMonMEGA65/issues/60)).
- The tokens of `SYS`, `POKE`, `BAUD`, `DUMP`, and `DIS` changed. A
  program keeps its text on a card, so only a dump of the tokens shows
  it.

**BASIC.**

- Stage 2, the numbers: expressions on the FPU, with `+`, `-`, `*`,
  `/`, `DIV`, `MOD`, `<<`, `>>`, the comparisons, `NOT`, `AND`, `OR`,
  `XOR`, `ABS`, `SGN`, `INT`, `SQR`, and `PEEK`; constants with a
  fraction or an exponent; variables with names of up to 16 characters,
  and `LET`; `PRINT` and `?`, with `;`, `,`, `TAB`, and `SPC`; `POKE`;
  colons between statements; and the errors in full text
  ([#113](https://github.com/MJoergen/NiceMonMEGA65/issues/113),
  [basic/README.md](../basic/README.md#numbers)).
- Stage 3, the programs: lines with numbers, `LIST`, `RUN`, `NEW`,
  `CLR`, `GOTO`, `GOSUB` and `RETURN`, `IF` with `THEN` and `ELSE`,
  `FOR` and `NEXT` with `STEP`, `END`, `STOP`, `CONT`, `REM`, `INPUT`
  of numbers, `GET`, `DIM` with one or two dimensions, `HIMEM`, the
  break key, CTRL-C, and a ring of the keys typed while a program runs.
  An error in a program says its line: `Syntax error in 20`
  ([#114](https://github.com/MJoergen/NiceMonMEGA65/issues/114),
  [basic/README.md](../basic/README.md#programs)).
- Stage 4, the files: `SAVE "NAME"` writes the program to the card
  as text, `NAME.BAS`, and `LOAD "NAME"` reads it back, or a text
  written on a PC, and stops at the first line that cannot be stored.
  `RUN "NAME"` loads and runs a program, or a `.bin` file at `0x8000`,
  so `RUN "CHESS.BIN"` starts nice_chess, and a program may run the
  next. `LOAD` and `RUN` read from a TFTP server too, with its IP
  address as their second argument
  ([#60](https://github.com/MJoergen/NiceMonMEGA65/issues/60),
  [basic/README.md](../basic/README.md#the-statements)).
- A line with more tokens than BASIC has room for is `Line too long`.
- Rugg/Feldman's benchmarks 1 to 7 and the sieve are in `basic/bench/`,
  with their steps in `niceemu` in
  [doc/BASIC.md](BASIC.md#the-benchmarks).

**Fixed.**

- `DIR "IP"` leaves out the bytes of a listing that are not printable
  ASCII, such as those of a name in UTF-8, and shows the first 77
  characters of a line, as `V2.3` did, and it leaves out a DEL too. In
  `V2.3.1` it showed each such byte as `0x7F`, which a terminal on the
  serial line may take as a DEL, and cut a line after 76 characters
  with a `0x7F` at its end, as `LOAD` marks a line that it skips.

## V2.3.1 (2026-11-19)

**Upgrade notes.**

- A program under the monitor has 2K words less RAM: 90K words on the
  MEGA65, `0x8000` to `0x1E7FF`, and 26K on the Nexys4DDR, to
  `0xE7FF`. BASIC has 2K words of variables of its own below the
  monitor's, at `0xFFFFE800`, where SP starts now, below
  `0xFFFFF000`. `LOAD` and `load.py --monitor` refuse a word from
  there up ([#152](https://github.com/MJoergen/NiceMonMEGA65/issues/152)).
- The ROM is two images, the monitor's at `0x0000` and BASIC's at
  `0x4000`, from the new folder `basic/`. `make rom` builds it into
  `build/rom.bin`, in place of `make monitor` and
  `monitor/build/monitor.bin`, which is gone: an old copy of that file
  has no BASIC. Give `ROM=build/rom.bin`, `ROMPATCH=build/rom.bin`, and
  `--rom build/rom.bin` instead. `make -C basic test` runs BASIC's
  tests ([#152](https://github.com/MJoergen/NiceMonMEGA65/issues/152)).

**New.**

- The dispatch table is 1.6, with 5 entries more, 32 to 36, which BASIC
  uses and programs may too: `con_getline`, BASIC's line with the
  scrollback and TAB; `bin_line`, a line of a `.bin` file, as `LOAD`
  reads it; `clock_set`, the clock with the MEGA65's real-time clock;
  `net_servers`, the DHCP server and the NTP server; and
  `mon_restore`, the state after a program
  ([#152](https://github.com/MJoergen/NiceMonMEGA65/issues/152)).
  `IP "A.B.C.D"` sets the address through `net_set`, so the address
  that the station has already leaves a host's connection over TCP
  alone; before, every write broke it. `DIR` reads the folder through
  `fs_open` and `fs_readname`, as a program does, so after a program
  that left both file handles open it says `File error 23, too many
  open files`, as `LOAD` and `SAVE` do; `DIR 0` mounts the card again,
  which closes them. A poll stops at the datagram that the UDP
  endpoint holds, and `udp_recv` polls only when none is held, so
  datagrams that come together are no longer lost; `NTP` and TFTP run
  on the UDP entries. `mon.nasm` has the errors of the network's
  entries, `MON_E_NOIP` to `MON_E_TEOF`, as `mon.h` has them, and both
  have the outputs of `mon_out`, `MON_OUT_LINE` and `MON_OUT_SCREEN`.

- BASIC's image has a header after its two vectors, with its length,
  a checksum, and its version, and `make rom` writes it as a file for
  a card too, `basic/build/basic.rom`; `tools/basic_rom.py` fills in
  the header and checks it. It is the first step of BASIC from a
  card's file
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).
- BASIC's half of the ROM, `0x4000`–`0x7FFF`, takes writes: the link's
  always, with the ROM shown, and the core's until its first write to
  the monitor's half, `0x0000`–`0x3FFF`, which locks it until the FPGA
  is configured again. A write to the monitor's half is still dropped.
  The Nexys4DDR's ROM takes no writes, as its block RAMs are too few,
  so it runs its bitstream's BASIC
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).
- At the first cold start after a configuration, the monitor loads
  BASIC from a card: of the files `BASIC*.ROM` in the folder `NICE` of
  either slot, the one with the highest version that passes its checks,
  with a line that names it. A file that fails says why, and the next
  one is tried; with none, the bitstream's BASIC runs. Then the cold
  start locks BASIC's half. A program that a host loaded at `0x8000`
  before that stays, and the bitstream's BASIC runs it, with no card
  read
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).
- The dispatch table is 1.7, with 4 entries more, 37 to 40:
  `mon_build`, the monitor's version; `con_key`, a byte of the console
  with or without a wait; `scr_back`, the scrollback; and
  `fs_complete`, TAB on a line of the caller's. The banner and `VER`
  show the monitor's version and BASIC's, `NiceMon V2.3.1, BASIC
  V2.3.1`. The size of BASIC's RAM is in its header, from which the
  monitor takes SP and the end of a program's RAM
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).
- `load.py --basic FILE` puts an image of BASIC into the ROM over the
  link, until the next configuration, and `make load ARGS=--basic`
  passes it on. `load.py` and `run.py` set "keep" in a ROM image that
  they load at 0, so that its monitor does not load a card's BASIC in
  its place, and take the end of a program's RAM from BASIC's header.
  `make hwtest` checks BASIC's half of the ROM, and the load from a
  card after the configuration
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).
- A release has BASIC alone as a file of its own, `BASIC-V2.3.1.ROM`,
  for the folder `NICE` of a card, which the MEGA65's core of this
  release and later ones run at power-up in place of their own BASIC
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)).

**Changes.**

- `LOAD` skips a line of a file, from the card or a TFTP server, that
  has a byte that is not printable ASCII, other than TAB, CR, or LF.
  Before, such a byte was dropped, but for DEL, so that a damaged line
  could write another address or word. Blanks after a line's 76
  characters are dropped in all three kinds of `LOAD`, so a line with
  many blanks at its end loads, and one with text there is skipped;
  before, a line of more than 76 blanks from the card hid what came
  after them
  ([#151](https://github.com/MJoergen/NiceMonMEGA65/issues/151), L1 and
  L2). The card's `LOAD` and TFTP's now share one parse of the lines,
  which saves 137 words in the ROM (L3). When an error ends a `LOAD`
  from the card or a TFTP server after it read a line, it prints the
  words loaded and the lines skipped before the error, as those words
  are in the RAM (L4).
- BASIC's `0x` without digits is no number, so `DUMP 0x, 1`, `DIS 0x,
  1`, and `BAUD 0x` are a Syntax error, and so is `DIR 0x"1.2.3.4"`;
  `DIR 99999999999"1.2.3.4"` is an Illegal quantity. Before, they ran
  as without the number. `MAC ""` says that it is no MAC address, as
  `IP ""` does, and `DIR` with a slot from 2^31 up says `File error
  27, no such slot`, where it listed the card mounted
  ([#151](https://github.com/MJoergen/NiceMonMEGA65/issues/151), S1,
  S2, S5, and B1).
- `DELETE`, and `SAVE` over a file, finish when the file's chain of
  clusters meets a free cluster, as a damaged chain or one with a loop
  does. Before, they said `File error 26` after the directory entry was
  changed already, and `SAVE` left the file empty. A file whose name
  has a character outside ASCII is reached by its name as `DIR` shows
  it, with a `?` for that character: `DELETE "caf?.bin"` deletes
  `café.bin`. Before, a file whose 8.3 name was not ASCII could not be
  opened, loaded, or deleted at all
  ([#151](https://github.com/MJoergen/NiceMonMEGA65/issues/151), B3 and
  B5).
- `DELETE` and `fs_delete` delete all the long-name entries right before
  the file's entry, also those whose checksum does not fit it, which
  were left as orphans for `fsck.fat`. `fs_read` of a file whose chain
  of clusters is shorter than its size gives the bytes up to the break,
  and error -26 at the next call; before, they were in the buffer but
  not counted. A handle of the folder sees the entries made and deleted
  while it is open, where it showed its sector as it read it. A write
  to a full card no longer writes FSInfo. A mount fails with `File error
  26` when the volume is larger than its partition or the card, as its
  end guards every write, and with error 16 when a FAT32 boot sector
  has a 16-bit total of sectors
  ([#151](https://github.com/MJoergen/NiceMonMEGA65/issues/151), B2, B4,
  B7, B8, and B9).

## V2.3 (2026-11-17)

**Upgrade notes.**

- nice_cpu is at `V2.3`. Its FPU computes the functions `SIN` to
  `HYPOT`, and the functions of `math.h` run on it, with other bits in
  the last place than before. The float library in software is gone,
  and so is `nicebuild.py --no-fpu`. A program with floats checks for
  the FPU at its start, and traps with code 9, "no FPU", on a
  bitstream or core file before `V2.2`
  ([#150](https://github.com/MJoergen/NiceMonMEGA65/issues/150)).
- In a C program, `getchar`, `fgets`, and `scanf` return a CR as
  `'\n'`, and a CR LF as one `'\n'`.

**New.**

- The MEGA65 has the chunky mode of the screen, 160×100 pixels of one
  word each, which a write of 1 to the mode word at `0xFFFFFF87`
  selects, as in the emulator. The Nexys4DDR has only the text: its
  mode word stays 0, so that a program sees that the mode is missing
  ([#144](https://github.com/MJoergen/NiceMonMEGA65/issues/144),
  [SYSTEM.md](SYSTEM.md#the-chunky-mode)).

**Changes.**

- `help` in `tools/mon.py` is nicedbg's own, one line for each command
  as before, and its console is nicedbg's, which passes Enter as CR
  ([#143](https://github.com/MJoergen/NiceMonMEGA65/issues/143)).

**Tests.**

- `make hwtest` checks the mode word: 1 is kept on the MEGA65 and not
  on the Nexys4DDR, and another value and the clear make it 0. `tb_text`
  checks a whole frame in the chunky mode, with a display offset that
  wraps at the end of the screen.

## V2.2.1 (2026-11-17)

**Upgrade notes.**

- The monitor's commands are now the statements of the ROM's BASIC,
  stage 1 of its interpreter
  ([#112](https://github.com/MJoergen/NiceMonMEGA65/issues/112),
  [doc/BASIC.md](BASIC.md#the-main-loop)). BASIC prints `READY.` where
  the monitor printed `> `. Keywords are in either case, names are in
  quotes, and numbers are decimal, or hex after `0x`: `r` is
  `SYS 0x8000`, `load hello.bin` is `LOAD "HELLO.BIN"`, `l` is `LOAD`,
  `tftp IP NAME` is `LOAD "NAME", "IP"`, `tftp IP PAT` is
  `DIR "IP", "PAT"`, `save NAME A N` is `SAVE "NAME", 0xA, N`, `del` is
  `DELETE`, `i` is `IP` and `DHCP`, `m` is `MAC`, `time ntp` is `NTP`,
  `d` is `DUMP`, `u` is `DIS`, `c` is `CLS`, `v` is `VER`, `h` is
  `HALT`, and `?` is `HELP`. `HELP` lists them
  ([basic/README.md](../basic/README.md#the-statements)).
- `tools/load.py --monitor` and `run.py --monitor` type `SYS 0x8000`.
  A program under the monitor starts with its stack 1 word lower.
- The ROM is assembly only
  ([#115](https://github.com/MJoergen/NiceMonMEGA65/issues/115),
  [#148](https://github.com/MJoergen/NiceMonMEGA65/issues/148), and
  [#149](https://github.com/MJoergen/NiceMonMEGA65/issues/149)): its
  C code, FAT32, the clock, and BASIC's scanner, is NICE assembly now,
  and does what it did. The monitor is 13865 words, where V2.2's was
  22609, so 18903 words of the ROM are free, where 10159 were.
  Building the monitor, and a bitstream with it in the ROM, no longer
  needs clang. A program in C is built as before.

**New.**

- A line that is no statement gets `Syntax error` and the help of its
  statement, and a number that does not fit 32 bits `Illegal quantity`.
- `SAVE` adds `.BIN` to a name without an extension, and `LOAD` takes
  only `.BIN` names, as other files are for later stages of BASIC.
- TAB opens the quote of the name it completes.

**Fixed.**

- A card put into the R3's slot 1 in place of another no longer fails
  every command with SD error 3 until a reset. That slot has no card
  detect, so the ROM kept the old card's mount. Now an SD error drops
  the mount, and a file statement with no file open tries once more,
  which starts the new card up.
- A FAT32 volume whose FATs leave no cluster in it is refused with
  error 26. It takes a damaged or a crafted boot sector.

## V2.2 (2026-11-15)

**Upgrade notes.**

- nice_cpu is at `V2.2`, with a floating-point unit, the FPU, at
  `0xFFFFFF88`–`8F`. Every board has it, as the emulator does, and
  `nicebuild.py` joins the float library that uses it. The screen's
  registers end at `0xFFFFFF87`, where they took `80`–`8F`; only
  `80`–`86` were ever used.
- A program with floats that `nicebuild.py` builds needs the FPU,
  which the bitstreams and core files have from this release on. On an
  older one it computes wrong results and reports nothing.
  `nicebuild.py --no-fpu` builds it for an older one, with the float
  library in software, as before.
- nicewasm's `--library-memory` and `--ram-bytes`, and nicebuild's
  `--ram-bytes`, are gone; `--memory-bytes` replaces them. None of the
  builds here used them.
- `niceemu` refuses a program that loads no word at 0, such as one at
  `0x8000` for the monitor. Run that one with the monitor joined in
  front, `cat monitor/build/monitor.bin prog.bin`, as before.
- With `niceemu --step-time`, a write to `TIME_SKIP`, `0xFFFFFF5F`,
  skips time. The board ignores the write.

**New.**

- In the monitor, TAB completes the name of a file of the card's folder
  `NICE`, as Bash does: the rest of the name when one file matches, the
  start that they share when several do, and a list of them at a TAB
  that adds nothing
  ([#137](https://github.com/MJoergen/NiceMonMEGA65/issues/137),
  [basic/README.md](../basic/README.md#the-statements)).
- `sdcard.py mkdir`, and `make sdcard CMD=mkdir`, make the folder `NICE`
  on a card that has FAT32 but not the folder, with no PC slot
  ([#140](https://github.com/MJoergen/NiceMonMEGA65/issues/140)). The
  tool's errors for a card without the folder, or without FAT32, say
  what to do.

**Changes.**

- `weather.bin` shows the wind in m/s, unless `WEATHER.CFG` has
  `units u`, which keeps mph
  ([#138](https://github.com/MJoergen/NiceMonMEGA65/issues/138)).
- `help` in `tools/mon.py` lists the commands one on a line, each with
  what it does, where it showed their names alone. `help CMD` describes
  one in full, as before.
- `primes.bin` of the examples joins the float library that uses the
  FPU, as `nicebuild.py` does, and is 13712 words, where it was 20267.
- The monitor empties the FPU's stack and clears its flags at its cold
  start, when a program returns or calls `mon_exit`, and at a trap of
  the ROM's C code, so that the next program finds none of the values
  that the last one left
  ([#141](https://github.com/MJoergen/NiceMonMEGA65/issues/141)).

**Fixed.**

- In the console of `tools/mon.py`, the Enter key runs the monitor's
  line. The terminal made its CR an LF, which the monitor passes over,
  so a typed line never ran.

**Tests.**

- `make hwtest` checks the FPU on the board: over the link, with a
  program that it pauses and steps across the FPU's commands, and with
  two of nice_cpu's FPU programs against `niceemu`. `make linktest` and
  `make cosimtest` run the same checks on `niceemu --link` and on the
  RTL in GHDL.
- `make hwtest` leaves the board with the monitor at its prompt: it
  ends by starting the core from the ROM, where it left the core held
  with the ROM hidden, a blank screen that took no key.
- `make hwtest` with `ETH` passes on the Nexys4DDR. Its TCP program,
  `monitor/test/tcphw.nasm`, kept its buffers above the board's 64K
  words of RAM, where they overwrote the monitor of the test.

## V2.1 (2026-11-14)

**Upgrade notes.**

- nice_cpu is at `V2.1`. Its assembler has `JMPR`, a relative jump,
  so a program with a label or an `.EQU` name `JMPR`, in any case of
  letters, no longer assembles until it is renamed. None here had one.
- The debug link is version 8, and the board sends `b08` at reset. A
  host of version 7 works unchanged. Version 8 adds the NMI request at
  `0xFFFFFFD7`, which the board keeps, until a hold drops it, but does
  not pass to the core, so nicedbg's `nmi` raises no NMI on the board
  ([#106](https://github.com/MJoergen/NiceMonMEGA65/issues/106)).
- In the emulator, `0xFFFFFF02` is now `CONSOLE_IRQ`, the console's
  receive interrupt. On the board it stays a word of RAM, and the
  console raises no IRQ
  ([#104](https://github.com/MJoergen/NiceMonMEGA65/issues/104)), so a
  program that waits for a key with `WAIT` runs in the emulator only.
- The demo is no longer in the ROM, and the monitor's `x` is gone
  ([#129](https://github.com/MJoergen/NiceMonMEGA65/issues/129)). The
  demo is `demo.bin`, a file of the release: copy it into the folder
  `NICE` of an SD card, and type `load demo.bin` and then `r`. F12
  returns to the monitor as before. A program's return now prints its
  status where the program left the cursor's registers, so at the top
  after the demo, which clears the screen. With the network of #111
  and `time ntp` of #127 in it, and its texts packed four characters a
  word ([#131](https://github.com/MJoergen/NiceMonMEGA65/issues/131)),
  the ROM has 10952 words free, where it had 5117 below the demo, for
  BASIC.
- `make demo` builds `demo/build/demo.bin` alone, and the boards'
  targets put the monitor alone in the ROM, `monitor/build/monitor.bin`.
  `demo/join.py`, `demo/build/rom.bin`, and `demo/demo_hw.py` are gone.
- Each kind of board has a MAC address of its own after reset:
  `02:4E:49:43:45:03` on the R3, `02:4E:49:43:45:06` on the R6, and
  `02:4E:49:43:45:0A` on the Nexys4DDR, where all three had
  `02:4E:49:43:45:00`
  ([#124](https://github.com/MJoergen/NiceMonMEGA65/issues/124)). So an
  R3, an R6, and a Nexys4DDR on one network no longer clash. A DHCP
  server sees a new station, and may give it another address than
  before.
- A PC remembers the MAC address of an IP address for a while. After a
  new bitstream, or another board at the same IP address, the PC's
  first pings and connections may fail for a few seconds. A `ping` of
  the address, repeated until it answers, makes the PC learn the new
  MAC address.
- The UDP entries hold one datagram for the endpoint, which `udp_recv`
  returns, and drop a second that comes before it is read
  ([#111](https://github.com/MJoergen/NiceMonMEGA65/issues/111)). They
  used to leave the datagrams in the queue. So a datagram never blocks
  the frames behind it, but a program reads each datagram before the
  next comes, or loses the next. The monitor's `tftp` sends one packet,
  and waits for its answer, so it is not affected.

- The dispatch table is 1.5, with 11 entries more, 21 to 31, for the
  network ([#111](https://github.com/MJoergen/NiceMonMEGA65/issues/111)).
  A program built for 1.4 runs as before.
- Every function of `mon.h` starts with `mon_`, so that it clashes with
  none of a C program's: `scr_cls` is now `mon_scr_cls`, `fs_open`
  `mon_fs_open`, and so on. A C program for the monitor renames its
  calls. Its constants start with `MON_` too, such as `MON_TCP_FREE`.
  The stubs of `mon.nasm` start with `_mon_` likewise, `_mon_scr_cls`
  and so on, and keep their old names as well, so an assembly program
  that calls `_scr_cls` builds as before.

**New.**

- Programs under the monitor get the IP settings, DHCP, DNS, and TCP
  from the ROM ([#111](https://github.com/MJoergen/NiceMonMEGA65/issues/111)):
  `net_config`, `net_set`, `net_dhcp`, `net_poll`, `dns_lookup`, and up
  to 4 TCP connections at once, which a program opens to a server with
  `tcp_open`, or a peer opens to a port where it listens with
  `tcp_listen`. The network moves when the program polls, every 100 ms
  or so, and the polls renew the DHCP lease. `mon.h` declares the
  entries for C, and `monitor/mon_c.nasm` has their stubs.
  [doc/PROGRAMMING.md](PROGRAMMING.md#the-sd-card-and-the-network) has a
  client and a server in C, and `make tcptest` tests the entries without a
  board.
- The monitor's `i dhcp` also shows the DNS server, and asks the DHCP
  server for the address that the board has, if it has one. It writes
  the address only when the server gives another, so a host's
  connection over Ethernet survives an `i dhcp` that gets the same
  address ([#111](https://github.com/MJoergen/NiceMonMEGA65/issues/111)).
- The ROM's IPv4 packets, of UDP and of DHCP, have the "don't fragment"
  bit clear and an identification that counts up, so a router on a path
  with a smaller MTU fragments a datagram instead of dropping it.

- After a reset, the monitor gets an IP address from DHCP on its own,
  in the background while it waits at its prompt, and shows it over the
  prompt: `IP address 192.168.1.253 from DHCP`
  ([#126](https://github.com/MJoergen/NiceMonMEGA65/issues/126)). With
  no cable or no server it shows nothing, and asks again, less and less
  often. The lease is renewed at the prompt too. An address from `i`, a
  program, or a host ends it.

- The monitor's `i dhcp` names the board to the DHCP server: the host
  name `nicemon-` and the last three bytes of the MAC address, such as
  `nicemon-434506`, and the vendor class `NiceMonMEGA65` and the
  monitor's version. A router that serves DNS then knows the board by
  that name, such as `ping nicemon-434506`
  ([monitor/README.md](../monitor/README.md#tcp-and-dns)).

- The monitor's `time ntp +01:00` sets the clock from a time server,
  and on the MEGA65 the real-time clock too
  ([#127](https://github.com/MJoergen/NiceMonMEGA65/issues/127)). The
  offset is local time less UTC. The server is the one that DHCP names,
  or `pool.ntp.org`, or one given first, such as
  `time ntp 192.168.1.1 +01:00`. `i dhcp` asks for the NTP server, and
  shows it when the network has one. On the Nexys4DDR, which has no
  real-time clock, it sets the clock with no PC.

- `weather.bin`, a file of the release, is a weather display for the
  monitor: the weather of a place from wttr.in over the Ethernet port,
  fetched again every 10 minutes, under the date and the time in large
  digits ([#128](https://github.com/MJoergen/NiceMonMEGA65/issues/128)).
  Copy it into the folder `NICE` of an SD card, with a file
  `WEATHER.CFG` that names the place, and type `load weather.bin` and
  then `r`. [examples_c/README.md](../examples_c/README.md#the-settings-file)
  has the settings. Its source, `examples/weather.c`, is an example of the
  network's entries from C, and `mon_words`, a new stub of
  `monitor/mon_c.nasm`, gives the file entries the address of a C
  array.
- `mon.h` and `mon.nasm` name the screen's colors, `MON_FG_BLACK` to
  `MON_FG_WHITE` and `MON_BG_BLACK` to `MON_BG_WHITE`, which a program
  adds for `scr_color`.
- [doc/PROGRAMMING.md](PROGRAMMING.md) starts with an introduction and
  two first programs: one in C for the monitor, and a stand-alone one
  in NICE assembly, each on the board and in the emulator.
- `make hwtest` and `make flash COR=f.cor` tell an R3 from an R6, which
  have the same FPGA, by the flash chip, and stop when the bitstream or
  the core file is for the other board
  ([#125](https://github.com/MJoergen/NiceMonMEGA65/issues/125)). The
  bitstreams of the R3 and the R6 name their board in their UserID.
  `--no-board-check` skips the check, for a board whose flash is not
  the usual one.
- `make r6 ROMPATCH=file.bin` puts another ROM into the last build's
  bitstream in about a minute, with no synthesis, placement, or
  routing, and likewise for `r3`, `nexys4ddr`, and `cor`
  ([#122](https://github.com/MJoergen/NiceMonMEGA65/issues/122),
  [synth/README.md](../synth/README.md#a-change-of-the-rom-alone)).

**Tests.**

- `make tcptest` runs the network's entries in `niceemu` against
  `tools/tcppeer.py`, a TCP peer of its own with a script for each
  port, and their timers with `--step-time`. `make weathertest` runs
  the weather display against the same peer, and its text on the host.
- `make hwtest` with `ETH=` checks the address from DHCP after a reset,
  `time ntp` against the host's clock, and TCP both ways:
  `monitor/test/tcphw.nasm` connects to this computer and echoes 16 KB,
  and then listens for it. On a MEGA65 it programs the board twice, as
  the first time after the check of the flash chip sometimes sends a
  stray byte before the `b` notice
  ([#135](https://github.com/MJoergen/NiceMonMEGA65/issues/135)).
- The words of the ROM and of the demo are in tables, by source, in
  [monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words) and
  [demo/README.md](../demo/README.md#its-words), which the tests of the
  monitor and the demo check against the build, and `make romsize`
  writes anew.

## V2.0.1 (2026-11-12)

**Upgrade notes.**

- The dispatch table is 1.4, with one entry more, `fs_readname` (#102).
  A program built for 1.3 runs as before.
- `dir` shows a file's long name, so a file that a PC wrote as
  `mandelbrot.bin` shows so, where it showed as `MANDEL~1.BIN`. Either
  name still reaches it.
- On the MEGA65, the clock of the time of day is set after the cold
  start, when the real-time clock has the time, where it was not set
  until a program set it (#105).

**New.**

- The monitor reads and writes long file names on FAT32 cards, of up to
  255 characters
  ([#102](https://github.com/MJoergen/NiceMonMEGA65/issues/102)). `dir`
  shows them, and `load`, `save`, and `del` take the long name or the
  8.3 name, in either case, in quotes when it has a blank:
  `load "my prog.bin"`. `save` writes a long name when the name is no
  8.3 name, with an 8.3 alias as mtools makes them. Programs read the
  names with the new entry `fs_readname`, and `fs_open` takes either
  name. A character outside ASCII shows as `?`
  ([monitor/README.md](../monitor/README.md#files)).
- The monitor's `time` shows the clock of the time of day, and
  `time 2026-11-11 14:30:00` sets it first, in the years 1970 to 2105
  ([#109](https://github.com/MJoergen/NiceMonMEGA65/issues/109)). The
  clock keeps local time, as the MEGA65's real-time clock does. A file
  that the monitor writes gets the clock's date and time, where every
  file got 2026-01-01, which it still gets while the clock is not set.
- Every board has an I2C master at `0xFFFFFF97`–`9D`, which does a whole
  transaction of up to 16 bytes with a chip on the board's bus: the
  MEGA65's real-time clock, or the Nexys4DDR's temperature sensor
  ([#105](https://github.com/MJoergen/NiceMonMEGA65/issues/105),
  [SYSTEM.md](SYSTEM.md#the-i2c-bus)).
- On the MEGA65, the monitor's cold start sets the clock from the
  real-time clock, the R6's RV-3032-C7 or the R3's ISL12020M, unless the
  chip says that it lost its time. `time` with a date and a time in the
  years 2000 to 2099 sets the real-time clock too, so `time` once sets
  the clock for every later start, and for the MEGA65's other cores.
- `tools/sdnbd.py`, and `make sdnbd`, serve the board's SD card over
  the link as a disk of Linux's network block device, which
  `nbd-client` connects and the PC mounts as a folder, all of the card,
  for the file manager. The core is held meanwhile, and starts again
  from reset at the end ([tools/README.md](../tools/README.md#nicemonpy-nbd)).
- `tools/sdcard.py` lists, reads, writes, and deletes files by their
  long names, as the monitor does.
- `make flash COR=f.cor SLOT=N` writes an R3 whose flash is an
  S25FL256S of 32 MiB, in the slots 1 to 3, where it knew only the R6's
  S25FL512S ([synth/README.md](../synth/README.md#building)).
- `doc/BASIC.md` is the design note of the BASIC interpreter for the
  ROM ([#54](https://github.com/MJoergen/NiceMonMEGA65/issues/54)), with
  its decisions and its stages. Nothing of it is written.

**Tests.**

- `sim/tb_i2c.vhd` tests the I2C master on models of the three chips,
  and `i2c.sby` proves it. `make cosimtest` checks the clock after the
  cold start on a model of the R6's real-time clock, types `time`, and
  reads the model back. `make hwtest` checks the bus on the boards, sets
  the MEGA65's real-time clock to the host's local time, and reads it
  back.
- The monitor's tests read and write a card with long names, `lfn.img`,
  against mtools and `fsck.fat -n`, check `time` and the dates of the
  files with `mdir`, and run the cold start and `time` in `niceemu` on
  the registers of a real-time clock, with digits over 9 and dates that
  are none (`test/rtc.py`).
- `make sdtest` checks `tools/sdnbd.py` with an NBD client of its own on
  `niceemu --link`: the handshakes, reads, the writes that mtools made
  on a copy, a bad option, and a write that is too long.

## V2.0 (2026-11-10)

**Upgrade notes.**

- nice_cpu is at `V2.0`. `WAIT` is a mnemonic, so a program with a label
  or an `.EQU` name `WAIT`, in any case of letters, no longer assembles
  until it is renamed; the testbenches renamed theirs (#92).
- The debug link is version 7, and the board sends `b07` at reset. Its
  registers start at `0xFFFFFFD0`, so a link request to
  `0xFFFFFFD0`–`DF` reaches the link, where it reached the RAM. A host
  of version 6 works unchanged.
- The monitor has no `sd` command any more, which showed a sector of the
  SD card, for the bring-up of the cards. `dir`, `load`, `save`, and
  `del` reach the card's files, and a program or a host drives the
  controller's registers for its sectors.
- On the MEGA65, Page Up and Page Down are CTRL and MEGA with CRSR↑ and
  CRSR↓, where they were MEGA with them, and MEGA with CRSR↑ and CRSR↓
  is the cursor key. This holds for programs and for the on-board
  debugger's page of memory too.

**New.**

- The monitor's `baud [RATE]` shows the UART's baud rate, or sets it
  to one of the seven rates of `0xFFFFFF9F`, as the on-board debugger's
  settings page does.
- At the monitor's prompt, the cursor keys up and down scroll back a
  row at a time, and Page Up and Page Down still a page.
- The link shows a wait for an interrupt in bit 6 of the control
  register ([#93](https://github.com/MJoergen/NiceMonMEGA65/issues/93)),
  and the hidden state of an interrupt routine in bits 7 and 8,
  `saved_pc` at `0xFFFFFFD0`, and `saved_sr` at `0xFFFFFFD1`, with the
  timer's pending IRQ in bit 10
  ([#98](https://github.com/MJoergen/NiceMonMEGA65/issues/98)).
  `nicedbg status` shows them on the board, and the on-board debugger's
  state is `WAITING` in a wait, and `PAUSED W` paused in one (#93).
- The four watchpoints of link version 7 at `0xFFFFFFD4`–`DB`
  ([#99](https://github.com/MJoergen/NiceMonMEGA65/issues/99)): a host
  sets them, `mon.py` among them, and the core pauses after a step that
  read or wrote a watched word. The on-board debugger's state is
  `WCH n` then. The pipelined core runs more slowly while one is
  enabled.
- The clock of the time of day at `0xFFFFFF46`–`49`
  ([#97](https://github.com/MJoergen/NiceMonMEGA65/issues/97)), from
  the board's clock. It holds no time until a program sets it.
- The byte windows of nice_cpu's SYSTEM.md §9 at `0x10000000`–`0x5FFFFFFF`
  ([#90](https://github.com/MJoergen/NiceMonMEGA65/issues/90)): a data
  access there reaches a word, a byte, or a halfword of the RAM, with
  byte enables on the block RAM, so that a program built with nicewasm's
  `--byte-windows` runs on the board. The link reads and writes through
  them too. A read of a byte or a halfword takes a cycle more than one of
  a word, for the timing at 100 MHz, as a read of the fonts does.
- `make examples` builds `primes.bin` with nicewasm's `--byte-windows`
  and `--trust-alignment`, and `bench_win.bin`, nice_cpu's benchmark
  built so, beside `bench.bin`, which is built as before. On the R6
  `bench_win.bin` takes 10% fewer cycles. `make hwtest` and `make
  linktest` run both benchmarks.
- `run.py --symbols` names wasm trap 8, `memory beyond the byte windows`,
  as niceemu does
  ([#101](https://github.com/MJoergen/NiceMonMEGA65/issues/101)).

**Changed.**

- The monitor's `u` and the on-board debugger's row 27 show
  `0x0C600000` as `WAIT`, as nicedis does, where they showed a reserved
  control word (#93).
- The MEGA65's builds use `FLOW=timing` alone, as the Nexys4DDR's do,
  so `make r6`, `make r3`, and `make cor` need it no more. Their RAM is
  built from block RAMs that are not cascaded in pairs, which gives the
  core's paths from the RAM more slack: the R6 meets 100 MHz by
  0.196 ns without a ROM, where it met it by 0.058 ns, and its builds
  take less time
  ([#107](https://github.com/MJoergen/NiceMonMEGA65/issues/107)).

**Fixed.** A link read of the fonts while the core was held could go
unanswered, when the read before it had been the core's, so that the
host waited for its answer in vain (#90).

## V1.9.1 (2026-11-08)

**Upgrade notes.**

- The dispatch table is 1.3, with six entries more: `fs_write` and
  `fs_delete` (#59), and `udp_open`, `udp_send`, `udp_recv`, and
  `udp_close` (#84). A program built for 1.1 runs as before.
- The demo is at `0x6000` in the ROM, from `0x4000`, so that the
  monitor has room (#84). A ROM made with `demo/join.py` of an earlier
  release has the demo where `x` no longer looks.

**New.**

- The monitor writes FAT32 cards, in the folder `NICE`
  ([#59](https://github.com/MJoergen/NiceMonMEGA65/issues/59)).
  `save NAME ADDR N` writes N words from ADDR as a `.bin` file, which
  `load` reads back, and `del NAME` deletes a file. Programs write files
  through `fs_open` with mode 1, `fs_write`, and `fs_close`, and delete
  them with `fs_delete`. A reset in the middle of a write leaves at worst
  clusters that `fsck.fat` frees.
- The monitor's `tftp IP NAME` loads a `.bin` file from a TFTP server,
  as `load` loads one from the card
  ([#84](https://github.com/MJoergen/NiceMonMEGA65/issues/84)).
  Programs send and receive UDP datagrams through four new entries,
  with ARP and the gateway of `i dhcp` resolved in the ROM, so that a
  game of two boards needs no network stack of its own.
- `tools/tftpd.py`, a TFTP server of the repository's own, `make tftpd`,
  also answers a name with `*` or `?` with a listing of its folder, which
  `tftp IP *.bin` shows on the board
  ([#95](https://github.com/MJoergen/NiceMonMEGA65/issues/95)).
  `tftp IP:PORT NAME` reaches a server on another port than 69.
- `tools/sdcard.py`, `make sdcard`, lists the folder `NICE` of the
  board's SD card, copies its files to the host, writes them, and
  deletes them, over the debug link, with no PC slot
  ([#61](https://github.com/MJoergen/NiceMonMEGA65/issues/61)). A
  running core is paused for `ls` and `get` and goes on after them, with
  the program's card as it was; `put` and `del` start it again from
  reset, and so do `ls` and `get` with `--hold`, which reach any slot.

**Tests.**

- The monitor's tests write to cards made by dosfstools and mtools, and
  check them with `fsck.fat -n`, `mdir`, and `mtype`: files written
  across clusters, a truncated file, deletions with long names, a folder
  that grows by a cluster, a full card, and a write-protected one.
- The UDP entries and `tftp` run in `niceemu` against frames of
  `--eth-in`, with the frames sent compared: `test/udp.nasm` and
  `test/tftp.py`, with lost packets, duplicates, and an ERROR.
  `make tftptest` runs the monitor in `niceemu` against `tools/tftpd.py`
  itself, in CI too.
- `make sdtest` checks `tools/sdcard.py` on `niceemu --link` with cards
  made by dosfstools and mtools, which `fsck.fat -n` and mtools check
  after its writes, and with the monitor, in CI too. `make hwtest` reads the
  folder `NICE` with the same code.

## V1.9 (2026-11-08)

There is no `V1.8` here: with nice_cpu's `V1.8`, the R6 missed timing at
100 MHz (nice_cpu#141). This release pins nice_cpu's `V1.9`, which
meets it again, and has V1.8's changes too.

**Upgrade notes.**

- nice_cpu is at `V1.9`. Its SYSTEM.md §3 has five event counters, its
  MICROARCH.md §8.1 new fetch statistics, and its SYSTEM.md §2 new
  words of the math unit. The ports of the cores but the fetch
  statistics', and the debug link, are as in V1.7.
- The performance counters take `0xFFFFFF40`–`5F`, from `40`–`4F`, and
  the fetch statistics `0xFFFFFF60`–`7F`, from `50`–`7F`, with new words
  (#85). `FS_CTRL` moved from `0xFFFFFF50` to `0xFFFFFF60`, and
  `FS_HIST` is gone: the fetch statistics now give a cause for each cycle,
  and the flushes by cause. A program that read them reads the new map.

- A program that joins nice_cpu's `lib.nasm` joins `muldiv_mpu.nasm` or
  `muldiv_soft.nasm` after it, and one that calls `scanf` joins
  `float.nasm` too. The monitor's tests and the C examples do (#89).
- The monitor has C code in the ROM, so building it, and a bitstream with
  it in the ROM, needs clang with the wasm32 target, lld, and llvm, as
  the C examples do (#86).
- The demo is at `0x4000` in the ROM, from `0x2000`, behind the monitor,
  which FAT32 made larger. The dispatch table is 1.1, with entries 9 to
  13 for files (#58).
- The debug UART runs at 230400 baud after reset, from 2 Mbaud, and the
  tools' `--baud` is 230400 by default (#88): the highest rate that the
  termios of both Linux and macOS have a constant for, so a Mac reaches
  the board on its serial port. A load over the UART takes about nine
  times as long; Ethernet is unchanged, and on Linux the settings page
  or `0xFFFFFF9F` sets 2 Mbaud again, with `--baud 2000000`. A core
  file older than `V1.9` still runs at 2 Mbaud after reset, so the
  tools need `--baud 2000000` with it.
- The tools take the debug link, the loader, and the debugger from
  nice_cpu's `debugger/` (#87). `tools/nicelink.py` is now
  `tools/boardlink.py`, with only the board's own links, Ethernet and
  `make cosim`, and `mon.py` is nice_cpu's `nicedbg.py` with them. Its
  prompt is `dbg>`, and its messages say "the processor" for the core.
  A send of console bytes to a program that does not read them for 2 s
  is an error, where it waited forever.

**New.**

- The event counters at `0xFFFFFF4A`–`53` count a program's data reads,
  stores, skipped instructions, jumps, and interrupts, as niceemu counts
  them, on both cores. The link's reads and writes do not count.
- The math unit counts the leading and trailing 0 bits and the 1 bits of
  A at `0xFFFFFF2A`–`2C`, and takes the square root of C, with its
  remainder, at `0xFFFFFF3C`–`3E`, as niceemu does.
- The monitor's ROM joins C code through nice_cpu's `nicewasm --ram`,
  with its writable words at `0xFFFFF400`–`0xFFFFFEFF`, which the cold
  start initializes
  ([#86](https://github.com/MJoergen/NiceMonMEGA65/issues/86)). It is
  empty until the FAT32 code of #58. A wasm trap in it prints `Trap N at
  ADDR` and goes back to the monitor's prompt.
- The monitor reads FAT32 SD cards
  ([#58](https://github.com/MJoergen/NiceMonMEGA65/issues/58)): `dir
  [SLOT]` lists the folder `NICE` of the root directory, and `load
  NAME` loads a `.bin` file from it as `l` loads lines, so a program
  copied to the card on a PC runs with no host. A card without the
  folder is refused with error 29, as a card may be shared with other
  cores, each with a root folder of its own, and `make monitor
  FOLDER=NAME` builds a monitor with another
  ([#91](https://github.com/MJoergen/NiceMonMEGA65/issues/91)). Programs read files through the dispatch table's
  new entries `fs_mount`, `fs_open`, `fs_read`, `fs_readdir`, and
  `fs_close`. The card is FAT32 on the whole, or in the first FAT32
  partition of an MBR; FAT12, FAT16, and exFAT are rejected. Writing
  comes with #59.
- `make bump` also builds the Nexys4DDR, and writes
  `badge-nexys4ddr.json`, the badge of nice_cpu's core at 90 MHz there,
  beside the MEGA65's, with the Nexys4DDR's timing in `verified.json`
  under `nexys4ddr`
  ([#77](https://github.com/MJoergen/NiceMonMEGA65/issues/77)).

**Tests.**

- `tb_nicemon` checks the event counters after `hello.nasm` against the
  counts that `make -C sim check-steps` takes from niceemu, and `make
  hwtest` those after `sim/emu.nasm` against niceemu's own.
- `tb_nicemon` and `sim/counters.nasm` read the fetch statistics at
  their new addresses, and check that the causes sum to the cycles.
  `make hwtest` checks `FS_CTRL` at `0xFFFFFF60`.

## V1.7.2 (2026-11-07)

**New.**

- Every board has the port for Ethernet frames of nice_cpu's SYSTEM.md
  §7 at `0xFFFFFFC0`–`CF`
  ([#82](https://github.com/MJoergen/NiceMonMEGA65/issues/82)), which
  were memory before. A program receives the frames that the station
  does not serve, and every frame to its MAC address while the IP
  address is 0, and sends frames of its own, as in niceemu. `NET_TX`
  counts them too. `sim/udp.nasm` is an example, which answers a UDP
  datagram to port 4511, and `make hwtest ETH=...` runs it.
- The monitor's `i dhcp` gets the IP address from the network's DHCP
  server, and shows it with the mask, the gateway, and the server
  ([#83](https://github.com/MJoergen/NiceMonMEGA65/issues/83)). It
  does not renew the lease. The ROM's frame routines and ARP cache have
  no entries for programs yet. The monitor disables the port at its
  start and when a program returns. `make hwtest ETH=...` runs `i dhcp`
  last, so the board keeps the address it gets, and names it after NOT
  COVERED when no server answers.

## V1.7.1 (2026-11-06)

**Upgrade notes.**

- The on-board debugger's keys have moved
  ([#81](https://github.com/MJoergen/NiceMonMEGA65/issues/81)). F3
  pauses a running program and goes on from a paused one, F4 (SHIFT and
  F3) restarts, and F5 shows the settings page. F7, F9, and F10 do
  nothing. The letters are as they were, and `h` still holds. On the
  Nexys4DDR, BTNR pauses or goes on as F3 does.

**New.**

- The monitor's `sd [SLOT] LBA` shows a sector of an SD card, in hex and
  as text ([#57](https://github.com/MJoergen/NiceMonMEGA65/issues/57)),
  or the controller's error, such as `SD error 1 in slot 1, no card`.
  It starts the card up when it needs to. Without `SLOT`, it reads the
  slot of the last `sd`, 0 after reset.

## V1.7 (2026-11-06)

**Upgrade notes.**

- nice_cpu is at `V1.7`. Its SYSTEM.md has a network station at
  `0xFFFFFFB0`–`BF` (§6) and a port for Ethernet frames at
  `0xFFFFFFC0`–`CF` (§7), and its "Systems built on the FPGA core" is §8,
  from §6. The demo of the ROM moved to nice_cpu, to `nice_cpu/demo`
  (nice_cpu#91). The cores and the debug link are as in V1.6.
- The Ethernet station moved from `0xFFFFFF98`–`9D` to `0xFFFFFFB0`–`B6`,
  as nice_cpu's §6 has it (#78): `NET_IP`, `NET_MAC_HI`, `NET_MAC_LO`,
  `NET_RX_GOOD`, `NET_RX_BAD`, `NET_TX`, and `NET_STATUS`, which is new.
  `0xFFFFFF98`–`9D` read 0 now and take no write. A program or a script
  that wrote the IP address to `0xFFFFFF9A` writes it to `0xFFFFFFB0`.
- The tools and the ROM of V1.7 use the new addresses, so they need a
  bitstream of V1.7, and the tools of earlier releases a bitstream of
  theirs, for the station.

**New.**

- `NET_STATUS`, `0xFFFFFFB6`, has bit 31 while a host is connected to
  the link over TCP, and the port of the link, 4510, in bits 15..0. The
  demo's F11 shows it in the row "Debug link, TCP port".
- The station's registers are nice_cpu's `hdl/src/net_regs.vhd`, in
  `devices.vhd`, and only a reset of the system resets them, as before.
- The demo is nice_cpu's, built with the board's text, `demo/text.nasm`.
  It runs the same, but for F11's new row, and F12, which clears the
  screen itself before it returns to the monitor.

**Fixed.**

- A program that hid the cursor, as nice_chess does when it quits, left
  it hidden at the monitor's prompt. The monitor now shows the cursor,
  blinking, when a program returns to it (#79).
- The debugger shows a write refused because the core runs, from the
  memory page, the settings page, or a key, as "not paused" instead of
  `e02` (#80).
- The field of the debugger's settings page (F10) has a blinking cursor
  where the next character goes.

**Tests.**

- `tb_nicemon` reads and writes the station at `0xFFFFFFB0`, and checks
  that a start and a clear keep its addresses, that a reset sets them
  again, and `NET_STATUS` with and without a host. `make hwtest` reads
  `NET_STATUS` over the UART and over TCP.
- `make -C demo test` checks the join behind the monitor: `x`, the
  board's text, F12 back to the monitor, `v`, and `h`. nice_cpu's own
  test checks the demos.
- The monitor's hello test hides the cursor before it returns, and
  `tb_dbg` checks "not paused" and the settings page's cursor.

## V1.6 (2026-11-06)

**Upgrade notes.**

- nice_cpu is at `V1.6`. Its emulator's window draws from a font in the
  address space: a font RAM at `0xFFFE0000`–`1FFF`, Spleen as a
  character ROM at `0xFFFE2000`–`3FFF`, and a font base at
  `0xFFFFFF86` (nice_cpu's SYSTEM.md §1.8). The cores, the devices, and
  the debug link are as in V1.5.
- A program's data accesses to `0xFFFE0000`–`3FFF` reach the fonts now,
  not the RAM there, and `0xFFFFFF86` is a register. A program that kept
  data in the RAM words `0x0000`–`3FFF` through those addresses must use
  others. An instruction fetch there still reads the RAM.

**New.**

- The boards draw the screen from the same fonts as the emulator (#71):
  the font RAM, which a program writes, and Spleen in the character ROM,
  selected by the font base. A program draws its own characters, such as
  the pieces of a game, and the debugger's strip and page stay in Spleen.
  A clear zeros the font RAM and the base (doc/SYSTEM.md, The font).
- The monitor writes 0 to the font base at its start and when a program
  returns, so that its text is in Spleen, and `mon_putc` puts `0x80`–`0x9F`
  on the screen as any character.
- `tools/screenshot.py` draws a program's screen in the font that it
  selected.
- The UART's baud rate is a register, `0xFFFFFF9F`, in bit/s (#75): a
  write of 115200, 230400, 460800, 921600, 1000000, 1500000, or 2000000
  sets it, and the UART takes it once it has sent nothing for 1 ms
  after the write. A
  reset brings back 2000000, and a start keeps the rate, which the tools
  then take with `--baud` (doc/SYSTEM.md, The baud rate).
- The debugger's F10, or `n`, shows the settings page (#75): the IP
  address, the MAC address, the TCP port, and the baud rate, live, in
  their usual notation. The first two and the rate are typed there, or
  the rate stepped with CRSR left and right, and written while the
  program is stopped. Row 28 names F10, with single spaces between the
  keys.
- `make hwtest` sets each baud rate and reads the link back at it.

## V1.5 (2026-11-05)

**Upgrade notes.**

- nice_cpu is at `V1.5`. Its emulator has an SD card controller at
  `0xFFFFFFA0`–`AF`, with the image files of `--sd0` and `--sd1`, where
  it had memory, and so do the boards now. nice_cpu's SYSTEM.md §5 is
  the SD card, and the systems built on the FPGA core are §6. The cores
  and the debug link are as in V1.4.

**System**

- The SD card controller of nice_cpu's SYSTEM.md §5 at
  `0xFFFFFFA0`–`AF`, in SPI mode, on the MEGA65's two slots and the
  Nexys4DDR's one (#55, #56). It starts SDSC, SDHC, and SDXC cards, reads
  their size, checks the CRCs, and has a timeout for every step. A
  command takes time on a board, so a program waits for busy, as
  SYSTEM.md §5 asks.

**Tools**

- `make hwtest` tests the SD card controller, and reads each card: its
  sector 0, the FAT boot sector, and its last sector. It never writes
  to a card. A slot without a card, and a card without a FAT file
  system, are NOT COVERED (#56).

## V1.4 (2026-11-04)

**Upgrade notes.**

- nice_cpu is at `V1.4`. Its assembler has the pseudo-instructions
  `JMP`, `CMP`, `TST`, `PUSH`, `POP`, `CLR`, and `NOP` (ISA.md §10.1),
  so a program that uses one of them as a label or an `.EQU` name no
  longer assembles. The cores, the devices, and the debug link are as
  in V1.3.

**Monitor**

- `u` shows the words of the pseudo-instructions `NOP`, `JMP`, `PUSH`,
  `POP`, `CLR`, `TST`, and `CMP` as those, as it showed `CALL` and
  `RET`, such as `?Z JMP 0x8000` and `CMP R1, 0x20`. Empty RAM shows as
  `NOP`. Where a word matches two, the README's order says which is
  shown, and `niceasm` assembles each row back to its words (#73).
- A program that `r` or `x` ran and that returns with `RET` comes back
  to the start of `mon_exit`, which clears E and VBASE in R14. In V1.3
  it came back one word late and kept both.

## V1.3 (2026-11-03)

**Upgrade notes.**

- nice_cpu is at `V1.3`, with debug link version 6: the reset notice is
  `b06`, and `0xFFFFFFF2` reads 6. A host writes R1–R15 while the core
  is paused, and the program goes on with them. A write of R0–R15 while
  the core is not paused gets the error `e04`, where it got `k` and
  changed nothing.
- Over Ethernet, a console byte that finds the core's input FIFO full
  waits up to 50 ms for room, and holds back the bytes behind it,
  before it is lost with `o`. On the UART it is lost at once, as before.
- `niceemu`'s microsecond counter counts the host's time, so a
  program's microseconds in `niceemu` vary from run to run, as on the
  board. `niceemu --step-time` counts one per step, as it did.

**Monitor**

- A paste into `l` over Ethernet, such as into `nc 192.168.1.65 4510`,
  no longer loses bytes, as the link waits for room in the FIFO. In
  V1.2.1 it did, and `load.py --monitor` was needed there.
- `r ADDR` runs the program at ADDR, and `r` alone the one at `0x8000`.
  `r 0` is the cold start, which leaves the RAM from `0x8000` alone.
- `u [ADDR] [N]` disassembles `N` instructions from `ADDR`, a row each,
  with no host, in the text of nice_cpu's `nicedis.py` and `mon.py`
  (#72). A call, `ADD @--R13, n, R15` and `MOVE R15, target`, shows as
  `CALL target`, and `MOVE R15, @R13++` as `RET`.
- `m` shows the Ethernet station's MAC address, and `m
  02:4E:49:43:45:01` writes it first, so two boards on one network can
  have different ones without the demo's F11. The first byte must be
  even.

**Demo**

- The welcome sends the reader to the monitor's `i` for the IP address,
  where it named F11.

**Tools**

- `mon.py` sets a register of a paused core with `set Rn VALUE`, and
  the PC with `pc ADDR`, where the core goes on at the next `go` or
  `step`. `pc` alone shows the PC and its instruction.
- `hwtest.py` writes R0–R15 of a paused program, steps it to its halt,
  and compares all of it with the same on `niceemu --link`, with `e04`
  for a write while halted and while held. `make linktest` and `make
  cosimtest` run it too.

## V1.2.1 (2026-11-02)

**Upgrade notes.**

- The ROM of the boards and of the release now boots the monitor
  (`monitor/`), with its prompt, and the demo is behind it: `x` and
  RETURN start the demo, and F12, SHIFT and F11 on the MEGA65, goes back
  to the monitor. This is for the time being: the demo moves to
  nice_cpu, and a BASIC interpreter takes its place
  ([#65](https://github.com/MJoergen/NiceMonMEGA65/issues/65)). A
  terminal or a script that typed into the demo at power-up types `x`
  and CR first.

**Memory**

- The MEGA65's RAM is 128K words, where it was 64K, so a program under
  the monitor has `0x8000` to `0x1EFFF`, 92K words, where it had 28K
  ([#68](https://github.com/MJoergen/NiceMonMEGA65/issues/68)). The
  Nexys4DDR keeps 64K words, as its block RAM is nearly full.
- `0xFFFFFF9E` reads the words of the RAM, `0x20000` on the MEGA65 and
  `0x10000` on the Nexys4DDR. In `niceemu` it is plain memory, which
  reads 0, meaning no limit, so one program can take what each target
  has (`doc/PROGRAMMING.md`).
- A clear of the memory takes 1.3 ms on the MEGA65, where it took
  0.66 ms.

**Demo**

- The demo is a program at `0x8000` under the monitor, which copies it
  there from the ROM. Its variables moved to `0xA000`, and F11 tests the
  RAM from `0x0000B000` to `0x0000DFFF`, below the monitor's stack and
  variables, where it tested `0xFFFF8000` to `0xFFFFEFFF`.
- `make demo` builds `demo/build/rom.bin`, the monitor with the demo
  behind it, which `make r6`, `make r3`, `make nexys4ddr`, `make cor`,
  and the release put in the ROM. `demo/build/demo.bin` is now the demo
  alone, at `0x8000`.

**Monitor**

- `x` copies the demo from the ROM to `0x8000` and runs it, as `r` runs
  a program, or says that the ROM has none.
- `i 192.168.1.65` gives the Ethernet station its IP address, and `i`
  alone shows it, so the board needs neither the demo nor the link for
  it. `make hwtest ETH=IP` types it in place of the demo's F11.
- Page Up and Page Down at the prompt scroll back through the rows that
  left the screen, 384 on the MEGA65 and 77 on the Nexys4DDR, and any
  other key shows the screen again. On the MEGA65 they are MEGA with
  CRSR↑ and CRSR↓. The rows shown stay at `0xFFFF0000`, as in
  `niceemu`, which keeps the history but cannot show it.
- `l` loads a program from lines of `ADDR WORD` in hex, the `.bin`
  format, typed on the keyboard or pasted into a terminal on the
  UART, up to an empty line, so the board needs neither the host's
  tools nor storage for it, and `r` runs it (`monitor/README.md`,
  "Loading without a host"). A paste over Ethernet loses bytes, so
  use `load.py --monitor` there. Its lines may have addresses up to the
  monitor's variables, which `0xFFFFFF9E` gives: `0x1EFFF` on the
  MEGA65 and `0xEFFF` on the Nexys4DDR, where the top words are the
  stack that `r` uses. Tabs are blanks, a line of blanks is passed
  over, a line longer than 76 characters is skipped, and a terminal
  that ends the `l` line with CR LF is fine.

**Tools**

- `load.py` and `run.py` refuse a word beyond the board's RAM, or under
  `--monitor` at its variables or above, which would wrap onto another,
  and take the MEGA65's 128K words; `run.py -d` reads up to 131072
  words. `make hwtest` checks the size and the top word of the RAM.
- `run.py` on the UART lost output, and with it the halt notice, when
  the program was still printing at the end of the input: it read
  nothing while it sent the break, and the serial port's buffer
  overflowed, so a long run ended at the time limit. It now reads on
  meanwhile, with the break's ioctls of Linux or of macOS
  ([#67](https://github.com/MJoergen/NiceMonMEGA65/issues/67)).
- `load.py --monitor` and `run.py --monitor` refuse a word in the
  screen, which the monitor clears when it boots.
- `--tcp HOST:PORT` refuses an IPv6 HOST without brackets, whose
  colons it cannot tell from the one before PORT.
- `--tcp HOST:PORT` reaches `niceemu --link ADDR:PORT` on another
  computer, with the transport of `--tcp PORT`, which stays 127.0.0.1
  (`tools/README.md`, "Without a board"). The link has no
  authentication, so serve it beyond 127.0.0.1 only on a trusted
  network ([#51](https://github.com/MJoergen/NiceMonMEGA65/issues/51)).
- `load.py --monitor` and `run.py --monitor` run a program at `0x8000`
  under the monitor in the ROM: they keep the ROM, load the program,
  start the core, which boots the monitor, and type `r`. `--rom FILE`
  loads a monitor in the ROM's place, for `niceemu --link` and `make
  cosim`. `run.py --monitor` prints what `niceemu` prints for the two
  joined, and `make hwtest`, `make linktest`, and `make cosimtest`
  compare them (`monitor/README.md`, "Loading from a host").
- `make flash COR=f.cor SLOT=N` works on the MEGA65 R6, tested into
  slot 5. The MEGA65's flash protects its sectors with their DYB bits,
  and openFPGALoader's erase failed on them with `timeout: 23`
  ([trabucayre/openFPGALoader#752](https://github.com/trabucayre/openFPGALoader/issues/752)).
  `flash.py` now clears them first through openFPGALoader's bridge,
  which needs pyftdi (`pip install pyftdi`). It then loads the slot's
  bitstream into the FPGA over JTAG. It no longer starts the slot
  through slot 0's serial monitor, which is gone when slot 0's core
  starts another slot at power on. Hold No Scroll at power on to start
  the slot from the flash
  ([#41](https://github.com/MJoergen/NiceMonMEGA65/issues/41)).
- `make r3`, `make r6`, `make nexys4ddr`, and `make cor` put the ROM of
  the release in the ROM by default, and build it first, as the release does. `ROM=`
  (empty) builds a bitstream without a ROM, whose core waits, held, for
  the link, as these targets did before.
- `make flash` warns when the bitstream has no ROM, as the board then
  starts from the flash with an empty screen.
- `make hwtest` tells the board from the FPGA it programs, an xc7a100t
  on the Nexys4DDR, and no longer from the path of the bitstream. It
  pastes `hello.bin` into the monitor's `l` at the UART's full rate,
  and checks that `load.py` refuses a word beyond the RAM; `make
  cosimtest` does the same on the RTL. `make -C monitor test` checks
  `l` with 64K words of RAM, and the ring of the history at the sizes
  of both boards, and `tb_nicemon` reads `0xFFFFFF9E`.

**Nexys4DDR**

- Its screen, font, and UART FIFO are in block RAM, where Vivado had
  put them in LUTs, so its build takes 17878 LUTs, where it took
  28964, and 123 of the 135 block RAMs
  ([#70](https://github.com/MJoergen/NiceMonMEGA65/issues/70)). It
  still meets 90 MHz, by 0.020 ns.

## V1.2 (2026-10-31)

**Upgrade notes.**

- nice_cpu moves to `V1.2`. The debug link stays at version 5, and
  R0–R15 at `0xFFFFFFE0`–`EF` now read the core's registers live while
  it runs, where they were undefined before. A hold of a running core
  still leaves them undefined. `mon.py`'s `regs` shows them live.
- nice_cpu V1.2's runtime moves `_exit` from `lib.nasm` into the
  start-up files, and its C library's `nice_putc` is an import, so a C
  program of your own needs a rebuild, and a program that joins
  `lib.nasm` without a start-up file of the runtime's must define
  `_exit` itself
  ([nice_cpu's release notes](https://github.com/MJoergen/nice_cpu/blob/main/RELEASE_NOTES.md)).
  `make examples` rebuilds the examples. A program that runs with the
  runtime's start-up files needs no change.
- The program's 25 rows sit 64 lines higher on HDMI and VGA: the
  picture has 29 rows centered, the program's and the 4 rows of the
  on-board debugger's strip under them, which are black until MEGA+HELP
  shows the strip.
- A break on the UART, or a host's half-close over Ethernet, ends the
  line's input and no longer the keyboard's, as nice_cpu's SYSTEM.md §5
  says from V1.2 on: once the bytes before it are read, the console
  reads `0x200`, while the keyboard's bytes still come. Before, every
  byte after a break was lost until the core was started again. A new
  connection over Ethernet starts the line anew, as a connection to
  `niceemu --link` does: the next host's bytes reach the program, so a
  host can type to a monitor that another host has left. The demo
  still ends at a break, as it does in `niceemu`.
- Keys that gave nothing have meanings now. On the MEGA65, CLR/HOME is
  Home, MEGA with CRSR↑ or CRSR↓ is Page Up or Page Down, and MEGA+HELP
  is the on-board debugger's; on the Nexys4DDR, Home, Page Up, and Page
  Down are the keys of those names, and Scroll Lock is the debugger's.
  A program gets `ESC [ H`, `ESC [ 5 ~`, and `ESC [ 6 ~` for Home, Page
  Up, and Page Down, as xterm sends them, and nothing for the
  debugger's key.
- The Ethernet station answers a segment that fits no connection with a
  reset, so a second host's `connect` fails at once while one host is
  connected, where it waited for its retries (see Ethernet).

**The on-board debugger**

- MEGA+HELP brings up a debugger in the FPGA, with no cable and no PC
  ([DEBUGGER.md](DEBUGGER.md),
  [#52](https://github.com/MJoergen/NiceMonMEGA65/issues/52) and
  [#53](https://github.com/MJoergen/NiceMonMEGA65/issues/53)): a strip
  of four rows under the program's screen, white on dark blue, and the
  keyboard is the debugger's until MEGA+HELP again. On the Nexys4DDR
  the key is Scroll Lock. Nothing changes for those who never press it.
  The README's [On its own](../README.md#the-on-board-debugger) says
  how to use it, with a picture.
- The strip shows R0–R15, live while the program runs, and dimmed
  while the core is held; the state, `RUNNING`, `PAUSED`, `BRK n` at
  breakpoint n, `HALTED n` with the reason, `HELD`, or `NO LINK` until
  the link has answered after reset; the PC, the instruction word
  there, and the flags of the status register; and the instruction
  decoded, as `nicedis.py` writes it, with the constant words folded
  in.
- F1 steps, F3 goes on, F5 pauses, F7 holds, and F9 restarts the
  program at 0, with the ROM as it is. The letters `s`, `g`, `p`, `h`,
  and `r` do the same, as in `mon.py`. A key that needs a stopped core
  shows the link's answer, `e02`, and does nothing else.
- F11 shows the page, a window on the memory over the program's rows:
  the window's and the cursor's addresses and the four breakpoints in
  its header, 22 rows of 8 words, the cursor's word in swapped colors,
  and a word at a breakpoint white on dark red. The cursor keys, Page
  Up and Page Down, and Home move; hex digits, DEL, and RETURN write a
  word at the cursor; `a` on an empty field, an address, and RETURN
  move the window there; `b` on an empty field sets a breakpoint at the
  cursor, the lowest free of the four, or clears the one that is there,
  and says `none free`; and ESC clears the field, or leaves the page.
  The words are read while the core is stopped, and dimmed while it
  runs.
- F12 toggles a sticky setting, off after reset: whether MEGA+HELP
  leaves the strip up, live, with the keys the program's. With the
  strip up, a halt, a breakpoint, or a pause the debugger did not ask
  for brings the debugger back, with the keyboard. From off, nothing
  does.
- The debugger is a client of the debug link inside the system, through
  the side port of nice_cpu V1.2's link
  ([nice_cpu#86](https://github.com/MJoergen/nice_cpu/issues/86)): a
  host on the UART or over TCP keeps its line while the debugger is up,
  and gets the `p`, `x`, or `h` of a stop that the debugger caused, as
  it does for a breakpoint. The debugger cannot load a program, write
  a register, or know a label; a host does that.
- On the Nexys4DDR, while the debugger has the keyboard, BTNL steps,
  BTNR goes on, BTNU and BTND move the page's cursor, BTNC leaves, and
  the seven-segment display shows the PC, live, or dashes while the
  core is held. The program reads the buttons as 0 meanwhile, and its
  display shows again after.

**Boards**

- The MEGA65's keyboard sends `ESC [ H` for CLR/HOME, and `ESC [ 5 ~`
  and `ESC [ 6 ~` for MEGA with CRSR↑ and CRSR↓, so MEGA is a modifier
  of those two keys. The Nexys4DDR's keyboard sends the same for Home,
  Page Up, and Page Down, apart from the keypad's keys with the same
  scan codes. nice_cpu's SYSTEM.md §1 now defines the bytes of the keys
  that every keyboard has, which the MEGA65's keyboard follows and
  `niceemu --window` sends too.
- The R6 meets 100 MHz with 0.33 ns of setup slack, and the Nexys4DDR
  90 MHz with 0.17 ns, with the debugger. The TCP server's paths were
  registered, so the worst paths are the core's again, and the
  station's have about 2.3 ns to spare on the R6
  ([#49](https://github.com/MJoergen/NiceMonMEGA65/issues/49)). The
  debugger's overlay takes 4 block RAMs on each board.
- The R3 build has the debugger and the station, and has not been
  tested on hardware yet.

**Ethernet**

- The station answers a segment that fits no connection with a reset,
  as RFC 9293 has it, where it answered nothing: a `connect` from a
  second host while one is connected fails at once with "connection
  refused", where it waited about two minutes, and a host on a
  connection the board has dropped learns of it at once, where it
  retried for a quarter of an hour. `nicelink.py` says that another
  host has a connection to the board when it is refused
  ([#46](https://github.com/MJoergen/NiceMonMEGA65/issues/46)).
  Segments to other ports, and every segment while the IP address is
  0, get nothing, as before.
- Once a connection is open, a segment without ACK is dropped, and one
  that acknowledges what the board has not sent gets an ACK and is
  dropped, as RFC 9293 has it
  ([#50](https://github.com/MJoergen/NiceMonMEGA65/issues/50)).
- A new connection starts the line's input anew (see the upgrade
  notes), as one to `niceemu --link` does, through `rx_resume_i` of
  nice_cpu V1.2's link
  ([nice_cpu#90](https://github.com/MJoergen/nice_cpu/issues/90)).
- Fixed: after a reset from the host, or the last of the 17 tries, with
  data out, the retransmission timer stayed armed and ran out every
  300 ms until the next connection
  ([#45](https://github.com/MJoergen/NiceMonMEGA65/issues/45)); an ACK
  that covered the data and the board's FIN at once was not booked; an
  ACK that came while a segment was sent again freed its first bytes,
  which the link's next output could overwrite while the sender still
  read them, so the host got wrong bytes with a wrong checksum; and a
  segment of an old connection could, with odds of 1 in 2³², be taken
  for a new connection from the same port.
- The server is split into its parser of segments, its choice of the
  segments to send and their sender, its buffers, and its
  retransmission timer, and the arbiter of the frames to send is an
  entity of its own
  ([#39](https://github.com/MJoergen/NiceMonMEGA65/issues/39)), each
  with a formal proof (see Tests). A segment is answered a cycle or two
  later than before, which no timeout sees.

**Monitor**

- The monitor for the ROM is written and tested in `niceemu`, not on a
  board yet ([monitor/](../monitor/README.md),
  [#24](https://github.com/MJoergen/NiceMonMEGA65/issues/24)): a
  dispatch table at 0 with nine entries, a hardware abstraction layer
  for programs at `0x8000` in the C ABI, with the reset, the exit, the
  version, the console, and the screen, and a main loop with the
  commands `r`, `d`, `c`, `v`, `h`, and `?`. `make monitor` builds it,
  `make -C monitor test` runs it in `niceemu` with programs built by
  nice_cpu's `nicebuild.py --monitor`, and `make cor
  ROM=monitor/build/monitor.bin` puts it in a core of your own. It
  cannot load a program on its own, so the release's ROM still holds
  the demo.

**Demo**

- The demo runs in `niceemu --window` too, from nice_cpu V1.2 on, with
  the keys typed into the window, and the comet keeps its pace, as the
  window runs one step per microsecond ([demo/](../demo/README.md)).

**Tools**

- `make flash COR=f.cor SLOT=N` writes a core file into slot N, 1 to 7,
  of the MEGA65's flash over the JTAG cable, with no SD card and no key
  held at power on. It stops unless slot 0's core is for the core
  file's revision, shows what the slot held, verifies the flash, and
  starts the slot, through the serial monitor of slot 0's core if that
  core does not start it. It is written against the MEGA65's
  documentation and openFPGALoader, and has not been run on a board yet
  ([#41](https://github.com/MJoergen/NiceMonMEGA65/issues/41)).
- `tools/screenshot.py --debugger` draws the on-board debugger's strip
  under the screen, as the board shows it at the stop. The README's
  picture of the debugger is made with it.
- `make monitor` builds the monitor, and `make diagrams` draws the
  block diagrams of `src/` (needs pdflatex and pdftoppm).

**Documentation**

- `doc/DEBUGGER.md` is the design note of the on-board debugger: the
  states, the display, the keys, the Nexys4DDR, the side port, the
  modules, the tests, the stages, and the decisions with their reasons.
- `src/README.md` and `src/eth/README.md` have block diagrams of the
  system and of the Ethernet station, drawn by `make diagrams` from the
  `.tex` files beside them.
- `doc/EMULATOR.md`'s table has `niceemu --window`, and a row for the
  keyboard. `doc/SYSTEM.md` has the keys, the 29 rows, the line's
  input, the debugger, and the station's resets.
- `doc/BASIC_SURVEY.md` surveys the BASIC dialects behind the
  interpreter planned for the ROM
  ([#54](https://github.com/MJoergen/NiceMonMEGA65/issues/54),
  milestone V2.0).
- `monitor/README.md` has the monitor's table, the entry ABI, its
  decisions, and what is not decided yet.

**Tests**

- `make test` runs `tb_dbg`, the debugger on the system, driven by
  keys, toggles, and the Nexys4DDR's buttons; `tb_dbg_host`, its
  adapter against the link's side port, with a host on the UART beside
  it; `tb_dbg_decode`, the decode of row 27 against `nicedis.py` on
  about 3000 words from `sim/gen_decode.py`; and the monitor's test in
  `niceemu`. `tb_text` checks the strip and the page, `tb_kbd` and
  `tb_ps2` the toggle keys and the new keys, and `tb_nicemon` the live
  registers, the keyboard after a break, and the station's ports.
- `tb_eth_tcp` has steps for the edges of RFC 9293, and
  `tb_eth_tcp_random` runs 2500 random actions of the host and the link
  on one connection whose sequence numbers cross 2³², which found the
  retransmission bug above.
- `make formal` proves the check of the frame check sequence, the
  arbiter, the two FIFOs of frames across their clocks, the TCP
  server's timer, buffers, choice, parser, and sender, the connection
  itself with free models of its parser and choice, and the debugger's
  adapter to the side port
  ([#37](https://github.com/MJoergen/NiceMonMEGA65/issues/37)).
- `make lint` checks `src/dbg/`, and every Vivado build writes the
  worst paths of the TCP server to `build/tcp_paths.rpt`.

## V1.1 (2026-10-29)

**Upgrade notes.**

- `0xFFFFFF98`–`9D` are the Ethernet station on every board. They read
  0 and took no write before, on the MEGA65 and on the Nexys4DDR.
- The debug link over Ethernet reads and writes all memory with no
  password. The station is silent until it gets an IP address, so give
  it one only on a network you trust.
- nice_cpu moves to `V1.1`, and the debug link to version 5. A clear of
  the memory now ends the halt and the stop of the program it wipes:
  bit 1 of the control register, the halt reason, and the stop register
  read 0 after it. So after `load` in `mon.py`, `status` shows `held`,
  not `held, after a halt`, and the control register reads `00000009`.
  A hold alone keeps them, as before
  ([#32](https://github.com/MJoergen/NiceMonMEGA65/issues/32)).
- `load.py`, `run.py`, and `mon.py` have no default line: they need
  `--eth`, `--port`, `--tcp`, or `--cosim`, and stop with an error
  without one. `/dev/ttyUSB1` was the default before. `hwtest.py`,
  `flash.py`, `release.py`, and `demo_hw.py` need `--port`. Likewise,
  `make load`, `make run`, and `make mon` need `ETH=` or `PORT=`, and
  `make hwtest`, `make flash`, and `make release` without
  `ARGS=--publish` need `PORT=`.

**Ethernet**

- Every board has an Ethernet station on its Ethernet port, at
  100 Mbit/s ([SYSTEM.md](SYSTEM.md#the-ethernet-station)). A write of
  its IP address to `0xFFFFFF9A`, by a program or over the link on the
  UART, turns it on. It is 0 after reset, which answers nothing.
  There is no DHCP client yet, so a board needs its USB cable, a
  program that sets the address, or the demo's F11, before `--eth` can
  reach it ([#34](https://github.com/MJoergen/NiceMonMEGA65/issues/34)).
- The R3 build has the station but has not been tested on hardware yet.
- The station answers ARP requests and pings to its IP address. Its MAC
  address is 02:4E:49:43:45:00 after reset, and `0xFFFFFF9B`–`9C` change
  it, which two boards on one network need.
- It serves the debug link on TCP port 4510, to one host at a time. The
  connection is the line, as the UART is: it sends no `b` notice, and a
  half-close is a break. While a host is connected, the UART's link
  bytes are dropped. A new connection from the same host replaces the
  old one.
- The board resends what the host does not acknowledge after 300 ms, and
  drops the connection after 17 tries.
- `0xFFFFFF98`, `99`, and `9D` count the good frames received, the bad
  and dropped ones, and the frames sent.

**Boards**

- F1 to F12 give xterm's escape sequences, on the Nexys4DDR's keyboard
  and on the MEGA65's, which has F1, F3, and so on to F11, and the even
  keys with SHIFT. They gave nothing before.

**Demo**

- The welcome says to give the board an IP address with F11, then to
  load and debug programs over Ethernet with `tools/mon.py --eth`. It
  pointed to the debug UART before.
- The function keys switch between the demos in the ROM, which a menu in
  the second row lists. The typewriter is F1, and runs at power-up. The
  other five are the ideas of
  [#28](https://github.com/MJoergen/NiceMonMEGA65/issues/28), each on a
  key of its own.
- An ESC that no byte follows within 10 ms is a key of its own, as the
  MEGA65's ESC key sends it. The typewriter dropped it before, and took
  the key after it as it was, and it held up the other demos until the
  next key.
- F3 shows the bytes of each key, in hex and as characters.
- F5 shows the 256 characters of the font and ramps of seven colors, as
  backgrounds and as foregrounds, to check the video output.
- F7 shows the performance counters since reset, as a clock and in
  decimal, with the clock's frequency, and those of a prime sieve that
  runs again and again, with its cycles per instruction.
- F9 is a game: the cursor keys steer a comet to the stars, and its tail
  grows with each one.
- F11 is the board. It tests the RAM, the math unit, the timer's
  interrupts, and the performance counters, with PASS or FAIL for each.
  Below the tests it shows the Ethernet station's IP and MAC addresses
  and its three counts, and the I and M keys type a new IP or MAC
  address and write it to the station
  ([#40](https://github.com/MJoergen/NiceMonMEGA65/issues/40)). ESC,
  CTRL-C, or RUN/STOP cancels the typing. A byte of a MAC address has
  one or two hex digits, and a number of an IP address any number of
  digits, such as `001`, as long as it is 255 at most. A
  board with the demo in its ROM can thus get its IP address from its
  own keyboard, with no USB cable.

**Tools**

- `load.py`, `run.py`, and `mon.py` take `--eth HOST[:PORT]` for the
  link over the board's Ethernet port. They close each connection with a
  reset, by `SO_LINGER` 0.
- `make flash` (`tools/flash.py`) writes a bitstream into the
  Nexys4DDR's flash, verifies it, and waits for the board to start from
  it. With jumper JP1 on QSPI, the board then starts the system at power
  on, and with the release's bitstream it shows the demo, as a MEGA65
  does with a core file in its flash.
- `mon.py` disassembles with `d ADDR N`, and shows the instruction at the
  PC after a pause, a step, and a breakpoint. The disassembler is
  nice_cpu's `assembler/nicedis.py`, new in nice_cpu's `V1.1`.
- `mon.py --symbols FILE` and its `symbols FILE` command read the labels
  of `niceasm.py --symbols` and `nicebuild.py --symbols`. An address may
  then be a label, `label+N`, or `label-N`, and the output shows the
  labels.
- `mon.py` ends without a traceback on `quit`, also over `--tcp` and
  `--cosim` ([#29](https://github.com/MJoergen/NiceMonMEGA65/issues/29)).
- `tools/screenshot.py` runs a program in `niceemu` and draws its screen
  as a PNG picture, as the text display shows it. The README's pictures
  of the demo are made with it.
- `make linktest` checks `mon.py`'s commands on `niceemu --link` too.
- The tools read the link's version when they connect, and stop with a
  message on a major other than 0 (nice_cpu's DEBUG.md §9). `mon.py`'s
  `status` shows the version as major.minor, and `hwtest.py` checks the
  version of the pinned nice_cpu's `debug_link.vhd`, not a fixed 4.

**Documentation**

- `SYSTEM.md`, `EMULATOR.md`, `CODING_STYLE.md`, `RELEASE.md`, and
  `RELEASE_NOTES.md` move into `doc/`. `README.md` and `CONTRIBUTING.md`
  stay at the root.
- The README is for users of the core files, on their own and with the
  serial port, with a worked example. The guide to `load.py`, `run.py`,
  and `mon.py` moves to `tools/README.md`. The new `doc/PROGRAMMING.md`
  says how to write and build programs, and the new `doc/README.md`
  lists the documents.

**Tests**

- `make test` runs the Ethernet station's testbenches: `tb_rmii_rx`,
  `tb_rx_fcs`, `tb_eth_rx_fifo`, `tb_eth_tx_fifo`, `tb_rmii_tx`,
  `tb_eth`, which drives the station at its pins, and `tb_eth_tcp`,
  which checks the TCP server against a host modeled in VHDL.
- `make hwtest` and `make linktest` run the demo's self-test, F11, and
  check that its four tests pass. The tests of the timer and of the
  counters depend on the core's timing, so a nice_cpu bump that changes
  it fails them
  ([#43](https://github.com/MJoergen/NiceMonMEGA65/issues/43)).
- `make -C demo test` also checks how a failed self-test shows, the
  colors of the menu and of PASS and FAIL, and the keys that no test had.

**Release**

- `make release` builds the Nexys4DDR only with `FLOW=timing`, as its
  Makefile does, and no longer tries the default flow first, which never
  meets timing there.
- `make release` builds the R6 with the flow of `verified.json` first,
  and then with the other one, for the ROM can cost the margin of the
  bump's build. The notes say when the other flow was needed.
- `make hwtest ETH=IP` tests the Ethernet station too, after all the
  other checks: the demo's F11 gets the address as keys over the UART,
  and gives it to the station, which is pinged, reached by the link over
  TCP, and runs the programs of the comparison over `run.py --eth`. A
  board that receives no frame has no Ethernet connection, and the
  summary names the rest of the test after NOT COVERED, which fails
  nothing; without `ETH`, it names the station there.
  `make release ARGS="--eth IP"` passes it on.

## V1.0 (2026-10-28)

**Upgrade notes.**

- nice_cpu `V1.0` builds `niceemu` with Zig 0.17.0, and no longer with
  0.15. The tools, `make hwtest`, and `make -C sim check-steps` need the rebuilt
  binary: `make -C nice_cpu/emulator build`.
- This is the first release with files: the three bitstreams, the two
  MEGA65 core files, and the C examples are on the GitHub Release.

**Boards**

- `make cor` builds core files for the R3 and the R6, which MEGAFLASH
  writes to a slot of the MEGA65's flash. The board then starts NiceMon
  without a JTAG cable.
- Every build writes the core's worst paths in and out of the core,
  `build/core_in.rpt` and `build/core_out.rpt`, from which nice_cpu sets
  its budget for the core's ports.

**Tools**

- `tools/mon.py` is an interactive shell on the debug link, and `make mon
  [FILE=p.bin]` runs it. It reads and writes memory, loads a `.bin` file,
  starts, holds, pauses, steps, and goes on, sets the breakpoints, and
  shows the registers and the state. It shows the program's output and
  the link's notices as they arrive, and sends console input or passes
  the terminal through to the program. It takes `--port`, `--tcp`, and
  `--cosim`, as `load.py` does.

**Documentation**

- `README.md` is now for users of the core files: the MEGA65 on its own,
  and with the serial port. The address map, the link, the screen, the
  ROM, and the Nexys4DDR's devices are in `SYSTEM.md`. The tests, the
  formal checks, `make hwtest`, and the badge are in `CONTRIBUTING.md`.

**System**

- `nicemon.vhd` is split into `mem.vhd`, `devices.vhd`, `scr_regs.vhd`,
  and `board_io.vhd`, with no change in behavior or address map.
  `kbd_ascii.vhd` is now `kbd_m65_ascii.vhd`.
- `formal/mem.sby` proves the memory by k-induction, and that a read
  returns what was written, 0 after a clear, or the ROM's word.

**Tests**

- The `.nasm` files of `sim/` are laid out in nice_cpu's columns, and
  `make test` checks the layout with nice_cpu's `nicefmt.py`.

**Demo**

- The bitstreams and the core files of the release have a demo in the
  ROM (`demo/`), so a MEGA65 with no computer on its debug UART no longer
  starts with a black screen. It shows a welcome with the version, and
  then a typewriter: what is typed on the keyboard appears on the screen,
  with RETURN, DEL, TAB, the cursor keys, CTRL-L to clear, and scrolling.
  The tools hide the ROM, and load programs as before.
- `make demo` builds it, and `make test` and CI run it in `niceemu`.

**Release**

- `make bump TAG=V1.0` moves nice_cpu to a tag, builds the R6 bitstream,
  and records the timing in `badge-mega65.json`, the badge that nice_cpu's
  README shows, and in `verified.json`.
- `make release` builds, tests, and publishes a release
  ([RELEASE.md](RELEASE.md)).
- The tags follow nice_cpu's version names, and CI takes its Zig version
  from nice_cpu's CI.

## RC06 (2026-10-27)

**Upgrade notes.**

- The debug link is version 4. `load.py` and `run.py` disable the
  breakpoints before a load, as the board keeps them until a reset, where
  `niceemu` clears them at each connection.

**Debug link and tools**

- Four breakpoints on every board, at `FFFFFFF4`–`FF`. The core pauses
  before an enabled one, and the link sends `x` with its number.
- `nicelink.py` has `set_breaks()`, and takes `x` as a pause.

**Tests**

- `tb_nicemon` stops `sim/break.nasm` at a read of memory and in an
  interrupt routine, and checks that a reset clears the breakpoints.
- `hwtest.py` has `test_break`, which runs on the board, in `make
  linktest`, and in `make cosimtest`.

**Timing**

- The R6 meets 100 MHz by 0.595 ns, and the Nexys4DDR 90 MHz by
  0.111 ns.

## RC05 (2026-10-26)

**Upgrade notes.**

- The debug UART runs at 2 Mbaud, not 115200 baud. The tools default to
  it. A bitstream from before needs `--baud 115200`.
- The debug link is version 3.

**Debug link and tools**

- Bit 4 of the control register pauses the core at a step boundary, and
  the link sends `p` (version 2). The link reaches all of the memory and
  the registers while the core is paused. The counters, the timer, and the
  fetch statistics stop. Console and keyboard bytes wait in the input
  FIFO.
- Bits 4 and 5 run one step of a paused core, and the link sends `p`
  again, or `h` if the step halted (version 3).
- Loading `primes.bin` takes 0.7 s instead of 6.9 s.
- `nicelink.py` has `PAUSE` and `step()`.

**Simulation**

- `make cosim` runs the system in GHDL with its debug UART on a TCP port,
  and the tools reach it with `--cosim PORT`.
- `make cosimtest` runs `hwtest`'s checks and programs on it against
  `niceemu`, without a board. CI runs it on both cores.

**Tests**

- `hwtest.py` has `test_pause` and `test_step`. `test_step` compares
  R0–R15 after each step with `niceemu --trace`.

**Timing**

- The R6 meets 100 MHz by 0.628 ns, and the Nexys4DDR 90 MHz by
  0.187 ns.

## RC04 (2026-10-24)

**Upgrade notes.**

- The command line on the debug UART is gone. The board speaks nice_cpu's
  debug link instead, as `niceemu --link` does, and the tools of `RC02` do
  not work with it.
- `run.py` ends at the link's halt notice, not at the halt message in the
  output. On `--timeout` it holds the core, prints the dumps, and exits
  with status 3.

**Debug link and tools**

- `tools/nicelink.py` speaks the link over the debug UART, or over TCP to
  `niceemu --link` with `--tcp PORT`. It retries a bad packet, and paces
  the input by the free space of the input FIFO.
- `run.py` takes `niceemu`'s options, including `--symbols`, and names
  where a program stopped after a halt other than `HALT`.
- `make linktest` checks the tools on `niceemu --link`, without a board.

**System**

- The microsecond counter, `TIME_LO` and `TIME_HI` at `FFFFFF44` and
  `FFFFFF45`, is exact on every board.
- The fetch statistics stop while the core is held or halted.

**Boards**

- The Nexys4DDR's 16 LEDs, two RGB LEDs, seven-segment display, five
  buttons, and 16 switches are registers at `FFFFFF90`–`96`. On the
  MEGA65, the block reads 0, as in the emulator.
- DEL with CTRL held stays DEL on the PS/2 keyboard, as on the MEGA65.
- A failed Vivado build fails `make`.

**Tests**

- `tb_board_io` checks the Nexys4DDR's drivers, and `tb_ps2_nicemon` the
  PS/2 keyboard into the core's input. Keys typed while the input is full
  are lost on the Nexys4DDR, as a PS/2 keyboard cannot wait.
- CI runs on Ubuntu 24.04, with both cores and the examples.

## RC02 (2026-10-23)

The first release candidate here. It holds:

- **The system**, `src/nicemon.vhd`: nice_cpu's pipelined core, or its
  multi-cycle core with `NICE=multi`, with RAM, a ROM at address 0,
  nice_cpu's devices, and an input FIFO fed by the debug UART and the
  keyboard.
- **Three boards**: the MEGA65 R3 and R6 at 100 MHz, and the Digilent
  Nexys4DDR at 90 MHz with a PS/2 keyboard.
- **A text display** on VGA and HDMI, with QNICE's screen registers at
  `FFFFFF80`, a cursor, and 12-bit RGB colors.
- **A command line** on the debug UART at 115200 baud, and the host tools
  `load.py`, `run.py`, and `hwtest.py`. `run.py` runs a program as
  `niceemu` does, for diffing, and `make hwtest` tests a board, with
  nice_cpu's benchmark.
- **Tests**: GHDL testbenches of the system, the keyboard, and the
  display, formal checks of the command line, the input FIFO, and the
  buses, and `vsg` lint, all in CI.
- **[EMULATOR.md](EMULATOR.md)**, the known differences from the emulator.
