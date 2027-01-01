# The TLS image

The TLS image is the third image of the ROM, at `0x8000`, after the
monitor's and BASIC's. It holds a TLS 1.3 client, for HTTPS, the
pieces that the client is built of, and an SSH server and an SSH client. Only the MEGA65's
ROM has it: the Nexys4DDR's ROM ends at `0x7FFF`.
[doc/TLS.md](../doc/TLS.md) has the design of the client, and
[doc/SSH.md](../doc/SSH.md) that of SSH. This folder also builds
`build/ssh.bin`, `SSH.BIN`, the SSH client alone for a program's RAM, which
is how the Nexys4DDR has it.

A program reaches it through the monitor's entries 46 to 72,
77, and 79
([monitor/README.md](../monitor/README.md#the-dispatch-table)), of which
63 to 69 are the SSH server's. The client's is `ssh_connect`, 77, and
64 to 69 serve both. Of these, `ssh_listen` reads the host key,
`ssh_state` goes on with the session, a step at each call, from the
handshake to the client's shell, `ssh_send` and `ssh_recv` carry its
bytes, `ssh_close` ends it, `ssh_info` gives the user's name and the
terminal's size, and `ssh_hostkey` the key's fingerprint. Each entry
fails with `MON_E_NOTLS` on a board without the image, but for those
that `SSH.BIN` has, once a program has loaded it
([monitor/README.md](../monitor/README.md#the-ssh-client)).

## The client

`tls_client.nasm` is the client of the entries 46 to 50: TLS 1.3 with
TLS_CHACHA20_POLY1305_SHA256 and X25519 alone, of RFC 8446. It keeps its
state and the record it reads in the TLS area, so one connection is open
at a time. The monitor calls the image's last vector, the reset, when it
closes the network, at the cold start and after a program, which frees
the area.

The client checks the server's certificates, as
[doc/TLS.md](../doc/TLS.md#the-certificates) has it: the way from the
leaf to a root that it trusts, each signature, the host's name, the
dates against the clock, so `tls_open` fails while the clock is not set,
and the uses of the keys: the leaf's `keyUsage` must allow signatures,
and the `extendedKeyUsage` of the leaf and of each CA, where it has one,
must allow a server.
`tls_x509.nasm` reads a certificate's fields. The roots that it trusts
are the anchors of the image and the card's:

- **The anchors** are the files of `roots/`, a root each in DER, which
  `roots.py` turns into the table `tc_roots` of `build/tls_roots.nasm`
  when the image is built. A root added there needs a new ROM.
- **The card's roots** are the files `*.DER` of the folder `NICE/ROOTS`,
  a root each in DER, of up to some 10 KB. The client reads them only
  when the anchors are not enough. A root of a PEM file becomes DER with
  `openssl x509 -in ROOT.pem -outform DER -out ROOT.DER`, and
  `tools/nicemon.py sd mkdir ROOTS` and `sd put ROOT.DER ROOTS/ROOT.DER`
  put it on the card over the link.

## The pieces

The image's entries 51 to 62 are the pieces that the client is built
of, and 70 to 72 and 79 those of SSH, which a program may call on its own
([monitor/README.md](../monitor/README.md#tls) has their buffers and
blocks). Each piece is a file, and its routines keep R7 to R12, as the
entries do:

| File | What it has | Steps |
|---|---|---|
| `tls_sha.nasm` | SHA-256 of FIPS 180-4 | Some 53 a byte, and 3.7K to end |
| `tls_sha512.nasm` | SHA-384 and SHA-512 of FIPS 180-4, which differ in their start and in the bytes of the hash | Some 175 a byte, and 22K to end |
| `tls_hmac.nasm` | HMAC-SHA256 of RFC 2104, HKDF of RFC 5869 | Those of SHA-256 |
| `tls_aead.nasm` | ChaCha20, Poly1305, and their AEAD, of RFC 8439 | Some 26 a byte |
| `tls_bn.nasm` | The product of two numbers of many words, on the MPU | |
| `tls_x25519.nasm` | X25519 of RFC 7748, and its field mod 2^255 - 19, with its ladder in slices of bits, for the steps of SSH | Some 2.9M a call: 9.4K a bit of the ladder's 255, and 0.5M to end |
| `tls_ed25519.nasm` | Ed25519's signature of RFC 8032 and its check, on X25519's field, each with its scalar products in slices of bits, for the steps of SSH | Some 4.3M a signature: 83K to start, 14.4K a bit of r B's 253, and 564K to end. Some 4.7M a check: 533K to start, 14.8K a bit, and 466K to end |
| `tls_rsa.nasm` | RSA's check with SHA-256, PKCS#1 v1.5 and PSS, and with SHA-384, PKCS#1 v1.5, by Montgomery's products | Some 1.8M at 2048 bits, 7.5M at 4096 |
| `tls_ec.nasm` | ECDSA's check on P-256 and P-384, of FIPS 186-5, on the products of `tls_rsa.nasm` | Some 7.5M on P-256, 23M on P-384 |
| `tls_rand.nasm` | `random_fill` | Some 32K for 8 words |
| `tls_x509.nasm` | The fields of an X.509 certificate in DER, its dates in seconds, and the check of a host's name | Some 2K a certificate |
| `ssh_cipher.nasm` | SSH's cipher, `chacha20-poly1305@openssh.com` of OpenSSH, on ChaCha20 and Poly1305 | Some 25 a byte, and 3.3K a packet |

A step is an instruction of niceemu, and a cycle or more on the board.
X25519 takes no jump that depends on a secret, and neither do
Poly1305's last step, the AEAD's check of a tag, and Ed25519's
signature, whose numbers mod L are taken a bit at a time, with masks. RSA's check and
ECDSA's have no secret.

## Build and tests

    make            # build/tls_image.bin, which make build/rom.bin at the top joins, and build/ssh.bin
    make test       # the layout of the sources, and the tests in niceemu (some 20 s)
    make slow       # X25519's 1000 iterations of RFC 7748 §5.2 (some 100 s)

The image is `tls.nasm`, then the pieces, `tls_lib.nasm` to
`tls_x509.nasm`, `ssh_names.nasm`, `ssh_key.nasm`, and
`ssh_cipher.nasm`, then the client, `tls_client.nasm`, SSH,
`ssh_common.nasm`, `ssh_server.nasm`, and `ssh_client.nasm`, and the anchors,
`build/tls_roots.nasm`, then its copies of the monitor's `common.nasm`
and of its parts of `monlib.nasm` and `mon.nasm`, and `tls_end.nasm`,
whose label ends it. `roots.py` needs `x509.py` beside it, and Python's
standard library alone.

`SSH.BIN` is `ssh_ram.nasm`, its header and vectors, at `0x4C400`, then the
pieces that SSH's client needs, `SSH_SOURCES` of `../rom.mk`, and the same
end. `../tools/ssh_image.py` adds its checksum. It has some 5670 words, of
the 6144 that fit below the stack's room.

`../rom.mk` joins the ROM's image into `build/rom.bin` and
`build/rom_test.bin`, and leaves it out of `build/rom_32k.bin` and
`build/rom_test_32k.bin`, the ROMs of 32K words for the Nexys4DDR's
tests.

The tests are:

- `test/entries.nasm`, a program at `0x40000` under the ROM, which calls
  each entry through the dispatch table with a vector of its standard,
  and `test/tls_c.c` the same from C, with `mon.h` and the stubs of
  `mon_c.nasm` (it needs clang), and the client's entries on a handle
  that is not open, with the alert written through C's pointer.
- `test/gate.nasm` under the ROM without the image, where each entry
  gives `MON_E_NOTLS`.
- `test/sshimg.nasm` under that ROM with `SSH.BIN` in RAM: `ssh_image`
  takes the image, and none that is changed, of another version, of a
  wrong length, or at another address, and `ed25519_verify` works only
  while one is known.
- The units of the pieces, which `test/vectors.py` writes into `build/`:
  a program for each, `sha`, `sha384`, `sha512`, `ed25519`, `edverify`, `sshkey`,
  `sshcipher`, `hmac`,
  `aead`, `bn`, `x25519`, `random`, `rsa2048`, `rsa4096`, `p256`,
  `p384`, and `x509`, joined
  with the pieces and run in niceemu with no ROM, and the lines that it
  must print. `p256` and `p384` check ECDSA with Wycheproof's cases and
  with keys that cannot be used: a point off the curve, an x of p, a
  key in another form, and a curve that is not known. `ed25519` signs
  with RFC 8032's tests 1 to 3 and with seeds and messages of Python's
  `random`, through the entry and through slices of 1, 7, and 64 bits,
  against RFC 8032's §5.1.6 in Python, and takes numbers near L and
  2^512 mod L. `edverify` checks signatures: Wycheproof's 198 cases of 64
  bytes, `random`'s, one with a bit changed in each part, S of L or
  more, and keys that are no point or are of a small order, against
  §5.1.7 in Python, and through slices as above. `sshkey` parses OpenSSH's key files of Ed25519, which
  `vectors.py` writes byte for byte as `ssh-keygen` does, 4 good and 8
  broken: a passphrase, an RSA key, check words or keys that differ, a
  bad character, a file cut short, another first line, and none.
  `sshcipher` seals packets of 12 to 4092 bytes against ChaCha20 and
  Poly1305 in Python, and opens them, and each with a byte changed,
  which must fail. `x509` parses
  the certificates of `test/certs/`, the chains of the BBC's feeds,
  wttr.in, and Ars Technica, of RSA, and of example.com,
  www.cloudflare.com, github.com, and news.ycombinator.com, of ECDSA,
  of 2026-12-18, the anchors, and broken and made ones, with the
  answers of `x509.py`, and checks the hosts' names.
- `chain`, which `test/vectors.py` writes too, a program under the ROM
  with a copy of the client, the hosts' chains through `tc_cert`, with
  the clock set to times in their validity and out of it, against the
  anchors, and with their faults: a wrong name, the dates, a missing
  certificate, a changed signature, of RSA and of ECDSA, and a message
  that cannot be read, and with a message that fills the room for it,
  15676 bytes, and one of a byte more, which must fail. The answers come
  from the standards, from Python's `hashlib`, `hmac`, and integers, and
  from `test/vectors/*.json`, a subset of Wycheproof's vectors
  (github.com/C2SP/wycheproof, under the Apache License 2.0), with the
  results they give: each valid case passes, and each invalid one fails.
- `sshcard`, `test/sshcard.py` and `test/sshcard.nasm`: keys that
  `ssh-keygen` makes, on a card in `NICE/SSH`, read by `ssh_listen`
  under the ROM, with the fingerprints that `ssh-keygen -l` prints, and
  an RSA key, a key with a passphrase, a file too long, no file, and a
  block below `0x40000`, which must fail. It needs `ssh-keygen`,
  `mkfs.fat`, and mtools.
- `test/sshnet.nasm`, which `make sshtest` at the top runs in niceemu
  against the SSH clients of `tools/lib/sshpeer.py` and OpenSSH's `ssh`
  (it needs Python's `cryptography`, `ssh`, and `ssh-keygen`): the
  sessions of an echo, 4 at once, with the server's keys against the
  client's, key exchanges again, the end of the channel, a client whose
  TCP window closes while the echo waits, 16 clients that break the
  protocol or stop, each with its error, and at most 1.2M steps in a
  call
  ([CONTRIBUTING.md](../CONTRIBUTING.md#the-tools-and-niceemu)).
  The same program with its cases as clients, `build/sshcl.bin`, is the
  test of the SSH client, which `make sshtest` runs with
  `tools/sshcltest.py` against the hosts of `sshpeer.py` and OpenSSH's
  `sshd`.
- `test/tlsnet.nasm`, which `make tlstest` at the top runs in niceemu
  against the TLS servers of `tools/lib/tlspeer.py` (it needs Python's
  `cryptography`): the traffic secrets against the server's key log, 64
  KB echoed in records of every size to 16 KB, a page up to the
  server's `close_notify`, a server with no group in common, 18 servers
  that break the protocol, each with the alert it gives, among them a
  changed ECDSA signature and schemes that do not fit the key, 11 whose
  certificates do not pass, among them a leaf's changed ECDSA signature,
  a Certificate message too long, and a leaf and a CA whose
  `extendedKeyUsage` is not for a server, good ones with their messages
  over records, padding, a KeyUpdate, two CAs, a cross-signed root, a
  critical `extendedKeyUsage` of `serverAuth`, and leaves of ECDSA, of
  P-256 and P-384, under a CA of P-384, and `tls_open` with
  no clock. The test's roots, one of RSA and one of ECDSA, are on the
  card of the test, in `NICE/ROOTS`.
- `test/fetch.nasm`, on a MEGA65 with
  `tools/nicemon.py run --eth IP --monitor build/fetch.bin`, fetches
  three feeds over HTTPS, of RSA's chains, and four pages of ECDSA's,
  example.com, www.cloudflare.com, github.com, and
  news.ycombinator.com, and prints the times. On the R6 on 2026-12-18,
  the connection and the handshake took 337 to 745 ms with RSA's chains
  and the checks of the certificates, 174 to 411 ms without the checks,
  and 1244 ms for www.cloudflare.com, 1858 ms for github.com, 1868 ms
  for example.com, and 2570 ms for news.ycombinator.com, whose chain
  has three keys of P-384.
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
| `tls.nasm` | The header, the vectors, and the TLS area | 79 | 0 |
| `tls_lib.nasm` | The MPU's names and the word addresses of the entries | 9 | 0 |
| `tls_sha.nasm` | SHA-256 | 450 | 0 |
| `tls_sha512.nasm` | SHA-384 and SHA-512 | 566 | 0 |
| `tls_hmac.nasm` | HMAC-SHA256 and HKDF | 170 | 0 |
| `tls_aead.nasm` | ChaCha20, Poly1305, and their AEAD | 783 | 0 |
| `tls_bn.nasm` | The products of numbers of many words | 57 | 0 |
| `tls_x25519.nasm` | X25519 and its field | 455 | 0 |
| `tls_ed25519.nasm` | Ed25519's signature and its check, in slices | 799 | 0 |
| `tls_rsa.nasm` | RSA's check of a signature, PKCS#1 v1.5 and PSS | 564 | 0 |
| `tls_ec.nasm` | ECDSA's check of a signature, on P-256 and P-384 | 724 | 0 |
| `tls_rand.nasm` | `random_fill` | 61 | 0 |
| `tls_x509.nasm` | The certificates of X.509: their fields, their dates, and the host's name | 744 | 0 |
| `ssh_names.nasm` | SSH's names, and a key's fingerprint | 35 | 5 |
| `ssh_key.nasm` | SSH's host key: OpenSSH's key file | 184 | 16 |
| `ssh_cipher.nasm` | SSH's cipher, `chacha20-poly1305@openssh.com` | 166 | 0 |
| `tls_client.nasm` | The client of TLS 1.3, `tls_open` to `tls_close`, and the check of the certificates | 2109 | 76 |
| `ssh_common.nasm` | What SSH's two sides share: `ssh_state` to `ssh_hostkey`, the transport, and the channel | 1506 | 37 |
| `ssh_server.nasm` | The SSH server, `ssh_listen` | 500 | 29 |
| `ssh_client.nasm` | The SSH client, `ssh_connect` | 477 | 14 |
| `build/tls_roots.nasm` | The anchors, which `roots.py` writes from `roots/*.der` | 917 | 0 |
| `common.nasm` | What the images share: texts, IP addresses, and dates | 152 | 3 |
| `monlib.nasm` | The routines that programs join, in BASIC's image without `_io_gets` | 87 | 0 |
| `mon.nasm` | Of the stubs of the entries, that of `mon_putc` alone | 1 | 0 |
| `tls_end.nasm` | The label of the image's end | 0 | 0 |
| In all | | 11595 | 180 |
<!-- /romsize tls -->
