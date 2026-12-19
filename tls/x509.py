"""The fields of an X.509 certificate that the TLS image's client checks
(doc/TLS.md, "The certificates"), read from its DER with the Python
standard library alone, as tls_x509.nasm reads them: for roots.py, which
writes the anchors of the image, and for test/vectors.py, whose unit of
the parse compares the image's fields with these.

A field of bytes is an offset from the certificate's first byte and a
length. The names, the issuer's and the subject's, are whole TLVs, so
that a name is compared byte for byte, as DER writes one name one way.
"""

import calendar
from typing import Dict, List, Optional, Tuple

OID_RSA = bytes.fromhex("2A864886F70D010101")         # rsaEncryption
OID_SHA256_RSA = bytes.fromhex("2A864886F70D01010B")  # sha256WithRSAEncryption
OID_EC = bytes.fromhex("2A8648CE3D0201")              # id-ecPublicKey
OID_P256 = bytes.fromhex("2A8648CE3D030107")          # prime256v1
OID_P384 = bytes.fromhex("2B81040022")                # secp384r1
SALGS = [OID_SHA256_RSA,                              # the signature's algorithms, from 1,
         bytes.fromhex("2A864886F70D01010C"),         # sha384WithRSAEncryption
         bytes.fromhex("2A8648CE3D040302"),           # ecdsa-with-SHA256
         bytes.fromhex("2A8648CE3D040303")]           # ecdsa-with-SHA384
POINT = {OID_P256: 65, OID_P384: 97}                  # the bytes of a curve's point
OID_SAN = bytes.fromhex("551D11")                     # subjectAltName
OID_BC = bytes.fromhex("551D13")                      # basicConstraints
OID_KU = bytes.fromhex("551D0F")                      # keyUsage
OID_EKU = bytes.fromhex("551D25")                     # extendedKeyUsage
OID_SERVER = bytes.fromhex("2B06010505070301")        # its serverAuth
OID_ANY_EKU = bytes.fromhex("551D2500")               # and anyExtendedKeyUsage
CA_CA = 1                                             # ca: basicConstraints' cA,
CA_NOSRV = 2                                          # an extendedKeyUsage without the two
KU_NONE = 0xFFFFFFFF                                  # no keyUsage
SECONDS_MAX = 0xFFFFFFFF                              # a date from 2106 on


class Bad(Exception):
    """A certificate that cannot be parsed, or has a critical extension that
    is not known: MON_E_TLSCERT."""


def tl(d: bytes, i: int, end: int) -> Tuple[int, int, int]:
    """The TLV at d[i], before end: its tag, its content's first byte, and
    the byte after it. A length has up to 3 bytes after 0x80."""
    if i + 2 > end:
        raise Bad("short")
    tag, n = d[i], d[i + 1]
    i += 2
    if n & 0x80:
        k = n & 0x7F
        if not 1 <= k <= 3 or i + k > end:
            raise Bad("length")
        n = int.from_bytes(d[i:i + k], "big")
        i += k
    if i + n > end:
        raise Bad("long")
    return tag, i, i + n


def expect(d: bytes, i: int, end: int, tag: int) -> Tuple[int, int]:
    t, s, e = tl(d, i, end)
    if t != tag:
        raise Bad("tag %02X, not %02X" % (t, tag))
    return s, e


def seconds(d: bytes, tag: int, s: int, e: int) -> int:
    """A UTCTime, YYMMDDHHMMSSZ, or GeneralizedTime, YYYYMMDDHHMMSSZ, as
    seconds since 1970, 0 before it and SECONDS_MAX from 2106 on."""
    t = d[s:e]
    if tag == 0x17 and len(t) == 13:
        y = int(t[0:2])
        y += 2000 if y < 50 else 1900
        t = t[2:]
    elif tag == 0x18 and len(t) == 15:
        y = int(t[0:4])
        t = t[4:]
    else:
        raise Bad("time")
    if not all(0x30 <= c <= 0x39 for c in t[:10]) or t[10] != 0x5A:
        raise Bad("time")
    mo, dd, hh, mi, ss = (int(t[k:k + 2]) for k in range(0, 10, 2))
    if not (1 <= mo <= 12 and 1 <= dd <= 31 and hh < 24 and mi < 60 and ss < 60):
        raise Bad("time")
    if y < 1970:
        return 0
    if y >= 2106:
        return SECONDS_MAX
    return int(calendar.timegm((y, mo, dd, hh, mi, ss, 0, 0, 0)))


def parse(d: bytes) -> Dict[str, int]:
    """The fields of the certificate d: tbs, iss, sub, n, e, sig, and san
    as offsets with their lengths (tbs_len and so on), nb and na the dates,
    salg the signature's algorithm, 1 to 4 as SALGS has them, or 0, ca
    CA_CA for basicConstraints' cA, with CA_NOSRV for an extendedKeyUsage
    without serverAuth and anyExtendedKeyUsage, and ku the first byte of keyUsage, or
    KU_NONE. An EC key, of P-256 or P-384, has its point, 0x04 and x and y,
    as n, with e and e_len 0. n is 0 with n_len 0 for another key, or an
    RSA key with an exponent of more than 4 bytes, and san 0 with san_len
    0 when there is none."""
    f: Dict[str, int] = {"n": 0, "n_len": 0, "e": 0, "e_len": 0, "san": 0, "san_len": 0,
                         "ca": 0, "ku": KU_NONE}
    cs, ce = expect(d, 0, len(d), 0x30)
    t, ts, te = tl(d, cs, ce)
    if t != 0x30:
        raise Bad("tbs")
    f["tbs"], f["tbs_len"] = cs, te - cs
    i = ts
    t, s, e = tl(d, i, te)
    if t == 0xA0:                                     # the version
        i = e
    s, i = expect(d, i, te, 0x02)                     # the serial number
    s, i = expect(d, i, te, 0x30)                     # the signature's algorithm
    t, s, e = tl(d, i, te)                            # the issuer
    if t != 0x30:
        raise Bad("issuer")
    f["iss"], f["iss_len"] = i, e - i
    vs, i = expect(d, e, te, 0x30)                    # the validity
    t, s, e = tl(d, vs, i)
    f["nb"] = seconds(d, t, s, e)
    t, s, e2 = tl(d, e, i)
    f["na"] = seconds(d, t, s, e2)
    if e2 != i:
        raise Bad("validity")
    t, s, e = tl(d, i, te)                            # the subject
    if t != 0x30:
        raise Bad("subject")
    f["sub"], f["sub_len"] = i, e - i
    ks, i = expect(d, e, te, 0x30)                    # the key
    a, b = expect(d, ks, i, 0x30)
    o, oe = expect(d, a, b, 0x06)
    bs, be = expect(d, b, i, 0x03)
    if d[o:oe] == OID_RSA and be > bs and d[bs] == 0:
        rs, re_ = expect(d, bs + 1, be, 0x30)
        ns, ne = expect(d, rs, re_, 0x02)
        es, ee = expect(d, ne, re_, 0x02)
        if 1 <= ee - es <= 4:
            f["n"], f["n_len"], f["e"], f["e_len"] = ns, ne - ns, es, ee - es
    elif d[o:oe] == OID_EC:
        t, s, e = tl(d, oe, b)
        want = POINT.get(d[s:e], 0) if t == 0x06 else 0
        if want and be - bs == want + 1 and d[bs] == 0:
            f["n"], f["n_len"] = bs + 1, want
    while i < te:                                     # the unique ids, and the extensions
        t, s, e = tl(d, i, te)
        if t == 0xA3:
            extensions(d, s, e, f)
        i = e
    a, i = expect(d, te, ce, 0x30)                    # the signature's algorithm
    o, oe = expect(d, a, i, 0x06)
    f["salg"] = SALGS.index(d[o:oe]) + 1 if d[o:oe] in SALGS else 0
    s, e = expect(d, i, ce, 0x03)                     # the signature
    if e == s or d[s] != 0:
        raise Bad("signature")
    f["sig"], f["sig_len"] = s + 1, e - s - 1
    return f


def extensions(d: bytes, s: int, e: int, f: Dict[str, int]) -> None:
    ls, le = expect(d, s, e, 0x30)
    i = ls
    while i < le:
        xs, i = expect(d, i, le, 0x30)
        o, oe = expect(d, xs, i, 0x06)
        oid = d[o:oe]
        crit = False
        t, s2, e2 = tl(d, oe, i)
        if t == 0x01:
            crit = e2 > s2 and d[s2] != 0
            t, s2, e2 = tl(d, e2, i)
        if t != 0x04:
            raise Bad("extension")
        if oid == OID_SAN:
            a, b = expect(d, s2, e2, 0x30)
            f["san"], f["san_len"] = a, b - a
        elif oid == OID_BC:
            a, b = expect(d, s2, e2, 0x30)
            if b > a:
                t, s3, e3 = tl(d, a, b)
                if t == 0x01 and e3 > s3 and d[s3] != 0:
                    f["ca"] |= CA_CA
        elif oid == OID_EKU:
            a, b = expect(d, s2, e2, 0x30)
            f["ca"] |= CA_NOSRV
            while a < b:
                s3, a = expect(d, a, b, 0x06)
                if d[s3:a] in (OID_SERVER, OID_ANY_EKU):
                    f["ca"] &= CA_CA
        elif oid == OID_KU:
            a, b = expect(d, s2, e2, 0x03)
            f["ku"] = d[a + 1] if b - a >= 2 else 0
        elif crit:
            raise Bad("critical extension %s" % oid.hex())


def names(d: bytes, f: Dict[str, int]) -> List[Tuple[int, bytes]]:
    """The names of subjectAltName: (tag, bytes), 0x82 a DNS name and 0x87
    an IP address."""
    out: List[Tuple[int, bytes]] = []
    i, end = f["san"], f["san"] + f["san_len"]
    while i < end:
        t, s, e = tl(d, i, end)
        out.append((t, d[s:e]))
        i = e
    return out


def matches(d: bytes, f: Dict[str, int], host: str) -> bool:
    """Whether host is a name of the certificate's subjectAltName, as the
    image checks it: a DNS name, in either case, with a * as the whole
    first label for one label of the host, or an IP address, a.b.c.d."""
    h = host.lower().encode()
    ip: Optional[bytes] = None
    parts = host.split(".")
    if len(parts) == 4 and all(p.isdigit() and len(p) <= 3 and int(p) < 256 for p in parts):
        ip = bytes(int(p) for p in parts)
    for t, v in names(d, f):
        if t == 0x87 and ip is not None and v == ip:
            return True
        if t != 0x82:
            continue
        p = v.lower()
        if p == h:
            return True
        if p.startswith(b"*.") and b"." in h:
            first, rest = h.split(b".", 1)
            if first and p[2:] == rest:
                return True
    return False
