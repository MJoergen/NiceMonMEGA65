; random_fill (doc/TLS.md, stage 1): random words for the keys of TLS,
; and for programs. Each block of 8 words is the SHA-256 of its count and
; of 64 pairs of a reading of the board's source of noise, the XADC at
; NOISE, each a new one, and the word of random numbers at RANDOM, which
; mixes the times of the board's events and the noise. A reading's low 8
; bits hold some 3.7 to 5.1 bits of min-entropy (doc/SYSTEM.md, Random
; numbers), so a block hashes some 240 bits of the XADC's alone. Where
; NOISE reads 0, as in niceemu, there is no source to wait for, and the
; words come from RANDOM alone.

NOISE           .EQU    0xFFFFFF53
RND_READS       .EQU    64              ; the pairs of a block
RND_WAIT        .EQU    1000            ; the tries for a new reading

; t_random: entry 58. R1 the word address of a buffer, plain or in the
; word window, R2 a number of words. Fills them. R1 = 0.
t_random
                CALL    t_waddr
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R11, R1         ; the buffer
                MOVE    R12, R2         ; the words to go
                SUB     SP, SP, SHA_WORDS+8
                MOVE    R7, SP          ; a context, and a block of 8 words
                CLR     R10             ; the count of the blocks
rnd_block
                TST     R12
        ?Z      JMP     rnd_done
                MOVE    R1, R7
                CALL    sha_init
                CLR     R8              ; sha_put's count
                MOVE    R2, R10
                CALL    sha_put32
                MOVE    R9, RND_READS
rnd_read
                MOVE    R2, @NOISE      ; a new reading, but with no source
                TST     R2
        ?Z      JMPR    :++
                MOVE    R3, RND_WAIT
:
                CMP     R2, @NOISE
        ?!Z     JMPR    :+
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
:
                MOVE    R2, @NOISE
                CALL    sha_put32
                MOVE    R2, @RANDOM
                CALL    sha_put32
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    rnd_read
                MOVE    @SHA_COUNT[R7], R8
                MOVE    R1, R7
                ADD     R2, R7, SHA_WORDS
                CALL    sha_end
                ADD     R1, R7, SHA_WORDS  ; up to 8 words of it
                MOVE    R2, 8
:
                MOVE    @R11++, @R1++
                SUB[M]  R12, R12, 1
        ?Z      JMPR    rnd_done
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                ADD     R10, R10, 1
                JMPR    rnd_block
rnd_done
                ADD     SP, SP, SHA_WORDS+8
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                CLR     R1
                RET
