# HTTP: the design

This is the design note of issue #247: an HTTP client in the monitor,
for BASIC's `HTTP$` and for programs in C and assembly alike. It fetches
a URL over plain TCP or TLS ([TLS.md](TLS.md)), follows redirects, takes
the chunks out of a body that comes in them, and gives the body in
pieces. All five stages are done, the test on the boards among them.

## Contents

- [Decisions](#decisions)
- [The entries](#the-entries)
- [The session block](#the-session-block)
- [The request](#the-request)
- [Redirects](#redirects)
- [Chunks](#chunks)
- [Steps, and what waits](#steps-and-what-waits)
- [BASIC](#basic)
- [Testing](#testing)
- [Stages](#stages)
- [Not included](#not-included)

## Decisions

The first six are those of the issue's review of 2026-12-29. The others
were taken while it was written.

| Question | Decision | Why |
|---|---|---|
| The version of HTTP | The request stays at HTTP/1.0. The decoder of chunks is a guard, not a move to HTTP/1.1. | Most servers then send no chunks, but `github.com` sends them all the same. |
| The image | The monitor's, not the TLS image. | The Nexys4DDR follows plain redirects too, and `https://` fails there with `MON_E_NOTLS`. |
| The state | A session block that the caller gives, as SSH's. Each call goes on by a step. | The body comes in pieces, and BASIC keeps CTRL-C and its 20 seconds. |
| The redirects | 301, 302, 303, 307, and 308, 5 at most. The `Location` is a whole URL, a path, or a relative path. None goes from `https://` to `http://`. | `files.mega65.org` sends `html/main.php`. A page asked for with TLS must not come without it. |
| `HTTP$` | On the entries, with no new keyword. | |
| The test from C | `weather.c`, which gets HTTPS. | |
| A redirect that is not followed | No error of its own: the answer is given as it is, with its status and its `Location`. | The program sees where the server points, as `DS$` always showed it. |
| The `User-Agent` | `NiceMon/` and the version, for BASIC and C alike. | A header of the caller's is not included, and one name saves the words. wttr.in answers any name but a browser's in text when the URL has `format=`. |
| The longest URL | 527 bytes. | `HTTP$`'s two strings of 255 characters with `https://` fit. |
| The end of the connection | Always an abort. | It frees the handle at once, so the block is the program's again. |

## The entries

Table 1.15, entries 73 to 76.
[monitor/README.md](../monitor/README.md#http) has their use, and
`monitor/mon.h` declares them for C.

| Entry | What it does |
|---|---|
| `http_open` | Takes a block and a URL, and connects. |
| `http_recv` | Goes on by a step, and gives bytes of the body. |
| `http_info` | Gives the status, the length, the redirects, the alert of TLS, the URL at the end, and the last `Location`. |
| `http_close` | Drops the connection, and gives the block back. |

The errors are -74 to -76: `MON_E_HTTPURL`, a URL that cannot be used,
`MON_E_HTTPBAD`, an answer that is not HTTP, and `MON_E_HTTPSHORT`, one
cut short. The others are those of DNS, TCP, and TLS. An error stays
until `http_close`, and so does `MON_E_TEOF` after the body.

## The session block

864 words, `MON_HTTP_WORDS`, at `0x40000` or above:

| Words | What |
|---:|---|
| 0–23 | The state, with a magic word first, which tells a block with a session from one without |
| 24–155 | The URL, which a redirect replaces |
| 156–287 | The last `Location` |
| 288–447 | The request, then the line of a header, then the URL that a redirect makes |
| 448–511 | 256 bytes received and not read yet, for the headers and the chunks' sizes |
| 512–863 | The TCP control block, with rings of 1024 and 256 bytes |

A line of a header is kept up to 639 bytes, and the rest of it is passed
over, so long cookies do no harm. The bytes of the body go from the ring
to the program's buffer without a stop in the block, but for those that
came with the headers or a chunk's size.

`http_close` finds the TCP handle in the block, and drops it only while
the monitor's word of that handle has this block, as a program that
ended has lost its handles.

## The request

    GET /PATH HTTP/1.0
    Host: HOST[:PORT]
    User-Agent: NiceMon/V4.0.2
    Connection: close

The `Host` has the port when the URL has one. A `#` and what follows it
are not sent. A blank or a control code in the path goes as `%XX`, as a
`Location` may have one. Port 443 has TLS with `http://` too, as it had
in `HTTP$` before.

## Redirects

The new URL is joined to the old one as RFC 3986 says: a whole URL,
`//HOST/PATH`, `/PATH`, `?QUERY`, or a relative path, which goes after
the last `/` of the old path. `./` and `../` count at the start of a
relative path alone, and go to the server as they are elsewhere. The
connection of the old hop is dropped before the next one opens, so one
TCP handle and one connection of TLS are enough.

A redirect is left as it is, and its answer is given, when:

- it is the sixth;
- it has no `Location`, or one that is empty, a fragment, or past 527
  bytes;
- the `Location` is of another scheme, such as `ftp:`, or no URL;
- it goes from TLS to a connection without it.

## Chunks

With `Transfer-Encoding: chunked`, the sizes and the line ends between
the chunks are taken out, and `Content-Length` does not count. The body
ends with the chunk of size 0, and the headers after it are not read. A
connection that ends before it is `MON_E_HTTPSHORT`, and a size that is
no hex number, or is 2^28 or more, `MON_E_HTTPBAD`. A chunk's extension is
passed over.

## Steps, and what waits

`http_recv` does not wait for bytes: it sends what the ring takes, reads
the headers that came, or copies bytes of the body, and gives 0 when
there is nothing for the program. It has no timeout of its own once
connected, so a program counts the time.

What waits is the start of a connection, in `http_open` and in the
`http_recv` that follows a redirect: DNS up to 9 seconds, ARP up to 3,
and the handshake of TLS up to 10. The entries are not split further, as
`dns_lookup` and `tls_open` wait in every program.

They take 30 words of the stack at most, and 205 when they open a
connection of TLS, both with the return address (measured in `niceemu`
on 2026-12-29).

## BASIC

`HTTP$` builds the URL of its two strings, takes the block from the
heap, and reads the body in parts of 512 bytes. It keeps what is BASIC's
own: the decode of UTF-8, the last line end dropped, the limit of 255
characters, the 20 seconds, CTRL-C, and the texts of `DS$`. A redirect
that the client does not follow is still `DS` 69, such as `HTTP status
302, ftp://example.com/x`.

Three things changed for a program:

- A page that was `HTTP status 301` comes now from where the server
  points.
- The `User-Agent` is `NiceMon/` and the version, not
  `NiceMon-BASIC/`.
- `HTTP$` needs 866 words of the heap while it runs, not 226.

## Testing

`make httptest` runs `tools/httptest.py`: `monitor/test/http_c.c`
fetches some 80 URLs from servers of `tools/lib/tcppeer.py` and
`tools/lib/tlspeer.py`, on both ROMs of the tests
([CONTRIBUTING.md](../CONTRIBUTING.md#the-tools-and-niceemu)).
`basic/test/web.py` and `basic/test/tls.py` check `HTTP$`, and `make
weathertest` the weather display over HTTP, over HTTPS, and through a
redirect from the one to the other.

## Stages

1. [x] The entries, in `monitor/monitor_http.nasm`, 861 words of the
   monitor's image, where the review expected 650 to 800. The monitor's
   image has 2210 words left.
2. [x] `HTTP$` on them, which gives back 298 words of BASIC's image.
3. [x] `weather.c` on them, with `https://` in its `server` setting.
4. [x] The tests and the documents.
5. [x] The boards, on 2026-12-29, with `make hwtest` on both, and a C
   program on the entries, each page compared with this computer's own
   fetch of it:
   - The R6 followed the redirects of `mega65.org` and
     `feeds.bbci.co.uk` to `https://`, and that of `google.com`, and
     read `github.com`'s 530 KB in chunks. The 29085 bytes of
     `mega65.org` were the same. The others change with every fetch.
   - `files.mega65.org` gave `MON_E_TLSALERT` with the alert 40. Its
     server takes the key exchange on P-384 or P-521, and the TLS image
     offers X25519 alone ([TLS.md](TLS.md)). Its plain port only sends
     to `https://`, so its relative redirect stays out of reach.
   - Both boards followed a relative redirect, `html/main.php`, of a
     server on the network, and read 200000 bytes in chunks of 1 to
     5000 bytes, the same as sent.
   - The Nexys4DDR followed `google.com`'s redirect, and gave
     `MON_E_NOTLS` for `mega65.org`'s.
   - `HTTP$` and `weather.c` fetched from wttr.in, on the R6 over TLS
     too.

   The Nexys4DDR showed a fault that the tests had let pass: without the
   TLS image, `tls_open` left R2 as it was, so `http_info` gave an alert
   that no server sent. R2 is now 0 there.

## Not included

- `POST`, headers of the caller's, compressed bodies, and a connection
  kept for more than one page.
- A channel of BASIC for a page past 255 characters. A program reads
  one with `TCP OPEN` and `TCP$`, as `weather.bas` reads its news.
