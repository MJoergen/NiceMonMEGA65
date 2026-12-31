---
paths:
  - "demo/**"
  - "examples_c/**"
  - "examples_nasm/**"
  - "examples_basic/**"
---

# The programs: `demo/` and the examples

- `demo/`: nice_cpu's demo (`nice_cpu/demo`, since V1.7), built by its
  Makefile with the board's `text.nasm`, a program at `0x40000`,
  `demo.bin`, which the release ships as an asset of its own and
  BASIC's `LOAD "DEMO.BIN"` and `SYS 0x40000` run. It left the ROM in
  V2.1 (#129).
- The examples are in three folders, each with a Makefile and a README
  on its tools, how to build and run the programs:
  - `examples_c/`: C programs built through nice_cpu's wasm translator,
    with the weather display of #128, `weather.c`, for the monitor, a
    release asset of its own as `weather.bin`, whose text,
    `weather_parse.c`, is tested on the host with the answers of
    `examples_c/test/`.
  - `examples_nasm/`: programs in NICE assembly, with the tests of the
    sound by ear, `sound.nasm` and `hightone.nasm`, run in niceemu.
  - `examples_basic/`: BASIC programs, all tested in niceemu, the games
    with their boards both drawn and as text with `DRAWN = 0`:
    - `sieve.bas`, BASIC with machine code: it loads its routine,
      `sieve.nasm`, above its `HIMEM` and calls it with `USR`.
    - `weather.bas`, the weather display with `HTTP$` (#170), and the
      BBC's news under it in a ticker of sprites, over `TCP OPEN`'s
      `TLS` (#235), with no `PEEK` and no `POKE` (#265).
    - `chess.bas`, a very simple chess program after nice_chess, its
      pieces drawn from DejaVu Sans by `chess_pieces.py` (Pillow), and
      its drawn board tested under the Nexys4DDR's size of the RAM;
      `connect4.bas`, Connect Four; `gomoku.bas`, Gomoku on a
      board of 15 by 15; and `hex.bas`, Hex on a board of 11 by 11, with
      a search over the shortest paths. Each plays a player or itself,
      with compiled searches; all but chess also two players.
    - `twinkle.bas`, a tune with `PLAY`, and `tunes.bas`, two more, each
      on two voices and a bass drum, with instruments of their own.
    - `mandelbrot.bas`, the Mandelbrot set in the chunky mode;
      `mandelfn.bas`, its inner loop a function of `COMPILE`; and
      `mandelc.bas`, with it in C, `mandelc.c`, which nice_cpu's
      `nicebuild.py --entries` builds into a routine for `USR`.
    - `tennis.bas`, tennis against the computer with sprites, from
      nice_tennis, which the test's bot, `test/tennis.py`, plays over
      the link (#216), and online between two boards over UDP, on one
      network or across the Internet, which `test/tennis_online.py` plays
      on two niceemus (#260). On the Nexys4DDR it draws with glyphs of
      the font RAM (#264).
    - `maze.bas`, a game in a maze after QNICE-FPGA's `maze2d.c`,
      carved and drawn by compiled functions, with a sprite for the
      player.
    - `billiard.bas`, a billiard table with physics alone, a port of
      Billiard of the ruby repository (#259): sprites on a table in the
      bitmap mode, with the physics compiled, which the test's bot,
      `test/billiard.py`, checks against its own model in every frame.
      `PROCINPUT` alone reads the controls of the cue.

One test of the BASIC examples: `make -C examples_basic test-chess`; the
suite takes `-j`.
