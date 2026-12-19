#!/usr/bin/env python3
"""Check the ROM's TLS client without a board (doc/TLS.md, issue #235).

It runs the ROM of the tests with tls/build/tlsnet.bin, the program of
tls/test/tlsnet.nasm, in niceemu with --eth-udp and --eth-peer, whose
frames go to lib/tcppeer.py, the host 10.0.0.2, with the TLS servers of
lib/tlspeer.py on its ports, and checks the results that the program
stores, and what the servers saw: the client's traffic secrets against
the server's key log, 64K bytes echoed in records of every size up to
16K, a page up to the server's close_notify, a second tls_open while
one holds the TLS area, and a server with no group in common, whose alert
ends tls_open.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. niceemu must be built, with make -C
nice_cpu/emulator build, and so must the ROM of the tests, with make
build/rom_test.bin, and the program, with make -C tls build/tlsnet.bin.
It needs Python's cryptography package for the certificates.
"""

import os
import re
import subprocess
import sys
import tempfile
import threading
from typing import Callable, Dict, List, Mapping, Tuple

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib.tcppeer import Peer, Script  # noqa: E402
from lib.tlspeer import (Echo, Page, Raw, Tls, chains, keylog_secrets, make_certs,  # noqa: E402
                         server_context)

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
MONITOR = os.path.join(REPO, "build", "rom_test.bin")
PROGRAM = os.path.join(REPO, "tls", "build", "tlsnet.bin")
RESULTS = 0x41100
N = 65536                               # the bytes of the echo
SIZES = [1, 2, 3, 15, 16, 17, 255, 256, 1000, 1023, 1024, 1025, 4095, 4096, 8191, 16383, 16384]
PAGE = bytes((i * 7 + (i >> 9)) & 0xFF for i in range(30000))
E_THANDLE, E_TTIMEOUT, E_TEOF, E_TLSBUSY = -50, -55, -57, -59
E_TLSCLOCK, E_TLSPROTO, E_TLSALERT, E_TLSTAG = -60, -61, -62, -63
E_TLSROOT, E_TLSSIG, E_TLSNAME, E_TLSDATE, E_TLSCERT = -64, -65, -66, -67, -68
# The Raw servers that break the protocol, from port 4440 on: the mode,
# tls_open's result, and the alert, the client's, or for MON_E_TLSALERT
# the server's
BAD = [
    ("flip", E_TLSTAG, 20),
    ("badfin", E_TLSPROTO, 51),
    ("hrr", E_TLSPROTO, 47),
    ("suite", E_TLSPROTO, 47),
    ("sid", E_TLSPROTO, 47),
    ("ext", E_TLSPROTO, 110),
    ("cr", E_TLSPROTO, 10),
    ("alert", E_TLSALERT, 80),
    ("cut", E_TLSPROTO, 50),
    ("long", E_TLSPROTO, 22),
    ("zero", E_TLSPROTO, 47),
    ("early", E_TLSPROTO, 10),
    ("notify", E_TLSALERT, 0),
    ("badcv", E_TLSSIG, 51),
    ("scheme", E_TLSPROTO, 47),
    # and those whose certificates do not pass, the chains of tlspeer.py's
    # chains()
    ("other", E_TLSNAME, 42),
    ("noname", E_TLSNAME, 42),
    ("expired", E_TLSDATE, 45),
    ("unknown", E_TLSROOT, 48),
    ("badsig", E_TLSSIG, 42),
    ("critical", E_TLSCERT, 42),
    ("deep", E_TLSROOT, 48),
    ("bigcert", E_TLSCERT, 42),
    # and those of ECDSA, of EC_RAW
    ("ecbadcv", E_TLSSIG, 51),
    ("ecscheme", E_TLSPROTO, 47),
    ("rsaec", E_TLSPROTO, 47),
    ("ecbadsig", E_TLSSIG, 42),
    # and those of extendedKeyUsage
    ("ekuclient", E_TLSCERT, 42),
    ("ekuca", E_TLSCERT, 42),
]
GOOD = ["split", "pad", "keyupdate", "chain", "cross", "ec", "ec384", "ekucrit"]  # from port 4480 on
# The Raw servers of ECDSA: the chain of tlspeer.py's chains(), the key
# of the leaf, eckey.pem, eckey384.pem, or key.pem, and Raw's mode
EC_RAW = {
    "ec": ("ec", "eckey.pem", ""),
    "ec384": ("ec384", "eckey384.pem", ""),
    "ecbadcv": ("ec", "eckey.pem", "badcv"),
    "ecscheme": ("ec", "eckey.pem", "scheme"),
    "rsaec": ("leaf", "key.pem", "rsaec"),
    "ecbadsig": ("ecbadsig", "eckey.pem", ""),
}
TCP_OPEN, TCP_PEER_CLOSED = 2, 3

passed = 0
failed = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passed, failed
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + ("" if ok or not detail else f": {detail}"))
    if ok:
        passed += 1
    else:
        failed += 1


def signed(w: int) -> int:
    return w - (1 << 32) if w & 0x80000000 else w


def pattern(n: int) -> bytes:
    """The bytes that tlsnet.nasm sends: i + 3 (i >> 8)."""
    return bytes((i + 3 * (i >> 8)) & 0xFF for i in range(n))


def page_hash(data: bytes) -> int:
    h = 0
    for b in data:
        h = (h * 31 + b) & 0xFFFFFFFF
    return h


def free_port() -> int:
    import socket
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        port: int = s.getsockname()[1]
        return port


def run(tmp: str, scripts: Mapping[int, Callable[[], Script]]) -> Tuple[List[int], int, Peer]:
    """tlsnet.bin run against a peer with scripts: the words it stores from
    RESULTS on, the number it returns, and the peer."""
    peer = Peer()
    for port, script in scripts.items():
        peer.listen(port, script)
    peer.emu_port = free_port()
    thread = threading.Thread(target=peer.run, daemon=True)
    thread.start()
    image = os.path.join(tmp, "tlsnet.full.bin")
    with open(image, "w") as f:
        f.write(open(MONITOR).read() + open(PROGRAM).read())
    inp = os.path.join(tmp, "input")
    with open(inp, "w") as f:
        f.write("SYS 0x40000\rHALT\r")
    out = ""
    try:
        res = subprocess.run(
            [NICEEMU, "-i", inp, "-d", f"{RESULTS:#x}:256", "--eth-udp",
             f"127.0.0.1:{peer.emu_port}", "--eth-peer", f"127.0.0.1:{peer.port}",
             "--sd0", os.path.join(tmp, "card.img"), image],
            capture_output=True, timeout=600)
        out = res.stdout.decode("latin-1").replace("\r", "")
    except subprocess.TimeoutExpired as e:
        out = (e.stdout or b"").decode("latin-1").replace("\r", "")
        check("tlsnet.bin: niceemu halts", False, "timeout")
    peer.stop = True
    thread.join()
    words: Dict[int, int] = {}
    for m in re.finditer(r"^([0-9A-Fa-f]{8}):((?: [0-9A-Fa-f]{8})+)", out, re.M):
        a = int(m[1], 16)
        for k, w in enumerate(m[2].split()):
            words[a + k] = int(w, 16)
    n = re.search(r"Returned ([0-9A-F]{8})", out)
    check("tlsnet.bin: the program returns", n is not None, out[-800:])
    value = signed(int(n[1], 16)) if n else -1
    return [words.get(RESULTS + k, 0) for k in range(max(value, 0))], value, peer


class Results:
    """The program's results, read in the order it stores them."""

    def __init__(self, words: List[int]) -> None:
        self.words = words
        self.at = 0

    def take(self) -> int:
        w = self.words[self.at] if self.at < len(self.words) else 0
        self.at += 1
        return w

    def bytes(self, n: int) -> bytes:
        return b"".join(self.take().to_bytes(4, "little") for _ in range(n // 4))

    def expect(self, name: str, want: int) -> int:
        got = signed(self.take())
        check(f"{name}: {want}", got == want, f"got {got}")
        return got


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        certs = make_certs(tmp, "tls.test")
        keylog = os.path.join(tmp, "keys.log")
        ctx = server_context(certs["leaf.pem"], certs["key.pem"], keylog)
        p256 = server_context(certs["leaf.pem"], certs["key.pem"], group="prime256v1")
        apps: Dict[int, Tls] = {}
        raws: Dict[int, Raw] = {}
        from cryptography.hazmat.primitives import serialization
        from cryptography import x509
        leaf_der = x509.load_pem_x509_certificate(open(certs["leaf.pem"], "rb").read()).public_bytes(
            serialization.Encoding.DER)
        key = serialization.load_pem_private_key(open(certs["key.pem"], "rb").read(), None)

        bad_chains = chains(certs)

        def raw(port: int, mode: str) -> Callable[[], Script]:
            def script() -> Script:
                if mode in EC_RAW:
                    name, pem, change = EC_RAW[mode]
                    k = serialization.load_pem_private_key(open(certs[pem], "rb").read(), None)
                    raws[port] = Raw(bad_chains[name], k, change)
                elif mode in bad_chains:
                    raws[port] = Raw(bad_chains[mode], key)
                else:
                    raws[port] = Raw([leaf_der], key, mode)
                return raws[port]
            return script

        def server(port: int, make: Callable[[], Tls]) -> Callable[[], Script]:
            def script() -> Script:
                apps[port] = make()
                return apps[port]
            return script
        scripts = {
            4430: server(4430, lambda: Tls(ctx, Echo(SIZES, N))),
            4431: server(4431, lambda: Tls(ctx, Page(PAGE, 7000))),
            4432: server(4432, lambda: Tls(p256, Echo(SIZES, N))),
        }
        for k, (mode, _, _) in enumerate(BAD):
            scripts[4440 + k] = raw(4440 + k, mode)
        for k, mode in enumerate(GOOD):
            scripts[4480 + k] = raw(4480 + k, mode)
        scripts[4490] = raw(4490, "")
        words, value, peer = run(tmp, scripts)
        r = Results(words)
        secrets = keylog_secrets(keylog) if os.path.exists(keylog) else {}

        # Case A
        handle = r.take()
        check("A: tcp_open gives a handle", handle < 4, f"{handle:#x}")
        r.expect("A: tls_open", 0)
        client, server_secret = r.bytes(32), r.bytes(32)
        known = [s for s in secrets.values()
                 if s.get("CLIENT_TRAFFIC_SECRET_0") == client]
        check("A: the client's traffic secret is the server's", len(known) == 1,
              f"{client.hex()} not among {len(secrets)} connections")
        check("A: and the server's", bool(known)
              and known[0].get("SERVER_TRAFFIC_SECRET_0") == server_secret, server_secret.hex())
        r.expect("A: bytes sent", N)
        r.expect("A: bytes received", N)
        r.expect("A: bytes that differ", 0)
        echo = apps.get(4430)
        check("A: the server got the bytes sent", echo is not None and bytes(echo.text) == pattern(N))
        records = echo.app.records if echo is not None and isinstance(echo.app, Echo) else []
        check("A: records of every size up to 16K", all(s in records for s in SIZES),
              f"{sorted(set(records))}")
        r.expect("A: tls_state, TCP_OPEN", TCP_OPEN)
        r.expect("A: tls_close", 0)
        check("A: the server got close_notify", echo is not None and echo.notified)

        # Case B
        handle = r.take()
        check("B: tcp_open gives a handle", handle < 4, f"{handle:#x}")
        r.expect("B: tls_open", 0)
        r.expect("B: tls_open again, MON_E_TLSBUSY", E_TLSBUSY)
        r.expect("B: tls_state of another handle, MON_E_THANDLE", E_THANDLE)
        r.expect("B: tls_send of the request", 20)
        r.expect("B: the page's bytes", len(PAGE))
        got = r.take()
        check("B: the page's hash", got == page_hash(PAGE), f"{got:#x}")
        r.expect("B: MON_E_TEOF after close_notify", E_TEOF)
        page = apps.get(4431)
        check("B: the server got the request",
              page is not None and bytes(page.text) == b"GET /tn HTTP/1.0\r\n\r\n")
        r.expect("B: tls_state, MON_TCP_PEER_CLOSED", TCP_PEER_CLOSED)
        r.expect("B: tls_close", 0)

        # Case C
        handle = r.take()
        check("C: tcp_open gives a handle", handle < 4, f"{handle:#x}")
        r.expect("C: tls_open, MON_E_TLSALERT", E_TLSALERT)
        r.expect("C: the alert, handshake_failure", 40)

        # Case D
        for k, (mode, want, alert) in enumerate(BAD):
            raw_server = raws.get(4440 + k)
            r.take()                    # the handle
            got, got2 = signed(r.take()), signed(r.take())
            sent = raw_server.alerts if raw_server else []
            if want == E_TLSALERT:
                ok = got == want and got2 == alert
            else:
                ok = got == want and sent[-1:] == [alert]
            check(f"D: {mode}: tls_open {want}, alert {alert}", ok,
                  f"got {got}, R2 {got2}, the client's alerts {sent}")

        # Case E
        for k, mode in enumerate(GOOD):
            raw_server = raws.get(4480 + k)
            r.take()                    # the handle
            r.expect(f"E: {mode}: tls_open", 0)
            for i in range(2):
                r.expect(f"E: {mode}: echo {i + 1}, bytes", 10)
                r.expect(f"E: {mode}: echo {i + 1}, bytes that differ", 0)
            r.expect(f"E: {mode}: tls_close", 0)
            check(f"E: {mode}: the server checked Finished", raw_server is not None
                  and raw_server.finished_ok and raw_server.error is None,
                  raw_server.error or "" if raw_server else "")
            check(f"E: {mode}: the server got the bytes and close_notify", raw_server is not None
                  and bytes(raw_server.text) == pattern(10) * 2 and raw_server.alerts == [0],
                  f"{bytes(raw_server.text)!r} {raw_server.alerts}" if raw_server else "")
        # Case F
        r.take()                        # the handle
        r.expect("F: tls_open with the clock not set, MON_E_TLSCLOCK", E_TLSCLOCK)
        r.expect("F: and no alert", 0)
        clockless = raws.get(4490)
        check("F: before a byte is sent", clockless is None or not clockless.buf,
              repr(bytes(clockless.buf[:20])) if clockless else "")
        check("the program stores what the checks read", r.at == value, f"{r.at} of {value}")
        bad = [f"{p}: {a.error}" for p, a in apps.items() if a.error and p != 4432]
        check("no server failed", not bad, "; ".join(bad))
        del peer
    print(f"{passed}/{passed + failed} passed")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
