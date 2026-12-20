; The test of SSH's host key on a card (doc/SSH.md, stage 2): a program at
; 0x40000 that calls ssh_listen with each case of sc.cases, its block and
; its path, then ssh_hostkey on the block, and prints a line each: the
; case's number, what the two give in R1, and the fingerprint's 8 words.
; test/sshcard.py makes the card, with keys of ssh-keygen in NICE/SSH, and
; checks the lines. The Makefile joins nice_cpu's start_mon.nasm before
; it, and the monitor's monlib.nasm, mon.nasm, and nice_cpu's lib.nasm
; after it.

_main           MOVE    R7, sc.cases
                MOVE    R9, 1           ; the case's number
sc.next
                MOVE[M] R8, @R7++       ; its block
        ?Z      JMPR    sc.end
                MOVE    R1, R9
                CALL    _io_puthex
                MOVE    R1, sc.fp       ; the fingerprint cleared
                MOVE    R2, 8
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                CLR     R1              ; handle 0
                MOVE    R2, R8
                MOVE    R3, @R7++       ; the path
                CALL    SSH_LISTEN
                CALL    sc.word
                MOVE    R1, R8
                MOVE    R2, sc.fp
                CALL    SSH_HOSTKEY
                CALL    sc.word
                MOVE    R10, sc.fp
                MOVE    R11, 8
:
                MOVE    R1, @R10++
                CALL    sc.word
                SUB[M]  R11, R11, 1
        ?!Z     JMPR    :-
                CALL    _io_crlf
                ADD     R9, R9, 1
                JMPR    sc.next
sc.end
                CLR     R1
                RET

; sc.word: a blank, and R1 in hex
sc.word
                PUSH    R1
                MOVE    R1, 0x20
                CALL    _mon_putc
                POP     R1
                JMP     _io_puthex

; The cases: a block and the byte address of a path, or 0
sc.cases
                .DAT    sc.block, 0     ; 1: /SSH/HOSTKEY
                .DAT    sc.block, 0x20000000+4*sc.crlf  ; 2: with CR LF
                .DAT    sc.block, 0x20000000+4*sc.rsa  ; 3: an RSA key
                .DAT    sc.block, 0x20000000+4*sc.none  ; 4: no file
                .DAT    sc.block, 0x20000000+4*sc.big  ; 5: a file too long
                .DAT    sc.block, 0x20000000+4*sc.pass  ; 6: a passphrase
                .DAT    0x100, 0        ; 7: a block below 0x40000
                .DAT    sc.block, 0x20000000+4*sc.key  ; 8: HOSTKEY again
                .DAT    0
sc.crlf         .ASCII_B '/SSH/CRLF'
sc.rsa          .ASCII_B '/SSH/RSA'
                .DAT    0
sc.none         .ASCII_B '/SSH/NONE'
sc.big          .ASCII_B '/SSH/BIG'
                .DAT    0
sc.pass         .ASCII_B '/SSH/PASS'
sc.key          .ASCII_B 'SSH/HOSTKEY'
sc.fp           .BLK    8
sc.block
                .BLK    MON_SSH_WORDS
