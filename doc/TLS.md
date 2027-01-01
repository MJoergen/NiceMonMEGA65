# HTTPS: the design

This is the design note of issue #235: a TLS 1.3 client
in the ROM, for BASIC's `HTTP$` and its TCP channels, and the news in
`weather.bas`. Its five stages, the frame, the pieces, the client,
BASIC and the news, and the checks of the certificates, are written.
The issue has the background: what the servers need, and the ways out
of the ROM's room that were weighed. [ECDSA and SHA-384](#ecdsa-and-sha-384)
is the design of issue #246, which adds them, and whose four stages are
written too. The stages keep the numbers of their day, such as the
counts of the tests; [CONTRIBUTING.md](../CONTRIBUTING.md) has the
tests as they are now.

## Contents

- [Decisions](#decisions)
- [What the servers need](#what-the-servers-need)
- [The image](#the-image)
- [The RAM](#the-ram)
- [The entries](#the-entries)
- [The protocol](#the-protocol)
- [The certificates](#the-certificates)
- [BASIC](#basic)
- [Testing](#testing)
- [Stages](#stages)
- [ECDSA and SHA-384](#ecdsa-and-sha-384)
- [Not included](#not-included)
- [Risks](#risks)

## Decisions

Taken on 2026-12-18.

| Question | Decision | Why |
|---|---|---|
| SSH | A new issue, #245, whose design is [SSH.md](SSH.md). #235 is TLS and HTTPS alone. | SSH shares the arithmetic, about half of the words, and not the protocol. |
| The pieces | SHA-256, ChaCha20-Poly1305, X25519, RSA's check, and the random bytes get entries of their own. | SSH, a check of a file's signature, and C programs use them with no second copy. |
| Where | A third image at `0x8000`, `TLS_BASE`, after the monitor's and BASIC's, assembled apart, with vectors and a magic word. | The MEGA65's ROM has 64K words since #238, and `0x8000`–`0xFFFF` is free. One `rom.bin` serves every board. |
| The Nexys4DDR | No HTTPS. Its ROM ends at `0x7FFF`, so the magic word is not there, and the entries fail with `MON_E_NOTLS`. | Its ROM is full, and it has 1 block RAM left. |
| A card's `BASIC*.ROM` | Does not carry the TLS image. `ROM_END` of BASIC's first part stays `0x8000`, and its compiler is above the TLS image, at `0xE000` (#279). A new TLS image comes with a bitstream, `make r6 ROMPATCH=`, or the link. | The loader of #153 stays as it is. |
| A release with stage 2 alone | None. Stages 2 and 3 stay on the dev branch until stage 4 checks the certificates. | Unchecked TLS gives a false sense of safety. |
| `HTTP$` | `HTTP$("https://HOST", P$)`, or a host with `:443`, uses TLS. No new keyword. | |
| Long pages | `TCP OPEN#N, H$, P, TLS`, then `TCP SEND`, `TCP$`, `TCPSTATE`, and `TCP CLOSE`, as on a plain channel. A program asks for HTTP/1.0, which the BBC answers with `Content-Length` and no chunks. | |
| Connections | One TLS connection at a time. A second `tls_open` fails with `MON_E_TLSBUSY`. | A client fetches one page at a time. |
| The RAM | 5K words below the stack's room, on a board with the image alone. Loads end there, and BASIC's default `HIMEM` drops by 5K words, from `0x5DC00` to `0x5C800`. The stack stays where it is. The Nexys4DDR keeps all of its RAM. | A record of 16 KB must be held whole before its tag is checked. |
| The roots | A fixed set in the image, and more as DER files in `NICE/ROOTS` on the card, read at `tls_open`. | |
| No clock | `tls_open` fails with `MON_E_TLSCLOCK` while the clock is not set. BASIC's `DHCP` sets it with NTP. | A certificate's dates cannot be checked without it. |
| ECDSA P-256 and SHA-384 | A new issue, #246, [below](#ecdsa-and-sha-384). | example.com and the sites behind Cloudflare need them, and none of the three hosts here does. |
| Redirects and chunked bodies | A new issue, #247, an HTTP client in the monitor ([HTTP.md](HTTP.md)). | HTTP/1.0 serves the feeds here. |
| A SHA-256 device in RTL | None. All is software on the MPU. | The gain is words alone, and words are no longer short. |
| The news in `weather.bas` | Three titles of the BBC's feed in a box under the weather, the next three every 10 s, fetched again with the weather. Plain text, so it works with `GRAPHIC = 0` and in the tests. Left out on the Nexys4DDR. | |
| Hosts for the tests on the R6 | `feeds.bbci.co.uk`, `wttr.in`, `feeds.arstechnica.com`, and others found on the way, noted here. | |

## What the servers need

Checked again with `openssl s_client` on 2026-12-18. All three take
TLS 1.3 with `TLS_CHACHA20_POLY1305_SHA256` and X25519, have an
RSA-2048 key, and sign the handshake with RSA-PSS and SHA-256:

| Host | The chain it sends | The anchor |
|---|---|---|
| `feeds.bbci.co.uk` | `www.bbc.co.uk` ← GlobalSign GCC R46 OV TLS CA 2025 ← GlobalSign Root R46, cross-signed by R3 with SHA-384 | GlobalSign Root R46, RSA-4096, trusted directly |
| `wttr.in` | `wttr.in` ← Let's Encrypt YR1 ← ISRG Root YR, cross-signed by ISRG Root X1 | ISRG Root X1, RSA-4096 |
| `feeds.arstechnica.com` | `arstechnica.com` ← Amazon RSA 2048 S20 ← Amazon Root CA 1, cross-signed by Starfield | Amazon Root CA 1, RSA-2048 |

Every signature on the way to these anchors is RSA PKCS#1 v1.5 with
SHA-256. The BBC's feed has 26085 bytes, with `Content-Length`, over
HTTP/1.0. `example.com` sends an ECDSA chain when the client offers
ECDSA, which it does since #246 ([below](#ecdsa-and-sha-384)).

## The image

- `tls/` holds its sources, as `basic/` does BASIC's, and `rom.mk`
  joins `tls/build/tls_image.bin` at `0x8000` into `build/rom.bin` and
  `build/rom_test.bin`. The Nexys4DDR's ROM of 32K words cuts it off.
- Its header, at `0x8000`: a vector to each of its routines, a magic
  word, the layout of its interface, and its length. The monitor's
  entries check the magic word, and go through the vectors.
- It calls the monitor through the dispatch table alone, as BASIC does:
  TCP, the clock, the card, and the noise of #230 and the random word of
  #211. It knows nothing of BASIC.
- `make romsize` counts its words in a table of `tls/README.md`.
- In `niceemu`, `rom_test.bin` has the image. A test of a board
  without it uses a ROM of 32K words, as the `_64k` tests of BASIC do.

## The RAM

On a board with the image, the TLS area, `TLS_WORDS`, 5K words, is
right below the stack's room of 1K words: `0xFFFFC800`–`DBFF`, the RAM
words `0x5C800`–`0x5DBFF` of a program's addresses. The stack starts at
`0xFFFFE000` as before. A load, `bin_line` and BASIC's `LOAD`, writes no
word in the area, and BASIC's default `HIMEM` ends below it, at
`0x5C800`. Both test for the image's magic word at `0x8000`. The image
finds the area as the monitor finds the stack: below BASIC's RAM, by
the words that BASIC's header has, and addresses it at `0x5C800`, as
niceemu's memory does not repeat at `0xFFFFC800`. The area holds the
state, 493 words: the keys, the transcript's hash, HKDF's context, and
the record to send, and then the record received, 4 bytes a word, 4627
words, which holds the largest, 16640 bytes. RSA's workspace of 684
words takes the end of the record buffer while the certificates are
checked, after the bytes that the record buffer still has are moved
down, and the record to send holds the certificates' fields and the
leaf's key, as it is free then. So the Certificate message, with what
its record has after it, has at most 15676 bytes, and what they leave
free holds a root of the card. Where
there is no image, nothing moves. A BASIC built for a table before
1.12, such as a card's `BASIC-V4.0.ROM`, knows no TLS area, and its
`HIMEM` stays at `0x5DC00`, over it.

## The entries

Table 1.12, after `fs_cwd`. Each fails with `MON_E_NOTLS` with no image.
The buffers have one byte a word, as those of `tcp_*`, but where a
routine says that they are packed.

| Entry | What it does |
|---|---|
| `tls_open` | R1 a TCP handle that `tcp_open` gave, R2 the byte address of a host name for SNI and the check, as `dns_lookup` takes it. Does the handshake, and waits for it, up to 10 s. → R1 0, or an error, with R2 the alert's number. |
| `tls_send` | As `tcp_send`, on the handle. Splits the bytes into records. |
| `tls_recv` | As `tcp_recv`. Does not wait. Gives the bytes of the records whose tags fit. |
| `tls_state` | As `tcp_state`, with `MON_TCP_PEER_CLOSED` only after the server's `close_notify`, or once `tls_recv` has met the end of TCP, and the connection's error after a failure, with the alert's number in R2. |
| `tls_close` | Sends `close_notify`, then closes the TCP handle. |
| `sha256_init`, `sha256_add`, `sha256_end` | A context of 26 words that the caller gives. `sha256_end` writes the 8 words of the hash. |
| `aead_seal`, `aead_open` | ChaCha20-Poly1305 of RFC 8439, of a block of 7 words: the key, the nonce, the extra data and its bytes, the packed buffer and its bytes, and the tag. `aead_open` fails with `MON_E_TLSTAG` when the tag does not fit. |
| `x25519` | A scalar and a point, 8 words each, to a point. |
| `rsa_verify` | A block of 9 words: the modulus, the exponent, and the signature, big-endian bytes, the hash, the kind, PKCS#1 v1.5 or PSS with SHA-256, or PKCS#1 v1.5 with SHA-384 since table 1.13, and a workspace of 684 words. → R1 0, `MON_E_TLSSIG`, or `MON_E_TLSCERT`. |
| `random_fill` | R1 a buffer, R2 a number of words. Fills it with words of the XADC's noise and the random word, conditioned by SHA-256. |

The errors are new `MON_E_` values, after `MON_E_TEOF`: no image, busy,
no clock, a handshake that failed, an alert from the server, a bad
tag, no anchor, a bad signature, a wrong name, a certificate out of
date, and a certificate that cannot be parsed.

## The protocol

- **ClientHello.** TLS 1.3 alone, the one suite, X25519 alone, SNI,
  and the signature schemes `ecdsa_secp256r1_sha256`,
  `ecdsa_secp384r1_sha384`, `rsa_pss_rsae_sha256`, and
  `rsa_pkcs1_sha256` (#246). No ALPN, no PSK, and no early data.
- **HelloRetryRequest** fails with `illegal_parameter`: the client
  offers no other group.
- **The key schedule** of RFC 8446 §7.1, on HKDF with SHA-256.
- **The server's messages**: EncryptedExtensions, Certificate,
  CertificateVerify, and Finished, in one or several records, and a
  message over several records too.
- **After the handshake**: application data, `close_notify`, alerts,
  NewSessionTicket, which is skipped, and KeyUpdate, which is answered.
- **Records** of up to 2¹⁴ bytes of text are taken and checked whole.
  Records sent have up to 1024 bytes.
- **Failures** send the alert that RFC 8446 names, then close.

## The certificates

- **DER and X.509**: the parse of what is needed, the names, the dates,
  the key, the extensions `subjectAltName`, `basicConstraints`,
  `keyUsage`, and `extendedKeyUsage`, and the signature. A critical
  extension that is not known fails. `tls/x509.py` reads the same fields
  in Python, for the anchors and the tests.
- **The chain**: the client reads the first 4 certificates sent. From
  the leaf, each certificate's issuer is looked for among the anchors
  of the image first, then among the certificates sent, which must be
  a CA's, with `keyCertSign` when they have a `keyUsage`, and
  `serverAuth` or `anyExtendedKeyUsage` when they have an
  `extendedKeyUsage`, as the leaf must too. Up to 4 steps
  past the leaf. When that finds no anchor, a second pass looks among
  the roots of the card too, before the certificates sent, as a
  cross-signed root that a server sends can lead past the card's own.
  The signatures are RSA's, PKCS#1 v1.5, with SHA-256 or SHA-384, or
  ECDSA's, with SHA-256 or SHA-384, and must fit the issuer's key.
- **The name**: the host against `subjectAltName`'s DNS names, in
  either case, with a wildcard as the whole first label alone, and its
  IP addresses for a host of four numbers. No match on the common name.
- **The dates** of each certificate on the way against the clock,
  which keeps local time, so with a margin of 14 hours each way. The
  anchors' end of validity counts, not their start.
- **The anchors** in the image: ISRG Root X1, GlobalSign Root R46,
  Amazon Root CA 1, DigiCert Global Root G2, and USERTrust RSA, of RSA,
  and ISRG Root X2, GTS Root R4, SSL.com TLS ECC Root CA 2022,
  USERTrust ECC, and DigiCert Global Root G3, of P-384 (#246), each as
  its subject's name, its key, and its end of validity, which
  `tls/roots.py` writes from `tls/roots/*.der`, 917 words in all. More
  come from the files `*.DER` of the card's folder `NICE/ROOTS`, read
  one at a time with one file handle.
- **CertificateVerify** with the leaf's key, by a scheme that fits it:
  RSA-PSS and SHA-256 for RSA, and ECDSA with the hash of its curve,
  SHA-256 for P-256 and SHA-384 for P-384. Another scheme fails with
  `illegal_parameter`.
- **The errors**: no anchor is `MON_E_TLSROOT` with the alert
  `unknown_ca`, a signature that does not fit `MON_E_TLSSIG` with
  `bad_certificate`, or `decrypt_error` for CertificateVerify, a wrong
  name `MON_E_TLSNAME`, a date `MON_E_TLSDATE` with
  `certificate_expired`, and a certificate that cannot be parsed, or
  whose key is neither RSA's nor one of P-256 or P-384, or a
  Certificate message of more than 15676 bytes, `MON_E_TLSCERT`. A
  root that did not sign gives its
  error when no other does.

## BASIC

- `HTTP$` with `https://` or `:443`, on the TLS channel.
- `TCP OPEN#N, H$, P, TLS`: the TCP connect, then `tls_open`. `TCP
  SEND`, `TCP$`, `TCPSTATE`, `TCPIP$`, and `TCP CLOSE` go to the
  `tls_*` entries on such a channel.
- The failures are `ER` 113, `Network error`, with new `DS` values and
  texts after HTTP's 69, among them `No TLS or SSH on this board`, `Clock not
  set`, `No trusted root`, `Bad certificate signature`, `Wrong host
  name`, `Certificate out of date`, and `TLS alert N`.
- `HELP` and `basic/README.md`'s sections of the network.

## Testing

- **The pieces** in `niceemu`, with the vectors of their RFCs and a few
  of Wycheproof's, copied into `tls/test/`, with the source noted.
- **`tools/lib/tlspeer.py`**: a TLS 1.3 server of Python's `ssl` on
  `tcppeer.py`'s frames, with certificates that the test makes with
  `cryptography`: a test root, an intermediate, and leaves, good and
  bad. Its root is given to the client in `NICE/ROOTS` of the test's
  card. `make tlstest` runs the client and BASIC against it, no board,
  in CI.
- **Bad peers**: a changed byte of a record, a wrong Finished, a wrong
  CertificateVerify, a wrong name, an expired leaf, an unknown root, a
  chain too long, a Certificate message too long, an `extendedKeyUsage`
  not for a server, a HelloRetryRequest, an alert, and a close in the
  middle of a record. A scripted peer of raw records covers what
  Python's `ssl` cannot send.
- **The R6** by hand, with the times, against the three hosts of RSA
  and the four of ECDSA, with `tls/test/fetch.nasm`.
- **`make hwtest`** gets one fetch over HTTPS with ETH, from wttr.in,
  after its DHCP and NTP, as the anchors of the image know its root:
  hwtest writes no card, and BASIC makes no folder, so a root of
  `tlspeer.py` could not reach the client. No answer from the internet
  is a gap in the coverage, and a failure of TLS a failure. The
  Nexys4DDR says that it has no TLS.

## Stages

Each stage has its tests, and the dev branch passes `make -j test`,
`make -C monitor test`, and `make -C basic test` after each step.

### Stage 0: the frame

1. [x] The new issues: SSH (#245), ECDSA P-256 with SHA-384 (#246),
       and the HTTP client (#247). #235's text points to this note.
2. [x] The empty TLS image at `0x8000`, its header, `rom.mk`, and
       `make romsize`. Test: `build/rom.bin` has the magic word, the
       Nexys4DDR's build cuts it off, and `make -C monitor test` passes.
3. [x] Table 1.12 with every entry failing with `MON_E_NOTLS`, `mon.nasm`,
       and the errors in `mon.h`. Test: `tls/test/gate.nasm` in
       `niceemu` calls each with and without the image. The declarations
       of `mon.h` and the stubs of `mon_c.nasm` come with each routine.
4. [x] The TLS area, and the lower end of a load and `HIMEM`, with the image.
       Test: BASIC's `HIMEM` and `FRE` in both ROMs, and the expected
       files of the tests that show them.

### Stage 1: the pieces

Each step is the routine, its entry, its vectors in `niceemu`, and its
steps and words in `tls/README.md`.

1. [x] SHA-256, HMAC, and HKDF: the vectors of FIPS 180-4, RFC 4231,
       and RFC 5869.
2. [x] ChaCha20, Poly1305, and the AEAD: RFC 8439's vectors, and a
       wrong tag.
3. [x] The arithmetic of big numbers on the MPU: Montgomery's product
       and the power, for 2048 and 4096 bits. Test: products and powers
       against Python's.
4. [x] X25519: RFC 7748's vectors, and its 1000 iterations.
5. [x] RSA: PKCS#1 v1.5 and PSS with MGF1, Wycheproof's vectors for
       RSA-2048 and RSA-4096 with SHA-256, the good and the bad.
6. [x] `random_fill`: its output in `niceemu` is SHA-256 of the noise, as
       given. On the R6, 1 MB of it through `ent`'s statistics, by
       `tls/test/random_board.py`.

### Stage 2: encrypted, not checked

1. [x] `tlspeer.py` and `make tlstest`, with a peer that echoes.
2. [x] ClientHello, ServerHello, and the key schedule. Test: the keys
       against `tlspeer.py`'s `SSLKEYLOGFILE`. RFC 8448's trace uses
       AES-128-GCM, which the client does not offer, so its keys could
       not be compared.
3. [x] The encrypted messages to Finished, both ways. Test: a handshake
       with `tlspeer.py`.
4. [x] `tls_send`, `tls_recv`, `tls_state`, and `tls_close`, with
       `close_notify`, alerts, KeyUpdate, and tickets. Test: 64 KB
       echoed, in records of every size to 16 KB.
5. [x] The bad peers of the handshake and the records: `tlspeer.py`'s
       `Raw`, a server of its own records, with 13 faults, and its
       flight in records of 50 bytes, with padding, and a KeyUpdate.
6. [x] The R6: `tls/test/fetch.nasm` fetches the BBC's feed,
       `wttr.in`, and Ars Technica. On 2026-12-18, the connection and
       the handshake took 177, 411, and 174 ms, and the answers, 28607,
       211, and 73896 bytes, 159, 35, and 288 ms.

### Stage 3: BASIC and the news

1. [x] `TCP OPEN ..., TLS` and the TCP statements on a TLS channel.
       Test: `basic/test/tls.py` against `tlspeer.py`, with the errors
       trapped, in `make tlstest`.
2. [x] `HTTP$` with `https://` and `:443`. Test: against `tlspeer.py`.
3. [x] The `DS` values and texts, `HELP`, and `basic/README.md`.
4. [x] The news in `weather.bas`. Test: `make weathertest` with a peer
       that serves a feed in the form of the BBC's, on both ROMs. On
       the R6, with the BBC.

### Stage 4: checked

1. [x] DER and X.509. Test: the parse of the certificates of the three
       hosts, kept in `tls/test/certs/`, of the anchors, and of broken
       and made ones, against `tls/x509.py`, the unit `x509`, with the
       names and IP addresses of the hosts.
2. [x] The anchors in the image, and `NICE/ROOTS`. Test: the chains of
       the three hosts to the anchors at fixed times, `make -C tls
       test`'s `chain`, and a chain to the root of the card of
       `make tlstest`, with a cross-signed root sent too, and to none.
3. [x] The chain, the name, the dates, and CertificateVerify. Test:
       each bad peer of the certificates fails with its error, and
       without a clock, 94 checks of `make tlstest`.
4. [x] `make hwtest` with a fetch over HTTPS, and the R6 against the
       three hosts and example.com. On 2026-12-18, the connection and
       the handshake with the checks took 507 ms for the BBC, 745 ms
       for wttr.in, whose chain has two keys of 4096 bits, and 339 ms
       for Ars Technica. example.com sends an RSA chain to SSL.com's
       root of 2022, which is no anchor, and so fails with no trusted
       root, and passes in 1272 ms with that root in `NICE/ROOTS`, as
       the second pass checks the chain again. By its IP address,
       wttr.in gives a wrong host name.
5. [x] The docs: `tls/README.md`, `monitor/README.md`'s table 1.12,
       SYSTEM.md's RAM, PROGRAMMING.md, EMULATOR.md if anything differs,
       the release notes, and CLAUDE.md.

## ECDSA and SHA-384

Issue #246. Before it, the client checked RSA alone, and many sites
have only an ECDSA certificate. This section is its design and its
stages.

### What the servers send

Checked with `openssl s_client` on 2026-12-18, with TLS 1.3, ChaCha20,
X25519, and the ECDSA schemes offered. A server with both kinds of
certificate sends the ECDSA chain whatever the order of the client's
schemes, so example.com, which sends RSA now, sends ECDSA then:

| Host | The chain it sends | The anchor |
|---|---|---|
| `example.com` | P-256 leaf ← Cloudflare TLS Issuing ECC CA 3, P-256 ← SSL.com TLS Transit ECC CA R2, P-384 ← SSL.com TLS ECC Root CA 2022, cross-signed by SSL.com's RSA root | SSL.com TLS ECC Root CA 2022, P-384 |
| `www.cloudflare.com` | P-256 leaf ← Google's WE1, P-256 ← GTS Root R4, cross-signed by GlobalSign's RSA root | GTS Root R4, P-384 |
| `github.com` | P-256 leaf ← Sectigo's CA DV E36, P-256 ← Sectigo Root E46, cross-signed by USERTrust ECC | USERTrust ECC, P-384 |
| `news.ycombinator.com` | P-256 leaf ← Let's Encrypt YE1, P-384 ← Root YE, cross-signed by ISRG Root X2 ← ISRG Root X2, cross-signed by ISRG Root X1 with RSA | ISRG Root X2, P-384, or ISRG Root X1 |

Every leaf signs the handshake with `ecdsa_secp256r1_sha256`. The
certificates are signed with ECDSA and SHA-256 or SHA-384, and the
cross-signs of the roots with RSA and SHA-256. The BBC, wttr.in, and
Ars Technica send RSA as before.

### Decisions

Taken on 2026-12-18.

| Question | Decision | Why |
|---|---|---|
| Entries | `sha384_init`, `sha384_add`, `sha384_end`, and `ecdsa_verify`, table 1.13, entries 59 to 62, which fail with `MON_E_NOTLS` with no image. | As the pieces of #235: SSH (#245) and C programs use them with no second copy. |
| The anchors | Five more, of P-384: ISRG Root X2, GTS Root R4, SSL.com TLS ECC Root CA 2022, USERTrust ECC, and DigiCert Global Root G3, from the roots of Ubuntu's `ca-certificates`. | The ends of the chains above, and DigiCert's ECC root beside its RSA one. Some 60 words each. |
| RSA with SHA-384 | `sha384WithRSAEncryption`, PKCS#1 v1.5, in the chain. No `rsa_pss_rsae_sha384`. | Some 20 words. A CA's cross-sign may use it, and no server here signs the handshake with it. |
| The curves | P-256 and P-384, `secp256r1` and `secp384r1`, for the keys of the certificates and the leaf's signature. The key exchange stays X25519. | P-521 is rare. |
| The ClientHello | `ecdsa_secp256r1_sha256`, `ecdsa_secp384r1_sha384`, `rsa_pss_rsae_sha256`, and `rsa_pkcs1_sha256`, in that order. | The servers choose ECDSA anyway. |

### The design

- **SHA-384** is SHA-512 of FIPS 180-4 with its own start and the
  first 48 bytes of the hash, in `tls_sha512.nasm`. Its words of 64
  bits are pairs of words. A context has its state, 16 words, its
  block, 32 words, and its count. `sha384_end` writes 12 words.
- **The field** of each curve, mod p, and the numbers mod n, the
  order of its group, are Montgomery's products of `tls_rsa.nasm`,
  `rsa_mont`, with k of 8 or 12 words: its workspace holds the
  modulus, and `rsa_n0` and `rsa_rr` set it up. An inverse is a power
  by p - 2 or n - 2.
- **The check** of ECDSA, of FIPS 186-5 and SEC 1, in `tls_ec.nasm`:
  r and s from 1 to n - 1, the key on the curve, u1 = e / s and u2 =
  r / s mod n, the point u1 G + u2 Q by Shamir's trick, with G + Q
  made first, in Jacobian coordinates with a = -3, and its x mod n
  against r. e is the hash's leftmost bits, as many as n has. No
  secret is in it.
- **`ecdsa_verify`** takes a block: the curve, 256 or 384, the key,
  0x04 and its x and y, big-endian bytes, the signature, the SEQUENCE
  of r and s of DER, as TLS and X.509 carry it, which the piece reads
  strictly, the hash and its bytes, and a workspace of `RW_WORDS`, in
  the TLS area's place of RSA's. → R1 0, `MON_E_TLSSIG`, or
  `MON_E_TLSCERT` for a key off the curve.
- **The programs**: the sum and the double of points are lists of the
  field's operations, a word each, which `ec_run` runs on slots of the
  workspace.
- **The certificates**: `x5_key` reads an EC key, `id-ecPublicKey`
  with `prime256v1` or `secp384r1`, and `x5_parse_sig` the
  algorithms `ecdsa-with-SHA256`, `ecdsa-with-SHA384`, and
  `sha384WithRSAEncryption`. The record keeps an EC key as the anchors
  do. An ECDSA signature is a DER SEQUENCE of r and s.
- **The anchors**: `roots.py` and `x509.py` write and read EC keys.
  An EC key has its point, 0x04 and x and y, where an RSA key has its
  modulus, and no exponent, and the point's bytes, 65 or 97, give its
  curve, so the table of the anchors keeps its form.
- **CertificateVerify**: the scheme must fit the leaf's key, RSA-PSS
  for RSA, and the ECDSA scheme of its curve for EC.

### Stages

Each stage has its tests, and the dev branch passes `make -j test`,
`make -C monitor test`, `make -C basic test`, and `make -C tls test`
after each step.

1. [x] SHA-384, its entries 59 to 61 of table 1.13, which fail with
       `MON_E_NOTLS` with no image, and `mon.h` and `mon_c.nasm`.
       Test: the vectors of FIPS 180-4, and hashes of every length to
       200 bytes against Python's `hashlib`, the unit `sha384`, and
       `gate.nasm`, `entries.nasm`, and `tls_c.c` with the new
       entries. It takes some 175 steps a byte.
2. [x] The field and the curves, and `ecdsa_verify`, entry 62. Test:
       Wycheproof's vectors of ECDSA with P-256 and SHA-256 and with
       P-384 and SHA-384, the good and the bad, a few with SHA-512 and
       SHA-256 for the hash's length, and keys that cannot be used, the
       units `p256` and `p384`. All 988 cases of the two files passed
       once; the units keep 625 of them. A check takes some 7.5M steps
       on P-256 and 23M on P-384.
3. [x] RSA with SHA-384, and the certificates with EC keys: the parse,
       the anchors, the chain, and CertificateVerify. Test: Wycheproof's
       vectors of RSA-2048 with SHA-384 in the unit `rsa2048`, the
       chains of the four hosts above in `tls/test/certs/`, in the units
       `x509` and `chain`, and `tlspeer.py` with an ECDSA root, an
       intermediate of P-384, and leaves of P-256 and P-384, and its
       bad peers, a changed signature, a leaf's changed signature, and
       schemes that do not fit, in `make tlstest`. The anchors grew by
       265 words, the parse by 101, and the client by 80.
4. [x] The R6 against the four hosts, with the times, and the docs:
       `tls/README.md`, `monitor/README.md`'s table 1.13, the release
       notes, and CLAUDE.md. On 2026-12-18 `make hwtest` passed 695 of
       695, and `fetch.nasm` fetched all seven hosts. The connection
       and the handshake took 1244 ms for www.cloudflare.com, 1858 ms
       for github.com, 1868 ms for example.com, and 2570 ms for
       news.ycombinator.com, with three keys of P-384 on the way, and
       509, 745, and 337 ms for the hosts of RSA, within 2 ms of
       stage 4 of #235.

## Not included

- TLS 1.2, AES-GCM, and a post-quantum key exchange.
- SHA-512, RSA-PSS with SHA-384, and curves but P-256 and P-384.
- Redirects and chunked bodies, which #247 has.
- A TLS server, a resumption of a session, and client certificates.
- Revocation: no OCSP and no CRL.
- The Nexys4DDR.

## Risks

- **The times** were guesses before stage 1: X25519 under 0.1 s, a
  check of RSA-4096 under 0.1 s, and about 50 cycles a byte for the
  records. The handshakes on the R6 took 337 to 745 ms with RSA and
  1244 to 2570 ms with ECDSA ([tls/README.md](../tls/README.md)). A
  handshake that takes much more than a second calls for a faster
  product in assembly, not for RTL.
- **The anchors age.** A root that a host stops using needs a new ROM,
  or a file in `NICE/ROOTS`.
- **Python's `ssl`** may not send every message that the client must
  take, such as KeyUpdate at will. The scripted peer covers those.
- **One `MON_E_` for many failures** would hide the cause, so each
  check has its own.
