; BASIC's screen editor (issue #118, doc/BASIC.md, "The screen editor"),
; which the Makefile joins after basic_dis.nasm (basic.nasm's header).
; getline reads BASIC's line from the screen: the cursor keys move over
; it, typing inserts, DEL deletes to the left, and RETURN takes the
; logical line that the cursor is in, the rows that go on from the row
; above, as scr_links has them, up to EDIT_MAX characters. A position in
; a logical line is its offset from the line's first row, 80 a row, as
; the screen's words of the rows follow each other. Its variables,
; V_ECOL, V_ESR, V_ESC, V_EMOV, V_EKEY, V_EWANT, V_ETR, and V_ETC, are
; in basic.nasm.

PAGE            .EQU    ROWS-2          ; the rows of Page Up and Page Down, a page less two
SCR_LAST        .EQU    SCREEN+SCR_WORDS-80  ; the screen's last row
SCR_X           .EQU    0xFFFFFF81      ; the cursor's column on the display,
SCR_Y           .EQU    0xFFFFFF82      ; its row,
SCR_OFFS        .EQU    0xFFFFFF85      ; and the display offset, in words

; The moves (issue #187). The scrollback and the screen are one text, as
; vim's buffer, and the rows shown are its window: the screen's rows are
; the text's rows 0 to ROWS-1, and the scrollback's -1, the newest, and
; up. R7 is the rows shown back, and the text's row R2 is the display's
; row R2 + R7. The cursor keys left and right move within the logical
; line and stop at its ends; up and down move to the logical line above
; or below, at the position V_EWANT, which a key other than these moves
; sets back to -1, and the next of them takes from the cursor. While the
; view shows rows back, R7 not 0, the scrollback keeps no links, so a
; line is a row, on the screen's rows of the view too, and the cursor is
; in V_ETR and V_ETC alone: the screen's cursor stays where it was. A key
; other than the moves, and Page Down to the screen, go back to it; the
; cursor key down that scrolls the view to the screen puts it on the
; screen's last row. The display shows the cursor where it is (gl_show),
; so the monitor's cursor registers are written here while rows back are
; shown.

; getline: the line of BASIC at V_LINE, up to EDIT_MAX characters and a
; 0, from the screen, with the keys typed ahead first. RETURN takes the
; logical line of the cursor, from the position where the first key came
; when it is that line, as after INPUT's prompt, else from its start. A
; line of more than EDIT_MAX characters, as LIST may show one, is a Line
; too long, err_long, as it is for LOAD, and is not taken shortened.
; The cursor keys, HOME, ESC [ H, and Page Up and Page Down move the
; cursor, as vim, through the screen and the scrollback (issue #187,
; the moves above); DEL and BS delete to the left within the line; TAB
; completes the name of a file of the card (fs_complete) at the end of
; the line's text or after it; and CTRL-C empties the line, or is a
; break at INPUT when R1 is not 0. A key other than the moves shows the
; screen again, with the cursor where it was in it; an ESC with another
; sequence, or alone, is dropped. A key typed at the end of the
; line's text goes to the line as well, as before; after any other key,
; or when the line had text after the cursor at the first key, the line
; is sent again at RETURN, and only the screen shows the moves. While it
; waits for the first key, the address that DHCP gets in the background
; is shown, but only in a line with no text: not after AUTO's number,
; INPUT's prompt, or the line that ed_redo shows again, nor on a row with
; text from before, which it would go over. The line starts on blanks
; after READY., AUTO's number, INPUT's prompt, and the line that ed_redo
; shows again (ed_fresh), so only the row after a line that was stored
; keeps its text, the next line of a listing, which RETURN enters again.
; Uses R1-R10.
getline
                MOVE    R10, R1         ; INPUT's
                CLR     R7              ; the rows shown back
                CLR     @V_EKEY
                CLR     @V_EMOV
                MOVE    @V_EWANT, -1    ; no position kept
                CLR     R1              ; the color, from scr_color
                CALL    SCR_COLOR
                MOVE    @V_ECOL, R1
                CALL    SCR_COLOR
gl_key
                TST     @V_EKEY
        ?!Z     JMP     :+
                CALL    ed_ext          ; before the line's first key, and with
                MOVE    R1, 3           ; no text in the line: wait, and show
                TST     R6              ; what DHCP gets, which goes over the
        ?Z      JMP     :++             ; line from its start (con_key)
:
                ONE     R1              ; wait
:
                CALL    key
                TST     @V_EKEY
        ?!Z     JMP     gl_have
                PUSH    R1              ; where the line starts: at the first key
                CALL    SCR_GETXY
                MOVE    @V_ESC, R1
                MOVE    @V_ESR, R2
                ONE     @V_EKEY
                CALL    ed_ext          ; text after the cursor, which the
                CMP     R5, R6          ; line has not seen: sent at RETURN
        ?C      ONE     @V_EMOV
                POP     R1
gl_have
                CMP     R1, 0x1B
        ?Z      JMP     gl_esc
                PUSH    R1
                CALL    gl_leave
                POP     R1
                MOVE    @V_EWANT, -1
                CMP     R1, 0x0D
        ?Z      JMP     gl_end
                CMP     R1, 0x7F
        ?!Z     CMP     R1, 0x08
        ?Z      JMP     gl_del
                CMP     R1, 0x03
        ?Z      JMP     gl_cc
                CMP     R1, 0x09
        ?Z      JMP     gl_tab
                CMP     R1, 0x20
        ?C      JMP     gl_key          ; another control code
                CMP     R1, 0xA0
        ?!C     JMP     gl_ins          ; 0xA0 and above
                CMP     R1, 0x80
        ?!C     JMP     gl_key          ; 0x80 to 0x9F
; R1 inserted at the cursor: the text from the cursor moves on by one,
; with a row added to the line when it would fill its last, unless the
; line would have more than EDIT_MAX characters
gl_ins
                MOVE    R8, R1
                CALL    ed_ext
                MOVE    R1, R6          ; the text's end after the key, less 1:
                CMP     R1, R5          ; the end, or the cursor past it
        ?C      MOVE    R1, R5
                CMP     R1, EDIT_MAX
        ?C      JMP     gl_room
                TST     R10
        ?!Z     JMP     gl_key          ; INPUT's line is full
                PUSH    R1
                CALL    ed_sq           ; less the blanks of LIST's indent
                CMP     R1, EDIT_MAX
                POP     R1
        ?!C     JMP     gl_key          ; the line is full
gl_room
                CMP     R5, R6
        ?C      ONE     @V_EMOV         ; within the text, not at its end
                MOVE    R1++, R1
                SUB     R2, R4, R3
                MOVE    R2++, R2
                CALL    ed_x80
                CMP     R1, R2
        ?!C     CALL    ed_grow         ; the last row would be full
                MOVE    R1, R3
                CALL    ed_row
                ADD     R1, R1, R5      ; the cursor's word
                ADD     R2, R1, R6
                SUB     R2, R2, R5      ; the word after the text
:
                CMP     R2, R1
        ?C      JMP     :+
        ?Z      JMP     :+
                MOVE    @R2, @-1[R2]
                DEC     R2, R2
                JMP     :-
:
                OR      @R1, R8, @V_ECOL
                TST     @V_EMOV
        ?!Z     JMP     :+
                MOVE    R1, R8          ; at the end, to the line as well
                CALL    ed_line
:
                MOVE    R1++, R5
                CALL    ed_to
                JMP     gl_key
; DEL and BS: the character left of the cursor deleted, and the text
; after it moved back by one, but not at the line's start
gl_del
                CALL    ed_ext
                CALL    ed_floor
                CMP     R9, R5
        ?!C     JMP     gl_key          ; at the start
                CMP     R6, R5
        ?C      JMP     :+++            ; past the text: the cursor alone
                MOVE    R1, R3
                CALL    ed_row
                ADD     R1, R1, R5      ; the cursor's word
                ADD     R2, R1, R6
                SUB     R2, R2, R5      ; the word after the text
:
                CMP     R1, R2
        ?Z      JMP     :+
                MOVE    @-1[R1], @R1
                MOVE    R1++, R1
                JMP     :-
:
                OR      @-1[R2], @V_ECOL, 0x20
:
                CMP     R5, R6
        ?C      ONE     @V_EMOV         ; within the text, not at its end
                TST     @V_EMOV
        ?!Z     JMP     :+
                MOVE    R1, 0x08        ; at the end, BS, a blank, BS to the line
                CALL    ed_line
                MOVE    R1, 0x20
                CALL    ed_line
                MOVE    R1, 0x08
                CALL    ed_line
:
                DEC     R1, R5
                CALL    ed_to
                JMP     gl_key
; CTRL-C: a break at INPUT, else ^C after the line's text, or at the
; cursor past it, and an empty line
gl_cc
                TST     R10
        ?!Z     JMP     in_break
                CALL    ed_ext
                MOVE    R1, R6          ; after the text, or at the cursor past it
                CMP     R1, R5
        ?C      MOVE    R1, R5
                CALL    ed_to
                MOVE    R1, GL_CC
                CALL    _io_puts
                CLR     @V_LINE
                JMP     _io_crlf        ; which returns to the caller
; TAB at the end of the line's text, or after it: the text to the
; cursor to V_LINE, fs_complete on
; it, and the line's start from where the cursor ends, as fs_complete
; may show the line again on a row of its own
gl_tab
                CALL    ed_ext
                CMP     R5, R6
        ?C      JMP     gl_key          ; within the text
                MOVE    R6, R5          ; the text to the cursor, with its blanks
                CALL    ed_floor
                CALL    ed_copy
                MOVE    R2, R1
                MOVE    R1, V_LINE
                MOVE    R3, V_LINE+EDIT_MAX
                CALL    FS_COMPLETE
                SUB     R8, R1, V_LINE  ; the characters before the cursor
                CALL    SCR_GETXY
                CALL    ed_x80
                ADD     R1, R1, R2
                SUB[M]  R1, R1, R8      ; the start, 80 a row from row 0
        ?C      CLR     R1
                CLR     R2
:
                CMP     R1, 80
        ?C      JMP     :+
                SUB     R1, R1, 80
                MOVE    R2++, R2
                JMP     :-
:
                MOVE    @V_ESC, R1
                MOVE    @V_ESR, R2
                JMP     gl_key
; RETURN: the logical line from its start, or from where the first key
; came, to V_LINE; again to the line, after a move, from the line's
; first row; and the cursor to the row after the line's last. Then, when
; the line had more than EDIT_MAX characters, a Line too long.
gl_end
                CALL    ed_ext
                CALL    ed_floor
                CALL    gl_copy
                PUSH    R4
                TST     @V_EMOV
        ?Z      JMP     :++
                MOVE    R1, R3
                CALL    ed_row
                MOVE    R9, R1
                ADD     R8, R1, R6      ; the word after the text
                MOVE    R1, 0x0D
                CALL    ed_line
:
                CMP     R9, R8
        ?Z      JMP     :+
                AND     R1, @R9++, 0xFF
                CALL    ed_line
                JMP     :-
:
                POP     R2
                CLR     R1
                CALL    SCR_MOVETO      ; the line's last row
                CALL    _io_crlf
                TST     R5              ; the characters that ed_copy left out
        ?!Z     JMP     err_long
                RET
; An ESC: with [ or O within io.t_esc a sequence, else the byte after it
; on its own, or nothing. ESC [ A to D move the cursor, ESC [ H to the
; top left, and ESC [ 5 ~ and 6 ~ are Page Up and Page Down; the bytes of
; any other sequence, up to its final byte, are dropped.
gl_esc
                CALL    key_soon
        ?Z      JMP     gl_drop
                CMP     R1, 0x4F        ; O: one more byte
        ?Z      JMP     gl_ss3
                CMP     R1, 0x5B        ; [
        ?!Z     JMP     gl_have
                CALL    key_soon
        ?Z      JMP     gl_drop
                MOVE    R8, R1
                CMP     R1, 0x41        ; A
        ?Z      JMP     gl_up
                CMP     R1, 0x42        ; B
        ?Z      JMP     gl_down
                CMP     R1, 0x43        ; C
        ?Z      JMP     gl_right
                CMP     R1, 0x44        ; D
        ?Z      JMP     gl_left
                CMP     R1, 0x48        ; H
        ?Z      JMP     gl_home
:
                CMP     R1, 0x40
        ?!C     JMP     :+              ; the final byte
                CALL    key_soon
        ?Z      JMP     gl_drop
                JMP     :-
:
                CMP     R1, 0x7E        ; ~, after 5 or 6
        ?!Z     JMP     gl_drop
                CMP     R8, 0x35        ; 5
        ?Z      JMP     gl_pgup
                CMP     R8, 0x36        ; 6
        ?Z      JMP     gl_pgdn
                JMP     gl_drop
gl_ss3
                CALL    key_soon
gl_drop
                CALL    gl_leave
                MOVE    @V_EWANT, -1
                JMP     gl_key

; The cursor key up: the logical line above on the screen, or the row
; above in the scrollback, which scrolls back a row at the top
gl_up
                CALL    gl_want
                CALL    gl_cur
                TST     R7
        ?!Z     JMP     :+              ; rows back: a row up
                CALL    ed_ext
                DEC     R2, R3          ; the row above the line's first
                TST     R2
        ?!N     JMP     gl_line
                JMP     gl_row          ; the scrollback's newest
:
                DEC     R2, R2
                JMP     gl_row
; The cursor key down: the logical line below on the screen, but nothing
; at its last, or the row below in the scrollback, and from its last row
; the screen's first line
gl_down
                CALL    gl_want
                CALL    gl_cur
                TST     R7
        ?!Z     JMP     :+              ; rows back: a row down
                CALL    ed_ext
                MOVE    R2++, R4        ; the row after the line's last
                CMP     R2, ROWS
        ?C      JMP     gl_line
                JMP     gl_key          ; the screen's last line: nothing
:
                MOVE    R2++, R2
                JMP     gl_row
; The cursor key left: a position back in the logical line, but not
; before its start, or before INPUT's answer (ed_floor), and a column
; back in the scrollback's row
gl_left
                MOVE    @V_EWANT, -1
                CALL    gl_cur
                TST     R7
        ?Z      JMP     :+
                DEC[M]  R1, R1
        ?C      JMP     gl_key          ; at the row's start
                JMP     gl_put
:
                CALL    ed_ext
                CALL    ed_floor
                CMP     R9, R5
        ?!C     JMP     gl_key          ; at the line's start
                DEC     R1, R5
                JMP     gl_pos
; The cursor key right: a position on in the logical line, up to the end
; of its text, but within its last row, and likewise in the scrollback's
; row
gl_right
                MOVE    @V_EWANT, -1
                CALL    gl_cur
                TST     R7
        ?Z      JMP     :+
                PUSH    R1
                PUSH    R2
                CALL    gl_word
                MOVE    R2, 80
                CALL    gl_col          ; the row's last column for the cursor
                POP     R2
                POP     R3
                CMP     R3, R1
        ?!C     JMP     gl_key          ; at it
                MOVE    R1++, R3
                JMP     gl_put
:
                CALL    ed_ext
                SUB     R2, R4, R3
                MOVE    R2++, R2
                CALL    ed_x80
                DEC     R2, R2          ; the line's last position,
                CMP     R6, R2
        ?C      MOVE    R2, R6          ; or the end of its text
                CMP     R5, R2
        ?!C     JMP     gl_key          ; at it, or past it
                MOVE    R1++, R5
                JMP     gl_pos
; HOME: the screen's top left
gl_home
                CALL    gl_leave
                MOVE    @V_EWANT, -1
                CLR     R1
                CLR     R2
                CALL    SCR_MOVETO
                ONE     @V_EMOV
                JMP     gl_key
; Page Up: the view PAGE rows back, and the cursor on its last row, or on
; the scrollback's first row when there are fewer
gl_pgup
                CALL    gl_want
                MOVE    R8, R7
                MOVE    R1, PAGE
                CALL    SCR_BACK
                MOVE    R7, R1
                SUB     R2, R0, R7      ; the view's first row
                SUB     R1, R7, R8
                CMP     R1, PAGE
        ?Z      ADD     R2, R2, ROWS-1  ; and its last
                JMP     gl_row
; Page Down: the view PAGE rows forward, and the cursor on its first row;
; at the screen, the cursor where it was, and on the screen already, its
; last row
gl_pgdn
                CALL    gl_want
                TST     R7
        ?!Z     JMP     :+
                MOVE    R2, ROWS-1
                JMP     gl_row
:
                MOVE    R1, -PAGE
                CALL    SCR_BACK
                MOVE    R7, R1
                SUB     R2, R0, R7      ; the view's first row
                TST     R7
        ?!Z     JMP     gl_row
                CALL    SCR_GETXY       ; the screen: the cursor where it was
                MOVE    @SCR_X, R1
                JMP     gl_key

; gl_line: the cursor to the logical line of the screen's row R2, at the
; position V_EWANT in it, or the end of its text when that is less, but
; within its last row; then gl_pos
gl_line
                CLR     R1
                CALL    SCR_MOVETO
                CALL    ed_ext
                MOVE    R1, @V_EWANT
                CMP     R6, R1
        ?C      MOVE    R1, R6
                SUB     R2, R4, R3
                MOVE    R2++, R2
                CALL    ed_x80
                DEC     R2, R2          ; the line's last position
                CMP     R2, R1
        ?C      MOVE    R1, R2
; gl_pos: the cursor to the position R1 of the logical line from the
; screen's row R3, the view moved to show it, and gl_put
gl_pos
                MOVE    R2, R3
:
                CMP     R1, 80
        ?C      JMP     :+
                SUB     R1, R1, 80
                MOVE    R2++, R2
                JMP     :-
:
                PUSH    R1
                CALL    gl_view
                POP     R1
; gl_put: the cursor to the column R1 of the text's row R2, which the
; view shows: on the screen with scr_moveto, and while rows back are
; shown in V_ETR and V_ETC alone; then shown, and gl_key
gl_put
                TST     R7
        ?!Z     JMP     :+
                CALL    SCR_MOVETO
                ONE     @V_EMOV
                JMP     :++
:
                MOVE    @V_ETR, R2
                MOVE    @V_ETC, R1
:
                CALL    gl_show
                JMP     gl_key

; gl_row: the cursor to the text's row R2, a row of its own, at the column
; of V_EWANT in its row, or the end of the row's text when that is less,
; and the view moved to show it; nothing, gl_key, above the scrollback's
; first row
gl_row
                CALL    gl_view
                TST     R1
        ?!N     JMP     :+
                CALL    gl_show         ; no such row: the cursor where it
                JMP     gl_key          ; was, which scr_back moved
:
                PUSH    R2
                CALL    gl_word
                MOVE    R2, @V_EWANT    ; its column
:
                CMP     R2, 80
        ?C      JMP     :+
                SUB     R2, R2, 80
                JMP     :-
:
                CALL    gl_col
                POP     R2
                JMP     gl_put

; gl_want: V_EWANT, when it is -1, the cursor's position in its logical
; line, or its column in the scrollback. Uses R1-R6.
gl_want
                CMP     @V_EWANT, -1
        ?!Z     RET
                TST     R7
        ?Z      JMP     :+
                MOVE    @V_EWANT, @V_ETC
                RET
:
                CALL    ed_ext
                MOVE    @V_EWANT, R5
                RET

; gl_cur: R1 the cursor's column, and R2 its row of the text: of the
; screen, or below 0 in the scrollback. Uses R1 and R2.
gl_cur
                TST     R7
        ?Z      JMP     SCR_GETXY
                MOVE    R1, @V_ETC
                MOVE    R2, @V_ETR
                RET

; gl_word: R1 the word of the first column of the text's row R2, which
; the view shows: of the screen, or of the scrollback, below 0, from the
; display offset. Uses R2.
gl_word
                TST     R2
        ?N      JMP     :+
                MOVE    R1, R2
                JMP     ed_row
:
                ADD     R2, R2, R7      ; its row on the display
                CALL    ed_x80
                ADD     R1, R2, @SCR_OFFS
                ADD     R1, R1, SCREEN
                RET

; gl_col: R1 = the column R2, or the end of the text of the row from the
; word R1, the column after its last character that is no blank, when
; that is less, and at most 79. Uses R1-R4.
gl_col
                ADD     R3, R1, 80
:
                CMP     R3, R1
        ?Z      JMP     :+
                DEC     R3, R3
                AND     R4, @R3, 0xFF
                CMP     R4, 0x21
        ?C      JMP     :-              ; a blank, or a control code's
                MOVE    R3++, R3
:
                SUB     R1, R3, R1
                CMP     R1, 80
        ?Z      MOVE    R1, 79
                CMP     R2, R1
        ?C      MOVE    R1, R2
                RET

; gl_view: the view moved so that it shows the text's row R2, as far as
; the scrollback has rows. R1 = the row's row on the display, below 0
; when it is above the scrollback's first. Keeps R2, and uses R1 and
; R3-R6.
gl_view
                PUSH    R2
                ADD     R1, R2, R7      ; its row on the display
                TST     R1
        ?N      JMP     gv_back
                CMP     R1, ROWS
        ?C      JMP     gv_end          ; shown
                SUB     R1, R1, ROWS-1  ; below: that many rows forward
                SUB     R1, R0, R1
                JMP     gv_go
gv_back
                SUB     R1, R0, R1      ; above: that many rows back
gv_go
                CALL    SCR_BACK
                MOVE    R7, R1
gv_end
                POP     R2
                ADD     R1, R2, R7
                RET

; gl_show: the cursor shown where it is, also in the view of the
; scrollback, where the monitor shows only the screen's (issue #173).
; Uses R1 and R2.
gl_show
                TST     R7
        ?Z      RET
                CALL    gl_cur
                MOVE    @SCR_X, R1
                ADD     @SCR_Y, R2, R7
                OR      @SCR_CTL, @SCR_CTL, 0x40
                RET

; gl_leave: the screen again, after the rows shown back, with the cursor
; where it was in it. Uses R1-R6.
gl_leave
                TST     R7
        ?Z      RET
                CLR     R1
                CLR     R7
                CALL    SCR_BACK
                CALL    SCR_GETXY       ; its column, which the view moved
                MOVE    @SCR_X, R1
                RET

; ed_redo: the check at entry (issue #118, step 3): after an error of
; the tokenizer in the line typed, which stores no line, the line again
; after READY., on the screen and the line, with the cursor at the error
; for the fix, at the word of V_LINE where the tokenizer stopped, which
; err kept in V_EPOS. Only when no key waits, in the ring or at the
; console, as a person types: the lines that a host pastes come one
; after the other, and the next would go into this one. A key that
; waits goes into the ring. Uses R1-R8.
ed_redo
                MOVE    R2, @V_RTAIL
                CMP     R2, @V_RHEAD
        ?!Z     JMP     :++             ; keys typed ahead
                CLR     R1
                CALL    CON_KEY
                TST     R1
        ?N      JMP     :+              ; none
                CALL    ring_put
                JMP     :++
:
                SUB     R8, @V_EPOS, V_LINE  ; the error's position
                CMP     R8, EDIT_MAX+1
        ?C      JMP     :++
:
                CLR     @V_EPOS
                RET
:
                CLR     @V_EPOS
                MOVE    R7, V_LINE
:
                MOVE[M] R1, @R7++
        ?Z      JMP     :+
                CALL    MON_PUTC
                JMP     :-
:
                CALL    ed_fresh        ; no text from before after it
                SUB     R7, R7, V_LINE+1  ; the characters
                CALL    SCR_GETXY
                CALL    ed_x80
                ADD     R1, R1, R2
                SUB     R1, R1, R7      ; the line's start, 80 a row from row 0,
                ADD     R1, R1, R8      ; and its error
                CLR     R3
                JMP     ed_to

; ed_fresh: blanks from the cursor to the end of its row, in the current
; color, and the row after it a line of its own, its bit of scr_links
; cleared, for the line that is typed next: what a program, a POKE, or a
; line from before left there would be part of it at RETURN, which takes
; the line from the screen. Uses R1-R6.
ed_fresh
                CALL    SCR_GETXY
                MOVE    R5, R1
                MOVE    R6, R2
                CLR     R1
                CALL    SCR_COLOR
                MOVE    R3, R1          ; the color, which scr_color uses not
                CALL    SCR_COLOR       ; back
                OR      R3, R3, 0x20
                MOVE    R1, R6
                CALL    ed_row
                ADD     R2, R1, 80      ; the word after the row
                ADD     R1, R1, R5
:
                MOVE    @R1++, R3
                CMP     R1, R2
        ?!Z     JMP     :-
                NOT     R1, R0
                CALL    SCR_LINKS
                MOVE    R2, 2
                SHL     R2, R2, R6
                NOT     R2, R2
                AND     R1, R1, R2
                JMP     SCR_LINKS

; ed_ext: the logical line of the cursor's row, from scr_links: R3 its
; first row, R4 its last, R5 the cursor's position in it, and R6 the end
; of its text, the position after its last character that is no blank,
; or 0. Uses R1-R6.
ed_ext
                NOT     R1, R0
                CALL    SCR_LINKS
                MOVE    R6, R1
                CALL    SCR_GETXY
                MOVE    R5, R1
                MOVE    R3, R2
:
                SHR     R4, R6, R3      ; up while a row goes on from the row above
                AND[M]  R0, R4, 1
        ?Z      JMP     :+
                DEC     R3, R3
                ADD     R5, R5, 80
                JMP     :-
:
                MOVE    R4, R2
:
                MOVE    R1++, R4        ; down while the next goes on from it
                CMP     R1, ROWS
        ?Z      JMP     :+
                SHR     R1, R6, R1
                AND[M]  R0, R1, 1
        ?Z      JMP     :+
                MOVE    R4++, R4
                JMP     :-
:
                MOVE    R1, R3
                CALL    ed_row
                MOVE    R6, R1          ; the line's first word
                MOVE    R1++, R4
                CALL    ed_row          ; the word after the line
:
                CMP     R1, R6
        ?Z      JMP     :+
                DEC     R1, R1
                AND     R2, @R1, 0xFF
                CMP     R2, 0x21
        ?C      JMP     :-              ; a blank, or a control code's
                MOVE    R1++, R1
:
                SUB     R6, R1, R6
                RET

; ed_floor: R9 the position in the line of the rows R3 to R4 where the
; first key came, in INPUT's line, R10 not 0, when it came in that line,
; else 0, as a line typed for the main loop starts at its row's start.
; Uses R1 and R2.
ed_floor
                CLR     R9
                TST     R10
        ?Z      RET                     ; not INPUT's line
                MOVE    R1, @V_ESR
                CMP     R1, R3
        ?C      RET                     ; above the line, or none
                CMP     R4, R1
        ?C      RET                     ; below it
                SUB     R2, R1, R3
                CALL    ed_x80
                ADD     R9, R2, @V_ESC
                RET

; gl_copy: ed_copy_sq for BASIC's line, and ed_copy for INPUT's, R10
; not 0, whose blanks are its answer's
gl_copy
                TST     R10
        ?Z      JMP     ed_copy_sq
                JMP     ed_copy

; ed_copy: the text of the line from row R3, from position R9 to R6, but
; at most EDIT_MAX characters, to V_LINE, with a 0 after it. R1 = the
; word of the 0, and R5 = the characters after EDIT_MAX, which it left
; out, 0 for a line that fits. ed_copy_sq, for RETURN in BASIC's line,
; leaves out the blanks before the line's number and all but one after
; it, which LIST puts there with LISTO's bit 0, so that they do not
; count toward EDIT_MAX. Uses R1, R2, and R5.
ed_copy_sq
                PUSH    R4
                ONE     R4              ; before the line's text
                JMP     ec_go
ed_copy
                PUSH    R4
                CLR     R4
ec_go
                PUSH    R3
                MOVE    R1, R3
                CALL    ed_row
                ADD     R2, R1, R9
                MOVE    R1, V_LINE
                SUB[M]  R5, R6, R9      ; the characters
        ?C      CLR     R5              ; none
        ?C      JMP     ec_end
        ?Z      JMP     ec_end
ec_char
                CMP     R1, V_LINE+EDIT_MAX
        ?Z      JMP     ec_end
                AND     R3, @R2++, 0xFF
                TST     R4
        ?Z      JMP     ec_put
                CMP     R3, 0x20
        ?!Z     JMP     ec_text
                CMP     R1, V_LINE
        ?Z      JMP     ec_next         ; a blank first
                CMP     @-1[R1], 0x20
        ?Z      JMP     ec_next         ; a blank after a blank
                JMP     ec_put
ec_text
                CMP     R3, 0x30
        ?C      CLR     R4              ; no digit: the text
                CMP     R3, 0x3A
        ?!C     CLR     R4
ec_put
                MOVE    @R1++, R3
ec_next
                DEC[M]  R5, R5
        ?!Z     JMP     ec_char
ec_end
                CLR     @R1
                POP     R3
                POP     R4
                RET

; ed_sq: R1 less the blanks that ed_copy_sq leaves out of the line from
; row R3, which ends at position R6: those before its number and all but
; one after it. Uses R1 and R2.
ed_sq
                PUSH    R3
                PUSH    R4
                PUSH    R5
                PUSH    R1
                MOVE    R1, R3
                CALL    ed_row
                MOVE    R2, R1
                ADD     R5, R1, R6      ; the word after the text
                POP     R1
                CLR     R4              ; 0 before the number, 1 in it, 2 after it
es_char
                CMP     R2, R5
        ?!C     JMP     es_end
                AND     R3, @R2++, 0xFF
                CMP     R3, 0x20
        ?!Z     JMP     es_text
                CMP     R4, 1
        ?Z      MOVE    R4, 2           ; the blank after the number, kept
        ?Z      JMP     es_char
                DEC     R1, R1
                JMP     es_char
es_text
                CMP     R4, 2
        ?Z      JMP     es_end
                SUB     R3, R3, 0x30
                CMP     R3, 10
        ?!C     JMP     es_end
                ONE     R4
                JMP     es_char
es_end
                POP     R5
                POP     R4
                POP     R3
                RET

; ed_grow: a row added after the line of the rows R3 to R4, which goes on
; from its last: at the last row, the screen scrolls, and the line moves
; up; else the rows below move down, the last lost, with their bits of
; scr_links, and the new row is blank. R3 and R4 = the line's rows. Uses
; R1 and R2.
ed_grow
                CMP     R4, ROWS-1
        ?!Z     JMP     :+
                CALL    ed_scroll
                DEC     R3, R3
                JMP     eg_link
:
                PUSH    R5
                PUSH    R6
                MOVE    R1++, R4
                CALL    ed_row
                MOVE    R5, R1          ; the new row's first word
                MOVE    R6, SCR_LAST
:
                CMP     R6, R5          ; the rows from it down by one
        ?Z      JMP     :+
                DEC     R6, R6
                MOVE    @80[R6], @R6
                JMP     :-
:
                OR      R1, @V_ECOL, 0x20
                MOVE    R2, 80
:
                MOVE    @R5++, R1       ; the new row blank
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                NOT     R1, R0
                CALL    SCR_LINKS
                MOVE    R5, 2
                SHL     R5, R5, R4
                DEC     R5, R5
                AND     R6, R1, R5      ; the bits of the rows to R4,
                MOVE    R2++, R4
                SHR     R1, R1, R2
                MOVE    R2++, R2
                SHL     R1, R1, R2      ; and those below, a row down
                OR      R1, R1, R6
                CALL    SCR_LINKS
                POP     R6
                POP     R5
                MOVE    R4++, R4
; eg_link: the bit of row R4 set, which goes on from the row above. Uses
; R1 and R2.
eg_link
                NOT     R1, R0
                CALL    SCR_LINKS
                ONE     R2
                SHL     R2, R2, R4
                OR      R1, R1, R2
                JMP     SCR_LINKS

; ed_scroll: the screen up by a row, as a LF at the last row moves it on
; the screen alone, with the scrollback and scr_links, and the row where
; the first key came with it. The cursor at column 0 of the last row.
; Uses R1 and R2.
ed_scroll
                PUSH    R3
                PUSH    R4
                CLR     R1
                MOVE    R2, ROWS-1
                CALL    SCR_MOVETO
                MOVE    R1, MON_OUT_SCREEN
                CALL    MON_OUT
                PUSH    R1
                MOVE    R1, 0x0A
                CALL    MON_PUTC
                POP     R1
                CALL    MON_OUT
                DEC     @V_ESR, @V_ESR
                POP     R4
                POP     R3
                RET

; ed_line: R1 to the line alone, as mon_putc puts it. Uses R1-R4.
ed_line
                PUSH    R1
                MOVE    R1, MON_OUT_LINE
                CALL    MON_OUT
                MOVE    R2, R1
                POP     R1
                PUSH    R2
                CALL    MON_PUTC
                POP     R1
                JMP     MON_OUT

; ed_to: the cursor to position R1 of the line from row R3. Uses R1 and
; R2.
ed_to
                MOVE    R2, R3
:
                CMP     R1, 80
        ?C      JMP     SCR_MOVETO
                SUB     R1, R1, 80
                MOVE    R2++, R2
                JMP     :-

; ed_row: R1 = the word of the screen of column 0 of row R1. Uses R2.
ed_row
                SHL     R2, R1, 6
                SHL     R1, R1, 4
                ADD     R1, R1, R2
                ADD     R1, R1, SCREEN
                RET

; ed_x80: R2 = 80 R2. Uses no other register.
ed_x80
                PUSH    R1
                SHL     R1, R2, 6
                SHL     R2, R2, 4
                ADD     R2, R2, R1
                POP     R1
                RET

GL_CC           .DAT    0x5E, 0x43, 0   ; ^C

; The statements of the editor (issue #118, step 4): DELETE of lines,
; RENUMBER, and AUTO. Each ends at READY., as NEW does, so that a program
; that runs one stops there.

; del_kind: for run, DELETE "NAME", a file, keeps its routine, R3; with
; no string after it, its routine is st_dellines, which reads its own
; items, as R2 = I_PRINT says. Uses R4.
del_kind
                MOVE    R4, @R8
                SHR     R4, R4, 24
                SHR     R4, STR_KINDS, R4
                AND[M]  R0, R4, 1
        ?!Z     RET                     ; a string
                MOVE    R3, st_dellines
                MOVE    R2, I_PRINT
                RET

; DELETE N [- M], DELETE N -, and DELETE - M: the lines from N to M
; deleted, the range as LIST takes it, and main. Uses R1-R12.
st_dellines
                MOVE    R9, R8
                CALL    get_range
                CMP     R8, R9
        ?Z      JMP     err_syntax      ; no range
                CALL    stmt_end
                CALL    drop_run
                MOVE    R3++, R11
                CALL    find_line
                MOVE    R12, R1         ; the first line after M
                MOVE    R3, R10
                CALL    find_line       ; the first line from N
                CMP     R1, R12
        ?!C     JMP     main            ; none
                SUB     R2, R1, R12
                MOVE    R1, R12
                CALL    shift
                CALL    clear_cache
                JMP     main

; get_ns: [N] [, S] at R8, as RENUMBER and AUTO take them: R10 = N and
; R11 = S, 10 each when not given, and R8 after them, at the statement's
; end. An S of 0, or an N past LINE_LAST, is an Illegal quantity. Uses R1
; and R2.
get_ns
                MOVE    R10, 10
                MOVE    R11, 10
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_SMALL
        ?!Z     JMP     :+
                AND     R10, R1, 0xFFFFFF
                MOVE    R8++, R8
                MOVE    R1, @R8
:
                CMP     R1, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_SMALL
        ?!Z     JMP     err_syntax
                AND     R11, R1, 0xFFFFFF
                MOVE    R8++, R8
:
                CALL    stmt_end
                TST     R11
        ?Z      JMP     err_quant
                CMP     R10, LINE_LAST+1
        ?!C     JMP     err_quant
                RET

; RENUMBER [N] [, S]: the lines numbered from N, by S, and the line
; numbers after GOTO, GOSUB, RUN, THEN, and ELSE with them; a number of
; no line is kept. A line that starts a section (sect_mark of
; basic_prog.nasm), but the first, gets a round number (issue #221).
; When a number would be past LINE_LAST, nothing changes, and it is an
; Illegal quantity. Then main. Uses R1-R12.
st_renum
                CALL    get_ns
                MOVE    R1, @V_PBEG     ; first, does every number fit?
                MOVE    R4, R10
:
                CMP     R1, @V_PEND
        ?!C     JMP     :+
                CMP     R4, LINE_LAST+1
        ?!C     JMP     err_quant
                CALL    rn_step
                JMP     :-
:
                CALL    drop_run
                MOVE    R7, @V_PBEG     ; then the line numbers of the jumps,
rn_line
                CMP     R7, @V_PEND
        ?!C     JMP     rn_nums
                ADD     R8, R7, 2
rn_tok
                MOVE[M] R2, @R8
        ?Z      JMP     rn_next
                SHR     R2, R2, 24
                CMP     R2, K_LINE
        ?!Z     JMP     rn_skip
                AND     R3, @R8, 0xFFFFFF  ; the line jumped to,
                CALL    rn_new          ; its new number from its place
                OR      @R8, R4, K_LINE*K
rn_skip
                CALL    tok_skip
                JMP     rn_tok
rn_next
                ADD     R7, R7, @R7
                JMP     rn_line
rn_nums
                CALL    brk_renum       ; then the breakpoints' (basic_dbg.nasm),
                MOVE    R1, @V_PBEG     ; and those of the lines
                MOVE    R4, R10
:
                CMP     R1, @V_PEND
        ?!C     JMP     :+
                MOVE    @1[R1], R4
                CALL    rn_step
                JMP     :-
:
                CALL    clear_cache
                JMP     main

; rn_new: for RENUMBER from R10 by R11, R4 the new number of the line
; R3, from its place, and Z; or R3 when there is no such line, which is
; kept, and not Z. Uses R1 and R12.
rn_new
                MOVE    R1, @V_PBEG
                MOVE    R4, R10
:
                CMP     R1, @V_PEND
        ?!C     JMP     :+
                CMP     @1[R1], R3
        ?Z      RET
                CALL    rn_step
                JMP     :-
:
                MOVE    R4, R3
                CMP     R0, 1           ; not Z
                RET

; rn_step: for RENUMBER by R11, from the line at R1 with the new number
; R4 to the next: R1 that line, and R4 its new number, R4 plus R11, and
; when it starts a section, rounded up to a multiple of 10 to the power
; of its hashtags. Uses R12.
rn_step
                ADD     R1, R1, @R1
                ADD     R4, R4, R11
                CMP     R1, @V_PEND
        ?!C     RET                     ; no next line
                CALL    sect_mark
        ?Z      RET
                MOVE    R12, @RN_ROUND-1[R12]
                ADD     R4, R4, R12
                DEC     R4, R4
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, R12
                SUB     R4, R4, @MPU_UREM
                RET
RN_ROUND
                .DAT    10, 100, 1000, 10000

; AUTO [N] [, S]: main_line types the number of each line, N first, then
; the number of the line stored last plus S. A line of a number alone, or
; of nothing, ends AUTO, and stores and deletes no line, and so does
; any READY., after a statement, an error, or CTRL-C at the line.
st_auto
                CALL    get_ns
                MOVE    @V_AUTO, R11
                SUB     @V_LNUM, R10, R11
                JMP     main_auto

; auto_put: the next line's number and a blank, for AUTO, on a row of
; blanks (ed_fresh), or AUTO off past LINE_LAST. Uses R1-R7.
auto_put
                ADD     R1, @V_LNUM, @V_AUTO
                CMP     R1, LINE_LAST+1
        ?!C     CLR     @V_AUTO
        ?!C     RET
                PUSH    R1
                CALL    ed_fresh
                POP     R1
                CALL    putdec
                JMP     put_blank

; auto_end: for AUTO, the line at R5 after its blanks: main, with no
; line stored, when it has nothing after a number, else back. Uses R1
; and R6.
auto_end
                MOVE    R6, R5
:
                SUB     R1, @R6, 0x30
                CMP     R1, 10
        ?C      MOVE    R6++, R6
        ?C      JMP     :-
:
                CMP     @R6, 0x20
        ?Z      MOVE    R6++, R6
        ?Z      JMP     :-
                TST     @R6
        ?Z      JMP     main
                RET

; FIND /T/ [, N-M] and CHANGE /T/ TO /U/ [, N-M] (issue #162, doc/BASIC.md,
; "Find and change"). The rest of the line after the keyword is a K_FTXT
; token, one character a word, and holds the texts and the range: the
; first character is the delimiter, which ends each text, and the range
; is LIST's. Each
; line from N to M is listed by list_one into FIND_TXT, through putc with
; V_SPOS there, and the characters of the text of a string, a REM, or a
; DATA have FIND_LIT, which lt_rem ORs in from V_FLIT. The search marks
; each match from the left, FIND_BEG at its first character and FIND_HIT
; at each, with no overlap. A letter matches in either case, but in that
; text, and with the delimiter ", a match is only in that text. A line
; with a match is listed again on the screen, where find_mark reverses
; the matches. CHANGE then asks Y, N, or *, unless * came before, and
; enters the line again with each match replaced, with enter_num, as
; LOAD enters a line of a file. CHANGE ends at main, as RENUMBER does.
V_FLIT          .EQU    0xFFFFEE32      ; FIND_LIT while FIND or LIST lists a line into FIND_TXT, else 0
V_FPOS          .EQU    0xFFFFEE33      ; while FIND lists a line on the screen: the word of its next character in FIND_TXT, else 0
V_FBEG          .EQU    0xFFFFEE34      ; while FIND or CHANGE searches: the line's first character after its number in FIND_TXT, else 0
V_FEND          .EQU    0xFFFFEE35      ; FIND: the word after the line's last character in FIND_TXT
V_FQ            .EQU    0xFFFFEE36      ; FIND: not 0 for the delimiter ", for matches in the text of strings, REM, and DATA alone
V_FMODE         .EQU    0xFFFFEE37      ; 0 for FIND, 1 for CHANGE, which asks, and 2 after its *
V_FNUM          .EQU    0xFFFFEE38      ; FIND: the number of the next line to search
V_FTO           .EQU    0xFFFFEE39      ; FIND: the number of the range's last line
V_FDEP          .EQU    0xFFFFEE3A      ; FIND: LIST's V_LDEP before the line
V_FLEN          .EQU    0xFFFFEE3B      ; FIND: the characters of the text searched
V_FNEW          .EQU    0xFFFFEE3C      ; CHANGE: its new text, in FIND_PAT
FIND_TXT        .EQU    V_NAME          ; the line listed, up to the end of V_FBUF, where putc cuts it
FIND_PAT        .EQU    V_TBUF          ; the text searched and a 0, then CHANGE's new text and a 0
FIND_LIT        .EQU    0x100           ; a character of the text of a string, a REM, or a DATA
FIND_HIT        .EQU    0x200           ; a character of a match
FIND_BEG        .EQU    0x400           ; a match's first character

st_find
                CLR     R12             ; FIND
                JMP     :+
st_change
                ONE     R12             ; CHANGE
:
                MOVE    @V_FMODE, R12
                MOVE    R5++, R8        ; the text after the keyword
                CALL    tok_skip
                MOVE    @V_TP, R8
                CALL    fd_blanks
                MOVE[M] R6, @R5++       ; the delimiter
        ?Z      JMP     err_syntax
                CLR     @V_FQ
                CMP     R6, 0x22
        ?Z      ONE     @V_FQ
                MOVE    R4, FIND_PAT
                CALL    fd_text
                SUB[M]  R1, R4, FIND_PAT+1  ; its length
        ?Z      JMP     err_syntax      ; none
                MOVE    @V_FLEN, R1
                MOVE    @V_FNEW, R4
                TST     R12
        ?Z      JMP     :+
                CALL    fd_blanks       ; CHANGE: TO, and the new text
                AND     R1, @R5, 0xDF
                CMP     R1, 0x54        ; T
        ?!Z     JMP     err_syntax
                AND     R1, @1[R5], 0xDF
                CMP     R1, 0x4F        ; O
        ?!Z     JMP     err_syntax
                ADD     R5, R5, 2
                CALL    fd_blanks
                CMP     R6, @R5
        ?!Z     JMP     err_syntax
                MOVE    R5++, R5
                CALL    fd_text
:
                CLR     R10             ; the range
                MOVE    R11, LINE_LAST
                CALL    fd_blanks
                CMP     @R5, 0x2C       ; ,
        ?Z      MOVE    R5++, R5
        ?Z      CALL    fd_range
                CALL    fd_blanks
                TST     @R5
        ?!Z     JMP     err_syntax
                TST     R12
        ?Z      JMP     :+
                CALL    drop_run        ; CHANGE edits: no CONT,
                TST     @V_CUR
        ?!Z     CLR     @SCR_FONT       ; the character ROM, when a program ends in it,
                CLR     @V_CUR          ; and no line that runs, as they move
:
                MOVE    @V_FNUM, R10
                MOVE    @V_FTO, R11
                CALL    hue_any         ; the mark, in LIST's colors or the user's
                CALL    list_pre
fd_line
                ONE     @V_FBEG         ; for list_one: FIND searches
                MOVE    R3, @V_FNUM
                CALL    find_line
                CMP     R1, @V_PEND
        ?!C     JMP     fd_end
                MOVE    R9, R1
                MOVE    R3, @1[R9]
                CMP     @V_FTO, R3
        ?C      JMP     fd_end          ; past M
                ADD     @V_FNUM, R3, 1
                MOVE    R8, @V_TP       ; the break key goes on after FIND
                CALL    poll_tick
                MOVE    @V_FDEP, @V_LDEP
                MOVE    @V_FLIT, FIND_LIT
                MOVE    @V_SPOS, FIND_TXT
                CALL    list_one        ; into FIND_TXT
                DEC     @V_FEND, @V_SPOS  ; at its LF
                CLR     @V_SPOS
                CLR     @V_FLIT
                CALL    fd_search
                TST     R7
        ?Z      JMP     fd_line         ; no match
                MOVE    @V_LDEP, @V_FDEP
                CALL    list_one        ; on the screen, the matches reversed
                CLR     @V_FPOS
                CLR     @V_LMARK
                CLR     R1
                CALL    hue             ; the user's color
                TST     @V_FMODE
        ?Z      JMP     fd_line         ; FIND
                CMP     @V_FMODE, 2
        ?Z      JMP     fd_chg          ; after *
                MOVE    R1, S_FCHG
                CALL    puts_b
                ONE     R1
                CALL    key             ; waits
                AND     R1, R1, 0xFF
                CMP     R1, 3           ; CTRL-C
        ?Z      MOVE    R8, @V_TP
        ?Z      JMP     brk
                PUSH    R1
                CMP     R1, 0x20
        ?!C     CALL    putc            ; the key, but a control's
                CALL    _io_crlf
                POP     R1
                AND     R2, R1, 0xDF
                CMP     R2, 0x4E        ; N
        ?Z      JMP     fd_line
                CMP     R1, 0x2A        ; *
        ?Z      MOVE    @V_FMODE, 2
        ?Z      JMP     fd_chg
                CMP     R2, 0x59        ; Y
        ?!Z     JMP     fd_end          ; another key stops
; fd_chg: the line's text with each match replaced into V_LINE, and entered
; with its number; past EDIT_MAX characters, or a line that FIND_TXT cut,
; it is a Line too long
fd_chg
                MOVE    R4, @V_FBEG
                CLR     @V_FBEG         ; FIND searches no more, for an error
                CMP     @V_FEND, V_FBUF+FBUF_BYTES-2
        ?!C     JMP     err_long        ; cut
                MOVE    R5, V_LINE
fc_char
                CMP     R4, @V_FEND
        ?!C     JMP     :+++
                MOVE    R1, @R4++
                AND[M]  R0, R1, FIND_BEG
        ?!Z     JMP     :+
                CALL    fc_put
                JMP     fc_char
:
                MOVE    R3, @V_FNEW     ; a match: the new text
                ADD     R4, R4, @V_FLEN
                DEC     R4, R4
:
                MOVE[M] R1, @R3++
        ?Z      JMP     fc_char
                CALL    fc_put
                JMP     :-
:
                MOVE    @R5, R0
                DEC     @V_LNUM, @V_FNUM  ; the line's number
                MOVE    R5, V_LINE
                CALL    enter_num
                JMP     fd_line
fd_end
                CLR     @V_FBEG
                CALL    hue_off
                TST     @V_FMODE
        ?!Z     JMP     main            ; CHANGE
                MOVE    R8, @V_TP
                RET

; fc_put: the character R1, without its marks, at R5 in V_LINE, and R5
; after it, or a Line too long past EDIT_MAX characters
fc_put
                CMP     R5, V_LINE+EDIT_MAX
        ?!C     JMP     err_long
                AND     @R5++, R1, 0xFF
                RET

; fd_blanks: R5 after the blanks at R5
fd_blanks
                CMP     @R5, 0x20
        ?Z      MOVE    R5++, R5
        ?Z      JMP     fd_blanks
                RET

; fd_text: the characters at R5 up to the delimiter R6 copied to R4, and a
; 0; R5 after the delimiter, and R4 after the 0. No delimiter at its end is
; a Syntax error. Uses R1.
fd_text
                MOVE[M] R1, @R5++
        ?Z      JMP     err_syntax
                CMP     R1, R6
        ?Z      MOVE    @R4++, R0
        ?Z      RET
                MOVE    @R4++, R1
                JMP     fd_text

; fd_range: [N] [- [M]] at R5, in digits, as LIST takes them: R10 = N and
; R11 = M, or N when there is no -, and R5 after them. Uses R1-R3 and R7.
fd_range
                CALL    fd_blanks
                MOVE    R7, R5
                CALL    get_lineno
                CMP     R5, R7
        ?Z      JMP     :+              ; no N
                MOVE    R10, R3
                MOVE    R11, R3
:
                CALL    fd_blanks
                CMP     @R5, 0x2D       ; -
        ?!Z     RET
                MOVE    R5++, R5
                MOVE    R11, LINE_LAST
                CALL    fd_blanks
                MOVE    R7, R5
                CALL    get_lineno
                CMP     R5, R7
        ?!Z     MOVE    R11, R3
                RET

; fd_search: the matches in FIND_TXT from V_FBEG to V_FEND marked, R7 their
; count. Uses R1-R7.
fd_search
                CLR     R7
                MOVE    R4, @V_FBEG
fs_pos
                ADD     R1, R4, @V_FLEN
                CMP     @V_FEND, R1
        ?C      RET                     ; no room for one
                CALL    fd_match
        ?Z      JMP     :+
                MOVE    R4++, R4
                JMP     fs_pos
:
                MOVE    R7++, R7
                OR      @R4, @R4, FIND_BEG
                MOVE    R5, @V_FLEN
:
                OR      @R4, @R4, FIND_HIT
                MOVE    R4++, R4
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                JMP     fs_pos

; fd_match: Z when the text searched is at R4. A character of the text of
; a string, a REM, or a DATA matches exactly, and any other, not with the
; delimiter ", in either case. Uses R1-R3, R5, and R6.
fd_match
                MOVE    R2, R4
                MOVE    R3, FIND_PAT
fm_next
                MOVE[M] R5, @R3++
        ?Z      RET                     ; all of it
                MOVE    R1, @R2++
                AND[M]  R0, R1, FIND_LIT
                AND     R1, R1, 0xFF
        ?!Z     JMP     :+              ; exact
                TST     @V_FQ
        ?!Z     RET                     ; ": that text alone
                SUB     R6, R1, 0x61
                CMP     R6, 26
        ?C      AND     R1, R1, 0xDF    ; in upper case
                SUB     R6, R5, 0x61
                CMP     R6, 26
        ?C      AND     R5, R5, 0xDF
:
                CMP     R1, R5
        ?Z      JMP     fm_next
                RET

; find_beg: for list_one, at the line's first token: in FIND_TXT, V_FBEG
; there, and on the screen, V_FPOS at V_FBEG, for find_mark
find_beg
                TST     @V_FLIT
        ?!Z     MOVE    @V_FBEG, @V_SPOS
        ?Z      MOVE    @V_FPOS, @V_FBEG
                RET

; find_mark: for putc, before the character R1 of FIND's line on the
; screen: V_LMARK 1 while the word at V_FPOS has FIND_HIT, and the color
; that hue was asked for last again, when V_LMARK changes. Keeps R1.
; Uses R2.
find_mark
                MOVE    R2, @V_FPOS
                ADD     @V_FPOS, R2, 1
                AND     R2, @R2, FIND_HIT
                SHR     R2, R2, 9
                CMP     R2, @V_LMARK
        ?Z      RET
                MOVE    @V_LMARK, R2
                PUSH    R1
                MOVE    R1, @V_LREQ
                CALL    hue
                POP     R1
                RET

S_FCHG          .ASCII_B 'Change (Y, N, *)? '
