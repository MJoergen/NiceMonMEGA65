# The screen in a browser: the design

This is the design note of issue #249: `nicemon.py view`, which shows
the board's screen in a web browser of a PC and types on the board from
there, and later plays its sound. Stage 1, the picture and the keys, is
written. How to use it is in
[tools/README.md](../tools/README.md#nicemonpy-view).

## Contents

- [Decisions](#decisions)
- [The parts](#the-parts)
- [The picture](#the-picture)
- [The keys](#the-keys)
- [The WebSocket](#the-websocket)
- [Security](#security)
- [Testing](#testing)
- [Stages](#stages)
- [Limits](#limits)

## Decisions

Those of the issue, its review of 2026-12-28, and stage 1.

| Question | Decision | Why |
|---|---|---|
| VNC or a page | A page of our own, served by the bridge. | VNC carries no sound. The words of the screen are far fewer than its pixels, and Python is spared the drawing. |
| What the bridge sends | The words that changed, by their addresses. The page draws. | The same for every source of the words. |
| What sets the speed | `--share`, the share of the time that the core may be paused, 5% by default. There is no `--fps`. | The share is the cost that a user weighs. One number of pictures a second costs 5% in the text and 37% in the bitmap mode. |
| The share on the serial port | 50% by default. | At 230400 baud a text screen takes about a second, so 5% would give a picture every 20 seconds. |
| The length of a pause | One visit reads at most the 2560 words of a text screen, and 512 more. Over the serial port it reads 256 at a time. | About 10 ms over Ethernet, in every mode. |
| A page that nobody sees | Nothing is read. | It costs the program nothing. |
| The keys' tables | In the bridge, in Python. The page sends the browser's names of the key. | One test for them, with no browser. |
| The repeat of a held key | The PC's. | As in `niceemu --window`. |
| Two pages at once | The new one takes over, and the old one says so. | One set of changes, and one keyboard. |
| `view FILE` | Loads and starts the program first, with `--monitor`, `--bas`, and `--rom` of `load`. | The link takes one host, so a `load` before the bridge loses the program's first output. |
| Buttons | RUN/STOP, HELP, and F13. | A laptop has no Pause key, and few PCs have the others. |
| Dependencies | The Python standard library, and a browser. Node.js for the test alone. | As the other tools. |

## The parts

| File | What it has |
|---|---|
| `tools/lib/screen.py` | The addresses of the screen's words, and the reads over the link: `read_link()` for `screenshot.py`, and `LinkSource` for the bridge. |
| `tools/lib/view.py` | The subcommand: the server of the page, the keys, and the loop between the link and the page. |
| `tools/lib/websock.py` | The WebSocket's handshake and frames. |
| `tools/view/index.html`, `page.mjs` | The page: the canvas, the keys, the buttons, and the connection. |
| `tools/view/draw.mjs` | The drawing, with no use of the browser. |
| `tools/viewtest.py` | The test, with `viewtest.nasm`, the program that it shows, and `viewdraw.mjs`, which runs `draw.mjs` in Node.js. |

One thread uses the link. Each connection of a browser has a thread that
reads and one that sends, so that a slow browser does not hold up the
link. The page answers each update, and with 4 unanswered the bridge
reads no more of the screen until an answer comes.

`LinkSource` is the source of the words. Its `changes()` gives what
changed since it was called last. Stage 4 adds a second source, with the
same `changes()`, and the page does not know which one it is.

## The picture

The link reaches the screen only while the core is paused
(nice_cpu's DEBUG.md §3). `LinkSource` pauses it for a **visit**, which
reads the screen's registers, the sprites' positions when the sprites
show, and then a part of the rest:

1. **What is new.** Words that did not show at the last visit are read
   first: the screen when the mode changes, the font RAM when the font
   base selects it, and the palette and the bitmap of a sprite that
   appears or changes its bitmap. A program prepares these and then
   shows them, so they are right from their first picture on. The page
   gets nothing until they are all read, but no longer than 49152 words
   take, so that a program that always shows new sprites is seen.
2. **The screen.** The text whole, or an eighth of a picture of pixels,
   or a sixteenth of one of the high-resolution mode, in turn.
3. **A slice of 256 words** of the font RAM, the palettes, and the
   bitmaps that show, in turn. The link cannot tell whether they
   changed, so a change shows once its turn comes. The character ROM is
   read once.

After a pause of t, the next visit waits for t / share. A pause to write
the keys counts too. A core that is held, halted, or paused already is
read at up to 10 pictures a second, as that costs no program time.

Measured on the R6 on 2026-12-29:

| Line | Share | Text, pictures a second | Bitmap mode |
|---|---|---|---|
| Ethernet | 5% | 5 to 7 | 0.6 |
| Ethernet | 40% | 59, for a share of 28% | 10 |
| Serial port, 230400 baud | 50% | 0.26 | not measured |

A visit of a text screen takes about 4 ms when one follows another, and
about 10 ms after a wait of 90 ms, as the clock of a PC that is mostly
idle runs slowly. With the receiver of nice_cpu's `nicelink.py`, which
takes an answer apart byte by byte, it was 20 ms, so the bridge has one
of its own, `QuickLink` of `screen.py`, which takes runs of bytes. The
test compares the two.

The size of the screen's memory, where the display offset wraps, is
found once, when a program first turns the offset on, with a write that
shows for a moment.

## The keys

A key does two things, as on the board:

- **The keys held down** (`0xFFFC0000`, [SYSTEM.md](SYSTEM.md#the-keys-held-down)).
  `KeyboardEvent.code` names the key's place, which gives its bit. The
  bridge writes the 8 words in a pause of their own. A press and a
  release of one key that arrive together are two writes, so that the
  press shows. Without the signature at `0xFFFC0008`, the words may be
  the program's RAM, and the bridge does not write them.
- **The console bytes** of nice_cpu's DEVICES.md §1.5, from
  `KeyboardEvent.key`, with the MEGA65's Home, Page Up, Page Down, and
  RUN/STOP. They need no pause, and wait in the bridge for room in the
  program's input buffer. CTRL with ALT is AltGr.

On the board, only a reset releases the keys that a host holds. So the
bridge releases them when it starts and ends, and when the page loses
the focus, is hidden, or goes away.

The page's keys go to a text box that covers the picture and shows
nothing, not to the canvas, as a browser composes the characters of dead
keys only in a box.

## The WebSocket

The page connects to `/socket`. The bridge sends:

- **Binary**: an update, of runs of words. Each run is its address, its
  number of words, and the words, all of 32 bits, the low byte first.
- **Text**, JSON, once a second: `{"type": "status", "core": "running",
  "paused": 4.9, "pictures": 9.8, "keys": true}`, with the share in
  percent.

The page sends JSON:

| `type` | Fields | When |
|---|---|---|
| `taken` | | It has taken an update. |
| `visible` | `visible` | It connected, or was hidden or shown. |
| `key` | `code`, `key`, `down`, `ctrl`, `alt`, `meta` | A key went down, repeats, or went up. |
| `text` | `text` | Text came in another way than by a key. |
| `release` | | It lost the focus. |

A close with the status 4001 says that another page took over.

## Security

The page types on the board, and any website that is open in the browser
can try to connect to a WebSocket on `localhost`.

- The bridge listens on `127.0.0.1` alone, unless `--listen` names
  another address.
- It takes a WebSocket only when the `Origin` is that of its own `Host`,
  and the host is `localhost`, an IP address, or the name of `--listen`.
  The second rule keeps out a website whose name leads to this PC.
- No other website may show the page in a frame (`frame-ancestors`).

There is no password, as the debug link has none.

## Testing

`make viewtest` needs no board
([CONTRIBUTING.md](../CONTRIBUTING.md#the-tools-and-niceemu)). The
page's drawing is the third, after niceemu's `frame.zig` and
`screenshot.py`, and the test compares all three in every pixel, in each
mode and with the sprites.

## Stages

1. **Written.** The picture and the keys, with the reads over the link.
   Tested on the R6 over Ethernet, with moves of nice_chess typed in the
   page in Chrome and in Firefox.
2. #261: a sender of the sound over UDP, in the RTL.
3. #262: the sound in the bridge and the page.
4. #263: the picture over UDP, with no pause. To be decided once stages
   1 to 3 are in use.

## Limits

- **A bridge that is killed** (`kill -9`) during a read leaves the core
  paused. Ctrl-C and SIGTERM let it go on.
- **The on-board debugger.** It and the bridge share the pause with no
  lock (DEBUG.md §3). When F3 pauses the core during a read, the bridge's
  go-on after the read undoes it. Its strip is not in the picture, as the
  link cannot read its memory.
- **MEGA with HELP** cannot be pressed over the link.
- **A picture may mix two moments**, as its parts are read one after
  another while the program draws.
- **The frame counter and the sound run on in a pause**, so a game that
  keeps pace by the frame counter misses frames.
- **A page that vanishes with no close of its connection**, as when a
  laptop sleeps, leaves its keys held until TCP gives up, or another page
  connects.
