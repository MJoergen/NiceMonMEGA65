; The names and the routines that the parts of the TLS image share
; (doc/TLS.md): the MPU's registers, and the conversion of the word
; addresses that the entries take.

MPU_A           .EQU    0xFFFFFF20      ; the MPU (nice_cpu's DEVICES.md §2)
MPU_B           .EQU    0xFFFFFF21
MPU_UMUL_LO     .EQU    0xFFFFFF24
MPU_UMUL_HI     .EQU    0xFFFFFF25

; t_waddr: R1 = the plain address of the word address R1, which is plain,
; or one in the word window, 0x10000000 + 4 W, of the word W (nice_cpu's
; DEVICES.md §9), as the monitor's net_waddr takes it. Uses R1.
t_waddr
                PUSH    R2
                SHR     R2, R1, 28
                CMP     R2, 1
                POP     R2
        ?!Z     RET
                SHR     R1, R1, 2
                AND     R1, R1, 0x03FFFFFF
                RET
