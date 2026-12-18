; ECDSA's check of a signature (doc/TLS.md, "ECDSA and SHA-384"), the
; entry ecdsa_verify, of FIPS 186-5 and SEC 1, on the curves P-256 and
; P-384, as the certificates of TLS and its CertificateVerify sign.
;
; The numbers are those of tls_rsa.nasm, k words, the lowest first, mod
; its workspace's modulus n at RW_N: k is 8 or 12, for both a curve's p
; and the order of its group, and the products are Montgomery's, of
; rsa_mont, so a number in R's form is x R mod n, R = 2^(32 k). First the
; numbers mod the order: s's inverse, a power by n - 2, and u1 = e / s
; and u2 = r / s. Then those mod p: the points in Jacobian coordinates,
; X / Z^2 and Y / Z^3, in R's form, and the sum u1 G + u2 Q by Shamir's
; trick, with T = G + Q made first, and x of the sum against r, as r Z^2
; = X, or (r + n) Z^2 when that is below p. No secret is in it, so its
; jumps may depend on the numbers.
;
; The routines of the points are programs of the operations of the field,
; run by ec_run: each a word, the operation, and three slots, of the
; numbers of the workspace that ec_slot lists, one a byte, the result,
; then a and b. A at S_AX, S_AY, and S_AZ is the sum, P at S_PX to S_PZ
; the point added, Z = 0 the point at infinity.
;
; The control block of ecdsa_verify has EV_WORDS words: the curve, 256
; or 384, the key, 0x04 and its x and y, big-endian bytes, at a byte
; address, and their number, the signature, an ECDSA-Sig-Value of DER, a
; SEQUENCE of r and s, at a byte address, and its bytes, the hash,
; packed, at a word address, and its bytes, and the word address of a
; workspace of RW_WORDS words, below 0x04000000, where the byte window
; reaches. e is the hash's first 4 k bytes, or all of a shorter one.

EV_CURVE        .EQU    0               ; the control block
EV_KEY          .EQU    1
EV_KEYLEN       .EQU    2
EV_SIG          .EQU    3
EV_SIGLEN       .EQU    4
EV_HASH         .EQU    5
EV_HLEN         .EQU    6
EV_WORK         .EQU    7
EV_WORDS        .EQU    8
EW_SP           .EQU    3               ; the workspace: the stack pointer of ec_der

EO_MUL          .EQU    0x00000000      ; the operations of a program: a b / R,
EO_ADD          .EQU    0x01000000      ; a + b,
EO_SUB          .EQU    0x02000000      ; a - b,
EO_COPY         .EQU    0x03000000      ; a,
EO_END          .EQU    0xFF000000      ; and the end

S_RR            .EQU    0               ; the slots: R^2 mod n, at RW_RR,
S_ONE           .EQU    1               ; R mod n, 1 in R's form,
S_B             .EQU    2               ; the curve's b,
S_R             .EQU    3               ; r and s,
S_S             .EQU    4
S_E             .EQU    5               ; e,
S_W             .EQU    6               ; 1 / s,
S_U1            .EQU    7               ; u1 and u2,
S_U2            .EQU    8
S_GX            .EQU    9               ; the points G, Q, T, A, and P,
S_GY            .EQU    10
S_GZ            .EQU    11
S_QX            .EQU    12
S_QY            .EQU    13
S_QZ            .EQU    14
S_TX            .EQU    15
S_TY            .EQU    16
S_TZ            .EQU    17
S_AX            .EQU    18
S_AY            .EQU    19
S_AZ            .EQU    20
S_PX            .EQU    21
S_PY            .EQU    22
S_PZ            .EQU    23
S_Z1            .EQU    24              ; and the sum's Z1^2, Z2^2, U1, U2, S1,
S_Z2            .EQU    25              ; S2, H, r, H^2, and H^3, and 4 more
S_V1            .EQU    26
S_V2            .EQU    27
S_S1            .EQU    28
S_S2            .EQU    29
S_H             .EQU    30
S_M             .EQU    31
S_H2            .EQU    32
S_H3            .EQU    33
S_T1            .EQU    34
S_T2            .EQU    35
S_T3            .EQU    36
S_T4            .EQU    37
W_ONE           .EQU    20              ; the words of the slots in the workspace,
W_B             .EQU    32              ; 12 each, from 20 to RW_RR and from
W_R             .EQU    44              ; RW_RR + 12 to RW_T
W_S             .EQU    56
W_E             .EQU    68
W_W             .EQU    80
W_U1            .EQU    92
W_U2            .EQU    104
W_GX            .EQU    116
W_GY            .EQU    128
W_GZ            .EQU    140
W_QX            .EQU    152
W_QY            .EQU    164
W_QZ            .EQU    176
W_TX            .EQU    188
W_TY            .EQU    200
W_TZ            .EQU    212
W_AX            .EQU    224
W_AY            .EQU    236
W_AZ            .EQU    248
W_PX            .EQU    276
W_PY            .EQU    288
W_PZ            .EQU    300
W_Z1            .EQU    312
W_Z2            .EQU    324
W_V1            .EQU    336
W_V2            .EQU    348
W_S1            .EQU    360
W_S2            .EQU    372
W_H             .EQU    384
W_M             .EQU    396
W_H2            .EQU    408
W_H3            .EQU    420
W_T1            .EQU    432
W_T2            .EQU    444
W_T3            .EQU    456
W_T4            .EQU    468

; t_ec: entry 62. R1 the address of a control block. R1 = 0 when the
; signature fits, MON_E_TLSSIG when it does not or cannot be read, and
; MON_E_TLSCERT for a curve that is not known, or a key that cannot be
; used: not 0x04 and the 8 k bytes of x and y, or a point not on the
; curve.
t_ec
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    t_waddr
                MOVE    R7, R1          ; the control block
                MOVE    R1, @EV_WORK[R7]
                CALL    t_waddr
                MOVE    R12, R1         ; the workspace
                MOVE    R8, ec_p256     ; the curve, R8 its p, R9 its k
                CMP     @EV_CURVE[R7], 256
        ?Z      JMPR    :+
                MOVE    R8, ec_p384
                CMP     @EV_CURVE[R7], 384
        ?!Z     JMP     ec_badkey
:
                MOVE    R9, @R8++
                MOVE    @RW_K[R12], R9
                SHL     R2, R9, 3       ; the key: 0x04, x, and y
                ADD     R2, R2, 1
                CMP     @EV_KEYLEN[R7], R2
        ?!Z     JMP     ec_badkey
                MOVE    R1, @EV_KEY[R7]
                CMP     @R1++, 4
        ?!Z     JMP     ec_badkey
                SHL     R2, R9, 2
                ADD     R3, R12, W_QX
                CALL    ec_load
                MOVE    R1, @EV_KEY[R7]
                SHL     R2, R9, 2
                ADD     R1, R1, R2
                ADD     R1, R1, 1
                ADD     R3, R12, W_QY
                CALL    ec_load
                ADD     R1, R8, R9      ; mod the order n:
                CALL    ec_setmod
                MOVE    R1, @EV_SIG[R7]  ; r and s, from 1 to n - 1,
                MOVE    R2, @EV_SIGLEN[R7]
                CALL    ec_der
                TST     R1
        ?!Z     JMP     ec_badsig
                ADD     R1, R12, W_R
                CALL    ec_range
                TST     R1
        ?!Z     JMP     ec_badsig
                ADD     R1, R12, W_S
                CALL    ec_range
                TST     R1
        ?!Z     JMP     ec_badsig
                MOVE    R1, @EV_HASH[R7]  ; e, the hash's first 4 k bytes,
                CALL    t_waddr         ; mod n
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R2, @EV_HLEN[R7]
                SHL     R3, R9, 2
                CMP     R3, R2
        ?C      MOVE    R2, R3
                ADD     R3, R12, W_E
                CALL    ec_load
                ADD     R1, R12, W_E
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
                ADD     R1, R12, W_E
        ?!C     CALL    rsa_subn
                ADD     R1, R12, W_U2   ; 1 / s = s^(n - 2), from the top bit
                ADD     R2, R12, RW_N   ; of n - 2, set, down, with s R at
                CALL    rsa_copy        ; U1 and the power at W
                SUB     @W_U2[R12], @W_U2[R12], 2
                MOVE    R1, ec_inv
                CALL    ec_run
                SHL     R10, R9, 5
                SUB     R10, R10, 1
:
                SUB[M]  R10, R10, 1
        ?N      JMPR    :+
                ADD     R1, R12, W_W
                MOVE    R2, R1
                MOVE    R3, R1
                CALL    rsa_mont
                ADD     R1, R12, W_U2
                MOVE    R2, R10
                CALL    ec_bit
                TST     R1
        ?Z      JMPR    :-
                ADD     R1, R12, W_W
                MOVE    R2, R1
                ADD     R3, R12, W_U1
                CALL    rsa_mont
                JMPR    :-
:
                MOVE    R1, ec_u        ; u1 = e / s and u2 = r / s
                CALL    ec_run
                MOVE    R1, R8          ; mod p: x and y of Q below p,
                CALL    ec_setmod
                ADD     R1, R12, W_QX
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
        ?!C     JMP     ec_badkey
                ADD     R1, R12, W_QY
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
        ?!C     JMP     ec_badkey
                ADD     R1, R12, W_B    ; b and G from the table,
                SHL     R2, R9, 1
                ADD     R2, R2, R8
                CALL    rsa_copy
                ADD     R1, R12, W_GX
                SHL     R2, R9, 1
                ADD     R2, R2, R9
                ADD     R2, R2, R8
                CALL    rsa_copy
                ADD     R1, R12, W_GY
                SHL     R2, R9, 2
                ADD     R2, R2, R8
                CALL    rsa_copy
                MOVE    R1, ec_init     ; all in R's form, and Q on the curve
                CALL    ec_run
                ADD     R1, R12, W_T1
                ADD     R2, R12, W_T2
                CALL    ec_same
        ?!Z     JMP     ec_badkey
                MOVE    R1, ec_mkt      ; T = G + Q
                CALL    ec_run
                CALL    ec_padd
                MOVE    R1, ec_savet
                CALL    ec_run
                SHL     R10, R9, 5      ; u1 G + u2 Q, from the top bit down
ec_loop
                SUB[M]  R10, R10, 1
        ?N      JMP     ec_last
                ADD     R1, R12, W_AZ
                CALL    ec_iszero
        ?!Z     CALL    ec_pdbl
                ADD     R1, R12, W_U1
                MOVE    R2, R10
                CALL    ec_bit
                MOVE    R11, R1
                ADD     R1, R12, W_U2
                MOVE    R2, R10
                CALL    ec_bit
                SHL     R1, R1, 1
                OR[M]   R11, R11, R1
        ?Z      JMP     ec_loop
                MOVE    R1, ec_pg       ; G, Q, or T as P
                CMP     R11, 1
        ?Z      JMPR    :+
                MOVE    R1, ec_pq
                CMP     R11, 2
        ?Z      JMPR    :+
                MOVE    R1, ec_pt
:
                CALL    ec_run
                CALL    ec_padd
                JMP     ec_loop
ec_last
                ADD     R1, R12, W_AZ   ; the sum not at infinity, and its x
                CALL    ec_iszero       ; r or r + n
        ?Z      JMP     ec_badsig
                MOVE    R1, ec_fin
                CALL    ec_run
                ADD     R1, R12, W_H2
                ADD     R2, R12, W_AX
                CALL    ec_same
        ?Z      JMP     ec_good
                ADD     R1, R12, W_H    ; r + n, when it is below p
                ADD     R2, R12, W_R
                ADD     R3, R8, R9
                MOVE    R4, R9
                CLR     R5
:
                ADD[M]  R6, @R2++, R5
                ADD[C]  R5, R0, 0
                ADD[M]  R6, R6, @R3++
                ADD[C]  R5, R5, 0
                MOVE    @R1++, R6
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                TST     R5
        ?!Z     JMP     ec_badsig
                ADD     R1, R12, W_H
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
        ?!C     JMP     ec_badsig
                MOVE    R1, ec_fin2
                CALL    ec_run
                ADD     R1, R12, W_H2
                ADD     R2, R12, W_AX
                CALL    ec_same
        ?!Z     JMP     ec_badsig
ec_good
                CLR     R1
                JMPR    ec_end
ec_badsig
                MOVE    R1, MON_E_TLSSIG
                JMPR    ec_end
ec_badkey
                MOVE    R1, MON_E_TLSCERT
ec_end
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ec_setmod: the modulus of the workspace at R12 set to the k words at
; R1, with its n0, R mod n at S_ONE, and R^2 mod n at S_RR. Uses R1-R6.
ec_setmod
                PUSH    R10
                PUSH    R11
                MOVE    R2, R1
                ADD     R1, R12, RW_N
                CALL    rsa_copy
                CALL    rsa_n0
                CALL    rsa_rmod
                ADD     R1, R12, W_ONE
                ADD     R2, R12, RW_RR
                CALL    rsa_copy
                CALL    rsa_rr
                POP     R11
                POP     R10
                RET

; ec_run: the program at R1, its operations on the slots of the
; workspace at R12, up to EO_END. Uses R1-R6, and keeps R7-R12.
ec_run
                PUSH    R9
                PUSH    R10
                MOVE    R9, R1
ec_run_next
                MOVE    R10, @R9++
                CMP     R10, EO_END
        ?Z      JMP     ec_run_end
                SHR     R1, R10, 16     ; the result,
                AND     R1, R1, 0xFF
                ADD     R1, R12, @ec_slot[R1]
                SHR     R2, R10, 8      ; a,
                AND     R2, R2, 0xFF
                ADD     R2, R12, @ec_slot[R2]
                AND     R3, R10, 0xFF   ; and b
                ADD     R3, R12, @ec_slot[R3]
                SHR     R4, R10, 24
                CMP     R4, 1
        ?C      JMP     ec_run_mul
        ?Z      JMP     ec_run_add
                CMP     R4, 2
        ?Z      JMP     ec_run_sub
                CALL    rsa_copy
                JMP     ec_run_next
ec_run_mul
                CALL    rsa_mont
                JMP     ec_run_next
ec_run_add
                CALL    ec_add
                JMP     ec_run_next
ec_run_sub
                CALL    ec_sub
                JMP     ec_run_next
ec_run_end
                POP     R10
                POP     R9
                RET

; ec_padd: A = A + P. P at infinity leaves A, and A at infinity becomes
; P. When their x are the same, A is doubled if their y are too, and
; else becomes the point at infinity. Uses R1-R6.
ec_padd
                ADD     R1, R12, W_PZ
                CALL    ec_iszero
        ?Z      RET
                ADD     R1, R12, W_AZ
                CALL    ec_iszero
        ?!Z     JMPR    :+
                MOVE    R1, ec_pcopy
                JMP     ec_run
:
                MOVE    R1, ec_add1
                CALL    ec_run
                ADD     R1, R12, W_H
                CALL    ec_iszero
        ?!Z     JMPR    :+
                ADD     R1, R12, W_M
                CALL    ec_iszero
        ?Z      JMP     ec_pdbl
                MOVE    R1, ec_inf
                JMP     ec_run
:
                MOVE    R1, ec_add2
                JMP     ec_run

; ec_pdbl: A = 2 A. Uses R1-R6.
ec_pdbl
                MOVE    R1, ec_dbl
                JMP     ec_run

; ec_add: R1 = R2 + R3 mod n, of the numbers below n at those addresses,
; less n when the sum carries out or is no less than n. R1 may be R2 or
; R3. Uses R1-R6.
ec_add
                PUSH    R1
                MOVE    R4, @RW_K[R12]
                CLR     R5              ; the carry
:
                ADD[M]  R6, @R2++, R5
                ADD[C]  R5, R0, 0
                ADD[M]  R6, R6, @R3++
                ADD[C]  R5, R5, 0
                MOVE    @R1++, R6
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                POP     R1
                TST     R5
        ?!Z     JMP     rsa_subn
                PUSH    R1
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
                POP     R1
        ?C      RET
                JMP     rsa_subn

; ec_sub: R1 = R2 - R3 mod n, plus n when the difference borrows. R1 may
; be R2 or R3. Uses R1-R6.
ec_sub
                PUSH    R7
                PUSH    R1
                MOVE    R7, @RW_K[R12]
                CLR     R4              ; the borrow
:
                SUB[M]  R5, @R2++, @R3++
                ADD[C]  R6, R0, 0
                SUB[M]  R5, R5, R4
                ADD[C]  R4, R6, 0
                MOVE    @R1++, R5
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :-
                POP     R1
                POP     R7
                TST     R4
        ?Z      RET
                ADD     R2, R12, RW_N   ; + n, and its carry out dropped
                MOVE    R3, @RW_K[R12]
                CLR     R4
:
                ADD[M]  R5, @R1, R4
                ADD[C]  R4, R0, 0
                ADD[M]  R5, R5, @R2++
                ADD[C]  R4, R4, 0
                MOVE    @R1++, R5
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; ec_load: the R2 big-endian bytes at the byte address R1 as a number of
; k words at the plain address R3, but its leading 0 bytes. R1 = 0, or 1
; when it has more than 4 k bytes. Uses R1-R6.
ec_load
                MOVE    R4, @RW_K[R12]
                MOVE    R5, R3
:
                CLR     @R5++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
:
                TST     R2              ; the leading 0 bytes
        ?Z      JMPR    :+
                CMP     @R1, 0
        ?!Z     JMPR    :+
                ADD     R1, R1, 1
                SUB     R2, R2, 1
                JMPR    :-
:
                MOVE    R4, @RW_K[R12]
                SHL     R4, R4, 2
                CMP     R4, R2
        ?C      JMPR    :++
                ADD     R1, R1, R2      ; from the last byte up, R4 its shift
                CLR     R4
                MOVE    R6, R3
:
                SUB[M]  R2, R2, 1
        ?N      JMPR    :++
                MOVE    R5, @--R1
                SHL     R5, R5, R4
                OR      @R6, @R6, R5
                ADD     R4, R4, 8
                CMP     R4, 32
        ?Z      CLR     R4
        ?Z      ADD     R6, R6, 1
                JMPR    :-
:
                MOVE    R1, 1
                RET
:
                CLR     R1
                RET

; ec_der: r and s of the ECDSA-Sig-Value of DER, the R2 bytes at the byte
; address R1, a SEQUENCE of two INTEGERs and no more, to S_R and S_S.
; Each length is of the short form, as a signature of P-384 has fewer than
; 128 bytes, and each INTEGER is positive and has no leading 0 byte that
; is not needed. R1 = 0, or 1 for a signature that does not fit that.
; A failure unwinds to the stack pointer of EW_SP. Uses R1-R6.
ec_der
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1          ; R7 the next byte, R8 the end
                ADD     R8, R1, R2
                MOVE    @EW_SP[R12], SP
                CALL    ec_dbyte
                CMP     R1, 0x30
        ?!Z     JMP     ec_dfail
                CALL    ec_dbyte
                CMP     R1, 0x80
        ?!C     JMP     ec_dfail
                ADD     R1, R1, R7
                CMP     R1, R8
        ?!Z     JMP     ec_dfail
                ADD     R3, R12, W_R
                CALL    ec_dint
                ADD     R3, R12, W_S
                CALL    ec_dint
                CMP     R7, R8
        ?!Z     JMP     ec_dfail
                CLR     R1
ec_dend
                POP     R8
                POP     R7
                RET
ec_dfail
                MOVE    SP, @EW_SP[R12]
                MOVE    R1, 1
                JMPR    ec_dend

; ec_dbyte: R1 = the byte at R7, which moves on, before the end R8.
; Uses R1.
ec_dbyte
                CMP     R7, R8
        ?Z      JMP     ec_dfail
                MOVE    R1, @R7++
                RET

; ec_dint: the INTEGER at R7 to the plain address R3, of k words. Uses
; R1-R6.
ec_dint
                PUSH    R3
                CALL    ec_dbyte
                CMP     R1, 0x02
        ?!Z     JMP     ec_dfail
                CALL    ec_dbyte
                CMP     R1, 0x80
        ?!C     JMP     ec_dfail
                MOVE[M] R2, R1          ; 1 to 127 bytes, before the end
        ?Z      JMP     ec_dfail
                ADD     R1, R7, R2
                CMP     R8, R1
        ?C      JMP     ec_dfail
                CMP     @R7, 0x80       ; positive,
        ?!C     JMP     ec_dfail
                TST     @R7             ; and a 0 byte only before one of
        ?!Z     JMPR    :+              ; 0x80 or more
                CMP     R2, 1
        ?Z      JMPR    :+
                CMP     @1[R7], 0x80
        ?C      JMP     ec_dfail
:
                MOVE    R1, R7
                ADD     R7, R7, R2
                POP     R3
                CALL    ec_load
                TST     R1
        ?!Z     JMP     ec_dfail
                RET

; ec_range: R1 = 0 when the number at R1 is from 1 to n - 1, else 1. Uses
; R1-R4.
ec_range
                PUSH    R1
                CALL    ec_iszero
                POP     R1
        ?Z      JMPR    :+
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
        ?!C     JMPR    :+
                CLR     R1
                RET
:
                MOVE    R1, 1
                RET

; ec_iszero: Z = 1 when the number at R1 is 0. Uses R1-R3.
ec_iszero
                MOVE    R2, @RW_K[R12]
                CLR     R3
:
                OR      R3, R3, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                TST     R3
                RET

; ec_same: Z = 1 when the numbers at R1 and R2 are the same. Uses R1-R3.
ec_same
                MOVE    R3, @RW_K[R12]
:
                CMP     @R1++, @R2++
        ?!Z     RET
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; ec_bit: R1 = bit R2 of the number at R1. Uses R1-R3.
ec_bit
                SHR     R3, R2, 5
                ADD     R1, R1, R3
                AND     R3, R2, 31
                SHR     R1, @R1, R3
                AND     R1, R1, 1
                RET

; The words of the slots in the workspace, in the order of their numbers
ec_slot
                .DAT    RW_RR, W_ONE, W_B, W_R, W_S, W_E, W_W, W_U1, W_U2
                .DAT    W_GX, W_GY, W_GZ, W_QX, W_QY, W_QZ, W_TX, W_TY, W_TZ
                .DAT    W_AX, W_AY, W_AZ, W_PX, W_PY, W_PZ, W_Z1, W_Z2, W_V1
                .DAT    W_V2, W_S1, W_S2, W_H, W_M, W_H2, W_H3, W_T1, W_T2
                .DAT    W_T3, W_T4

; The programs. ec_inv: s in R's form, to U1, and to W, the power from
; the top bit
ec_inv
                .DAT    EO_MUL+65536*S_U1+256*S_S+S_RR
                .DAT    EO_COPY+65536*S_W+256*S_U1
                .DAT    EO_END
; ec_u: u1 = e / s and u2 = r / s, as W is 1 / s in R's form
ec_u
                .DAT    EO_MUL+65536*S_U1+256*S_E+S_W
                .DAT    EO_MUL+65536*S_U2+256*S_R+S_W
                .DAT    EO_END
; ec_init: b, Q, and G in R's form, with Z 1, and T1 = y^2 and T2 = x^3 -
; 3 x + b of Q
ec_init
                .DAT    EO_MUL+65536*S_B+256*S_B+S_RR
                .DAT    EO_MUL+65536*S_QX+256*S_QX+S_RR
                .DAT    EO_MUL+65536*S_QY+256*S_QY+S_RR
                .DAT    EO_COPY+65536*S_QZ+256*S_ONE
                .DAT    EO_MUL+65536*S_GX+256*S_GX+S_RR
                .DAT    EO_MUL+65536*S_GY+256*S_GY+S_RR
                .DAT    EO_COPY+65536*S_GZ+256*S_ONE
                .DAT    EO_MUL+65536*S_T1+256*S_QY+S_QY
                .DAT    EO_MUL+65536*S_T2+256*S_QX+S_QX
                .DAT    EO_MUL+65536*S_T2+256*S_T2+S_QX
                .DAT    EO_ADD+65536*S_T3+256*S_QX+S_QX
                .DAT    EO_ADD+65536*S_T3+256*S_T3+S_QX
                .DAT    EO_SUB+65536*S_T2+256*S_T2+S_T3
                .DAT    EO_ADD+65536*S_T2+256*S_T2+S_B
                .DAT    EO_END
; ec_mkt: A = Q and P = G, for T = G + Q
ec_mkt
                .DAT    EO_COPY+65536*S_AX+256*S_QX
                .DAT    EO_COPY+65536*S_AY+256*S_QY
                .DAT    EO_COPY+65536*S_AZ+256*S_QZ
; ec_pg: P = G
ec_pg
                .DAT    EO_COPY+65536*S_PX+256*S_GX
                .DAT    EO_COPY+65536*S_PY+256*S_GY
                .DAT    EO_COPY+65536*S_PZ+256*S_GZ
                .DAT    EO_END
; ec_pq: P = Q
ec_pq
                .DAT    EO_COPY+65536*S_PX+256*S_QX
                .DAT    EO_COPY+65536*S_PY+256*S_QY
                .DAT    EO_COPY+65536*S_PZ+256*S_QZ
                .DAT    EO_END
; ec_pt: P = T
ec_pt
                .DAT    EO_COPY+65536*S_PX+256*S_TX
                .DAT    EO_COPY+65536*S_PY+256*S_TY
                .DAT    EO_COPY+65536*S_PZ+256*S_TZ
                .DAT    EO_END
; ec_savet: T = A, and A at infinity
ec_savet
                .DAT    EO_COPY+65536*S_TX+256*S_AX
                .DAT    EO_COPY+65536*S_TY+256*S_AY
                .DAT    EO_COPY+65536*S_TZ+256*S_AZ
; ec_inf: A at infinity
ec_inf
                .DAT    EO_SUB+65536*S_AZ+256*S_AZ+S_AZ
                .DAT    EO_END
; ec_pcopy: A = P
ec_pcopy
                .DAT    EO_COPY+65536*S_AX+256*S_PX
                .DAT    EO_COPY+65536*S_AY+256*S_PY
                .DAT    EO_COPY+65536*S_AZ+256*S_PZ
                .DAT    EO_END
; ec_add1: the sum's first part: U1 = X1 Z2^2, U2 = X2 Z1^2, S1 = Y1 Z2^3,
; S2 = Y2 Z1^3, H = U2 - U1, and r = S2 - S1, at M, A being point 1
ec_add1
                .DAT    EO_MUL+65536*S_Z1+256*S_AZ+S_AZ
                .DAT    EO_MUL+65536*S_Z2+256*S_PZ+S_PZ
                .DAT    EO_MUL+65536*S_V1+256*S_AX+S_Z2
                .DAT    EO_MUL+65536*S_V2+256*S_PX+S_Z1
                .DAT    EO_MUL+65536*S_T1+256*S_PZ+S_Z2
                .DAT    EO_MUL+65536*S_S1+256*S_AY+S_T1
                .DAT    EO_MUL+65536*S_T1+256*S_AZ+S_Z1
                .DAT    EO_MUL+65536*S_S2+256*S_PY+S_T1
                .DAT    EO_SUB+65536*S_H+256*S_V2+S_V1
                .DAT    EO_SUB+65536*S_M+256*S_S2+S_S1
                .DAT    EO_END
; ec_add2: the rest: X3 = r^2 - H^3 - 2 U1 H^2, Y3 = r (U1 H^2 - X3) - S1
; H^3, and Z3 = Z1 Z2 H
ec_add2
                .DAT    EO_MUL+65536*S_H2+256*S_H+S_H
                .DAT    EO_MUL+65536*S_H3+256*S_H+S_H2
                .DAT    EO_MUL+65536*S_T1+256*S_V1+S_H2
                .DAT    EO_MUL+65536*S_T2+256*S_M+S_M
                .DAT    EO_SUB+65536*S_T2+256*S_T2+S_H3
                .DAT    EO_ADD+65536*S_T3+256*S_T1+S_T1
                .DAT    EO_SUB+65536*S_AX+256*S_T2+S_T3
                .DAT    EO_SUB+65536*S_T1+256*S_T1+S_AX
                .DAT    EO_MUL+65536*S_T1+256*S_M+S_T1
                .DAT    EO_MUL+65536*S_T2+256*S_S1+S_H3
                .DAT    EO_SUB+65536*S_AY+256*S_T1+S_T2
                .DAT    EO_MUL+65536*S_T1+256*S_AZ+S_PZ
                .DAT    EO_MUL+65536*S_AZ+256*S_T1+S_H
                .DAT    EO_END
; ec_dbl: 2 A with a = -3: delta = Z^2, gamma = Y^2, beta = X gamma,
; alpha = 3 (X - delta) (X + delta), Z3 = (Y + Z)^2 - gamma - delta, X3
; = alpha^2 - 8 beta, and Y3 = alpha (4 beta - X3) - 8 gamma^2
ec_dbl
                .DAT    EO_MUL+65536*S_T1+256*S_AZ+S_AZ
                .DAT    EO_MUL+65536*S_T2+256*S_AY+S_AY
                .DAT    EO_MUL+65536*S_T3+256*S_AX+S_T2
                .DAT    EO_SUB+65536*S_H+256*S_AX+S_T1
                .DAT    EO_ADD+65536*S_H2+256*S_AX+S_T1
                .DAT    EO_MUL+65536*S_T4+256*S_H+S_H2
                .DAT    EO_ADD+65536*S_H+256*S_T4+S_T4
                .DAT    EO_ADD+65536*S_T4+256*S_H+S_T4
                .DAT    EO_ADD+65536*S_H+256*S_AY+S_AZ
                .DAT    EO_MUL+65536*S_H+256*S_H+S_H
                .DAT    EO_SUB+65536*S_H+256*S_H+S_T2
                .DAT    EO_SUB+65536*S_AZ+256*S_H+S_T1
                .DAT    EO_MUL+65536*S_H+256*S_T4+S_T4
                .DAT    EO_ADD+65536*S_T3+256*S_T3+S_T3
                .DAT    EO_ADD+65536*S_T3+256*S_T3+S_T3
                .DAT    EO_ADD+65536*S_H2+256*S_T3+S_T3
                .DAT    EO_SUB+65536*S_AX+256*S_H+S_H2
                .DAT    EO_SUB+65536*S_T3+256*S_T3+S_AX
                .DAT    EO_MUL+65536*S_T3+256*S_T4+S_T3
                .DAT    EO_MUL+65536*S_H+256*S_T2+S_T2
                .DAT    EO_ADD+65536*S_H+256*S_H+S_H
                .DAT    EO_ADD+65536*S_H+256*S_H+S_H
                .DAT    EO_ADD+65536*S_H+256*S_H+S_H
                .DAT    EO_SUB+65536*S_AY+256*S_T3+S_H
                .DAT    EO_END
; ec_fin: T1 = Z^2 of A, H = r in R's form mod p, and H2 = r Z^2
ec_fin
                .DAT    EO_MUL+65536*S_T1+256*S_AZ+S_AZ
                .DAT    EO_MUL+65536*S_H+256*S_R+S_RR
                .DAT    EO_MUL+65536*S_H2+256*S_H+S_T1
                .DAT    EO_END
; ec_fin2: H2 = (r + n) Z^2, from r + n at H
ec_fin2
                .DAT    EO_MUL+65536*S_H+256*S_H+S_RR
                .DAT    EO_MUL+65536*S_H2+256*S_H+S_T1
                .DAT    EO_END

; P-256 of FIPS 186-5: k, then p, n, b, and G's x and y, 8 words each,
; the lowest first
ec_p256
                .DAT    8
                .DAT    0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0x00000000
                .DAT    0x00000000, 0x00000000, 0x00000001, 0xFFFFFFFF
                .DAT    0xFC632551, 0xF3B9CAC2, 0xA7179E84, 0xBCE6FAAD
                .DAT    0xFFFFFFFF, 0xFFFFFFFF, 0x00000000, 0xFFFFFFFF
                .DAT    0x27D2604B, 0x3BCE3C3E, 0xCC53B0F6, 0x651D06B0
                .DAT    0x769886BC, 0xB3EBBD55, 0xAA3A93E7, 0x5AC635D8
                .DAT    0xD898C296, 0xF4A13945, 0x2DEB33A0, 0x77037D81
                .DAT    0x63A440F2, 0xF8BCE6E5, 0xE12C4247, 0x6B17D1F2
                .DAT    0x37BF51F5, 0xCBB64068, 0x6B315ECE, 0x2BCE3357
                .DAT    0x7C0F9E16, 0x8EE7EB4A, 0xFE1A7F9B, 0x4FE342E2
; P-384 of FIPS 186-5: k, then p, n, b, and G's x and y, 12 words each,
; the lowest first
ec_p384
                .DAT    12
                .DAT    0xFFFFFFFF, 0x00000000, 0x00000000, 0xFFFFFFFF, 0xFFFFFFFE, 0xFFFFFFFF
                .DAT    0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF
                .DAT    0xCCC52973, 0xECEC196A, 0x48B0A77A, 0x581A0DB2, 0xF4372DDF, 0xC7634D81
                .DAT    0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF
                .DAT    0xD3EC2AEF, 0x2A85C8ED, 0x8A2ED19D, 0xC656398D, 0x5013875A, 0x0314088F
                .DAT    0xFE814112, 0x181D9C6E, 0xE3F82D19, 0x988E056B, 0xE23EE7E4, 0xB3312FA7
                .DAT    0x72760AB7, 0x3A545E38, 0xBF55296C, 0x5502F25D, 0x82542A38, 0x59F741E0
                .DAT    0x8BA79B98, 0x6E1D3B62, 0xF320AD74, 0x8EB1C71E, 0xBE8B0537, 0xAA87CA22
                .DAT    0x90EA0E5F, 0x7A431D7C, 0x1D7E819D, 0x0A60B1CE, 0xB5F0B8C0, 0xE9DA3113
                .DAT    0x289A147C, 0xF8F41DBD, 0x9292DC29, 0x5D9E98BF, 0x96262C6F, 0x3617DE4A
