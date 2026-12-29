; The SSH server of the TLS image (doc/SSH.md, issue #245): ssh_listen,
; and what the server does and the client does not, on the parts that
; both share, ssh_common.nasm.
;
; The server takes the client's ECDH_INIT after the KEXINITs, and makes
; its point, Q_S, and K, and Ed25519 signs H. The reply and NEWKEYS go out
; together. The client then asks for ssh-userauth, and the login with the
; method none is taken, with its user's name; then its session channel,
; its terminal, and its shell. ssh_close sends the exit-status 0, EOF, and
; the channel's close.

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
                MOVE    @SB_SIDE[R12], sv_side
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

; The server's table, SD_: its lists, the client's name of strict KEX,
; its routines, and those of the phases, PH_START to PH_OPEN
sv_side
                .DAT    TEXT_B+4*sv_kexl, TEXT_B+4*sv_strict, sv_kexnext, sv_chan
                .DAT    sv_request, sv_open_none, sv_bye
                .DAT    sv_start, sv_version, sv_kexinit, sv_ecdh, sv_x1, sv_x2, sv_sign
                .DAT    sv_newkeys, sv_service, sv_auth, sv_open

; sv_kexnext: after the client's KEXINIT, its ECDH_INIT
sv_kexnext
                MOVE    @SB_PHASE[R12], PH_ECDH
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
                JMP     sv_xstart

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
                MOVE    R7, 0x4443      ; C, the client's key, then D
                CALL    sv_secret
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
                JMP     sv_newown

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

; sv_chan: OPEN, a channel of the client: the first of the type session is
; taken, and its number, window, and largest packet kept, and any other
; refused.
sv_chan
                CMP     R1, M_OPEN
        ?!Z     JMP     sv_unimpl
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
                MOVE    R9, R11
                JMP     sv_chrefuse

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
                JMP     sv_eq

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

; The host key's path, inside NICE, a character a word
sv_keypath
                .ASCII_L '/SSH/HOSTKEY'

; The types of the channel's requests, and the exit-status
sv_shell
                .ASCII_B 'shell'
sv_pty          .ASCII_B 'pty-req'
sv_winch
                .ASCII_B 'window-change'
sv_env          .ASCII_B 'env'
sv_exit         .ASCII_B 'exit-status'
; The name of strict KEX that a client's KEXINIT must hold
sv_strict
                .ASCII_B 'kex-strict-c-v00@openssh.com'
                .DAT    0
; The server's KEXINIT after its cookie, packed, SV_KEXLEN bytes: its
; lists, each a string, the exchanges "curve25519-sha256,curve25519-
; sha256@libssh.org,kex-strict-s-v00@openssh.com", the host key
; "ssh-ed25519", the ciphers "chacha20-poly1305@openssh.com" both ways,
; no MACs, the compressions "none" both ways, and no languages, then
; first_kex_packet_follows 0, and 4 bytes 0
sv_kexl         .DAT    0x4B000000, 0x76727563, 0x35353265, 0x732D3931, 0x35326168, 0x75632C36
                .DAT    0x32657672, 0x39313535, 0x6168732D, 0x40363532, 0x7362696C, 0x6F2E6873
                .DAT    0x6B2C6772, 0x732D7865, 0x63697274, 0x2D732D74, 0x40303076, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x730B0000, 0x652D6873, 0x35353264, 0x00003931
                .DAT    0x68631D00, 0x61686361, 0x702D3032, 0x31796C6F, 0x40353033, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x631D0000, 0x68636168, 0x2D303261, 0x796C6F70
                .DAT    0x35303331, 0x65706F40, 0x6873736E, 0x6D6F632E, 0x00000000, 0x00000000
                .DAT    0x04000000, 0x656E6F6E, 0x04000000, 0x656E6F6E, 0x00000000, 0x00000000
                .DAT    0x00000000, 0x00000000
