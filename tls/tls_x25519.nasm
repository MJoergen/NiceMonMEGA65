; X25519 of RFC 7748 (doc/TLS.md, stage 1), the entry x25519. The field
; is the numbers mod p = 2^255 - 19, each in 8 words, below 2^256 but not
; always below p: 2^256 = 38 mod p, so a carry out of the top word folds
; back as 38. fe_freeze takes a number below p at the end.

; The frame of X25519, x_start to x_end: the field's numbers of the
; ladder, 8 words each, the constant a24, and the result of the inversion,
; then the scalar, clamped, the swap that waits, and the bit t, from 254
; down. The entry x25519 has it on the stack, and the SSH server in its
; session block, for its steps.
XF_X1           .EQU    0
XF_X2           .EQU    8
XF_Z2           .EQU    16
XF_X3           .EQU    24
XF_Z3           .EQU    32
XF_A            .EQU    40
XF_AA           .EQU    48
XF_B            .EQU    56
XF_BB           .EQU    64
XF_E            .EQU    72
XF_C            .EQU    80
XF_D            .EQU    88
XF_DA           .EQU    96
XF_CB           .EQU    104
XF_T            .EQU    112
XF_A24          .EQU    120
XF_R            .EQU    128
XF_K            .EQU    136             ; the scalar,
XF_SWAP         .EQU    144             ; the swap,
XF_BIT          .EQU    145             ; and t, -1 once the ladder is done
XF_WORDS        .EQU    146

; t_x25519: entry 56. R1 the word address of 8 words for the result, R2
; that of a scalar, 8 words, R3 that of a point's u, 8 words, each little-
; endian, as the byte window reads the 32 bytes of RFC 7748, and plain or
; in the word window. The scalar is clamped and the u's top bit cleared,
; as the RFC says. R1 = 0.
t_x25519
                PUSH    R9
                PUSH    R10
                PUSH    R12
                CALL    t_waddr
                MOVE    R9, R1          ; the result
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R10, R1         ; the scalar
                MOVE    R1, R3
                CALL    t_waddr
                MOVE    R3, R1
                MOVE    R2, R10
                SUB     SP, SP, XF_WORDS
                MOVE    R12, SP
                CALL    x_start
                MOVE    R1, 255
                CALL    x_slice
                MOVE    R1, R9
                CALL    x_end
                ADD     SP, SP, XF_WORDS
                CLR     R1
                POP     R12
                POP     R10
                POP     R9
                RET

; x_start: X25519 of the scalar at the plain address R2 and the u at the
; plain address R3 started in the frame at R12: the scalar clamped, x1 =
; x3 = u with its top bit 0, x2 = 1, z2 = 0, z3 = 1, a24, no swap, and t
; 254. Uses R1-R4, and keeps R5-R12.
x_start
                ADD     R1, R12, XF_K   ; the scalar, clamped
                MOVE    R4, 8
:
                MOVE    @R1++, @R2++
                DEC[M]  R4, R4
        ?!Z     JMPR    :-
                AND     @XF_K[R12], @XF_K[R12], -8
                AND     @XF_K+7[R12], @XF_K+7[R12], 0x7FFFFFFF
                OR      @XF_K+7[R12], @XF_K+7[R12], 0x40000000
                MOVE    R1, R12         ; x1 = x3 = u, its top bit 0
                MOVE    R2, 8
:
                MOVE    R4, @R3++
                MOVE    @XF_X3[R1], R4
                MOVE    @R1++, R4
                DEC[M]  R2, R2
        ?!Z     JMPR    :-
                AND     @XF_X1+7[R12], @XF_X1+7[R12], 0x7FFFFFFF
                AND     @XF_X3+7[R12], @XF_X3+7[R12], 0x7FFFFFFF
                ADD     R1, R12, XF_X2  ; x2 = 1, z2 = 0, z3 = 1, a24
                CALL    fe_one
                ADD     R1, R12, XF_Z2
                CALL    fe_zero
                ADD     R1, R12, XF_Z3
                CALL    fe_one
                ADD     R1, R12, XF_A24
                CALL    fe_zero
                MOVE    @XF_A24[R12], 121665
                CLR     @XF_SWAP[R12]
                MOVE    @XF_BIT[R12], 254
                RET

; x_slice: up to R1 bits of the ladder of the frame at R12, from t down:
; R1 = the bits still left, 0 when the ladder is done. Uses R1-R6, and
; keeps R7-R12.
x_slice
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R9, R1
                MOVE    R7, @XF_BIT[R12]
                MOVE    R8, @XF_SWAP[R12]
x_ladder
                TST     R7
        ?N      JMP     x_slice_end
                TST     R9
        ?Z      JMP     x_slice_end
                SHR     R1, R7, 5       ; k_t
                ADD     R1, R1, R12
                MOVE    R1, @XF_K[R1]
                AND     R2, R7, 31
                SHR     R1, R1, R2
                AND     R1, R1, 1
                XOR     R8, R8, R1
                PUSH    R1
                MOVE    R1, R8
                CALL    x_cswap
                POP     R8
                MOVE    R10, x_step     ; the step, a table of operations
x_op
                ADD     R1, R12, @1[R10]
                ADD     R2, R12, @2[R10]
                ADD     R3, R12, @3[R10]
                CALL    @R10
                ADD     R10, R10, 4
                CMP     R10, x_step_end
        ?!Z     JMPR    x_op
                SUB     R7, R7, 1
                SUB     R9, R9, 1
                JMPR    x_ladder
x_slice_end
                MOVE    @XF_BIT[R12], R7
                MOVE    @XF_SWAP[R12], R8
                ADD     R1, R7, 1       ; the bits left
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; x_end: the ladder of the frame at R12, which x_slice has done, ended:
; the last swap, and x2 / z2, below p, written to the 8 words at the
; plain address R1. Uses R1-R6, and keeps R7-R12.
x_end
                PUSH    R7
                MOVE    R7, R1
                MOVE    R1, @XF_SWAP[R12]
                CALL    x_cswap
                ADD     R1, R12, XF_R   ; x2 / z2
                ADD     R2, R12, XF_Z2
                CALL    fe_inv
                ADD     R1, R12, XF_R
                ADD     R2, R12, XF_X2
                ADD     R3, R12, XF_R
                CALL    fe_mul
                ADD     R1, R12, XF_R
                CALL    fe_freeze
                ADD     R1, R12, XF_R
                MOVE    R3, 8
:
                MOVE    @R7++, @R1++
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                POP     R7
                RET

; x_cswap: x2, z2 and x3, z3 of the frame at R12 swapped when R1 is 1, by
; a mask, with no jump. Uses R1-R5.
x_cswap
                SUB     R1, R0, R1
                ADD     R2, R12, XF_X2
                MOVE    R3, 16
:
                XOR     R4, @R2, @16[R2]
                AND     R4, R4, R1
                XOR     @R2, @R2, R4
                XOR     @16[R2], @16[R2], R4
                ADD     R2, R2, 1
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                RET

; The ladder's step of RFC 7748 §5: the routine, the result, and the two
; operands of each operation, as offsets in the frame.
x_step
                .DAT    fe_add, XF_A, XF_X2, XF_Z2
                .DAT    fe_mul, XF_AA, XF_A, XF_A
                .DAT    fe_sub, XF_B, XF_X2, XF_Z2
                .DAT    fe_mul, XF_BB, XF_B, XF_B
                .DAT    fe_sub, XF_E, XF_AA, XF_BB
                .DAT    fe_add, XF_C, XF_X3, XF_Z3
                .DAT    fe_sub, XF_D, XF_X3, XF_Z3
                .DAT    fe_mul, XF_DA, XF_D, XF_A
                .DAT    fe_mul, XF_CB, XF_C, XF_B
                .DAT    fe_add, XF_T, XF_DA, XF_CB
                .DAT    fe_mul, XF_X3, XF_T, XF_T
                .DAT    fe_sub, XF_T, XF_DA, XF_CB
                .DAT    fe_mul, XF_T, XF_T, XF_T
                .DAT    fe_mul, XF_Z3, XF_X1, XF_T
                .DAT    fe_mul, XF_X2, XF_AA, XF_BB
                .DAT    fe_mul, XF_T, XF_A24, XF_E
                .DAT    fe_add, XF_T, XF_AA, XF_T
                .DAT    fe_mul, XF_Z2, XF_E, XF_T
x_step_end

; fe_zero, fe_one: the 8 words at R1 set to 0 or to 1. Use R1 and R2.
fe_one
                MOVE    @R1++, 1
                MOVE    R2, 7
                JMPR    :+
fe_zero
                MOVE    R2, 8
:
                CLR     @R1++
                DEC[M]  R2, R2
        ?!Z     JMPR    :-
                RET

; fe_mul: the 8 words at R1 = those at R2 times those at R3, mod p, any of
; them the same: the product of 16 words on the stack, and its high half
; folded back as 38 times. Uses R1-R6.
fe_mul
                PUSH    R1
                SUB     SP, SP, 16
                MOVE    R1, SP
                MOVE    R4, 8
                CALL    bn_mul
                MOVE    R2, SP          ; t
                MOVE    R1, @16[SP]
                MOVE    @MPU_B, 38
                CLR     R4              ; the carry
                MOVE    R3, 8
:
                MOVE    @MPU_A, @8[R2]  ; t[i] + 38 t[8 + i] + c
                ADD[M]  R5, R4, @MPU_UMUL_LO
                ADD[C]  R4, R0, @MPU_UMUL_HI
                ADD[M]  R5, R5, @R2++
                ADD[C]  R4, R4, 0
                MOVE    @R1++, R5
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                ADD     SP, SP, 16
                POP     R1
                MOVE    @MPU_A, R4      ; and 38 c
                MOVE    R4, @MPU_UMUL_LO
                JMPR    fe_fold

; fe_add: the 8 words at R1 = those at R2 plus those at R3, mod p, any of
; them the same. Uses R1-R4.
fe_add
                ADD[M]  @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                ADD[CM] @R1++, @R2++, @R3++
                SUB     R1, R1, 8
                ADD[C]  R4, R0, 0       ; a carry is 38
                SUB     R4, R0, R4
                AND     R4, R4, 38
; fe_fold: R4 added to the 8 words at R1, and a carry out folded back as
; 38, which cannot carry again: the words are then below 38. Uses R4.
fe_fold
                ADD[M]  @R1, @R1, R4
                ADD[CM] @1[R1], @1[R1], 0
                ADD[CM] @2[R1], @2[R1], 0
                ADD[CM] @3[R1], @3[R1], 0
                ADD[CM] @4[R1], @4[R1], 0
                ADD[CM] @5[R1], @5[R1], 0
                ADD[CM] @6[R1], @6[R1], 0
                ADD[CM] @7[R1], @7[R1], 0
                ADD[C]  R4, R0, 0
                SUB     R4, R0, R4
                AND     R4, R4, 38
                ADD     @R1, @R1, R4
                RET

; fe_sub: the 8 words at R1 = those at R2 less those at R3, mod p, any of
; them the same: a borrow is 38 taken off, and a borrow of that again,
; which cannot borrow a third time. Uses R1-R4.
fe_sub
                SUB[M]  @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB[CM] @R1++, @R2++, @R3++
                SUB     R1, R1, 8
                ADD[C]  R4, R0, 0
                SUB     R4, R0, R4
                AND     R4, R4, 38
                SUB[M]  @R1, @R1, R4
                SUB[CM] @1[R1], @1[R1], 0
                SUB[CM] @2[R1], @2[R1], 0
                SUB[CM] @3[R1], @3[R1], 0
                SUB[CM] @4[R1], @4[R1], 0
                SUB[CM] @5[R1], @5[R1], 0
                SUB[CM] @6[R1], @6[R1], 0
                SUB[CM] @7[R1], @7[R1], 0
                ADD[C]  R4, R0, 0
                SUB     R4, R0, R4
                AND     R4, R4, 38
                SUB     @R1, @R1, R4
                RET

; fe_freeze: the 8 words at R1, below 2^256, taken below p: twice, t = x
; + 19, which is x - p + 2^255, and x = t with its bit 255 flipped when t
; reaches 2^255 or carries, by a mask, with no jump. Uses R1-R5.
fe_freeze
                SUB     SP, SP, 8
                MOVE    R2, SP
                CALL    fe_frz1
                CALL    fe_frz1
                ADD     SP, SP, 8
                RET
fe_frz1
                ADD[M]  @0[R2], @0[R1], 19
                ADD[CM] @1[R2], @1[R1], 0
                ADD[CM] @2[R2], @2[R1], 0
                ADD[CM] @3[R2], @3[R1], 0
                ADD[CM] @4[R2], @4[R1], 0
                ADD[CM] @5[R2], @5[R1], 0
                ADD[CM] @6[R2], @6[R1], 0
                ADD[CM] @7[R2], @7[R1], 0
                ADD[C]  R3, R0, 0       ; the mask: the carry or bit 255
                SHR     R4, @7[R2], 31
                OR      R3, R3, R4
                SUB     R3, R0, R3
                XOR     @7[R2], @7[R2], 0x80000000
                MOVE    R4, 8
:
                XOR     R5, @R2++, @R1
                AND     R5, R5, R3
                XOR     @R1++, @R1, R5
                DEC[M]  R4, R4
        ?!Z     JMPR    :-
                SUB     R1, R1, 8
                SUB     R2, R2, 8
                RET

; fe_inv: the 8 words at R1 = 1 / those at R2, mod p, which may not be the
; same: R2 to the power p - 2, 2^255 - 21, whose bits are 1 but bits 2,
; 4, and 255, by squares and products. Uses R1-R6, and keeps R7-R12.
; fe_p58: likewise R2 to the power (p - 5) / 8, 2^252 - 3, whose bits are
; 1 up to bit 251 but bit 1, for the check of Ed25519.
fe_p58
                MOVE    R4, 251
                MOVE    R5, 0x02        ; the bits below 32 that are 0
                JMPR    :+
fe_inv
                MOVE    R4, 254
                MOVE    R5, 0x14
:
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R4
                MOVE    R10, R5
                MOVE    R8, R1
                MOVE    R9, R2
                CALL    fe_one
:
                MOVE    R1, R8
                MOVE    R2, R8
                MOVE    R3, R8
                CALL    fe_mul
                CMP     R7, 32
        ?!C     JMPR    :+
                SHR     R1, R10, R7
                AND[M]  R0, R1, 1
        ?!Z     JMPR    :++
:
                MOVE    R1, R8
                MOVE    R2, R8
                MOVE    R3, R9
                CALL    fe_mul
:
                SUB[M]  R7, R7, 1
        ?!N     JMPR    :---
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
