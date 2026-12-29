; The test of the SSH server (doc/SSH.md), which tools/sshtest.py runs
; under the ROM of the tests in niceemu with --eth-udp and a card that
; holds NICE/SSH/HOSTKEY, against the clients of tools/lib/sshpeer.py on
; tcppeer.py's frames, the host 10.0.0.2, and OpenSSH's ssh through a
; bridge.
;
; It has SN_CASES cases, 0 on, each a session on the port 2200 and its
; number, SN_SLOTS of them at once, each in a slot of its own, and goes on
; with each in turn. A case listens, and once its shell is open echoes
; the bytes of its channel until the client's EOF, then closes the
; session, and polls until the handle is free. The last case has TCP
; rings of 512 bytes, as BASIC's are, so that its echo waits in the
; session's packets to send. A session that ends with
; an error is closed likewise, and one whose first byte of a call is "!"
; aborted. sshcl.bin is this program with SN_CLIENT 1, for
; tools/sshcltest.py: its cases connect to the host 10.0.0.2 as clients,
; and are the same from there. sshtest.py dumps and checks the CASE_WORDS words that each case
; stores from SN_RES on, R_LISTEN to R_AFTER. The program returns their
; number.
;
; The Makefile joins nice_cpu's start_mon.nasm before it, and the
; monitor's monlib.nasm, mon.nasm, and nice_cpu's lib.nasm after it.

SN_CLIENT       .EQU    0               ; 1 for sshcl.bin, the client's test,
SN_CASES        .EQU    29              ; and as sshtest.py's CASES, or sshcltest.py's
SN_SLOTS        .EQU    4
SN_RES          .EQU    0x41000         ; the results
SN_SLOT         .EQU    0x44000         ; the slots, S_WORDS words each
SN_SIZES        .EQU    0x10000800      ; the rings, of 4096 and 2048 bytes,
SN_SMALL        .EQU    0x02000200      ; and the last case's, of 512 each
SN_US           .EQU    0xFFFFFF44      ; the microseconds
SN_STEPS        .EQU    0xFFFFFF42      ; the steps of the CPU
SN_LIMIT        .EQU    60000000        ; a case's limit, 60 s
SN_CLOSE        .EQU    10000000        ; and its close's, 10 s

S_CB            .EQU    0               ; a slot: the TCP control block,
S_BLOCK         .EQU    0x700           ; the session block,
S_BUF           .EQU    0x1000          ; 1024 bytes to echo,
S_STATE         .EQU    0x1100          ; 0 free, 1 runs, or 2 closes,
S_RES           .EQU    0x1101          ; the case's results,
S_DEAD          .EQU    0x1102          ; its limit, in microseconds,
S_POS           .EQU    0x1103          ; the byte address of the bytes to echo,
S_LEN           .EQU    0x1104          ; and their number,
S_OPENED        .EQU    0x1105          ; and whether the keys were stored
S_WORDS         .EQU    0x1400

R_LISTEN        .EQU    0               ; the results: ssh_listen's,
R_LAST          .EQU    1               ; what ended the session: the state or an
                ; error, 33 for an abort, or -1 for the limit,
R_PHASE         .EQU    2               ; the phase then,
R_MOST          .EQU    3               ; the most steps of the CPU in a call,
R_SUM           .EQU    4               ; and their sum,
R_ECHO          .EQU    5               ; the bytes echoed,
R_FINAL         .EQU    6               ; ssh_state after the close: 0,
R_INFO          .EQU    7               ; ssh_info's result, and its 20 words,
R_KEYS          .EQU    28              ; the keys when the shell opened: the
                ; client's, the server's, 16 words each, and
                ; the session's identifier, 8,
R_SECRETS       .EQU    68              ; the OR of the secrets after the close,
R_AFTER         .EQU    69              ; and ssh_send on the free block
R_FP            .EQU    70              ; ssh_hostkey's result once the shell opened,
                ; and its 8 words,
R_EARLY         .EQU    79              ; and its result at the start
CASE_WORDS      .EQU    80

SN_PHASE        .EQU    18              ; the block's words, as ssh_common.nasm has them:
SN_SECRETS      .EQU    61              ; SB_COOKIE, the first of the secrets,
SN_SID          .EQU    115             ; SB_SID,
SN_RKEY         .EQU    139             ; SB_RKEY and SB_WKEY,
SN_WBUF         .EQU    460             ; and SB_WBUF, after them

_main
                MOVE    R1, sn.set
                CALL    _mon_net_set
                MOVE    R1, SN_RES
                MOVE    R2, SN_CASES*CASE_WORDS
                CALL    sn.clear
                CLR     R7              ; the next case,
                MOVE    R8, SN_CASES    ; and those that are left
                MOVE    R10, SN_SLOT
                MOVE    R9, SN_SLOTS
:
                CLR     @S_STATE[R10]
                ADD     R10, R10, S_WORDS
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
sn.loop
                MOVE    R10, SN_SLOT
                MOVE    R9, SN_SLOTS
:
                MOVE    R11, @S_RES[R10]
                CALL    sn.slot
                ADD     R10, R10, S_WORDS
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
                CALL    _mon_net_poll
                TST     R8
        ?!Z     JMPR    sn.loop
                MOVE    R1, SN_CASES*CASE_WORDS
                RET

; sn.slot: the slot at R10, whose results are at R11, by a step
sn.slot
                MOVE    R1, @S_STATE[R10]
                TST     R1
        ?Z      JMPR    sn.start
                CMP     R1, 1
        ?Z      JMP     sn.run
                JMP     sn.closing

; sn.start: the next case, if one is left, in the slot at R10
sn.start
                CMP     R7, SN_CASES
        ?!C     RET
                SHL     R11, R7, 2      ; the case's results: 80 its number
                ADD     R11, R11, R7
                SHL     R11, R11, 4
                ADD     R11, R11, SN_RES
                MOVE    @S_RES[R10], R11
                MOVE    R1, SN_CLIENT
                TST     R1
        ?!Z     JMPR    sn.connect
                ADD     R1, R10, S_CB
                ADD     R2, R7, 2200
                MOVE    R3, SN_SIZES
                CMP     R7, SN_CASES-1
        ?Z      MOVE    R3, SN_SMALL
                CALL    _mon_tcp_listen
                ADD     R2, R10, S_BLOCK
                CLR     R3
                CALL    _mon_ssh_listen
                JMPR    :+
sn.connect
                ADD     R1, R10, S_CB
                MOVE    R2, 0x0A000002
                ADD     R3, R7, 2200
                MOVE    R4, SN_SIZES
                CMP     R7, SN_CASES-1
        ?Z      MOVE    R4, SN_SMALL
                CALL    _mon_tcp_open
                ADD     R2, R10, S_BLOCK
                MOVE    R3, 0x20000000+4*sn.name
                MOVE    R4, 0x00840032  ; 132 by 50
                CALL    _mon_ssh_connect
:
                MOVE    @R_LISTEN[R11], R1
                ADD     R1, R10, S_BLOCK
                ADD     R2, R11, R_FP+1
                CALL    _mon_ssh_hostkey
                MOVE    @R_EARLY[R11], R1
                ADD     R7, R7, 1
                ADD     @S_DEAD[R10], @SN_US, SN_LIMIT
                CLR     @S_LEN[R10]
                CLR     @S_OPENED[R10]
                MOVE    @S_STATE[R10], 1
                RET

; sn.run: the session of the slot at R10 by a step, and the echo
sn.run
                ADD     R1, R10, S_BLOCK
                MOVE    R5, _mon_ssh_state
                CALL    sn.timed
                TST     R1
        ?N      JMP     sn.end
                CMP     R1, 2           ; MON_TCP_OPEN, or 3, MON_TCP_PEER_CLOSED
        ?Z      JMPR    :+
                CMP     R1, 3
        ?!Z     JMP     sn.wait
:
                TST     @S_OPENED[R10]
        ?!Z     JMPR    :+
                CMP     @S_BLOCK+19[R10], 0  ; SB_END: no keys once it ended
        ?!Z     JMPR    :+
                MOVE    @S_OPENED[R10], 1
                ADD     R1, R11, R_KEYS
                ADD     R2, R10, S_BLOCK+SN_RKEY
                MOVE    R3, 32
                CALL    sn.copy
                ADD     R2, R10, S_BLOCK+SN_SID
                MOVE    R3, 8
                CALL    sn.copy
                ADD     R1, R10, S_BLOCK
                ADD     R2, R11, R_FP+1
                CALL    _mon_ssh_hostkey
                MOVE    @R_FP[R11], R1
:
                TST     @S_LEN[R10]
        ?Z      JMPR    sn.recv
                ADD     R1, R10, S_BLOCK
                MOVE    R2, @S_POS[R10]
                MOVE    R3, @S_LEN[R10]
                MOVE    R5, _mon_ssh_send
                CALL    sn.timed
                TST     R1
        ?N      JMP     sn.end
        ?Z      JMPR    sn.wait
                ADD     @S_POS[R10], @S_POS[R10], R1
                SUB     @S_LEN[R10], @S_LEN[R10], R1
                ADD     @R_ECHO[R11], @R_ECHO[R11], R1
                RET
sn.recv
                ADD     R2, R10, S_BUF
                SHL     R2, R2, 2
                ADD     R2, R2, 0x20000000
                MOVE    @S_POS[R10], R2
                ADD     R1, R10, S_BLOCK
                MOVE    R3, 1024
                MOVE    R5, _mon_ssh_recv
                CALL    sn.timed
                CMP     R1, -57         ; MON_E_TEOF
        ?Z      MOVE    R1, 3
        ?Z      JMPR    sn.end
                TST     R1
        ?N      JMPR    sn.end
        ?Z      JMPR    sn.wait
                MOVE    @S_LEN[R10], R1
                MOVE    R2, @S_POS[R10]
                CMP     @R2, 0x21       ; "!"
        ?!Z     RET
                MOVE    R1, 33
                CALL    sn.keep
                MOVE    R2, 1
                JMPR    sn.close
sn.wait
                SUB[M]  R1, @SN_US, @S_DEAD[R10]
        ?N      RET
                MOVE    R1, -1          ; out of time

; sn.end: the session ended with R1: its results stored, and it is closed
sn.end
                CALL    sn.keep
                CLR     R2
sn.close
                ADD     R1, R10, S_BLOCK
                CALL    _mon_ssh_close
                MOVE    @S_STATE[R10], 2
                ADD     @S_DEAD[R10], @SN_US, SN_CLOSE
                RET

; sn.keep: R1, the phase, and what ssh_info gives, stored
sn.keep
                MOVE    @R_LAST[R11], R1
                MOVE    @R_PHASE[R11], @S_BLOCK+SN_PHASE[R10]
                ADD     R1, R10, S_BLOCK
                ADD     R2, R11, R_INFO+1
                CALL    _mon_ssh_info
                MOVE    @R_INFO[R11], R1
                RET

; sn.closing: the close of the slot at R10 by a step, and its end
sn.closing
                ADD     R1, R10, S_BLOCK
                MOVE    R5, _mon_ssh_state
                CALL    sn.timed
                MOVE    @R_FINAL[R11], R1
                TST     R1
        ?Z      JMPR    :+
                SUB[M]  R1, @SN_US, @S_DEAD[R10]
        ?N      RET
:
                CLR     R1
                ADD     R2, R10, S_BLOCK+SN_SECRETS
                MOVE    R3, SN_WBUF-SN_SECRETS
:
                OR      R1, R1, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    @R_SECRETS[R11], R1
                ADD     R1, R10, S_BLOCK
                ADD     R2, R10, S_BUF
                SHL     R2, R2, 2
                ADD     R2, R2, 0x20000000
                MOVE    R3, 1
                CALL    _mon_ssh_send
                MOVE    @R_AFTER[R11], R1
                CLR     @S_STATE[R10]
                SUB     R8, R8, 1
                RET

; sn.timed: the entry R5 called, with its steps in R_MOST and R_SUM of
; the results at R11. R1 = what it gives. Uses R1-R6.
sn.timed
                MOVE    R6, @SN_STEPS
                PUSH    R6
                CALL    R5
                POP     R6
                SUB     R6, @SN_STEPS, R6
                ADD     @R_SUM[R11], @R_SUM[R11], R6
                CMP     R6, @R_MOST[R11]
        ?!C     MOVE    @R_MOST[R11], R6
                RET

; sn.copy: the R3 words at R2 copied to R1, both going on. sn.clear: the R2
; words at R1 cleared.
sn.copy
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    sn.copy
                RET
sn.clear
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    sn.clear
                RET

sn.set          .DAT    0x0A000009, 0xFFFFFF00, 0, 0
sn.name         .ASCII_B 'anna of the bbs'
                .DAT    0
