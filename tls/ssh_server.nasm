; The SSH server of the TLS image (doc/SSH.md, issue #245): its entries,
; ssh_listen to ssh_hostkey, which take the session block that the
; program gives, and keeps until the session ends.
;
; A session block has SB_WORDS words, in the program's RAM at PROGRAM or
; above, within the first 64M words, which the byte window reaches: the
; magic word while it holds a session, the TCP handle, the host key, and
; the packet received, which holds the key file while ssh_listen reads
; it. The later stages add the session's state.

SB_MAGIC        .EQU    0               ; SSH_MAGIC while the block holds a session,
SB_HANDLE       .EQU    1               ; its TCP handle,
SB_KEY          .EQU    2               ; 16: the host key's seed, then its public key,
SB_RBUF         .EQU    SB_WORDS-SB_RWORDS  ; SB_RWORDS: the packet received, at the end
SB_RWORDS       .EQU    1024
SB_WORDS        .EQU    MON_SSH_WORDS   ; of mon.nasm, as mon.h has it
SSH_MAGIC       .EQU    0x4853534E      ; NSSH in packed ASCII

; t_ssh_listen: entry 63. R1 a TCP handle that tcp_listen gave, R2 the
; word address of a session block, plain or in the word window, R3 the
; byte address of the host key's path, up to a 0 byte, as fs_open takes
; a path, or 0 for /SSH/HOSTKEY. Reads the key into the block, and clears
; the file's bytes from it. R1 = 0, MON_E_TSIZE for a block out of its
; place, or MON_E_SSHKEY for a key that is not there or cannot be read.
t_ssh_listen
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R12
                MOVE    R7, R1          ; the handle
                MOVE    R8, R3          ; the path
                MOVE    R1, R2
                CALL    sv_block
        ?Z      JMP     sv_listen_end
                CLR     @SB_MAGIC[R12]
                ADD     R2, R12, SB_RBUF  ; the path, a character a word
                MOVE    R3, 255
                MOVE    R1, sv_keypath
                TST     R8
        ?!Z     JMPR    sv_listen_arg
:
                MOVE[M] @R2++, @R1++
        ?!Z     JMPR    :-
                JMPR    sv_listen_open
sv_listen_arg
                MOVE[M] @R2++, @R8++
        ?Z      JMPR    sv_listen_open
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    sv_listen_arg
                JMP     sv_listen_bad   ; too long
sv_listen_open
                ADD     R1, R12, SB_RBUF
                CLR     R2
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     sv_listen_bad
                MOVE    R8, R1
                CLR     R9              ; the bytes read
:
                MOVE    R1, R8
                ADD     R2, R12, SB_RBUF
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                ADD     R2, R2, R9
                SUB[M]  R3, 4*SB_RWORDS, R9
        ?Z      JMPR    sv_listen_long
                CALL    FS_READ
                TST     R1
        ?N      JMPR    sv_listen_long
                ADD     R9, R9, R1
                TST     R1
        ?!Z     JMPR    :-
                MOVE    R1, R8
                CALL    FS_CLOSE
                ADD     R1, R12, SB_RBUF  ; parsed
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R2, R9
                ADD     R3, R12, SB_KEY
                CALL    sk_parse
                MOVE    R8, R1
                ADD     R1, R12, SB_RBUF  ; the file cleared
                MOVE    R2, SB_RWORDS
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                MOVE[M] R1, R8
        ?!Z     JMPR    sv_listen_end
                MOVE    @SB_HANDLE[R12], R7
                MOVE    @SB_MAGIC[R12], SSH_MAGIC
                JMPR    sv_listen_end
sv_listen_long
                MOVE    R1, R8
                CALL    FS_CLOSE
sv_listen_bad
                MOVE    R1, MON_E_SSHKEY
sv_listen_end
                POP     R12
                POP     R9
                POP     R8
                POP     R7
                RET

; t_ssh_hostkey: entry 69. R1 a session block that ssh_listen filled, R2
; the word address of 8 words, each plain or in the word window. Writes
; the fingerprint of its host key, SHA-256 of the public key's blob, as
; ssh-keygen -l prints it in base64. R1 = 0, MON_E_TSIZE for a block out
; of its place, or MON_E_SSHKEY for a block that holds no key.
t_ssh_hostkey
                PUSH    R12
                PUSH    R2
                CALL    sv_block
                POP     R2
        ?Z      JMPR    :+
                MOVE    R1, MON_E_SSHKEY
                CMP     @SB_MAGIC[R12], SSH_MAGIC
        ?!Z     JMPR    :+
                MOVE    R1, R2
                CALL    t_waddr
                MOVE    R2, R1
                ADD     R1, R12, SB_KEY+8
                CALL    sk_fp
                CLR     R1
:
                POP     R12
                RET

; sv_block: R12 = the plain address of the session block at the word
; address R1, with Z clear, or R1 = MON_E_TSIZE, with Z set, for a block
; below PROGRAM, or past the first 64M words. Uses R1.
sv_block
                CALL    t_waddr
                MOVE    R12, R1
                CMP     R1, PROGRAM
        ?C      JMPR    :+
                ADD     R1, R1, SB_WORDS
                CMP     R1, 0x04000001
        ?C      JMPR    :++
:
                MOVE[M] R1, MON_E_TSIZE
                SUB[M]  R0, R0, R0      ; Z
                RET
:
                MOVE[M] R1, R12         ; Z clear, as the block is not at 0
                RET

; The host key's path, inside NICE, a character a word
sv_keypath
                .ASCII_L '/SSH/HOSTKEY'
