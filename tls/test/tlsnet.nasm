; The test of TLS's client, the entries 46 to 50 (doc/TLS.md, stage 2),
; which tools/tlstest.py runs under the ROM of the tests in niceemu with
; --eth-udp, against tools/lib/tlspeer.py, a TLS 1.3 server of Python's
; ssl on tcppeer.py's frames, the host 10.0.0.2. Each case connects to a
; port of its own, whose script in tlstest.py decides what the server
; does, and stores its results from TN_RES on, a word each, which
; tlstest.py dumps and checks. The program returns the number of the
; words stored. The Makefile joins nice_cpu's start_mon.nasm before it,
; and the monitor's monlib.nasm, mon.nasm, and nice_cpu's lib.nasm after
; it.

TN_RES          .EQU    0x41100         ; the results, a word each
TN_CB           .EQU    0x42000         ; the control blocks, 4096 words apart, one a case, as a
TN_SIZES        .EQU    0x20001000      ; handle closes after the case: rings of 8192 and 4096 bytes
TN_RX           .EQU    0x4E000         ; the bytes received, packed, after 12 blocks,
TN_TX           .EQU    0x52000         ; and to send
TN_RXB          .EQU    0x20000000+4*TN_RX
TN_TXB          .EQU    0x20000000+4*TN_TX
TN_N            .EQU    65536           ; the bytes of the echo
TN_PEER         .EQU    0x0A000002      ; tcppeer.py's address
TN_AREA         .EQU    0x5C800         ; the TLS area in niceemu, whose RAM has 0x20000 words
TN_RSEC         .EQU    49              ; and its words of the secrets, as tls_client.nasm has them:
TN_WSEC         .EQU    57              ; TS_RSEC and TS_WSEC
TN_US           .EQU    0xFFFFFF44      ; the microseconds
TN_LIMIT        .EQU    60000000        ; a case's limit, 60 s
TN_USEC         .EQU    0xFFFFFF46      ; the clock: its microseconds,
TN_SEC_LO       .EQU    0xFFFFFF47      ; its seconds,
TN_SEC_HI       .EQU    0xFFFFFF48
TN_CSTATUS      .EQU    0xFFFFFF49      ; and its status, bit 0 "set"

_main
                MOVE    R7, TN_RES
                MOVE    R9, TN_CB       ; the next case's control block
                MOVE    R1, tn.set
                CALL    _mon_net_set
                CALL    tn.pattern
; Case A, port 4430: the handshake, with the traffic secrets of the
; application, which tlstest.py compares with the server's SSLKEYLOGFILE,
; then 64K bytes echoed, in the server's records of every size up to
; 16K, the bytes sent, the bytes received, and those that differ; then
; tls_state, and tls_close.
                MOVE    R2, 4430
                CALL    tn.open
                TST     R1
        ?!Z     JMP     tn.end
                MOVE    R1, TN_AREA+TN_WSEC  ; the client's secret, and the server's
                MOVE    R2, 8
                CALL    tn.store
                MOVE    R1, TN_AREA+TN_RSEC
                MOVE    R2, 8
                CALL    tn.store
                CALL    tn.echo
                MOVE    R1, R8
                CALL    _mon_tls_state
                MOVE    @R7++, R1
                MOVE    R1, R8
                CALL    _mon_tls_close
                MOVE    @R7++, R1
; Case B, port 4431: a page that the server sends after the request, and
; then its close_notify: the bytes of the page and their hash, MON_E_TEOF
; at the end, and MON_TCP_PEER_CLOSED of tls_state. While the connection
; holds the TLS area, tls_open of its handle gives MON_E_TLSBUSY, and
; tls_state of another MON_E_THANDLE.
                MOVE    R2, 4431
                CALL    tn.open
                TST     R1
        ?!Z     JMP     tn.end
                MOVE    R1, R8
                MOVE    R2, tn.hostb
                CALL    _mon_tls_open
                MOVE    @R7++, R1       ; MON_E_TLSBUSY
                ADD     R1, R8, 1
                CALL    _mon_tls_state
                MOVE    @R7++, R1       ; MON_E_THANDLE
                MOVE    R1, R8
                MOVE    R2, tn.get
                MOVE    R3, 20
                CALL    _mon_tls_send
                MOVE    @R7++, R1
                CALL    tn.page
                MOVE    R1, R8
                CALL    _mon_tls_state
                MOVE    @R7++, R1
                MOVE    R1, R8
                CALL    _mon_tls_close
                MOVE    @R7++, R1
; Case C, port 4432: a server with no group that the client offers, which
; answers the ClientHello with the alert handshake_failure, 40:
; MON_E_TLSALERT, with 40 in R2.
                MOVE    R2, 4432
                CALL    tn.open
                MOVE    @R7++, R2
                MOVE    R1, R8
                MOVE    R2, 1
                CALL    _mon_tcp_close
; Case D, the ports of tn.bad: tlspeer.py's Raw servers that break the
; protocol, or send certificates that do not pass, each with the control
; block TN_CB+0x3000, as an abort frees the handle at once: tls_open's
; R1 and R2, the alert that it sent, or that the server sent.
                MOVE    R10, tn.bad
:
                MOVE[M] R2, @R10++
        ?Z      JMPR    :+
                MOVE    R9, TN_CB+0x3000
                CALL    tn.open
                MOVE    @R7++, R2
                MOVE    R1, R8
                MOVE    R2, 1
                CALL    _mon_tcp_close
                JMPR    :-
:
; Case E, the ports 4480 to 4487: the Raw servers that are good, with
; their flight in records of 50 bytes, with padding, with a KeyUpdate
; after it, with a leaf under two CAs, sent with it, with a leaf under a
; CA, sent with it and with the root, cross-signed, and with leaves of
; ECDSA, of P-256 and of P-384, under a CA of P-384, and with a leaf
; whose extendedKeyUsage is critical: tls_open, then
; 10 bytes echoed twice, the bytes and those that differ each time, and
; tls_close.
                MOVE    R9, TN_CB+0x4000
                MOVE    R10, 4480
:
                MOVE    R2, R10
                CALL    tn.open
                TST     R1
        ?!Z     JMP     tn.end
                CALL    tn.short
                CALL    tn.short
                MOVE    R1, R8
                CALL    _mon_tls_close
                MOVE    @R7++, R1
                ADD     R10, R10, 1
                CMP     R10, 4488
        ?!Z     JMPR    :-
; Case F, port 4490: tls_open while the clock is not set, MON_E_TLSCLOCK,
; and R2 0, before a byte is sent; then the clock is set again, to the
; seconds that it had.
                MOVE    R1, @TN_USEC    ; the snapshot of the seconds
                MOVE    R10, @TN_SEC_LO
                MOVE    R11, @TN_SEC_HI
                MOVE    @TN_CSTATUS, 0  ; "set" cleared
                MOVE    R9, TN_CB+0x3000
                MOVE    R2, 4490
                CALL    tn.open
                MOVE    @R7++, R2
                MOVE    R1, R8
                MOVE    R2, 1
                CALL    _mon_tcp_close
                MOVE    @TN_SEC_LO, R10
                MOVE    @TN_SEC_HI, R11
                MOVE    @TN_USEC, 0     ; which sets it
tn.end
                SUB     R1, R7, TN_RES
                RET

; tn.open: a TCP connection to the port R2 of the peer, with the control
; block R9, and the next for the next case, and tls_open on it for
; tls.test: the handle in R8, and stored, then tls_open's result. R1 =
; it, R2 = its R2. Uses R1-R6.
tn.open
                MOVE    R1, R9
                ADD     R9, R9, 0x1000
                MOVE    R3, R2
                MOVE    R2, TN_PEER
                MOVE    R4, TN_SIZES
                CALL    _mon_tcp_open
                MOVE    R8, R1
                MOVE    @R7++, R1
                MOVE    R2, tn.hostb
                CALL    _mon_tls_open
                MOVE    @R7++, R1
                RET

; tn.store: the R2 words at R1 stored. Uses R1 and R2.
tn.store
                MOVE    @R7++, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    tn.store
                RET

; tn.pattern: the TN_N bytes to send, byte i = i + 3 (i >> 8), in its low 8
; bits. Uses R1-R4.
tn.pattern
                MOVE    R1, TN_TXB
                CLR     R2
:
                SHR     R3, R2, 8
                MOVE    R4, R3
                ADD     R3, R3, R4
                ADD     R3, R3, R4
                ADD     R3, R3, R2
                MOVE    @R1++, R3
                ADD     R2, R2, 1
                CMP     R2, TN_N
        ?!Z     JMPR    :-
                RET

; tn.echo: the TN_N bytes sent on R8 while those that come back are
; received, up to TN_LIMIT: the bytes sent, the bytes received, and then
; the bytes that differ from those sent, or the error of tls_send or
; tls_recv, stored. Uses R1-R6, and R9 to R11, saved.
tn.echo
                PUSH    R9
                PUSH    R10
                PUSH    R11
                CLR     R9              ; the bytes sent
                CLR     R10             ; and received
                ADD     R11, @TN_US, TN_LIMIT
tn.echo_more
                CMP     R9, TN_N
        ?Z      JMPR    :+
                MOVE    R1, R8
                ADD     R2, R9, TN_TXB
                SUB     R3, TN_N, R9
                CALL    _mon_tls_send
                TST     R1
        ?N      JMP     tn.echo_err
                ADD     R9, R9, R1
:
                MOVE    R1, R8
                ADD     R2, R10, TN_RXB
                SUB     R3, TN_N, R10
                CALL    _mon_tls_recv
                TST     R1
        ?N      JMP     tn.echo_err
                ADD     R10, R10, R1
                CMP     R10, TN_N
        ?Z      JMPR    tn.echo_end
                CALL    _mon_net_poll
                SUB[M]  R1, @TN_US, R11
        ?N      JMPR    tn.echo_more
                MOVE    R1, -1          ; out of time
tn.echo_err
                MOVE    @R7++, R9
                MOVE    @R7++, R10
                MOVE    @R7++, R1
                JMPR    tn.echo_ret
tn.echo_end
                MOVE    @R7++, R9
                MOVE    @R7++, R10
                MOVE    R1, TN_TXB      ; the bytes that differ
                MOVE    R2, TN_RXB
                MOVE    R3, TN_N
                CLR     R4
:
                CMP     @R1++, @R2++
        ?!Z     ADD     R4, R4, 1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    @R7++, R4
tn.echo_ret
                POP     R11
                POP     R10
                POP     R9
                RET

; tn.page: the bytes that come on R8 received up to the end, MON_E_TEOF,
; or an error, or TN_LIMIT: their number, their hash h = 31 h + byte, and
; the last result of tls_recv, stored. Uses R1-R6, and R9 to R11, saved.
tn.page
                PUSH    R9
                PUSH    R10
                PUSH    R11
                CLR     R9              ; the bytes
                CLR     R10             ; their hash
                ADD     R11, @TN_US, TN_LIMIT
tn.page_more
                MOVE    R1, R8
                MOVE    R2, TN_RXB
                MOVE    R3, 4096
                CALL    _mon_tls_recv
                TST     R1
        ?N      JMPR    tn.page_end
        ?Z      JMPR    tn.page_wait
                ADD     R9, R9, R1
                MOVE    R2, TN_RXB
:
                SHL     R3, R10, 5
                SUB     R10, R3, R10
                ADD     R10, R10, @R2++
                SUB[M]  R1, R1, 1
        ?!Z     JMPR    :-
                JMPR    tn.page_more
tn.page_wait
                CALL    _mon_net_poll
                SUB[M]  R1, @TN_US, R11
        ?N      JMPR    tn.page_more
                MOVE    R1, -1          ; out of time
tn.page_end
                MOVE    @R7++, R9
                MOVE    @R7++, R10
                MOVE    @R7++, R1
                POP     R11
                POP     R10
                POP     R9
                RET

; tn.short: the first 10 bytes of TN_TX sent on R8, and as many received
; up to TN_LIMIT: the bytes received, and those of them that differ from
; those sent, or an error, stored. Uses R1-R6, and R11, saved.
tn.short
                PUSH    R11
                MOVE    R1, R8
                MOVE    R2, TN_TXB
                MOVE    R3, 10
                CALL    _mon_tls_send
                ADD     R11, @TN_US, TN_LIMIT
:
                MOVE    R1, R8
                MOVE    R2, TN_RXB
                MOVE    R3, 10
                CALL    _mon_tls_recv
                TST     R1
        ?!Z     JMPR    :+
                CALL    _mon_net_poll
                SUB[M]  R1, @TN_US, R11
        ?N      JMPR    :-
                MOVE    R1, -1
:
                MOVE    @R7++, R1
                MOVE    R1, TN_TXB
                MOVE    R2, TN_RXB
                MOVE    R3, 10
                CLR     R4
:
                CMP     @R1++, @R2++
        ?!Z     ADD     R4, R4, 1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    @R7++, R4
                POP     R11
                RET

; The ports of the servers that break the protocol, up to a 0
tn.bad          .DAT    4440, 4441, 4442, 4443, 4444, 4445, 4446, 4447, 4448, 4449, 4450, 4451, 4452
                .DAT    4453, 4454, 4455, 4456, 4457, 4458, 4459, 4460, 4461, 4462, 4463, 4464
                .DAT    4465, 4466, 4467, 4468, 0

tn.set          .DAT    0x0A000009, 0xFFFFFF00, 0, 0
tn.hostb        .EQU    0x20000000+4*tn.host
tn.host         .ASCII_B 'tls.test'
                .DAT    0
tn.get          .EQU    0x20000000+4*tn.gettext
tn.gettext
                .ASCII_B 'GET /tn HTTP/1.0'
                .DAT    0x0A0D0A0D      ; and CR LF CR LF, 20 bytes in all
