; A fetch over HTTPS from real hosts, doc/TLS.md's stage 2 step 6 and
; stage 4 step 4, for a MEGA65 with the network: for each host of
; fc.hosts, dns_lookup, tcp_open on port 443, tls_open, a request of
; HTTP/1.0, and tls_recv up to the end. It prints a line for each: the
; host, tls_open's result, the milliseconds of the connection and the
; handshake, the bytes of the answer, the milliseconds of the answer, and
; the answer's first line.
; Run it with nicemon.py run --eth IP --monitor tls/build/fetch.bin. The
; Makefile joins nice_cpu's start_mon.nasm before it, and the monitor's
; monlib.nasm, mon.nasm, and nice_cpu's lib.nasm after it.

FC_CB           .EQU    0x44000         ; the control block, with rings of 16384 and 4096 bytes
FC_SIZES        .EQU    0x40001000
FC_BUF          .EQU    0x4C000         ; the bytes received, a chunk at a time
FC_BUFB         .EQU    0x20000000+4*FC_BUF
FC_REQ          .EQU    0x4D000         ; the request, packed
FC_REQB         .EQU    0x20000000+4*FC_REQ
FC_HOST         .EQU    0x4D800         ; the host's name, packed
FC_HOSTB        .EQU    0x20000000+4*FC_HOST
FC_LINE         .EQU    0x4DC00         ; the answer's first line, a character a word
FC_LINEMAX      .EQU    70
FC_IP           .EQU    0x4DD00
FC_CFG          .EQU    0x4DD04         ; 4 words of net_config
FC_DEAD         .EQU    0x4DD08         ; the time when a host's limit ends
FC_US           .EQU    0xFFFFFF44
FC_LIMIT        .EQU    30000000        ; a host's limit, 30 s

_main
                MOVE    R1, FC_CFG      ; DHCP when the board has no DNS server
                CALL    _mon_net_config
                TST     @FC_CFG+3
        ?!Z     JMPR    :+
                CALL    _mon_net_dhcp
:
                MOVE    R9, fc.hosts
fc.next
                MOVE[M] R10, @R9++      ; the host, a character a word
        ?Z      JMP     fc.end
                MOVE    R11, @R9++      ; and the path
                MOVE    R1, R10
                CALL    _io_puts
                MOVE    R1, 0x3A
                CALL    _mon_putc
                MOVE    R1, R10         ; the name, packed
                MOVE    R2, FC_HOSTB
                CALL    fc.copy
                CLR     @R2
                MOVE    R2, FC_REQB     ; the request
                MOVE    R1, fc.get
                CALL    fc.copy
                MOVE    R1, R11
                CALL    fc.copy
                MOVE    R1, fc.host
                CALL    fc.copy
                MOVE    R1, R10
                CALL    fc.copy
                MOVE    R1, fc.tail
                CALL    fc.copy
                SUB     R8, R2, FC_REQB  ; its bytes
                MOVE    R1, FC_HOSTB
                MOVE    R2, FC_IP
                CALL    _mon_dns_lookup
                TST     R1
        ?!Z     JMP     fc.fail
                MOVE    R7, @FC_US      ; the start
                MOVE    R1, FC_CB
                MOVE    R2, @FC_IP
                MOVE    R3, 443
                MOVE    R4, FC_SIZES
                CALL    _mon_tcp_open
                TST     R1
        ?N      JMP     fc.fail
                MOVE    R12, R1         ; the handle
                MOVE    R2, FC_HOSTB
                CALL    _mon_tls_open
                MOVE    R6, R1
                MOVE    R1, 0x20        ; tls_open's result
                CALL    _mon_putc
                MOVE    R1, R6
                CALL    fc.dec
                TST     R6
        ?!Z     JMP     fc.abort
                SUB     R1, @FC_US, R7  ; the milliseconds of the handshake
                CALL    fc.ms
                MOVE    R7, @FC_US
                MOVE    R1, R12
                MOVE    R2, FC_REQB
                MOVE    R3, R8
                CALL    _mon_tls_send
                CMP     R1, R8
        ?!Z     JMP     fc.close
                CLR     R8              ; the bytes of the answer
                CLR     R10             ; the characters of its first line, and
                CLR     R11             ; whether it ended
                ADD     @FC_DEAD, R7, FC_LIMIT
fc.recv
                MOVE    R1, R12
                MOVE    R2, FC_BUFB
                MOVE    R3, 4096
                CALL    _mon_tls_recv
                TST     R1
        ?N      JMPR    fc.done
        ?!Z     JMPR    fc.got
                CALL    _mon_net_poll
                SUB[M]  R1, @FC_US, @FC_DEAD
        ?N      JMPR    fc.recv
                MOVE    R1, -1
                JMPR    fc.done
fc.got
                ADD     R8, R8, R1
                MOVE    R2, FC_BUFB     ; the first line, up to CR or LF
:
                TST     R11
        ?!Z     JMPR    fc.recv
                CMP     R10, FC_LINEMAX
        ?Z      MOVE    R11, 1
        ?Z      JMPR    fc.recv
                MOVE    R3, @R2++
                CMP     R3, 0x0D
        ?Z      MOVE    R11, 1
                CMP     R3, 0x0A
        ?Z      MOVE    R11, 1
                TST     R11
        ?!Z     JMPR    fc.recv
                ADD     R4, R10, FC_LINE
                MOVE    @R4, R3
                ADD     R10, R10, 1
                SUB[M]  R1, R1, 1
        ?!Z     JMPR    :-
                JMPR    fc.recv
fc.done
                MOVE    R6, R1          ; the last result, MON_E_TEOF at the end
                MOVE    R1, 0x20
                CALL    _mon_putc
                MOVE    R1, R6
                CALL    fc.dec
                MOVE    R1, 0x20        ; the bytes
                CALL    _mon_putc
                MOVE    R1, R8
                CALL    _io_putdec
                SUB     R1, @FC_US, R7  ; and the milliseconds of the answer
                CALL    fc.ms
                MOVE    R1, 0x20
                CALL    _mon_putc
                ADD     R1, R10, FC_LINE
                CLR     @R1
                MOVE    R1, FC_LINE
                CALL    _io_puts
fc.close
                MOVE    R1, R12
                CALL    _mon_tls_close
                MOVE    R1, R12         ; the handle is freed once its FIN is
                MOVE    R2, 1           ; acknowledged: aborted for the next host
                CALL    _mon_tcp_close
                CALL    _io_crlf
                JMP     fc.next
fc.abort
                MOVE    R1, R12
                MOVE    R2, 1
                CALL    _mon_tcp_close
                CALL    _io_crlf
                JMP     fc.next
fc.fail
                MOVE    R6, R1
                MOVE    R1, 0x20
                CALL    _mon_putc
                MOVE    R1, R6
                CALL    fc.dec
                CALL    _io_crlf
                JMP     fc.next
fc.end
                CLR     R1
                RET

; fc.copy: the text at R1, a character a word up to a 0 word, to the bytes
; from R2 on, with CR LF for each |. R2 = the byte after them. Uses R1-R3.
fc.copy
                MOVE[M] R3, @R1++
        ?Z      RET
                CMP     R3, 0x7C
        ?Z      MOVE    @R2++, 0x0D
        ?Z      MOVE    R3, 0x0A
                MOVE    @R2++, R3
                JMPR    fc.copy

; fc.dec: R1 in decimal, with a sign. Uses R1-R6.
fc.dec
                TST     R1
        ?!N     JMP     _io_putdec
                MOVE    R6, R1
                MOVE    R1, 0x2D
                CALL    _mon_putc
                SUB     R1, 0, R6
                JMP     _io_putdec

; fc.ms: a space, then the microseconds R1 as milliseconds, and "ms". Uses
; R1-R6.
fc.ms
                MOVE    R6, R1
                MOVE    R1, 0x20
                CALL    _mon_putc
                MOVE    R1, R6
                MOVE    R2, 1000
                CALL    __udiv
                CALL    _io_putdec
                MOVE    R1, fc.unit
                JMP     _io_puts

; The hosts, each its name and its path, up to a 0
fc.hosts
                .DAT    fc.h1, fc.p1, fc.h2, fc.p2, fc.h3, fc.p3, fc.h4, fc.p4, fc.h5, fc.p5
                .DAT    fc.h6, fc.p6, fc.h7, fc.p7, 0
fc.h1           .ASCII_L 'feeds.bbci.co.uk'
fc.p1           .ASCII_L '/news/rss.xml'
fc.h2           .ASCII_L 'wttr.in'
fc.p2           .ASCII_L '/Copenhagen?format=3'
fc.h3           .ASCII_L 'feeds.arstechnica.com'
fc.p3           .ASCII_L '/arstechnica/index'
fc.h4           .ASCII_L 'example.com'  ; and those whose chains are ECDSA's
fc.p4           .ASCII_L '/'
fc.h5           .ASCII_L 'www.cloudflare.com'
fc.p5           .ASCII_L '/robots.txt'
fc.h6           .ASCII_L 'github.com'
fc.p6           .ASCII_L '/robots.txt'
fc.h7           .ASCII_L 'news.ycombinator.com'
fc.p7           .ASCII_L '/robots.txt'
fc.get          .ASCII_L 'GET '
fc.host         .ASCII_L ' HTTP/1.0|Host: '
fc.tail         .ASCII_L '|User-Agent: curl/8.5.0|Connection: close||'
fc.unit         .ASCII_L ' ms'
