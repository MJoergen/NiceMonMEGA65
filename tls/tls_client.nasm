; The TLS 1.3 client of RFC 8446 (doc/TLS.md, stages 2 and 4): the
; entries 46 to 50, tls_open to tls_close, on a TCP connection of the
; monitor, and the image's reset, which the monitor's net_close calls.
; The client offers TLS 1.3 alone, TLS_CHACHA20_POLY1305_SHA256 alone,
; X25519 alone, and the signature schemes ecdsa_secp256r1_sha256,
; ecdsa_secp384r1_sha384, rsa_pss_rsae_sha256, and rsa_pkcs1_sha256, with
; the server's name, and in the middlebox compatibility mode of RFC 8446
; §D.4: a session id of 32 random bytes, and a ChangeCipherSpec before its
; Finished. It checks the server's certificates, "The certificates"
; below: the chain to an anchor of the image or to a root of the card's
; NICE/ROOTS, the host's name, the dates, and CertificateVerify.
;
; One connection at a time holds the TLS area (tls_area), from tls_open
; to tls_close, or to the reset. Its first TS_RBUF words are the state,
; and the record to send; the rest, TS_RBUF, is the record received, with
; the bytes of a handshake message that waits for its next record before
; it. Each buffer is packed, 4 bytes a word, and read and written through
; the byte window: TS_RB and TS_WB are the byte addresses of their first
; bytes. The routines here keep the area's address in R12.
;
; A record that comes in is read whole into TS_RBUF, its header into
; TS_RHDR, then its tag is checked, and its text decrypted in place. The
; handshake's messages are taken from there, and a message that a record
; ends in the middle of waits at the buffer's start for the rest, which
; the next record's text follows. The application's data waits there for
; tls_recv. A record sent is built in TS_WBUF, its text at the word
; TC_WBODY/4, and its header in the 5 bytes before it, and tcp_send takes
; it from TS_WPOS to TS_WEND, as much as its ring has room for at each
; call.

TC_US           .EQU    0xFFFFFF44      ; the microseconds since the reset (nice_cpu's DEVICES.md)
TC_WAIT         .EQU    10000000        ; tls_open's limit, 10 s in microseconds
TC_CLOSE        .EQU    1000000         ; tls_close's limit for the bytes to send, 1 s
TC_MAXREC       .EQU    16640           ; the most bytes of a record's body, 2^14 + 256
TC_MAXTEXT      .EQU    16384           ; and of its text, 2^14
TC_CHUNK        .EQU    1024            ; the most bytes of text in a record sent
TC_CONNECTING   .EQU    1               ; tcp_state's MON_TCP_CONNECTING,
TC_PEER_CLOSED  .EQU    3               ; and MON_TCP_PEER_CLOSED

; The state of the connection, from the TLS area's first word
TS_MAGIC        .EQU    0               ; TLS_MAGIC while a connection holds the area
TS_HANDLE       .EQU    1               ; its TCP handle
TS_ERR          .EQU    2               ; 0, or the error that ended it
TS_ALERT        .EQU    3               ; the alert of MON_E_TLSALERT, or the one to send
TS_EOF          .EQU    4               ; 1 after the server's close_notify
TS_PHASE        .EQU    5               ; the message that the handshake waits for, P_SH to P_DONE
TS_KUPD         .EQU    6               ; 1 when a KeyUpdate of the client's waits to be sent
TS_KEYCHG       .EQU    7               ; 1 after a message that changes the keys, which ends its record
TS_RGOT         .EQU    8               ; the bytes of the record come in, its header's and its body's
TS_RLEN         .EQU    9               ; the bytes of its body, then of its text
TS_RAT          .EQU    10              ; the byte of TS_RBUF where its body is
TS_RTYPE        .EQU    11              ; its type, and that of its text once it is open
TS_HPEND        .EQU    12              ; the bytes of a handshake message that wait in TS_RBUF
TS_APOS         .EQU    13              ; the next byte of the application's data in TS_RBUF
TS_ALEN         .EQU    14              ; and the bytes of it that wait
TS_WPOS         .EQU    15              ; the next byte of TS_WBUF to send
TS_WEND         .EQU    16              ; and the end of its record
TS_HOST         .EQU    17              ; the byte address of the server's name
TS_DEAD         .EQU    18              ; a limit of the time, in microseconds
TS_RB           .EQU    19              ; the byte address of TS_RBUF
TS_WB           .EQU    20              ; and of TS_WBUF
TS_MPOS         .EQU    21              ; the byte of TS_RBUF where the message taken starts
TS_MLEN         .EQU    22              ; and the bytes of its body
TS_RDIR         .EQU    23              ; D_WORDS: the keys of the records received
TS_WDIR         .EQU    36              ; D_WORDS: and of the records sent
TS_RSEC         .EQU    49              ; 8: the server's traffic secret
TS_WSEC         .EQU    57              ; 8: the client's
TS_SECRET       .EQU    65              ; 8: the handshake secret, then the master secret
TS_T            .EQU    73              ; 8: a hash of the transcript
TS_U            .EQU    81              ; 8: a secret
TS_PRIV         .EQU    89              ; 8: X25519's scalar, of random_fill with
TS_RAND         .EQU    97              ; 8: the ClientHello's random, and
TS_SID          .EQU    105             ; 8: its session id
TS_PEER         .EQU    113             ; 8: the client's share, then the server's
TS_RHDR         .EQU    121             ; 2: the header of the record received
TS_AAD          .EQU    123             ; 2: and that of the record sent
TS_NONCE        .EQU    125             ; 3: a nonce
TS_AE           .EQU    128             ; AE_WORDS: an AEAD block
TS_TAG          .EQU    135             ; 4: its tag
TS_INFO         .EQU    139             ; 14: an HkdfLabel
TS_HASH         .EQU    153             ; SHA_WORDS: the hash of the transcript
TS_KDF          .EQU    179             ; HKDF_WORDS: HKDF's context
TS_WBUF         .EQU    229             ; TC_WWORDS: the record to send
TC_WWORDS       .EQU    264
TS_RBUF         .EQU    493             ; to TLS_WORDS: the record received
TC_RBYTES       .EQU    4*TLS_WORDS-4*TS_RBUF
TC_CCS          .EQU    1               ; TS_WBUF's byte of a ChangeCipherSpec,
TC_WHDR         .EQU    7               ; of the header of a record,
TC_WBODY        .EQU    12              ; and of its text, at its word TC_WBODYW
TC_WBODYW       .EQU    3

D_KEY           .EQU    0               ; the keys of one direction: the key, 8 words,
D_IV            .EQU    8               ; the IV, 3 words,
D_SEQ           .EQU    11              ; and the sequence number, its high word first
D_WORDS         .EQU    13

P_SH            .EQU    0               ; the handshake waits for ServerHello,
P_EE            .EQU    1               ; EncryptedExtensions,
P_CERT          .EQU    2               ; Certificate,
P_CV            .EQU    3               ; CertificateVerify,
P_FIN           .EQU    4               ; and Finished,
P_DONE          .EQU    5               ; and is over

CT_CCS          .EQU    20              ; the types of the records,
CT_ALERT        .EQU    21
CT_HS           .EQU    22
CT_APP          .EQU    23
HS_CH           .EQU    1               ; of the handshake's messages,
HS_SH           .EQU    2
HS_NST          .EQU    4
HS_EE           .EQU    8
HS_CERT         .EQU    11
HS_CV           .EQU    15
HS_FIN          .EQU    20
HS_KU           .EQU    24
A_CLOSE         .EQU    0               ; and of the alerts
A_UNEXPECTED    .EQU    10
A_BADMAC        .EQU    20
A_OVERFLOW      .EQU    22
A_FAILURE       .EQU    40
A_ILLEGAL       .EQU    47
A_DECODE        .EQU    50
A_DECRYPT       .EQU    51
A_CANCELED      .EQU    90
A_MISSING       .EQU    109
A_UNSUPEXT      .EQU    110

; t_open: entry 46. R1 a TCP handle, R2 the byte address of the server's
; name, up to a 0 byte, as dns_lookup takes it. Does the handshake, and
; waits for it, up to TC_WAIT. R1 = 0, or an error, with the TLS area
; free again and the handle the caller's to close: MON_E_TLSBUSY while
; another connection holds the area, MON_E_TLSCLOCK while the clock is
; not set, as the dates of the certificates need it, and MON_E_THANDLE
; for a handle that tcp_state does not give as connecting, open, or
; closed by the peer. The errors of the certificates are MON_E_TLSROOT to
; MON_E_TLSCERT (tc_cert).
; R2 = the number of the alert that the server sent, for MON_E_TLSALERT,
; or of the one sent to it, or 0.
t_open
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R9, R1
                MOVE    R10, R2
                CALL    tls_area
                MOVE    R12, R1
                MOVE    R1, MON_E_TLSBUSY
                CMP     @TS_MAGIC[R12], TLS_MAGIC
        ?Z      JMP     tc_open_early
                MOVE    R1, MON_E_TLSCLOCK  ; a clock that is set, for the dates
                AND[M]  R0, @CLOCK_STATUS, 1
        ?Z      JMP     tc_open_early
                MOVE    R1, R9          ; a handle that connects, or is open
                CALL    TCP_STATE
                TST     R1
        ?N      JMP     tc_open_early
                SUB     R1, R1, TC_CONNECTING
                CMP     R1, TC_PEER_CLOSED-TC_CONNECTING+1
                MOVE    R1, MON_E_THANDLE
        ?!C     JMP     tc_open_early
                MOVE    R1, R12         ; the state cleared
                MOVE    R2, TS_WBUF
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                MOVE    @TS_MAGIC[R12], TLS_MAGIC
                MOVE    @TS_HANDLE[R12], R9
                MOVE    @TS_HOST[R12], R10
                MOVE    R1, TS_RBUF
                CALL    tc_sb
                MOVE    @TS_RB[R12], R1
                MOVE    R1, TS_WBUF
                CALL    tc_sb
                MOVE    @TS_WB[R12], R1
                ADD     @TS_DEAD[R12], @TC_US, TC_WAIT
                ADD     R1, R12, TS_PRIV  ; the scalar, the random, and the session id
                MOVE    R2, 24
                CALL    t_random
                ADD     R1, R12, TS_PEER  ; the client's share
                ADD     R2, R12, TS_PRIV
                MOVE    R3, tc_nine
                CALL    t_x25519
                ADD     R1, R12, TS_HASH
                CALL    sha_init
                CALL    tc_hello
                TST     R1
        ?!Z     JMP     tc_open_fail
tc_open_loop
                CALL    tc_flush
                TST     R1
        ?N      JMP     tc_open_fail
                CALL    tc_get
                TST     R1
        ?N      JMP     tc_open_fail
        ?Z      JMP     tc_open_wait
                CALL    tc_take
                TST     R1
        ?!Z     JMP     tc_open_fail
                MOVE    R1, MON_E_TLSALERT  ; close_notify in the handshake, with
                TST     @TS_EOF[R12]    ; TS_ALERT 0
        ?!Z     JMP     tc_open_fail
                CMP     @TS_PHASE[R12], P_DONE
        ?!Z     JMP     tc_open_loop
                CALL    tc_drain        ; the client's Finished taken by tcp_send
                TST     R1
        ?!Z     JMP     tc_open_fail
                JMP     tc_open_early
tc_open_wait
                CALL    tc_wait
                TST     R1
        ?Z      JMP     tc_open_loop
tc_open_fail
                CALL    tc_fail
                CLR     @TS_MAGIC[R12]
                MOVE    R2, @TS_ALERT[R12]
tc_exit
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
tc_open_early
                CLR     R2              ; no alert
                JMP     tc_exit

; t_send: entry 47. R1 the handle, R2 the byte address of the bytes, R3
; their number. Seals as many as the record to send takes, TC_CHUNK bytes
; in each, while tcp_send takes the record before. R1 = the bytes taken,
; 0 when none, or an error.
t_send
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R9, R1
                MOVE    R10, R2
                MOVE    R11, R3
                CALL    tc_enter
        ?!Z     JMP     tc_exit
                MOVE[M] R1, @TS_ERR[R12]
        ?!Z     JMP     tc_exit
                CLR     R7              ; the bytes taken
tc_send_more
                CALL    tc_flush
                TST     R1
        ?N      JMP     tc_exit
        ?!Z     JMP     tc_send_done    ; a record waits
                TST     R11
        ?Z      JMP     tc_send_done
                MOVE    R3, R11
                CMP     R3, TC_CHUNK+1
        ?!C     MOVE    R3, TC_CHUNK
                SUB     R11, R11, R3
                ADD     R7, R7, R3
                ADD     R1, @TS_WB[R12], TC_WBODY
                MOVE    R2, R3
:
                MOVE    @R1++, @R10++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                MOVE    R4, CT_APP
                CALL    tc_seal
                JMPR    tc_send_more
tc_send_done
                MOVE    R1, R7
                JMP     tc_exit

; t_recv: entry 48. R1 the handle, R2 the byte address of a buffer, R3 its
; bytes. Copies up to that many of the application's data, of the records
; whose tags fit, and reads as many records as tcp_recv has the bytes of,
; but does not wait. R1 = the bytes copied, 0 when none wait, MON_E_TEOF
; once the server closed and every byte is read, or an error.
t_recv
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R9, R1
                MOVE    R10, R2
                MOVE    R11, R3
                CALL    tc_enter
        ?!Z     JMP     tc_exit
                CALL    tc_flush
                TST     R1
        ?N      JMP     tc_exit
tc_recv_more
                MOVE[M] R1, @TS_ALEN[R12]
        ?!Z     JMP     tc_recv_copy
                MOVE[M] R1, @TS_ERR[R12]
        ?!Z     JMP     tc_exit
                MOVE    R1, MON_E_TEOF
                TST     @TS_EOF[R12]
        ?!Z     JMP     tc_exit
                CALL    tc_get
                TST     R1
        ?Z      JMP     tc_exit
        ?N      JMP     tc_recv_end
                CALL    tc_take
                TST     R1
        ?Z      JMPR    tc_recv_more
                CALL    tc_fail
                JMP     tc_exit
tc_recv_end
                CMP     R1, MON_E_TEOF  ; TCP's end, between records
        ?Z      MOVE    @TS_EOF[R12], 1
        ?!Z     CALL    tc_fail
                JMP     tc_exit
tc_recv_copy
                CMP     R11, R1
        ?C      MOVE    R1, R11
                MOVE[M] R7, R1          ; the bytes copied
        ?Z      JMP     tc_exit
                ADD     R2, @TS_RB[R12], @TS_APOS[R12]
                MOVE    R3, R7
:
                MOVE    @R10++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     @TS_APOS[R12], @TS_APOS[R12], R7
                SUB     @TS_ALEN[R12], @TS_ALEN[R12], R7
                MOVE    R1, R7
                JMP     tc_exit

; t_state: entry 49. R1 the handle. Sends what waits to be sent, as tcp_send
; takes it. R1 = the error that ended the connection, with the alert's
; number in R2 for MON_E_TLSALERT, MON_TCP_PEER_CLOSED after the server's
; close_notify, or once tls_recv has met the end of TCP, or else the state
; that tcp_state gives the handle, with MON_TCP_OPEN for its
; MON_TCP_PEER_CLOSED, as records may wait unread.
t_state
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R9, R1
                CALL    tc_enter
        ?!Z     JMP     tc_exit
                CALL    tc_flush
                MOVE    R2, @TS_ALERT[R12]
                MOVE[M] R1, @TS_ERR[R12]
        ?!Z     JMP     tc_exit
                MOVE    R1, TC_PEER_CLOSED
                TST     @TS_EOF[R12]
        ?!Z     JMP     tc_exit
                MOVE    R1, R9          ; TCP's state, but open while records
                CALL    TCP_STATE       ; may wait unread after TCP's end
                CMP     R1, TC_PEER_CLOSED
        ?Z      MOVE    R1, TC_PEER_CLOSED-1
                JMP     tc_exit

; t_close: entry 50. R1 the handle. Sends close_notify after the bytes that
; wait, as tcp_send takes them within TC_CLOSE, then closes the handle, as
; tcp_close with R2 0 does, and frees the TLS area. R1 = tcp_close's. For
; R1 -1, the TLS area freed alone, for a caller whose handle is gone or
; that aborts it: R1 = 0.
t_close
                CMP     R1, 0xFFFFFFFF
        ?!Z     JMPR    :+
                CALL    t_reset
                CLR     R1
                RET
:
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R9, R1
                CALL    tc_enter
        ?!Z     JMP     tc_exit
                TST     @TS_ERR[R12]
        ?!Z     JMP     tc_close_tcp
                ADD     @TS_DEAD[R12], @TC_US, TC_CLOSE
                CALL    tc_drain
                TST     R1
        ?!Z     JMP     tc_close_tcp
                MOVE    R1, A_CLOSE
                CALL    tc_alert
                CALL    tc_drain
tc_close_tcp
                CLR     @TS_MAGIC[R12]
                MOVE    R1, R9
                CLR     R2
                CALL    TCP_CLOSE
                JMP     tc_exit

; t_reset: the image's last vector, which the monitor's net_close calls at
; the cold start and when a program ends: the TLS area freed, as the TCP
; handles are. Uses R1 and R2.
t_reset
                CALL    tls_area
                CLR     @TS_MAGIC[R1]
                RET

; tc_enter: for the entries but tls_open: R12 = the TLS area, and R1 = 0,
; with Z set, when the area holds the connection of the handle R9, or
; MON_E_THANDLE. Uses R1 and R2.
tc_enter
                CALL    tls_area
                MOVE    R12, R1
                CLR     R1
                CMP     @TS_MAGIC[R12], TLS_MAGIC
        ?!Z     MOVE    R1, MON_E_THANDLE
                CMP     @TS_HANDLE[R12], R9
        ?!Z     MOVE    R1, MON_E_THANDLE
                TST     R1
                RET

; tc_sb: R1 = the byte address of the TLS area's word R1. Uses R1.
tc_sb
                ADD     R1, R1, R12
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                RET

; tc_wait: the network polled. R1 = 0, or MON_E_TTIMEOUT past TS_DEAD.
; Uses R1-R6.
tc_wait
                CALL    NET_POLL
                SUB[M]  R1, @TC_US, @TS_DEAD[R12]
                MOVE    R1, MON_E_TTIMEOUT
        ?N      CLR     R1
                RET

; tc_drain: the record to send given to tcp_send whole, and the network
; polled while it waits, up to TS_DEAD. R1 = 0, or an error. Uses R1-R6.
tc_drain
                CALL    tc_flush
                TST     R1
        ?N      RET
        ?Z      RET
                CALL    tc_wait
                TST     R1
        ?Z      JMPR    tc_drain
                RET

; tc_die: the connection ended with the error R1, unless it had one. R1 =
; its error. Uses R1.
tc_die
                TST     @TS_ERR[R12]
        ?Z      MOVE    @TS_ERR[R12], R1
                MOVE    R1, @TS_ERR[R12]
                RET

; tc_fail: the error R1 ends the connection, unless it had one: for
; MON_E_TLSPROTO and MON_E_TLSTAG, the alert TS_ALERT, or else
; handshake_failure or bad_record_mac, and for another error but
; MON_E_TLSALERT, that of a certificate, TS_ALERT when it is not 0, sent
; to the server first. R1 = the
; connection's error. Uses R1-R6.
tc_fail
                TST     @TS_ERR[R12]
        ?!Z     JMP     tc_fail_end
                MOVE    @TS_ERR[R12], R1
                CMP     R1, MON_E_TLSTAG
        ?Z      MOVE    @TS_ALERT[R12], A_BADMAC
        ?Z      JMP     :+
                CMP     R1, MON_E_TLSPROTO
        ?Z      JMPR    :+
                CMP     R1, MON_E_TLSALERT  ; the server's alert,
        ?Z      JMP     tc_fail_end
                TST     @TS_ALERT[R12]  ; or one of the certificates
        ?Z      JMP     tc_fail_end
                JMPR    :++
:
                TST     @TS_ALERT[R12]
        ?Z      MOVE    @TS_ALERT[R12], A_FAILURE
:
                MOVE    R1, @TS_ALERT[R12]
                CALL    tc_alert
tc_fail_end
                MOVE    R1, @TS_ERR[R12]
                RET

; tc_bad: the handshake or a record broke the protocol, R1 the alert's
; number, as the routines of the handshake jump to it. R1 =
; MON_E_TLSPROTO. tc_unexp, tc_decode, and tc_illegal: the same with the
; alert. Uses R1.
tc_unexp
                MOVE    R1, A_UNEXPECTED
                JMPR    tc_bad
tc_decode
                MOVE    R1, A_DECODE
                JMPR    tc_bad
tc_illegal
                MOVE    R1, A_ILLEGAL
tc_bad
                MOVE    @TS_ALERT[R12], R1
                MOVE    R1, MON_E_TLSPROTO
                RET

; tc_flush: the bytes of TS_WBUF's record that wait given to tcp_send, as
; many as it takes, and a KeyUpdate that waits sent once the record is.
; R1 = 0 when none wait, 1 when some do, or an error of tcp_send, which
; ends the connection. Uses R1-R6.
tc_flush
                MOVE    R2, @TS_WPOS[R12]
                SUB[M]  R3, @TS_WEND[R12], R2
        ?Z      JMP     tc_flush_done
                ADD     R2, R2, @TS_WB[R12]
                MOVE    R1, @TS_HANDLE[R12]
                CALL    TCP_SEND
                TST     R1
        ?N      JMP     tc_die
                ADD     @TS_WPOS[R12], @TS_WPOS[R12], R1
                MOVE    R1, 1
                CMP     @TS_WPOS[R12], @TS_WEND[R12]
        ?!Z     RET
tc_flush_done
                CLR     R1
                TST     @TS_KUPD[R12]
        ?Z      RET
                CLR     @TS_KUPD[R12]
                ADD     R1, @TS_WB[R12], TC_WBODY  ; KeyUpdate, update_not_requested
                MOVE    @R1++, HS_KU
                CLR     @R1++
                CLR     @R1++
                MOVE    @R1++, 1
                CLR     @R1
                MOVE    R3, 5
                MOVE    R4, CT_HS
                CALL    tc_seal
                ADD     R1, R12, TS_WSEC  ; then the client's next secret
                MOVE    R2, R1
                CALL    tc_update
                MOVE    R1, TS_WDIR
                MOVE    R2, TS_WSEC
                CALL    tc_set
                JMP     tc_flush

; tc_plain: the R3 bytes at TS_WBUF's byte TC_WBODY made a record of the
; type R4, not encrypted, with the header before them, 0x0301 its version
; for the ClientHello and 0x0303 for an alert. Uses R1-R4.
tc_plain
                ADD     R1, @TS_WB[R12], TC_WHDR
                MOVE    @R1++, R4
                MOVE    @R1++, 3
                MOVE    R2, 3
                CMP     R4, CT_HS
        ?Z      MOVE    R2, 1
                MOVE    @R1++, R2
                SHR     R2, R3, 8
                MOVE    @R1++, R2
                MOVE    @R1, R3
                MOVE    @TS_WPOS[R12], TC_WHDR
                ADD     @TS_WEND[R12], R3, TC_WBODY
                RET

; tc_seal: the R3 bytes at TS_WBUF's byte TC_WBODY sealed as a record of
; TLS 1.3 of the type R4, with the keys of TS_WDIR: the type after them,
; the tag after it, and the header before them, which TS_WPOS and TS_WEND
; then name. Uses R1-R6.
tc_seal
                PUSH    R7
                ADD     R1, @TS_WB[R12], TC_WBODY
                ADD     R1, R1, R3
                MOVE    @R1, R4         ; the type, after the text
                ADD     R7, R3, 1       ; the bytes to seal
                MOVE    R1, TS_AAD      ; the header, the extra data
                CALL    tc_sb
                MOVE    R2, R1
                MOVE    @R2++, CT_APP
                MOVE    @R2++, 3
                MOVE    @R2++, 3
                ADD     R3, R7, 16
                SHR     R4, R3, 8
                MOVE    @R2++, R4
                MOVE    @R2, R3
                ADD     R2, @TS_WB[R12], TC_WHDR
                MOVE    R3, 5
:
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, TS_WDIR
                CALL    tc_nonce
                ADD     @TS_AE+AE_KEY[R12], R12, TS_WDIR+D_KEY
                ADD     @TS_AE+AE_AAD[R12], R12, TS_AAD
                ADD     @TS_AE+AE_BUF[R12], R12, TS_WBUF+TC_WBODYW
                MOVE    @TS_AE+AE_LEN[R12], R7
                CLR     R2
                CALL    tc_aead
                MOVE    R1, TS_TAG      ; the tag, after the type
                CALL    tc_sb
                ADD     R2, @TS_WB[R12], TC_WBODY
                ADD     R2, R2, R7
                MOVE    R3, 16
:
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, TS_WDIR
                CALL    tc_seq
                MOVE    @TS_WPOS[R12], TC_WHDR
                ADD     @TS_WEND[R12], R7, TC_WBODY+16
                POP     R7
                RET

; tc_aead: the AEAD of the block TS_AE, whose key, buffer, length, and
; extra data are set, with the nonce TS_NONCE, the extra data's 5 bytes,
; and the tag TS_TAG: to seal for R2 0, and to open for R2 1. R1 = 0, or
; MON_E_TLSTAG. Uses R1-R6.
tc_aead
                ADD     @TS_AE+AE_NONCE[R12], R12, TS_NONCE
                MOVE    @TS_AE+AE_AADLEN[R12], 5
                ADD     @TS_AE+AE_TAG[R12], R12, TS_TAG
                ADD     R1, R12, TS_AE
                JMP     ae_run

; tc_nonce: TS_NONCE = the IV of the direction at the plain address R1,
; XOR its sequence number, 64 bits big-endian at the end. Uses R1-R6.
tc_nonce
                MOVE    R3, R1
                MOVE    @TS_NONCE[R12], @D_IV[R3]
                MOVE    R2, @D_SEQ[R3]
                CALL    bswap
                XOR     @TS_NONCE+1[R12], @D_IV+1[R3], R2
                MOVE    R2, @D_SEQ+1[R3]
                CALL    bswap
                XOR     @TS_NONCE+2[R12], @D_IV+2[R3], R2
                RET

; tc_seq: the sequence number of the direction at R1 counted. Uses no
; register.
tc_seq
                ADD[M]  @D_SEQ+1[R1], @D_SEQ+1[R1], 1
        ?C      ADD     @D_SEQ[R1], @D_SEQ[R1], 1
                RET

; tc_alert: the alert R1, a warning for close_notify and else fatal, sent
; at best effort, when the record before it is sent: encrypted once the
; ServerHello came, and else in the clear. Uses R1-R6.
tc_alert
                PUSH    R7
                MOVE    R7, R1
                CALL    tc_flush
                TST     R1
        ?!Z     JMP     :++
                ADD     R1, @TS_WB[R12], TC_WBODY
                MOVE    R2, 2
                TST     R7
        ?Z      MOVE    R2, 1
                MOVE    @R1++, R2
                MOVE    @R1, R7
                MOVE    R3, 2
                MOVE    R4, CT_ALERT
                CMP     @TS_PHASE[R12], P_SH
        ?Z      JMPR    :+
                CALL    tc_seal
                CALL    tc_flush
                JMPR    :++
:
                CALL    tc_plain
                CALL    tc_flush
:
                POP     R7
                RET

; tc_get: more of the record that comes in, as much as tcp_recv gives:
; its header to TS_RHDR, and its body to TS_RBUF from TS_RAT, the first
; word after the handshake's bytes that wait there. R1 = 1 once the
; record is whole, 0 while it is not, or an error: MON_E_TEOF at the end
; of the connection between records, MON_E_TLSPROTO in a record or for
; one too long, or that of tcp_recv. Uses R1-R6.
tc_get
                MOVE    R4, @TS_RGOT[R12]
                CMP     R4, 5
        ?!C     JMP     tc_get_body
                MOVE    R1, TS_RHDR     ; the header
                CALL    tc_sb
                ADD     R2, R1, R4
                SUB     R3, 5, R4
                MOVE    R1, @TS_HANDLE[R12]
                CALL    TCP_RECV
                TST     R1
        ?N      JMP     tc_get_err
        ?Z      RET
                ADD     @TS_RGOT[R12], @TS_RGOT[R12], R1
                CMP     @TS_RGOT[R12], 5
        ?!Z     JMPR    tc_get
                MOVE    R1, TS_RHDR     ; the body's length, which TS_RBUF takes
                CALL    tc_sb
                ADD     R1, R1, 3
                MOVE    R2, @R1++
                SHL     R2, R2, 8
                OR      R2, R2, @R1
                MOVE    @TS_RLEN[R12], R2
                CMP     R2, TC_MAXREC+1
        ?!C     JMP     tc_get_long
                ADD     R1, @TS_HPEND[R12], 3
                AND     R1, R1, 0xFFFFFFFC
                MOVE    @TS_RAT[R12], R1
                ADD     R1, R1, R2
                CMP     R1, TC_RBYTES+1
        ?!C     JMP     tc_get_long
                MOVE    R4, 5
tc_get_body
                SUB     R3, R4, 5       ; the body's bytes in,
                SUB[M]  R3, @TS_RLEN[R12], R3  ; and to come
        ?Z      JMP     tc_get_whole
                ADD     R2, @TS_RAT[R12], @TS_RB[R12]
                ADD     R2, R2, R4
                SUB     R2, R2, 5
                MOVE    R1, @TS_HANDLE[R12]
                CALL    TCP_RECV
                TST     R1
        ?N      JMP     tc_get_err
        ?Z      RET
                ADD     @TS_RGOT[R12], @TS_RGOT[R12], R1
                MOVE    R4, @TS_RGOT[R12]
                JMPR    tc_get_body
tc_get_whole
                CLR     @TS_RGOT[R12]
                MOVE    R1, 1
                RET
tc_get_err
                CMP     R1, MON_E_TEOF
        ?!Z     RET
                TST     @TS_RGOT[R12]   ; in a record
        ?!Z     JMP     tc_decode
                RET
tc_get_long
                MOVE    R1, A_OVERFLOW
                JMP     tc_bad

; tc_rec: the record of tc_get opened: an encrypted one's tag checked, its
; text decrypted, and its type found before the zeros of its end, and its
; text moved to TS_HPEND, after the handshake's bytes that wait. A
; ChangeCipherSpec of the handshake is passed over. R1 = 0, with the
; text's type in TS_RTYPE and its bytes in TS_RLEN, or an error. Uses
; R1-R6.
tc_rec
                MOVE    R1, TS_RHDR
                CALL    tc_sb
                MOVE    R2, @R1
                MOVE    @TS_RTYPE[R12], R2
                CMP     R2, CT_CCS
        ?Z      JMP     tc_rec_ccs
                CMP     @TS_PHASE[R12], P_SH
        ?Z      JMP     tc_rec_plain
                CMP     R2, CT_APP
        ?!Z     JMP     tc_unexp
                MOVE    R3, @TS_RLEN[R12]
                CMP     R3, 17
        ?C      JMP     tc_decode
                ADD     R2, @TS_RAT[R12], R3  ; the tag to TS_TAG
                SUB     R2, R2, 16
                ADD     R2, R2, @TS_RB[R12]
                MOVE    R1, TS_TAG
                CALL    tc_sb
                MOVE    R3, 16
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, TS_RDIR
                CALL    tc_nonce
                ADD     @TS_AE+AE_KEY[R12], R12, TS_RDIR+D_KEY
                ADD     @TS_AE+AE_AAD[R12], R12, TS_RHDR
                MOVE    R1, @TS_RAT[R12]
                SHR     R1, R1, 2
                ADD     R1, R1, R12
                ADD     @TS_AE+AE_BUF[R12], R1, TS_RBUF
                SUB     @TS_AE+AE_LEN[R12], @TS_RLEN[R12], 16
                MOVE    R2, 1
                CALL    tc_aead
                TST     R1
        ?!Z     RET
                ADD     R1, R12, TS_RDIR
                CALL    tc_seq
                SUB     R4, @TS_RLEN[R12], 16  ; the type, the last byte not 0
                ADD     R1, @TS_RAT[R12], R4
                ADD     R1, R1, @TS_RB[R12]
:
                SUB[M]  R4, R4, 1
        ?C      JMP     tc_unexp
                SUB     R1, R1, 1
                MOVE[M] R2, @R1
        ?Z      JMPR    :-
                MOVE    @TS_RTYPE[R12], R2
                MOVE    @TS_RLEN[R12], R4
                CMP     R4, TC_MAXTEXT+1
        ?!C     JMP     tc_get_long
                JMPR    tc_rec_move
tc_rec_plain
                CMP     @TS_RLEN[R12], TC_MAXTEXT+1
        ?!C     JMP     tc_get_long
                CMP     R2, CT_HS
        ?Z      JMPR    tc_rec_move
                CMP     R2, CT_ALERT
        ?!Z     JMP     tc_unexp
tc_rec_move
                MOVE    R1, @TS_HPEND[R12]  ; the text, after the bytes that wait
                SUB[M]  R3, @TS_RAT[R12], R1
        ?Z      JMPR    :++
                ADD     R1, R1, @TS_RB[R12]
                ADD     R2, R1, R3
                MOVE[M] R3, @TS_RLEN[R12]
        ?Z      JMPR    :++
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
:
                MOVE    @TS_RAT[R12], @TS_HPEND[R12]
                CLR     R1
                RET
tc_rec_ccs
                CMP     @TS_PHASE[R12], P_DONE  ; in the handshake alone,
        ?Z      JMP     tc_unexp
                CMP     @TS_RLEN[R12], 1  ; one byte 1
        ?!Z     JMP     tc_unexp
                ADD     R1, @TS_RAT[R12], @TS_RB[R12]
                CMP     @R1, 1
        ?!Z     JMP     tc_unexp
                CLR     @TS_RLEN[R12]
                CLR     R1
                RET

; tc_take: a whole record of tc_get, opened and taken: the handshake's
; messages, an alert, or the application's data, which then waits in
; TS_RBUF for tls_recv. R1 = 0, or an error. Uses R1-R6, and R7-R11 across
; the calls, saved.
tc_take
                CALL    tc_rec
                TST     R1
        ?!Z     RET
                MOVE    R2, @TS_RTYPE[R12]
                CMP     R2, CT_CCS
        ?Z      RET
                CMP     R2, CT_HS
        ?Z      JMP     tc_hs
                TST     @TS_HPEND[R12]  ; but a message waits for more
        ?!Z     JMP     tc_unexp
                CMP     R2, CT_ALERT
        ?Z      JMPR    tc_alerted
                CMP     @TS_PHASE[R12], P_DONE  ; the application's data
        ?!Z     JMP     tc_unexp
                CLR     @TS_APOS[R12]
                MOVE    @TS_ALEN[R12], @TS_RLEN[R12]
                RET
tc_alerted
                CMP     @TS_RLEN[R12], 2
        ?!Z     JMP     tc_decode
                ADD     R1, @TS_RB[R12], 1
                MOVE[M] R2, @R1         ; the alert's number
        ?Z      JMPR    :+
                CLR     R1
                CMP     R2, A_CANCELED  ; a warning that close_notify follows
        ?Z      RET
                MOVE    @TS_ALERT[R12], R2
                MOVE    R1, MON_E_TLSALERT
                JMP     tc_die
:
                MOVE    @TS_EOF[R12], 1  ; close_notify
                CLR     R1
                RET

; tc_hs: the handshake's text of the record taken, after the bytes of a
; message that wait: each whole message taken, by tc_msg, and the bytes of
; a message that is not, moved to TS_RBUF's start for the next record. A
; message that changes the keys ends its record. R1 = 0, or an error.
; Uses R1-R11, R7-R11 saved.
tc_hs
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                ADD     R10, @TS_HPEND[R12], @TS_RLEN[R12]  ; the bytes in all
                CLR     R11             ; and the next message's first byte
                CLR     @TS_KEYCHG[R12]
tc_hs_next
                SUB     R1, R10, R11
                CMP     R1, 4
        ?C      JMP     tc_hs_rest
                ADD     R8, @TS_RB[R12], R11
                MOVE    R7, @R8++       ; the message's type
                MOVE    R3, @R8++       ; and length
                SHL     R3, R3, 8
                OR      R3, R3, @R8++
                SHL     R3, R3, 8
                OR      R3, R3, @R8++
                SUB     R1, R1, 4
                CMP     R1, R3
        ?C      JMP     tc_hs_part
                TST     @TS_KEYCHG[R12]
        ?!Z     JMP     tc_hs_unexp
                MOVE    @TS_MPOS[R12], R11
                MOVE    @TS_MLEN[R12], R3
                ADD     R11, R11, R3
                ADD     R11, R11, 4
                MOVE    R9, R3
                CALL    tc_msg
                TST     R1
        ?Z      JMPR    tc_hs_next
                JMP     tc_hs_end
tc_hs_part
                ADD     R3, R3, 4       ; a message that TS_RBUF cannot hold
                CMP     R3, TC_RBYTES-3
        ?!C     JMP     tc_hs_long
tc_hs_rest
                SUB[M]  R3, R10, R11    ; the bytes of a message not whole
                MOVE    @TS_HPEND[R12], R3
        ?Z      JMP     tc_hs_ok
                TST     @TS_KEYCHG[R12]
        ?!Z     JMP     tc_hs_unexp
                TST     R11
        ?Z      JMP     tc_hs_ok
                ADD     R1, @TS_RB[R12], R11
                MOVE    R2, @TS_RB[R12]
:
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
tc_hs_ok
                CLR     R1
                JMP     tc_hs_end
tc_hs_long
                CALL    tc_get_long
                JMP     tc_hs_end
tc_hs_unexp
                CALL    tc_unexp
tc_hs_end
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; tc_msg: the handshake's message of the type R7, whose body is the R9
; bytes at the byte address R8, at TS_MPOS of TS_RBUF, taken in the phase
; TS_PHASE, and added to the transcript, but after the handshake. R1 = 0,
; or an error. Uses R1-R9, and keeps R10 and R11.
tc_msg
                MOVE    R1, @TS_PHASE[R12]
                CMP     R1, P_DONE
        ?Z      JMP     tc_post
                CMP     R1, P_FIN
        ?Z      JMP     tc_fin
                CALL    tc_hash_msg
                MOVE    R1, @TS_PHASE[R12]
                CMP     R1, P_SH
        ?Z      JMP     tc_sh
                CMP     R1, P_EE
        ?Z      JMPR    tc_ee
                CMP     R1, P_CERT
        ?Z      JMP     tc_cert
                JMP     tc_cv           ; P_CV
tc_ee
                CMP     R7, HS_EE       ; EncryptedExtensions, passed over
        ?!Z     JMP     tc_unexp
                MOVE    @TS_PHASE[R12], P_CERT
                CLR     R1
                RET

; The certificates (doc/TLS.md, "The certificates"). From the Certificate
; to the CertificateVerify, the client keeps its scratch in TS_WBUF, free
; then, as the server answered every byte of the ClientHello: the records
; of up to X_MAX certificates sent, that of a root from the card, a
; control block of rsa_verify or ecdsa_verify, a copy of the leaf's key,
; and a hash. Their workspace is the last RW_WORDS of the TLS area, which
; tc_room leaves
; free of the record's bytes, and the free words of TS_RBUF between them
; hold the path of a root on the card, a folder's entry, and the root.
X_MAX           .EQU    4               ; the certificates sent that the client reads,
X_STEPS         .EQU    4               ; and the most of them on the way to a root
X_NCERT         .EQU    TS_WBUF+0       ; the certificates read,
X_CUR           .EQU    TS_WBUF+1       ; the record of the one checked,
X_STEP          .EQU    TS_WBUF+2       ; the steps on the way,
X_IDX           .EQU    TS_WBUF+3       ; the entry of NICE/ROOTS to read next,
X_FREE          .EQU    TS_WBUF+4       ; the free words of TS_RBUF,
X_LIM           .EQU    TS_WBUF+5       ; and the bytes of a root that they hold,
X_ERR           .EQU    TS_WBUF+6       ; 0, or the first error of a root that did not sign
X_PASS          .EQU    TS_WBUF+7       ; 1 in the pass with the card's roots
X_REC           .EQU    TS_WBUF+8       ; X_MAX records of C_WORDS,
X_AREC          .EQU    X_REC+X_MAX*C_WORDS  ; one for a root of the card,
X_RV            .EQU    X_AREC+C_WORDS  ; the control block,
X_KNLEN         .EQU    X_RV+RV_WORDS   ; and the leaf's key: the bytes of its modulus,
X_KELEN         .EQU    X_KNLEN+1       ; and of its exponent,
X_KE            .EQU    X_KNLEN+2       ; its exponent,
X_KN            .EQU    X_KNLEN+3       ; and its modulus, or its point, up to RSA_MAXK words,
X_HASH          .EQU    X_KN+RSA_MAXK   ; 12: a hash of SHA-256 or SHA-384,
X_HK            .EQU    X_HASH+12       ; and its kind, 0 for SHA-256 and 1 for SHA-384,
X_RK            .EQU    X_HK+1          ; and RSA's kind of RV_KIND
X_END           .EQU    X_RK+1          ; 262, of the 264 words of TS_WBUF
X_PATH          .EQU    0               ; the words at X_FREE: a path,
X_DIR           .EQU    20              ; an entry of a folder,
X_FILE          .EQU    24              ; and the root
X_WORK          .EQU    TLS_WORDS-RW_WORDS
A_BADCERT       .EQU    42              ; the alerts of the certificates
A_UNSUPCERT     .EQU    43
A_EXPIRED       .EQU    45
A_UNKNOWNCA     .EQU    48

; tc_cert: the Certificate, as tc_msg takes it: up to X_MAX certificates
; read, the leaf's key, name, and dates checked, and the way from it to a
; root, one of the image, tc_roots, or of the card's folder NICE/ROOTS,
; each signature checked. The card is read only when the way through the
; certificates sent finds no root of the image, as when a cross-signed
; root sent leads past the card's own. Then TS_T = the hash of the transcript, of the
; CertificateVerify. R1 = 0, or an error, with the alert in TS_ALERT.
; Uses R1-R9, and moves the bytes of TS_RBUF, with R8, R10, and R11.
tc_cert
                CMP     R7, HS_CERT     ; and no CertificateRequest
        ?!Z     JMP     tc_unexp
                CMP     @TS_WPOS[R12], @TS_WEND[R12]
        ?!Z     JMP     tc_unexp
                CALL    tc_room
                TST     R1
        ?!Z     RET
                PUSH    R10
                PUSH    R11
                CMP     R9, 4
        ?C      JMP     tc_cert_decode
                ADD     R7, R8, R9      ; the message's end
                MOVE[M] R1, @R8++       ; an empty context
        ?!Z     JMP     tc_cert_decode
                CALL    tc_get24        ; the list, all of the message, not empty
                TST     R1
        ?Z      JMP     tc_cert_decode
                ADD     R1, R1, R8
                CMP     R1, R7
        ?!Z     JMP     tc_cert_decode
                CLR     @X_NCERT[R12]
                ADD     R10, R12, X_REC
tc_cert_next
                CMP     R8, R7
        ?Z      JMP     tc_cert_leaf
                ADD     R1, R8, 5       ; an entry: its data,
                CMP     R7, R1
        ?C      JMP     tc_cert_decode
                CALL    tc_get24
                MOVE[M] R9, R1
        ?Z      JMP     tc_cert_decode
                ADD     R1, R8, R9
                ADD     R1, R1, 2
                CMP     R7, R1
        ?C      JMP     tc_cert_decode
                CMP     @X_NCERT[R12], X_MAX
        ?!C     JMPR    :+
                MOVE    R11, R10        ; read into the next record
                CALL    x5_parse
                MOVE    R2, A_BADCERT
                TST     R1
        ?!Z     JMP     tc_cert_fail
                ADD     R10, R10, C_WORDS
                ADD     @X_NCERT[R12], @X_NCERT[R12], 1
:
                ADD     R8, R8, R9      ; and its extensions, passed over
                CALL    tc_get16
                ADD     R8, R8, R1
                CMP     R7, R8
        ?C      JMP     tc_cert_decode
                JMP     tc_cert_next
tc_cert_leaf
                ADD     R11, R12, X_REC  ; the leaf: a key of up to RSA_MAXK words,
                MOVE    R1, MON_E_TLSCERT
                MOVE    R2, A_UNSUPCERT
                MOVE    R8, @C_N[R11]
                MOVE[M] R9, @C_NLEN[R11]
        ?Z      JMP     tc_cert_fail
:
                CMP     @R8, 0
        ?!Z     JMPR    :+
                ADD     R8, R8, 1
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
                JMP     tc_cert_fail
:
                CMP     R9, 4*RSA_MAXK+1
        ?!C     JMP     tc_cert_fail
                MOVE    R2, A_BADCERT   ; for signatures,
                MOVE    R3, @C_KU[R11]
                CMP     R3, KU_NONE
        ?Z      JMPR    :+
                AND[M]  R0, R3, KU_SIGN
        ?Z      JMP     tc_cert_fail
:
                MOVE    R3, @C_CA[R11]  ; and for a server,
                AND[M]  R0, R3, CA_NOSRV
        ?!Z     JMP     tc_cert_fail
                MOVE    @X_KNLEN[R12], R9  ; copied for the CertificateVerify,
                MOVE    R1, X_KN
                CALL    tc_sb
:
                MOVE    @R1++, @R8++
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
                MOVE    R8, @C_E[R11]
                MOVE    R9, @C_ELEN[R11]  ; none for an EC key
                MOVE    @X_KELEN[R12], R9
                CLR     @X_KE[R12]
                MOVE    R1, X_KE
                CALL    tc_sb
                TST     R9
        ?Z      JMPR    :++
:
                MOVE    @R1++, @R8++
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
:
                MOVE    R2, @TS_HOST[R12]  ; the host's name,
                CALL    x5_name
                MOVE    R2, A_BADCERT
                TST     R1
        ?!Z     JMP     tc_cert_fail
                CALL    tc_dates        ; and its dates
                MOVE    R2, A_EXPIRED
                TST     R1
        ?!Z     JMP     tc_cert_fail
                CLR     @X_ERR[R12]     ; then the way to a root, at each step
                CLR     @X_PASS[R12]    ; a root of the image, or a certificate
tc_cert_pass                            ; sent, and in a second pass, made when
                ADD     @X_CUR[R12], R12, X_REC  ; the first finds none, a root
                CLR     @X_STEP[R12]    ; of the card before those sent
tc_cert_way
                CALL    tc_anchor
                TST     R1
        ?Z      JMP     tc_cert_done
                TST     @X_PASS[R12]
        ?Z      JMPR    :+
                CALL    tc_card
                TST     R1
        ?Z      JMP     tc_cert_done
:
                CALL    tc_sent
                TST     R1
        ?!Z     JMPR    :+
                ADD     @X_STEP[R12], @X_STEP[R12], 1
                CMP     @X_STEP[R12], X_STEPS
        ?C      JMP     tc_cert_way
:
                TST     @X_PASS[R12]
        ?!Z     JMPR    tc_cert_noroot
                MOVE    @X_PASS[R12], 1
                JMP     tc_cert_pass
tc_cert_noroot
                MOVE    R1, MON_E_TLSROOT  ; else the first error of a root found
                MOVE    R2, A_UNKNOWNCA
                MOVE[M] R3, @X_ERR[R12]
        ?Z      JMP     tc_cert_fail
                MOVE    R1, R3
                MOVE    R2, A_BADCERT
                CMP     R1, MON_E_TLSDATE
        ?Z      MOVE    R2, A_EXPIRED
                JMP     tc_cert_fail
tc_cert_done
                CALL    tc_snap
                MOVE    @TS_PHASE[R12], P_CV
                CLR     R1
                POP     R11
                POP     R10
                RET
tc_cert_decode
                POP     R11
                POP     R10
                JMP     tc_decode
; tc_cert_fail: the error R1 of the certificates, with the alert R2
tc_cert_fail
                MOVE    @TS_ALERT[R12], R2
                POP     R11
                POP     R10
                RET

; tc_cv: the CertificateVerify, as tc_msg takes it, of the leaf's key,
; over the hash TS_T of tc_cert, with a scheme of the ClientHello that
; fits the key: rsa_pss_rsae_sha256 for RSA, and ecdsa_secp256r1_sha256 or
; ecdsa_secp384r1_sha384 for EC, by its curve. R1 = 0, or an error. Uses
; R1-R9, and moves the bytes of TS_RBUF, with R8, R10, and R11.
tc_cv
                CMP     R7, HS_CV
        ?!Z     JMP     tc_unexp
                CALL    tc_room
                TST     R1
        ?!Z     RET
                CMP     R9, 4
        ?C      JMP     tc_decode
                CALL    tc_get16
                MOVE    R7, R1          ; the scheme
                CALL    tc_get16
                ADD     R2, R1, 4
                CMP     R2, R9
        ?!Z     JMP     tc_decode
                MOVE    R9, R1          ; R8 and R9 the signature
                CLR     @X_HK[R12]
                MOVE    @X_RK[R12], 1
                TST     @X_KELEN[R12]
        ?Z      JMPR    :+
                CMP     R7, 0x0804      ; RSA,
        ?!Z     JMP     tc_illegal
                JMPR    :+++
:
                CMP     R7, 0x0403      ; or EC
        ?!Z     JMPR    :+
                CMP     @X_KNLEN[R12], 65
        ?!Z     JMP     tc_illegal
                JMPR    :++
:
                CMP     R7, 0x0503
        ?!Z     JMP     tc_illegal
                CMP     @X_KNLEN[R12], 97
        ?!Z     JMP     tc_illegal
                MOVE    @X_HK[R12], 1
:
                CALL    tc_hinit        ; the hash of what it signs
                MOVE    R2, TEXT_B+4*tc_cvtext
                MOVE    R3, 98
                CALL    tc_hadd
                MOVE    R1, TS_T
                CALL    tc_sb
                MOVE    R2, R1
                MOVE    R3, 32
                CALL    tc_hadd
                CALL    tc_hend
                MOVE    R1, X_KN
                CALL    tc_sb
                MOVE    R2, @X_KNLEN[R12]
                MOVE    R6, R1
                MOVE    R1, X_KE
                CALL    tc_sb
                MOVE    R3, R1
                MOVE    R1, R6
                MOVE    R4, @X_KELEN[R12]
                MOVE    R5, R8
                MOVE    R6, R9
                CALL    tc_check
                TST     R1
        ?Z      MOVE    @TS_PHASE[R12], P_FIN
        ?Z      RET
                MOVE    @TS_ALERT[R12], A_DECRYPT
                MOVE    R1, MON_E_TLSSIG
                RET

; tc_room: the bytes of TS_RBUF from the message taken, at TS_MPOS, to
; R10, moved to its start, R8, R10, and R11 with them, so that the last
; RW_WORDS of the TLS area are free for rsa_verify, and X_FILE words more
; below them. X_FREE = the free words after the bytes, X_LIM = the bytes
; of a root that they hold. R1 = 0, or MON_E_TLSCERT, with A_BADCERT in
; TS_ALERT, when the bytes are too many. Uses R1-R3.
tc_room
                MOVE[M] R3, @TS_MPOS[R12]
        ?Z      JMPR    :++
                SUB     R8, R8, R3
                SUB     R10, R10, R3
                SUB     R11, R11, R3
                CLR     @TS_MPOS[R12]
                MOVE    R1, @TS_RB[R12]
                ADD     R2, R1, R3
                MOVE[M] R3, R10
        ?Z      JMPR    :++
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
:
                ADD     R1, R10, 3
                SHR     R1, R1, 2
                ADD     R1, R1, R12
                ADD     R1, R1, TS_RBUF
                MOVE    @X_FREE[R12], R1
                ADD     R2, R12, X_WORK-X_FILE
                SUB[M]  R2, R2, R1
        ?N      JMPR    :+
                SHL     @X_LIM[R12], R2, 2
                CLR     R1
                RET
:
                MOVE    @TS_ALERT[R12], A_BADCERT
                MOVE    R1, MON_E_TLSCERT
                RET

; tc_get24: R1 = the 24 bits big-endian at the byte address R8, which
; moves past them. Uses R1.
tc_get24
                MOVE    R1, @R8++
                SHL     R1, R1, 8
                OR      R1, R1, @R8++
                SHL     R1, R1, 8
                OR      R1, R1, @R8++
                RET

; tc_dates: R1 = 0 when the clock is in the validity of the record at
; R11, but X5_NOW_MARGIN, else MON_E_TLSDATE. Uses R1-R3.
tc_dates
                MOVE    R1, @CLOCK_USEC  ; the snapshot of the seconds
                MOVE    R2, @CLOCK_SEC_LO
                ADD     R3, R2, X5_NOW_MARGIN
                CMP     R3, @C_NB[R11]
        ?C      JMPR    :+
                SUB[M]  R3, R2, X5_NOW_MARGIN
        ?C      CLR     R3
                CMP     @C_NA[R11], R3
        ?C      JMPR    :+
                CLR     R1
                RET
:
                MOVE    R1, MON_E_TLSDATE
                RET

; tc_check: R1 = 0 when the signature of R5 its byte address and R6 its
; bytes fits the hash X_HASH, of the kind X_HK, and the key of R1 the
; byte address of its modulus or its point, R2 their bytes, R3 the byte
; address of its exponent, and R4 its bytes, 0 for an EC key, else
; MON_E_TLSSIG. RSA's kind is X_RK. Uses R1-R6.
tc_check
                TST     R4
        ?Z      JMPR    tc_check_ec
                MOVE    @X_RV+RV_N[R12], R1
                MOVE    @X_RV+RV_NLEN[R12], R2
                MOVE    @X_RV+RV_E[R12], R3
                MOVE    @X_RV+RV_ELEN[R12], R4
                MOVE    @X_RV+RV_SIG[R12], R5
                MOVE    @X_RV+RV_SIGLEN[R12], R6
                MOVE    @X_RV+RV_KIND[R12], @X_RK[R12]
                ADD     @X_RV+RV_HASH[R12], R12, X_HASH
                ADD     @X_RV+RV_WORK[R12], R12, X_WORK
                ADD     R1, R12, X_RV
                CALL    t_rsa
                JMPR    :+
tc_check_ec
                MOVE    R3, 256         ; the curve of the point's bytes
                CMP     R2, 65
        ?!Z     MOVE    R3, 384
                MOVE    @X_RV+EV_CURVE[R12], R3
                MOVE    @X_RV+EV_KEY[R12], R1
                MOVE    @X_RV+EV_KEYLEN[R12], R2
                MOVE    @X_RV+EV_SIG[R12], R5
                MOVE    @X_RV+EV_SIGLEN[R12], R6
                ADD     @X_RV+EV_HASH[R12], R12, X_HASH
                MOVE    R1, 32
                TST     @X_HK[R12]
        ?!Z     MOVE    R1, 48
                MOVE    @X_RV+EV_HLEN[R12], R1
                ADD     @X_RV+EV_WORK[R12], R12, X_WORK
                ADD     R1, R12, X_RV
                CALL    t_ec
:
                TST     R1
        ?!Z     MOVE    R1, MON_E_TLSSIG
                RET

; tc_hinit, tc_hadd, and tc_hend: the hash of the kind X_HK, 0 for
; SHA-256 and 1 for SHA-384, in TS_KDF: started, the R3 bytes at the byte
; address R2 added, and ended into X_HASH. Use R1-R6.
tc_hinit
                ADD     R1, R12, TS_KDF
                TST     @X_HK[R12]
        ?Z      JMP     sha_init
                JMP     sha5_init
tc_hadd
                ADD     R1, R12, TS_KDF
                TST     @X_HK[R12]
        ?Z      JMP     sha_add
                JMP     sha5_add
tc_hend
                ADD     R1, R12, TS_KDF
                ADD     R2, R12, X_HASH
                TST     @X_HK[R12]
        ?Z      JMP     sha_end
                JMP     sha5_end

; tc_sig: R1 = 0 when the signature of the certificate X_CUR fits the key
; of R1 the byte address of its modulus or its point, R2 their bytes, R3
; the byte address of its exponent, and R4 its bytes, 0 for an EC key,
; else MON_E_TLSSIG: the hash of its tbsCertificate, SHA-256 or SHA-384,
; with RSA, PKCS#1 v1.5, or ECDSA, as its algorithm says, which must fit
; the key. Uses R1-R6.
tc_sig
                PUSH    R1
                PUSH    R2
                PUSH    R3
                PUSH    R4
                MOVE    R5, @X_CUR[R12]
                MOVE    R1, @C_SALG[R5]  ; RSA's 1 and 2, or ECDSA's 3 and 4,
                SUB     R1, R1, 1
                CMP     R1, 4
        ?!C     JMPR    tc_sig_no
                SHR     R2, R1, 1       ; which fit the key, R2 1 for EC,
                TST     R4              ; and R4 0 for an EC key
        ?Z      XOR     R2, R2, 1
                TST     R2
        ?!Z     JMPR    tc_sig_no
                AND     R1, R1, 1       ; SHA-256 or SHA-384,
                MOVE    @X_HK[R12], R1
                SHL     R1, R1, 1       ; PKCS#1 v1.5's kind 0 or 2
                MOVE    @X_RK[R12], R1
                CALL    tc_hinit
                MOVE    R5, @X_CUR[R12]
                MOVE    R2, @C_TBS[R5]
                MOVE    R3, @C_TBSLEN[R5]
                CALL    tc_hadd
                CALL    tc_hend
                MOVE    R5, @X_CUR[R12]
                MOVE    R6, @C_SIGLEN[R5]
                MOVE    R5, @C_SIG[R5]
                POP     R4
                POP     R3
                POP     R2
                POP     R1
                JMP     tc_check
tc_sig_no
                ADD     SP, SP, 4
                MOVE    R1, MON_E_TLSSIG
                RET

; tc_same: R1 = 0 when the R4 bytes at the byte address R3 are those at
; R5, else 1. Uses R1-R5.
tc_same
                TST     R4
        ?Z      JMPR    :++
:
                CMP     @R3++, @R5++
        ?!Z     JMPR    :++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
:
                CLR     R1
                RET
:
                MOVE    R1, 1
                RET

; tc_issuer: R1 = 0 when the R2 bytes of the name at the byte address R3
; are the issuer of X_CUR, else 1. Uses R1-R5.
tc_issuer
                MOVE    R5, @X_CUR[R12]
                CMP     R2, @C_ISSLEN[R5]
        ?!Z     JMPR    :+
                MOVE    R4, R2
                MOVE    R5, @C_ISS[R5]
                JMPR    tc_same
:
                MOVE    R1, 1
                RET

; tc_anchor: the roots of the image, tc_roots, whose subject is the issuer
; of X_CUR and whose validity has not ended. R1 = 0 when one signed it,
; else 1, and tc_err of a root that did not. Uses R1-R9.
tc_anchor
                MOVE    R7, tc_roots
                MOVE    R9, @R7++       ; the roots
tc_anchor_next
                SUB[M]  R9, R9, 1
        ?N      JMP     tc_none
                MOVE    R1, @R7         ; the words of the next one, after
                CALL    tc_w            ; its 4, its name, its modulus,
                ADD     R8, R7, 4
                ADD     R8, R8, R1
                MOVE    R6, R8
                MOVE    R1, @1[R7]
                CALL    tc_w
                ADD     R8, R8, R1
                PUSH    R8
                MOVE    R1, @2[R7]      ; and its exponent
                CALL    tc_w
                ADD     R8, R8, R1
                PUSH    R6
                MOVE    R2, @R7         ; its name
                ADD     R3, R7, 4
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
                CALL    tc_issuer
                POP     R6
                POP     R3
                TST     R1
        ?!Z     JMPR    tc_anchor_skip
                MOVE    R1, @CLOCK_USEC  ; its end
                MOVE    R2, @CLOCK_SEC_LO
                SUB[M]  R2, R2, X5_NOW_MARGIN
        ?C      CLR     R2
                CMP     @3[R7], R2
                MOVE    R1, MON_E_TLSDATE
        ?C      JMPR    tc_anchor_bad
                SHL     R1, R6, 2       ; and its key
                ADD     R1, R1, TEXT_B
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
                MOVE    R2, @1[R7]
                MOVE    R4, @2[R7]
                CALL    tc_sig
                TST     R1
        ?Z      RET
tc_anchor_bad
                CALL    tc_err
tc_anchor_skip
                MOVE    R7, R8
                JMP     tc_anchor_next

; tc_none: R1 = 1, for none. Uses R1.
tc_none
                MOVE    R1, 1
                RET

; tc_err: X_ERR = the error R1, unless it has one. Uses no register.
tc_err
                TST     @X_ERR[R12]
        ?Z      MOVE    @X_ERR[R12], R1
                RET

; tc_w: R1 = the words of R1 bytes. Uses R1.
tc_w
                ADD     R1, R1, 3
                SHR     R1, R1, 2
                RET

; tc_sent: the certificates sent whose subject is the issuer of X_CUR, of
; a CA, with a key, keyCertSign if they have a keyUsage, serverAuth or
; anyExtendedKeyUsage if they have an extendedKeyUsage, and in their
; validity. R1 = 0 when one signed it, which becomes X_CUR, else 1, and
; tc_err of one that did not, and MON_E_TLSCERT of an issuer that has an
; extendedKeyUsage without the two. Uses R1-R9 and R11.
tc_sent
                ADD     R7, R12, X_REC
                MOVE    R9, @X_NCERT[R12]
tc_sent_next
                SUB[M]  R9, R9, 1
        ?N      JMP     tc_none
                CMP     R7, @X_CUR[R12]
        ?Z      JMPR    tc_sent_skip
                TST     @C_NLEN[R7]
        ?Z      JMPR    tc_sent_skip
                CMP     @C_CA[R7], CA_CA
        ?Z      JMPR    tc_sent_ku
                CMP     @C_CA[R7], CA_CA+CA_NOSRV
        ?!Z     JMPR    tc_sent_skip
                MOVE    R2, @C_SUBLEN[R7]  ; a CA, but not for servers
                MOVE    R3, @C_SUB[R7]
                CALL    tc_issuer
                TST     R1
        ?!Z     JMPR    tc_sent_skip
                MOVE    R1, MON_E_TLSCERT
                CALL    tc_err
                JMPR    tc_sent_skip
tc_sent_ku
                MOVE    R1, @C_KU[R7]
                CMP     R1, KU_NONE
        ?Z      JMPR    :+
                AND[M]  R0, R1, KU_CERT
        ?Z      JMPR    tc_sent_skip
:
                MOVE    R11, R7
                CALL    tc_signed
                TST     R1
        ?Z      MOVE    @X_CUR[R12], R7
        ?Z      RET
tc_sent_skip
                ADD     R7, R7, C_WORDS
                JMP     tc_sent_next

; tc_signed: R1 = 0 when the certificate of the record R11, whose subject
; is the issuer of X_CUR and which is in its validity, signed X_CUR, else
; 1, and tc_err of one that did not. Uses R1-R6.
tc_signed
                MOVE    R2, @C_SUBLEN[R11]
                MOVE    R3, @C_SUB[R11]
                CALL    tc_issuer
                TST     R1
        ?!Z     RET
                CALL    tc_dates
                TST     R1
        ?!Z     JMPR    :+
                MOVE    R1, @C_N[R11]
                MOVE    R2, @C_NLEN[R11]
                MOVE    R3, @C_E[R11]
                MOVE    R4, @C_ELEN[R11]
                CALL    tc_sig
                TST     R1
        ?Z      RET
:
                CALL    tc_err
                JMP     tc_none

; tc_card: the roots of the card, the files *.DER of the folder
; NICE/ROOTS, as tc_signed takes them: each found by an open of the
; folder, the entries before it passed over, and read into X_FREE once the
; folder is closed, so that one handle is enough. R1 = 0 when one signed
; X_CUR, else 1. A folder that is not there, a file that cannot be read,
; one too long for X_LIM, and one that cannot be parsed are none. Uses
; R1-R9 and R11.
tc_card
                CLR     @X_IDX[R12]
tc_card_next
                MOVE    R8, @X_FREE[R12]  ; the folder
                MOVE    R1, tc_rootsdir
                MOVE    R2, R8
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMPR    :-
                MOVE    R1, R8
                MOVE    R2, 2
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     tc_none
                MOVE    R7, R1
                MOVE    R9, @X_IDX[R12]  ; the entries read before
tc_card_dir
                MOVE    R1, R7
                ADD     R2, R8, X_DIR
                CALL    FS_READDIR
                TST     R1
        ?Z      JMPR    tc_card_end
        ?N      JMPR    tc_card_end
                SUB[M]  R9, R9, 1
        ?!N     JMPR    tc_card_dir
                CLR     R9
                ADD     @X_IDX[R12], @X_IDX[R12], 1
                MOVE    R1, @X_DIR+2[R8]  ; a file, not a folder or a label,
                SHR     R2, R1, 24
                AND[M]  R0, R2, 0x18
        ?!Z     JMPR    tc_card_dir
                AND     R1, R1, 0x00FFFFFF  ; named *.DER
                CMP     R1, 0x00524544
        ?!Z     JMPR    tc_card_dir
                MOVE    R1, R7
                CALL    FS_CLOSE
                MOVE    R1, tc_rootsdir  ; its path, /ROOTS/NAME.DER
                MOVE    R2, R8
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMPR    :-
                SUB     R2, R2, 1
                MOVE    @R2++, 0x2F
                ADD     R1, R8, X_DIR
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R3, 8
:
                CMP     @R1, 0x20
        ?Z      JMPR    :+
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
:
                MOVE    R1, tc_der
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMPR    :-
                MOVE    R1, R8          ; read
                CLR     R2
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     tc_card_next
                MOVE    R7, R1
                CLR     R9              ; the bytes read
:
                MOVE    R1, R7
                ADD     R2, R8, X_FILE
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                ADD     R2, R2, R9
                SUB[M]  R3, @X_LIM[R12], R9
        ?Z      JMPR    tc_card_long
                CALL    FS_READ
                TST     R1
        ?N      JMPR    tc_card_long
                ADD     R9, R9, R1
                TST     R1
        ?!Z     JMPR    :-
                MOVE    R1, R7
                CALL    FS_CLOSE
                ADD     R8, R8, X_FILE  ; parsed
                SHL     R8, R8, 2
                ADD     R8, R8, TEXT_B
                ADD     R11, R12, X_AREC
                CALL    x5_parse
                TST     R1
        ?!Z     JMP     tc_card_next
                TST     @C_NLEN[R11]
        ?Z      JMP     tc_card_next
                CALL    tc_signed
                TST     R1
        ?!Z     JMP     tc_card_next
                RET
tc_card_long
                MOVE    R1, R7
                CALL    FS_CLOSE
                JMP     tc_card_next
tc_card_end
                MOVE    R1, R7
                CALL    FS_CLOSE
                JMP     tc_none

; tc_hash_msg: the message at TS_MPOS, its header and its TS_MLEN bytes,
; added to the transcript's hash. Uses R1-R6.
tc_hash_msg
                ADD     R1, R12, TS_HASH
                ADD     R2, @TS_RB[R12], @TS_MPOS[R12]
                ADD     R3, @TS_MLEN[R12], 4
                JMP     sha_add

; tc_get16: R1 = the 16 bits big-endian at the byte address R8, which
; moves past them. Uses R1.
tc_get16
                MOVE    R1, @R8++
                SHL     R1, R1, 8
                OR      R1, R1, @R8++
                RET

; tc_sh: ServerHello, as tc_msg takes it: TLS 1.3, the one suite, the
; session id that the client sent, and X25519's share, not a
; HelloRetryRequest, which asks for a group that the client did not offer;
; then the handshake's keys (RFC 8446 §7.1). Uses R1-R9.
tc_sh
                CMP     R7, HS_SH
        ?!Z     JMP     tc_unexp
                SUB[M]  R9, R9, 72      ; the bytes after the fixed part
        ?C      JMP     tc_decode
                CALL    tc_get16        ; legacy_version
                CMP     R1, 0x0303
        ?!Z     JMP     tc_illegal
                MOVE    R2, tc_hrr*4+TEXT_B  ; the random, not HelloRetryRequest's
                CALL    tc_diff
                TST     R4              ; HelloRetryRequest: the client offered
        ?Z      JMP     tc_illegal      ; its share of its one group
                MOVE    R1, @R8++       ; the session id
                CMP     R1, 32
        ?!Z     JMP     tc_illegal
                MOVE    R1, TS_SID
                CALL    tc_sb
                MOVE    R2, R1
                CALL    tc_diff
                TST     R4
        ?!Z     JMP     tc_illegal
                CALL    tc_get16        ; the suite
                CMP     R1, 0x1303
        ?!Z     JMP     tc_illegal
                MOVE    R1, @R8++       ; the compression
                TST     R1
        ?!Z     JMP     tc_illegal
                CALL    tc_get16        ; the extensions' bytes
                CMP     R1, R9
        ?!Z     JMP     tc_decode
                CLR     R7              ; bit 0 for supported_versions, bit 1 for key_share
tc_sh_ext
                TST     R9
        ?Z      JMP     tc_sh_end
                SUB[M]  R9, R9, 4
        ?C      JMP     tc_decode
                CALL    tc_get16
                MOVE    R5, R1
                CALL    tc_get16
                MOVE    R6, R1
                SUB[M]  R9, R9, R6
        ?C      JMP     tc_decode
                CMP     R5, 0x002B
        ?Z      JMPR    tc_sh_version
                CMP     R5, 0x0033
        ?Z      JMPR    tc_sh_share
                MOVE    R1, A_UNSUPEXT
                JMP     tc_bad
tc_sh_version
                CMP     R6, 2
        ?!Z     JMP     tc_decode
                CALL    tc_get16
                CMP     R1, 0x0304
        ?!Z     JMP     tc_illegal
                OR      R7, R7, 1
                JMPR    tc_sh_ext
tc_sh_share
                CMP     R6, 36
        ?!Z     JMP     tc_decode
                CALL    tc_get16
                CMP     R1, 0x001D
        ?!Z     JMP     tc_illegal
                CALL    tc_get16
                CMP     R1, 32
        ?!Z     JMP     tc_decode
                MOVE    R1, TS_PEER
                CALL    tc_sb
                MOVE    R2, 32
:
                MOVE    @R1++, @R8++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                OR      R7, R7, 2
                JMP     tc_sh_ext
tc_sh_end
                MOVE    R1, A_MISSING
                CMP     R7, 3
        ?!Z     JMP     tc_bad
                ADD     R1, R12, TS_U   ; the shared secret, not 0
                ADD     R2, R12, TS_PRIV
                ADD     R3, R12, TS_PEER
                CALL    t_x25519
                ADD     R1, R12, TS_U
                MOVE    R2, 8
                CLR     R3
:
                OR      R3, R3, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                TST     R3
        ?Z      JMP     tc_illegal
                MOVE    R1, TS_U        ; the handshake secret
                CALL    tc_sb
                MOVE    R4, R1
                ADD     R1, R12, TS_KDF
                MOVE    R2, tc_derived*4+TEXT_B
                MOVE    R3, 32
                MOVE    R5, 32
                ADD     R6, R12, TS_SECRET
                CALL    hkdf_extract
                CALL    tc_snap         ; and the traffic secrets
                ADD     R1, R12, TS_WSEC
                MOVE    R3, tc_l_chs
                CALL    tc_derive
                ADD     R1, R12, TS_RSEC
                MOVE    R3, tc_l_shs
                CALL    tc_derive
                ADD     R1, R12, TS_U   ; the master secret
                MOVE    R3, tc_l_derived
                MOVE    R5, tc_empty
                CALL    tc_derive5
                MOVE    R1, TS_U
                CALL    tc_sb
                MOVE    R2, R1
                ADD     R1, R12, TS_KDF
                MOVE    R3, 32
                MOVE    R4, tc_zero*4+TEXT_B
                MOVE    R5, 32
                ADD     R6, R12, TS_SECRET
                CALL    hkdf_extract
                MOVE    R1, TS_RDIR
                MOVE    R2, TS_RSEC
                CALL    tc_set
                MOVE    R1, TS_WDIR
                MOVE    R2, TS_WSEC
                CALL    tc_set
                MOVE    @TS_PHASE[R12], P_EE
                MOVE    @TS_KEYCHG[R12], 1
                CLR     R1
                RET

; tc_diff: R4 = 0 when the 32 bytes at the byte address R8 are those at
; the byte address R2, which R8 then is past, and else not 0. Uses R1-R4.
tc_diff
                MOVE    R3, 32
                CLR     R4
:
                MOVE    R1, @R8++
                XOR     R1, R1, @R2++
                OR      R4, R4, R1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; tc_fin: the server's Finished, as tc_msg takes it: its verify_data
; checked, the HMAC of the transcript before it with the server's key;
; then the secrets of the application's data, and the client's flight, a
; ChangeCipherSpec and its Finished, in TS_WBUF, which is free then, as
; the server answered every byte of the ClientHello. Uses R1-R9.
tc_fin
                CMP     R7, HS_FIN
        ?!Z     JMP     tc_unexp
                CMP     R9, 32
        ?!Z     JMP     tc_decode
                CALL    tc_snap
                ADD     R2, R12, TS_RSEC
                CALL    tc_verify
                MOVE    R1, TS_U
                CALL    tc_sb
                MOVE    R2, R1
                CALL    tc_diff
                TST     R4
        ?!Z     MOVE    R1, A_DECRYPT
        ?!Z     JMP     tc_bad
                CALL    tc_hash_msg
                CALL    tc_snap         ; of the transcript to the server's Finished
                ADD     R2, R12, TS_WSEC
                CALL    tc_verify       ; the client's verify_data
                ADD     R1, R12, TS_WSEC  ; the application's secrets, and
                MOVE    R3, tc_l_cap    ; the server's keys
                CALL    tc_derive
                ADD     R1, R12, TS_RSEC
                MOVE    R3, tc_l_sap
                CALL    tc_derive
                MOVE    R1, TS_RDIR
                MOVE    R2, TS_RSEC
                CALL    tc_set
                ADD     R1, @TS_WB[R12], TC_WBODY  ; the client's Finished, with
                MOVE    @R1++, HS_FIN   ; the handshake's keys
                CLR     @R1++
                CLR     @R1++
                MOVE    @R1++, 32
                MOVE    R2, R1
                MOVE    R1, TS_U
                CALL    tc_sb
                MOVE    R3, 32
:
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    R3, 36
                MOVE    R4, CT_HS
                CALL    tc_seal
                ADD     R1, @TS_WB[R12], TC_CCS  ; the ChangeCipherSpec before it
                MOVE    @R1++, CT_CCS
                MOVE    @R1++, 3
                MOVE    @R1++, 3
                CLR     @R1++
                MOVE    @R1++, 1
                MOVE    @R1, 1
                MOVE    @TS_WPOS[R12], TC_CCS
                MOVE    R1, TS_WDIR     ; then the client's keys
                MOVE    R2, TS_WSEC
                CALL    tc_set
                MOVE    @TS_PHASE[R12], P_DONE
                MOVE    @TS_KEYCHG[R12], 1
                CLR     R1
                RET

; tc_verify: TS_U = the verify_data of a Finished, the HMAC of the hash
; TS_T with the finished key of the traffic secret at the plain address
; R2. Uses R1-R6.
tc_verify
                ADD     R1, R12, TS_U
                MOVE    R3, tc_l_fin
                MOVE    R4, 14
                CLR     R5
                MOVE    R6, 32
                CALL    tc_label
                MOVE    R1, TS_U
                CALL    tc_sb
                MOVE    R2, R1
                ADD     R1, R12, TS_KDF
                MOVE    R3, 32
                CALL    hmac_init
                MOVE    R1, TS_T
                CALL    tc_sb
                MOVE    R2, R1
                ADD     R1, R12, TS_KDF
                MOVE    R3, 32
                CALL    hmac_add
                ADD     R1, R12, TS_KDF
                ADD     R2, R12, TS_U
                JMP     hmac_end

; tc_post: a message after the handshake, as tc_msg takes it:
; NewSessionTicket, passed over, as the client resumes no session, or
; KeyUpdate: the server's next secret, and the client's KeyUpdate when it
; asks for one. Uses R1-R9.
tc_post
                CLR     R1
                CMP     R7, HS_NST
        ?Z      RET
                CMP     R7, HS_KU
        ?!Z     JMP     tc_unexp
                CMP     R9, 1
        ?!Z     JMP     tc_decode
                MOVE    R1, @R8
                CMP     R1, 2
        ?!C     JMP     tc_illegal
                TST     R1
        ?!Z     MOVE    @TS_KUPD[R12], 1
                ADD     R1, R12, TS_RSEC
                MOVE    R2, R1
                CALL    tc_update
                MOVE    R1, TS_RDIR
                MOVE    R2, TS_RSEC
                CALL    tc_set
                MOVE    @TS_KEYCHG[R12], 1
                CLR     R1
                RET

; tc_snap: TS_T = the hash of the transcript so far, of a copy of its
; context in TS_KDF. Uses R1-R6.
tc_snap
                ADD     R1, R12, TS_HASH
                ADD     R2, R12, TS_KDF
                MOVE    R3, SHA_WORDS
:
                MOVE    @R2++, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, TS_KDF
                ADD     R2, R12, TS_T
                JMP     sha_end

; tc_derive: Derive-Secret of RFC 8446 §7.1, the 8 words at the plain
; address R1 = HKDF-Expand-Label of TS_SECRET, the label at R3, of 18
; bytes, and the hash TS_T. tc_derive5: the same with the label of 13
; bytes, "derived", and the hash at R5. Uses R1-R6.
tc_derive
                ADD     R5, R12, TS_T
                MOVE    R4, 18
                JMPR    :+
tc_derive5
                MOVE    R4, 13
:
                ADD     R2, R12, TS_SECRET
                MOVE    R6, 32
                JMP     tc_label

; tc_update: the traffic secret at the plain address R2, its next of
; KeyUpdate (RFC 8446 §7.2), to the 8 words at R1, which may be the same,
; as HKDF reads the secret before it writes its one block. Uses R1-R6.
tc_update
                MOVE    R3, tc_l_upd
                MOVE    R4, 17
                CLR     R5
                MOVE    R6, 32
                JMP     tc_label

; tc_set: the keys of the direction at the TLS area's word R1 from the
; traffic secret at its word R2: the key, the IV, and the sequence number
; 0. Uses R1-R6.
tc_set
                PUSH    R7
                PUSH    R8
                ADD     R7, R12, R1
                ADD     R8, R12, R2
                ADD     R1, R7, D_KEY
                MOVE    R2, R8
                MOVE    R3, tc_l_key
                MOVE    R4, 9
                CLR     R5
                MOVE    R6, 32
                CALL    tc_label
                ADD     R1, R7, D_IV
                MOVE    R2, R8
                MOVE    R3, tc_l_iv
                MOVE    R4, 8
                CLR     R5
                MOVE    R6, 12
                CALL    tc_label
                CLR     @D_SEQ[R7]
                CLR     @D_SEQ+1[R7]
                POP     R8
                POP     R7
                RET

; tc_label: HKDF-Expand-Label of RFC 8446 §7.1, of the secret at the plain
; address R2, 32 bytes, with the label at R3, packed with "tls13 " first,
; of R4 bytes in all, and the context at R5, 32 bytes, or none for R5 0,
; to the R6 bytes at the plain address R1. Its HkdfLabel is built in
; TS_INFO. Uses R1-R6.
tc_label
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                MOVE    R8, R2
                MOVE    R9, R6
                MOVE    R1, TS_INFO
                CALL    tc_sb
                MOVE    R10, R1
                CLR     @R1++           ; the length, 16 bits
                MOVE    @R1++, R9
                MOVE    @R1++, R4       ; the label
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
:
                MOVE    @R1++, @R3++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                TST     R5              ; the context
        ?Z      CLR     @R1++
        ?Z      JMPR    :++
                MOVE    @R1++, 32
                SHL     R5, R5, 2
                ADD     R5, R5, TEXT_B
                MOVE    R4, 32
:
                MOVE    @R1++, @R5++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
:
                SUB     R4, R1, R10
                MOVE    R3, R10
                SHL     R2, R8, 2
                ADD     R2, R2, TEXT_B
                SHL     R5, R7, 2
                ADD     R5, R5, TEXT_B
                MOVE    R6, R9
                ADD     R1, R12, TS_KDF
                CALL    hkdf_expand
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; tc_hello: the ClientHello in TS_WBUF, added to the transcript, as a
; record not encrypted. R1 = 0, or MON_E_TLSPROTO for a name too long.
; Uses R1-R9.
tc_hello
                ADD     R8, @TS_WB[R12], TC_WBODY
                MOVE    @R8++, HS_CH
                ADD     R8, R8, 3       ; its length, later
                MOVE    @R8++, 3        ; legacy_version
                MOVE    @R8++, 3
                MOVE    R1, TS_RAND
                CALL    tc_sb
                CALL    tc_copy32
                MOVE    @R8++, 32       ; legacy_session_id
                MOVE    R1, TS_SID
                CALL    tc_sb
                CALL    tc_copy32
                MOVE    R1, tc_ch_mid   ; the suite, and no compression
                CALL    tc_table
                MOVE    R9, R8          ; the extensions' length, later
                ADD     R8, R8, 2
                CALL    tc_sni
                TST     R1
        ?!Z     RET
                MOVE    R1, tc_ch_ext
                CALL    tc_table
                MOVE    R1, TS_PEER     ; the client's share
                CALL    tc_sb
                CALL    tc_copy32
                SUB     R1, R8, R9
                SUB     R1, R1, 2
                SHR     R2, R1, 8
                MOVE    @R9++, R2
                MOVE    @R9, R1
                ADD     R2, @TS_WB[R12], TC_WBODY
                SUB     R9, R8, R2      ; the message's bytes
                SUB     R1, R9, 4
                ADD     R3, R2, 1
                CLR     @R3++
                SHR     R4, R1, 8
                MOVE    @R3++, R4
                MOVE    @R3, R1
                ADD     R1, R12, TS_HASH
                MOVE    R3, R9
                CALL    sha_add
                MOVE    R3, R9
                MOVE    R4, CT_HS
                CALL    tc_plain
                CLR     R1
                RET

; tc_copy32: the 32 bytes at the byte address R1 to R8, which moves past
; them. Uses R1 and R2.
tc_copy32
                MOVE    R2, 32
:
                MOVE    @R8++, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                RET

; tc_table: the bytes of the table at R1, its count and then a byte a
; word, to R8, which moves past them. Uses R1 and R2.
tc_table
                MOVE    R2, @R1++
:
                MOVE    @R8++, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                RET

; tc_sni: the extension server_name at R8, with TS_HOST's name, but for a
; name of digits and dots alone, an address, which RFC 6066 has none
; for, or an empty one. R1 = 0, or MON_E_TLSPROTO for a name of more
; than 253 bytes. Uses R1-R4.
tc_sni
                MOVE    R2, @TS_HOST[R12]
                CLR     R3              ; its bytes
                CLR     R4              ; not 0 for a byte not a digit or a dot
:
                MOVE    R1, @R2++
                AND[M]  R1, R1, 0xFF
        ?Z      JMPR    :+
                ADD     R3, R3, 1
                CMP     R1, 0x2E        ; a dot
        ?Z      JMPR    :-
                SUB     R1, R1, 0x30    ; a digit
                CMP     R1, 10
        ?!C     MOVE    R4, 1
                JMPR    :-
:
                CLR     R1
                TST     R3
        ?Z      RET
                TST     R4
        ?Z      RET
                MOVE    R1, MON_E_TLSPROTO
                CMP     R3, 254
        ?!C     RET
                CLR     @R8++           ; server_name
                CLR     @R8++
                ADD     R1, R3, 5
                SHR     R2, R1, 8
                MOVE    @R8++, R2
                MOVE    @R8++, R1
                ADD     R1, R3, 3       ; the list
                SHR     R2, R1, 8
                MOVE    @R8++, R2
                MOVE    @R8++, R1
                CLR     @R8++           ; host_name
                SHR     R2, R3, 8
                MOVE    @R8++, R2
                MOVE    @R8++, R3
                MOVE    R2, @TS_HOST[R12]
:
                MOVE    @R8++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                CLR     R1
                RET

; The ClientHello's bytes, a byte a word after the count: the suite and
; the compression, then the extensions supported_groups (X25519),
; signature_algorithms (ecdsa_secp256r1_sha256, ecdsa_secp384r1_sha384,
; rsa_pss_rsae_sha256, and rsa_pkcs1_sha256),
; supported_versions (TLS 1.3), and key_share, up to its 32 bytes
tc_ch_mid
                .DAT    6, 0x00, 0x02, 0x13, 0x03, 0x01, 0x00
tc_ch_ext
                .DAT    39
                .DAT    0x00, 0x0A, 0x00, 0x04, 0x00, 0x02, 0x00, 0x1D
                .DAT    0x00, 0x0D, 0x00, 0x0A, 0x00, 0x08, 0x04, 0x03, 0x05, 0x03
                .DAT    0x08, 0x04, 0x04, 0x01
                .DAT    0x00, 0x2B, 0x00, 0x03, 0x02, 0x03, 0x04
                .DAT    0x00, 0x33, 0x00, 0x26, 0x00, 0x24, 0x00, 0x1D, 0x00, 0x20

; X25519's base point, 9, and 32 bytes of 0, packed
tc_nine
                .DAT    9
tc_zero
                .DAT    0, 0, 0, 0, 0, 0, 0, 0

; SHA-256 of nothing, and the first secret "derived" of the key schedule,
; Derive-Secret(HKDF-Extract(0, 0), "derived", ""), as RFC 8448 has it,
; packed
tc_empty
                .DAT    0x42C4B0E3, 0x141CFC98, 0xC8F4FB9A, 0x24B96F99
                .DAT    0xE441AE27, 0x4C939B64, 0x1B9995A4, 0x55B85278
tc_derived
                .DAT    0xA115266F, 0xC502C708, 0xFC548F67, 0x97B6BA9D
                .DAT    0x1876C016, 0x0C25489C, 0x57C3EAEB, 0xBA11366C

; The random of HelloRetryRequest, SHA-256 of "HelloRetryRequest", packed
tc_hrr
                .DAT    0x74AD21CF, 0x11619AE5, 0x028C1DBE, 0x91B8651E
                .DAT    0x1611A2C2, 0x5E8CBB7A, 0xE2099E07, 0x9C33A8C8

; The labels of the key schedule, each with "tls13 " first, and their
; lengths in bytes where they are used
tc_rootsdir
                .ASCII_L '/ROOTS'       ; the folder of the card's roots,
tc_der          .ASCII_L '.DER'         ; and their files
; tc_cvtext: what the CertificateVerify signs, but the hash: 64 blanks,
; its context, and a 0 byte, 98 bytes
tc_cvtext
                .ASCII_B '                                                                TLS 1.3, server CertificateVerify'
tc_l_derived
                .ASCII_B 'tls13 derived'
tc_l_chs
                .ASCII_B 'tls13 c hs traffic'
tc_l_shs
                .ASCII_B 'tls13 s hs traffic'
tc_l_cap
                .ASCII_B 'tls13 c ap traffic'
tc_l_sap
                .ASCII_B 'tls13 s ap traffic'
tc_l_key
                .ASCII_B 'tls13 key'
tc_l_iv
                .ASCII_B 'tls13 iv'
                .DAT    0
tc_l_fin
                .ASCII_B 'tls13 finished'
tc_l_upd
                .ASCII_B 'tls13 traffic upd'
