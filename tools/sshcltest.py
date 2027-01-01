#!/usr/bin/env python3
"""Check the ROM's SSH client without a board (doc/SSH.md, issue #250).

It runs the ROM of the tests with tls/build/sshcl.bin, the program of
tls/test/sshnet.nasm as a client, in niceemu with --eth-udp and
--eth-peer, whose frames go to lib/tcppeer.py, the host 10.0.0.2. The
program connects to a port for each case, 4 of them at once, and echoes
what the host's shell sends: the hosts of lib/sshpeer.py, and OpenSSH's
sshd through a bridge to a port of the PC, which refuses the login with
the method none. It checks the results that the program stores and what
the hosts saw, as sshtest.py does for the server: the handshake, the
check of the host's signature, its key's fingerprint, the login, the
channel, the bytes echoed, a key exchange again, the end of the session,
the keys, at most SV_STEPS steps of the CPU in a call, the host's packets
read while the client's own wait, and the faults, each with its error,
the connection closed, and the secrets cleared.

It prints a line for each check, and last how many passed, and exits with
status 1 when one fails. It needs what sshtest.py needs, and sshd, and
the program, which make -C tls build/sshcl.bin builds.
"""

import os
import random
import subprocess
import sys
import tempfile
from typing import Dict, List, Optional, Tuple

import sshtest
from sshtest import (ABORTED, CASE_WORDS, E_SSHALG, E_SSHPROTO, E_SSHSTRICT, E_SSHTAG, E_SSHTIME, E_THANDLE,
                     PEER_CLOSED, PH_ECDH, PH_KEXINIT, PH_OPEN, PH_SERVICE, PH_VERSION, PH_X2,
                     REPO, RESULTS, SV_STEPS, as_bytes, check, fingerprint, free_port, signed,
                     stall_checks)

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from lib.sshpeer import Sshd, SshHost, string, u32
from lib.tcppeer import Peer, Script

PROGRAM = os.path.join(REPO, "tls", "build", "sshcl.bin")
E_TREFUSED, E_SSHKEY, E_SSHSIG, E_SSHAUTH = -53, -69, -77, -78
PH_START, PH_SIGN, PH_AUTH, PH_VERIFY = 0, 6, 9, 13
SSHD, REFUSED = "sshd", "refused"
USER = b"anna of the bbs"               # as sshnet.nasm's sn.name
PTY = string(b"vt100") + u32(132, 50, 0, 0) + string(b"\0")
# The cases, as sshtest.py's CASES, from the port 2200 on: the mode of the
# host, SSHD, or REFUSED, a port with no host, what ends the session, the
# phase then, or None for any, and the bytes of the host's shell. "stall"
# is the last, as in sshtest.py
CASES: List[Tuple[str, int, Optional[int], int]] = [
    ("", PEER_CLOSED, PH_OPEN, 65536),
    (SSHD, E_SSHAUTH, PH_AUTH, 0),
    ("slow", E_SSHTIME, PH_KEXINIT, 0),
    (REFUSED, E_TREFUSED, PH_START, 0),
    ("split", PEER_CLOSED, PH_OPEN, 2000),
    ("guess", PEER_CLOSED, PH_OPEN, 1000),
    ("lines", PEER_CLOSED, PH_OPEN, 1000),
    ("window", PEER_CLOSED, PH_OPEN, 16384),
    ("rekey", PEER_CLOSED, PH_OPEN, 32768),
    ("banner", PEER_CLOSED, PH_OPEN, 100),
    ("nopty", PEER_CLOSED, PH_OPEN, 100),
    ("close", PEER_CLOSED, PH_OPEN, 1500),
    ("abort", ABORTED, PH_OPEN, 100),
    ("badsig", E_SSHSIG, PH_SIGN, 0),
    ("bigs", E_SSHSIG, PH_VERIFY, 0),
    ("badtype", E_SSHPROTO, PH_ECDH, 0),
    ("newkey", E_SSHSIG, PH_ECDH, 4000),
    ("rekey2", E_SSHPROTO, PH_ECDH, 4000),
    ("noauth", E_SSHAUTH, PH_AUTH, 0),
    ("nochannel", E_SSHAUTH, PH_OPEN, 0),
    ("noshell", E_SSHAUTH, PH_OPEN, 0),
    ("noalg", E_SSHALG, PH_KEXINIT, 0),
    ("nostrict", E_SSHSTRICT, PH_KEXINIT, 0),
    ("nohostkey", E_SSHALG, PH_KEXINIT, 0),
    ("lines33", E_SSHPROTO, PH_VERSION, 0),
    ("badver", E_SSHPROTO, PH_VERSION, 0),
    ("early", E_SSHPROTO, PH_ECDH, 0),
    ("long", E_SSHPROTO, PH_ECDH, 0),
    ("zero", E_SSHPROTO, PH_X2, 0),
    ("flip", E_SSHTAG, PH_SERVICE, 0),
    ("overwin", E_SSHPROTO, PH_OPEN, 10),
    ("badchan", E_SSHPROTO, PH_OPEN, 10),
    ("drop", PEER_CLOSED, None, 0),
    ("disconnect", PEER_CLOSED, PH_SERVICE, 0),
    ("guessname", PEER_CLOSED, PH_OPEN, 1000),
    ("stall", PEER_CLOSED, PH_OPEN, 5000),
]
CHECKED = (E_SSHAUTH, E_SSHTAG)         # the errors after the signature's check


def host_checks(name: str, w: List[int], host: SshHost, want: int, reset: bool) -> None:
    """The checks of a session whose shell opened."""
    check(f"{name}: the user's name", as_bytes(w[8:25]).split(b"\0")[0] == USER == host.login_name,
          f"{host.login_name!r}")
    check(f"{name}: the terminal", (w[25], w[26]) == (132, 50) and host.pty == PTY,
          f"{w[25]} {w[26]} {host.pty!r}")
    check(f"{name}: the host's checks", host.error is None, f"{host.error}")
    keys = host.first_keys or (b"", b"")
    check(f"{name}: the keys and the session's identifier are the host's",
          as_bytes(w[28:44]) == keys[1] and as_bytes(w[44:60]) == keys[0]
          and as_bytes(w[60:68]) == host.sid, f"{as_bytes(w[28:32]).hex()}")
    if want == ABORTED:
        check(f"{name}: the client reset the connection", reset)
        return
    check(f"{name}: {len(host.data)} bytes echoed", host.echo == host.data
          and w[5] == len(host.data), f"{len(host.echo)} {w[5]}")
    check(f"{name}: the channel's end", host.done and host.got_fin, f"{host.closing}")
    check(f"{name}: no RST of the client after its close", not reset)
    if host.mode == "rekey":
        check(f"{name}: new keys", host.rekeys == 1 and host.next_keys != keys)
    if host.mode == "banner":
        kinds = [r[0] for r in host.replies]
        check(f"{name}: the replies", sorted(kinds) == [3, 82, 92, 100]
              and [r for r in host.replies if r[0] == 92][0][1:9] == u32(9, 1),
              f"{host.replies}")
    if host.mode == "stall":
        stall_checks(name, host)


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        file = os.path.join(tmp, "hostkey")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", file], check=True)
        sshd = Sshd(tmp, file)
        peer = Peer()
        peer.emu_port = free_port()
        hosts: Dict[int, SshHost] = {}
        for k, (mode, _, _, size) in enumerate(CASES):
            if mode == SSHD:
                peer.listen(2200 + k, sshd.bridge)
            elif mode != REFUSED:
                data = random.Random(k).randbytes(size).replace(b"!", b"?")
                if mode == "abort":
                    data = b"!" + data
                hosts[k] = SshHost(Ed25519PrivateKey.generate(), mode, data)

                def script(host: Script = hosts[k]) -> Script:
                    return host
                peer.listen(2200 + k, script)
        words, value = sshtest.run(tmp, peer, PROGRAM, len(CASES))
        log = sshd.stop()
        check("the program stores the words of every case", value == CASE_WORDS * len(CASES),
              f"{value}")
        for k, (mode, want, phase, _) in enumerate(CASES):
            name = mode or "plain"
            w = [words.get(RESULTS + CASE_WORDS * k + i, 0) for i in range(CASE_WORDS)]
            host = hosts.get(k)
            opened = phase == PH_OPEN and want in (PEER_CLOSED, ABORTED)
            conns = peer.conns_on(2200 + k)
            check(f"{name}: ssh_connect", signed(w[0]) == 0, f"{signed(w[0])}")
            check(f"{name}: no fingerprint before the check", signed(w[79]) == E_SSHKEY,
                  f"{signed(w[79])}")
            check(f"{name}: the session ends with {want}", signed(w[1]) == want,
                  f"{signed(w[1])}" + (f", {host.error}" if host is not None else ""))
            if phase is not None:
                check(f"{name}: in the phase {phase}", w[2] == phase, f"{w[2]}")
            check(f"{name}: at most {SV_STEPS} steps in a call ({w[3]}, {w[4]} in all)",
                  w[3] <= SV_STEPS)
            check(f"{name}: MON_TCP_FREE after the close", w[6] == 0, f"{signed(w[6])}")
            check(f"{name}: the secrets cleared", w[68] == 0)
            check(f"{name}: ssh_send on the free block", signed(w[69]) == E_THANDLE,
                  f"{signed(w[69])}")
            end = 0 if want == ABORTED or opened and mode != "close" else want
            check(f"{name}: ssh_info's result and end", w[7] == 0 and signed(w[27]) == end,
                  f"{signed(w[7])} {signed(w[27])}")
            if host is None:
                continue
            if not opened:
                check(f"{name}: the client closed the connection", host.got_fin)
                if want not in CHECKED and phase != PH_OPEN and mode not in ("newkey", "rekey2",
                                                                             "disconnect"):
                    check(f"{name}: no login", not host.login_name and not host.accepted)
                continue
            check(f"{name}: the host's fingerprint", w[70] == 0
                  and as_bytes(w[71:79]) == fingerprint(host.host_key), f"{signed(w[70])}")
            host_checks(name, w, host, want, any(c.reset for c in conns))
        for name, text in [
                ("sshd: the exchange", "kex: algorithm: curve25519-sha256"),
                ("sshd: the host key", "kex: host key algorithm: ssh-ed25519"),
                ("sshd: strict KEX", "will use strict KEX ordering"),
                ("sshd: the client's keys", "SSH2_MSG_NEWKEYS received"),
                ("sshd: the login", "userauth-request for user anna of the bbs service "
                                    "ssh-connection method none")]:
            check(name, text in log, log[-1500:])
    print(f"{sshtest.passed}/{sshtest.passed + sshtest.failed} passed")
    sys.exit(1 if sshtest.failed else 0)


if __name__ == "__main__":
    main()
