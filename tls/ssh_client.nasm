; The SSH client (doc/SSH.md, issue #250): ssh_connect, and what the
; client does and the server does not, on the parts that both share,
; ssh_common.nasm.
;
; After the KEXINITs the client makes its point, Q_C, sends it in its
; ECDH_INIT, and takes the reply: the host's key, its point, Q_S, and its
; signature. It makes K, the exchange hash H, and the keys, and the
; session goes on only when the signature is one of H with that key,
; which ed25519_verify's slices check. A later exchange must bring the
; same key. Then its NEWKEYS goes out, and after the host's it asks for
; ssh-userauth, logs in with the method none and the user's name, and
; opens a session channel, a terminal, vt100, of the program's size, and
; a shell. ssh_close sends EOF, the channel's close, and DISCONNECT, as
; a host such as OpenSSH's waits for the client to end the connection.

; t_ssh_connect: entry 77. R1 a TCP handle that tcp_open gave, R2 the word
; address of a session block, plain or in the word window, R3 the byte
; address of the user's name, 1 to 64 bytes and a 0, and R4 the terminal's
; columns in bits 31..16 and its rows in 15..0. Clears the block, and
; keeps them there, so that the handshake starts once the connection is
; open. R1 = 0, MON_E_TSIZE for a block out of its place, or MON_E_SSHAUTH
; for a name that is empty or too long, with the block free.
t_ssh_connect
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R12
                MOVE    R7, R1          ; the handle
                MOVE    R8, R3          ; the name
                MOVE    R9, R4          ; the terminal's size
                MOVE    R1, R2
                CALL    sv_block
        ?Z      JMPR    cl_connect_end
                MOVE    R1, R12
                MOVE    R2, SB_WORDS
                CALL    sv_zero
                MOVE    R1, SB_USER
                CALL    sv_ba
                MOVE    R3, 65          ; up to 64 bytes and the 0
:
                MOVE    R2, @R8++
                MOVE    @R1++, R2
                TST     R2
        ?Z      JMPR    :+
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                JMPR    cl_connect_bad
:
                CMP     R3, 65
        ?Z      JMPR    cl_connect_bad
                SHR     @SB_COLS[R12], R9, 16
                AND     @SB_ROWS[R12], R9, 0xFFFF
                MOVE    @SB_HANDLE[R12], R7
                MOVE    @SB_SIDE[R12], cl_side
                MOVE    @SB_FLAGS[R12], F_CLIENT
                MOVE    @SB_MAGIC[R12], SSH_MAGIC
                CLR     R1
                JMPR    cl_connect_end
cl_connect_bad
                MOVE    R1, MON_E_SSHAUTH
cl_connect_end
                POP     R12
                POP     R9
                POP     R8
                POP     R7
                RET

; The client's table, SD_: its lists, the host's name of strict KEX, its
; routines, and those of the phases, PH_START to PH_VERIFY
cl_side
                .DAT    TEXT_B+4*cl_kexl, TEXT_B+4*cl_strict, sv_xstart, cl_chan
                .DAT    cl_request, cl_reply, cl_bye
                .DAT    cl_start, sv_version, sv_kexinit, cl_ecdh, cl_x1, cl_x2, cl_check
                .DAT    sv_newkeys, cl_service, cl_auth, sv_open, sv_open_none
                .DAT    cl_ask, cl_verify

; cl_start: the connection is open: the version line and KEXINIT sent, as
; the server's, and the login asked for after the first exchange.
cl_start
                CALL    sv_start
                MOVE    @SB_BACK[R12], PH_ASK
                RET

; cl_x1: a slice of X25519 of x and 9, and at its end Q_C, sent in
; ECDH_INIT.
cl_x1
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_XBITS
                CALL    x_slice
                TST     R1
        ?!Z     JMP     sv_wait
                ADD     R1, R7, SB_QC
                CALL    x_end
                MOVE    R12, R7
                CALL    sv_begin
                MOVE    R2, M_ECDH_INIT
                CALL    sv_pb
                MOVE    R1, SB_QC
                CALL    sv_ba
                MOVE    R2, R1
                MOVE    R3, 32
                CALL    sv_pstr
                CALL    sv_end
                MOVE    @SB_PHASE[R12], PH_ECDH
                CLR     R1
                RET

; cl_ecdh: the host's ECDH_REPLY: its key, of the type ssh-ed25519, which
; must be that of the first exchange in a later one, its point, Q_S, and
; the signature, of the same type; then X25519 of x and Q_S started.
cl_ecdh
                CALL    sv_getkex
                CMP     R1, M_ECDH_REPLY
        ?!Z     JMP     sv_proto
                ADD     R10, R10, 1
                CALL    sv_str          ; the key's blob
                CMP     R1, 51
        ?!Z     JMP     sv_proto
                MOVE    R7, R2
                MOVE    R1, 19
                MOVE    R3, TEXT_B+4*sk_blob
                MOVE    R4, 19
                CALL    sv_eq
        ?!Z     JMP     sv_proto
                ADD     R2, R7, 19
                MOVE    R1, SB_KEY+8
                AND[M]  R0, @SB_FLAGS[R12], F_KEXED
        ?!Z     JMPR    :+
                MOVE    R3, 32
                CALL    cl_put
                JMPR    :++
:
                CALL    sv_ba
                MOVE    R3, R1
                MOVE    R1, 32
                MOVE    R4, 32
                CALL    sv_eq
        ?Z      JMPR    :+
                MOVE    R1, MON_E_SSHSIG  ; another key
                JMP     sv_bad
:
                CALL    sv_str          ; the point
                CMP     R1, 32
        ?!Z     JMP     sv_proto
                MOVE    R3, R1
                MOVE    R1, SB_QS
                CALL    cl_put
                CALL    sv_str          ; the signature
                CMP     R1, 83
        ?!Z     JMP     sv_proto
                MOVE    R7, R2
                MOVE    R1, 19
                MOVE    R3, TEXT_B+4*cl_sigblob
                MOVE    R4, 19
                CALL    sv_eq
        ?!Z     JMP     sv_proto
                ADD     R2, R7, 19
                MOVE    R1, SB_SIG
                MOVE    R3, 64
                CALL    cl_put
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                ADD     R2, R7, SB_XS
                ADD     R3, R7, SB_QS
                CALL    x_start
                MOVE    @SB_PHASE[R7], PH_X2
                JMP     sv_wait

; cl_put: the R3 bytes at the byte address R2 written to the block from
; its word R1 on. Uses R1-R3 and R11.
cl_put
                CALL    sv_ba
                MOVE    R11, R1
                JMP     sv_pcopy

; cl_x2: a slice of X25519 of x and Q_S, and at its end K, which must not
; be 0, the exchange hash H, and the new keys.
cl_x2
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_XBITS
                CALL    x_slice
                TST     R1
        ?!Z     JMP     sv_wait
                ADD     R1, R7, SB_KRAW
                CALL    x_end
                MOVE    R12, R7
                MOVE    R7, 0x4344      ; D, the host's key, then C
                CALL    sv_secret
                MOVE    @SB_PHASE[R12], PH_VERIFY
                CLR     R1
                RET

; cl_verify: the check of the host's signature of H started, or
; MON_E_SSHSIG for a key or an S that is none.
cl_verify
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                ADD     @ES_PUB[R12], R7, SB_KEY+8
                ADD     R1, R7, SB_H
                SHL     R1, R1, 2
                ADD     @ES_MSG[R12], R1, TEXT_B
                MOVE    @ES_LEN[R12], 32
                ADD     @ES_SIG[R12], R7, SB_SIG
                CALL    ed_vfy_start
                TST     R1
        ?!Z     JMPR    :+
                MOVE    @SB_PHASE[R7], PH_SIGN
                JMP     sv_wait
:
                MOVE    R12, R7
                RET

; cl_check: a slice of the check, and at its end the client's NEWKEYS, or
; MON_E_SSHSIG for a signature that does not fit.
cl_check
                MOVE    R7, R12
                ADD     R12, R7, SB_FRAME
                MOVE    R1, SV_EBITS
                CALL    ed_vfy_slice
                TST     R1
        ?!Z     JMP     sv_wait
                CALL    ed_vfy_end
                MOVE    R12, R7
                TST     R1
        ?!Z     RET
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_KEYOK
                ADD     R1, R12, SB_FRAME
                MOVE    R2, EK_WORDS
                CALL    sv_zero
                JMP     sv_newown

; cl_ask: SERVICE_REQUEST of ssh-userauth, after the first exchange.
cl_ask
                CALL    sv_begin
                MOVE    R2, M_SERVICE_REQ
                CALL    sv_pb
                MOVE    R2, TEXT_B+4*sv_ua
                MOVE    R3, 12
                CALL    sv_pstr
                CALL    sv_end
                MOVE    @SB_PHASE[R12], PH_SERVICE
                CLR     R1
                RET

; cl_service: the host's SERVICE_ACCEPT, and the login: USERAUTH_REQUEST
; of the user's name with the method none.
cl_service
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CALL    sv_minor
                CMP     R1, M_SERVICE_ACC
        ?!Z     JMP     sv_proto
                CALL    sv_begin
                MOVE    R2, M_UA_REQ
                CALL    sv_pb
                MOVE    R1, SB_USER
                CALL    sv_ba
                MOVE    R2, R1
                CLR     R3              ; the name's bytes
:
                TST     @R1++
        ?Z      JMPR    :+
                ADD     R3, R3, 1
                JMPR    :-
:
                CALL    sv_pstr
                MOVE    R2, TEXT_B+4*cl_conn
                MOVE    R3, 14
                CALL    sv_pstr
                MOVE    R2, TEXT_B+4*sk_none
                MOVE    R3, 4
                CALL    sv_pstr
                CALL    sv_end
                MOVE    @SB_PHASE[R12], PH_AUTH
                CLR     R1
                RET

; cl_auth: the host's answer to the login: a banner is dropped, a failure
; is MON_E_SSHAUTH, and after the success the session's channel is asked
; for.
cl_auth
                CALL    sv_get
                TST     R1
        ?Z      RET
                CALL    sv_payload
                CALL    sv_minor
                CMP     R1, M_UA_BANNER
        ?Z      JMP     sv_open_none
                CMP     R1, M_UA_FAIL
        ?Z      JMPR    cl_refused
                CMP     R1, M_UA_OK
        ?!Z     JMP     sv_proto
                CALL    sv_begin
                MOVE    R2, M_OPEN
                CALL    sv_pb
                MOVE    R2, TEXT_B+4*sv_session
                MOVE    R3, 7
                CALL    sv_pstr
                CLR     R2              ; the client's number of it, 0,
                CALL    sv_pw
                MOVE    R2, SV_WIN      ; the host's window,
                CALL    sv_pw
                MOVE    R2, SV_PKT      ; and its largest packet
                CALL    sv_pw
                CALL    sv_end
                MOVE    @SB_LWIN[R12], SV_WIN
                MOVE    @SB_PHASE[R12], PH_OPEN
                CLR     R1
                RET
cl_refused
                MOVE    R1, MON_E_SSHAUTH
                RET

; cl_chan: the host's OPEN_OK, whose number of the channel, window, and
; largest packet are kept, and the terminal and the shell asked for;
; OPEN_FAIL, a refusal; or OPEN, a channel of the host's own, which is
; refused.
cl_chan
                CMP     R1, M_OPEN
        ?Z      JMPR    cl_chan_open
                AND[M]  R0, @SB_FLAGS[R12], F_CHAN
        ?!Z     JMP     sv_proto        ; the channel is open already
                CMP     R1, M_OPEN_FAIL
        ?Z      JMPR    cl_refused
                CALL    sv_u32          ; the client's number, 0
                TST     R1
        ?!Z     JMP     sv_proto
                CALL    sv_u32
                MOVE    @SB_CHAN[R12], R1
                CALL    sv_u32
                MOVE    @SB_CWIN[R12], R1
                CALL    sv_u32
                MOVE    @SB_CMAX[R12], R1
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_CHAN
                MOVE    R2, TEXT_B+4*sv_pty
                MOVE    R3, 7
                CALL    cl_req
                MOVE    R2, TEXT_B+4*cl_vt100
                MOVE    R3, 5
                CALL    sv_pstr
                MOVE    R2, @SB_COLS[R12]
                CALL    sv_pw
                MOVE    R2, @SB_ROWS[R12]
                CALL    sv_pw
                CLR     R2              ; no size in pixels,
                CALL    sv_pw
                CALL    sv_pw
                MOVE    R2, 1           ; and no modes: their end, a 0
                CALL    sv_pw
                CLR     R2
                CALL    sv_pb
                CALL    sv_end
                MOVE    R2, TEXT_B+4*sv_shell
                MOVE    R3, 5
                CALL    cl_req
                CALL    sv_end
                CLR     R1
                RET
cl_chan_open
                CALL    sv_str          ; its type
                CALL    sv_u32          ; and its number
                MOVE    R9, R1
                MOVE    R2, 1           ; prohibited
                JMP     sv_chrefuse

; cl_req: a request of the channel begun, of the type of R3 bytes at the
; byte address R2, which wants a reply. Uses R1-R3, R11, and the stack.
cl_req
                PUSH    R2
                PUSH    R3
                CALL    sv_begin
                MOVE    R2, M_REQ
                CALL    sv_pb
                MOVE    R2, @SB_CHAN[R12]
                CALL    sv_pw
                POP     R3
                POP     R2
                CALL    sv_pstr
                MOVE    R2, 1
                JMP     sv_pb

; cl_reply: the host's replies to the two requests, in their order: a
; terminal that is refused is passed over, and the shell opens the
; session, or its refusal ends it.
cl_reply
                CLR     R1
                AND[M]  R0, @SB_FLAGS[R12], F_SHELL
        ?!Z     RET
                AND[M]  R0, @SB_FLAGS[R12], F_PTY
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_PTY
        ?Z      RET
                CMP     R7, M_REQ_OK
        ?!Z     JMPR    cl_refused
                OR      @SB_FLAGS[R12], @SB_FLAGS[R12], F_SHELL
                CLR     @SB_DEAD[R12]   ; no limit from here
                RET

; cl_request: a request of the host on the channel, such as exit-status,
; refused when it wants a reply.
cl_request
                CALL    sv_str
                CALL    sv_bool
                TST     R1
                MOVE    R1, M_REQ_FAIL
        ?!Z     CALL    sv_chmsg
                CLR     R1
                RET

; cl_bye: the packets of ssh_close: EOF, the channel's close, and
; DISCONNECT by the application, with no text. Uses R1-R6 and R11.
cl_bye
                MOVE    R1, M_EOF
                CALL    sv_chmsg
                MOVE    R1, M_CLOSE
                CALL    sv_chmsg
                CALL    sv_begin
                MOVE    R2, M_DISCONNECT
                CALL    sv_pb
                MOVE    R2, 11
                CALL    sv_pw
                CLR     R2
                CALL    sv_pw
                CALL    sv_pw
                JMP     sv_end

; The name of strict KEX that a host's KEXINIT must hold
cl_strict
                .ASCII_B 'kex-strict-s-v00@openssh.com'
                .DAT    0
cl_conn         .ASCII_B 'ssh-connection'
cl_vt100
                .ASCII_B 'vt100'
; The signature's start, 19 bytes: the type, as a string, and the length
; of R and S
cl_sigblob
                .DAT    0x0B000000, 0x2D687373, 0x35326465, 0x00393135, 0x00400000
; The client's KEXINIT after its cookie: the server's, sv_kexl, but for
; kex-strict-c-v00@openssh.com
cl_kexl         .DAT    0x4B000000, 0x76727563, 0x35353265, 0x732D3931, 0x35326168, 0x75632C36
                .DAT    0x32657672, 0x39313535, 0x6168732D, 0x40363532, 0x7362696C, 0x6F2E6873
                .DAT    0x6B2C6772, 0x732D7865, 0x63697274, 0x2D632D74, 0x40303076, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x730B0000, 0x652D6873, 0x35353264, 0x00003931
                .DAT    0x68631D00, 0x61686361, 0x702D3032, 0x31796C6F, 0x40353033, 0x6E65706F
                .DAT    0x2E687373, 0x006D6F63, 0x631D0000, 0x68636168, 0x2D303261, 0x796C6F70
                .DAT    0x35303331, 0x65706F40, 0x6873736E, 0x6D6F632E, 0x00000000, 0x00000000
                .DAT    0x04000000, 0x656E6F6E, 0x04000000, 0x656E6F6E, 0x00000000, 0x00000000
                .DAT    0x00000000, 0x00000000
