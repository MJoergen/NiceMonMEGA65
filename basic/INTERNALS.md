# BASIC's internals

How BASIC keeps a program in memory: the lines, their tokens, the
variables, and the strings. [README.md](README.md) is BASIC for those
who use it, and [doc/BASIC.md](../doc/BASIC.md) has the design and the
reasons for it. The authoritative list of the tokens is the header of
[basic_expr.nasm](basic_expr.nasm), and this file follows it.

- [The memory](#the-memory)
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
from `0x8000` up to `HIMEM`:

| From | What | Grows |
|---|---|---|
| `0x8000` | The program's lines, tokenized | Up, at an edit |
| `V_PEND` | The variables, the table of names | Up, as a program makes them |
| `V_VEND` | The data of the arrays, up to `V_AEND` | Up, at a `DIM` |
| | Free | |
| below the frames | The strings, the heap, from `V_STOP` down to `V_SBOT` | Down |
| below `HIMEM` | The frames of `FOR`, `GOSUB`, `PROC`, and `LOCAL`, 512 words | Within them |

The pointers are words of BASIC's own RAM, which is 4K words at
`0xFFFFE000`–`EFFF`, below the monitor's:

| Word | Address | What |
|---|---|---|
| `V_PEND` | `0xFFFFED58` | The end of the program, and the start of the variables |
| `V_VEND` | `0xFFFFED51` | The end of the variables, and the start of the arrays' data |
| `V_AEND` | `0xFFFFED65` | The end of the arrays' data |
| `V_SBOT` | `0xFFFFE849` | The bottom of the heap, the first word of its last block |
| `V_STOP` | `0xFFFFE84A` | The top of the heap |
| `V_HIMEM` | `0xFFFFED5B` | `HIMEM`, or 0 for the default |
| `V_TOK` | `0xFFFFECB0` | The tokens of the line being entered, 160 words |

An empty program writes no word at `0x8000`, so a `.bin` program
loaded there stays as it is after `NEW`.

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
| `K_HEX` | 3 | 0 | 1: a signed word, written in hex |
| `K_NUM` | 4 | The decimal exponent, in bits 15..0 | 4: the double, then 16 digits in BCD |
| `K_STR` | 5 | The length n | n + 1: the characters, one a word, and a 0 |
| `K_VAR` | 6 | The variable's offset from `V_PEND` | 0 |
| `K_OP` | 7 | Bit 23 for a division, the precedence in bits 22..16, and the FPU's command in bits 15..0 | 0 |
| `K_PUNCT` | 8 | The character: `(`, `)`, `,`, `;`, `:`, or `#` | 0 |
| `K_FN` | 9 | The function's FPU command, or a code of its own | 0 |
| `K_NOT` | 10 | `NOT`'s FPU command | 0 |
| `K_KW` | 11 | A statement: its index in bits 15..8, its ops in bits 7..0 | 0 |
| `K_PRT` | 12 | 0 for `TAB` and 1 for `SPC`, which only `PRINT` takes | 0 |
| `K_SEP` | 13 | Its number: `THEN` 0, `ELSE` 1, `TO` 2, `STEP` 3, `WHILE` 4, `UNTIL` 5, `OFF` 6, and `UDP`'s `OPEN` 7, `SEND` 8, and `CLOSE` 9 | 0 |
| `K_LINE` | 14 | The line number | 1: the address of the line, 0 until a jump finds it |
| `K_REM` | 15 | The length n | n + 1, as `K_STR` |
| `K_ARR` | 16 | The array's entry, as an offset from `V_PEND` | 0 |
| `K_SVAR` | 17 | A string variable, as `K_VAR` | 0 |
| `K_SARR` | 18 | An array of strings, as `K_ARR` | 0 |
| `K_SFN` | 19 | A function that gives a string, its index in `SFNS` | 0 |
| `K_SNUM` | 20 | A function of strings that gives a number, its index in `SNUMS` | 0 |
| `K_DATA` | 21 | The length n of `DATA`'s text | n + 1, as `K_STR` |
| `K_UFN` | 22 | A function of `DEF FN`, as `K_VAR` | 0 |
| `K_SFNU` | 23 | A function of `DEF FN` that gives a string, as `K_VAR` | 0 |
| `K_BLK` | 24 | 0 for the `THEN` that ends the line of a block `IF`, and 1 for the `ELSE` that starts one | 1: the line where the block goes on, 0 until a run finds it |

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
where they are, in the line, with no copy. `REM`'s text and `DATA`'s
text have the same layout, with the kinds `K_REM` and `K_DATA`.
`DATA`'s text goes to the end of the line, or to a colon that is not
in quotes.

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
`RCURSOR`, or `DIM`, so that a typo does not write over a program at
`0x8000`. Any other name with no entry is a `K_VAR` of `0xFFFFFF`,
an `Undefined variable` when it runs.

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
strings while an expression runs, with `0x80000000`. An assignment
keeps a new block as the variable's, and copies any other string, a
constant too, into a block.

The heap grows down from the frames to the end of the arrays. A block
is never freed. When the room runs out, one sweep goes down the heap
and moves each live block up, a block whose owner still points to it,
and sets its owner's address again. `CLR`, `RUN`, `NEW`, and `HIMEM`
empty the heap. An edit keeps it.

## LIST

`LIST` turns the tokens back into text. It writes the keywords in upper
case, the names from the table, the constants as `PRINT` writes them,
or as hex for `K_HEX`, and the digits of a `K_NUM`. It puts one blank
between two tokens, but before `)`, `,`, `;`, and `:`, after `(` and a
sign, and between a function or an array and its `(`. So the blanks
of a line as typed are not kept. `LISTO` adds an indent and colors,
which are computed and never stored.

## A worked example

### The loop of the README

The picture at the top of the project's [README](../README.md) is this
program, which times an empty loop of a million:

    10 START = TI
    20 FOR I = 1 TO 1000000
    30 NEXT I
    40 PRINT (TI - START) / 1000000; " SECONDS"

Typed at `READY.`, before `RUN`, it is these words. The words are what
`DUMP 0x8000, 51` shows in `niceemu`.

| Address | Word | What it is |
|---|---|---|
| `8000` | `00000006` | Line 10: its length, 6 words |
| `8001` | `0000000A` | Its number, 10 |
| `8002` | `06000000` | `K_VAR`, offset 0: `START` |
| `8003` | `0704021C` | `K_OP` `=`: precedence 4, `CMP 2` |
| `8004` | `09400000` | `K_FN` `0x400000`: `TI` |
| `8005` | `00000000` | The end of the line |
| `8006` | `00000009` | Line 20: 9 words |
| `8007` | `00000014` | 20 |
| `8008` | `0B002022` | `K_KW`, index `0x20`: `FOR`, with the ops `0x22` |
| `8009` | `06000005` | `K_VAR`, offset 5: `I` |
| `800A` | `0704021C` | `=` |
| `800B` | `01000001` | `K_SMALL` 1 |
| `800C` | `0D000002` | `K_SEP` 2: `TO` |
| `800D` | `010F4240` | `K_SMALL` 1000000, `0xF4240`, which fits 24 bits |
| `800E` | `00000000` | The end |
| `800F` | `00000005` | Line 30: 5 words |
| `8010` | `0000001E` | 30 |
| `8011` | `0B002122` | `K_KW`, index `0x21`: `NEXT` |
| `8012` | `06000005` | `I` |
| `8013` | `00000000` | The end |
| `8014` | `00000016` | Line 40: 22 words |
| `8015` | `00000028` | 40 |
| `8016` | `0B001922` | `K_KW`, index `0x19`: `PRINT` |
| `8017` | `08000028` | `K_PUNCT` `(` |
| `8018` | `09400000` | `TI` |
| `8019` | `07060011` | `K_OP` `-`: precedence 6, `SUB` |
| `801A` | `06000000` | `START` |
| `801B` | `08000029` | `)` |
| `801C` | `07870013` | `K_OP` `/`: divides, precedence 7, `DIV` |
| `801D` | `010F4240` | 1000000 |
| `801E` | `0800003B` | `;` |
| `801F` | `05000008` | `K_STR` of 8 characters |
| `8020`–`8027` | `00000020` … `00000053` | `" SECONDS"`, a character a word |
| `8028` | `00000000` | The string's 0 |
| `8029` | `00000000` | The end of the line, and of the program |
| `802A` | `00000000 FFFFFFFF` | `V_PEND`, offset 0: `START`'s double, never assigned |
| `802C` | `00000005` | Its name's length, 5 |
| `802D` | `52415453` | `STAR`, packed, `S` in bits 7..0 |
| `802E` | `00000054` | `T` |
| `802F` | `00000000 FFFFFFFF` | Offset 5: `I`'s double, never assigned |
| `8031` | `00000001` | Its name's length, 1 |
| `8032` | `00000049` | `I` |

`V_VEND` is `0x8033`. The program is 42 words, and its variables 9.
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
| `8000` | `00000014` | Line 10: 20 words |
| `8001` | `0000000A` | 10 |
| `8002` | `06000000` | `A` |
| `8003` | `0704021C` | `=` |
| `8004` | `04000000` | `K_NUM`, exponent 0 |
| `8005` | `00000000 40040000` | The double, 2.5 |
| `8007` | `00000000 25000000` | The digits, `2500000000000000`, times 10^(0 − 15) |
| `8009` | `0800003A` | `:` |
| `800A` | `06000004` | `B%`, offset 4 |
| `800B` | `0704021C` | `=` |
| `800C` | `02000000` | `K_WORD`, as 20000000 is more than `0xFFFFFF` |
| `800D` | `01312D00` | 20000000 |
| `800E` | `0800003A` | `:` |
| `800F` | `06000008` | `C`, offset 8 |
| `8010` | `0704021C` | `=` |
| `8011` | `03000000` | `K_HEX` |
| `8012` | `0000001F` | `0x1F` |
| `8013` | `00000000` | The end |
| `8014` | `00000008` | Line 20: 8 words |
| `8015` | `00000014` | 20 |
| `8016` | `0B001F22` | `K_KW`, index `0x1F`: `IF` |
| `8017` | `06000000` | `A` |
| `8018` | `0D000000` | `K_SEP` 0: `THEN` |
| `8019` | `0E000028` | `K_LINE` 40 |
| `801A` | `00008020` | The address of line 40, found by the run; 0 before it |
| `801B` | `00000000` | The end |
| `801C` | `00000004` | Line 30: 4 words |
| `801D` | `0000001E` | 30 |
| `801E` | `0B001622` | `K_KW`, index `0x16`: `STOP` |
| `801F` | `00000000` | The end |
| `8020` | `00000009` | Line 40: 9 words |
| `8021` | `00000028` | 40 |
| `8022` | `1100000C` | `K_SVAR`, offset 12: `A$` |
| `8023` | `0704021C` | `=` |
| `8024` | `05000002` | `K_STR` of 2 characters |
| `8025` | `00000048 00000049` | `HI` |
| `8027` | `00000000` | The string's 0 |
| `8028` | `00000000` | The end |
| `8029` | `00000000 40040000` | `V_PEND`, offset 0: `A`, 2.5 |
| `802B` | `00000001 00000041` | The length 1, and `A` |
| `802D` | `00000000 417312D0` | Offset 4: `B%`, 20000000 as a double |
| `802F` | `00000801 00000042` | The length 1 with `0x800` for `%`, and `B` |
| `8031` | `00000000 403F0000` | Offset 8: `C`, 31 |
| `8033` | `00000001 00000043` | The length 1, and `C` |
| `8035` | `0001D9FC 00000002` | Offset 12: `A$`, the address of its string and its length, 2 |
| `8037` | `00000201 00000041` | The length 1 with `0x200` for a string, and `A` |

`V_VEND` is `0x8039`. The assignment copied the constant `"HI"` into a
block of the heap, below the frames, at the top of the RAM:

| Address | Word | What it is |
|---|---|---|
| `1D9FC` | `00000048 00000049` | `HI` |
| `1D9FE` | `00000002` | The length |
| `1D9FF` | `0000000C` | The back word: the owner is the variable at offset 12, `A$` |

A constant too large for a word, as `1E300`, is a `K_NUM` too, with
the exponent `0x12C`, 300, and the digits `1000000000000000`.

## Looking for yourself

`DUMP` shows the words, as in the tables above. `PEEK` reads the
pointers:

    PRINT HEX$(PEEK(0xFFFFED58)), HEX$(PEEK(0xFFFFED51))

prints `V_PEND` and `V_VEND`. In `niceemu`, the program and the `DUMP`
typed as the input show the same words, with the ROM of the tests:

    printf '%s\r' '10 START = TI' 'DUMP 0x8000, 16' HALT > in.txt
    nice_cpu/emulator/zig-out/bin/niceemu -s -i in.txt build/rom_test.bin

The addresses of the heap differ on a board with less RAM, and with a
`HIMEM` that is not the default.
