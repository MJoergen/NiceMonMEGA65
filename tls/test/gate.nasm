; The test of the gates of TLS's entries (doc/TLS.md, stage 0): a
; program at 0x40000 that calls each of the entries 46 to 72, 77, and
; 79, with R1 to R4 0, and prints what each gives in R1, one entry a line, under the
; ROM without the TLS image, as on the Nexys4DDR, where each gives
; MON_E_NOTLS, -58, and reads no argument. entries.nasm calls them with
; the image. The Makefile joins
; nice_cpu's start_mon.nasm before it, and the monitor's monlib.nasm,
; mon.nasm, and nice_cpu's lib.nasm after it.

_main           MOVE    R7, gate.list
:
                MOVE[M] R8, @R7++       ; the next entry
        ?Z      JMP     :+
                MOVE    R1, R8
                CALL    _io_puthex
                MOVE    R1, 0x20        ; a blank
                CALL    _mon_putc
                CLR     R1
                CLR     R2
                CLR     R3
                CLR     R4
                CALL    R8
                CALL    _io_puthex
                CALL    _io_crlf
                JMPR    :-
:
                CLR     R1
                RET

gate.list
                .DAT    TLS_OPEN, TLS_SEND, TLS_RECV, TLS_STATE, TLS_CLOSE
                .DAT    SHA256_INIT, SHA256_ADD, SHA256_END, AEAD_SEAL
                .DAT    AEAD_OPEN, X25519, RSA_VERIFY, RANDOM_FILL, SHA384_INIT
                .DAT    SHA384_ADD, SHA384_END, ECDSA_VERIFY, SSH_LISTEN
                .DAT    SSH_STATE, SSH_SEND, SSH_RECV, SSH_CLOSE, SSH_INFO
                .DAT    SSH_HOSTKEY, SHA512_INIT, SHA512_END, ED25519_SIGN
                .DAT    SSH_CONNECT, ED25519_VERIFY, 0
