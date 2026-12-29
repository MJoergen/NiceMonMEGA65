; The TLS image of the ROM (doc/TLS.md, issue #235): a TLS 1.3 client on
; the monitor's TCP connections, and the pieces it is built of, SHA-256,
; ChaCha20-Poly1305, X25519, RSA's check, and the random words, and an
; SSH server on them (doc/SSH.md, issue #245). It is the
; third image of the ROM, at TLS_BASE, 0x8000 (../monitor/common.nasm),
; assembled apart from the monitor's and BASIC's (../rom.mk), in the
; MEGA65's ROM alone: the Nexys4DDR's ends at 0x7FFF.
;
; The image starts with its header, and the vectors of the monitor's
; entries 46 to 58 (../monitor/monitor_tls.nasm), which go to them when
; the magic word is there, of the image's reset, which the monitor's
; net_close calls, of the entries 59 to 62, table 1.13, of the entries
; 63 to 72 of SSH, table 1.14, and of 77 and 79 of SSH's client, table
; 1.16. Each vector is the long form of a jump, two
; words, as the dispatch table's entries are. The image calls the monitor
; through the entries of the dispatch table alone, their .EQUs in
; mon.nasm, as a program does, and knows nothing of BASIC.
;
; The image is this file and the files that ../rom.mk joins after it,
; in this order: the pieces, tls_lib.nasm, tls_sha.nasm (SHA-256),
; tls_sha512.nasm (SHA-384 and SHA-512), tls_hmac.nasm (HMAC and HKDF),
; tls_aead.nasm (ChaCha20-Poly1305), tls_bn.nasm (the numbers of many
; words), tls_x25519.nasm, tls_ed25519.nasm (Ed25519's signature
; and its check),
; tls_rsa.nasm, tls_ec.nasm (ECDSA), tls_rand.nasm (random_fill),
; tls_x509.nasm, ssh_names.nasm, ssh_key.nasm (SSH's host key), and
; ssh_cipher.nasm, the client, tls_client.nasm (tls_open to tls_close),
; SSH, ssh_common.nasm, ssh_server.nasm, and ssh_client.nasm, then its copies of the
; monitor's common.nasm, and of
; its parts of monlib.nasm and mon.nasm, and tls_end.nasm, whose label
; ends the image.
;
; The TLS area, TLS_WORDS words, holds the state of the one connection,
; and its record (doc/TLS.md, "The RAM"). It is below the stack's room,
; whose place depends on the words of BASIC's RAM, so tls_area finds it
; as the monitor's bas_ram finds them.

PC              .EQU    R15

                .ORG    TLS_BASE
                .DAT    TLS_MAGIC       ; +0: the magic word, NTLS in packed ASCII
                .DAT    65536*MON_LAYOUT+MON_ENTRIES  ; +1: the interface
                .DAT    tls_end-TLS_BASE  ; +2: the length in words, from TLS_BASE
                .DAT    30              ; +3: the vectors that follow
                MOVE    PC, t_open      ; +4: tls_open, entry 46
                MOVE    PC, t_send      ; +6: tls_send, entry 47
                MOVE    PC, t_recv      ; +8: tls_recv, entry 48
                MOVE    PC, t_state     ; +10: tls_state, entry 49
                MOVE    PC, t_close     ; +12: tls_close, entry 50
                MOVE    PC, t_sha_init  ; +14: sha256_init, entry 51
                MOVE    PC, t_sha_add   ; +16: sha256_add, entry 52
                MOVE    PC, t_sha_end   ; +18: sha256_end, entry 53
                MOVE    PC, t_aead_seal  ; +20: aead_seal, entry 54
                MOVE    PC, t_aead_open  ; +22: aead_open, entry 55
                MOVE    PC, t_x25519    ; +24: x25519, entry 56
                MOVE    PC, t_rsa       ; +26: rsa_verify, entry 57
                MOVE    PC, t_random    ; +28: random_fill, entry 58
                MOVE    PC, t_reset     ; +30: the reset, of net_close
                MOVE    PC, t_sha384_init  ; +32: sha384_init, entry 59
                MOVE    PC, t_sha384_add  ; +34: sha384_add, entry 60
                MOVE    PC, t_sha384_end  ; +36: sha384_end, entry 61
                MOVE    PC, t_ec        ; +38: ecdsa_verify, entry 62
                MOVE    PC, t_ssh_listen  ; +40: ssh_listen, entry 63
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

; tls_area: R1 = the address of the TLS area in the program's RAM, below
; 0x04000000, where the byte windows reach it: TLS_WORDS words below the
; stack's room, which is below BASIC's RAM, at the top of the RAM, whose
; words RAM_WORDS has, or 0x20000 where it reads 0, as in niceemu.
; BASIC's RAM has the words of its header at BAS_H_RAM, when it has the
; magic word and they are from BAS_RAM_MIN to BAS_RAM_MAX, and else
; BASIC_WORDS, as the monitor's bas_ram takes them. Uses R1 and R2.
tls_area
                MOVE    R2, @BAS_H_RAM
                SUB     R1, R2, BAS_RAM_MIN
                CMP     R1, BAS_RAM_MAX-BAS_RAM_MIN+1
        ?!C     MOVE    R2, BASIC_WORDS
                CMP     @BAS_H_MAGIC, BAS_MAGIC
        ?!Z     MOVE    R2, BASIC_WORDS
                MOVE[M] R1, @RAM_WORDS
        ?Z      MOVE    R1, 0x20000
                ADD     R1, R1, PROGRAM-MON_VARS-STACK_ROOM-TLS_WORDS
                SUB     R1, R1, R2
                RET
