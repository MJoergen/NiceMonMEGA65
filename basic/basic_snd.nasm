; BASIC's sound (issue #178, doc/BASIC.md, "Sound"): OPM, SOUND, VOL,
; ENVELOPE, and INSTRUMENT, on the FM synthesizer of nice_cpu's
; DEVICES.md §12, a YM2151 with a FIFO of 64 writes.
;
; The tick. There are no interrupts, and the synthesizer has no timers,
; so BASIC ends a note itself. V_SON has a bit for each channel whose
; note has an end, and V_SEND the end, in the low word of the
; microsecond counter, TI; V_SNEXT is the earliest. run checks V_SON
; before each statement, and calls snd_tick when it is not 0, which
; compares the counter with V_SNEXT, and gives the key off to each note
; whose time is up. poll_tick ticks too, so that SLEEP, LIST, and the waits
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
; The instruments. SOUND plays the plain tone, SND_TONE, or with its
; fourth number one of the 20 instruments, whose voices SND_VOICES has:
; 0 to 9 in the ROM, 10 to 15, the program's, at V_INST, which
; ENVELOPE and INSTRUMENT change, and the cold start and NEW set to the
; plain tone, and 16 to 19, the ROM's effects (issue #195). A voice with
; SND_NOISE in its first word turns on the chip's noise when it is loaded
; into channel 7, whose C2 then sounds noise, and any other voice there
; turns it off. V_SVOICE has the voice of each channel. A note with
; another voice loads it, and ENVELOPE and INSTRUMENT take the voice
; from each channel that has the instrument, so that its next note
; loads it again.
;
; The resets. CTRL-C, an error that no TRAP takes, RUN, and NEW reset
; the synthesizer and the sample player with the two writes of
; DEVICES.md §12.1, so that no note goes on sounding, and forget the
; voices and the ends. A program that SYS ran, and the warm start, end
; with mon_restore or mon_exit, which reset the sound, so sys_status
; forgets them too. END and STOP leave the notes to their ends.

OPM_WRITE       .EQU    0xFFFFFF08      ; the synthesizer: a write of a register, its number in bits 15..8,
OPM_STATUS      .EQU    0xFFFFFF09      ; its status, 0x2151 in bits 31..16, and a write with bit 31 resets it
PCM_DATA        .EQU    0xFFFFFF0A      ; the sample player's FIFO,
PCM_RATE        .EQU    0xFFFFFF0B      ; its rate in Hz,
PCM_STATUS      .EQU    0xFFFFFF0C      ; and its status, a write with bit 31 resets it
PCM_COUNT       .EQU    0x1FFF          ; the status's samples in the FIFO,
PCM_DEPTH       .EQU    4096            ; of at most 4096
PCM_MIN         .EQU    1000            ; the rates of SAMPLE
PCM_MAX         .EQU    48000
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
V_SLOAD         .EQU    0xFFFFE0C7      ; the channels that have their voice, a bit each,
V_SEND          .EQU    0xFFFFE918      ; and the end of each channel's note, 8 words, to 0xFFFFE91F
V_SVOICE        .EQU    0xFFFFE000      ; the voice of each channel, 8 words,
V_INST          .EQU    0xFFFFE008      ; the voices of the instruments 10 to 15, 6 of VOICE words,
V_VOICE         .EQU    0xFFFFE0A4      ; and the voice that INSTRUMENT makes, VOICE words, to 0xFFFFE0BD
V_PON           .EQU    0xFFFFE0C0      ; for PLAY: the voices with music, a bit each,
V_PWAIT         .EQU    0xFFFFE0C1      ; those that wait at an M for the others,
V_UNIT          .EQU    0xFFFFE0C2      ; the microseconds of a 32nd of a whole note, from TEMPO,
V_PCH           .EQU    0xFFFFE0C3      ; the voice that PLAY's notes go to,
V_PACC          .EQU    0xFFFFE0C4      ; the sharp, 1, or the flat, -1, of its next note,
V_PDOT          .EQU    0xFFFFE0C5      ; and 1 when its next note or rest is dotted,
V_PNOTE         .EQU    0xFFFFE0C6      ; the voices with a note or a rest since their loop's start, a bit each,
V_PLOOP         .EQU    0xFFFFE0F8      ; and the index in each voice's queue where an L goes back to, 8 words
V_SVOL          .EQU    0xFFFFE0C8      ; the volume of each channel, U, 0 to 15, 8 words,
V_PHEAD         .EQU    0xFFFFE0D0      ; each voice's next event in its queue, 8 words,
V_PTAIL         .EQU    0xFFFFE0D8      ; where its next event goes, 8 words,
V_POCT          .EQU    0xFFFFE0E0      ; its octave, 8 words,
V_PLEN          .EQU    0xFFFFE0E8      ; the length of its notes, in 32nds of a whole note, 8 words,
V_SADDR         .EQU    0xFFFFE0F0      ; for SAMPLE: the next word to play,
V_SLEFT         .EQU    0xFFFFE0F1      ; the words left after it,
V_SMODE         .EQU    0xFFFFE0F2      ; the format, 0 to 2, so 1 << M samples a word, or 3 for a WAV file,
V_WHAND         .EQU    0xFFFFE0F3      ; whose handle,
V_WFMT          .EQU    0xFFFFE0F4      ; format, 0 to 3: 2 for 16 bits, and 1 for stereo,
V_WRATE         .EQU    0xFFFFE0F5      ; and rate these are, with its samples left in V_SLEFT
V_WBUF          .EQU    0xFFFFE500      ; the bytes read from a WAV file, WBUF_SIZE words, to 0xFFFFE6FF
WBUF_SIZE       .EQU    512
SMP_WAV         .EQU    3               ; V_SMODE of a WAV file
WAV_RIFF        .EQU    0x46464952      ; the ids of a WAV file's chunks, as words of 4 bytes
WAV_WAVE        .EQU    0x45564157
WAV_FMT         .EQU    0x20746D66
WAV_DATA        .EQU    0x61746164
V_PQ            .EQU    0xFFFFE100      ; and the queues, PQ_SIZE words each, to 0xFFFFE4FF
PQ_SIZE         .EQU    128
EV_REST         .EQU    0x10000         ; the kinds of an event, in bits 18..16, 0 for a note,
EV_INST         .EQU    0x20000         ; with the value in bits 15..8 and the length in 7..0
EV_VOL          .EQU    0x30000
EV_SYNC         .EQU    0x40000
EV_LOOP         .EQU    0x50000         ; L, with the queue's index of the loop's start as its value
PLAY_LAG        .EQU    20000           ; the microseconds that a voice may lag before it starts from now
TEMPO_UNIT      .EQU    600625          ; a 32nd of a whole note's microseconds at TEMPO 1, 19.22 s / 32
SND_CHANNELS    .EQU    8
SND_FEED        .EQU    0x100           ; in V_SON: SAMPLE has words left, which the tick feeds
T_RSAMPLE       .EQU    K_FN*K+0x400001  ; RSAMPLE's token
SND_INSTS       .EQU    20              ; the instruments,
SND_ROM         .EQU    10              ; of which the first 10 are in the ROM,
SND_PROGS       .EQU    16              ; 10 to 15 the program's, and 16 to 19 the ROM's effects
SND_NOISE       .EQU    0x8000          ; in a voice's first word: the noise of channel 7, NFRQ in bits 12..8
OPM_NOISE       .EQU    0x0F00          ; the register of the noise, NE and NFRQ
SND_VALUES      .EQU    46              ; the values of an instrument for INSTRUMENT
VOICE           .EQU    26              ; the words of a voice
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
                MOVE    R6, SND_TONE    ; I, or the plain tone
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                MOVE    R1, SND_INSTS
                CALL    snd_upto
                MOVE    R6, @SND_VOICES[R1]
:
                CALL    stmt_end
                CALL    snd_mine
                CMP     @V_SVOL[R10], 15
        ?!Z     JMP     :+              ; a U of PLAY's: to load at the full volume
                CMP     R6, @V_SVOICE[R10]
        ?Z      JMP     snd_play        ; the channel has the voice
:
                MOVE    @V_SVOL[R10], 15
                MOVE    @V_SVOICE[R10], R6
                ONE     R1
                SHL     R1, R1, R10
                NOT     R1, R1
                AND     @V_SLOAD, @V_SLOAD, R1  ; to load
; snd_play: the note R11 on the channel R10 for R12 microseconds, or
; held for 0. Uses R1-R7 and R12.
snd_play
                CALL    snd_key
                TST     R12
        ?Z      RET                     ; held
                ADD     R12, R12, @TIME_LO
; snd_end: the end R12, in the low word of TI, of the note of the channel
; R10. Uses R1 and R3.
snd_end
                MOVE    @V_SEND[R10], R12
                ONE     R1
                SHL     R1, R1, R10
                TST     @V_SON
        ?Z      JMP     :+              ; the only end
                SUB[M]  R3, R12, @V_SNEXT
        ?!N     JMP     :++             ; not the earliest
:
                MOVE    @V_SNEXT, R12
:
                OR      @V_SON, @V_SON, R1
                RET

; snd_key: the note R11 on the channel R10, which then has no end. The
; key off first, so that the note starts again. Uses R1-R7.
snd_key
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
                NOT     R1, R1
                AND     @V_SON, @V_SON, R1
                RET

; snd_rel: SOUND CH, 0, the key off of the channel R10
snd_rel
                MOVE    @FPU_CMD, FPU_DROP
                CALL    stmt_end
                CALL    snd_mine
                MOVE    R3, R10
                JMP     snd_off         ; which returns to run_next

; snd_mine: the channel R10 out of PLAY's music, so that a SOUND on it
; plays alone, and the voices that waited for it at an M go on. Keeps
; R6, R8, and R10-R12, and changes R7 and R9.
snd_mine
                ONE     R1
                SHL     R1, R1, R10
                AND[M]  R0, R1, @V_PON
        ?Z      RET
                NOT     R1, R1
                AND     @V_PON, @V_PON, R1
                AND     @V_PWAIT, @V_PWAIT, R1
                MOVE    @V_PHEAD[R10], @V_PTAIL[R10]
                PUSH    R6
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    snd_sync
                POP     R12
                POP     R11
                POP     R10
                POP     R6
                RET

; snd_all: SOUND alone, the key off of every channel, and no music;
; play_stop: PLAY alone, the same
snd_all
play_stop
                CALL    stmt_end
                CLR     @V_PON
                CLR     @V_PWAIT
                CLR     R3
:
                CALL    snd_off
                MOVE    @V_PHEAD[R3], @V_PTAIL[R3]  ; an empty queue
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

; snd_tick: SAMPLE's next words into the player's FIFO, and when the
; counter has reached V_SNEXT, each note or rest
; whose end it has reached ends: a SOUND's with the key off, and the
; event of a voice of PLAY with the voice's next event, from the end, or
; from now when the voice lags more than PLAY_LAG. Then the voices that
; wait at an M go on when all wait, and V_SNEXT is the earliest end. R3
; is the channel, R6 its bit, and R4 the microseconds to the earliest
; end. Uses R1-R6, and keeps the others.
snd_tick
                AND[M]  R0, @V_SON, SND_FEED
        ?!Z     CALL    snd_feed        ; SAMPLE's words
                MOVE    R1, @TIME_LO
                SUB[M]  R2, R1, @V_SNEXT
        ?N      RET                     ; not yet
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CLR     R3
snd_tch
                ONE     R6
                SHL     R6, R6, R3
                AND[M]  R0, R6, @V_SON
        ?Z      JMP     :+++
                MOVE    R1, @TIME_LO
                SUB[M]  R2, @V_SEND[R3], R1
        ?N      JMP     :+
        ?!Z     JMP     :+++            ; not yet
:
                AND[M]  R0, R6, @V_PON
        ?!Z     JMP     :+
                CALL    snd_off         ; a SOUND's note
                JMP     :++
:
                MOVE    R12, @V_SEND[R3]  ; PLAY's next event, from the end,
                SUB     R2, R1, R12
                CMP     R2, PLAY_LAG
        ?!C     MOVE    R12, R1         ; or from now
                PUSH    R3
                CALL    snd_next
                POP     R3
:
                ADD     R3, R3, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     snd_tch
                CALL    snd_sync
                MOVE    R1, @TIME_LO    ; the earliest end
                MOVE    R4, 0x7FFFFFFF
                CLR     R3
                ONE     R6
:
                AND[M]  R0, R6, @V_SON
        ?Z      JMP     :+
                SUB[M]  R2, @V_SEND[R3], R1
        ?N      CLR     R2              ; already
                CMP     R2, R4
        ?C      MOVE    R4, R2
:
                ADD     R3, R3, 1
                SHL     R6, R6, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     :--
                ADD     @V_SNEXT, R1, R4
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; snd_next: the next events of the voice R3 of PLAY, from the time R12:
; an instrument, a volume, and an L at once, and then a note or a rest,
; whose end the tick waits for, or an M, after which the voice waits, or
; none, and the voice ends. An L that is the last event goes back to the
; start of its loop. R9 is the voice's bit. Uses R1-R7 and R9-R12.
snd_next
                ONE     R9
                SHL     R9, R9, R3
snd_nx
                MOVE    R4, @V_PHEAD[R3]
                CMP     R4, @V_PTAIL[R3]
        ?!Z     JMP     :+
                CALL    snd_off         ; the end of its music
                NOT     R1, R9
                AND     @V_PON, @V_PON, R1
                RET
:
                SHL     R5, R3, 7       ; the event,
                ADD     R5, R5, R4
                MOVE    R5, @V_PQ[R5]
                ADD     R4, R4, 1
                AND     @V_PHEAD[R3], R4, PQ_SIZE-1
                SHR     R1, R5, 16      ; its kind,
                SHR     R2, R5, 8
                AND     R2, R2, 0xFF    ; its value,
                AND     R5, R5, 0xFF    ; and its length
                CMP     R1, 2
        ?Z      JMP     snd_ninst
                CMP     R1, 3
        ?Z      JMP     snd_nvol
                CMP     R1, 4
        ?Z      JMP     snd_nsync
                CMP     R1, 5
        ?Z      JMP     snd_nloop
                MOVE    @MPU_A, R5      ; a note or a rest: its end
                MOVE    @MPU_B, @V_UNIT
                ADD     R12, R12, @MPU_LO
                MOVE    R10, R3
                TST     R1
        ?!Z     JMP     :+
                SUB     R11, R2, 1      ; a note, in 64ths of a semitone from C#0
                SHL     R11, R11, 6
                PUSH    R12
                CALL    snd_key
                POP     R12
                JMP     snd_end
:
                CALL    snd_off         ; a rest
                JMP     snd_end
snd_ninst
                MOVE    R1, @SND_VOICES[R2]
                CMP     R1, @V_SVOICE[R3]
        ?Z      JMP     snd_nx
                MOVE    @V_SVOICE[R3], R1
                NOT     R1, R9
                AND     @V_SLOAD, @V_SLOAD, R1  ; to load
                JMP     snd_nx
snd_nvol
                MOVE    @V_SVOL[R3], R2
                AND[M]  R0, R9, @V_SLOAD
        ?Z      JMP     snd_nx
                PUSH    R3
                PUSH    R12
                MOVE    R7, R3
                CALL    snd_voice
                CALL    snd_tl
                POP     R12
                POP     R3
                ONE     R9
                SHL     R9, R9, R3
                JMP     snd_nx
snd_nsync
                CALL    snd_off
                OR      @V_PWAIT, @V_PWAIT, R9
                RET
snd_nloop
                CMP     @V_PHEAD[R3], @V_PTAIL[R3]  ; the last event: back to the start
        ?Z      MOVE    @V_PHEAD[R3], R2
                JMP     snd_nx

; snd_sync: when every voice with music waits at an M, they all go on,
; from now, and again while they all come to an M at once. The voices
; that waited are on the stack. Uses R1-R7 and R9-R12.
snd_sync
                TST     @V_PON
        ?Z      RET
                CMP     @V_PWAIT, @V_PON
        ?!Z     RET
                MOVE    R1, @V_PWAIT
                PUSH    R1
                CLR     @V_PWAIT
                CLR     R3
:
                ONE     R1
                SHL     R1, R1, R3
                AND[M]  R0, R1, @SP
        ?Z      JMP     :+
                PUSH    R3
                MOVE    R12, @TIME_LO
                CALL    snd_next
                POP     R3
:
                ADD     R3, R3, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     :--
                POP     R1
                JMP     snd_sync

; key_con: con_key for key, with the flags R1; while it waits for a key
; and a note has its end, or a channel of TCP is open (basic_net.nasm),
; the tick and the network's poll between polls with no wait. Uses
; R1-R6.
key_con
                AND[M]  R0, R1, 1
        ?Z      JMP     CON_KEY         ; no wait
:
                TST     @V_SON
        ?!Z     JMP     :+
                CALL    tch_any
        ?Z      JMP     CON_KEY         ; no end and no channel: con_key waits
:
                PUSH    R1
                AND     R1, R1, 0xFFFFFFFE
                CALL    CON_KEY
                TST     R1
        ?!N     JMP     :+              ; a key
                TST     @V_SON
        ?!Z     CALL    snd_tick
                CALL    tch_poll
                POP     R1
                JMP     :--
:
                POP     R2
                RET

; snd_voice: R6 the voice of the channel R7
snd_voice
                MOVE    R6, @V_SVOICE[R7]
                RET

; snd_upto: R1 a number at R8 from 0 to R1 - 1, else an Illegal
; quantity. Uses R1-R7 and R9.
snd_upto
                PUSH    R1
                CALL    eval_word
                POP     R2
                CMP     R1, R2
        ?!C     JMP     err_quant
                RET

; snd_prog: R10 a number at R8 from 10 to 15, an instrument of the
; program's, and R6 its voice, and the comma after it. Uses R1-R7 and
; R9.
snd_prog
                CALL    snd_check
                MOVE    R1, SND_PROGS
                CALL    snd_upto
                CMP     R1, SND_ROM
        ?C      JMP     err_quant
                MOVE    R10, R1
                MOVE    R6, @SND_VOICES[R1]
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                RET

; snd_drop: no voice in the channels that have the voice R6, so that
; their next note loads it again. Uses R1-R3.
snd_drop
                CLR     R3
:
                CMP     R6, @V_SVOICE[R3]
        ?!Z     JMP     :+
                ONE     R1
                SHL     R1, R1, R3
                NOT     R1, R1
                AND     @V_SLOAD, @V_SLOAD, R1
:
                ADD     R3, R3, 1
                CMP     R3, SND_CHANNELS
        ?!Z     JMP     :--
                RET

; ENVELOPE N, A, D, S, R [, CON, FB]: the instrument N, 10 to 15, with
; A, D, S, and R, the AR, D1R, D1L, and RR of its carriers, and with CON
; and FB, the connection and the feedback, which decide the carriers.
; AR and D1R are 0 to 31, D1L and RR 0 to 15, and CON and FB 0 to 7.
; R10 is the instrument, R6 its voice, and R11 CON and FB, or -1.
st_env
                CALL    snd_prog
                MOVE    R1, 32          ; A
                CALL    snd_upto
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                MOVE    R1, 32          ; D
                CALL    snd_upto
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                MOVE    R1, 16          ; S
                CALL    snd_upto
                SHL     R1, R1, 4
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                MOVE    R1, 16          ; R
                CALL    snd_upto
                POP     R2
                OR      R1, R1, R2      ; D1L and RR
                PUSH    R1
                MOVE    R11, -1
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                MOVE    R1, 8           ; CON
                CALL    snd_upto
                MOVE    R11, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                MOVE    R1, 8           ; FB
                CALL    snd_upto
                SHL     R1, R1, 3
                OR      R11, R11, R1
:
                CALL    stmt_end
                MOVE    R6, @SND_VOICES[R10]
                TST     R11
        ?!N     MOVE    @R6, R11
                POP     R5              ; D1L and RR,
                POP     R4              ; D1R,
                POP     R3              ; and AR
                AND     R1, @R6, 7
                MOVE    R2, @SND_CARRIERS[R1]
                ADD     R7, R6, 2       ; M1's word of 0x40
:
                AND[M]  R0, R2, 1
        ?Z      JMP     :+
                AND     R1, @8[R7], 0xC0  ; KS kept
                OR      @8[R7], R1, R3
                AND     R1, @12[R7], 0x80  ; AMS-EN kept
                OR      @12[R7], R1, R4
                MOVE    @20[R7], R5
:
                ADD     R7, R7, 1
                SHR[M]  R2, R2, 1
        ?!Z     JMP     :--
                JMP     snd_drop

; INSTRUMENT N, P(): the instrument N, 10 to 15, from the first 46
; elements of the array P, of one dimension, which a value outside its
; field makes an Illegal quantity: for each operator, M1, M2, C1, and
; C2, its DT1, MUL, TL, KS, AR, AMS-EN, D1R, DT2, D2R, D1L, and RR, as
; SND_FIELDS has them, then CON and FB. The voice is made at V_VOICE,
; and copied to the instrument's when all of it is right. R10 is the
; instrument, R11 the next element, R12 its words, 1 or 2, R5 the
; operator's word of 0x40, R6 the field, and R7 the operator.
st_instr
                CALL    snd_prog
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?!Z     JMP     err_syntax
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CMP     @R8++, T_RPAR
        ?!Z     JMP     err_syntax
                AND     R1, R1, 0xFFFFFF
                CMP     R1, NO_VAR
        ?Z      JMP     err_array
                ADD     R1, R1, @V_PEND
                CMP     @1[R1], 0xFFFFFFFF
        ?Z      JMP     err_array
                MOVE    R12, 2          ; a double's words,
                AND[M]  R0, @2[R1], WHOLE
        ?!Z     MOVE    R12, 1          ; or a whole number's
                ADD     R11, @R1, @V_VEND  ; the data: the sizes,
                CALL    stmt_end
                TST     @1[R11]
        ?!Z     JMP     err_subscript   ; two dimensions
                CMP     @R11, SND_VALUES
        ?C      JMP     err_subscript   ; too few
                ADD     R11, R11, 2     ; and the elements
                MOVE    R1, V_VOICE
:
                CLR     @R1++
                CMP     R1, V_VOICE+VOICE
        ?!Z     JMP     :-
                CLR     R7
:
                ADD     R5, R7, V_VOICE+2
                MOVE    R6, SND_FIELDS
:
                CALL    snd_elem
                AND     R2, @R6, 0xFF
                CMP     R1, R2          ; within the field,
        ?!C     JMP     err_quant
                SHR     R2, @R6, 16
                SHL     R1, R1, R2      ; at its place,
                SHR     R2, @R6, 8
                AND     R2, R2, 0xFF
                ADD     R2, R2, R5
                OR      @R2, @R2, R1    ; in its register
                ADD     R6, R6, 1
                CMP     R6, SND_FIELDS+11
        ?!Z     JMP     :-
                ADD     R7, R7, 1
                CMP     R7, 4
        ?!Z     JMP     :--
                CALL    snd_elem        ; CON
                CMP     R1, 8
        ?!C     JMP     err_quant
                MOVE    @V_VOICE, R1
                CALL    snd_elem        ; FB
                CMP     R1, 8
        ?!C     JMP     err_quant
                SHL     R1, R1, 3
                OR      @V_VOICE, @V_VOICE, R1
                MOVE    R6, @SND_VOICES[R10]
                MOVE    R1, V_VOICE
                MOVE    R2, R6
:
                MOVE    @R2++, @R1++
                CMP     R1, V_VOICE+VOICE
        ?!Z     JMP     :-
                JMP     snd_drop

; snd_elem: R1 the element R11 of INSTRUMENT's array, a whole number,
; and R11 the next, R12 words on. A negative number is an Illegal
; quantity, as it is above every field. Uses R1.
snd_elem
                CMP     R12, 1
        ?!Z     JMP     :+
                MOVE    R1, @R11++
                RET
:
                MOVE    @FPU_X_LO, @R11++
                MOVE    @FPU_X_HI, @R11++
                JMP     x_word

; The fields of an operator for INSTRUMENT, in its order: the values
; above the largest in bits 7..0, the register's word in the voice, from
; 0x40's, in bits 15..8, and the field's lowest bit in bits 23..16
SND_FIELDS
                .DAT    8+256*0+65536*4  ; DT1, 0x40
                .DAT    16+256*0+65536*0  ; MUL
                .DAT    128+256*4+65536*0  ; TL, 0x60
                .DAT    4+256*8+65536*6  ; KS, 0x80
                .DAT    32+256*8+65536*0  ; AR
                .DAT    2+256*12+65536*7  ; AMS-EN, 0xA0
                .DAT    32+256*12+65536*0  ; D1R
                .DAT    4+256*16+65536*6  ; DT2, 0xC0
                .DAT    32+256*16+65536*0  ; D2R
                .DAT    16+256*20+65536*4  ; D1L, 0xE0
                .DAT    16+256*20+65536*0  ; RR

; snd_load: the voice R6 written into the channel R7, which then has it,
; and the TLs of its carriers with VOL. Uses R1-R6.
snd_load
                ONE     R1
                SHL     R1, R1, R7
                OR      @V_SLOAD, @V_SLOAD, R1
                CMP     R7, 7
        ?!Z     JMP     :+
                AND     R1, @R6, SND_NOISE+0x1F00  ; channel 7: its noise, or none
                SHR     R1, R1, 8
                OR      @OPM_WRITE, R1, OPM_NOISE
:
                AND     R1, @R6, 0x3F
                OR      R1, R1, 0xC0    ; L and R, FB and CON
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
; VOL and the channel's volume, PLAY's U: (15 - VOL) * 4 and (15 - U) * 4
; added, 3 dB a step, and up to 127, silence, which is the TL of a VOL
; or a U of 0. R2 has a bit for each carrier, M1 in bit 0, M2,
; C1, and C2, R3 the register, R4 what VOL adds, and R5 the TL's word.
; Uses R1-R6.
snd_tl
                AND     R1, @R6, 7      ; CON
                MOVE    R2, @SND_CARRIERS[R1]
                MOVE    R4, 30          ; VOL's and the channel's U's
                SUB     R4, R4, @V_VOL
                SUB     R4, R4, @V_SVOL[R7]
                SHL     R4, R4, 2
                TST     @V_VOL
        ?Z      MOVE    R4, 127
                TST     @V_SVOL[R7]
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

; PLAY "S1" [, "S2", ...]: the music of the strings, in BASIC 65's
; language, the first on voice 1, which is channel 0, the second on voice
; 2, and so on, up to 8. The statement makes each string's events, and
; puts them in their voices' queues; the tick plays them, while the
; program goes on. A voice whose queue is full waits, with the tick.
; PLAY alone stops the music. R1 is the string's voice. L (issue #195)
; is an event with the index in the queue where the voice's music of
; this statement starts, V_PLOOP, which the tick goes back to while the
; L is the last event of the queue; music after it, of a later PLAY,
; ends the loop at the end of its pass. An L with no note or rest since
; that start is an Illegal quantity, so a loop always takes time. So is
; an L after more events than the queue holds with it, PQ_SIZE - 2: the
; queue no longer has the loop's start. play_push makes V_PLOOP -1 when
; the events since the start fill the queue's whole ring.
st_play
                CALL    snd_check
                CALL    at_end
        ?Z      JMP     play_stop
                CLR     @V_PNOTE
                CLR     R1
:
                MOVE    @V_PLOOP[R1], @V_PTAIL[R1]  ; where each voice's L goes back to
                ADD     R1, R1, 1
                CMP     R1, SND_CHANNELS
        ?!Z     JMP     :-
                CLR     R1
:
                CMP     R1, SND_CHANNELS
        ?!C     JMP     err_quant       ; a ninth string
                PUSH    R1
                CALL    sexpr
                CALL    s_top
                MOVE    R11, R1         ; its first character,
                ADD     R12, R1, R2     ; and the word after its last
                MOVE    @V_PCH, @SP
                CLR     @V_PACC
                CLR     @V_PDOT
                CALL    play_str
                SUB     @V_SSP, @V_SSP, 1
                POP     R1
                ADD     R1, R1, 1
                CMP     @R8, T_COMMA
        ?!Z     JMP     stmt_end
                MOVE    R8++, R8
                JMP     :-

; play_str: the events of the characters from R11 to R12, in either
; case, into the queues of the voice V_PCH, and of those that V gives.
; A blank is passed over, and any other character is a Syntax error. R3
; is the voice. Uses R1-R12, but R8.
play_str
                CMP     R11, R12
        ?Z      RET
                MOVE    R1, @R11++
                CMP     R1, 0x61        ; a to z in upper case
        ?C      JMP     :+
                CMP     R1, 0x7B
        ?C      SUB     R1, R1, 0x20
:
                MOVE    R3, @V_PCH
                CMP     R1, 0x20
        ?Z      JMP     play_str
                CMP     R1, 0x41        ; A to G, a note
        ?C      JMP     play_sym
                CMP     R1, 0x48
        ?C      JMP     play_note
                CMP     R1, 0x57        ; W, H, Q, I, and S, the lengths
        ?Z      MOVE    R2, 32
        ?Z      JMP     play_len
                CMP     R1, 0x48
        ?Z      MOVE    R2, 16
        ?Z      JMP     play_len
                CMP     R1, 0x51
        ?Z      MOVE    R2, 8
        ?Z      JMP     play_len
                CMP     R1, 0x49
        ?Z      MOVE    R2, 4
        ?Z      JMP     play_len
                CMP     R1, 0x53
        ?Z      MOVE    R2, 2
        ?Z      JMP     play_len
                CMP     R1, 0x52        ; R, a rest
        ?Z      JMP     play_rest
                CMP     R1, 0x4D        ; M, the wait for the other voices
        ?Z      MOVE    R1, EV_SYNC
        ?Z      JMP     play_ev
                CMP     R1, 0x56        ; V, the voice
        ?Z      JMP     play_v
                CMP     R1, 0x4F        ; O, the octave
        ?Z      JMP     play_o
                CMP     R1, 0x54        ; T, the instrument
        ?Z      MOVE    R6, EV_INST
        ?Z      MOVE    R1, SND_INSTS
        ?Z      JMP     play_tu
                CMP     R1, 0x55        ; U, the volume
        ?Z      MOVE    R6, EV_VOL
        ?Z      MOVE    R1, 16
        ?Z      JMP     play_tu
                CMP     R1, 0x4C        ; L, the loop
        ?Z      JMP     play_loop
                CMP     R1, 0x58        ; X, the filter, which has no effect
        ?!Z     JMP     err_syntax
                MOVE    R1, 2
                CALL    play_num
                JMP     play_str
play_sym
                CMP     R1, 0x23        ; #, a sharp
        ?Z      MOVE    @V_PACC, 1
        ?Z      JMP     play_str
                CMP     R1, 0x24        ; $, a flat
        ?Z      MOVE    @V_PACC, -1
        ?Z      JMP     play_str
                CMP     R1, 0x2E        ; ., a dotted note
        ?!Z     JMP     err_syntax
                MOVE    @V_PDOT, 1
                JMP     play_str
play_len
                MOVE    @V_PLEN[R3], R2
                JMP     play_str
play_note
                MOVE    R2, @V_POCT[R3]  ; the semitone from C0, from 1 for C#0 to 96 for C8
                SHL     R4, R2, 3
                SHL     R2, R2, 2
                ADD     R2, R2, R4
                SUB     R5, R1, 0x41
                ADD     R2, R2, @PLAY_NOTES[R5]
                ADD     R2, R2, @V_PACC
                SUB     R4, R2, 1
                CMP     R4, 96
        ?!C     JMP     err_quant
                SHL     R1, R2, 8
                JMP     :+
play_rest
                MOVE    R1, EV_REST
:
                MOVE    R2, @V_PLEN[R3]  ; the length,
                SHR     R4, R2, 1
                TST     @V_PDOT
        ?!Z     ADD     R2, R2, R4      ; and half of it more when dotted
                OR      R1, R1, R2
                CLR     @V_PACC
                CLR     @V_PDOT
                ONE     R2
                SHL     R2, R2, R3
                OR      @V_PNOTE, @V_PNOTE, R2  ; a note or a rest for the loop
                JMP     play_ev
play_loop
                ONE     R2              ; L: back to the loop's start, after a note or a rest
                SHL     R2, R2, R3
                AND[M]  R0, R2, @V_PNOTE
        ?Z      JMP     err_quant
                NOT     R2, R2
                AND     @V_PNOTE, @V_PNOTE, R2
                MOVE[M] R1, @V_PLOOP[R3]  ; the loop's start, which the queue must
        ?N      JMP     err_quant       ; still hold, and after the L too
                ADD     R2, @V_PTAIL[R3], 1
                AND     R2, R2, PQ_SIZE-1
                CMP     R2, R1
        ?Z      JMP     err_quant
                SHL     R1, R1, 8
                OR      R1, R1, EV_LOOP
                CALL    play_push
                MOVE    R3, @V_PCH      ; the music after it starts a loop of its own
                MOVE    @V_PLOOP[R3], @V_PTAIL[R3]
                JMP     play_str
play_v
                MOVE    R1, SND_CHANNELS+1
                CALL    play_num
                SUB[M]  R1, R1, 1
        ?N      JMP     err_quant       ; V0
                MOVE    @V_PCH, R1
                CLR     @V_PACC
                CLR     @V_PDOT
                JMP     play_str
play_o
                MOVE    R1, 8
                CALL    play_num
                MOVE    @V_POCT[R3], R1
                JMP     play_str
play_tu
                CALL    play_num        ; T, 0 to 19, and U, 0 to 15
                SHL     R1, R1, 8
                OR      R1, R1, R6
play_ev
                CALL    play_push
                JMP     play_str

; The semitones of the notes A to G from C
PLAY_NOTES
                .DAT    9, 11, 0, 2, 4, 5, 7

; play_num: R1 the number of the digits at R11, below the limit R1, and
; R11 after them, else a Syntax error with no digit, or an Illegal
; quantity. R3 is V_PCH. Uses R1-R5.
play_num
                PUSH    R1
                CLR     R2              ; the number
                CLR     R4              ; its digits
:
                CMP     R11, R12
        ?Z      JMP     :+
                SUB     R3, @R11, 0x30
                CMP     R3, 10
        ?!C     JMP     :+              ; no digit
                MOVE    R11++, R11
                SHL     R5, R2, 3
                SHL     R2, R2, 1
                ADD     R2, R2, R5
                ADD     R2, R2, R3
                CMP     R2, 1000
        ?!C     JMP     err_quant
                ADD     R4, R4, 1
                JMP     :-
:
                POP     R1
                TST     R4
        ?Z      JMP     err_syntax
                CMP     R2, R1
        ?!C     JMP     err_quant
                MOVE    R1, R2
                MOVE    R3, @V_PCH
                RET

; play_push: the event R1 into the queue of the voice V_PCH, after a
; wait with the tick while it is full, and the voice started when it had
; no music. Keeps R8, R11, and R12, and uses the others.
play_push
                PUSH    R11
                PUSH    R12
                PUSH    R1
:
                MOVE    R3, @V_PCH
                MOVE    R4, @V_PTAIL[R3]
                ADD     R5, R4, 1
                AND     R5, R5, PQ_SIZE-1
                CMP     R5, @V_PHEAD[R3]
        ?!Z     JMP     :+
                CALL    poll_tick       ; full: the tick and the break key
                JMP     :-
:
                SHL     R6, R3, 7
                ADD     R6, R6, R4
                POP     R1
                MOVE    @V_PQ[R6], R1
                MOVE    @V_PTAIL[R3], R5
                CMP     R5, @V_PLOOP[R3]  ; the whole ring since the loop's start:
        ?Z      NOT     @V_PLOOP[R3], R0  ; no L can go back there
                ONE     R9
                SHL     R9, R9, R3
                AND[M]  R0, R9, @V_PON
        ?!Z     JMP     :+
                OR      @V_PON, @V_PON, R9  ; a voice that had no music starts
                MOVE    R12, @TIME_LO
                CALL    snd_next
                CALL    snd_sync
:
                POP     R12
                POP     R11
                RET

; SAMPLE A, N, R [, M]: the N words from the address A played at R Hz,
; 1000 to 48000, in the format M: 0, a stereo sample in each word, as
; the player takes it, the default; 1, two mono samples of 16 bits, the
; first in bits 15..0; and 2, four mono samples of 8 bits, unsigned, the
; first in bits 7..0, as a WAV file has them. The statement resets the
; player, fills its FIFO, and sets the rate, and the tick feeds the rest.
; SAMPLE alone stops the player. R10 is A, R11 N, and R12 R.
st_sample
                CALL    snd_check
                TST     @PCM_STATUS
        ?Z      JMP     :++
                CALL    at_end
        ?Z      JMP     smp_stop
                MOVE    R1, @R8
                CALL    is_str
        ?!Z     JMP     smp_wav         ; SAMPLE "NAME"
                CALL    eval_word       ; A
                MOVE    R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N, less than 2^29, so that 4N fits
                SHR     R2, R1, 29
                TST     R2
        ?!Z     JMP     err_quant
                MOVE    R11, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; R
                CMP     R1, PCM_MIN
        ?C      JMP     err_quant
                CMP     R1, PCM_MAX+1
        ?!C     JMP     err_quant
                MOVE    R12, R1
                CLR     R1              ; M
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                MOVE    R1, 3
                CALL    snd_upto
:
                PUSH    R1
                CALL    stmt_end
                CALL    smp_close
                POP     R1
                MOVE    @PCM_STATUS, OPM_RESET
                MOVE    @V_SMODE, R1
                MOVE    @V_SADDR, R10
                MOVE    @V_SLEFT, R11
                OR      @V_SON, @V_SON, SND_FEED
                CALL    snd_feed
                MOVE    @PCM_RATE, R12
                MOVE    @PCM_STATUS, 0  ; the underrun flag cleared
                RET
:
                MOVE    R1, S_NOPCM     ; No sample player
                JMP     err

; smp_stop: SAMPLE alone, the player reset, and no words to feed
smp_stop
                CALL    stmt_end
                MOVE    @PCM_STATUS, OPM_RESET
smp_close
                AND[M]  R0, @V_SON, SND_FEED
        ?Z      RET
                AND     @V_SON, @V_SON, 0xFFFFFEFF  ; no SND_FEED,
                CMP     @V_SMODE, SMP_WAV
        ?!Z     RET
                MOVE    R1, @V_WHAND    ; and the WAV file closed
                JMP     FS_CLOSE        ; which returns to the caller

; SAMPLE "NAME" [, SLOT]: the WAV file NAME, with .WAV added when it has
; no dot, of the card, with the card in SLOT mounted first, played as it
; is read: the statement reads its header, and the tick its samples, in
; snd_feed. It is PCM of 8 or 16 bits, mono or stereo, at 1000 to 48000
; Hz, and its chunks other than fmt and data are passed over; else it is
; the error Bad WAV file. R7 is a chunk's id, R9 the format plus 1 once
; fmt was read, and R10 a chunk's size.
smp_wav
                MOVE    R12, 1
                CALL    k_string        ; R1 the name, and a 0 after it
                PUSH    R1
                MOVE    R1, -1          ; no slot
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word
                TST     R1
        ?N      MOVE    R1, 0x7FFFFFFF  ; no such slot, as slot_mount takes it
:
                PUSH    R1
                CALL    stmt_end
                CALL    smp_close
                MOVE    @PCM_STATUS, OPM_RESET
                POP     R2              ; the slot,
                POP     R1              ; and the name
                MOVE    R3, TEXT_B+4*S_DOTWAV
                CALL    name_copy
                TST     R2
        ?N      JMP     :+
                CALL    name_slot
        ?N      JMP     io_fail
:
                CLR     R2              ; to read
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                MOVE    @V_WHAND, R1
                MOVE    R3, 12          ; RIFF, its size, and WAVE
                CALL    wav_rd
                MOVE    R3, V_WBUF
                CALL    wav_le32
                CMP     R1, WAV_RIFF
        ?!Z     JMP     wav_bad
                MOVE    R3, V_WBUF+8
                CALL    wav_le32
                CMP     R1, WAV_WAVE
        ?!Z     JMP     wav_bad
                CLR     R9
wav_chunk
                MOVE    R3, 8           ; a chunk's id and size
                CALL    wav_rd
                MOVE    R3, V_WBUF
                CALL    wav_le32
                MOVE    R7, R1
                MOVE    R3, V_WBUF+4
                CALL    wav_le32
                MOVE    R10, R1
                CMP     R7, WAV_DATA
        ?Z      JMP     wav_data
                CMP     R7, WAV_FMT
        ?Z      JMP     wav_fmt
:
                AND     R1, R10, 1      ; another: passed over, with its pad byte
                ADD     R10, R10, R1
:
                TST     R10
        ?Z      JMP     wav_chunk
                MOVE    R3, R10
                CMP     R3, WBUF_SIZE
        ?!C     MOVE    R3, WBUF_SIZE
                SUB     R10, R10, R3
                CALL    wav_rd
                JMP     :-
wav_fmt
                CMP     R10, 16
        ?C      JMP     wav_bad
                CMP     R10, WBUF_SIZE+1
        ?!C     JMP     wav_bad
                MOVE    R3, R10
                CALL    wav_rd
                MOVE    R3, V_WBUF      ; PCM,
                CALL    wav_le16
                CMP     R1, 1
        ?!Z     JMP     wav_bad
                MOVE    R3, V_WBUF+2    ; 1 or 2 channels,
                CALL    wav_le16
                SUB     R9, R1, 1
                CMP     R9, 2
        ?!C     JMP     wav_bad
                MOVE    R3, V_WBUF+4    ; the rate,
                CALL    wav_le32
                CMP     R1, PCM_MIN
        ?C      JMP     wav_bad
                CMP     R1, PCM_MAX+1
        ?!C     JMP     wav_bad
                MOVE    @V_WRATE, R1
                MOVE    R3, V_WBUF+14   ; and 8 or 16 bits
                CALL    wav_le16
                CMP     R1, 16
        ?Z      ADD     R9, R9, 2
        ?Z      JMP     :+
                CMP     R1, 8
        ?!Z     JMP     wav_bad
:
                MOVE    @V_WFMT, R9
                ADD     R9, R9, 1
                AND     R10, R10, 1     ; its pad byte
                JMP     :--
wav_data
                TST     R9
        ?Z      JMP     wav_bad         ; no fmt before it
                MOVE    R1, @V_WFMT     ; its samples
                ADD     R1, R1, 1
                SHR     R1, R1, 1       ; 4 bytes of 16-bit stereo, 2 of 16-bit or stereo, 1 else
                SHR     R10, R10, R1
                MOVE    @V_SLEFT, R10
                MOVE    @V_SMODE, SMP_WAV
                OR      @V_SON, @V_SON, SND_FEED
                CALL    snd_feed
                MOVE    @PCM_RATE, @V_WRATE
                MOVE    @PCM_STATUS, 0  ; the underrun flag cleared
                RET

; wav_rd: R3 bytes of the WAV file into V_WBUF, else a failure, or Bad
; WAV file at its end, with the file closed. Keeps R7-R12.
wav_rd
                MOVE    R1, @V_WHAND
                MOVE    R2, V_WBUF
                PUSH    R3
                CALL    FS_READ
                POP     R3
                TST     R1
        ?N      JMP     :+
                CMP     R1, R3
        ?Z      RET
wav_bad
                MOVE    R1, @V_WHAND
                CALL    FS_CLOSE
                MOVE    R1, S_NOWAV
                JMP     err
:
                PUSH    R1
                MOVE    R1, @V_WHAND
                CALL    FS_CLOSE
                POP     R1
                JMP     io_fail

; wav_le32 and wav_le16: R1 the number of 4 or 2 bytes at R3, the first
; the lowest. Uses R1, R3, and R4.
wav_le32
                MOVE    R4, 4
                JMP     :+
wav_le16
                MOVE    R4, 2
:
                ADD     R3, R3, R4
                CLR     R1
:
                SUB     R3, R3, 1
                SHL     R1, R1, 8
                OR      R1, R1, @R3
                SUB[M]  R4, R4, 1
        ?!Z     JMP     :-
                RET

; snd_feed: SAMPLE's words into the player's FIFO while it has room for
; a word's samples, and the end of SND_FEED after the last. R2 is the
; room, R3 the address, and R4 the words left. Uses R1-R6.
snd_feed
                AND     R1, @PCM_STATUS, PCM_COUNT
                MOVE    R2, PCM_DEPTH
                SUB     R2, R2, R1
                MOVE    R3, @V_SADDR
                MOVE    R4, @V_SLEFT
                MOVE    R5, @V_SMODE
                CMP     R5, SMP_WAV
        ?Z      JMP     wav_feed
                CMP     R5, 1
        ?Z      JMP     smp_16
                CMP     R5, 2
        ?Z      JMP     smp_8
:
                TST     R4              ; 0, stereo
        ?Z      JMP     smp_end
                TST     R2
        ?Z      JMP     smp_save
                MOVE    @PCM_DATA, @R3++
                SUB     R4, R4, 1
                SUB     R2, R2, 1
                JMP     :-
smp_16
                TST     R4              ; 1, two of 16 bits
        ?Z      JMP     smp_end
                CMP     R2, 2
        ?C      JMP     smp_save
                MOVE    R1, @R3
                SHL     R6, R1, 16      ; the first, on both sides,
                SHR     R1, R6, 16
                OR      @PCM_DATA, R6, R1
                MOVE    R1, @R3++
                SHR     R6, R1, 16      ; and the second
                SHL     R1, R6, 16
                OR      @PCM_DATA, R1, R6
                SUB     R4, R4, 1
                SUB     R2, R2, 2
                JMP     smp_16
smp_8
                TST     R4              ; 2, four of 8 bits
        ?Z      JMP     smp_end
                CMP     R2, 4
        ?C      JMP     smp_save
                MOVE    R1, @R3++
                CALL    smp_byte
                CALL    smp_byte
                CALL    smp_byte
                CALL    smp_byte
                SUB     R4, R4, 1
                SUB     R2, R2, 4
                JMP     smp_8
; smp_byte: the sample of bits 7..0 of R1, unsigned, so that 128 is 0,
; on both sides, and R1 shifted to the next. Uses R5 and R6.
smp_byte
                AND     R5, R1, 0xFF
                XOR     R5, R5, 0x80
                SHL     R5, R5, 8       ; in bits 15..8,
                SHL     R6, R5, 16      ; and in bits 31..24
                OR      @PCM_DATA, R5, R6
                SHR     R1, R1, 8
                RET
smp_end
                AND     @V_SON, @V_SON, 0xFFFFFEFF  ; no SND_FEED
smp_save
                MOVE    @V_SADDR, R3
                MOVE    @V_SLEFT, R4
                RET

; wav_feed: the samples of a WAV file into the player's FIFO, read in
; chunks of up to WBUF_SIZE bytes, each when the FIFO has room for all
; of it, and the file closed at its end, at the end of its data, or at
; a failure, after which the FIFO plays out. R7 is the format, R9 the
; samples of a chunk, and R10 the shift from samples to bytes. Uses
; R1-R6, as fs_read, entry 11, does.
wav_feed
                PUSH    R7
                PUSH    R9
                PUSH    R10
                MOVE    R7, @V_WFMT
                ADD     R10, R7, 1
                SHR     R10, R10, 1
wf_chunk
                MOVE[M] R9, @V_SLEFT
        ?Z      JMP     wf_end
                MOVE    R1, WBUF_SIZE
                SHR     R1, R1, R10
                CMP     R9, R1
        ?!C     MOVE    R9, R1          ; a whole chunk, or the rest
                AND     R1, @PCM_STATUS, PCM_COUNT
                MOVE    R2, PCM_DEPTH
                SUB     R2, R2, R1
                CMP     R2, R9
        ?C      JMP     wf_done         ; no room for it yet
                MOVE    R1, @V_WHAND
                MOVE    R2, V_WBUF
                SHL     R3, R9, R10
                CALL    FS_READ
                TST     R1
        ?N      JMP     wf_end          ; a failure
                SHR[M]  R9, R1, R10     ; the whole samples read
        ?Z      JMP     wf_end          ; the file's end
                SUB     @V_SLEFT, @V_SLEFT, R9
                MOVE    R3, V_WBUF
                CMP     R7, 1
        ?Z      JMP     wf_8s
                CMP     R7, 2
        ?Z      JMP     wf_16m
                CMP     R7, 3
        ?Z      JMP     wf_16s
:
                MOVE    R1, @R3++       ; 8-bit mono
                CALL    smp_byte
                SUB[M]  R9, R9, 1
        ?!Z     JMP     :-
                JMP     wf_chunk
wf_8s
                MOVE    R5, @R3++       ; 8-bit stereo, left and right
                XOR     R5, R5, 0x80
                SHL     R5, R5, 24
                MOVE    R6, @R3++
                XOR     R6, R6, 0x80
                SHL     R6, R6, 8
                OR      @PCM_DATA, R5, R6
                SUB[M]  R9, R9, 1
        ?!Z     JMP     wf_8s
                JMP     wf_chunk
wf_16m
                MOVE    R5, @1[R3]      ; 16-bit mono, the low byte first
                SHL     R5, R5, 8
                OR      R5, R5, @R3
                ADD     R3, R3, 2
                SHL     R6, R5, 16
                OR      @PCM_DATA, R5, R6
                SUB[M]  R9, R9, 1
        ?!Z     JMP     wf_16m
                JMP     wf_chunk
wf_16s
                MOVE    R5, @1[R3]      ; 16-bit stereo, left and right
                SHL     R5, R5, 8
                OR      R5, R5, @R3
                SHL     R5, R5, 8
                OR      R5, R5, @3[R3]
                SHL     R5, R5, 8
                OR      R5, R5, @2[R3]
                ADD     R3, R3, 4
                MOVE    @PCM_DATA, R5
                SUB[M]  R9, R9, 1
        ?!Z     JMP     wf_16s
                JMP     wf_chunk
wf_end
                AND     @V_SON, @V_SON, 0xFFFFFEFF  ; no SND_FEED,
                MOVE    R1, @V_WHAND    ; and the file closed
                CALL    FS_CLOSE
wf_done
                POP     R10
                POP     R9
                POP     R7
                RET

; RSAMPLE: the samples left to play, those in the FIFO and those of
; SAMPLE's words not yet in it, on the FPU's stack, for primary's p_fn.
; Uses R1-R3.
p_rsample
                AND     R1, @PCM_STATUS, PCM_COUNT
                AND[M]  R0, @V_SON, SND_FEED
        ?Z      JMP     :+
                MOVE    R3, @V_SMODE
                CMP     R3, SMP_WAV
        ?Z      CLR     R3              ; a WAV file's samples
                SHL     R2, @V_SLEFT, R3
                ADD     R1, R1, R2
:
                MOVE    @FPU_X_W, R1
                RET

; TEMPO N: the tempo, 1 to 255, 8 at the start, as in BASIC 7 and BASIC
; 65: a whole note lasts 19.22 / N seconds
st_tempo
                CALL    snd_check
                MOVE    R1, 256
                CALL    snd_upto
                TST     R1
        ?Z      JMP     err_quant
                PUSH    R1
                CALL    stmt_end
                POP     R1
                MOVE    @FPU_X_W, TEMPO_UNIT
                MOVE    @FPU_X_W, R1
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @FPU_CMD, FPU_ROUND
                CALL    x_word
                MOVE    @V_UNIT, R1
                RET

; RPLAY(V): the notes and rests that the voice V, 1 to 8, has still to
; play, the one that sounds among them, at least 1 while it has music,
; as when it waits at an M, and 0 when it has none, on the FPU's stack,
; for primary's p_snum (issue #195). R2 is the count,
; R4 the next event's index, and R5 the voice's queue.
f_rplay
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    eval_word
                PUSH    R1
                CALL    rpar
                POP     R3
                SUB     R3, R3, 1
                CMP     R3, SND_CHANNELS
        ?!C     JMP     err_quant
                SHR     R1, @V_PON, R3
                AND     R2, R1, 1       ; the one that sounds,
                SHR     R1, @V_PWAIT, R3
                AND     R1, R1, 1
                SUB     R2, R2, R1      ; unless the voice waits at an M
                MOVE    R4, @V_PHEAD[R3]
                SHL     R5, R3, 7
                ADD     R5, R5, V_PQ
:
                CMP     R4, @V_PTAIL[R3]
        ?Z      JMP     :+
                ADD     R1, R5, R4
                SHR     R1, @R1, 16
                CMP     R1, 2           ; a note, 0, or a rest, 1
        ?C      ADD     R2, R2, 1
                ADD     R4, R4, 1
                AND     R4, R4, PQ_SIZE-1
                JMP     :-
:
                SHR     R1, @V_PON, R3
                AND     R1, R1, 1
                TST     R2
        ?Z      MOVE    R2, R1          ; at least 1 while the voice has music
                MOVE    @FPU_X_W, R2
                RET

; The voices of the instruments, 0 to 9 in the ROM and 10 to 15 the
; program's
SND_VOICES
                .DAT    SND_PIANO, SND_PIANO+VOICE, SND_PIANO+2*VOICE
                .DAT    SND_PIANO+3*VOICE, SND_PIANO+4*VOICE, SND_PIANO+5*VOICE
                .DAT    SND_PIANO+6*VOICE, SND_PIANO+7*VOICE, SND_PIANO+8*VOICE
                .DAT    SND_PIANO+9*VOICE, V_INST, V_INST+VOICE, V_INST+2*VOICE
                .DAT    V_INST+3*VOICE, V_INST+4*VOICE, V_INST+5*VOICE
                .DAT    SND_BLIP, SND_BLIP+VOICE, SND_BLIP+2*VOICE, SND_BLIP+3*VOICE

; The instruments 0 to 9, after the envelopes of BASIC 7 and BASIC 65,
; as voices: in each, FB * 8 + CON, PMS and AMS, then for each register
; the operators M1, M2, C1, and C2: DT1 * 16 + MUL, TL, KS * 64 + AR,
; AMS-EN * 128 + D1R, DT2 * 64 + D2R, and D1L * 16 + RR
SND_PIANO                               ; 0, the piano: two pairs, struck
                .DAT    3*8+4, 0
                .DAT    1, 4, 1, 1
                .DAT    35, 50, 0, 8
                .DAT    64+31, 64+31, 64+31, 64+31
                .DAT    8, 10, 6, 7
                .DAT    4, 5, 3, 3
                .DAT    3*16+8, 4*16+8, 4*16+7, 4*16+7
                ; 1, the accordion: two pairs, held, the second detuned
                .DAT    4*8+4, 0
                .DAT    2, 3, 1, 3*16+1
                .DAT    30, 40, 0, 6
                .DAT    20, 20, 18, 18
                .DAT    0, 0, 2, 2
                .DAT    0, 0, 0, 0
                .DAT    0*16+7, 0*16+7, 1*16+7, 1*16+7
                ; 2, the calliope: soft pairs, a slow attack, a breath of feedback
                .DAT    6*8+4, 0
                .DAT    1, 2, 1, 2
                .DAT    45, 60, 0, 10
                .DAT    15, 15, 15, 15
                .DAT    0, 0, 0, 0
                .DAT    0, 0, 0, 0
                .DAT    0*16+8, 0*16+8, 0*16+8, 0*16+8
                ; 3, the drum: low and noisy, a fast decay
                .DAT    7*8+4, 0
                .DAT    0, 1, 0, 1
                .DAT    20, 30, 0, 6
                .DAT    31, 31, 31, 31
                .DAT    18, 18, 14, 14
                .DAT    0, 0, 14, 14
                .DAT    15*16+15, 15*16+15, 2*16+15, 2*16+15
                ; 4, the flute: near a sine, with an octave, held
                .DAT    6*8+4, 0
                .DAT    1, 1, 1, 2
                .DAT    55, 127, 0, 25
                .DAT    16, 16, 18, 18
                .DAT    0, 0, 0, 0
                .DAT    0, 0, 0, 0
                .DAT    0*16+7, 0*16+7, 0*16+7, 0*16+7
                ; 5, the guitar: plucked, bright at first
                .DAT    5*8+4, 0
                .DAT    3, 1, 1, 2
                .DAT    28, 35, 0, 12
                .DAT    31, 31, 31, 31
                .DAT    12, 8, 5, 7
                .DAT    6, 4, 3, 3
                .DAT    5*16+8, 4*16+8, 3*16+7, 3*16+7
                ; 6, the harpsichord: plucked, high partials, short
                .DAT    6*8+4, 0
                .DAT    5, 7, 1, 2
                .DAT    30, 40, 0, 8
                .DAT    31, 31, 31, 31
                .DAT    10, 10, 6, 8
                .DAT    6, 6, 5, 6
                .DAT    4*16+9, 4*16+9, 2*16+9, 2*16+9
                ; 7, the organ: four carriers, drawbars of 1, 2, 4, and a half
                .DAT    7, 0
                .DAT    1, 2, 4, 0
                .DAT    10, 14, 20, 16
                .DAT    31, 31, 31, 31
                .DAT    0, 0, 0, 0
                .DAT    0, 0, 0, 0
                .DAT    0*16+9, 0*16+9, 0*16+9, 0*16+9
                ; 8, the trumpet: brassy pairs, the modulators slower
                .DAT    6*8+4, 0
                .DAT    1, 1, 1, 3*16+1
                .DAT    22, 30, 0, 6
                .DAT    14, 14, 17, 17
                .DAT    4, 4, 2, 2
                .DAT    0, 0, 0, 0
                .DAT    2*16+8, 2*16+8, 1*16+8, 1*16+8
                ; 9, the xylophone: struck, high partials, short
                .DAT    4, 0
                .DAT    4, 10, 1, 3
                .DAT    35, 45, 0, 15
                .DAT    31, 31, 31, 31
                .DAT    15, 18, 10, 12
                .DAT    0, 0, 10, 12
                .DAT    15*16+10, 15*16+10, 4*16+10, 4*16+10

; The effects 16 to 19 (issue #195), as the instruments above: each
; decays to silence while the key is on, D1L 15, so a SOUND of any
; length plays it whole and needs no release.
SND_BLIP                                ; 16, a blip: a short, struck sine
                .DAT    7, 0
                .DAT    1, 1, 1, 1
                .DAT    127, 127, 127, 0
                .DAT    0, 0, 0, 31
                .DAT    0, 0, 0, 20
                .DAT    0, 0, 0, 0
                .DAT    15, 15, 15, 15*16+15
                ; 17, a click: a bright pair, gone in some 20 ms
                .DAT    7*8+4, 0
                .DAT    5, 1, 1, 1
                .DAT    20, 127, 0, 127
                .DAT    31, 0, 31, 0
                .DAT    28, 0, 26, 0
                .DAT    0, 0, 0, 0
                .DAT    15*16+15, 15, 15*16+15, 15
                ; 18, noise for an explosion: on channel 7 the chip's noise,
                ; NFRQ 8, low, in C2, and elsewhere a rough pair, M1's feedback
                .DAT    SND_NOISE+8*256+7*8+4, 0
                .DAT    1, 1, 1, 1
                .DAT    0, 127, 20, 0
                .DAT    31, 0, 31, 31
                .DAT    6, 0, 8, 8
                .DAT    0, 0, 0, 0
                .DAT    15*16+8, 15, 15*16+8, 15*16+8
                ; 19, a laser: a pair whose modulation falls fast, which
                ; sounds as a falling pitch, and its tone after it
                .DAT    3*8+4, 0
                .DAT    3, 1, 2, 1
                .DAT    5, 127, 0, 127
                .DAT    31, 0, 31, 0
                .DAT    14, 0, 9, 0
                .DAT    0, 0, 0, 0
                .DAT    15*16+12, 15, 15*16+12, 15

; snd_init: the program's instruments, 10 to 15, the plain tone, and
; TEMPO 8, at the cold start and NEW. Uses R1 and R2.
snd_init
                MOVE    R1, V_INST
:
                MOVE    R2, SND_TONE
:
                MOVE    @R1++, @R2++
                CMP     R2, SND_TONE+VOICE
        ?!Z     JMP     :-
                CMP     R1, V_INST+6*VOICE
        ?!Z     JMP     :--
                MOVE    @V_UNIT, 75078  ; and TEMPO 8, TEMPO_UNIT / 8
                RET

; snd_reset: the synthesizer and the sample player reset, silent, and
; snd_forget. snd_forget: no channel with its voice, no note with an
; end, and no music, with each voice of PLAY at octave 4, quarter
; notes, U 15, and instrument 0, after a reset. Uses R2.
snd_reset
                MOVE    @OPM_STATUS, OPM_RESET
                MOVE    @PCM_STATUS, OPM_RESET
snd_forget
                AND[M]  R0, @V_SON, SND_FEED
        ?Z      JMP     :+
                PUSH    R1              ; a WAV file closed
                PUSH    R3
                PUSH    R4
                PUSH    R5
                PUSH    R6
                CALL    smp_close
                POP     R6
                POP     R5
                POP     R4
                POP     R3
                POP     R1
:
                CLR     @V_SON
                CLR     @V_SLOAD
                CLR     @V_PON          ; no music,
                CLR     @V_PWAIT
                CLR     R2
:
                CLR     @V_PHEAD[R2]    ; the queues empty,
                CLR     @V_PTAIL[R2]
                MOVE    @V_POCT[R2], 4  ; octave 4,
                MOVE    @V_PLEN[R2], 8  ; quarter notes,
                MOVE    @V_SVOL[R2], 15  ; the full volume,
                MOVE    @V_SVOICE[R2], SND_PIANO  ; and instrument 0, as BASIC 7's T0
                ADD     R2, R2, 1
                CMP     R2, SND_CHANNELS
        ?!Z     JMP     :-
                RET

S_NOSND         .ASCII_B 'No sound'
                .DAT    0
S_NOPCM         .ASCII_B 'No sample player'
                .DAT    0
S_NOWAV         .ASCII_B 'Bad WAV file'
                .DAT    0
S_DOTWAV
                .ASCII_B '.WAV'
                .DAT    0
