; The stubs of the entries that take a pointer, for a C program alone
; (README.md, "The dispatch table", and mon.h). A C pointer is a byte
; offset into the wasm module's memory, which starts at the word
; ___wasm_memory, so each stub adds the address of that memory in a
; window of nice_cpu's DEVICES.md §9 to the pointer and jumps to the entry:
; 0x20000000 + 4 ___wasm_memory, of the byte window, to a pointer to
; bytes, and 0x10000000 + 4 ___wasm_memory, of the word window, to a
; pointer to words. The C code cannot name ___wasm_memory itself, as
; nicebuild.py links it with --allow-undefined, which makes the symbol 0
; with no error. mon.h gives each stub its C name, with import_name: a
; call of tcp_send is a call of _c_tcp_send.
;
; A C program is built with nicebuild.py --monitor --asm mon.nasm --asm
; mon_c.nasm. An assembly program, which has no ___wasm_memory, does not
; join this file, and calls the stubs of mon.nasm with the addresses of
; the windows.

_c_net_config
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     NET_CONFIG
_c_net_set
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     NET_SET
_c_dns_lookup
                ADD     R1, R1, 0x20000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     DNS_LOOKUP
_c_tcp_open
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     TCP_OPEN
_c_tcp_send
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     TCP_SEND
_c_tcp_recv
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     TCP_RECV
_c_tcp_listen
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     TCP_LISTEN
_c_con_getline
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     CON_GETLINE
_c_bin_line
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     BIN_LINE
_c_net_servers
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     NET_SERVERS
_c_fs_complete
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                ADD     R3, R3, 0x10000000+4*___wasm_memory
                CALL    FS_COMPLETE
                SUB     R1, R1, 0x10000000+4*___wasm_memory
                RET

; tls_open and tls_state give the alert's number in R2, which C cannot
; take: the stub writes it to the C pointer of the last argument, when
; that is not 0.
_c_tls_open
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                MOVE    R4, TLS_OPEN
                JMPR    _c_alert
_c_tls_state
                MOVE    R3, R2
                MOVE    R4, TLS_STATE
; _c_alert: the entry R4 called, and R2 after it written to the C
; pointer R3 unless it is 0. R1 the entry's result.
_c_alert
                PUSH    R3
                CALL    R4
                POP     R3
                TST     R3
        ?Z      JMPR    :+
                ADD     R3, R3, 0x10000000+4*___wasm_memory
                MOVE    @R3, R2
:
                RET
_c_tls_send
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     TLS_SEND
_c_tls_recv
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     TLS_RECV

_c_sha256_init
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     SHA256_INIT
_c_sha256_add
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     SHA256_ADD
_c_sha256_end
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     SHA256_END
_c_x25519
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                ADD     R3, R3, 0x10000000+4*___wasm_memory
                JMP     X25519
_c_random_fill
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     RANDOM_FILL
_c_sha384_init
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     SHA384_INIT
_c_sha384_add
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     SHA384_ADD
_c_sha384_end
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     SHA384_END
_c_ssh_listen
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                TST     R3              ; 0, the default path, stays 0
        ?!Z     ADD     R3, R3, 0x20000000+4*___wasm_memory
                JMP     SSH_LISTEN
_c_ssh_connect
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                ADD     R3, R3, 0x20000000+4*___wasm_memory
                JMP     SSH_CONNECT
_c_ssh_state
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     SSH_STATE
_c_ssh_send
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     SSH_SEND
_c_ssh_recv
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     SSH_RECV
_c_ssh_close
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     SSH_CLOSE
_c_ssh_info
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     SSH_INFO
_c_ssh_hostkey
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     SSH_HOSTKEY
_c_sha512_init
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     SHA512_INIT
_c_sha512_end
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                JMP     SHA512_END

_c_http_open
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     HTTP_OPEN
_c_http_recv
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x20000000+4*___wasm_memory
                JMP     HTTP_RECV
_c_http_close
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                JMP     HTTP_CLOSE
; http_info writes the addresses of two texts, words 4 and 5, which the
; stub turns into C pointers, unless the entry failed
_c_http_info
                ADD     R1, R1, 0x10000000+4*___wasm_memory
                ADD     R2, R2, 0x10000000+4*___wasm_memory
                PUSH    R2
                CALL    HTTP_INFO
                POP     R2
                TST     R1
        ?!Z     RET
                ADD     R2, R2, 16
                SUB     @R2, @R2, 0x20000000+4*___wasm_memory
                ADD     R2, R2, 4
                SUB     @R2, @R2, 0x20000000+4*___wasm_memory
                RET

; The control blocks of aead_seal, aead_open, rsa_verify,
; ecdsa_verify, ed25519_sign, and ed25519_verify hold C pointers: the
; stub copies the block to the stack, each pointer turned
; into the address of a window, by a mask of the words that are
; pointers, bit i for word i, those of bytes in the byte window, the
; others in the word window, and calls the entry with the copy.
_c_aead_seal
                MOVE    R2, AEAD_SEAL
                JMPR    _c_aead
_c_aead_open
                MOVE    R2, AEAD_OPEN
_c_aead
                MOVE    R3, 7           ; the words, and the pointers 0, 1,
                MOVE    R4, 0x57        ; 2, 4, and 6, all of words
                MOVE    R5, 0
                JMPR    _c_block
_c_ecdsa_verify
                MOVE    R2, ECDSA_VERIFY
                MOVE    R3, 8           ; the words, the pointers 1, 3, 5,
                MOVE    R4, 0xAA        ; and 7, and of them 1 and 3 of bytes
                MOVE    R5, 0x0A
                JMPR    _c_block
_c_ed25519_sign
                MOVE    R2, ED25519_SIGN
                MOVE    R3, 5           ; the words, the pointers 0, 1, 2,
                MOVE    R4, 0x17        ; and 4, and of them 2 of bytes
                MOVE    R5, 0x04
                JMPR    _c_block
_c_ed25519_verify
                MOVE    R2, ED25519_VERIFY
                MOVE    R3, 4           ; the words, the pointers 0, 1, and
                MOVE    R4, 0x0B        ; 3, and of them 1 of bytes
                MOVE    R5, 0x02
                JMPR    _c_block
_c_rsa_verify
                MOVE    R2, RSA_VERIFY
                MOVE    R3, 9           ; the words, the pointers 0, 2, 4,
                MOVE    R4, 0x155       ; 6, and 8, and of them 0, 2, and 4
                MOVE    R5, 0x15        ; of bytes
; _c_block: the block of R3 words at the C pointer R1 copied, with the
; pointers of the mask R4, those of bytes in R5, and the entry R2 called
; with the copy. R1 the entry's result.
_c_block
                PUSH    R7
                PUSH    R8
                ADD     R1, R1, ___wasm_memory*4  ; the block's word address
                SHR     R1, R1, 2
                SUB     R13, R13, R3
                MOVE    R7, R13
                MOVE    R8, R3
:
                MOVE    R6, @R1++
                AND[M]  R0, R4, 1
        ?Z      JMPR    :+
                ADD     R6, R6, 0x10000000+4*___wasm_memory
                AND[M]  R0, R5, 1
        ?!Z     ADD     R6, R6, 0x10000000
:
                MOVE    @R7++, R6
                SHR     R4, R4, 1
                SHR     R5, R5, 1
                SUB[M]  R8, R8, 1
        ?!Z     JMPR    :--
                SUB     R7, R7, R3
                PUSH    R3
                MOVE    R1, R7
                CALL    R2
                POP     R3
                ADD     R13, R13, R3
                POP     R8
                POP     R7
                RET

; The NICE word address of a C pointer to words, at a multiple of 4, for
; the entries that take one character or byte per word, fs_open and
; fs_read among them: ___wasm_memory + the pointer / 4. No entry of the
; table: the stub returns at once.
_c_mon_words
                SHR     R1, R1, 2
                ADD     R1, R1, ___wasm_memory
                RET
