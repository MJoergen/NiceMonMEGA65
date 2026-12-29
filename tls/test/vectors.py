#!/usr/bin/env python3
"""Write the unit tests of the TLS image's pieces (doc/TLS.md, stage 1).

Each unit is a program, build/unit_NAME.nasm, which the Makefile joins
with the pieces, tls_lib.nasm to tls_rand.nasm, and runs in niceemu with
no ROM, and the lines that it must print, build/unit_NAME.expected. A
line is the number of a check, and the words that it gives, in hex, as
the byte window reads them: byte i of a buffer is bits 8(i mod 4)+7 to
8(i mod 4) of its word i / 4.

The answers come from the standards and from Python, never from the
program: the vectors of FIPS 180-4, RFC 4231, RFC 5869, RFC 8439, and
RFC 7748, and RFC 8032 as their documents print them, those of vectors/*.json, a subset
of Wycheproof's, with their results, and Python's hashlib, hmac, and
integers. It needs the standard library alone.

    vectors.py BUILD   writes the units into the folder BUILD
"""

import base64
import hashlib
import hmac
import json
import os
import random
import sys
from typing import Any, Callable, Dict, List, Optional, Tuple

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import x509  # noqa: E402
P25519 = 2**255 - 19


def words(data: bytes) -> List[int]:
    """The words of a packed buffer, 4 bytes a word, the last padded."""
    data = data + b"\0" * (-len(data) % 4)
    return [int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)]


def hexw(data: bytes) -> str:
    """The words of a packed buffer in hex, as the program's dump prints them."""
    return "".join("%08X" % w for w in words(data))


class Unit:
    """A program of checks, and the lines it must print."""

    def __init__(self, name: str, doc: str) -> None:
        self.name = name
        self.doc = doc
        self.code: List[str] = []
        self.data: List[str] = []
        self.expect: List[str] = []
        self.labels = 0

    def label(self) -> str:
        self.labels += 1
        return "d%d" % self.labels

    def buf(self, data: bytes, extra: int = 0) -> str:
        """A label of a packed buffer of data, and extra words after it."""
        lab = self.label()
        w = words(data) + [0] * extra or [0]
        self.data.append(lab)
        for i in range(0, len(w), 8):
            self.data.append(" " * 16 + ".DAT    " + ", ".join("0x%08X" % x for x in w[i:i + 8]))
        return lab

    def block(self, items: List[str]) -> str:
        """A label of words, given as text."""
        lab = self.label()
        self.data.append(lab)
        self.data.append(" " * 16 + ".DAT    " + ", ".join(items))
        return lab

    def ins(self, text: str) -> None:
        mnem, _, ops = text.partition(" ")
        cond = ""
        if mnem.startswith("?"):
            cond, mnem, ops = mnem, *ops.partition(" ")[::2]
        self.code.append("%-8s%-8s%-8s%s" % ("", cond, mnem, ops.strip()) if ops else
                         "%-8s%-8s%s" % ("", cond, mnem))

    def check(self, expect: str) -> None:
        """Start a line: the check's number. The code then dumps its words."""
        n = len(self.expect) + 1
        self.expect.append("%04X %s" % (n, expect))
        self.ins("MOVE R1, %d" % n)
        self.ins("CALL t_line")

    def dump(self, lab: str, nwords: int) -> None:
        self.ins("MOVE R1, %s" % lab)
        self.ins("MOVE R2, %d" % nwords)
        self.ins("CALL t_dump")

    def dump_r1(self) -> None:
        self.ins("CALL t_word")

    def text(self) -> str:
        head = "".join("; " + line + "\n" for line in self.doc.split("\n"))
        body = "\n".join(self.code)
        return (head + "; Written by tls/test/vectors.py.\n\n_main\n" + body + "\n" +
                " " * 16 + "CALL    t_end\n" + " " * 16 + "CLR     R1\n" + " " * 16 + "RET\n\n" +
                "\n".join(self.data) + "\n")


# The printing routines of every unit: t_line starts a line with the
# check's number in R1, t_dump prints R2 words at R1, t_word the word
# R1, and t_end ends the last line
PRINT = """
; t_line: a new line, and the number R1 in 4 hex digits and a blank
t_line
                PUSH    R1
                CMP     R1, 1
        ?Z      JMPR    :+
                MOVE    R1, 10
                CALL    _nice_putc
:
                POP     R1
                SHL     R1, R1, 16
                MOVE    R2, 4
                CALL    t_hex
                MOVE    R1, 0x20
                JMP     _nice_putc

; t_end: the end of the last line
t_end
                MOVE    R1, 10
                JMP     _nice_putc

; t_dump: the R2 words at R1 in hex
t_dump
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, R2
:
                MOVE    R1, @R7++
                CALL    t_word
                SUB[M]  R8, R8, 1
        ?!Z     JMPR    :-
                POP     R8
                POP     R7
                RET

; t_word: the word R1 in 8 hex digits
t_word
                MOVE    R2, 8
; t_hex: the top R2 digits of R1 in hex
t_hex
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, R2
:
                ROL     R7, R7, 4
                AND     R1, R7, 15
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 7
                CALL    _nice_putc
                SUB[M]  R8, R8, 1
        ?!Z     JMPR    :-
                POP     R8
                POP     R7
                RET
"""


def baddr(lab: str) -> str:
    return "0x20000000+4*" + lab


def sha_unit() -> Unit:
    u = Unit("sha", "SHA-256 of FIPS 180-4: its examples, and messages\n"
             "of 0 to 130 bytes and 1000000 'a' against hashlib.")
    out = u.buf(b"", 8)
    ctx = u.buf(b"", 26)
    msgs: List[Tuple[bytes, int]] = [(b"abc", 1), (b"", 1),
            (b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq", 1),
            (b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu", 1),
            (b"a" * 1000, 1000)]
    rnd = random.Random(1)
    for n in (1, 55, 56, 63, 64, 65, 119, 120, 128, 130):
        msgs.append((bytes(rnd.randrange(256) for _ in range(n)), 1))
    for data, times in msgs:
        lab = u.buf(data)
        u.check(hexw(hashlib.sha256(data * times).digest()))
        u.ins("MOVE R1, %s" % ctx)
        u.ins("CALL t_sha_init")
        u.ins("MOVE R9, %d" % times)
        u.code.append(":")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % baddr(lab))
        u.ins("MOVE R3, %d" % len(data))
        u.ins("CALL t_sha_add")
        u.ins("SUB[M] R9, R9, 1")
        u.ins("?!Z JMPR :-")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % out)
        u.ins("CALL t_sha_end")
        u.dump(out, 8)
    return u


def sha384_unit(bits: int = 384) -> Unit:
    u = Unit("sha%d" % bits, "SHA-%d of FIPS 180-4: its examples, 1000000 'a', a message\n"
             "of every length from 0 to 200 bytes, and one added in parts,\n"
             "against hashlib." % bits)
    nw = bits // 32
    out = u.buf(b"", nw)
    ctx = u.buf(b"", 50)
    hfn = hashlib.sha384 if bits == 384 else hashlib.sha512

    def run(parts: List[Tuple[str, int, int]], expect: bytes) -> None:
        u.check(hexw(expect))
        u.ins("MOVE R1, %s" % ctx)
        u.ins("CALL t_sha%d_init" % bits)
        for lab, n, times in parts:
            u.ins("MOVE R9, %d" % times)
            u.code.append(":")
            u.ins("MOVE R1, %s" % ctx)
            u.ins("MOVE R2, %s" % lab)
            u.ins("MOVE R3, %d" % n)
            u.ins("CALL t_sha384_add")
            u.ins("SUB[M] R9, R9, 1")
            u.ins("?!Z JMPR :-")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % out)
        u.ins("CALL t_sha%d_end" % bits)
        u.dump(out, nw)

    for data, times in [(b"abc", 1), (b"", 1),
                        (b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmn"
                         b"hijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu", 1),
                        (b"a" * 1000, 1000)]:
        run([(baddr(u.buf(data)), len(data), times)], hfn(data * times).digest())
    rnd = random.Random(bits)
    data = bytes(rnd.randrange(256) for _ in range(200))
    lab = baddr(u.buf(data))
    for n in range(201):
        run([(lab, n, 1)], hfn(data[:n]).digest())
    run([(lab, 100, 1), (lab + "+100", 13, 1), (lab + "+113", 87, 1)],
        hfn(data).digest())
    return u


ED_L = 2**252 + 27742317777372353535851937790883648493
ED_D = -121665 * pow(121666, P25519 - 2, P25519) % P25519


# A point of Ed25519 in extended coordinates, X, Y, Z, and T = XY / Z
EdPoint = Tuple[int, int, int, int]


def ed_add(a: EdPoint, b: EdPoint) -> EdPoint:
    """The sum of two points, of RFC 8032 §5.1.4."""
    p = P25519
    e = (a[1] - a[0]) * (b[1] - b[0]) % p
    f = (a[1] + a[0]) * (b[1] + b[0]) % p
    g = 2 * a[3] * b[3] * ED_D % p
    h = 2 * a[2] * b[2] % p
    e, h, f, g = f - e, f + e, h - g, h + g
    return e * f % p, g * h % p, f * g % p, e * h % p


def ed_mul(k: int, q: EdPoint) -> EdPoint:
    """The product k q."""
    r: EdPoint = (0, 1, 1, 0)
    while k:
        if k & 1:
            r = ed_add(r, q)
        q = ed_add(q, q)
        k >>= 1
    return r


def ed_decode(key: bytes) -> Optional[EdPoint]:
    """The point of an encoding, of RFC 8032 §5.1.3, or None."""
    p = P25519
    y = int.from_bytes(key, "little")
    sign, y = y >> 255, y & (2**255 - 1)
    if y >= p:
        return None
    x2 = (y * y - 1) * pow(ED_D * y * y + 1, p - 2, p) % p
    x = pow(x2, (p + 3) // 8, p)
    if x * x % p != x2:
        x = x * pow(2, (p - 1) // 4, p) % p
    if x * x % p != x2 or (x == 0 and sign):
        return None
    x = p - x if x & 1 != sign else x
    return x, y, 1, x * y % p


def ed_encode(q: EdPoint) -> bytes:
    """The encoding of a point."""
    inv = pow(q[2], P25519 - 2, P25519)
    x, y = q[0] * inv % P25519, q[1] * inv % P25519
    return (y | (x & 1) << 255).to_bytes(32, "little")


ED_B = ed_decode((4 * pow(5, P25519 - 2, P25519) % P25519).to_bytes(32, "little")) or (0, 1, 1, 0)


def ed_verify(pub: bytes, msg: bytes, sig: bytes) -> bool:
    """The check of a signature, of RFC 8032 §5.1.7, with no cofactor: R is
    S B - h A, encoded."""
    a, s = ed_decode(pub), int.from_bytes(sig[32:], "little")
    if a is None or s >= ED_L:
        return False
    h = int.from_bytes(hashlib.sha512(sig[:32] + pub + msg).digest(), "little") % ED_L
    minus = (-a[0], a[1], a[2], -a[3])
    return ed_encode(ed_add(ed_mul(s, ED_B), ed_mul(h, minus))) == sig[:32]


def ed_point(k: int) -> bytes:
    """The encoding of k B on Ed25519, of RFC 8032 §5.1, by Python's integers."""
    return ed_encode(ed_mul(k, ED_B))


def ed_sign(seed: bytes, msg: bytes) -> Tuple[bytes, bytes]:
    """The public key of the seed, and its signature of msg, of RFC 8032 §5.1.6."""
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little") & (2**254 - 8) | 2**254
    pub = ed_point(a)
    r = int.from_bytes(hashlib.sha512(h[32:] + msg).digest(), "little") % ED_L
    big_r = ed_point(r)
    k = int.from_bytes(hashlib.sha512(big_r + pub + msg).digest(), "little") % ED_L
    return pub, big_r + ((r + k * a) % ED_L).to_bytes(32, "little")


def ssh_str(data: bytes) -> bytes:
    """An SSH string: its length in 4 bytes, big-endian, and its bytes."""
    return len(data).to_bytes(4, "big") + data


def openssh_key(seed: bytes, comment: bytes, check: int, cipher: bytes = b"none",
                kdf: bytes = b"none", kdfopts: bytes = b"", keytype: bytes = b"ssh-ed25519",
                check2: Optional[int] = None, priv_pub: Optional[bytes] = None) -> str:
    """OpenSSH's private key file of the Ed25519 seed, as ssh-keygen -t ed25519
    writes it, byte for byte, with the check words, and with the faults of the
    other arguments."""
    pub = ed_sign(seed, b"")[0]
    priv = (check.to_bytes(4, "big") + (check if check2 is None else check2).to_bytes(4, "big") +
            ssh_str(keytype) + ssh_str(pub) + ssh_str(seed + (priv_pub or pub)) + ssh_str(comment))
    priv += bytes(range(1, 1 + (-len(priv) % 8)))
    body = (b"openssh-key-v1\0" + ssh_str(cipher) + ssh_str(kdf) + ssh_str(kdfopts) +
            (1).to_bytes(4, "big") + ssh_str(ssh_str(keytype) + ssh_str(pub)) + ssh_str(priv))
    b64 = base64.b64encode(body).decode()
    return ("-----BEGIN OPENSSH PRIVATE KEY-----\n" +
            "".join(b64[i:i + 70] + "\n" for i in range(0, len(b64), 70)) +
            "-----END OPENSSH PRIVATE KEY-----\n")


def sshkey_unit() -> Unit:
    u = Unit("sshkey", "SSH's host key: sk_parse of OpenSSH's key files of Ed25519, as\n"
             "ssh-keygen writes them, written here from Python's random, with\n"
             "their seed, public key, and fingerprint, and of broken ones, which\n"
             "give MON_E_SSHKEY, -69: a passphrase, another type, check words\n"
             "that differ, keys that differ, a bad character, a file cut short,\n"
             "another first line, and none.")
    key, fp = u.buf(b"", 16), u.buf(b"", 8)
    rnd = random.Random(22)
    seeds = [bytes(rnd.randrange(256) for _ in range(32)) for _ in range(3)]
    good = openssh_key(seeds[0], b"nicemon test key", 0x12345678)
    cases: List[Tuple[str, bool, bytes]] = [
        (good, True, seeds[0]),
        (openssh_key(seeds[1], b"", 0xFFFFFFFF), True, seeds[1]),
        (good.replace("\n", "\r\n"), True, seeds[0]),
        (openssh_key(seeds[2], b"x" * 300, 0), True, seeds[2]),
        (openssh_key(seeds[0], b"", 1, cipher=b"aes256-ctr", kdf=b"bcrypt",
                     kdfopts=ssh_str(bytes(16)) + (16).to_bytes(4, "big")), False, b""),
        (openssh_key(seeds[0], b"", 1, keytype=b"ssh-rsa"), False, b""),
        (openssh_key(seeds[0], b"", 1, check2=2), False, b""),
        (openssh_key(seeds[0], b"", 1, priv_pub=bytes(32)), False, b""),
        (good[:100] + "*" + good[101:], False, b""),
        (good[:200], False, b""),
        (good.replace("OPENSSH PRIVATE", "PRIVATE"), False, b""),
        ("", False, b"")]
    for text, ok, seed in cases:
        lab = u.buf(text.encode())
        if ok:
            pub = ed_sign(seed, b"")[0]
            blob = ssh_str(b"ssh-ed25519") + ssh_str(pub)
            u.check("00000000" + hexw(seed + pub) + hexw(hashlib.sha256(blob).digest()))
        else:
            u.check("FFFFFFBB")
        u.ins("MOVE R1, %s" % baddr(lab))
        u.ins("MOVE R2, %d" % len(text))
        u.ins("MOVE R3, %s" % key)
        u.ins("CALL sk_parse")
        u.dump_r1()
        if ok:
            u.dump(key, 16)
            u.ins("MOVE R1, %s+8" % key)
            u.ins("MOVE R2, %s" % fp)
            u.ins("CALL sk_fp")
            u.dump(fp, 8)
    return u


def ed25519_unit() -> Unit:
    u = Unit("ed25519", "Ed25519's signature of RFC 8032: its tests 1 to 3, and seeds and\n"
             "messages of Python's random against its §5.1.6 in Python, through\n"
             "ed25519_sign, and through the slices of the scalar product, 1, 7,\n"
             "and 64 bits at a time, and ed_modl of numbers near L and 2^512.")
    sig = u.buf(b"", 16)
    cases = [("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60", "",
              "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc"
              "61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b"),
             ("4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb", "72",
              "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458"
              "f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"),
             ("c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7", "af82",
              "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae6"
              "7f760984dc6594a7c15e9716ed28dc027beceea1ec40a")]
    rnd = random.Random(25519)
    for n in (1, 32, 111, 112, 127, 128, 129, 200):
        cases.append((bytes(rnd.randrange(256) for _ in range(32)).hex(),
                      bytes(rnd.randrange(256) for _ in range(n)).hex(), ""))
    runs = []
    for seed_h, msg_h, sig_h in cases:
        seed, msg = bytes.fromhex(seed_h), bytes.fromhex(msg_h)
        pub, want = ed_sign(seed, msg)
        assert not sig_h or want.hex() == sig_h, "the Python of RFC 8032 §5.1.6"
        runs.append((u.buf(seed), u.buf(pub), baddr(u.buf(msg)), len(msg), want))
    for ls, lp, lm, n, want in runs:
        blk = u.block([ls, lp, lm, str(n), sig])
        u.check("00000000" + hexw(want))
        u.ins("MOVE R1, %s" % blk)
        u.ins("CALL t_ed25519")
        u.dump_r1()
        u.dump(sig, 16)
    frame = u.buf(b"", 181)
    for slice_bits, (ls, lp, lm, n, want) in zip((1, 7, 64), runs[1:4]):
        u.check(hexw(want))
        u.ins("PUSH R12")
        u.ins("MOVE R12, %s" % frame)
        u.ins("MOVE @ES_PUB[R12], %s" % lp)
        u.ins("MOVE @ES_MSG[R12], %s" % lm)
        u.ins("MOVE @ES_LEN[R12], %d" % n)
        u.ins("MOVE @ES_SIG[R12], %s" % sig)
        u.ins("MOVE R2, %s" % ls)
        u.ins("CALL ed_sign_start")
        u.code.append(":")
        u.ins("MOVE R1, %d" % slice_bits)
        u.ins("CALL ed_smul_slice")
        u.ins("CMP R1, 0")
        u.ins("?!Z JMPR :-")
        u.ins("CALL ed_sign_end")
        u.ins("POP R12")
        u.dump(sig, 16)
    vals = [0, 1, ED_L - 1, ED_L, ED_L + 1, 2 * ED_L, 2**252, 2**256 - 1, 2**512 - 1,
            ED_L * (2**259), ED_L * (2**259) - 1] + [rnd.getrandbits(512) for _ in range(5)]
    for v in vals:
        lv = u.buf(v.to_bytes(64, "little"))
        u.check(hexw((v % ED_L).to_bytes(32, "little")))
        u.ins("MOVE R1, %s" % sig)
        u.ins("MOVE R2, %s" % lv)
        u.ins("CALL ed_modl")
        u.dump(sig, 8)
    return u


def edverify_unit() -> Unit:
    u = Unit("edverify", "ed25519_verify of vectors/ed25519.json, Wycheproof's: 0 for a\n"
             "valid signature, and MON_E_SSHSIG for any other. Then a signature\n"
             "with a bit changed in R, S, the key, and the message, S + L, keys\n"
             "that are no encoding, with y not on the curve, p + 1, and x of 0\n"
             "with the sign 1, keys of the orders 1 and 2, messages of each\n"
             "length about SHA-512's blocks, and the slices, 1, 7, and 64 bits at\n"
             "a time.")
    cases: List[Tuple[bytes, bytes, bytes]] = []
    for g in json.load(open(os.path.join(HERE, "vectors", "ed25519.json")))["groups"]:
        for t in g["tests"]:
            case = (bytes.fromhex(g["key"]), bytes.fromhex(t["msg"]), bytes.fromhex(t["sig"]))
            # A key of a small order is acceptable: RFC 8032 takes it
            assert t["result"] == "acceptable" or ed_verify(*case) == (t["result"] == "valid"), t["id"]
            cases.append(case)
    rnd = random.Random(8032)

    def flip(data: bytes, bit: int) -> bytes:
        return (int.from_bytes(data, "little") ^ 1 << bit).to_bytes(len(data), "little")

    good: List[Tuple[bytes, bytes, bytes]] = []
    for n in (0, 1, 47, 48, 63, 64, 100, 175, 176, 200):
        msg = rnd.randbytes(n)
        pub, sig = ed_sign(rnd.randbytes(32), msg)
        good.append((pub, msg, sig))
    cases += good
    pub, msg, sig = good[4]
    for bit in (0, 100, 254, 255):
        cases += [(pub, msg, flip(sig, bit)), (pub, msg, flip(sig, 256 + bit - 4 * (bit > 251))),
                  (flip(pub, bit), msg, sig), (pub, flip(msg, bit), sig)]
    s = int.from_bytes(sig[32:], "little")
    cases.append((pub, msg, sig[:32] + (s + ED_L).to_bytes(32, "little")))
    big = ed_point(s)
    for y in (0, 1, 2, 7, P25519 - 1, P25519, P25519 + 1, 2**255 - 1):
        for sign in (0, 1):
            key = (y | sign << 255).to_bytes(32, "little")
            cases.append((key, msg, big + sig[32:]))
    found = [ed_verify(*c) for c in cases]
    # The key of the order 1 takes any S with R = S B, as h A is 0
    assert ed_verify((1).to_bytes(32, "little"), msg, big + sig[32:])
    runs = []
    for (pub, msg, sig), ok in zip(cases, found):
        lp, lm, ls = u.buf(pub), baddr(u.buf(msg)), u.buf(sig)
        runs.append((lp, lm, len(msg), ls))
        u.check("00000000" if ok else "FFFFFFB3")
        u.ins("MOVE R1, %s" % u.block([lp, lm, str(len(msg)), ls]))
        u.ins("CALL t_ed25519v")
        u.dump_r1()
    frame = u.buf(b"", 205)
    first = len(cases) - 16 - 17 - len(good)
    for slice_bits, (lp, lm, n, ls) in zip((1, 7, 64), runs[first:]):
        u.check("00000000")
        u.ins("PUSH R12")
        u.ins("MOVE R12, %s" % frame)
        u.ins("MOVE @ES_PUB[R12], %s" % lp)
        u.ins("MOVE @ES_MSG[R12], %s" % lm)
        u.ins("MOVE @ES_LEN[R12], %d" % n)
        u.ins("MOVE @ES_SIG[R12], %s" % ls)
        u.ins("CALL ed_vfy_start")
        u.code.append(":")
        u.ins("MOVE R1, %d" % slice_bits)
        u.ins("CALL ed_vfy_slice")
        u.ins("CMP R1, 0")
        u.ins("?!Z JMPR :-")
        u.ins("CALL ed_vfy_end")
        u.ins("POP R12")
        u.dump_r1()
    return u


def hmac_unit() -> Unit:
    u = Unit("hmac", "HMAC-SHA256 of RFC 4231's cases 1 to 4, 6, and 7, and a\n"
             "key of 64 bytes, and HKDF of RFC 5869's cases 1 to 3.")
    ctx = u.buf(b"", 60)
    out = u.buf(b"", 8)
    prk = u.buf(b"", 8)
    okm = u.buf(b"", 24)
    cases = [(b"\x0b" * 20, b"Hi There"), (b"Jefe", b"what do ya want for nothing?"),
             (b"\xaa" * 20, b"\xdd" * 50), (bytes(range(1, 26)), b"\xcd" * 50),
             (b"\xaa" * 131, b"Test Using Larger Than Block-Size Key - Hash Key First"),
             (b"\xaa" * 131, b"This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm."),
             (b"k" * 64, b"")]
    for key, msg in cases:
        k, m = u.buf(key), u.buf(msg)
        u.check(hexw(hmac.new(key, msg, hashlib.sha256).digest()))
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % baddr(k))
        u.ins("MOVE R3, %d" % len(key))
        u.ins("CALL hmac_init")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % baddr(m))
        u.ins("MOVE R3, %d" % len(msg))
        u.ins("CALL hmac_add")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % out)
        u.ins("CALL hmac_end")
        u.dump(out, 8)
    hk = [(b"\x0b" * 22, bytes(range(13)), bytes(range(0xf0, 0xfa)), 42),
          (bytes(range(0x50)), bytes(range(0x60, 0xb0)), bytes(range(0xb0, 0x100)), 82),
          (b"\x0b" * 22, b"", b"", 42)]
    for ikm, salt, info, length in hk:
        i, s, n = u.buf(ikm), u.buf(salt), u.buf(info)
        p = hmac.new(salt or b"\0" * 32, ikm, hashlib.sha256).digest()
        o, t, c = b"", b"", 1
        while len(o) < length:
            t = hmac.new(p, t + info + bytes([c]), hashlib.sha256).digest()
            o, c = o + t, c + 1
        u.check(hexw(p))
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % baddr(s))
        u.ins("MOVE R3, %d" % len(salt))
        u.ins("MOVE R4, %s" % baddr(i))
        u.ins("MOVE R5, %d" % len(ikm))
        u.ins("MOVE R6, %s" % prk)
        u.ins("CALL hkdf_extract")
        u.dump(prk, 8)
        u.check(hexw(o[:length]))
        u.ins("MOVE R1, %s" % okm)          # the buffer cleared: its last
        u.ins("MOVE R2, 24")                # word is part filled
        u.code.append(":")
        u.ins("CLR @R1++")
        u.ins("SUB[M] R2, R2, 1")
        u.ins("?!Z JMPR :-")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % baddr(prk))
        u.ins("MOVE R3, %s" % baddr(n))
        u.ins("MOVE R4, %d" % len(info))
        u.ins("MOVE R5, %s" % baddr(okm))
        u.ins("MOVE R6, %d" % length)
        u.ins("CALL hkdf_expand")
        u.dump(okm, (length + 3) // 4)
    return u


def poly1305(key: bytes, msg: bytes) -> bytes:
    """Poly1305 of RFC 8439 §2.5 on Python's integers."""
    r = int.from_bytes(key[:16], "little") & 0x0ffffffc0ffffffc0ffffffc0fffffff
    s = int.from_bytes(key[16:], "little")
    p, a = (1 << 130) - 5, 0
    for i in range(0, len(msg), 16):
        a = (a + int.from_bytes(msg[i:i + 16] + b"\1", "little")) * r % p
    return ((a + s) % (1 << 128)).to_bytes(16, "little")


def chacha20(key: bytes, counter: int, nonce: bytes, n: int) -> bytes:
    """n bytes of ChaCha20's key stream of RFC 8439 §2.3, from the block
    counter, of the 16 bytes of the counter and the nonce that OpenSSH's
    ChaCha20 has: a 64-bit counter, little-endian, then a 64-bit nonce."""
    def rotl(x: int, k: int) -> int:
        return ((x << k) | (x >> (32 - k))) & 0xFFFFFFFF

    def qr(s: List[int], a: int, b: int, c: int, d: int) -> None:
        s[a] = (s[a] + s[b]) & 0xFFFFFFFF
        s[d] = rotl(s[d] ^ s[a], 16)
        s[c] = (s[c] + s[d]) & 0xFFFFFFFF
        s[b] = rotl(s[b] ^ s[c], 12)
        s[a] = (s[a] + s[b]) & 0xFFFFFFFF
        s[d] = rotl(s[d] ^ s[a], 8)
        s[c] = (s[c] + s[d]) & 0xFFFFFFFF
        s[b] = rotl(s[b] ^ s[c], 7)
    out = b""
    while len(out) < n:
        st = ([0x61707865, 0x3320646E, 0x79622D32, 0x6B206574] + words(key) +
              words(counter.to_bytes(8, "little") + nonce))
        x = list(st)
        for _ in range(10):
            for a, b, c, d in ((0, 4, 8, 12), (1, 5, 9, 13), (2, 6, 10, 14), (3, 7, 11, 15),
                               (0, 5, 10, 15), (1, 6, 11, 12), (2, 7, 8, 13), (3, 4, 9, 14)):
                qr(x, a, b, c, d)
        out += b"".join(((x[i] + st[i]) & 0xFFFFFFFF).to_bytes(4, "little") for i in range(16))
        counter += 1
    return out[:n]


def ssh_seal(key: bytes, seq: int, packet: bytes) -> bytes:
    """A packet of chacha20-poly1305@openssh.com, its length's 4 bytes and
    the rest, encrypted with the key of 64 bytes, K_2 then K_1, and its tag
    after it."""
    nonce = seq.to_bytes(8, "big")
    head = bytes(a ^ b for a, b in zip(packet[:4], chacha20(key[32:], 0, nonce, 4)))
    body = bytes(a ^ b for a, b in zip(packet[4:], chacha20(key[:32], 1, nonce, len(packet) - 4)))
    return head + body + poly1305(chacha20(key[:32], 0, nonce, 32), head + body)


def sshcipher_unit() -> Unit:
    u = Unit("sshcipher", "SSH's cipher, chacha20-poly1305@openssh.com: sc_seal of packets\n"
             "of 12 to 4092 bytes, of sequence numbers up to 2^32 - 1, against\n"
             "ChaCha20 and Poly1305 in Python, then sc_len of their lengths,\n"
             "sc_open of each, and of each with a byte changed, in the length,\n"
             "the rest, or the tag, which gives MON_E_SSHTAG, -72, and keeps it.")
    rnd = random.Random(3)
    sizes = [12, 20, 28, 36, 60, 68, 1028, 4092] + [4 + 8 * rnd.randrange(1, 120) for _ in range(6)]
    seqs = [0, 1, 2, 0xFFFFFFFF, 0x01020304] + [rnd.randrange(1 << 32) for _ in range(9)]
    for size, seq in zip(sizes, seqs):
        key = bytes(rnd.randrange(256) for _ in range(64))
        packet = (size - 4).to_bytes(4, "big") + bytes(rnd.randrange(256) for _ in range(size - 4))
        sealed = ssh_seal(key, seq, packet)
        k, m = u.buf(key), u.buf(packet, 4)
        u.check(hexw(sealed))
        u.ins("MOVE R1, %s" % k)
        u.ins("MOVE R2, %s" % m)
        u.ins("MOVE R3, %d" % size)
        u.ins("MOVE R4, 0x%08X" % seq)
        u.ins("CALL sc_seal")
        u.dump(m, (size + 16) // 4)
        u.check("%08X" % (size - 4) + "00000000" + hexw(packet))
        u.ins("MOVE R1, %s" % k)
        u.ins("MOVE R2, %s" % m)
        u.ins("MOVE R4, 0x%08X" % seq)
        u.ins("CALL sc_len")
        u.dump_r1()
        u.ins("MOVE R1, %s" % k)
        u.ins("MOVE R2, %s" % m)
        u.ins("MOVE R3, %d" % size)
        u.ins("MOVE R4, 0x%08X" % seq)
        u.ins("CALL sc_open")
        u.dump_r1()
        u.dump(m, size // 4)
        where = rnd.choice([rnd.randrange(4), rnd.randrange(4, size), size + rnd.randrange(16)])
        bad = bytearray(sealed)
        bad[where] ^= 1 << rnd.randrange(8)
        b = u.buf(bytes(bad))
        u.check("FFFFFFB8" + hexw(bytes(bad)))
        u.ins("MOVE R1, %s" % k)
        u.ins("MOVE R2, %s" % b)
        u.ins("MOVE R3, %d" % size)
        u.ins("MOVE R4, 0x%08X" % seq)
        u.ins("CALL sc_open")
        u.dump_r1()
        u.dump(b, (size + 16) // 4)
    return u


def aead_unit() -> Unit:
    u = Unit("aead", "ChaCha20's block of RFC 8439 §2.3.2, Poly1305 of §2.5.2,\n"
             "of A.3's cases 5 to 7, and of messages against Python's integers,\n"
             "and the AEAD of §2.8.2 and of vectors/aead.json, Wycheproof's: the\n"
             "seal of each valid case, and the open of every case, which fails\n"
             "with MON_E_TLSTAG for an invalid one, its buffer kept.")
    st = u.block(["0x61707865", "0x3320646E", "0x79622D32", "0x6B206574"] +
                 ["0x%08X" % w for w in words(bytes(range(32)))] +
                 ["1", "0x09000000", "0x4A000000", "0"])
    blk = u.buf(b"", 16)
    u.check(hexw(bytes.fromhex(
        "10f1e7e4d13b5915500fdd1fa32071c4c7d1f4c733c068030422aa9ac3d46c4e"
        "d2826446079faa0914c2d705d98b02a2b5129cd1de164eb9cbd083e8a2503c4e")) + "%08X" % 2)
    u.ins("MOVE R1, %s" % st)
    u.ins("MOVE R2, %s" % blk)
    u.ins("CALL cha_block")
    u.dump(blk, 16)
    u.ins("MOVE R1, @%s+12" % st)
    u.dump_r1()
    ctx = u.buf(b"", 20)
    tag = u.buf(b"", 4)
    rnd = random.Random(2)
    polys = [(bytes.fromhex("85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b"),
              b"Cryptographic Forum Research Group"),
             (b"\x02" + b"\0" * 31, b"\xff" * 16),
             (b"\x02" + b"\0" * 15 + b"\xff" * 16, b"\x02" + b"\0" * 15),
             (b"\x01" + b"\0" * 31, b"\xff" * 16 + b"\xf0" + b"\xff" * 15 + b"\x11" + b"\0" * 15),
             (b"\xff" * 32, b"\xff" * 160)]
    for n in (0, 1, 15, 16, 17, 100):
        polys.append((bytes(rnd.randrange(256) for _ in range(32)),
                      bytes(rnd.randrange(256) for _ in range(n))))
    for key, msg in polys:
        full, rest = len(msg) // 16, len(msg) % 16
        last = msg[16 * full:] + (b"\1" + b"\0" * (15 - rest) if rest else b"")
        k, m, l = u.buf(key), u.buf(msg[:16 * full]), u.buf(last)
        u.check(hexw(poly1305(key, msg)))
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % k)
        u.ins("CALL po_init")
        for lab, count, bit in ((m, full, 1), (l, 1 if rest else 0, 0)):
            u.ins("MOVE R1, %s" % ctx)
            u.ins("MOVE R2, %s" % lab)
            u.ins("MOVE R3, %d" % count)
            u.ins("MOVE R4, %d" % bit)
            u.ins("CALL po_blocks")
        u.ins("MOVE R1, %s" % ctx)
        u.ins("MOVE R2, %s" % tag)
        u.ins("CALL po_end")
        u.dump(tag, 4)
    cases: List[Dict[str, Any]] = [{"id": 0, "result": "valid",
              "key": "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
              "iv": "070000004041424344454647", "aad": "50515253c0c1c2c3c4c5c6c7",
              "msg": b"Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.".hex(),
              "ct": "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b6116",
              "tag": "1ae10b594f09e26a7e902ecbd0600691"}]
    cases += json.load(open(os.path.join(HERE, "vectors", "aead.json")))["tests"]
    for c in cases:
        key, iv, aad, msg, ct, tg = (bytes.fromhex(c[f]) for f in ("key", "iv", "aad", "msg", "ct", "tag"))
        k, lnonce, a = u.buf(key), u.buf(iv), u.buf(aad)
        nw = max(1, (len(msg) + 3) // 4)
        pad = b"\xa5" * (-len(msg) % 4)     # the bytes past the end, kept
        t = u.buf(tg)
        if c["result"] == "valid":
            m = u.buf(msg + pad)
            blk_s = u.block([k, lnonce, a, str(len(aad)), m, str(len(msg)), tag])
            u.check("00000000" + hexw(ct + pad if msg else b"\0\0\0\0") + hexw(tg))
            u.ins("MOVE R1, %s" % blk_s)
            u.ins("CALL t_aead_seal")
            u.dump_r1()
            u.dump(m, nw)
            u.dump(tag, 4)
        c2 = u.buf(ct + pad)
        blk_o = u.block([k, lnonce, a, str(len(aad)), c2, str(len(ct)), t])
        ok = c["result"] == "valid"
        u.check(("00000000" if ok else "FFFFFFC1") +
                hexw((msg if ok else ct) + pad if ct else b"\0\0\0\0"))
        u.ins("MOVE R1, %s" % blk_o)
        u.ins("CALL t_aead_open")
        u.dump_r1()
        u.dump(c2, nw)
    return u


def bn_unit() -> Unit:
    u = Unit("bn", "bn_mul's products of numbers of 1 to 128 words against\n"
             "Python's, with words all ones among them.")
    out = u.buf(b"", 256)
    rnd = random.Random(3)
    for n in (1, 2, 3, 8, 8, 17, 64, 128):
        a, b = rnd.getrandbits(32 * n), rnd.getrandbits(32 * n)
        if len(u.expect) == 4:
            a = b = (1 << 256) - 1
        la, lb = u.buf(a.to_bytes(4 * n, "little")), u.buf(b.to_bytes(4 * n, "little"))
        u.check(hexw((a * b).to_bytes(8 * n, "little")))
        u.ins("MOVE R1, %s" % out)
        u.ins("MOVE R2, %s" % la)
        u.ins("MOVE R3, %s" % lb)
        u.ins("MOVE R4, %d" % n)
        u.ins("CALL bn_mul")
        u.dump(out, 2 * n)
    return u


def x25519_unit() -> Unit:
    u = Unit("x25519", "X25519 of RFC 7748: §5.2's two cases and one iteration,\n"
             "and vectors/x25519.json, Wycheproof's, and the field's sums,\n"
             "differences, and products of numbers near p and 2^256 against\n"
             "Python's integers.")
    out = u.buf(b"", 8)
    cases = [("a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4",
              "e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c",
              "c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552"),
             ("4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d",
              "e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493",
              "95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957"),
             ("09" + "00" * 31, "09" + "00" * 31,
              "422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079")]
    for c in json.load(open(os.path.join(HERE, "vectors", "x25519.json")))["tests"]:
        cases.append((c["private"], c["public"], c["shared"]))
    for k, pt, sh in cases:
        lk, lu = u.buf(bytes.fromhex(k)), u.buf(bytes.fromhex(pt))
        u.check(hexw(bytes.fromhex(sh)))
        u.ins("MOVE R1, %s" % out)
        u.ins("MOVE R2, %s" % lk)
        u.ins("MOVE R3, %s" % lu)
        u.ins("CALL t_x25519")
        u.dump(out, 8)
    rnd = random.Random(5)
    vals = [0, 1, P25519 - 1, P25519, P25519 + 1, 2**256 - 1, 2**256 - 38, 2**256 - 19, 2**255,
            2**255 - 1] + [rnd.getrandbits(256) for _ in range(4)]
    ops: List[Tuple[str, Callable[[int, int], int]]] = [
        ("fe_mul", lambda a, b: a * b), ("fe_add", lambda a, b: a + b), ("fe_sub", lambda a, b: a - b)]
    pairs = [(a, b) for a in vals for b in vals]
    rnd.shuffle(pairs)
    for a, b in pairs[:40]:
        la, lb = u.buf(a.to_bytes(32, "little")), u.buf(b.to_bytes(32, "little"))
        for name, fn in ops:
            u.check(hexw((fn(a, b) % P25519).to_bytes(32, "little")))
            u.ins("MOVE R1, %s" % out)
            u.ins("MOVE R2, %s" % la)
            u.ins("MOVE R3, %s" % lb)
            u.ins("CALL %s" % name)
            u.ins("MOVE R1, %s" % out)
            u.ins("CALL fe_freeze")
            u.dump(out, 8)
    return u


def rsa_unit(name: str, files: List[Tuple[str, int]]) -> Unit:
    u = Unit("rsa" + name, "rsa_verify of the vectors of %s, Wycheproof's: 0 for a\n"
             "valid signature, MON_E_TLSSIG, -65, for an invalid one, and\n"
             "MON_E_TLSCERT, -68, for a key that cannot be used. The acceptable\n"
             "cases, which either answer fits, are left out." % ", ".join(f for f, _ in files))
    work = u.buf(b"", 684)
    for f, kind in files:
        for g in json.load(open(os.path.join(HERE, "vectors", f)))["groups"]:
            nb, eb = bytes.fromhex(g["n"]), bytes.fromhex(g["e"])
            ln, le = u.buf(nb), u.buf(eb)
            for t in g["tests"]:
                if t["result"] == "acceptable":
                    continue
                sig = bytes.fromhex(t["sig"])
                ls = u.buf(sig)
                lh = u.buf(hashlib.new("sha384" if kind == 2 else "sha256",
                                       bytes.fromhex(t["msg"])).digest())
                cb = u.block([baddr(ln), str(len(nb)), baddr(le), str(len(eb)), baddr(ls),
                              str(len(sig)), lh, str(kind), work])
                u.check("00000000" if t["result"] == "valid" else "FFFFFFBF")
                u.ins("MOVE R1, %s" % cb)
                u.ins("CALL t_rsa")
                u.dump_r1()
    # A modulus of 255 bytes, no multiple of 4, cannot be used
    g = json.load(open(os.path.join(HERE, "vectors", "rsa_pkcs1_2048.json")))["groups"][0]
    nb = bytes.fromhex(g["n"]).lstrip(b"\0")[1:]
    t = g["tests"][0]
    ln, le, ls = u.buf(nb), u.buf(bytes.fromhex(g["e"])), u.buf(bytes.fromhex(t["sig"]))
    lh = u.buf(hashlib.sha256(bytes.fromhex(t["msg"])).digest())
    cb = u.block([baddr(ln), str(len(nb)), baddr(le), str(len(bytes.fromhex(g["e"]))), baddr(ls),
                  str(len(bytes.fromhex(t["sig"]))), lh, "0", work])
    u.check("FFFFFFBC")
    u.ins("MOVE R1, %s" % cb)
    u.ins("CALL t_rsa")
    u.dump_r1()
    return u


def ecdsa_unit(name: str, curve: int, files: List[Tuple[str, str]]) -> Unit:
    u = Unit(name, "ecdsa_verify of the vectors of %s, Wycheproof's: 0 for a\n"
             "valid signature, MON_E_TLSSIG, -65, for an invalid one, and\n"
             "MON_E_TLSCERT, -68, for a key that cannot be used, of those made\n"
             "from the first key: not on the curve, x of p, a key that is not\n"
             "0x04 and x and y, one byte short, and a curve that is not known." %
             ", ".join(f for f, _ in files))
    work = u.buf(b"", 684)

    def case(key: bytes, lk: str, sig: bytes, msg: bytes, hashname: str, expect: str,
             cv: int = curve) -> None:
        ls = u.buf(sig)
        h = hashlib.new(hashname, msg).digest()
        lh = u.buf(h)
        cb = u.block([str(cv), baddr(lk), str(len(key)), baddr(ls), str(len(sig)), lh,
                      str(len(h)), work])
        u.check(expect)
        u.ins("MOVE R1, %s" % cb)
        u.ins("CALL t_ec")
        u.dump_r1()

    first: Optional[Tuple[bytes, Dict[str, Any], str]] = None
    for f, hashname in files:
        for g in json.load(open(os.path.join(HERE, "vectors", f)))["groups"]:
            key = bytes.fromhex(g["key"])
            lk = u.buf(key)
            for t in g["tests"]:
                if t["result"] == "acceptable":
                    continue
                if first is None and t["result"] == "valid":
                    first = (key, t, hashname)
                case(key, lk, bytes.fromhex(t["sig"]), bytes.fromhex(t["msg"]), hashname,
                     "00000000" if t["result"] == "valid" else "FFFFFFBF")
    assert first is not None
    key, t, hashname = first
    sig, msg = bytes.fromhex(t["sig"]), bytes.fromhex(t["msg"])
    k = curve // 8
    p = {256: 2**256 - 2**224 + 2**192 + 2**96 - 1,
         384: 2**384 - 2**128 - 2**96 + 2**32 - 1}[curve]
    bad = [key[:-1] + bytes([key[-1] ^ 1]),
           b"\x04" + p.to_bytes(k, "big") + key[1 + k:],
           b"\x02" + key[1:], key[:-1]]
    for b in bad:
        case(b, u.buf(b), sig, msg, hashname, "FFFFFFBC")
    case(key, u.buf(key), sig, msg, hashname, "FFFFFFBC", 255)
    return u

def random_unit() -> Unit:
    u = Unit("random", "random_fill: 19 words filled, and the 20th kept, two\n"
             "calls that differ, and a call of 0 words, which writes none.\n"
             "niceemu has no source of noise, so the words are SHA-256 of the\n"
             "word of random numbers alone, and not checked here.")
    b1, b2 = u.buf(b"", 20), u.buf(b"", 20)
    u.ins("MOVE @%s+19, 0x12345678" % b1)
    u.check("00000000" + "12345678" + "00000001")
    u.ins("MOVE R1, %s" % b1)
    u.ins("MOVE R2, 19")
    u.ins("CALL t_random")
    u.dump_r1()
    u.ins("MOVE R1, @%s+19" % b1)
    u.dump_r1()
    u.ins("MOVE R1, %s" % b2)
    u.ins("MOVE R2, 19")
    u.ins("CALL t_random")
    u.ins("MOVE R1, %s" % b1)       # R1 = 1 when some word differs
    u.ins("MOVE R2, %s" % b2)
    u.ins("MOVE R3, 19")
    u.ins("CLR R4")
    u.code.append(":")
    u.ins("CMP @R1++, @R2++")
    u.ins("?!Z MOVE R4, 1")
    u.ins("SUB[M] R3, R3, 1")
    u.ins("?!Z JMPR :-")
    u.ins("MOVE R1, R4")
    u.dump_r1()
    u.check("00000000" + "00000000")
    u.ins("MOVE R1, %s+19" % b2)
    u.ins("MOVE R2, 0")
    u.ins("CALL t_random")
    u.dump_r1()
    u.ins("MOVE R1, @%s+19" % b2)
    u.dump_r1()
    return u


def der(tag: int, content: bytes) -> bytes:
    """A TLV of DER."""
    n = len(content)
    if n < 0x80:
        head = bytes([n])
    else:
        nb = n.to_bytes((n.bit_length() + 7) // 8, "big")
        head = bytes([0x80 | len(nb)]) + nb
    return bytes([tag]) + head + content


def made_cert(times: Tuple[bytes, bytes], exts: List[bytes], e: bytes = b"\x01\x00\x01",
              key_oid: bytes = x509.OID_RSA) -> bytes:
    """A certificate made up for the parse, with a modulus of 2048 bits
    that is no real key, the times as TLVs, and the extensions given."""
    name = der(0x30, der(0x31, der(0x30, der(0x06, bytes.fromhex("550403")) + der(0x0C, b"Made Up"))))
    alg = der(0x30, der(0x06, x509.OID_SHA256_RSA) + der(0x05, b""))
    n = b"\x00\xC3" + bytes(range(255))
    key = der(0x30, der(0x30, der(0x06, key_oid) + der(0x05, b"")) +
              der(0x03, b"\x00" + der(0x30, der(0x02, n) + der(0x02, e))))
    tbs = der(0x30, der(0xA0, der(0x02, b"\x02")) + der(0x02, b"\x01\x23") + alg + name +
              der(0x30, times[0] + times[1]) + name + key +
              (der(0xA3, der(0x30, b"".join(exts))) if exts else b""))
    return der(0x30, tbs + alg + der(0x03, b"\x00" + bytes(256)))


def ext(oid: str, value: bytes, critical: bool = False) -> bytes:
    return der(0x30, der(0x06, bytes.fromhex(oid)) + (der(0x01, b"\xFF") if critical else b"") +
               der(0x04, value))


FIELDS = ["tbs", "tbs_len", "iss", "iss_len", "sub", "sub_len", "nb", "na", "n", "n_len", "e",
          "e_len", "sig", "sig_len", "salg", "san", "san_len", "ca", "ku"]
OFFSETS = {"tbs", "iss", "sub", "n", "e", "sig", "san"}


NAMES = {"bbc0.der", "wttr0.der", "ars0.der", "exm0.der", "gh0.der", "hn0.der", "made-ext"}


def x509_unit() -> Unit:
    u = Unit("x509", "x5_parse of the certificates of the seven hosts' chains, as\n"
             "test/certs/ has them, of the anchors of ../roots/, of broken ones, and\n"
             "of ones made up: R1, then the record's fields, the byte addresses as\n"
             "offsets from the certificate's first byte, as ../x509.py reads them,\n"
             "or only R1, MON_E_TLSCERT, -68, for one that cannot be parsed. Then\n"
             "x5_name of hosts: 0, or MON_E_TLSNAME, -66.")
    rec = u.buf(b"", 20)
    certs: List[Tuple[str, bytes]] = []
    for folder in ("certs", "../roots"):
        for fn in sorted(os.listdir(os.path.join(HERE, folder))):
            if fn.endswith(".der"):
                certs.append((fn, open(os.path.join(HERE, folder, fn), "rb").read()))
    bbc = dict(certs)["bbc0.der"]
    ku = bbc.find(bytes.fromhex("0603551D0F"))
    certs += [("cut", bbc[:-1]), ("tag", b"\x31" + bbc[1:]),
              ("critical", bbc[:ku + 4] + b"\x7F" + bbc[ku + 5:]),
              ("time", bbc.replace(b"Z\x17\x0d", b"Y\x17\x0d", 1))]
    utc = der(0x17, b"250101000000Z")
    gen = [der(0x18, b"20991231235959Z"), der(0x18, b"21100101000000Z"), der(0x18, b"19691231235959Z"),
           der(0x17, b"491231235959Z"), der(0x17, b"500101000000Z")]
    certs += [("made%d" % k, made_cert((utc, g), [])) for k, g in enumerate(gen)]
    san = der(0x30, der(0x82, b"Made.Example") + der(0x87, bytes([10, 0, 0, 2])))
    certs += [("made-ext", made_cert((utc, utc), [
        ext("551D13", der(0x30, der(0x01, b"\xFF") + der(0x02, b"\x00")), True),
        ext("551D0F", der(0x03, b"\x05\xA0"), True), ext("551D11", san),
        ext("551D20", der(0x30, b""))])),
        ("made-nonca", made_cert((utc, utc), [ext("551D13", der(0x30, b""), True)])),
        ("made-unknown", made_cert((utc, utc), [ext("551D1E", der(0x30, b""), True)])),
        ("made-ec", made_cert((utc, utc), [], key_oid=bytes.fromhex("2A8648CE3D0201"))),
        ("made-e5", made_cert((utc, utc), [], e=b"\x01\x00\x00\x00\x01")),
        ("made-month", made_cert((der(0x17, b"251301000000Z"), utc), []))]
    # extendedKeyUsage: serverAuth, clientAuth, and anyExtendedKeyUsage
    srv, cli, anyk = (der(0x06, bytes.fromhex(h)) for h in
                      ("2B06010505070301", "2B06010505070302", "551D2500"))
    ca = ext("551D13", der(0x30, der(0x01, b"\xFF")), True)
    certs += [("made-eku-server", made_cert((utc, utc), [ext("551D25", der(0x30, cli + srv))])),
              ("made-eku-client", made_cert((utc, utc), [ext("551D25", der(0x30, cli))])),
              ("made-eku-any", made_cert((utc, utc), [ext("551D25", der(0x30, anyk))])),
              ("made-eku-none", made_cert((utc, utc), [ext("551D25", der(0x30, b""))])),
              ("made-eku-critical", made_cert((utc, utc), [ext("551D25", der(0x30, srv), True)])),
              ("made-eku-critical-client",
               made_cert((utc, utc), [ext("551D25", der(0x30, cli), True)])),
              ("made-eku-ca-client", made_cert((utc, utc), [ext("551D25", der(0x30, cli)), ca])),
              ("made-eku-ca-server", made_cert((utc, utc), [ca, ext("551D25", der(0x30, srv))])),
              ("made-eku-tag", made_cert((utc, utc), [ext("551D25", der(0x30, der(0x04, b"")))]))]
    names: List[Tuple[str, bytes, Dict[str, int]]] = []
    for name, d in certs:
        lab = u.buf(d)
        try:
            f: Optional[Dict[str, int]] = x509.parse(d)
        except (x509.Bad, ValueError, IndexError):
            f = None
        u.ins("; " + name)
        u.ins("MOVE R8, %s" % baddr(lab))
        u.ins("MOVE R9, %d" % len(d))
        u.ins("MOVE R11, %s" % rec)
        if f is None:
            u.check("FFFFFFBC")
            u.ins("CALL x5_parse")
            u.dump_r1()
            continue
        u.check("00000000" + "".join("%08X" % (f[k] & 0xFFFFFFFF) for k in FIELDS))
        u.ins("CALL x5_parse")
        u.dump_r1()
        for k, field in enumerate(FIELDS):
            u.ins("MOVE R1, @%s+%d" % (rec, k))
            if field in OFFSETS:
                u.ins("MOVE R2, %s" % baddr(lab))
                u.ins("CALL t_rel")
            u.dump_r1()
        if name in NAMES:
            names.append((lab, d, f))
    hosts = {"exm0.der": ["example.com", "www.example.com", "example.org"],
             "gh0.der": ["github.com", "www.github.com"],
             "hn0.der": ["news.ycombinator.com", "ycombinator.com"],
             "bbc0.der": ["feeds.bbci.co.uk", "FEEDS.BBCI.co.UK", "www.bbc.co.uk", "bbc.co.uk",
                          "a.b.bbci.co.uk", "bbci.co.uk", ".bbci.co.uk", "feeds.bbci.co.uk.",
                          "10.0.0.2"],
             "wttr0.der": ["wttr.in", "x.wttr.in", "wttr.inn", "wttr", ""],
             "ars0.der": ["arstechnica.com", "feeds.arstechnica.com", "arstechnica.co"],
             "made-ext": ["made.example", "10.0.0.2", "10.0.0.3", "10.0.0.2.", "10.0.0",
                          "010.0.0.2", "0010.0.0.2", "10.0.0.256", "10..0.2"]}
    for (lab, d, f), cert in zip(names, [n for n, _ in certs if n in NAMES]):
        u.ins("MOVE R8, %s" % baddr(lab))
        u.ins("MOVE R9, %d" % len(d))
        u.ins("MOVE R11, %s" % rec)
        u.ins("CALL x5_parse")
        for h in hosts[cert]:
            hl = u.buf(h.encode() + b"\0")
            u.check("00000000" if x509.matches(d, f, h) else "FFFFFFBE")
            u.ins("MOVE R2, %s" % baddr(hl))
            u.ins("MOVE R11, %s" % rec)
            u.ins("CALL x5_name")
            u.dump_r1()
    u.data.append(T_REL)
    return u


def chain_unit() -> Unit:
    """Not a unit of the pieces, but a program under the ROM of the tests
    (../Makefile's test-chain), with its own copy of the client: tc_cert
    of the Certificate of the seven hosts' chains of test/certs/, three
    of RSA and four of ECDSA, at times in their validity, against the
    anchors of ../roots/, and of their faults, and of a message that
    fills tc_room's room, and of one a byte longer. No card holds a
    root."""
    u = Unit("chain", "tc_cert of the Certificate messages of the hosts' chains, as\n"
             "test/certs/ has them, with the clock set to a time each: tc_cert's\n"
             "R1, and the alert of TS_ALERT. The program runs under the ROM of the\n"
             "tests, with a copy of the client, and its area at TC_AREA.")
    certs = {f[:-4]: open(os.path.join(HERE, "certs", f), "rb").read()
             for f in os.listdir(os.path.join(HERE, "certs")) if f.endswith(".der")}

    def chain(*names: str, change: Optional[Tuple[int, int]] = None) -> bytes:
        ds = [bytearray(certs[n]) for n in names]
        if change is not None:          # (the certificate, its byte) with a bit flipped
            ds[change[0]][change[1]] ^= 1
        body = b"".join(len(d).to_bytes(3, "big") + bytes(d) + b"\x00\x00" for d in ds)
        body = b"\x00" + len(body).to_bytes(3, "big") + body
        return bytes([11]) + len(body).to_bytes(3, "big") + body

    def sized(n: int, *names: str) -> bytes:
        """The chain of names, four or more, which are all that the client
        reads, and an entry of zeros after them that makes the message n
        bytes with its header."""
        ds = [certs[k] for k in names]
        ds.append(bytes(n - 8 - sum(len(d) + 5 for d in ds) - 5))
        body = b"".join(len(d).to_bytes(3, "big") + d + b"\x00\x00" for d in ds)
        body = b"\x00" + len(body).to_bytes(3, "big") + body
        return bytes([11]) + len(body).to_bytes(3, "big") + body

    def mid(*names: str) -> int:
        fs = [x509.parse(certs[n]) for n in names]
        nb, na = max(f["nb"] for f in fs), min(f["na"] for f in fs)
        return (nb + na) // 2
    leaf = {h: x509.parse(certs[h + "0"]) for h in ("bbc", "wttr", "ars")}
    bbc, wttr, ars = ("bbc0", "bbc1", "bbc2"), ("wttr0", "wttr1", "wttr2"), ("ars0", "ars1", "ars2")
    ecs = {h: tuple(h + str(k) for k in range(n))
           for h, n in (("exm", 3), ("cf", 2), ("gh", 3), ("hn", 3))}
    tbs = leaf["bbc"]["tbs"] + 8         # a byte of the leaf's serial number
    sig = len(certs["bbc1"]) - 1          # the last of the intermediate's signature
    cut = bytearray(chain(*bbc))
    cut[7] ^= 0x10                         # the list's length
    E_PROTO, E_ROOT, E_SIG, E_NAME, E_DATE, E_CERT = -61, -64, -65, -66, -67, -68
    # The most bytes of a Certificate message that tc_room has room for:
    # the words of TS_RBUF below RSA's workspace and X_FILE, of
    # TLS_WORDS, RW_WORDS, X_FILE, and TS_RBUF
    room = 4 * (0x1400 - 684 - 24 - 493)
    cases = [
        ("bbc", chain(*bbc), "feeds.bbci.co.uk", mid(*bbc), 0, 0),
        ("wttr", chain(*wttr), "wttr.in", mid(*wttr), 0, 0),
        ("ars", chain(*ars), "feeds.arstechnica.com", mid(*ars), 0, 0),
        ("bbc, the name", chain(*bbc), "www.example.com", mid(*bbc), E_NAME, 42),
        ("bbc, a day after", chain(*bbc), "www.bbc.co.uk", leaf["bbc"]["na"] + 86400, E_DATE, 45),
        ("bbc, a day before", chain(*bbc), "www.bbc.co.uk", leaf["bbc"]["nb"] - 86400, E_DATE, 45),
        ("bbc, 10 hours after", chain(*bbc), "www.bbc.co.uk", leaf["bbc"]["na"] + 36000, 0, 0),
        ("bbc, the leaf alone", chain("bbc0"), "www.bbc.co.uk", mid(*bbc), E_ROOT, 48),
        ("bbc, the leaf changed", chain(*bbc, change=(0, tbs)), "www.bbc.co.uk", mid(*bbc),
         E_SIG, 42),
        ("bbc, the CA's signature", chain(*bbc, change=(1, sig)), "www.bbc.co.uk", mid(*bbc),
         E_SIG, 42),
        ("bbc, the leaf's tag", chain(*bbc, change=(0, 0)), "www.bbc.co.uk", mid(*bbc),
         E_CERT, 42),
        ("bbc, the list's length", bytes(cut), "www.bbc.co.uk", mid(*bbc), E_PROTO, 50),
        ("wttr, without the cross-signed root", chain("wttr0", "wttr1"), "wttr.in", mid(*wttr),
         E_ROOT, 48),
        ("ars, the leaf alone", chain("ars0"), "arstechnica.com", mid(*ars), E_ROOT, 48),
        ("example.com, to SSL.com's ECC root", chain(*ecs["exm"], "exm3"), "example.com",
         mid(*ecs["exm"]), 0, 0),
        ("cloudflare, to GTS R4", chain(*ecs["cf"], "cf2"), "www.cloudflare.com", mid(*ecs["cf"]),
         0, 0),
        ("github, to USERTrust ECC", chain(*ecs["gh"]), "github.com", mid(*ecs["gh"]), 0, 0),
        ("hn, to ISRG X2", chain(*ecs["hn"], "hn3"), "news.ycombinator.com", mid(*ecs["hn"]), 0, 0),
        ("hn, the leaf changed", chain(*ecs["hn"], change=(0, x509.parse(certs["hn0"])["tbs"] + 8)),
         "news.ycombinator.com", mid(*ecs["hn"]), E_SIG, 42),
        ("hn, the CA's signature", chain(*ecs["hn"], change=(1, len(certs["hn1"]) - 1)),
         "news.ycombinator.com", mid(*ecs["hn"]), E_SIG, 42),
        ("github, the name", chain(*ecs["gh"]), "www.example.com", mid(*ecs["gh"]), E_NAME, 42),
        ("cloudflare, the leaf alone", chain("cf0"), "www.cloudflare.com", mid(*ecs["cf"]),
         E_ROOT, 48),
        ("bbc, a message that fills the room", sized(room, *bbc, "bbc2"), "www.bbc.co.uk",
         mid(*bbc), 0, 0),
        ("bbc, a message of a byte more", sized(room + 1, *bbc, "bbc2"), "www.bbc.co.uk",
         mid(*bbc), E_CERT, 42),
    ]
    for name, msg, host, t, want, alert in cases:
        lab = u.buf(msg)
        hl = u.buf(host.encode() + b"\0")
        u.ins("; " + name)
        u.ins("MOVE @0xFFFFFF47, %d" % t)
        u.ins("MOVE @0xFFFFFF48, 0")
        u.ins("MOVE @0xFFFFFF46, 0")
        u.check("%08X%08X" % (want & 0xFFFFFFFF, alert))
        u.ins("MOVE R1, %s" % baddr(lab))
        u.ins("MOVE R2, %d" % len(msg))
        u.ins("MOVE R3, %s" % baddr(hl))
        u.ins("CALL t_cert_case")
    u.data.append(T_CHAIN)
    return u


# t_cert_case: tc_cert of the R2 bytes of a Certificate message, its
# header first, at the byte address R1, for the host at the byte address
# R3, in the area TC_AREA, the TLS area of niceemu's RAM, cleared, and
# its R1 and TS_ALERT printed. tls_area is the client's, of t_open, which
# the test does not call.
T_CHAIN = """
TC_AREA         .EQU    0x5C800
tls_area
                MOVE    R1, TC_AREA
                RET
t_cert_case
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R12, TC_AREA
                MOVE    R4, R12
                MOVE    R5, TLS_WORDS
:
                CLR     @R4++
                SUB[M]  R5, R5, 1
        ?!Z     JMPR    :-
                MOVE    @TS_HOST[R12], R3
                MOVE    R10, R2
                MOVE    R4, R1
                MOVE    R1, TS_RBUF
                CALL    tc_sb
                MOVE    @TS_RB[R12], R1
                MOVE    R5, R10
:
                MOVE    @R1++, @R4++
                SUB[M]  R5, R5, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, TS_HASH
                CALL    sha_init
                MOVE    R7, 11
                ADD     R8, @TS_RB[R12], 4
                SUB     R9, R10, 4
                MOVE    @TS_MLEN[R12], R9
                MOVE    R11, R10
                CALL    tc_cert
                CALL    t_word
                MOVE    R1, @TS_ALERT[R12]
                CALL    t_word
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
"""


# t_rel: R1 = the byte address R1 as an offset from the byte address R2,
# or 0 for 0
T_REL = """
t_rel
                TST     R1
        ?Z      RET
                SUB     R1, R1, R2
                RET
"""


UNITS: List[Callable[[], Unit]] = [sha_unit, sha384_unit, lambda: sha384_unit(512), ed25519_unit, edverify_unit, sshkey_unit, sshcipher_unit, hmac_unit, aead_unit, bn_unit, x25519_unit, random_unit,
         x509_unit, chain_unit,
         lambda: rsa_unit("2048", [("rsa_pkcs1_2048.json", 0), ("rsa_pss_2048.json", 1),
                                   ("rsa_pkcs1_2048_sha384.json", 2)]),
         lambda: rsa_unit("4096", [("rsa_pkcs1_4096.json", 0), ("rsa_pss_4096.json", 1)]),
         lambda: ecdsa_unit("p256", 256, [("ecdsa_p256.json", "sha256"),
                                          ("ecdsa_p256_sha512.json", "sha512")]),
         lambda: ecdsa_unit("p384", 384, [("ecdsa_p384.json", "sha384"),
                                          ("ecdsa_p384_sha256.json", "sha256")])]


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__.strip().split("\n\n")[-1], file=sys.stderr)
        return 2
    build = sys.argv[1]
    os.makedirs(build, exist_ok=True)
    for make in UNITS:
        u = make()
        with open(os.path.join(build, "unit_%s.nasm" % u.name), "w") as f:
            f.write(u.text() + PRINT)
        with open(os.path.join(build, "unit_%s.expected" % u.name), "w") as f:
            f.write("\n".join(u.expect) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
