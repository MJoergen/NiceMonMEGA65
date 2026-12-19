"""A TLS 1.3 server on tcppeer.py's frames, for the tests of the ROM's TLS
client (doc/TLS.md, issue #235), in niceemu with --eth-udp and
--eth-peer.

Tls is a Script of tcppeer.py whose bytes go through an SSLObject of
Python's ssl, the server's side, in memory: what the board sends is fed
to it, and what it writes goes to the board. Its App decides what the
server does once the handshake is over: Echo sends back what it reads, in
records of the sizes given, Page answers a request with a page and then
close_notify, and Http answers requests of HTTP by their paths. Raw is
a server of its own records, for the faults that ssl cannot be made to
send. make_certs makes the test's certificates with the
cryptography package: a root, a leaf for a name, signed by it, the bad
chains of chains(), those of ECDSA, and a card image with the roots,
which the client then knows (root_card). The server sends the leaf, and writes the secrets of its connections to a
key log, as SSLKEYLOGFILE has them, which a test compares with those of
the client.
"""

import datetime
import os
import ssl
from typing import Any, Dict, List, Optional

from lib.tcppeer import Conn, Script


class App:
    """What the server does with a connection after the handshake."""

    def on_open(self, t: "Tls", c: Conn) -> None:
        pass

    def on_text(self, t: "Tls", c: Conn, data: bytes) -> None:
        pass


class Tls(Script):
    """A TLS 1.3 server of ssl on a connection of tcppeer.py."""

    def __init__(self, ctx: ssl.SSLContext, app: App) -> None:
        self.app = app
        self.inc = ssl.MemoryBIO()
        self.out = ssl.MemoryBIO()
        self.obj = ctx.wrap_bio(self.inc, self.out, server_side=True)
        self.done = False               # the handshake is over
        self.notified = False           # the client's close_notify came
        self.error: Optional[str] = None
        self.text = bytearray()         # what the client sent

    def on_data(self, c: Conn, data: bytes) -> None:
        self.inc.write(data)
        self.pump(c)

    def on_fin(self, c: Conn) -> None:
        c.close()

    def pump(self, c: Conn) -> None:
        if not self.done and self.error is None:
            try:
                self.obj.do_handshake()
                self.done = True
                self.flush(c)
                self.app.on_open(self, c)
            except ssl.SSLWantReadError:
                pass
            except ssl.SSLError as e:
                self.error = str(e)
        while self.done and not self.notified and self.error is None:
            try:
                data = self.obj.read(65536)
            except ssl.SSLWantReadError:
                break
            except ssl.SSLZeroReturnError:
                self.notified = True
                break
            except ssl.SSLError as e:
                self.error = str(e)
                break
            if not data:                # what read gives at close_notify, too
                self.notified = True
                break
            self.text += data
            self.app.on_text(self, c, data)
        self.flush(c)

    def flush(self, c: Conn) -> None:
        out = self.out.read()
        if out:
            c.send(out)

    def write(self, c: Conn, data: bytes) -> None:
        """data in one record, for up to 16384 bytes."""
        self.obj.write(data)
        self.flush(c)

    def close(self, c: Conn) -> None:
        """close_notify, then the FIN."""
        try:
            self.obj.unwrap()
        except ssl.SSLError:
            pass
        self.flush(c)
        c.close()


class Echo(App):
    """Sends back what it reads, in records of the sizes given, in turn, as
    the bytes come, and the rest once n bytes came."""

    def __init__(self, sizes: List[int], n: int) -> None:
        self.sizes = sizes
        self.n = n
        self.held = bytearray()
        self.got = 0
        self.records: List[int] = []    # the sizes of the records sent

    def on_text(self, t: Tls, c: Conn, data: bytes) -> None:
        self.held += data
        self.got += len(data)
        while self.held:
            size = self.sizes[len(self.records) % len(self.sizes)]
            if len(self.held) < size and self.got < self.n:
                break
            part = bytes(self.held[:size])
            del self.held[:size]
            t.write(c, part)
            self.records.append(len(part))


class Page(App):
    """Answers the first request, up to a blank line, with page, in records
    of chunk bytes, then close_notify and the FIN."""

    def __init__(self, page: bytes, chunk: int) -> None:
        self.page = page
        self.chunk = chunk
        self.sent = False

    def on_text(self, t: Tls, c: Conn, data: bytes) -> None:
        if self.sent or b"\r\n\r\n" not in t.text:
            return
        self.sent = True
        for i in range(0, len(self.page), self.chunk):
            t.write(c, self.page[i:i + self.chunk])
        t.close(c)


class Http(App):
    """A server of HTTP/1.0: the answer of the request's path, from answers,
    or the path itself after a status line of 200, once the request's
    headers are in, then close_notify and the FIN. requests has the
    requests."""

    def __init__(self, answers: Dict[str, bytes], requests: List[bytes]) -> None:
        self.answers = answers
        self.requests = requests
        self.sent = False

    def on_text(self, t: Tls, c: Conn, data: bytes) -> None:
        if self.sent or b"\r\n\r\n" not in t.text:
            return
        self.sent = True
        request = bytes(t.text)
        self.requests.append(request)
        path = request.split(b" ")[1].decode() if b" " in request else "/"
        answer = self.answers.get(path, b"HTTP/1.0 200 OK\r\n\r\n" + path.encode())
        for i in range(0, len(answer), 4096):
            t.write(c, answer[i:i + 4096])
        t.close(c)


def server_context(cert: str, key: str, keylog: Optional[str] = None,
                   group: Optional[str] = None) -> ssl.SSLContext:
    """TLS 1.3 alone, with the chain and the key of the PEM files, the key
    log, and the one group, an ssl curve name, or OpenSSL's defaults."""
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_3
    ctx.load_cert_chain(cert, key)
    if keylog is not None:
        ctx.keylog_filename = keylog
    if group is not None:
        ctx.set_ecdh_curve(group)
    return ctx


def make_certs(folder: str, name: str) -> Dict[str, str]:
    """A root, and a leaf that it signs, for name and for the peer's
    address, 10.0.0.2, both RSA-2048 with SHA-256, valid from a day ago
    for 30 days, in folder: the paths of root.pem, root.der, leaf.pem, the
    leaf with the root after it, and key.pem, the leaf's key, and a card
    image, card.img, of FAT32 with the root as NICE/ROOTS/TEST.DER, the
    one root that the client knows of the test's (root_card). An ECDSA
    root of P-384, root_ec.der, is NICE/ROOTS/TESTEC.DER beside it, and
    eckey.pem and eckey384.pem are the keys of its leaves, of P-256 and
    P-384. Beside them, chains.json has the chains of chains(), in
    hex."""
    import ipaddress
    import json
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, rsa
    from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

    now = datetime.datetime.now(datetime.timezone.utc)
    start, end = now - datetime.timedelta(days=1), now + datetime.timedelta(days=30)
    der = serialization.Encoding.DER

    def cert(subject: str, issuer: str, key: Any, signer: Any, ca: bool,
             names: Optional[List[str]] = None, dates: Any = (start, end),
             critical: bool = False, hash: Any = None, eku: Optional[List[Any]] = None,
             eku_critical: bool = False) -> Any:
        b = (x509.CertificateBuilder()
             .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, subject)]))
             .issuer_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, issuer)]))
             .public_key(key.public_key()).serial_number(x509.random_serial_number())
             .not_valid_before(dates[0]).not_valid_after(dates[1])
             .add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True))
        if names is not None:
            b = b.add_extension(x509.SubjectAlternativeName(
                [x509.DNSName(n) for n in names] +
                [x509.IPAddress(ipaddress.IPv4Address("10.0.0.2"))]), critical=False)
        if eku is not None:
            b = b.add_extension(x509.ExtendedKeyUsage(eku), critical=eku_critical)
        if critical:
            b = b.add_extension(x509.UnrecognizedExtension(
                x509.ObjectIdentifier("1.3.6.1.4.1.55555.1"), b"\x05\x00"), critical=True)
        return b.sign(signer, hash or hashes.SHA256())

    root_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    root = cert("NiceMon test root", "NiceMon test root", root_key, root_key, True)
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    leaf = cert(name, "NiceMon test root", key, root_key, False, [name])
    # The chains of chains(): the leaf's key in each, the CAs' of one more
    other_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    ca_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    old = (now - datetime.timedelta(days=60), now - datetime.timedelta(days=30))
    bad = bytearray(leaf.public_bytes(der))
    bad[-1] ^= 1
    inter = ["NiceMon test CA %d" % k for k in range(5)]

    def ladder(n: int) -> List[bytes]:
        up = ["NiceMon test root"] + inter[:n]
        cas = [cert(up[k + 1], up[k], ca_key, root_key if k == 0 else ca_key, True)
               for k in range(n)]
        return [cert(name, up[n], key, ca_key, False, [name]).public_bytes(der)] + \
            [c.public_bytes(der) for c in reversed(cas)]
    chains = {
        "other": [cert(name, "NiceMon test root", key, root_key, False, ["other.test"])],
        "noname": [cert(name, "NiceMon test root", key, root_key, False)],
        "expired": [cert(name, "NiceMon test root", key, root_key, False, [name], old)],
        "unknown": [cert(name, "NiceMon other root", key, other_key, False, [name])],
        "critical": [cert(name, "NiceMon test root", key, root_key, False, [name],
                          critical=True)],
    }
    out = {k: [c.public_bytes(der).hex() for c in v] for k, v in chains.items()}
    out["badsig"] = [bytes(bad).hex()]
    out["chain"] = [d.hex() for d in ladder(2)]
    out["deep"] = [d.hex() for d in ladder(5)]
    # The test root cross-signed by the other root, its key the root's, sent
    # after a leaf under one CA: the way through the certificates sent goes
    # past the card's root
    cross = cert("NiceMon test root", "NiceMon other root", root_key, other_key, True)
    out["cross"] = [d.hex() for d in ladder(1)] + [cross.public_bytes(der).hex()]
    out["leaf"] = [leaf.public_bytes(der).hex()]
    # extendedKeyUsage: a leaf for clients alone; a leaf for servers under
    # a CA for clients alone, sent with it; and a leaf whose serverAuth is
    # critical
    client, server = ExtendedKeyUsageOID.CLIENT_AUTH, ExtendedKeyUsageOID.SERVER_AUTH
    out["ekuclient"] = [cert(name, "NiceMon test root", key, root_key, False, [name],
                             eku=[client]).public_bytes(der).hex()]
    ekuca = [cert(name, inter[0], key, ca_key, False, [name], eku=[server]),
             cert(inter[0], "NiceMon test root", ca_key, root_key, True, eku=[client])]
    out["ekuca"] = [c.public_bytes(der).hex() for c in ekuca]
    out["ekucrit"] = [cert(name, "NiceMon test root", key, root_key, False, [name],
                           eku=[server], eku_critical=True).public_bytes(der).hex()]
    # A Certificate message of 17000 bytes with its header, more than the
    # client has room for: the leaf four times, which are all that it
    # reads, and an entry of zeros
    big = [leaf.public_bytes(der)] * 4
    big.append(bytes(17000 - 8 - sum(len(d) + 5 for d in big) - 5))
    out["bigcert"] = [d.hex() for d in big]
    # ECDSA: a root and a CA of P-384, signed with SHA-384, and leaves of
    # P-256, signed with SHA-256, and of P-384, with SHA-384
    ec_root_key = ec.generate_private_key(ec.SECP384R1())
    ec_ca_key = ec.generate_private_key(ec.SECP384R1())
    ec_key = ec.generate_private_key(ec.SECP256R1())
    ec384_key = ec.generate_private_key(ec.SECP384R1())
    sha384 = hashes.SHA384()
    ec_root = cert("NiceMon test ECC root", "NiceMon test ECC root", ec_root_key, ec_root_key,
                   True, hash=sha384)
    ec_ca = cert("NiceMon test ECC CA", "NiceMon test ECC root", ec_ca_key, ec_root_key, True,
                 hash=sha384).public_bytes(der)
    ec_leaf = cert(name, "NiceMon test ECC CA", ec_key, ec_ca_key, False, [name]).public_bytes(der)
    out["ec"] = [ec_leaf.hex(), ec_ca.hex()]
    out["ec384"] = [cert(name, "NiceMon test ECC CA", ec384_key, ec_ca_key, False, [name],
                         hash=sha384).public_bytes(der).hex(), ec_ca.hex()]
    bad = bytearray(ec_leaf)
    bad[-1] ^= 1
    out["ecbadsig"] = [bytes(bad).hex(), ec_ca.hex()]
    paths = {k: os.path.join(folder, k) for k in ("root.pem", "root.der", "leaf.pem", "key.pem",
                                                   "root_ec.der", "eckey.pem", "eckey384.pem",
                                                   "card.img", "chains.json")}
    pem = serialization.Encoding.PEM
    with open(paths["root.pem"], "wb") as f:
        f.write(root.public_bytes(pem))
    with open(paths["root.der"], "wb") as f:
        f.write(root.public_bytes(der))
    with open(paths["leaf.pem"], "wb") as f:
        f.write(leaf.public_bytes(pem) + root.public_bytes(pem))
    with open(paths["key.pem"], "wb") as f:
        f.write(key.private_bytes(pem, serialization.PrivateFormat.TraditionalOpenSSL,
                                  serialization.NoEncryption()))
    for k, ek in (("eckey.pem", ec_key), ("eckey384.pem", ec384_key)):
        with open(paths[k], "wb") as f:
            f.write(ek.private_bytes(pem, serialization.PrivateFormat.PKCS8,
                                     serialization.NoEncryption()))
    with open(paths["root_ec.der"], "wb") as f:
        f.write(ec_root.public_bytes(der))
    with open(paths["chains.json"], "w") as js:
        json.dump(out, js)
    root_card(paths["card.img"], paths["root.der"], new=True, ec_der=paths["root_ec.der"])
    return paths


def chains(paths: Dict[str, str]) -> Dict[str, List[bytes]]:
    """The chains of make_certs, each a leaf of its name, its key that of
    key.pem, and the CAs that a server sends after it: "leaf", the good
    leaf alone; "chain", one under two CAs of the root, sent with them;
    "deep", one under five; "cross", one under a CA, sent with it and
    with the root cross-signed by another root; "other", a leaf for other.test alone;
    "noname", one without subjectAltName; "expired", one whose validity
    ended 30 days ago; "unknown", one of another root; "badsig", the good
    leaf with a byte of its signature changed; "critical", one with
    a critical extension that the client does not know; "ekuclient", one
    whose extendedKeyUsage has clientAuth alone; "ekuca", one under a CA
    whose extendedKeyUsage has clientAuth alone, sent with it; "ekucrit",
    one with a critical extendedKeyUsage of serverAuth; and "bigcert",
    the good leaf four times and an entry of zeros, a Certificate
    message of 17000 bytes; and of ECDSA,
    "ec", a leaf of P-256 under a CA of P-384, of the root of
    root_ec.der, sent with it, "ec384", one of P-384, and "ecbadsig",
    the first with a byte of its signature changed. The leaves of "ec"
    and "ecbadsig" have the key of eckey.pem, and that of "ec384" the key
    of eckey384.pem."""
    import json
    with open(paths["chains.json"]) as f:
        return {k: [bytes.fromhex(h) for h in v] for k, v in json.load(f).items()}


def root_card(img: str, root_der: str, new: bool = False, ec_der: Optional[str] = None) -> None:
    """The root root_der as NICE/ROOTS/TEST.DER of the card image img, a
    new one of FAT32, 64 MiB, when new is set (mkfs.fat and mtools), and
    ec_der, if given, as NICE/ROOTS/TESTEC.DER."""
    import subprocess
    quiet: Dict[str, Any] = {"check": True, "stdout": subprocess.DEVNULL,
                             "stderr": subprocess.PIPE}
    if new:
        if os.path.exists(img):
            os.remove(img)
        with open(img, "wb") as f:
            f.truncate(64 * 1024 * 1024)
        subprocess.run(["mkfs.fat", "-F", "32", "-s", "1", img], **quiet)
        subprocess.run(["mmd", "-i", img, "::NICE"], **quiet)
    subprocess.run(["mmd", "-i", img, "::NICE/ROOTS"], **quiet)
    subprocess.run(["mcopy", "-i", img, root_der, "::NICE/ROOTS/TEST.DER"], **quiet)
    if ec_der is not None:
        subprocess.run(["mcopy", "-i", img, ec_der, "::NICE/ROOTS/TESTEC.DER"], **quiet)


def keylog_secrets(path: str) -> Dict[str, Dict[str, bytes]]:
    """The secrets of a key log: for each client random, in hex, its labels'
    secrets."""
    out: Dict[str, Dict[str, bytes]] = {}
    with open(path) as f:
        for line in f:
            parts = line.split()
            if len(parts) == 3 and not line.startswith("#"):
                out.setdefault(parts[1].lower(), {})[parts[0]] = bytes.fromhex(parts[2])
    return out


def _expand_label(secret: bytes, label: bytes, context: bytes, n: int) -> bytes:
    """HKDF-Expand-Label of RFC 8446 §7.1, for up to 32 bytes."""
    import hashlib
    import hmac
    full = b"tls13 " + label
    info = n.to_bytes(2, "big") + bytes([len(full)]) + full + bytes([len(context)]) + context
    return hmac.new(secret, info + b"\x01", hashlib.sha256).digest()[:n]


def _extract(salt: bytes, ikm: bytes) -> bytes:
    import hashlib
    import hmac
    return hmac.new(salt, ikm, hashlib.sha256).digest()


def _hs(kind: int, body: bytes) -> bytes:
    return bytes([kind]) + len(body).to_bytes(3, "big") + body


class Keys:
    """The key and the IV of one direction, of a traffic secret, and its
    sequence number."""

    def __init__(self, secret: bytes) -> None:
        from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
        self.secret = secret
        self.aead = ChaCha20Poly1305(_expand_label(secret, b"key", b"", 32))
        self.iv = _expand_label(secret, b"iv", b"", 12)
        self.seq = 0

    def nonce(self) -> bytes:
        n = bytes(a ^ b for a, b in zip(self.iv, self.seq.to_bytes(12, "big")))
        self.seq += 1
        return n

    def next(self) -> "Keys":
        return Keys(_expand_label(self.secret, b"traffic upd", b"", 32))


class Raw(Script):
    """A TLS 1.3 server of its own, of raw records, for what ssl cannot be
    made to send: its handshake is X25519, TLS_CHACHA20_POLY1305_SHA256,
    and the certificates of certs, the leaf first, with a
    CertificateVerify of key, RSA-PSS with SHA-256 for RSA, and ECDSA
    with the scheme of its curve for EC, and it echoes the client's data.
    Each message of its flight is a record, and one of more than 16384
    bytes goes on in the next. mode picks a change:

    - "split": the server's flight in records of 50 bytes, so that its
      messages go over records, and the next record follows the bytes of
      a message in one
    - "pad": the flight in one record, with 200 zeros of padding
    - "keyupdate": after the handshake, KeyUpdate with update_requested,
      then each echo with the next keys
    - "flip": a byte of the first encrypted record changed
    - "badfin": a wrong verify_data in Finished
    - "hrr": HelloRetryRequest, for a group that the client did not offer
    - "suite", "sid", "ext": a ServerHello with another suite, another
      session id, or an extension that the client did not ask for
    - "cr": CertificateRequest after EncryptedExtensions
    - "alert": the alert internal_error, 80, after ServerHello
    - "cut": half of the first encrypted record, then the FIN
    - "long": a record's header of 16641 bytes
    - "zero": a share of 0, which gives a shared secret of 0
    - "early": the application's data before Finished
    - "notify": close_notify in the handshake
    - "appalert": the alert internal_error, 80, for the client's first
      data, after the handshake
    - "badcv": a byte of CertificateVerify's signature changed
    - "scheme": CertificateVerify with rsa_pkcs1_sha256, which TLS 1.3
      does not allow there, or for EC with the scheme of the other curve
    - "rsaec": CertificateVerify of RSA with ecdsa_secp256r1_sha256

    alerts has the alerts that the client sent, decrypted where it could."""

    def __init__(self, certs: List[bytes], key: Any, mode: str = "") -> None:
        self.certs = certs
        self.key = key
        self.mode = mode
        self.buf = bytearray()
        self.transcript = bytearray()
        self.rkeys: Optional[Keys] = None   # the client's, of its records
        self.wkeys: Optional[Keys] = None   # the server's
        self.app_r: Optional[Keys] = None
        self.done = False
        self.alerts: List[int] = []
        self.text = bytearray()
        self.error: Optional[str] = None
        self.finished_ok = False

    # The records
    def record(self, c: Conn, kind: int, text: bytes, pad: int = 0) -> bytes:
        if self.wkeys is None:
            return bytes([kind, 3, 3]) + len(text).to_bytes(2, "big") + text
        inner = text + bytes([kind]) + bytes(pad)
        head = bytes([23, 3, 3]) + (len(inner) + 16).to_bytes(2, "big")
        return head + self.wkeys.aead.encrypt(self.wkeys.nonce(), inner, head)

    def on_fin(self, c: Conn) -> None:
        c.close()

    def on_data(self, c: Conn, data: bytes) -> None:
        self.buf += data
        while len(self.buf) >= 5:
            n = int.from_bytes(self.buf[3:5], "big")
            if len(self.buf) < 5 + n:
                return
            head, body = bytes(self.buf[:5]), bytes(self.buf[5:5 + n])
            del self.buf[:5 + n]
            try:
                self.take(c, head, body)
            except Exception as e:      # the test reads it
                self.error = repr(e)
                return

    def take(self, c: Conn, head: bytes, body: bytes) -> None:
        kind = head[0]
        if kind == 20:
            return
        if kind == 23 and self.rkeys is not None:
            inner = self.rkeys.aead.decrypt(self.rkeys.nonce(), body, head).rstrip(b"\0")
            kind, body = inner[-1], inner[:-1]
        if kind == 21:
            self.alerts.append(body[1])
            return
        if kind == 22 and body[0] == 1 and self.wkeys is None:
            self.hello(c, body)
        elif kind == 22 and body[0] == 20:
            self.finished(c, body)
        elif kind == 22 and body[0] == 24 and self.app_r is not None:
            self.rkeys = self.rkeys.next() if self.rkeys else None
        elif kind == 23:
            self.text += body
            self.echo(c, body)

    def hello(self, c: Conn, ch: bytes) -> None:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import ec, padding, x25519
        import hashlib
        self.transcript += ch
        sid = ch[39:39 + ch[38]]
        at = ch.find(bytes.fromhex("003300260024001d0020"))
        share = ch[at + 10:at + 42]
        if self.mode == "hrr":
            rnd = bytes.fromhex("CF21AD74E59A6111BE1D8C021E65B891C2A211167ABB8C5E079E09E2C8A8339C")
            ext = bytes.fromhex("002b00020304") + bytes.fromhex("003300020017")
            sh = _hs(2, b"\x03\x03" + rnd + bytes([len(sid)]) + sid + b"\x13\x03\x00"
                     + len(ext).to_bytes(2, "big") + ext)
            c.send(self.record(c, 22, sh))
            return
        priv = x25519.X25519PrivateKey.generate()
        pub = priv.public_key().public_bytes(serialization.Encoding.Raw,
                                             serialization.PublicFormat.Raw)
        if self.mode == "zero":
            pub = bytes(32)
        ext = bytes.fromhex("002b00020304") + bytes.fromhex("00330024001d0020") + pub
        if self.mode == "ext":
            ext += bytes.fromhex("000a00020000")
        suite = b"\x13\x01" if self.mode == "suite" else b"\x13\x03"
        if self.mode == "sid":
            sid = bytes(32)
        sh = _hs(2, b"\x03\x03" + os.urandom(32) + bytes([len(sid)]) + sid + suite + b"\x00"
                 + len(ext).to_bytes(2, "big") + ext)
        self.transcript += sh
        c.send(self.record(c, 22, sh))
        if self.mode in ("zero",):
            return
        shared = priv.exchange(x25519.X25519PublicKey.from_public_bytes(share))
        empty = hashlib.sha256(b"").digest()
        derived = _expand_label(_extract(bytes(32), bytes(32)), b"derived", empty, 32)
        hs = _extract(derived, shared)
        h = hashlib.sha256(self.transcript).digest()
        self.c_hs = _expand_label(hs, b"c hs traffic", h, 32)
        s_hs = _expand_label(hs, b"s hs traffic", h, 32)
        self.master = _extract(_expand_label(hs, b"derived", empty, 32), bytes(32))
        self.rkeys, self.wkeys = Keys(self.c_hs), Keys(s_hs)
        c.send(bytes.fromhex("140303000101"))
        if self.mode == "alert":
            c.send(self.record(c, 21, b"\x02\x50"))
            return
        if self.mode == "notify":
            c.send(self.record(c, 21, b"\x01\x00"))
            return
        msgs = [_hs(8, b"\x00\x00")]
        if self.mode == "cr":
            msgs.append(_hs(13, bytes.fromhex("0000050006000d0002") + b"\x08\x04"))
        cert = b"".join(len(d).to_bytes(3, "big") + d + b"\x00\x00" for d in self.certs)
        msgs.append(_hs(11, b"\x00" + len(cert).to_bytes(3, "big") + cert))
        for m in msgs:
            self.transcript += m
        content = (b" " * 64 + b"TLS 1.3, server CertificateVerify\x00"
                   + hashlib.sha256(self.transcript).digest())
        if isinstance(self.key, ec.EllipticCurvePrivateKey):
            big = self.key.curve.key_size == 384
            sig = self.key.sign(content, ec.ECDSA(hashes.SHA384() if big else hashes.SHA256()))
            scheme = b"\x05\x03" if big != (self.mode == "scheme") else b"\x04\x03"
        else:
            sig = self.key.sign(content, padding.PSS(mgf=padding.MGF1(hashes.SHA256()),
                                                     salt_length=32), hashes.SHA256())
            scheme = {"scheme": b"\x04\x01", "rsaec": b"\x04\x03"}.get(self.mode, b"\x08\x04")
        if self.mode == "badcv":
            sig = sig[:-1] + bytes([sig[-1] ^ 1])
        cv = _hs(15, scheme + len(sig).to_bytes(2, "big") + sig)
        self.transcript += cv
        msgs.append(cv)
        fkey = _expand_label(s_hs, b"finished", b"", 32)
        import hmac
        verify = hmac.new(fkey, hashlib.sha256(self.transcript).digest(), hashlib.sha256).digest()
        if self.mode == "badfin":
            verify = bytes([verify[0] ^ 1]) + verify[1:]
        fin = _hs(20, verify)
        self.transcript += fin
        msgs.append(fin)
        flight = b"".join(msgs)
        h = hashlib.sha256(self.transcript).digest()
        self.c_ap = _expand_label(self.master, b"c ap traffic", h, 32)
        s_ap = _expand_label(self.master, b"s ap traffic", h, 32)
        if self.mode == "split":
            out = b"".join(self.record(c, 22, flight[i:i + 50]) for i in range(0, len(flight), 50))
        elif self.mode == "pad":
            out = self.record(c, 22, flight, pad=200)
        elif self.mode == "early":
            out = self.record(c, 22, flight[:-len(fin)]) + self.record(c, 23, b"early")
        else:                           # a message a record, or more for a long one
            out = b"".join(self.record(c, 22, m[i:i + 16384])
                           for m in msgs for i in range(0, len(m), 16384))
        if self.mode == "flip":
            out = out[:20] + bytes([out[20] ^ 1]) + out[21:]
        if self.mode == "cut":
            n = int.from_bytes(out[3:5], "big")
            c.send(out[:5 + n // 2])
            c.close()
            return
        if self.mode == "long":
            out = bytes.fromhex("1703034101") + bytes(100)
        c.send(out)
        self.wkeys = Keys(s_ap)

    def finished(self, c: Conn, body: bytes) -> None:
        import hashlib
        import hmac
        fkey = _expand_label(self.c_hs, b"finished", b"", 32)
        want = hmac.new(fkey, hashlib.sha256(self.transcript).digest(), hashlib.sha256).digest()
        self.finished_ok = body[4:] == want
        self.rkeys = Keys(self.c_ap)
        self.app_r = self.rkeys
        self.done = True
        if self.mode == "keyupdate":
            c.send(self.record(c, 22, _hs(24, b"\x01")))
            assert self.wkeys is not None
            self.wkeys = self.wkeys.next()

    def echo(self, c: Conn, data: bytes) -> None:
        if self.mode == "appalert":
            c.send(self.record(c, 21, b"\x02\x50"))
            return
        c.send(self.record(c, 23, data))
