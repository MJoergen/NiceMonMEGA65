; The fingerprint of an Ed25519 key of SSH, and the names that the key's
; file, the server, and the client share (doc/SSH.md): SHA-256 of the
; public key's blob, the type and the key's 32 bytes, as strings, which
; ssh-keygen -l prints in base64.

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

; The names of no cipher and no compression, and of the key's type
sk_none         .ASCII_B 'none'
                .DAT    0
sk_type         .ASCII_B 'ssh-ed25519'
; The blob's start, 19 bytes: the type, as a string, and the key's length
sk_blob         .DAT    0x0B000000, 0x2D687373, 0x35326465, 0x00393135, 0x00200000
