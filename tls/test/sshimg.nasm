; The test of ssh_image (doc/SSH.md, "The image in RAM"): a program at
; 0x40000 under the ROM without the TLS image, with SSH.BIN at SSH_RAM,
; as LOAD puts it there. It prints a line for each case: what ssh_image
; gives, and then ed25519_verify, entry 79, of RFC 8032's test 1, which
; is 0 while the image is known, and MON_E_NOTLS, -58, when it is not. The
; cases: no image given yet; the image; 0, which forgets it; an address
; below the program's RAM, and one in the variables; the image copied
; elsewhere; a word changed in the code, in the interface, in the magic
; word, in the length, to more and to 5, and in the checksum, each put
; back after it; the image again; and the magic word changed while the
; image is known, which the gate looks at. Last what the entries that the
; image leaves out give. The Makefile joins nice_cpu's start_mon.nasm
; before it, and the monitor's monlib.nasm, mon.nasm, and nice_cpu's
; lib.nasm after it.

SI_IMAGE        .EQU    0x4C400         ; SSH_RAM of common.nasm
SI_COPY         .EQU    0x44000

_main
                CALL    si.verify
                MOVE    R1, SI_IMAGE
                CALL    si.case
                CLR     R1
                CALL    si.case
                MOVE    R1, 0x8000
                CALL    si.case
                MOVE    R1, 0xFFFFF000
                CALL    si.case
                MOVE    R1, SI_COPY     ; a copy
                MOVE    R2, SI_IMAGE
                MOVE    R3, @SI_IMAGE+2
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                MOVE    R1, SI_COPY
                CALL    si.case
                MOVE    R7, si.words    ; a word changed
:
                MOVE[M] R8, @R7++
        ?Z      JMPR    :+
                MOVE    R9, @R8
                MOVE    @R8, @R7++
                MOVE    R1, SI_IMAGE
                CALL    si.case
                MOVE    @R8, R9
                JMPR    :-
:
                ADD     R8, SI_IMAGE-1, @SI_IMAGE+2  ; the checksum
                XOR     @R8, @R8, 1
                MOVE    R1, SI_IMAGE
                CALL    si.case
                XOR     @R8, @R8, 1
                MOVE    R1, SI_IMAGE
                CALL    si.case
                XOR     @SI_IMAGE, @SI_IMAGE, 1
                CALL    si.verify
                XOR     @SI_IMAGE, @SI_IMAGE, 1
                MOVE    R7, si.none
:
                MOVE[M] R8, @R7++
        ?Z      JMPR    :+
                CLR     R1
                CLR     R2
                CLR     R3
                CLR     R4
                CALL    R8
                CALL    si.word
                JMPR    :-
:
                CALL    _io_crlf
                CLR     R1
                RET

; si.case: ssh_image of R1, and the check, a line
si.case
                CALL    SSH_IMAGE
                CALL    si.word
si.verify
                MOVE    R1, si.block
                CALL    ED25519_VERIFY
                CALL    _io_puthex
                JMP     _io_crlf

; si.word: R1 in hex, and a blank
si.word
                CALL    _io_puthex
                MOVE    R1, 0x20
                JMP     _mon_putc

; The words changed, each an address and its new word
si.words
                .DAT    SI_IMAGE+0x800, 0x12345678, SI_IMAGE+1, 0x0005004F
                .DAT    SI_IMAGE, 0, SI_IMAGE+2, 0x7FFFFFFF, SI_IMAGE+2, 5, 0
si.none         .DAT    TLS_OPEN, TLS_SEND, TLS_RECV, TLS_STATE, TLS_CLOSE
                .DAT    RSA_VERIFY, ECDSA_VERIFY, SSH_LISTEN, 0
si.block
                .DAT    si.pub, 0x20000000, 0, si.sig
si.pub          .DAT    0x01985AD7, 0xB70AB182, 0xD3FE4BD5, 0x3A0764C9, 0xF372E10E, 0x2523A6DA, 0x681A02AF, 0x1A5107F7
si.sig          .DAT    0x004356E5, 0x72AC60C3, 0xCCE28690, 0x8A826E80, 0x1E7F8784, 0x74D9E5B8, 0x65E073D8, 0x55014922
                .DAT    0x1582B85F, 0xAC3BA390, 0x70391EC6, 0x6BB4F91C, 0xF0F55BD2, 0x24BE5B59, 0x43415165, 0x0B107A8E
