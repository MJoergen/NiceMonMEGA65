# The TLS image

The TLS image is the third image of the ROM, at `0x8000`, after the
monitor's and BASIC's. It holds a TLS 1.3 client, for HTTPS, and the
pieces that the client is built of. Only the MEGA65's ROM has it: the
Nexys4DDR's ROM ends at `0x7FFF`. [doc/TLS.md](../doc/TLS.md) has its
design and its stages.

A program reaches it through the monitor's entries 46 to 58
([monitor/README.md](../monitor/README.md#the-dispatch-table)). Each
entry fails with `MON_E_NOTLS` on a board without the image.

## The pieces

The image's entries 51 to 58 are the pieces that the client is built
of, which a program may call on its own
([monitor/README.md](../monitor/README.md#tls) has their buffers and
blocks). Each piece is a file, and its routines keep R7 to R12, as the
entries do:

| File | What it has | Steps |
|---|---|---|
| `tls_sha.nasm` | SHA-256 of FIPS 180-4 | Some 53 a byte, and 3.7K to end |
| `tls_hmac.nasm` | HMAC-SHA256 of RFC 2104, HKDF of RFC 5869 | Those of SHA-256 |
| `tls_aead.nasm` | ChaCha20, Poly1305, and their AEAD, of RFC 8439 | Some 26 a byte |
| `tls_bn.nasm` | The product of two numbers of many words, on the MPU | |
| `tls_x25519.nasm` | X25519 of RFC 7748, and its field mod 2^255 - 19 | Some 2.9M a call |
| `tls_rsa.nasm` | RSA's check with SHA-256, PKCS#1 v1.5 and PSS, by Montgomery's products | Some 1.8M at 2048 bits, 7.5M at 4096 |
| `tls_rand.nasm` | `random_fill` | Some 32K for 8 words |

A step is an instruction of niceemu, and a cycle or more on the board.
X25519 takes no jump that depends on a secret, and neither do
Poly1305's last step and the AEAD's check of a tag. RSA's check has
no secret.

## Build and tests

    make            # build/tls_image.bin, which make build/rom.bin at the top joins
    make test       # the layout of the sources, and the tests in niceemu (some 20 s)
    make slow       # X25519's 1000 iterations of RFC 7748 §5.2 (some 100 s)

The image is `tls.nasm`, then the pieces, `tls_lib.nasm` to
`tls_rand.nasm`, then its copies of the monitor's `common.nasm` and of
its parts of `monlib.nasm` and `mon.nasm`, and `tls_end.nasm`, whose
label ends it. `../rom.mk` joins it into `build/rom.bin` and
`build/rom_test.bin`, and leaves it out of `build/rom_32k.bin` and
`build/rom_test_32k.bin`, the ROMs of 32K words for the Nexys4DDR's
tests.

The tests are:

- `test/entries.nasm`, a program at `0x40000` under the ROM, which calls
  each entry through the dispatch table with a vector of its standard,
  and `test/tls_c.c` the same from C, with `mon.h` and the stubs of
  `mon_c.nasm` (it needs clang).
- `test/gate.nasm` under the ROM without the image, where each entry
  gives `MON_E_NOTLS`.
- The units of the pieces, which `test/vectors.py` writes into `build/`:
  a program for each, `sha`, `hmac`, `aead`, `bn`, `x25519`, `random`,
  `rsa2048`, and `rsa4096`, joined with the pieces and run in niceemu
  with no ROM, and the lines that it must print. The answers come from
  the standards, from Python's `hashlib`, `hmac`, and integers, and from
  `test/vectors/*.json`, a subset of Wycheproof's vectors
  (github.com/C2SP/wycheproof, under the Apache License 2.0), with the
  results they give: each valid case passes, and each invalid one fails.
- `test/random_board.py`, on a MEGA65 over the link, writes the ROM,
  runs `random_fill` for 1 MB, and prints `ent`'s statistics of its
  bytes. On the R6 on 2026-12-18, 65536 words took 4.7 s, and 1 MB
  gave an entropy of 7.99982 bits a byte, a chi-square of 258.8, a
  mean of 127.47, pi 0.13% off, and a serial correlation of -0.0028,
  and 4 MB a chi-square of 278.7 and a serial correlation of 0.0003.

## Its words

The image's words, by the source they come from, which `make romsize`
at the top writes:

<!-- romsize tls -->
| Source | What it is | Words | Text |
|---|---|---:|---:|
| `tls.nasm` | The header, the vectors, and the TLS area | 43 | 0 |
| `tls_lib.nasm` | The MPU's names and the word addresses of the entries | 9 | 0 |
| `tls_sha.nasm` | SHA-256 | 450 | 0 |
| `tls_hmac.nasm` | HMAC-SHA256 and HKDF | 170 | 0 |
| `tls_aead.nasm` | ChaCha20, Poly1305, and their AEAD | 783 | 0 |
| `tls_bn.nasm` | The products of numbers of many words | 57 | 0 |
| `tls_x25519.nasm` | X25519 and its field | 421 | 0 |
| `tls_rsa.nasm` | RSA's check of a signature, PKCS#1 v1.5 and PSS | 531 | 0 |
| `tls_rand.nasm` | `random_fill` | 61 | 0 |
| `common.nasm` | What the images share: texts, IP addresses, and dates | 152 | 3 |
| `monlib.nasm` | The routines that programs join, in BASIC's image without `_io_gets` | 87 | 0 |
| `mon.nasm` | Of the stubs of the entries, that of `mon_putc` alone | 1 | 0 |
| `tls_end.nasm` | The label of the image's end | 0 | 0 |
| In all | | 2765 | 3 |
<!-- /romsize tls -->
