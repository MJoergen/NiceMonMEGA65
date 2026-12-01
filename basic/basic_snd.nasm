; BASIC's sound (issue #178, doc/BASIC.md, "Sound"): OPM, SOUND, and
; VOL, on the FM synthesizer of nice_cpu's DEVICES.md §12, a YM2151 with
; a FIFO of 64 writes.
;
; The tick. There are no interrupts, and the synthesizer has no timers,
; so BASIC ends a note itself. V_SON has a bit for each channel whose
; note has an end, and V_SEND the end, in the low word of the
; microsecond counter, TI; V_SNEXT is the earliest. run checks V_SON
; before each statement, and calls snd_tick when it is not 0, which
; compares the counter with V_SNEXT, and gives the key off to each note
; whose time is up. poll ticks too, so that SLEEP, LIST, and the waits
; of the network do, and key ticks while it waits for a key, in INPUT
; and the line editor. A long statement, such as LOAD, and a routine of
; SYS hold the tick, so a note then sounds longer. An end is at most
; 2^31 microseconds away, some 35 minutes, as the tick compares the low
; words.
;
; A channel plays a voice, which snd_load writes into it once, at its
; first note: V_SLOAD has a bit for each channel that has its voice.
; A voice is 26 words: FB and CON, for register 0x20 + c, PMS and AMS
; for 0x38 + c, and then for registers 0x40, 0x60, 0x80, 0xA0, 0xC0,
; and 0xE0 a word for each operator, M1, M2, C1, and C2, which are 8
; registers apart, so the 24 words go to 0x40 + c and every eighth
; register after it. VOL adds to the TL of the voice's carriers, the
; operators that the connection sums, and writes them again in each
; channel that has its voice.
;
; The resets. CTRL-C, an error that no TRAP takes, RUN, and NEW reset
; the synthesizer and the sample player with the two writes of
; DEVICES.md §12.1, so that no note goes on sounding, and forget the
; voices and the ends. A program that SYS ran, and the warm start, end
; with mon_restore or mon_exit, which reset the sound, so sys_status
; forgets them too. END and STOP leave the notes to their ends.

OPM_WRITE       .EQU    0xFFFFFF08      ; the synthesizer: a write of a register, its number in bits 15..8,
OPM_STATUS      .EQU    0xFFFFFF09      ; its status, 0x2151 in bits 31..16, and a write with bit 31 resets it
PCM_STATUS      .EQU    0xFFFFFF0C      ; the sample player's, a write with bit 31 resets it
OPM_ID          .EQU    0x2151          ; the synthesizer's bits 31..16
OPM_RESET       .EQU    0x80000000
OPM_KEY         .EQU    0x0800          ; the key's register, with the channel, and the operators for a key on
OPM_KEYON       .EQU    0x0878
FPU_DIV         .EQU    0x13            ; the FPU's commands: DIV,
FPU_ROUND       .EQU    0x24            ; ROUND,
FPU_LOG2        .EQU    0x49            ; and LOG2
V_SNEXT         .EQU    0xFFFFE911      ; for the sound: the earliest end of a note, in the low word of TI,
V_SON           .EQU    0xFFFFE912      ; the channels whose note has an end, a bit each,
V_VOL           .EQU    0xFFFFE913      ; VOL, 0 to 15,
V_SLOAD         .EQU    0xFFFFE914      ; the channels that have their voice, a bit each,
V_SEND          .EQU    0xFFFFE918      ; and the end of each channel's note, 8 words, to 0xFFFFE91F
SND_CHANNELS    .EQU    8
SND_A4          .EQU    56*64           ; A4, 440 Hz, in 64ths of a semitone from C#0's KC
SND_KCS         .EQU    8*12*64         ; the 64ths of a semitone of the 8 blocks
SND_MAXEND      .EQU    0x80000000      ; the microseconds of a note's end, less than this
VOICE_TL        .EQU    6               ; the TLs' words in a voice
VOICE_REGS      .EQU    24              ; the words of the operators' registers

; snd_check: back when the synthesizer is there, else the error No
; sound. Uses R1.
snd_check
                SHR     R1, @OPM_STATUS, 16
                CMP     R1, OPM_ID
        ?Z      RET
                MOVE    R1, S_NOSND
                JMP     err

; OPM R, V: V written to the register R of the synthesizer, each 0 to
; 255
st_opm
                CALL    snd_check
                CALL    snd_byte
                MOVE    R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    snd_byte
                MOVE    R11, R1
                CALL    stmt_end
                SHL     R10, R10, 8
                OR      @OPM_WRITE, R10, R11
                RET

; snd_byte: R1 a number at R8 of 0 to 255, else an Illegal quantity.
; Uses R1-R7 and R9.
snd_byte
                CALL    eval_word
                CMP     R1, 256
        ?!C     JMP     err_quant
                RET

; VOL N: the volume, 0, silent, to 15, the voices' own, in steps of 3 dB,
; in each channel that has its voice now and from now on
st_vol
                CALL    snd_check
                CALL    eval_word
                CMP     R1, 16
        ?!C     JMP     err_quant
                MOVE    R10, R1
                CALL    stmt_end
                MOVE    @V_VOL, R10
                CLR     R7
:
                ONE     R1
                SHL     R1, R1, R7
                AND[M]  R0, R1, @V_SLOAD
        ?Z      JMP     :+
                CALL    snd_voice
                CALL    snd_tl
:
                ADD     R7, R7, 1
                CMP     R7, SND_CHANNELS
        ?!Z     JMP     :--
                RET

; SOUND CH, F, D: F Hz on the channel CH, 0 to 7, for D seconds, and the
; statements go on at once; the tick ends the note. D 0 holds it. SOUND
; CH, 0 releases the channel, and SOUND alone every channel. F is from
; some 17.3 Hz, C#0, to some 4430 Hz, C8 and 63/64 of a semitone, in the
; 64ths of a semitone of KC and KF, and D up to 2147 seconds. R10 is the
; channel, R11 the note in 64ths of a semitone from C#0, and R12 the
; microseconds, or 0.
st_sound
                CALL    snd_check
                CALL    at_end
        ?Z      JMP     snd_all
                CALL    eval_word
                CMP     R1, SND_CHANNELS
        ?!C     JMP     err_quant
                MOVE    R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_num        ; F
                MOVE    R1, @FPU_STATUS
                AND[M]  R0, R1, FPU_NEGATIVE
        ?!Z     JMP     err_quant
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     JMP     snd_rel         ; SOUND CH, 0
                MOVE    @FPU_X_W, 440   ; 768 log2(F / 440), rounded,
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @FPU_CMD, FPU_LOG2
                MOVE    @FPU_X_W, 768
                MOVE    @FPU_CMD, FPU_MUL
                MOVE    @FPU_CMD, FPU_ROUND
                MOVE    @FPU_X_W, SND_A4  ; from C#0
                MOVE    @FPU_CMD, FPU_ADD
                CALL    x_word
                CMP     R1, SND_KCS
        ?!C     JMP     err_quant
                MOVE    R11, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_num        ; D
                CLR     R12
                MOVE    R1, @FPU_STATUS
                AND[M]  R0, R1, FPU_NEGATIVE
        ?!Z     JMP     err_quant
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     JMP     :+              ; 0 holds the note
                MOVE    @FPU_X_W, 1000000
                MOVE    @FPU_CMD, FPU_MUL
                MOVE    @FPU_CMD, FPU_FTOI
                MOVE    R12, @FPU_X_LO
                TST     @FPU_X_HI
        ?!Z     JMP     err_quant
                CMP     R12, SND_MAXEND
        ?!C     JMP     err_quant
                TST     R12
        ?Z      ONE     R12             ; less than a microsecond, but not 0
:
                MOVE    @FPU_CMD, FPU_DROP
                CALL    stmt_end
; snd_play: the note R11 on the channel R10 for R12 microseconds, or
; held for 0. The key off first, so that the note starts again. Uses
; R1-R7.
snd_play
                MOVE    R7, R10
                OR      @OPM_WRITE, R7, OPM_KEY
                ONE     R1
                SHL     R1, R1, R7
                AND[M]  R0, R1, @V_SLOAD
        ?!Z     JMP     :+
                CALL    snd_voice
                CALL    snd_load
:
                CLR     R2              ; the block,
:
                CMP     R11, 768
        ?C      JMP     :+
                SUB     R11, R11, 768
                ADD     R2, R2, 1
                JMP     :-
:
                SHR     R3, R11, 6      ; the semitone, 0 for C# to 11 for C,
                MOVE    R4, R3          ; whose note is R3 + R3 / 3
                CMP     R3, 3
        ?!C     ADD     R4, R4, 1
                CMP     R3, 6
        ?!C     ADD     R4, R4, 1
                CMP     R3, 9
        ?!C     ADD     R4, R4, 1
                SHL     R2, R2, 4       ; KC
                OR      R2, R2, R4
                ADD     R1, R7, 0x28
                SHL     R1, R1, 8
                OR      @OPM_WRITE, R1, R2
                AND     R2, R11, 63     ; KF, in bits 7..2
                SHL     R2, R2, 2
                ADD     R1, R7, 0x30
                SHL     R1, R1, 8
                OR      @OPM_WRITE, R1, R2
                OR      @OPM_WRITE, R7, OPM_KEYON
                ONE     R1
                SHL     R1, R1, R7
                NOT     R2, R1
                AND     @V_SON, @V_SON, R2
                TST     R12
        ?Z      RET                     ; held
                ADD     R2, R12, @TIME_LO
                MOVE    @V_SEND[R7], R2
                TST     @V_SON
        ?Z      JMP     :+              ; the only end
                SUB[M]  R3, R2, @V_SNEXT
        ?!N     JMP     :++             ; not the earliest
:
                MOVE    @V_SNEXT, R2
:
                OR      @V_SON, @V_SON, R1
                RET

; snd_rel: SOUND CH, 0, the key off of the channel R10
snd_rel
                MOVE    @FPU_CMD, FPU_DROP
                CALL    stmt_end
                MOVE    R3, R10
                JMP     snd_off         ; which returns to run_next

; snd_all: SOUND alone, the key off of every channel
snd_all
                CALL    stmt_end
                CLR     R3
:
                CALL    snd_off
                ADD     R3, R3, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     :-
                RET

; snd_off: the key off of the channel R3, whose note then has no end.
; Uses R1 and R2.
snd_off
                OR      @OPM_WRITE, R3, OPM_KEY
                ONE     R1
                SHL     R1, R1, R3
                NOT     R1, R1
                AND     @V_SON, @V_SON, R1
                RET

; snd_tick: when the counter has reached V_SNEXT, the key off of each
; note whose end it has reached, and V_SNEXT the earliest end of the
; others. R3 is the channel, R6 its bit, and R4 the microseconds to the
; earliest end. Uses R1-R6.
snd_tick
                MOVE    R1, @TIME_LO
                SUB[M]  R2, R1, @V_SNEXT
        ?N      RET                     ; not yet
                MOVE    R4, 0x7FFFFFFF
                CLR     R3
                ONE     R6
snd_tch
                AND[M]  R0, R6, @V_SON
        ?Z      JMP     :++
                SUB[M]  R2, @V_SEND[R3], R1
        ?N      JMP     :+
        ?Z      JMP     :+
                CMP     R2, R4
        ?C      MOVE    R4, R2
                JMP     :++
:
                OR      @OPM_WRITE, R3, OPM_KEY
                NOT     R2, R6
                AND     @V_SON, @V_SON, R2
:
                ADD     R3, R3, 1
                SHL     R6, R6, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     snd_tch
                ADD     @V_SNEXT, R1, R4
                RET

; key_con: con_key for key, with the flags R1; while it waits for a key
; and a note has its end, the tick between polls with no wait. Uses
; R1-R6.
key_con
                AND[M]  R0, R1, 1
        ?Z      JMP     CON_KEY         ; no wait
:
                TST     @V_SON
        ?Z      JMP     CON_KEY         ; no end: con_key waits
                PUSH    R1
                AND     R1, R1, 0xFFFFFFFE
                CALL    CON_KEY
                TST     R1
        ?!N     JMP     :+              ; a key
                CALL    snd_tick
                POP     R1
                JMP     :-
:
                POP     R2
                RET

; snd_voice: R6 the voice of the channel R7, the plain tone until the
; instruments of stage 2 (issue #178)
snd_voice
                MOVE    R6, SND_TONE
                RET

; snd_load: the voice R6 written into the channel R7, which then has it,
; and the TLs of its carriers with VOL. Uses R1-R6.
snd_load
                ONE     R1
                SHL     R1, R1, R7
                OR      @V_SLOAD, @V_SLOAD, R1
                OR      R1, @R6, 0xC0   ; L and R, FB and CON
                ADD     R2, R7, 0x20
                SHL     R2, R2, 8
                OR      @OPM_WRITE, R2, R1
                ADD     R2, R7, 0x38    ; PMS and AMS
                SHL     R2, R2, 8
                OR      @OPM_WRITE, R2, @1[R6]
                ADD     R3, R7, 0x40    ; the operators' registers
                ADD     R4, R6, 2
                MOVE    R5, VOICE_REGS
:
                SHL     R2, R3, 8
                OR      @OPM_WRITE, R2, @R4++
                ADD     R3, R3, 8
                SUB[M]  R5, R5, 1
        ?!Z     JMP     :-
; snd_tl: the TLs of the carriers of the voice R6 in the channel R7, with
; VOL: (15 - VOL) * 4 added, 3 dB a step, and up to 127, silence, which
; is the TL of VOL 0. R2 has a bit for each carrier, M1 in bit 0, M2,
; C1, and C2, R3 the register, R4 what VOL adds, and R5 the TL's word.
; Uses R1-R6.
snd_tl
                AND     R1, @R6, 7      ; CON
                MOVE    R2, @SND_CARRIERS[R1]
                MOVE    R4, 15
                SUB     R4, R4, @V_VOL
                SHL     R4, R4, 2
                TST     @V_VOL
        ?Z      MOVE    R4, 127
                ADD     R3, R7, 0x60
                ADD     R5, R6, VOICE_TL
:
                AND[M]  R0, R2, 1
        ?Z      JMP     :+
                ADD     R1, @R5, R4
                CMP     R1, 128
        ?!C     MOVE    R1, 127
                SHL     R6, R3, 8
                OR      @OPM_WRITE, R6, R1
:
                ADD     R3, R3, 8
                MOVE    R5++, R5
                SHR[M]  R2, R2, 1
        ?!Z     JMP     :--
                RET

; The carriers of each connection, CON 0 to 7 (DEVICES.md §12.2), M1 in
; bit 0, M2 in bit 1, C1 in bit 2, and C2 in bit 3
SND_CARRIERS
                .DAT    8, 8, 8, 8, 12, 14, 14, 15

; The plain tone: C2 alone, a sine of the note's frequency, at its full
; level at once, held while the key is on, and released in some 0.15
; seconds, RR 10
SND_TONE
                .DAT    7, 0            ; CON 7, and no LFO
                .DAT    1, 1, 1, 1      ; MUL 1
                .DAT    127, 127, 127, 0  ; TL: C2 alone
                .DAT    0, 0, 0, 31     ; AR
                .DAT    0, 0, 0, 0      ; D1R
                .DAT    0, 0, 0, 0      ; D2R
                .DAT    15, 15, 15, 10  ; RR

; snd_reset: the synthesizer and the sample player reset, silent, and
; snd_forget. snd_forget: no channel with its voice, and no note with an
; end, after a reset.
snd_reset
                MOVE    @OPM_STATUS, OPM_RESET
                MOVE    @PCM_STATUS, OPM_RESET
snd_forget
                CLR     @V_SON
                CLR     @V_SLOAD
                RET

S_NOSND         .ASCII_B 'No sound'
                .DAT    0
