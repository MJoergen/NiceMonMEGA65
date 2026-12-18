# The TLS image

The TLS image is the third image of the ROM, at `0x8000`, after the
monitor's and BASIC's. It holds a TLS 1.3 client, for HTTPS, and the
pieces that the client is built of. Only the MEGA65's ROM has it: the
Nexys4DDR's ROM ends at `0x7FFF`. [doc/TLS.md](../doc/TLS.md) has its
design and its stages.

A program reaches it through the monitor's entries 46 to 58
([monitor/README.md](../monitor/README.md#the-dispatch-table)). Each
entry fails with `MON_E_NOTLS` on a board without the image.

## Build and tests

    make            # build/tls_image.bin, which make build/rom.bin at the top joins
    make test       # the layout of the sources, and the tests in niceemu

The image is `tls.nasm`, then its copies of the monitor's `common.nasm`
and of its parts of `monlib.nasm` and `mon.nasm`, and `tls_end.nasm`,
whose label ends it. `../rom.mk` joins it into `build/rom.bin` and
`build/rom_test.bin`, and leaves it out of `build/rom_32k.bin` and
`build/rom_test_32k.bin`, the ROMs of 32K words for the Nexys4DDR's
tests.

## Its words

The image's words, by the source they come from, which `make romsize`
at the top writes:

<!-- romsize tls -->
| Source | What it is | Words | Text |
|---|---|---:|---:|
| `tls.nasm` | The header, the vectors, and the TLS area | 43 | 0 |
| `common.nasm` | What the images share: texts, IP addresses, and dates | 152 | 3 |
| `monlib.nasm` | The routines that programs join, in BASIC's image without `_io_gets` | 87 | 0 |
| `mon.nasm` | Of the stubs of the entries, that of `mon_putc` alone | 1 | 0 |
| `tls_end.nasm` | The label of the image's end | 0 | 0 |
| In all | | 283 | 3 |
<!-- /romsize tls -->
