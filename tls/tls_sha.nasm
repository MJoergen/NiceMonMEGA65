; SHA-256 of FIPS 180-4 (doc/TLS.md, stage 1), the entries sha256_init,
; sha256_add, and sha256_end, and the routines of the image that hash.
;
; A context has SHA_WORDS words: the state, H0 to H7, at +0, the block
; that is being filled, 16 words, at +8, each word big-endian, as the
; standard reads the bytes, and the count of the bytes added, 64 bits,
; at +24, low word first. sha_put shifts each byte into its word of the
; block, so a word that the block fills from its start needs no clear.
; The hash that sha256_end writes is its 32 bytes, 4 a word, as the byte
; window reads them: byte i is bits 8(i mod 4)+7 to 8(i mod 4) of word
; i / 4, so each word of the state is byte-swapped.

SHA_WORDS       .EQU    26              ; the words of a context
SHA_BLOCK       .EQU    8               ; the block in a context
SHA_COUNT       .EQU    24              ; and the count of its bytes, 2 words

; t_sha_init: entry 51. R1 the word address of a context, plain or in
; the word window. Sets the state to H0 and the count to 0. R1 = 0.
t_sha_init
                CALL    t_waddr
                CALL    sha_init
                CLR     R1
                RET

; t_sha_add: entry 52. R1 a context, R2 the byte address of the bytes, in
; a byte window or plain, a byte a word in bits 7..0, R3 their number.
; R1 = 0.
t_sha_add
                CALL    t_waddr
                CALL    sha_add
                CLR     R1
                RET

; t_sha_end: entry 53. R1 a context, R2 the word address of 8 words,
; plain or in the word window. Ends the hash, and writes its 32 bytes to
; the 8 words. R1 = 0.
t_sha_end
                CALL    t_waddr
                PUSH    R1
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R2, R1
                POP     R1
                CALL    sha_end
                CLR     R1
                RET

; sha_init: the context at the plain address R1 set to H0, and its count
; to 0. Uses R5 and R6, and keeps R1-R4.
sha_init
                MOVE    R5, sha_h0
                MOVE    R6, R1
:
                MOVE    @R6++, @R5++
                CMP     R5, sha_h0+8
        ?!Z     JMPR    :-
                CLR     @SHA_COUNT[R1]
                CLR     @SHA_COUNT+1[R1]
                RET

; sha_add: the R3 bytes at the byte address R2 added to the context at the
; plain address R1. Uses R1-R6.
sha_add
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, @SHA_COUNT[R7]
                TST     R3
        ?Z      JMP     :++
:
                MOVE    R4, @R2++
                CALL    sha_put
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
:
                MOVE    @SHA_COUNT[R7], R8
                POP     R8
                POP     R7
                RET

; sha_put: the byte R4, bits 7..0, added to the context at R7, whose
; count's low word is R8, and which the caller writes back; its high word
; is counted in the context. A full block is compressed. Uses R1 and R4-R6,
; and keeps R2 and R3.
sha_put
                AND     R4, R4, 0xFF
                AND     R5, R8, 63
                SHR     R5, R5, 2
                ADD     R5, R5, R7
                SHL     R6, @SHA_BLOCK[R5], 8
                OR      @SHA_BLOCK[R5], R6, R4
                ADD[M]  R8, R8, 1
        ?C      ADD     @SHA_COUNT+1[R7], @SHA_COUNT+1[R7], 1
                AND[M]  R0, R8, 63
        ?!Z     RET
                PUSH    R2
                PUSH    R3
                MOVE    R1, R7
                CALL    sha_block
                POP     R3
                POP     R2
                RET

; sha_end: the hash of the context at the plain address R1 ended, and its
; 32 bytes written to the 8 words at the plain address R2: the byte 0x80,
; zeros up to a count of 56 mod 64, and the count of the bits, 64 bits
; big-endian. Uses R1-R6.
sha_end
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                MOVE    R10, R2
                MOVE    R8, @SHA_COUNT[R7]
                SHR     R9, R8, 29      ; the bits: the high word,
                SHL     R1, @SHA_COUNT+1[R7], 3
                OR      R9, R9, R1
                PUSH    R9
                SHL     R9, R8, 3       ; and the low word
                MOVE    R4, 0x80
                CALL    sha_put
:
                AND     R1, R8, 63
                CMP     R1, 56
        ?Z      JMP     :+
                CLR     R4
                CALL    sha_put
                JMPR    :-
:
                POP     R2              ; the high word, then the low
                CALL    sha_put32
                MOVE    R2, R9
                CALL    sha_put32
                MOVE    R1, R7          ; the state, each word byte-swapped
:
                MOVE    R2, @R1++
                CALL    bswap
                MOVE    @R10++, R2
                ADD     R3, R7, 8
                CMP     R1, R3
        ?!Z     JMPR    :-
                MOVE    @SHA_COUNT[R7], R8
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sha_put32: the word R2 added as 4 bytes, big-endian, with sha_put. Uses
; R1-R6.
sha_put32
                MOVE    R3, 4
:
                ROL     R2, R2, 8
                MOVE    R4, R2
                CALL    sha_put
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                RET

; bswap: R2 = R2 with its bytes in the other order. Uses R5 and R6.
bswap
                ROR     R5, R2, 8
                AND     R5, R5, 0xFF00FF00
                ROL     R6, R2, 8
                AND     R6, R6, 0x00FF00FF
                OR      R2, R5, R6
                RET

; sha_block: the block of the context at R1 compressed into its state.
; The message schedule, W0 to W63, is on the stack. The rounds run 8 at a
; time, with a to h renamed in R1 to R8 from round to round, so that no
; word moves: the round puts T1 + T2 into the register of h, which is a's
; in the next round, and d + T1 into d's, which is e's. R9 points at W,
; and R10 at K. Uses R1-R6, and keeps R7-R12.
sha_block
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                PUSH    R1
                SUB     SP, SP, 64
                MOVE    R9, SP          ; W0 to W15, the block
                ADD     R2, R1, SHA_BLOCK
                MOVE    R3, 16
:
                MOVE    @R9++, @R2++
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
                ADD     R10, SP, 64     ; W16 to W63
:
                MOVE    R1, @-2[R9]     ; s1(W[t-2])
                ROR     R2, R1, 17
                ROR     R3, R1, 19
                XOR     R2, R2, R3
                SHR     R3, R1, 10
                XOR     R2, R2, R3
                MOVE    R1, @-15[R9]    ; + s0(W[t-15])
                ROR     R3, R1, 7
                ROR     R4, R1, 18
                XOR     R3, R3, R4
                SHR     R4, R1, 3
                XOR     R3, R3, R4
                ADD     R2, R2, R3
                ADD     R2, R2, @-7[R9]  ; + W[t-7]
                ADD     R2, R2, @-16[R9]  ; + W[t-16]
                MOVE    @R9++, R2
                CMP     R9, R10
        ?!Z     JMPR    :-
                MOVE    R11, @64[SP]    ; a to h from the state
                MOVE    R1, @R11++
                MOVE    R2, @R11++
                MOVE    R3, @R11++
                MOVE    R4, @R11++
                MOVE    R5, @R11++
                MOVE    R6, @R11++
                MOVE    R7, @R11++
                MOVE    R8, @R11++
                MOVE    R9, SP
                MOVE    R10, sha_k
sha_rounds
; round 8k+0: a..h in R1 R2 R3 R4 R5 R6 R7 R8
                ROR     R11, R5, 6      ; h + S1(e)
                ROR     R12, R5, 11
                XOR     R11, R11, R12
                ROR     R12, R5, 25
                XOR     R11, R11, R12
                ADD     R8, R8, R11
                AND     R11, R5, R6     ; + Ch(e, f, g)
                IAND    R12, R5, R7
                XOR     R11, R11, R12
                ADD     R8, R8, R11
                ADD     R8, R8, @R10++  ; + K[t]
                ADD     R8, R8, @R9++   ; + W[t]: T1
                ADD     R4, R4, R8      ; e = d + T1
                ROR     R11, R1, 2      ; T1 + S0(a)
                ROR     R12, R1, 13
                XOR     R11, R11, R12
                ROR     R12, R1, 22
                XOR     R11, R11, R12
                ADD     R8, R8, R11
                OR      R11, R2, R3     ; + Maj(a, b, c): a
                AND     R11, R11, R1
                AND     R12, R2, R3
                OR      R11, R11, R12
                ADD     R8, R8, R11
; round 8k+1: a..h in R8 R1 R2 R3 R4 R5 R6 R7
                ROR     R11, R4, 6      ; h + S1(e)
                ROR     R12, R4, 11
                XOR     R11, R11, R12
                ROR     R12, R4, 25
                XOR     R11, R11, R12
                ADD     R7, R7, R11
                AND     R11, R4, R5     ; + Ch(e, f, g)
                IAND    R12, R4, R6
                XOR     R11, R11, R12
                ADD     R7, R7, R11
                ADD     R7, R7, @R10++  ; + K[t]
                ADD     R7, R7, @R9++   ; + W[t]: T1
                ADD     R3, R3, R7      ; e = d + T1
                ROR     R11, R8, 2      ; T1 + S0(a)
                ROR     R12, R8, 13
                XOR     R11, R11, R12
                ROR     R12, R8, 22
                XOR     R11, R11, R12
                ADD     R7, R7, R11
                OR      R11, R1, R2     ; + Maj(a, b, c): a
                AND     R11, R11, R8
                AND     R12, R1, R2
                OR      R11, R11, R12
                ADD     R7, R7, R11
; round 8k+2: a..h in R7 R8 R1 R2 R3 R4 R5 R6
                ROR     R11, R3, 6      ; h + S1(e)
                ROR     R12, R3, 11
                XOR     R11, R11, R12
                ROR     R12, R3, 25
                XOR     R11, R11, R12
                ADD     R6, R6, R11
                AND     R11, R3, R4     ; + Ch(e, f, g)
                IAND    R12, R3, R5
                XOR     R11, R11, R12
                ADD     R6, R6, R11
                ADD     R6, R6, @R10++  ; + K[t]
                ADD     R6, R6, @R9++   ; + W[t]: T1
                ADD     R2, R2, R6      ; e = d + T1
                ROR     R11, R7, 2      ; T1 + S0(a)
                ROR     R12, R7, 13
                XOR     R11, R11, R12
                ROR     R12, R7, 22
                XOR     R11, R11, R12
                ADD     R6, R6, R11
                OR      R11, R8, R1     ; + Maj(a, b, c): a
                AND     R11, R11, R7
                AND     R12, R8, R1
                OR      R11, R11, R12
                ADD     R6, R6, R11
; round 8k+3: a..h in R6 R7 R8 R1 R2 R3 R4 R5
                ROR     R11, R2, 6      ; h + S1(e)
                ROR     R12, R2, 11
                XOR     R11, R11, R12
                ROR     R12, R2, 25
                XOR     R11, R11, R12
                ADD     R5, R5, R11
                AND     R11, R2, R3     ; + Ch(e, f, g)
                IAND    R12, R2, R4
                XOR     R11, R11, R12
                ADD     R5, R5, R11
                ADD     R5, R5, @R10++  ; + K[t]
                ADD     R5, R5, @R9++   ; + W[t]: T1
                ADD     R1, R1, R5      ; e = d + T1
                ROR     R11, R6, 2      ; T1 + S0(a)
                ROR     R12, R6, 13
                XOR     R11, R11, R12
                ROR     R12, R6, 22
                XOR     R11, R11, R12
                ADD     R5, R5, R11
                OR      R11, R7, R8     ; + Maj(a, b, c): a
                AND     R11, R11, R6
                AND     R12, R7, R8
                OR      R11, R11, R12
                ADD     R5, R5, R11
; round 8k+4: a..h in R5 R6 R7 R8 R1 R2 R3 R4
                ROR     R11, R1, 6      ; h + S1(e)
                ROR     R12, R1, 11
                XOR     R11, R11, R12
                ROR     R12, R1, 25
                XOR     R11, R11, R12
                ADD     R4, R4, R11
                AND     R11, R1, R2     ; + Ch(e, f, g)
                IAND    R12, R1, R3
                XOR     R11, R11, R12
                ADD     R4, R4, R11
                ADD     R4, R4, @R10++  ; + K[t]
                ADD     R4, R4, @R9++   ; + W[t]: T1
                ADD     R8, R8, R4      ; e = d + T1
                ROR     R11, R5, 2      ; T1 + S0(a)
                ROR     R12, R5, 13
                XOR     R11, R11, R12
                ROR     R12, R5, 22
                XOR     R11, R11, R12
                ADD     R4, R4, R11
                OR      R11, R6, R7     ; + Maj(a, b, c): a
                AND     R11, R11, R5
                AND     R12, R6, R7
                OR      R11, R11, R12
                ADD     R4, R4, R11
; round 8k+5: a..h in R4 R5 R6 R7 R8 R1 R2 R3
                ROR     R11, R8, 6      ; h + S1(e)
                ROR     R12, R8, 11
                XOR     R11, R11, R12
                ROR     R12, R8, 25
                XOR     R11, R11, R12
                ADD     R3, R3, R11
                AND     R11, R8, R1     ; + Ch(e, f, g)
                IAND    R12, R8, R2
                XOR     R11, R11, R12
                ADD     R3, R3, R11
                ADD     R3, R3, @R10++  ; + K[t]
                ADD     R3, R3, @R9++   ; + W[t]: T1
                ADD     R7, R7, R3      ; e = d + T1
                ROR     R11, R4, 2      ; T1 + S0(a)
                ROR     R12, R4, 13
                XOR     R11, R11, R12
                ROR     R12, R4, 22
                XOR     R11, R11, R12
                ADD     R3, R3, R11
                OR      R11, R5, R6     ; + Maj(a, b, c): a
                AND     R11, R11, R4
                AND     R12, R5, R6
                OR      R11, R11, R12
                ADD     R3, R3, R11
; round 8k+6: a..h in R3 R4 R5 R6 R7 R8 R1 R2
                ROR     R11, R7, 6      ; h + S1(e)
                ROR     R12, R7, 11
                XOR     R11, R11, R12
                ROR     R12, R7, 25
                XOR     R11, R11, R12
                ADD     R2, R2, R11
                AND     R11, R7, R8     ; + Ch(e, f, g)
                IAND    R12, R7, R1
                XOR     R11, R11, R12
                ADD     R2, R2, R11
                ADD     R2, R2, @R10++  ; + K[t]
                ADD     R2, R2, @R9++   ; + W[t]: T1
                ADD     R6, R6, R2      ; e = d + T1
                ROR     R11, R3, 2      ; T1 + S0(a)
                ROR     R12, R3, 13
                XOR     R11, R11, R12
                ROR     R12, R3, 22
                XOR     R11, R11, R12
                ADD     R2, R2, R11
                OR      R11, R4, R5     ; + Maj(a, b, c): a
                AND     R11, R11, R3
                AND     R12, R4, R5
                OR      R11, R11, R12
                ADD     R2, R2, R11
; round 8k+7: a..h in R2 R3 R4 R5 R6 R7 R8 R1
                ROR     R11, R6, 6      ; h + S1(e)
                ROR     R12, R6, 11
                XOR     R11, R11, R12
                ROR     R12, R6, 25
                XOR     R11, R11, R12
                ADD     R1, R1, R11
                AND     R11, R6, R7     ; + Ch(e, f, g)
                IAND    R12, R6, R8
                XOR     R11, R11, R12
                ADD     R1, R1, R11
                ADD     R1, R1, @R10++  ; + K[t]
                ADD     R1, R1, @R9++   ; + W[t]: T1
                ADD     R5, R5, R1      ; e = d + T1
                ROR     R11, R2, 2      ; T1 + S0(a)
                ROR     R12, R2, 13
                XOR     R11, R11, R12
                ROR     R12, R2, 22
                XOR     R11, R11, R12
                ADD     R1, R1, R11
                OR      R11, R3, R4     ; + Maj(a, b, c): a
                AND     R11, R11, R2
                AND     R12, R3, R4
                OR      R11, R11, R12
                ADD     R1, R1, R11
                CMP     R10, sha_k+64
        ?!Z     JMPR    sha_rounds
                MOVE    R11, @64[SP]    ; the state += a to h
                ADD     @R11++, @R11, R1
                ADD     @R11++, @R11, R2
                ADD     @R11++, @R11, R3
                ADD     @R11++, @R11, R4
                ADD     @R11++, @R11, R5
                ADD     @R11++, @R11, R6
                ADD     @R11++, @R11, R7
                ADD     @R11++, @R11, R8
                ADD     SP, SP, 65
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; The first state, H0 to H7, and the constants K0 to K63
sha_h0
                .DAT    0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A
                .DAT    0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19
sha_k
                .DAT    0x428A2F98, 0x71374491, 0xB5C0FBCF, 0xE9B5DBA5
                .DAT    0x3956C25B, 0x59F111F1, 0x923F82A4, 0xAB1C5ED5
                .DAT    0xD807AA98, 0x12835B01, 0x243185BE, 0x550C7DC3
                .DAT    0x72BE5D74, 0x80DEB1FE, 0x9BDC06A7, 0xC19BF174
                .DAT    0xE49B69C1, 0xEFBE4786, 0x0FC19DC6, 0x240CA1CC
                .DAT    0x2DE92C6F, 0x4A7484AA, 0x5CB0A9DC, 0x76F988DA
                .DAT    0x983E5152, 0xA831C66D, 0xB00327C8, 0xBF597FC7
                .DAT    0xC6E00BF3, 0xD5A79147, 0x06CA6351, 0x14292967
                .DAT    0x27B70A85, 0x2E1B2138, 0x4D2C6DFC, 0x53380D13
                .DAT    0x650A7354, 0x766A0ABB, 0x81C2C92E, 0x92722C85
                .DAT    0xA2BFE8A1, 0xA81A664B, 0xC24B8B70, 0xC76C51A3
                .DAT    0xD192E819, 0xD6990624, 0xF40E3585, 0x106AA070
                .DAT    0x19A4C116, 0x1E376C08, 0x2748774C, 0x34B0BCB5
                .DAT    0x391C0CB3, 0x4ED8AA4A, 0x5B9CCA4F, 0x682E6FF3
                .DAT    0x748F82EE, 0x78A5636F, 0x84C87814, 0x8CC70208
                .DAT    0x90BEFFFA, 0xA4506CEB, 0xBEF9A3F7, 0xC67178F2
