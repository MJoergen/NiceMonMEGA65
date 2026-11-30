; The test of the FPU at a program's end (issue #141), of the screen's
; mode word (issue #144), and of the sound (issue #176), which the
; Makefile runs as fpu. Each run stores
; FPU_STATUS at FPUT_STATUS + n, the mode word at FPUT_MODE + n, and the
; sample player's status and rate at FPUT_PCM + 2n and 2n + 1, as
; it starts,
; where n is the number of the run, from FPUT_RUNS, which no cold start
; clears, and leaves 10 values and the four flags on the FPU as it ends,
; and selects the chunky mode, and leaves 5 samples in the player's FIFO,
; which a rate of 0 keeps there, so the status of the next run, 0x00080000,
; that of an empty FPU, its mode word, 0, and the player's status,
; 0x10000000, empty, and rate, 0, show that the monitor cleared them. A run of an even number returns to SYS
; with RET, and one of an odd number leaves through entry 1, mon_exit,
; each with its number as the status. fput_reset, at FPUT_RESET, which
; SYS runs too, leaves the values, the flags, and the mode as well, and
; jumps to entry 0, mon_reset, the cold start, after which the next run
; finds them cleared again.
;
; Each run also stores ROM_HIDE at FPUT_HIDE + n as it starts, and a run
; that leaves through mon_exit, and fput_reset, hide BASIC's part of the
; ROM, so the next run's 0 shows that the monitor showed it again (issue
; #177). A run that returns with RET leaves it shown, as it returns into
; BASIC. niceemu has no ROM, and keeps the word as memory.

                .ORG    0x8000
FPUT_RUNS       .EQU    0x9100
FPUT_STATUS     .EQU    0x9101
FPUT_MODE       .EQU    0x9111
FPUT_PCM        .EQU    0x9121
FPUT_HIDE       .EQU    0x9131
FPUT_RESET      .EQU    0x8100
MON_RESET       .EQU    0x00
MON_EXIT        .EQU    0x02
FPU_X_W         .EQU    0xFFFFFF8B
FPU_STATUS      .EQU    0xFFFFFF8D
SCR_MODE        .EQU    0xFFFFFF87
PCM_DATA        .EQU    0xFFFFFF0A
PCM_RATE        .EQU    0xFFFFFF0B
PCM_STATUS      .EQU    0xFFFFFF0C
ROM_HIDE        .EQU    0xFFFFFF9D

fput_main
                MOVE    R2, @FPUT_RUNS
                MOVE    @FPUT_STATUS[R2], @FPU_STATUS
                MOVE    @FPUT_MODE[R2], @SCR_MODE
                ADD     R1, R2, R2
                MOVE    @FPUT_PCM[R1], @PCM_STATUS
                MOVE    @FPUT_PCM+1[R1], @PCM_RATE
                MOVE    @FPUT_HIDE[R2], @ROM_HIDE
                ADD     @FPUT_RUNS, R2, 1
                CALL    fput_fill
                MOVE    R1, R2          ; the status
                AND[M]  R0, R2, 1
        ?Z      RET
                MOVE    @ROM_HIDE, 1    ; BASIC's part hidden, which mon_exit shows
                JMP     MON_EXIT

; Pushes 10 values, more than the 8 of a routine (nice_cpu's DEVICES.md
; §11.5), sets the four flags, selects the chunky mode, and puts 5
; samples into the stopped player. Uses R1.
fput_fill
                MOVE    R1, 10
:               MOVE    @FPU_X_W, R1
                DEC[M]  R1, R1
        ?!Z     JMP     :-
                MOVE    @FPU_STATUS, 0x0F00
                MOVE    @SCR_MODE, 1
                MOVE    R1, 5
:               MOVE    @PCM_DATA, R1
                DEC[M]  R1, R1
        ?!Z     JMP     :-
                RET

                .ORG    FPUT_RESET
fput_reset
                CALL    fput_fill
                MOVE    @ROM_HIDE, 1
                JMP     MON_RESET
