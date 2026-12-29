"""WebSockets (RFC 6455), as far as nicemon.py view needs them.

The server's side of the opening handshake is accept_key() and
origin_ok(), and the frames are read by read_message() and made by
frame(), for both sides, so that tools/viewtest.py has a client of its
own on them. A message may come in more than one frame, and a ping
between them. No extension and no subprotocol is used.

Any website that is open in the browser can try to connect to a
WebSocket on localhost, and the one of view types on the board. The
browser sends the website's origin, which origin_ok() checks.

Only the Python standard library is used.
"""

from __future__ import annotations

import base64
import hashlib
import ipaddress
import struct
from typing import Protocol
from urllib.parse import urlsplit

GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"   # RFC 6455, section 1.3

# The opcodes, and the status codes of a close: the server goes away, a
# protocol error, and one of our own, which the page knows
TEXT, BINARY, CLOSE, PING, PONG = 1, 2, 8, 9, 10
GOING_AWAY = 1001
PROTOCOL_ERROR = 1002
TAKEN_OVER = 4001


class Reader(Protocol):
    """What the frames are read from: a file, or what reads like one."""

    def read(self, n: int, /) -> bytes: ...


class ProtocolError(Exception):
    """A frame that breaks the protocol, or one that is too long."""


def accept_key(key: str) -> str:
    """The Sec-WebSocket-Accept that answers a Sec-WebSocket-Key."""
    digest = hashlib.sha1((key + GUID).encode("ascii", "replace")).digest()
    return base64.b64encode(digest).decode("ascii")


def origin_ok(origin: str | None, host: str | None, name: str) -> bool:
    """Whether a handshake comes from the server's own page: its Origin
    must be that of its Host. That alone does not keep a website out whose
    name leads to this computer, so the host must also be localhost, an
    address, or name, the one that the server listens on."""
    if not origin or not host or origin.lower() != f"http://{host}".lower():
        return False
    try:
        hostname = urlsplit(origin).hostname or ""
        if hostname in ("localhost", name.lower()):
            return True
        ipaddress.ip_address(hostname)
    except ValueError:
        return False
    return True


def masked(data: bytes, key: bytes) -> bytes:
    """data XORed with the 4 bytes of key, again and again."""
    n = len(data)
    pad = (key * (n // 4 + 1))[:n]
    return (int.from_bytes(data, "big") ^
            int.from_bytes(pad, "big")).to_bytes(n, "big")


def frame(opcode: int, payload: bytes, mask: bytes | None = None) -> bytes:
    """A message in one frame, with the mask of 4 bytes that a client
    gives, and none for a server."""
    bit = 0x80 if mask is not None else 0
    n = len(payload)
    head = bytes([0x80 | opcode])
    if n < 126:
        head += bytes([bit | n])
    elif n < 0x10000:
        head += struct.pack(">BH", bit | 126, n)
    else:
        head += struct.pack(">BQ", bit | 127, n)
    if mask is None:
        return head + payload
    return head + mask + masked(payload, mask)


def exact(f: Reader, n: int) -> bytes:
    data = f.read(n)
    if len(data) < n:
        raise EOFError("the connection ended")
    return data


def read_frame(f: Reader, client: bool, limit: int
               ) -> tuple[bool, int, bytes]:
    """A frame of at most limit bytes: whether it is the message's last,
    its opcode, and its payload. client is whether a client sent it, which
    must mask it, and a server must not."""
    first, second = exact(f, 2)
    if first & 0x70:
        raise ProtocolError("an extension that was not agreed on")
    if bool(second & 0x80) != client:
        raise ProtocolError("a wrong mask bit")
    fin, opcode, n = bool(first & 0x80), first & 15, second & 0x7F
    if opcode >= CLOSE and (n > 125 or not fin):
        raise ProtocolError("a long control frame")
    if n == 126:
        (n,) = struct.unpack(">H", exact(f, 2))
    elif n == 127:
        (n,) = struct.unpack(">Q", exact(f, 8))
    if n > limit:
        raise ProtocolError(f"a message of more than {limit} bytes")
    key = exact(f, 4) if client else b""
    data = exact(f, n)
    return fin, opcode, masked(data, key) if client else data


def read_message(f: Reader, client: bool, limit: int) -> tuple[int, bytes]:
    """The next message, its parts joined, or a control frame between two
    messages. Of the control frames inside a message, a close is returned
    and the others are passed over."""
    opcode, data = 0, b""
    while True:
        fin, op, part = read_frame(f, client, limit - len(data))
        if op >= CLOSE:
            if op == CLOSE or not opcode:
                return op, part
            continue
        if (op != 0) == (opcode != 0):
            raise ProtocolError("a frame out of order")
        opcode = opcode or op
        data += part
        if fin:
            return opcode, data
