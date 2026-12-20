; The cipher of the SSH server's packets (doc/SSH.md, stage 3):
; chacha20-poly1305@openssh.com, of OpenSSH's PROTOCOL.chacha20poly1305,
; on cha_block and Poly1305's routines of tls_aead.nasm.
;
; Its key has 16 words, 64 bytes: the main key K_2, then the header's
; K_1. ChaCha20 here is the first one, of a 64-bit counter and a 64-bit
; nonce, the packet's sequence number, big-endian: so the state's words
; 12 and 13 are the counter, 14 is 0, and 15 the number with its bytes
; turned. The packet's length, its first 4 bytes, is encrypted with K_1's
; block 0, and the rest with K_2's from block 1. Poly1305's key is the
; first 32 bytes of K_2's block 0, and its tag, 16 bytes after the
; packet, is that of the packet's encrypted bytes, its length too.
;
; A packet is packed, 4 bytes a word, from a word: as its bytes are 4 and
; a multiple of 8, the tag starts on a word too. The routines work in a
; frame of AF_WORDS words on the stack, as ae_run's: ChaCha20's state, a
; block of its key stream, Poly1305's context, and 4 words for the last
; block and the tag.

; sc_len: R1 = the length of the packet at the plain address R2, its first
; 4 bytes decrypted with the header's key of the key at the plain address
; R1, for the sequence number R4, and big-endian. The packet is kept.
; Uses R1-R6, and keeps R7-R12.
sc_len
                PUSH    R8
                PUSH    R9
                SUB     SP, SP, AF_WORDS
                MOVE    R8, SP
                MOVE    R9, R2
                ADD     R1, R1, 8       ; K_1
                CALL    sc_state
                MOVE    R1, R8
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                XOR     R2, @R9, @AF_BLOCK[R8]
                CALL    bswap
                MOVE    R1, R2
                ADD     SP, SP, AF_WORDS
                POP     R9
                POP     R8
                RET

; sc_seal: the packet at the plain address R2, of R3 bytes, its length's
; 4 and the rest, encrypted in place with the key at the plain address R1,
; for the sequence number R4, and its tag written to the 4 words after
; it. Uses R1-R6, and keeps R7-R12.
sc_seal
                CLR     R5
                JMPR    sc_run

; sc_open: the tag after the packet at the plain address R2, of R3 bytes,
; checked with the key at the plain address R1, for the sequence number
; R4, and, when it fits, the packet decrypted in place. R1 = 0, or
; MON_E_SSHTAG with the packet as it was. Uses R1-R6, and keeps R7-R12.
sc_open
                MOVE    R5, 1
sc_run
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                SUB     SP, SP, AF_WORDS
                MOVE    R8, SP
                MOVE    R7, R1          ; the key
                MOVE    R9, R2          ; the packet
                MOVE    R10, R3         ; its bytes
                MOVE    R11, R4         ; the sequence number
                MOVE    R12, R5         ; 0 to seal, 1 to open
                TST     R12
        ?!Z     JMPR    sc_run_main
                CALL    sc_head         ; seal: the length, then the rest
                CALL    sc_main
                CALL    sc_xor
                CALL    sc_mac
                ADD     R1, R8, AF_POLY  ; the tag after the packet
                SHR     R2, R10, 2
                ADD     R2, R2, R9
                CALL    po_end
                CLR     R1
                JMPR    sc_run_end
sc_run_main
                CALL    sc_main         ; open: the tag, then the rest
                CALL    sc_mac
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_PAD
                CALL    po_end
                SHR     R1, R10, 2      ; compared with no early end
                ADD     R1, R1, R9
                ADD     R2, R8, AF_PAD
                CLR     R3
                MOVE    R4, 4
:
                XOR     R5, @R1++, @R2++
                OR      R3, R3, R5
                DEC[M]  R4, R4
        ?!Z     JMPR    :-
                MOVE    R1, MON_E_SSHTAG
                TST     R3
        ?!Z     JMPR    sc_run_end
                CALL    sc_xor
                CALL    sc_head
                CLR     R1
sc_run_end
                ADD     SP, SP, AF_WORDS
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; sc_head: the packet's first word at R9 XOR the first word of K_1's
; block 0, of the key at R7 and the number R11, in the frame at R8. Uses
; R1-R6.
sc_head
                ADD     R1, R7, 8
                MOVE    R4, R11
                CALL    sc_state
                MOVE    R1, R8
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                XOR     @R9, @R9, @AF_BLOCK[R8]
                RET

; sc_main: K_2's state, of the key at R7 and the number R11, in the frame
; at R8, and its block 0, the first 32 bytes of which start Poly1305's
; context, with the counter at 1 after it. Uses R1-R6.
sc_main
                MOVE    R1, R7
                MOVE    R4, R11
                CALL    sc_state
                MOVE    R1, R8
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_BLOCK
                JMP     po_init

; sc_xor: the words of the packet at R9 after its first, of R10 bytes in
; all, XOR K_2's key stream of the frame at R8, from its counter on. Uses
; R1-R6.
sc_xor
                ADD     R3, R9, 1
                SHR     R4, R10, 2
                SUB     R4, R4, 1       ; the words
sc_xor_block
                TST     R4
        ?Z      RET
                PUSH    R3
                PUSH    R4
                MOVE    R1, R8
                ADD     R2, R8, AF_BLOCK
                CALL    cha_block
                POP     R4
                POP     R3
                ADD     R2, R8, AF_BLOCK
                MOVE    R5, 16
:
                XOR     @R3++, @R3, @R2++
                SUB[M]  R4, R4, 1
        ?Z      RET
                SUB[M]  R5, R5, 1
        ?!Z     JMPR    :-
                JMPR    sc_xor_block

; sc_mac: the R10 bytes of the packet at R9, a multiple of 4, added to
; Poly1305's context of the frame at R8: its blocks of 16 bytes, and the
; rest, if any, with a byte 1 and zeros after it. Uses R1-R6.
sc_mac
                ADD     R1, R8, AF_POLY
                MOVE    R2, R9
                SHR     R3, R10, 4
                MOVE    R4, 1
                CALL    po_blocks
                AND[M]  R3, R10, 15
        ?Z      RET
                SHR     R3, R3, 2       ; the rest's words
                AND     R2, R10, -16
                SHR     R2, R2, 2
                ADD     R2, R2, R9
                ADD     R1, R8, AF_PAD
                MOVE    R4, 4
:
                MOVE    @R1++, @R2++
                SUB     R4, R4, 1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    @R1++, 1        ; the byte 1, and zeros
:
                SUB[M]  R4, R4, 1
        ?Z      JMPR    :+
                CLR     @R1++
                JMPR    :-
:
                ADD     R1, R8, AF_POLY
                ADD     R2, R8, AF_PAD
                MOVE    R3, 1
                CLR     R4
                JMP     po_blocks

; sc_state: ChaCha20's state in the frame at R8: the constants, the key of
; 8 words at the plain address R1, the counter 0, and the nonce, 0 and the
; sequence number R4, big-endian. Uses R1-R6.
sc_state
                MOVE    R3, R8
                MOVE    @R3++, 0x61707865
                MOVE    @R3++, 0x3320646E
                MOVE    @R3++, 0x79622D32
                MOVE    @R3++, 0x6B206574
                MOVE    R2, 8
:
                MOVE    @R3++, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                CLR     @R3++
                CLR     @R3++
                CLR     @R3++
                MOVE    R2, R4
                CALL    bswap
                MOVE    @R3, R2
                RET
