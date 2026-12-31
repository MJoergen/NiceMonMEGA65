; BASIC's machine (stage 10, issue #121, doc/BASIC.md, "The machine"):
; TI, SLEEP, FOREGROUND, BACKGROUND, CURSOR, RCURSOR, and CHAR, through the
; microsecond counter, the screen's registers, and the entries scr_color,
; scr_moveto, and scr_getxy.
;
; TI is the microsecond counter of nice_cpu's DEVICES.md §3, all 64 bits
; of it, read low word first, so that the two halves are of one moment.
; It counts from the start of the core, real time on a board and in
; niceemu, and a microsecond a step with --step-time.
;
; SLEEP waits on the counter, and polls the console meanwhile, as a
; program's statements do: CTRL-C breaks it, and CONT goes on after it.
; Each round writes the microseconds left, up to SLEEP_STEP, to
; TIME_SKIP, which niceemu with --step-time skips at once, and which a
; board and niceemu without it ignore, so that a test of SLEEP takes no
; real time.
;
; The colors are those of a screen word: the foreground in bits 19..8
; and the background in bits 31..20, each of 4 bits of red, green, and
; blue. A color's number of 0 to 15 is one of BASIC 65's 16, PALETTE, and
; three numbers of 0 to 15 are the red, the green, and the blue.
;
; CHAR writes the screen's words itself, past scr_moveto and putc, and
; SCRCHR and SCRCOL read them (issue #196).
;
; The cursor's style is bit 5 of SCR_CTL, which blinks it, and bit 4,
; which makes it small. main shows it again, blinking, at each READY.
;
; USR(A, X1, ...) calls the routine at A as a C function of nice_cpu's
; ABI.md (issue #179), with up to four words in R1 to R4, and gives its R1
; as a signed word. Unlike SYS, it prints nothing, and restores nothing
; of the screen, the font, the mode word, or the network, so that a
; program calls it many times a second. BASIC keeps its own registers,
; R8 to R12 and the SR, across the call itself, and moves the numbers
; that pend on the FPU's stack to the processor's stack meanwhile, so
; that the routine has the FPU's whole stack. A word of 0 at A is the
; error No program, with A in V_UADDR for its message.
;
; SPRITE, MOVSPR, SPRCOLOR, and SPRDEF (issue #192) write the sprites'
; words of nice_cpu's DEVICES.md §13 in the block for video: a sprite's
; position and control word, its palette, and the bitmaps. Bit 8 of the
; mode word shows the sprites: SPRITE N, ON sets it, and SPRITE OFF
; clears it. Nothing else of BASIC changes them, so a program that ends
; or stops leaves its sprites on the screen, and the return to the
; monitor after SYS hides them, as it writes 0 to the mode word. Each
; statement first checks that the system has the sprites, as a board
; without them, the Nexys4DDR, has RAM in the block for video.
;
; SPRCHAR (issue #265) writes text into a bitmap, from the glyphs of the
; font that the screen shows, at half their size, which is the size of
; the screen's text, as a sprite's pixel is two of the screen's each way.
;
; GRAPHIC, DOT, RDOT, and PALETTE (issue #204) show the chunky mode, the
; bitmap mode, and the high-resolution mode (issue #255) of the mode
; word's bits 7..0, and write and read their pixels in the PIC_WORDS or
; HIRES_WORDS words from SCREEN, which the text's words begin.
; The end of a run shows the text again, before its message, and clears
; it, as it holds the top of the picture: gr_stop, which err, brk, STOP,
; END, and the debugger's stops call, keeps the mode in V_GMODE for CONT
; and STEP, and main's gr_text clears what a line typed showed. A board
; without the modes, the Nexys4DDR, keeps 0 in the mode word, which
; GRAPHIC and PALETTE try, and which is the error No graphics.
;
; FONT and CHARDEF (issue #270) are a program's own characters, on every
; board: FONT ON and OFF choose the font RAM or the character ROM, FONT
; CLR copies the ROM to the RAM, and CHARDEF writes a glyph's rows.
; gr_stop shows the ROM again at the end of a run, so that the prompt is
; readable whatever the font RAM holds, with the font shown in bit 8 of
; V_GMODE for CONT and STEP. main shows the ROM after a program that ended
; without gr_stop, past its last line or in NEW, and leaves the font after
; a line typed, so that a FONT ON typed stays.

TIME_LO         .EQU    0xFFFFFF44      ; the microsecond counter, bits 31..0, which a read snaps
TIME_HI         .EQU    0xFFFFFF45      ; and bits 63..32 of the snapshot
TIME_SKIP       .EQU    0xFFFFFF5F      ; the microseconds that niceemu --step-time skips
SCR_CTL         .EQU    0xFFFFFF80      ; the screen's state: bit 6 shows the cursor,
CUR_SHOW        .EQU    0x40
CUR_STYLE       .EQU    0x30            ; bit 5 blinks it, and bit 4 makes it small
FPU_MUL         .EQU    0x12            ; the FPU's commands: MUL,
FPU_UTOF        .EQU    0x29            ; UTOF,
FPU_FTOI        .EQU    0x2A            ; and FTOI
SLEEP_STEP      .EQU    10000           ; the microseconds skipped at a time
T_TI            .EQU    K_FN*K+0x400000  ; TI's token
T_OFF           .EQU    K_SEP*K+6       ; OFF's, after CURSOR
V_UADDR         .EQU    0xFFFFED6C      ; the address of USR's No program
SCR_MODE        .EQU    0xFFFFFF87      ; the mode word: bit 8 shows the sprites
SPR_SHOW        .EQU    0x100
SPR_POS         .EQU    0xFFFD0000      ; sprite N's position at 2N,
SPR_CTL         .EQU    0xFFFD0001      ; its control word at 2N: bit 31 shows it, bits 6..0 its bitmap,
SPR_PAL         .EQU    0xFFFD1000      ; its palette at 16N,
SPR_BITMAP      .EQU    0xFFFD4000      ; and bitmap B at 128B, 4 words a row, or 8 for two of 8 bits a pixel
SPR_N           .EQU    128             ; the sprites, and the bitmaps
SPR_BITS        .EQU    0xD98BAC        ; the bits of SPRITE's P, EX, EY, MX, MY, and C, from the low end
SCR_FONT        .EQU    0xFFFFFF86      ; the font base: FONT_RAM shows the font RAM, and any other value
FONT_RAM        .EQU    0xFFFE0000      ; the character ROM, FONT_ROM, a glyph of code C at 32C in each,
FONT_ROM        .EQU    0xFFFE2000      ; 32 rows of 16 pixels, the leftmost in bit 15
GR_MODES        .EQU    0xFF            ; the mode word's bits of the mode: 0 the text, 1 the chunky mode, 2 the bitmap mode, 3 the high-resolution mode
GR_KEEP         .EQU    0x300           ; and those that a change of the mode keeps: bit 8, the sprites, and bit 9, the attributes of the text
GR_PAL          .EQU    0xFFFD2000      ; the bitmap mode's palette, 256 words of 0x00RRGGBB
V_GMODE         .EQU    0xFFFFEE3D      ; the mode at the last stop, which CONT and STEP show again,
GF_FONT         .EQU    0x100           ; and this bit of it, for the font RAM shown then
V_WIN           .EQU    0xFFFFE7DE      ; the WINDOW, its corners, or 0 for none (issue #227)
V_WCUR          .EQU    0xFFFFE7DF      ; the window's cursor: its column plus its row times 0x10000
USR_ARGS        .EQU    4               ; USR's words after A, in R1 to R4

; TI: the microsecond counter, on the FPU's stack, which primary's p_fn
; comes to
p_ti
                MOVE    @FPU_X_LO, @TIME_LO
                MOVE    @FPU_X_HI, @TIME_HI
                MOVE    @FPU_CMD, FPU_UTOF
                RET

; SLEEP S: S seconds, of which a fraction counts to the microsecond. A
; negative S is an Illegal quantity. R9 and R10 hold the counter's value
; at the end, which poll_tick and con_key keep. ON FRAME's handler runs in
; the wait, from a frame that keeps the end, and its RETURN waits on.
st_sleep
                CALL    eval_num
                CALL    stmt_end
                MOVE    R1, @FPU_STATUS
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     JMP     :+              ; 0 and -0: no wait
                AND[M]  R0, R1, FPU_NEGATIVE
        ?!Z     JMP     err_quant
:
                MOVE    @FPU_X_W, 1000000
                MOVE    @FPU_CMD, FPU_MUL
                MOVE    @FPU_CMD, FPU_FTOI
                MOVE    R9, @FPU_X_LO
                MOVE    R10, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                ADD[M]  R9, R9, @TIME_LO
                ADD[C]  R10, R10, @TIME_HI
                MOVE    R8, @V_TP       ; the break key goes on after SLEEP
sleep_wait
                CALL    poll_tick
                SUB[M]  R1, R9, @TIME_LO
                SUB[MC] R2, R10, @TIME_HI
        ?N      RET                     ; past the end
                CALL    f_due           ; ON FRAME's handler, before the rest
        ?!Z     JMP     sleep_frame
                SUB[M]  R1, R9, @TIME_LO
                SUB[MC] R2, R10, @TIME_HI
                TST     R2
        ?!Z     MOVE    R1, SLEEP_STEP
                CMP     R1, SLEEP_STEP
        ?!C     MOVE    R1, SLEEP_STEP
                TST     R1
        ?Z      RET                     ; at the end
                MOVE    @TIME_SKIP, R1
                JMP     sleep_wait
sleep_frame
                MOVE    R11, GOSUB_TAG+FH_WORDS*SIZE1+FH_MARK+FH_SLEEP
                JMP     f_call          ; whose RETURN goes on at sleep_wait

; POINTER(V): the address of the value of V, a variable or an element of
; an array (issue #206): of a number's double, the low word first, of an
; element's word in an array with %, or of a string's first character,
; one a word. A variable with no value is an Undefined variable.
p_pointer
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                SHR     R2, @R8, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     :+
                CALL    lv_def
                AND     R2, R1, 0x3FFFFFFF  ; without INT_VAR and WORD_CELL
                TST     R1
        ?!N     CMP     @1[R2], 0xFFFFFFFF
                JMP     :++
:
                CALL    lv_sdef
                MOVE    R2, @R1
                CMP     @1[R1], 0xFFFFFFFF
:
        ?Z      JMP     err_undef
                CALL    rpar
                MOVE    @FPU_X_W, R2
                RET

; FRAME: the frame counter, unsigned, on the FPU's stack, which
; primary's p_fn comes to
p_frame
                MOVE    @FPU_X_LO, @FRAME_CNT
                CLR     @FPU_X_HI
                MOVE    @FPU_CMD, FPU_UTOF
                RET

; FOREGROUND N and FOREGROUND R, G, B: the color of the characters put
; from now on; BACKGROUND likewise their background. R11 is the color's
; shift in the screen word, and R12 the bits of the other color, which
; stay.
st_fg
                MOVE    R11, 8
                MOVE    R12, 0xFFF00000
                JMP     color
st_bg
                MOVE    R11, 20
                MOVE    R12, 0x000FFF00
color
                CLR     R10
                CALL    color_part
                CMP     @R8, T_COMMA
        ?Z      JMP     :+
                MOVE    R10, @PALETTE[R10]  ; one of the 16
                JMP     :++
:
                CMP     @R8++, T_COMMA  ; red, green, and blue
        ?!Z     JMP     err_syntax
                CALL    color_part
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    color_part
:
                CALL    stmt_end
                SHL     R10, R10, R11
                CLR     R1
                CALL    SCR_COLOR       ; the color now, which scr_color
                AND     R1, R1, R12     ; changes only in R1 and R2
                OR      R1, R1, R10
                JMP     SCR_COLOR       ; which returns to run_next

; color_part: R10 times 16, plus a number of 0 to 15 at R8, else an
; Illegal quantity. Uses R1-R7 and R9.
color_part
                CALL    eval_word
                CMP     R1, 16
        ?!C     JMP     err_quant
                SHL     R10, R10, 4
                OR      R10, R10, R1
                RET

; BASIC 65's 16 colors, the C65's palette at its start, as screen words'
; 4 bits of red, green, and blue: black, white, red, cyan, purple,
; green, blue, yellow, orange, brown, light red, dark gray, gray, light
; green, light blue, and light gray
PALETTE
                .DAT    0x000, 0xFFF, 0xF00, 0x0FF, 0xF0F, 0x0F0, 0x00F, 0xFF0
                .DAT    0xF60, 0xA40, 0xF77, 0x555, 0x888, 0x9F9, 0x99F, 0xBBB

; CHAR C, R, A$ [, F [, B]]: the characters of A$ written to the
; screen's words from column C of row R on, in the foreground F and the
; background B, colors 0 to 15, by default those of scr_color (issue
; #196). The cursor stays, and nothing scrolls: only the characters in
; columns 0 to 79 of a row 0 to 31 are written, so C and R may be off
; the screen. A control character is written as its glyph, and CHR$(0)
; too. R10 is the color, bits 31..8 of a screen word.
st_char
                CALL    eval_word       ; C
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; R
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sexpr           ; A$
                CALL    ch_now
                CMP     @R8, T_COMMA
        ?!Z     JMP     ch_write
                MOVE    R8++, R8
                CALL    ch_color        ; F
                AND     R10, R10, 0xFFF000FF
                SHL     R1, R1, 8
                OR      R10, R10, R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     ch_write
                MOVE    R8++, R8
                CALL    ch_color        ; B
                AND     R10, R10, 0x000FFFFF
                SHL     R1, R1, 20
                OR      R10, R10, R1
ch_write
                CALL    stmt_end
                AND     R10, R10, 0xFFFFFF00
                POP     R4              ; R
                POP     R5              ; C
                CALL    s_top           ; R1 the characters, R2 their count
                CALL    s_drop
                CMP     R4, ROWS
        ?!C     RET                     ; off the screen
                SHL     R3, R4, 6       ; 80 R
                SHL     R4, R4, 4
                ADD     R4, R4, R3
                ADD     R4, R4, SCREEN
:
                DEC[M]  R2, R2
        ?N      RET
                CMP     R5, 80
        ?C      AND     R3, @R1, 0xFF   ; a column on the screen
        ?C      ADD     R6, R4, R5
        ?C      OR      @R6, R10, R3
                MOVE    R1++, R1
                MOVE    R5++, R5
                JMP     :-

; ch_now: R10 the color of scr_color. Uses R1 and R2.
ch_now
                CLR     R1
                CALL    SCR_COLOR       ; the color now, which scr_color
                MOVE    R10, R1         ; changes only in R1 and R2
                JMP     SCR_COLOR

; SCROLL C1, R1, C2, R2: the rectangle of the screen's words from column
; C1 of row R1 to column C2 of row R2, both in it, up by a row, with
; blanks in the colors of scr_color in its last row (issue #226). The
; cursor stays, as for CHAR. A corner off the screen, or the second left
; of the first or above it, is an Illegal quantity. R11 is the address of
; the first corner, and R12 its column.
st_scroll
                CALL    sc_corner
                MOVE    R11, R3
                MOVE    R12, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sc_corner
                SUB[M]  R12, R1, R12    ; the columns less 1
        ?N      JMP     err_quant
                SUB     R5, R3, R12     ; the last row
                CMP     R5, R11
        ?C      JMP     err_quant
                CALL    stmt_end
                CALL    ch_now
                AND     R10, R10, 0xFFFFFF00
                OR      R10, R10, 0x20
sc_row
                MOVE    R4, R12
                CMP     R11, R5
        ?Z      JMP     :++
:
                ADD     R3, R11, R4
                MOVE    @R3, @80[R3]
                DEC[M]  R4, R4
        ?!N     JMP     :-
                ADD     R11, R11, 80
                JMP     sc_row
:
                ADD     R3, R11, R4
                MOVE    @R3, R10
                DEC[M]  R4, R4
        ?!N     JMP     :-
                RET
; sc_corner: R1 the column, R2 the row, and R3 the address of the corner
; C, R at R8.
; scr_cell: R3 the address of column R1 of row R3, else an Illegal
; quantity. Uses R4.
sc_corner
                CALL    eval_word
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word
                MOVE    R3, R1
                MOVE    R2, R1
                POP     R1
scr_cell
                CMP     R1, 80
        ?C      CMP     R3, ROWS
        ?!C     JMP     err_quant
                SHL     R4, R3, 6       ; 80 R
                SHL     R3, R3, 4
                ADD     R3, R3, R4
                ADD     R3, R3, R1
                ADD     R3, R3, SCREEN
                RET

; WINDOW C1, R1, C2, R2: PRINT inside the rectangle from column C1 of
; row R1 to column C2 of row R2, both in it, and WINDOW alone the whole
; screen again (issue #227). V_WIN is C1 plus 0x80, C2 times 0x100, R1
; times 0x10000, and R2 times 0x1000000, or 0 for none, and V_WCUR the
; window's cursor, its column plus its row times 0x10000, on the screen,
; at its top left corner at first. A corner off the screen, or the
; second left of the first or above it, is an Illegal quantity. The
; window ends at READY., at a run's end or stop, and at RUN, CLR, NEW,
; and GRAPHIC.
st_window
                CLR     @V_WIN
                CALL    at_end
        ?Z      JMP     stmt_end
                CALL    w_corner
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    w_corner
                MOVE    R6, R1
                CALL    stmt_end
                POP     R5
                AND     R1, R5, 0xFF
                AND     R2, R6, 0xFF
                CMP     R2, R1
        ?C      JMP     err_quant       ; C2 left of C1
                SHR     R1, R5, 16
                SHR     R2, R6, 16
                CMP     R2, R1
        ?C      JMP     err_quant       ; R2 above R1
                MOVE    @V_WCUR, R5
                SHL     R1, R6, 8
                OR      R1, R1, R5
                OR      @V_WIN, R1, 0x80
                RET
; w_corner: R1 the column plus the row times 0x10000 of the corner at R8
w_corner
                CALL    sc_corner
                SHL     R2, R2, 16
                OR      R1, R1, R2
                RET

; w_putc: putc's character R1 in the WINDOW: to the line as mon_putc
; puts it, and on the screen at the window's cursor, V_WCUR, in the
; colors of scr_color, with the screen's cursor moved there. The cursor
; goes to the next row past the window's right edge, and the window alone
; scrolls past its last row, whose rows go into no history. CR goes to
; the left edge, LF to the next row, TAB to the next column of 8 from the
; left edge, and BS a column back; the other control codes and 0x7F put
; nothing. Uses R1-R4, as mon_putc.
w_putc
                AND     R1, R1, 0xFF
                PUSH    R1
                MOVE    R1, MON_OUT_LINE
                CALL    MON_OUT         ; the line alone
                PUSH    R1              ; the outputs before
                AND[M]  R0, R1, MON_OUT_LINE
                MOVE    R1, @1[SP]
        ?!Z     CALL    MON_PUTC
                MOVE    R1, @SP
                CALL    MON_OUT         ; the outputs again
                POP     R2
                POP     R1
                AND[M]  R0, R2, MON_OUT_SCREEN
        ?Z      RET
                AND     R2, @V_WCUR, 0xFFFF  ; the column
                SHR     R3, @V_WCUR, 16  ; and the row
                CMP     R1, 0x20
        ?C      JMP     w_ctl
                CMP     R1, 0x7F
        ?Z      RET
                PUSH    R1
                PUSH    R2
                CLR     R1
                CALL    SCR_COLOR       ; the color now, which scr_color
                PUSH    R1              ; changes only in R1 and R2
                CALL    SCR_COLOR
                POP     R4
                POP     R2
                POP     R1
                OR      R4, R4, R1      ; the screen's word
                SHL     R1, R3, 2
                ADD     R1, R1, R3
                SHL     R1, R1, 4       ; 80 times the row
                ADD     R1, R1, R2
                MOVE    @SCREEN[R1], R4
                MOVE    R2++, R2
w_edge
                SHR     R1, @V_WIN, 8
                AND     R1, R1, 0xFF
                CMP     R1, R2
        ?C      JMP     w_next          ; past the right edge
                JMP     w_set
w_ctl
                CMP     R1, 0x0D
        ?Z      AND     R2, @V_WIN, 0x7F
        ?Z      JMP     w_set
                CMP     R1, 0x0A
        ?Z      JMP     w_next
                CMP     R1, 0x08
        ?Z      JMP     :+
                CMP     R1, 0x09
        ?!Z     RET
                AND     R1, @V_WIN, 0x7F  ; TAB
                SUB     R2, R2, R1
                OR      R2, R2, 7
                MOVE    R2++, R2
                ADD     R2, R2, R1
                JMP     w_edge
:
                AND     R1, @V_WIN, 0x7F  ; BS
                CMP     R1, R2
        ?C      DEC     R2, R2
                JMP     w_set
; w_next: the left edge of the next row, after a scroll at the last
w_next
                AND     R2, @V_WIN, 0x7F
                MOVE    R3++, R3
                SHR     R1, @V_WIN, 24
                CMP     R1, R3
        ?!C     JMP     w_set
                MOVE    R3, R1
                CALL    w_scroll
; w_set: the window's cursor at column R2 of row R3, and the screen's
w_set
                SHL     R1, R3, 16
                OR      @V_WCUR, R1, R2
                MOVE    R1, R2
                MOVE    R2, R3
                JMP     SCR_MOVETO
; w_scroll: the window up by a row, as SCROLL moves it, with blanks in
; its last row. Uses R1 and R4.
w_scroll
                PUSH    R2
                PUSH    R3
                PUSH    R5
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    ch_now
                AND     R10, R10, 0xFFFFFF00
                OR      R10, R10, 0x20
                SHR     R3, @V_WIN, 16
                AND     R3, R3, 0xFF    ; the top row
                AND     R1, @V_WIN, 0x7F
                CALL    scr_cell
                MOVE    R11, R3         ; the top left corner
                SHR     R12, @V_WIN, 8
                AND     R12, R12, 0xFF
                SUB     R12, R12, R1    ; the columns less 1
                SHR     R3, @V_WIN, 24
                CALL    scr_cell
                MOVE    R5, R3          ; the last row's first word
                CALL    sc_row
                POP     R12
                POP     R11
                POP     R10
                POP     R5
                POP     R3
                POP     R2
                RET

; CLS: the screen cleared with scr_color, or in a WINDOW the window
; alone, a row at a time, and its cursor at its top left corner
st_cls
                MOVE[M] R1, @V_WIN
        ?Z      JMP     SCR_CLS
                SHR     R7, R1, 24
                SHR     R1, R1, 16
                AND     R1, R1, 0xFF
                SUB     R7, R7, R1      ; the rows less 1
:
                CALL    w_scroll
                DEC[M]  R7, R7
        ?!N     JMP     :-
                AND     R2, @V_WIN, 0x7F
                SHR     R3, @V_WIN, 16
                AND     R3, R3, 0xFF
                JMP     w_set

; ch_color: R1 the color 0 to 15 at R8, as a screen word's 12 bits, else
; an Illegal quantity. Uses R1-R7 and R9.
ch_color
                CALL    eval_word
                CMP     R1, 16
        ?!C     JMP     err_quant
                MOVE    R1, @PALETTE[R1]
                RET

; p_scr: SCRCHR(C, R) and SCRCOL(C, R), with C and R on the FPU's stack
; and R1 the token: the character of the screen's word at column C of
; row R, or its colors, bits 31..8, the background's red, green, and
; blue times 4096 plus the foreground's. Off the screen is an Illegal
; quantity. RDOT's token goes on to p_rdot. WADD(A, B), the sum of two
; words modulo 2^32, and ROR(X, N), X rotated right by N modulo 32 bits,
; come here too (issue #224), and so do MULH(A, B), bits 63..32 of the
; signed product, and SAR(X, N), X shifted right by N bits with its sign
; shifted in, with an N below 0 an Illegal quantity, as for >> (#279).
p_scr
                CMP     R1, T_RDOT
        ?Z      JMP     p_rdot
                PUSH    R1
                CALL    x_word          ; R
                MOVE    R3, R1
                CALL    x_word          ; C
                POP     R2
                CMP     R2, T_WADD
        ?Z      ADD     @FPU_X_W, R1, R3
        ?Z      RET
                CMP     R2, T_ROR
        ?Z      ROR     @FPU_X_W, R1, R3
        ?Z      RET
                CMP     R2, T_MULH
        ?Z      JMP     p_mulh
                CMP     R2, T_SAR
        ?Z      JMP     p_sar
                CALL    scr_cell
                MOVE    R1, @R3
                CMP     R2, T_SCRCOL
        ?!Z     AND     R1, R1, 0xFF
        ?Z      SHR     R1, R1, 8
                MOVE    @FPU_X_W, R1
                RET
p_mulh
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, R3
                MOVE    @FPU_X_W, @MPU_SHI
                RET
p_sar
                TST     R3
        ?N      JMP     err_quant
                C<0[M]  R0, R1, 1
                C>0     @FPU_X_W, R1, R3
                RET

; CURSOR ON, CURSOR OFF, and CURSOR [ON, | OFF,] C, R [, S]: the cursor
; shown or not, and at column C and row R, with the style S: 0 solid, 1
; blinking, as BASIC 65 has them, and 2 and 3 the same, small. The
; column and the row stop at the screen's last, as scr_moveto has them,
; and a negative one is an Illegal quantity. R11 is 1 for ON, 0 for OFF,
; and -1 for neither, R12 1 with a place, and R10 the style or -1.
st_cursor
                NOT     R11, R0
                CLR     R12
                NOT     R10, R0
                MOVE    R1, @R8
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_ON*0x100
        ?Z      ONE     R11
                CMP     R1, T_OFF
        ?Z      CLR     R11
                TST     R11
        ?N      JMP     cur_place       ; neither: the place
                MOVE    R8++, R8
                CALL    at_end
        ?Z      JMP     cur_set
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
cur_place
                CALL    cur_num         ; the column
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    cur_num         ; the row
                PUSH    R1
                ONE     R12
                CMP     @R8, T_COMMA
        ?!Z     JMP     cur_set
                MOVE    R8++, R8
                CALL    cur_num         ; the style
                CMP     R1, 4
        ?!C     JMP     err_quant
                MOVE    R10, R1
cur_set
                CALL    stmt_end
                MOVE    R1, @SCR_CTL
                TST     R11
        ?Z      AND     R1, R1, 0xFFFFFFBF  ; OFF
                CMP     R11, 1
        ?Z      OR      R1, R1, CUR_SHOW  ; ON
                TST     R10
        ?N      JMP     :+
                AND     R1, R1, 0xFFFFFFCF
                AND     R2, R10, 1      ; blinking
                SHL     R2, R2, 5
                OR      R1, R1, R2
                AND     R2, R10, 2      ; small
                SHL     R2, R2, 3
                OR      R1, R1, R2
:
                MOVE    @SCR_CTL, R1
                TST     R12
        ?Z      RET
                POP     R2
                POP     R1
                JMP     SCR_MOVETO      ; which returns to run_next

; cur_num: R1 a number at R8 of 0 or more, else an Illegal quantity. Uses
; R1-R7 and R9.
cur_num
                CALL    eval_word
                TST     R1
        ?N      JMP     err_quant
                RET

; RCURSOR C, R: the cursor's column to the variable C, and its row to R
st_rcursor
                CALL    lvalue
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    lvalue
                PUSH    R1
                CALL    stmt_end
                CALL    SCR_GETXY
                MOVE    @FPU_X_W, R2
                POP     R1
                CALL    store_var
                CALL    SCR_GETXY
                MOVE    @FPU_X_W, R1
                POP     R1
                JMP     store_var       ; which returns to run_next

; USR(A [, X1 [, X2 [, X3 [, X4]]]]): the routine at A called with the
; words X1 to X4 in R1 to R4, and those not given 0, and its R1 as a
; signed word on the FPU's stack, for primary's p_snum, with R8 after
; USR. Each argument is rounded toward zero, as a word of an argument
; is, and one that is no word is an Illegal quantity. Keeps R10-R12.
; Uses R1-R9.
f_usr
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                AND     R1, @FPU_STATUS, 0x1F
                PUSH    R1              ; the numbers that pend
:
                CALL    eval_num        ; A, and then each X
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                JMP     :-
:
                CALL    rpar
                AND     R6, @FPU_STATUS, 0x1F
                SUB     R6, R6, @SP     ; A and the Xs
                CMP     R6, USR_ARGS+2
        ?!C     JMP     err_syntax
                MOVE    R7, USR_ARGS+1
:
                CMP     R7, R6          ; a 0 for each X not given,
        ?Z      JMP     :+
                PUSH    R0
                DEC     R7, R7
                JMP     :-
:
                CALL    x_word          ; then the Xs from the last, and A
                PUSH    R1
                DEC[M]  R6, R6
        ?!Z     JMP     :-
                POP     R5              ; A
                POP     R1
                POP     R2
                POP     R3
                POP     R4
                TST     @R5
        ?Z      JMP     usr_none
                MOVE    R6, @SP
                DBL     R7, R6
                ADD     R7, R7, 8
                SUB     R7, SP, R7
                CMP     R7, @V_ELIM
        ?C      JMP     err_complex     ; no room for the numbers that pend
                MOVE    R7, R6
:
                DEC[M]  R7, R7          ; which go to the processor's stack,
        ?N      JMP     :+
                PUSH    @FPU_X_LO
                PUSH    @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                JMP     :-
:
                PUSH    R6              ; with their count again,
                PUSH    R8              ; and BASIC's registers
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                PUSH    R14
                CALL    R5
                POP     R14
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                MOVE    R7, R1          ; the result
                MOVE    @FPU_CMD, FPU_CLEAR  ; what the routine left
                POP     R6              ; the numbers that pend, back,
:
                DEC[M]  R6, R6
        ?N      JMP     :+
                POP     R2
                POP     R1
                MOVE    @FPU_X_LO, R1
                MOVE    @FPU_X_HI, R2
                JMP     :-
:
                POP     R1
                MOVE    @FPU_X_W, R7    ; and the result on top
                RET
usr_none
                MOVE    @V_UADDR, R5
                MOVE    R1, S_NOPRG
                JMP     err

; usr_msg: No program at A, A the word at V_UADDR, without a new line,
; for msg_text and SYS. Uses R1-R6.
usr_msg
                MOVE    R1, S_NOPRG
                CALL    puts_b
                MOVE    R1, S_UAT
                CALL    puts_b
                MOVE    R1, @V_UADDR
                JMP     _io_puthex      ; which returns to the caller

S_NOPRG         .ASCII_B 'No program'
S_UAT           .ASCII_B ' at '
                .DAT    0

; spr_check: back when the system has the sprites, else the error No
; sprites: bit 8 of the mode word is set, or reads back set after a write
; of it, which is undone (DEVICES.md §13.3). Uses R1 and R2.
spr_check
                MOVE    R1, @SCR_MODE
                AND[M]  R0, R1, SPR_SHOW
        ?!Z     RET
                OR      @SCR_MODE, R1, SPR_SHOW
                MOVE    R2, @SCR_MODE
                MOVE    @SCR_MODE, R1
                AND[M]  R0, R2, SPR_SHOW
        ?!Z     RET
                MOVE    R1, S_NOSPR
                JMP     err

; spr_num: R1 a number at R8 of 0 to 127, a sprite's or a bitmap's, else
; an Illegal quantity. Uses R1-R7 and R9.
spr_num
                CALL    eval_word
                CMP     R1, SPR_N
        ?!C     JMP     err_quant
                RET

; SPRITE N, ON [, B [, P, EX, EY, MX, MY, C]]: sprite N shown, with bitmap
; B, by default N, and the sprites with it. P puts it behind the
; foreground, EX and EY make it twice as wide and high, MX and MY mirror
; it (issue #205), and C gives it 8 bits a pixel, in the colors of the
; palette of PALETTE (issue #233), each where it is not 0, and 0 where it
; is left out; SPRITE N, OFF:
; sprite N hidden, the rest of its control word kept; SPRITE OFF: every
; sprite hidden, and the sprites with them. R10 is 2N, R11 the control
; word, and R12 the bits of the arguments still to come, 4 bits each.
st_sprite
                CALL    spr_check
                CMP     @R8, T_OFF
        ?Z      JMP     spr_alloff
                CALL    spr_num
                DBL     R10, R1
                MOVE    R11, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                MOVE    R1, @R8++
                CMP     R1, T_OFF
        ?Z      JMP     spr_off
                AND     R1, R1, 0xFFFFFF00
                CMP     R1, K_KW*K+I_ON*0x100
        ?!Z     JMP     err_syntax
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    spr_num         ; B
                MOVE    R11, R1
                MOVE    R12, SPR_BITS
spr_bit
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word
                AND[M]  R2, R12, 0xF    ; 0 after the last, whose comma is
        ?Z      JMP     err_syntax      ; a Syntax error
                ONE     R3
                SHL     R3, R3, R2
                SHR     R12, R12, 4
                TST     R1
        ?!Z     OR      R11, R11, R3
                JMP     spr_bit
:
                CALL    stmt_end
                OR      @SPR_CTL[R10], R11, 0x80000000
                OR      @SCR_MODE, @SCR_MODE, SPR_SHOW
                RET
spr_off
                CALL    stmt_end
                AND     @SPR_CTL[R10], @SPR_CTL[R10], 0x7FFFFFFF
                RET
spr_alloff
                MOVE    R8++, R8
                CALL    stmt_end
                AND     @SCR_MODE, @SCR_MODE, 0xFFFFFEFF
                MOVE    R1, 2*SPR_N
:
                SUB     R1, R1, 2
                AND     @SPR_CTL[R1], @SPR_CTL[R1], 0x7FFFFFFF
                TST     R1
        ?!Z     JMP     :-
                RET

; MOVSPR N, X, Y: sprite N's top left at (X, Y) of the grid of 640 by
; 512, each -32768 to 32767. R10 is 2N, and R11 the position word.
st_movspr
                CALL    spr_check
                CALL    spr_num
                DBL     R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    spr_coord       ; X
                AND     R11, R1, 0xFFFF
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    spr_coord       ; Y
                SHL     R1, R1, 16
                OR      R11, R11, R1
                CALL    stmt_end
                MOVE    @SPR_POS[R10], R11
                RET

; spr_coord: R1 a number at R8 of -32768 to 32767, else an Illegal
; quantity. Uses R1-R7 and R9.
spr_coord
                CALL    eval_word
                ADD     R2, R1, 0x8000
                CMP     R2, 0x10000
        ?!C     JMP     err_quant
                RET

; SPRCOLOR N, I, R, G, B: color I, 1 to 15, of sprite N's palette, its
; red, green, and blue each 0 to 255. R10 is the color's word in the
; palettes, R11 the color, and R12 the parts left.
st_sprcolor
                CALL    spr_check
                CALL    spr_num
                SHL     R10, R1, 4
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; I
                DEC     R2, R1
                CMP     R2, 15
        ?!C     JMP     err_quant
                ADD     R10, R10, R1
                CALL    rgb
                MOVE    @SPR_PAL[R10], R11
                RET

; rgb: R11 the color of the red, the green, and the blue at R8, each
; after a comma and 0 to 255, as 0x00RRGGBB, and the statement's end.
; Uses R1-R7, R9, and R12.
rgb
                CLR     R11
                MOVE    R12, 3
:
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word
                CMP     R1, 256
        ?!C     JMP     err_quant
                SHL     R11, R11, 8
                OR      R11, R11, R1
                DEC[M]  R12, R12
        ?!Z     JMP     :-
                JMP     stmt_end        ; which returns to the caller

; SPRDEF B, R, A$: row R, 0 to 31, of bitmap B from the 32 characters of
; A$, a pixel's color each, from the left: a hex digit, or . for 0,
; which is transparent; or with 64 characters, two a pixel, row R of the
; image of 8 bits a pixel in bitmaps B and B + 1, or B - 1 and B for an
; odd B, the leftmost pixel in a word's low byte (issue #233). Any other
; string is an Illegal quantity, and the row is written only when all of
; it is right. R10 is the row's first word, R11 the characters, and R12
; R, then the words to go, which are pushed until the last.
st_sprdef
                CALL    spr_check
                CALL    spr_num         ; B
                MOVE    R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; R
                CMP     R1, 32
        ?!C     JMP     err_quant
                MOVE    R12, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    k_string
        ?!Z     JMP     err_type
                MOVE    R11, R1
                CALL    stmt_end
                MOVE    R2, R11         ; the length, plus 1
:
                TST     @R2++
        ?!Z     JMP     :-
                SUB     R2, R2, R11
                CMP     R2, 33
        ?Z      JMP     spr_def4
                CMP     R2, 65
        ?!Z     JMP     err_quant
                AND     R10, R10, 0x7E  ; 8 bits a pixel: 8 words a row
                SHL     R10, R10, 7
                SHL     R1, R12, 3
                ADD     R10, R10, R1
                MOVE    R12, 8
spr_word8
                MOVE    R4, 4
:
                CALL    spr_digit
                SHL     R5, R1, 4
                CALL    spr_digit
                OR      R5, R5, R1
                SHL     R5, R5, 24      ; into the top byte, so that the
                SHR     R3, R3, 8       ; leftmost ends in the low one
                OR      R3, R3, R5
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                PUSH    R3
                DEC[M]  R12, R12
        ?!Z     JMP     spr_word8
                MOVE    R12, 8
                JMP     spr_pop
spr_def4
                SHL     R10, R10, 7     ; 4 bits a pixel: 4 words a row
                SHL     R1, R12, 2
                ADD     R10, R10, R1
                MOVE    R12, 4
spr_word
                MOVE    R4, 8
:
                CALL    spr_digit
                SHL     R3, R3, 4
                OR      R3, R3, R1
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                PUSH    R3
                DEC[M]  R12, R12
        ?!Z     JMP     spr_word
                MOVE    R12, 4
spr_pop
:
                DEC     R12, R12
                ADD     R1, R10, R12
                POP     @SPR_BITMAP[R1]
                TST     R12
        ?!Z     JMP     :-
                RET

; spr_digit: R1 the value of the character at R11, a hex digit in either
; case, or . for 0, and R11 past it, else an Illegal quantity. Uses R1
; and R2.
spr_digit
                MOVE    R2, @R11++
                CLR     R1
                CMP     R2, 0x2E        ; .
        ?Z      RET
                SUB     R1, R2, 0x30    ; 0
                CMP     R1, 10
        ?C      RET                     ; 0 to 9
                OR      R1, R2, 0x20    ; a to f, in either case
                SUB     R1, R1, 0x57    ; a, less 10
                CMP     R1, 10
        ?C      JMP     err_quant
                CMP     R1, 16
        ?!C     JMP     err_quant
                RET

; SPRCHAR B, C, R, A$ [, I]: the characters of A$ into bitmap B from
; column C, 0 to 3, of row R, 0 or 1, as text of the screen's size (issue
; #265). A character is 8 by 16 pixels of a bitmap, a word a row: every
; other row and every other pixel of its glyph of 16 by 32, rows 1, 3,
; and so on, and of each row bits 14, 12, and so on. A set pixel gets the
; color I, 1 to 15, by default 1, and a clear one 0, so all the pixels of
; a character's place are written. The characters past column 3 are
; dropped. The glyphs are those of the font shown: the font RAM while the
; font base selects it, else the character ROM. A number past its limits
; is an Illegal quantity, and nothing is written then. R10 is the first
; word of the next character in the bitmaps, R11 the font, and R12 the
; color; R9 points to the characters, and R7 counts those left.
st_sprchar
                CALL    spr_check
                CALL    spr_num         ; B
                SHL     R10, R1, 7
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; C
                CMP     R1, 4
        ?!C     JMP     err_quant
                ADD     R10, R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; R
                CMP     R1, 2
        ?!C     JMP     err_quant
                SHL     R1, R1, 6       ; 16 rows of 4 words
                ADD     R10, R10, R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    sexpr           ; A$
                ONE     R12
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word       ; I
                MOVE    R12, R1
                DEC     R1, R1
                CMP     R1, 15
        ?!C     JMP     err_quant
:
                CALL    stmt_end
                MOVE    R11, FONT_ROM
                CMP     @SCR_FONT, FONT_RAM
        ?Z      MOVE    R11, FONT_RAM
                CALL    s_top           ; R1 the characters, R2 their count
                CALL    s_drop
                MOVE    R9, R1
                MOVE    R7, R2
spc_char
                DEC[M]  R7, R7
        ?N      RET
                AND     R5, @R9++, 0xFF
                SHL     R5, R5, 5       ; the glyph, 32 rows
                ADD     R5, R5, R11
                MOVE    R6, R10
                MOVE    R4, 16          ; the rows left
spc_row
                MOVE    R1, @1[R5]      ; rows 1, 3, and so on
                ADD     R5, R5, 2
                CLR     R3
                MOVE    R2, 8           ; the pixels left
:
                SHL     R3, R3, 4
                AND[M]  R0, R1, 0x4000  ; bits 14, 12, and so on
        ?!Z     OR      R3, R3, R12
                SHL     R1, R1, 2
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                MOVE    @SPR_BITMAP[R6], R3
                ADD     R6, R6, 4
                DEC[M]  R4, R4
        ?!Z     JMP     spc_row
                MOVE    R10++, R10
                AND[M]  R0, R10, 3      ; 0 past column 3
        ?!Z     JMP     spc_char
                RET

S_NOSPR         .ASCII_B 'No sprites'

; FONT ON: the font RAM shown; FONT OFF: the character ROM shown; FONT
; CLR: the character ROM's glyphs copied to the font RAM, with the font
; shown as it was (issue #270)
st_font
                MOVE    R10, @R8++
                CALL    stmt_end
                CMP     R10, T_OFF
        ?Z      CLR     @SCR_FONT
        ?Z      RET
                AND     R10, R10, 0xFFFFFF00
                CMP     R10, K_KW*K+I_ON*0x100
        ?Z      MOVE    @SCR_FONT, FONT_RAM
        ?Z      RET
                CMP     R10, K_KW*K+I_CLR*0x100
        ?!Z     JMP     err_syntax
                MOVE    R1, FONT_ROM-FONT_RAM
:
                DEC     R1, R1
                MOVE    @FONT_RAM[R1], @FONT_ROM[R1]
                TST     R1
        ?!Z     JMP     :-
                RET

; CHARDEF C, R, N [, N ...]: row R, 0 to 31 from the top, of the glyph
; of code C, 0 to 255, in the font RAM, its 16 pixels in N, 0 to 0xFFFF,
; the leftmost in bit 15, and each further N the row after (issue #270).
; A number past its limits, and a row past 31, is an Illegal quantity,
; and nothing is written then: the rows are pushed until the statement's
; end. R10 is the first row's word in the font, R11 the word after the
; last row's, and R12 the rows left in the glyph.
st_chardef
                CALL    eval_word       ; C
                CMP     R1, 256
        ?!C     JMP     err_quant
                SHL     R10, R1, 5
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; R
                CMP     R1, 32
        ?!C     JMP     err_quant
                ADD     R10, R10, R1
                MOVE    R11, R10
                SUB     R12, 32, R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     err_syntax
:
                MOVE    R8++, R8        ; the comma
                CALL    eval_word       ; N
                CMP     R1, 0x10000
        ?!C     JMP     err_quant
                DEC[M]  R12, R12
        ?N      JMP     err_quant       ; past row 31
                PUSH    R1
                MOVE    R11++, R11
                CMP     @R8, T_COMMA
        ?Z      JMP     :-
                CALL    stmt_end
:
                DEC     R11, R11
                POP     @FONT_RAM[R11]
                CMP     R11, R10
        ?!Z     JMP     :-
                RET

; GRAPHIC N [, CLR]: mode N of the mode word shown, 0 the text, 1 the
; chunky mode, 2 the bitmap mode, 3 the high-resolution mode, and the
; bits of GR_KEEP, the sprites' and the attributes', kept. A mode that
; does not read back is the error No graphics, and the mode word as it
; was. Mode 3 takes the words of the monitor's history too, so its mark
; is cleared, gr_mark, and the monitor drops the history (issue #255).
; With CLR, the picture black,
; its words 0, and in the modes 2 and 3 the palette's colors 0 to 15
; those of FOREGROUND N; GRAPHIC 0 clears the text when it leaves a
; picture, and with CLR always. R10 is N, and R11 1 with CLR.
st_graphic
                CLR     @V_WIN
                CALL    eval_word
                CMP     R1, 4
        ?!C     JMP     err_quant
                MOVE    R10, R1
                CLR     R11
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                AND     R1, @R8++, 0xFFFFFF00
                CMP     R1, K_KW*K+I_CLR*0x100
        ?!Z     JMP     err_syntax
                ONE     R11
:
                CALL    stmt_end
                TST     R10
        ?Z      JMP     gr_zero
                CALL    gr_try
        ?!Z     JMP     err_nogr
                CMP     R10, 3
        ?Z      CALL    gr_mark
                TST     R11
        ?Z      RET
                MOVE    R1, PIC_WORDS
                CMP     R10, 3
        ?Z      MOVE    R1, HIRES_WORDS
:
                DEC     R1, R1
                CLR     @SCREEN[R1]
                TST     R1
        ?!Z     JMP     :-
                CMP     R10, 1          ; the chunky mode has no palette
        ?Z      RET
                MOVE    R5, 16          ; BASIC 65's 16 colors, each 4 bits to 8
:
                DEC     R5, R5
                MOVE    R1, @PALETTE[R5]
                CLR     R2
                MOVE    R3, 3
:
                SHR     R4, R1, 8
                AND     R4, R4, 15
                SHL     R2, R2, 8
                OR      R2, R2, R4
                SHL     R4, R4, 4
                OR      R2, R2, R4
                SHL     R1, R1, 4
                DEC[M]  R3, R3
        ?!Z     JMP     :-
                MOVE    @GR_PAL[R5], R2
                TST     R5
        ?!Z     JMP     :--
                RET
gr_zero
                AND[M]  R0, @SCR_MODE, GR_MODES
        ?!Z     ONE     R11             ; a picture's end
                AND     @SCR_MODE, @SCR_MODE, GR_KEEP
                TST     R11
        ?!Z     JMP     gr_cls
                RET

; gr_try: mode R10 written to the mode word, with the bits of GR_KEEP kept,
; and Z when it reads back so, else the mode word as it was in it again.
; R2 is the mode word as it was. Uses R1 and R2.
gr_try
                MOVE    R2, @SCR_MODE
                AND     R1, R2, GR_KEEP
                OR      R1, R1, R10
                MOVE    @SCR_MODE, R1
                CMP     R1, @SCR_MODE
        ?!Z     MOVE    @SCR_MODE, R2
                RET

; gr_stop: at a run's end or stop, before its message, no WINDOW, the
; mode and the font in V_GMODE for CONT and STEP, the character ROM shown,
; and gr_text. gr_text: the text shown and
; cleared, if a picture is, the bits of GR_KEEP kept, for main. gr_cls: the
; text cleared, as CLS does, but with the cursor as it was. Uses R1 and
; R3.
gr_stop
                CLR     @V_WIN          ; no WINDOW, which CONT does not bring back
                AND     R1, @SCR_MODE, GR_MODES
                CMP     @SCR_FONT, FONT_RAM
        ?Z      OR      R1, R1, GF_FONT
                MOVE    @V_GMODE, R1
                CLR     @SCR_FONT       ; the character ROM
gr_text
                AND[M]  R0, @SCR_MODE, GR_MODES
        ?Z      RET
                AND     @SCR_MODE, @SCR_MODE, GR_KEEP
gr_cls
                PUSH    @SCR_CTL
                CALL    SCR_CLS
                POP     @SCR_CTL
                RET

; gr_cont: the mode and the font of the last stop shown again, for CONT,
; with the history's mark cleared as GRAPHIC 3 does. gr_mark: the mark of
; the monitor's history cleared, if it is there, also where the picture
; leaves that word alone, so that the monitor finds it gone and drops the
; history. Another word there is the picture's own, as the monitor writes
; the mark only with a row that leaves the screen while the text shows,
; and stays: a stop and CONT, or GRAPHIC 3 again, keep its 8 pixels.
; Uses R1 and R2.
gr_cont
                MOVE    R2, @V_GMODE
                CLR     @SCR_FONT
                AND[M]  R0, R2, GF_FONT
        ?!Z     MOVE    @SCR_FONT, FONT_RAM
                AND     R2, R2, GR_MODES
                CMP     R2, 3
        ?Z      CALL    gr_mark
                AND     R1, @SCR_MODE, GR_KEEP
                OR      @SCR_MODE, R1, R2
                RET
gr_mark
                CMP     @HIST_MARK, HIST_MAGIC
        ?Z      CLR     @HIST_MARK
                RET

; DOT X, Y, C: the pixel at column X and row Y of the picture shown set
; to C: in the chunky mode a color 0xRGB of 0 to 4095, its word's bits
; 31..20, with the rest 0, and in the bitmap mode an index of 0 to 255
; into the palette, its byte, or in the high-resolution mode of 0 to 15,
; its 4 bits. A pixel off the picture is not written, and
; another C is an Illegal quantity.
st_dot
                CALL    eval_word       ; X
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; Y
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; C
                MOVE    R10, R1
                CALL    stmt_end
                POP     R5
                POP     R4
                CALL    gr_addr
                CMP     R10, R6
        ?!C     JMP     err_quant
                TST     R7              ; off the picture: nothing
        ?Z      RET
                CMP     R3, 1
        ?!Z     JMP     :+
                SHL     R10, R10, 20
                MOVE    @R1, R10
                RET
:
                DEC     R3, R6          ; the word's other pixels stay
                SHL     R3, R3, R2
                NOT     R3, R3
                AND     R3, R3, @R1
                SHL     R10, R10, R2
                OR      @R1, R3, R10
                RET

; p_rdot: RDOT(X, Y), with X and Y on the FPU's stack: the color of the
; pixel at column X and row Y, as DOT takes it. Off the picture is an
; Illegal quantity.
p_rdot
                CALL    x_word          ; Y
                MOVE    R5, R1
                CALL    x_word          ; X
                MOVE    R4, R1
                CALL    gr_addr
                TST     R7
        ?Z      JMP     err_quant
                SHR     R1, @R1, R2
                DEC     R6, R6          ; the pixel's bits alone
                AND     R1, R1, R6
                MOVE    @FPU_X_W, R1
                RET

; gr_addr: the pixel at column R4 and row R5 of the picture shown: R1
; its word, R2 the shift of its bits, R3 the mode, 1 to 3, R6 its count
; of colors, and R7 1 when the pixel is on the picture, else 0. The text
; is the error No graphics. Uses R1-R3, R6, and R7.
gr_addr
                CLR     R7
                AND     R3, @SCR_MODE, GR_MODES
                CMP     R3, 1
        ?Z      JMP     :+
                CMP     R3, 3
        ?Z      JMP     :++
                CMP     R3, 2
        ?!Z     JMP     err_nogr
                MOVE    R6, 256         ; the bitmap mode: byte X mod 4 of
                CMP     R5, 256         ; word 80 Y + X / 4
        ?C      CMP     R4, 320
        ?C      ONE     R7
                SHL     R1, R5, 6
                SHL     R2, R5, 4
                ADD     R1, R1, R2
                SHR     R2, R4, 2
                ADD     R1, R1, R2
                ADD     R1, R1, SCREEN
                AND     R2, R4, 3
                SHL     R2, R2, 3
                RET
:
                MOVE    R6, 4096        ; the chunky mode: word 160 Y + X,
                CMP     R5, 128         ; the color in bits 31..20
        ?C      CMP     R4, 160
        ?C      ONE     R7
                SHL     R1, R5, 7
                SHL     R2, R5, 5
                ADD     R1, R1, R2
                ADD     R1, R1, R4
                ADD     R1, R1, SCREEN
                MOVE    R2, 20
                RET
:
                MOVE    R6, 16          ; the high-resolution mode: the 4 bits
                CMP     R5, 512         ; X mod 8 of word 80 Y + X / 8
        ?C      CMP     R4, 640
        ?C      ONE     R7
                SHL     R1, R5, 6
                SHL     R2, R5, 4
                ADD     R1, R1, R2
                SHR     R2, R4, 3
                ADD     R1, R1, R2
                ADD     R1, R1, SCREEN
                AND     R2, R4, 7
                SHL     R2, R2, 2
                RET

; PALETTE I, R, G, B: color I, 0 to 255, of the palette of the bitmap
; mode, whose first 16 are the high-resolution mode's,
; its red, green, and blue each 0 to 255, in any mode, when the system
; has the bitmap mode, else the error No graphics. R10 is I.
st_palette
                MOVE    R10, 2
                CALL    gr_try
        ?!Z     JMP     err_nogr
                MOVE    @SCR_MODE, R2
                CALL    eval_word
                CMP     R1, 256
        ?!C     JMP     err_quant
                MOVE    R10, R1
                CALL    rgb
                MOVE    @GR_PAL[R10], R11
                RET

; err_nogr: the error No graphics, of a statement that needs a picture,
; or a system without the modes
err_nogr
                MOVE    R1, S_NOGR
                JMP     err

S_NOGR          .ASCII_B 'No graphics'
