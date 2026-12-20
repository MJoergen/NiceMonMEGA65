; SHA-384 of FIPS 180-4 (doc/TLS.md, "ECDSA and SHA-384"), the entries
; sha384_init, sha384_add, and sha384_end, and the routines of the image
; that hash with it: SHA-512 with its own start, of which the hash is the
; first 48 bytes. SHA-512 itself, for Ed25519 (doc/SSH.md), has the
; entries sha512_init and sha512_end, with sha384_add between.
;
; Its words have 64 bits, each a pair of words, the high word first. A
; context has SHA5_WORDS words: the state, H0 to H7, at +0, the block that
; is being filled, 16 words of 64 bits, at +16, each big-endian, as the
; standard reads the bytes, and the count of the bytes added, 64 bits, at
; +48, low word first. sha5_put shifts each byte into its word of the
; block, as sha_put does. The block becomes the message schedule, W[t]
; at W[t mod 16], while it is compressed. The hash that sha384_end writes
; is its 48 bytes, 4 a word, as the byte window reads them, as
; sha256_end's, and that of sha512_end its 64 bytes.

SHA5_WORDS      .EQU    50              ; the words of a context
SHA5_BLOCK      .EQU    16              ; the block in a context
SHA5_COUNT      .EQU    48              ; and the count of its bytes, 2 words

; t_sha384_init: entry 59. R1 the word address of a context, plain or in
; the word window. Sets the state to H0 and the count to 0. R1 = 0.
t_sha384_init
                CALL    t_waddr
                CALL    sha5_init
                CLR     R1
                RET

; t_sha384_add: entry 60. R1 a context, R2 the byte address of the bytes,
; in a byte window or plain, a byte a word in bits 7..0, R3 their number.
; R1 = 0.
t_sha384_add
                CALL    t_waddr
                CALL    sha5_add
                CLR     R1
                RET

; t_sha384_end: entry 61. R1 a context, R2 the word address of 12 words,
; plain or in the word window. Ends the hash, and writes its 48 bytes to
; the 12 words. R1 = 0.
t_sha384_end
                CALL    t_waddr
                PUSH    R1
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R2, R1
                POP     R1
                CALL    sha5_end
                CLR     R1
                RET

; t_sha512_init: entry 70. As t_sha384_init, with SHA-512's H0. R1 = 0.
t_sha512_init
                CALL    t_waddr
                CALL    sha5_init512
                CLR     R1
                RET

; t_sha512_end: entry 71. As t_sha384_end, with the 64 bytes of the hash
; written to 16 words. R1 = 0.
t_sha512_end
                CALL    t_waddr
                PUSH    R1
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R2, R1
                POP     R1
                CALL    sha5_end512
                CLR     R1
                RET

; sha5_init: the context at the plain address R1 set to SHA-384's H0, and
; its count to 0; sha5_init512 the same with SHA-512's H0. Use R5 and
; R6, and keep R1-R4.
sha5_init512
                MOVE    R5, sha5_h512
                JMPR    sha5_ini
sha5_init
                MOVE    R5, sha5_h0
sha5_ini
                PUSH    R2
                MOVE    R6, R1
                ADD     R2, R1, 16
:
                MOVE    @R6++, @R5++
                CMP     R6, R2
        ?!Z     JMPR    :-
                POP     R2
                CLR     @SHA5_COUNT[R1]
                CLR     @SHA5_COUNT+1[R1]
                RET

; sha5_add: the R3 bytes at the byte address R2 added to the context at
; the plain address R1. Uses R1-R6.
sha5_add
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, @SHA5_COUNT[R7]
                TST     R3
        ?Z      JMP     :++
:
                MOVE    R4, @R2++
                CALL    sha5_put
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
:
                MOVE    @SHA5_COUNT[R7], R8
                POP     R8
                POP     R7
                RET

; sha5_put: the byte R4, bits 7..0, added to the context at R7, whose
; count's low word is R8, and which the caller writes back; its high word
; is counted in the context. A full block is compressed. Uses R1 and
; R4-R6, and keeps R2 and R3.
sha5_put
                AND     R4, R4, 0xFF
                AND     R5, R8, 127
                SHR     R5, R5, 2
                ADD     R5, R5, R7
                SHL     R6, @SHA5_BLOCK[R5], 8
                OR      @SHA5_BLOCK[R5], R6, R4
                ADD[M]  R8, R8, 1
        ?C      ADD     @SHA5_COUNT+1[R7], @SHA5_COUNT+1[R7], 1
                AND[M]  R0, R8, 127
        ?!Z     RET
                PUSH    R2
                PUSH    R3
                MOVE    R1, R7
                CALL    sha5_block
                POP     R3
                POP     R2
                RET

; sha5_end: the hash of the context at the plain address R1 ended, and its
; 48 bytes written to the 12 words at the plain address R2: the byte 0x80,
; zeros up to a count of 112 mod 128, and the count of the bits, 128 bits
; big-endian. sha5_end512 writes all 64 bytes, to 16 words. Use R1-R6.
sha5_end512
                MOVE    R5, 16
                JMPR    sha5_endn
sha5_end
                MOVE    R5, 12
sha5_endn
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R5              ; the words of the hash
                MOVE    R7, R1
                MOVE    R10, R2
                MOVE    R8, @SHA5_COUNT[R7]
                MOVE    R1, @SHA5_COUNT+1[R7]
                SHR     R9, R1, 29      ; the bits: the words of 32 bits from
                PUSH    R9              ; bit 64 down, of which the top one is 0
                SHR     R9, R8, 29
                SHL     R1, R1, 3
                OR      R9, R9, R1
                PUSH    R9
                SHL     R9, R8, 3
                MOVE    R4, 0x80
                CALL    sha5_put
:
                AND     R1, R8, 127
                CMP     R1, 112
        ?Z      JMPR    :+
                CLR     R4
                CALL    sha5_put
                JMPR    :-
:
                CLR     R2              ; the top word, 0,
                CALL    sha5_put32
                POP     R1              ; then the two from bit 32,
                POP     R2
                PUSH    R1
                CALL    sha5_put32
                POP     R2
                CALL    sha5_put32
                MOVE    R2, R9          ; and the low word
                CALL    sha5_put32
                POP     R5
                ADD     R3, R7, R5      ; the end of the state's words
                MOVE    R1, R7          ; H0 to H5, or H7, each word byte-swapped
:
                MOVE    R2, @R1++
                CALL    bswap
                MOVE    @R10++, R2
                CMP     R1, R3
        ?!Z     JMPR    :-
                MOVE    @SHA5_COUNT[R7], R8
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sha5_put32: the word R2 added as 4 bytes, big-endian, with sha5_put.
; Uses R1-R6.
sha5_put32
                MOVE    R3, 4
:
                ROL     R2, R2, 8
                MOVE    R4, R2
                CALL    sha5_put
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                RET

; sha5_block: the block of the context at R1 compressed into its state.
; a to h are 16 words on the stack, from a's high word at SP to h's low
; word at SP + 15, moved up by a word of 64 bits in each round, so that a
; round writes only a and e. R8 is the round t, R9 points at K[t], and R10
; at the context. From round 16, W[t] is made in place of W[t - 16], the
; schedule's word t mod 16. A round's T1 is in R7 and R12, its high word
; and its low word. Uses R1-R6, and keeps R7-R12.
sha5_block
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R10, R1
                SUB     SP, SP, 16
                MOVE    R2, SP          ; a to h from the state
                ADD     R3, R10, 16
:
                MOVE    @R2++, @R1++
                CMP     R1, R3
        ?!Z     JMPR    :-
                CLR     R8
                MOVE    R9, sha5_k
sha5_round
                CMP     R8, 16
        ?C      JMP     sha5_main
                MOVE    R1, R8          ; W[t] = W[t - 16] + s1(W[t - 2]),
                CALL    sha5_w
                MOVE    R7, R6
                SUB     R1, R8, 2
                CALL    sha5_w
                MOVE    R1, @SHA5_BLOCK[R6]
                MOVE    R2, @SHA5_BLOCK+1[R6]
                CLR     R4
                CLR     R5
                MOVE    R3, 6
                CALL    sha5_shr
                MOVE    R3, 19
                CALL    sha5_rot
                CALL    sha5_swap
                MOVE    R3, 29          ; 61
                CALL    sha5_rot
                ADD[M]  @SHA5_BLOCK+1[R7], @SHA5_BLOCK+1[R7], R5
                ADD[C]  @SHA5_BLOCK[R7], @SHA5_BLOCK[R7], R4
                SUB     R1, R8, 15      ; + s0(W[t - 15])
                CALL    sha5_w
                MOVE    R1, @SHA5_BLOCK[R6]
                MOVE    R2, @SHA5_BLOCK+1[R6]
                CLR     R4
                CLR     R5
                MOVE    R3, 7
                CALL    sha5_shr
                MOVE    R3, 1
                CALL    sha5_rot
                MOVE    R3, 8
                CALL    sha5_rot
                ADD[M]  @SHA5_BLOCK+1[R7], @SHA5_BLOCK+1[R7], R5
                ADD[C]  @SHA5_BLOCK[R7], @SHA5_BLOCK[R7], R4
                SUB     R1, R8, 7       ; + W[t - 7]
                CALL    sha5_w
                ADD[M]  @SHA5_BLOCK+1[R7], @SHA5_BLOCK+1[R7], @SHA5_BLOCK+1[R6]
                ADD[C]  @SHA5_BLOCK[R7], @SHA5_BLOCK[R7], @SHA5_BLOCK[R6]
sha5_main
                MOVE    R1, @8[SP]      ; T1 = h + S1(e)
                MOVE    R2, @9[SP]
                CLR     R4
                CLR     R5
                MOVE    R3, 14
                CALL    sha5_rot
                MOVE    R3, 18
                CALL    sha5_rot
                CALL    sha5_swap
                MOVE    R3, 9           ; 41
                CALL    sha5_rot
                MOVE    R7, R4
                MOVE    R12, R5
                ADD[M]  R12, R12, @15[SP]
                ADD[C]  R7, R7, @14[SP]
                MOVE    R1, @8[SP]      ; + Ch(e, f, g)
                AND     R3, R1, @10[SP]
                IAND    R4, R1, @12[SP]
                XOR     R3, R3, R4
                MOVE    R2, @9[SP]
                AND     R5, R2, @11[SP]
                IAND    R6, R2, @13[SP]
                XOR     R5, R5, R6
                ADD[M]  R12, R12, R5
                ADD[C]  R7, R7, R3
                ADD[M]  R12, R12, @R9++  ; + K[t]
                ADD[C]  R7, R7, @R9++
                MOVE    R1, R8          ; + W[t]
                CALL    sha5_w
                ADD[M]  R12, R12, @SHA5_BLOCK+1[R6]
                ADD[C]  R7, R7, @SHA5_BLOCK[R6]
                MOVE    @15[SP], @13[SP]  ; h to b moved up from g to a
                MOVE    @14[SP], @12[SP]
                MOVE    @13[SP], @11[SP]
                MOVE    @12[SP], @10[SP]
                MOVE    @11[SP], @9[SP]
                MOVE    @10[SP], @8[SP]
                MOVE    @9[SP], @7[SP]
                MOVE    @8[SP], @6[SP]
                MOVE    @7[SP], @5[SP]
                MOVE    @6[SP], @4[SP]
                MOVE    @5[SP], @3[SP]
                MOVE    @4[SP], @2[SP]
                MOVE    @3[SP], @1[SP]
                MOVE    @2[SP], @0[SP]
                ADD[M]  @9[SP], @9[SP], R12  ; e = d + T1
                ADD[C]  @8[SP], @8[SP], R7
                MOVE    R1, @2[SP]      ; a = T1 + S0(a)
                MOVE    R2, @3[SP]
                CLR     R4
                CLR     R5
                MOVE    R3, 28
                CALL    sha5_rot
                CALL    sha5_swap
                MOVE    R3, 2           ; 34
                CALL    sha5_rot
                MOVE    R3, 7           ; 39
                CALL    sha5_rot
                ADD[M]  R12, R12, R5
                ADD[C]  R7, R7, R4
                MOVE    R1, @2[SP]      ; + Maj(a, b, c)
                OR      R3, R1, @4[SP]
                AND     R3, R3, @6[SP]
                AND     R4, R1, @4[SP]
                OR      R3, R3, R4
                MOVE    R2, @3[SP]
                OR      R5, R2, @5[SP]
                AND     R5, R5, @7[SP]
                AND     R6, R2, @5[SP]
                OR      R5, R5, R6
                ADD[M]  R12, R12, R5
                ADD[C]  R7, R7, R3
                MOVE    @0[SP], R7
                MOVE    @1[SP], R12
                ADD     R8, R8, 1
                CMP     R8, 80
        ?!Z     JMP     sha5_round
                MOVE    R1, R10         ; the state += a to h
                MOVE    R2, SP
                MOVE    R3, 8
:
                ADD[M]  @1[R1], @1[R1], @1[R2]
                ADD[C]  @R1, @R1, @R2
                ADD     R1, R1, 2
                ADD     R2, R2, 2
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     SP, SP, 16
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sha5_w: R6 = the context R10 plus 2 (R1 mod 16), where W[R1] of the
; schedule is, at SHA5_BLOCK[R6]. Uses R1.
sha5_w
                AND     R1, R1, 15
                SHL     R1, R1, 1
                ADD     R6, R1, R10
                RET

; sha5_swap: the words R1 and R2 swapped, the word of 64 bits rotated by
; 32. Uses R1 and R2.
sha5_swap
                XOR     R1, R1, R2
                XOR     R2, R1, R2
                XOR     R1, R1, R2
                RET

; sha5_rot: R4 and R5 XOR the word of 64 bits R1 and R2 rotated right by
; R3 bits, 1 to 31; sha5_shr the same, shifted right. Uses R4-R6 and R11.
sha5_rot
                SUB     R11, 32, R3
                SHL     R6, R2, R11
                XOR     R4, R4, R6
sha5_shr
                SUB     R11, 32, R3
                SHR     R6, R1, R3
                XOR     R4, R4, R6
                SHR     R6, R2, R3
                XOR     R5, R5, R6
                SHL     R6, R1, R11
                XOR     R5, R5, R6
                RET

; SHA-384's start: H0 to H7, of the 9th to 16th primes, each its high word
; and then its low word, as the state has them
sha5_h0
                .DAT    0xCBBB9D5D, 0xC1059ED8, 0x629A292A, 0x367CD507
                .DAT    0x9159015A, 0x3070DD17, 0x152FECD8, 0xF70E5939
                .DAT    0x67332667, 0xFFC00B31, 0x8EB44A87, 0x68581511
                .DAT    0xDB0C2E0D, 0x64F98FA7, 0x47B5481D, 0xBEFA4FA4
; SHA-512's start, of the first 8 primes, as sha5_h0
sha5_h512
                .DAT    0x6A09E667, 0xF3BCC908, 0xBB67AE85, 0x84CAA73B
                .DAT    0x3C6EF372, 0xFE94F82B, 0xA54FF53A, 0x5F1D36F1
                .DAT    0x510E527F, 0xADE682D1, 0x9B05688C, 0x2B3E6C1F
                .DAT    0x1F83D9AB, 0xFB41BD6B, 0x5BE0CD19, 0x137E2179
; The constants K0 to K79, each its low word and then its high word, as
; the rounds add them
sha5_k
                .DAT    0xD728AE22, 0x428A2F98, 0x23EF65CD, 0x71374491
                .DAT    0xEC4D3B2F, 0xB5C0FBCF, 0x8189DBBC, 0xE9B5DBA5
                .DAT    0xF348B538, 0x3956C25B, 0xB605D019, 0x59F111F1
                .DAT    0xAF194F9B, 0x923F82A4, 0xDA6D8118, 0xAB1C5ED5
                .DAT    0xA3030242, 0xD807AA98, 0x45706FBE, 0x12835B01
                .DAT    0x4EE4B28C, 0x243185BE, 0xD5FFB4E2, 0x550C7DC3
                .DAT    0xF27B896F, 0x72BE5D74, 0x3B1696B1, 0x80DEB1FE
                .DAT    0x25C71235, 0x9BDC06A7, 0xCF692694, 0xC19BF174
                .DAT    0x9EF14AD2, 0xE49B69C1, 0x384F25E3, 0xEFBE4786
                .DAT    0x8B8CD5B5, 0x0FC19DC6, 0x77AC9C65, 0x240CA1CC
                .DAT    0x592B0275, 0x2DE92C6F, 0x6EA6E483, 0x4A7484AA
                .DAT    0xBD41FBD4, 0x5CB0A9DC, 0x831153B5, 0x76F988DA
                .DAT    0xEE66DFAB, 0x983E5152, 0x2DB43210, 0xA831C66D
                .DAT    0x98FB213F, 0xB00327C8, 0xBEEF0EE4, 0xBF597FC7
                .DAT    0x3DA88FC2, 0xC6E00BF3, 0x930AA725, 0xD5A79147
                .DAT    0xE003826F, 0x06CA6351, 0x0A0E6E70, 0x14292967
                .DAT    0x46D22FFC, 0x27B70A85, 0x5C26C926, 0x2E1B2138
                .DAT    0x5AC42AED, 0x4D2C6DFC, 0x9D95B3DF, 0x53380D13
                .DAT    0x8BAF63DE, 0x650A7354, 0x3C77B2A8, 0x766A0ABB
                .DAT    0x47EDAEE6, 0x81C2C92E, 0x1482353B, 0x92722C85
                .DAT    0x4CF10364, 0xA2BFE8A1, 0xBC423001, 0xA81A664B
                .DAT    0xD0F89791, 0xC24B8B70, 0x0654BE30, 0xC76C51A3
                .DAT    0xD6EF5218, 0xD192E819, 0x5565A910, 0xD6990624
                .DAT    0x5771202A, 0xF40E3585, 0x32BBD1B8, 0x106AA070
                .DAT    0xB8D2D0C8, 0x19A4C116, 0x5141AB53, 0x1E376C08
                .DAT    0xDF8EEB99, 0x2748774C, 0xE19B48A8, 0x34B0BCB5
                .DAT    0xC5C95A63, 0x391C0CB3, 0xE3418ACB, 0x4ED8AA4A
                .DAT    0x7763E373, 0x5B9CCA4F, 0xD6B2B8A3, 0x682E6FF3
                .DAT    0x5DEFB2FC, 0x748F82EE, 0x43172F60, 0x78A5636F
                .DAT    0xA1F0AB72, 0x84C87814, 0x1A6439EC, 0x8CC70208
                .DAT    0x23631E28, 0x90BEFFFA, 0xDE82BDE9, 0xA4506CEB
                .DAT    0xB2C67915, 0xBEF9A3F7, 0xE372532B, 0xC67178F2
                .DAT    0xEA26619C, 0xCA273ECE, 0x21C0C207, 0xD186B8C7
                .DAT    0xCDE0EB1E, 0xEADA7DD6, 0xEE6ED178, 0xF57D4F7F
                .DAT    0x72176FBA, 0x06F067AA, 0xA2C898A6, 0x0A637DC5
                .DAT    0xBEF90DAE, 0x113F9804, 0x131C471B, 0x1B710B35
                .DAT    0x23047D84, 0x28DB77F5, 0x40C72493, 0x32CAAB7B
                .DAT    0x15C9BEBC, 0x3C9EBE0A, 0x9C100D4C, 0x431D67C4
                .DAT    0xCB3E42B6, 0x4CC5D4BE, 0xFC657E2A, 0x597F299C
                .DAT    0x3AD6FAEC, 0x5FCB6FAB, 0x4A475817, 0x6C44198C
