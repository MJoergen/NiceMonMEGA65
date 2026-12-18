; BASIC's debugger (issue #200, doc/BASIC.md, "The debugger"): TRACE,
; STEP, and the line shown at a stop (stage 1), VARS (stage 2), WHERE
; (stage 3), and BREAK (stage 4), and PROFILE (issue #229).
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
;
; PROFILE ON turns the hook on too, and counts the cycles of each line
; and how often it is come to, in a table of the heap as long as the
; program, V_PTAB, with a line's counts at the line's own offset from
; V_PBEG, after PROF_HEAD words of its own. The first hook in a line of
; the program makes it, so it comes after RUN's and CLR's empty heap,
; and an edit drops it (clear_cache), as NEW, LOAD, and HIMEM do
; (heap_reset). Each hook adds the cycles since the last hook left to
; the line that ran then, which is not V_CUR after a GOTO, and reads
; the counter again as it leaves, so its own time does not count, nor
; does the time of the keys' poll, which it calls at every POLL_EVERY-th
; statement while PROFILE alone is on. The hook runs before the tests
; that pass over ON FRAME's handler and a FN over lines, whose lines
; count, and fn_leave is a hook too, so the rest of the statement that
; called a FN over lines counts for the caller's line. main forgets the
; line that ran, so that a stop's time counts for none. PROFILE lists
; the routines, each the lines from a DEF of a PROC or of a FN over
; lines up to the next, and the lines, that took the most cycles, with
; the milliseconds from the ratio of the cycles to the microseconds
; since the table was made.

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
DBG_PROF        .EQU    2               ; and PROFILE ON
V_PTAB          .EQU    0xFFFFE7DC      ; PROFILE's table in the heap, or 0
; The words of PROFILE's table before the lines' counts, from its start:
; the cycles and the microseconds when it was made or cleared, 2 words
; each, the cycles when the hook left last, 2 words, the line that ran
; then, or 0, the statements until the hook polls the keys, the cycles
; of all the lines, and the milliseconds of a cycle, a double each, and
; the sum of a routine's cycles while PROFILE lists, 2 words. A line's
; counts are its cycles, 2 words, and how often it was come to.
PROF_HEAD       .EQU    14
PROF_ROUTS      .EQU    5               ; the routines that PROFILE lists, at most,
PROF_LINES      .EQU    10              ; and the lines
PROF_CUT        .EQU    51              ; the characters of a line that its row shows
PROF_MARK       .EQU    0x80000000      ; in a line's cycles' high word: listed,
PROF_RMARK      .EQU    0x40000000      ; or listed as a routine's first line
PROF_HIGH       .EQU    0x3FFFFFFF      ; and the bits of the cycles

; dbg_init: the debugger off, for the cold start. Uses R1.
dbg_init
                CLR     @V_PTAB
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

; dbg_poll: the profile's hook while PROFILE is on, and dbg_hook.
; dbg_hook: poll_key, and then, before the statement at R8 of a
; program's line, but in ON FRAME's handler and in a FN over lines:
; STEP's stop when its count ends, and else, when it is the line's
; first statement, a breakpoint's stop, or TRACE's [N], so that [N]
; comes when the statement runs, after STEP or CONT at a stop too.
; Uses R1-R6.
dbg_poll
                AND[M]  R0, @V_DBG, DBG_PROF
        ?Z      JMP     dbg_hook
                CALL    prof_in
                ONE     @V_POLL         ; the hook again at the next statement
                CMP     @V_DBG, DBG_PROF
        ?!Z     JMP     :+              ; TRACE too
                OR[M]   R0, @V_DSTEP, @V_NBRK
        ?!Z     JMP     :+              ; STEP, or a breakpoint
                MOVE[M] R1, @V_PTAB
        ?Z      JMP     :+
                DEC[M]  @7[R1], @7[R1]
        ?!Z     JMP     prof_out        ; the keys at every POLL_EVERY-th statement alone
                MOVE    @7[R1], POLL_EVERY
:
                CALL    dbg_hook
; prof_out: the cycles as the hook leaves
prof_out
                MOVE[M] R1, @V_PTAB
        ?Z      RET
                MOVE    @4[R1], @CYCLE_LO
                MOVE    @5[R1], @CYCLE_HI
                RET
dbg_hook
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

; prof_in: for the profile's hook, the cycles since it left last to the
; line that ran then, and the line at V_CUR the one that runs, or none in
; direct mode, come to when R8 is its first statement. The first hook in
; a line of the program makes the table, or ends in Out of memory. Uses
; R1-R6.
prof_in
                MOVE    R1, @CYCLE_LO
                MOVE    R2, @CYCLE_HI
                MOVE[M] R3, @V_PTAB
        ?Z      JMP     pi_new
                CALL    prof_add
                MOVE[M] R4, @V_CUR
                MOVE    @6[R3], R4      ; the line that runs, or 0
        ?Z      RET
                ADD     R5, R4, 2
                CMP     R5, R8
        ?!Z     RET                     ; not its first statement
                SUB     R4, R4, @V_PBEG
                ADD     R4, R4, R3
                ADD     @PROF_HEAD+2[R4], @PROF_HEAD+2[R4], 1
                RET
pi_new
                TST     @V_CUR
        ?Z      RET                     ; direct mode
                SUB     R1, @V_PEND, @V_PBEG
                ADD     R1, R1, PROF_HEAD
                MOVE    R2, TAG_PROF
                CALL    salloc          ; basic_str.nasm
                MOVE    @V_PTAB, R1
                CALL    prof_clr
                JMP     prof_in         ; which counts from now

; prof_add: the cycles from the hook's last leave up to R2:R1 to the
; counts of the line that ran then, in the table at R3, when one ran.
; Uses R4-R6.
prof_add
                MOVE[M] R4, @6[R3]
        ?Z      RET
                SUB     R4, R4, @V_PBEG
                ADD     R4, R4, R3
                SUB[M]  R5, R1, @4[R3]
                SUB[MC] R6, R2, @5[R3]
                ADD[M]  @PROF_HEAD[R4], @PROF_HEAD[R4], R5
                ADD[C]  @PROF_HEAD+1[R4], @PROF_HEAD+1[R4], R6
                RET

; prof_ret: for fn_leave (basic_struct.nasm), the cycles of a FN over
; lines up to its return to the line that ran last, and the rest of the
; statement that called it to the caller's line, V_CUR again. Keeps R1.
; Uses R2-R6.
prof_ret
                PUSH    R1
                MOVE    R1, @CYCLE_LO
                MOVE    R2, @CYCLE_HI
                MOVE[M] R3, @V_PTAB
        ?Z      JMP     :+
                CALL    prof_add
                MOVE    @6[R3], @V_CUR
                MOVE    @4[R3], @CYCLE_LO
                MOVE    @5[R3], @CYCLE_HI
:
                POP     R1
                RET

; prof_clr: the table's counts 0, with the cycles and the microseconds
; of now, and the keys polled at the next statement. Uses R1-R3.
prof_clr
                MOVE[M] R1, @V_PTAB
        ?Z      RET
                SUB     R2, @V_PEND, @V_PBEG
                ADD     R2, R2, PROF_HEAD
                MOVE    R3, R1
:
                MOVE    @R3++, R0
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                MOVE    @R1, @CYCLE_LO
                MOVE    @1[R1], @CYCLE_HI
                MOVE    @2[R1], @TIME_LO
                MOVE    @3[R1], @TIME_HI
                ONE     @7[R1]
                RET

; PROFILE ON: the counts 0, and counted from the next statement on, in
; a program, or from RUN; PROFILE OFF: no longer counted, and kept;
; PROFILE: the PROF_ROUTS routines and then the PROF_LINES lines that
; took the most cycles, the most first, each with its share of the
; cycles of all the lines, its milliseconds, how often a line was come
; to, and the line, the DEF of a routine, as LIST shows it, cut to the
; row. The routines are listed only when a DEF of a PROC or of a FN over
; lines starts one, and the lines before the first are one too. The
; break key stops it, as it stops LIST. Uses R1-R12.
st_profile
                MOVE    R1, @R8
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_ON*0x100
        ?Z      JMP     :+
                CMP     R1, T_OFF
        ?Z      JMP     :+
                CALL    stmt_end
                JMP     prof_list
:
                MOVE    R8++, R8
                PUSH    R2
                CALL    stmt_end
                POP     R2
                MOVE[M] R1, @V_PTAB
        ?!Z     CLR     @6[R1]          ; no line ran
                AND     @V_DBG, @V_DBG, 0xFFFFFFFF-DBG_PROF  ; DBG_PROF off,
                CMP     R2, K_KW*K+I_ON*0x100
        ?!Z     JMP     dbg_set         ; which returns to run_next
                OR      @V_DBG, @V_DBG, DBG_PROF  ; or on, from 0
                CALL    prof_clr
                JMP     dbg_set
prof_list
                MOVE[M] R12, @V_PTAB
        ?Z      RET                     ; nothing counted
                MOVE    @FPU_X_W, R0    ; the cycles of all the lines, from 0
                CLR     R9              ; and not 0 when a DEF starts a routine
                MOVE    R7, @V_PBEG
:
                CMP     R7, @V_PEND
        ?!C     JMP     :+
                CALL    prof_def
        ?Z      ONE     R9
                CALL    prof_ent
                AND     @1[R11], @1[R11], PROF_HIGH  ; none listed yet
                MOVE    @FPU_X_LO, @R11
                MOVE    @FPU_X_HI, @1[R11]
                MOVE    @FPU_CMD, FPU_UTOF
                MOVE    @FPU_CMD, FPU_ADD
                ADD     R7, R7, @R7
                JMP     :-
:
                MOVE    @8[R12], @FPU_X_LO
                MOVE    @9[R12], @FPU_X_HI
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     RET                     ; no cycles
                SUB[M]  R1, @CYCLE_LO, @R12  ; the cycles since the table was made,
                SUB[MC] R2, @CYCLE_HI, @1[R12]
                SUB[M]  R3, @TIME_LO, @2[R12]  ; and the microseconds
                SUB[MC] R4, @TIME_HI, @3[R12]
                MOVE    @FPU_X_LO, R3
                MOVE    @FPU_X_HI, R4
                MOVE    @FPU_CMD, FPU_UTOF
                MOVE    @FPU_X_LO, R1
                MOVE    @FPU_X_HI, R2
                MOVE    @FPU_CMD, FPU_UTOF
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @FPU_X_W, 1000
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @10[R12], @FPU_X_LO  ; the milliseconds of a cycle
                MOVE    @11[R12], @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                TST     R9
        ?Z      JMP     pl_lines        ; no routines
                MOVE    R10, PROF_ROUTS
:
                CALL    prof_rout
        ?Z      JMP     :+
                MOVE    R7, R9
                CALL    prof_ent
                OR      @1[R11], @1[R11], PROF_RMARK
                MOVE    R6, 0xFFFFFFFF  ; no count
                CALL    prof_row
                DEC[M]  R10, R10
        ?!Z     JMP     :-
:
                CALL    _io_crlf
pl_lines
                MOVE    R10, PROF_LINES
:
                CALL    prof_line
        ?Z      RET
                MOVE    R7, R9
                CALL    prof_ent
                OR      @1[R11], @1[R11], PROF_MARK
                CALL    prof_row
                DEC[M]  R10, R10
        ?!Z     JMP     :-
                RET

; prof_ent: R11 the counts of the line at R7 in the table at R12
prof_ent
                SUB     R11, R7, @V_PBEG
                ADD     R11, R11, R12
                ADD     R11, R11, PROF_HEAD
                RET

; prof_more: R9 the line at R7, R5:R4 the cycles R2:R1, and R6 the line's
; count at R11, when they are more than R5:R4
prof_more
                CMP     R5, R2
        ?C      JMP     :+
        ?!Z     RET
                CMP     R4, R1
        ?!C     RET
:
                MOVE    R4, R1
                MOVE    R5, R2
                MOVE    R9, R7
                MOVE    R6, @2[R11]
                RET

; prof_line: R9 the line not listed yet with the most cycles, R5:R4 its
; cycles, and R6 its count, and not Z; Z when each line with cycles is
; listed. Uses R1, R2, R7, and R11.
prof_line
                CLR     R4
                CLR     R5
                CLR     R9
                MOVE    R7, @V_PBEG
:
                CMP     R7, @V_PEND
        ?!C     JMP     :+
                CALL    prof_ent
                MOVE    R2, @1[R11]
                AND[M]  R0, R2, PROF_MARK
                AND     R2, R2, PROF_HIGH
                MOVE    R1, @R11
        ?Z      CALL    prof_more
                ADD     R7, R7, @R7
                JMP     :-
:
                TST     R9
                RET

; prof_rout: R9 the first line of the routine not listed yet with the
; most cycles, and R5:R4 its cycles, and not Z; Z when each routine
; with cycles is listed. R3 is the routine's first line, and words 12
; and 13 of the table at R12 its cycles so far. Uses R1-R3, R6-R8, and
; R11.
prof_rout
                CLR     R4
                CLR     R5
                CLR     R9
                MOVE    R7, @V_PBEG
                MOVE    R3, R7
                CLR     @12[R12]
                CLR     @13[R12]
prr_line
                CMP     R7, @V_PEND
        ?!C     JMP     prr_end
                CMP     R7, R3
        ?Z      JMP     :+              ; its first line
                PUSH    R3
                CALL    prof_def
                POP     R3
        ?!Z     JMP     :+
                CALL    prr_cmp         ; the routine before this one
                MOVE    R3, R7
                CLR     @12[R12]
                CLR     @13[R12]
:
                CALL    prof_ent
                AND     R2, @1[R11], PROF_HIGH
                ADD[M]  @12[R12], @12[R12], @R11
                ADD[C]  @13[R12], @13[R12], R2
                ADD     R7, R7, @R7
                JMP     prr_line
prr_end
                CALL    prr_cmp
                TST     R9
                RET
prr_cmp
                PUSH    R7
                MOVE    R7, R3
                CALL    prof_ent
                AND[M]  R0, @1[R11], PROF_RMARK
        ?!Z     JMP     :+              ; listed
                MOVE    R1, @12[R12]
                MOVE    R2, @13[R12]
                CALL    prof_more
:
                POP     R7
                RET

; prof_def: Z when the line at R7 starts with a DEF that has no =, of a
; PROC or of a FN over lines. Uses R2, R3, R8, and R11.
prof_def
                AND     R11, @2[R7], 0xFFFFFF00
                CMP     R11, K_KW*K+I_DEF*0x100
        ?!Z     RET
                ADD     R8, R7, 3
:
                MOVE[M] R11, @R8
        ?Z      RET                     ; the line's end
                CMP     R11, T_COLON
        ?Z      RET
                CMP     R11, T_EQ
        ?Z      JMP     :+
                CALL    tok_skip
                JMP     :-
:
                CMP     R0, 1           ; not Z
                RET

; prof_row: a row of PROFILE: the share of the cycles R5:R4 in those of
; all the lines, in the table at R12, their milliseconds, the count R6,
; or blanks for 0xFFFFFFFF, and the line at R9 as LIST shows it, cut to
; the row. Keeps R9-R12. Uses R1-R8.
prof_row
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                PUSH    R6
                MOVE    @FPU_X_LO, R4
                MOVE    @FPU_X_HI, R5
                MOVE    @FPU_CMD, FPU_UTOF
                MOVE    @FPU_CMD, FPU_DUP
                MOVE    @FPU_X_LO, @10[R12]
                MOVE    @FPU_X_HI, @11[R12]
                MOVE    @FPU_CMD, FPU_MUL
                MOVE    @FPU_CMD, FPU_ROUND
                MOVE    R10, @FPU_X_W   ; the milliseconds
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    @FPU_X_W, 1000
                MOVE    @FPU_CMD, FPU_MUL
                MOVE    @FPU_X_LO, @8[R12]
                MOVE    @FPU_X_HI, @9[R12]
                MOVE    @FPU_CMD, FPU_DIV
                MOVE    @FPU_CMD, FPU_ROUND
                MOVE    R11, @FPU_X_W   ; and the share, in tenths of a percent
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R8, @V_TP       ; the break key goes on after PROFILE
                CALL    poll_tick
                MOVE    @io.mpu_b, 10
                MOVE    @io.mpu_a, R11
                MOVE    R1, @io.mpu_udivq
                MOVE    R11, @io.mpu_udivr
                MOVE    R5, 3
                CALL    put_rdec
                MOVE    R1, 0x2E        ; .
                CALL    putc
                ADD     R1, R11, 0x30
                CALL    putc
                MOVE    R1, 0x25        ; %
                CALL    putc
                MOVE    R1, R10
                MOVE    R5, 8
                CALL    put_rdec
                MOVE    R1, S_PMS
                CALL    puts_b
                POP     R1              ; the count
                MOVE    R5, 7
                CMP     R1, 0xFFFFFFFF
        ?Z      JMP     :+
                CALL    put_rdec
                JMP     :++
:
                CALL    put_blanks
:
                CALL    put_blank
                CALL    put_blank
                PUSH    @V_LISTO        ; the line, plain, into FIND_TXT (basic_edit.nasm)
                CLR     @V_LISTO
                CLR     @V_LDEP
                CLR     @V_LNW
                MOVE    @V_FLIT, FIND_LIT
                MOVE    @V_SPOS, FIND_TXT
                MOVE    R9, @4[SP]
                CALL    list_one
                CLR     @V_SPOS
                CLR     @V_FLIT
                POP     R1
                MOVE    @V_LISTO, R1
                MOVE    R7, FIND_TXT
                MOVE    R6, PROF_CUT
:
                AND     R1, @R7++, 0xFF
                CMP     R1, 0x0A        ; its end
        ?Z      JMP     :+
                CALL    putc
                DEC[M]  R6, R6
        ?!Z     JMP     :-
:
                CALL    _io_crlf
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                RET

; put_rdec: R1 in decimal, unsigned, after the blanks that make it R5
; characters wide. put_blanks: R5 blanks. Uses R1-R6.
put_rdec
                MOVE    R6, R1
                MOVE    @io.mpu_b, 10
:
                DEC     R5, R5
                MOVE    @io.mpu_a, R6
                MOVE[M] R6, @io.mpu_udivq
        ?!Z     JMP     :-
                PUSH    R1
                CALL    put_blanks
                POP     R1
                JMP     putdec          ; which returns to the caller
put_blanks
                DEC[M]  R5, R5
        ?N      RET
                CALL    put_blank
                JMP     put_blanks

S_PMS           .ASCII_B ' ms  '
