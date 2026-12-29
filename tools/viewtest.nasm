; The program that tools/viewtest.py shows with nicemon.py view.
;
; It waits for a byte of the console, echoes it, and puts it on the
; screen, from row 1 on. After each byte it copies the 8 words of the keys
; held down (DEVICES.md section 14) into the first 8 words of row 0, so
; that the test sees them in the picture. Some bytes do more:
;
;   F  fills the font RAM with the low 16 bits of each address, and then
;      selects it, as a program prepares a font and then shows it
;   G  changes the last word of the font RAM to 0x1234
;   O  shows the screen from word 80 on, with the display offset
;   C  shows the screen in the chunky mode
;   H  halts
CONSOLE         .EQU    0xFFFFFF00
CURSOR          .EQU    0xFFFFFF80
OFFSET          .EQU    0xFFFFFF85
FONT_BASE       .EQU    0xFFFFFF86
MODE            .EQU    0xFFFFFF87
SCREEN          .EQU    0xFFFF0000
KEYS            .EQU    0xFFFC0000
FONT_RAM        .EQU    0xFFFE0000

                MOVE    R8, SCREEN+80
loop            MOVE    R1, @CONSOLE
                AND[M]  R0, R1, 0x100
        ?Z      JMP     loop
                AND     R1, R1, 0xFF
                MOVE    @CONSOLE, R1
                OR      @R8++, R1, 0x000FFF00
                MOVE    R2, KEYS
                MOVE    R3, SCREEN
                MOVE    R4, 8
:               MOVE    @R3++, @R2++
                SUB[M]  R4, R4, 1
        ?!Z     JMP     :-

                SUB[M]  R0, R1, 0x46    ; F
        ?Z      JMP     fill
                SUB[M]  R0, R1, 0x47    ; G
        ?Z      MOVE    @FONT_RAM+0x1FFF, 0x1234
                SUB[M]  R0, R1, 0x4F    ; O
        ?Z      MOVE    @OFFSET, 80
                SUB[M]  R0, R1, 0x4F    ; O
        ?Z      MOVE    @CURSOR, 0x400
                SUB[M]  R0, R1, 0x43    ; C
        ?Z      MOVE    @MODE, 1
                SUB[M]  R0, R1, 0x48    ; H
        ?!Z     JMP     loop
                HALT

fill            MOVE    R2, FONT_RAM
                MOVE    R3, 0x2000
:               AND     @R2, R2, 0xFFFF
                ADD     R2, R2, 1
                SUB[M]  R3, R3, 1
        ?!Z     JMP     :-
                MOVE    @FONT_BASE, FONT_RAM
                JMP     loop
