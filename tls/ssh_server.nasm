; The SSH server of the TLS image (doc/SSH.md, issue #245): its entries,
; ssh_listen to ssh_hostkey, which take the session block that the
; program gives, and keep it until the session ends.
;
; A session block has SB_WORDS words, in the program's RAM at PROGRAM or
; above, within the first 64M words, which the byte window reaches: the
; magic word while it holds a session, the TCP handle, the host key, the
; state of the session, the frame of a scalar product, the packets to
; send, and, at the end, the packet received, which holds the key file
; while ssh_listen reads it. The routines here keep the block's address
; in R12.
;
; ssh_state, ssh_send, and ssh_recv go on with the session by a step at
; each call, and return: a step is the work on one packet received, or a
; slice of X25519's ladder or of Ed25519's r B, some 450K steps of the
; CPU. The phase, SB_PHASE, says what the session waits for. The server sends
; its version line and its KEXINIT first, and takes the client's: its
; version line, a byte at a time up to its LF, then its KEXINIT, whose
; lists must hold the server's algorithms and strict KEX, and its
; ECDH_INIT. Then X25519 makes the server's point, Q_S, and the shared
; secret, K, from a secret x of random_fill, the exchange hash H and
; the keys come from them, and Ed25519 signs H. The reply and NEWKEYS
; go out together, and the server's packets are encrypted from there.
; The client's NEWKEYS turns on the keys of its own, and the transport is
; up. With strict KEX, any other message before the client's NEWKEYS
; fails, and each NEWKEYS sets the numbers of the packets to 0. The
; client asks for ssh-userauth, and the login with the method none is
; taken, with its user's name; then its session channel, its terminal,
; and its shell, after which ssh_state gives MON_TCP_OPEN. A KEXINIT of
; the client after the first starts a key exchange again, on the keys of
; the session, and the channel's data waits until its NEWKEYS.
;
; The data of the client waits in a ring, SB_DATA, for ssh_recv, so that
; the packets after it, such as the growth of the client's window that
; ssh_send waits for, are read while a program sends and does not
; receive. The client may send SV_WIN bytes, its window, which the ring
; holds, and ssh_recv adds to the window as it takes them. ssh_send builds a CHANNEL_DATA in SB_WBUF of what the
; client's window and its largest packet let go. ssh_close sends the
; exit-status 0, EOF, and the channel's close, after the packets that
; wait, then closes the TCP connection, and ssh_state gives
; MON_TCP_CLOSING until the handle is free, then MON_TCP_FREE.
;
; A packet received is read into SB_RBUF from its start: its first 4
; bytes, the length, then the rest, and its tag, as tcp_recv gives them.
; A packet to send is built in SB_WBUF, after those that wait, and
; tcp_send takes them from SB_WPOS to SB_WEND. Each packet has a multiple
; of 4 bytes, as the version line has too, so each starts on a word, as
; the cipher needs (ssh_cipher.nasm). The exchange hash's context after
; the two version lines is kept, SB_HV, so that a key exchange again
; needs not the client's line.

SB_MAGIC        .EQU    0               ; SSH_MAGIC while the block holds a session,
SB_HANDLE       .EQU    1               ; its TCP handle, or -1 once it is free, as BASIC sets it too,
SB_KEY          .EQU    2               ; 16: the host key's seed, then its public key,
SB_PHASE        .EQU    18              ; the phase, PH_START to PH_CLOSE,
SB_END          .EQU    19              ; 0, or what ssh_state gives once the session ended:
SB_FLAGS        .EQU    20              ; its error, or MON_TCP_PEER_CLOSED; the flags, F_,
SB_RSEQ         .EQU    21              ; the numbers of the packets received,
SB_WSEQ         .EQU    22              ; and sent,
SB_RGOT         .EQU    23              ; the bytes of the packet received that came in,
SB_RLEN         .EQU    24              ; and that it has in all, with its tag,
SB_PLEN         .EQU    25              ; the bytes of its payload, once it is whole,
SB_WPOS         .EQU    26              ; the next byte of SB_WBUF to send,
SB_WEND         .EQU    27              ; and the end of the packets there,
SB_DEAD         .EQU    28              ; the limit of the handshake's time, in microseconds,
SB_TMP          .EQU    29              ; 2: the bytes of a number, for a hash,
SB_KLEN         .EQU    31              ; the bytes of K's mpint, its length's too,
SB_SP           .EQU    32              ; the stack pointer of sv_step, for sv_bad,
SB_BACK         .EQU    33              ; the phase after the client's NEWKEYS,
SB_CHAN         .EQU    34              ; the client's number of the channel,
SB_CWIN         .EQU    35              ; its window, the bytes that the server may send,
SB_CMAX         .EQU    36              ; and its largest packet,
SB_LWIN         .EQU    37              ; the bytes that the client may send,
SB_DPOS         .EQU    38              ; the byte of SB_DATA that ssh_recv takes next,
SB_DLEN         .EQU    39              ; and the bytes that wait there,
SB_READ         .EQU    40              ; the bytes that ssh_recv took since the window grew,
SB_USER         .EQU    41              ; 17: the user's name, packed, up to 64 bytes and a 0,
SB_COLS         .EQU    58              ; the terminal's columns,
SB_ROWS         .EQU    59              ; and rows, after the name, as ssh_info gives them,
SB_COOKIE       .EQU    60              ; 4: the cookie of the server's KEXINIT,
SB_QC           .EQU    SB_COOKIE+4     ; 8: the client's point,
SB_QS           .EQU    SB_QC+8         ; 8: the server's,
SB_XS           .EQU    SB_QS+8         ; 8: its secret x,
SB_KRAW         .EQU    SB_XS+8         ; 8: X25519's shared secret,
SB_K            .EQU    SB_KRAW+8       ; 10: and K as an mpint,
SB_H            .EQU    SB_K+10         ; 8: the exchange hash,
SB_SID          .EQU    SB_H+8          ; 8: the session's identifier,
SB_SIG          .EQU    SB_SID+8        ; 16: the signature of H,
SB_RKEY         .EQU    SB_SIG+16       ; 16: the key of the packets received,
SB_WKEY         .EQU    SB_RKEY+16      ; 16: and of those sent,
SB_NKEY         .EQU    SB_WKEY+16      ; 32: the new keys, the client's, then the server's,
SB_HV           .EQU    SB_NKEY+32      ; SHA_WORDS: the hash after the version lines,
SB_HASH         .EQU    SB_HV+SHA_WORDS  ; SHA_WORDS: the exchange hash's,
SB_FRAME        .EQU    SB_HASH+SHA_WORDS  ; EK_WORDS: a scalar product's frame,
SB_WBUF         .EQU    SB_FRAME+EK_WORDS  ; SB_WWORDS: the packets to send,
SB_WWORDS       .EQU    288
SB_DATA         .EQU    SB_WBUF+SB_WWORDS  ; SV_WIN/4: the client's data, a ring,
SB_RBUF         .EQU    SB_WORDS-SB_RWORDS  ; SB_RWORDS: the packet received, at the end
SB_RWORDS       .EQU    1024
SB_WORDS        .EQU    MON_SSH_WORDS   ; of mon.nasm, as mon.h has it
SSH_MAGIC       .EQU    0x4853534E      ; NSSH in packed ASCII

F_ENCIN         .EQU    1               ; the packets received are encrypted,
F_ENCOUT        .EQU    2               ; and those sent,
F_SKIP          .EQU    4               ; the client's guessed packet is dropped,
F_KEXED         .EQU    8               ; the session has its identifier,
F_REKEY         .EQU    16              ; a key exchange again runs,
F_CHAN          .EQU    32              ; the channel is open,
F_SHELL         .EQU    64              ; and its shell,
F_EOF           .EQU    128             ; the client sent its EOF,
F_BYE           .EQU    256             ; ssh_close's packets wait to be built,
F_TCPDONE       .EQU    512             ; and the TCP connection is closed
F_LINGER        .EQU    1024            ; ssh_close awaits the client's close of TCP

PH_START        .EQU    0               ; the phases: the TCP connection is open,
PH_VERSION      .EQU    1               ; the client's version line,
PH_KEXINIT      .EQU    2               ; its KEXINIT,
PH_ECDH         .EQU    3               ; its ECDH_INIT,
PH_X1           .EQU    4               ; X25519 of x and 9,
PH_X2           .EQU    5               ; of x and Q_C,
PH_SIGN         .EQU    6               ; the signature of H,
PH_NEWKEYS      .EQU    7               ; the client's NEWKEYS,
PH_SERVICE      .EQU    8               ; its SERVICE_REQUEST,
PH_AUTH         .EQU    9               ; its login,
PH_OPEN         .EQU    10              ; the channel,
PH_CLOSE        .EQU    11              ; and the close of ssh_close

M_DISCONNECT    .EQU    1               ; the messages
M_IGNORE        .EQU    2
M_UNIMPL        .EQU    3
M_DEBUG         .EQU    4
M_SERVICE_REQ   .EQU    5
M_SERVICE_ACC   .EQU    6
M_KEXINIT       .EQU    20
M_NEWKEYS       .EQU    21
M_ECDH_INIT     .EQU    30
M_ECDH_REPLY    .EQU    31
M_UA_REQ        .EQU    50
M_UA_FAIL       .EQU    51
M_UA_OK         .EQU    52
M_GLOBAL        .EQU    80
M_GLOBAL_FAIL   .EQU    82
M_OPEN          .EQU    90
M_OPEN_OK       .EQU    91
M_OPEN_FAIL     .EQU    92
M_WINDOW        .EQU    93
M_DATA          .EQU    94
M_XDATA         .EQU    95
M_EOF           .EQU    96
M_CLOSE         .EQU    97
M_REQ           .EQU    98
M_REQ_OK        .EQU    99
M_REQ_FAIL      .EQU    100

SV_CONNECTING   .EQU    1               ; tcp_state's MON_TCP_CONNECTING,
SV_OPEN         .EQU    2               ; MON_TCP_OPEN,
SV_PEER_CLOSED  .EQU    3               ; MON_TCP_PEER_CLOSED,
SV_CLOSING      .EQU    4               ; MON_TCP_CLOSING,
SV_LISTEN       .EQU    5               ; MON_TCP_LISTEN,
SV_HANDSHAKE    .EQU    6               ; and MON_TCP_HANDSHAKE
SV_US           .EQU    0xFFFFFF44      ; the microseconds since the reset
SV_WAIT         .EQU    30000000        ; the handshake's limit, 30 s
SV_LINGER       .EQU    2000000         ; the wait for the client's close after ssh_close's, 2 s
SV_RMAX         .EQU    4*SB_RWORDS-20  ; the most bytes of a packet's length
SV_XBITS        .EQU    48              ; the bits of X25519's ladder in a step,
SV_EBITS        .EQU    32              ; and of Ed25519's r B
SV_WIN          .EQU    2048            ; the client's window, a power of 2,
SV_PKT          .EQU    1024            ; and its largest packet of data
SV_ROOM         .EQU    4*SB_WWORDS-48  ; the most of SB_WEND for a packet of data

; t_ssh_listen: entry 63. R1 a TCP handle that tcp_listen gave, R2 the
; word address of a session block, plain or in the word window, R3 the
; byte address of the host key's path, up to a 0 byte, as fs_open takes
; a path, or 0 for /SSH/HOSTKEY. Reads the key into the block, and clears
; the file's bytes from it, and the rest of the block, so that the
; handshake starts once a client connects. R1 = 0, MON_E_TSIZE for a
; block out of its place, or MON_E_SSHKEY for a key that is not there or
; cannot be read.
t_ssh_listen
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R12
                MOVE    R7, R1          ; the handle
                MOVE    R8, R3          ; the path
                MOVE    R1, R2
                CALL    sv_block
        ?Z      JMP     sv_listen_end
                CLR     @SB_MAGIC[R12]
                ADD     R2, R12, SB_RBUF  ; the path, a character a word
                MOVE    R3, 255
                MOVE    R1, sv_keypath
                TST     R8
        ?!Z     JMPR    sv_listen_arg
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMPR    :-
                JMPR    sv_listen_open
sv_listen_arg
                MOVE[M] @R2++, @R8++
        ?Z      JMPR    sv_listen_open
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    sv_listen_arg
                JMP     sv_listen_bad   ; too long
sv_listen_open
                ADD     R1, R12, SB_RBUF
                CLR     R2
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     sv_listen_bad
                MOVE    R8, R1
                CLR     R9              ; the bytes read
:
                MOVE    R1, R8
                ADD     R2, R12, SB_RBUF
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                ADD     R2, R2, R9
                SUB[M]  R3, 4*SB_RWORDS, R9
        ?Z      JMPR    sv_listen_long
                CALL    FS_READ
                TST     R1
        ?N      JMPR    sv_listen_long
                ADD     R9, R9, R1
                TST     R1
        ?!Z     JMPR    :-
                MOVE    R1, R8
                CALL    FS_CLOSE
                ADD     R1, R12, SB_RBUF  ; parsed
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R2, R9
                ADD     R3, R12, SB_KEY
                CALL    sk_parse
                MOVE    R8, R1
                ADD     R1, R12, SB_PHASE  ; the file cleared, and the
                MOVE    R2, SB_WORDS-SB_PHASE  ; session's state
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                MOVE[M] R1, R8
        ?!Z     JMPR    sv_listen_end
                MOVE    @SB_HANDLE[R12], R7
                MOVE    @SB_MAGIC[R12], SSH_MAGIC
                JMPR    sv_listen_end
sv_listen_long
                MOVE    R1, R8
                CALL    FS_CLOSE
sv_listen_bad
                MOVE    R1, MON_E_SSHKEY
sv_listen_end
                POP     R12
                POP     R9
                POP     R8
                POP     R7
                RET

; t_ssh_connect: entry 77, SSH's client. R1 = MON_E_SSHPROTO until stage
; 3 of doc/SSH.md's client writes it.
t_ssh_connect
                MOVE    R1, MON_E_SSHPROTO
                RET

; t_ssh_hostkey: entry 69. R1 a session block that ssh_listen filled, R2
; the word address of 8 words, each plain or in the word window. Writes
; the fingerprint of its host key, SHA-256 of the public key's blob, as
; ssh-keygen -l prints it in base64. R1 = 0, MON_E_TSIZE for a block out
; of its place, or MON_E_SSHKEY for a block that holds no key.
t_ssh_hostkey
                PUSH    R12
                PUSH    R2
                CALL    sv_block
                POP     R2
        ?Z      JMPR    :+
                MOVE    R1, MON_E_SSHKEY
                CMP     @SB_MAGIC[R12], SSH_MAGIC
        ?!Z     JMPR    :+
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R2, R1
                ADD     R1, R12, SB_KEY+8
                CALL    sk_fp
                CLR     R1
:
                POP     R12
                RET

; t_ssh_state: entry 64. R1 a session block that ssh_listen filled, plain
; or in the word window. Goes on with the session by a step. R1 =
; MON_TCP_LISTEN until a client connects, MON_TCP_HANDSHAKE until the
; shell is open, then MON_TCP_OPEN, and MON_TCP_PEER_CLOSED after the
; client's EOF. Once the session ended, its error, MON_E_SSHPROTO,
; MON_E_SSHALG, MON_E_SSHTAG, MON_E_SSHTIME, or one of TCP, or
; MON_TCP_PEER_CLOSED after the client's close, until ssh_close. After
; ssh_close, MON_TCP_CLOSING until the TCP handle is free, then
; MON_TCP_FREE, as for a block that holds no session. A block out of its
; place gives MON_E_TSIZE.
t_ssh_state
                MOVE    R4, sv_do_state

; sv_entry: the entry whose routine is R4, with its arguments: R7-R12
; saved, R12 = the plain address of the session block R1, and the
; routine called with R2 and R3 as they came. A block out of its place
; gives MON_E_TSIZE, and one that holds no session MON_TCP_FREE for
; sv_do_state, and MON_E_THANDLE for the others.
sv_entry
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R7, R4
                CALL    sv_block
        ?Z      JMPR    sv_leave
                CLR     R1
                CMP     R7, sv_do_state
        ?!Z     MOVE    R1, MON_E_THANDLE
                CMP     @SB_MAGIC[R12], SSH_MAGIC
        ?Z      CALL    R7
sv_leave
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sv_poll: the session of the block at R12 by a step, as ssh_state gives
; it, in R1. Uses R1-R11.
sv_do_state
sv_poll
                CMP     @SB_PHASE[R12], PH_CLOSE
        ?Z      JMP     sv_closing
                TST     @SB_END[R12]
        ?Z      JMPR    :+
                CALL    sv_tcp
                MOVE    R1, @SB_END[R12]
                RET
:
                MOVE    R1, @SB_HANDLE[R12]
                CALL    TCP_STATE
                CMP     R1, SV_LISTEN
        ?Z      RET
                MOVE    R2, R1
                MOVE    R1, SV_HANDSHAKE
                CMP     R2, SV_CONNECTING
        ?Z      RET
                CMP     R2, SV_OPEN     ; the bytes that wait after the
        ?Z      JMPR    sv_poll_step    ; client's FIN are read too
                CMP     R2, SV_PEER_CLOSED
        ?Z      JMPR    sv_poll_step
                MOVE    R1, R2          ; the connection's end, or a handle
                TST     R1              ; that is free or closing
        ?!N     MOVE    R1, MON_E_THANDLE
                JMP     sv_fail
sv_poll_step
                CALL    sv_step
                TST     R1
        ?!Z     JMP     sv_fail
                MOVE    R1, SV_HANDSHAKE
                AND[M]  R2, @SB_FLAGS[R12], F_SHELL
        ?Z      RET
                MOVE    R1, SV_OPEN
                AND[M]  R2, @SB_FLAGS[R12], F_EOF
        ?!Z     MOVE    R1, SV_PEER_CLOSED
                RET

; sv_closing: the close of ssh_close by a step: the packets that wait
; sent, then those of ssh_close built and sent; for a session that was
; open, the client's answer awaited, its own close of the channel and of
; its side of TCP, whose bytes are dropped, for up to SV_LINGER after
; ssh_close's packets, so that its close does not meet a connection that
; is gone; then the TCP connection closed, and the secrets cleared. R1 = MON_TCP_CLOSING until the TCP handle is free, then
; MON_TCP_FREE, and the block holds no session. Uses R1-R11.
sv_closing
                AND[M]  R0, @SB_FLAGS[R12], F_TCPDONE
        ?!Z     JMPR    sv_closing_tcp
                CALL    sv_flush
                CMP     R1, 1
        ?Z      JMPR    sv_closing_wait
                TST     R1
        ?N      JMPR    sv_closing_close  ; an error of TCP
                AND[M]  R0, @SB_FLAGS[R12], F_BYE
        ?Z      JMPR    sv_closing_linger
                AND     @SB_FLAGS[R12], @SB_FLAGS[R12], 0xFFFFFFFF-F_BYE
                ADD     @SB_DEAD[R12], @SV_US, SV_LINGER
                CALL    sv_bye
                CALL    sv_flush
                CMP     R1, 1
        ?Z      JMPR    sv_closing_wait
                TST     R1
        ?N      JMPR    sv_closing_close
sv_closing_linger
                AND[M]  R0, @SB_FLAGS[R12], F_LINGER
        ?Z      JMPR    sv_closing_close
                MOVE    R1, @SB_HANDLE[R12]
                CALL    TCP_STATE
                CMP     R1, SV_OPEN     ; the client has not closed
        ?!Z     JMPR    sv_closing_close
                SUB     R2, @SV_US, @SB_DEAD[R12]
                TST     R2
        ?!N     JMPR    sv_closing_close  ; nor in time
                MOVE    R1, SB_RBUF     ; its bytes dropped, so that its
                CALL    sv_ba           ; FIN finds room
                MOVE    R2, R1
                MOVE    R1, @SB_HANDLE[R12]
                MOVE    R3, 256
                CALL    TCP_RECV
                JMPR    sv_closing_wait
sv_closing_close
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_TCPDONE
                MOVE    R1, @SB_HANDLE[R12]
                CLR     R2
                CALL    TCP_CLOSE
                CALL    sv_clear
sv_closing_tcp
                CALL    sv_tcp
                CMP     R1, SV_CLOSING
        ?Z      RET
                JMPR    sv_free
sv_closing_wait
                MOVE    R1, SV_CLOSING
                RET

; sv_tcp: the TCP connection of the block at R12 after its close: R1 =
; MON_TCP_CLOSING while the monitor closes it, or 0 once its handle is
; free, which the block forgets then, as the monitor may give it to
; another connection. Uses R2-R6.
sv_tcp
                MOVE[M] R1, @SB_HANDLE[R12]
        ?N      CLR     R1
        ?N      RET
                CALL    TCP_STATE
                CMP     R1, SV_CLOSING
        ?Z      RET
                MOVE    @SB_HANDLE[R12], 0xFFFFFFFF
                CLR     R1
                RET

; sv_free: the block at R12 holds no session: its secrets and its host
; key cleared. R1 = 0. Uses R2.
sv_free
                CALL    sv_clear
                ADD     R1, R12, SB_KEY
                MOVE    R2, 16
                CALL    sv_zero
                CLR     @SB_MAGIC[R12]
                CLR     R1
                RET

; sv_bye: the packets of ssh_close's end of the channel: the exit-status
; 0, EOF, and the channel's close. Uses R1-R6 and R11.
sv_bye
                CALL    sv_begin
                MOVE    R2, M_REQ
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                MOVE    R2, TEXT_B+4*sv_exit
                MOVE    R3, 11
                CALL    sv_pstr
                CLR     R2              ; no reply wanted, and the status 0
                CALL    sv_pb
                CALL    sv_pw
                CALL    sv_end
                MOVE    R1, M_EOF
                CALL    sv_chmsg
                MOVE    R1, M_CLOSE
                JMP     sv_chmsg

; sv_chmsg: the message R1 of the channel built, with the client's number
; of the channel and nothing more. Uses R1-R6 and R11.
sv_chmsg
                PUSH    R1
                CALL    sv_begin
                POP     R2
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                JMP     sv_end

; t_ssh_send: entry 65. R1 a session block, R2 the byte address of a
; buffer, R3 a number of bytes. Goes on with the session by a step, then,
; once the shell is open, takes as many bytes as the client's window and
; its largest packet let go, up to SV_PKT, into a packet. R1 = the bytes
; taken, 0 when none fit, or while the handshake or a key exchange runs,
; MON_E_TCLOSED once the session ended by the client's close or by
; ssh_close, or the session's error.
t_ssh_send
                MOVE    R4, sv_do_send
                JMP     sv_entry
sv_do_send
                PUSH    R2
                PUSH    R3
                CALL    sv_poll
                POP     R8
                POP     R7
                TST     R1
        ?N      RET
                MOVE    R1, MON_E_TCLOSED
                TST     @SB_END[R12]
        ?!Z     RET
                CMP     @SB_PHASE[R12], PH_CLOSE
        ?Z      RET
                CLR     R1
                CMP     @SB_PHASE[R12], PH_OPEN
        ?!Z     RET
                AND[M]  R0, @SB_FLAGS[R12], F_SHELL
        ?Z      RET
                CMP     @SB_WEND[R12], SV_ROOM
        ?!C     RET
                MOVE    R1, R8          ; the bytes: as many as asked for,
                TST     R1
        ?N      CLR     R1
                MOVE    R2, SV_PKT      ; and as fit
                CALL    sv_min
                MOVE    R2, @SB_CWIN[R12]
                CALL    sv_min
                MOVE    R2, @SB_CMAX[R12]
                CALL    sv_min
                SUB     R2, SV_ROOM, @SB_WEND[R12]
                CALL    sv_min
                TST     R1
        ?Z      RET
                MOVE    R8, R1
                CALL    sv_begin
                MOVE    R2, M_DATA
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                MOVE    R2, R7
                MOVE    R3, R8
                CALL    sv_pstr
                CALL    sv_end
                SUB     @SB_CWIN[R12], @SB_CWIN[R12], R8
                CALL    sv_flush        ; an error of TCP is the next step's
                MOVE    R1, R8
                RET

; sv_min: R1 = the smaller of R1 and R2, unsigned. Uses nothing else.
sv_min
                CMP     R2, R1
        ?C      MOVE    R1, R2
                RET

; t_ssh_recv: entry 66. R1 a session block, R2 the byte address of a
; buffer, R3 a number of bytes. Goes on with the session by a step, then
; copies up to that many bytes of the channel's data, and lets the
; client send more. R1 = the bytes copied, 0 when none wait,
; MON_E_TEOF after the client's EOF or close once every byte is read,
; MON_E_TCLOSED after ssh_close, or the session's error.
t_ssh_recv
                MOVE    R4, sv_do_recv
                JMP     sv_entry
sv_do_recv
                MOVE    R1, MON_E_TCLOSED
                CMP     @SB_PHASE[R12], PH_CLOSE
        ?Z      RET
                PUSH    R2
                PUSH    R3
                CALL    sv_poll
                POP     R8
                POP     R7
                TST     @SB_DLEN[R12]
        ?Z      JMPR    sv_recv_none
                MOVE    R1, R8
                TST     R1
        ?N      CLR     R1
                MOVE    R2, @SB_DLEN[R12]
                CALL    sv_min
                MOVE    R8, R1
                TST     R8
        ?Z      JMPR    :++
                SUB     @SB_DLEN[R12], @SB_DLEN[R12], R8
                MOVE    R1, SB_DATA
                CALL    sv_ba
                MOVE    R3, R8
:
                ADD     R2, R1, @SB_DPOS[R12]
                MOVE    @R7++, @R2
                ADD     R2, @SB_DPOS[R12], 1
                AND     @SB_DPOS[R12], R2, SV_WIN-1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     @SB_READ[R12], @SB_READ[R12], R8
                TST     @SB_END[R12]
        ?!Z     JMPR    :+
                CMP     @SB_PHASE[R12], PH_OPEN
        ?!Z     JMPR    :+
                CALL    sv_adjust
                CALL    sv_flush
:
                MOVE    R1, R8
                RET
sv_recv_none
                MOVE    R1, MON_E_TEOF  ; the client's close,
                CMP     @SB_END[R12], SV_PEER_CLOSED
        ?Z      RET
                MOVE[M] R1, @SB_END[R12]  ; an error,
        ?!Z     RET
                MOVE    R1, MON_E_TEOF  ; the client's EOF,
                AND[M]  R0, @SB_FLAGS[R12], F_EOF
        ?!Z     RET
                CLR     R1              ; or none
                RET

; sv_adjust: the client's window grown by the bytes that ssh_recv took,
; once they are SV_PKT or more and the packet fits SB_WBUF. Uses R1-R6
; and R11.
sv_adjust
                CMP     @SB_READ[R12], SV_PKT
        ?C      RET
                CMP     @SB_WEND[R12], SV_ROOM
        ?!C     RET
                CALL    sv_begin
                MOVE    R2, M_WINDOW
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                MOVE    R2, @SB_READ[R12]
                CALL    sv_pw
                CALL    sv_end
                ADD     @SB_LWIN[R12], @SB_LWIN[R12], @SB_READ[R12]
                CLR     @SB_READ[R12]
                RET

; t_ssh_close: entry 67. R1 a session block, R2 0 to close, or 1 to
; abort. A close sends the exit-status 0, EOF, and the channel's close
; after the packets that wait, once the shell is open, waits up to 2 s
; for the client to close its side, then closes the TCP connection, and
; ssh_state gives MON_TCP_CLOSING until its handle is free; an abort sends a RST and frees the block at once, also one whose
; session failed or closes, which TCP may still use. Either clears the
; secrets. R1 = 0, or MON_E_THANDLE for a block that holds no
; session.
t_ssh_close
                MOVE    R4, sv_do_close
                JMP     sv_entry
sv_do_close
                TST     R2
        ?Z      JMPR    sv_close_soft
                TST     @SB_END[R12]    ; the connection closed already:
        ?!Z     JMPR    :+
                AND[M]  R0, @SB_FLAGS[R12], F_TCPDONE
        ?Z      JMPR    sv_close_abort
:
                CALL    sv_tcp          ; is its handle still its own?
                TST     R1
        ?Z      JMPR    sv_free
sv_close_abort
                MOVE    R1, @SB_HANDLE[R12]
                MOVE    R2, 1
                CALL    TCP_CLOSE
                JMPR    sv_free
sv_close_soft
                CLR     R1
                CMP     @SB_PHASE[R12], PH_CLOSE
        ?Z      RET
                TST     @SB_END[R12]    ; sv_fail closed the connection
        ?Z      JMPR    :+
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_TCPDONE
                JMPR    sv_close_set
:
                CMP     @SB_PHASE[R12], PH_OPEN
        ?!Z     JMPR    sv_close_set
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_LINGER
                ADD     @SB_DEAD[R12], @SV_US, SV_LINGER
                AND[M]  R0, @SB_FLAGS[R12], F_CHAN
        ?!Z     OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_BYE
sv_close_set
                MOVE    @SB_PHASE[R12], PH_CLOSE
                CLR     R1
                RET

; t_ssh_info: entry 68. R1 a session block, R2 the word address of 20
; words, plain or in the word window. Writes the user's name of the
; login, packed, up to 64 bytes and a 0, 17 words, the terminal's columns
; and rows, 0 until the client sends them, and the session's end, 0
; while it runs: its error, or MON_TCP_PEER_CLOSED. R1 = 0, or
; MON_E_THANDLE for a block that holds no session.
t_ssh_info
                MOVE    R4, sv_do_info
                JMP     sv_entry
sv_do_info
                MOVE    R1, R2
                CALL    t_waddr
                ADD     R2, R12, SB_USER
                MOVE    R3, 19
                CALL    sv_copy
                MOVE    @R1, @SB_END[R12]
                CLR     R1
                RET

; sv_clear: the secrets of the block at R12 cleared. Uses R1 and R2.
sv_clear
                ADD     R1, R12, SB_COOKIE
                MOVE    R2, SB_WBUF-SB_COOKIE
                JMP     sv_zero

; sv_fail: the session of the block at R12 ended with R1, which ssh_state
; gives from now on: its TCP connection closed, and its secrets cleared.
; Uses R1-R6, and keeps R1.
sv_fail
                MOVE    @SB_END[R12], R1
                PUSH    R1
                MOVE    R1, @SB_HANDLE[R12]
                CLR     R2
                CALL    TCP_CLOSE
                CALL    sv_clear
                POP     R1
                RET

; sv_step: a step of the session of the block at R12, whose TCP
; connection is open: the packets that wait sent first, as tcp_send takes
; them, and the limit of the time checked, unless SB_DEAD is 0, as it is
; while the shell is open and no key exchange runs, then the phase's
; routine, which returns R1 = 0 as the session goes on, or the value that
; ends it, and the packets that it built sent. A routine below may end
; the step at once with sv_bad, which takes the stack back to here. Uses
; R1-R11.
sv_step
                MOVE    @SB_SP[R12], SP
                CALL    sv_flush
                TST     R1
        ?N      RET                     ; an error of TCP
        ?!Z     JMPR    sv_step_wait    ; packets wait
                TST     @SB_DEAD[R12]
        ?Z      JMPR    :+
                SUB     R2, @SV_US, @SB_DEAD[R12]
                MOVE    R1, MON_E_SSHTIME
                TST     R2
        ?!N     RET
:
                ADD     R1, @SB_PHASE[R12], sv_phases
                CALL    @R1
                TST     R1
        ?!Z     RET
                CALL    sv_flush
                TST     R1
        ?N      RET
sv_step_wait
                CLR     R1
                RET

; The routines of the phases, PH_START to PH_OPEN
sv_phases
                .DAT    sv_start, sv_version, sv_kexinit, sv_ecdh, sv_x1, sv_x2, sv_sign
                .DAT    sv_newkeys, sv_service, sv_auth, sv_open

; sv_start: the connection is open: the limit of the handshake's time
; set, and the server's version line and KEXINIT sent.
sv_start
                ADD     @SB_DEAD[R12], @SV_US, SV_WAIT
                MOVE    @SB_BACK[R12], PH_SERVICE
                MOVE    R1, SB_WBUF     ; the version line
                CALL    sv_ba
                MOVE    R11, R1
                MOVE    R2, TEXT_B+4*sv_vs
                MOVE    R3, SV_VSLEN
                CALL    sv_pcopy
                MOVE    @R11++, 13
                MOVE    @R11++, 10
                MOVE    @SB_WEND[R12], SV_VSLEN+2
                CALL    sv_kexsend      ; and KEXINIT
                MOVE    @SB_PHASE[R12], PH_VERSION
                CLR     R1
                RET

; sv_kexsend: the server's KEXINIT built, with a new cookie of
; random_fill. Uses R1-R6 and R11.
sv_kexsend
                ADD     R1, R12, SB_COOKIE
                MOVE    R2, 4
                CALL    t_random
                CALL    sv_begin
                MOVE    R2, M_KEXINIT
                CALL    sv_pb
                MOVE    R1, SB_COOKIE
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 16
                CALL    sv_pcopy
                MOVE    R2, TEXT_B+4*sv_kexl
                MOVE    R3, SV_KEXLEN
                CALL    sv_pcopy
                JMP     sv_end

; sv_version: the client's version line, a byte at a time up to its LF,
; at most 255 bytes, which must start with SSH-2.0-. Its text, without CR
; and LF, and the server's start the exchange hash, SB_HV.
sv_version
                MOVE    R4, @SB_RGOT[R12]
                CMP     R4, 255
        ?!C     JMP     sv_proto        ; a line too long
                MOVE    R1, SB_RBUF
                CALL    sv_ba
                ADD     R2, R1, R4
                MOVE    R7, R2          ; where its next byte goes
                MOVE    R1, @SB_HANDLE[R12]
                MOVE    R3, 1
                CALL    TCP_RECV
                TST     R1
        ?N      JMP     sv_rerr
        ?Z      RET
                ADD     @SB_RGOT[R12], @SB_RGOT[R12], 1
                CMP     @R7, 10
        ?!Z     JMPR    sv_version
                MOVE    R1, SB_RBUF     ; the line
                CALL    sv_ba
                MOVE    R8, R1
                SUB     R9, @SB_RGOT[R12], 1
                CLR     @SB_RGOT[R12]
                ADD     R1, R8, R9      ; and a CR before its LF
                SUB     R1, R1, 1
                CMP     @R1, 13
        ?Z      SUB     R9, R9, 1
                CMP     R9, 8
        ?C      JMP     sv_proto
                MOVE    R1, R8          ; SSH-2.0-, as the server's own
                MOVE    R2, TEXT_B+4*sv_vs
                MOVE    R3, 8
:
                CMP     @R1++, @R2++
        ?!Z     JMP     sv_proto
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, SB_HV
                CALL    sha_init
                ADD     R1, R12, SB_HV
                MOVE    R2, R8
                MOVE    R3, R9
                CALL    sv_hstr
                ADD     R1, R12, SB_HV
                MOVE    R2, TEXT_B+4*sv_vs
                MOVE    R3, SV_VSLEN
                CALL    sv_hstr
                MOVE    @SB_PHASE[R12], PH_KEXINIT
                CLR     R1
                RET

; sv_kexinit: the client's KEXINIT, the hash's I_C, and I_S, the
; server's. Its lists must hold curve25519-sha256 or its name of libssh,
; strict KEX, ssh-ed25519, chacha20-poly1305@openssh.com both ways, and
; no compression, or sv_alg. When the client sends its guess of the
; exchange's first packet, and the guess is not the server's choice, that
; packet is dropped. A client's KEXINIT after the first need not name
; strict KEX again. sv_kexin is the work on the payload at R10, up to R9.
sv_kexinit
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CMP     R1, M_KEXINIT
        ?!Z     JMP     sv_proto
sv_kexin
                ADD     R1, R12, SB_HASH  ; a copy of SB_HV, then I_C,
                ADD     R2, R12, SB_HV
                MOVE    R3, SHA_WORDS
                CALL    sv_copy
                ADD     R1, R12, SB_HASH
                MOVE    R2, R10
                MOVE    R3, @SB_PLEN[R12]
                CALL    sv_hstr
                MOVE    R2, 17+SV_KEXLEN  ; and I_S: its length, 20,
                CALL    bswap
                MOVE    @SB_TMP[R12], R2
                MOVE    @SB_TMP+1[R12], M_KEXINIT
                MOVE    R1, SB_TMP
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 5
                CALL    sha_add
                MOVE    R1, SB_COOKIE   ; the cookie,
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 16
                CALL    sha_add
                ADD     R1, R12, SB_HASH  ; and the lists
                MOVE    R2, TEXT_B+4*sv_kexl
                MOVE    R3, SV_KEXLEN
                CALL    sha_add
                MOVE    R3, 17          ; past the number and the cookie
                CALL    sv_skip
                CALL    sv_str          ; the exchanges
                MOVE    R7, R1
                MOVE    R8, R2
                MOVE    R3, TEXT_B+4*sv_c255
                MOVE    R4, 17
                CALL    sv_has
                MOVE    R11, R1
                MOVE    R1, R7
                MOVE    R2, R8
                MOVE    R3, TEXT_B+4*sv_c255l
                MOVE    R4, 28
                CALL    sv_has
                OR[M]   R2, R11, R1
        ?Z      JMP     sv_alg
                CMP     R11, 1          ; R11 = 1 when the client's guess, its
        ?Z      JMPR    :+              ; first, is the server's choice
                CMP     R1, 1
        ?Z      JMPR    :+
                CLR     R11
                JMPR    :++
:
                MOVE    R11, 1
:
                MOVE    R1, R7          ; strict KEX
                MOVE    R2, R8
                MOVE    R3, TEXT_B+4*sv_strict
                MOVE    R4, 28
                CALL    sv_has
                TST     R1
        ?!Z     JMPR    :+
                AND[M]  R0, @SB_FLAGS[R12], F_KEXED
        ?Z      JMP     sv_alg
:
                CALL    sv_str          ; the host keys
                MOVE    R3, TEXT_B+4*sk_type
                MOVE    R4, 11
                CALL    sv_has
                TST     R1
        ?Z      JMP     sv_alg
                CMP     R1, 1
        ?!Z     CLR     R11
                MOVE    R7, 2           ; the ciphers
:
                CALL    sv_str
                MOVE    R3, TEXT_B+4*sv_cha
                MOVE    R4, 29
                CALL    sv_has
                TST     R1
        ?Z      JMP     sv_alg
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :-
                CALL    sv_str          ; the MACs, which the cipher has
                CALL    sv_str
                MOVE    R7, 2           ; the compressions
:
                CALL    sv_str
                MOVE    R3, TEXT_B+4*sk_none
                MOVE    R4, 4
                CALL    sv_has
                TST     R1
        ?Z      JMP     sv_alg
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :-
                CALL    sv_str          ; the languages
                CALL    sv_str
                MOVE    R3, 5           ; first_kex_packet_follows, and 4
                SUB     R1, R9, R10     ; bytes more
                CMP     R1, R3
        ?C      JMP     sv_proto
                TST     @R10
        ?Z      JMPR    :+
                TST     R11
        ?Z      OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_SKIP
:
                MOVE    @SB_PHASE[R12], PH_ECDH
                CLR     R1
                RET

; sv_ecdh: the client's ECDH_INIT, its point of 32 bytes, Q_C, after the
; guessed packet that sv_kexinit drops; then x of random_fill, and X25519
; of x and 9 started.
sv_ecdh
                CALL    sv_get
                TST     R1
        ?Z      RET
                AND[M]  R0, @SB_FLAGS[R12], F_SKIP
        ?Z      JMPR    :+
                AND     @SB_FLAGS[R12], @SB_FLAGS[R12], 0xFFFFFFFF-F_SKIP
                CLR     R1
                RET
:
                CALL    sv_payload
                AND[M]  R0, @SB_FLAGS[R12], F_REKEY
        ?!Z     CALL    sv_minor
                CMP     R1, M_ECDH_INIT
        ?!Z     JMP     sv_proto
                ADD     R10, R10, 1
                CALL    sv_str
                CMP     R1, 32
        ?!Z     JMP     sv_proto
                MOVE    R1, SB_QC
                CALL    sv_ba
                MOVE    R3, 32
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, SB_XS
                MOVE    R2, 8
                CALL    t_random
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                ADD     R2, R7, SB_XS
                MOVE    R3, sv_nine
                CALL    x_start
                MOVE    R12, R7
                MOVE    @SB_PHASE[R12], PH_X1
                CLR     R1
                RET

; sv_x1: a slice of X25519 of x and 9, and at its end Q_S, and X25519 of
; x and Q_C started.
sv_x1
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_XBITS
                CALL    x_slice
                TST     R1
        ?!Z     JMPR    sv_wait
                ADD     R1, R7, SB_QS
                CALL    x_end
                ADD     R2, R7, SB_XS
                ADD     R3, R7, SB_QC
                CALL    x_start
                MOVE    R12, R7
                MOVE    @SB_PHASE[R12], PH_X2
                CLR     R1
                RET
sv_wait
                MOVE    R12, R7
                CLR     R1
                RET

; sv_x2: a slice of X25519 of x and Q_C, and at its end K, which must not
; be 0, the exchange hash H, the session's identifier, the new keys, and
; the signature of H started.
sv_x2
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_XBITS
                CALL    x_slice
                TST     R1
        ?!Z     JMPR    sv_wait
                ADD     R1, R7, SB_KRAW
                CALL    x_end
                MOVE    R12, R7
                ADD     R1, R12, SB_XS  ; x is done with
                MOVE    R2, 8
                CALL    sv_zero
                ADD     R1, R12, SB_KRAW
                MOVE    R2, 8
                CLR     R3
:
                OR      R3, R3, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                TST     R3
        ?Z      JMP     sv_proto        ; a point of a small order
                CALL    sv_mpint
                CALL    sv_hash
                MOVE    R1, 0x43        ; C, the client's key
                ADD     R2, R12, SB_NKEY
                CALL    sv_kdf
                MOVE    R1, 0x44        ; D, the server's
                ADD     R2, R12, SB_NKEY+16
                CALL    sv_kdf
                ADD     R1, R12, SB_KRAW  ; K is done with
                MOVE    R2, 18
                CALL    sv_zero
                MOVE    R7, R12         ; the signature of H
                ADD     R12, R7, SB_FRAME
                ADD     @ES_PUB[R12], R7, SB_KEY+8
                ADD     R1, R7, SB_H
                SHL     R1, R1, 2
                ADD     @ES_MSG[R12], R1, TEXT_B
                MOVE    @ES_LEN[R12], 32
                ADD     @ES_SIG[R12], R7, SB_SIG
                ADD     R2, R7, SB_KEY
                CALL    ed_sign_start
                MOVE    R12, R7
                MOVE    @SB_PHASE[R12], PH_SIGN
                CLR     R1
                RET

; sv_sign: a slice of the signature's r B, and at its end the signature,
; the reply, ECDH_REPLY, with the host key, Q_S, and the signature, and
; NEWKEYS, after which the server's packets are encrypted, from the
; number 0.
sv_sign
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_EBITS
                CALL    ed_smul_slice
                TST     R1
        ?!Z     JMPR    sv_wait
                CALL    ed_sign_end
                MOVE    R12, R7
                ADD     R1, R12, SB_FRAME
                MOVE    R2, ES_WORDS
                CALL    sv_zero
                CALL    sv_begin
                MOVE    R2, M_ECDH_REPLY
                CALL    sv_pb
                CALL    sv_pkey         ; the host key, as a string
                MOVE    R1, SB_QS
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 32
                CALL    sv_pstr
                MOVE    R2, 83          ; the signature: its type and its
                CALL    sv_pw           ; 64 bytes
                MOVE    R2, TEXT_B+4*sk_blob
                MOVE    R3, 15
                CALL    sv_pcopy
                MOVE    R1, SB_SIG
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 64
                CALL    sv_pstr
                CALL    sv_end
                CALL    sv_begin
                MOVE    R2, M_NEWKEYS
                CALL    sv_pb
                CALL    sv_end
                ADD     R1, R12, SB_WKEY
                ADD     R2, R12, SB_NKEY+16
                CALL    sv_take
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_ENCOUT
                CLR     @SB_WSEQ[R12]
                MOVE    @SB_PHASE[R12], PH_NEWKEYS
                CLR     R1
                RET

; sv_newkeys: the client's NEWKEYS, after which its packets are
; encrypted, from the number 0, and the session goes on where it was
; before the key exchange: its SERVICE_REQUEST after the first.
sv_newkeys
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                AND[M]  R0, @SB_FLAGS[R12], F_REKEY
        ?!Z     CALL    sv_minor
                CMP     R1, M_NEWKEYS
        ?!Z     JMP     sv_proto
                ADD     R1, R12, SB_RKEY
                ADD     R2, R12, SB_NKEY
                CALL    sv_take
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_ENCIN
                CLR     @SB_RSEQ[R12]
                MOVE    @SB_PHASE[R12], @SB_BACK[R12]
                AND     @SB_FLAGS[R12], @SB_FLAGS[R12], 0xFFFFFFFF-F_REKEY
                AND[M]  R0, @SB_FLAGS[R12], F_SHELL  ; no limit once it is open
        ?!Z     CLR     @SB_DEAD[R12]
                CLR     R1
                RET

; sv_service: the client's SERVICE_REQUEST of ssh-userauth, and the
; server's SERVICE_ACCEPT.
sv_service
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CALL    sv_minor
                CMP     R1, M_SERVICE_REQ
        ?!Z     JMP     sv_proto
                ADD     R10, R10, 1
                CALL    sv_str
                CMP     R1, 12
        ?!Z     JMP     sv_proto
                MOVE    R1, TEXT_B+4*sv_ua
:
                CMP     @R1++, @R2++
        ?!Z     JMP     sv_proto
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                CALL    sv_begin
                MOVE    R2, M_SERVICE_ACC
                CALL    sv_pb
                MOVE    R2, TEXT_B+4*sv_ua
                MOVE    R3, 12
                CALL    sv_pstr
                CALL    sv_end
                MOVE    @SB_PHASE[R12], PH_AUTH
                CLR     R1
                RET

; sv_auth: the client's USERAUTH_REQUEST: the method none is taken, and
; its user's name kept, up to 64 bytes; any other gets a USERAUTH_FAILURE
; that names none.
sv_auth
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CALL    sv_minor
                CMP     R1, M_UA_REQ
        ?!Z     JMP     sv_proto
                ADD     R10, R10, 1
                CALL    sv_str          ; the name,
                MOVE    R7, R1
                MOVE    R8, R2
                CALL    sv_str          ; the service,
                CALL    sv_str          ; and the method
                MOVE    R3, TEXT_B+4*sk_none
                MOVE    R4, 4
                CALL    sv_eq
        ?!Z     JMPR    sv_auth_fail
                ADD     R1, R12, SB_USER
                MOVE    R2, 17
                CALL    sv_zero
                MOVE    R1, SB_USER
                CALL    sv_ba
                MOVE    R11, R1
                MOVE    R2, R8
                MOVE    R3, R7
                CMP     R3, 65
        ?!C     MOVE    R3, 64
                CALL    sv_pcopy
                CALL    sv_begin
                MOVE    R2, M_UA_OK
                CALL    sv_pb
                CALL    sv_end
                MOVE    @SB_PHASE[R12], PH_OPEN
                CLR     R1
                RET
sv_auth_fail
                CALL    sv_begin
                MOVE    R2, M_UA_FAIL
                CALL    sv_pb
                MOVE    R2, TEXT_B+4*sk_none
                MOVE    R3, 4
                CALL    sv_pstr
                CLR     R2              ; no partial success
                CALL    sv_pb
                CALL    sv_end
                CLR     R1
                RET

; sv_open: the messages of the connection, one a step: the session's
; channel, its requests, its window, data, EOF, and close. A second channel, one of
; another type, and global requests are refused, and messages that are
; not known answered with UNIMPLEMENTED.
sv_open
                CALL    sv_adjust
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CALL    sv_minor
                ADD     R10, R10, 1
                CMP     R1, M_GLOBAL
        ?Z      JMP     sv_global
                CMP     R1, M_OPEN
        ?Z      JMP     sv_chopen
                CMP     R1, M_UA_REQ    ; a login again is passed over
        ?Z      JMPR    sv_open_none
                CMP     R1, M_WINDOW
        ?C      JMP     sv_unimpl
                CMP     R1, M_REQ_FAIL+1
        ?!C     JMP     sv_unimpl
                MOVE    R7, R1          ; the channel's messages, of the
                CALL    sv_u32          ; channel 0
                TST     R1
        ?!Z     JMP     sv_proto
                AND[M]  R0, @SB_FLAGS[R12], F_CHAN
        ?Z      JMP     sv_proto
                CMP     R7, M_WINDOW
        ?Z      JMPR    sv_window
                CMP     R7, M_DATA
        ?Z      JMPR    sv_data
                CMP     R7, M_XDATA
        ?Z      JMPR    sv_xdata
                CMP     R7, M_EOF
        ?Z      JMPR    sv_eof
                CMP     R7, M_CLOSE
        ?Z      JMPR    sv_chclose
                CMP     R7, M_REQ
        ?Z      JMP     sv_request
sv_open_none                            ; and the replies to requests, of
                CLR     R1              ; which the server sends none
                RET

; sv_window: the client's window grown, up to 2^32-1.
sv_window
                CALL    sv_u32
                ADD     R2, R1, @SB_CWIN[R12]
                CMP     R2, R1
        ?C      MOVE    R2, 0xFFFFFFFF
                MOVE    @SB_CWIN[R12], R2
                CLR     R1
                RET

; sv_data: the client's data, which waits in SB_DATA for ssh_recv, and
; sv_xdata: that of an extended type, which is dropped, each within the
; client's window.
sv_xdata
                CALL    sv_u32
                CALL    sv_wtake
                ADD     @SB_READ[R12], @SB_READ[R12], R1
                CLR     R1
                RET
sv_data
                CALL    sv_wtake
                MOVE[M] R7, R1
        ?Z      RET
                MOVE    R1, SB_DATA
                CALL    sv_ba
                ADD     R3, @SB_DPOS[R12], @SB_DLEN[R12]
                ADD     @SB_DLEN[R12], @SB_DLEN[R12], R7
:
                AND     R3, R3, SV_WIN-1
                ADD     R4, R1, R3
                MOVE    @R4, @R2++
                ADD     R3, R3, 1
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :-
                CLR     R1
                RET

; sv_wtake: the string at R10 taken from the client's window: R1 = its
; bytes, and R2 = the byte address of the first, or sv_proto when it does
; not fit. Uses R1-R3.
sv_wtake
                CALL    sv_str
                CMP     @SB_LWIN[R12], R1
        ?C      JMP     sv_proto
                SUB     @SB_LWIN[R12], @SB_LWIN[R12], R1
                RET

; sv_eof: the client sends no more data.
sv_eof
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_EOF
                CLR     R1
                RET

; sv_chclose: the client closed the channel: the server's close, as many
; of its bytes as go out, and the session's end.
sv_chclose
                MOVE    R1, M_CLOSE
                CALL    sv_chmsg
                CALL    sv_flush
                MOVE    R1, SV_PEER_CLOSED
                RET

; sv_global: a global request, refused when the client wants a reply.
sv_global
                CALL    sv_str
                CALL    sv_bool
                TST     R1
        ?Z      JMPR    :+
                CALL    sv_begin
                MOVE    R2, M_GLOBAL_FAIL
                CALL    sv_pb
                CALL    sv_end
:
                CLR     R1
                RET

; sv_chopen: a channel of the client: the first of the type session is
; taken, and its number, window, and largest packet kept, and any other
; refused.
sv_chopen
                CALL    sv_str
                MOVE    R7, R1
                MOVE    R8, R2
                CALL    sv_u32          ; the client's number,
                MOVE    R11, R1
                CALL    sv_u32          ; window,
                PUSH    R1
                CALL    sv_u32          ; and largest packet
                PUSH    R1
                MOVE    R1, R7
                MOVE    R2, R8
                MOVE    R3, TEXT_B+4*sv_session
                MOVE    R4, 7
                CALL    sv_eq
                MOVE    R2, 3           ; the reason: the type is not known
        ?!Z     JMPR    sv_chopen_fail
                MOVE    R2, 1           ; or a second channel
                AND[M]  R0, @SB_FLAGS[R12], F_CHAN
        ?!Z     JMPR    sv_chopen_fail
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_CHAN
                MOVE    @SB_CHAN[R12], R11
                POP     @SB_CMAX[R12]
                POP     @SB_CWIN[R12]
                MOVE    @SB_LWIN[R12], SV_WIN
                CLR     @SB_READ[R12]
                CALL    sv_begin
                MOVE    R2, M_OPEN_OK
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                CLR     R2              ; the server's number of it, 0,
                CALL    sv_pw
                MOVE    R2, SV_WIN      ; the client's window,
                CALL    sv_pw
                MOVE    R2, SV_PKT      ; and its largest packet
                CALL    sv_pw
                CALL    sv_end
                CLR     R1
                RET
sv_chopen_fail
                ADD     SP, SP, 2
                PUSH    R2
                MOVE    R9, R11         ; sv_begin's R11 is another
                CALL    sv_begin
                MOVE    R2, M_OPEN_FAIL
                CALL    sv_pb
                MOVE    R2, R9
                CALL    sv_pw
                POP     R2
                CALL    sv_pw
                CLR     R2              ; no text, and no language
                CALL    sv_pw
                CALL    sv_pw
                CALL    sv_end
                CLR     R1
                RET

; sv_request: a request of the channel: pty-req and window-change, whose
; terminal's size is kept, env, which is taken and not kept, and shell,
; which opens the session; any other is refused, and so is a second
; shell. A reply goes out when the client wants one.
sv_request
                CALL    sv_str          ; the type,
                MOVE    R7, R1
                MOVE    R8, R2
                CALL    sv_bool         ; and whether it wants a reply
                PUSH    R1
                MOVE    R3, TEXT_B+4*sv_shell
                MOVE    R4, 5
                CALL    sv_req_eq
        ?!Z     JMPR    :+
                AND[M]  R0, @SB_FLAGS[R12], F_SHELL
        ?!Z     JMPR    sv_req_fail
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_SHELL
                CLR     @SB_DEAD[R12]   ; no limit from here
                JMPR    sv_req_ok
:
                MOVE    R3, TEXT_B+4*sv_pty
                MOVE    R4, 7
                CALL    sv_req_eq
        ?!Z     JMPR    :+
                CALL    sv_str          ; the terminal's name
                JMPR    sv_req_size
:
                MOVE    R3, TEXT_B+4*sv_winch
                MOVE    R4, 13
                CALL    sv_req_eq
        ?!Z     JMPR    :+
sv_req_size
                CALL    sv_u32
                MOVE    @SB_COLS[R12], R1
                CALL    sv_u32
                MOVE    @SB_ROWS[R12], R1
                JMPR    sv_req_ok
:
                MOVE    R3, TEXT_B+4*sv_env
                MOVE    R4, 3
                CALL    sv_req_eq
        ?Z      JMPR    sv_req_ok
sv_req_fail
                MOVE    R2, M_REQ_FAIL
                JMPR    sv_req_reply
sv_req_ok
                MOVE    R2, M_REQ_OK
sv_req_reply
                POP     R1
                TST     R1
                MOVE    R1, R2
        ?!Z     CALL    sv_chmsg
                CLR     R1
                RET

; sv_req_eq: Z set when the request's type, R7 bytes at R8, is the R4
; bytes at the byte address R3. Uses R1-R3.
sv_req_eq
                MOVE    R1, R7
                MOVE    R2, R8

; sv_eq: Z set when the R1 bytes at the byte address R2 are the R4 bytes
; at R3. Uses R1-R3.
sv_eq
                CMP     R1, R4
        ?!Z     RET
                TST     R1
        ?Z      RET
:
                CMP     @R2++, @R3++
        ?!Z     RET
                SUB[M]  R1, R1, 1
        ?!Z     JMPR    :-
                RET

; sv_unimpl: a message that the server does not know answered with
; UNIMPLEMENTED and its number.
sv_unimpl
                CALL    sv_begin
                MOVE    R2, M_UNIMPL
                CALL    sv_pb
                SUB     R2, @SB_RSEQ[R12], 1
                CALL    sv_pw
                CALL    sv_end
                CLR     R1
                RET

; sv_bool: R1 = the byte at R10, and R10 past it, or sv_proto when none is
; left before R9. Uses R1-R3.
sv_bool
                MOVE    R3, 1
                CALL    sv_skip
                MOVE    R1, @-1[R10]
                RET

; sv_minor: the messages that any phase after the first NEWKEYS takes, of
; the number R1: DISCONNECT ends the session as the client's close does,
; IGNORE, UNIMPLEMENTED, and DEBUG are dropped, and KEXINIT starts a key
; exchange again, each with sv_bad. Others return, with R1 kept. Uses R1.
sv_minor
                CMP     R1, M_KEXINIT
        ?Z      JMPR    sv_rekey
                CMP     R1, M_DISCONNECT
        ?Z      JMPR    :+
                CMP     R1, M_IGNORE
        ?C      RET
                CMP     R1, M_DEBUG+1
        ?!C     RET
                CLR     R1
                JMP     sv_bad
:
                MOVE    R1, SV_PEER_CLOSED
                JMP     sv_bad

; sv_rekey: the client's KEXINIT of a key exchange again, at R10 up to R9:
; the server's sent, with a limit of its own for the time while the shell
; is open, and the exchange begun, after which the session goes on in its
; phase. One while an exchange runs fails.
sv_rekey
                AND[M]  R0, @SB_FLAGS[R12], F_REKEY
        ?!Z     JMP     sv_proto
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_REKEY
                MOVE    @SB_BACK[R12], @SB_PHASE[R12]
                TST     @SB_DEAD[R12]
        ?Z      ADD     @SB_DEAD[R12], @SV_US, SV_WAIT
                CALL    sv_kexsend
                CALL    sv_payload      ; R9 and R10 again
                CALL    sv_kexin
                JMP     sv_bad

; sv_mpint: K, X25519's 32 bytes at SB_KRAW, a number big-endian, as RFC
; 8731 says, written to SB_K as an mpint: its length, 4 bytes, then its
; bytes from the first that is not 0, after a 0 byte when that one's top
; bit is 1. SB_KLEN = its bytes, the length's too. K is not 0. Uses
; R1-R4 and R11.
sv_mpint
                MOVE    R1, SB_KRAW
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 32
:
                TST     @R2
        ?!Z     JMPR    :+
                ADD     R2, R2, 1
                SUB     R3, R3, 1
                JMPR    :-
:
                MOVE    R4, R3          ; the mpint's bytes
                CMP     @R2, 0x80
        ?!C     ADD     R4, R4, 1
                MOVE    R1, SB_K
                CALL    sv_ba
                MOVE    R11, R1
                PUSH    R2
                MOVE    R2, R4
                CALL    sv_pw
                POP     R2
                CMP     R4, R3
        ?!Z     MOVE    @R11++, R0
                CALL    sv_pcopy
                ADD     @SB_KLEN[R12], R4, 4
                RET

; sv_hash: the exchange hash H at SB_H, the end of SB_HASH's: the host
; key's blob, Q_C, and Q_S, as strings, and K's mpint; and H the
; session's identifier too, at the first exchange. Uses R1-R6.
sv_hash
                MOVE    R2, 51          ; the host key's blob, as a string
                CALL    bswap
                MOVE    @SB_TMP[R12], R2
                MOVE    R1, SB_TMP
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 4
                CALL    sha_add
                ADD     R1, R12, SB_HASH
                MOVE    R2, TEXT_B+4*sk_blob
                MOVE    R3, 19
                CALL    sha_add
                MOVE    R1, SB_KEY+8
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                CALL    sha_add
                MOVE    R1, SB_QC       ; Q_C and Q_S
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                CALL    sv_hstr
                MOVE    R1, SB_QS
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                CALL    sv_hstr
                MOVE    R1, SB_K        ; K
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, @SB_KLEN[R12]
                CALL    sha_add
                ADD     R1, R12, SB_HASH
                ADD     R2, R12, SB_H
                CALL    sha_end
                AND[M]  R0, @SB_FLAGS[R12], F_KEXED
        ?!Z     RET
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_KEXED
                ADD     R1, R12, SB_SID
                ADD     R2, R12, SB_H
                MOVE    R3, 8
                JMP     sv_copy

; sv_kdf: the key of the letter R1 of RFC 4253 §7.2, 64 bytes, written to
; the 16 words at the plain address R2: HASH(K || H || the letter || the
; session's identifier), and HASH(K || H || that) after it. Uses R1-R6.
sv_kdf
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, R2
                CALL    sv_kdfkh
                MOVE    @SB_TMP[R12], R7
                MOVE    R1, SB_TMP
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 1
                CALL    sha_add
                MOVE    R1, SB_SID
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                CALL    sha_add
                ADD     R1, R12, SB_HASH
                MOVE    R2, R8
                CALL    sha_end
                CALL    sv_kdfkh
                SHL     R2, R8, 2
                ADD     R2, R2, TEXT_B
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                CALL    sha_add
                ADD     R1, R12, SB_HASH
                ADD     R2, R8, 8
                CALL    sha_end
                POP     R8
                POP     R7
                RET

; sv_kdfkh: SB_HASH started with K's mpint and H. Uses R1-R6.
sv_kdfkh
                ADD     R1, R12, SB_HASH
                CALL    sha_init
                MOVE    R1, SB_K
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, @SB_KLEN[R12]
                CALL    sha_add
                MOVE    R1, SB_H
                CALL    sv_ba
                MOVE    R2, R1
                ADD     R1, R12, SB_HASH
                MOVE    R3, 32
                JMP     sha_add

; sv_hstr: the R3 bytes at the byte address R2 added to the SHA-256
; context at the plain address R1 as a string: their number, 4 bytes
; big-endian, then they. Uses R1-R6.
sv_hstr
                PUSH    R1
                PUSH    R2
                PUSH    R3
                MOVE    R2, R3
                CALL    bswap
                MOVE    @SB_TMP[R12], R2
                MOVE    R1, SB_TMP
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R1, @2[SP]
                MOVE    R3, 4
                CALL    sha_add
                POP     R3
                POP     R2
                POP     R1
                JMP     sha_add

; sv_get: more of the packet that comes in, as much as tcp_recv gives:
; its length, which must be a multiple of the block, 8, and fit SB_RBUF,
; then the rest, and its tag, which is checked, and its text decrypted.
; R1 = 1 once the packet is whole, with SB_PLEN the bytes of its
; payload, after its padding's length, or 0 while it is not. A packet
; that does not fit ends the step with sv_bad: MON_E_SSHPROTO, or
; MON_E_SSHTAG for a tag that does not fit, and so does the end of the
; connection. Uses R1-R6.
sv_get
                MOVE    R4, @SB_RGOT[R12]
                CMP     R4, 4
        ?!C     JMPR    sv_get_body
                MOVE    R1, SB_RBUF     ; the length
                CALL    sv_ba
                ADD     R2, R1, R4
                SUB     R3, 4, R4
                MOVE    R1, @SB_HANDLE[R12]
                CALL    TCP_RECV
                TST     R1
        ?N      JMP     sv_rerr
        ?Z      RET
                ADD     @SB_RGOT[R12], @SB_RGOT[R12], R1
                CMP     @SB_RGOT[R12], 4
        ?!Z     JMPR    sv_get
                AND[M]  R0, @SB_FLAGS[R12], F_ENCIN
        ?Z      JMPR    :+
                ADD     R1, R12, SB_RKEY
                ADD     R2, R12, SB_RBUF
                MOVE    R4, @SB_RSEQ[R12]
                CALL    sc_len
                MOVE    R2, R1
                JMPR    :++
:
                MOVE    R2, @SB_RBUF[R12]
                CALL    bswap
:
                CMP     R2, 8
        ?C      JMP     sv_proto
                CMP     R2, SV_RMAX+1
        ?!C     JMP     sv_proto
                MOVE    R5, R2          ; a multiple of 8, the length's
                AND[M]  R0, @SB_FLAGS[R12], F_ENCIN
        ?Z      ADD     R5, R5, 4       ; bytes too when it is not encrypted
                AND[M]  R0, R5, 7
        ?!Z     JMP     sv_proto
                ADD     R3, R2, 4
                AND[M]  R0, @SB_FLAGS[R12], F_ENCIN
        ?!Z     ADD     R3, R3, 16
                MOVE    @SB_RLEN[R12], R3
                MOVE    R4, 4
sv_get_body
                SUB[M]  R3, @SB_RLEN[R12], R4
        ?Z      JMPR    sv_get_whole
                MOVE    R1, SB_RBUF
                CALL    sv_ba
                ADD     R2, R1, R4
                MOVE    R1, @SB_HANDLE[R12]
                CALL    TCP_RECV
                TST     R1
        ?N      JMP     sv_rerr
        ?Z      RET
                ADD     @SB_RGOT[R12], @SB_RGOT[R12], R1
                MOVE    R4, @SB_RGOT[R12]
                JMPR    sv_get_body
sv_get_whole
                CLR     @SB_RGOT[R12]
                MOVE    R3, @SB_RLEN[R12]
                AND[M]  R0, @SB_FLAGS[R12], F_ENCIN
        ?Z      JMPR    :+
                SUB     R3, R3, 16
                PUSH    R3
                ADD     R1, R12, SB_RKEY
                ADD     R2, R12, SB_RBUF
                MOVE    R4, @SB_RSEQ[R12]
                CALL    sc_open
                POP     R3
                TST     R1
        ?!Z     JMP     sv_bad
:
                MOVE    R1, SB_RBUF     ; the padding's length, at least 4,
                CALL    sv_ba           ; and a payload of a byte or more
                MOVE    R2, @4[R1]
                CMP     R2, 4
        ?C      JMP     sv_proto
                SUB     R3, R3, 5
                SUB[M]  R3, R3, R2
        ?N      JMP     sv_proto
        ?Z      JMP     sv_proto
                MOVE    @SB_PLEN[R12], R3
                ADD     @SB_RSEQ[R12], @SB_RSEQ[R12], 1
                MOVE    R1, 1
                RET

; sv_rerr: tcp_recv's error R1 ends the step with sv_bad, and its end,
; MON_E_TEOF, as MON_TCP_PEER_CLOSED.
sv_rerr
                CMP     R1, MON_E_TEOF
        ?Z      MOVE    R1, SV_PEER_CLOSED
                JMP     sv_bad

; sv_payload: R10 = the byte address of the payload of the packet
; received, R9 = its end, and R1 = its first byte, the message's number.
; Uses R1.
sv_payload
                MOVE    R1, SB_RBUF
                CALL    sv_ba
                ADD     R10, R1, 5
                ADD     R9, R10, @SB_PLEN[R12]
                MOVE    R1, @R10
                RET

; sv_u32: R1 = the 4 bytes at R10, big-endian, and R10 past them, or
; sv_proto when fewer are left before R9. Uses R1-R3.
sv_u32
                MOVE    R3, 4
                CALL    sv_skip
                SUB     R2, R10, 4
                CLR     R1
:
                SHL     R1, R1, 8
                OR      R1, R1, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; sv_str: a string at R10: R1 = its bytes, R2 = the byte address of the
; first, and R10 past it, or sv_proto when it runs past R9. Uses R1-R3.
sv_str
                CALL    sv_u32
                MOVE    R3, R1
                CALL    sv_skip
                SUB     R2, R10, R1
                RET

; sv_skip: R10 past R3 bytes, or sv_proto when fewer are left before R9.
; Uses R2, and keeps R1 and R3.
sv_skip
                SUB     R2, R9, R10
                CMP     R2, R3
        ?C      JMP     sv_proto
                ADD     R10, R10, R3
                RET

; sv_has: R1 = the place, from 1, of the name of R4 bytes at the byte
; address R3 in the name-list of R1 bytes at the byte address R2, its
; names between commas, or 0 when it is not there. Uses R1-R6.
sv_has
                PUSH    R7
                PUSH    R8
                ADD     R5, R2, R1      ; the list's end
                MOVE    R6, 1           ; the place
sv_has_name
                MOVE    R7, R2          ; a name's start, and its end
:
                CMP     R2, R5
        ?Z      JMPR    :+
                CMP     @R2, 0x2C
        ?Z      JMPR    :+
                ADD     R2, R2, 1
                JMPR    :-
:
                SUB     R1, R2, R7
                CMP     R1, R4
        ?!Z     JMPR    sv_has_next
                MOVE    R8, R3
:
                CMP     @R7++, @R8++
        ?!Z     JMPR    sv_has_next
                SUB[M]  R1, R1, 1
        ?!Z     JMPR    :-
                MOVE    R1, R6
                JMPR    sv_has_end
sv_has_next
                CLR     R1
                CMP     R2, R5
        ?Z      JMPR    sv_has_end
                ADD     R2, R2, 1       ; past the comma
                ADD     R6, R6, 1
                JMPR    sv_has_name
sv_has_end
                POP     R8
                POP     R7
                RET

; sv_flush: the bytes of SB_WBUF that wait given to tcp_send, as many as
; it takes. R1 = 0 when none wait, with SB_WBUF empty again, 1 when some
; do, or an error of tcp_send. Uses R1-R6.
sv_flush
                MOVE    R2, @SB_WPOS[R12]
                SUB[M]  R3, @SB_WEND[R12], R2
        ?Z      JMPR    sv_flush_none
                MOVE    R1, SB_WBUF
                CALL    sv_ba
                ADD     R2, R2, R1
                MOVE    R1, @SB_HANDLE[R12]
                CALL    TCP_SEND
                TST     R1
        ?N      RET
                ADD     @SB_WPOS[R12], @SB_WPOS[R12], R1
                MOVE    R1, 1
                CMP     @SB_WPOS[R12], @SB_WEND[R12]
        ?!Z     RET
sv_flush_none
                CLR     @SB_WPOS[R12]
                CLR     @SB_WEND[R12]
                CLR     R1
                RET

; sv_begin: R11 = the byte address of a new packet's payload in SB_WBUF,
; at SB_WEND, after the 5 bytes of its length and its padding's. Uses R1.
sv_begin
                MOVE    R1, SB_WBUF
                CALL    sv_ba
                ADD     R11, R1, @SB_WEND[R12]
                ADD     R11, R11, 5
                RET

; sv_pb: the byte R2 written at R11, which goes on. Uses nothing else.
sv_pb
                MOVE    @R11++, R2
                RET

; sv_pw: the 4 bytes of R2, big-endian, written at R11, which goes on.
; Uses R1.
sv_pw
                SHR     R1, R2, 24
                MOVE    @R11++, R1
                SHR     R1, R2, 16
                MOVE    @R11++, R1
                SHR     R1, R2, 8
                MOVE    @R11++, R1
                MOVE    @R11++, R2
                RET

; sv_pkey: the host key's blob written at R11 as a string, its 51 bytes:
; the type and the public key, each a string. Uses R1-R3.
sv_pkey
                MOVE    R2, 51
                CALL    sv_pw
                MOVE    R2, TEXT_B+4*sk_blob
                MOVE    R3, 19
                CALL    sv_pcopy
                MOVE    R1, SB_KEY+8
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 32
                JMPR    sv_pcopy

; sv_pstr: the R3 bytes at the byte address R2 written at R11 as a
; string, and sv_pcopy: as they are. R11 goes on. Use R1-R3.
sv_pstr
                PUSH    R2
                MOVE    R2, R3
                CALL    sv_pw
                POP     R2
sv_pcopy
                TST     R3
        ?Z      RET
:
                MOVE    @R11++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; sv_end: the packet of sv_begin, whose payload ends at R11, ended: its
; padding, of zeros, 4 bytes or more, so that its bytes, but for the
; length's once it is encrypted, are a multiple of 8, then its length,
; and its padding's, and it is sealed with SB_WKEY once the server's
; packets are encrypted. SB_WEND goes past it, and its number on. Uses
; R1-R6 and R11.
sv_end
                PUSH    R7
                PUSH    R8
                MOVE    R1, SB_WBUF
                CALL    sv_ba
                ADD     R7, R1, @SB_WEND[R12]  ; the packet's start
                SUB     R2, R11, R7     ; the bytes that count for the
                AND[M]  R0, @SB_FLAGS[R12], F_ENCOUT  ; padding
        ?!Z     SUB     R2, R2, 4
                AND     R2, R2, 7
                SUB     R3, 8, R2
                CMP     R3, 4
        ?C      ADD     R3, R3, 8
                MOVE    R4, R3
:
                MOVE    @R11++, R0
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                SUB     R2, R11, R7     ; the length
                SUB     R2, R2, 4
                ADD     R8, R2, 4       ; and the packet's bytes
                MOVE    R11, R7
                CALL    sv_pw
                MOVE    @R11, R3
                AND[M]  R0, @SB_FLAGS[R12], F_ENCOUT
        ?Z      JMPR    :+
                ADD     R1, R12, SB_WKEY
                SHR     R2, @SB_WEND[R12], 2
                ADD     R2, R2, R12
                ADD     R2, R2, SB_WBUF
                MOVE    R3, R8
                MOVE    R4, @SB_WSEQ[R12]
                CALL    sc_seal
                ADD     R8, R8, 16      ; and the tag's
:
                ADD     @SB_WSEQ[R12], @SB_WSEQ[R12], 1
                ADD     @SB_WEND[R12], @SB_WEND[R12], R8
                POP     R8
                POP     R7
                RET

; sv_ba: R1 = the byte address of the word R1 of the block at R12. Uses
; R1.
sv_ba
                ADD     R1, R1, R12
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                RET

; sv_copy: the R3 words at the plain address R2 copied to R1, and
; sv_take: 16 words copied, and those at R2 cleared. Use R1-R3.
sv_take
                MOVE    R3, 16
:
                MOVE    @R1++, @R2
                CLR     @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET
sv_copy
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    sv_copy
                RET

; sv_zero: the R2 words at the plain address R1 cleared. Uses R1 and R2.
sv_zero
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    sv_zero
                RET

; sv_bad: the step ended at once, with R1, and the stack as sv_step had
; it; sv_proto with MON_E_SSHPROTO, and sv_alg with MON_E_SSHALG.
sv_proto
                MOVE    R1, MON_E_SSHPROTO
                JMPR    sv_bad
sv_alg
                MOVE    R1, MON_E_SSHALG
sv_bad
                MOVE    SP, @SB_SP[R12]
                RET

; sv_block: R12 = the plain address of the session block at the word
; address R1, with Z clear, or R1 = MON_E_TSIZE, with Z set, for a block
; below PROGRAM, or past the first 64M words. Uses R1.
sv_block
                CALL    t_waddr
                MOVE    R12, R1
                CMP     R1, PROGRAM
        ?C      JMPR    :+
                ADD     R1, R1, SB_WORDS
                CMP     R1, 0x04000001
        ?C      JMPR    :++
:
                MOVE[M] R1, MON_E_TSIZE
                SUB[M]  R0, R0, R0      ; Z
                RET
:
                MOVE[M] R1, R12         ; Z clear, as the block is not at 0
                RET

; The host key's path, inside NICE, a character a word
sv_keypath
                .ASCII_L '/SSH/HOSTKEY'

; The server's version line, without its CR LF, whose first 8 bytes,
; SSH-2.0-, a client's must have too
sv_vs           .ASCII_B 'SSH-2.0-NiceMon_V4.0.2'
SV_VSLEN        .EQU    22
; The types of the channel and of its requests, and the exit-status
sv_session
                .ASCII_B 'session'
sv_shell
                .ASCII_B 'shell'
sv_pty          .ASCII_B 'pty-req'
sv_winch
                .ASCII_B 'window-change'
sv_env          .ASCII_B 'env'
sv_exit         .ASCII_B 'exit-status'
; The names that a client's KEXINIT must hold, with ssh-ed25519 and none
; of ssh_key.nasm
sv_c255         .ASCII_B 'curve25519-sha256'
sv_c255l
                .ASCII_B 'curve25519-sha256@libssh.org'
                .DAT    0
sv_strict
                .ASCII_B 'kex-strict-c-v00@openssh.com'
                .DAT    0
sv_cha          .ASCII_B 'chacha20-poly1305@openssh.com'
sv_ua           .ASCII_B 'ssh-userauth'
                .DAT    0
; X25519's base point, 9
sv_nine         .DAT    9, 0, 0, 0, 0, 0, 0, 0
; The server's KEXINIT after its cookie, packed, SV_KEXLEN bytes: its
; lists, each a string, the exchanges "curve25519-sha256,curve25519-
; sha256@libssh.org,kex-strict-s-v00@openssh.com", the host key
; "ssh-ed25519", the ciphers "chacha20-poly1305@openssh.com" both ways,
; no MACs, the compressions "none" both ways, and no languages, then
; first_kex_packet_follows 0, and 4 bytes 0
SV_KEXLEN       .EQU    197
sv_kexl         .DAT    0x4B000000, 0x76727563, 0x35353265, 0x732D3931, 0x35326168, 0x75632C36
                .DAT    0x32657672, 0x39313535, 0x6168732D, 0x40363532, 0x7362696C, 0x6F2E6873
                .DAT    0x6B2C6772, 0x732D7865, 0x63697274, 0x2D732D74, 0x40303076, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x730B0000, 0x652D6873, 0x35353264, 0x00003931
                .DAT    0x68631D00, 0x61686361, 0x702D3032, 0x31796C6F, 0x40353033, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x631D0000, 0x68636168, 0x2D303261, 0x796C6F70
                .DAT    0x35303331, 0x65706F40, 0x6873736E, 0x6D6F632E, 0x00000000, 0x00000000
                .DAT    0x04000000, 0x656E6F6E, 0x04000000, 0x656E6F6E, 0x00000000, 0x00000000
                .DAT    0x00000000, 0x00000000
