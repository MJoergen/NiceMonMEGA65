; HMAC-SHA256 of RFC 2104 and HKDF of RFC 5869 (doc/TLS.md, stage 1),
; which the key schedule of TLS 1.3 is built on. They are routines of the
; image, and no entries.
;
; An HMAC context has HMAC_WORDS words: a context of SHA-256, and the
; key K0 at +SHA_WORDS, 64 bytes, 4 a word as the byte window reads them,
; padded with zeros, or the hash of a key longer than 64 bytes. It must
; lie below 0x04000000, where the byte windows reach, as the TLS area
; does: hmac_init writes the key's bytes through the byte window, and
; hmac_end reads the inner hash through it. HKDF's context has
; HKDF_WORDS: an HMAC context, and the block T(i) of the expansion.

HMAC_K0         .EQU    SHA_WORDS       ; the key in an HMAC context
HMAC_WORDS      .EQU    SHA_WORDS+16    ; the words of an HMAC context
HKDF_T          .EQU    HMAC_WORDS      ; T(i) in HKDF's context
HKDF_WORDS      .EQU    HMAC_WORDS+8    ; the words of HKDF's context

; hmac_init: the HMAC context at R1 started with the key of R3 bytes at
; the byte address R2: K0, and the inner hash of K0 XOR ipad. Uses R1-R6.
hmac_init
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                ADD     R9, R1, HMAC_K0
                MOVE    R4, R9          ; K0 cleared
                MOVE    R5, 16
:
                CLR     @R4++
                DEC[M]  R5, R5
        ?!Z     JMPR    :-
                CMP     R3, 65
        ?C      JMP     hmac_short
                MOVE    R1, R7          ; a long key: its hash
                CALL    sha_init
                MOVE    R1, R7
                CALL    sha_add
                MOVE    R1, R7
                MOVE    R2, R9
                CALL    sha_end
                JMP     hmac_inner
hmac_short
                SHL     R4, R9, 2       ; a short key: its bytes
                ADD     R4, R4, TEXT_B
                TST     R3
        ?Z      JMP     hmac_inner
:
                MOVE    @R4++, @R2++
                DEC[M]  R3, R3
        ?!Z     JMPR    :-
hmac_inner
                MOVE    R1, R7
                CALL    sha_init
                MOVE    R10, 0x36363636  ; ipad
                CALL    hmac_pad
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; hmac_pad: K0 at R9 XOR the pad R10, 0x36 or 0x5C in each byte, as the
; first block of the context at R7, whose count is 0, which is compressed.
; Uses R1-R6.
hmac_pad
                MOVE    R3, R9
                ADD     R4, R7, SHA_BLOCK
:
                MOVE    R2, @R3++
                CALL    bswap
                XOR     @R4++, R2, R10
                ADD     R1, R7, SHA_BLOCK+16
                CMP     R4, R1
        ?!Z     JMPR    :-
                MOVE    R1, R7
                CALL    sha_block
                MOVE    @SHA_COUNT[R7], 64
                RET

; hmac_add: the R3 bytes at the byte address R2 added to the HMAC context
; at R1. Uses R1-R6.
hmac_add        .EQU    sha_add

; hmac_byte: the byte R2 added to the HMAC context at R1. Uses R1-R6.
hmac_byte
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, @SHA_COUNT[R7]
                MOVE    R4, R2
                CALL    sha_put
                MOVE    @SHA_COUNT[R7], R8
                POP     R8
                POP     R7
                RET

; hmac_end: the HMAC of the context at R1 ended, and its 32 bytes written
; to the 8 words at R2, which must lie below 0x04000000: the inner hash
; there, and then the outer hash of K0 XOR opad and the inner hash. Uses
; R1-R6.
hmac_end
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                MOVE    R7, R1
                ADD     R9, R1, HMAC_K0
                MOVE    R11, R2
                CALL    sha_end         ; the inner hash
                MOVE    R1, R7
                CALL    sha_init
                MOVE    R10, 0x5C5C5C5C  ; opad
                CALL    hmac_pad
                MOVE    R1, R7
                SHL     R2, R11, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, 32
                CALL    sha_add
                MOVE    R1, R7
                MOVE    R2, R11
                CALL    sha_end
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; hkdf_extract: HKDF-Extract of RFC 5869, the HMAC with the salt of R3
; bytes at the byte address R2 as its key, of the R5 bytes of the input
; at the byte address R4, written to the 8 words at R6, which must lie
; below 0x04000000. R1 is an HMAC context. Uses R1-R6.
hkdf_extract
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    R7, R1
                MOVE    R8, R4
                MOVE    R9, R5
                MOVE    R10, R6
                CALL    hmac_init
                MOVE    R1, R7
                MOVE    R2, R8
                MOVE    R3, R9
                CALL    hmac_add
                MOVE    R1, R7
                MOVE    R2, R10
                CALL    hmac_end
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; hkdf_expand: HKDF-Expand of RFC 5869, of the key of 32 bytes at the byte
; address R2, the info of R4 bytes at the byte address R3, to the R6
; bytes at the byte address R5, up to 255 x 32: T(i) = HMAC(key, T(i-1)
; info i), from T(0), which is empty, and the bytes are those of T(1),
; T(2), and on. R1 is HKDF's context, below 0x04000000. Uses R1-R6.
hkdf_expand
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R7, R1
                MOVE    R8, R2
                MOVE    R9, R3
                MOVE    R10, R4
                MOVE    R11, R5
                MOVE    R12, R6
                PUSH    R0              ; i - 1, on the stack
hkdf_next
                MOVE    R1, R7
                MOVE    R2, R8
                MOVE    R3, 32
                CALL    hmac_init
                TST     @SP             ; T(i-1), but for T(1)
        ?Z      JMP     :+
                MOVE    R1, R7
                ADD     R2, R7, HKDF_T
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, 32
                CALL    hmac_add
:
                MOVE    R1, R7
                MOVE    R2, R9
                MOVE    R3, R10
                CALL    hmac_add
                ADD     @SP, @SP, 1     ; i
                MOVE    R1, R7
                MOVE    R2, @SP
                CALL    hmac_byte
                MOVE    R1, R7
                ADD     R2, R7, HKDF_T
                CALL    hmac_end
                ADD     R1, R7, HKDF_T  ; its bytes, up to 32
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R2, 32
:
                MOVE    @R11++, @R1++
                DEC[M]  R12, R12
        ?Z      JMP     :+
                DEC[M]  R2, R2
        ?!Z     JMPR    :-
                JMP     hkdf_next
:
                POP     R1
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
