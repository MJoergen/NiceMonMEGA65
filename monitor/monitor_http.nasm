; The HTTP client of the monitor (doc/HTTP.md, issue #247), the entries 73
; to 76 of table 1.15: http_open, http_recv, http_info, and http_close.
; It fetches a URL with GET and HTTP/1.0 over the entries of DNS and TCP,
; and with https:// over those of TLS, follows redirects, and gives the
; body in pieces, without the chunks of a server that sends them all the
; same.
;
; A session is in a block of MON_HTTP_WORDS words that the program gives:
; HT_CB words of state and buffers, below, then the control block of its
; TCP connection. The block has its own magic word, HT_MAGIC, from
; http_open to http_close. The connection is dropped with an abort, which
; frees its handle at once, when the body ends, at an error, and before
; the next hop of a redirect, so HT_ERR is not 0 only without one.
;
; Each http_recv goes on by a step: it sends what the ring takes of the
; request, reads headers, or gives bytes of the body. Nothing waits but
; the start of a connection, ht_connect, which http_open and the step of a
; redirect call: dns_lookup, the ARP of tcp_open, and tls_open.
;
; The buffers are packed, 4 bytes a word, and read and written through the
; byte window. The routines keep the block's address in R12, and the
; buffer and the bytes that http_recv was given in R10 and R11.

HT_MAGIC        .EQU    0x5054484E      ; the first word of a block, NHTP in packed ASCII
HT_HOPS_MAX     .EQU    5               ; the redirects followed at most
HT_RINGS        .EQU    0x04000100      ; the rings as tcp_open takes them, 1024 and 256 bytes
; The words of a block
HT_ID           .EQU    0               ; HT_MAGIC while the block has a session
HT_ERR          .EQU    1               ; 0, the error, or MON_E_TEOF after the body
HT_HANDLE       .EQU    2               ; the TCP handle, or -1
HT_TLS          .EQU    3               ; 1 while the connection has TLS
HT_ALERT        .EQU    4               ; the number of the alert of an error of TLS
HT_HOPS         .EQU    5               ; the redirects followed
HT_STATUS       .EQU    6               ; the status, 0 before the status line
HT_LENGTH       .EQU    7               ; Content-Length, or -1
HT_LEFT         .EQU    8               ; the bytes left of the body or of the chunk, or -1, up to the close
HT_CHUNK        .EQU    9               ; 0 for a body without chunks, or the state in them, CH_
HT_LINE         .EQU    10              ; the characters of the header's line in HT_BUF, or -1 in the body
HT_LOC          .EQU    11              ; 1 with a Location in HT_LOCB, 2 when it is cut there, else 0
HT_PORT         .EQU    12              ; of the URL parsed last: the port,
HT_HOST         .EQU    13              ; and the byte addresses of its host,
HT_HEND         .EQU    14              ; of the end of the host,
HT_AEND         .EQU    15              ; and of the end of the port, where the path starts
HT_IP           .EQU    16              ; the host's IP address
HT_POS          .EQU    17              ; the byte address of the next byte of the request to send,
HT_END          .EQU    18              ; and of its end
HT_RPOS         .EQU    19              ; that of the next byte in HT_RAW,
HT_REND         .EQU    20              ; and of the end of the bytes there
HT_URL          .EQU    24              ; the URL, up to HT_UMAX bytes and a 0
HT_LOCB         .EQU    156             ; the Location, the same
HT_BUF          .EQU    288             ; the request, then a header's line, then the URL of a redirect
HT_RAW          .EQU    448             ; bytes received that are not read yet
HT_CB           .EQU    512             ; the control block, 352 words, up to MON_HTTP_WORDS
HT_UMAX         .EQU    527             ; the bytes of a URL at most
HT_BMAX         .EQU    639             ; those in HT_BUF, with a 0 after them
HT_RAWMAX       .EQU    256             ; and those in HT_RAW
; The states in the chunks
CH_SIZE         .EQU    1               ; before the first digit of a size
CH_DIGITS       .EQU    2               ; after it
CH_EXT          .EQU    3               ; in the rest of the size's line
CH_DATA         .EQU    4               ; in the chunk's bytes
CH_CRLF         .EQU    5               ; after them, before the line's end

; http_open: entry 73. R1 the word address of a block of MON_HTTP_WORDS
; words, plain or in the word window, at PROGRAM or above, and R2 the byte
; address of a URL, http:// or https://, up to a 0 byte. A session that the
; block has is closed first. Connects, and waits for DNS, ARP, and TLS. R1 =
; 0, or an error, with R2 the alert's number as tls_open gives it.
http_open
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R8, R2
                MOVE    R2, HT_RINGS
                CALL    tcp_cbok        ; the block's place, as a control block's
        ?Z      MOVE    R1, E_TSIZE
        ?Z      JMP     ht_noalert
                MOVE    R12, R1
                CMP     @HT_ID[R12], HT_MAGIC
        ?Z      CALL    ht_drop
                MOVE    R1, R12
:
                CLR     @R1++
                SUB     R2, R1, R12
                CMP     R2, HT_URL
        ?!Z     JMP     :-
                MOVE    @HT_ID[R12], HT_MAGIC
                NOT     @HT_HANDLE[R12], R0
                MOVE    R3, HT_URL
                CALL    ht_byte
                MOVE    R4, R3
                MOVE    R3, R8
                CALL    ht_copy
                MOVE    R1, MON_E_HTTPURL
        ?!Z     JMP     ht_failed       ; too long
                CALL    ht_connect
                TST     R1
        ?!Z     JMP     ht_failed
                JMP     ht_exit
; An error, or the body's end, in R1: kept, with the alert of TLS, and the
; connection dropped
ht_failed
                MOVE    @HT_ERR[R12], R1
                TST     @HT_TLS[R12]
        ?Z      JMP     :+
                MOVE    R1, @HT_HANDLE[R12]
                CALL    tls_state
                CMP     R1, @HT_ERR[R12]
        ?Z      MOVE    @HT_ALERT[R12], R2  ; TLS's own error, else R2 is none
:
                CALL    ht_drop
                MOVE    R1, @HT_ERR[R12]
ht_exit
                MOVE    R2, @HT_ALERT[R12]
ht_pop
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
ht_noalert
                CLR     R2
                JMP     ht_pop

; http_recv: entry 74. R1 a block, R2 the byte address of a buffer, and R3
; its bytes. Goes on by a step. R1 = the bytes of the body copied, 0 when
; none wait or the answer has not come yet, MON_E_TEOF after the last, or
; an error, which stays until http_close, with R2 the alert's number.
http_recv
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R10, R2
                MOVE    R11, R3
                CALL    ht_enter
        ?!Z     JMP     ht_noalert
                MOVE[M] R1, @HT_ERR[R12]
        ?!Z     JMP     ht_exit
; The request
                MOVE    R2, @HT_POS[R12]
                SUB[M]  R3, @HT_END[R12], R2
        ?Z      JMP     :+
                CALL    ht_send
                TST     R1
        ?N      JMP     ht_failed
                ADD     @HT_POS[R12], @HT_POS[R12], R1
                CMP     @HT_POS[R12], @HT_END[R12]
        ?!Z     JMP     ht_none
:
                CMP     @HT_LINE[R12], 0xFFFFFFFF
        ?Z      JMP     hr_body
; The headers: the bytes that wait, up to the empty line
                CALL    ht_fill
                TST     R1
        ?Z      JMP     ht_none
        ?!N     JMP     hr_head
                CMP     R1, MON_E_TEOF
        ?!Z     JMP     ht_failed
                MOVE    R1, MON_E_HTTPBAD
                TST     @HT_STATUS[R12]
        ?!Z     MOVE    R1, MON_E_HTTPSHORT
                JMP     ht_failed
hr_head
                CALL    ht_next
        ?Z      JMP     ht_none         ; every byte read
                CALL    ht_header
                TST     R1
        ?!Z     JMP     ht_failed
                CMP     @HT_LINE[R12], 0xFFFFFFFF
        ?!Z     JMP     hr_head
                CALL    ht_redirect
                TST     R1
        ?!Z     JMP     ht_failed
                CMP     @HT_LINE[R12], 0xFFFFFFFF
        ?!Z     JMP     ht_none         ; the next hop
hr_body
                MOVE[M] R1, @HT_CHUNK[R12]
        ?Z      JMP     hr_plain
                CMP     R1, CH_DATA
        ?Z      JMP     hr_data
; Between two chunks: the line's end, and the next size
                CALL    ht_fill
                TST     R1
        ?Z      JMP     ht_none
        ?N      JMP     hr_end
hr_size
                CALL    ht_next
        ?Z      JMP     ht_none
                CALL    ht_chunk
                TST     R1
        ?!Z     JMP     ht_failed       ; the last chunk, or no chunk
                CMP     @HT_CHUNK[R12], CH_DATA
        ?!Z     JMP     hr_size
                JMP     hr_data
hr_plain
                MOVE    R1, MON_E_TEOF
                TST     @HT_LEFT[R12]
        ?Z      JMP     ht_failed       ; every byte of Content-Length
; The bytes of the body: those in HT_RAW first, else from the connection
hr_data
                MOVE    R3, @HT_LEFT[R12]
                CMP     R11, R3
        ?C      MOVE    R3, R11
                TST     R3
        ?Z      JMP     ht_none         ; none asked for
                MOVE    R4, @HT_RPOS[R12]
                SUB[M]  R1, @HT_REND[R12], R4
        ?Z      JMP     hr_direct
                CMP     R3, R1
        ?C      MOVE    R1, R3
                MOVE    R2, R1
:
                MOVE    @R10++, @R4++
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                MOVE    @HT_RPOS[R12], R4
                JMP     hr_count
hr_direct
                MOVE    R2, R10
                CALL    ht_take
                TST     R1
        ?N      JMP     hr_end
hr_count
                MOVE    R2, @HT_LEFT[R12]
                CMP     R2, 0xFFFFFFFF
        ?Z      JMP     ht_exit
                SUB[M]  @HT_LEFT[R12], R2, R1
        ?!Z     JMP     ht_exit
                TST     @HT_CHUNK[R12]
        ?!Z     MOVE    @HT_CHUNK[R12], CH_CRLF
                JMP     ht_exit
; The connection ended with R1 in the body: its end, when neither
; Content-Length nor a chunk has more
hr_end
                CMP     R1, MON_E_TEOF
        ?!Z     JMP     ht_failed
                CMP     @HT_LEFT[R12], 0xFFFFFFFF
        ?!Z     MOVE    R1, MON_E_HTTPSHORT
                JMP     ht_failed
ht_none
                CLR     R1
                JMP     ht_exit

; http_info: entry 75. R1 a block, and R2 the word address of 6 words:
; writes the status, 0 until the headers of the last hop are read,
; Content-Length, or -1 without it, the redirects followed, the number of
; the alert, and the byte addresses, in the block, of the URL, which a
; redirect changes, and of the Location, empty without one. R1 = 0, or
; MON_E_THANDLE. Uses R1-R6, and R7 and R12 across the calls, saved.
http_info
                PUSH    R7
                PUSH    R12
                MOVE    R7, R2
                CALL    ht_enter
        ?!Z     JMP     hi_end
                MOVE    R1, R7
                CALL    net_waddr
                CLR     @R1
                CMP     @HT_LINE[R12], 0xFFFFFFFF
        ?Z      MOVE    @R1, @HT_STATUS[R12]
                MOVE    @1[R1], @HT_LENGTH[R12]
                MOVE    @2[R1], @HT_HOPS[R12]
                MOVE    @3[R1], @HT_ALERT[R12]
                MOVE    R3, HT_URL
                CALL    ht_byte
                MOVE    @4[R1], R3
                MOVE    R3, HT_LOCB
                CALL    ht_byte
                MOVE    @5[R1], R3
                CLR     R1
hi_end
                POP     R12
                POP     R7
                RET

; http_close: entry 76. R1 a block, whose connection is dropped, if it has
; one, and which is the program's again. R1 = 0, or MON_E_THANDLE for a
; block with no session. Uses R1-R6, and R12 across the calls, saved.
http_close
                PUSH    R12
                CALL    ht_enter
        ?!Z     JMP     :+
                CALL    ht_drop
                CLR     @HT_ID[R12]
                CLR     R1
:
                POP     R12
                RET

; ht_enter: R12 = the plain address of the block R1, with Z set, or R1 =
; MON_E_THANDLE, with Z clear, when it has no session. Uses R1 and R2.
ht_enter
                CALL    net_waddr
                MOVE    R12, R1
                MOVE    R1, MON_E_THANDLE
                CMP     @HT_ID[R12], HT_MAGIC
                RET

; ht_byte: R3 = the byte address of the word R3 of the block. Uses R3.
ht_byte
                ADD     R3, R3, R12
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
                RET

; ht_copy: the bytes at R3, up to a 0, to R4, with a 0 after them. Z when
; they are HT_UMAX at most, else Z clear, with the first HT_UMAX copied.
; Uses R1-R4.
ht_copy
                MOVE    R2, HT_UMAX+1
:
                MOVE    R1, @R3++
                AND[M]  R1, R1, 0xFF
                MOVE    @R4++, R1
        ?Z      RET
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                CLR     @--R4
                CMP     R0, 1           ; not Z
                RET

; ht_drop: the connection aborted, which frees its handle at once, and the
; TLS area. A handle that is no longer the block's, as after the end of a
; program that left it open, is left alone. Uses R1-R6.
ht_drop
                MOVE    R1, @HT_HANDLE[R12]
                NOT     @HT_HANDLE[R12], R0
                CMP     R1, TCP_HANDLES
        ?!C     RET
                ADD     R2, R12, HT_CB
                CMP     @V_TCB[R1], R2
        ?!Z     RET
                PUSH    R1
                TST     @HT_TLS[R12]
        ?Z      JMP     :+
                CLR     @HT_TLS[R12]
                NOT     R1, R0
                CALL    tls_close
:
                POP     R1
                ONE     R2
                JMP     tcp_close       ; which returns to the caller

; ht_send and ht_take: tcp_send and tcp_recv of the block's handle, or
; tls_send and tls_recv, with R2 and R3 as they take them. Use R1-R6.
ht_send
                MOVE    R1, @HT_HANDLE[R12]
                TST     @HT_TLS[R12]
        ?Z      JMP     tcp_send        ; which returns to the caller
                JMP     tls_send
ht_take
                MOVE    R1, @HT_HANDLE[R12]
                TST     @HT_TLS[R12]
        ?Z      JMP     tcp_recv        ; which returns to the caller
                JMP     tls_recv

; ht_fill: bytes received into HT_RAW, when it has none. R1 = above 0 when
; it has some, 0 when none wait, or MON_E_TEOF or an error. Uses R1-R6.
ht_fill
                SUB[M]  R1, @HT_REND[R12], @HT_RPOS[R12]
        ?!Z     RET
                MOVE    R3, HT_RAW
                CALL    ht_byte
                MOVE    @HT_RPOS[R12], R3
                MOVE    @HT_REND[R12], R3
                MOVE    R2, R3
                MOVE    R3, HT_RAWMAX
                CALL    ht_take
                TST     R1
        ?!N     ADD     @HT_REND[R12], @HT_REND[R12], R1
                RET

; ht_next: R1 = the next byte of HT_RAW, with Z clear, or Z set when it has
; none. Uses R1 and R2.
ht_next
                MOVE    R2, @HT_RPOS[R12]
                CMP     R2, @HT_REND[R12]
        ?Z      RET
                MOVE    R1, @R2++
                MOVE    @HT_RPOS[R12], R2
                RET

; ht_connect: the connection for the URL at HT_URL, and its request in
; HT_BUF, with the state of the answer cleared. R1 = 0, or an error, for
; ht_failed. Uses R1-R9.
ht_connect
                CLR     @HT_STATUS[R12]
                CLR     @HT_CHUNK[R12]
                CLR     @HT_LINE[R12]
                CLR     @HT_LOC[R12]
                CLR     @HT_RPOS[R12]
                CLR     @HT_REND[R12]
                NOT     @HT_LENGTH[R12], R0
                NOT     @HT_LEFT[R12], R0
                MOVE    R3, HT_LOCB
                CALL    ht_byte
                CLR     @R3
                MOVE    R3, HT_URL
                CALL    ht_byte
                CALL    ht_parse
                TST     R1
        ?!Z     RET
                PUSH    R2              ; not 0 for TLS
; The request, R9 its next byte, and R8 its end at most
                MOVE    R3, HT_BUF
                CALL    ht_byte
                MOVE    @HT_POS[R12], R3
                MOVE    R9, R3
                ADD     R8, R3, HT_BMAX
                MOVE    R3, TEXT_B+4*S_HTGET
                CALL    ht_text
                MOVE    R3, @HT_AEND[R12]  ; the path, / without one, up to a #
                MOVE    R1, 0x2F
                CMP     @R3, R1
        ?!Z     CALL    ht_put
:
                MOVE[M] R1, @R3++
        ?Z      JMP     :++
                CMP     R1, 0x23        ; #
        ?Z      JMP     :++
                CMP     R1, 0x21
        ?C      JMP     :+
                CALL    ht_put
                JMP     :-
:
                MOVE    R4, R1          ; a blank or a control code: %XX
                MOVE    R1, 0x25
                CALL    ht_put
                SHR     R1, R4, 4
                ADD     R1, R1, 0x30
                CALL    ht_put
                AND     R1, R4, 0xF
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 7       ; A to F
                CALL    ht_put
                JMP     :--
:
                MOVE    R3, TEXT_B+4*S_HTHOST
                CALL    ht_text
                MOVE    R3, @HT_HOST[R12]
:
                MOVE    R1, @R3++
                CALL    ht_put
                CMP     R3, @HT_AEND[R12]
        ?!Z     JMP     :-
                MOVE    R3, TEXT_B+4*S_HTAGENT
                CALL    ht_text
                MOVE    R3, TEXT_B+4*VERSION
                CALL    ht_text
                MOVE    R3, TEXT_B+4*S_HTEND
                CALL    ht_text
                MOVE    @HT_END[R12], R9
                POP     R9              ; not 0 for TLS
                MOVE    R1, MON_E_HTTPURL
                CMP     @HT_END[R12], R8
        ?Z      RET                     ; a request too long
; The connection, with a 0 after the host's name meanwhile
                MOVE    R8, @HT_HEND[R12]
                MOVE    R7, @R8
                CLR     @R8
                MOVE    R1, @HT_HOST[R12]
                ADD     R2, R12, HT_IP
                CALL    dns_lookup
                TST     R1
        ?!Z     JMP     hc_end
                ADD     R1, R12, HT_CB
                MOVE    R2, @HT_IP[R12]
                MOVE    R3, @HT_PORT[R12]
                MOVE    R4, HT_RINGS
                CALL    tcp_open
                TST     R1
        ?N      JMP     hc_end
                MOVE    @HT_HANDLE[R12], R1
                TST     R9
        ?Z      CLR     R1
        ?Z      JMP     hc_end
                MOVE    R2, @HT_HOST[R12]
                CALL    tls_open
                MOVE    @HT_ALERT[R12], R2
                TST     R1
        ?!Z     JMP     hc_end          ; the TLS area is free, or another's
                ONE     @HT_TLS[R12]
                CLR     @HT_ALERT[R12]
hc_end
                MOVE    @R8, R7
                RET

; ht_text: the packed text at the byte address R3, up to its 0, to the
; request, with CR LF for each |. ht_put: the byte R1 to R9, unless the
; request is full, up to R8. Use R1, and ht_text R3.
ht_text
                MOVE[M] R1, @R3++
        ?Z      RET
                CMP     R1, 0x7C        ; |
        ?!Z     JMP     :+
                MOVE    R1, 13
                CALL    ht_put
                MOVE    R1, 10
:
                CALL    ht_put
                JMP     ht_text
ht_put
                CMP     R9, R8
        ?!Z     MOVE    @R9++, R1
                RET

; ht_scheme: the URL at R3: http:// or https://, in either case, passed
; over, with R2 80 or 443, the port, or R2 0, and R3 as it is. Uses R1-R6.
ht_scheme
                MOVE    R4, R3
                MOVE    R5, TEXT_B+4*S_HTTP
:
                MOVE[M] R1, @R5++
        ?Z      JMP     :+
                OR      R6, @R4++, 0x20
                CMP     R6, R1
        ?Z      JMP     :-
                JMP     hs_none
:
                MOVE    R2, 80
                OR      R6, @R4, 0x20
                CMP     R6, 0x73        ; s
        ?Z      MOVE    R2, 443
        ?Z      MOVE    R4++, R4
                CMP     @R4++, 0x3A     ; ://
        ?Z      CMP     @R4++, 0x2F
        ?Z      CMP     @R4++, 0x2F
        ?Z      MOVE    R3, R4
        ?Z      RET
hs_none
                CLR     R2
                RET

; ht_parse: the URL at R3 split into HT_HOST, HT_HEND, HT_AEND, and
; HT_PORT. R1 = 0, with R2 1 for TLS, for https:// or the port 443, and else
; 0, or R1 = MON_E_HTTPURL for no http:// or https://, no host, a blank or
; a control code in it, or a port that is none. Uses R1-R6.
ht_parse
                CALL    ht_scheme
                TST     R2
        ?Z      JMP     hp_bad
                MOVE    @HT_HOST[R12], R3
                CLR     R1              ; TLS
                CMP     R2, 443
        ?Z      ONE     R1
                CLR     R5              ; the first colon
hp_char
                MOVE[M] R4, @R3
        ?!Z     CMP     R4, 0x2F        ; /
        ?!Z     CMP     R4, 0x3F        ; ?
        ?!Z     CMP     R4, 0x23        ; #
        ?Z      JMP     hp_end
                CMP     R4, 0x21
        ?C      JMP     hp_bad
                CMP     R4, 0x3A        ; :
        ?Z      TST     R5
        ?Z      MOVE    R5, R3
                MOVE    R3++, R3
                JMP     hp_char
hp_end
                MOVE    @HT_AEND[R12], R3
                MOVE    R6, R3          ; the end of the host
                TST     R5
        ?Z      JMP     hp_host
                MOVE    R6, R5
                CLR     R2
                MOVE    R5++, R5
:
                CMP     R5, R3
        ?Z      JMP     :+
                SUB     R4, @R5++, 0x30
                CMP     R4, 10
        ?!C     JMP     hp_bad
                ADD     R2, R2, R2      ; R2 is 10 * R2 + the digit
                ADD     R4, R4, R2
                SHL     R2, R2, 2
                ADD     R2, R2, R4
                CMP     R2, 0x10000
        ?!C     JMP     hp_bad
                JMP     :-
:
                TST     R2
        ?Z      JMP     hp_bad          ; port 0, or no digit
hp_host
                CMP     R6, @HT_HOST[R12]
        ?Z      JMP     hp_bad          ; no host
                MOVE    @HT_HEND[R12], R6
                MOVE    @HT_PORT[R12], R2
                CMP     R2, 443
        ?Z      ONE     R1
                MOVE    R2, R1
                CLR     R1
                RET
hp_bad
                MOVE    R1, MON_E_HTTPURL
                RET

; ht_header: the byte R1 of the status line or a header, whose line is kept
; in HT_BUF up to HT_BMAX bytes, and read at its end. After the empty line,
; HT_LINE is -1. R1 = 0, or MON_E_HTTPBAD for an answer that is not HTTP.
; Uses R1-R6.
ht_header
                MOVE    R2, @HT_LINE[R12]
                MOVE    R3, HT_BUF
                CALL    ht_byte
                ADD     R4, R3, R2      ; the line's end
                CMP     R1, 10          ; LF
        ?Z      JMP     :+
                CMP     R2, HT_BMAX
        ?!Z     MOVE    @R4, R1
        ?!Z     ADD     @HT_LINE[R12], R2, 1
                CLR     R1
                RET
:
                CLR     @HT_LINE[R12]
                CLR     @R4
                TST     R2
        ?Z      JMP     :+
                CMP     @--R4, 13       ; CR
        ?Z      CLR     @R4
:
                TST     @HT_STATUS[R12]
        ?Z      JMP     hh_status
                TST     @R3
        ?Z      JMP     hh_empty
                MOVE    R1, TEXT_B+4*S_HTLEN
                CALL    ht_name
        ?Z      JMP     hh_length
                MOVE    R1, TEXT_B+4*S_HTENC
                CALL    ht_name
        ?Z      JMP     hh_coding
                MOVE    R1, TEXT_B+4*S_HTLOC
                CALL    ht_name
        ?!Z     JMP     hh_ok
; Location, without the blanks at its end
                MOVE    R1, R3
                MOVE    R3, HT_LOCB
                CALL    ht_byte
                PUSH    R3
                MOVE    R4, R3
                MOVE    R3, R1
                CALL    ht_copy
                ONE     @HT_LOC[R12]
        ?!Z     MOVE    @HT_LOC[R12], 2
        ?Z      DEC     R4, R4          ; the 0 after it
                POP     R3
:
                CMP     R4, R3
        ?Z      JMP     hh_ok
                CMP     @--R4, 0x21
        ?C      CLR     @R4
        ?C      JMP     :-
hh_ok
                CLR     R1
                RET
; Content-Length: its digits. With none, or for 200 MB or more, it counts
; as no header
hh_length
                NOT     R5, R0
                CLR     R4
:
                SUB     R2, @R3++, 0x30
                CMP     R2, 10
        ?!C     JMP     :+
                CMP     R4, 200000000
        ?!C     NOT     R5, R0
        ?!C     JMP     :+
                ADD     R4, R4, R4
                ADD     R2, R2, R4
                SHL     R4, R4, 2
                ADD     R4, R4, R2
                MOVE    R5, R4
                JMP     :-
:
                MOVE    @HT_LENGTH[R12], R5
                MOVE    @HT_LEFT[R12], R5
                JMP     hh_ok
; Transfer-Encoding: chunked
hh_coding
                MOVE    R1, TEXT_B+4*S_HTCHUNK
                CALL    ht_match
        ?Z      MOVE    @HT_CHUNK[R12], CH_SIZE
                JMP     hh_ok
; The empty line: the body, or after a status of 1xx the next status line
hh_empty
                CMP     @HT_STATUS[R12], 200
        ?C      CLR     @HT_STATUS[R12]
        ?C      JMP     hh_ok
                NOT     @HT_LINE[R12], R0
                TST     @HT_CHUNK[R12]
        ?Z      JMP     hh_ok
                NOT     @HT_LENGTH[R12], R0  ; the chunks count, not Content-Length
                CLR     @HT_LEFT[R12]
                JMP     hh_ok
; The status line, HTTP/ and the version, a blank, and the 3 digits
hh_status
                MOVE    R1, TEXT_B+4*S_HTVER
                CALL    ht_match
        ?!Z     JMP     hh_bad
:
                MOVE[M] R1, @R3++
        ?Z      JMP     hh_bad
                CMP     R1, 0x20
        ?!Z     JMP     :-
                CLR     R4
                MOVE    R5, 3
:
                SUB     R2, @R3++, 0x30
                CMP     R2, 10
        ?!C     JMP     hh_bad
                ADD     R4, R4, R4
                ADD     R2, R2, R4
                SHL     R4, R4, 2
                ADD     R4, R4, R2
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                CMP     R4, 100
        ?C      JMP     hh_bad
                MOVE    @HT_STATUS[R12], R4
                JMP     hh_ok
hh_bad
                MOVE    R1, MON_E_HTTPBAD
                RET

; ht_name: Z when the line in HT_BUF is the header of the name at the byte
; address R1, in lower case with its colon, with R3 at its value, after the
; blanks. ht_match: Z when the bytes at R3 start with the text at R1, in
; lower case, in any case, with R3 after it and after the blanks. Use R1 and
; R3-R6.
ht_name
                MOVE    R3, HT_BUF
                CALL    ht_byte
ht_match
                MOVE[M] R4, @R1++
        ?Z      JMP     :+
                MOVE    R5, @R3++
                SUB     R6, R5, 0x41
                CMP     R6, 26
        ?C      ADD     R5, R5, 0x20    ; in lower case
                CMP     R5, R4
        ?Z      JMP     ht_match
                RET
:
                CMP     @R3, 0x20
        ?!Z     CMP     @R3, 9          ; TAB
        ?Z      MOVE    R3++, R3
        ?Z      JMP     :-
                CMP     R0, R0          ; Z
                RET

; ht_chunk: the byte R1 between two chunks. R1 = 0, with HT_CHUNK CH_DATA
; once the chunk's bytes follow, HT_LEFT of them, MON_E_TEOF for the last
; chunk, of size 0, whose trailer is not read, or MON_E_HTTPBAD. Uses R1-R4.
ht_chunk
                MOVE    R4, @HT_CHUNK[R12]
                CMP     R4, CH_CRLF
        ?!Z     JMP     :+
                CMP     R1, 13
        ?Z      JMP     hh_ok
                CMP     R1, 10
        ?!Z     JMP     hh_bad
                MOVE    @HT_CHUNK[R12], CH_SIZE
                JMP     hh_ok
:
                CMP     R1, 10
        ?Z      JMP     :++
                CMP     R4, CH_EXT
        ?Z      JMP     hh_ok
                SUB     R2, R1, 0x30
                CMP     R2, 10
        ?C      JMP     :+
                OR      R2, R1, 0x20
                SUB     R2, R2, 0x61
                CMP     R2, 6
        ?C      ADD     R2, R2, 10
        ?C      JMP     :+
                CMP     R4, CH_SIZE     ; no digit: the rest of the line
        ?Z      JMP     hh_bad
                MOVE    @HT_CHUNK[R12], CH_EXT
                JMP     hh_ok
:
                MOVE    R3, @HT_LEFT[R12]
                CMP     R3, 0x01000000
        ?!C     JMP     hh_bad          ; more than any body
                SHL     R3, R3, 4
                OR      @HT_LEFT[R12], R3, R2
                MOVE    @HT_CHUNK[R12], CH_DIGITS
                JMP     hh_ok
:
                CMP     R4, CH_SIZE
        ?Z      JMP     hh_bad          ; a line with no size
                MOVE    R1, MON_E_TEOF
                TST     @HT_LEFT[R12]
        ?Z      RET
                MOVE    @HT_CHUNK[R12], CH_DATA
                JMP     hh_ok

; ht_redirect: after the headers, the next hop of a status 301, 302, 303,
; 307, or 308 with a Location, up to HT_HOPS_MAX of them, after which
; HT_LINE is 0 again. An answer is left as it is, with its status, when its
; Location is no URL of http:// or https://, or is too long, or goes from
; TLS to a connection without it. R1 = 0, or the error of ht_connect. Uses
; R1-R9.
ht_redirect
                SUB     R1, @HT_STATUS[R12], 301
                CMP     R1, 3           ; 301 to 303
        ?C      JMP     :+
                SUB     R1, R1, 6
                CMP     R1, 2           ; 307 and 308
        ?!C     JMP     hh_ok
:
                CMP     @HT_LOC[R12], 1
        ?!Z     JMP     hh_ok
                CMP     @HT_HOPS[R12], HT_HOPS_MAX
        ?!C     JMP     hh_ok
                CALL    ht_resolve
        ?!Z     JMP     hh_ok
                MOVE    R3, HT_BUF
                CALL    ht_byte
                CALL    ht_parse
                TST     R1
        ?!Z     JMP     hh_ok
                CMP     R2, @HT_TLS[R12]
        ?C      JMP     hh_ok           ; from TLS to none
                MOVE    R3, HT_URL
                CALL    ht_byte
                MOVE    R4, R3
                MOVE    R3, HT_BUF
                CALL    ht_byte
                CALL    ht_copy
                ADD     @HT_HOPS[R12], @HT_HOPS[R12], 1
                CALL    ht_drop
                JMP     ht_connect      ; which returns to the caller

; ht_resolve: the URL of the Location at HT_LOCB, from the URL at HT_URL,
; whose HT_HOST and HT_AEND are those of ht_parse, written to HT_BUF, as RFC
; 3986 joins them, but that ./ and ../ count at the start of a relative path
; alone. Z when it fits, else Z clear, also for another scheme, and for a
; Location that is empty or a fragment. Uses R1-R9.
ht_resolve
                MOVE    R3, HT_URL
                CALL    ht_byte
                MOVE    R7, R3          ; the first byte of the URL to keep,
                MOVE    R8, R3          ; and the end of those kept
                MOVE    R3, HT_LOCB
                CALL    ht_byte
                MOVE    R9, R3          ; the Location's next byte
                CALL    ht_scheme
                TST     R2
        ?!Z     JMP     hv_join         ; a whole URL
                MOVE[M] R1, @R9
        ?Z      JMP     hv_no
                CMP     R1, 0x23        ; #
        ?Z      JMP     hv_no
                CMP     R1, 0x2F        ; /
        ?!Z     JMP     :+
                MOVE    R8, @HT_AEND[R12]
                CMP     @1[R9], 0x2F    ; //, another host
        ?Z      SUB     R8, @HT_HOST[R12], 2
                JMP     hv_join
:
                MOVE    R3, R9          ; another scheme, a colon before any / or ?
:
                MOVE[M] R1, @R3++
        ?!Z     CMP     R1, 0x2F
        ?!Z     CMP     R1, 0x3F
        ?!Z     CMP     R1, 0x23
        ?Z      JMP     :+
                CMP     R1, 0x3A
        ?!Z     JMP     :-
hv_no
                CMP     R0, 1           ; not Z
                RET
:
; A query, after the URL's path, or a relative path, after its last /
                MOVE    R3, @HT_AEND[R12]
                MOVE    R8, R3
:
                MOVE[M] R1, @R3++
        ?!Z     CMP     R1, 0x3F
        ?!Z     CMP     R1, 0x23
        ?Z      JMP     :+
                CMP     R1, 0x2F
        ?Z      MOVE    R8, R3          ; after the /
                JMP     :-
:
                CMP     @R9, 0x3F
        ?Z      DEC     R8, R3
        ?Z      JMP     hv_join
hv_dots
                CMP     @R9, 0x2E       ; .
        ?!Z     JMP     hv_join
                CMP     @1[R9], 0x2F
        ?Z      ADD     R9, R9, 2       ; ./
        ?Z      JMP     hv_dots
                CMP     @1[R9], 0x2E
        ?Z      CMP     @2[R9], 0x2F
        ?!Z     JMP     hv_join
                ADD     R9, R9, 3       ; ../
                ADD     R2, @HT_AEND[R12], 1
:
                CMP     R2, R8
        ?!C     JMP     hv_dots         ; at the first / of the path, or none
                DEC     R8, R8
                CMP     @-1[R8], 0x2F
        ?!Z     JMP     :-
                JMP     hv_dots
; The bytes from R7 up to R8, a / when the URL has no path before a
; relative one, and the Location from R9
hv_join
                MOVE    R3, HT_BUF
                CALL    ht_byte
                MOVE    R4, R3
                ADD     R5, R3, HT_UMAX
:
                CMP     R7, R8
        ?Z      JMP     :+
                MOVE    @R4++, @R7++
                JMP     :-
:
                CMP     R8, @HT_AEND[R12]
        ?!Z     JMP     :+
                CMP     @R9, 0x2F
        ?!Z     CMP     @R9, 0x3F
        ?!Z     MOVE    @R4++, 0x2F
:
                CMP     R4, R5
        ?!C     JMP     hv_no           ; too long
                MOVE[M] @R4++, @R9++
        ?!Z     JMP     :-
                RET                     ; Z

; The scheme, in lower case, for ht_scheme; the texts of the request, with
; | for each line's end; and of the answer, in lower case, for ht_match
S_HTTP          .ASCII_B 'http'
                .DAT    0
S_HTGET         .ASCII_B 'GET '
                .DAT    0
S_HTHOST
                .ASCII_B ' HTTP/1.0|Host: '
                .DAT    0
S_HTAGENT
                .ASCII_B '|User-Agent: NiceMon/'
S_HTEND         .ASCII_B '|Connection: close||'
                .DAT    0
S_HTVER         .ASCII_B 'http/'
S_HTLEN         .ASCII_B 'content-length:'
S_HTENC         .ASCII_B 'transfer-encoding:'
S_HTLOC         .ASCII_B 'location:'
S_HTCHUNK
                .ASCII_B 'chunked'
