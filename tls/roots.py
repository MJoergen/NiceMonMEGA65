#!/usr/bin/env python3
"""Write the anchors of the TLS image (doc/TLS.md, "The certificates"):
the roots of roots/*.der, in the order of their names, as the table
tc_roots of tls_client.nasm, which ../rom.mk joins after the client.

Each anchor is its subject's name, its key, and the end of its validity,
all that the client needs of a root: the root's own signature is not
checked, as the root is trusted as it is. The table starts with the
number of anchors, and each anchor is 4 words, the bytes of its name,
of its modulus, and of its exponent, and the end of its validity in
seconds since 1970, then the three, packed, 4 bytes a word from bits
7..0, as the byte window reads them, each from a word of its own. An
EC key, of P-256 or P-384, has its point, 0x04 and x and y, as the
modulus, and no exponent.

    roots.py OUT.nasm ROOT.der ...

It needs the Python standard library alone, and x509.py beside it.
"""

import os
import sys
from typing import List

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import x509  # noqa: E402


def words(data: bytes) -> List[int]:
    data = data + b"\0" * (-len(data) % 4)
    return [int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)]


def dat(ws: List[int]) -> List[str]:
    return [" " * 16 + ".DAT    " + ", ".join("0x%08X" % w for w in ws[i:i + 8])
            for i in range(0, len(ws), 8)]


def main() -> int:
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    out = ["; The anchors of the TLS image, written by roots.py from roots/*.der:",
           "; do not edit. Each is 4 words, the bytes of its subject's name, of",
           "; its modulus, and of its exponent, and the end of its validity, then",
           "; the three, packed, each from a word of its own. An EC key's point",
           "; is the modulus, with no exponent.",
           "",
           "tc_roots",
           " " * 16 + ".DAT    %d" % (len(sys.argv) - 2)]
    for path in sys.argv[2:]:
        d = open(path, "rb").read()
        f = x509.parse(d)
        if not f["n_len"]:
            sys.exit("roots.py: %s has no key of RSA, P-256, or P-384" % path)
        name = d[f["sub"]:f["sub"] + f["sub_len"]]
        n = d[f["n"]:f["n"] + f["n_len"]].lstrip(b"\0")
        e = d[f["e"]:f["e"] + f["e_len"]]
        out.append("; " + os.path.basename(path))
        out += dat([len(name), len(n), len(e), f["na"]])
        out += dat(words(name) + words(n) + words(e))
    with open(sys.argv[1], "w") as fh:
        fh.write("\n".join(out) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
