; The entries 46 to 58 of TLS (doc/TLS.md, issue #235), and 59 to 62
; (issue #246): TLS 1.3 on a TCP
; connection, and the pieces it is built of, which a program may call
; too. Their code is the TLS image at TLS_BASE (common.nasm), which the
; MEGA65's ROM has, assembled apart from the files of ../tls/, as BASIC's
; is. The monitor knows of it only its header: each entry goes to the
; image's vector of the same order, after the reset for 59 and on, when the image's magic word is there,
; and fails with MON_E_NOTLS when it is not, as on the Nexys4DDR, whose
; ROM ends at 0x7FFF. The image takes the arguments as the entry has
; them, in R1-R4, and R6 holds the vector, which no entry takes.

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

; tls_gate: to the vector at R6, when the TLS image is there, and else
; R1 = MON_E_NOTLS
tls_gate
                CMP     @TLS_H_MAGIC, TLS_MAGIC
        ?Z      JMP     R6
                MOVE    R1, MON_E_NOTLS
                RET
