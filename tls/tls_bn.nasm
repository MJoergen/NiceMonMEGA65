; The numbers of many words (doc/TLS.md, stage 1): a number of n words
; is its words, the lowest first, each a word as the MPU multiplies them,
; in plain addresses. X25519's field and RSA's Montgomery products are
; built on them.

; bn_mul: the product of the n words at R2 and the n words at R3, n in R4,
; 1 or more, written to the 2n words at R1, which may not overlap them.
; The product is formed column by column, each a sum of products of
; a word of each, in an accumulator of 3 words, R5 to R7, as in Comba's
; method. Uses R1-R6, and keeps R7-R12.
bn_mul
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CLR     R5              ; the accumulator
                CLR     R6
                CLR     R7
                CLR     R8              ; k, the column
                SUB     R12, R0, R4     ; -n
                SHL     R11, R4, 1      ; 2n - 1, the columns
                SUB     R11, R11, 1
bn_mul_col
                ADD     R9, R8, R12     ; lo = max(0, k - n + 1)
                ADD[M]  R9, R9, 1
        ?N      CLR     R9
                SUB     R10, R4, 1      ; hi = min(k, n - 1)
                CMP     R8, R10
        ?C      MOVE    R10, R8
                SUB     R10, R10, R9    ; the products, hi - lo + 1
                ADD     R10, R10, 1
                PUSH    R2
                PUSH    R3
                ADD     R2, R2, R9      ; a + lo, read upward,
                ADD     R3, R3, R8      ; and b + k - lo + 1, downward
                SUB     R3, R3, R9
                ADD     R3, R3, 1
:
                MOVE    @MPU_A, @R2++
                MOVE    @MPU_B, @--R3
                ADD[M]  R5, R5, @MPU_UMUL_LO
                ADD[CM] R6, R6, @MPU_UMUL_HI
                ADD[C]  R7, R7, 0
                DEC[M]  R10, R10
        ?!Z     JMPR    :-
                POP     R3
                POP     R2
                MOVE    @R1++, R5       ; the column's word, and the rest on
                MOVE    R5, R6
                MOVE    R6, R7
                CLR     R7
                ADD     R8, R8, 1
                CMP     R8, R11
        ?!Z     JMP     bn_mul_col
                MOVE    @R1, R5
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
