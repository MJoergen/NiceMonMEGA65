# SSH: the design

This is the design note of issue #245: an SSH server in the TLS image,
for the BBS of #208, whose request is MJoergen/nice_bbs#1. It is built
on the pieces of the TLS image ([TLS.md](TLS.md)): SHA-256, ChaCha20
and Poly1305, X25519, SHA-384's SHA-512, and the random words. Stages 0
to 5, the frame, the pieces, the host key, the transport, the channel,
and BASIC's statements, are written, and so is stage 6, the board.

## Contents

- [Decisions](#decisions)
- [What the BBS needs](#what-the-bbs-needs)
- [The pieces](#the-pieces)
- [The host key](#the-host-key)
- [The session block](#the-session-block)
- [The entries](#the-entries)
- [The protocol](#the-protocol)
- [Steps, not waits](#steps-not-waits)
- [BASIC](#basic)
- [Testing](#testing)
- [Stages](#stages)
- [Not included](#not-included)
- [Risks](#risks)

## Decisions

Taken with the user on 2026-12-20, the last in stage 2.

| Question | Decision | Why |
|---|---|---|
| Client or server | The server alone. A client, with its known hosts and its terminal emulator, is #250. | The BBS needs the server. A client is the larger piece, as a shell's escape sequences need an emulator. |
| The host key | Ed25519 alone, `ssh-ed25519`. | A signature takes well under 0.1 s, where RSA with CRT takes 0.5 to 1 s for each connection. Every current client takes it. |
| The sessions' RAM | A block that the caller gives, as `tcp_open`'s control block. BASIC takes it from its heap, as it does the TCP rings. | `HIMEM` stays where it is for the programs that do not use SSH. |
| The host key's file | OpenSSH's own file, as `ssh-keygen -t ed25519 -N ""` writes it, on the card as `NICE/SSH/HOSTKEY`. | No tool on the PC is needed. |
| The entries | Table 1.14, from entry 63: the server's, and the pieces `sha512_init`, `sha512_end`, and `ed25519_sign`. Each fails with `MON_E_NOTLS` without the image. | As the pieces of #235 and #246. |
| The files | `tls/tls_ed25519.nasm`, `tls/ssh_key.nasm`, and `tls/ssh_server.nasm` in the TLS image. | The pieces are there. The image keeps its name. |
| Not blocking | The handshake goes on in the entries that the program polls, in steps of about 10 ms. X25519 and Ed25519's scalar product run in slices. | The BBS visits every channel in each round of its main loop. |
| Four sessions at once | Each with its own block. One TLS connection at a time stays as it is. | The monitor has 4 TCP handles. |
| The login | The method `none` is accepted. `password` and `keyboard-interactive` are refused. The BBS asks for the name and the password itself. | No hook into BASIC, and no account in the monitor. |
| A login with a key | `publickey`, with a check of Ed25519 and BASIC's choice of the key, is #251. | The BBS calls it later. It needs Ed25519's check, and a handshake that waits for BASIC. |
| How the entries find a session | By its block: `ssh_state`, `ssh_send`, `ssh_recv`, `ssh_close`, and `ssh_info` take the block's address, and `ssh_listen` keeps the TCP handle in it. | The image needs no table of the sessions, and the TLS area stays as it is. |
| Milestone | V4.0.2. | |

## What the BBS needs

From MJoergen/nice_bbs#1, as #245's comment lists it:

- `TCP LISTEN#N, P, SSH`, after which `TCPSTATE`, `TCP$`, `TCP SEND`,
  `TCPIP$`, and `TCP CLOSE` work on the session's channel as on a
  plain one.
- A state of its own while the handshake runs, and "open" only once the
  shell is.
- `TCP CLOSE#N` ends the session so that `ssh` ends with no error.
- The user's name of the login, and the terminal's size: nice to have.
- A reason for a handshake that failed, for the BBS's log.
- No wait for a handshake, and all 4 channels SSH at once.
- A key exchange again in the middle of a call, as OpenSSH asks for one
  after an amount of data or time.
- The host key's fingerprint, as `ssh-keygen -l` prints it.

## The pieces

- **SHA-512** is the SHA-384 of `tls_sha512.nasm` with its own start
  and all 64 bytes of the hash: `sha512_init` and `sha512_end`, with
  `sha384_add` between, on a context of 50 words.
- **Ed25519's signature**, RFC 8032, in `tls_ed25519.nasm`: the secret
  scalar and the prefix from SHA-512 of the seed, r from SHA-512 of the
  prefix and the message, R = r B, and S = r + H(R, A, M) a mod L. The
  points are in extended coordinates on X25519's field, `fe_mul` to
  `fe_inv` of `tls_x25519.nasm`. The product r B takes no jump that
  depends on a secret, as X25519's ladder takes none, and so neither
  does the reduction mod L.
- **ChaCha20 and Poly1305**, as OpenSSH's `chacha20-poly1305@openssh.com`
  joins them: one ChaCha20 key for the packet's length and one for the
  rest, the packet's number as the nonce, and Poly1305 over the
  encrypted length and the rest, with no padding of the extra data.
  The image's `cha_block` and `po_*` routines do it. RFC 8439's state
  is OpenSSH's with a nonce of 0 and the number, while the counter is
  under 2^32.
- **X25519** and **SHA-256** as they are, and the cookie and the
  exchange's scalar from `random_fill`.

## The host key

- **The file**: `NICE/SSH/HOSTKEY`, OpenSSH's private key with no
  passphrase, `openssh-key-v1`, of base64 between its two lines. Its
  one key must be `ssh-ed25519`, and its cipher and KDF `none`. The
  server reads the public key, 32 bytes, and the seed, the first 32
  bytes of the private key. It checks that the two check words are
  equal, and that the private key's public key is the same. Lines may
  end in LF or CR LF.
- **When**: `ssh_listen` reads it, with one file handle, into the
  session block's room for the packet received, at most 4096 bytes. It
  decodes it there, keeps the seed and the public key, and clears the
  file's bytes. A file that is missing, too long, or that cannot be
  read fails with `MON_E_SSHKEY`, and the server makes up no key of its
  own.
- **Its fingerprint**: SHA-256 of the public key's blob, as
  `ssh-keygen -l` prints it in base64 after `SHA256:`. `ssh_hostkey`
  gives its 32 bytes, and BASIC's function its text.
- **Making one**: `ssh-keygen -t ed25519 -N "" -f HOSTKEY`, then
  `tools/nicemon.py sd mkdir SSH` and `sd put HOSTKEY SSH/HOSTKEY`.

## The session block

The caller gives the block, `MON_SSH_WORDS` words, at `ssh_listen`, in
its RAM at `0x40000` or above, and leaves it alone until `ssh_state`
gives `MON_TCP_FREE`. A block below `0x40000` gives `MON_E_TSIZE`, as a
TCP control block does. The TCP control block stays the ROM's until then
too. The block has 2259 words, as `ssh_server.nasm`'s `SB_` names lay it
out:

| Part | Words |
|---|---:|
| The state: the phase, the numbers of the packets, the channel's number and windows, the user's name, and the terminal's size | 44 |
| The host key, the seed and the public key | 16 |
| The exchange: its cookie, the points, the secrets, the hash, the signature, and the new keys | 102 |
| The session's identifier | 8 |
| The keys of the two ways, 64 bytes each | 32 |
| Two SHA-256 contexts | 52 |
| The slices of a scalar product: the points or the ladder, and the scalar | 181 |
| The packets to send, 1152 bytes, packed | 288 |
| The client's data that waits, its window of 2048 bytes, packed | 512 |
| The packet received, up to 4096 bytes, packed | 1024 |
| In all | 2259 |

The client's data has a ring of its own, and does not wait in the packet
received: a program that sends and does not receive would else never see
the growth of the client's window behind that data, and both sides would
wait for ever.

Four sessions take about 9000 words of BASIC's heap, with their TCP
rings beside them.

## The entries

Table 1.14, entries 63 to 72, after `ecdsa_verify`. Each fails with
`MON_E_NOTLS` with no image.

| Entry | What it does |
|---|---|
| `ssh_listen` | R1 a TCP handle that `tcp_listen` gave, R2 the word address of a session block, R3 the byte address of the host key's path inside `NICE`, as `fs_open` takes it, or 0 for `/SSH/HOSTKEY`. Reads the host key, and keeps the handle in the block. Does not wait. → R1 0, or an error: `MON_E_TSIZE` or `MON_E_SSHKEY`. |
| `ssh_state` | R1 the session block. As `tcp_state`, on the block's handle, and goes on with the handshake by a step. `MON_TCP_LISTEN` until a client connects, `MON_TCP_HANDSHAKE`, a new state, from the TCP connection until the shell is open, then `MON_TCP_OPEN`. `MON_TCP_PEER_CLOSED` after the client's EOF, the channel's close, or its disconnect. A session that failed gives its error until `ssh_close`. After `ssh_close`, `MON_TCP_CLOSING`, then `MON_TCP_FREE`, as for a block with no session. |
| `ssh_send` | As `tcp_send`, with the block in R1, on the session's channel. Takes what the client's window and the TCP ring let go. Goes on with the handshake or a new key exchange by a step. |
| `ssh_recv` | As `tcp_recv`, with the block in R1, on the session's channel. Gives the bytes of the channel's data, and answers the rest. Goes on by a step. |
| `ssh_close` | R1 the block, R2 0 or 1. With 0, sends `exit-status` 0, EOF, and the channel's close after the bytes that wait, then closes TCP. With 1, aborts TCP, and the block is free at once, also when its session failed or closes. Once the block is free, its secrets and its host key are cleared. |
| `ssh_info` | R1 the block, R2 the word address of 20 words. Writes the user's name, up to 64 bytes and a 0, packed, 17 words, the terminal's columns and rows, and the session's end, 0 while it runs. |
| `ssh_hostkey` | R1 a session block that `ssh_listen` filled, R2 the word address of 8 words. Writes the fingerprint's 32 bytes. → R1 0, or `MON_E_SSHKEY` for a block with no key. |
| `sha512_init`, `sha512_end` | As `sha384_init` and `sha384_end`, with `sha384_add` between. `sha512_end` writes 16 words. |
| `ed25519_sign` | R1 the word address of a block: the seed and the public key, the message's byte address and its bytes, and 16 words for the signature. → R1 0. |

The errors are new `MON_E_` values after `MON_E_TLSCERT`, -68:
`MON_E_SSHKEY`, no host key or one that cannot be read,
`MON_E_SSHPROTO`, a client that breaks the protocol or sends a packet
too long, `MON_E_SSHALG`, no algorithm in common, `MON_E_SSHTAG`, a
packet whose tag does not fit, and `MON_E_SSHTIME`, a handshake that
took more than 30 seconds. A client that goes away is the TCP
connection's error, or its close.

## The protocol

RFC 4251 to RFC 4254, and OpenSSH's `PROTOCOL` and
`PROTOCOL.chacha20poly1305` for its extensions.

- **The version**: the server sends `SSH-2.0-NiceMon_V4.0.2` first, and
  takes the client's line, up to 255 bytes, with no lines before it.
- **KEXINIT**: the key exchange `curve25519-sha256` or
  `curve25519-sha256@libssh.org`, the host key `ssh-ed25519`, the
  cipher `chacha20-poly1305@openssh.com` both ways, which has its own
  MAC, so the MAC's lists are empty, no compression, and
  `kex-strict-s-v00@openssh.com`. The server sends its KEXINIT with its
  version line, and hashes the client's as it comes.
- **The exchange**: `SSH_MSG_KEX_ECDH_INIT` with the client's point,
  then the server's point, its host key, and the signature of the
  exchange hash. The keys from the hash of the shared secret, the
  exchange hash, a letter, and the session's identifier, RFC 4253 §7.2,
  with SHA-256 again for the second half of each 64 bytes.
- **Strict KEX**, against Terrapin: when the client offers
  `kex-strict-c-v00@openssh.com`, any other message before the first
  NEWKEYS fails, and each NEWKEYS sets the packets' numbers to 0. With
  no strict KEX from the client, the server refuses it, as OpenSSH's
  clients since 9.6 offer it.
- **A key exchange again**: a KEXINIT from the client after the first
  one starts a new exchange on the session's keys. Channel data waits
  until its NEWKEYS, as RFC 4253 §7.1 says. The server starts none of
  its own. Strict KEX is said in the client's first KEXINIT alone, so a
  later one need not name it. An exchange has the handshake's 30 seconds.
- **The login**: `ssh-userauth`, then `none` gets success, and every
  other method a failure that lists `none`. The name is kept.
- **The channel**: one `session`. Its window is 2048 bytes and its
  largest packet 1024, and the server adjusts the window as the program
  reads. `pty-req` and `window-change`, whose size is kept, `env`, which
  is ignored, and `shell` get success, and `exec`,
  `subsystem`, `x11-req`, `auth-agent-req`, forwarding, and a second
  channel are refused. Global requests get a failure.
  `SSH_MSG_IGNORE`, `DEBUG`, and `UNIMPLEMENTED` are dropped, and a
  message that is not known gets `UNIMPLEMENTED`.
- **The end**: `ssh_close` sends no `SSH_MSG_DISCONNECT`, as the
  channel's close is what makes `ssh` end with the exit status, 0. Then
  the server waits up to 2 seconds for the client's FIN, as OpenSSH
  answers with its own close and its DISCONNECT, which must not meet a
  connection that is gone. BASIC's `TCP CLOSE` goes on with those steps
  itself, up to 3 seconds, so that a program may end after it.
- **The packets**: up to 4096 bytes received, and up to 1024 sent, as
  the windows and the largest packet keep the channel's data within
  them. The client's KEXINIT is the longest packet of a handshake.

## Steps, not waits

The entries `ssh_state`, `ssh_send`, and `ssh_recv` each go on with
the handshake by a step, and return. A step is the work on one packet
received, or a slice of a long operation, each of about 11 ms on the
R6:

- X25519 runs its ladder in slices of 48 bits, and Ed25519's r B in
  slices of 32, each with the slice's state in the block, some 450K
  steps of the CPU a slice.
- SHA-512 and SHA-256 of a few hundred bytes are a step each.
- A packet that is not yet whole in the TCP ring waits in it: the step
  reads its length, and returns until it has all of it.

The time of a handshake is the sum of its steps, but a program that
polls its 4 channels in a loop waits no more than a step for each. In
`make sshtest` on 2026-12-20, a handshake with OpenSSH took 11.6M steps
in the calls of `ssh_state`, and a call took at most 1M: the last slice
of r B with the signature's end. On the R6 on 2026-12-28, OpenSSH 9.6
had its shell 0.26 s after it connected, from BASIC and from C alike:
some 110 calls of `ssh_state`, 21 of them slices of 11.4 ms, the
longest 24.4 ms, and the rest some 1.5 ms of packets in all.

## BASIC

- `TCP LISTEN#N, P [, R, S], SSH`: `tcp_listen`, then `ssh_listen`,
  with a block of the heap. `TCPSTATE` is 6 during the handshake.
  `TCP SEND`, `TCP$`, `TCPSTATE`, `TCPIP$`, and `TCP CLOSE` go to the
  `ssh_*` entries on such a channel. `TCP CLOSE#N, 1` aborts.
- `TCPUSER$(N)`, the user's name of the login, and `TCPCOLS(N)` and
  `TCPROWS(N)`, the terminal's size.
- `SSHKEY$`, the host key's fingerprint, `SHA256:` and its base64, for
  the card's key.
- The failures are `ER` 113 with the `DS` values 81 to 85, after TLS's
  80: `No SSH host key`, `SSH protocol error`, `No SSH algorithm in common`,
  `Bad SSH packet`, and `SSH handshake too slow`.
- A failure closes the channel, and is raised once, by the function or
  the statement on that channel that meets it, never by one on another
  channel. The channel can listen again once `TCPSTATE` is 0.
- The session block is in the channel's block of the heap, after the
  rings. Its address stands in the place of the TCP handle, which is how
  BASIC knows a channel with SSH, and the block itself keeps the handle.
  The monitor may give the handle of a session that ended to a new
  channel, so `TCP LISTEN` and `TCP OPEN` set it to -1 in a block that
  still has it.
- `HELP`, and `basic/README.md`'s section on SSH.

## Testing

- **The pieces** in niceemu: SHA-512 with FIPS 180-4's vectors and
  every length to 200 bytes against `hashlib`, and Ed25519 with RFC
  8032's vectors and signatures against `cryptography`'s.
- **The host key**: keys that `ssh-keygen` makes at each run, and files
  that `vectors.py` writes byte for byte as `ssh-keygen` does, good and
  broken: a passphrase, an RSA key, a check word changed, and bad
  base64.
- **`tools/lib/sshpeer.py`**: a client of raw packets on `tcppeer.py`'s
  frames, with `cryptography`'s X25519, Ed25519, ChaCha20, and
  Poly1305, as `tlspeer.py`'s `Raw` is. It checks the server's
  signature, and sends the faults: no algorithm in common, a changed
  byte, a packet too long, a message out of place before NEWKEYS, no
  strict KEX, a drop in the middle of the handshake, a key exchange
  again in a call, 4 sessions at once, and one in its handshake while
  another sends.
- **OpenSSH's `ssh`** through a bridge from a port of the PC to
  `tcppeer.py`, as nice_bbs's `tools/bridge.py` does, with a known host
  file of the test's key, in `make sshtest`, in CI. paramiko is not
  needed.
- **The R6** by hand, with OpenSSH and PuTTY, and the times of the
  handshake and of each step.
- **`make hwtest`** writes no card, so it checks that `TCP LISTEN ...,
  SSH` fails with no host key, and the Nexys4DDR that it has no TLS.

## Stages

Each stage has its tests, and the dev branch passes `make -j test`,
`make -C monitor test`, `make -C basic test`, and `make -C tls test`
after each step.

### Stage 0: the frame

1. [x] This note, and the issues of a client, #250, and of a login
       with a key, #251.
2. [x] Table 1.14 with every entry failing with `MON_E_NOTLS`,
       `mon.nasm`, the errors and `MON_TCP_HANDSHAKE` in `mon.h`. Test:
       `gate.nasm` and `entries.nasm`. With the image, each entry gives
       `MON_E_SSHPROTO` until its stage writes it. The declarations of
       `mon.h` and the stubs of `mon_c.nasm` come with each routine.

### Stage 1: the pieces

1. [x] SHA-512, entries `sha512_init` and `sha512_end`. Test: the unit
       `sha512`, as `sha384`'s, 206 checks against `hashlib`.
2. [x] Ed25519's signature, in slices. Test: the unit `ed25519`, 30
       checks: RFC 8032's tests 1 to 3 and seeds and messages of
       Python's `random`, through the entry and through slices of 1, 7,
       and 64 bits, against RFC 8032's §5.1.6 in Python, and numbers mod
       L. A signature took 4.28M steps in niceemu on 2026-12-20: 83K to
       start, 14.4K a bit of r B's 253, and 564K to end, the inversion,
       the hash, and S. So a slice of 32 bits, 460K steps, is some 5 ms
       on the R6 at 100 MHz, if a step takes a cycle or a little more,
       which stage 6 measures. `entries.nasm` and `tls_c.c` sign RFC 8032's tests 1
       and 2.

### Stage 2: the host key

1. [x] The base64 and the fields of `openssh-key-v1`, `ssh_listen`'s
       read of the file, and `ssh_hostkey`. Test: the unit `sshkey`, 12
       checks, of key files that `vectors.py` writes byte for byte as
       `ssh-keygen` does, 4 good and 8 broken, and `test-sshcard`, 8
       checks, of keys that `ssh-keygen` makes on a card, with the
       fingerprints that `ssh-keygen -l` prints. `entries.nasm` and
       `tls_c.c` call the two with no card.

### Stage 3: the transport

1. [x] `sshpeer.py` and `make sshtest`.
2. [x] The versions, KEXINIT, the exchange, the keys, NEWKEYS, strict
       KEX, and the packets of `chacha20-poly1305@openssh.com`, in
       steps, up to the client's SERVICE_REQUEST of `ssh-userauth`.
       Test: the unit `sshcipher`, 42 checks against ChaCha20 and
       Poly1305 in Python, and `make sshtest`, 105 checks: the keys
       against `sshpeer.py`'s, in one piece, in pieces of 7 bytes, with
       a guessed packet, and with a version line that ends in LF; 11
       clients that break the protocol, each with its error, the
       connection closed, and the secrets cleared; and OpenSSH's `ssh`
       through the bridge, up to `SERVICE_ACCEPT`, which stage 4 takes
       on to the shell.

### Stage 4: the login and the channel

1. [x] `none`, the session channel, its requests and windows, and
       `ssh_send`, `ssh_recv`, `ssh_state`, `ssh_close`, and `ssh_info`.
       Test: `make sshtest`, whose program echoes its channels: 64 KB of
       `sshpeer.py`, and 64 KB of OpenSSH's `ssh` through the bridge,
       with the exit status 0, a client with a window of 1000 bytes,
       requests that are refused, and `ssh_info`'s answers.
2. [x] A key exchange again, 4 sessions at once, and the faults. Test:
       `make sshtest`, 319 checks of 28 sessions, 4 at once: an exchange
       again of `sshpeer.py`, and those of `ssh` with `RekeyLimit=16K`,
       an abort, and 16 clients that break the protocol or stop. It
       found the monitor's TCP keeping the window of a ring of more than
       about 2 KB shut while 3 or 4 connections were open, which is
       fixed.

### Stage 5: BASIC

1. [x] `TCP LISTEN ..., SSH`, the functions, the `DS` values, and
       `HELP`. Test: `basic/test/ssh.py`, 47 checks, in `make sshtest`:
       an echo on 4 channels at once, of `sshpeer.py`'s clients and of
       OpenSSH's `ssh`, 4 clients that fail, with the errors trapped, a
       close, a reset of a channel that closes, the handle of an ended
       session used again, the heap's words after it all, a card with no
       key, and the ROM with no TLS image. The step also made
       `ssh_close` with 1 free a session that failed or closes, whose
       TCP the monitor still used, and clear the host key.

### Stage 6: the board

1. [x] The R6 with OpenSSH 9.6, with the times, and `make hwtest`,
       which now logs in with `ssh` when the card has a key, and checks
       `No SSH host key` when it has none. The R6 found three faults:
       - The handshake took 0.88 s, not 0.26 s, with BASIC's rings of
         512 bytes: the SYN asked for segments of 512 bytes, and Linux
         sends only whole segments while the largest window is at most
         536 bytes, so after the 43 bytes of its version line it waited
         for its probe of the window, 200 ms each time. The SYN now asks
         for half the ring at most, and `tcppeer.py` sends as Linux does.
       - `ssh` ended with `Broken pipe` and the status 255: the server
         closed TCP right after its close of the channel, so the
         client's answer met a RST. The server now waits for the
         client's FIN, up to 2 s, and BASIC's `TCP CLOSE` goes on with
         the close until the session is free, up to 3 s, as `END` resets
         the channels.
       - The monitor freed a handle in CLOSING before it sent the ACK of
         the peer's FIN, when the ACK of its own FIN came in the same
         poll, so the peer sent its FIN again, and got a RST.
2. [x] The docs: `tls/README.md`, `monitor/README.md`'s table 1.14 and
       its section on SSH, `basic/README.md`, PROGRAMMING.md, with a
       server in C, README.md, the release notes, and CLAUDE.md. SYSTEM.md
       needs no change, as a session is in the program's RAM. The times
       on the R6 came with the first step.
3. [x] PuTTY: `plink` 0.81 logs in to the R6 with strict key
       exchange, gets the greeting and its keys back, and ends with the
       status 0, its access granted 0.28 s after it connected.

## Not included

- A client, #250, and `publickey`, #251.
- Host keys of RSA and ECDSA, and a key made on the board.
- Ciphers but `chacha20-poly1305@openssh.com`, and a post-quantum key
  exchange, `mlkem768x25519-sha256`. A recent OpenSSH warns about it,
  and the BBS's README says so.
- SFTP, `scp`, `exec`, forwarding, and a second channel.
- Compression.
- The Nexys4DDR, whose ROM has no TLS image.

## Risks

- **Packets of 4096 bytes** received, where RFC 4253 §6.1 asks for
  35000. A client's KEXINIT that is longer fails. OpenSSH's, PuTTY's,
  and paramiko's are measured in stage 3.
- **The times**, measured on the R6: a handshake is 0.26 s of work,
  in some 110 steps of at most 25 ms.
- **A flood of connections** costs that 0.26 s each, and the BBS's
  limits hold it.
- **Strict KEX refused** turns away an old client, before OpenSSH 9.6
  and PuTTY 0.80. It is the safe choice against Terrapin.
