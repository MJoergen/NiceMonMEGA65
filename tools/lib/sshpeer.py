"""SSH clients and hosts on tcppeer.py's frames, for the tests of the SSH
server and client of the ROM's TLS image (doc/SSH.md, issues #245 and
#250), in niceemu with --eth-udp.

Ssh is a client of raw packets, as tlspeer.py's Raw is a server: it
sends its version line and KEXINIT, the exchange curve25519-sha256 with
strict KEX, checks the server's signature of the exchange hash with the
host key that it expects, turns on chacha20-poly1305@openssh.com both
ways after NEWKEYS, and asks for the service ssh-userauth. It logs in
with the method none, opens a session with a terminal and a shell, sends
data within the server's window, checks that it comes back, and sends
EOF, which the server answers with the exit-status, EOF, and the
channel's close. Its mode does it another way: a guessed packet, wrong
or right, pieces of 7 bytes, a small window of its own, a key exchange again in the
middle, requests that the server refuses, or a TCP window that closes
while both sides send; or it breaks the protocol
on purpose: an algorithm missing, no strict KEX, a changed byte, a
packet too long, a message out of place, a version line of SSH 1, a drop
in the middle, a point of a small order, a disconnect, data past the
window or before the channel, two key exchanges at once, and a client
that stops. It keeps what it saw and the keys it made, for the checks.

SshHost is the other side, a server of raw packets for the ROM's client,
which checks what the client sends, and whose mode breaks the protocol
likewise, or refuses the login, the channel, or the shell.

Bridge joins a socket of the PC, from OpenSSH's ssh, to a connection to
the board, so that a real client talks to the server, and OpenSsh runs
that client, and Sshd its server.

It needs Python's cryptography package, for X25519, Ed25519, ChaCha20,
and Poly1305.
"""

import hashlib
import os
import socket
import struct
import subprocess
import threading
import time
from typing import List, Optional, Tuple

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey, Ed25519PublicKey
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms
from cryptography.hazmat.primitives.poly1305 import Poly1305
from cryptography.hazmat.primitives import serialization

from lib.tcppeer import Conn, Peer, Script, Segment

VERSION = b"SSH-2.0-sshpeer_1.0"
SERVER_VERSION = b"SSH-2.0-NiceMon_V4.1 NICE-FPGA"
KEXINIT, NEWKEYS, ECDH_INIT, ECDH_REPLY = 20, 21, 30, 31
DISCONNECT, IGNORE, UNIMPLEMENTED, DEBUG, SERVICE_REQUEST, SERVICE_ACCEPT = 1, 2, 3, 4, 5, 6
UA_REQUEST, UA_FAILURE, UA_SUCCESS, UA_BANNER = 50, 51, 52, 53
GLOBAL_REQUEST, GLOBAL_FAILURE = 80, 82
OPEN, OPEN_OK, OPEN_FAILURE, WINDOW, DATA, EOF, CLOSE = 90, 91, 92, 93, 94, 96, 97
CH_REQUEST, CH_SUCCESS, CH_FAILURE = 98, 99, 100
CHANNEL = 7                                     # the client's number of its channel
WIN, PKT = 2048, 1024                           # the server's window and largest packet
GUESSES = ("guess", "guessname", "guessed")     # the modes with a guessed packet
STALL_TAKES = 100                               # "stall": the bytes taken before its window is 0,
STALL_WAIT = 5.0                                # and the seconds that the board has to read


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


def u32(*values: int) -> bytes:
    return b"".join(struct.pack(">I", v) for v in values)


class Ssh(Script):
    """A client of raw packets, whose mode says how it goes, or "" for
    the plain way. It sends the bytes of data to the shell. done is True
    once the server closed the channel as it should; error is what went
    wrong on the client's side, or None. It sends as Linux does, and
    closes its side of TCP after the channel's close, as OpenSSH does,
    and after the server's FIN, unless closes is False."""

    whole = True
    flipped = SERVICE_REQUEST                   # the message that "flip" changes

    def __init__(self, host_key: bytes, mode: str = "", data: bytes = b"", user: bytes = b"test",
                 size: Tuple[int, int] = (80, 24), closes: bool = True) -> None:
        self.host_key = host_key
        self.closes = closes
        self.mode = mode
        self.data = data
        self.user = user
        self.size = size
        self.sent = 0                           # the bytes of data sent,
        self.echo = b""                         # and those that came back
        self.win = 0                            # the bytes that the server takes
        self.my_win = 1000 if mode == "window" else 1 << 20
        self.kexing = True                      # no data while a key exchange runs,
        self.server_kex = True                  # nor from the server after its KEXINIT
        self.rekeys = 0
        self.sid = b""
        self.first_keys: Optional[Tuple[bytes, bytes]] = None
        self.shell = False
        self.replies: List[bytes] = []          # to the requests of "requests"
        self.closing: List[bytes] = []          # the server's messages at the end
        self.done = False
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
        self.stall = 0                          # "stall": 0 before, 1 as the board's ring fills,
        self.stall_limit = 0                    # 2 as it reads, and 3 after; the bytes taken
        self.stall_at = 0.0                     # until the window is 0, when the packets went,
        self.stall_read = False                 # and whether the board read them all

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
            if self.mode == "flip" and payload[0] == self.flipped:
                packet = packet[:10] + bytes([packet[10] ^ 4]) + packet[11:]
        self.wseq = (self.wseq + 1) & 0xFFFFFFFF
        self.put(c, packet)

    def kexinit(self) -> bytes:
        kex = b"curve25519-sha256,ext-info-c,kex-strict-c-v00@openssh.com"
        hostkey = b"ssh-ed25519,rsa-sha2-256"
        cipher = b"aes128-ctr,chacha20-poly1305@openssh.com"
        if self.mode == "guess":
            kex = b"diffie-hellman-group14-sha256," + kex
        if self.mode == "guessname":        # the exchange's other name first: another
            kex = b"curve25519-sha256@libssh.org," + kex    # first name than the board's
        if self.rekeys:                     # strict KEX is said in the first alone
            kex = b"curve25519-sha256@libssh.org"
        if self.mode == "noalg":
            cipher = b"aes128-ctr,aes256-gcm@openssh.com"
        if self.mode == "nostrict":
            kex = b"curve25519-sha256,ext-info-c"
        if self.mode == "nohostkey":
            hostkey = b"rsa-sha2-256,ecdsa-sha2-nistp256"
        lists = [kex, hostkey, cipher, cipher, b"hmac-sha2-256", b"hmac-sha2-256",
                 b"none,zlib@openssh.com", b"none,zlib@openssh.com", b"", b""]
        return (bytes([KEXINIT]) + os.urandom(16) + b"".join(string(x) for x in lists)
                + bytes([1 if self.mode in GUESSES and not self.rekeys else 0]) + bytes(4))

    def on_open(self, c: Conn) -> None:
        if self.mode == "badver":
            self.put(c, b"SSH-1.5-sshpeer\r\n")
            return
        self.put(c, VERSION + (b"\n" if self.mode == "lf" else b"\r\n"))
        if self.mode == "slow":
            return
        self.i_c = self.kexinit()
        self.packet(c, self.i_c)
        if self.mode in ("guess", "guessname"):     # a guessed packet, of the first exchange,
            self.packet(c, bytes([ECDH_INIT]) + string(bytes(256)))     # which the board drops,
        if self.mode == "guessed":                  # or a right one, which it takes
            self.packet(c, bytes([ECDH_INIT]) + string(self.q_c))
        if self.mode == "drop":
            c.close()

    # Receiving
    def on_fin(self, c: Conn) -> None:
        self.got_fin = True
        if self.closes:
            c.close()

    def on_segment(self, c: Conn, s: Segment) -> bool:
        """In "stall", the window that this side announces closes after
        STALL_TAKES bytes, and what the board sends past it is answered
        and not taken, as its probes are."""
        if self.stall not in (1, 2) or not s.data or s.seq != c.rcv_nxt:
            return True
        room = self.stall_limit - len(c.received)
        if room <= 0:
            c.ack_now()
            return False
        c.window = max(0, room - len(s.data))
        return True

    def on_tick(self, c: Conn, now: float) -> None:
        """The steps of "stall" after its first. Once the window is 0, the
        echo of the first bytes fills the board's ring, and the rest of
        its packet waits in the board's packets to send. A board with a
        full ring of its own sends on then, as this side does: a packet
        to drop, data, and a request that wants a reply. The board must
        read them all with its own packets still waiting, or two boards
        that both send would each wait for the other for ever. Then the
        window opens, and the data goes on."""
        if self.stall == 1 and len(c.received) >= self.stall_limit:
            self.stall = 2
            self.stall_at = now
            self.packet(c, bytes([IGNORE]) + string(b"x"))
            self.chunk(c, 1000)
            self.packet(c, bytes([GLOBAL_REQUEST]) + string(b"keepalive@openssh.com") + b"\1")
        elif self.stall == 2 and (not c.out or now - self.stall_at > STALL_WAIT):
            self.stall = 3
            self.stall_read = not c.out
            if not self.stall_read:
                self.error = self.error or (f"{len(c.out)} bytes not read while the board's "
                                            "packets waited")
            c.window = self.window
            c.ack_now()
            self.more(c)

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
            self.server_kex = True
            if b"kex-strict-s-v00@openssh.com" not in payload:
                raise ValueError("no strict KEX")
            if self.mode in ("slow", "badver"):
                return
            if self.mode == "early":
                self.packet(c, bytes([IGNORE]) + string(b"x"))
            if self.mode == "long":
                self.packet(c, bytes([ECDH_INIT]) + string(self.q_c), length=5004)
                return
            if self.mode not in ("drop", "slow", "badver") \
                    and (self.mode != "guessed" or self.rekeys):
                self.packet(c, bytes([ECDH_INIT]) + string(self.q_c))
        elif kind == ECDH_REPLY:
            self.reply(c, payload)
        elif kind == NEWKEYS:
            assert self.next_keys is not None
            self.rkey = self.next_keys[1]
            self.rseq = 0
            self.kexing = self.server_kex = False
            if self.rekeys:
                self.more(c)
                return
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
            if self.mode == "password":
                self.packet(c, bytes([UA_REQUEST]) + string(self.user) + string(b"ssh-connection")
                            + string(b"password") + b"\0" + string(b"secret"))
            else:
                self.login(c)
        else:
            self.connection(c, kind, payload)

    # The login and the channel
    def login(self, c: Conn) -> None:
        self.packet(c, bytes([UA_REQUEST]) + string(self.user) + string(b"ssh-connection")
                    + string(b"none"))

    def request(self, c: Conn, kind: bytes, want: bool, rest: bytes = b"") -> None:
        self.packet(c, bytes([CH_REQUEST]) + u32(0) + string(kind) + bytes([want]) + rest)

    def open(self, c: Conn, kind: bytes = b"session", number: int = CHANNEL) -> None:
        self.packet(c, bytes([OPEN]) + string(kind)
                    + u32(number, self.my_win, 300 if self.mode == "window" else 32768))

    def terminal(self, c: Conn) -> None:
        self.request(c, b"pty-req", True, string(b"xterm") + u32(80, 24, 0, 0) + string(b"\0"))
        if self.size != (80, 24):
            self.request(c, b"window-change", False, u32(*self.size, 0, 0))
        if self.mode != "noshell":
            self.request(c, b"shell", True)

    def connection(self, c: Conn, kind: int, payload: bytes) -> None:
        if kind == UA_FAILURE:
            if self.mode != "password" or payload[1:] != string(b"none") + b"\0":
                raise ValueError(f"USERAUTH_FAILURE {payload!r}")
            self.replies.append(payload)
            self.login(c)
        elif kind == UA_SUCCESS:
            if self.mode == "nochan":
                self.packet(c, bytes([DATA]) + u32(0) + string(b"early"))
            self.open(c)
        elif kind == OPEN_OK:
            if payload[1:] != u32(CHANNEL, 0, WIN, PKT):
                raise ValueError(f"the channel {payload!r}")
            self.win = WIN
            if self.mode == "requests":
                self.packet(c, bytes([IGNORE]) + string(b"x"))
                self.packet(c, bytes([DEBUG]) + b"\0" + string(b"x") + string(b""))
                self.packet(c, bytes([GLOBAL_REQUEST]) + string(b"tcpip-forward") + b"\1"
                            + string(b"") + u32(80))
                self.packet(c, bytes([GLOBAL_REQUEST]) + string(b"quiet@openssh.com") + b"\0")
                self.request(c, b"env", True, string(b"LANG") + string(b"C"))
                self.request(c, b"exec", True, string(b"ls"))
                self.request(c, b"subsystem", True, string(b"sftp"))
                self.request(c, b"x11-req", False, b"\0" + string(b"") + string(b"") + u32(0))
                self.open(c, number=8)
                self.open(c, b"direct-tcpip", 9)
                self.packet(c, bytes([192]) + b"?")
            self.terminal(c)
        elif kind in (CH_SUCCESS, CH_FAILURE, GLOBAL_FAILURE, OPEN_FAILURE, UNIMPLEMENTED):
            self.replies.append(payload)
            if kind == CH_SUCCESS and len([r for r in self.replies if r[0] == CH_SUCCESS]) == \
                    (3 if self.mode == "requests" else 2):
                self.shell = True               # of pty-req, shell, and env
                self.more(c)
        elif kind == WINDOW:
            channel, n = struct.unpack(">II", payload[1:9])
            if channel != CHANNEL:
                raise ValueError(f"a window of the channel {channel}")
            self.win += n
            self.more(c)
        elif kind == DATA:
            data, _ = take_string(payload, 5)
            if self.server_kex or payload[1:5] != u32(CHANNEL) or len(data) > self.my_win \
                    or self.mode == "window" and len(data) > 300:
                raise ValueError(f"data out of place, {len(data)} bytes")
            self.my_win -= len(data)
            self.echo += data
            if self.mode == "window" and self.my_win < 500:
                self.my_win += 700
                self.packet(c, bytes([WINDOW]) + u32(0, 700))
            self.more(c)
        elif kind in (CH_REQUEST, EOF, CLOSE):
            self.closing.append(payload)
            if kind == CLOSE:
                if self.mode != "close":
                    self.packet(c, bytes([CLOSE]) + u32(0))
                if self.closes:
                    c.close()                   # as OpenSSH does once no channel is left
                self.done = self.closing == ([bytes([CLOSE]) + u32(CHANNEL)] if self.mode == "close"
                                             else [bytes([CH_REQUEST]) + u32(CHANNEL)
                                                   + string(b"exit-status") + b"\0" + u32(0),
                                                   bytes([EOF]) + u32(CHANNEL),
                                                   bytes([CLOSE]) + u32(CHANNEL)])
        else:
            raise ValueError(f"the message {kind}")

    def more(self, c: Conn) -> None:
        """More of the data to the shell, as the server's window lets it,
        and EOF once all of it came back."""
        if not self.shell or self.kexing:
            return
        if self.mode == "overwin":
            self.packet(c, bytes([DATA]) + u32(0) + string(bytes(1000)))
            self.packet(c, bytes([DATA]) + u32(0) + string(bytes(1049)))
            self.shell = False
            return
        if self.mode == "badchan":
            self.packet(c, bytes([DATA]) + u32(5) + string(b"x"))
            self.shell = False
            return
        if self.mode == "stall" and self.stall < 3:
            if not self.stall:                  # the window closes, and the first bytes go
                self.stall = 1
                self.stall_limit = len(c.received) + STALL_TAKES
                c.window = STALL_TAKES
                c.ack_now()
                self.chunk(c, PKT)
            return
        while self.win and self.sent < len(self.data):
            if self.mode in ("rekey", "rekey2", "newkey") and not self.rekeys \
                    and self.sent >= len(self.data) // 2:
                self.rekeys = 1
                self.kexing = True
                self.again(c)
                return
            self.chunk(c, PKT)
        if self.sent == len(self.data) == len(self.echo):
            self.shell = False
            self.finish(c)

    def chunk(self, c: Conn, most: int) -> None:
        """The next bytes of the data, up to most, as the window lets them."""
        chunk = self.data[self.sent:self.sent + min(self.win, most)]
        self.packet(c, bytes([DATA]) + u32(0) + string(chunk))
        self.sent += len(chunk)
        self.win -= len(chunk)

    def again(self, c: Conn) -> None:
        """A key exchange again."""
        self.x = X25519PrivateKey.generate()
        self.q_c = self.x.public_key().public_bytes(serialization.Encoding.Raw,
                                                    serialization.PublicFormat.Raw)
        self.i_c = self.kexinit()
        self.packet(c, self.i_c)
        if self.mode == "rekey2":
            self.packet(c, self.i_c)

    def finish(self, c: Conn) -> None:
        """The end of the data, once all of it came back."""
        if self.mode == "close":
            self.packet(c, bytes([CLOSE]) + u32(0))
        else:
            self.packet(c, bytes([EOF]) + u32(0))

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

        self.sid = self.sid or self.h

        def derive(letter: bytes) -> bytes:
            k1 = hashlib.sha256(k + self.h + letter + self.sid).digest()
            return k1 + hashlib.sha256(k + self.h + k1).digest()
        self.next_keys = (derive(b"C"), derive(b"D"))
        self.first_keys = self.first_keys or self.next_keys
        self.packet(c, bytes([NEWKEYS]))
        self.wkey = self.next_keys[0]
        self.wseq = 0


class SshHost(Ssh):
    """A host of raw packets for the ROM's client, with the Ed25519 key
    key, whose mode says how it goes, or "" for the plain way. Its shell
    sends the bytes of data, which the client's program sends back, then
    EOF, and the client ends the session. pty is what the client asked for
    as its terminal."""

    flipped = SERVICE_ACCEPT

    def __init__(self, key: Ed25519PrivateKey, mode: str = "", data: bytes = b"") -> None:
        self.key = key
        super().__init__(self.public(key), "", data)
        self.mode = mode
        self.my_win = 1000 if mode == "window" else 1 << 20
        self.requests = 0
        self.login_name = b""
        self.pty = b""

    @staticmethod
    def public(key: Ed25519PrivateKey) -> bytes:
        return key.public_key().public_bytes(serialization.Encoding.Raw,
                                             serialization.PublicFormat.Raw)

    def kexinit(self) -> bytes:
        kex = b"curve25519-sha256,kex-strict-s-v00@openssh.com"
        hostkey = b"rsa-sha2-256,ssh-ed25519"
        cipher = b"aes128-ctr,chacha20-poly1305@openssh.com"
        if self.mode == "guess":
            kex = b"diffie-hellman-group14-sha256," + kex
        if self.mode == "guessname":        # the exchange's other name first, and the
            kex = b"curve25519-sha256@libssh.org," + kex    # board's own host key
            hostkey = b"ssh-ed25519,rsa-sha2-256"
        if self.rekeys:                     # strict KEX is said in the first alone
            kex = b"curve25519-sha256@libssh.org"
        if self.mode == "noalg":
            cipher = b"aes128-ctr,aes256-gcm@openssh.com"
        if self.mode == "nostrict":
            kex = b"curve25519-sha256"
        if self.mode == "nohostkey":
            hostkey = b"rsa-sha2-256,ecdsa-sha2-nistp256"
        lists = [kex, hostkey, cipher, cipher, b"hmac-sha2-256", b"hmac-sha2-256",
                 b"none,zlib@openssh.com", b"none", b"", b""]
        return (bytes([KEXINIT]) + os.urandom(16) + b"".join(string(x) for x in lists)
                + bytes([1 if self.mode in GUESSES and not self.rekeys else 0]) + bytes(4))

    def on_open(self, c: Conn) -> None:
        if self.mode in ("lines", "lines33"):
            texts = [b"Welcome", b"", b"SSH", b"x" * 200, b"SSX-2.0-no"] * 7
            for text in texts[:33 if self.mode == "lines33" else 32]:
                self.put(c, text + b"\r\n")
        if self.mode == "badver":
            self.put(c, b"SSH-1.5-sshpeer\r\n")
            return
        self.put(c, VERSION + b"\r\n")
        if self.mode == "slow":
            return
        self.i_s = self.kexinit()
        self.packet(c, self.i_s)
        if self.mode in ("guess", "guessname"):     # a guessed packet, of the first exchange
            self.packet(c, bytes([ECDH_REPLY]) + string(bytes(256)))
        if self.mode == "drop":
            c.close()

    def again(self, c: Conn) -> None:
        self.i_s = self.kexinit()
        self.packet(c, self.i_s)
        if self.mode == "rekey2":
            self.packet(c, self.i_s)
        if self.mode == "newkey":
            self.key = Ed25519PrivateKey.generate()

    def finish(self, c: Conn) -> None:
        if self.mode == "close":
            self.request(c, b"exit-status", False, u32(0))
            self.packet(c, bytes([CLOSE]) + u32(0))
        else:
            self.packet(c, bytes([EOF]) + u32(0))

    def take(self, c: Conn, payload: bytes) -> None:
        kind = payload[0]
        self.messages.append(kind)
        if kind == KEXINIT:
            self.i_c = payload
            self.server_kex = True
            if b"kex-strict-c-v00@openssh.com" not in payload:
                raise ValueError("no strict KEX")
            if self.mode == "early":
                self.packet(c, bytes([IGNORE]) + string(b"x"))
        elif kind == ECDH_INIT:
            self.q_c, _ = take_string(payload, 1)
            if len(self.q_c) != 32:
                raise ValueError("the client's point")
            self.answer(c)
        elif kind == NEWKEYS:
            assert self.next_keys is not None
            self.rkey = self.next_keys[0]
            self.rseq = 0
            self.kexing = self.server_kex = False
            if self.rekeys:
                self.more(c)
        elif kind == SERVICE_REQUEST:
            if payload[1:] != string(b"ssh-userauth"):
                raise ValueError(f"SERVICE_REQUEST {payload!r}")
            if self.mode == "disconnect":
                self.packet(c, bytes([DISCONNECT]) + u32(11) + string(b"bye") + string(b""))
                return
            self.accepted = True
            self.packet(c, bytes([SERVICE_ACCEPT]) + string(b"ssh-userauth"))
        elif kind == UA_REQUEST:
            self.login_name, at = take_string(payload, 1)
            if payload[at:] != string(b"ssh-connection") + string(b"none"):
                raise ValueError(f"USERAUTH_REQUEST {payload!r}")
            if self.mode == "banner":
                self.packet(c, bytes([UA_BANNER]) + string(b"Hello\r\n") + string(b""))
            if self.mode == "noauth":
                self.packet(c, bytes([UA_FAILURE]) + string(b"publickey") + b"\0")
                return
            self.packet(c, bytes([UA_SUCCESS]))
        elif kind == OPEN:
            self.channel(c, payload)
        elif kind == CH_REQUEST:
            self.asked(c, payload)
        elif kind in (EOF, CLOSE, DISCONNECT):
            self.closing.append(payload)
            want = [bytes([EOF]) + u32(CHANNEL), bytes([CLOSE]) + u32(CHANNEL),
                    bytes([DISCONNECT]) + u32(11, 0, 0)]
            self.done = self.closing == (want[1:2] if self.mode == "close" else want)
            if kind == DISCONNECT:
                c.close()
        else:
            self.connection(c, kind, payload)

    def channel(self, c: Conn, payload: bytes) -> None:
        """The client's OPEN of its session."""
        if payload[1:] != string(b"session") + u32(0, WIN, PKT):
            raise ValueError(f"OPEN {payload!r}")
        self.win = WIN
        if self.mode == "nochannel":
            self.packet(c, bytes([OPEN_FAILURE]) + u32(0, 1) + string(b"no") + string(b""))
            return
        if self.mode == "banner":           # what a host may send of its own
            self.packet(c, bytes([DEBUG]) + b"\0" + string(b"x") + string(b""))
            self.packet(c, bytes([GLOBAL_REQUEST]) + string(b"hostkeys-00@openssh.com") + b"\0")
            self.packet(c, bytes([GLOBAL_REQUEST]) + string(b"keepalive@openssh.com") + b"\1")
            self.packet(c, bytes([OPEN]) + string(b"x11") + u32(9, 2048, 1024) + string(b"h")
                        + u32(1))
            self.packet(c, bytes([192]) + b"?")
        self.packet(c, bytes([OPEN_OK]) + u32(0, CHANNEL, self.my_win,
                                              300 if self.mode == "window" else 32768))
        if self.mode == "banner":
            self.request(c, b"keepalive@openssh.com", True)

    def asked(self, c: Conn, payload: bytes) -> None:
        """The client's requests on its channel, a terminal and a shell."""
        name, at = take_string(payload, 5)
        self.requests += 1
        if payload[1:5] != u32(CHANNEL) or payload[at] != 1 \
                or name != (b"pty-req" if self.requests == 1 else b"shell"):
            raise ValueError(f"the request {payload!r}")
        if self.requests == 1:
            self.pty = payload[at + 1:]
            self.packet(c, bytes([CH_FAILURE if self.mode == "nopty" else CH_SUCCESS]) + u32(0))
            return
        self.packet(c, bytes([CH_FAILURE if self.mode == "noshell" else CH_SUCCESS]) + u32(0))
        if self.mode != "noshell":
            self.shell = True
            self.more(c)

    def answer(self, c: Conn) -> None:
        """ECDH_REPLY and NEWKEYS, on which the host's own keys are on."""
        if self.mode == "long":
            self.packet(c, bytes([ECDH_REPLY]) + bytes(100), length=5004)
            return
        self.x = X25519PrivateKey.generate()
        q_s = self.x.public_key().public_bytes(serialization.Encoding.Raw,
                                               serialization.PublicFormat.Raw)
        shared = self.x.exchange(X25519PublicKey.from_public_bytes(self.q_c))
        if self.mode == "zero":
            q_s = bytes(32)
        k_s = string(b"ssh-rsa1234" if self.mode == "badtype" else b"ssh-ed25519") \
            + string(self.public(self.key))
        assert self.version is not None
        k = mpint(shared)
        self.h = hashlib.sha256(string(self.version) + string(VERSION) + string(self.i_c)
                                + string(self.i_s) + string(k_s) + string(self.q_c)
                                + string(q_s) + k).digest()
        sig = self.key.sign(self.h)
        if self.mode == "badsig":
            sig = sig[:40] + bytes([sig[40] ^ 1]) + sig[41:]
        if self.mode == "bigs":
            s = int.from_bytes(sig[32:], "little") + 2**252 + 27742317777372353535851937790883648493
            sig = sig[:32] + s.to_bytes(32, "little")
        self.sid = self.sid or self.h

        def derive(letter: bytes) -> bytes:
            k1 = hashlib.sha256(k + self.h + letter + self.sid).digest()
            return k1 + hashlib.sha256(k + self.h + k1).digest()
        self.next_keys = (derive(b"C"), derive(b"D"))
        self.first_keys = self.first_keys or self.next_keys
        self.packet(c, bytes([ECDH_REPLY]) + string(k_s) + string(q_s)
                    + string(string(b"ssh-ed25519") + string(sig)))
        self.packet(c, bytes([NEWKEYS]))
        self.wkey = self.next_keys[1]
        self.wseq = 0


class Bridge(Script):
    """A connection to the board for a socket of the PC: the bytes of each
    go to the other, and a close to the other's close. It sends as Linux
    does, with probe also as Linux probes a window."""

    whole = True

    def __init__(self, sock: socket.socket, probe: bool = False) -> None:
        self.sock = sock
        self.probe = probe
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


class OpenSsh:
    """OpenSSH's ssh, run on a port of the PC whose connection a Bridge
    takes to the board's port."""

    def __init__(self, tmp: str, peer: Peer, board_port: int, pub: str, data: bytes) -> None:
        self.listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.listener.bind(("127.0.0.1", 0))
        self.listener.listen(1)
        port = self.listener.getsockname()[1]
        known = os.path.join(tmp, "known_hosts")
        with open(known, "w") as f:
            f.write(f"[127.0.0.1]:{port} " + " ".join(open(pub).read().split()[:2]) + "\n")
        self.port = port
        self.log = os.path.join(tmp, "ssh.log")
        self.data = data
        self.out = os.path.join(tmp, "ssh.out")
        stdin = os.path.join(tmp, "ssh.in")
        with open(stdin, "wb") as g:
            g.write(data)
        self.proc = subprocess.Popen(
            ["ssh", "-F", "/dev/null", "-T", "-vvv", "-p", str(port), "-o", "BatchMode=yes",
             "-o", "StrictHostKeyChecking=yes", "-o", f"UserKnownHostsFile={known}",
             "-o", "GlobalKnownHostsFile=/dev/null", "-o", "IdentitiesOnly=yes",
             "-o", "IdentityFile=/dev/null", "-o", "RekeyLimit=16K", "test@127.0.0.1"],
            stdin=open(stdin, "rb"), stdout=open(self.out, "wb"), stderr=open(self.log, "w"))

        def accept() -> None:
            sock, _ = self.listener.accept()
            with peer.lock:
                peer.connect(board_port, Bridge(sock))
        threading.Thread(target=accept, daemon=True).start()

    def stop(self) -> str:
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
        self.proc.wait()
        self.listener.close()
        return open(self.log, errors="replace").read()


class Sshd:
    """OpenSSH's sshd on a port of the PC, as the user, with the host key
    file key, for one connection, which a Bridge brings from niceemu, or
    which a board makes itself to the PC's address."""

    def __init__(self, tmp: str, key: str, address: str = "127.0.0.1") -> None:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.bind((address, 0))
            self.port: int = s.getsockname()[1]
        self.log = os.path.join(tmp, "sshd.log")
        conf = os.path.join(tmp, "sshd_config")
        with open(conf, "w") as f:
            f.write(f"HostKey {key}\nPidFile none\nUsePAM no\nListenAddress {address}\n"
                    "PasswordAuthentication no\nKbdInteractiveAuthentication no\n")
        self.proc = subprocess.Popen(["/usr/sbin/sshd", "-D", "-ddd", "-p", str(self.port),
                                      "-f", conf], stderr=open(self.log, "w"),
                                     stdout=subprocess.DEVNULL)
        # Its log says when it listens; a connection to see it would be its one
        end = time.monotonic() + 20
        while "Server listening" not in open(self.log, errors="replace").read():
            if self.proc.poll() is not None or time.monotonic() > end:
                self.proc.kill()
                raise RuntimeError("sshd does not listen:\n" + self.stop())
            time.sleep(0.05)

    def bridge(self) -> Bridge:
        """The connection to sshd, which probes the window. The client's
        window is smaller after its SYN when other connections opened
        meanwhile, so what is left of it after sshd's version may be less
        than half of the SYN's, for which Linux waits, but not for long."""
        sock = socket.create_connection(("127.0.0.1", self.port), timeout=10)
        sock.settimeout(None)
        return Bridge(sock, probe=True)

    def stop(self) -> str:
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()
        self.proc.wait()
        return open(self.log, errors="replace").read()
