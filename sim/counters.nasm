; Reads through the core's data bus what the other programs leave to the
; debug link: the fetch statistics (MICROARCH.md §8.1), the microsecond
; counter of DEVICES.md §3, the board's registers, the fonts of DEVICES.md
; §1.8, and the keys held down of DEVICES.md §14. It leaves the results in memory at RESULT, where tb_nicemon reads
; them over the link.
;
; It writes a row of the glyph of 0x80 in the font RAM and reads it at once,
; reads a row of Spleen's A in the character ROM, writes it, which is
; dropped, and reads it again, and selects the font RAM with the font base.
; It writes a word of the keys held down, which is dropped, and reads it.
;
; A start of the core clears the fetch statistics, and the program stops
; them first, so FS_CYCLES holds the few cycles before the stop, and the
; 14 FS_CAUSE words sum to it. The loop that sums them, and the wait after
; it, take more than a microsecond, so the microsecond counter is not 0
; when it is read, right after the cycle counter.
FS_CTRL         .EQU    0xFFFFFF60
FS_CYCLES       .EQU    0xFFFFFF61
FS_CAUSE        .EQU    0xFFFFFF70      ; + the cause of the cycle
FS_OTHER        .EQU    0xFFFFFF7D      ; cause 13, every cycle of a multi-cycle core
CYCLE_LO        .EQU    0xFFFFFF40
TIME_LO         .EQU    0xFFFFFF44
TIME_HI         .EQU    0xFFFFFF45
BRD_LED         .EQU    0xFFFFFF90
BRD_BTN         .EQU    0xFFFFFF95
BRD_SW          .EQU    0xFFFFFF96
GLYPH           .EQU    0xFFFE1005      ; row 5 of 0x80 in the font RAM
ROM_A           .EQU    0xFFFE2829      ; row 9 of A in the character ROM
FONT_BASE       .EQU    0xFFFFFF86
KEYS_2          .EQU    0xFFFC0002      ; the keys held down 0x40-0x5F
RESULT          .EQU    0x100

                MOVE    @FS_CTRL, 0     ; stop the fetch statistics
                MOVE    @RESULT, @FS_CYCLES  ; the cycles before the stop
                MOVE    @0x101, @FS_OTHER  ; those of cause OTHER
                MOVE    R2, FS_CAUSE
                MOVE    R3, 14
:               ADD     R1, R1, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMP     :-
                MOVE    @0x102, R1      ; the sum of FS_CAUSE
                MOVE    R3, 32
DELAY           SUB[M]  R3, R3, 1
        ?!Z     JMP     DELAY
                MOVE    @0x103, @FS_CTRL  ; 0, stopped
                MOVE    @0x104, @CYCLE_LO
                MOVE    @0x105, @TIME_LO
                MOVE    @0x106, @TIME_HI  ; 0
                MOVE    @BRD_LED, 0x5A5A  ; the LEDs
                MOVE    @0x107, @BRD_LED
                MOVE    @0x108, @BRD_BTN  ; the buttons
                MOVE    @0x109, @BRD_SW  ; the switches
                MOVE    @GLYPH, 0xABCD1234  ; bits 31..16 are dropped
                MOVE    @0x10A, @GLYPH  ; 0x1234
                MOVE    @0x10B, @ROM_A  ; Spleen's row
                MOVE    @ROM_A, 0       ; dropped
                MOVE    @0x10C, @ROM_A  ; Spleen's row still
                MOVE    @FONT_BASE, 0xFFFE0000  ; the font RAM shown
                MOVE    @0x10D, @FONT_BASE
                MOVE    @KEYS_2, 0xFF   ; dropped
                MOVE    @0x10E, @KEYS_2  ; the host's and the keyboard's keys
                HALT
