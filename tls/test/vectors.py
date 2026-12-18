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
RFC 7748 as their documents print them, those of vectors/*.json, a subset
of Wycheproof's, with their results, and Python's hashlib, hmac, and
integers. It needs the standard library alone.

    vectors.py BUILD   writes the units into the folder BUILD
"""

import hashlib
import hmac
import json
import os
import random
import sys
from typing import Any, Callable, Dict, List, Tuple

HERE = os.path.dirname(os.path.abspath(__file__))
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
                lh = u.buf(hashlib.sha256(bytes.fromhex(t["msg"])).digest())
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


UNITS: List[Callable[[], Unit]] = [sha_unit, hmac_unit, aead_unit, bn_unit, x25519_unit, random_unit,
         lambda: rsa_unit("2048", [("rsa_pkcs1_2048.json", 0), ("rsa_pss_2048.json", 1)]),
         lambda: rsa_unit("4096", [("rsa_pkcs1_4096.json", 0), ("rsa_pss_4096.json", 1)])]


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
