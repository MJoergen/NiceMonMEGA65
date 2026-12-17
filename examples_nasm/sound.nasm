; SOUND.BIN: a test of the sound by ear (issue #176), a program at 0x40000
; for the monitor: LOAD "SOUND.BIN" and SYS 0x40000, or nicemon.py load
; --monitor. It plays a scale on the synthesizer, C4 to C5, a note each
; 0.4 seconds, with the note of nice_cpu's DEVICES.md §12.5, and then,
; where there is a sample player, a tone of 500 Hz for one second, a
; square wave of 16 samples at 8000 samples a second, quieter on the
; right than on the left. It returns 0 with RET, and the monitor
; silences the sound then.
;
; The synthesizer's channel 0 has C2 alone, at once at its full level,
; and falls silent within 7 ms of a key off. The notes of KC are those
; of §12.2: C4 is the block 3 and the note 14, as the block of a C is that
; of the C# below it. A write to a full FIFO waits, so the program never
; polls; it waits for the time with the microsecond counter.
;
; Uses R1-R6.

OPM_WRITE       .EQU    0xFFFFFF08
OPM_STATUS      .EQU    0xFFFFFF09
PCM_DATA        .EQU    0xFFFFFF0A
PCM_RATE        .EQU    0xFFFFFF0B
PCM_STATUS      .EQU    0xFFFFFF0C
TIME_LO         .EQU    0xFFFFFF44      ; the microsecond counter

NOTE_US         .EQU    350000          ; a note
GAP_US          .EQU    50000           ; the silence after it
TONE_SAMPLES    .EQU    8000            ; a second at 8000 Hz
HIGH            .EQU    0x20000800      ; left 0x2000, right 0x0800
LOW             .EQU    0xE000F800      ; their negatives

                .ORG    0x40000
sound
                MOVE    R1, @OPM_STATUS
                SHR     R1, R1, 16
                CMP     R1, 0x2151
        ?!Z     RET                     ; no sound: nothing to play

                MOVE    R1, OPM_WRITE
                MOVE    @R1, 0x20C7     ; L, R, CON 7
                MOVE    @R1, 0x607F     ; TL of M1, M2, C1: silent
                MOVE    @R1, 0x687F
                MOVE    @R1, 0x707F
                MOVE    @R1, 0x5801     ; MUL of C2: 1
                MOVE    @R1, 0x981F     ; AR of C2: 31
                MOVE    @R1, 0xF80F     ; RR of C2: 15

                MOVE    R2, scale
:               MOVE    R3, @R2++       ; the note's KC, or 0 at the end
                TST     R3
        ?Z      JMP     tone
                OR      @R1, R3, 0x2800 ; KC of channel 0
                MOVE    @R1, 0x0878     ; key on, channel 0
                MOVE    R4, NOTE_US
                CALL    delay
                MOVE    @R1, 0x0800     ; key off
                MOVE    R4, GAP_US
                CALL    delay
                JMP     :-

tone
                MOVE    R1, @PCM_STATUS
                TST     R1
        ?Z      RET                     ; no sample player
                MOVE    @PCM_STATUS, 0x80000000  ; empty, stopped
                MOVE    R1, PCM_DATA
                MOVE    R5, TONE_SAMPLES
                MOVE    R6, 0           ; the sample within the period
:               AND[M]  R0, R6, 8       ; the first half of the period
                MOVE    R3, LOW
        ?Z      MOVE    R3, HIGH
                MOVE    @R1, R3         ; waits while the FIFO is full
                ADD     R6, R6, 1
                AND     R6, R6, 15
                CMP     R5, TONE_SAMPLES-1024
        ?Z      MOVE    @PCM_RATE, 8000 ; a quarter filled: start
                DEC[M]  R5, R5
        ?!Z     JMP     :-
:               MOVE    R3, @PCM_STATUS ; wait until it has played them
                AND[M]  R0, R3, 0x1FFF
        ?!Z     JMP     :-
                MOVE    @PCM_RATE, 0
                MOVE    R1, 0
                RET

; Waits R4 microseconds. Uses R5 and R6.
delay
                MOVE    R5, @TIME_LO
:               MOVE    R6, @TIME_LO
                SUB     R6, R6, R5
                CMP     R6, R4
        ?C      JMP     :-
                RET

; KC of C4, D4, E4, F4, G4, A4, B4, and C5, and 0
scale           .DAT    0x3E, 0x41, 0x44, 0x45, 0x48, 0x4A, 0x4D, 0x4E, 0
