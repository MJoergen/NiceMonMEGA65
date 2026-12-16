; BASIC's debugger (issue #200, doc/BASIC.md, "The debugger"): TRACE,
; STEP, and the line shown at a stop (stage 1), VARS (stage 2), WHERE
; (stage 3), and BREAK (stage 4).
;
; run polls the console every POLL_EVERY statements with poll, which
; goes to dbg_poll while V_DON is set. TRACE ON and STEP set it, and
; V_PEVERY, which poll_key counts V_POLL from, is then 1, so that
; dbg_poll is a hook before each statement. A program without the
; debugger runs no instruction more: poll's test of V_DON takes the
; steps of the sound's tick that it had, which run calls after it
; anyway, and the count from V_PEVERY those of the count from
; POLL_EVERY.
;
; dbg_poll passes over the statements of ON FRAME's handler, which run
; between two steps unseen, and those of a FN over lines, which run on
; the processor's stack, where a stop cannot go on with CONT. A line is
; come to when its first statement runs: TRACE prints its number then,
; as [20]. STEP goes on as CONT does, with V_DSTEP 2, which each
; statement counts down: the first runs, and the program stops before
; the second, as the break key stops it, with CONT and STEP to go on.
;
; BREAK N sets a breakpoint at line N, one of BRK_MAX in V_BRK, by the
; line's number, which RENUMBER changes with it. While there is one, the
; debugger is on, and dbg_poll compares the number of each line whose
; first statement comes with them, and stops there as STOP stops, with
; Break in N. CONT and STEP set V_BSKIP to the statement they go on at,
; so that the breakpoint there does not stop again at once; dbg_poll
; clears it at the next line's first statement.
;
; Each stop that CONT goes on after, STEP's, STOP's, a breakpoint's, and
; the break key's, shows the line as LIST shows it, with the statement that runs
; next, from V_CONT up to its colon or ELSE, in reversed colors on the
; screen (list_mark, hue). The console shows the plain line.

V_DON           .EQU    0xFFFFE89A      ; not 0 while the debugger is on: poll goes to dbg_poll
V_PEVERY        .EQU    0xFFFFE89B      ; the statements from one poll to the next: POLL_EVERY, or 1
V_DBG           .EQU    0xFFFFE89C      ; the debugger's bits: DBG_TRACE
V_DSTEP         .EQU    0xFFFFE89D      ; the statements until STEP stops, or 0
V_MARK          .EQU    0xFFFFE89E      ; for the line shown at a stop: the statement that runs next, or 0,
V_LMARK         .EQU    0xFFFFE89F      ; and not 0 while LIST writes it
V_BSKIP         .EQU    0xFFFFE82D      ; the statement that CONT or STEP went on at
V_NBRK          .EQU    0xFFFFE837      ; the breakpoints: their count,
V_BRK           .EQU    0xFFFFE838      ; and their lines' numbers, BRK_MAX words, to 0xFFFFE83F
BRK_MAX         .EQU    8
DBG_TRACE       .EQU    1               ; TRACE ON

; dbg_init: the debugger off, for the cold start. Uses R1.
dbg_init
                CLR     @V_NBRK
                CLR     @V_DBG
                CLR     @V_DSTEP
                CLR     @V_MARK
                CLR     @V_LMARK
; dbg_set: V_DON and V_PEVERY for the debugger's state: dbg_poll at
; each statement while TRACE is on, STEP counts, or a breakpoint is
; set, else poll_key every POLL_EVERY statements. Uses R1.
dbg_set
                OR      R1, @V_DBG, @V_DSTEP
                OR[M]   R1, R1, @V_NBRK
                MOVE    @V_DON, R1
        ?Z      JMP     :+
                ONE     @V_PEVERY
                ONE     @V_POLL
                RET
:
                MOVE    @V_PEVERY, POLL_EVERY
                RET

; dbg_poll: poll_key, and then, before the statement at R8 of a
; program's line, but in ON FRAME's handler and in a FN over lines:
; STEP's stop when its count ends, and else, when it is the line's
; first statement, a breakpoint's stop, or TRACE's [N], so that [N]
; comes when the statement runs, after STEP or CONT at a stop too.
; Uses R1-R6.
dbg_poll
                CALL    poll_key        ; the break key, and V_POLL 1
                OR      R1, @V_DBG, @V_DSTEP
                OR[M]   R0, R1, @V_NBRK
        ?Z      JMP     dbg_set         ; off since: poll_key alone from now on
                TST     @V_FIN
        ?!Z     RET                     ; ON FRAME's handler, unseen
                CMP     @V_SBASE, STACK
        ?!Z     RET                     ; a FN over lines
                MOVE[M] R1, @V_CUR
        ?Z      RET                     ; direct mode
                MOVE[M] R2, @V_DSTEP
        ?Z      JMP     :+
                DEC[M]  @V_DSTEP, R2
        ?Z      JMP     dbg_stop        ; else the statement that STEP runs
:
                ADD     R2, R1, 2
                CMP     R2, R8
        ?!Z     RET                     ; not the line's first statement
                MOVE    R3, @V_BSKIP
                CLR     @V_BSKIP
                CMP     R3, R8
        ?Z      JMP     dbg_tron        ; CONT or STEP went on here
                MOVE    R4, @1[R1]      ; the line's number
                MOVE    R5, V_BRK
                MOVE    R6, @V_NBRK
:
                DEC[M]  R6, R6
        ?N      JMP     dbg_tron
                CMP     @R5++, R4
        ?!Z     JMP     :-
                MOVE    @V_CONT, R8     ; a breakpoint: Break in N
                MOVE    @V_CONTL, @V_CUR
                CALL    gr_stop         ; the text, before the message (basic_mach.nasm)
                MOVE    R1, S_BREAK
                CALL    put_msg
                CALL    dbg_show
                JMP     main
dbg_tron
                AND[M]  R0, @V_DBG, DBG_TRACE
        ?!Z     JMP     dbg_trace
                RET

; dbg_stop: STEP's stop, before the statement at R8
dbg_stop
                MOVE    @V_CONT, R8
                MOVE    @V_CONTL, @V_CUR
                CALL    dbg_set
                CALL    gr_stop         ; the text, before the line (basic_mach.nasm)
                CALL    dbg_show
                JMP     main

; dbg_trace: [N], N the number of the line that runs. Uses R1-R4.
dbg_trace
                MOVE    R1, 0x5B        ; [
                CALL    putc
                MOVE    R1, @V_CUR
                MOVE    R1, @1[R1]
                CALL    putdec
                MOVE    R1, 0x5D        ; ]
                JMP     putc            ; which returns to the caller

; TRACE ON | OFF: the number of each line as the program comes to it,
; or not
st_trace
                MOVE    R1, @R8++
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_ON*0x100
        ?Z      JMP     :+
                CMP     R1, T_OFF
        ?!Z     JMP     err_syntax
:
                CALL    stmt_end
                AND     @V_DBG, @V_DBG, 0xFFFFFFFE  ; DBG_TRACE off,
                CMP     R2, K_KW*K+I_ON*0x100
        ?Z      OR      @V_DBG, @V_DBG, DBG_TRACE  ; or on
                JMP     dbg_set         ; which returns to run_next

; STEP, in direct mode after a stop: one statement, as CONT goes on,
; and a stop before the next. run_other comes here with R8 at STEP; in a
; program it is no statement.
st_step
                TST     @V_CUR
        ?!Z     JMP     err_unknown
                MOVE    R8++, R8
                CALL    stmt_end
                CALL    st_cont         ; Can't continue, when CONT can't
                MOVE    @V_DSTEP, 2
                JMP     dbg_set         ; which returns to run_next

; dbg_show: at a stop that CONT goes on after, its line, V_CONTL, on a
; row of its own as LIST shows it, the statement that runs next, at
; V_CONT, in reversed colors on the screen; nothing when CONT cannot go
; on, in direct mode and in a FN over lines, whose stop main drops.
; Uses R1-R12.
dbg_show
                TST     @V_CONTL
        ?Z      RET
                CMP     @V_SBASE, STACK
        ?!Z     RET
                CALL    SCR_GETXY
                TST     R1
        ?!Z     CALL    _io_crlf
                MOVE    R8, @V_CONT
:
                CMP     @R8, T_COLON    ; as run passes over them
        ?Z      MOVE    R8++, R8
        ?Z      JMP     :-
                MOVE    @V_MARK, R8
                CALL    hue_any
                MOVE    R9, @V_CONTL
                MOVE    R10, @1[R9]
                CALL    list_pre
                MOVE    R9, @V_CONTL
                CALL    list_one
                CLR     @V_MARK
                CLR     @V_LMARK
                JMP     hue_off         ; which returns to the caller

; list_mark: for LIST, the token at R8: the statement at V_MARK starts,
; and is reversed from here, or a colon or ELSE ends it. Uses R1.
list_mark
                CMP     R8, @V_MARK
        ?Z      ONE     @V_LMARK
        ?Z      RET
                MOVE    R1, @R8
                CMP     R1, T_COLON
        ?!Z     CMP     R1, T_ELSE
        ?Z      CLR     @V_LMARK
                RET

; VARS: the variables with a value, one a row as LET writes them, A =
; 3.5, I% = 7, and N$ = "HELLO", a string cut with ... at the row's
; end, and the arrays that DIM made as DIM writes them, B(10, 5), in
; the order of the table of names, and in LIST's colors with LISTO's
; bit 1, and each compiled function as COMPILE writes it, COMPILE FNA. A
; name with no value, an array with no DIM, and any other function of
; DEF FN are left out. The break key stops it, as it stops LIST.
; Uses R1-R12.
VARS_ROW        .EQU    78              ; the last column of a string's closing quote
st_vars
                CALL    stmt_end
                CALL    hue_on
                MOVE    R9, @V_PEND
vars_next
                CMP     R9, @V_VEND
        ?Z      JMP     hue_off         ; which returns to run_next
                MOVE    R11, @2[R9]     ; the name's length and flags
                CMP     @1[R9], 0xFFFFFFFF
        ?Z      JMP     vars_skip       ; no value, or no DIM
                AND[M]  R0, R11, FUNC
        ?Z      JMP     :+
                TST     @1[R9]
        ?!N     JMP     vars_skip       ; a function that is not compiled
:
                MOVE    R8, @V_TP       ; the break key goes on after VARS
                CALL    poll_tick
                AND[M]  R0, R11, FUNC
        ?Z      JMP     :+
                CLR     R1
                CALL    hue
                MOVE    R1, S_VCOMP
                CALL    puts_b
:
                MOVE    R1, HUE_NAME
                CALL    hue
                SUB     R6, R9, @V_PEND
                CALL    lt_var          ; the name, with $ or %
                CLR     R1
                CALL    hue
                AND[M]  R0, R11, FUNC
        ?!Z     JMP     vars_eol
                AND[M]  R0, R11, ARRAY
        ?!Z     JMP     vars_arr
                MOVE    R1, 0x20
                CALL    putc
                MOVE    R1, 0x3D        ; =
                CALL    putc
                CALL    put_blank
                AND[M]  R0, R11, STRING
        ?!Z     JMP     vars_str
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    @FPU_X_LO, @R9
                MOVE    @FPU_X_HI, @1[R9]
                PUSH    R9
                PUSH    R11
                CALL    put_num
                POP     R11
                POP     R9
                JMP     vars_eol
; a string: in quotes, and cut with ... where its closing quote would
; pass VARS_ROW
vars_str
                MOVE    R1, HUE_STR
                CALL    hue
                MOVE    R1, 0x22
                CALL    putc
                CALL    SCR_GETXY
                MOVE    R10, VARS_ROW
                SUB     R10, R10, R1    ; the room for the characters
                MOVE    R12, @1[R9]     ; the length
                MOVE    R7, @R9         ; the characters
                CLR     R5              ; no ...
                CMP     R10, R12
        ?!C     JMP     :+
                SUB     R12, R10, 3
                ONE     R5
:
                DEC[M]  R12, R12
        ?N      JMP     :+
                MOVE    R1, @R7++
                CALL    putc
                JMP     :-
:
                TST     R5
        ?Z      JMP     :+
                MOVE    R1, 0x2E        ; ...
                CALL    putc
                MOVE    R1, 0x2E
                CALL    putc
                MOVE    R1, 0x2E
                CALL    putc
:
                MOVE    R1, 0x22
                CALL    putc
                JMP     vars_eol
; an array: its sizes less 1, as DIM has them
vars_arr
                MOVE    R1, 0x28        ; (
                CALL    putc
                MOVE    R1, HUE_NUM
                CALL    hue
                ADD     R10, @R9, @V_VEND  ; the data: the sizes
                DEC     R1, @R10
                CALL    putdec
                CLR     R1
                CALL    hue
                TST     @1[R10]
        ?Z      JMP     :+              ; one dimension
                MOVE    R1, 0x2C        ; ,
                CALL    putc
                CALL    put_blank
                MOVE    R1, HUE_NUM
                CALL    hue
                DEC     R1, @1[R10]
                CALL    putdec
                CLR     R1
                CALL    hue
:
                MOVE    R1, 0x29        ; )
                CALL    putc
vars_eol
                CALL    _io_crlf
vars_skip
                AND     R1, R11, NAME_LEN
                ADD     R1, R1, 3
                SHR     R1, R1, 2       ; the name's words
                ADD     R9, R9, R1
                ADD     R9, R9, 3
                JMP     vars_next

; WHERE: the frames, the last first, one a row: GOSUB from N, ON FRAME
; from N, PROC from N, and FN from N, N the line of the call, FOR V in N
; and DO in N, N the line of the FOR and the DO, and no row for an L
; frame. A frame made in direct mode has no line. After an error that no
; TRAP took, the frames are those that a TRAP's handler would have
; (tr_level, basic_trap.nasm), until a typed line that does not start
; with WHERE, VARS, RETURN, NEXT, ENDPROC, or LOOP (tr_typed), RUN, CLR,
; NEW, or an edit. In
; LIST's colors with LISTO's bit 1, and the break key stops it, as it
; stops LIST. Uses R1-R12.
st_where
                CALL    stmt_end
                CALL    hue_on
                MOVE    R9, @V_FP
wh_next
                CALL    himem
                CMP     R9, R2
        ?!C     JMP     hue_off         ; which returns to run_next
                MOVE    R10, @R9        ; the frame's first word
                SHR     R11, R10, 24    ; its letter
                CLR     R12             ; the line, or 0
                MOVE    R1, WH_KINDS
:
                MOVE[M] R2, @R1++
        ?Z      JMP     wh_skip         ; an L frame
                SHR     R3, R2, 24
                CMP     R3, R11
        ?!Z     JMP     :-
                MOVE    R8, @V_TP       ; the break key goes on after WHERE
                PUSH    R2
                CALL    poll_tick
                CLR     R1
                CALL    hue
                MOVE    R2, @SP
                AND     R3, R2, 0xFF    ; the word of the line
                ADD     R3, R3, R9
                MOVE    R12, @R3
                SHR     R1, R2, 8
                AND     R1, R1, 0xFFFF  ; the kind's text
                CMP     R11, 0x47       ; G
        ?!Z     JMP     :+
                AND[M]  R0, R10, FH_MARK
        ?!Z     MOVE    R1, S_WONF      ; ON FRAME's handler
:
                CALL    puts_b
                CMP     R11, 0x46       ; F
        ?!Z     JMP     :+
                CALL    put_blank
                MOVE    R1, HUE_NAME
                CALL    hue
                MOVE    R6, @1[R9]      ; the variable's offset
                CALL    lt_var
:
                POP     R2
                TST     R12
        ?Z      JMP     wh_eol          ; in direct mode
                CLR     R1
                CALL    hue
                MOVE    R1, S_WFROM
                CMP     R11, 0x46       ; F
        ?!Z     CMP     R11, 0x44       ; D
        ?Z      MOVE    R1, S_WIN
                CALL    puts_b
                MOVE    R1, HUE_LINE
                CALL    hue
                MOVE    R1, @1[R12]     ; the line's number
                CALL    putdec
wh_eol
                CALL    _io_crlf
wh_skip
                SHR     R1, R10, 16
                AND     R1, R1, 0xFF    ; the frame's words
                ADD     R9, R9, R1
                JMP     wh_next

; The kinds of frame that WHERE shows: the letter in bits 31..24, the
; text in bits 23..8, and the word of the line in bits 7..0
WH_KINDS
                .DAT    0x47000002+S_WGOSUB*0x100, 0x50000002+S_WPROC*0x100
                .DAT    0x4E000002+S_WFN*0x100, 0x46000007+S_WFOR*0x100
                .DAT    0x44000002+S_WDO*0x100, 0
S_VCOMP
                .ASCII_B 'COMPILE '
                .DAT    0
S_WGOSUB
                .ASCII_B 'GOSUB'
S_WONF          .ASCII_B 'ON FRAME'
                .DAT    0
S_WPROC         .ASCII_B 'PROC'
                .DAT    0
S_WFN           .ASCII_B 'FN'
S_WFOR          .ASCII_B 'FOR'
S_WDO           .ASCII_B 'DO'
S_WFROM         .ASCII_B ' from '
S_WIN           .ASCII_B ' in '
                .DAT    0

; BREAK N: a breakpoint at line N, where the program stops as STOP
; stops it, before the line's first statement, and CONT and STEP go on;
; Undefined line when there is no line N, and Out of memory past
; BRK_MAX; BREAK OFF N: none at line N; BREAK OFF: none at all; BREAK:
; the lines that have one on a row, in the order they were set. Uses
; R1-R12.
st_break
                CMP     @R8, T_OFF
        ?Z      JMP     brk_off
                CALL    at_end
        ?Z      JMP     brk_list
                CALL    eval_word
                MOVE    R10, R1
                CALL    stmt_end
                MOVE    R3, R10
                CALL    find_line
        ?!Z     JMP     err_line
                CALL    brk_find
        ?!Z     RET                     ; set already
                CMP     @V_NBRK, BRK_MAX
        ?!C     JMP     err_memory
                ADD     R1, @V_NBRK, V_BRK
                MOVE    @R1, R10
                ADD     @V_NBRK, @V_NBRK, 1
                JMP     dbg_set         ; which returns to run_next
brk_off
                MOVE    R8++, R8
                CALL    at_end
        ?!Z     JMP     :+
                CALL    stmt_end
                CLR     @V_NBRK         ; none at all
                JMP     dbg_set
:
                CALL    eval_word
                MOVE    R10, R1
                CALL    stmt_end
                CALL    brk_find
        ?Z      RET                     ; none at line N
                DEC     @V_NBRK, @V_NBRK
:
                CMP     R1, V_BRK+BRK_MAX-1
        ?!C     JMP     dbg_set         ; the rest moved down
                MOVE    @R1, @1[R1]
                MOVE    R1++, R1
                JMP     :-
brk_list
                CALL    stmt_end
                MOVE    R9, V_BRK
                MOVE[M] R10, @V_NBRK
        ?Z      RET
:
                MOVE    R1, @R9++
                CALL    putdec
                DEC[M]  R10, R10
        ?Z      JMP     _io_crlf        ; which returns to run_next
                CALL    put_blank
                JMP     :-

; brk_find: R1 the breakpoint of line R10 in V_BRK, and not Z; or Z when
; there is none. Uses R1 and R2.
brk_find
                MOVE    R1, V_BRK
                ADD     R2, @V_NBRK, V_BRK
:
                CMP     R1, R2
        ?Z      RET
                CMP     @R1, R10
        ?Z      JMP     :+
                MOVE    R1++, R1
                JMP     :-
:
                CMP     R0, 1           ; not Z
                RET

; brk_renum: for RENUMBER, each breakpoint's line its new number, with
; rn_new (basic_edit.nasm), before the lines get theirs. The breakpoint
; of a line that is not there goes, as another line may get its number.
; Uses R1-R6 and R12.
brk_renum
                MOVE    R5, V_BRK       ; the next breakpoint,
                MOVE    R2, V_BRK       ; and where it is kept
                MOVE    R6, @V_NBRK
:
                DEC[M]  R6, R6
        ?N      JMP     :+
                MOVE    R3, @R5++
                CALL    rn_new
        ?Z      MOVE    @R2++, R4
                JMP     :-
:
                SUB     @V_NBRK, R2, V_BRK
                JMP     dbg_set         ; which returns to the caller
