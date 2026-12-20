; The SSH server's host key (doc/SSH.md, stage 2): the parse of
; OpenSSH's private key file of an Ed25519 key, and the key's fingerprint.
;
; The file, as ssh-keygen -t ed25519 -N "" writes it, is the line
; -----BEGIN OPENSSH PRIVATE KEY-----, the base64 of the key, in lines,
; and a line of -----END. The key is the text openssh-key-v1 and a 0
; byte, then strings, each its length in 4 bytes, big-endian, and its
; bytes: the cipher, none, the KDF, none, its options, the number of
; keys, 1, the public key, and the private part. The private part has two
; check words, which are equal, and then the key's type, ssh-ed25519, its
; public key, 32 bytes, and its private key, 64 bytes, the seed and the
; public key again, then a comment and padding, which are not read.
;
; The fingerprint is SHA-256 of the public key's blob: the type and the
; key's 32 bytes, as strings, which ssh-keygen -l prints in base64.

; sk_parse: the key file of R2 bytes at the byte address R1 parsed, and its
; seed and public key written to the 16 words at the plain address R3, 4
; bytes a word. The base64 is decoded in place, so the bytes change.
; R1 = 0, or MON_E_SSHKEY for a file that is not such a key, one with a
; passphrase, or one whose check words or keys do not fit. Uses R1-R6,
; and keeps R7-R12.
sk_parse
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                MOVE    R11, SP         ; for sk_fail
                MOVE    R8, R1          ; the next byte
                ADD     R10, R1, R2     ; the end
                MOVE    R12, R3
                MOVE    R2, TEXT_B+4*sk_begin  ; the first line
                MOVE    R3, 35
                CALL    sk_match
                MOVE    R9, R1          ; the bytes decoded, from the start
                MOVE    R7, R1
                CLR     R4              ; the bits not yet written, and
                CLR     R5              ; their number
sk_b64
                CMP     R8, R10
        ?Z      JMP     sk_fail         ; no -----END
                MOVE    R1, @R8++
                CMP     R1, 0x2D        ; -, the last line
        ?Z      JMP     sk_b64_end
                CMP     R1, 0x3D        ; =, the padding
        ?Z      JMPR    sk_b64
                CMP     R1, 0x21        ; the ends of the lines, and blanks
        ?C      JMPR    sk_b64
                MOVE    R2, R1
                SUB     R1, R2, 0x41    ; A to Z
                CMP     R1, 26
        ?C      JMPR    sk_b64_bits
                SUB     R1, R2, 0x61-26  ; a to z
                SUB     R3, R2, 0x61
                CMP     R3, 26
        ?C      JMPR    sk_b64_bits
                SUB     R1, R2, 0x30-52  ; 0 to 9
                SUB     R3, R2, 0x30
                CMP     R3, 10
        ?C      JMPR    sk_b64_bits
                MOVE    R1, 62
                CMP     R2, 0x2B        ; +
        ?Z      JMPR    sk_b64_bits
                MOVE    R1, 63
                CMP     R2, 0x2F        ; /
        ?!Z     JMP     sk_fail
sk_b64_bits
                SHL     R4, R4, 6
                OR      R4, R4, R1
                ADD     R5, R5, 6
                CMP     R5, 8
        ?C      JMP     sk_b64
                SUB     R5, R5, 8
                SHR     R1, R4, R5
                MOVE    @R9++, R1       ; the byte window writes bits 7..0
                JMP     sk_b64
sk_b64_end
                SUB     R8, R8, 1       ; the last line
                MOVE    R2, TEXT_B+4*sk_end
                MOVE    R3, 8
                CALL    sk_match
                MOVE    R8, R7          ; the key, from the start
                MOVE    R10, R9
                MOVE    R2, TEXT_B+4*sk_magic  ; openssh-key-v1 and 0
                MOVE    R3, 15
                CALL    sk_match
                MOVE    R7, TEXT_B+4*sk_none  ; the cipher and the KDF, none
                MOVE    R4, 4
                CALL    sk_is
                CALL    sk_is
                CALL    sk_str          ; the KDF's options
                CALL    sk_u32          ; one key
                CMP     R1, 1
        ?!Z     JMP     sk_fail
                CALL    sk_str          ; its public key
                CALL    sk_str          ; the private part, to its end
                MOVE    R10, R8
                MOVE    R8, R2
                CALL    sk_u32          ; the check words
                MOVE    R7, R1
                CALL    sk_u32
                CMP     R1, R7
        ?!Z     JMP     sk_fail
                MOVE    R7, TEXT_B+4*sk_type  ; ssh-ed25519
                MOVE    R4, 11
                CALL    sk_is
                CALL    sk_str          ; the public key
                CMP     R1, 32
        ?!Z     JMP     sk_fail
                ADD     R1, R12, 8
                CALL    sk_put32
                CALL    sk_str          ; the seed and the public key
                CMP     R1, 64
        ?!Z     JMP     sk_fail
                MOVE    R1, R12
                CALL    sk_put32
                ADD     R1, R2, 32      ; the public key again
                ADD     R2, R12, 8
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, 32
:
                CMP     @R1++, @R2++
        ?!Z     JMP     sk_fail
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                CLR     R1
                JMPR    sk_ret
sk_fail
                MOVE    SP, R11
                MOVE    R1, MON_E_SSHKEY
sk_ret
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sk_match: the R3 bytes at R8 match the R3 bytes at the byte address R2,
; and R8 is past them; R1 = R8. Else sk_fail. Uses R1-R3.
sk_match
                SUB     R1, R10, R8
                CMP     R1, R3
        ?C      JMP     sk_fail
:
                CMP     @R8++, @R2++
        ?!Z     JMP     sk_fail
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    R1, R8
                RET

; sk_u32: R1 = the 4 bytes at R8, big-endian, and R8 past them, or
; sk_fail when fewer are left before R10. Uses R1-R3.
sk_u32
                SUB     R1, R10, R8
                CMP     R1, 4
        ?C      JMP     sk_fail
                CLR     R1
                MOVE    R3, 4
:
                SHL     R1, R1, 8
                OR      R1, R1, @R8++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; sk_str: a string at R8: R1 = its bytes, R2 = the byte address of the
; first, and R8 past it, or sk_fail when it runs past R10. Uses R1-R3.
sk_str
                CALL    sk_u32
                SUB     R2, R10, R8
                CMP     R2, R1
        ?C      JMP     sk_fail
                MOVE    R2, R8
                ADD     R8, R8, R1
                RET

; sk_is: a string at R8 equal to the R4 bytes at the byte address R7, or
; sk_fail. Uses R1-R3, and keeps R4.
sk_is
                CALL    sk_str
                CMP     R1, R4
        ?!Z     JMP     sk_fail
                MOVE    R3, R1
                MOVE    R1, R7
:
                CMP     @R1++, @R2++
        ?!Z     JMP     sk_fail
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; sk_put32: the 32 bytes at the byte address R2 written to the 8 words at
; the plain address R1, 4 a word. Uses R1, R3, and R4, and keeps R2.
sk_put32
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R3, 32
                MOVE    R4, R2
:
                MOVE    @R1++, @R4++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; sk_fp: the fingerprint of the public key at the plain address R1, 8
; words, written to the 8 words at the plain address R2: SHA-256 of its
; blob, with a context on the stack. Uses R1-R6, and keeps R7-R12.
sk_fp
                PUSH    R7
                PUSH    R8
                SUB     SP, SP, SHA_WORDS
                MOVE    R7, R1
                MOVE    R8, R2
                MOVE    R1, SP
                CALL    sha_init
                MOVE    R1, SP          ; the type, as a string, and the
                MOVE    R2, TEXT_B+4*sk_blob  ; key's length
                MOVE    R3, 19
                CALL    sha_add
                MOVE    R1, SP
                SHL     R2, R7, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, 32
                CALL    sha_add
                MOVE    R1, SP
                MOVE    R2, R8
                CALL    sha_end
                ADD     SP, SP, SHA_WORDS
                POP     R8
                POP     R7
                RET

; The texts of the file, packed: openssh-key-v1 has 14 bytes, so its 0
; byte is the padding of its last word
sk_begin
                .ASCII_B '-----BEGIN OPENSSH PRIVATE KEY-----'
sk_end          .ASCII_B '-----END'
                .DAT    0
sk_magic
                .ASCII_B 'openssh-key-v1'
sk_none         .ASCII_B 'none'
                .DAT    0
sk_type         .ASCII_B 'ssh-ed25519'
; The blob's start, 19 bytes: the type, as a string, and the key's length
sk_blob         .DAT    0x0B000000, 0x2D687373, 0x35326465, 0x00393135, 0x00200000
