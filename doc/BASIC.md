# The BASIC interpreter

The design of the BASIC interpreter in the ROM, issue
[#54](https://github.com/MJoergen/NiceMonMEGA65/issues/54), and the
stages of the work. **All ten stages are written: the shell
(#112), the numbers (#113), the programs (#114), the files (#60), the
strings (#116), the functions (#117), the screen editor (#118), the
structure (#119), the errors (#120), and the machine (#121).**
[BASIC_SURVEY.md](BASIC_SURVEY.md) is the survey behind it. #54 lists
the features and what is left out, and this note does not repeat the
list. It has the rest: the decisions, the limits of the target, the
ROM's main loop, the numbers, the memory, the internals, the room in
the ROM, the order of the work, with the issue of each stage, and
what the stages need of the monitor.

- [Decisions](#decisions)
- [What it runs on](#what-it-runs-on)
- [The main loop](#the-main-loop)
- [The language](#the-language)
- [The memory](#the-memory)
- [Inside](#inside)
- [Assembly](#assembly)
- [Tests](#tests)
- [Stages](#stages)
- [What the stages need of the monitor](#what-the-stages-need-of-the-monitor)
- [The ROM's room](#the-roms-room)
- [Releases](#releases)
- [Open questions](#open-questions)

## Decisions

Made on 2026-11-11, but for the first two, which are of 2026-11-12,
the names of the statements, which are of 2026-11-15, NICE
assembly from stage 2 on and the decisions of stage 2, which are of
2026-11-16, the four after them, which are of 2026-11-18, the
one after them, which is of 2026-11-20, and the last two, which are
of 2026-11-21.
They replace the 32-bit float in software, and the number that is an
integer until a fraction appears, of the day before
([Numbers](#numbers) has why). The first, the third, and the fourth
settle the three open questions of #54.

- **One kind of number**, the IEEE 754 binary64 value, a double.
  BASIC has no integers of its own, and no second precision.
- **The numbers are the FPU's**, the floating-point unit of
  [nice_cpu#161](https://github.com/MJoergen/nice_cpu/issues/161),
  which nice_cpu `V2.2` has. The ROM has no float routines, and no
  fallback in software ([The FPU](#the-fpu)).
- **BASIC is the ROM's main loop.** It replaces `monitor_cmd.nasm`
  whole: the monitor's commands become statements. The dispatch table,
  the HAL, and the programs at `0x40000` stay as they are.
- **NICE assembly from stage 2 on.** Stage 1, the shell, was written
  in C, in `basic.c`. The first step of stage 2 ported it to
  assembly, #115, and every stage after it is written in assembly,
  as C would fill the ROM at stage 3
  ([The ROM's room](#the-roms-room)).
- **Graphics, sprites, and sound** came later, each with its
  hardware, as part of stage 10 ([The machine](#the-machine)), and
  the sound has a section of its own ([Sound](#sound)).
- **The first stage** is only what keeps the board as usable as it is:
  `LOAD` and `SYS`, so that a program such as nice_chess still loads
  and runs, and the monitor's other commands under new names.
- **`DUMP` and `DIS` stay**: the monitor's `d` and `u`, with the
  disassembler, are statements for good.
- **The names of the statements** are those of
  [The main loop](#the-main-loop). `LOAD` picks the kind of file by
  its name, with no `BLOAD`, and a TFTP server is the last argument
  of `LOAD`, `RUN`, `DIR`, `SAVE`, and `BSAVE`, with no `TFTP`. The top of BASIC's
  memory is `HIMEM`.
- **Stage 2's numbers** are those of [Numbers](#numbers): `PRINT`
  with the FPU's 15 digits, `DIV` and `MOD` on words, no `A%`
  (which #161 added later), and names of up to 16 characters, packed.
- **The stages 2 and 3 go to `V2.3.2`**, a release of BASIC alone.
  Stage 1 was in `V2.2.1`, and `V2.3.1` comes between, with BASIC's
  image on a card
  ([#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153)),
  after which a new BASIC needs no bitstream
  ([Releases](#releases)).
- **What stage 3 needs of the monitor is in `V2.3.1`**: three entries
  for a line input of BASIC's own, and the size of BASIC's RAM in the
  header of its image
  ([What the stages need of the monitor](#what-the-stages-need-of-the-monitor)).
- **Stage 2 tokenizes the line** that it runs, in the format of
  [Lines and tokens](#lines-and-tokens), so that stage 3 adds the
  stored lines and `LIST`, and no second evaluator. So the token of a
  constant keeps its digits (open question 6). A variable that was
  never assigned is an error, `Undefined variable`, and `DIV` or `MOD`
  by 0 is `Division by zero`, as `/` is.
- **Stage 3's programs** are those of [Programs](#programs): a `FOR`
  loop runs its body at least once, as in V2, an edit of the program
  keeps the variables, an array is made by `DIM` alone, and `GET A`
  gives the code of a key, or 0, with no wait. The variables follow
  the program, and a name's token holds its offset from their start
  ([The memory](#the-memory)).
- **Stage 6's functions** are those of [Numbers](#numbers): the FPU's
  `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`, `ATAN`, `LOG`, `LOG2`,
  `LOG10`, and `EXP`, and `PI`, where #117 had only V2's, with `ATN`.
  The inverse functions are named `ASIN`, `ACOS`, and `ATAN`, so there
  is no `ATN`. `RND` takes its argument as Microsoft's BASIC does, and
  starts from the same state at each cold start. `^` groups to the
  left. The ECMA-55 suite, whose programs need `DATA` and strings,
  waited for stage 5, which has them, and `make ecma55` runs it
  ([Tests](#tests)).
- **A name with `%` holds a whole number**, `A%` and `A%(`, for every
  variable and not for arrays alone
  ([#161](https://github.com/MJoergen/NiceMonMEGA65/issues/161)),
  where stage 2 had no `A%`. An element of an array of `%` is one
  word, a signed 32-bit integer, so the array is half as large. A
  value stored in a `%` name is rounded toward zero, as `POKE` rounds
  its value, and one outside -2^31 to 2^31 - 1 is an
  `Illegal quantity`. The arithmetic stays on doubles, so `%` is a way
  of storing a number and not a second kind of number
  ([Numbers](#numbers)).
- **No names are reserved** for the keywords of later stages
  ([#160](https://github.com/MJoergen/NiceMonMEGA65/issues/160)). A
  new keyword is a break, which the notes of its release list, as
  those of `V2.5` list `TI`, `OFF`, and the others. The break is not
  silent: a statement that sets a variable of the keyword's name, by
  `=`, `FOR`, `READ`, `INPUT`, `GET`, or `DIM`, is a `Syntax error`
  when it runs, and a keyword is a whole name, so only a variable of
  exactly that name breaks. The error names the keyword, `Syntax
  error; TI is a keyword in 10`, with the number 11 of any `Syntax
  error`
  ([#164](https://github.com/MJoergen/NiceMonMEGA65/issues/164)). The
  line is stored and `LOAD` takes it, as only the run knows which
  names of a statement are its variables, and the program can then be
  listed and fixed. The names of graphics, sprites, and sound wait for
  their design, and the virtual screens (#163) have none yet.

## What it runs on

Measured on 2026-11-11, at commit 9f92b1a, before the ROM was split
into the monitor's image and BASIC's (#152). The numbers of today, for
every source, are in
[monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words) and
[basic/README.md](../basic/README.md#its-words), and
[The ROM's room](#the-roms-room) has those of the split.

| What | Words |
|---|---:|
| The ROM, `0x0000`–`0x7FFF` | 32768 |
| The monitor, all its sources | 19313 |
| The monitor's `monitor_cmd.nasm`, which BASIC replaces, with 2469 words of text | 4070 |
| The monitor's `fat32.c` | 9435 |
| The monitor's `monitor_eth.nasm` | 1856 |
| The monitor's `clock.c` | 1176 |
| The monitor's `monitor_dis.nasm`, the disassembler of `u` | 1079 |
| The demo, which left the ROM in V2.1 (#129) | 4978 |
| Free without the demo | 13455 |
| The RAM of the ROM's C code, `0xFFFFF400`–`0xFFFFFEFF` | 2816 |
| The part of that RAM used by `fat32.c` and `clock.c`, with the C stack of 1024 | 1953 |
| A program's RAM on the MEGA65, `0x8000`–`0x1EFFF` | 92K |
| A program's RAM on the Nexys4DDR, `0x8000`–`0xEFFF` | 28K |

Since V4.0 (#238), a program's RAM is `0x40000`–`0x5DFFF`, 120K words,
on the MEGA65, and `0x40000`–`0x4DFFF`, 56K, on the Nexys4DDR, and the
MEGA65's ROM has 64K words, of which the image takes the first 32768.

These facts bound the design:

- **C had no floats in the ROM.** nice_cpu's float library keeps words
  of its own in the image, which is ROM here, so `nicebuild.py --ram`
  refuses a program that uses floats. The library is also 6578 words,
  for `float` and `double`. So the ROM's C code had no `double`, and
  the library is no fallback for the FPU.
- **C costs 6 to 8 words a line**, which is why BASIC is assembly
  from stage 2 on. `fat32.c` was 9435 words from 1162 lines of code,
  8.1 a line, and `clock.c` 1176 from 197, 6.0, both at `-Oz`.
- **C's constants cost RAM too.** With `--ram`, every data segment was
  copied to the RAM at the cold start, the strings and the tables
  among them. 863 words were free there.
- **One wasm module.** A program has one (WASM.md), so the shell's
  `basic.c` joined `fat32.c` and `clock.c` in `ROM_C`, and shared
  their memory and their C stack of 4096 bytes, until #148, #115,
  and #149 took the clock, the shell, and FAT32 out of it, which left
  the ROM with no C. There was no `malloc`, and no `setjmp`.
- **The texts of the ROM are four characters a word.** The monitor had
  3250 words of `.ASCII_L` text. #131 packed them with `.ASCII_B`, and
  the monitor reads them through the byte window, which reaches the
  ROM: they are 868 words now, with the 0 words that end some.
- **A word of the memory has 32 bits**, and a double holds every whole
  number up to 2^53. So a screen word with its colors, an IP address,
  and an address in a byte window survive a double, and so does the
  microsecond counter, with its 64 bits, for 285 years. A 32-bit
  float holds whole numbers up to 2^24 only, and they would not
  survive it.
- **The FPU is there.** nice_cpu `V2.2` has it, in the emulator and
  in `fpu.vhd`, and every board has it since #136.
- **A console read takes its byte.** Nothing tells that a byte waits
  without taking it. From a file, as in the tests, a read never finds "no byte":
  it gives the next byte of the file. And in `niceemu --window`, two
  reads that find no byte within 1000 steps put the emulator to sleep
  (nice_cpu's DEVICES.md §1.6).
- **The MEGA65's keyboard has no key for insert or clear.** INST/DEL
  gives DEL with SHIFT too, and CLR/HOME gives Home with SHIFT too
  ([SYSTEM.md](SYSTEM.md#the-keyboard)).

## The main loop

The cold start prints the banner, `HELP lists the statements`, and
`READY.`, and reads a line. The free words were to go where that line
is, and no stage prints them so far. A line that starts with a number
is stored, from stage 3 on. Any other line runs at once. `mon_exit` comes back to `READY.`.

The monitor's commands become these statements
([Decisions](#decisions)). A name is a string in quotes, and
a number is decimal, or hex with `0x`, where the monitor took bare
hex.

| Monitor | BASIC |
|---|---|
| `r [ADDR]` | `SYS addr` |
| `r 0` | `SYS 0`, the cold start, entry 0 of the table |
| `load NAME` | `LOAD "NAME.BIN"` |
| `l` | `LOAD` with no name: the lines of a `.bin` file from the console |
| `tftp IP NAME` | `LOAD "NAME", "IP"`, or `"IP:PORT"` |
| `tftp IP [PAT]` | `DIR "IP" [, "PAT"]` |
| `dir [SLOT]` | `DIR [slot]` |
| `save NAME ADDR N` | `BSAVE "NAME", addr, n`, `SAVE` before V2.4 |
| `del NAME` | `DELETE "NAME"`, as BASIC 65 has it beside `DELETE` of lines |
| `i [A.B.C.D]` | `IP ["A.B.C.D"]` |
| `i dhcp` | `DHCP` |
| `m [MAC]` | `MAC ["02:4E:49:43:45:01"]` |
| `time [D T]` | `TIME ["2026-11-11 14:30:00"]` |
| `time ntp [S] [Z]` | `NTP ["SERVER"] [, "+HH:MM"]`, `""` for the server of DHCP |
| `baud [RATE]` | `BAUD [rate]` |
| `d [ADDR] [N]` | `DUMP [addr] [, n]` |
| `u [ADDR] [N]` | `DIS [addr] [, n]` |
| `c` | `CLS` |
| `v` | `VER` |
| `?` | `HELP`, as `?` is `PRINT` |
| `h` | `HALT`, which the tests end with |
| `x` | None: the demo left the ROM in V2.1, and `x` with it (#129) |

- **`SYS addr`** calls the address as `r` does: R1 the entry of
  `mon_putc`, R2 and R3 0, and E 0 (nice_cpu's ABI.md, "Programs under
  a monitor"). When the routine returns, BASIC restores what `mon_exit`
  restores, clears the FPU's stack and its flags, as the routine may
  use the FPU, and goes on with the next statement. It prints the
  status, `Returned 0000002A`, in a program too (settled in #179, as
  the code and basic/README.md have it); `USR` is the call that prints
  nothing. A program that ends through `exit` or `mon_exit` lands at
  `READY.`.
- **`LOAD` picks by the name.** A name that ends in `.BIN` is a file of
  address and word pairs, loaded as `load` loads it. Any other name is
  a BASIC program as text, with `.BAS` added when it has no extension
  (#60), since stage 4. So `LOAD "CHESS"` looks for `CHESS.BAS`, and
  before stage 4 it was an error that asked for a `.BIN` name. There is
  no `BLOAD`: BASIC 65's loads bytes at an address that it is given,
  and a `.bin` file has its addresses in it.
- **`BSAVE` writes words, and `SAVE` the program.** `BSAVE "NAME",
  addr, n` writes words as a `.bin` file, with `.BIN` added when the
  name has no extension, so that `LOAD` reads it back, as BASIC 65's
  `BSAVE` writes memory. `SAVE "NAME"` writes the program as text, with
  `.BAS` added, since stage 4. Before V2.4 `SAVE "NAME", addr, n`
  wrote the words, and the rename freed `SAVE`'s number for a slot.
- **A TFTP server is the last argument**, a string, of `LOAD`, of
  `RUN` since stage 4, of `DIR`, and of `SAVE` and `BSAVE` since
  V2.4.1 (#155), which write to it. There is no `TFTP` statement.
  `tools/nicemon.py tftpd` takes writes only with `--write`, as TFTP
  has no login.
- **A slot is the last argument**, a number, of `DIR`, `LOAD`, `SAVE`,
  `BSAVE`, `DELETE`, and `RUN` of a file, since V2.4. It mounts the
  card in that slot first, and the statements after it use that card,
  as the monitor mounts the slot of the last mount. The string or the
  number tells a server from a slot.
- **A `.bin` file and BASIC share the RAM.** BASIC has its variables
  there from stage 2 on, and its program from stage 3 on, so a `.bin`
  word below the top of BASIC's memory means `NEW` first. A program
  at `0x40000` is started before a variable is made. A routine for a
  BASIC program to call is loaded above that top, which `HIMEM`
  holds, as BBC BASIC has it: `PRINT HIMEM` reads it, and
  `HIMEM = 0x41000` lowers it, where the C64 has `POKE 55` and `56`.
- **nice_chess** is then `LOAD "CHESS.BIN"` and `SYS 0x40000`, where it
  was `load CHESS.BIN` and `r`. `RUN "CHESS.BIN"` does both, since
  stage 4.

## The language

#54 has the list. This section has what the decisions add to it, and
where the list needs a change.

### Numbers

A program sees one kind of number, and inside there is one kind too:
a double, IEEE 754 binary64, on the FPU ([The FPU](#the-fpu)).

- `5`, `0x1F`, `5.0`, `.5`, and `1E3` are all doubles. A double holds
  every whole number up to 2^53, so a word of the memory, a count, and
  an address are exact.
- `+`, `-`, `*`, and `/` are the FPU's, each rounded once. So
  `PRINT 1/3` does not print 0, `6/2` is 3, and a large product is a
  number like any other, with 53 bits of it kept.
- `AND`, `OR`, `XOR`, `NOT`, `<<`, `>>`, `DIV`, and `MOD` work on
  words, each one command of the FPU. An operand is truncated to a
  signed 32-bit word, and one that does not fit is an error. The
  result is a signed word, but for `DIV` of -2^31 by -1, which is
  2^31. `DIV` and `MOD` divide toward zero, and `MOD` has the sign of
  its left operand. `>>` shifts 0 in.
- A comparison gives -1 or 0.
- The operators, from the one that binds most: `^`, the signs `-` and
  `+`, then `*`, `/`, `DIV`, and `MOD`, then `+` and `-`, then `<<`
  and `>>`, the comparisons, `NOT`, `AND`, and last `OR` and `XOR`.
  That is V2's order, with each new operator beside its like.
- A variable is two words, the double. Nothing says what it holds, as
  it holds one kind. `A$` is a string.
- A name with `%`, `A%`, holds a whole number, and `A%(` is an array
  of them (#161). `A`, `A%`, `A$`, and their arrays are different
  names. A value stored in one is rounded toward zero and must fit a
  signed 32-bit integer, -2^31 to 2^31 - 1, or it is an
  `Illegal quantity`. That is the rule of `POKE`, of a subscript, and
  of the operators on words, the FPU's `FPU_X_W` with the test of the
  class's bit 21, `x_word` in `basic_expr.nasm`, so `A% = -1.5` gives
  -1, and `A%(I) = X` stores the word that `POKE A, X` writes. It
  rounds toward zero, not down as `INT` does, as no rule of its own is
  needed then. A `%` variable is two words, as any other, which hold
  its whole number as a double, so it is read as any other. An element
  of a `%` array is one word, which the FPU reads through `FPU_X_W`
  with no rounding, so an array of flags or of words is half as large,
  which counts in the Nexys4DDR's 24K words. The arithmetic stays on
  doubles: `%` is how a number is stored, not a second kind of number,
  and no operator has a second path. A `FOR` of a `%` variable rounds
  each value that `NEXT` stores, as `I% = I% + S` would, so a step
  below 1 never ends the loop, as a step of 0 does not. A 32-bit float, through
  `FPU_X_S`, costs the same, but holds whole numbers only up to 2^24,
  so an address or a word from `PEEK` would lose bits, and `PRINT`'s
  15 digits would show its rounding: 0.1 prints as
  `0.100000001490116`.
- `ABS`, `SGN`, `INT`, and `SQR` are the FPU's arithmetic, and `INT`
  rounds down. `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`, `ATAN`, `LOG`,
  `LOG2`, `LOG10`, `EXP`, and `^` are its functions, each one
  command, and so are `HYPOT(Y, X)` and `ATAN2(Y, X)` (#197), which
  take Y first, as C and the FPU do, and `MIN(A, B)` and
  `MAX(A, B)` (#206), whose commands take -0 as less than 0, and `PI`
  is its constant. `FRAC(X)` (#206) is `FMOD` of `X` and 1, which is
  exact and keeps the sign of `X`, so `FRAC(-2.75)` is -0.75, as
  BBC BASIC's and C's `modf` give it, and not 0.25, `X - INT(X)`.
  `FRE(X)` (#206) is V2's name: it sweeps the heap and gives
  `V_SBOT - V_AEND`, the words from the end of the arrays to the
  heap's bottom, which the lines, the variables, the arrays, and the
  strings share. `X` is evaluated and not used, as in V2. `LOG` is the natural logarithm,
  as in V2. `^` multiplies when the exponent is whole, so `10^2` is
  100 and `(-2)^3` is -8, and groups to the left, so `2^3^2` is 64,
  as in V2, BBC BASIC, and ECMA-55.
- `SIN`, `COS`, and `TAN` take any finite argument, as the FPU
  reduces it by π/2 from nice_cpu's `V3.1` on
  ([nice_cpu#185](https://github.com/MJoergen/nice_cpu/issues/185)).
  Before it, they were an `Illegal quantity` beyond 2^20 · π/2, about
  1.6 million.
- `RND(X)` is Microsoft's: a positive `X` gives the next number, a
  negative one seeds the generator with its bits first, so the numbers
  after `RND(-1)` are the same each time, and 0 seeds it with two
  words of the board's random numbers, `0xFFFFFF52`, or with the cycle
  counter where that word reads 0
  ([#211](https://github.com/MJoergen/NiceMonMEGA65/issues/211)). The
  generator starts from the same state at each cold start, as the
  C64's does, so a test in `niceemu` and a run on the board give the
  same numbers.
- A program never sees an infinity or a NaN: a division by zero, an
  overflow, and a function of an argument that it does not take are
  errors. The FPU flags `LOG(0)` and 0 to a negative power as a
  division by zero, a pole, so they are `Division by zero`, as `1/0`
  is, though the C64 says `ILLEGAL QUANTITY` for `LOG(0)` (decided
  2026-11-20: one rule, the FPU's, for every pole). A result too
  small for a double goes to 0 by steps, with no error.
- `PRINT` shows a number with the FPU's `DIGITS 15`, its trailing
  zeros dropped, as C's `%.15G` does: in fixed notation while the
  exponent is -4 to 14, with a 0 before the point, and in E notation
  else, with a sign and at least two digits in the exponent. So
  `1/3` is `0.333333333333333`, `0.1 + 0.2` is `0.3`, `1E15` is
  `1E+15`, and `0.00001` is `1E-05`. `DIGITS` rounds once, from
  nice_cpu's `V2.4` on, so the digits are those of `%.15G`
  ([nice_cpu#200](https://github.com/MJoergen/nice_cpu/issues/200),
  [#154](https://github.com/MJoergen/NiceMonMEGA65/issues/154)). A
  negative number has its `-`, and no blank comes before or after a
  number. A `,` in `PRINT` goes
  to the next column of 8.
- A constant is read as at most 16 digits in BCD and an exponent,
  `FROMBCD` and `SCALE10`. Digits after the 16th round the 16th.
- `LIST` and `SAVE` write a constant so that a program saved and
  loaded is the same program: the token of a constant keeps its
  digits ([Lines and tokens](#lines-and-tokens)).
- An address from `0x80000000` on is a negative number: `0xFFFF0000`
  prints as -65536. `HEX$` shows the word. `PEEK` gives a signed word
  too, and a number above 2^31 - 1 is no address: `POKE 0xFFFFFF00, 0`
  writes the word, and `POKE 4294967040, 0` is an error.

Why one kind, where the note of 2026-11-11 had an integer until a
fraction appears: that was for a 32-bit float, which holds whole
numbers up to 2^24 only, so that `POKE a, PEEK(a) OR 1` would lose
bits with no integers beside it. A double loses none. A variable was
two words with the word that said which it held, and is two words as
a double. So the integers bought only speed, against a float in
software. They cost a second path in every operator, an `Overflow`
that turned an integer into a float, and a `/` that was an error
until the floats came. On the FPU an add takes a few cycles, by the
estimate of nice_cpu#161, and in stage 2 an operator with a variable
after it takes 43 steps in `niceemu` ([Stages](#stages)).

What it costs: BASIC's numbers wait for the FPU
([Releases](#releases)). A number that is computed and printed does
not read back as the same number, which takes 17 digits. And an array
of whole numbers has two words for each.

### Names and keywords

- A name is letters and digits, up to 16 of them, every one
  significant, in either case, and a keyword is a whole name:
  `TOTAL` is a variable, though it
  starts with `TO`. So `FORI=1TO10` of V2 needs its blanks here.
- A name that starts with `PROC` or `FN` and goes on is a procedure or
  a function, as in BBC BASIC, so no variable starts with them.

### Programs

Stage 3's language, decided on 2026-11-18. V2 is the model where
these do not say otherwise.

- **A line number** is 0 to 65535. A line with a number is stored,
  or replaces the line of that number, and a bare number deletes its
  line. A line that the tokenizer refuses is not stored, and its
  error is shown at once. The other errors come when the line runs:
  the check of a whole line at its entry, of #54, comes with the
  editor, stage 7.
- **An edit keeps the variables.** Their table moves with the end of
  the program and keeps its values. The frames and `CONT` are
  dropped, as they hold the addresses of lines. `RUN` and `CLR` clear
  the values, and `NEW` the names too.
- **`GOTO` and `GOSUB` take a line number**, as in V2, and not an
  expression, so that a target is found once and kept. A line that is
  not there is `Undefined line`.
- **`IF` on one line**: `IF c THEN 100`, `IF c GOTO 100`, and `IF c
  THEN` with statements, each with an `ELSE` and a line number or
  statements after it. A false condition goes on after the `ELSE` of
  its `IF`, counting the `IF`s between, or at the next line.
- **A `FOR` loop runs its body at least once**, as in V2 and BBC
  BASIC: `NEXT` adds the step and compares, so `FOR` searches for
  nothing. `FOR I = 5 TO 1` runs once, where ECMA-55 runs it no time.
  A `FOR` of a variable that has a frame drops that frame and those
  above it. `NEXT` with no name takes the latest loop, and `NEXT I, J`
  ends two.
- **An array is made by `DIM` alone.** An array that no `DIM` made is
  `Undefined array`, where V2 makes one of 11 elements, so a V2
  listing may need a `DIM` more. An array has one or two dimensions,
  from 0: `DIM A(10)` has 11 elements, and `DIM B(3, 4)` 20. `A` and
  `A(` are two names, as in V2. An index outside is `Bad subscript`,
  and a second `DIM` of an array is `Redimensioned array`.
- **`GET A`** gives the code of the next key typed ahead, or 0 when
  there is none, and does not wait, as the C64's `GET` does not.
  Stage 5 adds `GET A$`, the key as a string, or `""`.
- **`INPUT`** prints `? `, or a prompt in quotes first, and reads
  numbers, with commas between them, and from stage 5 strings
  ([Strings](#strings)). A line that is no number is
  `Redo from start`, and the line is read again, and so is one with a
  number that the variable cannot take. An error in the subscripts of
  an element is an error as in any statement, as no other answer
  mends it. Too few numbers ask for the rest with `?? `, and too many
  print `Extra ignored`. CTRL-C there is a break.
- **`STOP` and the break key** print `Break in 20`, and `END` nothing.
  `CONT` goes on after either, and after `END`, unless the program was
  edited or an error came since: then it is `Can't continue`.
- **An error in a program** prints its message and the line's number,
  `Syntax error in 20`, as in V2, and the frames are dropped.
- **`HIMEM = n`** does a `CLR`, as the frames are below it. It is
  `Out of memory` below the end of the variables and the frames' room,
  and above the RAM. The arrays do not count, as the `CLR` frees
  them.

### Listings

`LIST` indents the lines in a block and colors the parts of a line,
#174, decided on 2026-11-24. The user's guide is in
[basic/README.md](../basic/README.md#how-listings-look).

- **`LISTO N`**, BBC BASIC's name, sets three bits: bit 0 indents and
  right-aligns the line numbers, bit 1 colors `LIST`, `DIS`,
  `DUMP`, `HELP`, and, since V3.3.1, the names of `DIR`, and bit 2,
  since V3.4, shows the sections, below. The default is 7, 3 before V4.2, which a cold start
  sets and `NEW` keeps. `LISTO` is a new keyword, so a program with a variable
  of that name breaks (#160), and the release notes say so.
- **The indent is computed, never stored.** A line stores its tokens
  alone, and the blanks typed before a line's number and after it are
  dropped when it is entered. A level is one blank. `FOR`, `DO`, a
  block's `THEN`, and the `DEF` of a `PROC` or of a `FN` over lines
  open one. `NEXT`, and one more for each comma of its list, `LOOP`,
  `ENDIF`, `ENDPROC`, and an `=` that starts a line, the end of a `FN`
  over lines, close one, and a block's `ELSE` closes one and opens one.
  Since V3.4, an `ENDPROC` after an `IF` on its line closes none, as it
  leaves the procedure early: before, the rest of the procedure was a
  level too far out. One on a line of its own in a block `IF` still
  closes one, as a line is counted without those before it.
  A line's indent is the depth less the levels that it closes before
  it opens one. The depth is never below 0, and the indent is at most
  16 blanks.
- **The numbers are right-aligned** to the digits of the last line's
  number, when the indent is on, so that the indents line up.
- **`SAVE` writes the indent too**, so a saved file reads well on a
  PC. It never writes colors.
- **The colors** are a table of a color for each kind of token: line
  numbers gray, names light blue, numbers light green, strings and
  `DATA` yellow, `REM` cyan, and the rest the user's color. A color
  that is the background's is the user's instead.
- **The sections** (#221, decided on 2026-12-13): with bit 2, an empty
  line is between two listed lines when the second's number is more than
  10 above the first's, or when the second is marked: a `REM` that
  starts the line, 1 to 4 hashtags, and a blank or the line's end. It
  is on by default since V4.2, and `SAVE` writes the empty lines, as it writes
  the indent.
- **`RENUMBER` keeps the marked sections**: it rounds the number of a
  marked line, but the first, up to a multiple of 10 to the power of its
  hashtags. `LIST` looks at the mark too, as the rounding may leave no
  gap: after 1190 comes 1200. A mark before each `DEF` was turned down,
  as `RENUMBER` would have to look ahead from each `REM`, and functions
  of one line would each be a section.

How it is built, in `basic_prog.nasm`:

- `list_pre` walks the lines before the first one listed and counts
  their levels, so `LIST 100-200` starts at the right depth, and finds
  the last line's number for the width. `list_count` counts the levels
  of a line, with `tok_skip`.
- `list_line` compares the number of each line with the next one's, and
  `sect_mark` finds the mark in the packed text of the `REM`.
  `RENUMBER` computes each new number with `rn_step`, in its check for
  an overflow, for the jumps and the breakpoints, and for the lines, so
  the three agree, and an overflow changes nothing.
- `hue_on` keeps the user's color in `V_LCOL`, with bit 0 set, and
  `hue` sets a color of the table with `scr_color`, only when it
  changes. `hue_off` sets the user's color again at the end of a
  listing, and `main`, `err`, and `brk` call it too, so CTRL-C or an
  error in a listing leaves no color behind. `hue_on` does nothing
  while `SAVE` writes, as `V_SPOS` is not 0 then.
- The blanks before a line's number, and all but one after it, do not
  count toward the 254 characters of a line: the screen editor's
  RETURN leaves them out (`ed_copy_sq`), and so does its check of a
  key typed into a full line (`ed_sq`), and `LOAD` drops them from a
  file's line (`bin_char`). Without that, a line that lists in 254
  characters would not go back in once indented.
- `HELP` colors the syntax of each line, up to two blanks, a word at a
  time: a keyword of the table in the user's color, another name light
  blue, and a string yellow. Three lines of the help got a second blank
  for it.

### Strings

Stage 5 (#116) has strings, as V2 has them, written in
`basic/basic_str.nasm` (decided on 2026-11-20):

- **A name with `$`**, `A$`, is a string variable, and `A$(` an array
  of strings, from `DIM A$(N)`, its elements empty. `A`, `A$`, `A(`,
  and `A$(` are four names. A string never assigned is an `Undefined
  variable`, as a number is.
- **A string** has 0 to 255 characters, bytes from 0 to 255. Longer is
  `String too long`.
- **The operators**: `+` joins two strings, and `=`, `<>`, `<`, `<=`,
  `>`, and `>=` compare them by their bytes, a shorter string first
  when it starts the other, and give -1 or 0, as the comparisons of
  numbers do. So `IF A$ = "Y" AND N > 0` works. A string where a
  number goes, or a number where a string goes, is `Type mismatch`.
  A comparison of strings starts with a string, not with `(`.
- **The functions**: `LEN`, `ASC`, `VAL`, and `INSTR(A$, B$ [, N])`
  give numbers, and `CHR$`, `STR$`, `HEX$`, `LEFT$`, `MID$(A$, N
  [, M])`, `RIGHT$`, and `TIME$` strings. `STR$` is the text that
  `PRINT` shows, without its blanks, `HEX$` 8 digits in upper case,
  and `VAL` the number at the start of the string, after blanks, or 0.
  `INSTR` gives the position from 1, or 0, and finds an empty string
  at its start. `RINSTR` (#226) looks the other way, for the last one
  that starts at `N` or before it, and finds an empty string at `N`, at
  most one past the end. A count past the end is the end; a position below 1,
  a negative count, `ASC("")`, and `CHR$` outside 0 to 255 are
  `Illegal quantity`.
- **The functions of #206** (decided on 2026-12-11): `STRING$(N, A$)`
  is `N` times all of `A$`, as in BBC BASIC, and not its first
  character, as in Microsoft's BASIC, which also takes a code.
  `UPPER$` and `LOWER$`, Locomotive BASIC's names, change `A` to `Z`
  and the letters of ISO 8859-1, `0xC0` to `0xDE` and `0xE0` to `0xFE`
  but `0xD7` and `0xF7`, which the screen shows and `HTTP$` gives, in
  a new block. `TRIM$` drops the characters 0 to 32 at both ends, TAB,
  CR, and LF among them, which a web server's lines end with, and
  points into its string, as `LEFT$` does. `STR$(X, W [, D])` pads the
  text with blanks before it up to `W`, 0 to 255, and with `D`, 0 to
  15, is C's `%W.Df`: `put_fix` asks the FPU for `DIGITS n`, `n` the
  digits before the point plus `D`, which rounds once and correctly,
  and a carry, as of 9.996 to 10.00, comes back as 1 and zeros with
  the exponent one higher, so one more digit is shown. An `n` of 0 is
  10^-D or 0, as `X` is above a half of 10^-D or not, and an `n` below
  0 is 0. For an `n` of 0 the FPU has no digits to ask for, and its 15
  digits do not tell: 0.05 is a little above the half of 0.1 in
  binary, and C shows it as 0.1. So `put_fix` takes |X| · 10^(D+1)
  with `XMUL`, the product rounded and its error, which are exact, and
  compares them with 5. A result of 0 has no sign, and an `n` above
  15, which the FPU's 15 digits cannot show, is shown as `PRINT` shows
  it, in E notation from 10^15 on.
- **Binary, and `POINTER`, of #206** (decided on 2026-12-11): a
  constant after `0b` is a `K_HEX` token with `HEX_BIN` and the count
  of its digits typed, up to 32, so `LIST` shows `0b00111100` with its
  zeros, where a hex constant loses them. `VAL` and `INPUT` take it, as
  `str_num` tokenizes the number. `BIN$(X [, N])` writes through
  `put_bits`, `LIST`'s, into `V_SCR`. `POINTER(V)` takes a variable,
  not an expression, and gives the address of its value, as `lvalue`
  and `lvalue_s` find it, which `USR` passes to a routine. A C routine
  turns it into a byte offset in its entry, as `POINTER` has no second
  form for C.
- **`PACK` and `UNPACK$`, of #225**: `PACK(A$ [, N])` takes four
  characters from `N`, `MID$`'s position, the first in bits 31..24, the
  order of SHA-256 and of the network, and 0 for each past the end, as
  the block of a hash is filled with zeros. A position past the end is
  the end, as in `s_cut`, so that no count of characters wraps. The
  order is the opposite of `BGET`'s, `BPUT#`'s, and of `.ASCII_B`, and
  has no argument for the other, as no program needs it yet.
  `UNPACK$(X)` is its inverse, a new block of four characters, so that
  a digest kept as words can be turned back into text.
- **`TIME$`** is `YYYY-MM-DD HH:MM:SS`, or `""` when the clock is not
  set, and `TIME$ = A$` sets the clock as `TIME` does. A string it
  does not take is `Illegal quantity`.
- **`INPUT`** reads a string as it is typed, without the blanks around
  it, up to a comma or the end, or one in quotes, with commas in it.
  Text after the closing quote is `Redo from start`. `GET A$` gives
  the key typed ahead, or `""`.
- **`DATA`** holds items as they are typed, numbers and strings, with
  commas between them, up to the end of the line or a colon outside
  quotes. `READ` reads them in order into variables, as `INPUT` reads
  a line, and a string's item into a number is a `Syntax error`.
  `RESTORE` reads from the first `DATA` again, and `RESTORE N` from
  the line `N` on. Past the last item is `Out of data`, and `RUN` and
  `CLR` start from the first.
- **The statements of stage 1** take a string expression where they
  take a name or an address in quotes: `LOAD A$`, `IP "10.0." + B$`.
  It may have 80 characters.

### Structure

Stage 8 (#119) is written, in `basic/basic_struct.nasm` (decided on
2026-11-20): `ON`, the functions and procedures of `DEF FN` and `DEF
PROC`, with `LOCAL`, `DO` and `LOOP`, and the block `IF`.

- **`ON X GOTO N, M, ...`** and **`ON X GOSUB N, M, ...`** go to the
  line of the X-th number, as `GOTO` and `GOSUB` go to it. X is rounded
  toward zero, as every word of an argument is, where ECMA-55 rounds
  it to the nearest. An X of 0, or past the list, goes on after the
  statement, as in V2, where ECMA-55 has an error, and one below 0 is
  `Illegal quantity`. The numbers are line numbers' tokens, so they
  keep the address of their line once found, and `RENUMBER` changes
  them. A `GOSUB` comes back after the whole statement.
- **`DEF FNA(X, Y) = E`** defines a function, which `FNA(1, 2)` calls,
  as in BBC BASIC, so a name that starts with `FN` and goes on is a
  function's, never a variable's. `FNA$` gives a string. A function
  may have no parameters, `DEF FNP = 3.14`, and then no parentheses at
  its call. The first call finds the `DEF` in the program, the first
  of them, and keeps its address and its line; `CLR`, `RUN`, and an
  edit find it again. So a call may come before its `DEF` in the
  program. A `DEF` that runs passes over the rest of its line, as `REM`
  does, so it works only in a program's line.
- **A function over lines** is a `DEF FNA(X)` with no `=` after its
  parameters. Its call runs the statements after them, on that line and
  the next, up to a statement `= E`, which ends the call with the value
  E. So `IF N < 2 THEN = 1` returns early. The statements run inside the
  expression of the call, which stays on the processor's stack, and the
  numbers that pend in it move to the function's frame, and back with
  its value, so that the function has the FPU's whole stack. The
  program's end in a function is `FN without =`, and `END`, `STOP`, or
  the break key there ends the call, after which `CONT` cannot go on.
  A function calls itself about 30 deep, 30 for the tests' factorial,
  as the call of a function over lines may start while 512 words of
  the processor's stack are taken at most; past it, it is `Formula too
  complex`.
- **`DEF PROCA(X, Y$)`** defines a procedure, a statement of its own,
  which `PROCA(1, "S")` calls. It runs the statements after the
  parameters up to `ENDPROC`, which goes on after the call. A procedure
  is on the frames alone, not on the processor's stack, so it calls
  itself as deep as the frames have room, 73 deep for one with a
  parameter.
- **The parameters** are variables of numbers or of strings, and the
  arguments, as many, of their kinds. A call evaluates all the
  arguments, then keeps the parameters' values in a frame, and sets the
  parameters to the arguments; `ENDPROC` and `=` set them again, so the
  other variables are the program's. A string that a frame keeps is
  still the variable's block of the heap, which the frame owns while it
  is there, so the sweep moves it, with no copy. An error inside a
  function or a procedure leaves its parameters as the call set them.
  So does a `GOTO` out of one.
- **`LOCAL X, Y$`**, in a procedure or a function, keeps the variables'
  values in a frame, as the parameters' are, and sets them to 0 and to
  an empty string, until the `ENDPROC` or the `=`. A `FOR` or a `DO`
  must not start before a `LOCAL` that is inside it, as the frame of
  `LOCAL` hides the loop's from its `NEXT`, `LOOP`, or `EXIT`.
- **The frames bound each other**: `RETURN` finds no `GOSUB` past a
  procedure's or a function's frame, `ENDPROC` no procedure past a
  function's, and `=` no function past a procedure's. A `GOSUB` inside
  a procedure, whose subroutine ends with `ENDPROC`, is dropped, as are
  the loops inside it.
- **The errors**: a function or a procedure with no `DEF` is
  `Undefined function` or `Undefined procedure`, and arguments that
  are not as many as the parameters are a `Syntax error`, and one of
  the other kind a `Type mismatch`. `ENDPROC`, `=`, and `LOCAL` where
  no procedure or function runs are `ENDPROC without PROC`, `= without
  FN`, and `LOCAL without PROC`. An error in an argument is reported
  in the line of the call.
- **`DO` and `LOOP`** run the statements between them again, with
  `WHILE X` or `UNTIL X` after either, or after none, which loops until
  an `EXIT`, a `GOTO` out of it, or a `RETURN`. A `DO` pushes a frame
  of `FOR`'s 8 words: the token after the `DO`, its line, and the
  token after the `LOOP` and its line, which the first `LOOP` that
  runs keeps. A `DO` whose test fails before that finds its `LOOP` in
  the program, counting the `DO`s and `LOOP`s between, and `Missing
  LOOP` when there is none. A `DO` and its `LOOP` may be in one line or
  in many, nested, and with `FOR` loops inside. A `DO` that runs again,
  after a `GOTO` back to it, drops its old frame and those after it,
  as a `FOR` of the same variable does.
- **`EXIT`** goes on after the `LOOP` of the latest `DO`, without it and
  the `FOR` loops inside it, so `EXIT` in a `FOR` loop in a `DO` leaves
  both. A `LOOP` or an `EXIT` with no `DO` frame after the last
  `GOSUB`'s is `LOOP without DO` or `EXIT without DO`, as `NEXT`
  without its `FOR` is.
- **The block `IF`**: an `IF` whose `THEN` ends its line runs the lines
  after it when X is not 0, up to an `ELSE` that starts a line, which
  goes on at the `ENDIF`'s line. When X is 0, it goes on after that
  `ELSE`, or at the line of the `ENDIF`, which starts its line. Blocks
  nest, and a one-line `IF` inside one is as before. The tokenizer marks
  a `THEN` at the end of a line and an `ELSE` at its start, each with a
  word after it, where the first run keeps the line it finds, so the
  scan runs once, as a `GOTO`'s line is found once. An edit clears those
  words, as it clears `GOTO`'s. A block with no `ENDIF` is `Missing
  ENDIF`. An `IF ... THEN` with nothing after it did nothing before;
  now it starts a block. In a direct line it runs nothing after.

### The compiler

`COMPILE FNA [, FNB ...]` (#219, decided on 2026-12-13) turns a function
of `DEF FN` into machine code in `basic/basic_comp.nasm`. Stage 1, the
functions on one line, an expression of numbers, is written, and so is
stage 2, the functions over lines, with the assignments, `IF`, `DO`,
`LOOP`, and `EXIT`, and stage 3 (#222), with `FOR`, `GOTO`, `POKE`, the
elements of arrays, `PEEK`, `TI`, `RND`, and `KEY`. The procedures of
`DEF PROC`, with `LOCAL` in procedures and functions, are #231.

- **A statement with no value.** The function's own call runs the code,
  so the program has no address to keep, and prints the same with and
  without its `COMPILE`.
- **The same bits and the same checks.** The compiler walks the tokens
  as the evaluator does and writes the instructions that the evaluator
  runs, on the FPU's stack, with the test for a variable with no value,
  that of a divisor, and that of the FPU's flags. No switch turns them
  off.
- **The code is a pinned block of the heap**, which the function's entry
  owns. An edit forgets it, as the addresses of the variables in it
  move.
- **Two walks**, the first of which only counts the words and finds what
  is `Can't compile`, so a failure changes nothing.
- **The blocks nest by their place in the text**, so a loop of the code
  has no frame. The function ends at the first `=` outside every block
  and `IF`, or before the next line that starts with `DEF`.
- **A `GOTO` goes where the frames allow it.** The interpreter has no
  frame for a loop that a `GOTO` jumps into, and keeps that of a loop
  that it leaves, which the next `LOOP` or plain `NEXT` then takes. The
  code has no frames, so a `GOTO` that would run otherwise there does
  not compile: one into a loop, one out of a `DO` that stays in another
  loop, and one out of a `FOR` that stays in a `FOR` whose `NEXT` names
  no variable. One case stays: after a `GOTO` out of a `FOR I`, a `FOR
  K` with a `FOR I` in it is `NEXT without FOR` at `NEXT K` in the
  interpreter, as the inner `FOR I` drops the old frame and that of `K`.
  The code runs it.
- **A `FOR` keeps its limit and step in the code**, as a compiled
  function cannot call itself.
- **The FN frame is the interpreter's**, for the code of a function over
  lines and for the walk of `COMPILE` itself. So the numbers that pend
  are moved aside, an error has its line in the function, and `TRAP`,
  `RESUME`, and the break key work with no code of their own. The walk
  marks a variable as assigned with the L frame of a `LOCAL`, which an
  error takes back.
- **A procedure runs as a function over lines** (#231): its call makes
  a FN frame with no value, of the kind of a string's function, between
  the PROC frame and its `LOCAL`s, and its `ENDPROC` leaves through the
  same routine as `=`. So `TRAP`, `RESUME`, and CTRL-C treat its call
  as they treat a function's: an error is the call's, which unwinds its
  parameters and its `LOCAL`s, `RESUME` runs the call again, and there
  is no `CONT`. Its lines keep their frames after an error, up to the
  next typed line (#236), so the variables after one differ. Called in an expression, the code runs up
  to `ENDPROC`, which is then `ENDPROC without PROC`, as for its lines.
- **`LOCAL` runs once, where the text puts it** (decided on 2026-12-16):
  outside every block and `IF`, not after a `GOTO`, and on no line that
  a `GOTO` goes back to. So the frames of the `LOCAL`s are the same
  each time at each `=` and `ENDPROC`, which find the FN frame at a
  constant offset. The code calls the interpreter's routine for the
  frame, and writes the words of the variables with `%` to their
  doubles first, and reads them again after, as the frame keeps the
  doubles. `= X` in a procedure, `ENDPROC` in a function, and a
  procedure with no `ENDPROC` at its end do not compile, as they are
  errors of the program (decided on 2026-12-16).
- **The debugger stays off in the code** (decided on 2026-12-16), as for
  a function: `TRACE`, `STEP`, and `BREAK` do not see the lines of a
  compiled procedure.
- **The test for a value goes** where the compiler knows the answer: for
  a parameter, for a variable that the function assigned before, outside
  every block, and for one that has a value when `COMPILE` runs with no
  frames, as only an edit, `RUN`, `CLR`, or `HIMEM` takes a value away,
  and each drops the code.
- **The gain.** In steps of `niceemu` for each call, less those of `Y =
  I` (measured 2026-12-13):

| Body | As its line | Compiled |
|---|---:|---:|
| `X` | 247 | 206 |
| `X * X + 1` | 330 | 209 |
| `((X + 1) * X - 3) * X + SQR(X * X + 4) / 2` | 683 | 227 |
| `X * X + ...`, 8 products | 958 | 249 |

The call is about 200 of them, so the gain is in the functions over
lines, with their loops inside the code. 1000 rounds of the loop of
`mandelbrot.bas` take 84717 steps, and 1189963 as lines, 14 times as
many. The picture takes 38650 ms in `niceemu` with the loop compiled,
`examples_basic/mandelfn.bas`, 294936 ms as `mandelbrot.bas`, and 35944
ms with the loop in C, `mandelc.bas`. On the R6 it takes 1611 ms, where
BASIC takes 8101 ms and the C 1280 ms (measured 2026-12-15). Code with
no checks, written by a script and called with `USR`, took 1543 ms
(measured 2026-12-13).

The sieve of `examples_basic/sieve.bas`, as a function with its size as
the parameter, takes 1.77 million steps compiled, and 13.54 million as
its lines, 8 times as many. An element costs more than a variable, as
each is a call that checks its subscript
(measured 2026-12-14). On the R6 it takes 65 ms compiled and 392 ms as
its lines, 6 times as long, as a step of the code takes more cycles
there than one of the interpreter (measured 2026-12-14).

The procedures of `examples_basic/connect4.bas` and `gomoku.bas`
(#231) make a game of the computer against itself 2.8 and 4.6 times as
fast on the R6 in V3.5: 20.2 s where it took 56.2 for Connect Four, and 7.6 s
where it took 34.9 for Gomoku, with the same moves and nodes as in
`niceemu` (measured 2026-12-16).

The core's fetch statistics (nice_cpu's MICROARCH.md §8.1) say where the
cycles of the two go, in millions (measured 2026-12-14 on the R6):

| | As lines | Compiled |
|---|---:|---:|
| Instructions | 13.42 | 1.76 |
| Cycles | 39.15 | 6.54 |
| of them: work, RETIRE | 14.87 | 1.81 |
| refills after a jump, REFILL and BUBBLE | 13.54 | 0.34 |
| waits for data, as the FPU's result, STALL and READ | 6.19 | 2.78 |
| the rest | 4.55 | 1.60 |

So the work falls 8 times, as the instructions do, and the refills 40
times, but the waits only 2 times, and they grow from 16 to 43 percent
of the time. The stores in `F%` are more than a third of the compiled
time, at 106 cycles each, and the `FOR`s a quarter, at 94 cycles a round.
[basic/README.md](../basic/README.md#the-speed-of-compiled-code) has the
cycles of each statement.

These figures are with what #223 has changed so far. The first is the
cheaper jumps:

- **A jump back is a `JMPR`**, which the core predicts, so a round of a
  `NEXT`, a `LOOP`, or a `GOTO` back no longer costs the 7 cycles of a
  jump that it does not (MICROARCH.md §5.4).
- **A call is one word**, not two instructions of three words, and so is
  a jump to an error. `cp_code` gives each its distance from the place
  of the code.
- **`IF X THEN EXIT` and `IF X THEN N`**, with N further on and nothing
  after it, are one jump when X is true, and not a jump over a jump when
  it is false. That saves the 7 cycles when X is false, as it mostly is
  where a loop ends, and costs about 3 more when it is true. Any other
  `IF` needs no change: a true one already jumps nowhere before its
  statements.

The jumps take 8 words of the ROM. Measured on the R6 before and after them
(2026-12-14), in cycles but for the two programs:

| | Before | After | Less |
|---|---:|---:|---:|
| The sieve, 8190 | 90.9 ms | 85.9 ms | 5.5% |
| The picture of `mandelfn.bas` | 1618 ms | 1601 ms | 1.1% |
| A round of an empty `FOR` | 101 | 94 | 7% |
| A round of `DO: I = I + 1`, `IF I > N THEN EXIT`, `LOOP` | 115 | 101 | 12% |
| `IF I < 0 THEN N`, not true | 39 | 31 | 21% |
| `IF I > 0 THEN N`, true | 36 | 39 | 8% more |
| `A%(L) = L` | 191 | 185 | 3% |

The model of nice_cpu's `bench/pipecycles.py` on a trace of `niceemu`
gave 5.3 percent for a sieve of 500, 5.8 for the `FOR`, and 11.8 for the
`DO`, so it is good enough to try such a change without a board.

The second is the elements of arrays. A store in `F%` made nine calls
and jumps and six returns, at 7 cycles a return, and read the FPU's
status four times:

- **`ar_one`** reads the flags and whether the subscript fits a word at
  once, and calls nothing. So does `flag_word`, for `ar_row`, `ar_col`,
  and `POKE`.
- **The store is in the code**, as `COMPILE` knows from the array's name
  whether an element is a word or a double. A word is tested for its
  range there.

They take 50 words of the ROM, and each store about 10 of the code, not
2 (measured 2026-12-14 on the R6, after the jumps):

| | Before | After | Less |
|---|---:|---:|---:|
| The sieve, 8190 | 85.9 ms | 65.4 ms | 24% |
| `X = A(L)` | 126 | 94 | 25% |
| `A(L) = J` | 145 | 98 | 32% |
| `A%(L) = L` | 185 | 106 | 43% |
| `X = M(L, L)` | 228 | 184 | 19% |
| `POKE 0x1F000, L` | 131 | 91 | 31% |

The third is **whole numbers as words** (decided on 2026-12-14, with the
design in a comment of #223). A variable with `%` always holds a whole
number that fits a word. So in a function with a loop the code keeps it
as a word in a table after the code, and adds, compares, and takes
subscripts with the processor.
[basic/README.md](../basic/README.md#the-speed-of-compiled-code) has the
forms that it takes.

- **The doubles are written back** when the function ends, and by `err`
  and the break key, as nothing else looks at a variable while the code
  runs, and an error never comes back into it.
- **Words in memory, not in registers** (until #279, below). By the model, registers would
  save 13 percent more, but the ROM's routines use most of them.
- **No form needs two versions of the code** (until #279, below). An assignment takes one sum
  or difference, whose overflow is the `Illegal quantity` that the store
  gives. A limit of a `FOR` beyond a word is no error, so it becomes the
  largest word, or the smallest, which the variable cannot pass either.
- **The compiler tries the words first**, and goes back to the start of
  the expression when it is no such form, with the code of before.
- **`PEEK` and `POKE`** in a function keep its variables doubles, as they
  could reach one through `POINTER`.
- **It takes 615 words of the ROM**, where the guess was 250 to 400, and
  leaves 657 free. Less than 1000 was accepted for it.

On the R6 (measured 2026-12-14), each statement in a loop of `I%`, less
the empty loop, in cycles. The first column is from the same statement
with no `%` on the simple variables, after the first two changes:

| | Doubles | Words |
|---|---:|---:|
| The sieve, 8190 | 65.4 ms | 25.0 ms |
| A round of an empty `FOR` | 94 | 29 |
| `K = I + L` | 54 | 16 |
| `A%(L) = L`, and `A%(L%) = K%` | 106 | 44 |
| `IF I < 0 THEN K = L`, not true | 39 | 15 |

The sieve with words takes 2.50 million cycles for 0.95 million
instructions. The waits for data are 0.39 million of them, where they
were 2.78 with doubles.

`WADD` and `ROR` (#224, written on 2026-12-14) are functions of two
words with no FPU command, as `SCRCHR` is. `WRAP(X)`, any whole number
modulo 2^32, reads better for a long sum, but the sum stays on the FPU,
so it was not taken. The compiler tries a tree of these two, `AND`, `OR`,
`XOR`, `NOT`, and shifts by a constant (`cw_ops`) after the sum of two
words: the value so far is in R1, a constant or a variable is the
operand of the next instruction, and for anything else R1 waits on the
processor's stack. None of them can fail, so the code has no test and
needs no FPU. One thing in the tree that is no word, and the whole
expression takes the FPU. The interpreter refuses a `Formula too
complex` when it runs out of the FPU's 16 numbers, and such code does
not, as it uses none.

On the R6, in cycles, each in a loop of `I%`, less the empty loop
(measured 2026-12-14):

| | As its line | Compiled |
|---|---:|---:|
| `B% = WADD(A%, C%)` | 668 | 15 |
| `Q = A% + C%: B% = Q - INT(Q / 4294967296 + 0.5) * 4294967296` | 1324 | 205 |
| `B% = ROR(A%, 6)` | 654 | 14 |
| `B% = A% >> 6 OR A% << 26` | 678 | 23 |
| `B% = ROR(A%, 6) XOR ROR(A%, 11) XOR ROR(A%, 25)` | 1456 | 32 |
| the same with `>>`, `<<`, and `OR` | 1747 | 59 |
| `W%(0) = WADD(W%(0), A%)` | 1021 | 82 |

A block of SHA-256 (`basic/test/wadd.bas`) takes 0.43 ms compiled and
9.3 ms as its lines. Without `WADD` and `ROR` it takes 1.75 ms and 15.9.
Nearly all of the gain is `WADD`'s. `ROR` is in as it reads better.
The four additions of #224 and #226 take 260 words of the ROM with their
help.

**Whole expressions as words** (#279's stage 1). `MULH`, `SAR`, shifts by
a variable, and `+` and `-` at any place join the tree of `cw_ops`.

- **The error of a sum cannot come at once.** In `A% + B% - C%` the first
  sum may pass a word and the value still fit, and in `A% + B% + W%(9)`
  the `Bad subscript` comes first as lines. So a sum in the middle, a
  count that may be below 0, and the sign of a word jump to a second code
  of the whole expression, on the FPU, which is that of before. It gives
  the lines' value and error by its making, and no operand of such an
  expression changes anything, so it may run twice.
- **The last operator of the expression** needs none of it, as its
  overflow is the store's `Illegal quantity`.
- **The cost is memory, not time**: the check of a sum is one instruction
  that is not taken, and the second code lies behind a jump. The code of
  an expression with such a sum is about twice as long.
- **The limit of a `FOR`** always has the second code, which takes a limit
  past a word as the largest word or the smallest.
- **`+=` and `-=`** still take one operand, and a comparison two, as words.

It takes 208 words of the ROM with the help, and left 238 free. So the
compiler then went to a part of its own, at `0xE000`, in the MEGA65's ROM
alone ([BASIC_ROM.md](BASIC_ROM.md#the-compiler-at-0xe000)).

**Arrays at their place** (#279's stage 2, decided on 2027-01-01). The
code of an array that has its `DIM` has its address and sizes as
constants, and checks the subscript in place, with no call.

- **What can move an array** is a typed line that makes a name, as the
  names come before the arrays. `var_new` then forgets the code that has
  such a constant, as an edit forgets all. So a program never loses its
  code, and a typed line that makes a name makes the calls after it slower
  until the next `COMPILE`. The other way, to change the constants in the
  code when the arrays move, needs a table of them for a rare case.
- **An array with no `DIM` yet** keeps the calls of before, so its `DIM`
  may come after the `COMPILE` as it could.
- **A constant subscript** is checked by `COMPILE`, and is an address then.

On the R6 a round of an MP3 decoder's loop, with four `MULH` and two
stores, takes 1.71 µs, where it took 2.31 after stage 1, and 42.9 as lines
(measured 2027-01-01). An element with `%` takes 14 to 17 cycles, where it
took 44 to 47, and the sieve 15 ms, where it took 26.

**Variables in registers** (#279's stage 3, written on 2027-01-01). R6 to
R12 have the seven variables with `%` that the function uses most.

- **R6 to R12 and no more**, as the routines that the code calls often use
  R1 to R5, and those registers then need no store around a call. `RDOT`
  and the break key's poll, one in many rounds, store them.
- **A variable is an operand.** The compiler no longer loads each value
  into R1. An operand that needs no code, a variable, a constant, an
  element at a register, or the product of the math unit, goes into the
  instruction that uses it, and only what is in R1 waits on the stack.
- **The line is looked up at the error.** `V_CUR` took a store in each
  line, for a number that only an error reads. The errors are calls now,
  whose return address tells the line by a table after the code, two words
  a line.
- **A check of a subscript counts until its variable changes.** The
  compiler keeps the range of values that the checks left for each
  register, and leaves out a check that it covers. It forgets ranges
  rather than follow them: at each loop, each `IF`'s end, and, with a
  `GOTO`, each line. `test/compile.py` has functions made to find one that
  is kept too long, and was tried on compilers broken on purpose.
- **The operands of the math unit** are written each time. To leave out one
  that is there already, the last part of the stage in the issue, is not
  done.

On the R6 (measured 2027-01-01), three procedures of a prototype of an MP3
decoder, a call of each, with the same results:

| | Stage 2 | Stage 3 |
|---|---:|---:|
| The synthesis window | 3.55 ms | 1.84 ms |
| The DCT of 32 | 0.84 ms | 0.54 ms |
| The long transform, 32 subbands | 1.16 ms | 0.79 ms |

The sieve takes 9 ms, where it took 15.

### The machine

Stage 10 (#121) is written, in `basic/basic_mach.nasm` (decided on
2026-11-21), with the names of BASIC 65 where they fit. It needs
nothing new of the monitor: it uses the entries `scr_color`,
`scr_moveto`, and `scr_getxy`, and the registers of the hardware, as
BASIC uses the FPU's.

- **`TI`** is the microsecond counter of nice_cpu's DEVICES.md §3, all
  64 bits of it, as a double, read low word first. It cannot be set.
  It is real time on a board and in `niceemu`, and counts a microsecond
  a step with `--step-time`, so a test sees the same each time.
- **`SLEEP S`** waits `S` seconds, a fraction too, as BASIC 65's. It
  polls the console as a program's statements do: CTRL-C breaks it,
  `CONT` goes on after it, and the other keys go into the ring of the
  keys typed ahead. `con_key` keeps the network going meanwhile. Each
  round writes the microseconds left, up to 10000, to `TIME_SKIP`,
  which `niceemu --step-time` skips at once and a board ignores, so a
  test of `SLEEP` takes no real time.
- **`FOREGROUND N`** and **`BACKGROUND N`** take BASIC 65's 16
  colors, the C65's palette at its start, and **`FOREGROUND R, G,
  B`** any of the 4096 that a screen word has. Three numbers keep the
  16 apart from the small values of red, green, and blue. The text
  has no `PALETTE`, as a screen word holds its color, so a new palette
  would change only the characters printed after it; the bitmap mode's
  palette has its own (#204, below). There is no `BORDER`, as the
  display has no border.
- **`CURSOR [ON | OFF] [, C, R [, S]]`** and **`RCURSOR C, R`** are
  BASIC 65's. The place goes through `scr_moveto`, which stops it at
  the last column and row, so it follows #183's 32 rows. `ON`, `OFF`,
  and the style write bits 6 to 4 of `0xFFFFFF80`: a style of 0 is
  solid and 1 blinking, as BASIC 65's, and 2 and 3 are the same,
  small. `READY.` shows the cursor again, blinking, as `mon_exit` does
  after a program. `RCURSOR` makes its variables in a line typed, as
  `INPUT` does.
- **The display offset** has no statement. `scr_back` uses it for the
  scrollback, and `scr_cls` turns it off, so a statement would fight
  the editor. `POKE 0xFFFFFF85` reaches it, and the virtual screens of
  stage 11 are the place for one.
- **`TI` and `OFF`** are new keywords, so a saved program with a
  variable of either name gets a `Syntax error` (open question 5,
  settled: no names are reserved).
  `ON` is the statement's keyword, read again after `CURSOR`.
- **`USR(A [, X1 [, X2 [, X3 [, X4]]]])`** (#179, decided on
  2026-11-30) calls a routine as a C function of nice_cpu's ABI.md,
  with up to four words in R1 to R4, and gives its R1 as a signed
  word. It is for nice_mp3, whose BASIC calls its decoder about 20
  times a second, where `SYS` prints its status and restores the state
  after a program. `USR` prints nothing and restores nothing of the
  screen, the font, the mode word, the sound, or the network. BASIC
  keeps R8 to R12 and the SR itself, moves the numbers that pend on the
  FPU's stack to the processor's stack around the call, as a FN over
  lines does into its frame, and clears what the routine left on the
  FPU. A word of 0 at `A` is the error 114, `No program`, which a
  `TRAP` takes, where `SYS` prints its line. Four words and no doubles,
  as a routine that wants a double reads it from memory; and no `CALL`
  statement beside it, as `X = USR(A)` covers a call whose result goes
  unused. The name is BASIC 65's and the C64's, whose `USR(X)` calls
  through a vector, with the address first here, as for `SYS`. It is
  a new keyword.
- **`KEY(N)`** (#191) is -1 while the key with the USB HID ID `N` is
  held, and else 0, from the bitmap of nice_cpu's DEVICES.md §14 at
  `0xFFFC0000`, for games, which `GET` cannot serve: it gives a key once
  when pressed and again as it repeats, never how long it is held, nor
  two keys at once. The numbers are HID's, not names, as DEVICES.md
  has them, so a program works on each board and layout. `N` past 255
  or below 0 is an `Illegal quantity`. `KEY` reads the bitmap and not
  the signature, so on a system without the keys it gives 0. It is a
  token of the functions, `K_FN` with 0x10000, and a new keyword, in
  22 words (measured 2026-12-03).
- **The sprites** (#192, decided on 2026-12-03) get BASIC 65's names,
  with arguments of their own: `SPRITE N, ON [, B]`, `SPRITE N, OFF`,
  and `SPRITE OFF`, `MOVSPR N, X, Y`, `SPRCOLOR N, I, R, G, B`, and
  `SPRDEF B, R, A$`, which write the words of nice_cpu's DEVICES.md §13.
  `MOVSPR` takes the top left corner, as the position word has it, not
  the center, so that `PEEK` of the word shows what `MOVSPR` was given.
  `SPRDEF` takes a row of 32 characters, a hex digit or `.` for 0 each,
  so that a row of `DATA` reads as a picture, with any of the 16 colors;
  it checks the whole row before it writes it. `SPRITE N, ON` sets bit 8
  of the mode word, and `SPRITE OFF` clears it and bit 31 of each
  control word; `SPRITE N, OFF` keeps the sprite's bitmap. Nothing else
  of BASIC changes them, so a program that ends, stops, or fails leaves
  them shown, and the return of `SYS` hides them, as `mon_restore`
  writes 0 to the mode word. Each statement checks first that the board
  has the sprites, with bit 8 of the mode word as DEVICES.md §13.3 says,
  set or read back after a write that is undone, as the Nexys4DDR has
  RAM in the block for video; else it is the error 119, `No sprites`.
  They are four new keywords, in 344 words with their help (measured
  2026-12-03). The bits of nice_cpu's `V3.4` (#205) are five more numbers
  of `SPRITE N, ON, B`, in the order of BASIC 7 and BASIC 65: the
  priority, the size in x and in y, and after them the mirrors, which
  those have not. A statement of their own would need a keyword, and
  bits added to `B` would have to be looked up.
- **`ON FRAME GOSUB N`** (#193, decided on 2026-12-03) calls line `N`
  once a frame, as `GOSUB` does, for a game that moves its sprites
  each frame while its other work takes longer. nice_cpu has no
  interrupts (nice_cpu#162), so `run` checks the frame counter at
  `0xFFFFFF10` before each statement, not only at each poll of the
  break key, so that the latency is one statement. The handler's frame
  is a `GOSUB` frame with a mark, and `V_FIN` points to it while the
  handler runs, so it is not called again until its `RETURN`, which
  runs the statement it came before first; so a handler slower than a
  frame runs once a frame at most, and the program still goes on.
  `SLEEP` calls it too, from a frame that keeps the end of the wait,
  where its `RETURN` waits on. `INPUT`, `GET`, and `PLAY`'s wait for
  room do not, as the handler may move the cursor, and as `PLAY` would
  have to resume in its string. An error in the handler goes to
  `TRAP`, with `EL` the handler's line. `ON FRAME OFF`, `END`, and
  `drop_run`, so `RUN`, `CLR`, `NEW`, an edit, and an error that no
  `TRAP` takes, turn it off; `STOP` and the break key keep it for
  `CONT`, and direct mode never calls it. `FRAME` is the counter, a
  token of the functions, `K_FN` with 0x400002, as `TI` is. The check
  is two steps in each statement without a handler, which make the
  benchmarks 1.5 to 2 percent longer in `niceemu` (the sieve 13635378
  steps to 13836104), and some 9 with one, which with a handler that
  counts makes the sieve 7 percent longer (measured 2026-12-03). In
  `niceemu --window`, a read of the counter is an idle read, which
  makes it sleep, so a program with a handler runs slowly there
  (nice_cpu#236). It is one new keyword, in 191 words with its help
  (measured 2026-12-03).
- **`FRAMELINE`** (#228, decided on 2026-12-14) is the line that ran
  before `ON FRAME`'s handler, so that a handler can count the lines
  that take the time, with no `PEEK` of BASIC's own words. It is not the
  line that the handler's `RETURN` goes on in, as the handler runs after
  the slow statement, which is often the last of its line. `f_call`
  keeps `V_STMT`, the statement that ran, and `FRAMELINE` looks for its
  line, so a handler without it pays one instruction. In a `SLEEP` it is
  the `SLEEP`'s line, and after a `CONT`, which is in no line, the line
  that goes on. With the 907 samples of one move of `chess.bas` in
  `niceemu`, line 3890 got 10.7 percent, where its steps in the trace
  are 10.8, and the line that goes on got 5.2. It is one new keyword, a
  number with no parentheses, as `EL` is, and -1 outside the handler, in
  47 words with its help (measured 2026-12-14).
- **`CHAR C, R, A$ [, F [, B]]`** (#196, decided on 2026-12-03) writes
  `A$` to the screen's words at column `C` of row `R`, for a game's
  score and the blocks of its court, with no cursor to hide and no
  scroll to avoid. The name is BASIC 65's, whose `CHAR` draws on a
  bitmap. `F` and `B` are the 16 colors only, as R, G, B for each of
  two optional colors would read badly; `FOREGROUND R, G, B` and no
  `F` give any other. It clips: only the characters in columns 0 to 79
  of a row 0 to 31 are written, so a text may slide in from a side. It
  takes its string from the strings' stack, so `CHR$(0)` is written
  too, and every code as its glyph. `SCRCHR(C, R)` gives a cell's
  code and `SCRCOL(C, R)` its colors, bits 31..8 of its word, the
  background's 12 bits times 4096 plus the foreground's, as the word
  keeps no palette number; both are an `Illegal quantity` off the
  screen. They are tokens of the functions of two arguments, `FN_TWO`
  with no FPU command. Three new keywords, in 150 words with their
  help (measured 2026-12-03).
- **`SCROLL C1, R1, C2, R2`** (#226, written on 2026-12-14) moves a
  rectangle of the screen's words up by a row, so the colors go with the
  characters, and blanks its last row in the colors of `FOREGROUND` and
  `BACKGROUND`. One row up is all that the programs needed, so it has no
  count and no direction. A corner off the screen, or the second before
  the first, is an `Illegal quantity`: `CHAR` clips so that a text may
  slide in from a side, but such a rectangle is a mistake. In the
  graphics modes it moves the words of the picture, as `CHAR` writes
  them, and it leaves `scr_links` alone.
- **`WINDOW C1, R1, C2, R2`** (#227, decided on 2026-12-16) keeps
  `PRINT` inside a rectangle of the screen, the name BASIC 7's and BASIC
  65's. Since #226 the games' `PROCSAY` is six lines of `SCROLL` and
  `CHAR`, so the window had to be small to be worth its words, and it
  is in BASIC alone: the monitor's `mon_putc`, `scr_cls`, and
  `scr_moveto` stay as they are, with no new entry and no new version
  of the table. BASIC's `putc` sends a character in a window to the
  line alone through `mon_putc`, with `mon_out`, and puts it on the
  screen itself, at the window's own cursor, `V_WCUR`, and moves the
  screen's cursor there with `scr_moveto`. `PRINT`'s commas, `TAB`,
  `SPC`, and its CR LF go through `putc`, so they are the window's too.
  The window scrolls with `SCROLL`'s routine, so its rows go into no
  history and `scr_links` stays, and `CLS` scrolls it a row at a time.
  A line breaks in the middle of a word, as on the screen, as
  `RINSTR` breaks a text at a blank. It is for `PRINT` alone: `INPUT`'s
  prompt goes through the monitor's `_io_puts` and `puts_b`, and the
  editor has the whole screen, so the window ends at `READY.`, and at
  a run's end or stop, in `gr_stop`, so `CONT` goes on without it, and
  at `RUN`, `CLR`, and `NEW`, in `clr_vars`, and at `GRAPHIC`. `CURSOR`
  and `RCURSOR` keep the screen's columns and rows, and do not move the
  window's cursor, so a game asks below its board and goes on printing
  in its window. It is the first stage of the virtual screens of #163,
  with one window and no text kept behind it. The 2 words of `V_WIN`
  and `V_WCUR` come from the buffers of the data files, 111 bytes each
  where they were 112, as BASIC's RAM had no word free. `PROFILE`'s
  `V_PTAB` took a word more from them, which are 110 bytes since
  #229.
- **`GRAPHIC N [, CLR]`, `DOT X, Y, C`, `RDOT(X, Y)`, and `PALETTE I,
  R, G, B`** (#204, decided on 2026-12-11) show the chunky mode and the
  bitmap mode, and set and read their pixels, so that a program needs
  no `POKE` or `PEEK` for a picture. The names are BASIC 65's but
  `RDOT`, which follows `RCURSOR` and `RPLAY`. `GRAPHIC` writes bits
  7..0 of the mode word, keeps bit 8, the sprites, and reads the word
  back: a board without the mode is the new error 120, `No graphics`,
  which a `TRAP` takes, as `No sprites` is 119. `CLR` clears the
  picture's 20480 words, and in the bitmap mode sets colors 0 to 15 of
  the palette to the 16 of `FOREGROUND N`. `DOT`'s color is one number,
  `0xRGB` in the chunky mode and 0 to 255 in the bitmap mode, which
  keeps the parse of a pixel short; `DOT X, Y, R, G, B` can come
  later. `DOT` clips, as `CHAR` does, so that `LINE` and `CIRCLE` can
  use its routine later, and `RDOT` off the picture is an `Illegal
  quantity`, as `SCRCHR` is. Both address the pixel from `0xFFFF0000`,
  as BASIC keeps the display offset off. A picture's first 2560 words
  are the text's, so the end of a run, an error, the break key,
  `STOP`, `END`, and the debugger's stops show the text and clear it
  before the message, and `CONT` and `STEP` show the mode again, from
  `V_GMODE`; `READY.` shows the text too, after a line typed. The
  monitor's history starts after the picture's words, 153 rows on the
  MEGA65 instead of 377, so that a picture never writes over it, for
  BASIC and for every program. Four new keywords, in 331 words with
  their help, where about 300 were guessed (measured 2026-12-12).
  `GRAPHIC 3`, the high-resolution mode (#255, 2026-12-30), follows
  them: `DOT`'s color is 0 to 15, `CLR` clears its 40960 words and sets
  the same 16 colors, and the picture takes the history's words, which
  the monitor then drops ([SYSTEM.md](SYSTEM.md#the-high-resolution-mode)).
- **`SPRCHAR B, C, R, A$ [, I]`, `IP$`, and `MAC$`** (#265, written on
  2026-12-29) took the last `PEEK` and `POKE` out of `weather.bas`.
  `SPRCHAR` writes text into a bitmap of the sprites, which nothing of
  BASIC could: no function reads the font, and `SPRDEF` writes whole
  rows of hex digits. A pixel of a sprite is two of the screen's each
  way, so a character at the screen's size is 8 by 16 pixels, every
  other row and every other pixel of its glyph, rows 1, 3, and so on
  and bits 14, 12, and so on, as the ticker of `weather.bas` took them
  before. Its place is a column, 0 to 3, and a row, 0 or 1, and not a
  pixel: a word of a bitmap is 8 pixels, a character's width, so a
  column is a word, and the routine needs no shifts over two words. A
  column or a row past the bitmap is an `Illegal quantity`, and the
  characters past column 3 are dropped, as `CHAR` drops those past the
  screen's edge. A clear pixel is written as 0, so a blank erases, and
  the color is 1 to 15, as in `SPRCOLOR`. It writes 4 bits a pixel
  alone, so a sprite of 255 colors (#233) shows no text of it. The
  glyphs are those of the font shown, the font RAM while the font base
  selects it, so a program's own glyphs go into a sprite too. `IP$` is
  the station's address as `UDPIP$` gives one, `0.0.0.0` for none, on
  the same routine, and `MAC$` the MAC address as `MAC` shows it, on
  that statement's digits, which now go through a routine in R9. A
  function that reads a row of a glyph was not taken: a program would
  then build `SPRDEF`'s strings of 32 digits from it, which is longer
  than the `POKE`s were. Three new keywords, in 117 words with their
  help, 71 of them `SPRCHAR`'s routine (measured 2026-12-29). The
  ticker's handler, which was compiled, now runs as lines, with a
  `MOVSPR` for each of its 22 sprites: some 14,000 instructions a frame
  in `niceemu` where it had 4,000.
- **`FONT ON`, `FONT OFF`, `FONT CLR`, and `CHARDEF C, R, N [, N ...]`**
  (#270, written on 2026-12-29) are a program's own characters without
  `POKE`. Five of the examples each copied the character ROM with a
  compiled loop, wrote glyphs, and wrote the font base. `FONT CLR` is
  that copy, and `FONT ON` does not make it: an empty font RAM is not
  cheap to tell from one with a program's glyphs. `CHARDEF` takes
  several rows, as glyphs in `DATA` are its main use. It pushes them and
  writes them after the statement's end, so an error in a later `N`, or
  a row past 31, writes nothing, as in `SPRDEF` and `SPRCHAR`. That
  costs a few words, as the stack has room for the 32 rows. `gr_stop`
  shows the character ROM at a run's end or stop, so that a message is
  readable whatever the font RAM holds, and keeps the font in bit 8 of
  `V_GMODE`, for `CONT` and `STEP`. A program that runs past its last
  line, or ends in `NEW` or `CHANGE`, does not come through `gr_stop`,
  so `main` and `CHANGE` show the ROM when a program was running. After
  a line typed, `main` leaves the font, so a `FONT ON` typed stays.
  `COMPILE` does not take `CHARDEF`: `tennis.bas` alone would use it,
  and it reads glyphs with `PEEK` too. Two new keywords, in 104 words
  with their help (measured 2026-12-29).
- **`TYPE "NAME" [, SLOT]`** (#272, written on 2026-12-30) shows a text
  file with no load, which would replace the program. It takes its name as
  `LOAD` does, and leaves the current folder. It is a pager only at
  `READY.`: a program that waited for a key would hang with nobody there.
  The pager goes forward alone, as the history has the rows before, and a
  way back would need the places of the pages in the file. A line that
  fills a row exactly ends with its CR LF on the UART alone, as the
  screen's cursor is in the next row already, and another would leave an
  empty row. One new keyword, in 178 words with its help, which leave 796
  free (measured 2026-12-30). `HELP` has the same pager. Its page is a
  row shorter, so that no row would leave the screen before the wait if a
  line took two rows, which `tools/basic_help.py` no longer lets one do.
  The lines of a `Syntax error` do not wait. That is 27 words more, which
  leave 769 free (measured 2026-12-30).
- **`LIST` in pages** (written on 2027-01-02): the pager of `TYPE`, with
  its rules. A line is not split between two pages, so `LIST` must know
  its rows before it shows it. It lists the line into `FIND_TXT` first, as
  `FIND` does, and counts the characters. `SAVE` and a program's `LIST`
  have no pages, and skip that. An empty line before a section counts
  with its line, so it is never the last row of a page.
- **`DIS "NAME" [, A [, N]]`** (#273, written on 2026-12-30)
  disassembles a `.bin` file with no load, as a file may start at 0,
  where the ROM is, or replace the program. The lines are read in the
  file's order, and only the next 4 words are kept, as many as the longest
  instruction has, so a file may have any size, and an address that goes
  back starts a new block as a gap does. An instruction that a block's end
  cuts is a `.DAT`, `cut off`, and never made whole with a word that is
  not the file's. It takes no slot, which would be a third number after
  the name. Its keyword reads its own items, and `TYPE` took its place
  among those with ops, with `SAVE`'s, so a string for `TYPE`'s slot is a
  `Syntax error`. No new keyword, in 254 words with its help, which leave
  515 free (measured 2026-12-30).
- **`DIR`'s order** (written on 2026-12-30): the folders and then the
  files, each by name, in either case, where it was the order of the
  folder, in which a name is hard to find. The names are sorted in
  BASIC's own buffers, as the program's RAM may hold a program. They
  have room for about 40 names, so a larger folder is read once for each
  40 or so, and the time grows with the square of the number of names.
  A read that fails ends its pass, and the error comes after the last.
  `DIR$` keeps the folder's order, and `nicemon.py sd ls` sorts as `DIR`
  does, as `make hwtest` compares the two. BASIC's image grew by 111
  words.

### Sound

The sound of nice_cpu's DEVICES.md §12, which the boards have since
#176, gets statements in #178, in `basic/basic_snd.nasm`, with the
names of BASIC 65 where it has them. The issue has the whole design,
in five stages: `OPM`, `SOUND`, `VOL`, the tick, the errors, and the
resets; the instruments, `ENVELOPE`, and `INSTRUMENT`; `PLAY`,
`TEMPO`, and `RPLAY`; `SAMPLE` from memory and `RSAMPLE`; and
`SAMPLE` of a WAV file. All five stages are written. #195 adds what a
game needs of them: `L` in `PLAY`, `RPLAY`'s count, and the effects 16
to 19.

- **The tick, not waits** (decided on 2026-12-01). `SOUND`, `PLAY`,
  and `SAMPLE` return at once, and the sound goes on while the
  program runs, as a game needs. There are no interrupts and no
  timers, so BASIC keeps the time itself: `run` checks a word before
  each statement, and when a note has an end, `snd_tick` compares the
  microsecond counter with the earliest end, and gives the key off to
  each note whose time is up. `poll_tick` ticks too, so `SLEEP`,
  `LIST`, and the waits of the network, which call it, do, and `key` ticks between its polls
  while it waits for a key, in the line editor and `INPUT`. A long
  statement, such as `LOAD`, and a routine of `SYS` or `USR` hold the
  tick. The ends are in the low word of the counter, so a note lasts
  at most 2^31 microseconds, 2147 seconds.
- **The cost.** The check is two steps in each statement, which make
  the benchmarks 1.5 to 2 percent longer in `niceemu`: the sieve went
  from 13459456 steps to 13663242, and Rugg/Feldman 1 from 98073 to
  100036 (measured 2026-12-01).
- **`INSTRUMENT N, P()`** (decided on 2026-12-01) takes the whole
  array `P`, of one dimension and 46 elements or more, the 46 values
  of an instrument. It is the first statement that takes an array by
  its name, and it checks the array itself, so the rest of BASIC does
  not change. An instrument's values in `DATA` go into the array with
  `FOR I = 0 TO 45: READ P(I): NEXT`. 46 numbers in one statement
  would not fit a line's 160 words of tokens.
- **A voice** is 26 words, one for each of a channel's registers, which
  `snd_load` writes into the channel at its first note, so that a note
  after it is four writes of the FIFO's 64, and again when its next
  note has another voice, or `ENVELOPE` or `INSTRUMENT` changed its
  instrument. `SOUND` with no instrument plays the plain tone, a sine
  on C2 alone, as stage 1 did.
- **The instruments** are 16 voices. 0 to 9 are in the ROM, 260 words,
  named after the envelopes of BASIC 7 and BASIC 65: piano, accordion,
  calliope, drum, flute, guitar, harpsichord, organ, trumpet, and
  xylophone. Their values are a first guess, made for the YM2151's
  four operators, which BASIC 65's SID does not have, and are to be
  tuned by ear on a board. 10 to 15 are the program's, in BASIC's RAM.
  The cold start and `NEW` set them to the plain tone, and `RUN`
  keeps them, as BASIC 65 keeps its envelopes.
- **`ENVELOPE`** takes the fields of the chip as they are: `A` and `D`
  are AR and D1R, 0 to 31, and `S` and `R` are D1L and RR, 0 to 15. So
  a larger `S` is a lower level of the sustain, as D1L is an
  attenuation, where BASIC 65's `S` is a level. It changes the
  carriers of the connection, the one that `CON` gives when it is
  there. Only 10 to 15 can change, as 0 to 9 are in the ROM.
- **`INSTRUMENT`** checks every value against its field, and changes
  the instrument only when all are right. A value is taken toward zero,
  as `POKE` takes it, and an array with `%` is read as it is.
- **The pitch.** `SOUND`'s frequency becomes KC and KF with the FPU:
  768 · log2(F / 440), rounded, in 64ths of a semitone from A4, so the
  notes are within a 128th of a semitone, from C#0, 17.32 Hz, to C8
  and 63/64, some 4430 Hz.
- **The volume.** `VOL` adds (15 − N) · 4 to the TL of the carriers of
  each channel's voice, 3 dB a step, and 0 is silence. A mixer of
  `0xFFFFFF0D`–`0F` would replace it.
- **`PLAY`** turns its strings into events at once, and puts them in
  a queue of 128 words for each voice, so the strings may go, and the
  sweep of the heap does not move what plays. An event is a word: the
  kind in bits 18..16, a note, a rest, an instrument, a volume, or an
  `M`, the value in bits 15..8, and the length in bits 7..0, in 32nds
  of a whole note, so a dotted whole note is 48. An instrument and a
  volume take no time, so the tick takes them with the note after
  them. A voice whose queue is full waits in `poll_tick`, with the tick
  and the break key. Voice `V` plays on channel `V` − 1, and a `SOUND` on
  that channel ends the voice's music.
- **The time of `PLAY`.** Each note ends at the end of the one before
  it, not at the tick that saw that end, so a voice keeps its tempo
  over a long statement. One that lags more than 20 ms starts its next
  note from now instead, so that it does not hurry to catch up. `TEMPO
  N` sets the 32nd of a whole note to 600625 / `N` microseconds, from
  BASIC 7's 19.22 / `N` seconds for a whole note. An `M` waits until
  every voice with music is at an `M`, and they all go on from now.
- **BASIC 7's letters.** `#`, `$`, and `.` come before the note that
  they change, and hold only for it, while `O`, the lengths, `T`, and
  `U` hold for the notes after them. `X`, BASIC 7's filter, is taken
  and does nothing. The YM2151's notes are C#0 to C8, so `O0 C` is an
  `Illegal quantity`. A voice starts with instrument 0, as `T0` is
  BASIC 7's piano, and `U15`. `U` adds to the TL of the carriers, as
  `VOL` does, so the two add. A `SOUND` sets its channel back to `U15`,
  so that it does not depend on the music before it.
- **`SAMPLE`** resets the player, fills its FIFO, sets the rate, and
  clears the underrun flag, in the order of DEVICES.md §12.7. Then
  bit 8 of `V_SON`, `SND_FEED`, is set while words are left, so that
  the check of `run`, which tests `V_SON`, needs no second word, and
  `snd_tick` feeds the FIFO first, whatever the time, as far as it has
  room for a word's samples. So the feed costs nothing while no sample
  plays. `RSAMPLE` is the FIFO's count and the samples of the words
  left. `N` is below 2^29, so that its samples fit a word.
- **The formats** are those of the issue. The 8-bit one is unsigned,
  as a WAV file's is, and becomes `(b XOR 0x80) << 8` on both sides.
  Without the player, as on the Nexys4DDR, `SAMPLE` gives the new
  error 116, `No sample player`, which niceemu cannot show, as its
  `--no-sound` takes both away; `make hwtest` checks it there.
- **A WAV file plays as it is read** (chosen on 2026-12-01, for the
  open point of the issue). The statement opens it, reads its chunks
  up to `data`, and checks `fmt`: PCM, 1 or 2 channels, 8 or 16 bits,
  and 1000 to 48000 Hz, else the new error 117, `Bad WAV file`. Then
  the tick reads it with `fs_read`, 512 bytes at a time into a buffer
  at `0xFFFFE500`, whenever the FIFO has room for all of them, so a
  file may be longer than the RAM. It closes the file at the end of
  its data, at the end of the file, or at a failure, such as a mount of
  another card, and the FIFO plays out. 16-bit stereo at 44100 Hz is
  176400 bytes a second, and at 48000 Hz 192000. On the R6 both play
  with no underrun while a program runs a tight loop, sleeps, or
  computes `SIN` and `COS`, but the feed takes about half of the
  processor: a loop that ran 109754 times a second ran 52533 times at
  44100 Hz, and 49468 times at 48000 Hz (measured 2026-12-01). So the
  file need not go into RAM first.
- **The file's handle.** A WAV file keeps one of the monitor's two
  handles while it plays. The tick runs between statements and in
  `poll_tick`, and no statement of the files calls it, so a read of the
  WAV file never falls inside another file's work. `SAMPLE` alone, a
  new `SAMPLE`, and the resets close it, through `smp_close`, which
  `snd_forget` calls too.
- **The resets.** CTRL-C, an error that no `TRAP` takes, `RUN`, and
  `NEW` reset the synthesizer and the sample player with the two
  writes of DEVICES.md §12.1. `SYS` and the warm start reset them in
  the monitor, through `mon_restore` and `mon_exit`. `END` and `STOP`
  leave the notes to their ends. A board with no sound gives the error
  115, `No sound`.
- **The memory.** Stage 1's state is 12 words of the 15 free at
  `0xFFFFE911`–`0xFFFFE91F`, after NTP's server. The instruments of
  stage 2 and the queues of `PLAY` need more than BASIC's 2K words had
  free, so stage 2 grew BASIC's RAM to 4K words (decided on
  2026-12-01), which the header of its image allows without a new
  bitstream ([BASIC's size of RAM](#stage-3-the-size-of-basics-ram)).
  The voice of each channel and the voices of the instruments 10 to
  15 take the first 190 words of the new 2K, from `0xFFFFE000`,
  `PLAY`'s state the 48 words from `0xFFFFE0C0`, `SAMPLE`'s the 6
  from `0xFFFFE0F0`, `PLAY`'s 8 queues
  the 1024 words from `0xFFFFE100` to `0xFFFFE4FF`, and the buffer of
  a WAV file the 512 words from `0xFFFFE500` to `0xFFFFE6FF`.
- **The tests** run with `niceemu --step-time --wav`, whose samples are
  the same in every run, and compare an envelope of them, the peak and
  the frequency of each 50 ms, rather than the samples themselves, so
  that a change of a few steps in BASIC changes only a few lines. An input
  that `niceemu -i` pastes whole is read ahead by the polls of
  `SLEEP` into the ring of 31 keys typed ahead, so the test keeps
  its timed parts in a program and little input after its `RUN`.
- **Loops, counts, and effects** (#195, decided on 2026-12-03). `L`
  is an event in the voice's queue with the index where the voice's
  music of that `PLAY` starts; when it is the queue's last event the
  tick goes back there, and music queued after it ends the loop at the
  end of its pass, with no gap. An `L` with no note or rest before it
  is an `Illegal quantity`, so a loop always takes time. So is an `L`
  with more than 126 events before it (the review of 2026-12-04): the
  queue's 128 words hold 127 events, the `L` among them, and a longer
  loop has lost its start, so the voice would play its end alone, or
  stop. `play_push` makes the index of the start -1 when the events
  since it fill the ring, and `L` checks that it comes one before
  that. `RPLAY(V)` counts the notes and rests in the queue and the one
  that sounds, and is at least 1 while the voice has music, so
  `IF RPLAY(1)` works as before. The effects 16 to 19, a blip, a click, noise, and a
  laser, are voices in the ROM that fade to silence with the key on.
  A voice's first word has a noise flag, which `snd_load` writes to
  the chip's register `0x0F` when it loads channel 7, the one channel
  with noise; any other voice there turns the noise off. The laser is
  a pair whose modulation decays fast, so its pitch seems to fall, with
  no LFO, which all channels share.

### HTTP

Proposed on 2026-11-23 in #170, and written in V2.6 the same day, in
`basic/basic_net.nasm`, as below, in 972 words, where the review
guessed 600 to 700 (measured 2026-11-23). A review of the same
day, against the monitor's code and wttr.in's answers, moved the
control block, changed `URL$`'s blank and the body's line end, and
settled the three questions below, and nice_cpu#204 then decided the
codes of the glyphs, which the decode follows. It is the first of stage
11's "statements for the network", cut to what a program that reads
a web service needs. `examples_basic/weather.bas`, the weather display of
#128 in BASIC, showed the need. It was 375 lines, of which about 180
were no weather: they built the request, called a routine of machine
code, `wfetch.nasm`, with `SYS`, set the font and the cursor again
after it, and parsed the answer with `PEEK`, the status line, the
headers, `Content-Length`, and UTF-8, a byte at a time. Every
program that reads a web service would have had them again.

Since V4.0.2 the request and the parse of the answer are the monitor's
HTTP client, which follows redirects (#247, [HTTP.md](HTTP.md)). This is
the design of V2.6, where they were BASIC's own.

- **`HTTP$(HOST$, PATH$)`** is a function. It fetches
  `http://HOST$PATH$` with `GET` and HTTP/1.0, and gives the body as a
  string. `HOST$` is a name or an IP address, with `:PORT` or not, 80
  when not given. `LOAD`'s server is an IP address alone, so the name
  and its port are a parse of `HTTP$`'s own, and `dns_lookup` takes
  the name, or four numbers with dots as they are. `PATH$` goes as it
  is, so that its `?`, `&`, and `%` stay; it must start with `/`, or
  it is an `Illegal quantity`. The request has `Host`, which is
  `HOST$` as it is, with its port when it has one, `User-Agent`, and
  `Connection: close`, and the body ends where the server closes, or
  at `Content-Length`. A `Content-Length` with no digits counts as
  none.
- **HTTPS since #235.** `HTTP$` was plain HTTP alone at first. Many
  services answer plain HTTP with a 301 to `https://`, which `DS$` then
  shows. With `https://` before the host, or port 443, the connection
  has TLS on the MEGA65 ([TLS.md](TLS.md)), and `TCP OPEN`'s `TLS`
  gives a channel the same, for a page longer than a string.
- **A function, not a statement**, as the answer is a value, and
  `B$ = HTTP$(...)` reads as `TIME$` does. `GET` is a keyword
  already, so the name is the protocol's.
- **The body is decoded from UTF-8** to the codes of the screen, ISO
  8859-1, with `?` for what is not there, as `weather_parse.c`'s
  `utf8_to_screen` does. The arrows U+2190 to U+2199 and the blocks
  U+2580 to U+258F become the low byte of their code point, `0x90` to
  `0x99` and `0x80` to `0x8F`, the codes of their glyphs in the
  character ROM of
  [nice_cpu#204](https://github.com/MJoergen/nice_cpu/issues/204)
  (below). A code point of U+0080 to U+009F stays a `?`, as its code
  would show one of those glyphs. A string holds a character a word,
  so a decode to code points above 255 would fit, but `PRINT` shows
  the low byte, and `CHR$` and `ASC` stop at 255.
- **The decode does not ask the ROM.** A BASIC from a card runs on a
  core of before nice_cpu#204 too, where those codes are blank.
  `HTTP$` gives the codes all the same, and a program that needs the
  glyphs reads the word at `0xFFFE3000`, row 0 of the code `0x80`,
  which is `0xFFFF` in a ROM that has them, and 0 in one that has
  not: `IF PEEK(0xFFFE3000) = 0 THEN PROCFONT`. A BASIC with `HTTP$`
  fixes the codes for good. nice_cpu#204 decided them on 2026-11-23,
  and nice_cpu's `V2.6` has them.
- **At most 255 characters**, a string's limit. A longer body is an
  error, `String too long`, as `+` past 255 is. `HTTP$` keeps 257
  characters, as a body of 255 may end with a CR LF, which is dropped,
  and drops the connection at the 258th (question 2). A body of 256 or
  257 is the error when it ends. A web service for a small board
  answers in a line, as wttr.in's `?format=` does.
- **A line end at the body's end is dropped**, LF or CR LF, and not
  counted. wttr.in's `?format=3` ends with one (measured 2026-11-23),
  and a program would find the code 10 in its last field. Those inside
  the body stay.
- **A failure is an error**, with `DS` and `DS$`, as `LOAD` from a
  TFTP server has them (#158): the monitor's 40 to 57, and BASIC's
  own from 67 on, an answer that is not HTTP, one cut short, and a
  status other than 200. For the status, `DS$` is `HTTP status 301`
  and the Location, or the status and the body's first line, as the
  weather display shows them. wttr.in answers a place that it does not
  know with 500 and a line of text (measured 2026-11-23). A status of
  404 is `ER` 4, `File not found`, the others 113, `Network error`,
  and no IP address or DNS server `ER` 5, as for TFTP.
- **No DHCP of its own.** `HTTP$` needs an IP address and a DNS
  server, from `DHCP`, as `NTP` and `LOAD` from a server do. A
  program does `IF PEEK(0xFFFFFFB0) = 0 THEN DHCP` first, and since
  #265 `IF IP$ = "0.0.0.0" THEN DHCP`.
- **It waits**, up to 20 seconds for the answer, and polls the console
  as `SLEEP` does, so CTRL-C breaks it. Before that, the monitor's
  `dns_lookup`, up to about 9 seconds, and the ARP of `tcp_open`, up
  to 3, poll the network alone, so CTRL-C breaks it after them. The
  worst case is about 32 seconds. The program stops meanwhile, as it
  does in `LOAD` from a server.
- **`URL$(S$)`** percent-encodes `S$` for a path: a letter, a digit,
  and `-._~` stay, a character from `0x80` becomes its two bytes of
  UTF-8 as `%XX%XX`, and anything else `%XX`, so a blank is `%20`.
  The proposal had `+` for a blank, which is a blank only in the query
  of a form, and a plus in a path. wttr.in takes both, `New%20York`
  and `New+York` (measured 2026-11-23). `URL$` cannot be part of
  `HTTP$`, as the path's own `%` must stay.
- **On the monitor's entries** 25 to 30, `dns_lookup` and the five of
  TCP, in `basic_net.nasm`, beside TFTP. They are in the table since
  1.5, so `HTTP$` needs nothing new of the monitor, and can come in a
  release of BASIC alone. The proposal guessed 450 words, and the
  review's count by its parts is 600 to 700, of the 4622 that BASIC's
  image has free
  ([monitor/INTERNALS.md](../monitor/INTERNALS.md#the-roms-words)).
- **Nothing is packed.** `tcp_send` and `tcp_recv` copy with `@R4++`,
  in `tcp_put` and `tcp_get` of `monitor_tcp.nasm`, so a plain address
  is a buffer of a byte a word, as a string's characters are. The
  request goes from the strings and the ROM's texts as they are, and
  the answer comes to a buffer of words. `NTP "NAME"` gives
  `dns_lookup` its name so already.
  [monitor/README.md](../monitor/README.md#tcp-and-dns) promises
  addresses of the byte window alone, and a BASIC from a card runs on
  the monitors that are released. So the entries' text gets the plain
  address, with a test, when `HTTP$` is written.
- **The control block** of the connection is a string's block of the
  heap, for the call alone (question 3). It is 32 words and its two
  rings, packed, of 64 bytes or more each: 64 words at least, and 224
  with `wfetch.nasm`'s rings of 512 and 256 bytes, within a string's
  255. Two rules keep it safe. `HTTP$` makes no other block while the
  ROM has it, as a sweep of the heap would move it, so the string of
  the body is made before it. And every way out, the good end, an
  error, the timeout, and CTRL-C, ends with `tcp_close` with 1, which
  frees the handle at once: a close with 0 leaves the block the ROM's
  until the peer has answered.

The weather's fetch became

```
TRAP 900
B$ = HTTP$(SERVER$, "/" + URL$(PLACE$) + "?format=%l|%C|%t|%w|%h&m&M")
```

and `INSTR` on its `|`s, with `DS$` in the handler at line 900.
`wfetch.nasm`, the request, the parse, and the table of the errors
went, and the program dropped to 255 lines, with its screen by `POKE`
and its font code for an older core kept, behind the probe of
`0xFFFE3000` (measured 2026-11-23). The font code went when the
board's font had the glyphs (#171), which left 217 lines. With
`CURSOR` and `PRINT` in place of its `POKE`s, it would be about 120.

The glyphs are a change of nice_cpu first,
[nice_cpu#204](https://github.com/MJoergen/nice_cpu/issues/204), as
the emulator's character ROM is there. As decided there on
2026-11-23, a glyph's code is the low byte of its code point: the 16
blocks U+2580 to U+258F at `0x80` to `0x8F`, and the 10 arrows U+2190
to U+2199 at `0x90` to `0x99`, which were blank in Spleen. The proposal
had 11 glyphs at `0x80` to `0x8A`, the codes that `weather_parse.h`
used. So the weather display's codes changed, in `weather_parse.h`,
`weather.c`, `weather.bas`, and `weathertest.py`: the lower half
block from `0x81` to `0x84`, the whole block from `0x82` to `0x88`,
and the arrows from `0x83`–`0x8A` to `0x90`–`0x93` and `0x96`–`0x99`.
The programs drew their own glyphs then, so that change needed no
tag of nice_cpu. It came with `HTTP$`, whose decode gives the new
codes. The board's font followed with the bump to nice_cpu's `V2.6`,
in new bitstreams, as the font is in the FPGA (#171), and the
programs' own glyphs went.

Its questions, which the review of 2026-11-23 settled:

1. ~~**The `User-Agent`.**~~ Settled on 2026-11-23: a name of BASIC's
   own, `NiceMon-BASIC/` and its version, and no third argument. The
   proposal feared that such a name gets HTML from wttr.in, as a
   browser does, where `curl/8`, which the weather display sends, gets
   text. It does not: `curl/8`, `Example-BASIC/2.5`,
   `ExampleClient/1.0`, and a request with no `User-Agent` all got
   `text/plain` with HTTP/1.0, and only a browser's name HTML
   (measured 2026-11-23). A third argument of headers waits for a
   program that needs one.
2. ~~**A body over 255 characters.**~~ Settled on 2026-11-23: an
   error, `String too long`, `ER` 23, and no cut, so that a program
   does not take half an answer for a whole one.
3. ~~**The control block**~~ of the connection. Settled on 2026-11-23:
   on the heap, as a string's block, while `HTTP$` runs. The proposal
   had BASIC's own RAM as the other place, which the monitor refuses:
   `tcp_cbok` of `monitor_tcp.nasm` gives `MON_E_TSIZE` for a block
   below `0x40000` or past the first 64M words, as the ROM reaches the
   rings through the byte window, which ends there, and BASIC's own
   RAM is at `0xFFFFE000`. The rings are 64 bytes or more each, where
   the proposal had words. A heap too full for the block is an `Out of
   memory`, which the program's next string would be too.

### UDP

Proposed in [#194](https://github.com/MJoergen/NiceMonMEGA65/issues/194)
for a game of two boards, such as a later nice_tennis, which sends a
few bytes each frame and takes the other board's without waiting, and
written in V3.2 as proposed, in `basic/basic_net.nasm`, in 251 words
with the keywords', the help's, and the messages' text (measured
2026-12-04). `basic/README.md`, "UDP", has the language. The monitor
had the entries, 16 to 19, `udp_open`, `udp_send`, `udp_recv`, and
`udp_close`, since #111.

- **`OPEN`, `SEND`, and `CLOSE` are keywords**, as `OFF` is after
  `CURSOR`, of the kind `K_SEP`, which only `UDP` takes. The tokenizer
  makes a name a keyword only as a whole name, so `DOPEN` and
  `DCLOSE` stay, but a variable named `OPEN`, `SEND`, or `CLOSE` is a
  keyword now (#160). `UDP$` and `UDPIP$` are functions of strings,
  `K_SFN`, and `UDPPORT` a number, as `DS` is, `K_FN` `0x200003`.
- **The address** of `UDP SEND` goes through `dns_lookup`, which
  takes an IP address with no query, so a name works too.
- **One endpoint.** The monitor has one, which `NTP` and TFTP open on a
  port of their own. They close it with `udp_end`, which opens it
  again on the program's port, `V_UDP`, so a program that sets the
  clock or loads a file between its datagrams keeps its port.
- **The closes** are those of the data files, in `prog_drop`, which
  `drop_run`, `END`, the end of a program, and the break key call,
  but for a mount. `SYS`'s program returns through `mon_exit`, whose
  `net_close` closes the endpoint, so `bas_warm` forgets the port.
- **`UDP$`** takes up to 255 bytes, a string's most, into `V_TBUF`,
  TFTP's packet, and copies them to the heap; no datagram takes no
  block, so a loop that polls makes no garbage. The source goes to
  `V_USRC` only with a datagram, so `UDPIP$` and `UDPPORT` keep the
  last one's.
- **The RAM**: `V_UDP`, `V_USRC`, and `V_UDST`, 4 words at
  `0xFFFFE895`–`E898`, after the words of `LISTO`.

### TCP

Proposed in [#207](https://github.com/MJoergen/NiceMonMEGA65/issues/207)
for a program that talks to a PC or serves one, such as a chat or a
BBS (#208), decided on 2026-12-11 as the issue's "Decided" has it, and
written in V3.3.1 in `basic/basic_net.nasm`, in 487 words with the
keywords' and the help's text, and the hooks in the other files
(measured 2026-12-11). `basic/README.md`, "TCP", has the language. The
monitor had the entries, 26 to 31, since #111.

- **Channels 1 to 4**, as the monitor has 4 handles, each a word of
  `V_TCH`, the address of its block, or 0 while it is closed. The
  handle is in the block, so a channel keeps its number whichever
  handle the monitor gave it. `TCP LISTEN` and `TCP OPEN` look at all
  four with `tcp_state` first, and close those whose handle is free,
  as the monitor gives out the first free handle, and two channels
  must not hold one. The entry polls the network before it takes a
  handle, and that poll may free the handle of a channel that was
  closing, so after the entry they also close any other channel whose
  block has the handle that it gave (#243).
- **`LISTEN`** is a keyword of the kind `K_SEP`, as `OPEN`, `SEND`,
  and `CLOSE` are. `TCP$` and `TCPIP$` are functions of strings,
  `K_SFN`, and `TCPSTATE` one of numbers, `K_SNUM`. `TCP`, `LISTEN`,
  `TCP$`, `TCPSTATE`, and `TCPIP$` are keywords, so no variable has
  those names (#160). A comma after `TCP` lets the tokenizer make the
  variable `K` of `TCP SEND#N, A$, K`, as it does after `INPUT`.
- **The block** is one of the heap, the handle, the control block of
  32 words, and the two rings, packed: 289 words with the rings of 512
  bytes. The monitor takes a control block at `0x40000` or above only,
  so BASIC's own RAM is no place for it. The block's back word is
  `TAG_PIN` plus the channel's number less 1, and the sweep leaves it
  in its place while the channel's word has its address, as the ROM
  writes the rings while the program runs. A close need only clear the
  word: the next sweep takes the block. Before it makes a block, `TCP
  LISTEN` and `TCP OPEN` sweep. The sweep leaves the room above a
  pinned block a hole, as new blocks go at the heap's bottom. So the
  new block goes into the first hole from the top that it fits, and
  only else at the bottom (decided on 2026-12-16, #237). Two channels
  that take turns then use the same room, where each connection took
  a block for good.
- **The sweep moves live blocks past a pinned block** (#239), into
  the top of the hole above it, when they fit exactly or leave 2
  words or more. Else a block below a channel's, or below a compiled
  function's code, would trap the room of the strings that were live
  above it when it was placed, as long as it stays: a channel that
  only listens may stay for good. Now that room is lost only until the
  next sweep. A pinned block low in the heap still caps the arrays, as
  the heap's bottom cannot move past it, so a `DIM`, a new variable,
  or a longer program can be `Out of memory` while a channel is open.
  So a program should `DIM` its arrays before it listens.
- **The hole that the sweep fills is the longest so far** (decided on
  2026-12-28, #257), and not the last that it made. A short hole above
  a lower pinned block, which no string below fit, kept the strings out
  of a long hole above the next pinned block up, sweep after sweep. A
  BBS with a log of 100 lines lost the size of its log that way, about
  5400 words, until two connections overlapped. And `TCP LISTEN` and
  `TCP OPEN` sweep without the fill before they look for a hole. With
  it, the strings below took a part of the room that a closed channel
  left, so the new block fit it no more, and went to the bottom, below
  them, which cost up to the block's size. When no hole fits, a second
  sweep, with the fill, and a second look come next, as a string that
  went up into one hole left its room to the hole below it. Only then
  does the block go to the bottom, as high as it can, so where the
  first look finds no hole, the block goes where it went before. `FRE`
  still does not count the holes, and got no argument for them: what
  stays is the room above a pinned block that no string below fits,
  such as a closed channel's between two that wait, about a block for
  each channel at most.
- **`TCP SEND`** waits, without `K`, with `poll_tick`, as `PLAY`
  does, so the tick of the sound and the break key go on. It counts 10
  seconds from the last byte that the ring took, and then resets the
  connection, so a peer that takes nothing does not hang the program.
  A handle that listens takes the bytes into its ring, for the peer
  that comes, so `TCP SEND` does not wait for it.
- **The polls**: the ROM moves a connection only in an entry of the
  network, so `poll_key`, between statements, and `key_con`, the wait
  for a key, call `net_poll` while a channel is open. A program with
  one channel that listens takes 0.7% more steps: 4,711,450 against
  4,678,077 for 20000 rounds of `A = A + 1` (measured 2026-12-11).
- **`TCPIP$`** reads the control block's word 5, the peer's address,
  which `monitor/README.md` and `mon.h` make public with words 3 and
  4, the ports, as `MON_TCP_CB_LPORT`, `MON_TCP_CB_RPORT`, and
  `MON_TCP_CB_RIP`.
- **The closes** are UDP's, in `prog_drop`, with a reset, as a
  program that ends has no one to send its last bytes. Since #271,
  `END`, the end of a program, and the end of a typed line first go on
  with the closes of SSH that `TCP CLOSE` began
  ([SSH.md](SSH.md#the-close-in-basic)). `bas_warm` and
  `bas_start` forget the channels, as `mon_exit` and `mon_reset` free
  the handles.
- **The RAM**: `V_TCH`, 4 words at `0xFFFFE914`–`E917`, where
  `V_SLOAD` was, which moved to `0xFFFFE0C7`.

### Data files

Proposed in #180, and its first version written in V3.1, as its
review of 2026-12-01 cut it, in `basic/basic_file.nasm`, in 714 words,
of which 520 are the file's and the rest the keywords', the help's,
and the messages' text, and the hooks in the other files (measured
2026-12-01). `basic/README.md`, "Data files", has the language. A
program reads and writes files of the card with BASIC 65's names, on
the monitor's file entries alone:

- **`DOPEN#N, "NAME" [, W]`**, `DCLOSE#N`, and `DCLOSE`, on channels
  1 and 2, as the monitor has 2 handles, with no `SLOT`.
- **`PRINT#N`** with `;` between its items. A file has no columns, so
  `,`, `TAB`, and `SPC` are a `Syntax error`.
- **`LINE INPUT#N, A$`**, to a CR, a LF, or a CR LF, and
  **`BGET(N [, K])`**, 1 to 4 bytes, the first the lowest, and
  **`EOF(N)`**.
- **`DIR$("PATH")`**, then `DIR$` for the next name, with no pattern,
  and **`LOF(0)`**, the size of the entry that `DIR$` gave last.

Left out of the first version: `INPUT#`, `GET#`, `BPUT#`, a pattern
of `DIR$`, `SLOT`, `LOF(N)`, `SEEK`, `APPEND`, and the block form.
`SEEK#N, P` and `LOF(N)` followed the same day, in 80 words more
(measured 2026-12-01), on `fs_seek` and `fs_size` of #184. `SEEK#`
takes a channel open to read, as `fs_seek` does, and empties its
buffer. `LOF(N)` of a channel open to write counts the bytes that
`fs_write` wrote and those in the buffer, as `fs_size` takes no such
channel.

The rest followed in V3.2 (#186), in 357 words of BASIC and 51 of the
monitor (measured 2026-12-04), with every item the issue named:

- **`INPUT#N`** is `INPUT`'s routine, with its line from the channel,
  read as `LINE INPUT#` reads one, and no prompt: `V_INCH`, at
  `0xFFFFE899`, holds the channel. An item that is no number where one
  goes is `File data`, 24, as BASIC 65 has it, as no Redo from start
  mends it; too few items take the next line, so empty lines are
  passed over, and the items left are dropped without `Extra ignored`.
- **`GET#N, A$`** gives `""` at the end of the file, as `GET` gives
  it with no key, and as BASIC 65 does, so a loop of `GET#` needs no
  `EOF`. `BPUT#N, X [, K]` is `BGET`'s other half.
- **`PRINT#`** counts a column per channel, in the state's word 6, as
  on a screen of 80 columns, for `,`, `TAB`, and `SPC`.
- **`APPEND#N, "NAME" [, S]`** is mode 3 of `fs_open`, in table 1.10:
  the file opened to write at its end, made when it is not there. The
  monitor reads the sector of its last byte, which the bytes after it
  join, or none when that byte ends a sector, and writes the entry
  only at `fs_close`, so a reset keeps the old size. `fs_size` takes a
  file opened to write, so `LOF(N)` counts the bytes the file had too,
  and the channel no longer counts `fs_write`'s.
- **The slot** of `DOPEN#`, `APPEND#`, and `DIR$` is a number after
  the name, or after `W`, mounted with `slot_mount` as `DIR SLOT`
  mounts it, after the check of `File open`. The mount closes both
  channels, as every mount does.
- **`DIR$("PATH", "PAT")`** keeps the pattern, 13 characters at most,
  at `0xFFFFE7F2`–`E7FF`, and matches each name with `*` and `?`, in
  either case, before a folder's `/` is added.

Each channel buffers 110 words of bytes, a byte to a word, in BASIC's
RAM, so a statement calls `fs_read` or `fs_write` once per 110
bytes. It was 112 until `WINDOW`, #227, and `PROFILE`, #229, took the
words after them. `RUN`, `NEW`, `CLR`, `LOAD` of a program, CTRL-C, `END`, an
error that stops the program, and a mount close the channels and the
listing of `DIR$`, and drop the errors of these closes; `STOP` keeps
them. An error of a channel's handle closes the channel. `DOPEN` fails
through the failures of #158, with `DS` and `DS$`.

The review named the error of a read of a channel open to write, and
of a write of one open to read, `Wrong mode`. BASIC 65 has two
messages for them, `Not input file`, 6, and `Not output file`, 7, so
BASIC has those, and `File open`, 2, and `File not open`, 3, as BASIC
65 has them. A read past the end, which BASIC 65 has no number for, is
`Input past end`, 118.

### The debugger

Proposed in #200, in four stages, all written in V3.3, in
`basic/basic_dbg.nasm`. Stage 1, `TRACE`, `STEP`, and the line at a
stop, is 220 words, of which 152 are the file's and the rest the
keyword's and the help's text, and the hooks in the other files
(measured 2026-12-08), where the issue guessed 150. Stage 2,
`VARS`, is 158 words more, 137 of the file's and 21 of the keyword's
and the help's text, where the issue guessed 150 to 250. Stage 3,
`WHERE` and the frames kept after an error, is 129 words more, where
150 to 200 were guessed, and stage 4, `BREAK`, 168 more, where 100 to
150 were guessed. So the debugger is 675 words in all, where the issue
guessed 650 to 900.
`basic/README.md`, "Finding mistakes", has the language. The issue
decided:

- **In the ROM**, not in `nicemon.py mon` over the link, as the
  README has the users without a PC first.
- **Steps by statement, breakpoints by line**, with the breakpoints in
  a table of line numbers, and no token patched into a line.
- **Few keywords**: `TRACE`, `BREAK`, `VARS`, and `WHERE`, with `STEP`
  as it is, `FOR`'s. So stage 1 adds `TRACE` alone, and `STEP` is a
  statement where `run_other` finds its token at a statement's start.
- **The call stack stays after an error**, until the next `RUN`,
  `CLR`, or edit (stage 3), and no watches on variables.

Stage 1 settled these (decided on 2026-12-08):

- **Each stop that `CONT` goes on after shows the line**: `STOP`'s,
  the break key's, and `STEP`'s, and, from stage 4, a breakpoint's. The
  line is as `LIST` shows it, indented, and the statement that runs
  next, from `V_CONT` up to its colon or `ELSE`, has its colors
  reversed on the screen, `LIST`'s colors, or the user's with `LISTO`
  0 or 1. The console shows the plain line, so the tests read the
  mark with `PEEK` on the screen. `END` shows no line, and neither
  does a stop in a function over lines, after which `CONT` cannot go
  on.
- **`TRACE`'s `[N]` goes with the program's output**, to the screen
  and the console, as `PRINT` writes, with no blank and no new row.
  It comes as the line's first statement runs, also when `STEP` or
  `CONT` goes on there after a stop, and not when a `RETURN` or a
  `NEXT` comes back into the middle of a line.
- **`ON FRAME`'s handler runs between two steps, unseen**, and is not
  traced. So are the lines of a function over lines, which runs on the
  processor's stack, where a stop could not go on with `CONT`
  ([Frames](#frames)). A `PROC` and a `TRAP`'s handler are frames
  alone, and stop as any line.
- **`RUN` and `NEW` keep `TRACE`.** The cold start turns it off.

Stage 2 settled these (decided on 2026-12-08):

- **`VARS` lists what has a value**: the variables that hold one,
  and the arrays that `DIM` made. A name with no value, which stays in
  the table until `NEW`, an array with no `DIM`, and a function of
  `DEF FN` are left out, and so is a function's parameter outside the
  call, as it has its value back.
- **One a row, as `LET` writes them**: `A = 3.5`, `I% = 7`, and
  `N$ = "HELLO"`, a string in quotes, cut with `...` where its closing
  quote would pass column 78, and an array as `DIM` writes it,
  `B(10, 5)`, its sizes less 1. With `LISTO`'s bit 1, the names, the
  numbers, and the strings have `LIST`'s colors.
- **In the table's order**, that of the names' first use, with no sort.

`VARS` walks the table of names from `V_PEND` to `V_VEND`, and passes
over an entry whose high word is `0xFFFFFFFF` or that has `FUNC`. The
name is `LIST`'s `lt_var`, a number `PRINT`'s `put_num`, and the
sizes are the first two words of the array's data. It calls
`poll_tick` before each row, as `LIST` does, so CTRL-C stops it.

Stage 3 settled these (decided on 2026-12-08):

- **After an error that no `TRAP` takes, the frames stay as a
  `TRAP`'s handler would have them**: those that the failing statement
  had made go, unwound as `RETURN` unwinds them, and in a function
  over lines those of the statement that called the outermost
  function, as `STEP` and `TRACE` pass over such a function. The
  frames that stay are live, as after `STOP`, so a typed `RETURN` or
  `NEXT` goes on with them, while `CONT` stays `Can't continue`. An
  error typed in direct mode keeps them too. `RUN`, `CLR`, `NEW`, and
  an edit drop them, as before. So does the next typed line (decided
  on 2026-12-16, #236), unwound as `RETURN` unwinds them, so that each
  `LOCAL` has its value again, unless its first statement is `WHERE`
  or `VARS`, which show them, or `RETURN`, `NEXT`, `ENDPROC`, or
  `LOOP`, which go on with them. Else each error in a procedure that a
  typed line called left its frames, and a few dozen filled their room.
- **A frame of a typed line goes on there only while its tokens are
  still in `V_TOK`.** Such a frame, of a `GOSUB`, a `FOR`, a `PROC`, or
  a `DO`, has the address of a token in `V_TOK` and the line 0, and
  the next typed line is tokenized over it. `main_line` calls
  `typed_gone` (`basic_prog.nasm`) after the tokenizer, with the
  line's last word: each frame of a typed line whose token is at or
  before that word goes on at `T_NONE`, a line with no tokens, so its
  `RETURN`, `NEXT`, `ENDPROC`, or `LOOP` ends at `READY.`, and never
  runs the new line's tokens. A frame whose token is after that word
  stays, as the old tokens from there on are as they were, so
  `GOSUB 100: PRINT 1` still prints after a `STOP` in line 100 and
  `CONT`. A `DO` frame forgets the token after a typed `LOOP` that
  went, so `EXIT` finds the program's `LOOP` again. `err` calls it
  with the end of `V_TOK` for a line that the tokenizer did not end.
- **`WHERE` shows a row for each frame, the last first**: `GOSUB from
  30`, `ON FRAME from 30` for the handler, `PROC from 10`, and `FN
  from 50`, with the line of the call, and `FOR I in 20` and `DO in
  40`, with the line of the `FOR` and the `DO`. A frame made in direct
  mode has no line, and an L frame, of `LOCAL` or of a call's
  parameters, no row. With `LISTO`'s bit 1, the names and the line
  numbers have `LIST`'s colors.

`trap`'s unwind is the routine `tr_level` (`basic_trap.nasm`), which
`err` calls too when no `TRAP` took the error, and then `drop_state`,
the part of `drop_run` that keeps `V_FP`. `main` sets `V_SFP` to
`V_FP`, so that an error before any statement runs, of the tokenizer,
unwinds none, as the break key comes before `run` sets `V_SFP`.
`WHERE` walks the frames from `V_FP` up to `himem`, by the size in
each frame's first word, with a table of the kinds it shows: the
letter, the text, and the word of the frame with the line.

Stage 4 settled these (decided on 2026-12-08):

- **8 breakpoints**, by the line's number, in the 9 free words at
  `0xFFFFE837`–`E83F` with their count. A 9th is `Out of memory`, and
  one at a line that has one already is no change.
- **`BREAK N` of a line that is not there is `Undefined line`.** A line
  deleted later keeps its breakpoint, which then never stops, until
  `BREAK OFF`, `NEW`, or `RENUMBER`.
- **`RENUMBER` changes the breakpoints with their lines**, as it
  changes the numbers after `GOTO`. The breakpoint of a line that is
  not there goes, as another line may get its number, and would then
  stop.
- **`BREAK` alone lists the numbers on a row**, in the order they were
  set. `NEW` and `LOAD` of a program, through `new_prog`, clear them,
  and `RUN` keeps them.

A breakpoint turns the debugger on, as `TRACE` does, so `dbg_poll`
runs before each statement. At a line's first statement it compares
the line's number with the table, and stops there as `STOP` does,
with `Break in N` and the line shown. `CONT`, and `STEP` through it,
set `V_BSKIP` to the statement where they go on, so that its
breakpoint does not stop again at once, and `dbg_poll` clears it at
the next line's first statement, as `drop_state` does. `TRACE`'s `[N]`
comes after that check, so a line where a breakpoint stops shows its
`[N]` when `CONT` goes on. `RENUMBER`'s search of a line's new number
is the routine `rn_new`, which the numbers after the jumps and the
breakpoints share.

The hook costs a program without the debugger no step. `run` calls
`poll` every `POLL_EVERY` statements, 64, and `poll` tested `V_SON`
and called the sound's tick, which `run` does after it anyway. So
`poll` tests `V_DON` with those two instructions instead, and goes to
`dbg_poll` while the debugger is on. The others that poll while they
wait, `LIST`, `SLEEP`, a full queue of `PLAY`, and the network, call
`poll_tick`, which ticks and goes on to `poll_key`. `poll_key` counts
`V_POLL` from `V_PEVERY`, `POLL_EVERY` or 1, in place of the constant.
`TRACE ON` and `STEP` set `V_DON` and `V_PEVERY` 1, so `dbg_poll` runs
before each statement. `STEP` goes on as `CONT` does, with `V_DSTEP`
2, which `dbg_poll` counts down at each statement of the program's
own lines: the first runs, and the second stops, with `V_CONT` and
`V_CONTL` set as the break key sets them. `main` clears `V_DSTEP`, so
an `END` or an error in the stepped statement leaves no step behind.
`make bench` takes the steps of V3.2, but for bm5's 7, which come
from the tokenizer: its first `PEEK` prints a number of other digits,
as `TRACE` comes before the keywords after `APPEND` in the search.

### The profile

`PROFILE` (#229, decided on 2026-12-18) counts the cycles of each
line, on the board, in `basic/basic_dbg.nasm`, and `basic/README.md`,
"Measuring performance", has the language. It took 527 words, where
the issue guessed 150 to 250: 493 in the file, of which the listing is
most, and the rest the keyword's, the help's, and the hooks in the
other files (measured 2026-12-18). It decided:

- **A table as long as the program**, with a line's counts at the
  line's own offset, so the hook finds them with one addition. The
  issue feared that it would not fit the Nexys4DDR, but `chess.bas`
  leaves some 39000 words free there, and its table is 8973.
- **The table is a block of the heap**, pinned as a compiled
  function's code is, with the back word `TAG_PROF` and its address in
  `V_PTAB`. The issue first had it kept by `RUN` and `CLR`, but they
  empty the heap, so the first hook in a line of the program makes it,
  after them: `RUN` and `CLR` start the counts again, and an edit,
  `NEW`, `LOAD`, and `HIMEM` drop them.
- **A statement counts for the line where it started**, the one that
  the hook saw last, not `V_CUR`, which a `GOTO` has already changed.
  `fn_leave` is a hook too, so the rest of the statement that called a
  function over lines counts for the caller's line, and compiled code,
  which meets no hook, counts for the line that calls it.
- **A stop counts for no line**: `main` clears the line that the hook
  saw last, so the first hook after `CONT` only starts the count again.
- **The milliseconds come from the counters' ratio**, the cycles and
  the microseconds since the table was made, as the clock is 100 MHz
  on the MEGA65, 90 MHz on the Nexys4DDR, and a cycle a step in
  `niceemu --step-time`, and no register gives it. The counts are 64
  bits.
- **The hook polls the keys every `POLL_EVERY` statements** while
  `PROFILE` alone is on, as without it, so the program slows less. It
  leaves out its own time, and on the R6 `chess.bas` searched some 15
  percent fewer moves a second with it.
- **Each routine's own time, and not with the routines that it
  calls**: `PROFILE` adds up the lines from a `DEF` of a `PROC` or of a
  function over lines to the next, as it lists, at no cost while the
  program runs. The time with the routines called needs a hook at each
  call and return, and waits for an issue of its own.

### Find and change

`FIND` and `CHANGE`, #162, as BASIC 65 has them, which stage 7 left
for later, are written in V3.3, in `basic/basic_edit.nasm`, in 402
words, of which 337 are the file's, and the rest the keywords' and the
help's text, and the hooks in the other files (measured 2026-12-09).
`FIND /TEXT/ [, N-M]` lists the lines that hold `TEXT`, and `CHANGE
/OLD/ TO /NEW/ [, N-M]` replaces `OLD` with `NEW` in them.
`basic/README.md`, "Programs", has the language. The issue settled
these (decided on 2026-12-09):

- **The text is the line as `LIST` shows it**, after its number, so
  a match is what the user sees: `FIND /PRINT/` finds the keyword,
  `FIND /GOTO 100/` a jump, and `FIND /0x1F/` a constant in hex. The
  line's number is no part of it, so `CHANGE` never moves a line.
- **Any character is the delimiter**, the first after the keyword,
  and the same one ends each text. With `"`, a match is only in the
  text of a string, a `REM`, or a `DATA`, as BASIC 65's `"` finds
  text where its `/` finds tokens. With any other, a match is
  anywhere in the line.
- **Letters match in either case, but in that text**, where they
  match exactly. `FIND /print/` finds `PRINT`, and `FIND "Hi"` no
  `"HI"`.
- **`CHANGE` asks for each line**, as BASIC 65 does: it lists the
  line, with the matches reversed, and asks `Change (Y, N, *)?`. `Y`
  changes it, `N` passes it, `*` changes it and all the lines after
  it, which are listed with no question, and any other key stops.
  CTRL-C is the break key. Each match in the line changes, from the
  left, and the new text is not searched again.
- **`FIND` reverses the matches** on the screen, as the debugger
  reverses the statement at a stop: in `LIST`'s colors with `LISTO`'s
  bit 1, else in the user's. The console shows the plain line.

The changed line is entered again as if it were typed, with its
number, by `enter_num`, as `LOAD` enters a line of a file. So the
tokenizer checks it, and a change that it cannot enter, as a constant
too large, is its error, at that line: the lines before it stay
changed, and the rest do not. A changed line of more than 254
characters is `Line too long`, and a line that becomes empty is
deleted, as its number alone deletes it. The tokenizer checks only the
constants and the names, so `CHANGE /I/ TO /J/` makes `PRINT` the name
`PRJNT`, which is an error when the line runs. An edit is an edit:
`CONT` cannot go on after a change, and `CHANGE` ends at `READY.`, as
`RENUMBER` does, also in a program. `FIND` goes on, as `LIST` does.

The rest of the line after either keyword is its text, a `K_FTXT`
token, as `REM`'s is a `K_REM` token, so a colon in it is no end of
the statement and the delimiter needs no rule of the tokenizer. Its
characters are one a word, as a string's, and not packed as `REM`'s
since #209, as the statement reads them in place, in `V_TOK`, which
no byte window reaches. The statement reads the
texts and the range from it, with `get_lineno` for the numbers, and
copies the texts into `FIND_PAT`, in `V_TBUF`, as the lines that
`CHANGE` enters again tokenize over the tokens of the direct line. A
search text that is empty is a `Syntax error`, and so is a delimiter
missing at the end.

Each line is listed by `list_one` into `FIND_TXT`, `V_NAME` and
`V_FBUF`, 384 words, through `putc`'s buffer, with `V_SPOS` there, as
`SAVE` lists it into `V_FBUF`. The tokens' text starts at `V_FBEG`.
`lt_rem`, which writes the text of a string, a `REM`, and a `DATA`,
ORs `V_FLIT` into each character, `FIND_LIT` while `FIND` lists into
the buffer, and 0 else, so the search knows the characters of that
text. A match sets `FIND_HIT` in the words of its characters, and
`FIND_BEG` in its first. A line with one is listed again to the
screen, with `V_FPOS` at the buffer's first character: `putc`, which
writes to the screen, then calls `find_mark` before each character
after the line's number, which sets `V_LMARK` as the word at `V_FPOS`
has `FIND_HIT` and calls `hue` again with the color asked last, so the
match is reversed and keeps its color. A line longer than `FIND_TXT`,
where `putc` cuts it, is searched as far as it holds, and is `Line too
long` for `CHANGE`. `LIST` shows such a line from more than 50 short
statements, as `?:?:?`, though the line typed was shorter.

`CHANGE` writes the line's text with each match replaced into
`V_LINE`, and enters it with `enter_num`, `enter_store` after the
line's number, with `V_LNUM` the number. It clears `V_CUR` first, as
the lines move, so a break or an error in it is that of a direct line.
A `CHANGE` typed ahead of its answers takes them as keys typed ahead,
and the CR of a line typed after them is the next key. `FIND` and
`CHANGE` cost each benchmark 9 steps, which the tokenizer takes to
pass over the two keywords, and each character that `putc` writes to
the screen 3, its test of `V_FPOS`.

### What changed in the list of #54

The review of 2026-11-11 changed the list of #54 in these places:

- **`/`** was "on the math unit", beside a `PRINT 1/3` that is not to
  print 0. [Numbers](#numbers) settles it.
- **`ON ... GOTO` and `ON ... GOSUB`** were left out, as defeating
  `RENUMBER` and the resolved targets. They do not when their targets
  are numbers in the line, as they always are in V2. Only `GOTO` of
  an expression does. They are cheap, and a V2 habit, so stage 8 has
  them.
- **`TIME`** was the microsecond counter, and is now the monitor's
  command for the clock of the time of day. The counter is `TI`, and
  the clock `TIME$`, set by assignment, when strings are there.
- **`WAIT`** was the wait for a time, and is V2's wait on a memory
  word. The wait for a time is `SLEEP`, as
  BASIC 65 has it.
- **`DIR`** was under what is not included, and #60 has it.
- **Storage** was "when #24 has storage". #24 is closed, and the file
  entries 9 to 15, 20, 42, and 43 are in the ROM.
- **Graphics, sprites, and sound** were "not included", and are
  "later, with their hardware".
- **The prototype** of "How" is gone. What it was to measure is
  measured in the stages: the words of a C line and the steps of an
  operation at stage 2.

The review of 2026-11-12, of nice_cpu#161, changed it again:

- **Integers first** and **one type for fractions** are one entry:
  the double of [Numbers](#numbers).
- **"No 64-bit doubles"**, under what is not included, is reversed.
  There is still one type, with no `!` and `#`.
- **`TI`** is the whole microsecond counter, of 64 bits, which a
  double holds for 285 years.
- **The temporaries of an expression** are on the FPU's stack, and
  only the strings are in the region of the frames.

## The memory

BASIC's own variables are 4K words of their own at `0xFFFFE000`–`EFFF`,
below the monitor's at `0xFFFFF000`, which BASIC reaches through the
entries alone (#152). Its workspace is the program's RAM:

| From | What | Grows |
|---|---|---|
| `0x40000` | The program: its lines, tokenized | Up, at an edit |
| after it | The names, the variables, and the arrays | Up, as a program makes them |
| | Free | |
| below the frames | The strings | Down |
| below the top | The frames of `FOR`, `GOSUB`, `PROC`, and `LOCAL`, a region of a fixed size | Within it |
| the top | The stack of the processor, of BASIC and of a routine that `SYS` calls, down from `0xFFFFE000` | Down |

- The top is the size of the RAM, from `0xFFFFFF9E`, less the
  variables and room for the stack. The program is from `0x40000`, the
  RAM's first word, with the RAM under the ROM first (#238). To the
  default `HIMEM`, `0x5C800` on the MEGA65, below the TLS area of its
  ROM's TLS image (doc/TLS.md), and `0x4DC00` on the Nexys4DDR, that is
  114K words and 55K. In `niceemu`, where the word
  reads 0, BASIC takes the MEGA65's size.
- The variables are 8K words, `MON_VARS` and `BASIC_WORDS`: the
  monitor's 4K and BASIC's 4K. BASIC's were 2K, at
  `0xFFFFE800`–`EFFF`, of which its stage 3 used 1585, and left 463
  (measured 2026-11-18), and stage 4 used 8 words more, and left 455.
  Since stage 5 the two strings of a statement go up to
  `0xFFFFEFE1`, and since stage 9 the state of `TRAP` and the text of
  `DS$` fill the 30 words from there to its end. BASIC's state,
  its line buffers, and the keys typed ahead go there. The sound's
  stage 2 (#178) grew BASIC's RAM to 4K words, down to `0xFFFFE000`,
  on 2026-12-01, for the instruments and the queues of `PLAY`, so a
  program at `0x8000`, `0x40000` since V4.0, has 2K words less. 4K
  words would have left no room for the stack above the RAM that
  nice_cpu's demo tested on the Nexys4DDR, up to `0xDFFF`. From nice_cpu's `V2.4` on, the demo tests
  up to `0xCFFF` (nice_cpu#195).
  The pointer to the end of the names and the variables is one of
  BASIC's own words there.
- The data files of #180 take `0xFFFFE700`–`E7F1`: the two buffers of
  the channels, 110 words each, with a word of `PROFILE`, #229, one of
  TLS, #235, and the 2 words of `WINDOW`, #227,
  after them, their state, 8 words each, and the
  handle of `DIR$`'s listing and the size of its last entry, and #186
  takes `0xFFFFE7F2`–`E7FF`, `DIR$`'s pattern.
- UDP's statements of #194 take `0xFFFFE895`–`E898`: the program's
  port, the last datagram's source, and the address of `UDP SEND`, and
  `INPUT#`'s channel of #186 is at `0xFFFFE899`.
- TCP's channels of #207 take `0xFFFFE914`–`E917`, the address of
  each channel's block.
- The debugger of #200 takes `0xFFFFE89A`–`E89F`: `V_DON`,
  `V_PEVERY`, `V_DBG`, `V_DSTEP`, and the mark of the line at a stop,
  `V_MARK` and `V_LMARK`, and `0xFFFFE82D`, `V_BSKIP`, and
  `0xFFFFE837`–`E83F`, the breakpoints, `V_NBRK` and `V_BRK`.
- The monitor has the size of BASIC's RAM too, in SP at `mon_reset`
  and at `mon_exit`, and in `bin_line`'s end of a program's RAM. So
  `V2.3.1` puts the size in a word of the header of BASIC's image,
  which the monitor takes it from, and a later BASIC grows its RAM
  with no new bitstream
  ([What the stages need of the monitor](#stage-3-the-size-of-basics-ram)).
- A variable is its double, then its name: the name's length, then its
  characters packed four to a word, as `.ASCII_B` packs them, in at most
  4 words. A name is found by its length first. The token of a name
  holds the variable's offset from the start of the table, so the double
  is read with no step over the name. In stage 2 a variable is made by
  an assignment alone, `V =` at the start of a statement or after `LET`,
  so that a line that only names one, or a typo, does not write over a
  program at `0x40000`. A name with no variable is an `Undefined
  variable` when it runs. A variable that was never assigned has
  `0xFFFFFFFF` in the high word of its double, a NaN, which no variable
  holds otherwise, as a program never sees one. Stage 3 keeps the
  format.
- From stage 3 on, the table starts at the end of the program, and the
  token of a name holds the variable's offset from the table's start,
  where stage 2 has it from `0x8000`, its start with no program. So an
  edit moves the table, and the arrays after it, with no change to a
  token. A name in a stored line gets its entry, never assigned, when
  the line is entered, as the line keeps its offset. A direct line
  makes a variable by an assignment, as in stage 2, and by `INPUT` and
  `GET`, and an array's entry by `DIM`. `CLR` sets
  every entry to never assigned, and drops the arrays and the frames.
  The names stay until `NEW`, as the lines refer to them.
- An array's entry has the offset of its data from the table's end in
  the low word of the double, `0xFFFFFFFF` in its high word until
  `DIM`, as a variable never assigned has, and `0x100` in its length,
  which marks the name as an array's. Its data, after the table, is
  its two sizes, the second 0 for one dimension, and its doubles, row
  by row, or its words for an array of `%`, whose name has a bit of
  its own in its length, as `ARRAY` marks an array's. A new variable moves the data up, with no change to an
  offset. So `CLR` drops the arrays by setting a pointer and the
  entries' high words.
- The program's end is a pointer in BASIC's own RAM, and an empty
  program writes no word at `0x40000`. So the `NEW` of a `.bin` file's
  load leaves the file's words as they are. A `LOAD` of a `.bin` file
  that writes a word below `HIMEM` may write over the program and its
  variables, so it ends with a `NEW`, and at `READY.`, also in a
  running program. Its counts have the lowest address written. A load
  that writes above `HIMEM` alone keeps them, and the line or the
  program goes on, and one that writes no word ends the line.
- From stage 5 on, a string variable, or an element of an array of
  strings, holds the string's descriptor in its double: the address of
  its first character, one a word, as the screen's cells are, and its
  length, or
  `0xFFFFFFFF` while it was never assigned. A literal's characters
  stay in the line, and `LEFT$`, `MID$`, and `RIGHT$` point into their
  string, with no copy. Any other string is a block of the heap: its
  characters, its length, and a back word, which names its owner, a
  variable by its offset, an element of an array by its offset with
  `0x40000000`, or an entry of the stack of strings while an expression
  runs, with `0x80000000`.
- The heap grows down from the frames to the end of the arrays. A block
  is never freed. When the room runs out, one sweep goes down the heap
  from the top and moves each live block up, where a block is live
  when its owner still points to it, and sets the owner's address
  again. So the sweep takes time in the number of blocks, and needs no
  room of its own. Then `Out of memory` if the room is still too
  small. An assignment keeps a new block of an expression as the
  variable's, and copies any other string. `CLR`, `RUN`, `NEW`, and
  `HIMEM` empty the heap. An edit keeps it, as it keeps the
  variables.
- A routine that `SYS` calls keeps the variables, whether it
  returns or ends through `mon_exit`, as a routine above `HIMEM`
  must. So a program at `0x40000` that `SYS` starts may leave the
  table broken, and the walk of the table stops at its end pointer
  and at a length above 16, and is never lost in it.

## Inside

### Lines and tokens

A line is tokenized when it is entered, one token or operand per word,
as #54 says. [basic/INTERNALS.md](../basic/INTERNALS.md) has each kind
of token, its bits, and a worked example:

- A line is its length in words, its number, its tokens, and a 0. With
  the length, a search for a line steps from line to line.
- A token has its kind in the top byte: a keyword or an operator with
  its number, a small whole number in the token itself, a number that
  fits a signed word in the word after it, any other number as a
  double in the two words after it, a string with its length and its
  characters after it, one per word, a name with the offset of its
  variable, and a line number. The three kinds of constant are
  for the room of a line, and the first two are pushed in one access.
  A constant with a fraction or an exponent, or too large for a word,
  keeps its digits beside the double: up to 16 in BCD and their
  exponent, as `DIGITS` gives them and `FROMBCD` and `SCALE10` take
  them. So `LIST` writes digits that read back as the same double, and
  a constant in hex keeps a kind of its own, for `LIST` to write it in
  hex.
- A line number after `GOTO`, `GOSUB`, `THEN`, `ELSE`, `RESTORE`,
  `TRAP`, `RESUME`, and `RUN`, and one in `ON`'s list, is a token of
  its own, with a word after it for the
  address of the line, 0 until the first jump finds it. An edit of the
  program clears those words in one pass. `RENUMBER` changes the tokens.
- A name is looked up when the line is entered, not when it runs, so
  a variable in a running program is an offset. `LIST` writes the name
  from the table. A name that no line uses any more stays in the table
  until `NEW`.
- `LIST` writes the keywords in upper case and a blank between tokens,
  but before `)`, `,`, `;`, and `:`, after `(` and a sign, and between
  a function or an array and its `(`, so the blanks of a line as typed
  are not kept. A minus is a sign when the token before it ends no
  operand. `LISTO` adds the indent and the colors
  ([Listings](#listings)).
- A stored line is the tokens of stage 2, at most the 160 words of
  `V_TOK`. Since stage 4 the tokenizer checks that, as a line of a
  file may have more, and such a line is `Line too long`. Since stage
  7 a line typed may have more too, as the editor takes 254
  characters, where 160 words were sized for the 76 of the line
  before it: `A=1+1+1`, a token a character, is refused from 154
  characters. The tokenizer writes only `V_TOK`, and a line is stored
  after the whole of it is tokenized, so a line that fails leaves the
  program as it was. That settles S4 of #151, as stage 2 reads a
  string from its token and no longer writes a 0 into the line.

### Frames

`FOR`, `GOSUB`, `DO`, `PROC`, `FN`, and `LOCAL` push frames on one
stack of BASIC's own, each with a tag, its kind and its size. A `FOR`
frame has the variable, the
limit, the step, and the address of the loop's body, so `NEXT` does not
search. A `GOSUB` frame has the address of the token after it, and a
`DO` frame, as large as a `FOR` frame, that of its `DO` and its
`LOOP` ([Structure](#structure)). A `PROC` frame has the token after
the call. An L frame has the values of the variables of a `LOCAL` or
of a call's parameters, three words for each, and a `FN` frame, of a
function over lines, the numbers that pended at its call. The
region of the frames is 512 words below `HIMEM`, where a `FOR` frame
takes 8, a `GOSUB` frame 3, and a call of a procedure with one
parameter 7, and a frame with no room is
`Out of memory`. A `NEXT` with no `FOR` frame is `NEXT without FOR`,
and a `RETURN` with no `GOSUB` frame is `RETURN without GOSUB`. The
numbers of an expression are on the FPU's stack
([The FPU](#the-fpu)). Its other temporaries, the strings, are on a
stack of their own in BASIC's RAM, 16 entries of an address and a
length, and a new string is a block of the heap
([Strings](#strings)); they are gone at the end of the statement. So
an error drops them all by resetting their pointers and clearing the
FPU's stack. `PROC` recursion is on the
frames, not on the processor's stack, as the loop of statements does
not recurse. A `FN` over lines does: its call runs a loop of
statements below its expression on the processor's stack, which `=`
returns from ([Structure](#structure)).

### Errors

An error leaves the evaluator from any depth. One routine does it:
it clears the FPU's stack and its flags, and goes back to the main
loop, which sets SP again. With no `TRAP`, the loop prints the
message, in full text, and the line, and prints `READY.`, with the
frames that the statement had made dropped, as a `TRAP` drops them,
and the rest kept for `WHERE` ([The debugger](#the-debugger)). With
one, the same frames stay, for `RESUME`.

Stage 9 (#120) is written, in `basic/basic_trap.nasm` (decided on
2026-11-21), with the names of BASIC 65:

- `ER` is BASIC 65's number of the error, where BASIC 65 has the
  error, and a number from 100 on for the others, so a program from
  the C64 or the C128 that tests `IF ER = 20` still works. A table of
  a word for each error, its message and its number, gives `ER` from
  the message that the error routine has, and `ERR$` the message from
  the number.
- The statement loop keeps the first token of each statement and the
  pointer of the frames at its start, two stores, which cost the
  benchmarks 1 to 2 percent. A trapped error unwinds the frames down
  to that pointer, as `RETURN` unwinds them, so what the statement had
  started goes, and the frames before it stay. `RESUME` goes back to
  that token, and `RESUME NEXT` passes over the statement, or the rest
  of the line after an `IF`.
- An error in a `FN` over lines cannot go back into the expression
  that called it, whose processor's stack is gone. So the `FN` frame
  keeps the token and the pointer of the statement that called it, and
  a trapped error goes back to that of the outermost `FN`.
- An error before the handler's `RESUME` is not trapped, as in
  GW-BASIC, so a handler that fails stops the program. `RESUME N` to
  a line that is not there is such an error: the handler ends when
  `RESUME` has found its place. `TRAP` ends the handler too, for the
  handlers of the C64 that go on with `GOTO`.
- The break key is no error, unlike BASIC 7.0's `TRAP`, so a program
  can always be stopped.
- The failures of the card, the files, and the network are errors
  too (#158, decided on 2026-11-21). Without a `TRAP` they stop the
  program, where they were messages after which it went on. `ER` is
  one of four: BASIC 65's 4, `File not found`, and 5, `Device not
  present`, where they fit, and 112, `File error`, and 113, `Network
  error`, for the rest. The detail is in BASIC 65's disk status: `DS`
  is the monitor's number of the error, which is unique across the SD
  card's, the files', and the network's, with BASIC's own from 60 on,
  and `DS$` its full line, which is also the message when the error
  is not trapped. The line is built once, at the failure, with `putc`
  into the buffer of `LOAD`, and kept packed in BASIC's last 22 words
  of RAM, 87 characters at most, as the buffers that it comes from,
  such as a TFTP server's message, are used again.
- `LOAD` and `RUN` of a program's text keep the line that runs until
  the `NEW`, at the file's first line with a number, so a `TRAP` takes
  a failure before it, of the card, the file, or the server, or of a
  first line with no number, with the program whole (decided
  on 2026-11-22). From the `NEW` on, the line that runs is none,
  as the load replaces the program, so a `TRAP` does not take its
  errors: only the statements that keep the program running are
  trapped. A `LOAD` of a `.bin` file that wrote a word below `HIMEM`
  before it failed runs `NEW`, which drops the `TRAP`, so it stops
  the program.

The messages of stage 2 are `Syntax error`, `Illegal quantity`,
`Division by zero`, `Overflow`, `Formula too complex`, `Undefined
variable`, and `Out of memory`. A string where a number goes was a
`Syntax error` until stage 5, which adds `Type mismatch`, `String too
long`, and `Out of data`. Stage 3 adds
`Undefined line`, `Undefined array`, `Bad subscript`,
`Redimensioned array`, `NEXT without FOR`, `RETURN without GOSUB`,
and `Can't continue` ([Programs](#programs)), and stage 8 `Undefined
function`, `Undefined procedure`, `ENDPROC without PROC`, `= without
FN`, `FN without =`, `LOCAL without PROC`, `LOOP without DO`, `EXIT
without DO`, `Missing LOOP`, and `Missing ENDIF`
([Structure](#structure)).

The depth of an expression is counted, and too deep is an error,
since nothing notices when the processor's stack runs out. The FPU's
stack-fault flag does not replace the count: it sees the operands
that pend, and nested parentheses pend nothing.

### The break key and keys typed ahead

RUN/STOP is CTRL-C, a byte of the console. A running program polls
the console, and a poll takes its byte:

- A byte that is not CTRL-C goes into a ring of 32 words, which keeps
  31 keys typed ahead, and which `GET`, `INPUT`, and the line read first. When the ring is full, the byte
  is dropped, as on the C64.
- The monitor's `con_getline`, entry 32, reads the console itself, so
  the keys of the ring would not reach it, at `INPUT` or at `READY.`.
  So from stage 3 on BASIC reads its line with a routine of its own,
  the ring first and then the console, on three entries that `V2.3.1`
  adds for it: `con_key`, a byte of the console, `scr_back`, the
  scrollback, and `fs_complete`, TAB
  ([What the stages need of the monitor](#stage-3-the-keys-typed-ahead)).
- The poll is one read every 64 statements, which is more than 1000
  steps apart, so `niceemu --window` does not take the program for a
  wait loop and sleep. It is `con_key` without a wait, which keeps
  the network going, as BASIC's wait for a line does.
- In the tests, the input is a file, and a poll takes the next byte of
  it. So a test program that runs long ends with `HALT` itself, and
  not with keys after `RUN`.
- While the debugger is on, `TRACE` or `STEP`, the poll is at each
  statement ([The debugger](#the-debugger)). So a traced program reads
  the keys typed ahead at once, and a test keeps its traced runs short.
- The poll stays: nice_cpu V3.0 has no interrupts, so neither the
  console's interrupt (#104) nor the RESTORE key's NMI (#110) will
  come, and a machine program stops only by its own poll.

### The FPU

The numbers are on the floating-point unit of
[nice_cpu#161](https://github.com/MJoergen/nice_cpu/issues/161): a
stack of 16 doubles, registers that push a value and read the top, a
command register, sticky flags, and a register that compares the two
top values. nice_cpu's DEVICES.md §11 has its registers and its
commands, and this section has what BASIC does with them. The ROM
has no float routines.

- **Its stack is the stack of an expression.** The evaluator meets
  the operands and the operators in the order that the stack takes
  them: a variable or a constant is pushed, an operator is one
  command, and no value between them leaves the FPU.
  `A = B + C * SIN(D)` is 13 accesses, each one `MOVE`. Every
  operator and function of stage 2 is one command: `NEG`, `ADD`,
  `SUB`, `MUL`, `DIV`, `ABS`, `SIGN`, `FLOOR`, `SQRT`, `CMP n`, and
  the words' `AND`, `OR`, `XOR`, `NOT`, `SHL`, `SHR`, `IDIV`, and
  `MOD`.
- **A value leaves the stack** for a store and for `PRINT`, and as a
  word for an index and an address, through `FPU_X_W`, after bit 21
  of the status says that it fits. A comparison stays on the stack,
  as `CMP n` pushes -1 or 0.
- **The stack is empty between statements.** So an error clears it
  with one command, and a routine that `SYS` calls may use the FPU.
  A call of a `FN` moves the numbers that pend to its frame, and back
  at the return.
- **The errors are the sticky flags.** BASIC reads them once for each
  expression, before it uses the result: invalid is
  `Illegal quantity`, and division by zero and overflow are errors of
  their own. The stack-fault flag, when more than 16 values pend, is
  `Formula too complex`.
- **`RND`** is BASIC's own: a xorshift of 64 bits, Marsaglia's
  13, 7, and 17, whose state S has a period of 2^64 - 1. Its top 53
  bits, a whole number below 2^53 that `UTOF` takes exactly, are
  scaled by 2^-53 with `SCALE2`, which is exact too. So `RND` has 53
  random bits, every bit of a double from 0 to below 1, with no
  division. A seed, the bits of a negative `X`, or for 0 two words of
  the random numbers at `0xFFFFFF52`, or the cycle counter where that
  word reads 0, is XORed with the state of the cold start and mixed by
  4 steps, so that `RND(-1)` and `RND(-2)`, whose bits differ in few
  places, give numbers that do not look alike. Up to `V3.2`, `RND` was
  a xorshift of 32 bits, as the double 1.R less 1, with 32 random bits.
- **The digits** of `PRINT`, `INPUT`, `VAL`, `STR$`, and the constants
  are the FPU's decimal commands, `DIGITS 15`, `FROMBCD`, and
  `SCALE10`, which give the digits of a number and take them.
- **niceemu computes with the host's doubles**, and the steps of each
  function are part of nice_cpu's specification, so a program prints
  the same digits in `niceemu` and on the board.
- **No interrupt routine of the ROM uses the FPU**, as BASIC has
  values on its stack through a whole statement.

Each need of BASIC that nice_cpu#161 had open is settled in `V2.2`:
a read of the status waits for the command before it, every result
that is not finite sets a flag, bit 21 of the status says that the
top fits a word, a routine keeps 8 values of the stack across a call,
and the arithmetic and the decimal commands came before the
functions.

### The screen editor

The Commodore editor of #54, in assembly, in place of the monitor's
`con_getline`, entry 32. The points below were settled on 2026-11-20.

- The cursor keys move over the screen, and RETURN takes the logical
  line from the screen: up to four rows, of which it takes at most
  254 characters, as `LOAD` does. Two rows would not do, as `LIST`
  writes `?` as `PRINT`, so a line typed at 160 characters may list
  longer, and could not be entered again. The blanks before a line's
  number, and all but one after it, do not count, as `LIST` indents
  ([Listings](#listings)). A line that lists with more
  than 254 characters is `Line too long` at RETURN, as it is for
  `LOAD`, and is not entered shortened. The tokenizer may refuse a
  line with fewer, as its tokens must fit the 160 words of `V_TOK`.
- A word of 25 bits says which rows go on from the row above. The
  monitor keeps it, as `mon_putc` changes it:
  - Past column 79, `mon_putc` sets the bit of the next row, so the
    text that `PRINT` wraps is a logical line too, as on the C64.
  - A LF clears the bit of the next row, and `scr_cls` clears the
    word.
  - A character at column 0 of a row clears the row's bit, unless
    the cursor came there by the wrap: a row that a program writes
    again from its start, after `scr_moveto` or a CR, is a line of
    its own. `scr_moveto` and the end of a program forget the wrap,
    so the same holds where the wrap left the cursor and it was moved
    there again, or the program's status goes (found in review,
    2026-11-21). BASIC calls `scr_moveto` to where the cursor is
    before `READY.`, so that `READY.` after a `PRINT` with `;` that
    filled its row is no part of the line printed.
  - The end of a program that moved the cursor through its registers,
    and so wrote the screen itself, clears the word, in `mon_restore`.
    One that used the monitor's cursor keeps it, so that a line that
    `LIST` wrapped above is still one line after `SYS`.
  - When the screen scrolls, the word shifts with it.

  BASIC reads and writes the word through a new entry, `scr_links`,
  as #152 has BASIC on the entries alone. That changes the monitor,
  and `V2.3.1` does not have it, so the editor comes in a release
  with a bitstream
  ([What the stages need of the monitor](#the-later-stages)).
- The keys come through `con_key`, the history through `scr_back`,
  and TAB through `fs_complete`, as the line of stage 3 has them.
- A line starts on blanks. After `READY.`, `INPUT`'s prompt, `AUTO`'s
  number, and the line that is shown again after an error, the editor
  blanks the rest of the cursor's row, and makes the row after it a
  line of its own. A character that a program or a `POKE` left there
  was part of the line at RETURN, as on the C64, and a `Syntax error`
  that nothing on the row explained (found in review, 2026-11-21).
  The row after a line that was stored keeps its text, as it is the
  next line of a listing, which RETURN enters again.
- Typing inserts, and DEL deletes to the left and closes the gap, so
  the editor needs no INST key and has no quote mode. When a line
  grows into the next row and that row holds a line of its own, the
  editor inserts a blank row there and moves the rows below down,
  with their bits, as the C64 does.
- The cursor keys up and down scroll the history today, before the
  first key of a line. The editor takes them, and the history keeps
  Page Up and Page Down. The cursor key up at the top row scrolls the
  history back a row, and while it is shown, the cursor keys up and
  down move it a row (issue #173).
- **The keys as vim's** (#187, decided on 2026-12-02 and 2026-12-03).
  The history and the screen are one text, as vim's buffer, and the
  rows shown are its window. CRSR← and CRSR→ stay within the logical
  line, and stop at its start, or at `INPUT`'s answer, and at the end
  of its text. CRSR↑ and CRSR↓ go to the logical line above or below,
  at the position that CRSR← and CRSR→ set last, as vim's `curswant`,
  or at the end of a shorter line's text. CRSR↑ at the top line
  scrolls the view back a row; CRSR↓ at the screen's last line does
  nothing. Page Up and Page Down move the view 30 rows, a page less
  two, with the cursor on its last or its first row, at the column
  kept. While rows back are shown, the cursor moves a row at a time,
  on the screen's rows of the view too, as the history keeps no links,
  and the screen's cursor stays where it was: any other key, RETURN
  too, and Page Down back to the screen, go back to it, so that
  Page Up and Page Down do not lose the line being typed. CRSR↓ that
  scrolls the view back to the screen leaves the cursor on its last
  row. A row of the history cannot be typed into or entered. The
  display draws the cursor at its row of the display, so BASIC writes
  the cursor's registers while rows back are shown, and the monitor
  and the RTL stay as they were. `niceemu` shows no display offset,
  so the test `view` dumps the registers at the step limit.
- A line is checked when it is entered, as far as the tokenizer
  checks it. On an error the line is not stored, and after `READY.`
  it is shown again, with the cursor at the column where the tokenizer
  stopped. Only when no key waits, as when a person types: the lines
  that a host pastes come one after the other, and the next would go
  into the one shown (found while writing it, 2026-11-20). The errors
  that only a parse of the statement finds stay errors at `RUN`,
  which stage 9 lets a program trap.
- `DELETE` takes a string, a file, or a range of lines, such as
  `DELETE 10-50`, so the two share the keyword.
- `RENUMBER` changes the targets, which are all numbers in the line,
  as `GOTO` and `GOSUB` take no expression. A number of no line is
  kept.
- A host on the line sees what is typed at the end of a line, as
  today. After a move of the cursor, RETURN sends the line it takes,
  and the redraws go to the screen alone, so that a host's transcript
  stays readable. A host pastes lines and reads `LIST`, which needs
  none of the editor.

## Assembly

BASIC is NICE assembly from stage 2 on ([Decisions](#decisions)):

- Stage 2 started with the port of `basic.c`, the shell of stage 1,
  to `basic.nasm` (#115). The tests of stage 1 stayed as they were,
  with a test of the scanner, `basic`, written before the port, and
  the port passes them with the same output.
- The scanner is driven by tables. Each keyword in `OPS` has the
  offset of its program after it, a string of ops, each a byte: the
  kind of the item, a number, a string, a comma, or the end, and what
  follows when it is not there. A statement's routine gets the values
  in R1-R3, from the slots of `V_ARGS`. A new statement is a keyword,
  a program, which may share the ops of another, and a halfword in
  `ACTS`; a new kind of item, such as an expression, is a routine in
  `KINDS`.
- The scanner's routines take and return their values in registers,
  as each one's comment says, and the statements' routines may use
  every register, as the main loop starts again after each. BASIC
  calls the monitor through the entries of the dispatch table alone,
  as a program does (#152): it is an image of its own at `0x2800`,
  assembled apart from the monitor's, so it has none of the monitor's
  labels.
- The table of keywords, the ops, and the messages are packed with
  `.ASCII_B`, and read through the byte window, a quarter of the ROM.
- The workspace is words, and its formats are those of
  [Inside](#inside). BASIC's own state is in its own RAM at
  `0xFFFFE000` ([The memory](#the-memory)).

A new ROM needs no bitstream to be tried on a board: the tools load a
monitor at 0 with the ROM hidden, as `make hwtest` does, and
`make r6 ROMPATCH=f.bin` patches a ROM into the last bitstream in
about a minute (#122).

## Tests

- `make -C basic test`, as now: the keys of each test in a file, and
  the output compared with an expected file that was checked by hand
  ([basic/README.md](../basic/README.md#testing)).
- Programs in `basic/test/`, a `.bas` file and its output,
  typed in as lines, and loaded from an image.
- The benchmarks, from stage 3: the sieve, and Rugg/Feldman 1 to 7,
  as they are written, with `/`. Stage 6 adds 8, which has `^`,
  `LOG`, and `SIN`. Their steps in `niceemu` and their seconds on the
  R6 are written down at each stage, so that the four mechanisms of
  the survey are measured ([The benchmarks](#the-benchmarks)).
- The arithmetic has its tests in nice_cpu, with the FPU. BASIC's
  tests have its numbers as text: what `PRINT` shows, and that a
  constant comes back from `LIST`, against Python's doubles on the
  host.
- The programs of the ECMA-55 conformance suite that the language can
  run (NBS SP 500-70), from stage 5 on, as they need `DATA` and
  strings (decided on 2026-11-20). The first run, of the 208 programs
  that bas55 2.0 ships, typed into `niceemu` after stage 5 (measured
  2026-11-20): 22 print what bas55 prints, but for blanks and the
  digits of a number, and 21 more differ only in the format of
  numbers and where a line wraps. 83 that test an error stop with one
  of BASIC's. The rest need what BASIC does not have: `ON ... GOTO`
  (8), `OPTION BASE` (4), `DEF FN` (4), `GO TO` with a blank (3),
  `RANDOMIZE` (2), and an array without `DIM` (12). A `FOR` loop that
  runs no time runs once (4, P044 and P047 to P049), as in Microsoft's
  BASIC. 19 tests of errors run on where bas55 stops, among them
  strings longer than ECMA-55's 18 characters, empty items of `DATA`,
  and characters that ECMA-55 does not allow in an item without
  quotes. The run found one bug of stage 5, a number in quotes that
  `READ` took, which is fixed. With `ON` and `DEF FN` (measured
  2026-11-20), 25 programs print what bas55 prints. P088 and P181 fail
  as `ON` rounds toward zero, and P089 and P090 as `ON` past its list
  goes on. `make ecma55` runs the suite, and
  compares each program's outcome with `basic/test/ecma55.expected`
  ([basic/README.md](../basic/README.md#testing)).
- The functions against Python's doubles on the host, bit for bit:
  `basic/test/functions.py` writes an argument's bits with `POKE`
  and reads the result's with `PEEK`, which must be within the 1 ulp
  that nice_cpu's specification gives each function.
- `make hwtest`: a program typed on the board's line, run, and listed,
  and a file saved and loaded on a card that the test may write.

### The benchmarks

The programs are in `basic/bench/`, and `make -C basic test` runs them
and checks their output (`basic/test/bench.py`). A run's steps are
those of the instruction counter, which `PEEK(0xFFFFFF42)` reads in a
direct line before `RUN` and in one after it, less the same for an
empty program, so each program is as it is written. `make -C basic
bench` prints the rows of steps. On the board, `make hwtest` types
each program after a `NEW`, with a line 0 that keeps the cycle counter,
`PEEK(0xFFFFFF40)`, and a line before its `END`, or after its last, that
prints the cycles since, as the counter goes on while BASIC waits for a
key. Less those of an empty program, over 100 MHz, they are the
seconds. In `niceemu` and on the R6, with BASIC of V3.3 on nice_cpu
V3.3 (measured 2026-12-10):

| Program | Steps | Seconds on the R6 |
|---|---:|---:|
| Rugg/Feldman 1, an empty `FOR` loop of 1000 | 102072 | 0.0036 |
| 2, `K = K + 1` and `IF` | 282590 | 0.0083 |
| 3, and `A = K / K * K + K - K` | 579450 | 0.0161 |
| 4, `A = K / 2 * 3 + 4 - 5` | 551450 | 0.0154 |
| 5, and a `GOSUB` | 731150 | 0.0196 |
| 6, and a `FOR` loop of 5 | 1428396 | 0.0399 |
| 7, and an array's element in it | 2272536 | 0.0647 |
| 8, the loop of 2 with `K^2`, `LOG(K)`, and `SIN(K)` | 742124 | 0.0308 |
| The sieve of 8191, 1899 primes | 13836175 | 0.3870 |
| 5000 strings, `bench/str.bas` | 4331289 | 0.1185 |

So a statement takes about 100 to 300 steps: `FOR` and `NEXT` about
100, `K = K + 1` with its `IF` about 280, and the array's element about
170. On the R6 a step takes about 2.7 to 3.5 cycles, so a statement
takes 3 to 10 microseconds, and the sieve 0.39 seconds.

Rugg/Feldman 8, `bench/bm8.bas`, came with stage 6. Its three
statements with a function take about 150 steps more each than
`K = K + 1`. A function is one step in `niceemu`, but up to some
3700 cycles of the FPU on the board (nice_cpu's DEVICES.md §11.5), so
its seconds on the R6 count more than its steps say: 1.6 times those
of Rugg/Feldman 5 of about as many steps, so the three functions take
some 370 cycles each.

`bench/str.bas` came with stage 5: 5000 assignments of `STR$(I)` and
26 letters to the elements of an array of 100 strings, 32 words a
block, which fill the heap of about 90K words until the sweep runs,
about 870 steps for each. Stage 5 also cost the others some 90 steps
for each program's `PRINT "S"` and `PRINT "E"`, as a string now goes
through the stack of strings, and saved two steps in each skip, as
`tok_skip` takes its words by a table.

The names with `%`
([#161](https://github.com/MJoergen/NiceMonMEGA65/issues/161)) cost
the other programs 1 to 3 percent of their steps (measured
2026-11-21): a test in each `NEXT`, two steps in each store, and
three in each read of an array's element, for the bits of a `%`. The
sieve with `FLAGS%` is 13957545 steps, 1 percent more than with
`FLAGS`, for the check of each store, in half the room, 8194 words for
its array where `FLAGS` takes 16386.

## Stages

Each is a commit that builds and passes the tests, and has a line in
the table of [The ROM's room](#the-roms-room) with its measured words.
Each has an issue, under #54.

1. **The shell**, #112. `basic.c` in `ROM_C`, since #115 `basic.nasm`:
   `READY.`, a scanner of keywords, numbers, and strings, and the
   statements of [The main loop](#the-main-loop), each on the routine that the
   monitor's command has today. No expressions, no variables, and no
   program yet. The main loop, the table of commands, and their
   parsing leave `monitor_cmd.nasm`. What follows it: `nicemon.py
   load --monitor` types `SYS 0x8000`, `SYS 0x40000` since V4.0, and
   `hwtest.py`, `cosimtest.py`, `sdtest.py`, `tftptest.py`, the
   monitor's tests, the READMEs, `doc/PROGRAMMING.md`, and nice_chess's
   README take the new names. Done when nice_chess loads from a card and over TFTP and
   plays, and every test passes.
2. **Numbers**, #113. Expressions on the FPU with the operators of
   [Numbers](#numbers), numbers with a fraction or an exponent,
   `ABS`, `SGN`, `INT`, and `SQR`, variables with long names, `LET`,
   `PRINT` and `?` with `;`, `,`, `TAB`, and `SPC`, and its format of
   a number, `PEEK`, `POKE`, `:`, and the statements of stage 1 with
   expressions for their numbers. The errors. Still direct mode only,
   but the line is tokenized as a stored line will be.
   Its first step is the port of `basic.c` to assembly, #115, which
   is done, and the rest is written in assembly. It needs nothing new
   of the monitor. It measured 1383 words
   ([The ROM's room](#the-roms-room)), and in `niceemu` `A = B` takes
   67 steps, an operator with a variable after it 43, with a small
   constant 37, and a pair of parentheses 24, so `A = B + C` is about
   110 (measured 2026-11-18).
3. **Programs**, #114. The lines, `LIST`, `NEW`, `CLR`, `RUN`, `END`,
   `STOP`, `CONT`, `GOTO`, `GOSUB`, `IF` on one line, `FOR`, `REM`,
   `INPUT` of numbers, `GET`, `DIM`, the break key, `HIMEM`, and the
   benchmarks, with the language of [Programs](#programs). A program
   pasted into the line runs, and `LIST` gets it back. Its line is read
   by a routine of BASIC's own, on the entries that `V2.3.1` adds for
   it. This is the first BASIC worth a release. It is written, mostly
   in `basic/basic_prog.nasm`, and measured 2545 words
   ([The ROM's room](#the-roms-room)); its benchmarks' steps are in
   [The benchmarks](#the-benchmarks) (measured 2026-11-18).
4. **Files**, #60: `SAVE "NAME"`, `LOAD "NAME"`, and `RUN "NAME"`,
   from the card and from TFTP. It is written, mostly in
   `basic/basic_cmd.nasm`, on the entries that stage 1 has, and
   measured 459 words ([The ROM's room](#the-roms-room)) (measured
   2026-11-18). `SAVE` writes `LIST`'s text, each line ended by LF,
   through a `putc` of BASIC's own, which `LIST` and the numbers of
   `PRINT` write with. `LOAD` stores each line as `enter_line` does,
   and does the `NEW` at the first line, so a file that is not there
   keeps the program. The first line that cannot be stored ends the
   load, with its error and the line, and the lines before it stay
   (decided on 2026-11-18). A line of a file has up to 254
   characters, as `LIST` writes a line longer than it was typed.
5. **Strings**, #116. `$` variables and arrays, the heap with back
   pointers and its one sweep, the functions of #54 and `HEX$`,
   `INPUT` of strings, `DATA`, `READ`, `RESTORE`, and `TIME$`. It is
   written, mostly in `basic/basic_str.nasm`, with the language of
   [Strings](#strings), and measured 1762 words
   ([The ROM's room](#the-roms-room)) (measured 2026-11-20). Its
   test, `basic/test/str.bas`, fills a small heap until the sweep
   runs, and its benchmark is in [The benchmarks](#the-benchmarks).
6. **Functions**, #117. `SIN`, `COS`, `TAN`, `ASIN`, `ACOS`, `ATAN`,
   `LOG`, `LOG2`, `LOG10`, `EXP`, and `^`, each a command of the FPU,
   `PI`, and `RND`. It is small, and it needs the FPU's functions,
   which came in nice_cpu's `V2.4`. Written in V2.4, in
   `basic/basic_expr.nasm`.
7. **The screen editor**, #118, and `AUTO`, `RENUMBER`, and `DELETE`
   of lines. It depends on stage 3 only, and those who use the board
   on its own need it most, so it may come right after stage 3.
   Written in V2.4, in `basic/basic_edit.nasm`.
8. **Structure**, #119. `IF`, `ELSE`, and `ENDIF` over lines, `DO` and
   `LOOP` with `WHILE`, `UNTIL`, and `EXIT`, `PROC` and `FN` with
   parameters, `LOCAL`, and recursion, and `ON ... GOTO`. Their
   targets are found once and kept, as a `GOTO`'s line is. Written in
   V2.4.1, in `basic/basic_struct.nasm`, with the language of
   [Structure](#structure): `ON` and `DEF FN` on one line in 403
   words, `DO`, `LOOP`, `EXIT`, and the block `IF` in 524 more, and
   `PROC`, `FN` over lines, and `LOCAL` in 699 more (measured
   2026-11-20).
9. **Errors**, #120. `TRAP`, `RESUME`, `ER`, `EL`, and `ERR$`.
   Written in V2.5, in `basic/basic_trap.nasm`, with the language of
   [Errors](#errors), in 398 words (measured 2026-11-21). The failures
   of the files and the network as errors, with `DS` and `DS$`, #158,
   followed in V2.5, for 188 words more (measured 2026-11-21).
10. **The machine**, #121. `TI`, `SLEEP`, the colors, and the cursor.
    Written in V2.5, in `basic/basic_mach.nasm`, with the language of
    [The machine](#the-machine), in 438 words (measured 2026-11-21).
    The display offset has no statement. `KEY(N)`, #191, followed in
    V3.2, in `basic/basic_expr.nasm`, the sprites' statements,
    #192, in `basic/basic_mach.nasm`, `ON FRAME`, #193, in
    `basic/basic_prog.nasm`, `CHAR`, `SCRCHR`, and `SCRCOL`,
    #196, and the graphics modes' `GRAPHIC`, `DOT`, `RDOT`, and
    `PALETTE`, #204, in `basic/basic_mach.nasm`.
11. Later, in no order: statements for the network, after #111,
    the first of which, `HTTP$` and `URL$`, #170, are written in
    V2.6, as [HTTP](#http) has them; the indent and the colors of
    `LIST`, with `LISTO`, #174, written in V2.6, as
    [Listings](#listings) has them;
    virtual screens, #163; `FIND` and `CHANGE`, #162, written in
    V3.3, as [Find and change](#find-and-change) has it; graphics and
    sprites, with their hardware; the sound, #178, whose stage 1
    is written in V3.1, as [Sound](#sound) has it; and the data
    files, #180, whose first version is written in V3.1, as
    [Data files](#data-files) has it; and the debugger, #200, whose
    four stages are written in V3.3, as [The debugger](#the-debugger)
    has it; and the compiler, #219 and #222, whose three stages are
    written for V3.4, with its faster code, #223, and its procedures,
    #231, in V3.5, as [The compiler](#the-compiler) has it; the sections of `LIST` and
    `RENUMBER`, #221, as [Listings](#listings) has them; and `WADD`
    and `ROR`, #224, `SCROLL` and `RINSTR`, #226, and `FRAMELINE`,
    #228, in V3.4, and `PACK` and `UNPACK$`, #225, and `WINDOW`,
    #227, in V3.5; and `SPRCHAR`, `IP$`, and `MAC$`, #265, and
    `FONT` and `CHARDEF`, #270, in V4.0.2; and `GRAPHIC 3`, #255,
    `TYPE`, #272, `DIS` of a file, #273, and `DIR`'s order, in V4.1.

## What the stages need of the monitor

With [#153](https://github.com/MJoergen/NiceMonMEGA65/issues/153),
BASIC's image comes from a card, and a release of BASIC alone has no
new bitstream ([BASIC_ROM.md](BASIC_ROM.md)). The monitor is then the
one of the last bitstream. So what a stage needs of the monitor must
be there before the stage is written, or the stage waits for a
release with a bitstream. The stages 2 and 3 were checked against the
monitor on 2026-11-18, for `V2.3.1`, the release with #153. Stage 2
needs nothing new, and stage 3 has two gaps, which `V2.3.1` closes:
the entries 38 to 40, and the size of BASIC's RAM in its header, are
written.

### Stage 2

- **The FPU** is reached by BASIC itself. The monitor writes it in
  two places only, the `CLEAR` of `mon_reset` and that of
  `mon_restore`, which `mon_exit` calls, and it has no interrupt
  routine. So the values on the FPU's stack stay across `mon_putc`
  and every other entry, which the later BASICs rely on.
- **The math unit** is used by the monitor's entries, in the clock,
  FAT32, and `monlib.nasm`. So BASIC keeps no operand in it across a
  call of an entry.
- **`PRINT`** has `mon_putc`, and `scr_getxy` for the column. `PEEK`
  and `POKE` are BASIC's own.
- **BASIC's own RAM** has 854 of its 2048 words free, which should do
  for the stages 2 and 3.

### Stage 3: the keys typed ahead

The ring of
[The break key and keys typed ahead](#the-break-key-and-keys-typed-ahead)
is BASIC's, and the monitor's `con_getline`, entry 32, reads the
console itself (`getline_wait` of `monitor/monitor.nasm`). So the keys
that the break poll took would be lost at `INPUT` and at `READY.`.
BASIC cannot read the line itself either: the scrollback's keys and
TAB's completion are routines of the monitor with no entries,
`hist_up`, `hist_down`, `hist_leave`, and `complete`.

`V2.3.1` adds three entries over those routines, in table 1.7, after
entry 37, the monitor's version text (#153):

| Entry | What it gives | Its routine today |
|---|---|---|
| `con_key` | A byte of the console, with a wait or without, and the network kept going meanwhile | `getline_wait` |
| `scr_back` | The scrollback: some rows back or forward, or the screen again | `hist_up`, `hist_down`, and `hist_leave` |
| `fs_complete` | TAB's completion of a file's name, on a line of the caller's | `complete` |

`V2.4` adds entry 41, `scr_links`, in table 1.8, for the editor of
stage 7 ([The screen editor](#the-screen-editor)), and `V3.1` the
entries 42 and 43, `fs_seek` and `fs_size`, in table 1.9, for the
file statements `SEEK#` and `LOF` of #180. `V3.3.1` adds the entries
44 and 45, `fs_chdir` and `fs_cwd`, in table 1.11, for `CD` and
`DIR`'s header (#217): the current folder is the monitor's, as its
`path` walks it before each name, so the statements of files follow
it with no change of their own, and BASIC has `CD` alone, 55 words.
`LOAD` and `RUN` of a program by a path call `fs_chdir` too, once the
file is open, so that the program's folder is the current one (#218),
24 words.

BASIC then reads its line with a routine of its own, the ring first,
and `con_getline` stays for the programs. The break poll is `con_key`
without a wait, so a long `RUN` keeps the network going too, as
BASIC's wait for a line does today. The names of the entries are not
final.

### Stage 3: the size of BASIC's RAM

Before `V2.3.1`, the monitor had the size of BASIC's own RAM in three
places: `MOVE SP, STACK` in `mon_reset` and in `mon_exit`, and
`VARS_WORDS` in `bin_line`, for the end of a program's RAM. That RAM was to grow from
2K words to 4K, as it did for the sound (#178, [The memory](#the-memory)). The monitor's pushes at
`mon_exit` would then land in it, and `bin_line` would write a file's
words there. So the growth would change the monitor, and need a
bitstream.

`V2.3.1` puts the words of BASIC's own RAM in a word of the header of
BASIC's image ([BASIC_ROM.md](BASIC_ROM.md#the-image)). The monitor
takes SP and the end of a program's RAM from it, 1024 to 8192 words, and the header's
version of the RAM's layout then covers the monitor's own RAM alone,
from `0xFFFFF000`. `nicemon.py load --monitor` takes BASIC's from the word
too, and has the monitor's as `MON_VARS`.

The rest of stage 3 is BASIC's own. `HIMEM` works with `bin_line` as
it is: its counts have the lowest address written, so BASIC knows
after a load whether a word went below the top.

### The later stages

These were looked at, and not checked as the stages 2 and 3 were:

- **Stage 7, the editor**, changes the monitor as it is designed:
  `mon_putc` and `scr_cls` keep the word of the rows that go on, and
  the entry `scr_links` gives it to BASIC
  ([The screen editor](#the-screen-editor)). `V2.3.1` does not have
  that (decided on 2026-11-18), so the editor comes in a release with
  a bitstream, `V2.4` (decided on 2026-11-20). It uses the three
  entries above too.
- **The stages 4 to 6 and 8 to 10** show nothing that they need of
  the monitor.
- **The console's interrupt (#104) and RESTORE's NMI (#110)** will
  not come, as nice_cpu V3.0 has no interrupts
  ([The break key and keys typed ahead](#the-break-key-and-keys-typed-ahead)).

## The ROM's room

The words of each stage are guesses, and the measured words replace
them as the stages are written. The guesses in assembly share the
middle of the guess for the whole list, 10500 words, by the guesses
in C that the note had before 2026-11-16:

| Stage | Words, guessed | In all |
|---|---:|---:|
| 1. The shell in C, less the main loop it replaces, measured | 961 | 961 |
| 2. The port of the shell, measured | -1325 | -364 |
| 2. Numbers, measured | 1383 | 1019 |
| 3. Programs, measured | 2545 | 3564 |
| 4. Files, measured | 459 | 4023 |
| 5. Strings, measured | 1762 | 5785 |
| 6. Functions, measured | 113 | 5898 |
| 7. The editor and its statements, measured | 1071 | 6969 |
| 8. Structure, measured | 1626 | 8595 |
| 9. Errors, measured | 398 | 8993 |
| 10. The machine, measured | 438 | 9431 |
| 11. The sound's stage 1, measured | 511 | 9942 |
| 12. The sound's stage 2, measured | 599 | 10541 |
| 13. The sound's stage 3, measured | 630 | 11171 |
| 14. The sound's stage 4, measured | 246 | 11417 |
| 15. The sound's stage 5, measured | 378 | 11795 |
| 16. Data files, #180, measured | 714 | 12509 |
| 17. `SEEK#` and `LOF(N)`, #180, measured | 80 | 12589 |

Stage 7 is BASIC's image 1021 words larger, from 9496 to 10517, with
the old line input that it replaced, and the monitor's 50 of
`scr_links` (measured 2026-11-20). Stage 6 is 113 words more, from
10663 to 10776, of which 13 are the keywords' text, and leaves 9704
free (measured 2026-11-20). Stage 5 is 1762 words more, from 10776
to 12538, where 1900 were guessed, of which 88 are the keywords' and
the help's text, and leaves 7942 free (measured 2026-11-20). Of
stage 8, `ON` and `DEF FN` on one line are 403 words more, from 12543
to 12946, of which 44 are the keywords', the help's, and the message's
text, and leave 7534 free (measured 2026-11-20). `DO`, `LOOP`, `EXIT`,
and the block `IF` are 524 words more, to 13470, of which 114 are the
keywords', the help's, and the messages' text, and leave 7010 free
(measured 2026-11-20). `PROC`, `FN` over lines, and `LOCAL` are 699
words more, to 14169, of which about 90 are the keywords', the help's,
and the messages' text, and leave 6311 free (measured 2026-11-20).
With `SAVE` and `BSAVE` to a TFTP server (#155) and the fixes of
`V2.4.1`, the image is 14573 words, and 5907 are free (measured
2026-11-21). Stage 10 is 438 words more, to 15011, of which 120 are the
keywords' and the help's text, and leaves 5469 free (measured
2026-11-21).
Stage 9 is 398 words more, to 15409, of which 71 are the keywords',
the help's, and the message's text, and leaves 5071 free
(measured 2026-11-21).
The indent and the colors of `LIST`, with `LISTO` (#174), are 749
words more, from 16898 to 17647, of which 23 are the keyword's and the
help's text, and leave 2833 free (measured 2026-11-24).
The sound's stage 1 (#178) is 511 words more, from 13829 to 14340, of
which 74 are the keywords', the help's, and the message's text, and
leaves 6140 free (measured 2026-12-01), where the issue guessed 400.
The sound's stage 2 is 599 words more, to 14939, of which 260 are the
ten instruments and about 40 the keywords' and the help's text, and
leaves 5541 free (measured 2026-12-01), where the issue guessed 450.
The sound's stage 3 is 630 words more, to 15569, of which 72 are the
keywords' and the help's text, and leaves 4911 free (measured
2026-12-01), where the issue guessed 900.
The sound's stage 4 is 246 words more, to 15815, of which 56 are the
keywords', the help's, and the message's text, and leaves 4665 free
(measured 2026-12-01), where the issue guessed 250.
The sound's stage 5 is 378 words more, to 16193, of which 26 are the
help's and the messages' text, and leaves 4287 free (measured
2026-12-01), where the issue guessed 500.
The data files of #180 are 714 words more, from 16195 to 16909, of
which 520 are `basic_file.nasm`, and leave 3571 free (measured
2026-12-01). `SEEK#` and `LOF(N)` are 80 more, to 16989, and leave
3491 free (measured 2026-12-01).
V3.2 moves BASIC's image to `0x2800`, 2048 words more
([#198](https://github.com/MJoergen/NiceMonMEGA65/issues/198)). HELP
then writes the blanks before a line's text itself, up to column 20,
so its texts keep two blanks alone: 147 words of text fewer, and 23 of
code more. The image is 16871 words, and leaves 5657 free, and the
monitor 1757 (measured 2026-12-03). After each release BASIC keeps
about 1000 words free, so that its fixes do not wait for room.
#195, the loops of `PLAY`, `RPLAY`'s count, and the four effects, is
205 words more, of which 104 are the effects' voices, and leaves 4721
free (measured 2026-12-03).
#187, the cursor keys as vim's, is 204 words more, and leaves 4517
free (measured 2026-12-03).
The debugger's stage 1, #200, is 220 words more, where 150 were
guessed, and leaves 3637 free, and its stage 2, `VARS`, 158 more, and
leaves 3479 free, and its stage 3, `WHERE`, 129 more, and leaves 3350
free, and its stage 4, `BREAK`, 168 more, and leaves 3182 free
(measured 2026-12-08).
`FIND` and `CHANGE`, #162, are 402 words more, of which 44 are the
keywords', the help's, and the question's text, and leave 2780 free
(measured 2026-12-09).
The fixes of the mark's bar, of a typed line's frames, and of
`RENUMBER`'s breakpoints are 67 words more, and leave 2713 free
(measured 2026-12-10).
`MIN`, `MAX`, `FRAC`, and `FRE`, the first of #206, are 26 words
more, where 56 were guessed, and leave 2687 free (measured
2026-12-11). The strings of #206, `STRING$`, `UPPER$`, `LOWER$`,
`TRIM$`, and `STR$(X, W, D)`, are 279 words more, where 185 were
guessed: 166 of `basic_str.nasm`, 85 of `put_fix` and the tokens,
and 28 of `basic.nasm`, the keywords and a line of `HELP`. They leave 2408
free (measured 2026-12-11). The statements of #206, `GETKEY`,
`SWAP`, `+=`, and `-=`, are 283 words more, where 180 were guessed:
115 of `basic_expr.nasm`, 80 of `basic_str.nasm`, 31 of
`basic_prog.nasm`, and 57 of `basic.nasm`, the keywords and three
lines of `HELP`. An assignment with `=` takes the steps it took before,
as `+=` and `-=` branch off after its test of the `=`, and the
tokenizer makes the variable of `V += X` in a line typed, as it makes
that of `V = X`. They leave 2125 free (measured 2026-12-11).
`0b` and `BIN$`, and `POINTER`, the last of #206, are 137 words more,
where 120 were guessed, and leave 1988 free (measured 2026-12-11). #206
is 725 words in all, where 541 were guessed.
The packed text of `REM` and `DATA`, #209, is 51 words more, and
leaves 1937 free. TCP, #207, is 487 words more, and leaves 1450 free
(measured 2026-12-11). The graphics modes, #204, are 331 words more,
where about 300 were guessed: 236 of `basic_mach.nasm`, 87 of
`basic.nasm`, the keywords and four lines of `HELP`, and 8 of the
calls at the stops. They leave 1116 free (measured 2026-12-12).
The half of `STR$`'s last decimal by `XMUL` is 24 words more, and
leaves 1092 free (measured 2026-12-12).
The one-word forms of an instruction with the constant 1, `DEC x, y`
for `SUB x, y, 1`, `ONE x` for `MOVE x, 1`, and `MOVE Rx++, y` for
`ADD Rx, y, 1` without `[M]`, are 391 words fewer in BASIC's image,
from 21510 to 21119, and 157 fewer in the monitor's, from 8537 to
8380. They take the steps and set the flags of the forms they replace,
and leave BASIC 1409 words free, and the monitor 1860 (measured
2026-12-12).
An image joined the files that it shares with programs whole, and so
had routines that it never calls. Each now joins its part of
`mon.nasm`, the names of the entries and the stub `_mon_putc` without
the other stubs, 47 words, and BASIC `monlib.nasm` without `_io_gets`,
98 words, as it reads a line with an editor of its own, less the 4 of
the text that takes a character off the screen, now its `S_RUB`.
`puts_crlf`, `rest_blank`, and two texts, which BASIC alone uses, went
from `common.nasm` to `basic_cmd.nasm`, 10 words fewer in the monitor.
BASIC's image is 141 words smaller, 20978, and the monitor's 57, 8323,
which leaves BASIC 1550 words free, and the monitor 1917 (measured
2026-12-12).
The lines of `HELP` were the largest text of the image: 143 lines of
8961 characters, packed four a word in 2361 words, and a table of 144
words with the address of each. They are now `basic/help.txt`, which
`tools/basic_help.py` encodes by pairs, as [basic/README.md](../basic/README.md#building)
tells: 4956 bytes with their 160 pairs, 1319 words, one after the
other with no table. `help_lines` and `help_code` decode a line into
80 words of the stack, 33 words of code, less the 18 that the walks
of the table took. BASIC's image is 1171 words smaller, 19807, and
leaves 2721 free (measured 2026-12-12). A Syntax error in a statement
decodes every line to find those of its keyword, about 88000 steps
more than the walk of the table took, which the tests of the sound
show as 88 ms of silence at a microsecond a step, and which is one
to three milliseconds on a board.
The sections of `LIST` and `RENUMBER`, #221, are 66 words more, where
50 to 70 were guessed, to 19952. An `ENDPROC` after an `IF`, which
`LIST` no longer takes for the end of a procedure, is 10 words, to
19962, and leaves 2566 free (measured 2026-12-13).
The first stage of `COMPILE`, #219, the functions on one line, is 318
words more, where 400 to 500 were guessed: 262 of `basic_comp.nasm`, 17
of `VARS`, 13 of the call, 12 of the sweep, 11 of `HELP`, and 3 of the
keyword and the error. It leaves 2248 free (measured 2026-12-13).
Its stage 2, the functions over lines, is 446 words more, where 450 to
600 were guessed: 435 of `basic_comp.nasm`, 11 of the call and the FN
frame, and 2 that set the parameters back after a break, less 2 of
`HELP`. It leaves 1802 free (measured 2026-12-13).
Its stage 3, #222, `FOR`, `GOTO`, `POKE`, the elements of arrays, and the
calls, is 472 words more, where 300 to 450 were guessed: 458 of
`basic_comp.nasm`, 12 of the routines that `FOR` and the arrays now share
with the code, and 2 that take a word off the FPU's stack. It leaves
1330 free (measured 2026-12-13).
The faster code of #223 leaves 657 free
([The compiler](#the-compiler)), and `WADD`, `ROR`, `SCROLL`, and
`RINSTR`, #224 and #226, take 260 words, and `FRAMELINE`, #228, 47.
With the program at `0x10000` on 64K words, #212, which V4.0 moved
to `0x40000`, #238, and the linear `LOAD`, #234, BASIC's image is
22258 words, and leaves 270 free.
Two lines of `HELP` for the functions of numbers take 30 words more,
and leave 240 free (measured 2026-12-15), as the table of
[basic/README.md](../basic/README.md#its-words) has it.
Three words of ten of BASIC's code were constant words, 4827, and the
quick instructions of nice_cpu `V3.5`, a constant inside the instruction
word ([nice_cpu#252](https://github.com/MJoergen/nice_cpu/issues/252)),
saved 2679 of them, where about 2700 were guessed, with no change to the
sources (#232). The quick instructions in `DIS` take 132 words, so
BASIC's image is 19741 words, and leaves 2787 free (measured
2026-12-16).
The procedures of `COMPILE`, with `LOCAL`, #231, are 126 words more,
where 80 to 150 were guessed: 102 of `basic_comp.nasm`, 22 of the call
and of `LOCAL`, and 2 of `HELP`. They leave 2661 free (measured
2026-12-16).
`PACK` and `UNPACK$`, #225, are 58 words more: 43 of `basic_str.nasm`,
10 of `HELP`, and 5 of the keywords and their tokens. They leave 2499
free (measured 2026-12-16).
`WINDOW`, #227, is 196 words more, where about 150 were guessed. It
leaves 2303 free (measured 2026-12-16).

Stage 1 was `basic.c`, 1510 words, and `basic.nasm`, 624, of which 431
were its packed texts, the help among them, less 1032 words that left
`monitor_cmd.nasm` and 141 that left the other files.
The port of stage 1 to assembly (#115) made `basic.nasm` 821 words, of
which 440 are its texts, the help, the keywords, and the ops among them.
With `basic.c` it was 2134. The C code's start and its initial values
are 8 words shorter, and the clock 4, without the stubs, so the monitor
went from 22611 words to 21286, 1325 fewer (measured 2026-11-16).

The ROM had 13455 words free without the demo, which left it in V2.1
(#129). #111, the network for programs, leaves 9757 of them, #131,
the texts packed, 11876, and `time ntp` (#127) 10952 (measured
2026-11-14), TAB's completion of names (#137) 10167, and the shell
of stage 1 (#112) 9206 (both measured 2026-11-15), the clock in
assembly (#148) 10157, the shell in assembly (#115) 11482, and FAT32
in assembly, with the C code's support out of the ROM and an
immediate 0 read from R0 (#149), 18903 (all measured 2026-11-16). In
C, at 7 words a line, the stages 2 and 3 alone were guessed at 8800
words, so C would have filled the ROM at stage 3. That is why BASIC is
assembly from stage 2 on.

Since #152 the ROM is two images. Up to V2.3.1 BASIC's was
`0x4000`–`0x7FFF`, 16384 words, and the figures of the stages 1 to 4
are of that layout. Stage 1 fills 5067 of them, with its own copies of
`common.nasm`, `monlib.nasm`, and `mon.nasm`, 593 words, and leaves
11317 free; the monitor's image is 9542 words, with 6842 free below
`0x4000` (measured 2026-11-18). Stage 2 fills 1383 words more, 6450,
and leaves 9934 free (measured 2026-11-18). Stage 3 fills 2545 words
more, 9026, where 2100 were guessed, and leaves 7358 free (measured
2026-11-18). Stage 4 fills 459 words more, 9485, where 400 were
guessed, and leaves 6899 free (measured 2026-11-18). The list after
stage 4 is guessed at 6600 words in the table above, which fits, with
little to spare.
The split is one constant, `BASIC_BASE` of `monitor/common.nasm`, and
`G_ROM_BASIC` of `src/nicemon.vhd` for the FPGA. As the stages 3 and
4 came in 15 to 21% above their guesses, V2.4 moves it to `0x3000`
(decided on 2026-11-20): BASIC's image has 20480 words, with 10986
free after stage 4, and the monitor 1690 free (measured 2026-11-20).
That changes the FPGA, so it needs a release with a bitstream
([BASIC_ROM.md](BASIC_ROM.md#basics-part-from-0x3000)).
V3.2 moves it again, to `0x2800`
([#198](https://github.com/MJoergen/NiceMonMEGA65/issues/198)), as
the BASIC issues of V3.2 were guessed at 2000 to 3100 words, with
3485 free: BASIC's image has 22528 words, and the monitor 1757 free
(measured 2026-12-03)
([BASIC_ROM.md](BASIC_ROM.md#basics-part-from-0x2800)).

In assembly, the whole list is guessed at 9000 to 12000 words, which
fits what is free:

- The guess is from Microsoft's 9 KB for the 6502, and a list about
  twice as long, less the 1000 words of float routines that
  nice_cpu#161 estimates the FPU to save.
- **What gave room**: FAT32 in assembly (#149), 7421 words with the
  C code's support. BASIC's keywords and messages are packed from the
  start.
- **Not a larger ROM.** A second ROM would fit the MEGA65's block RAM
  but not the Nexys4DDR's, and the core's timing margin is small.

## Releases

A tag names the nice_cpu tag it pins ([RELEASE.md](RELEASE.md)), so
the stages have no version of their own: each ships in the release
that is open when it is done.

- **Every stage from 2 on needs the FPU**, which nice_cpu `V2.2` has,
  in `niceemu` and in `fpu.vhd`, and every board has since #136.
- **Stage 1 was in `V2.2.1`**, #112, with the port of the shell,
  #115.
- **`V2.3.1` has no stage.** It has BASIC's image on a card (#153),
  and what stage 3 needs of the monitor
  ([What the stages need of the monitor](#what-the-stages-need-of-the-monitor)),
  so that the stages after it need no bitstream.
- **The stages 2 and 3, #113 and #114, go to `V2.3.2`**, with #54,
  #60, and #62 (decided on 2026-11-18). Neither changes the monitor,
  so it can be a release of BASIC alone: `BASIC-V2.3.2.ROM` for the
  card, with the bitstreams and the core files of `V2.3.1`. Stage 4,
  which ends #60, comes with them, and needs nothing new of the
  monitor either.
- **`V2.4` has the stages 6 and 7**, #117 and #118, and `BASIC_BASE`
  at `0x3000` (decided on 2026-11-20). The editor changes `mon_putc`,
  and the move changes the FPGA, and `V2.4` has a bitstream in any
  case, as it bumps nice_cpu. Stage 6 is small, and the FPU's
  functions that it needs are in nice_cpu's `V2.4`.
- **`V2.4.1` has the stages 5 and 8**, #116 and #119 (decided on
  2026-11-21; on 2026-11-20 the stages 9 and 10 were to come with
  them). Stage 8 came after stage 5, for an `FN` of a string. Neither
  needs anything new of the monitor, so `BASIC-V2.4.1.ROM` loads on a
  core of `V2.4` too. The release has bitstreams of its own all the
  same, as its monitor changed: `scr_moveto` and the end of a program
  forget a wrap, which the monitor of `V2.4` does not.
- **The stages 9 and 10**, #120 and #121, go to `V2.5` (decided on
  2026-11-21). Stage 9 comes after stage 8, as `RESUME` keeps the
  frames that stage 8 adds. Stage 10 was written first. Neither
  changes the monitor.
- **A stage that changes the monitor waits for a release with a
  bitstream.** Stage 7, the editor, is the first.
- **#111 and BASIC share the ROM.** #111 is in V2.1, and
  [The ROM's room](#the-roms-room) has its words.

## Open questions

1. ~~**The digits of `PRINT`**.~~ Settled on 2026-11-16: the FPU's
   15, as `%.15G` writes them ([Numbers](#numbers)).
2. ~~**The names** of the statements of
   [The main loop](#the-main-loop).~~ Settled on 2026-11-15
   ([Decisions](#decisions)): `LOAD` by the name, TFTP as its second
   argument, and `HIMEM`. The names of stage 10 come with it.
3. ~~**The editor's place**.~~ Settled on 2026-11-20: stage 7 goes
   to `V2.4`, before stage 5, as it changes `mon_putc` and `V2.4` has
   a bitstream ([Releases](#releases)).
4. ~~**`PROC` and `FN`**.~~ Settled on 2026-11-20: as BBC BASIC
   writes them, `DEF PROCname` and `PROCname`, `DEF FNname` and
   `FNname`, so a variable's name cannot start with `PROC` or `FN`.
5. ~~**Reserved names**, #160.~~ Settled on 2026-11-21: none are
   reserved, and a new keyword is a break that its release's notes
   list ([Decisions](#decisions)).
6. ~~**The digits of a constant**, so that `LIST` gives the program
   back.~~ Settled on 2026-11-18: the token of a constant keeps its
   digits beside the double ([Lines and tokens](#lines-and-tokens)), as
   stage 2 tokenizes ([Decisions](#decisions)).
7. ~~**`A%`**, #161.~~ Settled on 2026-11-21: for every variable,
   an element of a `%` array one word, a signed 32-bit integer, and a
   value rounded toward zero, with `Illegal quantity` outside the
   range ([Numbers](#numbers)).
8. ~~**When the stages start.**~~ Settled: the FPU was there in
   nice_cpu `V2.2` before stage 2 started.
