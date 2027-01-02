; BASIC's programs (stage 3, issue #114, doc/BASIC.md, "Programs"): the
; lines, their entry, LIST, and the statements that run them, RUN, GOTO,
; GOSUB and RETURN, IF with THEN and ELSE, FOR and NEXT, END, STOP, CONT,
; NEW, CLR, and REM; and the keys: BASIC's line input, the break key,
; the keys typed ahead, GET, and INPUT.
;
; A line is its length in words, its number, its tokens, as tokenize
; makes them (basic_expr.nasm), and the 0 that ends them, so the next
; line starts right after that 0. The lines go from PROGRAM to V_PEND, in
; the order of their numbers, and the variables follow them, from V_PEND
; to V_VEND, so that a variable's token holds its offset from V_PEND,
; which an edit moves with the variables. The arrays' data follows the
; variables, from V_VEND to V_AEND, so that an array's entry holds the
; offset of its data from V_VEND, which a new variable moves with the
; data. An empty program writes no word at PROGRAM. A line number after GOTO, GOSUB, RUN, THEN, and ELSE
; is a K_LINE token, with the address of its line in the word after it,
; 0 until the first jump finds the line. An edit clears those words, and
; drops the frames and CONT, but keeps the variables.
;
; V_CUR is the line that runs, 0 in direct mode, where the statements are
; those of V_TOK. At the end of a line, run goes on with the next, and at
; the end of the program it goes back to main. A statement that jumps
; sets V_CUR and V_TP, where run_next goes on.
;
; The frames of FOR, GOSUB, DO, PROC, FN, and LOCAL are in a region of
; FRAMES words below the top of BASIC's memory, himem, and grow down from
; it, V_FP the last. The top of the arrays is FRAMES words below himem. A
; frame's first word has its kind in bits 31..24, a letter, and its words
; in bits 23..16, SIZE1 each, so that a walk passes over any frame. A
; GOSUB frame is GOSUB_TAG, the token after its statement, and its line.
; The frame of ON FRAME's handler is a GOSUB frame with FH_MARK in its
; first word, and with FH_SLEEP too, two more words, the end of the SLEEP
; that the handler came in, where its RETURN goes on waiting.
; A FOR frame is FOR_TAG with the FPU's command that compares the
; variable with the limit, the variable's offset, the limit, the step,
; the token after the FOR statement, the body's start, and its line.
; basic_struct.nasm has the others.
;
; The break key is CTRL-C, a byte of the console. run polls the console
; every POLL_EVERY statements, and LIST at each line, with con_key and no
; wait, and a byte that is not CTRL-C goes into a ring of RING keys typed
; ahead, or is dropped when the ring is full. getline, GET, and INPUT read
; the ring first. getline reads the line of BASIC, as con_getline reads
; one, on the entries con_key, scr_back, and fs_complete (doc/BASIC.md,
; "What the stages need of the monitor").

V_PBEG          .EQU    0xFFFFE0BE      ; the program's start: PROGRAM, the RAM's first word
V_LTOP          .EQU    0xFFFFE0BF      ; while LOAD reads a program's text: the highest number of a line that it stored, or 0
V_PEND          .EQU    0xFFFFED58      ; the end of the program, where the variables start
V_CUR           .EQU    0xFFFFED59      ; the line that runs, or 0 in direct mode
V_FP            .EQU    0xFFFFED5A      ; the last frame
V_HIMEM         .EQU    0xFFFFED5B      ; the top of BASIC's memory, or 0 for the RAM's
V_CONT          .EQU    0xFFFFED5C      ; where CONT goes on, the token,
V_CONTL         .EQU    0xFFFFED5D      ; and its line, 0 when it cannot
V_STORE         .EQU    0xFFFFED5E      ; not 0 while a line to store is tokenized
V_LNUM          .EQU    0xFFFFED5F      ; the number of the line entered
V_LPREV         .EQU    0xFFFFED60      ; for LIST: the token before
V_RHEAD         .EQU    0xFFFFED61      ; the ring of the keys typed ahead: where the next goes,
V_RTAIL         .EQU    0xFFFFED62      ; and the next to read, the same when it is empty
V_POLL          .EQU    0xFFFFED63      ; the statements until the next poll
V_REDO          .EQU    0xFFFFED64      ; the token after INPUT while INPUT reads, else 0
V_FSTMT         .EQU    0xFFFFED66      ; the statement that ran before ON FRAME's handler, for FRAMELINE
V_RING          .EQU    0xFFFFED70      ; the ring, RING words
V_FLINE         .EQU    0xFFFFED6D      ; the K_LINE token of ON FRAME's handler, or 0 for none,
V_FLAST         .EQU    0xFFFFED6E      ; the frame counter when the handler was called last,
V_FIN           .EQU    0xFFFFED6F      ; and the handler's frame, while it runs
V_LISTO         .EQU    0xFFFFE890      ; LISTO's bits: 1 indents LIST, 2 colors LIST, DIS, DUMP, DIR, and HELP, 4 LIST's empty lines
V_LCOL          .EQU    0xFFFFE891      ; while they color: the user's color, with bit 0 set, else 0,
V_LHUE          .EQU    0xFFFFE892      ; and the color set now
V_LREQ          .EQU    0xFFFFEE31      ; the color that hue was asked for last, for FIND's mark
V_LDEP          .EQU    0xFFFFE893      ; for LIST: the depth of the blocks,
V_LNW           .EQU    0xFFFFE894      ; and the digits of the last line's number
GAP             .EQU    10              ; for LISTO's bit 2: a larger step of the numbers is a gap
LIST_INDENT     .EQU    16              ; the blanks of an indent at most
HUE_LINE        .EQU    0x888           ; LISTO's colors: line numbers and addresses, gray,
HUE_NUM         .EQU    0x9F9           ; numbers, light green,
HUE_NAME        .EQU    0x99F           ; names and registers, light blue,
HUE_STR         .EQU    0xFF0           ; strings and DATA, yellow,
HUE_REM         .EQU    0x0FF           ; REM, cyan,
HUE_ROM         .EQU    0xF9F           ; and DIR's .ROM files, light magenta; 0 is the user's color
V_AEND          .EQU    0xFFFFED65      ; the end of the arrays' data
V_SBASE         .EQU    0xFFFFED68      ; SP where the statements run, STACK but in a FN over lines,
V_ELIM          .EQU    0xFFFFED69      ; the SP below which an expression is too deep,
V_SSB           .EQU    0xFFFFED6A      ; and the strings' stack's entries below them
V_ITOK          .EQU    0xFFFFED91      ; the tokens of INPUT's line, TOK_MAX words, after a 0
V_RND           .EQU    0xFFFFEE3E      ; the state of RND's generator, 2 words, low first, never 0
V_LINE          .EQU    0xFFFFEE40      ; the line, EDIT_MAX words and a 0, or LINE_MAX, one over for LOAD, and a 0
EDIT_MAX        .EQU    254             ; the characters of the screen editor's line, as LOAD's of a program
LINE_MAX        .EQU    76              ; the characters of a line of a .bin file that LOAD takes

FRAMES          .EQU    0x200           ; the words of the frames
LINE_LAST       .EQU    65535           ; the largest line number
SIZE1           .EQU    0x10000         ; a word of a frame, in its first word
GOSUB_TAG       .EQU    0x47000000      ; G
GOSUB_WORDS     .EQU    3
FH_MARK         .EQU    0x8000          ; in a GOSUB frame's first word: ON FRAME's handler's,
FH_SLEEP        .EQU    0x4000          ; and called in a SLEEP, whose end follows,
FH_WORDS        .EQU    5               ; in a frame of FH_WORDS words
FRAME_CNT       .EQU    0xFFFFFF10      ; the frame counter (DEVICES.md §1.11)
FOR_TAG         .EQU    0x46000000      ; F, with the FPU's command in bits 15..0
FOR_WORDS       .EQU    8
CMD_LE          .EQU    0x031C          ; CMP 3, Y <= X
CMD_GE          .EQU    0x061C          ; CMP 6, Y >= X
FPU_ADD         .EQU    0x10
MPU_A           .EQU    0xFFFFFF20      ; the math unit: A,
MPU_B           .EQU    0xFFFFFF21      ; B,
MPU_SHI         .EQU    0xFFFFFF23      ; bits 63..32 of A times B, signed,
MPU_LO          .EQU    0xFFFFFF24      ; and A times B, unsigned, bits 31..0,
MPU_HI          .EQU    0xFFFFFF25      ; and 63..32,
MPU_UREM        .EQU    0xFFFFFF29      ; and the remainder of A / B, unsigned
RING            .EQU    32              ; the keys typed ahead that the ring holds
POLL_EVERY      .EQU    64              ; the statements from one poll to the next

; get_lineno: the line number in decimal at R5, R3, and R5 after its
; digits; above LINE_LAST is a Syntax error. Uses R1 and R2.
get_lineno
                CLR     R3
:
                SUB     R1, @R5, 0x30
                CMP     R1, 10
        ?!C     RET
                DBL     R2, R3          ; 10 R3 + the digit
                SHL     R3, R3, 3
                ADD     R3, R3, R2
                ADD     R3, R3, R1
                CMP     R3, LINE_LAST+1
        ?!C     JMP     err_syntax
                MOVE    R5++, R5
                JMP     :-

; enter_line: the line at R5 that starts with a number, stored, or
; replacing the line of that number, or deleting it when nothing
; follows the number. Then main_line, with no READY. enter_store: the
; same, and back to the caller, for LOAD of a program's text. Uses R1-R12.
enter_line
                PUSH    main_line       ; where enter_store returns
enter_store
                CALL    get_lineno
                MOVE    @V_LNUM, R3
; enter_num: the same, for the text at R5 after the number at V_LNUM,
; for CHANGE (basic_edit.nasm)
enter_num
                ONE     @V_STORE        ; each name gets its variable
                CALL    tokenize_at
                CLR     @V_STORE
                CLR     @V_ETOK
                ADD     R9, R8, 3
                SUB     R9, R9, V_TOK   ; the words of the new line
                CALL    drop_run
                MOVE    R3, @V_LNUM
                TST     @V_LBAS
        ?Z      JMP     :+
                CMP     @V_LTOP, R3
        ?!C     JMP     :+
                MOVE    @V_LTOP, R3     ; LOAD: a line above those it stored,
                MOVE    R1, @V_PEND     ; at the end, with no find_line (#234)
                JMP     :++
:
                CALL    find_line
        ?!Z     JMP     :+
                PUSH    R1              ; the old line goes
                SUB     R2, R0, @R1
                ADD     R1, R1, @R1
                CALL    shift
                POP     R1
:
                CMP     R9, 3
        ?Z      JMP     enter_clear     ; no tokens: the line is deleted
                ADD     R3, @V_AEND, R9
                CALL    room
                PUSH    R1
                MOVE    R2, R9
                CALL    shift
                POP     R1
                MOVE    @R1++, R9
                MOVE    @R1++, @V_LNUM
                MOVE    R2, V_TOK
                SUB     R4, R9, 2
:
                MOVE    @R1++, @R2++
                DEC[M]  R4, R4
        ?!Z     JMP     :-
; The caches cleared, but not while LOAD reads a program's text, whose
; lines start from a NEW and have not run, so that each token's cache
; is still 0 (issue #234: a clear per line costs the square of the
; program's length).
enter_clear
                TST     @V_LBAS
        ?!Z     RET
; clear_cache: the addresses of the lines of the K_LINE and K_BLK tokens cleared,
; and those of the functions' DEFs (basic_struct.nasm),
; after an edit, which drops PROFILE's table (basic_dbg.nasm) too. Uses
; R1-R3 and R8.
clear_cache
                CLR     @V_PTAB
                MOVE    R1, @V_PBEG
cc_line
                CMP     R1, @V_PEND
        ?!C     JMP     fn_forget       ; and the DEFs of the functions
                ADD     R8, R1, 2
:
                MOVE[M] R2, @R8
        ?Z      JMP     :+
                SHR     R2, R2, 24
                CMP     R2, K_LINE
        ?!Z     CMP     R2, K_BLK
        ?Z      MOVE    @1[R8], R0
                CALL    tok_skip
                JMP     :-
:
                ADD     R1, R1, @R1
                JMP     cc_line

; find_line: R1 the line of number R3, and Z; or the first line after
; it, or V_PEND, and not Z
find_line
                MOVE    R1, @V_PBEG
:
                CMP     R1, @V_PEND
        ?!C     JMP     :+
                CMP     @1[R1], R3
        ?!C     RET
                ADD     R1, R1, @R1
                JMP     :-
:
                CMP     R0, 1           ; not Z
                RET

; shift: the program from R1 on, the variables, and the arrays, R2 words
; up, or down when R2 is negative. Uses R1-R5.
shift
                ADD     @V_PEND, @V_PEND, R2
                ADD     @V_VEND, @V_VEND, R2
                MOVE    R3, @V_AEND
                ADD     @V_AEND, R3, R2
                ADD     R2, R1, R2
; mem_move: the words from R1 up to R3 to R2 on; the two may overlap.
; Uses R1-R5.
mem_move
                SUB     R4, R3, R1
                CMP     R2, R1
        ?C      JMP     mm_down
                ADD     R2, R2, R4      ; up: from the last
:
                TST     R4
        ?Z      RET
                MOVE    @--R2, @--R3
                DEC     R4, R4
                JMP     :-
mm_down
                TST     R4
        ?Z      RET
                MOVE    @R2++, @R1++
                DEC     R4, R4
                JMP     mm_down

; tok_skip: R8 after the token at R8 and the words that its kind has,
; by the kind: a number's words, a string's or FIND's text and its 0,
; or REM's or DATA's, packed, in (n + 4) / 4 words. Uses R2 and R3.
tok_skip
                MOVE    R2, @R8++
                SHR     R3, R2, 24
                JMP     @TOK_SKIPS[R3]
ts_text
                AND     R2, R2, 0xFFFFFF
                ADD     R8, R8, R2
ts_1
                MOVE    R8++, R8        ; and its 0
ts_0
                RET
ts_4
                ADD     R8, R8, 4
                RET
ts_pack
                AND     R2, R2, 0xFFFFFF
                ADD     R2, R2, 4
                SHR     R2, R2, 2
                ADD     R8, R8, R2
                RET
TOK_SKIPS
                .DAT    ts_0, ts_0, ts_1, ts_1, ts_4, ts_text, ts_0, ts_0, ts_0
                .DAT    ts_0, ts_0, ts_0, ts_0, ts_0, ts_1, ts_pack, ts_0, ts_0
                .DAT    ts_0, ts_0, ts_0, ts_pack, ts_0, ts_0, ts_1, ts_text

; himem: R2 the top of BASIC's memory, HIMEM, or that of the RAM from
; PROGRAM, less the variables, the stack's room, and the TLS area. mem_top: R2 the top
; of the arrays, below the frames.
himem
                MOVE[M] R2, @V_HIMEM
        ?!Z     RET
                MOVE[M] R2, @RAM_WORDS
        ?Z      MOVE    R2, RAM_NONE
                ADD     R2, R2, PROGRAM-MON_VARS-BASIC_WORDS-STACK_ROOM
                CMP     @TLS_H_MAGIC, TLS_MAGIC
        ?Z      SUB     R2, R2, TLS_WORDS  ; and the TLS area, where the TLS image is (doc/TLS.md)
                RET
mem_top
                CALL    himem
                SUB     R2, R2, FRAMES
                RET

; drop_run: no frames, and drop_state. drop_state: no CONT, no ON FRAME
; handler, no TRAP and no error that waits for its RESUME, READ from the
; first DATA, no channel open (basic_file.nasm), and no endpoint of UDP
; (basic_net.nasm), for an error, which keeps the frames for WHERE
; (basic_dbg.nasm) up to the next typed line (tr_typed, basic_trap.nasm).
; Uses R2.
drop_run
                CALL    himem
                MOVE    @V_FP, R2
                CLR     @V_EFR          ; none that an error kept
drop_state
                CALL    prog_drop
                CLR     @V_BSKIP        ; no breakpoint passed over (basic_dbg.nasm)
                CLR     @V_CONTL
                CLR     @V_FLINE        ; no ON FRAME handler
                CLR     @V_FIN
                CLR     @V_TRAP
                CLR     @V_RTOK
                CLR     @V_DPTR
                CLR     @V_DTOK
                RET

; new_prog: no program, no variables, no arrays, no strings, and no
; breakpoints (basic_dbg.nasm), which dbg_poll then finds off. Uses R2.
new_prog
                CLR     @V_NBRK
                MOVE    @V_PEND, @V_PBEG
                MOVE    @V_VEND, @V_PBEG
                MOVE    @V_AEND, @V_PBEG
                CALL    heap_reset
                JMP     drop_run

; clr_vars: every variable not assigned, every array not made, no
; strings, no frames and no CONT, and no WINDOW. A length of 0 or above 16 cuts the
; table there, as var_find does. Uses R1 and R2.
clr_vars
                CLR     @V_WIN          ; and no WINDOW
                CALL    heap_reset
                MOVE    R1, @V_PEND
:
                CMP     R1, @V_VEND
        ?!C     JMP     :++
                AND[M]  R2, @2[R1], NAME_LEN
        ?Z      JMP     :+
                CMP     R2, 17
        ?!C     JMP     :+
                MOVE    @1[R1], 0xFFFFFFFF
                ADD     R2, R2, 3
                SHR     R2, R2, 2
                ADD     R1, R1, R2
                ADD     R1, R1, 3
                JMP     :-
:
                MOVE    @V_VEND, R1
:
                MOVE    @V_AEND, @V_VEND
                JMP     drop_run

; frame_new: R1 the new frame of R1 words, below the last. Uses R2.
frame_new
                SUB     R1, @V_FP, R1
                CALL    mem_top
                CMP     R1, R2
        ?C      JMP     err_memory
                MOVE    @V_FP, R1
                RET

; typed_gone: for a typed line, whose tokens are now in V_TOK up to the
; word R8. A frame that a line typed before it made has the line 0 and
; a token of V_TOK, where its RETURN, NEXT, ENDPROC, or LOOP goes on.
; When this line wrote over that token, the frame goes on at T_NONE, a
; line with no tokens, which ends at READY., and never at this line's
; tokens. A token after R8 stays, as the old line's tokens from there
; on are as they were. A DO frame forgets the token after a typed LOOP
; that this line wrote over, so that EXIT finds the LOOP again.
; main_line calls it for the line that it runs, and err, with R8 the
; end of V_TOK, for a line that the tokenizer did not end. An edit
; drops the frames (drop_run). Uses R1-R5.
typed_gone
                CALL    himem
                MOVE    R1, @V_FP
tg_frame
                CMP     R1, R2
        ?!C     RET
                MOVE    R3, @R1
                SHR     R4, R3, 24      ; the frame's letter
                CMP     R4, 0x4C        ; L and N have no token
        ?!Z     CMP     R4, 0x4E
        ?Z      JMP     tg_next
                MOVE    R5++, R1        ; the word of the token, and its line's after it
                CMP     R4, 0x46        ; F
        ?Z      ADD     R5, R1, 6
                TST     @1[R5]
        ?!Z     JMP     :+              ; a line of the program
                CMP     R8, @R5
        ?!C     MOVE    @R5, T_NONE
:
                CMP     R4, 0x44        ; D: the token after its LOOP
        ?!Z     JMP     tg_next
                TST     @4[R1]
        ?!Z     JMP     tg_next
                CMP     R8, @3[R1]
        ?!C     CLR     @3[R1]
tg_next
                SHR     R3, R3, 16
                AND     R3, R3, 0xFF
                ADD     R1, R1, R3
                JMP     tg_frame
T_NONE          .DAT    0               ; a line with no tokens

; find_for: R1 the FOR frame of the variable of offset R1, or of any
; variable for R1 = -1, among those after the last GOSUB frame, and not
; Z; or Z when there is none. Uses R2-R4.
find_for
                MOVE    R3, R1
                CALL    himem
                MOVE    R1, @V_FP
:
                CMP     R1, R2
        ?!C     JMP     :+
                AND     R4, @R1, 0xFF000000
                CMP     R4, FOR_TAG
        ?!Z     JMP     :+
                CMP     R3, 0xFFFFFFFF
        ?!Z     CMP     R3, @1[R1]
        ?Z      JMP     :++
                ADD     R1, R1, FOR_WORDS
                JMP     :-
:
                CMP     R0, R0          ; Z
                RET
:
                CMP     R0, 1           ; not Z
                RET

; The statements. Each returns to run_next, with V_TP the token where it
; goes on.

; RUN [N]: CLR, the sound reset, and the program from its first line,
; or from line N
st_run
                CALL    snd_reset
                SHR     R2, @R8, 24
                CMP     R2, K_STR
        ?Z      JMP     run_file
                CALL    clr_vars
                SHR     R2, @R8, 24
                CMP     R2, K_LINE
        ?Z      JMP     st_goto
                CALL    stmt_end
run_prog
                MOVE    R1, @V_PBEG
                CMP     R1, @V_PEND
        ?Z      JMP     main            ; no program
                JMP     go_to

; RUN "NAME" [, "IP"] and RUN "NAME", SLOT: LOAD "NAME" [, "IP"] or
; LOAD "NAME", SLOT with V_RUNF set, after which load_fin runs the
; program, or calls a .bin file at PROGRAM. R11 has bit 2 for a SLOT, as
; bas_op leaves it for LOAD.
run_file
                MOVE    R1++, R8        ; the name
                CALL    tok_skip
                CLR     R4              ; no server
                CLR     R11             ; and no slot
                CMP     @R8, T_COMMA
        ?!Z     JMP     :++
                MOVE    R8++, R8
                SHR     R3, @R8, 24
                CMP     R3, K_STR
        ?!Z     JMP     :+
                MOVE    R4++, R8        ; the server
                CALL    tok_skip
                JMP     :++
:
                PUSH    R1
                CALL    eval_word       ; the slot
                MOVE    R4, R1
                POP     R1
                MOVE    R11, 2
:
                PUSH    R1
                PUSH    R4
                PUSH    R11
                CALL    stmt_end
                POP     R11
                POP     R4
                POP     R1
                MOVE    R2, R4
                ONE     @V_RUNF
                JMP     bas_lrun

; GOTO N: the line N
st_goto
                SHR     R2, @R8, 24
                CMP     R2, K_LINE
        ?!Z     JMP     err_syntax
                ADD     R8, R8, 2
                CALL    stmt_end
                SUB     R8, R8, 2
; go_line: the line of the K_LINE token at R8, found once and kept in
; the word after it
go_line
                MOVE[M] R1, @1[R8]
        ?!Z     JMP     go_to
                AND     R3, @R8, 0xFFFFFF
                CALL    find_line
        ?!Z     JMP     err_line
                MOVE    @1[R8], R1
; go_to: the statements of the line R1 next
go_to
                MOVE    @V_CUR, R1
                ADD     @V_TP, R1, 2
                RET

; GOSUB N: a frame with the token after the statement, and the line N
st_gosub
                SHR     R2, @R8, 24
                CMP     R2, K_LINE
        ?!Z     JMP     err_syntax
                ADD     R8, R8, 2
                CALL    stmt_end
                MOVE    R1, GOSUB_WORDS
                CALL    frame_new
                MOVE    @R1, GOSUB_TAG+GOSUB_WORDS*SIZE1
                MOVE    @1[R1], R8
                MOVE    @2[R1], @V_CUR
                SUB     R8, R8, 2
                JMP     go_line

; RETURN: back after the last GOSUB, whose frame goes, with the frames
; after it, each LOCAL's variables set back; RETURN without GOSUB when
; there is none after the last PROC's or FN's. After ON FRAME's handler,
; the statement it came before runs before the handler can be called
; again, or the SLEEP it came in waits on.
st_return
                CALL    himem
                MOVE    R1, @V_FP
                CMP     R1, R2
        ?!C     JMP     err_return
                AND     R3, @R1, 0xFF000000
                CMP     R3, GOSUB_TAG
        ?Z      JMP     :+              ; the last frame
                MOVE    R3, 0x47        ; G
                MOVE    R4, 0x14000     ; not past a PROC's or a FN's
                CALL    frame_find
        ?Z      JMP     err_return
                CALL    unwind          ; the frames after it
:
                MOVE    @V_TP, @1[R1]
                MOVE    @V_CUR, @2[R1]
                MOVE    R2, @R1
                SHR     R3, R2, 16
                AND     R3, R3, 0xFF
                ADD     @V_FP, R1, R3
                AND[M]  R0, R2, FH_MARK
        ?Z      RET
                CLR     @V_FIN          ; the handler's end
                MOVE    R8, @V_TP
                AND[M]  R0, R2, FH_SLEEP
        ?!Z     MOVE    R9, @3[R1]      ; the rest of the SLEEP
        ?!Z     MOVE    R10, @4[R1]
        ?!Z     MOVE    @V_STMT, R8     ; the SLEEP's, not the RETURN, for FRAMELINE
        ?!Z     JMP     sleep_wait      ; basic_mach.nasm
                POP     R1              ; not to run_next: the statement
                JMP     run_stmt        ; runs before the next call

; frame_chk: for run, while ON FRAME has a handler: the handler called
; before the statement at R8, as GOSUB calls a line, when f_due finds it
; due; else the statement. f_call: the handler called, with R8 where its
; RETURN goes on, and R11 the first word of its frame, with R9 and R10
; the end of a SLEEP for FH_SLEEP. Uses R1-R3.
frame_chk
                CALL    f_due
        ?Z      JMP     run_stmt
                PUSH    run_next
                MOVE    R11, GOSUB_TAG+GOSUB_WORDS*SIZE1+FH_MARK
f_call
                MOVE    @V_FSTMT, @V_STMT
                MOVE    @V_STMT, R8     ; an error in finding the line is the statement's
                MOVE    @V_SFP, @V_FP
                SHR     R1, R11, 16
                AND     R1, R1, 0xFF
                CALL    frame_new
                MOVE    @R1, R11
                MOVE    @1[R1], R8
                MOVE    @2[R1], @V_CUR
                AND[M]  R0, R11, FH_SLEEP
        ?!Z     MOVE    @V_FSTMT, R8    ; the SLEEP's end: V_STMT may be the last RETURN
        ?!Z     MOVE    @3[R1], R9      ; the end of the SLEEP
        ?!Z     MOVE    @4[R1], R10
                MOVE    @V_FIN, R1
                MOVE    R8, @V_FLINE
                JMP     go_line

; f_due: not Z when ON FRAME's handler is due: the program runs, it has a
; handler, which does not run, and the frame counter is not what it was
; at its last call, which it then becomes; else Z. Uses R1-R3.
f_due
                TST     @V_FLINE
        ?Z      RET                     ; no handler
                MOVE    R1, @FRAME_CNT
                CMP     R1, @V_FLAST
        ?Z      RET                     ; no new frame
                TST     @V_CUR
        ?Z      RET                     ; direct mode
                CALL    f_in
        ?Z      RET                     ; it runs
                MOVE    @V_FLAST, R1
                CMP     R0, 1           ; not Z
                RET

; f_in: Z while ON FRAME's handler runs, with R2 its frame: V_FIN is a
; frame that has not gone, and that has FH_MARK. Uses R2 and R3.
f_in
                MOVE    R2, @V_FIN
                CMP     R2, @V_FP
        ?C      RET                     ; its frame went: not Z
                AND     R3, @R2, 0xFF008000
                CMP     R3, GOSUB_TAG+FH_MARK
                RET

; FRAMELINE: in ON FRAME's handler, the number of the line of the
; statement that ran before it, or that SLEEPs, and else -1, on the
; FPU's stack, which primary's p_fn comes to. The line is looked for
; here, and not at each call of the handler. A statement typed, as CONT,
; is in no line: then it is the line that the handler's RETURN goes on
; in. Uses R1-R4.
p_framel
                CALL    f_in
        ?!Z     NOT     R1, R0
        ?!Z     JMP     fl_push
                MOVE    R3, @V_FSTMT
                MOVE    R4, @V_PBEG
:
                MOVE    R1, R4
                CMP     R1, @V_PEND
        ?!C     MOVE    R1, @2[R2]      ; past the program
        ?!C     JMP     :+
                ADD     R4, R1, @R1     ; the next line
                CMP     R3, R4
        ?!C     JMP     :-
:
                MOVE    R1, @1[R1]      ; the line's number
fl_push
                MOVE    @FPU_X_W, R1
                RET

; IF X THEN N or statements, or IF X GOTO N, each with ELSE and N or
; statements after it. A false X goes on after the ELSE of this IF,
; counting those of the IFs after it, or at the end of the line.
st_if
                CALL    eval_num
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R2, @R8
                CMP     R2, T_THEN
        ?Z      MOVE    R8++, R8
        ?Z      JMP     :+
                CMP     R2, T_BTHEN
        ?Z      JMP     if_block
                AND     R2, R2, 0xFFFFFF00
                CMP     R2, K_KW*K+I_GOTO*0x100
        ?!Z     JMP     err_syntax
:
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     JMP     if_false
; if_then: after THEN or ELSE, a line number, or statements
if_then
                SHR     R2, @R8, 24
                CMP     R2, K_LINE
        ?Z      JMP     st_goto
                MOVE    @V_TP, R8
                RET
if_false
                CLR     R9              ; the IFs after this one
:
                MOVE[M] R1, @R8
        ?Z      JMP     :++             ; the end of the line
                CMP     R1, T_ELSE
        ?!Z     JMP     :+
                TST     R9
        ?Z      MOVE    R8++, R8
        ?Z      JMP     if_then
                DEC     R9, R9
:
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_IF*0x100
        ?Z      MOVE    R9++, R9
                CALL    tok_skip
                JMP     :--
:
                MOVE    @V_TP, R8
                RET

; FOR V = A TO B [STEP C]: V = A, and a frame, after the FOR frame of V
; and those after it are dropped
st_for
                SHR     R2, @R8, 24
                CMP     R2, K_VAR
        ?!Z     JMP     err_name8
                AND     R10, @R8++, 0xFFFFFF  ; the variable
                CMP     @R8++, T_EQ
        ?!Z     JMP     err_syntax
                CALL    eval_num
                ADD     R1, R10, @V_PEND
                CALL    set_num
                CMP     @R8++, T_TO
        ?!Z     JMP     err_syntax
                CALL    eval_num        ; the limit
                CMP     @R8, T_STEP
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_num        ; the step
                JMP     :++
:
                ONE     @FPU_X_W
:
                CALL    stmt_end
                MOVE    R1, R10
                CALL    find_for
        ?!Z     ADD     @V_FP, R1, FOR_WORDS
                MOVE    R1, FOR_WORDS
                CALL    frame_new
                CALL    for_set
                MOVE    @1[R1], R10
                MOVE    @6[R1], R8
                MOVE    @7[R1], @V_CUR
                RET
; for_set: the limit and the step of a FOR, off the FPU's stack, into the
; frame R1, or six words of a compiled function that are as its first
; (basic_comp.nasm), with the command that compares. Uses R2.
for_set
                MOVE    R2, FOR_TAG+FOR_WORDS*SIZE1+CMD_LE
                AND[M]  R0, @FPU_STATUS, FPU_NEGATIVE
        ?!Z     MOVE    R2, FOR_TAG+FOR_WORDS*SIZE1+CMD_GE
                MOVE    @R1, R2
                MOVE    @4[R1], @FPU_X_LO
                MOVE    @5[R1], @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    @2[R1], @FPU_X_LO
                MOVE    @3[R1], @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                RET

; NEXT [V [, W ...]]: the step added to the variable of the latest loop,
; or of V's, and the body again while the variable has not passed the
; limit; else the frame goes, and NEXT goes on with W
st_next
                NOT     R1, R0          ; any loop
                SHR     R2, @R8, 24
                CMP     R2, K_VAR
        ?Z      AND     R1, @R8++, 0xFFFFFF
                CALL    find_for
        ?Z      JMP     err_next
                MOVE    R9, R1          ; the frame
                ADD     R10, @1[R9], @V_PEND  ; the variable
                MOVE    @FPU_X_LO, @R10
                MOVE    @FPU_X_HI, @1[R10]
                MOVE    @FPU_X_LO, @4[R9]
                MOVE    @FPU_X_HI, @5[R9]
                MOVE    @FPU_CMD, FPU_ADD
                CALL    check_flags
                AND[M]  R0, @2[R10], WHOLE
        ?!Z     CALL    to_whole        ; a variable with %
                MOVE    @R10, @FPU_X_LO
                MOVE    @1[R10], @FPU_X_HI
                MOVE    @FPU_X_LO, @2[R9]
                MOVE    @FPU_X_HI, @3[R9]
                AND     @FPU_CMD, @R9, 0xFFFF
                AND[M]  R0, @FPU_STATUS, FPU_ZERO
                MOVE    @FPU_CMD, FPU_DROP
        ?Z      JMP     :+              ; -1: again
                ADD     @V_FP, R9, FOR_WORDS
                CMP     @R8, T_COMMA
        ?!Z     JMP     stmt_end
                MOVE    R8++, R8
                SHR     R2, @R8, 24
                CMP     R2, K_VAR
        ?!Z     JMP     err_name8
                JMP     st_next
:
                MOVE    @V_FP, R9
                MOVE    @V_TP, @6[R9]
                MOVE    @V_CUR, @7[R9]
                RET

; END: the end, which CONT goes on after, with the channels and UDP's
; endpoint closed, after the closes of SSH (prog_end, basic_net.nasm),
; and no ON FRAME handler; nothing in direct mode
st_end
                TST     @V_CUR
        ?Z      RET
                MOVE    @V_CONT, @V_TP
                MOVE    @V_CONTL, @V_CUR
                CLR     @V_FLINE        ; no ON FRAME handler
                CALL    prog_end
                CALL    gr_stop         ; the mode for CONT (basic_mach.nasm)
                JMP     main

; STOP: Break in N, which CONT goes on after; nothing in direct mode
st_stop
                TST     @V_CUR
        ?Z      RET
                MOVE    @V_CONT, @V_TP
                MOVE    @V_CONTL, @V_CUR
                CALL    gr_stop         ; the text, before the message (basic_mach.nasm)
                MOVE    R1, S_BREAK
                CALL    put_msg
                CALL    dbg_show        ; the line (basic_dbg.nasm)
                JMP     main

; CONT: on after STOP or END, unless the program was edited or an error
; came since, in the mode of the stop
st_cont
                MOVE[M] R1, @V_CONTL
        ?Z      JMP     err_cont
                MOVE    @V_CUR, R1
                MOVE    @V_TP, @V_CONT
                MOVE    @V_BSKIP, @V_CONT  ; no breakpoint's stop there (basic_dbg.nasm)
                CLR     @V_CONTL        ; until the next STOP or END
                JMP     gr_cont         ; the mode of the stop (basic_mach.nasm)

; NEW: no program, no variables, and the sound reset
st_new
                CALL    snd_reset
                CALL    snd_init
                CALL    new_prog
                JMP     main

; CLR: the variables not assigned
st_clr          JMP     clr_vars

; REM: the rest of the line, a K_REM token, passed over
st_rem
                CALL    tok_skip
                MOVE    @V_TP, R8
                RET

; LIST [N] [- [M]]: the lines from N to M, the keywords in upper case, a
; blank between two tokens but before ), a comma, ;, and :, and after (
; and a function's name before its (, and after a sign that is no
; operator on two numbers. With LISTO's bit 0, the lines in a block are
; indented a blank for each block, and the numbers are right-aligned,
; and with its bit 1 the tokens are in their colors on the screen. With
; its bit 2, an empty line is between two lines listed when the second's
; number is more than GAP above the first's, or it starts a section. In
; direct mode, with no WINDOW, type_more waits for a key before a line
; whose rows are more than a page has left, as for TYPE.
st_list
                CALL    get_range
                CALL    stmt_end
; list_from: the lines from R10 to R11, in pages only to the screen.
; Uses R1-R12.
list_from
                CALL    hue_on
                CALL    list_pre
                MOVE    R3, R10
                CALL    find_line
                MOVE    R9, R1
                MOVE    R10, R11
                CALL    page_rows       ; basic_cmd.nasm
                TST     @V_SPOS
        ?!Z     MOVE    R11, 0x7FFFFFFF  ; SAVE
                PUSH    R11             ; the rows left
                MOVE    R11, R10
                CLR     R10             ; no empty line before the first
                JMP     list_line

; LISTO N: how LIST, DIS, DUMP, DIR, and HELP look, N 0 to 7: bit 0 indents
; LIST's lines in blocks and right-aligns their numbers, also in a file
; of SAVE, bit 1 colors them on the screen, and bit 2 puts an empty line
; between LIST's sections, also in a file (issue #221). A cold start sets
; 7.
st_listo
                CALL    eval_word
                CMP     R1, 8
        ?!C     JMP     err_quant
                MOVE    R11, R1
                CALL    stmt_end
                MOVE    @V_LISTO, R11
                RET

; hue_on: LISTO's colors from now on, when its bit 1 is set and the text
; goes to the screen, not to a file of SAVE: V_LCOL the user's color,
; with bit 0 set, which hue_off sets again. Uses R1 and R2.
hue_on
                AND[M]  R0, @V_LISTO, 2
        ?Z      RET
; hue_any: as hue_on, also when LISTO's bit 1 is clear, for the line at
; a stop (basic_dbg.nasm), which hue writes in the user's color then
hue_any
                TST     @V_SPOS
        ?!Z     RET
                TST     @V_LCOL
        ?!Z     RET                     ; on already
                CLR     R1
                CALL    SCR_COLOR
                OR      @V_LCOL, R1, 1
                MOVE    @V_LHUE, R1
                JMP     SCR_COLOR       ; which returns to the caller

; hue_off: the user's color again, after hue_on, which main, err, and
; brk call too, after a break or an error in a listing. Uses R1 and R2.
hue_off
                MOVE[M] R1, @V_LCOL
        ?Z      RET
                CLR     @V_LCOL
                JMP     SCR_COLOR       ; which drops bit 0

; hue: the color R1, 12 bits of red, green, and blue, or 0 for the
; user's, for the characters put next, after hue_on; the user's when R1
; is the background, or when LISTO's bit 1 is clear after hue_any. While
; V_LMARK is set, the color is the background, and the user's
; background the color. V_LREQ keeps R1, for FIND's mark. Uses R1 and R2.
hue
                MOVE    @V_LREQ, R1
                TST     @V_LCOL
        ?Z      RET
                AND[M]  R0, @V_LISTO, 2
        ?Z      CLR     R1              ; no colors but the mark
                SHR     R2, @V_LCOL, 20
                CMP     R1, R2
        ?Z      CLR     R1              ; the background
                TST     R1
        ?Z      SHR     R1, @V_LCOL, 8
                AND     R1, R1, 0xFFF
                TST     @V_LMARK
        ?!Z     JMP     :+
                SHL     R1, R1, 8
                AND     R2, @V_LCOL, 0xFFF00000
hue_set
                OR      R1, R1, R2
                CMP     R1, @V_LHUE
        ?Z      RET
                MOVE    @V_LHUE, R1
                JMP     SCR_COLOR       ; which returns to the caller
:
                SHL     R1, R1, 20      ; reversed: the color the background,
                SHR     R2, @V_LCOL, 12  ; and the user's background the color
                AND     R2, R2, 0xFFF00
                JMP     hue_set

; list_pre: for LISTO's bit 0, V_LDEP the depth of the blocks of the
; lines before line R10, and V_LNW the digits of the last line's number.
; Uses R1-R9 and R12.
list_pre
                CLR     @V_LDEP
                CLR     @V_LNW
                AND[M]  R0, @V_LISTO, 1
        ?Z      RET
                MOVE    R9, @V_PBEG
                CLR     R12             ; the last line's number
:
                CMP     R9, @V_PEND
        ?!C     JMP     :++
                MOVE    R12, @1[R9]
                CMP     R12, R10
        ?!C     JMP     :+              ; from line R10 on
                CALL    list_count
                CALL    list_deep
:
                ADD     R9, R9, @R9
                JMP     :--
:
                MOVE    R1, R12
                CALL    num_width
                MOVE    @V_LNW, R2
                RET

; num_width: R2 the digits of R1, 1 to 5, for a line's number
num_width
                ONE     R2
                CMP     R1, 10
        ?!C     MOVE    R2++, R2
                CMP     R1, 100
        ?!C     MOVE    R2++, R2
                CMP     R1, 1000
        ?!C     MOVE    R2++, R2
                CMP     R1, 10000
        ?!C     MOVE    R2++, R2
                RET

; list_deep: V_LDEP plus R2, and not below 0. Uses R2.
list_deep
                ADD[M]  R2, R2, @V_LDEP
        ?N      CLR     R2
                MOVE    @V_LDEP, R2
                RET

; list_count: the blocks of the line at R9, for LISTO's bit 0: R1 those
; that it closes before it opens one, and R2 those that it opens less
; those that it closes. FOR, DO, a block's THEN, and the DEF of a FN or a
; PROC over lines open one; NEXT and each comma after its variable, LOOP,
; ENDIF, ENDPROC, and an = that starts the line, the end of a FN over
; lines, close one; and a block's ELSE closes one and opens one. An
; ENDPROC after an IF on its line leaves the procedure early, and closes
; none. Uses R1-R8.
list_count
                CLR     R1              ; closed before one opened
                CLR     R4              ; opened less closed
                CLR     R5              ; 1 once one opened
                CLR     R6              ; bit 0 in a NEXT, bit 1 after an IF
                ADD     R8, R9, 2
                CMP     @R8, T_EQ
        ?Z      CALL    lc_close
lc_tok
                MOVE[M] R7, @R8
        ?Z      JMP     lc_end
                CMP     R7, T_COLON
        ?!Z     CMP     R7, T_ELSE
        ?Z      AND     R6, R6, 2
                CMP     R7, T_COMMA
        ?!Z     JMP     :+
                AND[M]  R0, R6, 1
        ?!Z     CALL    lc_close
:
                CMP     R7, T_BELSE
        ?Z      CALL    lc_close
                AND     R3, R7, 0xFFFFFF00
                CMP     R3, K_KW*K+I_FOR*0x100
        ?!Z     CMP     R3, K_KW*K+I_DO*0x100
        ?!Z     CMP     R7, T_BTHEN
        ?!Z     CMP     R7, T_BELSE
        ?Z      CALL    lc_open
                CMP     R3, K_KW*K+I_LOOP*0x100
        ?!Z     CMP     R3, K_KW*K+I_ENDIF*0x100
        ?Z      CALL    lc_close
                CMP     R3, K_KW*K+I_IF*0x100
        ?Z      OR      R6, R6, 2
                CMP     R3, K_KW*K+I_ENDPROC*0x100
        ?Z      AND[M]  R0, R6, 2
        ?Z      CALL    lc_close
                CMP     R3, K_KW*K+I_NEXT*0x100
        ?Z      OR      R6, R6, 1
        ?Z      CALL    lc_close
                CMP     R3, K_KW*K+I_DEF*0x100
        ?Z      CALL    lc_def
                CALL    tok_skip
                JMP     lc_tok
lc_end
                MOVE    R2, R4
                RET
lc_open
                MOVE    R4++, R4
                ONE     R5
                RET
lc_close
                DEC     R4, R4
                TST     R5
        ?Z      MOVE    R1++, R1
                RET
; lc_def: a DEF at R8 opens one, unless it is a FN on one line, with =
; after its name and its parameters. Uses R2 and R3.
lc_def
                MOVE    R2++, R8
                SHR     R3, @R2, 24
                CMP     R3, K_UFN
        ?!Z     CMP     R3, K_SFNU
        ?!Z     RET
                MOVE    R2++, R2
                CMP     @R2, T_LPAR
        ?!Z     JMP     :++
:
                MOVE[M] R3, @R2++
        ?Z      RET                     ; the line's end
                CMP     R3, T_RPAR
        ?!Z     JMP     :-
:
                CMP     @R2, T_EQ
        ?!Z     JMP     lc_open
                RET

; get_range: [N] [- [M]] at R8, as LIST and DELETE take it: R10 = N, or
; 0, and R11 = M, or N when there is no -, or LINE_LAST, and R8 after it.
; Uses R1 and R2.
get_range
                CLR     R10             ; from
                MOVE    R11, LINE_LAST  ; to
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_SMALL
        ?!Z     JMP     :+
                AND     R10, R1, 0xFFFFFF
                MOVE    R11, R10
                MOVE    R8++, R8
                MOVE    R1, @R8
:
                CMP     R1, T_MINUS
        ?!Z     JMP     :+
                MOVE    R11, LINE_LAST
                MOVE    R8++, R8
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_SMALL
        ?Z      AND     R11, R1, 0xFFFFFF
        ?Z      MOVE    R8++, R8
:
                RET
; list_line: the lines from R9 to line R11, with an empty line before the
; one at R9 when R10 is 1, and at SP the rows left of a page, or more than
; TYPE_PAGE for no wait
list_line
                CMP     R9, @V_PEND
        ?!C     JMP     list_end
                CMP     R11, @1[R9]
        ?C      JMP     list_end
                MOVE    R8, @V_TP       ; the break key goes on after LIST
                CALL    poll_tick
                CMP     @SP, TYPE_PAGE+1
        ?!C     JMP     :+++            ; no pages
                PUSH    R10
                PUSH    @V_LDEP
                MOVE    @V_FLIT, FIND_LIT
                MOVE    @V_SPOS, FIND_TXT  ; the line there first, as FIND lists it,
                CALL    list_one
                SUB     R1, @V_SPOS, FIND_TXT+1  ; for its length, without the LF
                CLR     @V_SPOS
                CLR     @V_FLIT
                POP     @V_LDEP
                POP     R10
                ADD     R12, R10, 1     ; the rows that it takes
:
                SUB[M]  R1, R1, TYPE_COLS
        ?!N     MOVE    R12++, R12
        ?!N     JMP     :-
                CMP     @SP, R12
        ?!C     JMP     :+              ; they fit
                CLR     R1
                CALL    hue             ; the user's color
                MOVE    R8, @V_TP       ; for the break key
                PUSH    R11
                CALL    type_more       ; basic_cmd.nasm
                MOVE    R1, R11
                POP     R11
        ?Z      JMP     list_end        ; Q
                MOVE    @SP, R1
:
                SUB[M]  @SP, @SP, R12
        ?N      CLR     @SP             ; a line longer than RETURN's row
:
                TST     R10
        ?!Z     CALL    list_eol
                CALL    list_one
                ADD     R1, @1[R9], GAP
                ADD     R9, R9, @R9
                CLR     R10
                AND[M]  R0, @V_LISTO, 4
        ?Z      JMP     list_line
                CMP     R1, @1[R9]      ; an empty line after a gap in the
        ?C      ONE     R10             ; numbers,
        ?C      JMP     list_line
                MOVE    R1, R9
                CALL    sect_mark       ; or when the line starts a section
        ?!Z     ONE     R10
                JMP     list_line
list_end
                ADD     SP, SP, 1
                JMP     hue_off         ; which returns to the caller

; sect_mark: R12 the hashtags of the line at R1 when it starts a section
; (issue #221), and not Z; else 0, and Z. Such a line starts with REM,
; blanks or none, 1 to 4 hashtags, and then a blank or the line's end.
sect_mark
                AND     R12, @2[R1], 0xFFFFFF00
                CMP     R12, K_KW*K+I_REM*0x100
                MOVE    R12, R0
        ?!Z     JMP     :+++
                PUSH    R2
                ADD     R2, R1, 4       ; the text, after its K_REM token
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
:
                CMP     @R2, 0x20
        ?Z      MOVE    R2++, R2
        ?Z      JMP     :-
:
                CMP     @R2, 0x23       ; #
        ?Z      MOVE    R2++, R2
        ?Z      MOVE    R12++, R12
        ?Z      JMP     :-
                TST     @R2
        ?!Z     CMP     @R2, 0x20
        ?!Z     CLR     R12
                CMP     R12, 5
        ?!C     CLR     R12
                POP     R2
:
                TST     R12
                RET

; list_one: the line at R9, after list_pre, and CR LF. Uses R1-R8, R10,
; and R12.
list_one
                CLR     R7              ; the indent
                AND[M]  R0, @V_LISTO, 1
        ?Z      JMP     :++
                CALL    list_count
                SUB[M]  R7, @V_LDEP, R1
        ?N      CLR     R7
                CMP     LIST_INDENT, R7
        ?C      MOVE    R7, LIST_INDENT
                CALL    list_deep
                MOVE    R1, @1[R9]
                CALL    num_width
                SUB     R6, @V_LNW, R2  ; the blanks before the number
:
                DEC[M]  R6, R6
        ?N      JMP     :+
                CALL    put_blank
                JMP     :-
:
                MOVE    R1, HUE_LINE
                CALL    hue
                MOVE    R1, @1[R9]
                CALL    putdec
                CALL    put_blank
:
                DEC[M]  R7, R7
        ?N      JMP     :+
                CALL    put_blank
                JMP     :-
:
                TST     @V_FBEG
        ?!Z     CALL    find_beg        ; for FIND (basic_edit.nasm)
                ADD     R8, R9, 2
                CLR     R12             ; no blank before the first token
                CLR     @V_LPREV
:
                TST     @R8
        ?Z      JMP     :+
                CALL    list_mark       ; the statement at a stop (basic_dbg.nasm)
                CALL    list_tok
                JMP     :-
; A line with a mark, the debugger's or FIND's: a scroll in the mark's
; reversed colors fills the new row with them. So after a mark up to the
; line's end, the CR LF comes in the color itself, and after a wrap in
; the mark, the rest of the row is blank in that color.
:
                TST     @V_MARK
        ?Z      TST     @V_FPOS
        ?Z      JMP     list_eol        ; no mark
                CLR     @V_LMARK
                MOVE    R1, @V_LREQ     ; the color asked for last, not reversed
                CALL    hue
                CALL    ed_fresh        ; basic_edit.nasm

; list_eol: CR LF, or LF alone in a file of SAVE. Uses R1-R4.
list_eol
                MOVE    R1, 0x0A
                TST     @V_SPOS
        ?!Z     JMP     putc            ; which returns to the caller
                JMP     _io_crlf

; list_tok: the token at R8, and R8 after it. R12 is 0 for no blank
; before it, 2 for none before a (, and 1 else. Uses R1-R7 and R10.
list_tok
                MOVE    R6, @R8++
                SHR     R5, R6, 24
                TST     R12
        ?Z      JMP     lt_go
                CMP     R6, T_LPAR
        ?!Z     JMP     :+
                CMP     R12, 2
        ?Z      JMP     lt_go
:
                CMP     R6, T_RPAR
        ?!Z     CMP     R6, T_COMMA
        ?!Z     CMP     R6, T_HASH
        ?!Z     CMP     R6, T_SEMI
        ?!Z     CMP     R6, T_COLON
        ?!Z     CMP     R5, K_REM
        ?!Z     CMP     R5, K_DATA
        ?!Z     CMP     R5, K_FTXT
        ?!Z     CALL    put_blank
lt_go
                MOVE    R1, @LIST_HUES[R5]
                AND     R2, R6, 0xFFFFFF00
                CMP     R2, K_KW*K+I_REM*0x100
        ?Z      MOVE    R1, HUE_REM
                CALL    hue
                ONE     R12
                CMP     R6, T_LPAR
        ?!Z     CMP     R6, T_HASH
        ?Z      CLR     R12
                CMP     R5, K_FN
        ?!Z     CMP     R5, K_PRT
        ?!Z     CMP     R5, K_ARR
        ?!Z     CMP     R5, K_SARR
        ?!Z     CMP     R5, K_SFN
        ?!Z     CMP     R5, K_SNUM
        ?!Z     CMP     R5, K_UFN
        ?!Z     CMP     R5, K_SFNU
        ?Z      MOVE    R12, 2
                CMP     R6, T_MINUS
        ?!Z     CMP     R6, T_PLUS
        ?!Z     JMP     :+
                MOVE    R1, @V_LPREV    ; a sign, unless after an operand
                CMP     R1, T_RPAR
        ?!Z     CMP     R1, T_HIMEM
        ?!Z     CMP     R1, T_PI
        ?!Z     CMP     R1, T_TI
        ?!Z     CMP     R1, T_FRAME
        ?!Z     CMP     R1, T_FRAMEL
        ?!Z     CMP     R1, T_RSAMPLE
        ?!Z     CMP     R1, T_ER
        ?!Z     CMP     R1, T_EL
        ?!Z     CMP     R1, T_DS
        ?!Z     CMP     R1, T_DSS
        ?!Z     CMP     R1, T_TIMES
        ?!Z     CMP     R1, T_DIRS
        ?!Z     CMP     R1, T_UDPS
        ?!Z     CMP     R1, T_UDPIPS
        ?!Z     CMP     R1, T_UDPPORT
        ?!Z     CMP     R1, T_IPS
        ?!Z     CMP     R1, T_MACS
        ?!Z     CMP     R1, T_SSHKS
        ?Z      JMP     :+
                SHR     R1, R1, 24
                SHR     R1, OPERANDS, R1
                AND[M]  R0, R1, 1
        ?Z      CLR     R12
:
                MOVE    @V_LPREV, R6
                JMP     @LIST_KINDS[R5]
; The kinds of the tokens that end an operand, a bit each
OPERANDS        .EQU    2+4+8+16+32+64+0x4000+0x20000+0x400000+0x800000
LIST_KINDS
                .DAT    0, lt_dec, lt_dec, lt_hex, lt_num, lt_str, lt_var, lt_kw, lt_punct
                .DAT    lt_kw, lt_kw, lt_kwi, lt_kw, lt_kw, lt_dec, lt_pack, lt_var
                .DAT    lt_var, lt_var, lt_kw, lt_kw, lt_pack, lt_var, lt_var, lt_blk
                .DAT    lt_rem

; The colors of the kinds of the tokens, for hue
LIST_HUES
                .DAT    0, HUE_NUM, HUE_NUM, HUE_NUM, HUE_NUM, HUE_STR, HUE_NAME, 0, 0
                .DAT    0, 0, 0, 0, 0, HUE_LINE, HUE_REM, HUE_NAME
                .DAT    HUE_NAME, HUE_NAME, 0, 0, HUE_STR, HUE_NAME, HUE_NAME, 0
                .DAT    HUE_REM

; A whole number: K_SMALL's and K_LINE's in the token, which K_LINE's
; line follows, and K_WORD's in the word after it
lt_dec
                AND     R1, R6, 0xFFFFFF
                CMP     R5, K_WORD
        ?Z      MOVE    R1, @R8
                CMP     R5, K_SMALL
        ?!Z     MOVE    R8++, R8
                JMP     putdec

; A number in hex, with 0x and its digits from the first that is not 0;
; or in binary, with 0b and as many digits as were typed
lt_hex
                MOVE    R1, 0x30
                CALL    putc
                AND[M]  R0, R6, HEX_BIN
        ?!Z     JMP     lt_bin
                MOVE    R1, 0x78        ; x
                CALL    putc
                MOVE    R6, @R8++
                MOVE    R5, 8
:
                CMP     R5, 1
        ?Z      JMP     :+
                SHR[M]  R1, R6, 28
        ?!Z     JMP     :+
                SHL     R6, R6, 4
                DEC     R5, R5
                JMP     :-
:
                ROL     R6, R6, 4
                AND     R1, R6, 0xF
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 7       ; A to F
                CALL    putc
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                RET

lt_bin
                MOVE    R1, 0x62        ; b
                CALL    putc
                AND     R5, R6, 0x3F
                MOVE    R6, @R8++
; put_bits: the low R5 bits of R6 as digits, 0 and 1. Uses R1-R5.
put_bits
                DEC[M]  R5, R5
        ?N      RET
                SHR     R1, R6, R5
                AND     R1, R1, 1
                ADD     R1, R1, 0x30
                CALL    putc
                JMP     put_bits

; A number with a fraction or an exponent: its digits as PRINT writes
; them, from those that the token keeps, and the exponent in the token
lt_num
                PUSH    R9
                PUSH    R11
                PUSH    R12
                SHL     R7, R6, 16      ; the exponent, with its sign
                C<0[M]  R0, R7, 1
                C>0     R7, R7, 16
                MOVE    R10, @2[R8]
                MOVE    R9, @3[R8]
                ADD     R8, R8, 4
                OR[M]   R0, R9, R10
        ?Z      JMP     :+              ; no digits: 0
                CALL    put_bcd
                JMP     :++
:
                MOVE    R1, 0x30
                CALL    putc
:
                POP     R12
                POP     R11
                POP     R9
                RET

; A string, in quotes, and the text of FIND and CHANGE, as it is, one
; character a word; and the text of REM and of DATA, packed, which
; lt_pack reads through the byte window
lt_str
                MOVE    R1, 0x22
                CALL    putc
                CALL    lt_rem
                MOVE    R1, 0x22
                JMP     putc
lt_rem
                MOVE    R7, R8
                AND     R2, R6, 0xFFFFFF
                ADD     R8, R8, R2
                MOVE    R8++, R8
                JMP     :+
lt_pack
                SHL     R7, R8, 2
                ADD     R7, R7, TEXT_B
                AND     R2, R6, 0xFFFFFF
                ADD     R2, R2, 4
                SHR     R2, R2, 2
                ADD     R8, R8, R2
:
                MOVE[M] R1, @R7++
        ?Z      RET
                OR      R1, R1, @V_FLIT  ; FIND's mark of the text (basic_edit.nasm)
                CALL    putc
                JMP     :-

; A variable's name, from its entry, and a $ after a string's, or a %
; after a whole number's
lt_var
                AND     R1, R6, 0xFFFFFF
                ADD     R5, R1, @V_PEND
                MOVE    R7, @2[R5]
                AND     R6, R7, NAME_LEN  ; its length
                ADD     R5, R5, 3
                SHL     R5, R5, 2
                ADD     R5, R5, TEXT_B
:
                DEC[M]  R6, R6
        ?N      JMP     :+
                MOVE    R1, @R5++
                CALL    putc
                JMP     :-
:
                MOVE    R1, 0x24        ; $
                AND[M]  R0, R7, STRING
        ?!Z     JMP     putc
                MOVE    R1, 0x25        ; %
                AND[M]  R0, R7, WHOLE
        ?!Z     JMP     putc
                RET

; ( ) , ; and :
lt_punct
                AND     R5, R6, 0xFFFF  ; and the = of += and -=
                JMP     lt_chars

; A block's THEN or ELSE, as the THEN or ELSE of one line, without its
; word
lt_blk
                MOVE    R8++, R8
                AND     R6, R6, 1
                OR      R6, R6, K_SEP*K
                JMP     lt_kw
; A keyword: a statement's by its index, and the others' by their place
; in KW_TOK; an operator that is no keyword by SYMS
lt_kwi
                SHR     R1, R6, 8
                AND     R1, R1, 0xFF
                JMP     put_kw
lt_kw
                MOVE    R1, KW_TOK
:
                CMP     R1, KW_TOK_END
        ?Z      JMP     lt_sym
                CMP     @R1++, R6
        ?!Z     JMP     :-
                SUB     R1, R1, KW_TOK+1-N_STMT
; put_kw: the keyword of index R1. Uses R1-R5.
put_kw
                CALL    kw_addr
                MOVE    R5, R3
:
                MOVE    R4, @R5++
                MOVE    R3, R5
                CALL    kw_ends
        ?C      RET
                MOVE    R1, R4
                CALL    putc
                JMP     :-
lt_sym
                MOVE    R1, SYMS
:
                CMP     @R1++, R6
                MOVE    R5, @R1++
        ?!Z     JMP     :-
lt_chars
                AND     R1, R5, 0xFF
                CALL    putc
                SHR[M]  R5, R5, 8
        ?!Z     JMP     lt_chars
                RET
; The operators that are no keywords, each with its characters
SYMS
                .DAT    T_PLUS, 0x2B, T_MINUS, 0x2D, T_MUL, 0x2A, T_DIV, 0x2F, T_EQ, 0x3D
                .DAT    T_NE, 0x3E3C, T_LT, 0x3C, T_GT, 0x3E, T_LE, 0x3D3C, T_GE, 0x3D3E
                .DAT    T_SHL, 0x3C3C, T_SHR, 0x3E3E, T_POW, 0x5E

; GET V: V the code of the next key typed ahead, or 0 when there is none,
; with no wait; GET V$ in basic_str.nasm, get_str, and GET#N, A$ in
; basic_file.nasm, get_file
st_get
                CMP     @R8, T_HASH
        ?Z      JMP     get_file
                SHR     R2, @R8, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     get_str
                CALL    lvalue
                PUSH    R1
                CALL    stmt_end
                CLR     R1
                CALL    key
                TST     R1
        ?N      CLR     R1
get_set
                MOVE    @FPU_X_W, R1
                POP     R1
; store_var: the FPU's X to the variable at R1, as lvalue gives it, and
; off the stack. With INT_VAR in R1, a variable with %, X is rounded
; toward zero first, and with WORD_CELL, an element of an array with %,
; it goes into the word as a signed word; either is an Illegal quantity
; when it does not fit a word. Uses R1 and R2.
store_var
                AND[M]  R0, R1, INT_VAR+WORD_CELL
        ?!Z     JMP     sv_whole
sv_double
                MOVE    @R1, @FPU_X_LO
                MOVE    @1[R1], @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                RET
sv_whole
                AND     R2, R1, 0x3FFFFFFF
                TST     R1
        ?N      JMP     :+
                CALL    to_whole
                MOVE    R1, R2
                JMP     sv_double
:
                CALL    x_word          ; an element's word
                MOVE    @R2, R1
                RET
; set_num: the FPU's X to the variable of the entry at R1, a number's,
; rounded as store_var rounds it for a variable with %, and off the
; stack. Uses R1 and R2.
set_num
                AND[M]  R0, @2[R1], WHOLE
        ?!Z     OR      R1, R1, INT_VAR
                JMP     store_var
; to_whole: the FPU's X rounded toward zero, as a signed word, which
; must fit, or an Illegal quantity; +0 for a -0. Uses R1.
to_whole
                CALL    x_word
                MOVE    @FPU_X_W, R1
                RET

; GETKEY V and GETKEY V$: as GET, but with a wait for a key (issue
; #206): with none typed ahead, the statement runs again, and run runs
; the sound's tick, ON FRAME's handler, and the break key in between, so
; that CONT after CTRL-C waits again
st_getkey
                SHR     R2, @R8, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     :+
                CALL    lvalue
                PUSH    R1
                CALL    gk_key
        ?!N     JMP     get_set
                JMP     gk_none
:
                CALL    lvalue_s
                PUSH    R1
                CALL    gk_key
        ?!N     JMP     gs_set          ; basic_str.nasm
gk_none
                POP     R1
                MOVE    @V_TP, @V_STMT  ; again
                RET
; gk_key: the end of the statement, and R1 the key typed ahead, or N;
; CTRL-C, which the console gives it before poll sees it, is a break at
; the statement, which CONT runs again
gk_key
                CALL    stmt_end
                CLR     R1
                CALL    key
                CMP     R1, 3
        ?Z      MOVE    R8, @V_STMT
        ?Z      JMP     brk
                TST     R1
                RET

; INPUT ["PROMPT";] V [, W$ ...]: the prompt and ? , and a line of items,
; with commas between them, one for each variable: a number, with a sign
; or not, for a number's, and any text, or one in quotes, for a
; string's (basic_str.nasm, item and get_item). A line that has no number
; where one goes is Redo from start, and INPUT starts again, as it does
; after an error of the item, which err sends here while V_REDO is not
; 0. An error of an element's subscripts is no Redo, as get_item finds
; the element with V_REDO 0. Too few items ask for the rest with ?? ,
; and too many are Extra ignored. CTRL-C is a break, after which CONT
; runs INPUT again. INPUT# reads a file instead (basic_file.nasm,
; in_file), with V_INCH not 0.
st_input
                CLR     @V_INCH
                CMP     @R8, T_HASH
        ?Z      JMP     in_file
                MOVE    @V_REDO, R8
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_STR
        ?!Z     JMP     :+
                AND     R2, R1, 0xFFFFFF
                ADD     R3, R8, R2
                CMP     @2[R3], T_SEMI
        ?!Z     JMP     in_syntax
                MOVE    R1++, R8
                ADD     R8, R3, 3
                CALL    _io_puts        ; the prompt
:
in_vars
                MOVE    R11, R8         ; the variables
:
                SHR     R2, @R8, 24
                CMP     R2, K_ARR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     in_arr
                CMP     R2, K_VAR
        ?!Z     CMP     R2, K_SVAR
        ?!Z     JMP     in_name
                MOVE    R8++, R8
in_vnext
                CMP     @R8, T_COMMA
        ?Z      MOVE    R8++, R8
        ?Z      JMP     :-
                CALL    at_end
        ?!Z     JMP     in_syntax
                MOVE    @V_TP, R8
                MOVE    R1, S_QUEST
in_ask
                TST     @V_INCH
        ?!Z     JMP     in_fline        ; the next line of the file
                CALL    puts_b
                CALL    ed_fresh        ; the answer on blanks
                ONE     R1              ; CTRL-C is a break
                CALL    getline
                MOVE    R5, V_LINE
in_var
                TST     @R5
        ?Z      MOVE    R1, S_QQ        ; too few
        ?Z      JMP     in_ask
                CALL    item
        ?!Z     JMP     in_redo
                CALL    get_item
        ?!Z     JMP     in_redo         ; no number
                MOVE    R1, @R5         ; the comma after the item, or the end
                CMP     @R11, T_COMMA
        ?!Z     JMP     :+
                MOVE    R11++, R11      ; more variables
                TST     R1
        ?!Z     MOVE    R5++, R5
                JMP     in_var
:
                CLR     @V_REDO         ; the last variable
                TST     R1
        ?Z      RET
                TST     @V_INCH
        ?!Z     RET                     ; a file's items left are dropped
                MOVE    R1, S_EXTRA
                JMP     puts_b_crlf     ; which returns to run_next
in_syntax
                CLR     @V_REDO
                JMP     err_syntax
in_name
                CLR     @V_REDO
                JMP     err_name8
; in_arr: an array's element, passed over to its ) at its depth
in_arr
                MOVE    R8++, R8
                CMP     @R8, T_LPAR
        ?!Z     JMP     in_syntax
                CLR     R4              ; the depth
:
                MOVE[M] R1, @R8
        ?Z      JMP     in_syntax
                CMP     R1, T_LPAR
        ?Z      MOVE    R4++, R4
                CMP     R1, T_RPAR
        ?Z      DEC     R4, R4
                CALL    tok_skip
                TST     R4
        ?!Z     JMP     :-
                JMP     in_vnext
; in_redo: Redo from start, and INPUT again
in_redo
                TST     @V_INCH
        ?!Z     JMP     err_fdata       ; INPUT#'s
                MOVE    SP, @V_SBASE    ; that of a FN over lines too
                MOVE    @FPU_CMD, FPU_CLEAR
                MOVE    @V_SSP, @V_SSB
                MOVE    R1, S_REDO
                CALL    puts_b_crlf
                MOVE    R8, @V_REDO
                PUSH    run_next
                JMP     st_input
; in_break: CTRL-C in INPUT's line, a break at INPUT
in_break
                DEC     R8, @V_REDO
                CLR     @V_REDO

; brk: the break key, before the statement at R8, which CONT goes on
; with, while a program runs: Break, with the line's number, and main,
; with the channels and UDP's endpoint closed
brk
                CALL    w_out           ; a compiled function's words (basic_comp.nasm)
                MOVE[M] R1, @V_CUR
        ?!Z     MOVE    @V_CONT, R8
                MOVE    @V_CONTL, R1
                CALL    prog_drop
                CALL    hue_off         ; the user's color, after a listing's
                CALL    snd_reset       ; no note goes on sounding
                CALL    gr_stop         ; the text, before the message (basic_mach.nasm)
                MOVE    R1, S_BREAK
                CALL    put_msg
                CALL    dbg_show        ; the line (basic_dbg.nasm)
                JMP     main

; poll_tick: the end of a note (basic_snd.nasm), and poll_key, for
; those that wait. poll: for run, every V_PEVERY statements, dbg_poll
; while the debugger is on (basic_dbg.nasm), else poll_key; run ticks
; the sound itself after it. poll_key: the network's poll while a
; channel of TCP is open (basic_net.nasm), and a byte of the console, if
; one waits: CTRL-C is the break key, at the statement at R8, and another
; byte goes into the ring of the keys typed ahead, or is dropped when the
; ring is full. Uses R1-R6.
poll_tick
                TST     @V_SON
        ?!Z     CALL    snd_tick
                JMP     poll_key
poll
                TST     @V_DON
        ?!Z     JMP     dbg_poll
poll_key
                MOVE    @V_POLL, @V_PEVERY  ; 1 while the debugger is on
                CALL    tch_poll
                CLR     R1
                CALL    CON_KEY
                TST     R1
        ?N      RET                     ; none
                CMP     R1, 3           ; CTRL-C
        ?Z      JMP     brk
; ring_put: R1 into the ring, or dropped when it is full. Uses R2 and R3.
ring_put
                MOVE    R3, @V_RHEAD
                MOVE    R2++, R3
                AND     R2, R2, RING-1
                CMP     R2, @V_RTAIL
        ?Z      RET                     ; the ring is full
                MOVE    @V_RING[R3], R1
                MOVE    @V_RHEAD, R2
                RET

; key: R1 the next key, from the ring of the keys typed ahead first, and
; then from con_key with the flags R1: bit 0 to wait, and -1 when none
; waits; key_soon: the next key in the ring, or the next byte of the
; console within io.t_esc, with Z clear, or Z when there is none. Uses
; R1-R6.
key
                MOVE    R2, @V_RTAIL
                CMP     R2, @V_RHEAD
        ?Z      JMP     key_con         ; the ring is empty (basic_snd.nasm)
key_ring
                MOVE    R1, @V_RING[R2]
                MOVE    R2++, R2
                AND     @V_RTAIL, R2, RING-1
                OR[M]   R0, R1, 0x100   ; Z clear
                RET
key_soon
                MOVE    R2, @V_RTAIL
                CMP     R2, @V_RHEAD
        ?!Z     JMP     key_ring
                JMP     _io_getc.soon


; load_fin: the end of a LOAD: main, and the line ends, unless the load
; wrote words above HIMEM alone. load_new: NEW after a load that wrote a
; word below HIMEM, and Z; else not Z. Uses R2.
load_fin
                TST     @V_LBAS
        ?!Z     JMP     :++
                TST     @V_RUNF
        ?!Z     JMP     :+
                CALL    load_new
        ?Z      JMP     main
                TST     @V_LSTATS
        ?Z      JMP     main            ; no word
                RET
:
                CALL    load_new        ; RUN "NAME.BIN"
                TST     @V_LSTATS
        ?Z      JMP     main            ; no word
                CLR     @V_CUR
                MOVE    R1, PROGRAM     ; SYS 0x40000, and READY.
                PUSH    main
                JMP     st_sys
:
                CMP     @V_LBAS, 1      ; a program's text: READY. when
        ?Z      JMP     main            ; it had no line,
                CLR     @V_LBAS
                TST     @V_RUNF
        ?Z      JMP     main            ; and after LOAD,
                CALL    clr_vars        ; or RUN
                JMP     run_prog
load_new
                TST     @V_LSTATS
        ?Z      JMP     :+
                CALL    himem
                CMP     @V_LSTATS+1, R2
        ?!C     JMP     :+              ; above HIMEM
                CALL    new_prog
                CMP     R0, R0          ; Z
                RET
:
                CMP     R0, 1           ; not Z
                RET

; lvalue: R1 the address of the variable, or of the array's element, at
; R8, and R8 after it, for store_var, with INT_VAR for a variable with %
; and WORD_CELL for an element of an array with %; lvalue_s
; (basic_str.nasm) is a string's. Uses R1-R12.
lvalue
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?Z      JMP     arr_elem
                CMP     R2, K_VAR
        ?!Z     JMP     err_name
                AND     R1, R1, 0xFFFFFF
                ADD     R1, R1, @V_PEND
                AND[M]  R0, @2[R1], WHOLE
        ?!Z     OR      R1, R1, INT_VAR
                RET

; arr_elem: R1 the address of the element of the array of the token R1,
; whose subscripts are at R8, and R8 after them, with WORD_CELL for an
; array with %, whose elements are one word each. An array that no DIM
; made is Undefined array, and a subscript outside, or one too many or
; too few, is Bad subscript. Uses R1-R12.
arr_elem
                AND     R1, R1, 0xFFFFFF
                CMP     R1, NO_VAR
        ?Z      JMP     err_array
                ADD     R1, R1, @V_PEND
                CMP     @1[R1], 0xFFFFFFFF
        ?Z      JMP     err_array
                PUSH    R1              ; the entry
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    eval_word
                MOVE    R2, @SP
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    as_row
                PUSH    R1
                CALL    eval_word
                POP     R3
                MOVE    R2, @SP
                CALL    as_col
                JMP     :++
:
                CALL    as_one
:
                POP     R2
                CMP     @R8++, T_RPAR
        ?!Z     JMP     err_syntax
                RET

; The address of an element, for arr_elem and for compiled code
; (basic_comp.nasm), of the array of the entry R2, which a DIM made. The
; data moves when a typed line makes a variable, so the code asks for it
; each time.
;
; as_one: R1 the address of the element R1 of an array of one dimension,
; with WORD_CELL for one with %. as_row: R1 the elements before the row R1
; of an array of two, and as_col: R1 the address of the element in the
; column R1 after the R3 elements before its row. ar_one, ar_row, and
; ar_col: the same with the subscript on the FPU's stack, whose flags they
; check. Use R1-R4.
ar_row
                CALL    flag_word
as_row
                ADD     R4, @R2, @V_VEND  ; the data
                CMP     R1, @R4
        ?!C     JMP     err_subscript
                MOVE[M] R3, @1[R4]      ; the second size, or 0
        ?Z      JMP     err_subscript   ; one dimension
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, R3
                MOVE    R1, @MPU_LO
                RET
ar_col
                CALL    flag_word
as_col
                ADD     R4, @R2, @V_VEND
                CMP     R1, @1[R4]
        ?!C     JMP     err_subscript
                ADD     R1, R1, R3
                JMP     :+
ar_one
                AND     R1, @FPU_STATUS, 0xF00+FPU_FITS  ; as flag_word
                CMP     R1, FPU_FITS
        ?!Z     JMP     word_err
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
as_one
                ADD     R4, @R2, @V_VEND
                CMP     R1, @R4
        ?!C     JMP     err_subscript
                TST     @1[R4]
        ?!Z     JMP     err_subscript   ; two dimensions
:
                AND[M]  R0, @2[R2], WHOLE
        ?Z      DBL     R1, R1          ; two words for a double
                ADD     R1, R1, R4
                ADD     R1, R1, 2
        ?!Z     OR      R1, R1, WORD_CELL
                RET

; DIM A(N) [, B(N, M) ...]: the arrays, A of N + 1 elements, and B of
; N + 1 rows of M + 1, each element 0, which is an empty string for an
; array of strings. An array's data is its two sizes,
; the second 0 for one dimension, and its doubles, row by row, or its
; words for an array with %. A second
; DIM of an array is Redimensioned array, and a negative N or M an
; Illegal quantity.
st_dim
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?!Z     CMP     R2, K_SARR
        ?!Z     JMP     err_name
                AND     R1, R1, 0xFFFFFF
                ADD     R1, R1, @V_PEND
                CMP     @1[R1], 0xFFFFFFFF
        ?!Z     JMP     err_redim
                PUSH    R1              ; the entry
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    dim_size
                PUSH    R1              ; the first size
                CLR     R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    dim_size
:
                CMP     @R8++, T_RPAR
        ?!Z     JMP     err_syntax
                MOVE    R5, R1          ; the second size, or 0
                POP     R4              ; the first
                POP     R6              ; the entry
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, R5
                TST     R5
        ?Z      ONE     @MPU_B
                TST     @MPU_HI
        ?!Z     JMP     err_memory
                MOVE    R7, @MPU_LO     ; the elements
                AND[M]  R0, R7, 0xE0000000
        ?!Z     JMP     err_memory
                AND[M]  R0, @2[R6], WHOLE
        ?Z      DBL     R7, R7          ; their words, two for a double
                ADD     R1, R7, 2
                ADD     R3, @V_AEND, R1
                CALL    room
                MOVE    R3, @V_AEND
                MOVE    @R3++, R4
                MOVE    @R3++, R5
                SUB     @R6, R3, @V_VEND
                SUB     @R6, @R6, 2
                MOVE    @1[R6], R0      ; made
:
                TST     R7
        ?Z      JMP     :+
                MOVE    @R3++, R0
                DEC     R7, R7
                JMP     :-
:
                MOVE    @V_AEND, R3
                CMP     @R8, T_COMMA
        ?!Z     JMP     stmt_end
                MOVE    R8++, R8
                JMP     st_dim
; dim_size: an expression and 1, the size of a dimension, in R1
dim_size
                CALL    eval_word
                TST     R1
        ?N      JMP     err_quant
                MOVE    R1++, R1
                RET

; HIMEM = A: the top of BASIC's memory A, and a CLR. An A below the end
; of the variables and the room of the frames, or above the default
; HIMEM, is Out of memory. The arrays do not count, as the CLR frees
; them.
st_himem
                CMP     @R8++, T_EQ
        ?!Z     JMP     err_syntax
                CALL    eval_word
                MOVE    R10, R1
                CALL    stmt_end
                MOVE    R11, @V_HIMEM
                CLR     @V_HIMEM
                CALL    himem           ; the RAM's top
                MOVE    @V_HIMEM, R11
                CMP     R2, R10
        ?C      JMP     err_memory      ; above it
                ADD     R2, @V_VEND, FRAMES
                CMP     R10, R2
        ?C      JMP     err_memory      ; below the variables and the frames
                MOVE    @V_HIMEM, R10
                JMP     clr_vars        ; which returns to run_next

; put_blank: a blank. Uses R1-R4.
put_blank
                MOVE    R1, 0x20
                JMP     putc

; put_msg: the packed text R1 on a row of its own, with " in N" after it
; while a line runs, N its number, and CR LF. A Syntax error has
; "; K is a keyword" after it when V_EKW has K's token (err_name). Uses
; R1-R6.
put_msg
                PUSH    R1
                CALL    SCR_GETXY
                TST     R1
        ?!Z     CALL    _io_crlf
                MOVE    R1, @SP
                CALL    msg_text        ; basic_trap.nasm
                POP     R1
                CMP     R1, S_SYNTAX
        ?!Z     JMP     :+
                MOVE[M] R6, @V_EKW
        ?Z      JMP     :+
                MOVE    R1, S_SEMI
                CALL    puts_b
                SHR     R5, R6, 24
                CALL    @LIST_KINDS[R5]  ; as LIST writes it
                MOVE    R1, S_ISKW
                CALL    puts_b
:
                MOVE[M] R1, @V_CUR
        ?Z      JMP     _io_crlf
                MOVE    R1, S_IN
                CALL    puts_b
                MOVE    R1, @V_CUR
                MOVE    R1, @1[R1]
                CALL    _io_putdec
                JMP     _io_crlf

S_BREAK         .ASCII_B 'Break'
S_IN            .ASCII_B ' in '
                .DAT    0
S_SEMI          .ASCII_B '; '
                .DAT    0
S_ISKW          .ASCII_B ' is a keyword'
S_LINE          .ASCII_B 'Undefined line'
S_NEXT          .ASCII_B 'NEXT without FOR'
                .DAT    0
S_RETNG         .ASCII_B 'RETURN without GOSUB'
                .DAT    0
S_CONT          .ASCII_B "Can't continue"
S_QUEST         .ASCII_B '? '
S_QQ            .ASCII_B '?? '
S_REDO          .ASCII_B 'Redo from start'
S_EXTRA         .ASCII_B 'Extra ignored'
S_ARRAY         .ASCII_B 'Undefined array'
S_SUBSCR
                .ASCII_B 'Bad subscript'
S_REDIM         .ASCII_B 'Redimensioned array'
