; The entries 46 to 58 of TLS (doc/TLS.md, issue #235), 59 to 62
; (issue #246), 63 to 72 of SSH (doc/SSH.md, issue #245), and 77 to 79
; of SSH's client (issue #250), of which 78 has its code here: TLS 1.3
; on a TCP connection, an SSH server, and the pieces they are built of,
; which a program may call too. Their code is the TLS image at TLS_BASE (common.nasm), which the
; MEGA65's ROM has, assembled apart from the files of ../tls/, as BASIC's
; is. The monitor knows of it only its header: each entry goes to the
; image's vector of the same order, after the reset for 59 and on, when the image's magic word is there,
; and fails with MON_E_NOTLS when it is not, as on the Nexys4DDR, whose
; ROM ends at 0x7FFF. The image takes the arguments as the entry has
; them, in R1-R4, and R6 holds the vector, which no entry takes.

V_SSHRAM        .EQU    0xFFFFF38A      ; the address of the image in RAM that ssh_image took, or 0

tls_open
                MOVE    R6, TLS_VECTORS
                JMP     tls_gate
tls_send
                MOVE    R6, TLS_VECTORS+2
                JMP     tls_gate
tls_recv
                MOVE    R6, TLS_VECTORS+4
                JMP     tls_gate
tls_state
                MOVE    R6, TLS_VECTORS+6
                JMP     tls_gate
tls_close
                MOVE    R6, TLS_VECTORS+8
                JMP     tls_gate
sha256_init
                MOVE    R6, TLS_VECTORS+10
                JMP     tls_gate
sha256_add
                MOVE    R6, TLS_VECTORS+12
                JMP     tls_gate
sha256_end
                MOVE    R6, TLS_VECTORS+14
                JMP     tls_gate
aead_seal
                MOVE    R6, TLS_VECTORS+16
                JMP     tls_gate
aead_open
                MOVE    R6, TLS_VECTORS+18
                JMP     tls_gate
x25519
                MOVE    R6, TLS_VECTORS+20
                JMP     tls_gate
rsa_verify
                MOVE    R6, TLS_VECTORS+22
                JMP     tls_gate
random_fill
                MOVE    R6, TLS_VECTORS+24
                JMP     tls_gate
sha384_init
                MOVE    R6, TLS_VECTORS+28
                JMP     tls_gate
sha384_add
                MOVE    R6, TLS_VECTORS+30
                JMP     tls_gate
sha384_end
                MOVE    R6, TLS_VECTORS+32
                JMP     tls_gate
ecdsa_verify
                MOVE    R6, TLS_VECTORS+34
                JMP     tls_gate
ssh_listen
                MOVE    R6, TLS_VECTORS+36
                JMP     tls_gate
ssh_state
                MOVE    R6, TLS_VECTORS+38
                JMP     tls_gate
ssh_send
                MOVE    R6, TLS_VECTORS+40
                JMP     tls_gate
ssh_recv
                MOVE    R6, TLS_VECTORS+42
                JMP     tls_gate
ssh_close
                MOVE    R6, TLS_VECTORS+44
                JMP     tls_gate
ssh_info
                MOVE    R6, TLS_VECTORS+46
                JMP     tls_gate
ssh_hostkey
                MOVE    R6, TLS_VECTORS+48
                JMP     tls_gate
sha512_init
                MOVE    R6, TLS_VECTORS+50
                JMP     tls_gate
sha512_end
                MOVE    R6, TLS_VECTORS+52
                JMP     tls_gate
ed25519_sign
                MOVE    R6, TLS_VECTORS+54
                JMP     tls_gate
ssh_connect
                MOVE    R6, TLS_VECTORS+56
                JMP     tls_gate
ed25519_verify
                MOVE    R6, TLS_VECTORS+58

; tls_gate: to the vector at R6, when the TLS image is there, or to that
; of the image in RAM that ssh_image took, while its magic word is there,
; and else R1 = MON_E_NOTLS, and R2 = 0, no alert, for tls_open and
; tls_state. Uses R5, which no entry takes.
tls_gate
                CMP     @TLS_H_MAGIC, TLS_MAGIC
        ?Z      JMP     R6
                MOVE[M] R5, @V_SSHRAM
        ?Z      JMPR    :+
                SUB     R6, R6, TLS_BASE
                ADD     R6, R6, R5
                CMP     @R5, TLS_MAGIC
        ?Z      JMP     R6
:
                MOVE    R1, MON_E_NOTLS
                CLR     R2
                RET

; ssh_image: entry 78. R1 the address of an image in the program's RAM,
; SSH.BIN (../tls/ssh_ram.nasm), which the entries reach from here on, or
; 0 to forget the one that is known, as net_close does. With the TLS image
; in the ROM it does nothing. The image must lie in a program's RAM, as
; bin_line has it, with the magic word, this monitor's interface, and a
; length that fits, and the sum of its words and its address must be 0,
; so one of another version, or cut short, or at another address, is not
; taken. R1 = 0, or MON_E_NOTLS, and no image is known then. Uses R1-R6.
ssh_image
                CLR     @V_SSHRAM
                TST     R1
        ?Z      RET
                CMP     @TLS_H_MAGIC, TLS_MAGIC
        ?Z      JMPR    ssh_image_rom
                CMP     R1, PROGRAM
        ?C      JMPR    ssh_image_bad
                MOVE    R4, R1
                CALL    prog_end        ; R3 the end of the program's RAM
                SUB     R5, R3, R4      ; the words up to there
                CMP     R3, R4
        ?C      JMPR    ssh_image_bad
                CMP     R5, SSH_IMAGE_MIN
        ?C      JMPR    ssh_image_bad
                CMP     @R4, TLS_MAGIC
        ?!Z     JMPR    ssh_image_bad
                CMP     @1[R4], 65536*MON_LAYOUT+MON_ENTRIES
        ?!Z     JMPR    ssh_image_bad
                MOVE    R3, @2[R4]      ; the length
                SUB     R1, R3, SSH_IMAGE_MIN
                CMP     R1, SSH_IMAGE_MAX-SSH_IMAGE_MIN+1
        ?!C     JMPR    ssh_image_bad
                CMP     R5, R3
        ?C      JMPR    ssh_image_bad
                MOVE    R1, R4
                MOVE    R2, R4
:
                ADD     R1, R1, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                TST     R1
        ?!Z     JMPR    ssh_image_bad
                MOVE    @V_SSHRAM, R4
                RET
ssh_image_rom
                CLR     R1
                RET
ssh_image_bad
                MOVE    R1, MON_E_NOTLS
                RET
SSH_IMAGE_MIN   .EQU    64              ; the words of the header and the vectors
SSH_IMAGE_MAX   .EQU    0x1800          ; and the most an image has, from SSH_RAM to the stack's room
