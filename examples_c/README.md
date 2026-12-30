# The examples in C

Programs in C for the NICE CPU. C reaches the CPU through WebAssembly:
clang compiles the program to a wasm module, nice_cpu's translator,
`nicewasm`, turns that into NICE assembly, and nice_cpu's assembler,
`niceasm`, assembles it with the start-up code and the runtime library
into a `.bin` file. The examples in BASIC are in
[examples_basic/](../examples_basic/README.md), and those in NICE
assembly in [examples_nasm/](../examples_nasm/README.md).

| Program | What it does |
|---|---|
| `primes.c` | Asks for a limit, counts the primes up to it, and prints how many cycles and instructions that took, until it reads 0. It runs on its own, from address 0. |
| `bench.bin`, `bench_win.bin` | nice_cpu's benchmark, `nice_cpu/bench/bench.c`, which `make hwtest` runs. It runs on its own, from address 0 ([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)). |
| `weather.c`, `weather_parse.c` | A weather display on the screen, which fetches the weather from wttr.in over the board's Ethernet port ([The weather display](#the-weather-display), below). It runs under the monitor, at `0x40000`. |

## The tools

The build needs:

- clang with the wasm32 target, `wasm-ld`, and `llvm-ar`. On Debian and
  Ubuntu, they are the `clang`, `lld`, and `llvm` packages.
- Python 3, for nice_cpu's translator and assembler.
- The nice_cpu submodule, checked out with
  `git submodule update --init`. Its C library,
  `nice_cpu/runtime/libc/libc.a`, is built on the way.

To run a program in the emulator, build `niceemu` once:

    make -C nice_cpu/emulator build

`make -C nice_cpu/emulator window` builds it with the window of
`--window` instead, which shows the screen and plays the sound.

## Building

    make -C examples_c

builds `primes.bin`, `bench.bin`, `bench_win.bin`, and `weather.bin` in
`examples_c/build/`. `make examples` at the top does that too, with
the examples of `examples_nasm/`, and gathers the `.bin` files with the
`.bas` files of `examples_basic/` in `build/examples/`, the folder that
`make tftpd` serves and the release zips. `make -C examples_c clean`
removes the build.

The Makefile runs the steps one at a time, so that `bench.bin` is laid
out as in nice_cpu's own testbench, and
[CONTRIBUTING.md](../CONTRIBUTING.md#the-examples) lists them. For a
program of your own, `nicebuild.py` does all the steps in one command.
A program on its own, at address 0, such as `primes.c`:

    nice_cpu/translator/nicebuild.py -o primes.bin examples_c/primes.c

A program under the monitor, at `0x40000`, which calls the monitor's
routines through `monitor/mon.h`, such as `weather.c`:

    nice_cpu/translator/nicebuild.py --monitor -O z \
        --byte-windows --trust-alignment \
        --asm monitor/mon.nasm --asm monitor/mon_c.nasm -I monitor \
        -o weather.bin examples_c/weather.c examples_c/weather_parse.c

`mon.nasm` has the stubs of the monitor's routines, and `mon_c.nasm`
those of the routines that take a pointer, which turn a C pointer into
an address. `-O z` makes the program small enough for the Nexys4DDR's
memory, and `--byte-windows --trust-alignment` make each load and store
of a byte one instruction, through the byte windows of the board and
`niceemu` ([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)).

## Running

A program **on its own** starts at address 0, and has the whole
machine. `tools/nicemon.py` loads it into the board over the debug
link, on the board's Ethernet port or its serial port, and hides the
ROM ([tools/README.md](../tools/README.md#nicemonpy-load)). `primes.bin`
reads its limits from the link, so `nicemon.py mon` loads it, and
passes the terminal to it with `console`
([tools/README.md](../tools/README.md#running-a-c-program)):

    tools/nicemon.py mon --eth 192.168.1.65 examples_c/build/primes.bin
    dbg> go
    dbg> c

`bench.bin` reads no input, so `nicemon.py run` runs it, and prints
what it prints:

    tools/nicemon.py run --eth 192.168.1.65 examples_c/build/bench.bin
    make run FILE=examples_c/build/bench.bin ETH=192.168.1.65

`--port /dev/ttyUSB1`, or `PORT=/dev/ttyUSB1` for `make`, takes the
serial port in place of `--eth`. In the emulator, the input comes from
`-i`, here typed on stdin:

    printf '1000\r0\r' | \
        nice_cpu/emulator/zig-out/bin/niceemu -i - examples_c/build/primes.bin

A program **under the monitor** starts at `0x40000`, and the board's
monitor and BASIC load it. Copy `weather.bin` to the folder `NICE` of
the SD card, with a card reader or over the link:

    tools/nicemon.py sd --eth 192.168.1.65 put examples_c/build/weather.bin WEATHER.BIN

Then type `LOAD "WEATHER.BIN"` and `SYS 0x40000`, or `RUN
"WEATHER.BIN"`, at BASIC's `READY.`. `make tftpd` serves it from the PC
instead, for `LOAD "WEATHER.BIN", "IP"`
([monitor/README.md](../monitor/README.md#the-network)). From the PC,
`--monitor` loads it and runs it under the monitor in one step:

    tools/nicemon.py load --eth 192.168.1.65 --monitor examples_c/build/weather.bin
    make load FILE=examples_c/build/weather.bin ETH=192.168.1.65 ARGS=--monitor

`niceemu` has no ROM, so the ROM, built with `make rom`, is joined in
front of the program, and the input types `SYS 0x40000`
([doc/PROGRAMMING.md](../doc/PROGRAMMING.md#programs-under-the-monitor)).
`weather.bin` needs a network, which `niceemu` has only with
`--eth-udp`, so `make weathertest` runs it against a server of the
test.

## Testing

    make -C examples_c test

checks `weather_parse.c` on the host, with `cc` and the answers of
`test/*.http`. `make weathertest` at the top runs that, and then
`weather.bin` and `examples_basic/weather.bas` in `niceemu` against
`tools/lib/tcppeer.py`. `make hwtest` runs `primes.bin`, `bench.bin`,
and `bench_win.bin` on the board
([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)).

## Writing programs like these

- [doc/PROGRAMMING.md](../doc/PROGRAMMING.md) says how to write a
  program for the board: [a first program in C](../doc/PROGRAMMING.md#a-first-program-in-c),
  the [three levels](../doc/PROGRAMMING.md#three-levels) of the
  hardware, the ROM, and the libraries, and [C](../doc/PROGRAMMING.md#c)
  on the board, with its memory, the screen, the keyboard, the sound,
  and the network.
- [monitor/README.md](../monitor/README.md#programs) is the monitor
  for a program under it, with the
  [dispatch table](../monitor/README.md#the-dispatch-table) of its
  routines, which `monitor/mon.h` declares for C.
- nice_cpu's [runtime/README.md](https://github.com/MJoergen/nice_cpu/blob/main/runtime/README.md)
  is its C library and `nice.h`, the header of the devices, and its
  [translator/README.md](https://github.com/MJoergen/nice_cpu/blob/main/translator/README.md)
  says what of C and WebAssembly `nicewasm` and `nicebuild.py` take.
- [doc/SYSTEM.md](../doc/SYSTEM.md) is the board's address map, and
  [doc/EMULATOR.md](../doc/EMULATOR.md) the differences between the
  board and `niceemu`.

## The weather display

`weather.bin` shows the weather of a place, the date, and the time on the
screen, and fetches the weather again every 10 minutes. It can stay on
for days, as a display on a desk.

The weather comes from [wttr.in](https://wttr.in), a free weather service,
over HTTP, on the board's Ethernet port, or over HTTPS on the MEGA65,
with `https://` in the settings. The date and the time come
from the board's clock, which BASIC's `NTP` sets. The clock keeps
local time, so `NTP "", "+01:00"` sets it to Central European Time.
On the MEGA65 the clock keeps running when the power is off. On the
Nexys4DDR, set it after each reset. Without it, the screen shows
`--:--:--` and says so.

### Running it

1. Copy `weather.bin` to the folder `NICE` of the SD card. Each release
   has the file, and `make -C examples_c` builds it as
   `examples_c/build/weather.bin`.
2. Write the settings file `WEATHER.CFG` (below) into the same folder,
   or leave it out and type the place at the start.
3. On the board, at BASIC's `READY.`, type `LOAD "WEATHER.BIN"` and
   then `SYS 0x40000`.

The board needs a network with a DHCP server, the service that hands out
IP addresses, as most home routers have. When the board has no IP
address yet, the program asks for one by itself, as BASIC's `DHCP`
does, and so it does when the board has an address but no DNS server,
the service that turns the name `wttr.in` into an address.

The program needs the core of V4.0.2 or later, whose monitor has the
HTTP client that it calls
([monitor/README.md](../monitor/README.md#http)). On an older core it
says that it needs the dispatch table 1.15, and returns.

| Key | What it does |
|---|---|
| R | Fetches the weather now |
| Q | Returns to the monitor |

### The settings file

`WEATHER.CFG` is a text file with one setting a line. A `#` starts a
comment. For example:

    # The weather of Copenhagen, in degrees Celsius
    place Copenhagen
    units m

| Setting | What it is |
|---|---|
| `place NAME` | The place, such as `Copenhagen`, `New York`, or an airport's code, such as `CPH`. Without it, wttr.in guesses the place from the address that the request comes from. |
| `units m` or `units u` | Metric units (°C), or those of the USA (°F, and the wind in mph). Without it, wttr.in chooses the temperature's unit by the place. The wind is in m/s, unless the units are `u`. |
| `server [https://]NAME[:PORT]` | Another server than `wttr.in`, with port 80 unless one is given, or with `https://` before it 443, over TLS, on the MEGA65 alone. `server https://wttr.in` fetches from wttr.in with TLS. It must answer as wttr.in does (below). |

A line that the program does not understand is shown in red at the
start, and the other lines still count. The program reads the first
1024 bytes of the file. When the file is longer, it says so in red, and
only the whole lines in those bytes count.

### What the screen shows

The top row shows the server and the board's IP address. Under the large
clock and the date are the place, the weather, the temperature, the
wind, and the humidity. The arrow of the wind points the way the wind
blows. The line below them says how old the weather is. The digits of
the clock are glyphs that the program draws in the font RAM, 10×14 dots
for each digit, beside a copy of the character ROM. The colors are
orange, brown, and yellow with little blue, so that they are easy on
the eyes at night.

When a fetch fails, a red line says why, such as `Error -47, no answer
from the DNS server`, and when the next try is, a minute later. The
last weather stays on the screen until then. The numbers are the
monitor's error codes ([doc/PROGRAMMING.md](../doc/PROGRAMMING.md#the-monitors-error-codes)).
An answer of the server that is not the weather is shown too, such as
`HTTP status 500 location not found` for a place that wttr.in does not
know.

### When wttr.in changes

wttr.in is a service run by one person, and it may be slow or down at
times. If it ever sends the program to HTTPS, the program follows, on
the MEGA65, whose ROM has TLS. The clock must be set for it. On the
Nexys4DDR the red line then shows `Error -58, no TLS on this board`.

Another server, given with the `server` setting, gets the request

    GET /PLACE?format=%l|%C|%t|%w|%h HTTP/1.0

with `&m` or `&u` after the format when the settings have `units`, and
`&M` for the wind in m/s unless they have `units u`, and answers with
one line of five fields, separated by `|`, as wttr.in does:

    Copenhagen|Partly cloudy|+7°C|↙4m/s|87%

### Building and testing it

`weather.c` is the program: the screen, the keys, the fetch, and the
settings. `weather_parse.c` is the text: the settings, the URL, and
the answer, which `make -C examples_c test` checks on the host with the
answers in `test/`. `make weathertest` at the top runs that, and then
the whole program in the emulator against a server of the test
([CONTRIBUTING.md](../CONTRIBUTING.md#the-examples)).
[examples_basic/weather.bas](../examples_basic/README.md#the-weather-display-in-basic)
is the same display in BASIC.
