; BASIC's statements of the network, which the Makefile joins after
; basic_cmd.nasm (basic.nasm's header): DHCP, on net_dhcp, net_config, and
; net_servers; NTP, which sets the clock from a time server (issue #127),
; on dns_lookup, the UDP entries, and clock_set, with clock_zone and
; clock_ntp of basic_time.nasm; LOAD "NAME.BIN", "IP", which reads a
; .bin file from a TFTP server on the UDP entries as LOAD "NAME.BIN"
; reads one from the card, and DIR "IP", its listing (issue #84); and
; SAVE "NAME", "IP" and BSAVE "NAME", A, N, "IP", which write a file to
; the server (issue #155); UDP OPEN, UDP SEND, UDP CLOSE, UDP$,
; UDPIP$, and UDPPORT, a program's datagrams (issue #194); TCP LISTEN,
; TCP OPEN, TCP SEND, TCP CLOSE, TCP$, TCPSTATE, and TCPIP$, a program's
; connections (issue #207); and with SSH, TCPUSER$, TCPCOLS, TCPROWS, and
; SSHKEY$ (issue #245), and TCPKEY$ (issue #250). They reach the monitor through the
; entries of the dispatch table alone (issue #152).
;
; The statements are routines as those of basic_cmd.nasm are, which
; basic.nasm calls with their arguments in R1-R3. IP, which shows and
; writes the IP address, is in basic_cmd.nasm, with MAC and MAC$; IP$,
; the address as a string, is here, beside UDPIP$ (issue #265). TFTP
; takes its bytes with bin_char of basic_cmd.nasm, as LOAD from the card
; does, and gets those of a write from flush, as SAVE to the card writes
; them.

NTP_PORT        .EQU    123             ; the time server's UDP port (RFC 4330)
NTP_TRIES       .EQU    3               ; the queries that NTP sends
NTP_WAIT        .EQU    2000000         ; the microseconds it waits after each
E_NTPTIME       .EQU    -60             ; the errors of NTP, which no entry returns: no answer,
E_NTPBAD        .EQU    -61             ; an answer that is not to be trusted, or a time that the clock does not take,
E_NTPKOD        .EQU    -62             ; and a kiss-o'-death
TFTP_PORT       .EQU    69              ; the TFTP server's port (RFC 1350)
TFTP_TRIES      .EQU    5               ; the sends of a packet that TFTP waits for an answer to
TFTP_WAIT       .EQU    1000000         ; the microseconds it waits after each
TFTP_PKT        .EQU    96              ; the words of V_TPKT
TFTP_MAX        .EQU    516             ; the bytes of a packet received at most, the words of V_TBUF
E_TNOANS        .EQU    -63             ; the errors of TFTP, which no entry returns: no answer,
E_TERROR        .EQU    -64             ; and an ERROR of the server

; UDP's endpoint for a program (issue #194, doc/BASIC.md, "UDP"): the
; monitor's one endpoint, entries 16 to 19. V_UDP is the port that UDP
; OPEN opened it on, or 0 while it is closed. NTP and TFTP open the same
; endpoint on a port of their own, and close it with udp_end, which opens
; the program's port again; a datagram that comes for it meanwhile is
; lost. V_USRC is the source of the datagram that UDP$ gave last, its IP
; address and its port, for UDPIP$ and UDPPORT, and V_UDST the address
; of UDP SEND's A$.
V_UDP           .EQU    0xFFFFE895      ; the program's port, or 0
V_USRC          .EQU    0xFFFFE896      ; the last datagram's source, 2 words
V_UDST          .EQU    0xFFFFE898      ; UDP SEND's address
UDP_MAX_STR     .EQU    255             ; the bytes of a datagram that UDP$ takes, a string's most
T_OPEN          .EQU    K_SEP*K+7       ; the tokens of UDP's OPEN,
T_SEND          .EQU    K_SEP*K+8       ; SEND,
T_CLOSE         .EQU    K_SEP*K+9       ; and CLOSE,
T_UDPS          .EQU    K_SFN*K+12      ; of UDP$,
T_UDPIPS        .EQU    K_SFN*K+13      ; of UDPIP$,
T_UDPPORT       .EQU    K_FN*K+0x200003  ; of UDPPORT,
T_SSHKS         .EQU    K_SFN*K+23      ; of SSHKEY$,
T_IPS           .EQU    K_SFN*K+24      ; of IP$,
T_MACS          .EQU    K_SFN*K+25      ; and of MAC$ (basic_cmd.nasm)

; UDP OPEN [P], UDP SEND A$, P, D$, UDP CLOSE, and UDP alone, which
; shows the port, or 0 while the endpoint is closed. OPEN opens it with
; udp_open, entry 16, on port P, or with no P on a free one from 49152,
; and opens it again on another port. SEND looks up A$, a name or an IP
; address, with dns_lookup, entry 25, and sends the characters of D$, a
; byte each, with udp_send, entry 17. A failure is raised with io_fail.
st_udp
                CALL    at_end
        ?Z      JMP     udp_show
                MOVE    R8++, R8
                CMP     R1, T_OPEN
        ?Z      JMP     udp_open
                CMP     R1, T_CLOSE
        ?Z      JMP     udp_close
                CMP     R1, T_SEND
        ?!Z     JMP     err_syntax
                ONE     R12
                CALL    k_string        ; R1 A$, and a 0 after it
        ?!Z     JMP     err_syntax
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; P
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sexpr           ; D$
                CALL    stmt_end
                POP     R9              ; P, which dns_lookup keeps
                POP     R1
                MOVE    R2, V_UDST
                CALL    DNS_LOOKUP
                TST     R1
        ?!Z     JMP     io_fail
                CALL    s_top           ; R1 D$, and R2 its length
                DEC     @V_SSP, @V_SSP
                MOVE    R3, R1
                MOVE    R4, R2
                MOVE    R1, @V_UDST
                MOVE    R2, R9
                CALL    UDP_SEND
                TST     R1
        ?N      JMP     io_fail
                RET
udp_open
                CALL    at_end
        ?Z      CLR     R1              ; no P, which sets Z
        ?!Z     CALL    eval_word       ; P
                PUSH    R1
                CALL    stmt_end
                POP     R1
                CALL    UDP_OPEN
                TST     R1
        ?N      JMP     io_fail
                MOVE    @V_UDP, R1
                RET
udp_close
                CALL    stmt_end
                CLR     @V_UDP
                JMP     UDP_CLOSE       ; which returns to the caller
udp_show
                CALL    stmt_end
                MOVE    R1, @V_UDP
                CALL    putdec
                JMP     _io_crlf        ; which returns to the caller

; UDP$: the next datagram, up to UDP_MAX_STR bytes, a character each, by
; udp_recv, entry 18, which does not wait, or "" when none waits, with
; its source at V_USRC; a closed endpoint is raised with io_fail
f_udps
                MOVE    R1, V_TBUF
                MOVE    R2, UDP_MAX_STR
                MOVE    R3, V_USRC
                CALL    UDP_RECV
                TST     R1
        ?N      JMP     io_fail
                MOVE[M] R2, R1
        ?Z      JMP     s_push          ; "", with no block of the heap
                MOVE    R1, V_TBUF
                JMP     s_text

; IP$: the Ethernet station's IP address, as IP shows it, with dots, or
; 0.0.0.0 while it has none (issue #265)
f_ips
                MOVE    R5, @E_IP
                JMP     s_ip

; UDPIP$: the IP address of the last datagram's source, with dots, through
; putc into V_SCR, or 0.0.0.0 before the first. s_ip: that of the IP
; address R5.
f_udpip
                MOVE    R5, @V_USRC
s_ip
                MOVE    @V_SPOS, V_SCR
                MOVE    R6, 4           ; the bytes left
:
                ROL     R5, R5, 8       ; the top byte to the bottom
                AND     R1, R5, 0xFF
                CALL    putdec
                DEC[M]  R6, R6
        ?Z      JMP     s_scr
                MOVE    R1, 0x2E        ; .
                CALL    putc
                JMP     :-

; udp_end: the endpoint closed with udp_close, entry 19, for NTP and
; TFTP, and opened again on the program's port, V_UDP, if it had one.
; R1 = 0. Uses R1-R6.
udp_end
                CALL    UDP_CLOSE
                MOVE[M] R1, @V_UDP
        ?!Z     CALL    UDP_OPEN
                CLR     R1
                RET

; prog_drop: UDP's endpoint closed, and the channels of TCP with a reset,
; and then the channels of the files with ch_drop (basic_file.nasm), for
; drop_run, the break key, and prog_end. Keeps every register, as ch_drop
; does.
prog_drop
                PUSH    R1
                PUSH    R2
                PUSH    R3
                PUSH    R4
                PUSH    R5
                PUSH    R6
                PUSH    R7
                PUSH    R8
                TST     @V_UDP
        ?Z      JMP     :+
                CLR     @V_UDP
                CALL    UDP_CLOSE
:
                ONE     R8
                CALL    tch_each
                POP     R8
                POP     R7
                POP     R6
                POP     R5
                POP     R4
                POP     R3
                POP     R2
                POP     R1
                JMP     ch_drop

; prog_end: prog_drop after tch_bye, for END and the end of a program.
; Uses R1-R6.
prog_end
                CALL    tch_bye
                JMP     prog_drop

; tch_bye: the closes of SSH that a reset would cut off, for prog_end and
; the end of a typed line (issue #271). Each channel with SSH that TCP
; CLOSE closed while its session was open, SSH_LINGER, goes on by a step
; of ssh_state while it gives MON_TCP_CLOSING: its last packets, and the
; wait for the client's close. All of them have TCH_BYE together, and one
; that closes still after it is reset, so that no later call waits for it
; again. A session that failed, and a channel without SSH, are passed
; over. R8 is 1 when a channel closes still, R9 the limit, and R10 1 in
; the round of the resets. Uses R1-R6.
tch_bye
                CALL    tch_any
        ?Z      RET                     ; no channel is open
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                ADD     R9, @TIME_LO, TCH_BYE
                CLR     R10
tb_round
                CLR     R8
                MOVE    R7, V_TCH
tb_channel
                MOVE[M] R6, @R7
        ?Z      JMP     tb_next         ; closed
                MOVE    R1, @R6
                CMP     R1, PROGRAM
        ?C      JMP     tb_next         ; without SSH
                AND[M]  R0, @SSH_FLAGS[R1], SSH_LINGER
        ?Z      JMP     tb_next
                CALL    tch_at          ; a step, which closes the channel once it is free
                CMP     R1, TCH_CLOSING
        ?!Z     JMP     tb_next
                ONE     R8
                TST     R10
        ?Z      JMP     tb_next
                CALL    tch_close       ; the time is up: a reset, as R8 is 1
tb_next
                MOVE    R7++, R7
                CMP     R7, V_TCH+TCH_N
        ?!Z     JMP     tb_channel
                TST     R8
        ?Z      JMP     :+              ; none closes still
                TST     R10
        ?!Z     JMP     :+              ; all are reset
                SUB[M]  R0, @TIME_LO, R9
        ?!N     ONE     R10
                JMP     tb_round
:
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; TCP's channels for a program (issue #207, doc/BASIC.md, "TCP"): the
; monitor's 4 connections, entries 26 to 31. Channel N, 1 to 4, has the
; word V_TCH-1+N: the address of its block, or 0 while it is closed. The
; block is one of the heap (basic_str.nasm), pinned: its back word is
; TAG_PIN plus N less 1, and the sweep leaves it in its place while the
; channel's word has its address, so that the closes need only clear the
; word. The block is the handle, then the monitor's control block of
; TCP_CB words, which is the ROM's while the handle is not free, and the
; two rings, packed. A channel whose handle the monitor has freed, by a
; close that ended, or by a reset, is closed when tch finds it so. As
; the monitor gives out the first free handle, TCP LISTEN and TCP OPEN
; do that for every channel first, and after the entry close any other
; channel with the handle it gave, as the entry's poll may have freed
; it, so that no two channels have one handle (issue #243). While a
; channel is open, poll_key and key_con call net_poll.
;
; A channel of TCP OPEN with TLS (issue #235, doc/TLS.md) is the one
; whose word V_TLSCH has: its TCP, SEND, TCP$, TCPSTATE, and CLOSE go to
; the entries 47 to 50, tls_send to tls_close. One connection of TLS is
; open at a time, as the monitor has one TLS area, which HTTP$ takes for
; its call through the monitor's HTTP client. Each way that a channel closes, or that BASIC forgets
; it, frees the TLS area too, with tls_close of -1 where the handle is
; gone or aborted. A failure of TLS on the channel, MON_E_NOTLS to
; MON_E_TLSCERT, which tls_fail gives the numbers E_TLSNO to E_TLSCERT,
; resets it, and is raised, with the alert's number in V_HSTAT.
;
; A channel of TCP LISTEN with SSH (issue #245, doc/SSH.md) has a session
; block of MON_SSH_WORDS words after its rings, and the first word of its
; block is the address of the session block, PROGRAM or above, in the
; place of the handle: its TCP, SEND, TCP$, TCPSTATE, and CLOSE go to the
; entries 64 to 67, ssh_state to ssh_close, and each of them takes the
; handshake a step further. A failure of SSH on the channel,
; MON_E_SSHPROTO to MON_E_SSHTIME, closes it, and is raised by the
; statement or the function on that channel that meets it, not by one on
; another. TCP$ gives the bytes that came before it first. TCP CLOSE and
; a failure start the session's close and do not wait (issue #271): the
; channel is in MON_TCP_CLOSING until a later TCPSTATE finds it closed,
; and tch_bye goes on with the close where a reset would cut it off, at
; END, a program's end, and a typed line's. A channel of
; TCP OPEN with SSH (issue #250) is a client's, and works likewise, with
; the failures MON_E_SSHSIG and MON_E_SSHAUTH as well. Its code is that of
; the TLS image, or of SSH.BIN at SSH_RAM, below which the program has set
; HIMEM, on a board without the image.
V_TCH           .EQU    0xFFFFE914      ; the block of each channel, or 0, TCH_N words
V_TLSCH         .EQU    0xFFFFE7DD      ; the word of V_TCH of the channel with TLS, or 0
TCH_N           .EQU    4               ; the channels, as many as the monitor's connections
TCP_CB          .EQU    32              ; the words of the monitor's control block before its rings
TCH_RIP         .EQU    6               ; in a block: the peer's IP address, the control block's word 5
SSH_H           .EQU    1               ; in a session block: its TCP handle, or -1 (ssh_common.nasm's SB_HANDLE)
SSH_FLAGS       .EQU    20              ; and its flags (SB_FLAGS),
SSH_CLIENT      .EQU    2048            ; with F_CLIENT of a session of ssh_connect,
SSH_LINGER      .EQU    1024            ; and F_LINGER of one that ssh_close closed while it was open
SSH_USER        .EQU    64              ; the longest name of a login,
SSH_NAME        .EQU    17              ; whose words, with a 0 byte, follow a client's session block
SSH_TERM        .EQU    80*65536+ROWS   ; the terminal that TCP OPEN with SSH tells the host, the screen's size
V_TINF          .EQU    V_TBUF+256      ; what ssh_info and ssh_hostkey write, 20 words,
TINF_COLS       .EQU    17              ; and in it the terminal's columns,
TINF_ROWS       .EQU    18              ; and its rows
TCH_RINGS       .EQU    0x02000200      ; the rings without R and S, 512 bytes each
TCH_CLOSING     .EQU    4               ; MON_TCP_CLOSING, of tcp_state and ssh_state
TCH_BYE         .EQU    3000000         ; the longest that tch_bye goes on with the closes of SSH, 3 s
TCH_WAIT        .EQU    10000000        ; the microseconds that TCP SEND waits for a peer that takes nothing
TS_LISTEN       .EQU    5               ; the state of a handle that listens
T_LISTEN        .EQU    K_SEP*K+10      ; the tokens of LISTEN,
T_TLS           .EQU    K_SEP*K+11      ; of TLS,
T_SSH           .EQU    T_TLS+1         ; of SSH,
T_TCPS          .EQU    K_SFN*K+19      ; of TCP$,
T_TCPIPS        .EQU    K_SFN*K+20      ; of TCPIP$,
T_TCPSTATE      .EQU    K_SNUM*K+9      ; and of TCPSTATE

; TCP LISTEN#N, P [, R, S] [, SSH], TCP OPEN#N, H$, P [, R, S] [, TLS | SSH],
; TCP SEND#N, A$ [, K], and TCP CLOSE [#N [, 1]], each a routine below
st_tcp
                MOVE    R1, @R8++
                CMP     R1, T_LISTEN
        ?Z      JMP     tcp_listen
                CMP     R1, T_OPEN
        ?Z      JMP     tcp_open
                CMP     R1, T_SEND
        ?Z      JMP     tcp_send
                CMP     R1, T_CLOSE
        ?!Z     JMP     err_syntax
; TCP CLOSE: tcp_close, entry 30, of channel N, with 0 to close or 1 to
; reset, which closes the channel at once; or without N, of every
; channel, to close. A closed channel is passed over.
                CALL    at_end
        ?!Z     JMP     :+
                CALL    stmt_end
                CLR     R8
                JMP     tch_each        ; which returns to the caller
:
                CALL    tch_hash        ; N
                PUSH    R1
                CLR     R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word       ; 0 or 1
                CMP     R1, 2
        ?!C     JMP     err_quant
:
                PUSH    R1
                CALL    stmt_end
                POP     R8
                POP     R1
                CALL    tch
                TST     R6
        ?Z      RET                     ; closed
; tch_close: tcp_close of the channel R7 of the block R6, with R8 0 to
; close, or 1 to reset, which closes the channel too. With TLS, a close
; is tls_close, which sends close_notify first, and a reset frees the TLS
; area, then resets. With SSH, either is ssh_close, and a close does the
; first step of the session's end with ssh_state, so that its last
; packets leave here, as a FIN does, and does not wait: the later steps
; are those of TCPSTATE, or of tch_bye (issue #271). Uses R1-R6.
tch_close
                TST     R8
        ?!Z     CLR     @R7
                CMP     R7, @V_TLSCH
        ?!Z     JMP     :+
                CLR     @V_TLSCH
                MOVE    R1, @R6
                TST     R8
        ?Z      JMP     TLS_CLOSE       ; which returns to the caller
                PUSH    R6
                MOVE    R1, 0xFFFFFFFF
                CALL    TLS_CLOSE
                POP     R6
:
                MOVE    R1, @R6
                MOVE    R2, R8
                CMP     R1, PROGRAM
        ?C      JMP     TCP_CLOSE       ; which returns to the caller
                TST     R8
        ?!Z     JMP     SSH_CLOSE       ; a reset, which returns to the caller
                PUSH    R1
                CALL    SSH_CLOSE
                POP     R1
                JMP     SSH_STATE       ; which returns to the caller

; tch_gone: the channel's word R2 cleared, as its handle is gone, and the
; TLS area freed when it is the channel with TLS. Keeps R1, R2, and R6.
; Uses R3-R5.
tch_gone
                CLR     @R2
                CMP     R2, @V_TLSCH
        ?!Z     RET
                CLR     @V_TLSCH
                PUSH    R1
                PUSH    R2
                PUSH    R6
                MOVE    R1, 0xFFFFFFFF
                CALL    TLS_CLOSE
                POP     R6
                POP     R2
                POP     R1
                RET

; TCP LISTEN: tcp_listen, entry 31, of a new block for channel N, on port
; P, and with SSH, ssh_listen, entry 63, which reads the host key from
; the card; R10 is P, R11 not 0 for SSH, and R12 the session block's
; offset in the block
tcp_listen
                CALL    tch_hash        ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; P
                PUSH    R1
                CALL    tch_rings
                CMP     R3, 1
        ?Z      JMP     err_syntax      ; no TLS for a server
                CLR     R12
                MOVE[M] R11, R3
        ?!Z     MOVE    R12, MON_SSH_WORDS
                MOVE    R2, R1
                POP     R10
                POP     R1
                CALL    tch_new
                PUSH    R6
                MOVE    R1++, R6
                MOVE    R3, R2
                MOVE    R2, R10
                CALL    TCP_LISTEN
                POP     R6
                CALL    tch_done
                TST     R11
        ?Z      RET
                MOVE    R1, @R6         ; SSH
                ADD     R2, R6, R12
                CLR     R3
                CALL    SSH_LISTEN
                TST     R1
        ?!Z     JMP     tch_undo
                MOVE    R6, @R7         ; which the entry changed
                ADD     @R6, R6, R12
                RET

; tch_done: the end of TCP LISTEN and TCP OPEN, with R1 the handle or the
; failure, raised with io_fail, R7 the channel's word, and R6 its block:
; the handle to the block, and the block to the channel. Any other
; channel whose block has that handle is closed first: its handle was
; freed in the entry's poll, after tch_all (issue #243). One with SSH
; only loses the handle, as its session may still have bytes for TCP$, and
; its end for TCPSTATE. Uses R1-R6.
tch_done
                TST     R1
        ?N      JMP     io_fail
                MOVE    @R6, R1
                MOVE    R2, V_TCH       ; R7's word is 0 still
:
                MOVE[M] R3, @R2
        ?Z      JMP     td_next         ; closed
                MOVE    R3, @R3
                CMP     R3, PROGRAM
        ?C      JMP     :+
                CMP     @SSH_H[R3], R1  ; SSH
        ?Z      MOVE    @SSH_H[R3], 0xFFFFFFFF
                JMP     td_next
:
                CMP     R3, R1
        ?Z      CALL    tch_gone        ; the same handle: freed
td_next
                MOVE    R2++, R2
                CMP     R2, V_TCH+TCH_N
        ?!Z     JMP     :--
                MOVE    @R7, R6
                RET


; TCP OPEN: tcp_open, entry 26, of a new block for channel N, to port P
; of H$, a name or an IP address, which dns_lookup, entry 25, looks up
; into V_UDST, and with TLS, tls_open, entry 46, for H$, which waits for
; the handshake, or with SSH, ssh_connect, entry 77, for H$'s USER@HOST,
; which does not wait. R8 is the user's first character, with SSH, R9 P,
; R10 the host, R11 1 for TLS and 2 for SSH, and R12 the session block's
; offset in the block
tcp_open
                CALL    tch_hash        ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                ONE     R12
                CALL    k_string        ; H$, and a 0 after it
        ?!Z     JMP     err_syntax
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; P
                PUSH    R1
                CALL    tch_rings
                MOVE    R11, R3
                CLR     R12
                MOVE    R2, R1
                POP     R9
                POP     R10
                CMP     R11, 2
        ?Z      CALL    tch_user
                POP     R1
                CALL    tch_new
                PUSH    R6
                PUSH    R2
                MOVE    R1, R10
                MOVE    R2, V_UDST
                CALL    DNS_LOOKUP
                TST     R1
        ?!Z     JMP     io_fail
                POP     R4
                MOVE    R1, @SP
                MOVE    R1++, R1
                MOVE    R2, @V_UDST
                MOVE    R3, R9
                CALL    TCP_OPEN
                POP     R6
                CALL    tch_done
                TST     R11
        ?Z      RET
                CMP     R11, 2
        ?Z      JMP     :+
                MOVE    R1, @R6         ; TLS
                MOVE    R2, R10
                CALL    TLS_OPEN
                TST     R1
        ?!Z     JMP     tch_undo
                MOVE    @V_TLSCH, R7
                RET
:
                MOVE    R1, @R6         ; SSH
                ADD     R2, R6, R12
                ADD     R3, R2, MON_SSH_WORDS
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
                MOVE    R4, R3          ; the name's bytes, up to the @
:
                MOVE    @R4++, @R8++
                CMP     R8, R10
        ?!Z     JMP     :-
                CLR     @-1[R4]
                MOVE    R4, SSH_TERM
                CALL    SSH_CONNECT
                TST     R1
        ?!Z     JMP     tch_undo
                MOVE    R6, @R7         ; which the entry changed
                ADD     @R6, R6, R12
                RET

; tch_user: for TCP OPEN with SSH, R10 the text USER@HOST: R8 the user's
; first character, and R10 the host's, after the last @, else, or with a
; name of no characters or more than SSH_USER, an Illegal quantity. R12 is
; the words of a session block and of the name. ssh_image, entry 78, is given the image at
; SSH_RAM, when HIMEM is not above it, or an address that is none, and its
; failure is raised, before the network is used. Keeps R2. Uses R1-R6.
tch_user
                PUSH    R2
                MOVE    R12, MON_SSH_WORDS+SSH_NAME
                MOVE    R8, R10
                MOVE    R1, R10
                CLR     R10
:
                MOVE[M] R2, @R1++
        ?Z      JMP     :+
                CMP     R2, 0x40
        ?Z      MOVE    R10, R1
                JMP     :-
:
                SUB     R1, R10, R8     ; the name's characters, and the @
                SUB     R1, R1, 2
                CMP     R1, SSH_USER
        ?!C     JMP     err_quant       ; none, too many, or no @
                CALL    himem
                MOVE    R1, SSH_RAM
                CMP     R1, R2
        ?C      ONE     R1
                CALL    SSH_IMAGE
                TST     R1
        ?!Z     JMP     tls_fail
                POP     R2
                RET

; tch_undo: the failure R1 of tls_open, with R2 its alert, or of
; ssh_listen or ssh_connect, on the new channel R7, which is reset, raised with tls_fail
tch_undo
                PUSH    R1
                PUSH    R2
                MOVE    R6, @R7         ; which the entry changed
                CLR     @R7
                MOVE    R1, @R6
                ONE     R2
                CALL    TCP_CLOSE
                POP     R2
                POP     R1
                JMP     tls_fail

; tls_fail: the failure R1 of an entry of TLS, with R2 the alert's number,
; or of SSH, raised with io_fail: MON_E_NOTLS to MON_E_TLSCERT as E_TLSNO
; to E_TLSCERT, after BASIC's errors of HTTP$, and MON_E_SSHKEY to
; MON_E_SSHTIME, which follow, as E_SSHKEY and on, then MON_E_SSHSIG to
; MON_E_SSHSTRICT, past those of HTTP, and the alert kept in V_HSTAT for DS$
tls_fail
                MOVE    @V_HSTAT, R2
                CMP     R1, MON_E_SSHSIG+1
        ?C      ADD     R1, R1, E_SSHSIG-MON_E_SSHSIG
                SUB     R2, R1, MON_E_SSHTIME
                CMP     R2, MON_E_NOTLS-MON_E_SSHTIME+1
        ?C      ADD     R1, R1, E_TLSNO-MON_E_NOTLS
                JMP     io_fail

; tch_rings: [, R, S] [, TLS | SSH] and the end of the statement: R1 the
; sizes of the rings as tcp_open takes them, R to receive in bits 31..16
; and S to send in 15..0, TCH_RINGS without them, each 64 to 65535, else
; an Illegal quantity, and R3 1 with TLS, 2 with SSH, else 0
tch_rings
                MOVE    R1, TCH_RINGS
                PUSH    R1
                CALL    at_end
        ?Z      JMP     tr_end
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CMP     @R8, T_TLS
        ?!Z     CMP     @R8, T_SSH
        ?Z      JMP     tr_tls
                CALL    tch_ring        ; R
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    tch_ring        ; S
                POP     R2
                SHL     R2, R2, 16
                OR      @SP, R1, R2
                CALL    at_end
        ?Z      JMP     tr_end
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CMP     @R8, T_TLS
        ?!Z     CMP     @R8, T_SSH
        ?!Z     JMP     err_syntax
tr_tls
                SUB     R3, @R8++, T_TLS-1
                PUSH    R3
                CALL    stmt_end
                POP     R3
                POP     R1
                RET
tr_end
                CALL    stmt_end
                POP     R1
                CLR     R3
                RET
tch_ring
                CALL    eval_word
                SUB     R2, R1, 64
                CMP     R2, 65536-64
        ?!C     JMP     err_quant
                RET

; tch_new: for TCP LISTEN and TCP OPEN, R1 the number of a channel, and
; R2 the sizes of its rings: every channel whose handle is free closed,
; File open when that channel is not closed, and else a new block for
; it, with R12 words after its rings, pinned, after a sweep: R6 the block,
; R7 the channel's word, R2 the sizes, and R12 the offset of those words.
; Uses R1-R7.
;
; The sweep leaves the room above a pinned block one dead block, a hole,
; and moves the live blocks below into it where they fit (issue #239),
; but a new block goes at V_SBOT. So the new block goes into the first
; hole from the top that it fits, tn_hole, and only else at V_SBOT
; (issue #237). A channel that
; closes leaves its room in the hole above the next pinned block below
; it, so channels with rings of the same sizes that take turns take the
; same room again, and the heap's bottom stays where it is.
;
; The sweep before the first look is gc_holes, which moves no block into
; a hole: a hole that the strings below took a part of would fit the new
; block no more, and the block would go below them (issue #257). When no
; hole fits, gc moves the strings into the holes, which may leave a hole
; that fits, as a string that goes up into one hole leaves its room to
; the hole below it. So tch_new looks again, and the block goes to
; V_SBOT, as high as it can, only when no hole fits then either.
tch_new
                PUSH    R2
                PUSH    R1
                CALL    tch_all
                POP     R1
                CALL    tch
                TST     R6
        ?!Z     JMP     err_fopen
                MOVE    R2, @SP
                SHR     R1, R2, 16      ; the words: of the ring received,
                ADD     R1, R1, 3
                SHR     R1, R1, 2
                AND     R2, R2, 0xFFFF  ; of the ring to send,
                ADD     R2, R2, 3
                SHR     R2, R2, 2
                ADD     R1, R1, R2
                ADD     R1, R1, TCP_CB+1  ; and the handle and the control block
                MOVE    R2, R12
                MOVE    R12, R1
                ADD     R1, R1, R2
                ADD     R2, R7, TAG_PIN-V_TCH
                CALL    gc_holes
                CALL    tn_hole
        ?Z      JMP     tn_end
                CALL    gc              ; none fits: the strings into the holes,
                CALL    tn_hole         ; another look,
        ?!Z     CALL    salloc          ; and else the block at the heap's bottom
tn_end
                MOVE    R6, R1
                POP     R2
                RET

; tn_hole: a new block of R1 words, with the back word R2, at the top of
; the first hole from the heap's top that it fits, exactly or with 2
; words or more left over, which stay a hole below it: Z, and R1 the
; block's first word, or not Z when no hole fits, with R1 and R2 as they
; were. R3 is the end of the next block down, R5 its length, and R6 its
; first word. Uses R3-R6.
tn_hole
                MOVE    R3, @V_STOP
tn_next
                SUB     R4, R3, @V_SBOT
                CMP     R4, 2
        ?C      JMP     tn_none         ; no hole that fits
                MOVE    R5, @-2[R3]
                SUB     R4, R4, 2
                CMP     R4, R5
        ?C      JMP     tn_none         ; a block that ended the sweep
                SUB     R6, R3, R5
                SUB     R6, R6, 2
                CMP     @-1[R3], 0xFFFFFFFF
        ?!Z     JMP     tn_down         ; no hole
                CMP     R5, R1
        ?C      JMP     tn_down         ; too short
        ?Z      JMP     tn_fit          ; just right
                SUB     R4, R5, R1      ; the words left over,
                CMP     R4, 2
        ?C      JMP     tn_down         ; one, which can be no block
                ADD     R5, R6, R4
                SUB     R4, R4, 2
                MOVE    @-2[R5], R4     ; a hole below the new block
                MOVE    @-1[R5], 0xFFFFFFFF
tn_fit
                MOVE    @-2[R3], R1     ; the new block at the top of the hole
                MOVE    @-1[R3], R2
                SUB     R1, R3, R1
                SUB     R1, R1, 2
                CMP     R0, R0          ; Z
                RET
tn_down
                MOVE    R3, R6
                JMP     tn_next
tn_none
                CMP     R0, 1           ; not Z
                RET

; TCP SEND: tcp_send, entry 28, of A$'s characters, a byte each, to
; channel N. Without K, while they do not all fit, the wait as PLAY's,
; with poll_tick, up to the end of the connection, or for TCH_WAIT
; microseconds with no byte taken, after which the connection is reset;
; but no wait for a handle that listens, whose bytes go to its peer once
; one connects, but with SSH, which takes none before the shell is open.
; With K, no wait, and K the bytes taken. A closed channel takes none. R9 is K's address, or 0, R10 the next byte of A$, R11 the
; bytes left, and R12 the bytes taken.
tcp_send
                CALL    tch_hash        ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sexpr           ; A$
                CLR     R9
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    lvalue          ; K
                MOVE    R9, R1
:
                CALL    stmt_end
                POP     R1
                CALL    tch
                CALL    s_top
                DEC     @V_SSP, @V_SSP
                MOVE    R10, R1
                MOVE    R11, R2
                CLR     R12
                TST     R6
        ?Z      JMP     tsend_end       ; closed
                MOVE    @V_TTIME, @io.us
tsend_more
                MOVE    R6, @R7         ; again, after poll_tick
                MOVE    R1, @R6
                MOVE    R2, R10
                MOVE    R3, R11
                CALL    tch_send
                TST     R1
        ?N      JMP     tsend_end       ; the connection ended
        ?Z      JMP     :+              ; none fit
                ADD     R10, R10, R1
                SUB     R11, R11, R1
                ADD     R12, R12, R1
                MOVE    @V_TTIME, @io.us
:
                TST     R11
        ?Z      JMP     tsend_end       ; all sent
                TST     R9
        ?!Z     JMP     tsend_end       ; K: no wait
                MOVE    R6, @R7
                CALL    tch_state
                CMP     R1, TS_LISTEN
        ?Z      JMP     tsend_end
                SUB     R1, @io.us, @V_TTIME
                CMP     R1, TCH_WAIT
        ?!C     JMP     :+
                MOVE    R8, @V_STMT
                CALL    poll_tick       ; the tick and the break key
                JMP     tsend_more
:
                MOVE    R6, @R7
                ONE     R8
                CALL    tch_close       ; a reset
tsend_end
                TST     R9
        ?Z      RET
                MOVE    @FPU_X_W, R12
                MOVE    R1, R9
                JMP     store_var       ; which returns to the caller

; tch_send: tcp_send of R1, R2, and R3, or on the channel R7 with TLS
; tls_send, whose failure tch_tls raises, or with SSH ssh_send, whose
; failure tch_ssh raises. Uses R1-R6.
tch_send
                CMP     R7, @V_TLSCH
        ?Z      JMP     :+
                CMP     R1, PROGRAM
        ?C      JMP     TCP_SEND        ; which returns to the caller
                CALL    SSH_SEND
                JMP     tch_ssh
:
                CALL    TLS_SEND
                JMP     tch_tls

; tch_ssh: the result R1 of an entry of SSH on the channel R7, kept, but a
; failure of SSH, which closes the channel and is raised with tls_fail.
; Uses R1-R6.
tch_ssh
                SUB     R2, R1, MON_E_SSHSTRICT
                CMP     R2, MON_E_SSHPROTO-MON_E_SSHSTRICT+1
        ?!C     RET
                PUSH    R1
                MOVE    R6, @R7
                CLR     R8
                CALL    tch_close
                POP     R1
                JMP     tls_fail

; tch_tls: the result R1 of an entry of TLS on the channel R7, kept, but
; a failure of TLS, which resets the channel and is raised with tls_fail,
; with the alert of tls_state. The block is R7's word, as the entry
; changed R6. Uses R1-R6.
tch_tls
                SUB     R2, R1, MON_E_TLSCERT
                CMP     R2, MON_E_NOTLS-MON_E_TLSCERT+1
        ?!C     RET
                MOVE    R6, @R7
                MOVE    R1, @R6
                CALL    TLS_STATE
                MOVE    R6, @R7
                PUSH    R1
                PUSH    R2
                ONE     R8
                CALL    tch_close
                POP     R2
                POP     R1
                JMP     tls_fail

; TCP$(N [, M]): up to M bytes that came on channel N, 0 to 255, and 255
; without M, by tcp_recv, entry 29, which does not wait, into V_TBUF, as
; a string, or "" when none wait, or when the channel is closed or the
; connection ended; with TLS, by tls_recv, and with SSH by ssh_recv. Uses
; R1-R7.
f_tcps
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N
                PUSH    R1
                MOVE    R1, STR_MAX
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word       ; M
                CMP     R1, STR_MAX+1
        ?!C     JMP     err_quant
:
                CALL    rpar
                MOVE    R3, R1
                POP     R1
                PUSH    R3
                CALL    tch
                POP     R3
                CLR     R2
                TST     R6
        ?Z      JMP     s_push          ; closed: "", with no block of the heap
                MOVE    R1, @R6
                MOVE    R2, V_TBUF
                CMP     R7, @V_TLSCH
        ?!Z     JMP     :+
                PUSH    R8
                CALL    TLS_RECV
                CALL    tch_tls
                POP     R8
                JMP     ft_got
:
                CMP     R1, PROGRAM
        ?!C     JMP     :+
                CALL    TCP_RECV
                JMP     ft_got
:
                CALL    SSH_RECV
                CALL    tch_ssh
ft_got
                MOVE    R2, R1
                MOVE    R1, V_TBUF
                DEC     R3, R2
                CMP     R3, STR_MAX
        ?C      JMP     s_text          ; 1 to 255 bytes
                CLR     R2
                JMP     s_push

; TCPSTATE(N): the state of channel N, tch's R1, for p_snum, or with
; TLS, tls_state's, which is 3 after the server's close_notify. A
; failure of SSH is raised. Uses R1-R7.
f_tcpst
                CALL    paren_word
                CALL    tch
                TST     R6
        ?Z      JMP     :+
                CMP     @R6, PROGRAM
        ?!C     CALL    tch_ssh
                CMP     R7, @V_TLSCH
        ?!Z     JMP     :+
                PUSH    R8
                MOVE    R1, @R6
                CALL    TLS_STATE
                CALL    tch_tls
                POP     R8
:
                MOVE    @FPU_X_W, R1
                RET

; TCPIP$(N): the IP address of channel N's peer, the control block's word
; 5, which the monitor makes public, with dots, or 0.0.0.0 while the
; channel is closed, or listens
f_tcpip
                CALL    paren_word
                CALL    tch
                CLR     R5
                TST     R6
        ?!Z     MOVE    R5, @TCH_RIP[R6]
                JMP     s_ip

; TCPUSER$(N): the user's name of the login on channel N with SSH, as the
; client sent it, up to 64 bytes, or "" before it and on any other
; channel. TCPCOLS(N) and TCPROWS(N): the size of its terminal, likewise,
; or 0, for p_snum. Use R1-R7.
f_tcpus
                CALL    tch_info
                CLR     R2
:
                CALL    tinf_byte
                TST     R3
        ?Z      JMP     :+
                MOVE    @V_TBUF[R2], R3
                MOVE    R2++, R2
                JMP     :-
:
                MOVE    R1, V_TBUF
                TST     R2
        ?Z      JMP     s_push
                JMP     s_text
f_tcpcol
                CALL    tch_info
                MOVE    @FPU_X_W, @V_TINF+TINF_COLS
                RET
f_tcprow
                CALL    tch_info
                MOVE    @FPU_X_W, @V_TINF+TINF_ROWS
                RET

; tch_info: (N), and ssh_info, entry 68, of channel N into V_TINF, or 20
; words of 0 when it has no SSH. Uses R1-R7.
tch_info
                CALL    paren_word
                CALL    tch
                MOVE    R2, V_TINF
:
                CLR     @R2++
                CMP     R2, V_TINF+20
        ?!Z     JMP     :-
                TST     R6
        ?Z      RET                     ; closed
                MOVE    R1, @R6
                CMP     R1, PROGRAM
        ?C      RET
                MOVE    R2, V_TINF
                JMP     SSH_INFO        ; which returns to the caller

; TCPKEY$(N): the fingerprint of the key of the host that channel N of TCP
; OPEN with SSH connects to, as SSHKEY$, by ssh_hostkey, or "" before its
; signature has been checked, and on any other channel. Uses R1-R7.
f_tcpk
                CALL    paren_word
                CALL    tch
                CLR     R2
                TST     R6
        ?Z      JMP     s_push          ; closed
                MOVE    R1, @R6
                CMP     R1, PROGRAM
        ?C      JMP     s_push          ; no SSH
                AND[M]  R0, @SSH_FLAGS[R1], SSH_CLIENT
        ?Z      JMP     s_push          ; the board is the host
                MOVE    R2, V_TINF
                CALL    SSH_HOSTKEY
                CLR     R2
                TST     R1
        ?Z      JMP     fsk_text
                JMP     s_push

; tinf_byte: R3 = the byte R2 of V_TINF, packed, the first in bits 7..0.
; Uses R4.
tinf_byte
                SHR     R3, R2, 2
                MOVE    R3, @V_TINF[R3]
                AND     R4, R2, 3
                SHL     R4, R4, 3
                SHR     R3, R3, R4
                AND     R3, R3, 0xFF
                RET

; SSHKEY$: the fingerprint of the card's host key, as ssh-keygen -l
; prints it: SHA256: and its 32 bytes in base64, without the = at the end.
; ssh_listen, entry 63, reads the key, with no handle, into a session
; block in the heap that is dead from the start, so that the next sweep
; takes it, ssh_hostkey, entry 69, gives the bytes, and ssh_close clears
; the key. R5 is the bit of the bytes that the next character starts at.
; Uses R1-R7.
f_sshk
                MOVE    R1, MON_SSH_WORDS
                MOVE    R2, 0xFFFFFFFF
                CALL    salloc
                MOVE    R7, R1
                MOVE    R2, R1
                MOVE    R1, 0xFFFFFFFF
                CLR     R3
                CALL    SSH_LISTEN
                TST     R1
        ?!Z     JMP     tls_fail
                MOVE    R1, R7
                MOVE    R2, V_TINF
                CALL    SSH_HOSTKEY
                MOVE    R1, R7
                ONE     R2
                CALL    SSH_CLOSE
fsk_text
                CLR     @V_TINF+8       ; the byte after them
                MOVE    @V_SPOS, V_FBUF  ; which putc takes, for its 50 characters
                MOVE    R1, S_SHA
                CALL    io_b
                CLR     R5
:
                SHR     R2, R5, 3       ; 2 bytes from there,
                CALL    tinf_byte
                SHL     R6, R3, 8
                MOVE    R2++, R2
                CALL    tinf_byte
                OR      R6, R6, R3
                AND     R2, R5, 7       ; and 6 bits of them
                SUB     R2, 10, R2
                SHR     R6, R6, R2
                AND     R6, R6, 0x3F
                MOVE    R1, @TEXT_B+4*S_B64[R6]
                CALL    putc
                ADD     R5, R5, 6
                CMP     R5, 43*6
        ?!Z     JMP     :-
                SUB     R2, @V_SPOS, V_FBUF
                CLR     @V_SPOS
                MOVE    R1, V_FBUF
                JMP     s_text

; tch_hash: # and the number at R8, R1, for tch
tch_hash
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                JMP     eval_word       ; which returns to the caller

; tch: R1 the number of a channel, 1 to 4, else an Illegal quantity: R7
; its word of V_TCH, R6 its block, or 0 when it is closed, and R1 its
; state, as tcp_state, entry 27, or with SSH ssh_state, entry 64, gives
; it, after a poll, or 0 when it is closed. A channel whose handle is free is closed here, its block back
; to the heap. tch_at: the same for the channel's word R7. Uses R1-R6.
tch
                DEC     R7, R1
                CMP     R7, TCH_N
        ?!C     JMP     err_quant
                ADD     R7, R7, V_TCH
tch_at
                MOVE[M] R6, @R7
        ?Z      JMP     :+
                CALL    tch_state
                MOVE    R6, @R7
                TST     R1
        ?!Z     RET
                MOVE    R2, R7          ; free
                CALL    tch_gone
:
                CLR     R6
                CLR     R1
                RET

; tch_state: tcp_state or ssh_state of the block R6. Uses R1-R6.
tch_state
                MOVE    R1, @R6
                CMP     R1, PROGRAM
        ?C      JMP     TCP_STATE       ; which returns to the caller
                JMP     SSH_STATE

; tch_all: tch_at for every channel, so that each whose handle is free is
; closed. Uses R1-R7.
tch_all
                MOVE    R7, V_TCH
:
                CALL    tch_at
                MOVE    R7++, R7
                CMP     R7, V_TCH+TCH_N
        ?!Z     JMP     :-
                RET

; tch_each: tch_close of every channel that is open, with R8 0 to close,
; or 1 to reset, for TCP CLOSE alone and prog_drop. Uses R1-R7.
tch_each
                MOVE    R7, V_TCH
:
                CALL    tch_at
                TST     R6
        ?!Z     CALL    tch_close
                MOVE    R7++, R7
                CMP     R7, V_TCH+TCH_N
        ?!Z     JMP     :-
                RET

; tch_forget: every channel closed, for bas_warm and bas_start, after
; the monitor freed every handle
tch_forget
                CLR     @V_TCH
                CLR     @V_TCH+1
                CLR     @V_TCH+2
                CLR     @V_TCH+3
                CLR     @V_TLSCH
                RET

; tch_any: Z when no channel is open, with R2 0. Uses R2. tch_poll: a
; poll of the network, net_poll, entry 24, while a channel is open, for
; poll_key and key_con, which an open channel needs. Uses R1-R6.
tch_poll
                CALL    tch_any
        ?!Z     JMP     NET_POLL        ; which returns to the caller
                RET
tch_any
                MOVE    R2, @V_TCH
                OR      R2, R2, @V_TCH+1
                OR      R2, R2, @V_TCH+2
                OR[M]   R2, R2, @V_TCH+3
                RET

; DHCP: net_dhcp, entry 23, and the address, the mask, the gateway, and
; the DNS server of net_config, entry 21, and the DHCP server and the
; NTP server, if it gave one, of net_servers, entry 35, at V_NET, shown,
; or the error raised with io_fail (basic_trap.nasm).
st_dhcp
                CALL    NET_DHCP
                TST     R1
        ?N      JMP     io_fail
                MOVE    R1, V_NET
                CALL    NET_CONFIG
                MOVE    R1, V_NET+4
                CALL    NET_SERVERS
                MOVE    R1, S_IP
                MOVE    R2, @V_NET
                CALL    show_ip
                MOVE    R1, S_MASK
                MOVE    R2, @V_NET+1
                CALL    show_ip
                MOVE    R1, S_GW
                MOVE    R2, @V_NET+2
                CALL    show_ip
                MOVE    R1, S_DNS
                MOVE    R2, @V_NET+3
                CALL    show_ip
                MOVE    R1, S_DSRV
                MOVE    R2, @V_NET+4
                CALL    show_ip
                MOVE    R1, S_NTPSRV
                MOVE[M] R2, @V_NET+5
        ?!Z     CALL    show_ip
                RET

; NTP ["SERVER"] [, "+HH:MM" | "-HH:MM"]: R1 SERVER, or 0 without it or
; for an empty one, and R2 the offset, or 0 without it. The clock of the
; time of day set from a time server by SNTP (RFC 4330), and the MEGA65's
; real-time clock with it, by clock_ntp of basic_time.nasm (issue #127),
; which goes to ntp_bad_time with a time that the clock does not take.
; SERVER is a name, which dns_lookup, entry 25, looks up, or an IP
; address; without it the server is the NTP server of DHCP's option 42,
; which net_servers, entry 35, gives, and without that S_POOL. The offset
; is local time less UTC, which clock_zone reads, and +00:00 without it.
; The query is 48 bytes from the UDP endpoint to port 123: version 4,
; mode 3, and the transmit timestamp, the microseconds, and in its
; fraction the microseconds XOR the low word of the MAC address, as the
; answer's originate timestamp must be the same. It is built in V_NTPQ,
; a byte a word, and sent again after NTP_WAIT microseconds, NTP_TRIES
; times in all. ntp_parse takes the answer. There is no correction for
; the delay, which is far below the second that the clock shows. R7 is
; the server's name, 0 for none, then the sends left, R8 the offset, R9
; the server's address, and R10 the time of the send.
st_ntp
                MOVE    R7, R1
                CLR     R8
                TST     R2
        ?Z      JMP     ntp_server      ; no offset
                MOVE    R1, R2
:
                CMP     @R1, 0x20
        ?Z      MOVE    R1++, R1
        ?Z      JMP     :-
                CALL    clock_zone
        ?!Z     JMP     ntp_bad
                MOVE    R8, R1
; The server's address
ntp_server
                MOVE    R1, MON_E_NOIP
                TST     @E_IP
        ?Z      JMP     io_fail
                MOVE    R1, V_NET
                CALL    NET_SERVERS
                MOVE[M] R9, @V_NET+1
                TST     R7
        ?!Z     JMP     :+
                TST     R9
        ?!Z     JMP     ntp_query       ; DHCP's
                MOVE    R7, TEXT_B+4*S_POOL
:
                MOVE    R1, R7
                MOVE    R2, V_NTPIP
                CALL    DNS_LOOKUP
                TST     R1
        ?!Z     JMP     io_fail
                MOVE    R9, @V_NTPIP
; The query, from the UDP endpoint, which udp_open, entry 16, opens on
; a port of its own
ntp_query
                MOVE    R1, V_NTPQ
                MOVE    R2, 48
:
                CLR     @R1++
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                MOVE    @V_NTPQ, 0x23   ; version 4, mode 3
                MOVE    R1, @io.us      ; the transmit timestamp
                MOVE    R2, V_NTPQ+40
                CALL    put32
                XOR     R1, @io.us, @E_MACL
                MOVE    R2, V_NTPQ+44
                CALL    put32
                CLR     R1
                CALL    UDP_OPEN
                TST     R1
        ?N      JMP     io_fail
                MOVE    R7, NTP_TRIES
ntp_send
                MOVE    R1, R9
                MOVE    R2, NTP_PORT
                MOVE    R3, V_NTPQ
                MOVE    R4, 48
                CALL    UDP_SEND
                TST     R1
        ?N      JMP     ntp_off         ; MON_E_NOROUTE
                MOVE    R10, @io.us
ntp_wait
                MOVE    R1, V_NTPA
                MOVE    R2, 48
                MOVE    R3, V_TSRC
                CALL    UDP_RECV
                TST     R1
        ?Z      JMP     :+
                CALL    ntp_parse
                CMP     R1, 1
        ?!Z     JMP     ntp_off         ; not passed over
:
                SUB     R1, @io.us, R10
                CMP     R1, NTP_WAIT
        ?C      JMP     ntp_wait
                DEC[M]  R7, R7
        ?!Z     JMP     ntp_send
                MOVE    R1, E_NTPTIME
ntp_off
                MOVE    R7, R1
                CALL    udp_end
                MOVE[M] R1, R7
        ?!Z     JMP     io_fail
                MOVE    R1, V_NTPA+40   ; the transmit timestamp
                CALL    get32
                MOVE    R7, R1
                MOVE    R1, V_NTPA+44
                CALL    get32
                MOVE    R2, R1
                MOVE    R1, R7
                JMP     clock_ntp       ; which returns to the caller, or goes to ntp_bad_time
ntp_bad_time
                MOVE    R1, E_NTPBAD    ; a time that the clock does not take
                JMP     io_fail
ntp_bad
                MOVE    R1, E_NTPOFF
                JMP     io_fail

; ntp_parse: the datagram of R1 bytes at V_NTPA, from the source at
; V_TSRC, if it is the answer of the server R9: from its port 123, with
; 48 bytes of data at least, mode 4, and the originate timestamp of the
; query's transmit timestamp. R1 = 1 when it is not, and it is passed
; over. Else R1 = 0, or E_NTPKOD for a stratum of 0, a kiss-o'-death, or
; E_NTPBAD for a leap indicator of 3, not synchronized, a stratum over
; 15, or a transmit timestamp of 0, which is not to be trusted. Uses
; R1-R4.
ntp_parse
                CMP     R1, 48
        ?!Z     JMP     ntp_skip        ; too short
                CMP     @V_TSRC, R9
        ?!Z     JMP     ntp_skip
                CMP     @V_TSRC+1, NTP_PORT
        ?!Z     JMP     ntp_skip
                MOVE    R2, @V_NTPA     ; the leap indicator, the version, and the mode
                AND     R1, R2, 7
                CMP     R1, 4           ; a server's
        ?!Z     JMP     ntp_skip
                MOVE    R1, V_NTPA+24
                MOVE    R3, V_NTPQ+40
                MOVE    R4, 8
:
                CMP     @R1++, @R3++
        ?!Z     JMP     ntp_skip        ; another originate timestamp
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                MOVE[M] R1, @V_NTPA+1   ; the stratum
        ?Z      MOVE    R1, E_NTPKOD
        ?Z      RET
                CMP     R1, 16
        ?!C     JMP     ntp_untrusted
                SHR     R1, R2, 6
                CMP     R1, 3           ; not synchronized
        ?Z      JMP     ntp_untrusted
                MOVE    R1, V_NTPA+40
                CLR     R3
                MOVE    R4, 8
:
                OR      R3, R3, @R1++
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                TST     R3
        ?Z      JMP     ntp_untrusted
                CLR     R1
                RET
ntp_skip
                ONE     R1
                RET
ntp_untrusted
                MOVE    R1, E_NTPBAD
                RET

; get32: R1 = the 4 bytes from the word address R1, a byte a word,
; big-endian. Uses R1-R3.
get32
                MOVE    R2, R1
                CLR     R1
                MOVE    R3, 4
:
                SHL     R1, R1, 8
                OR      R1, R1, @R2++
                DEC[M]  R3, R3
        ?!Z     JMP     :-
                RET

; put32: R1 as 4 bytes to the words from R2, a byte a word, big-endian.
; Uses R1-R3.
put32
                MOVE    R3, 4
:
                ROL     R1, R1, 8
                AND     @R2++, R1, 0xFF
                DEC[M]  R3, R3
        ?!Z     JMP     :-
                RET

; LOAD "NAME.BIN", "IP[:PORT]" and DIR "IP[:PORT]" [, "PAT"]: R1 the
; string of IP, R2 the name, or 0 for *, and R3 not 0 for a listing, of
; DIR. The .bin file NAME of the TFTP server at IP (RFC 1350), read in
; octet mode through the UDP endpoint, which tftp_req opens on a port
; that udp_open picks, and closes at the end, and its lines written as
; LOAD "NAME.BIN" writes them, with bin_char, and shown as LOAD shows
; them, or for a program's text stored by bas_eol (issue #60); or for a listing the lines that nicemon.py tftpd answers a
; pattern, with * or ?, with, which are shown instead. The RRQ goes to
; PORT, 69 by default, and the server's first DATA gives its TID; the
; packets of other hosts and TIDs are passed over. Each DATA of the block
; waited for is answered with its ACK, and a DATA of the block before
; with the ACK again; a block of less than 512 bytes is the last. A
; packet that has no answer within TFTP_WAIT microseconds is sent again,
; up to TFTP_TRIES times in all. An ERROR ends the load with its code and
; its message. An error after a line of the file shows the summary
; first, with load_part. R7 counts the sends left.
st_tftp
                MOVE[M] R7, R2          ; the name
        ?Z      MOVE    R7, TEXT_B+4*S_STAR
                MOVE    @V_TLIST, R3
                ONE     @V_TOP          ; an RRQ
                CALL    tftp_req
                ONE     @V_TBLK
                CALL    bin_init
tftp_try
                MOVE    R7, TFTP_TRIES
tftp_send
                MOVE    R1, @V_TSRV
                MOVE[M] R2, @V_TTID
        ?Z      MOVE    R2, @V_TPORT
                MOVE    R3, V_TPKT
                MOVE    R4, @V_TLEN
                CALL    UDP_SEND
                TST     R1
        ?N      JMP     tftp_end
                MOVE    @V_TTIME, @io.us
tftp_wait
                MOVE    R1, V_TBUF
                MOVE    R2, TFTP_MAX
                MOVE    R3, V_TSRC
                CALL    UDP_RECV
                TST     R1
        ?Z      JMP     tftp_time
                CMP     @V_TSRC, @V_TSRV
        ?!Z     JMP     tftp_wait       ; from another host
                MOVE    R2, @V_TSRC+1   ; its port
                MOVE[M] R3, @V_TTID
        ?Z      JMP     :+
                CMP     R2, R3
        ?!Z     JMP     tftp_wait       ; from another TID
:
                SHL     R3, @V_TBUF, 8  ; the opcode
                OR      R3, R3, @V_TBUF+1
                CMP     R3, 5
        ?Z      JMP     tftp_error
                CMP     R3, 3
        ?!Z     JMP     tftp_wait       ; no DATA
                CMP     R1, 4
        ?C      JMP     tftp_wait       ; too short
                SHL     R4, @V_TBUF+2, 8  ; the block
                OR      R4, R4, @V_TBUF+3
                CMP     R4, @V_TBLK
        ?Z      JMP     :+
                MOVE    R4++, R4
                AND     R4, R4, 0xFFFF
                CMP     R4, @V_TBLK
        ?!Z     JMP     tftp_wait
                TST     @V_TTID
        ?Z      JMP     tftp_wait
                JMP     tftp_send       ; the block before: its ACK again
:
                MOVE    @V_TTID, R2
                SUB     @V_TEND, R1, 4
                CLR     R7              ; the byte of the block
:
                CMP     R7, @V_TEND
        ?Z      JMP     :+
                MOVE    R1, @V_TBUF+4[R7]
                MOVE    R7++, R7
                CALL    bin_char
                JMP     :-
:
                CLR     @V_TPKT
                MOVE    @V_TPKT+1, 4
                MOVE    R1, @V_TBLK
                SHR     @V_TPKT+2, R1, 8
                AND     @V_TPKT+3, R1, 0xFF
                MOVE    @V_TLEN, 4
                MOVE    R1++, R1
                AND     @V_TBLK, R1, 0xFFFF
                CMP     @V_TEND, 512
        ?!C     JMP     tftp_try        ; a full block, so more follow
                MOVE    R1, @V_TSRV     ; the last ACK
                MOVE    R2, @V_TTID
                MOVE    R3, V_TPKT
                MOVE    R4, 4
                CALL    UDP_SEND
                CALL    bin_last
                CLR     @V_OPEN
                CALL    udp_end
                TST     @V_TLIST
        ?!Z     RET                     ; a listing, shown
                JMP     load_summary
tftp_time
                SUB     R1, @io.us, @V_TTIME
                CMP     R1, TFTP_WAIT
        ?C      JMP     tftp_wait
                DEC[M]  R7, R7
        ?!Z     JMP     tftp_send
                MOVE    R1, E_TNOANS
                JMP     tftp_end
tftp_error
                MOVE    @V_TEND, R1     ; its bytes
                MOVE    R1, E_TERROR
                JMP     tftp_end

; tftp_req: the request V_TOP, an RRQ or a WRQ, of the name at R7 to the
; TFTP server of the string R1, IP[:PORT], with PORT 69 by default, made
; in octet mode, of V_TLEN bytes, in V_TPKT for an RRQ and in V_TBUF for
; a WRQ, which receives into V_TPKT, and the endpoint opened, with no TID
; yet. A string that is no server, E_TBAD, and an endpoint that does not
; open are raised with io_fail. Uses R1-R8.
tftp_req
                CLR     @V_LSTATS       ; no word loaded yet,
                CLR     @V_LSTATS+5     ; and no line read, for load_part
:
                CMP     @R1, 0x20
        ?Z      MOVE    R1++, R1
        ?Z      JMP     :-
                CALL    get_ip
                TST     R2
        ?Z      JMP     tftp_bad
                MOVE    @V_TSRV, R1
                MOVE    @V_TPORT, TFTP_PORT
                CMP     @R3, 0x3A       ; :
        ?!Z     JMP     tftp_ip
                MOVE    R3++, R3
                CLR     R4              ; the port
                MOVE    R5, R3          ; where it starts
:
                SUB     R2, @R3, 0x30
                CMP     R2, 10
        ?!C     JMP     :+              ; no digit
                ADD     R4, R4, R4      ; R4 is 10 * R4 + the digit
                ADD     R2, R2, R4
                SHL     R4, R4, 2
                ADD     R4, R4, R2
                CMP     R4, 0x10000
        ?!C     JMP     tftp_bad
                MOVE    R3++, R3
                JMP     :-
:
                CMP     R3, R5
        ?Z      JMP     tftp_bad        ; a port without digits
                TST     R4
        ?Z      JMP     tftp_bad        ; port 0
                MOVE    @V_TPORT, R4
tftp_ip
                CALL    rest_blank
        ?!Z     JMP     tftp_bad        ; more after the address
; The request: the opcode, the name, a 0, octet, and a 0
                MOVE    R2, V_TPKT
                CMP     @V_TOP, 1
        ?!Z     MOVE    R2, V_TBUF
                MOVE    R8, R2          ; its start
                CLR     @R2++
                MOVE    @R2++, @V_TOP
:
                MOVE[M] @R2++, @R7++
        ?!Z     JMP     :-
                MOVE    R1, TEXT_B+4*S_OCTET
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMP     :-
                SUB     @V_TLEN, R2, R8
                CLR     R1
                CALL    UDP_OPEN
                TST     R1
        ?N      JMP     tftp_end
                NOT     @V_OPEN, R0     ; for files_end, at an error of a line
                CLR     @V_TTID
                RET
tftp_bad
                MOVE    R1, E_TBAD
                JMP     io_fail

; tftp_end: the end of a transfer that failed with the error R1:
; E_TNOANS, no answer; E_TERROR, an ERROR of V_TEND bytes, in V_TBUF
; for an RRQ and in V_TPKT for a WRQ; or an error of udp_open or
; udp_send, no IP address or no route. The endpoint closed, the summary
; of a load's lines first, with load_part, and the error raised with
; io_fail, whose text has the ERROR's code and its message.
tftp_end
                PUSH    R1
                CLR     @V_OPEN
                CALL    udp_end
                POP     R1
                CALL    load_part
                JMP     io_fail

; The write of SAVE "NAME", "IP" and BSAVE "NAME", A, N, "IP" (issue
; #155), which out_file of basic_cmd.nasm drives: tput_open sends the
; WRQ, flush gives its bytes to tput_bytes, which sends each DATA block
; of 512 bytes as it fills, in V_TBUF, and tput_close sends the last,
; of less than 512 bytes, which may be empty. The server's ACK 0 gives
; its TID; the packets of other hosts and TIDs are passed over, and so
; are the ACKs of other blocks. A packet that has no ACK within
; TFTP_WAIT microseconds is sent again, up to TFTP_TRIES times in all.
; The first error, an ERROR of the server, no answer, or one of
; udp_send, is kept in V_SERR, and the rest of the bytes are dropped;
; tput_close shows it. While the bytes go, V_OPEN is -2, and files_end
; ends a write that the break key stopped with tput_abort.

; tput_open: R1 the name, and R2 the string of the server, IP[:PORT].
; The WRQ sent with tftp_req, and its ACK 0 waited for, with V_OPEN -2
; after, or the error raised with tftp_end. Keeps R9-R12.
tput_open
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R1, R2
                MOVE    @V_TOP, 2       ; a WRQ
                CALL    tftp_req
                CLR     @V_TBLK         ; the ACK of block 0
                CALL    tput_xfer
                TST     R1
        ?!Z     JMP     tftp_end
                MOVE    @V_OPEN, 0xFFFFFFFE
                ONE     @V_TBLK
                CLR     @V_TEND
                POP     R8
                POP     R7
                RET

; tput_xfer: the V_TLEN bytes of V_TBUF sent to the server, and the ACK
; of the block V_TBLK waited for, whose port is the TID. R1 0, or the
; error: E_TNOANS, E_TERROR with the ERROR's bytes in V_TEND, or an
; error of udp_send. Uses R1-R7.
tput_xfer
                MOVE    R7, TFTP_TRIES
tput_send
                MOVE    R1, @V_TSRV
                MOVE[M] R2, @V_TTID
        ?Z      MOVE    R2, @V_TPORT
                MOVE    R3, V_TBUF
                MOVE    R4, @V_TLEN
                CALL    UDP_SEND
                TST     R1
        ?N      RET
                MOVE    @V_TTIME, @io.us
tput_wait
                MOVE    R1, V_TPKT
                MOVE    R2, TFTP_PKT
                MOVE    R3, V_TSRC
                CALL    UDP_RECV
                TST     R1
        ?Z      JMP     tput_time
        ?N      JMP     tput_time
                CMP     @V_TSRC, @V_TSRV
        ?!Z     JMP     tput_wait       ; from another host
                MOVE    R2, @V_TSRC+1   ; its port
                MOVE[M] R3, @V_TTID
        ?Z      JMP     :+
                CMP     R2, R3
        ?!Z     JMP     tput_wait       ; from another TID
:
                CMP     R1, 4
        ?C      JMP     tput_wait       ; too short
                SHL     R3, @V_TPKT, 8  ; the opcode
                OR      R3, R3, @V_TPKT+1
                CMP     R3, 5
        ?Z      MOVE    @V_TEND, R1     ; its bytes
        ?Z      MOVE    R1, E_TERROR
        ?Z      RET
                CMP     R3, 4
        ?!Z     JMP     tput_wait       ; no ACK
                SHL     R4, @V_TPKT+2, 8  ; the block
                OR      R4, R4, @V_TPKT+3
                CMP     R4, @V_TBLK
        ?!Z     JMP     tput_wait       ; an ACK of another block
                MOVE    @V_TTID, R2
                CLR     R1
                RET
tput_time
                SUB     R1, @io.us, @V_TTIME
                CMP     R1, TFTP_WAIT
        ?C      JMP     tput_wait
                DEC[M]  R7, R7
        ?!Z     JMP     tput_send
                MOVE    R1, E_TNOANS
                RET

; tput_block: the V_TEND bytes at V_TBUF+4 sent as the DATA of the block
; V_TBLK, with tput_xfer, and then V_TBLK the next block, with no bytes.
; R1 0, or the error of tput_xfer. Uses R1-R7.
tput_block
                CLR     @V_TBUF
                MOVE    @V_TBUF+1, 3
                MOVE    R1, @V_TBLK
                SHR     @V_TBUF+2, R1, 8
                AND     @V_TBUF+3, R1, 0xFF
                ADD     @V_TLEN, @V_TEND, 4
                CALL    tput_xfer
                TST     R1
        ?!Z     RET
                MOVE    R2++, @V_TBLK
                AND     @V_TBLK, R2, 0xFFFF
                CLR     @V_TEND
                RET

; tput_bytes: the R3 bytes from V_FBUF, for flush, added to the block at
; V_TBUF+4, which is sent with tput_block each time it has 512, up to
; the first error, which goes to V_SERR. Uses R1-R4, as flush does.
tput_bytes
                PUSH    R5
                PUSH    R6
                PUSH    R7
                MOVE    R5, V_FBUF
                ADD     R6, R5, R3      ; the end
:
                CMP     R5, R6
        ?Z      JMP     :+
                MOVE    R1, @V_TEND
                MOVE    @V_TBUF+4[R1], @R5++
                MOVE    R1++, R1
                MOVE    @V_TEND, R1
                CMP     R1, 512
        ?!Z     JMP     :-
                PUSH    R5
                PUSH    R6
                CALL    tput_block
                POP     R6
                POP     R5
                MOVE    @V_SERR, R1
                TST     R1
        ?Z      JMP     :-
:
                POP     R7
                POP     R6
                POP     R5
                RET

; tput_close: the end of a write: the last block sent, unless an error
; came before, and the endpoint closed. R1 0, or the error raised with
; tftp_end, V_SERR's or the last block's.
tput_close
                MOVE[M] R1, @V_SERR
        ?Z      CALL    tput_block
                TST     R1
        ?!Z     JMP     tftp_end        ; which raises the error, and does not return
                CLR     @V_OPEN
                CALL    udp_end
                CLR     R1
                RET

; tput_abort: an ERROR 0, Break, to the server of a write that the break
; key stopped, so that it drops the file, and the endpoint closed, for
; files_end. Uses R1-R6.
tput_abort
                MOVE    R2, V_TPKT
                CLR     @R2++
                MOVE    @R2++, 5
                CLR     @R2++
                CLR     @R2++
                MOVE    R1, TEXT_B+4*S_BREAK
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMP     :-
                SUB     R4, R2, V_TPKT
                MOVE    R1, @V_TSRV
                MOVE    R2, @V_TTID
                MOVE    R3, V_TPKT
                CALL    UDP_SEND
                JMP     udp_end         ; which returns to the caller

; HTTP$(H$, P$) and URL$(S$), the functions of strings of HTTP (issue
; #170, doc/BASIC.md, "HTTP"), which sprimary calls through SFNS with R8
; after the token.
;
; HTTP$ fetches http://H$P$ with the monitor's HTTP client, http_open to
; http_close (issue #247, doc/HTTP.md), which follows redirects and joins
; chunks, and gives the body, decoded from UTF-8 to the codes of the
; screen. H$ is a name or an IP address, with :PORT or not, or with
; https:// before it, in either case, for TLS (issue #235), and P$ starts
; with a /. The client's session block is a block of the heap, with no
; owner, for the call alone: no block is made while the ROM has it, as a
; sweep would move it, so the body's block, of HTTP_BODY characters, is
; made first, in the slot of the result. V_OPEN is OPEN_HTTP while the
; block has a session, so that files_end closes it after an error or the
; break key. The body is read in parts of up to HTTP_RX bytes into V_TBUF,
; and each byte goes to h_byte. The exchange waits HTTP_WAIT microseconds
; at most, and polls the console, so that CTRL-C breaks it, but while the
; client looks up a name or shakes hands. The registers R9-R12 are kept,
; which the expression that calls it may hold.
HTTP_RX         .EQU    512             ; the bytes read at once, up to TFTP_MAX
HTTP_BODY       .EQU    257             ; the characters of the body's block: a string, and a CR LF
HTTP_WAIT       .EQU    20000000        ; the microseconds of the exchange at most
OPEN_HTTP       .EQU    0xFFFFFFFD      ; V_OPEN while the session is open, -3
V_REQ           .EQU    V_NAME          ; the URL, a byte a word, up to V_TSRC, 900 words,
V_HDST          .EQU    V_NAME          ; and once http_open has it, the text of DS$ for a status
E_HNOTHTTP      .EQU    -67             ; the errors of HTTP$, which no entry returns: not HTTP,
E_HSHORT        .EQU    -68             ; an answer cut short,
E_HSTATUS       .EQU    -69             ; and a status other than 200
; The failures of TLS, MON_E_NOTLS to MON_E_TLSCERT as tls_fail gives them:
; no TLS image, busy, no clock, the protocol, an alert, a tag, the root, a
; signature, the name, the dates, and the certificate, -70 to -80
E_TLSNO         .EQU    -70
E_TLSALERT      .EQU    -74
E_TLSCERT       .EQU    -80
E_SSHKEY        .EQU    -81             ; those of SSH: no host key, the protocol, no
                ; algorithm, a tag, and the handshake's time, -85,
E_SSHSIG        .EQU    -86             ; the host's signature, the login refused, -87, and no strict key exchange, -88
f_http
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R1, HTTP_BODY
                OR      R2, @V_SSP, TAG_SLOT
                CALL    salloc
                CLR     R2
                CALL    s_push          ; the body, empty, in the slot of the result
                CALL    s_lpar          ; H$
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sexpr           ; P$
                CALL    rpar
                MOVE    R1, MON_HTTP_WORDS
                NOT     R2, R0          ; a block with no owner
                CALL    salloc
                MOVE    @V_HBLK, R1     ; the session's block
; From here on no block is made, and no string moves
                CALL    s_top
                MOVE    R9, R3          ; P$'s entry, after H$'s and the body's
                TST     R2
        ?Z      JMP     err_quant
                CMP     @R1, 0x2F       ; /
        ?!Z     JMP     err_quant
                MOVE    @V_HBODY, @-4[R3]
; The URL, H$ with http:// before it, but with its own https://, and P$
                MOVE    R4, V_REQ
                CALL    h_https
        ?Z      JMP     :++
                MOVE    R1, TEXT_B+4*S_HTTP
:
                MOVE[M] @R4++, @R1++
        ?!Z     JMP     :-
                DEC     R4, R4
:
                MOVE    R1, @-2[R9]
                MOVE    R2, @-1[R9]
                CALL    s_copy          ; H$
                MOVE    R1, @R9
                MOVE    R2, @1[R9]
                CALL    s_copy          ; P$
                CLR     @R4
                CLR     @V_HN
                CLR     @V_HNEED
                CLR     @V_HSTAT
                CLR     @V_HDS
                MOVE    @V_OPEN, OPEN_HTTP
                MOVE    R1, @V_HBLK
                MOVE    R2, V_REQ
                CALL    HTTP_OPEN
                TST     R1
        ?!Z     JMP     h_fail
                MOVE    @V_HTIME, @io.us
h_recv
                MOVE    R1, @V_HBLK
                MOVE    R2, V_TBUF
                MOVE    R3, HTTP_RX
                CALL    HTTP_RECV
                MOVE[M] R10, R1
        ?Z      JMP     h_idle
        ?!N     JMP     :+
                CMP     R1, MON_E_TEOF
        ?!Z     JMP     h_fail
                CLR     R10             ; the end, with no byte
:
                TST     @V_HSTAT
        ?Z      CALL    h_info
                TST     R10
        ?Z      JMP     h_end
                MOVE    R9, V_TBUF
                ADD     R10, R10, R9
:
                MOVE    R1, @R9++
                CALL    h_byte
                CMP     R9, R10
        ?!Z     JMP     :-
                JMP     h_recv
h_idle
                CALL    h_wait
                JMP     h_recv
; The end of the answer: the body, without a line end at its end, in
; the slot of the result, or the error
h_end
                CMP     @V_HSTAT, 200
        ?!Z     JMP     h_status
                TST     @V_HNEED
        ?Z      JMP     :+
                MOVE    R1, 0x3F        ; a sequence cut short
                CALL    h_put
:
                CALL    h_close
                MOVE    R5, @V_HN
                ADD     R3, R5, @V_HBODY
                TST     R5
        ?Z      JMP     :+
                CMP     @-1[R3], 10     ; LF
        ?!Z     JMP     :+
                DEC[M]  R5, R5
        ?Z      JMP     :+
                CMP     @-2[R3], 13     ; CR
        ?Z      DEC     R5, R5
:
                CMP     R5, STR_MAX+1
        ?!C     JMP     err_strlong
                SUB     @V_SSP, @V_SSP, 2  ; H$ and P$
                CALL    s_top
                MOVE    @1[R3], R5
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                RET
; h_status: a status other than 200, and h_raise: the failure R1, raised
; with io_fail once the session is closed
h_status
                MOVE    R1, E_HSTATUS
h_raise
                PUSH    R1
                CALL    h_close
                POP     R1
                JMP     io_fail
; h_fail: the failure R1 of an entry of HTTP, with R2 the alert of TLS: an
; Illegal quantity for a URL that cannot be used, or raised as BASIC's own
; error, or with tls_fail
h_fail
                CMP     R1, MON_E_HTTPURL
        ?Z      JMP     h_quant
                SUB     R3, R1, MON_E_HTTPSHORT
                CMP     R3, MON_E_HTTPBAD-MON_E_HTTPSHORT+1
        ?C      ADD     R1, R1, E_HSHORT-MON_E_HTTPSHORT
        ?C      JMP     h_raise
                PUSH    R1
                PUSH    R2
                CALL    h_close
                POP     R2
                POP     R1
                JMP     tls_fail
h_quant
                CALL    h_close
                JMP     err_quant
h_long
                CALL    h_close
                JMP     err_strlong

; h_close: the session of HTTP$ closed, also for files_end. Uses R1-R6.
h_close
                CLR     @V_OPEN
                MOVE    R1, @V_HBLK
                JMP     HTTP_CLOSE      ; which returns to the caller

; h_https: Z when H$, whose entry is before R9's, starts with https://, in
; either case. Uses R1-R3 and R5.
h_https
                CMP     @-1[R9], 8
        ?C      RET                     ; not Z
                MOVE    R1, @-2[R9]
                MOVE    R2, TEXT_B+4*S_HTTPS
:
                MOVE[M] R3, @R2++
        ?Z      RET
                OR      R5, @R1++, 0x20
                CMP     R5, R3
        ?Z      JMP     :-
                RET

; h_info: once the headers are read, the status, and for one other than 200
; the text for DS$: the Location, if there is one, with which the status is
; raised at once, as the client did not follow it. Uses R1-R6.
h_info
                MOVE    R1, @V_HBLK
                MOVE    R2, V_TPKT
                CALL    HTTP_INFO
                MOVE    @V_HSTAT, @V_TPKT
                CMP     @V_TPKT, 200
        ?Z      RET
                MOVE    R1, @V_TPKT+5
                MOVE    R4, V_HDST
:
                MOVE[M] R2, @R1++
        ?Z      JMP     :+
                MOVE    @R4++, R2
                CMP     R4, V_HDST+DSS_MAX
        ?!Z     JMP     :-
:
                SUB[M]  @V_HDS, R4, V_HDST
        ?Z      RET
                JMP     h_status

; h_wait: the timeout of HTTP$, MON_E_TTIMEOUT, when the exchange took
; HTTP_WAIT microseconds; else the console polled, so that CTRL-C is a
; break, at the statement, which CONT runs again. Uses R1-R6.
h_wait
                SUB     R1, @io.us, @V_HTIME
                CMP     R1, HTTP_WAIT
        ?!C     JMP     :+
                PUSH    R8
                MOVE    R8, @V_STMT
                CALL    poll_tick
                POP     R8
                RET
:
                MOVE    R1, MON_E_TTIMEOUT
                JMP     h_raise

; h_byte: the byte R1 of the body: of a status of 200 decoded from UTF-8
; into the body's block, else its first line kept for DS$, after which the
; status is raised. Uses R1-R7.
h_byte
                CMP     @V_HSTAT, 200
        ?Z      JMP     h_utf8
                CMP     R1, 10          ; the end of another status's first line
        ?Z      JMP     h_status
                CMP     R1, 13
        ?Z      JMP     h_status
                MOVE    R2, @V_HDS
                CMP     R2, DSS_MAX
        ?!C     RET
                SUB     R3, R1, 0x20
                CMP     R3, 0x5F
        ?!C     RET                     ; a control code, or not ASCII
                MOVE    @V_HDST[R2], R1
                ADD     @V_HDS, R2, 1
                RET
; UTF-8: a sequence cut short is a ?, and its byte starts anew
h_utf8
                MOVE[M] R2, @V_HNEED
        ?Z      JMP     h_lead
                AND     R3, R1, 0xC0
                CMP     R3, 0x80
        ?!Z     JMP     :+
                SHL     R3, @V_HCP, 6
                AND     R4, R1, 0x3F
                OR      R1, R3, R4
                MOVE    @V_HCP, R1
                DEC     R2, R2
                MOVE    @V_HNEED, R2
                TST     R2
        ?!Z     RET
                JMP     h_cp
:
                CLR     @V_HNEED
                PUSH    R1
                MOVE    R1, 0x3F
                CALL    h_put
                POP     R1
h_lead
                CMP     R1, 0x80
        ?C      JMP     h_put           ; ASCII
                CMP     R1, 0xC0
        ?C      JMP     h_q             ; a byte that starts no sequence
                ONE     R2
                AND     R3, R1, 0x1F
                CMP     R1, 0xE0
        ?C      JMP     :+
                MOVE    R2, 2
                AND     R3, R1, 0x0F
                CMP     R1, 0xF0
        ?C      JMP     :+
                MOVE    R2, 3
                AND     R3, R1, 0x07
                CMP     R1, 0xF8
        ?!C     JMP     h_q
:
                MOVE    @V_HNEED, R2
                MOVE    @V_HCP, R3
                RET
; h_cp: the code point R1 as a code of the screen: the arrows U+2190 to
; U+2199 and the blocks U+2580 to U+258F as the low byte of their code
; point, the codes of their glyphs in the character ROM, ISO 8859-1 as it
; is, and a ? for U+0080 to U+009F and anything else
h_cp
                SUB     R2, R1, 0x2190
                CMP     R2, 10
        ?C      JMP     :+
                SUB     R2, R1, 0x2580
                CMP     R2, 16
        ?C      JMP     :+
                SUB     R2, R1, 0x80
                CMP     R2, 0x20
        ?C      JMP     h_q
                CMP     R1, 0x100
        ?C      JMP     h_put
h_q
                MOVE    R1, 0x3F        ; ?
                JMP     h_put
:
                AND     R1, R1, 0xFF
; h_put: the code R1 to the body, or String too long past its block
h_put
                MOVE    R2, @V_HN
                CMP     R2, HTTP_BODY
        ?!C     JMP     h_long
                ADD     R3, R2, @V_HBODY
                MOVE    @R3, R1
                ADD     @V_HN, R2, 1
                RET

; URL$(S$): S$ percent-encoded for the path of a URL: a letter, a digit,
; and -._~ stay, a character from 0x80 becomes the two bytes of its
; UTF-8 as %XX%XX, and any other %XX, so a blank is %20. Its block
; takes S$'s slot, as + takes Y's. Uses R1-R7.
f_url
                CALL    s_paren
                CALL    s_top
                CLR     R5              ; the characters of the result
:
                DEC[M]  R2, R2
        ?N      JMP     :+
                MOVE    R6, @R1++
                CALL    url_kind
                ADD     R5, R5, R7
                JMP     :-
:
                CMP     R5, STR_MAX+1
        ?!C     JMP     err_strlong
                DEC     R2, @V_SSP
                OR      R2, R2, TAG_SLOT
                MOVE    R1, R5
                CALL    salloc
                MOVE    R4, R1
                CALL    s_top           ; again, as the sweep may have moved S$
                MOVE    @R3, R4
                MOVE    @1[R3], R5
                MOVE    R5, R1
:
                DEC[M]  R2, R2
        ?N      RET
                MOVE    R6, @R5++
                CALL    url_kind
                CMP     R7, 3
        ?Z      JMP     :+
        ?C      MOVE    @R4++, R6       ; as it is
        ?C      JMP     :-
                SHR     R1, R6, 6       ; two bytes of UTF-8
                OR      R1, R1, 0xC0
                CALL    url_hex
                AND     R6, R6, 0x3F
                OR      R6, R6, 0x80
:
                MOVE    R1, R6
                CALL    url_hex
                JMP     :--

; url_kind: R7 the characters that URL$ makes of the character R6: 1, 3,
; or 6. Uses R3 and R7.
url_kind
                MOVE    R7, 6
                CMP     R6, 0x80
        ?!C     RET
                ONE     R7
                OR      R3, R6, 0x20
                SUB     R3, R3, 0x61
                CMP     R3, 26
        ?C      RET                     ; a letter
                SUB     R3, R6, 0x30
                CMP     R3, 10
        ?C      RET                     ; a digit
                CMP     R6, 0x2D        ; -
        ?Z      RET
                CMP     R6, 0x2E        ; .
        ?Z      RET
                CMP     R6, 0x5F        ; _
        ?Z      RET
                CMP     R6, 0x7E        ; ~
        ?Z      RET
                MOVE    R7, 3
                RET

; url_hex: % and the byte R1 in 2 hex digits to the words from R4. Uses R3.
url_hex
                MOVE    @R4++, 0x25
                SHR     R3, R1, 4
                CALL    :+
                AND     R3, R1, 0xF
:
                ADD     R3, R3, 0x30
                CMP     R3, 0x3A
        ?!C     ADD     R3, R3, 7       ; A to F
                MOVE    @R4++, R3
                RET

S_NODHCP
                .ASCII_B 'No answer from a DHCP server'
                .DAT    0
S_MASK          .ASCII_B 'Mask '
S_GW            .ASCII_B 'Gateway '
                .DAT    0
S_DNS           .ASCII_B 'DNS server '
S_DSRV          .ASCII_B 'DHCP server '
                .DAT    0
S_OCTET         .ASCII_B 'octet'
S_STAR          .ASCII_B '*'
S_BADTFTP
                .ASCII_B 'Not a TFTP server: IP[:PORT], such as "192.168.1.10" or "192.168.1.10:6969"'
S_NOTFTP
                .ASCII_B 'No answer from the TFTP server'
S_TFTPERR
                .ASCII_B 'TFTP error '
S_NOIP          .ASCII_B 'No IP address; IP or DHCP sets one'
S_NOROUTE
                .ASCII_B 'No answer to ARP from the server, or from the gateway'
S_NTPSRV
                .ASCII_B 'NTP server '
S_POOL          .ASCII_B 'pool.ntp.org'
                .DAT    0
; The pattern that clock_zone gives clk_parse is in this text, HH:MM from
; byte 17 up to the quote after it, so a change of the text before it
; moves it
S_BADNTP
                .ASCII_B 'Not an offset: "+HH:MM" or "-HH:MM", local time less UTC, such as "+01:00"'
S_NODNS         .ASCII_B 'No DNS server; DHCP gets one'
                .DAT    0
S_DNSTIME
                .ASCII_B 'No answer from the DNS server'
S_DNSNAME
                .ASCII_B 'No such name'
                .DAT    0
S_DNSFAIL
                .ASCII_B 'DNS error'
S_NONTP         .ASCII_B 'No answer from the time server'
S_NTPBAD
                .ASCII_B 'The time server is not to be trusted'
                .DAT    0
S_NTPKOD
                .ASCII_B 'The time server refused: '
S_HTTP          .ASCII_B 'http://'
S_HTTPS         .ASCII_B 'https://'
                .DAT    0
S_HNOT          .ASCII_B 'Not an HTTP server'
S_HSHORT
                .ASCII_B 'The answer of the server was cut short'
S_HSTAT         .ASCII_B 'HTTP status '
                .DAT    0
S_TREF          .ASCII_B 'The server refused the connection'
S_TRESET
                .ASCII_B 'The server reset the connection'
S_TTIME         .ASCII_B 'No answer from the server'
S_UPORT         .ASCII_B 'Not a port: 1 to 65535'
S_UCLOSED
                .ASCII_B 'UDP is not open; UDP OPEN opens it'
S_TLSNO         .ASCII_B 'No TLS or SSH on this board'
                .DAT    0
S_TLSBUSY
                .ASCII_B 'TLS is in use'
S_TLSCLOCK
                .ASCII_B 'Clock not set'
S_TLSPROTO
                .ASCII_B 'TLS protocol error'
S_TLSALERT
                .ASCII_B 'TLS alert '
S_TLSTAG
                .ASCII_B 'Bad TLS record'
S_TLSROOT
                .ASCII_B 'No trusted root'
S_TLSSIG
                .ASCII_B 'Bad certificate signature'
S_TLSNAME
                .ASCII_B 'Wrong host name'
S_TLSDATE
                .ASCII_B 'Certificate out of date'
S_TLSCERT
                .ASCII_B 'Bad certificate'
S_SSHKEY
                .ASCII_B 'No SSH host key'
S_SSHPROTO
                .ASCII_B 'SSH protocol error'
S_SSHALG
                .ASCII_B 'No SSH algorithm in common'
S_SSHTAG
                .ASCII_B 'Bad SSH packet'
S_SSHTIME
                .ASCII_B 'SSH handshake too slow'
S_SSHSIG
                .ASCII_B 'Bad SSH host signature'
S_SSHAUTH
                .ASCII_B 'SSH login refused'
S_SSHSTRICT
                .ASCII_B 'No strict SSH key exchange'
; What SSHKEY$ writes first, and the characters of base64
S_SHA           .ASCII_B 'SHA256:'
S_B64           .ASCII_B 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
                .DAT    0
; The failures of the network, and their texts, which io_fail's
; io_text shows (basic_trap.nasm), and a 0
IO_TEXTS
                .DAT    MON_E_NOIP, S_NOIP, MON_E_NOROUTE, S_NOROUTE, MON_E_NODNS, S_NODNS
                .DAT    MON_E_DNSTIME, S_DNSTIME, MON_E_DNSNAME, S_DNSNAME, MON_E_DNSFAIL, S_DNSFAIL
                .DAT    MON_E_NODHCP, S_NODHCP, E_NTPTIME, S_NONTP, E_NTPBAD, S_NTPBAD
                .DAT    E_NTPKOD, S_NTPKOD, E_TNOANS, S_NOTFTP, E_TERROR, S_TFTPERR
                .DAT    E_TBAD, S_BADTFTP, E_NTPOFF, S_BADNTP, E_HNOTHTTP, S_HNOT
                .DAT    E_HSHORT, S_HSHORT, E_HSTATUS, S_HSTAT, MON_E_TREFUSED, S_TREF
                .DAT    MON_E_TRESET, S_TRESET, MON_E_TTIMEOUT, S_TTIME
                .DAT    MON_E_PORT, S_UPORT, MON_E_UCLOSED, S_UCLOSED
                .DAT    E_TLSNO, S_TLSNO, E_TLSNO-1, S_TLSBUSY, E_TLSNO-2, S_TLSCLOCK
                .DAT    E_TLSNO-3, S_TLSPROTO, E_TLSALERT, S_TLSALERT, E_TLSNO-5, S_TLSTAG
                .DAT    E_TLSNO-6, S_TLSROOT, E_TLSNO-7, S_TLSSIG, E_TLSNO-8, S_TLSNAME
                .DAT    E_TLSNO-9, S_TLSDATE, E_TLSCERT, S_TLSCERT
                .DAT    E_SSHKEY, S_SSHKEY, E_SSHKEY-1, S_SSHPROTO, E_SSHKEY-2, S_SSHALG
                .DAT    E_SSHKEY-3, S_SSHTAG, E_SSHKEY-4, S_SSHTIME
                .DAT    E_SSHSIG, S_SSHSIG, E_SSHSIG-1, S_SSHAUTH
                .DAT    E_SSHSIG-2, S_SSHSTRICT, 0
