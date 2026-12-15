; Records the raw samples of the board's source of noise, the XADC at
; 0xFFFFFF53 (issue #230), for tools/noise.py. Each word read there has a
; count of the conversions in bits 31..16 and the conversion in bits
; 15..0. The program waits for each new count, and keeps the 16 bits of
; its conversion, two to a word from BUF, the first in the low half. It
; sums the conversions that came while it was storing, which it did not
; see, at MISSED, and halts after SAMPLES of them.
NOISE           .EQU    0xFFFFFF53
MISSED          .EQU    0x0FFF
BUF             .EQU    0x1000
SAMPLES         .EQU    0x10000         ; in 0x8000 words, which fit 64K

                MOVE    R1, BUF
                MOVE    R2, SAMPLES
                CLR     R7              ; the conversions missed
                MOVE    R3, @NOISE      ; the last word read
SAMPLE
:               MOVE    R4, @NOISE
                XOR     R5, R4, R3
                SHR[M]  R0, R5, 16      ; Z: the same count
        ?Z      JMPR    :-
                SHR     R5, R4, 16
                SHR     R6, R3, 16
                SUB     R5, R5, R6
                SUB     R5, R5, 1
                AND     R5, R5, 0xFFFF  ; the counts between the two
                ADD     R7, R7, R5
                MOVE    R3, R4
                AND     R4, R4, 0xFFFF
                AND[M]  R0, R2, 1       ; Z: an even count left, a low half
        ?Z      MOVE    @R1, R4
        ?Z      JMP     :+
                SHL     R4, R4, 16
                OR      @R1, @R1, R4
                ADD     R1, R1, 1
:               SUB[M]  R2, R2, 1
        ?!Z     JMP     SAMPLE
                MOVE    @MISSED, R7
                HALT
