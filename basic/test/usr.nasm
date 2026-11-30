; The routines that test/usr.bas calls with USR (issue #179), joined to
; the ROM at 0x18000, above the HIMEM that the test sets. Each is a C
; function of nice_cpu's ABI.md, with its words in R1 to R4 and its
; result in R1, but u_dirty, which breaks the rules on purpose.

FPU_X_W         .EQU    0xFFFFFF8B      ; the FPU: X as a signed word, a write pushes
FPU_CMD         .EQU    0xFFFFFF8C      ; a command
FPU_DROP        .EQU    0x03            ; the commands: DROP,
FPU_ADD         .EQU    0x10            ; ADD,
FPU_DIV         .EQU    0x13            ; and DIV
FPU_DEPTH       .EQU    16              ; the values of the FPU's stack

                .ORG    0x18000
; 0x18000: R1 + R2
u_add
                ADD     R1, R1, R2
                RET

                .ORG    0x18010
; 0x18010: R1 times 16, on all 16 values of the FPU's stack
u_fpu
                MOVE    R2, FPU_DEPTH
:
                MOVE    @FPU_X_W, R1
                SUB[M]  R2, R2, 1
        ?!Z     JMP     :-
                MOVE    R2, FPU_DEPTH-1
:
                MOVE    @FPU_CMD, FPU_ADD
                SUB[M]  R2, R2, 1
        ?!Z     JMP     :-
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                RET

                .ORG    0x18030
; 0x18030: -1
u_neg
                MOVE    R1, -1
                RET

                .ORG    0x18038
; 0x18038: 0x80000000, the least word
u_min
                MOVE    R1, 0x80000000
                RET

                .ORG    0x18040
; 0x18040: R4, after it wrote over R5 to R12, set F1, F0, and U of the
; SR, and left two values on the FPU's stack, one a division by 0, as no
; routine of ABI.md may
u_dirty
                MOVE    R5, -1
                MOVE    R6, -1
                MOVE    R7, -1
                MOVE    R8, -1
                MOVE    R9, -1
                MOVE    R10, -1
                MOVE    R11, -1
                MOVE    R12, -1
                MOVE    R14, -1
                MOVE    @FPU_X_W, 1
                MOVE    @FPU_X_W, 0
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @FPU_X_W, 7
                MOVE    R1, R4
                RET

; 0x18080: a word of 0, no routine
