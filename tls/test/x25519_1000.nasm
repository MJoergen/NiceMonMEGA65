; X25519's 1000 iterations of RFC 7748 §5.2 (doc/TLS.md, stage 1): k
; and u start as 9, and each turn k becomes X25519(k, u) and u the old k.
; It prints k, its 8 words in hex, as the byte window reads its bytes.
; make slow runs it, some 3 billion steps.

_main           MOVE    R7, 1000
:
                MOVE    R1, x1000.out
                MOVE    R2, x1000.k
                MOVE    R3, x1000.u
                CALL    t_x25519
                MOVE    R1, 8
                MOVE    R2, x1000.k
                MOVE    R3, x1000.u
:
                MOVE    @R3++, @R2      ; u = k, and k = the result
                MOVE    @R2++, @x1000.out-x1000.k[R2]
                SUB[M]  R1, R1, 1
        ?!Z     JMPR    :-
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :--
                MOVE    R7, x1000.k
                MOVE    R8, 8
:
                MOVE    R1, @R7++
                CALL    x1000.word
                SUB[M]  R8, R8, 1
        ?!Z     JMPR    :-
                MOVE    R1, 10
                CALL    _nice_putc
                CLR     R1
                RET

; x1000.word: the word R1 in 8 hex digits
x1000.word
                MOVE    R9, R1
                MOVE    R10, 8
:
                ROL     R9, R9, 4
                AND     R1, R9, 15
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 7
                CALL    _nice_putc
                SUB[M]  R10, R10, 1
        ?!Z     JMPR    :-
                RET

x1000.out
                .BLK    8
x1000.k         .DAT    9, 0, 0, 0, 0, 0, 0, 0
x1000.u         .DAT    9, 0, 0, 0, 0, 0, 0, 0
