; The test of the SSH server's transport (doc/SSH.md, stage 3), which
; tools/sshtest.py runs under the ROM of the tests in niceemu with
; --eth-udp and a card that holds NICE/SSH/HOSTKEY, against the clients of
; tools/lib/sshpeer.py on tcppeer.py's frames, the host 10.0.0.2, and
; OpenSSH's ssh through a bridge. Each case listens on a port of sn.ports,
; where the peer connects, calls ssh_state until the handshake is done,
; the phase PH_AUTH, or the session ends, or SN_LIMIT, then, after a
; handshake, 0.3 s more for the bytes that wait, and aborts the
; connection, and stores its results from SN_RES on, a word each, which
; sshtest.py dumps and checks: ssh_listen's result, the last of
; ssh_state, the phase, the most steps of the CPU in a call of ssh_state,
; and their sum, up to the handshake's end, and the keys of the two ways and the session's identifier, as the
; block has them. The program returns the number of the words stored.
; The Makefile joins nice_cpu's start_mon.nasm before it, and the
; monitor's monlib.nasm, mon.nasm, and nice_cpu's lib.nasm after it.

SN_RES          .EQU    0x41000         ; the results, a word each
SN_CB           .EQU    0x42000         ; the TCP control block, of rings of
SN_SIZES        .EQU    0x10000800      ; 4096 and 2048 bytes
SN_BLOCK        .EQU    0x44000         ; the session block
SN_US           .EQU    0xFFFFFF44      ; the microseconds
SN_STEPS        .EQU    0xFFFFFF42      ; the steps of the CPU
SN_LIMIT        .EQU    60000000        ; a case's limit, 60 s
SN_PHASE        .EQU    18              ; the block's words, as ssh_server.nasm has them:
SN_PH_AUTH      .EQU    9               ; SB_PHASE and PH_AUTH,
SN_RKEY         .EQU    111             ; SB_RKEY, 16 words,
SN_WKEY         .EQU    127             ; SB_WKEY, 16 words,
SN_SID          .EQU    87              ; and SB_SID, 8 words

_main
                MOVE    R7, SN_RES
                MOVE    R1, sn.set
                CALL    _mon_net_set
                MOVE    R10, sn.ports
:
                MOVE[M] R2, @R10++
        ?Z      JMPR    :+
                CALL    sn.case
                JMPR    :-
:
                SUB     R1, R7, SN_RES
                RET

; sn.case: the case of the port R2: tcp_listen, ssh_listen, then
; ssh_state until the handshake is done, or the session ends, or SN_LIMIT,
; and the results stored. Uses R1-R6, R8, R9, and R11, saved.
sn.case
                PUSH    R11
                MOVE    R1, SN_CB
                MOVE    R3, SN_SIZES
                CALL    _mon_tcp_listen
                MOVE    R8, R1          ; the handle
                MOVE    R1, R8
                MOVE    R2, SN_BLOCK
                CLR     R3
                CALL    _mon_ssh_listen
                MOVE    @R7++, R1
                ADD     R11, @SN_US, SN_LIMIT
                CLR     R9              ; the most steps in a call
                CLR     @sn.sum         ; and their sum
sn.poll
                MOVE    R6, @SN_STEPS
                PUSH    R6
                MOVE    R1, SN_BLOCK
                CALL    _mon_ssh_state
                POP     R6
                SUB     R6, @SN_STEPS, R6
                ADD     @sn.sum, @sn.sum, R6
                CMP     R6, R9
        ?!C     MOVE    R9, R6
                TST     R1
        ?N      JMPR    sn.done
                CMP     R1, 3           ; MON_TCP_PEER_CLOSED
        ?Z      JMPR    sn.done
                CMP     @SN_BLOCK+SN_PHASE, SN_PH_AUTH
        ?Z      JMPR    sn.done
                PUSH    R1
                CALL    _mon_net_poll
                POP     R1
                SUB[M]  R2, @SN_US, R11
        ?N      JMPR    sn.poll
                MOVE    R1, -1          ; out of time
sn.done
                MOVE    @R7++, R1
                CMP     R1, 6           ; MON_TCP_HANDSHAKE: 0.3 s more, for
        ?!Z     JMPR    :++             ; the bytes that wait to go out
                ADD     R11, @SN_US, 300000
:
                MOVE    R1, SN_BLOCK
                CALL    _mon_ssh_state
                CALL    _mon_net_poll
                SUB[M]  R2, @SN_US, R11
        ?N      JMPR    :-
:
                MOVE    @R7++, @SN_BLOCK+SN_PHASE
                MOVE    @R7++, R9
                MOVE    @R7++, @sn.sum
                MOVE    R1, SN_BLOCK+SN_RKEY
                MOVE    R2, 16
                CALL    sn.store
                MOVE    R1, SN_BLOCK+SN_WKEY
                MOVE    R2, 16
                CALL    sn.store
                MOVE    R1, SN_BLOCK+SN_SID
                MOVE    R2, 8
                CALL    sn.store
                MOVE    R1, R8          ; the abort frees the handle at once
                MOVE    R2, 1
                CALL    _mon_tcp_close
                POP     R11
                RET

; sn.store: the R2 words at R1 stored. Uses R1 and R2.
sn.store
                MOVE    @R7++, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    sn.store
                RET

; The ports of the cases, which sshtest.py's CASES lists in this order,
; up to a 0
sn.ports
                .DAT    2200, 2201, 2202, 2203, 2204, 2205, 2206, 2207, 2208, 2209, 2210, 2211
                .DAT    2212, 2213, 2214, 2215, 0

sn.sum          .DAT    0               ; the steps in the calls of ssh_state
sn.set          .DAT    0x0A000009, 0xFFFFFF00, 0, 0
