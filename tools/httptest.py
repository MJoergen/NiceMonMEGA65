#!/usr/bin/env python3
"""Check the monitor's HTTP client, the entries 73 to 76 of the dispatch
table (doc/HTTP.md, issue #247), without a board.

It runs monitor/test/http_c.c under the monitor of the tests in niceemu,
with --eth-udp and --eth-peer, whose frames go to lib/tcppeer.py, the
host 10.0.0.2. HTTP is on its ports 80 and 8080, HTTP over TLS, of
lib/tlspeer.py, on 443 and 4437, and a server of TLS with no group in
common on 4432, while port 81 refuses. The program reads the URLs of
CASES, fetches each, and prints what the entries gave, which must be what
the case says. A card has the root of the test's certificates. Then it
runs CASES_32K on the ROM without the TLS image, as on the Nexys4DDR.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. It needs Python's cryptography, for the
certificates, and niceemu, the ROMs of the tests, and the program built:
make httptest at the top builds what is missing.
"""

import os
import socket
import subprocess
import sys
import tempfile
import threading
from typing import Callable, Dict, List, NamedTuple, Optional

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tcppeer import Conn, Peer, Script  # noqa: E402
from lib.tlspeer import Echo, Http, Tls, make_certs, root_card, server_context  # noqa: E402

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
MONITOR = os.path.join(REPO, "build", "rom_test.bin")
MONITOR_32K = os.path.join(REPO, "build", "rom_test_32k.bin")
PROGRAM = os.path.join(REPO, "monitor", "build", "http_c.bin")
STEPS = 3_000_000_000
TEOF, TREFUSED, NODNS, NOTLS, TLSALERT = -57, -53, -46, -58, -62
THANDLE, TSIZE, URL, BAD, SHORT = -50, -52, -74, -75, -76

H = "http://10.0.0.2"
S = "https://10.0.0.2"
OK = b"HTTP/1.1 200 OK\r\n"
CHUNKED = OK + b"Transfer-Encoding: chunked\r\n\r\n"
BIG = bytes((i * 7 + i // 251) & 0xFF for i in range(20000))


def chunks(data: bytes, size: int) -> bytes:
    """The data in chunks of size bytes, with their last chunk."""
    out = b""
    for i in range(0, len(data), size):
        part = data[i:i + size]
        out += b"%x\r\n" % len(part) + part + b"\r\n"
    return out + b"0\r\n\r\n"


def moved(status: int, where: str) -> bytes:
    """A redirect, with a body, which the client drops."""
    return f"HTTP/1.1 {status} Moved\r\nLocation: {where}\r\n\r\nMoved\n".encode()


ANSWERS: Dict[str, bytes] = {
    "/len": OK + b"content-LENGTH:5\r\n\r\nHelloEXTRA",
    "/lf": b"HTTP/1.0 200 OK\nContent-Length: 2\n\nab",
    "/empty": OK + b"Content-Length: 0\r\n\r\n",
    "/100": b"HTTP/1.1 100 Continue\r\n\r\n" + OK + b"\r\nafter",
    "/404": b"HTTP/1.0 404 Not Found\r\n\r\nNo such page",
    "/204": b"HTTP/1.1 204 No Content\r\n\r\n",
    "/big": OK + b"Content-Length: 20000\r\n\r\n" + BIG,
    # The headers of a real page: long lines, cut in the block
    "/headers": OK + b"Set-Cookie: " + b"c" * 3000 + b"\r\n" + b"X-A: b\r\n" * 200
                + b"Content-Length: 4\r\n\r\nbody",
    # Chunks
    "/chunks": CHUNKED + b"5\r\nHello\r\n7;ext=1\r\n, World\r\n00\r\nX-Trailer: 1\r\n\r\n",
    "/chunkbig": CHUNKED + chunks(BIG, 1000),
    "/chunkone": CHUNKED + chunks(BIG[:300], 1),
    "/chunkupper": CHUNKED + b"1A\r\nabcdefghijklmnopqrstuvwxyz\r\n0\r\n\r\n",
    "/chunklen": OK + b"Content-Length: 3\r\nTRANSFER-encoding: Chunked\r\n\r\n4\r\nfour\r\n0\r\n\r\n",
    "/chunkempty": CHUNKED + b"0\r\n\r\n",
    "/chunkcut": CHUNKED + b"8\r\nHello",
    "/chunkend": CHUNKED + b"5\r\nHello\r\n",
    "/chunkbad": CHUNKED + b"5\r\nHello\r\nxyz\r\n",
    "/chunkhuge": CHUNKED + b"123456789\r\nHello",
    "/chunkrun": CHUNKED + b"3\r\nHello\r\n0\r\n\r\n",
    # Not HTTP, or cut short
    "/nothttp": b"SSH-2.0-OpenSSH\r\n",
    "/nothing": b"",
    "/cut": OK + b"X-A: b",
    "/short": OK + b"Content-Length: 10\r\n\r\nabc",
    # Redirects
    "/r301": moved(301, H + "/dir/page"),
    "/r302": moved(302, "/dir/page"),
    "/r303": moved(303, "dir/page"),
    "/r307": moved(307, "//10.0.0.2:8080/dir/page"),
    "/r308": moved(308, "HTTP://10.0.0.2:8080"),
    "/dir/rel": moved(302, "page"),
    "/dir/rel?a=/b/c": moved(302, "page"),
    "/dir/dot": moved(302, "./page"),
    "/dir/up": moved(302, "../page"),
    "/a/b/upup": moved(302, "../../../page?q=1"),
    "/dir/query": moved(302, "?q=2"),
    "/dir/colon": moved(302, "a?b=c:d"),
    "/blank": moved(302, "/two words  "),
    "/frag": moved(302, "/dir/page#part"),
    "/1": moved(302, "/2"), "/2": moved(302, "/3"), "/3": moved(302, "/4"),
    "/4": moved(302, "/5"), "/5": moved(302, "/end"),
    "/loop": moved(302, "/loop"),
    "/tls": moved(301, S + "/dir/page"),
    "/tlsport": moved(301, S + ":4437/dir/page"),
    "/plain": moved(302, H + "/dir/page"),
    "/dead": moved(302, H + ":81/x"),
    "/name": moved(302, "http://no.such.name/x"),
    # Not followed
    "/noloc": b"HTTP/1.1 302 Found\r\n\r\nNowhere",
    "/300": moved(300, "/dir/page"),
    "/304": moved(304, "/dir/page"),
    "/ftp": moved(302, "ftp://10.0.0.2/x"),
    "/mail": moved(302, "mailto:a@example.com"),
    "/onlyfrag": moved(302, "#part"),
    "/badport": moved(302, H + ":99999/"),
    "/long": moved(302, "/" + "x" * 600),
    "/longjoin": moved(302, "x" * 520),
}


class Case(NamedTuple):
    """A URL, read by size bytes, and what the program must print: the
    last result, the status, the body, the redirects, the URL at the end
    when it is another, and the Location."""
    name: str
    url: str
    size: int = 700
    end: int = TEOF
    status: int = 200
    body: bytes = b""
    redirects: int = 0
    last: Optional[str] = None
    location: str = ""
    length: int = -1
    opened: int = 0
    alert: int = 0


def hop(name: str, path: str, last: str, location: str = "", redirects: int = 1,
        base: str = H) -> Case:
    """A redirect that is followed to a page, whose body is its path."""
    path_at = last.find("/", 8)
    body = last[path_at:].split("#")[0].replace(" ", "%20") if path_at > 0 else "/"
    return Case(name, base + path, body=body.encode(), redirects=redirects, last=last)


def kept(name: str, path: str, status: int, location: str, body: bytes = b"Moved\n",
         base: str = H, redirects: int = 0, last: Optional[str] = None) -> Case:
    """A redirect that is not followed."""
    return Case(name, base + path, status=status, body=body, location=location,
                redirects=redirects, last=last)


CASES = [
    Case("a page up to the close", H + "/x/y?z", body=b"/x/y?z"),
    Case("no path, a /", H, body=b"/"),
    Case("a query without a path", H + "?q=1", body=b"/?q=1"),
    Case("a blank in the path, as %20", H + "/a b", body=b"/a%20b"),
    Case("a fragment, not sent", H + "/a#b", body=b"/a"),
    Case("the scheme in upper case, and a port", "HTTP://10.0.0.2:8080/p", body=b"/p"),
    Case("Content-Length shorter than what comes", H + "/len", body=b"Hello", length=5),
    Case("lines that end in LF alone", H + "/lf", body=b"ab", length=2),
    Case("Content-Length 0", H + "/empty", length=0),
    Case("a status of 100 before the answer", H + "/100", body=b"after"),
    Case("a status of 404 with its body", H + "/404", status=404, body=b"No such page"),
    Case("a status of 204", H + "/204", status=204),
    Case("20000 bytes", H + "/big", body=BIG, length=20000),
    Case("20000 bytes, 7 at a time", H + "/big", 7, body=BIG, length=20000),
    Case("long headers, and many", H + "/headers", body=b"body", length=4),
    Case("chunks, with an extension and a trailer", H + "/chunks", body=b"Hello, World"),
    Case("chunks, read 1 byte at a time", H + "/chunks", 1, body=b"Hello, World"),
    Case("20000 bytes in chunks of 1000", H + "/chunkbig", body=BIG),
    Case("20000 bytes in chunks, 7 at a time", H + "/chunkbig", 7, body=BIG),
    Case("chunks of 1 byte", H + "/chunkone", body=BIG[:300]),
    Case("a chunk's size in upper case", H + "/chunkupper", body=b"abcdefghijklmnopqrstuvwxyz"),
    Case("chunks count, not Content-Length", H + "/chunklen", body=b"four"),
    Case("no chunk but the last", H + "/chunkempty"),
    Case("a chunk cut short", H + "/chunkcut", end=SHORT, body=b"Hello"),
    Case("chunks without the last", H + "/chunkend", end=SHORT, body=b"Hello"),
    Case("a size that is no number", H + "/chunkbad", end=BAD, body=b"Hello"),
    Case("a size of 9 digits", H + "/chunkhuge", end=BAD),
    Case("a chunk longer than its size", H + "/chunkrun", end=BAD, body=b"Hel"),
    Case("an answer that is not HTTP", H + "/nothttp", end=BAD, status=0),
    Case("no answer", H + "/nothing", end=BAD, status=0),
    Case("the headers cut short", H + "/cut", end=SHORT, status=0),
    Case("the body cut short", H + "/short", end=SHORT, body=b"abc", length=10),
    hop("301 to a whole URL", "/r301", H + "/dir/page"),
    hop("302 to a path", "/r302", H + "/dir/page"),
    hop("303 to a relative path at the root", "/r303", H + "/dir/page"),
    hop("307 to another host and port, //", "/r307", H + ":8080/dir/page"),
    hop("308 to a host without a path", "/r308", "HTTP://10.0.0.2:8080"),
    hop("a relative path", "/dir/rel", H + "/dir/page"),
    hop("a relative path, from a query with a /", "/dir/rel?a=/b/c", H + "/dir/page"),
    hop("./", "/dir/dot", H + "/dir/page"),
    hop("../", "/dir/up", H + "/page"),
    hop("../ past the root", "/a/b/upup", H + "/page?q=1"),
    hop("a query alone", "/dir/query", H + "/dir/query?q=2"),
    hop("a relative path with a colon in its query", "/dir/colon", H + "/dir/a?b=c:d"),
    hop("a Location with a blank, and blanks at its end", "/blank", H + "/two words"),
    hop("a Location with a fragment", "/frag", H + "/dir/page#part"),
    hop("5 redirects", "/1", H + "/end", redirects=5),
    kept("the sixth redirect is not followed", "/loop", 302, "/loop", redirects=5),
    hop("http:// to https://", "/tls", S + "/dir/page"),
    hop("http:// to https:// on a port", "/tlsport", S + ":4437/dir/page"),
    Case("https://", S + "/s", body=b"/s"),
    Case("http:// on port 443 has TLS", H + ":443/s", body=b"/s"),
    Case("https://, 20000 bytes", S + "/big", body=BIG, length=20000),
    Case("https://, 20000 bytes in chunks", S + "/chunkbig", 300, body=BIG),
    hop("https:// to https://", "/dir/rel", S + "/dir/page", base=S),
    kept("https:// to http:// is not followed", "/plain", 302, H + "/dir/page", base=S),
    Case("https://, an answer that is not HTTP", S + "/nothttp", end=BAD, status=0),
    Case("https:// refused by an alert", S + ":4432/", opened=TLSALERT, end=0, status=0, alert=40),
    Case("a redirect to a port that refuses", H + "/dead", end=TREFUSED, status=0, redirects=1,
         last=H + ":81/x"),
    Case("a redirect to a name, with no DNS server", H + "/name", end=NODNS, status=0,
         redirects=1, last="http://no.such.name/x"),
    kept("302 without a Location", "/noloc", 302, "", b"Nowhere"),
    kept("300 is not followed", "/300", 300, "/dir/page"),
    kept("304 is not followed", "/304", 304, "/dir/page"),
    kept("ftp:// is not followed", "/ftp", 302, "ftp://10.0.0.2/x"),
    kept("mailto: is not followed", "/mail", 302, "mailto:a@example.com"),
    kept("a fragment alone is not followed", "/onlyfrag", 302, "#part"),
    kept("a port past 65535 is not followed", "/badport", 302, H + ":99999/"),
    kept("a Location too long is not followed", "/long", 302, ("/" + "x" * 600)[:527]),
    kept("one that is too long once joined", "/longjoin", 302, "x" * 520),
    Case("a port that refuses", H + ":81/", end=TREFUSED, status=0),
    Case("a name, with no DNS server", "http://example.com/", opened=NODNS, end=0, status=0),
] + [Case(f"no URL: {u!r}", u, opened=URL, end=0, status=0) for u in (
    "", "10.0.0.2/", "ftp://10.0.0.2/", "http:/10.0.0.2/", "http://", "http:///x", "http://:80/",
    "https://", H + ":/", H + ":0/", H + ":65536/", H + ":8x/", "http://a b/")]
CASES_32K = [
    Case("a page", H + "/x", body=b"/x"),
    hop("a redirect", "/r302", H + "/dir/page"),
    Case("https://", S + "/x", opened=NOTLS, end=0, status=0),
    Case("a redirect to https://", H + "/tls", end=NOTLS, status=0, redirects=1,
         last=S + "/dir/page"),
    Case("a page after it", H + "/x", body=b"/x"),
]

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail}"))
    if ok:
        passed += 1
    else:
        failed += 1


class Plain(Script):
    """A server of HTTP: the answer of the request's path, or the path
    itself, then its FIN."""

    def __init__(self, requests: List[bytes]) -> None:
        self.requests = requests
        self.request = b""

    def on_data(self, c: Conn, data: bytes) -> None:
        self.request += data
        if b"\r\n\r\n" in self.request and not c.fin_queued:
            self.requests.append(self.request)
            path = self.request.split(b" ")[1].decode("latin-1")
            c.send(ANSWERS.get(path, OK + b"\r\n" + path.encode("latin-1")))
            c.close()


def free_port() -> int:
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        port: int = s.getsockname()[1]
        return port


def run(rom: str, cases: List[Case], scripts: Dict[int, Callable[[], Script]], card: str,
        tmp: str) -> List[str]:
    """The program run on the cases under the ROM: the lines that it prints."""
    peer = Peer()
    for port, script in scripts.items():
        peer.listen(port, script)
    peer.emu_port = free_port()
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    image = os.path.join(tmp, "http.bin")
    with open(image, "w") as f:
        f.write(open(rom).read() + open(PROGRAM).read())
    inp = os.path.join(tmp, "input")
    with open(inp, "w") as f:
        f.write("SYS 0x40000\r" + "".join(f"{c.size} {c.url}\r" for c in cases) + ".\rHALT\r")
    cmd = [NICEEMU, "-i", inp, "-n", str(STEPS), "--eth-udp", f"127.0.0.1:{peer.emu_port}",
           "--eth-peer", f"127.0.0.1:{peer.port}", "--sd0", card, image]
    try:
        out = subprocess.run(cmd, capture_output=True, timeout=600).stdout.decode("latin-1")
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode("latin-1")
    peer.stop = True
    thread.join()
    out = out.replace("\r", "")
    name = os.path.basename(rom)
    check(f"{name}: the program returns 0", "Returned 00000000" in out, repr(out[-400:]))
    return out.split("\n")


def verify(rom: str, cases: List[Case], lines: List[str]) -> None:
    """The lines of each case against what it says."""
    at = [i for i, line in enumerate(lines) if line.startswith("=")]
    for k, c in enumerate(cases):
        got = lines[at[k]:at[k] + 4] if k < len(at) else []
        total = 0
        for b in c.body:
            total = (total * 31 + b) & 0xFFFFFFFF
        shown = "".join("~" if b < 32 else chr(b) for b in c.body[:60])
        want = [f"={c.opened} {c.end} {c.status} {c.length} {c.redirects} {c.alert} "
                f"{len(c.body)} {total:08x}", f"U {c.last or c.url}", f"L {c.location}",
                f"B {shown}"]
        check(f"{rom}: {c.name}", got == want, f"{got!r}, expected {want!r}")
    for text in ("A byte past", "A word past", "did not stay", "No info", "The close failed"):
        check(f"{rom}: no line of {text!r}", not any(text in line for line in lines))
    errors = [line for line in lines if line.startswith("E ")]
    want_errors = f"E 0 0 0 {THANDLE} {THANDLE} {THANDLE} {TSIZE}"
    check(f"{rom}: the entries' errors", errors == [want_errors], repr(errors))


def main() -> None:
    for path in (NICEEMU, MONITOR, MONITOR_32K, PROGRAM):
        if not os.path.exists(path):
            sys.exit(f"httptest.py: no {path}; make httptest builds it")
    with tempfile.TemporaryDirectory() as tmp:
        certs = make_certs(tmp, "http.test")
        ctx = server_context(certs["leaf.pem"], certs["key.pem"])
        p256 = server_context(certs["leaf.pem"], certs["key.pem"], group="prime256v1")
        card = os.path.join(tmp, "card.img")
        root_card(card, certs["root.der"], new=True)
        plain: List[bytes] = []
        tls: List[bytes] = []
        scripts: Dict[int, Callable[[], Script]] = {
            80: lambda: Plain(plain),
            8080: lambda: Plain(plain),
            443: lambda: Tls(ctx, Http(ANSWERS, tls)),
            4437: lambda: Tls(ctx, Http(ANSWERS, tls)),
            4432: lambda: Tls(p256, Echo([1], 1)),
        }
        verify("rom_test", CASES, run(MONITOR, CASES, scripts, card, tmp))
        check("the first request", plain[:1] == [
            b"GET /x/y?z HTTP/1.0\r\nHost: 10.0.0.2\r\nUser-Agent: NiceMon/V9.9\r\n"
            b"Connection: close\r\n\r\n"], repr(plain[:1]))
        check("the Host has the port", any(
            r.startswith(b"GET /p ") and b"\r\nHost: 10.0.0.2:8080\r\n" in r for r in plain))
        check("the request over TLS", b"GET /s HTTP/1.0\r\nHost: 10.0.0.2\r\n"
              b"User-Agent: NiceMon/V9.9\r\nConnection: close\r\n\r\n" in tls, repr(tls[:3]))
        check("nothing went from https:// to http://",
              sum(r.startswith(b"GET /plain ") for r in tls) == 1)
        verify("rom_test_32k", CASES_32K, run(MONITOR_32K, CASES_32K, scripts, card, tmp))
    print(f"{passed} of {passed + failed} checks passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
