; ChaCha20 and Poly1305 of RFC 8439, and their AEAD (doc/TLS.md,
; stage 1), the entries aead_seal and aead_open, and the routines of the
; records.
;
; A state of ChaCha20 is 16 words: the constants, the key, 8 words, the
; block counter, and the nonce, 3 words, each word little-endian, as the
; byte window reads 4 bytes of a packed buffer. So a block of the key
; stream is 16 words that XOR the words of a packed buffer as they are.

; cha_block: the block of the key stream of the state at the plain address
; R1 written to the 16 words at R2, and the state's counter, word 12,
; counted on. x0 to x11 are in R1 to R12, and x12 to x15 on the stack, above the count of the
; double rounds, as the fourth operands of each quarter round, the d, are 12 to 15. The 10
; double rounds go round a loop of 8 quarter rounds. Uses R1-R6, and keeps
; R7-R12.
cha_block
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                PUSH    R2
                PUSH    R1
                PUSH    10              ; the double rounds to go
                ADD     R2, R1, 16      ; x12 to x15 on the stack, with x15
                PUSH    @--R2           ; deepest
                PUSH    @--R2
                PUSH    @--R2
                PUSH    @--R2
                MOVE    R12, @11[R1]
                MOVE    R11, @10[R1]
                MOVE    R10, @9[R1]
                MOVE    R9, @8[R1]
                MOVE    R8, @7[R1]
                MOVE    R7, @6[R1]
                MOVE    R6, @5[R1]
                MOVE    R5, @4[R1]
                MOVE    R4, @3[R1]
                MOVE    R3, @2[R1]
                MOVE    R2, @1[R1]
                MOVE    R1, @0[R1]
cha_round
; QR(0, 4, 8, 12)
                ADD     R1, R1, R5
                XOR     @0[SP], @0[SP], R1
                ROL     @0[SP], @0[SP], 16
                ADD     R9, R9, @0[SP]
                XOR     R5, R5, R9
                ROL     R5, R5, 12
                ADD     R1, R1, R5
                XOR     @0[SP], @0[SP], R1
                ROL     @0[SP], @0[SP], 8
                ADD     R9, R9, @0[SP]
                XOR     R5, R5, R9
                ROL     R5, R5, 7
; QR(1, 5, 9, 13)
                ADD     R2, R2, R6
                XOR     @1[SP], @1[SP], R2
                ROL     @1[SP], @1[SP], 16
                ADD     R10, R10, @1[SP]
                XOR     R6, R6, R10
                ROL     R6, R6, 12
                ADD     R2, R2, R6
                XOR     @1[SP], @1[SP], R2
                ROL     @1[SP], @1[SP], 8
                ADD     R10, R10, @1[SP]
                XOR     R6, R6, R10
                ROL     R6, R6, 7
; QR(2, 6, 10, 14)
                ADD     R3, R3, R7
                XOR     @2[SP], @2[SP], R3
                ROL     @2[SP], @2[SP], 16
                ADD     R11, R11, @2[SP]
                XOR     R7, R7, R11
                ROL     R7, R7, 12
                ADD     R3, R3, R7
                XOR     @2[SP], @2[SP], R3
                ROL     @2[SP], @2[SP], 8
                ADD     R11, R11, @2[SP]
                XOR     R7, R7, R11
                ROL     R7, R7, 7
; QR(3, 7, 11, 15)
                ADD     R4, R4, R8
                XOR     @3[SP], @3[SP], R4
                ROL     @3[SP], @3[SP], 16
                ADD     R12, R12, @3[SP]
                XOR     R8, R8, R12
                ROL     R8, R8, 12
                ADD     R4, R4, R8
                XOR     @3[SP], @3[SP], R4
                ROL     @3[SP], @3[SP], 8
                ADD     R12, R12, @3[SP]
                XOR     R8, R8, R12
                ROL     R8, R8, 7
; QR(0, 5, 10, 15)
                ADD     R1, R1, R6
                XOR     @3[SP], @3[SP], R1
                ROL     @3[SP], @3[SP], 16
                ADD     R11, R11, @3[SP]
                XOR     R6, R6, R11
                ROL     R6, R6, 12
                ADD     R1, R1, R6
                XOR     @3[SP], @3[SP], R1
                ROL     @3[SP], @3[SP], 8
                ADD     R11, R11, @3[SP]
                XOR     R6, R6, R11
                ROL     R6, R6, 7
; QR(1, 6, 11, 12)
                ADD     R2, R2, R7
                XOR     @0[SP], @0[SP], R2
                ROL     @0[SP], @0[SP], 16
                ADD     R12, R12, @0[SP]
                XOR     R7, R7, R12
                ROL     R7, R7, 12
                ADD     R2, R2, R7
                XOR     @0[SP], @0[SP], R2
                ROL     @0[SP], @0[SP], 8
                ADD     R12, R12, @0[SP]
                XOR     R7, R7, R12
                ROL     R7, R7, 7
; QR(2, 7, 8, 13)
                ADD     R3, R3, R8
                XOR     @1[SP], @1[SP], R3
                ROL     @1[SP], @1[SP], 16
                ADD     R9, R9, @1[SP]
                XOR     R8, R8, R9
                ROL     R8, R8, 12
                ADD     R3, R3, R8
                XOR     @1[SP], @1[SP], R3
                ROL     @1[SP], @1[SP], 8
                ADD     R9, R9, @1[SP]
                XOR     R8, R8, R9
                ROL     R8, R8, 7
; QR(3, 4, 9, 14)
                ADD     R4, R4, R5
                XOR     @2[SP], @2[SP], R4
                ROL     @2[SP], @2[SP], 16
                ADD     R10, R10, @2[SP]
                XOR     R5, R5, R10
                ROL     R5, R5, 12
                ADD     R4, R4, R5
                XOR     @2[SP], @2[SP], R4
                ROL     @2[SP], @2[SP], 8
                ADD     R10, R10, @2[SP]
                XOR     R5, R5, R10
                ROL     R5, R5, 7
                DEC[M]  @4[SP], @4[SP]
        ?!Z     JMP     cha_round
                PUSH    R1              ; R1 and R2 free: out = x + state
                PUSH    R2
                MOVE    R1, @7[SP]      ; the state
                MOVE    R2, @8[SP]      ; the output
                ADD     @2[R2], R3, @2[R1]
                ADD     @3[R2], R4, @3[R1]
                ADD     @4[R2], R5, @4[R1]
                ADD     @5[R2], R6, @5[R1]
                ADD     @6[R2], R7, @6[R1]
                ADD     @7[R2], R8, @7[R1]
                ADD     @8[R2], R9, @8[R1]
                ADD     @9[R2], R10, @9[R1]
                ADD     @10[R2], R11, @10[R1]
                ADD     @11[R2], R12, @11[R1]
                POP     R3
                ADD     @1[R2], R3, @1[R1]
                POP     R3
                ADD     @0[R2], R3, @0[R1]
                POP     R3
                ADD     @12[R2], R3, @12[R1]
                POP     R3
                ADD     @13[R2], R3, @13[R1]
                POP     R3
                ADD     @14[R2], R3, @14[R1]
                POP     R3
                ADD     @15[R2], R3, @15[R1]
                ADD     @12[R1], @12[R1], 1
                ADD     SP, SP, 3
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; A context of Poly1305 has PO_WORDS words: the accumulator h, h0 to h4,
; 130 bits and a few, r0 to r3, clamped, s1 to s3, the r of 1 to 3 times
; 5/4, which r's clamp makes whole, the key's other half, 4 words, and 4
; words of scratch. h's limbs are words, as the MPU multiplies them: a
; product of a limb and r or s has 61 bits, and a sum of 5 of them fits
; in 64, as those of poly1305-donna's 32-bit radix. 2^130 = 5 mod the
; prime, so 2^128 r_i = s_i, and the limbs at 2^128 and above fold back.

PO_H            .EQU    0               ; h0 to h4
PO_R            .EQU    5               ; r0 to r3
PO_S            .EQU    9               ; s1 to s3
PO_PAD          .EQU    12              ; the key's second half
PO_T            .EQU    16              ; the scratch
PO_WORDS        .EQU    20              ; the words of a context

; po_init: the context at the plain address R1 started with the one-time
; key of 8 words at the plain address R2: r, clamped, s, the pad, and h 0.
; Uses R1-R4.
po_init
                MOVE    R3, R1
                CLR     @R3++           ; h
                CLR     @R3++
                CLR     @R3++
                CLR     @R3++
                CLR     @R3++
                AND     @R3++, @R2++, 0x0FFFFFFF  ; r
                AND     @R3++, @R2++, 0x0FFFFFFC
                AND     @R3++, @R2++, 0x0FFFFFFC
                AND     @R3++, @R2++, 0x0FFFFFFC
                MOVE    R1, @-3[R3]     ; s
                SHR     R4, R1, 2
                ADD     @R3++, R1, R4
                MOVE    R1, @-3[R3]
                SHR     R4, R1, 2
                ADD     @R3++, R1, R4
                MOVE    R1, @-3[R3]
                SHR     R4, R1, 2
                ADD     @R3++, R1, R4
                MOVE    @R3++, @R2++    ; the pad
                MOVE    @R3++, @R2++
                MOVE    @R3++, @R2++
                MOVE    @R3++, @R2++
                RET

; po_blocks: the R3 blocks of 16 bytes at the plain address R2, packed,
; added to the context at R1, each with the bit 2^128 of R4, 1 but for the
; last block of a message whose length is no multiple of 16, which ends in
; a byte 1 and zeros, and has R4 0. Per block, h = (h + m) r, partly
; reduced: h4 keeps 2 bits and a few. Uses R1-R6, and keeps R7-R12.
po_blocks
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R12, R1
                MOVE    R11, R2
                MOVE    R10, R3
                MOVE    R9, R4
                MOVE    R1, @0[R12]
                MOVE    R2, @1[R12]
                MOVE    R3, @2[R12]
                MOVE    R4, @3[R12]
                MOVE    R5, @4[R12]
                TST     R10
        ?Z      JMP     po_store
po_block
                ADD[M]  R1, R1, @R11++  ; h += m
                ADD[CM] R2, R2, @R11++
                ADD[CM] R3, R3, @R11++
                ADD[CM] R4, R4, @R11++
                ADD[C]  R5, R5, R9
; d0
                CLR     R6
                CLR     R7
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, @PO_R[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R2
                MOVE    @MPU_B, @PO_S+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R3
                MOVE    @MPU_B, @PO_S+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, @PO_S[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @PO_T+0[R12], R6
; d1
                MOVE    R6, R7
                CLR     R7
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, @PO_R+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R2
                MOVE    @MPU_B, @PO_R[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R3
                MOVE    @MPU_B, @PO_S+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, @PO_S+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R5
                MOVE    @MPU_B, @PO_S[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @PO_T+1[R12], R6
; d2
                MOVE    R6, R7
                CLR     R7
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, @PO_R+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R2
                MOVE    @MPU_B, @PO_R+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R3
                MOVE    @MPU_B, @PO_R[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, @PO_S+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R5
                MOVE    @MPU_B, @PO_S+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @PO_T+2[R12], R6
; d3
                MOVE    R6, R7
                CLR     R7
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, @PO_R+3[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R2
                MOVE    @MPU_B, @PO_R+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R3
                MOVE    @MPU_B, @PO_R+1[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, @PO_R[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @MPU_A, R5
                MOVE    @MPU_B, @PO_S+2[R12]
                ADD[M]  R6, R6, @MPU_UMUL_LO
                ADD[C]  R7, R7, @MPU_UMUL_HI
                MOVE    @PO_T+3[R12], R6
; d4, h4 r0, and h0 to h3 from the low words
                MOVE    @MPU_A, R5
                MOVE    @MPU_B, @PO_R[R12]
                ADD     R5, R7, @MPU_UMUL_LO
                MOVE    R1, @PO_T+0[R12]
                MOVE    R2, @PO_T+1[R12]
                MOVE    R3, @PO_T+2[R12]
                MOVE    R4, @PO_T+3[R12]
                AND     R6, R5, -4      ; h4 / 4 times 5 into h0
                SHR     R7, R5, 2
                ADD     R6, R6, R7
                AND     R5, R5, 3
                ADD[M]  R1, R1, R6
                ADD[CM] R2, R2, 0
                ADD[CM] R3, R3, 0
                ADD[CM] R4, R4, 0
                ADD[C]  R5, R5, 0
                DEC[M]  R10, R10
        ?!Z     JMP     po_block
po_store
                MOVE    @0[R12], R1
                MOVE    @1[R12], R2
                MOVE    @2[R12], R3
                MOVE    @3[R12], R4
                MOVE    @4[R12], R5
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; po_end: the tag of the context at the plain address R1 written to the 4
; words at the plain address R2: h reduced in full, the h + 5 - 2^130 that
; is no less than 0 when h is no less than the prime chosen by a mask, not
; a jump, and the pad added, mod 2^128. Uses R1-R6.
po_end
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R12, R1
                MOVE    R11, R2
                MOVE    R1, @0[R12]
                MOVE    R2, @1[R12]
                MOVE    R3, @2[R12]
                MOVE    R4, @3[R12]
                MOVE    R5, @4[R12]
                ADD[M]  R6, R1, 5       ; g = h + 5
                ADD[CM] R7, R2, 0
                ADD[CM] R8, R3, 0
                ADD[CM] R9, R4, 0
                ADD[C]  R10, R5, 0
                SHR     R10, R10, 2     ; the mask: all ones for g
                SUB     R10, R0, R10
                XOR     R6, R6, R1      ; h ^= (g ^ h) & mask
                AND     R6, R6, R10
                XOR     R1, R1, R6
                XOR     R7, R7, R2
                AND     R7, R7, R10
                XOR     R2, R2, R7
                XOR     R8, R8, R3
                AND     R8, R8, R10
                XOR     R3, R3, R8
                XOR     R9, R9, R4
                AND     R9, R9, R10
                XOR     R4, R4, R9
                ADD[M]  @R11++, R1, @PO_PAD[R12]  ; + the pad
                ADD[CM] @R11++, R2, @PO_PAD+1[R12]
                ADD[CM] @R11++, R3, @PO_PAD+2[R12]
                ADD[C]  @R11++, R4, @PO_PAD+3[R12]
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; The AEAD of RFC 8439 §2.8, ChaCha20-Poly1305. Its control block has
; AE_WORDS words, each an address plain or in the word window, or a
; number: the key, 8 words, the nonce, 3 words, the extra data, packed,
; and its bytes, the buffer, packed, and its bytes, and the tag, 4 words.
; The buffer is encrypted or decrypted in place, and the bytes of its
; last word past its length are kept. The routines work in a frame of
; AE_FRAME words on the stack: the state of ChaCha20, a block of its key
; stream, a context of Poly1305, and 4 words for a block of the padding
; and the lengths, and for the tag computed.

AE_KEY          .EQU    0               ; the control block: the key,
AE_NONCE        .EQU    1               ; the nonce,
AE_AAD          .EQU    2               ; the extra data,
AE_AADLEN       .EQU    3
AE_BUF          .EQU    4               ; the buffer,
AE_LEN          .EQU    5
AE_TAG          .EQU    6               ; and the tag
AE_WORDS        .EQU    7
AF_STATE        .EQU    0               ; the frame: ChaCha20's state,
AF_BLOCK        .EQU    16              ; a block of the key stream,
AF_POLY         .EQU    32              ; Poly1305's context,
AF_PAD          .EQU    52              ; and a block of 4 words
AF_WORDS        .EQU    56

; t_aead_seal: entry 54. R1 the address of a control block. Encrypts the
; buffer and writes the tag. R1 = 0.
t_aead_seal
                CLR     R2
                JMP     ae_entry

; t_aead_open: entry 55. R1 the address of a control block. Checks the
; tag, and decrypts the buffer when it fits. R1 = 0, or MON_E_TLSTAG,
; with the buffer as it was.
t_aead_open
                MOVE    R2, 1
ae_entry
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                CALL    t_waddr
                MOVE    R7, R1
                MOVE    R8, R2
                SUB     SP, SP, AE_WORDS  ; the plain addresses of the block
                MOVE    R9, SP
                MOVE    R10, AE_WORDS
:
                MOVE    R1, @R7++
                CALL    t_waddr
                MOVE    @R9++, R1
                DEC[M]  R10, R10
        ?!Z     JMPR    :-
                MOVE    @AE_AADLEN[SP], @AE_AADLEN-AE_WORDS[R7]
                MOVE    @AE_LEN[SP], @AE_LEN-AE_WORDS[R7]
                MOVE    R1, SP
                MOVE    R2, R8
                CALL    ae_run
                ADD     SP, SP, AE_WORDS
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ae_run: the AEAD of the control block at the plain address R1, whose
; addresses are plain, to seal for R2 0 and to open for R2 1. R1 = 0, or
; MON_E_TLSTAG. Uses R1-R6, and keeps R7-R12.
ae_run
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                MOVE    R10, R2
                SUB     SP, SP, AF_WORDS
                MOVE    R8, SP
                MOVE    R1, R8          ; the state: the constants, the key,
                MOVE    @R1++, 0x61707865  ; the counter 0, and the nonce
                MOVE    @R1++, 0x3320646E
                MOVE    @R1++, 0x79622D32
                MOVE    @R1++, 0x6B206574
                MOVE    R2, @AE_KEY[R7]
                MOVE    R3, 8
:
                MOVE    @R1++, @R2++
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                CLR     @R1++
                MOVE    R2, @AE_NONCE[R7]
                MOVE    @R1++, @R2++
                MOVE    @R1++, @R2++
                MOVE    @R1++, @R2++
                MOVE    R1, R8          ; block 0: Poly1305's key
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_BLOCK
                CALL    po_init
                MOVE    R1, @AE_AAD[R7]  ; the extra data
                MOVE    R2, @AE_AADLEN[R7]
                CALL    ae_mac
                TST     R10
        ?!Z     JMP     ae_open
                CALL    ae_xor          ; seal: encrypt, then the MAC
                MOVE    R1, @AE_BUF[R7]
                MOVE    R2, @AE_LEN[R7]
                CALL    ae_mac
                CALL    ae_tag
                MOVE    R1, @AE_TAG[R7]  ; the tag out
                ADD     R2, R8, AF_PAD
                MOVE    @R1++, @R2++
                MOVE    @R1++, @R2++
                MOVE    @R1++, @R2++
                MOVE    @R1++, @R2++
                CLR     R1
                JMP     ae_done
ae_open
                MOVE    R1, @AE_BUF[R7]  ; open: the MAC, then the tag
                MOVE    R2, @AE_LEN[R7]
                CALL    ae_mac
                CALL    ae_tag
                MOVE    R1, @AE_TAG[R7]  ; compared with no early end
                ADD     R2, R8, AF_PAD
                CLR     R3
                MOVE    R4, 4
:
                XOR     R5, @R1++, @R2++
                OR      R3, R3, R5
                DEC[M]  R4, R4
        ?!Z     JMPR    :-
                MOVE    R1, MON_E_TLSTAG
                TST     R3
        ?!Z     JMP     ae_done
                CALL    ae_xor
                CLR     R1
ae_done
                ADD     SP, SP, AF_WORDS
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; ae_mac: the R2 bytes at the plain address R1, packed, added to the MAC
; of the frame at R8, with zeros to a multiple of 16. Uses R1-R6 and R9.
ae_mac
                MOVE    R9, R2
                MOVE    R2, R1
                SHR     R3, R9, 4
                PUSH    R2
                ADD     R1, R8, AF_POLY  ; the whole blocks
                MOVE    R4, 1
                CALL    po_blocks
                POP     R2
                AND     R1, R9, -16     ; past them
                SHR     R1, R1, 2
                ADD     R2, R2, R1
                AND[M]  R9, R9, 15
        ?Z      RET
                SHR     R3, R9, 2       ; the rest, the bytes past it 0
                ADD     R1, R8, AF_PAD
                MOVE    R5, R1
                CLR     @R5++
                CLR     @R5++
                CLR     @R5++
                CLR     @R5++
                TST     R3
        ?Z      JMP     :++
:
                MOVE    @R1++, @R2++
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
:
                AND[M]  R4, R9, 3       ; a last word of 1 to 3 bytes
        ?Z      JMP     :+
                SHL     R4, R4, 3
                MOVE    R5, 1
                SHL     R5, R5, R4
                SUB     R5, R5, 1
                AND     @R1, @R2, R5
:
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_PAD
                MOVE    R3, 1
                MOVE    R4, 1
                JMP     po_blocks

; ae_tag: the lengths' block added to the MAC of the frame at R8, and the
; tag written to the frame's 4 words. Uses R1-R6.
ae_tag
                ADD     R2, R8, AF_PAD
                MOVE    @0[R2], @AE_AADLEN[R7]
                CLR     @1[R2]
                MOVE    @2[R2], @AE_LEN[R7]
                CLR     @3[R2]
                ADD     R1, R8, AF_POLY
                MOVE    R3, 1
                MOVE    R4, 1
                CALL    po_blocks
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_PAD
                JMP     po_end

; ae_xor: the buffer of the control block at R7 XOR the key stream of the
; frame at R8, from the counter 1, and the bytes of its last word past its
; length kept. Uses R1-R6 and R9-R10.
ae_xor
                MOVE    R9, @AE_BUF[R7]
                MOVE    R10, @AE_LEN[R7]
ae_xor_block
                TST     R10
        ?Z      RET
                MOVE    R1, R8          ; a block of the key stream
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                ADD     R2, R8, AF_BLOCK
                MOVE    R3, 16
:
                CMP     R10, 4
        ?C      JMP     :+
                XOR     @R9++, @R9, @R2++
                SUB     R10, R10, 4
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                JMP     ae_xor_block
:
                TST     R10             ; a last word of 1 to 3 bytes
        ?Z      RET
                SHL     R4, R10, 3
                MOVE    R5, 1
                SHL     R5, R5, R4
                SUB     R5, R5, 1
                AND     R5, R5, @R2
                XOR     @R9, @R9, R5
                RET
