; The image of the SSH client for a program's RAM, SSH.BIN (doc/SSH.md,
; "The image in RAM", issue #250), for the Nexys4DDR, whose ROM has no
; room for the TLS image. A program loads it at SSH_RAM, 0x4C400, below
; the stack's room, and gives the address to the monitor's ssh_image,
; which checks it, and through which the entries then reach it.
;
; It is assembled of the TLS image's own files (rom.mk): tls_lib.nasm,
; SHA-256, SHA-512, ChaCha20-Poly1305, the numbers of many words, X25519,
; Ed25519, random_fill, ssh_names.nasm, ssh_cipher.nasm,
; ssh_common.nasm, and ssh_client.nasm, then the monitor's common.nasm,
; the image's parts of monlib.nasm and mon.nasm, and tls_end.nasm. It
; has no TLS, RSA, ECDSA, or certificates, and no SSH server.
;
; Its header and vectors are those of the TLS image, tls.nasm, at the
; same places, so that the monitor's gate needs its base alone. The
; vectors of what it leaves out give MON_E_NOTLS. tools/ssh_image.py adds
; a word after its last, the checksum: the sum of the image's words and of
; its address is 0. The length counts that word.

PC              .EQU    R15

                .ORG    SSH_RAM
                .DAT    TLS_MAGIC       ; +0: the magic word, NTLS in packed ASCII
                .DAT    65536*MON_LAYOUT+MON_ENTRIES  ; +1: the interface
                .DAT    tls_end-SSH_RAM+1  ; +2: the length in words, with the checksum
                .DAT    30              ; +3: the vectors that follow
                MOVE    PC, t_none      ; +4: tls_open, entry 46
                MOVE    PC, t_none      ; +6: tls_send, entry 47
                MOVE    PC, t_none      ; +8: tls_recv, entry 48
                MOVE    PC, t_none      ; +10: tls_state, entry 49
                MOVE    PC, t_none      ; +12: tls_close, entry 50
                MOVE    PC, t_sha_init  ; +14: sha256_init, entry 51
                MOVE    PC, t_sha_add   ; +16: sha256_add, entry 52
                MOVE    PC, t_sha_end   ; +18: sha256_end, entry 53
                MOVE    PC, t_aead_seal  ; +20: aead_seal, entry 54
                MOVE    PC, t_aead_open  ; +22: aead_open, entry 55
                MOVE    PC, t_x25519    ; +24: x25519, entry 56
                MOVE    PC, t_none      ; +26: rsa_verify, entry 57
                MOVE    PC, t_random    ; +28: random_fill, entry 58
                MOVE    PC, t_none      ; +30: the reset, which net_close calls in the ROM alone
                MOVE    PC, t_sha384_init  ; +32: sha384_init, entry 59
                MOVE    PC, t_sha384_add  ; +34: sha384_add, entry 60
                MOVE    PC, t_sha384_end  ; +36: sha384_end, entry 61
                MOVE    PC, t_none      ; +38: ecdsa_verify, entry 62
                MOVE    PC, t_none      ; +40: ssh_listen, entry 63
                MOVE    PC, t_ssh_state  ; +42: ssh_state, entry 64
                MOVE    PC, t_ssh_send  ; +44: ssh_send, entry 65
                MOVE    PC, t_ssh_recv  ; +46: ssh_recv, entry 66
                MOVE    PC, t_ssh_close  ; +48: ssh_close, entry 67
                MOVE    PC, t_ssh_info  ; +50: ssh_info, entry 68
                MOVE    PC, t_ssh_hostkey  ; +52: ssh_hostkey, entry 69
                MOVE    PC, t_sha512_init  ; +54: sha512_init, entry 70
                MOVE    PC, t_sha512_end  ; +56: sha512_end, entry 71
                MOVE    PC, t_ed25519   ; +58: ed25519_sign, entry 72
                MOVE    PC, t_ssh_connect  ; +60: ssh_connect, entry 77
                MOVE    PC, t_ed25519v  ; +62: ed25519_verify, entry 79

; t_none: an entry that this image leaves out, as the monitor's gate gives
; it without an image. R1 = MON_E_NOTLS, and R2 = 0, no alert.
t_none
                MOVE    R1, MON_E_NOTLS
                CLR     R2
                RET

