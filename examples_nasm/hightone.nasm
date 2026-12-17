; HIGHTONE.BIN: a test by ear of the rate of the sample player near the
; outputs' own (issue #181), a program at 0x40000 for the monitor: LOAD
; "HIGHTONE.BIN" and SYS 0x40000, or nicemon.py load --monitor. It plays
; three sines on the sample player at 48000 samples a second, two
; seconds each, the same on both channels: 4 kHz, 8 kHz, and 12 kHz.
; Each should sound as a clean tone. An output that took a held sample
; at its own rate, as the R6's DAC at 48828 Hz did before #181, would
; repeat a sample now and then, and add tones that rise and fall beside
; it. It returns 0 with RET, and the monitor silences the sound then.
;
; A write to a full FIFO waits, so the program never polls while it
; plays.
;
; Uses R1-R7.

OPM_STATUS      .EQU    0xFFFFFF09
PCM_DATA        .EQU    0xFFFFFF0A
PCM_RATE        .EQU    0xFFFFFF0B
PCM_STATUS      .EQU    0xFFFFFF0C

RATE            .EQU    48000
TONE_SAMPLES    .EQU    96000           ; two seconds at 48000 Hz

                .ORG    0x40000
hightone
                MOVE    R1, @OPM_STATUS
                SHR     R1, R1, 16
                CMP     R1, 0x2151
        ?!Z     RET                     ; no sound: nothing to play
                MOVE    R1, @PCM_STATUS
                TST     R1
        ?Z      RET                     ; no sample player
                MOVE    @PCM_STATUS, 0x80000000  ; empty, stopped
                MOVE    R1, PCM_DATA

                MOVE    R2, sine_4k
                MOVE    R7, 12
                CALL    tone
                MOVE    R2, sine_8k
                MOVE    R7, 6
                CALL    tone
                MOVE    R2, sine_12k
                MOVE    R7, 4
                CALL    tone

:               MOVE    R3, @PCM_STATUS ; wait until it has played them
                AND[M]  R0, R3, 0x1FFF
        ?!Z     JMP     :-
                MOVE    @PCM_RATE, 0
                MOVE    R1, 0
                RET

; Writes two seconds of the period of R7 samples at R2 to PCM_DATA, R1,
; and starts the player once the FIFO is a quarter full. Uses R3-R6.
tone
                MOVE    R5, TONE_SAMPLES
                MOVE    R6, 0           ; the sample within the period
:               ADD     R4, R2, R6
                MOVE    R3, @R4
                MOVE    @R1, R3         ; waits while the FIFO is full
                ADD     R6, R6, 1
                CMP     R6, R7
        ?Z      MOVE    R6, 0
                CMP     R5, TONE_SAMPLES-1024
        ?Z      MOVE    @PCM_RATE, RATE ; a quarter filled: start
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                RET

; A period of each sine, 8192 at its peak, left in the high half
sine_4k         .DAT    0x00000000, 0x10001000, 0x1BB61BB6, 0x20002000
                .DAT    0x1BB61BB6, 0x10001000, 0x00000000, 0xF000F000
                .DAT    0xE44AE44A, 0xE000E000, 0xE44AE44A, 0xF000F000
sine_8k         .DAT    0x00000000, 0x1BB61BB6, 0x1BB61BB6, 0x00000000
                .DAT    0xE44AE44A, 0xE44AE44A
sine_12k        .DAT    0x00000000, 0x20002000, 0x00000000, 0xE000E000
