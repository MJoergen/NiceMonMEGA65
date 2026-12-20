; Ed25519's signature of RFC 8032 (doc/SSH.md, stage 1), the entry
; ed25519_sign, and its scalar product in slices, for the SSH server's
; steps. Its points are on the twisted Edwards curve -x^2 + y^2 = 1 +
; d x^2 y^2 over X25519's field, whose fe_ routines of tls_x25519.nasm it
; uses, in extended coordinates (X:Y:Z:T), x = X/Z, y = Y/Z, and T =
; XY/Z. Its formulas are those of ref10, through the completed
; coordinates, which need no negation: a doubling of 4 squares and 4
; products, and an addition of the base point B, in the form (y + x,
; y - x, 2dxy), of 7 products.
;
; r B is made by doubling and adding always, from the top bit of the
; scalar down: P = 2P, Q = P + B, and P = Q when the bit is 1, by a mask.
; No jump depends on a secret: not in the product, nor in ed_modl, which
; takes a number mod L, the group's order, one bit at a time. The hashes
; read the secret's bytes by their place alone, too.
;
; The frame of a scalar product, at R12, has EF_WORDS words: P and Q, 4
; numbers each, 8 temporaries, B's three numbers, the scalar, and the bits
; that are left, and that of a signature has ES_WORDS, with the secret
; scalar, the encoded R, and the message, the public key, and the
; signature that ed25519_sign's block gives. Between the scalar
; products, Q and the temporaries hold a context of SHA-512, a hash, and
; a product of numbers. The frame is plain memory, as the hashes read its
; words, and not its bytes through the byte window.

EF_PX           .EQU    0               ; P,
EF_PY           .EQU    8
EF_PZ           .EQU    16
EF_PT           .EQU    24
EF_QX           .EQU    32              ; Q = P + B,
EF_QY           .EQU    40
EF_QZ           .EQU    48
EF_QT           .EQU    56
EF_S0           .EQU    64              ; the temporaries,
EF_S1           .EQU    72
EF_S2           .EQU    80
EF_S3           .EQU    88
EF_S4           .EQU    96
EF_S5           .EQU    104
EF_S6           .EQU    112
EF_S7           .EQU    120
EF_YP           .EQU    128             ; B's y + x,
EF_YM           .EQU    136             ; y - x,
EF_T2D          .EQU    144             ; and 2dxy,
EF_K            .EQU    152             ; the scalar, below 2^253,
EF_BITS         .EQU    160             ; and the bits of it left
EF_WORDS        .EQU    161
ES_A            .EQU    161             ; the secret scalar a,
ES_R            .EQU    169             ; R encoded,
ES_MSG          .EQU    177             ; the message's byte address,
ES_LEN          .EQU    178             ; its bytes,
ES_PUB          .EQU    179             ; the public key's plain address,
ES_SIG          .EQU    180             ; and the signature's
ES_WORDS        .EQU    181
ES_CTX          .EQU    32              ; between the products: SHA-512,
ES_H            .EQU    82              ; its hash, 16 words,
ES_P            .EQU    98              ; a product, 16 words,
ES_KH           .EQU    114             ; and the hash's scalar k

; t_ed25519: entry 72. R1 the word address of a block, plain or in the
; word window: +0 the word address of the seed, the private key's 32
; bytes, +1 that of the public key, 32 bytes, +2 the byte address of the
; message, +3 its bytes, and +4 the word address of 16 words, where the
; signature's 64 bytes go, R and S. The keys and the signature have 4
; bytes a word, as the byte window reads them, and the message is as
; sha512_add takes it. The public key is the seed's, which the signature
; takes as it is. The frame is on the stack, and cleared at the end.
; R1 = 0.
t_ed25519
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    t_waddr
                MOVE    R7, R1          ; the block
                SUB     SP, SP, ES_WORDS
                MOVE    R12, SP
                MOVE    R1, @R7         ; the seed
                CALL    t_waddr
                MOVE    R2, R1
                MOVE    R1, @1[R7]      ; the public key
                CALL    t_waddr
                MOVE    @ES_PUB[R12], R1
                MOVE    @ES_MSG[R12], @2[R7]
                MOVE    @ES_LEN[R12], @3[R7]
                MOVE    R1, @4[R7]      ; the signature
                CALL    t_waddr
                MOVE    @ES_SIG[R12], R1
                CALL    ed_sign_start
                MOVE    R1, 253
                CALL    ed_smul_slice
                CALL    ed_sign_end
                MOVE    R1, R12         ; the frame cleared
                MOVE    R2, ES_WORDS
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                ADD     SP, SP, ES_WORDS
                CLR     R1
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ed_sign_start: a signature's start in the frame at R12, whose message,
; public key, and signature are set, with the seed at the plain address
; R2: h = SHA-512 of the seed, a its first half clamped, r = SHA-512 of
; its second half and the message, mod L, and the scalar product r B
; started. Uses R1-R6, and keeps R7-R12.
ed_sign_start
                ADD     R1, R12, ES_CTX
                CALL    sha5_init512
                MOVE    R3, 8
                CALL    ed_addw
                ADD     R1, R12, ES_CTX
                ADD     R2, R12, ES_H
                CALL    sha5_end512
                ADD     R1, R12, ES_A   ; a: bits 0 to 2 and 255 cleared,
                ADD     R2, R12, ES_H   ; and bit 254 set
                MOVE    R3, 8
                CALL    ed_copy
                AND     @ES_A[R12], @ES_A[R12], -8
                AND     @ES_A+7[R12], @ES_A+7[R12], 0x7FFFFFFF
                OR      @ES_A+7[R12], @ES_A+7[R12], 0x40000000
                ADD     R1, R12, ES_CTX  ; r
                CALL    sha5_init512
                ADD     R2, R12, ES_H+8
                MOVE    R3, 8
                CALL    ed_addw
                CALL    ed_addmsg
                ADD     R1, R12, ES_CTX
                ADD     R2, R12, ES_H
                CALL    sha5_end512
                ADD     R1, R12, EF_K
                ADD     R2, R12, ES_H
                CALL    ed_modl
; ed_smul_start: the scalar product of the scalar EF_K of the frame at
; R12 and B started: P the neutral point (0:1:1:0), B's numbers, and 253
; bits to go. Uses R1-R3, and keeps R4-R12.
ed_smul_start
                ADD     R1, R12, EF_PX
                CALL    fe_zero
                ADD     R1, R12, EF_PY
                CALL    fe_one
                ADD     R1, R12, EF_PZ
                CALL    fe_one
                ADD     R1, R12, EF_PT
                CALL    fe_zero
                ADD     R1, R12, EF_YP
                MOVE    R2, ed_b
                MOVE    R3, 24
                CALL    ed_copy
                MOVE    @EF_BITS[R12], 253
                RET

; ed_smul_slice: up to R1 bits of the scalar product of the frame at R12,
; from the top bit of those left: R1 = the bits still left, 0 when P is
; the product. Uses R1-R6, and keeps R7-R12.
ed_smul_slice
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                MOVE    R9, R1
ed_smul_bit
                MOVE    R7, @EF_BITS[R12]
                TST     R7
        ?Z      JMP     ed_smul_end
                TST     R9
        ?Z      JMP     ed_smul_end
                MOVE    R10, ed_dbl     ; P = 2P
                MOVE    R11, ed_dbl_end
                CALL    ed_run
                MOVE    R10, ed_add     ; Q = P + B
                MOVE    R11, ed_add_end
                CALL    ed_run
                SUB     R7, R7, 1       ; the bit, as a mask
                MOVE    @EF_BITS[R12], R7
                SHR     R1, R7, 5
                ADD     R1, R1, R12
                MOVE    R1, @EF_K[R1]
                AND     R2, R7, 31
                SHR     R1, R1, R2
                AND     R1, R1, 1
                SUB     R2, R0, R1
                MOVE    R1, R12         ; P = Q when it is 1
                MOVE    R3, 32
:
                XOR     R4, @R1, @EF_QX[R1]
                AND     R4, R4, R2
                XOR     @R1, @R1, R4
                ADD     R1, R1, 1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                SUB     R9, R9, 1
                JMP     ed_smul_bit
ed_smul_end
                MOVE    R1, R7
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ed_run: the operations of the table from R10 to R11 on the numbers of
; the frame at R12, as x_op runs those of X25519's ladder: each the
; routine, the result, and the two operands, as offsets in the frame.
; Uses R1-R6 and R10, and keeps R7-R9, R11, and R12.
ed_run
                ADD     R1, R12, @1[R10]
                ADD     R2, R12, @2[R10]
                ADD     R3, R12, @3[R10]
                CALL    @R10
                ADD     R10, R10, 4
                CMP     R10, R11
        ?!Z     JMPR    ed_run
                RET

; The doubling of P, ref10's ge_p2_dbl and ge_p1p1_to_p3: the completed
; point (X3:Y3:Z3:T3) in S4 to S7, then P from it.
ed_dbl
                .DAT    fe_mul, EF_S0, EF_PX, EF_PX  ; X^2
                .DAT    fe_mul, EF_S1, EF_PY, EF_PY  ; Y^2
                .DAT    fe_mul, EF_S2, EF_PZ, EF_PZ
                .DAT    fe_add, EF_S2, EF_S2, EF_S2  ; 2 Z^2
                .DAT    fe_add, EF_S3, EF_PX, EF_PY
                .DAT    fe_mul, EF_S3, EF_S3, EF_S3  ; (X + Y)^2
                .DAT    fe_add, EF_S5, EF_S1, EF_S0  ; Y3 = Y^2 + X^2
                .DAT    fe_sub, EF_S6, EF_S1, EF_S0  ; Z3 = Y^2 - X^2
                .DAT    fe_sub, EF_S4, EF_S3, EF_S5  ; X3 = (X + Y)^2 - Y3
                .DAT    fe_sub, EF_S7, EF_S2, EF_S6  ; T3 = 2 Z^2 - Z3
                .DAT    fe_mul, EF_PX, EF_S4, EF_S7
                .DAT    fe_mul, EF_PY, EF_S5, EF_S6
                .DAT    fe_mul, EF_PZ, EF_S6, EF_S7
                .DAT    fe_mul, EF_PT, EF_S4, EF_S5
ed_dbl_end

; The addition Q = P + B, ref10's ge_madd and ge_p1p1_to_p3
ed_add
                .DAT    fe_add, EF_S0, EF_PY, EF_PX
                .DAT    fe_sub, EF_S1, EF_PY, EF_PX
                .DAT    fe_mul, EF_S2, EF_S0, EF_YP  ; (Y + X)(y + x)
                .DAT    fe_mul, EF_S1, EF_S1, EF_YM  ; (Y - X)(y - x)
                .DAT    fe_mul, EF_S3, EF_T2D, EF_PT  ; 2dxy T
                .DAT    fe_add, EF_S0, EF_PZ, EF_PZ  ; 2 Z
                .DAT    fe_sub, EF_S4, EF_S2, EF_S1  ; X3
                .DAT    fe_add, EF_S5, EF_S2, EF_S1  ; Y3
                .DAT    fe_add, EF_S6, EF_S0, EF_S3  ; Z3
                .DAT    fe_sub, EF_S7, EF_S0, EF_S3  ; T3
                .DAT    fe_mul, EF_QX, EF_S4, EF_S7
                .DAT    fe_mul, EF_QY, EF_S5, EF_S6
                .DAT    fe_mul, EF_QZ, EF_S6, EF_S7
                .DAT    fe_mul, EF_QT, EF_S4, EF_S5
ed_add_end

; ed_sign_end: the signature's end in the frame at R12, once P is r B: R
; = P encoded, y with x's low bit at bit 255, k = SHA-512 of R, the
; public key, and the message, mod L, and S = r + k a mod L, written to
; the signature, after R. Uses R1-R6, and keeps R7-R12.
ed_sign_end
                ADD     R1, R12, EF_S0  ; 1 / Z
                ADD     R2, R12, EF_PZ
                CALL    fe_inv
                ADD     R1, R12, EF_S1  ; x and y
                ADD     R2, R12, EF_PX
                ADD     R3, R12, EF_S0
                CALL    fe_mul
                ADD     R1, R12, EF_S1
                CALL    fe_freeze
                ADD     R1, R12, EF_S2
                ADD     R2, R12, EF_PY
                ADD     R3, R12, EF_S0
                CALL    fe_mul
                ADD     R1, R12, EF_S2
                CALL    fe_freeze
                AND     R1, @EF_S1[R12], 1
                SHL     R1, R1, 31
                OR      @EF_S2+7[R12], @EF_S2+7[R12], R1
                ADD     R1, R12, ES_R
                ADD     R2, R12, EF_S2
                MOVE    R3, 8
                CALL    ed_copy
                MOVE    R1, @ES_SIG[R12]
                ADD     R2, R12, ES_R
                MOVE    R3, 8
                CALL    ed_copy
                ADD     R1, R12, ES_CTX  ; k
                CALL    sha5_init512
                ADD     R2, R12, ES_R
                MOVE    R3, 8
                CALL    ed_addw
                ADD     R1, R12, ES_CTX
                MOVE    R2, @ES_PUB[R12]
                MOVE    R3, 8
                CALL    ed_addw
                CALL    ed_addmsg
                ADD     R1, R12, ES_CTX
                ADD     R2, R12, ES_H
                CALL    sha5_end512
                ADD     R1, R12, ES_KH
                ADD     R2, R12, ES_H
                CALL    ed_modl
                ADD     R1, R12, ES_P   ; k a + r, below 2^512
                ADD     R2, R12, ES_KH
                ADD     R3, R12, ES_A
                MOVE    R4, 8
                CALL    bn_mul
                ADD     R1, R12, ES_P
                ADD     R2, R12, EF_K
                ADD[M]  @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, @R2++
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                ADD[CM] @R1++, @R1, 0
                MOVE    R1, @ES_SIG[R12]  ; S
                ADD     R1, R1, 8
                ADD     R2, R12, ES_P
; ed_modl: the 8 words at the plain address R1 = the 16 at R2 mod L, a
; bit at a time from the top: t = 2t + the bit, and t - L in place of t
; when that does not borrow, by a mask, with no jump. t stays below L,
; and 2t + 1 below 2^254. Uses R1-R6, and keeps R7-R12.
ed_modl
                PUSH    R7
                PUSH    R8
                PUSH    R9
                MOVE    R7, R1          ; t
                MOVE    R8, R2
                CALL    fe_zero
                SUB     SP, SP, 8
                MOVE    R9, 511
ed_modl_bit
                ADD[M]  @0[R7], @0[R7], @0[R7]  ; 2t + the bit
                ADD[CM] @1[R7], @1[R7], @1[R7]
                ADD[CM] @2[R7], @2[R7], @2[R7]
                ADD[CM] @3[R7], @3[R7], @3[R7]
                ADD[CM] @4[R7], @4[R7], @4[R7]
                ADD[CM] @5[R7], @5[R7], @5[R7]
                ADD[CM] @6[R7], @6[R7], @6[R7]
                ADD[CM] @7[R7], @7[R7], @7[R7]
                SHR     R1, R9, 5
                ADD     R1, R1, R8
                MOVE    R1, @R1
                AND     R2, R9, 31
                SHR     R1, R1, R2
                AND     R1, R1, 1
                OR      @R7, @R7, R1
                MOVE    R1, R7          ; t - L on the stack
                MOVE    R2, SP
                MOVE    R3, ed_l
                SUB[M]  @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                SUB[CM] @R2++, @R1++, @R3++
                ADD[C]  R4, R0, 0       ; the borrow, and the mask of none
                SUB     R4, R4, 1
                MOVE    R1, R7
                MOVE    R2, SP
                MOVE    R3, 8
:
                XOR     R5, @R2++, @R1
                AND     R5, R5, R4
                XOR     @R1++, @R1, R5
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                SUB[M]  R9, R9, 1
        ?!N     JMP     ed_modl_bit
                ADD     SP, SP, 8
                POP     R9
                POP     R8
                POP     R7
                RET

; ed_addmsg: the message of the frame at R12 added to its SHA-512. Uses
; R1-R6.
ed_addmsg
                ADD     R1, R12, ES_CTX
                MOVE    R2, @ES_MSG[R12]
                MOVE    R3, @ES_LEN[R12]
                JMP     sha5_add

; ed_addw: the R3 words at the plain address R2, 4 bytes a word, the low
; byte first, added to the SHA-512 context at the plain address R1. Uses
; R1-R6, and keeps R7-R12.
ed_addw
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                MOVE    R8, @SHA5_COUNT[R7]
                SHL     R3, R3, 2       ; the bytes
                CLR     R9
:
                SHR     R10, R9, 2
                ADD     R10, R10, R2
                MOVE    R4, @R10
                AND     R10, R9, 3
                SHL     R10, R10, 3
                SHR     R4, R4, R10
                CALL    sha5_put
                ADD     R9, R9, 1
                CMP     R9, R3
        ?!Z     JMPR    :-
                MOVE    @SHA5_COUNT[R7], R8
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ed_copy: the R3 words at the plain address R2 copied to R1, 1 or more.
; Uses R1-R3.
ed_copy
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    ed_copy
                RET

; B, the base point, as y + x, y - x, and 2dxy, mod p, and L, the order
; of its group, 2^252 + 27742317777372353535851937790883648493, each 8
; words, the lowest first
ed_b
                .DAT    0xF58C3B85, 0x2FBC93C6, 0xFB8C0E19, 0xCF932DC6
                .DAT    0x643D42C2, 0x270B4898, 0x33D4BA65, 0x07CF9D3A
                .DAT    0xD740913E, 0x9D103905, 0xD140BEB3, 0xFD399F05
                .DAT    0x688F8A09, 0xA5C18434, 0x98F81267, 0x44FD2F92
                .DAT    0x877AAA68, 0xABC91205, 0xCCAAC49E, 0x26D9E823
                .DAT    0xDD43598C, 0x5A1B7DCB, 0x9F0C65A8, 0x6F117B68
ed_l
                .DAT    0x5CF5D3ED, 0x5812631A, 0xA2F79CD6, 0x14DEF9DE
                .DAT    0x00000000, 0x00000000, 0x00000000, 0x10000000
