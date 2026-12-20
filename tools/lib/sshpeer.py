"""SSH clients on tcppeer.py's frames, for the tests of the SSH server of
the ROM's TLS image (doc/SSH.md, issue #245), in niceemu with --eth-udp.

Ssh is a client of raw packets, as tlspeer.py's Raw is a server: it
sends its version line and KEXINIT, the exchange curve25519-sha256 with
strict KEX, checks the server's signature of the exchange hash with the
host key that it expects, turns on chacha20-poly1305@openssh.com both
ways after NEWKEYS, and asks for the service ssh-userauth. Its mode
breaks the protocol on purpose: an algorithm missing, no strict KEX, a
changed byte, a packet too long, a message out of place, a version line
of SSH 1, a drop in the middle, a point of a small order, a disconnect,
and a client that stops. It keeps what it saw and the keys it made, for
the checks.

Bridge joins a socket of the PC, from OpenSSH's ssh, to a connection to
the board, so that a real client talks to the server.

It needs Python's cryptography package, for X25519, Ed25519, ChaCha20,
and Poly1305.
"""

import hashlib
import os
import socket
import struct
import subprocess
import threading
from typing import List, Optional, Tuple

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms
from cryptography.hazmat.primitives.poly1305 import Poly1305
from cryptography.hazmat.primitives import serialization

from lib.tcppeer import Conn, Script

VERSION = b"SSH-2.0-sshpeer_1.0"
SERVER_VERSION = b"SSH-2.0-NiceMon_V4.0.2"
KEXINIT, NEWKEYS, ECDH_INIT, ECDH_REPLY = 20, 21, 30, 31
DISCONNECT, IGNORE, SERVICE_REQUEST, SERVICE_ACCEPT = 1, 2, 5, 6


def string(data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + data


def mpint(data: bytes) -> bytes:
    """The mpint of the number of the bytes, big-endian."""
    data = data.lstrip(b"\0")
    if data and data[0] & 0x80:
        data = b"\0" + data
    return string(data)


def take_string(data: bytes, at: int) -> Tuple[bytes, int]:
    n = struct.unpack(">I", data[at:at + 4])[0]
    return data[at + 4:at + 4 + n], at + 4 + n


def chacha(key: bytes, counter: int, seq: int, data: bytes) -> bytes:
    """data XOR OpenSSH's ChaCha20: a 64-bit counter and the number of the
    packet as the nonce, big-endian."""
    nonce = counter.to_bytes(8, "little") + seq.to_bytes(8, "big")
    return Cipher(algorithms.ChaCha20(key, nonce), None).encryptor().update(data)


def seal(key: bytes, seq: int, packet: bytes) -> bytes:
    """A packet of chacha20-poly1305@openssh.com, with the key of 64 bytes,
    K_2 then K_1: its length and the rest encrypted, and its tag."""
    head = chacha(key[32:], 0, seq, packet[:4])
    body = chacha(key[:32], 1, seq, packet[4:])
    return head + body + Poly1305.generate_tag(chacha(key[:32], 0, seq, bytes(32)), head + body)


def public_raw(pub_file: str) -> bytes:
    """The 32 bytes of the Ed25519 key of an OpenSSH public key file."""
    blob = __import__("base64").b64decode(open(pub_file).read().split()[1])
    kind, at = take_string(blob, 0)
    key, _ = take_string(blob, at)
    assert kind == b"ssh-ed25519" and len(key) == 32
    return key


def host_card(img: str, key_file: str) -> None:
    """A card of FAT32 with the private key file as NICE/SSH/HOSTKEY."""
    def quiet(args: List[str]) -> None:
        subprocess.run(args, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with open(img, "wb") as f:
        f.truncate(64 << 20)
    quiet(["mkfs.fat", "-F", "32", "-s", "1", img])
    quiet(["mmd", "-i", img, "::NICE"])
    quiet(["mmd", "-i", img, "::NICE/SSH"])
    quiet(["mcopy", "-i", img, key_file, "::NICE/SSH/HOSTKEY"])


class Ssh(Script):
    """A client of raw packets, whose mode says how it breaks the
    protocol, or "" for none. accepted is True once SERVICE_ACCEPT came;
    error is what went wrong on the client's side, or None."""

    def __init__(self, host_key: bytes, mode: str = "") -> None:
        self.host_key = host_key
        self.mode = mode
        self.buf = b""
        self.version: Optional[bytes] = None    # the server's line
        self.i_c = b""
        self.i_s = b""
        self.x = X25519PrivateKey.generate()
        self.q_c = self.x.public_key().public_bytes(serialization.Encoding.Raw,
                                                    serialization.PublicFormat.Raw)
        if mode == "zero":
            self.q_c = bytes(32)
        self.rseq = self.wseq = 0
        self.rkey: Optional[bytes] = None       # the server's packets' key, once on
        self.wkey: Optional[bytes] = None
        self.next_keys: Optional[Tuple[bytes, bytes]] = None
        self.h = b""
        self.accepted = False
        self.error: Optional[str] = None
        self.got_fin = False
        self.messages: List[int] = []           # the numbers of the server's messages

    # Sending
    def put(self, c: Conn, data: bytes) -> None:
        if self.mode == "split":
            for i in range(0, len(data), 7):
                c.send(data[i:i + 7])
        else:
            c.send(data)

    def packet(self, c: Conn, payload: bytes, length: Optional[int] = None) -> None:
        block = 8
        n = len(payload) + 1 + (0 if self.wkey else 4)
        pad = block - n % block
        if pad < 4:
            pad += block
        body = bytes([pad]) + payload + os.urandom(pad)
        packet = struct.pack(">I", length if length is not None else len(body)) + body
        if self.wkey is not None:
            packet = seal(self.wkey, self.wseq, packet)
            if self.mode == "flip" and payload[0] == SERVICE_REQUEST:
                packet = packet[:10] + bytes([packet[10] ^ 4]) + packet[11:]
        self.wseq = (self.wseq + 1) & 0xFFFFFFFF
        self.put(c, packet)

    def kexinit(self) -> bytes:
        kex = b"curve25519-sha256,ext-info-c,kex-strict-c-v00@openssh.com"
        hostkey = b"ssh-ed25519,rsa-sha2-256"
        cipher = b"aes128-ctr,chacha20-poly1305@openssh.com"
        if self.mode == "guess":
            kex = b"diffie-hellman-group14-sha256," + kex
        if self.mode == "noalg":
            cipher = b"aes128-ctr,aes256-gcm@openssh.com"
        if self.mode == "nostrict":
            kex = b"curve25519-sha256,ext-info-c"
        if self.mode == "nohostkey":
            hostkey = b"rsa-sha2-256,ecdsa-sha2-nistp256"
        lists = [kex, hostkey, cipher, cipher, b"hmac-sha2-256", b"hmac-sha2-256",
                 b"none,zlib@openssh.com", b"none,zlib@openssh.com", b"", b""]
        return (bytes([KEXINIT]) + os.urandom(16) + b"".join(string(x) for x in lists)
                + bytes([1 if self.mode == "guess" else 0]) + bytes(4))

    def on_open(self, c: Conn) -> None:
        if self.mode == "badver":
            self.put(c, b"SSH-1.5-sshpeer\r\n")
            return
        self.put(c, VERSION + (b"\n" if self.mode == "lf" else b"\r\n"))
        if self.mode == "slow":
            return
        self.i_c = self.kexinit()
        self.packet(c, self.i_c)
        if self.mode == "guess":            # a guessed packet, of the first exchange
            self.packet(c, bytes([ECDH_INIT]) + string(bytes(256)))
        if self.mode == "drop":
            c.close()

    # Receiving
    def on_fin(self, c: Conn) -> None:
        self.got_fin = True
        c.close()

    def on_data(self, c: Conn, data: bytes) -> None:
        self.buf += data
        try:
            self.pump(c)
        except (ValueError, InvalidSignature, AssertionError) as e:
            self.error = self.error or f"{type(e).__name__}: {e}"

    def pump(self, c: Conn) -> None:
        if self.version is None:
            if b"\n" not in self.buf:
                return
            line, self.buf = self.buf.split(b"\n", 1)
            self.version = line.rstrip(b"\r")
            if self.version != SERVER_VERSION:
                raise ValueError(f"the version {self.version!r}")
        while True:
            if len(self.buf) < 4:
                return
            if self.rkey is not None:
                n = struct.unpack(">I", chacha(self.rkey[32:], 0, self.rseq, self.buf[:4]))[0]
                total = 4 + n + 16
            else:
                n = struct.unpack(">I", self.buf[:4])[0]
                total = 4 + n
            if n > 35000:
                raise ValueError(f"a length of {n}")
            if len(self.buf) < total:
                return
            raw, self.buf = self.buf[:total], self.buf[total:]
            if self.rkey is not None:
                tag = Poly1305.generate_tag(chacha(self.rkey[:32], 0, self.rseq, bytes(32)),
                                            raw[:-16])
                if tag != raw[-16:]:
                    raise ValueError("the server's tag")
                body = chacha(self.rkey[:32], 1, self.rseq, raw[4:-16])
                if n % 8:
                    raise ValueError(f"a length of {n}, not a multiple of 8")
            else:
                body = raw[4:]
                if total % 8:
                    raise ValueError(f"{total} bytes, not a multiple of 8")
            self.rseq = (self.rseq + 1) & 0xFFFFFFFF
            pad = body[0]
            if pad < 4:
                raise ValueError(f"a padding of {pad}")
            self.take(c, body[1:len(body) - pad])

    def take(self, c: Conn, payload: bytes) -> None:
        kind = payload[0]
        self.messages.append(kind)
        if kind == KEXINIT:
            self.i_s = payload
            if b"kex-strict-s-v00@openssh.com" not in payload:
                raise ValueError("no strict KEX")
            if self.mode in ("slow", "badver"):
                return
            if self.mode == "early":
                self.packet(c, bytes([IGNORE]) + string(b"x"))
            if self.mode == "long":
                self.packet(c, bytes([ECDH_INIT]) + string(self.q_c), length=5004)
                return
            if self.mode not in ("drop", "slow", "badver"):
                self.packet(c, bytes([ECDH_INIT]) + string(self.q_c))
        elif kind == ECDH_REPLY:
            self.reply(c, payload)
        elif kind == NEWKEYS:
            assert self.next_keys is not None
            self.rkey = self.next_keys[1]
            self.rseq = 0
            if self.mode == "disconnect":
                self.packet(c, bytes([DISCONNECT]) + struct.pack(">I", 11) + string(b"bye")
                            + string(b""))
                return
            self.packet(c, bytes([IGNORE]) + string(b"padding"))
            self.packet(c, bytes([SERVICE_REQUEST]) + string(b"ssh-userauth"))
        elif kind == SERVICE_ACCEPT:
            name, _ = take_string(payload, 1)
            if name != b"ssh-userauth":
                raise ValueError(f"SERVICE_ACCEPT of {name!r}")
            self.accepted = True
        else:
            raise ValueError(f"the message {kind}")

    def reply(self, c: Conn, payload: bytes) -> None:
        k_s, at = take_string(payload, 1)
        q_s, at = take_string(payload, at)
        sig, at = take_string(payload, at)
        kind, k_at = take_string(k_s, 0)
        key, _ = take_string(k_s, k_at)
        if kind != b"ssh-ed25519" or key != self.host_key:
            raise ValueError("the host key")
        shared = self.x.exchange(X25519PublicKey.from_public_bytes(q_s))
        assert self.version is not None
        k = mpint(shared)
        self.h = hashlib.sha256(string(VERSION) + string(self.version) + string(self.i_c)
                                + string(self.i_s) + string(k_s) + string(self.q_c)
                                + string(q_s) + k).digest()
        sig_kind, s_at = take_string(sig, 0)
        sig_raw, _ = take_string(sig, s_at)
        if sig_kind != b"ssh-ed25519":
            raise ValueError(f"the signature's type {sig_kind!r}")
        Ed25519PublicKey.from_public_bytes(key).verify(sig_raw, self.h)

        def derive(letter: bytes) -> bytes:
            k1 = hashlib.sha256(k + self.h + letter + self.h).digest()
            return k1 + hashlib.sha256(k + self.h + k1).digest()
        self.next_keys = (derive(b"C"), derive(b"D"))
        self.packet(c, bytes([NEWKEYS]))
        self.wkey = self.next_keys[0]
        self.wseq = 0


class Bridge(Script):
    """A connection to the board for a socket of the PC: the bytes of each
    go to the other, and a close to the other's close."""

    def __init__(self, sock: socket.socket) -> None:
        self.sock = sock
        self.thread: Optional[threading.Thread] = None

    def on_open(self, c: Conn) -> None:
        def pump() -> None:
            while True:
                try:
                    data = self.sock.recv(4096)
                except OSError:
                    data = b""
                with c.peer.lock:
                    if data:
                        c.send(data)
                    else:
                        c.close()
                        return
        self.thread = threading.Thread(target=pump, daemon=True)
        self.thread.start()

    def on_data(self, c: Conn, data: bytes) -> None:
        try:
            self.sock.sendall(data)
        except OSError:
            pass

    def on_fin(self, c: Conn) -> None:
        try:
            self.sock.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        c.close()
