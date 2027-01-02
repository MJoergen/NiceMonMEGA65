; BASIC's compiler (issue #219): COMPILE, which turns a function of DEF
; FN of numbers, on one line or over lines, or a procedure of DEF PROC
; (issue #231), into machine code.
;
; The compiler walks the tokens of an expression as expr and primary of
; basic_expr.nasm do, in the same order, and writes the instructions
; that they run: a push on the FPU's stack for each number and each
; variable, and a command for each operator and each function. So the
; code computes the same bits, and has the same checks: the test for a
; variable never assigned, that of a divisor for zero, and the FPU's
; flags, whose errors go to err as the evaluator's do. A variable with %
; may be a word while the code runs, in R6-R12 or in a table, see
; cp_cell. Else the code keeps nothing in a register from one statement
; or operand to the next, so the routines that it calls may use R1-R5,
; and R6-R9 too when no variable is a word, and the address of a variable
; is a constant in it.
;
; The statements are the assignments, IF, DO, LOOP, EXIT, =, and REM
; (stage 2), FOR, NEXT, GOTO, and POKE (stage 3, issue #222), and
; ENDPROC and LOCAL (issue #231). A block closes at the LOOP, NEXT,
; ELSE, or ENDIF that comes for it in the text, so a loop is jumps
; alone, with no frame. A function ends at the first = outside every
; block and IF, or before the next line that starts with DEF, and a
; procedure at the first ENDPROC there. A LOOP, a NEXT, and a GOTO that
; go back count V_POLL down as run does, and call poll_tick, for the
; break key and the sound.
;
; A procedure's code runs as that of a function over lines does, in a FN
; frame that st_proc makes, of the kind K_SFNU, with no value, and its
; ENDPROC returns through fn_leave. A LOCAL calls local_frame, the
; interpreter's, and runs once (cp_local), so each = and ENDPROC finds
; the FN frame under the L frames of the LOCALs before it in the text.
;
; A FOR keeps its limit, its step, and the command that compares in the
; code, before its body, six words as the first of a FOR frame, as a
; compiled function cannot call itself. An element of an array is a call
; of ar_one, or of ar_row and ar_col (basic_prog.nasm), or with a word as
; the subscript of as_one, as_row, and as_col, and PEEK, TI, RND, and KEY
; are calls of the evaluator's routines.
;
; Anything else, as a string, a call of another function, or another
; statement, is the error Can't compile, and the function stays as it
; was. The walk runs twice: the first counts the words and finds what
; does not compile, and the second writes them, and finds what is wrong
; with a GOTO. The first runs twice more when it finds that variables can
; be words: to count their uses, for cp_regs, and then the words of that
; code.
;
; The first walk writes a table after the end of the arrays, in the room
; below the heap, with three words for each line of the function after
; the DEF's: the line, the words of the code before it, and the loop that
; it is in, or 0, and a 0 after the last. The second finds the lines of
; the GOTOs there. The target is a line of the function, and the GOTO is
; in each loop that the line is in, as the interpreter has no frame for a
; loop that a GOTO jumps into. A GOTO out of loops, but still in another
; one, leaves their frames, and the interpreter's LOOP and NEXT take the
; last one. So it may leave FORs alone, and the NEXT of a FOR that it
; stays in must name its variable, which drops their frames.
;
; The code is a block of the heap (basic_str.nasm): the address of the
; DEF's line, and then the code. The block's back word is TAG_CODE and
; the offset of the function's entry from V_PEND. The entry's high word,
; the DEF's line of a function that is not compiled, is the block's
; address with bit 31 set, so fn_args gives a negative R11, and p_ufn
; calls the code. The block is pinned: the sweep leaves it in its place
; while the entry has its address. An edit, RENUMBER, RUN, CLR, NEW, and
; HIMEM set the entry to 0xFFFFFFFF again, so the function runs as its
; lines again, and the next sweep frees the block.
;
; The code of a function on one line runs in the place of fn_eq, and ends
; with a jump to check_flags, whose RET returns to p_ufn. That of a
; function over lines runs in a FN frame, in the place of run, and ends
; at fn_leave (basic_struct.nasm). It sets V_CUR where the line changes,
; or has a table of its lines instead (cp_setline),
; so trap, tr_level, and the break key find what they find in a function
; that is interpreted. The walk runs in such a frame too, with V_CUR the
; line that it reads, so an error of COMPILE has that line.
;
; A variable needs no test when it has a value at the COMPILE, as only
; what drops the code takes a value away; when it is a parameter; or when
; the function assigned it before, outside every block and IF. cp_known
; gives the last two a value while the walk lasts, with an L frame. An
; assignment after a GOTO does not count, as the GOTO may pass over it.
; When frames are there at the COMPILE, a value may be a LOCAL's, or a
; parameter's, and every variable keeps its test.
;
; While the walk runs, R8 is at the next token, R10 is where the next
; word goes, or the words counted from 0. R11 is the end of the table
; while the walk counts, and then the code's address with bit 31 set.

CODE_FN         .EQU    0x80000000      ; in an entry's high word: a block's address
CT_A            .EQU    0x5A5A0000      ; in a template: the address R4,
CT_A1           .EQU    0x5A5A0001      ; and that address plus 1, and so on to 7
CT_ON           .EQU    0x0CA00000      ; a JMPR to the address R4 plus bits 20..0,
CT_BACK         .EQU    0xBCA00000      ; and with ?!Z, back
CT_JMP          .EQU    0x0003D800      ; MOVE R15, c, whose c is the next word,
CT_JZ           .EQU    0x3003D800      ; with ?Z,
CT_JNZ          .EQU    0xB003D800      ; with ?!Z,
CT_JN           .EQU    0x4003D800      ; with ?N,
CT_JV           .EQU    0x5003D800      ; and with ?V
CW_CMP          .EQU    0x02200000      ; CMP a, b,
CW_VAR          .EQU    0x40            ; the word at the constant, with this XORed into the field of B,
CW_CELL         .EQU    0x41            ; or an element, the word at the constant plus R1,
CW_CELL2        .EQU    0x42            ; or plus R2
CW_ADD2         .EQU    0x0260B830      ; and ADD[M] R2, @c, c, for its subscript
V_CPGO          .EQU    0xFFFFE82E      ; not 0 once the walk came to a GOTO
V_CPF           .EQU    0xFFFFE817      ; what the first walk found, CPF_*, and then the words of the code
CPF_LOOP        .EQU    1               ; a jump back,
CPF_MEM         .EQU    2               ; a PEEK or a POKE, but of a constant address in the I/O page (cp_io),
CPF_VAR         .EQU    4               ; a variable with %,
CPF_FIXED       .EQU    8               ; and an array at its place
CODE_FIXED      .EQU    0x80000000      ; in the first word of a block: the code has CPF_FIXED
V_CPW           .EQU    0xFFFFE82F      ; 0 when the function has no words, else their table less 1, or CPW_COUNT while the walk counts
V_CPSP          .EQU    0xFFFFE81F      ; the SP of the cw_expr that walks, whose stack has:
CPS_JUMPS       .EQU    0               ; the jumps to the FPU's code,
CPS_PEND        .EQU    1               ; the words that wait on the code's stack,
CPS_R10         .EQU    3               ; the start of its code,
CPS_R8          .EQU    4               ; the start of X,
CPS_OVER        .EQU    6               ; and CT_OVER, or CT_OVERL for a limit
CPS_WORDS       .EQU    2               ; the first two, which cw_expr drops
CW_POP1         .EQU    0x00007680      ; POP R1,
CW_POP2         .EQU    0x0000B680      ; POP R2,
CW_R1           .EQU    0x31            ; the code's R1: 0x30 XORed with a register is one of these
CW_R2           .EQU    0x32
CW_TOP          .EQU    0x5D            ; what the code pushed last, taken off: @SP++
CW_NOT          .EQU    0x00C04000      ; NOT R1, a,
CW_NEG          .EQU    0x02204000      ; SUB[M] R1, R0, a,
CW_SUM          .EQU    0x02604000      ; ADD[M] R1, a, b,
CW_DIFF         .EQU    0x02204000      ; SUB[M] R1, a, b,
CW_GET2         .EQU    0x02008000      ; MOVE[M] R2, a,
CW_PUSH         .EQU    0x00174000      ; PUSH a,
CW_SAR1         .EQU    0x0A600000      ; C<0[M] R0, a, b,
CW_SAR2         .EQU    0x09404000      ; C>0 R1, a, b,
CW_SKIP         .EQU    0x0063C7B0      ; ADD R15, R15, c,
CW_DROP         .EQU    0x0E1BA000      ; ADD SP, SP, n, n in bits 12..0,
CW_JMP          .EQU    0x0C800000      ; and JMP, the distance in bits 20..0
CPW_MAX         .EQU    31              ; the variables with words, in V_SCR while the walk lasts, with a 0 after them
V_WTAB          .EQU    0xFFFFE81E      ; the table of the words of the compiled function that runs, with bit 31 set while R6 to R12 are in it, or 0
CP_IN           .EQU    1               ; R6: in a block or an IF,
CP_LINE         .EQU    2               ; in an IF on one line,
CP_ONE          .EQU    4               ; a function on one line,
CP_TEST         .EQU    8               ; every variable tested,
CP_PROC         .EQU    16              ; and a procedure
CP_LEFT         .EQU    32              ; in the R6 that a FOR keeps: a GOTO left a loop in it
CP_WFOR         .EQU    64              ; and: its limit and its step are words,
CP_DOWN         .EQU    128             ; and the step is below 0
CP_SUB          .EQU    256             ; R6 again: in a subscript,
CP_PEND         .EQU    512             ; and of an element in an expression
CP_VSTEP        .EQU    1024            ; the R6 of a FOR again: the step is a variable's (CT_WMASK)
CPW_COUNT       .EQU    0x10000         ; V_CPW while the walk counts
CPR_N           .EQU    7               ; the variables in registers, and
CPR_0           .EQU    6               ; the first of these, R6 to R12
V_CPRG          .EQU    0xFFFFE810      ; in V_LSTATS, while the walk lasts: the variables in registers, 0 until they are chosen,
V_CPWT          .EQU    0xFFFFE811      ; what a use of a variable counts, 8 times as much in a loop,
V_CPLT          .EQU    0xFFFFE812      ; where the next line goes in the table of the lines, or its words so far,
V_CPJ           .EQU    0xFFFFE813      ; not 0 when the function has a GOTO,
V_CPNF          .EQU    0xFFFFE814      ; and not 0 in the FPU's code of an expression of words
V_CPNL          .EQU    0xFFFFE815      ; the line that cp_needline wrote last,
V_CPNA          .EQU    0xFFFFE816      ; and where its code is, or 0 when that may not have run
V_CPC           .EQU    0xFFFFE850      ; in V_SSTK, while the walk lasts: the uses of each variable, 31 words, and then
V_CPR           .EQU    0xFFFFE850      ; what is known of each register, 3 words: its least value, the one past its largest, and where the code checked it, or 0
V_CPIO          .EQU    0xFFFFE86F      ; in V_SSTK, while the walk lasts: where the code of the last PEEK of cw_peek is, or 0
V_CPLW          .EQU    0xFFFFE0F6      ; while the walk lasts: the words of the L frames of the LOCALs so far,
V_CPLL          .EQU    0xFFFFE0F7      ; and the line of the last one, or 0
FOR_KEPT        .EQU    6               ; the words of a FOR in the code

; The compiler is the second part of BASIC's image, at COMP_BASE
; (common.nasm), above the TLS image, which the Nexys4DDR's ROM does not
; reach. It is assembled with the first part, and each uses the other's
; labels, so the two go together: ../tools/basic_rom.py gives both the
; same key, and st_compile (basic_struct.nasm) comes here when the keys
; are the same. Its header is 4 words.
                .ORG    COMP_BASE
                .DAT    COMP_MAGIC      ; +0: the magic word, NCMP in packed ASCII
                .DAT    0               ; +1: the key,
                .DAT    0               ; +2: the length in words, from COMP_BASE,
                .DAT    0               ; +3: and the checksum, which basic_rom.py fills in

; COMPILE FNNAME [, PROCNAME ...]: each function and procedure compiled,
; but one that is already
cp_start
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_SFNU
        ?Z      JMP     err_compile     ; a string's
                CMP     R2, K_UFN
        ?!Z     JMP     err_syntax
                MOVE    R9, S_FN
                AND     R2, R1, 0xFFFFFF
                CMP     R2, NO_VAR
        ?Z      JMP     :+              ; which fn_entry reports
                CALL    cp_isproc
        ?Z      MOVE    R9, S_PROC
:
                CALL    fn_entry
                TST     @1[R11]
        ?N      JMP     cp_next         ; compiled already
                PUSH    R8
                PUSH    R11
                MOVE    R6, K_SFNU      ; a frame with no number for its value
                CALL    fn_frame
                MOVE    R9, cp_func
                CALL    fn_body
                POP     R11
                POP     R8
cp_next
                CMP     @R8, T_COMMA
        ?!Z     JMP     stmt_end
                MOVE    R8++, R8
                JMP     cp_start

; cp_func: the function whose entry is below the return address, in a FN
; frame: the words counted, the block made, and the code written
cp_func
                CLR     @V_CPW
                CLR     @V_CPF
                CLR     @V_CPRG
                CLR     @V_CPJ
                CLR     @V_CPNF
                ONE     @V_CPWT
                MOVE    R1, V_SCR
:
                CLR     @V_CPC-V_SCR[R1]
                CLR     @R1++
                CMP     R1, V_SCR+CPW_MAX+1
        ?!Z     JMP     :-
                CALL    cp_count
                AND     R1, @V_CPF, CPF_LOOP+CPF_MEM+CPF_VAR
                CMP     R1, CPF_LOOP+CPF_VAR
        ?!Z     JMP     :+
                MOVE    @V_CPJ, @V_CPGO
                MOVE    @V_CPW, CPW_COUNT  ; its variables with % are words
                CALL    cp_count        ; their uses
                CALL    cp_regs
                CALL    cp_count        ; the words of the code with registers
                MOVE    @V_CPF, R10
                CALL    cp_table
                ADD     R10, R10, @V_CPLT
                MOVE    R10++, R10      ; the 0 after the lines
                JMP     :++
:
                MOVE    @V_CPF, R10
:
                MOVE    R7, @1[SP]      ; the entry
                MOVE    @V_CUR, @1[R7]  ; the DEF's line, for Out of memory
                CALL    gc              ; so that the block goes as high as it can
                SUB     R2, R7, @V_PEND
                OR      R2, R2, TAG_CODE
                MOVE    R1++, R10
                CALL    salloc
                CMP     R11, @V_SBOT
        ?!C     JMP     err_memory      ; the table is in the block
                CLR     @R11            ; its end
                MOVE    R7, @1[SP]
                MOVE    @R1, @1[R7]     ; the DEF's line
                PUSH    R1
                MOVE    R10++, R1
                OR      R11, R10, 0x80000000
                ADD     R1, R10, @V_CPF
                TST     @V_CPW
        ?Z      JMP     :++
                DEC     @V_CPW, R1      ; after the code
                MOVE    R2, V_SCR
:
                MOVE    R1++, R1
                TST     @R2++
        ?!Z     MOVE    R1++, R1
        ?!Z     JMP     :-
                MOVE    @V_CPLT, R1     ; the lines, after the words' 0
:
                CLR     @V_CPF
                CALL    cp_walk
                CALL    cp_table
                MOVE    R1, @V_CPLT
                TST     @V_CPW
        ?!Z     CLR     @R1
                POP     R1
                AND[M]  R0, @V_CPF, CPF_FIXED
        ?!Z     OR      @R1, @R1, CODE_FIXED  ; for var_new
                MOVE    R7, @1[SP]
                OR      @1[R7], R1, CODE_FN
                MOVE    R1, @V_FP
                JMP     fn_leave

; cp_regs: the variables that the function uses most, CPR_N of them, go to
; the front of V_SCR, as those are in registers, and W_NONE fills up what
; is left, so that w_save and w_regs need no count. Uses R1-R5.
cp_regs
                CLR     R5
cr_one
                MOVE    R1, R5
                MOVE    R3, R5
                CLR     R2
cr_look
                TST     @V_SCR[R1]
        ?Z      JMP     cr_most
                CMP     R2, @V_CPC[R1]
        ?C      MOVE    R3, R1
        ?C      MOVE    R2, @V_CPC[R1]
                MOVE    R1++, R1
                JMP     cr_look
cr_most
                TST     @V_SCR[R5]
        ?Z      MOVE    @V_SCR[R5], W_NONE
        ?Z      JMP     :+
                MOVE    R4, @V_SCR[R3]
                MOVE    @V_SCR[R3], @V_SCR[R5]
                MOVE    @V_SCR[R5], R4
                MOVE    @V_CPC[R3], @V_CPC[R5]
:
                MOVE    R5++, R5
                CMP     R5, CPR_N
        ?!Z     JMP     cr_one
                MOVE    @V_CPRG, R5
                RET

; cp_table: the table of the function's words, after its code: for each
; variable the address of its double, and its word, and then a 0. Those
; of W_NONE are zeros, so that w_in and w_out end there, but have their
; room, for w_save and w_regs. Uses R1 and R2.
cp_table
                TST     @V_CPW
        ?Z      RET
                MOVE    R2, V_SCR
:
                MOVE[M] R1, @R2++
        ?Z      JMP     cp_put
                CMP     R1, W_NONE
        ?Z      CLR     R1
                CALL    cp_put
                CLR     R1
                CALL    cp_put
                JMP     :-

; cp_walk: the code of the whole function, and cp_count: its words, in
; R10. Uses R1-R9 and R12.
cp_count
                CLR     R10
                CLR     @V_CPLT
                MOVE    R11, @V_AEND
cp_walk
                CALL    cp_clear
                CLR     @V_CPGO
                CLR     @V_CPLW
                CLR     @V_CPLL
                PUSH    @V_FP           ; the FN frame
                CALL    himem
                MOVE    R6, CP_TEST     ; in a PROC, an assigned variable may be its LOCAL
                ADD     R1, @V_FP, FN_WORDS
                CMP     R1, R2
        ?Z      CLR     R6
                MOVE    R1, @V_SBASE
                MOVE    R1, @1[R1]      ; the entry
                AND     R2, @3[R1], 0xFF
                CMP     R2, 0x50        ; P, as cp_isproc
        ?Z      OR      R6, R6, CP_PROC
                MOVE    @V_CUR, @1[R1]
                MOVE    R12, @V_CUR     ; which the call sets
                MOVE    R8, @R1         ; the DEF's tokens after its name
                CMP     @R8, T_LPAR
        ?!Z     JMP     :++
:
                MOVE    R8++, R8        ; past ( or ,
                MOVE    R2, @R8++       ; a parameter, which the call sets
                SHR     R3, R2, 24
                CMP     R3, K_VAR
        ?Z      CALL    cp_known
                CMP     @R8, T_COMMA
        ?Z      JMP     :-
                CMP     @R8++, T_RPAR
        ?!Z     JMP     err_compile
:
                CMP     @R8, T_EQ
        ?Z      OR      R6, R6, CP_ONE
                CLR     R7              ; in no DO
                MOVE[M] R4, @V_CPW
                MOVE    R4++, R4
                MOVE    R2, CT_WIN
        ?!Z     CALL    cp_code
                CALL    cp_lines
                CMP     R1, T_EQ
        ?Z      JMP     :+
                TST     R1
        ?!Z     JMP     err_compile     ; a LOOP, a NEXT, an ELSE, or an ENDIF
                AND[M]  R0, R6, CP_PROC
        ?!Z     JMP     err_compile     ; a procedure with no ENDPROC at its end
                MOVE    R2, CT_NOEQ
                CALL    cp_code
:
                POP     R1
                JMP     unwind

; cp_known: the variable of the token R2 has a value from here on. One
; that has none now gets one while the walk lasts, as a LOCAL does, which
; the end of the walk, or an error, takes back. Uses R1-R5.
cp_known
                AND     R3, R2, 0xFFFFFF
                ADD     R3, R3, @V_PEND
                CMP     @1[R3], 0xFFFFFFFF
        ?!Z     RET
                PUSH    R2
                MOVE    R1, 4
                CALL    frame_new
                MOVE    @R1++, LOCAL_TAG+4*SIZE1
                POP     R2
                JMP     save_var

; cp_lines: the code of the statements from R8 on, over lines, up to one
; that closes a block, with R8 at it and R1 its token, or up to the
; function's end, the first = outside every block and IF, or a
; procedure's, the first ENDPROC there, with R1 T_EQ,
; or a line that starts with DEF or the program's end, with R1 0. In an IF
; on one line, up to the line's end.
cp_lines
                CALL    cp_stmts
                TST     R1
        ?Z      AND[M]  R0, R6, CP_LINE
        ?!Z     RET
                MOVE    R2, @V_CUR
                ADD     R2, R2, @R2
                CMP     R2, @V_PEND
        ?!C     RET
                AND     R3, @2[R2], 0xFFFFFF00
                CMP     R3, K_KW*K+I_DEF*0x100
        ?Z      RET
                MOVE    @V_CUR, R2
                ADD     R8, R2, 2
                TST     @V_CPJ
        ?!Z     CALL    cp_clear        ; a GOTO may come here
                MOVE    R2, @V_CUR
                TST     R11
        ?N      JMP     cp_lines
                ADD     R1, R11, 3      ; the line into the table
                CMP     R1, @V_SBOT
        ?!C     JMP     err_memory
                MOVE    @R11++, R2
                MOVE    @R11++, R10
                CLR     R1
                TST     R7
        ?!Z     MOVE    R1, @1[R7]      ; the loop
                MOVE    @R11++, R1
                JMP     cp_lines

; cp_stmts: the code of the statements from R8 to the line's end, with R1
; 0, or up to one that ends them, with R1 its token: ELSE, LOOP, NEXT, or
; ENDIF, or the = or the ENDPROC that ends it, whose code is written. R6 has
; the bits CP_*, and R12 the line that V_CUR has when the code runs, or 0.
; R7 is the loop that it is in, or 0, words on the stack: 0, the jumps out
; of a DO, or a FOR's variable's token with bit 31 set; 1, the address of
; a token of its statement, which names it; 2, the R6 around it; and 3,
; the loop around it. Uses R1-R5 and R9.
cp_stmts
                CMP     SP, @V_ELIM
        ?C      JMP     err_complex
cp_stmt
                MOVE[M] R1, @R8
        ?Z      RET
                CMP     R1, T_ELSE
        ?!Z     CMP     R1, T_BELSE
        ?Z      RET
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     CMP     R2, K_ARR
        ?Z      JMP     cp_let
                CMP     R2, K_LINE
        ?Z      JMP     cp_goto         ; after THEN, ELSE, or IF X GOTO
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_LOOP*0x100
        ?!Z     CMP     R2, K_KW*K+I_NEXT*0x100
        ?!Z     CMP     R2, K_KW*K+I_ENDIF*0x100
        ?Z      MOVE    R1, R2
        ?Z      RET
                MOVE    R8++, R8
                CMP     R1, T_COLON
        ?Z      JMP     cp_stmt
                CMP     R1, T_EQ
        ?Z      JMP     cp_ret
                CMP     R2, K_KW*K+I_ENDPROC*0x100
        ?Z      JMP     cp_endproc
                CMP     R2, K_KW*K+I_LOCAL*0x100
        ?Z      JMP     cp_local
                CMP     R2, K_KW*K+I_LET*0x100
        ?Z      JMP     cp_let
                CMP     R2, K_KW*K+I_IF*0x100
        ?Z      JMP     cp_if
                CMP     R2, K_KW*K+I_DO*0x100
        ?Z      JMP     cp_do
                CMP     R2, K_KW*K+I_EXIT*0x100
        ?Z      JMP     cp_exit
                CMP     R2, K_KW*K+I_FOR*0x100
        ?Z      JMP     cp_for
                CMP     R2, K_KW*K+I_GOTO*0x100
        ?Z      JMP     cp_goto
                CMP     R2, K_KW*K+I_POKE*0x100
        ?Z      JMP     cp_poke
                CMP     R2, K_KW*K+I_REM*0x100
        ?!Z     JMP     err_compile
:
                TST     @R8
        ?Z      JMP     cp_stmt
                CALL    tok_skip
                JMP     :-
; cp_end: the end of a statement, and the next
cp_end
                CALL    at_end
        ?!Z     JMP     err_compile
                JMP     cp_stmt

; = X, in a function, and ENDPROC, in a procedure. The FN frame is under
; the L frames of the LOCALs, V_CPLW words, as each LOCAL that comes
; before in the text ran, once (cp_local).
cp_ret
                AND[M]  R0, R6, CP_PROC
        ?!Z     JMP     err_compile
                CALL    cp_setline
                CALL    cp_expr0
                MOVE    R2, CT_END
                AND[M]  R0, R6, CP_ONE
        ?!Z     JMP     cp_close
                CALL    cp_flags
                MOVE    R2, CT_RET
                TST     @V_CPLW
        ?!Z     MOVE    R2, CT_LRET
                JMP     :+
cp_endproc
                AND[M]  R0, R6, CP_PROC
        ?Z      JMP     err_compile
                CALL    cp_setline
                CALL    cp_needline     ; for err_endproc
                MOVE    R2, CT_PRET
:
                PUSH    R2
                TST     @V_CPW
                MOVE    R2, CT_WOUT
        ?!Z     CALL    cp_code
                POP     R2
                MOVE    R4, @V_CPLW
cp_close
                CALL    cp_code
                AND[M]  R0, R6, CP_IN
        ?!Z     JMP     cp_end
                CALL    at_end
        ?!Z     JMP     err_compile
                MOVE    R1, T_EQ
                RET

; [LET] V = X, V += X, and V -= X, V a variable or an element. The
; address of an element is on the stack while the code computes X.
cp_let
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     CMP     R2, K_ARR
        ?!Z     JMP     err_compile
                PUSH    R1
                CALL    cp_setline
                MOVE    R1, @SP
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?!Z     JMP     :+
                CALL    cp_letc
        ?Z      JMP     cp_end0
                MOVE    R1, @SP
                CALL    cp_sub
                MOVE    R2, CT_PUSH
                CALL    cp_code
:
                MOVE    R5, @R8++
                CMP     R5, T_EQ
        ?!Z     JMP     :++
                MOVE    R1, @SP
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?!Z     JMP     cp_letv
                CALL    cp_entry
                AND[M]  R0, @2[R4], WHOLE
        ?Z      JMP     :+
                CALL    cp_wexpr
        ?!Z     JMP     :+
                PUSH    R4
                PUSH    R2
                MOVE    R1, @2[SP]
                CALL    cp_entry
                CALL    cp_base
                MOVE    R1, CW_POP2     ; the subscript
                CALL    cp_put
                MOVE    R1, CW_CELL2
                MOVE    R3, R4
                POP     R2
                POP     R4
                CALL    cw_store
                JMP     cp_end0
:
                CALL    cp_expr0
                JMP     :++
:
                CMP     R5, T_ADDEQ
        ?!Z     CMP     R5, T_SUBEQ
        ?!Z     JMP     err_compile
                MOVE    R1, @SP
                CALL    cp_wop
        ?Z      JMP     cp_end0
                PUSH    R5
                MOVE    R1, @1[SP]
                CALL    cp_var
                CALL    cp_expr0
                POP     R5
                SHR     R5, R5, 16
                AND     R5, R5, 0xFF    ; ADD or SUB
                CALL    cp_cmd
:
                CALL    cp_flags
                POP     R1
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?Z      JMP     :+
                CALL    cp_vstore
                JMP     cp_end
:
                CALL    cp_entry
                MOVE    R5, CT_ELEM
                AND[M]  R0, @2[R4], WHOLE
        ?!Z     MOVE    R5, CT_CELL
                CALL    cp_base
                MOVE    R2, R5
                CALL    cp_code
                JMP     cp_end
cp_letv
                POP     R1
                CALL    cp_assign
                JMP     cp_end
cp_end0
                POP     R1
                JMP     cp_end

; cp_letc: (N) = X at R8, after the name of the array with % of the token
; R1, with X a word and N what cp_direct takes, which needs no word on the
; code's stack: Z, or not Z, and no code. Uses R1-R5 and R9.
cp_letc
                CALL    cp_entry
                AND[M]  R0, @2[R4], WHOLE
        ?Z      JMP     ca_none
                PUSH    R8
                PUSH    R10
                CALL    cp_direct
        ?Z      CMP     @R8, T_EQ
        ?!Z     JMP     cw_undo
                MOVE    R8++, R8
                PUSH    R4
                PUSH    R2
                CALL    cp_wexpr
                POP     R1
                POP     R3
        ?!Z     JMP     cw_undo
                CALL    cw_store
                JMP     cw_done

; LOCAL V [, W ...], of numbers, outside every block and IF, and not
; after a GOTO, nor on a line that a GOTO goes back to (cp_goto), so
; that it runs once, and the L frames of the LOCALs that ran are known
; at each = and ENDPROC. The variables have a value from here on.
cp_local
                AND[M]  R0, R6, CP_IN
        ?Z      TST     @V_CPGO
        ?!Z     JMP     err_compile
                CALL    cp_setline
                CALL    cp_needline
                CALL    cp_clear
                MOVE    @V_CPLL, @V_CUR
                MOVE    R4, R8
                MOVE    R2, CT_LOCAL
                CALL    cp_code
                ADD     @V_CPLW, @V_CPLW, 1  ; its tag
:
                MOVE    R2, @R8++
                SHR     R3, R2, 24
                CMP     R3, K_VAR
        ?!Z     JMP     err_compile     ; a string's
                ADD     @V_CPLW, @V_CPLW, 3
                CALL    cp_known
                CMP     @R8, T_COMMA
        ?Z      MOVE    R8++, R8
        ?Z      JMP     :-
                JMP     cp_end

; cp_entry: R4 the entry of the variable or the array of the token R1
cp_entry
                AND     R4, R1, 0xFFFFFF
                ADD     R4, R4, @V_PEND
                RET

; cp_assign: the code of the X at R8, and its value into the variable of
; the token R1. Uses R1-R5 and R9.
cp_assign
                PUSH    R1
                CALL    cp_entry
                CALL    cp_cell
        ?Z      JMP     :+
                CALL    cp_wexpr
        ?!Z     JMP     :+
                POP     R1
cp_wvar
                PUSH    R1
                MOVE    R3, R4
                CALL    cp_entry
                JMP     cp_wstore
:
                CALL    cp_expr0
                CALL    cp_flags
                POP     R1
; cp_vstore: the number on the FPU's stack into the variable of the token
; R1, which has a value from here on, unless the code may not come here.
; Uses R1-R5. cp_wstore: the same with the word of the operand R2 and R3,
; for the variable of the entry R4, which has a word, and its token on the
; stack, or cp_wvar, of the operand R2 and R4, and the token in R1.
; cp_whole: the number rounded, for the variable of the entry R4 when that
; is one with %. Uses R1-R3.
cp_vstore
                PUSH    R1
                CALL    cp_entry
                CALL    cp_cell
        ?!Z     JMP     :+
                CALL    cp_whole
                MOVE    R2, CT_STORE
                CALL    cp_code
                JMP     :++
:
                MOVE    R2, CT_FITS
                CALL    cp_code
                MOVE    R2, CW_R1
cp_wstore
                CALL    cp_wput
:
                POP     R2
                AND     R1, R6, CP_IN
                OR[M]   R1, R1, @V_CPGO
        ?Z      JMP     cp_known        ; whatever ran before
                RET
cp_whole
                AND[M]  R0, @2[R4], WHOLE
        ?Z      RET
                MOVE    R2, CT_FITS
                CALL    cp_code
                MOVE    R2, CT_PUSHW
                JMP     cp_code

; The words (issue #223). A variable with % always holds a whole number
; that fits a word, so the code of a function with a loop keeps it as
; one, in a table after the code, and adds, compares, and takes
; subscripts with no FPU. w_in fills the table when the function starts.
; w_out writes the doubles again, when it ends, and from err and brk, as
; nothing else looks at a variable while the code runs, and no error
; comes back to it. A function with PEEK or POKE has no words, as these
; may reach a variable's double, but for those of cp_io, and nor has one
; with no loop, as the table takes longer than it saves.
;
; A variable that may have no value has its test on the double, as
; w_out leaves the double of one that has none, and the code that gives
; it a value writes 0 there, which is one (CT_MADE).
;
; The seven that the function uses most are in R6 to R12 while the code
; runs (issue #279), and the code calls nothing that changes these but
; w_poll, which keeps them. Their words in the table are then those of the
; time between w_save and w_regs alone.
;
; cp_cell: R2 the address of the word of the variable of the entry R4, or
; the register that has it, 6 to 12, and not Z, or Z when it has none. Uses
; R2 and R3.
cp_cell
                AND[M]  R0, @2[R4], WHOLE
        ?Z      RET
                OR      @V_CPF, @V_CPF, CPF_VAR
                TST     @V_CPW
        ?Z      RET
                MOVE    R2, V_SCR
:
                CMP     R2, V_SCR+CPW_MAX
        ?Z      RET                     ; too many
                MOVE[M] R3, @R2++
        ?Z      MOVE    @-1[R2], R4     ; a new one
        ?!Z     CMP     R3, R4
        ?!Z     JMP     :-
                SUB     R2, R2, V_SCR+1
                MOVE[M] R3, @V_CPRG
        ?Z      ADD     @V_CPC[R2], @V_CPC[R2], @V_CPWT
                CMP     R2, R3
        ?!C     JMP     :+
                ADD[M]  R2, R2, CPR_0
                RET
:
                DBL     R2, R2
                ADD     R2, R2, 2
                ADD[M]  R2, R2, @V_CPW
                RET
; cp_sure: Z when the variable of the entry R4 may have no value here.
; Uses R2.
cp_sure
                CMP     @1[R4], 0xFFFFFFFF
        ?Z      RET
                AND     R2, R6, CP_TEST
                CMP     R2, CP_TEST
                RET
; cp_wput: the operand R2 and R3 into the word of the variable of the
; entry R4. Uses R1-R4.
cp_wput
                PUSH    R3
                PUSH    R2
                CALL    cp_sure
                MOVE    R2, CT_MADE
        ?Z      CALL    cp_code
                CALL    cp_cell
                MOVE    R4, R2
                CALL    cp_vcode
        ?C      ADD     R1, R4, R4      ; a register, of which nothing is known now
        ?C      ADD     R1, R1, R4
        ?C      CLR     @V_CPR-3*CPR_0+2[R1]
                MOVE    R1, R2
                MOVE    R3, R4
                POP     R2
                POP     R4
                JMP     cw_store
; cp_vcode: R2 the operand for the word at R4, or in the register R4, and
; then C
cp_vcode
                CMP     R4, 16
                MOVE    R2, CW_VAR
        ?C      XOR     R2, R4, 0x30
                RET
; cp_wsrc: the test of the variable of the entry R4, when it may have no
; value, and R4 the address or the register R2 of its word. Uses R1-R3.
cp_wsrc
                PUSH    R2
                CALL    cp_sure
                MOVE    R2, CT_UTEST
        ?Z      CALL    cp_code
                POP     R4
                RET
; An operand of the code is R2 and R4: R2 is what is XORed into its field,
; which has 0x30, a constant, before: 0 for the constant R4, CW_VAR for the
; word at the address R4, CW_CELL for the word at R4 plus R1, 0x40 and a
; register for the word at R4 plus that, and 0x30 XORed with a register for
; the register, with no constant.
;
; cp_atom: an operand at R8 that is a word: a whole constant, a variable
; with %, or an element of an array with %, whose subscript the code gets
; in R1 unless cp_direct takes it. Z, with the operand R2 and R4; or not Z
; for any other. An element in a subscript is
; none, as each level of them would be tried twice. Uses R1-R5 and R9.
cp_atom
                MOVE    R1, @R8++
                SHR     R5, R1, 24
                CMP     R5, K_VAR
        ?Z      JMP     ca_var
                CMP     R5, K_ARR
        ?Z      JMP     ca_cell
                CLR     R2
                CMP     R1, T_MINUS
        ?Z      JMP     :+
                AND     R4, R1, 0xFFFFFF
                CMP     R5, K_SMALL
        ?Z      RET
                CMP     R5, K_WORD
        ?!Z     CMP     R5, K_HEX
        ?Z      MOVE    R4, @R8++
                RET
:
                MOVE    R1, @R8++
                AND[M]  R4, R1, 0xFFFFFF
        ?Z      JMP     ca_none         ; -0, which is below 0 as a STEP
                SUB     R4, R0, R4
                SHR     R5, R1, 24
                CMP     R5, K_SMALL
                RET
ca_var
                CALL    cp_entry
                CALL    cp_cell
        ?Z      JMP     ca_none
                CALL    cp_wsrc
                CALL    cp_vcode
                CMP     R0, R0          ; Z
                RET
ca_cell
                CALL    cp_entry
                AND[M]  R0, @2[R4], WHOLE
        ?Z      JMP     ca_none
                CALL    cp_direct
        ?Z      RET
                AND[M]  R0, R6, CP_SUB
        ?!Z     JMP     ca_none
                MOVE    R1, @-1[R8]     ; the token
                CALL    cp_sub
                CALL    cp_base
                MOVE    R2, CW_CELL
                CMP     R0, R0
                RET
ca_none
                CMP     R0, 1           ; not Z
                RET
; cp_data: R3 the data of the array of the entry R4, when a DIM has made
; it, and not Z, or Z. The code then has its place, and its size: a name
; that a typed line makes, which moves the arrays, drops it (var_new).
cp_data
                CMP     @1[R4], 0xFFFFFFFF
        ?Z      RET
                ADD     R3, @R4, @V_VEND
                OR[M]   @V_CPF, @V_CPF, CPF_FIXED  ; not Z
                RET
; cp_base: R4 what the code adds to the R1 of cp_sub for the element, of
; the array of the entry R4. Uses R2 and R3.
cp_base
                CALL    cp_data
        ?!Z     ADD     R4, R3, 2       ; past the sizes
        ?!Z     RET
                AND[M]  R0, @2[R4], WHOLE
                MOVE    R4, 0x80000000  ; without WORD_CELL
        ?Z      CLR     R4
                RET
; cp_const: an element at R8, after the name of the array with % of the
; entry R4, whose subscript is a constant in the array: Z, R2 CW_VAR and
; its address R4, and no code; or not Z. cp_cell2: cp_direct, or the
; subscript is another variable with a word, or that plus or minus a
; constant: CW_CELL2, and the code has the subscript in its R2. Use R1-R5
; and R9.
cp_const
                CALL    cp_plain
        ?!Z     RET
                CMP     @2[R8], T_RPAR
        ?!Z     RET
                SHR     R1, @1[R8], 24
                CMP     R1, K_SMALL
        ?!Z     RET
                AND     R1, @1[R8], 0xFFFFFF
                CMP     R1, @R3
        ?!C     JMP     ca_none         ; an error when the code comes here
                ADD     R4, R3, R1
                ADD     R4, R4, 2
                ADD     R8, R8, 3
                MOVE    R2, CW_VAR
                CMP     R0, R0
                RET
; cp_plain: R3 the data of the array of the entry R4, and Z, when a DIM
; has made it with one dimension and a ( is at R8; or not Z
cp_plain
                CALL    cp_data
        ?Z      JMP     ca_none
                TST     @1[R3]
        ?Z      CMP     @R8, T_LPAR
                RET
; cp_simple: Z when the subscript at R8, a (, is a variable, or that plus or
; minus a constant, with R5 the constant, and R9 its tokens with ( and ).
; Uses R2.
cp_simple
                SHR     R2, @1[R8], 24
                CMP     R2, K_VAR
        ?!Z     RET
                CLR     R5
                MOVE    R9, 3
                CMP     @2[R8], T_RPAR
        ?Z      RET
                MOVE    R9, 5
                SHR     R2, @3[R8], 24
                CMP     R2, K_SMALL
        ?Z      CMP     @4[R8], T_RPAR
        ?!Z     RET
                AND     R5, @3[R8], 0xFFFFFF
                CMP     @2[R8], T_PLUS
        ?Z      RET
                SUB     R5, R0, R5
                CMP     @2[R8], T_MINUS
                RET
; cp_direct: an element at R8, after the name of the array with % of the
; entry R4, that the code reaches with no other register than a variable's:
; of cp_const, or with a variable in a register as the subscript, or that
; plus or minus a constant, which goes into the address. Z, with the
; operand R2 and R4, and the code that checks the subscript; or not Z, and
; no code, and R4 as it was. Uses R1-R5 and R9.
cp_direct
                CALL    cp_const
        ?Z      RET
                CALL    cp_plain
        ?Z      CALL    cp_simple
        ?!Z     RET
                PUSH    R4
                PUSH    R3
                MOVE    R1, @1[R8]
                CALL    cp_entry
                CALL    cp_cell
        ?Z      JMP     :+
                CMP     R2, 16
        ?!C     JMP     :+              ; its word is in memory
                CALL    cp_wsrc
                MOVE    R3, @SP
                CALL    cp_check
                ADD     R8, R8, R9
                XOR     R2, R4, 0x40
                POP     R4
                ADD     R4, R4, R5
                ADD     R4, R4, 2
                ADD     SP, SP, 1
                CMP     R0, R0
                RET
:
                POP     R3
                POP     R4
                JMP     ca_none
; cp_check: the code that checks the register R4 plus the constant R5 as
; the subscript of the array with the data R3, unless what an earlier check
; left known of the register says that it is one. A register R has the
; values from L to H - 1 after a check, until its variable changes, or
; until the code can come from elsewhere: cp_clear forgets all at the
; start of a loop, and cp_since what the code checked from R1 on, which
; may not have run. Uses R1-R3.
cp_check
                PUSH    R9
                ADD     R9, R4, R4
                ADD     R9, R9, R4
                ADD     R9, R9, V_CPR-3*CPR_0
                MOVE    R3, @R3         ; the size
                TST     @V_CPNF
        ?!Z     JMP     :+
                TST     @2[R9]
        ?Z      JMP     :+
                ADD[M]  R0, @R9, R5     ; L plus the constant, from 0
        ?N      JMP     :+
                ADD     R1, @1[R9], R5  ; H plus the constant, up to the size
                SUB[M]  R0, R3, R1
        ?N      JMP     :+
                POP     R9
                RET
:
                PUSH    R10
                PUSH    R3
                SHL     R1, R4, 7
                TST     R5
        ?!Z     JMP     :+
                ADD     R1, R1, 0x02200030  ; CMP R, size
                JMP     :++
:
                ADD     R1, R1, 0x02608030  ; ADD[M] R2, R, c
                CALL    cp_put
                MOVE    R1, R5
                CALL    cp_put
                MOVE    R2, CT_OVER
                CALL    cp_code
                MOVE    R1, 0x02200130  ; CMP R2, size
:
                CALL    cp_put
                MOVE    R1, @SP
                CALL    cp_put
                MOVE    R2, CT_SUBSCR
                CALL    cp_code
                POP     R3
                POP     R1
                TST     @V_CPNF
        ?!Z     JMP     :++             ; the words' code may not have checked it
                SUB     R2, R0, R5
                SUB     R3, R3, R5
                TST     @2[R9]
                MOVE    @2[R9], R1
        ?Z      JMP     :+
                SUB[M]  R0, @R9, R2
        ?!N     MOVE    R2, @R9         ; the larger L,
                SUB[M]  R0, R3, @1[R9]
        ?!N     MOVE    R3, @1[R9]      ; and the smaller H
:
                MOVE    @R9, R2
                MOVE    @1[R9], R3
:
                POP     R9
                RET
; cp_clear and cp_since: see cp_check. cp_since uses R1 and R2.
cp_clear
                CLR     R1
cp_since
                CMP     @V_CPIO, R1
        ?!C     CLR     @V_CPIO
                TST     @V_CPRG
        ?Z      RET                     ; the words of V_CPC
                CMP     @V_CPNA, R1
        ?!C     CLR     @V_CPNA
                MOVE    R2, V_CPR+2
:
                CMP     @R2, R1
        ?!C     CLR     @R2
                ADD     R2, R2, 3
                CMP     R2, V_CPR+2+3*CPR_N
        ?!Z     JMP     :-
                RET
cp_cell2
                MOVE    R1, @R8
                CALL    cp_entry
                AND[M]  R0, @2[R4], WHOLE
        ?Z      JMP     ca_none
                MOVE    R8++, R8
                CALL    cp_direct
        ?Z      RET
                CALL    cp_plain
        ?Z      CALL    cp_simple
        ?!Z     RET
                PUSH    R3
                MOVE    R1, @1[R8]
                CALL    cp_entry
                CALL    cp_cell
        ?Z      POP     R3
        ?Z      JMP     ca_none
                CALL    cp_wsrc
                TST     R5
        ?Z      JMP     :+
                MOVE    R1, CW_ADD2
                CALL    cp_put
                MOVE    R1, R4
                CALL    cp_put
                MOVE    R1, R5
                CALL    cp_put
                MOVE    R2, CT_OVER
                JMP     :++
:
                MOVE    R2, CT_WVGET
:
                CALL    cp_code
                ADD     R8, R8, R9
                MOVE    R3, @SP
                MOVE    R4, @R3
                MOVE    R2, CT_BOUND2
                CALL    cp_code
                POP     R4
                ADD     R4, R4, 2
                MOVE    R2, CW_CELL2
                CMP     R0, R0
                RET
; cp_second: the operand at R8, after which no operator comes, and the
; instruction R5 of the operand R2 and R4 and of this one, the other way
; round with bit 31 in R5; Z, or not Z when it is no word. Uses R1-R5 and
; R9.
cp_second
                PUSH    R5
                PUSH    R2
                PUSH    R4
                CALL    cp_atom
                MOVE    R3, R4
                POP     R4
                POP     R1
                POP     R5
        ?!Z     RET
                CMP     R1, CW_CELL
        ?Z      CMP     R2, CW_CELL
        ?Z      JMP     ca_none         ; two elements, but one R1
                SHR     R9, @R8, 24
                CMP     R9, K_OP
        ?Z      JMP     ca_none
                TST     R5
        ?N      XOR     R1, R1, R2
        ?N      XOR     R2, R2, R1
        ?N      XOR     R1, R1, R2
        ?N      XOR     R3, R3, R4
        ?N      XOR     R4, R4, R3
        ?N      XOR     R3, R3, R4
                XOR     R3, R3, R4      ; the constants change places
                XOR     R4, R4, R3
                XOR     R3, R3, R4
                AND     R5, R5, 0x7FFFFFFF
                CALL    cw_emit
                CMP     R0, R0
                RET
; cp_wexpr: the code of the X at R8, and Z, with the operand R2 and R4
; that has it then, when X is what cw_ops takes; or not Z, and no code. An
; overflow is the Illegal quantity of what takes the value. cp_wlimit:
; the same for the limit of a FOR, which may be more than a word: then it
; is the largest word, or the smallest, as the variable can not pass that
; either. Uses R1-R5 and R9.
cp_wlimit
                MOVE    R9, CT_OVERL
                JMP     :+
cp_wexpr
                MOVE    R9, CT_OVER
:
                TST     @V_CPW
        ?Z      JMP     ca_none
                PUSH    R9
                CALL    cw_expr
                ADD     SP, SP, 1
                RET
cw_expr
                PUSH    R8
                PUSH    R10
                PUSH    @V_CPSP
                PUSH    R0              ; CPS_PEND
                PUSH    R0              ; CPS_JUMPS
                MOVE    @V_CPSP, SP
                CALL    cw_ops0
                TST     @SP
        ?Z      JMP     :++             ; nothing jumps to the FPU's code
                CMP     @V_CPIO, @CPS_R10[SP]
        ?!C     JMP     cw_fail         ; that would read a register again
                CALL    cw_tor1         ; where the FPU's code leaves it
                PUSH    R10             ; the jump over that, a JMP of one word,
                CALL    cp_put          ; which the core takes sooner than cp_jump's
                MOVE    R3++, SP
                CALL    cp_land
                MOVE    R8, @CPS_R8+1[SP]
                ADD     @V_CPNF, @V_CPNF, 1
                CALL    cp_expr0
                DEC     @V_CPNF, @V_CPNF
                CMP     @CPS_OVER+1[SP], CT_OVERL
        ?!Z     JMP     :+
                MOVE    R4, 0x7FFFFFFF  ; a limit past a word, as w_limit has it
                CALL    cp_push
                MOVE    R5, FPU_MIN
                CALL    cp_cmd
                MOVE    R4, 0x80000000
                CALL    cp_push
                MOVE    R5, FPU_MAX
                CALL    cp_cmd
:
                CALL    cp_flags
                MOVE    R2, CT_FITS
                CALL    cp_code
                POP     R1
                SUB     R2, R10, R1
                ADD     R2, R2, CW_JMP-1
                TST     R11
        ?N      MOVE    @R1, R2
                MOVE    R2, CW_R1
:
                ADD     SP, SP, CPS_WORDS
                MOVE    @V_CPSP, @SP++
cw_done
                ADD     SP, SP, 2
                CMP     R0, R0
                RET
cw_fail
                ADD     SP, @V_CPSP, CPS_WORDS
                MOVE    @V_CPSP, @SP++
cw_undo
                POP     R10
                POP     R8
                MOVE    R1, R10
                CALL    cp_since
                JMP     ca_none
; cw_ops: the code of an expression of the operators of precedence R9 and
; more, AND, OR, XOR, <<, >>, +, and -, the sign -, NOT, WADD, ROR, MULH,
; SAR, and parentheses on words, with the operand R2 and R4 that has it
; then; cw_ops0: any of them (issues #224 and #279). An operand that waits
; for another is on the processor's stack, unless it stays what it is, as a
; variable does, which then is an operand of the instruction itself.
; Anything else goes to cw_fail, which drops what is on the stack here.
; Uses R1-R5 and R9.
;
; A sum may pass a word and X still fit one, as in A% + B% - C%, and an
; error may have to wait for that of an operand after it. So what
; does not go on in words goes to a second code of the whole X, which
; computes it from its start on the FPU, as its line does (cw_expr,
; cw_slow). No operand here changes anything but cw_peek's, so it may run
; twice.
cw_ops0
                CLR     R9
cw_ops
                CMP     SP, @V_ELIM
        ?C      JMP     err_complex
                PUSH    R9
                CALL    cw_prim
cw_more
                MOVE    R1, @R8
                SHR     R3, R1, 24
                CMP     R3, K_OP
        ?!Z     JMP     :+
                SHR     R3, R1, 16
                AND     R3, R3, 0x7F
                CMP     R3, @SP
        ?C      JMP     :+              ; it binds less
                MOVE    R8++, R8
                MOVE    R9++, R3
                MOVE    R5, CW_SUM
                CMP     R1, T_PLUS
        ?!Z     MOVE    R5, CW_DIFF
        ?!Z     CMP     R1, T_MINUS
        ?Z      JMP     cw_add
                AND     R3, R1, 0xFFFF
                SUB     R3, R3, FPU_IAND
                CMP     R3, CW_OPS_END-CW_OPS
        ?!C     JMP     cw_fail
                MOVE    R5, @CW_OPS[R3]
                CMP     R3, CW_SHL-CW_OPS
        ?!C     JMP     cw_shift
                CALL    cw_bin
                JMP     cw_more
:
                POP     R9
                RET
FPU_IAND        .EQU    0x60            ; the FPU's AND, the first of these
CW_OPS                                  ; OP R1, a, b, by the FPU's command
                .DAT    0x01A04000, 0x01E04000, 0x01404000, 0
CW_SHL
                .DAT    0x08004000, 0x09004000
CW_OPS_END
cw_add
                CALL    cw_bin
                MOVE    R1, CT_JV
                MOVE    R2, CT_OVER
                CALL    cw_check
                MOVE    R2, CW_R1
                JMP     cw_more
cw_shift
                SHR     R1, @R8, 24     ; a constant count is not below 0,
                CMP     R1, K_SMALL
        ?!Z     JMP     :+
                MOVE    R1, @1[R8]
                CMP     R1, T_PLUS      ; but one of these binds more
        ?!Z     CMP     R1, T_MINUS
        ?Z      JMP     :+
                CALL    cw_bin
                JMP     cw_more
:
                CALL    cw_rhs
                CALL    cw_cnt
                CALL    cw_emit
                MOVE    R2, CW_R1
                JMP     cw_more
; cw_cnt: the operand R2 and R4, a count, in the code's R2, and the code
; that leaves when it is below 0, with the first operand R1 and R3, which
; the code takes off its stack first. Keeps R5. Uses R1-R4.
cw_cnt
                PUSH    R3
                PUSH    R1
                PUSH    R4
                XOR     R1, R2, 0x30
                PUSH    R1
                SHL     R1, R1, 7
                OR      R1, R1, CW_GET2
                CALL    cp_put
                POP     R1
                POP     R3
                CALL    cw_word
                CMP     @SP, CW_TOP
                MOVE    R1, CW_POP1
        ?Z      MOVE    @SP, CW_R1
        ?Z      CALL    cp_put
                CALL    cw_count
                MOVE    R2, CW_R2
                POP     R1
                POP     R3
                RET
; cw_check: the code that leaves the words when the condition of the jump
; R1 is true. When X ends here, it is an error, the template R2, but not
; in the limit of a FOR, nor with a ) or a comma next, as more may come.
; cw_count: the same for a count in the code's R2, with N when it is below
; 0. cw_slow: the jump R1 to the code on the FPU, which drops first what
; waits on the code's stack. Use R1-R3.
cw_count
                MOVE    R1, CT_JN
                MOVE    R2, CT_NEG
cw_check
                MOVE    R3, @V_CPSP
                CMP     @CPS_OVER[R3], CT_OVER
        ?!Z     JMP     cw_slow
                MOVE    R3, @R8
                CMP     R3, T_RPAR
        ?!Z     CMP     R3, T_COMMA
        ?!Z     SHR     R3, R3, 24
        ?!Z     CMP     R3, K_OP
        ?!Z     JMP     cp_code
cw_slow
                MOVE    R3, @V_CPSP
                TST     @CPS_PEND[R3]
        ?Z      JMP     cp_jump
                PUSH    R1
                AND     R1, R1, 0xF0000000
                OR      R1, R1, CW_DROP
                ADD     R1, R1, @CPS_PEND[R3]
                CALL    cp_put
                POP     R1
                JMP     cp_jump
; cw_bin: the code of the operand at R8, with the operators of precedence
; R9 and more, and of the instruction R5, OP R1, a, b, of the operand R2
; and R4 and of it, which leaves R1 the operand.
cw_bin
                CALL    cw_rhs
                CALL    cw_emit
                MOVE    R2, CW_R1
                RET
; cw_emit: the instruction R5, OP R1, a, b, with a the operand R1 and R3
; and b the operand R2 and R4. cw_store: MOVE a, b. cw_word: the constant
; R3 of the operand of the field R1, if it has one. Use R1-R4.
cw_emit
                XOR     R1, R1, 0x30
                XOR     R2, R2, 0x30
                PUSH    R4
                PUSH    R2
                PUSH    R3
                PUSH    R1
                SHL     R1, R1, 7
                OR      R1, R1, R2
                OR      R1, R1, R5
cw_words
                CALL    cp_put
                POP     R1
                POP     R3
                CALL    cw_word
                POP     R1
                POP     R3
cw_word
                AND     R1, R1, 0x30
                CMP     R1, 0x30
        ?!Z     RET
                MOVE    R1, R3
                JMP     cp_put
cw_store
                XOR     R1, R1, 0x30
                XOR     R2, R2, 0x30
                PUSH    R4
                PUSH    R2
                PUSH    R3
                PUSH    R1
                SHL     R1, R1, 14
                SHL     R2, R2, 7
                OR      R1, R1, R2
                JMP     cw_words
; cw_tor1: the operand R2 and R4 into the code's R1, and R2 that. cw_push:
; the word at the address or in the register R4 onto the FPU's stack. Use
; R1-R4.
cw_tor1
                MOVE    R1, CW_R1
                CMP     R2, R1
        ?!Z     CALL    cw_store
                MOVE    R2, CW_R1
                RET
cw_push
                CALL    cp_vcode
                MOVE    R1, CW_VAR
                MOVE    R3, FPU_X_W
                JMP     cw_store
; cw_rhs: the code of the operand at R8, with the operators of precedence R9
; and more, which is R2 and R4 then, with R1 and R3 the one before it, which
; was R2 and R4. When the code of the new one is more than that of an
; element in the code's R2, the one before it waits on the code's stack, if
; it may not stay: CW_TOP. Keeps R5. Uses R1-R4 and R9.
cw_rhs
                PUSH    R5
                PUSH    R4
                PUSH    R2
                PUSH    R8
                PUSH    R10
                PUSH    R9
                SHR     R1, @R8, 24
                CMP     R1, K_ARR       ; whose code needs R1, or R2
                MOVE    R1, cp_atom
        ?Z      MOVE    R1, cp_cell2
                CALL    R1
        ?!Z     JMP     :+
                SHR     R1, @R8, 16
                SUB     R1, R1, K_OP*0x100
                SUB     R1, R1, @SP     ; the precedence over R9, or below 0
                CMP     R1, 0x80
        ?C      JMP     :+              ; an operator that binds more
                ADD     SP, SP, 3
                POP     R1
                POP     R3
                POP     R5
                RET
:
                POP     R9
                POP     R10
                POP     R8
                MOVE    R1, R10
                CALL    cp_since
                MOVE    R2, @SP
                MOVE    R3, @1[SP]
                AND[M]  R1, R2, 0x0F    ; R1 is the register of an element, or XORed,
        ?Z      CMP     R3, MPU_SHI     ; and the product goes with the next one
        ?Z      JMP     :+
                CMP     R1, 1
        ?!Z     JMP     :++             ; it stays what it is
:
                XOR     R1, R2, 0x30
                PUSH    R1
                SHL     R1, R1, 7
                OR      R1, R1, CW_PUSH
                CALL    cp_put
                POP     R1
                CALL    cw_word
                MOVE    @SP, CW_TOP
                MOVE    R3, @V_CPSP
                ADD     @CPS_PEND[R3], @CPS_PEND[R3], 1
:
                CALL    cw_ops
                POP     R1
                POP     R3
                POP     R5
                CMP     R1, CW_TOP
        ?!Z     RET
                PUSH    R4
                MOVE    R4, @V_CPSP
                DEC     @CPS_PEND[R4], @CPS_PEND[R4]
                POP     R4
                RET
; cw_prim: the code of one operand
cw_prim
                MOVE    R1, @R8
                CMP     R1, T_LPAR
        ?Z      JMP     cw_paren
                MOVE    R9, PREC_NOT
                CMP     R1, K_NOT*K+FPU_NOT
        ?Z      JMP     cw_not
                MOVE    R5, 0x00604000  ; ADD R1, a, b
                CMP     R1, T_WADD
        ?!Z     MOVE    R5, 0x09C04000  ; ROR R1, a, b
        ?!Z     CMP     R1, T_ROR
        ?!Z     CMP     R1, T_MULH
        ?!Z     CMP     R1, T_SAR
        ?Z      JMP     cw_two
                CMP     R1, T_MINUS
        ?!Z     JMP     :+
                SHR     R2, @1[R8], 24
                CMP     R2, K_SMALL
        ?!Z     JMP     cw_neg          ; not a constant
:
                CMP     R1, T_PEEK
        ?Z      JMP     cw_peek
                CALL    cp_atom
        ?Z      RET
                JMP     cw_fail
; PEEK of a constant address in the I/O page. The code reads it here, so
; that the reads are in the order of the text, and once: some registers
; change as they are read, so cw_expr makes no second code of such an X.
cw_peek
                CMP     @1[R8], T_LPAR
        ?!Z     JMP     cw_fail
                ADD     R8, R8, 2
                MOVE    R3, T_RPAR
                CALL    cp_io
        ?!Z     JMP     cw_fail
                MOVE    @V_CPIO, R10
                MOVE    R2, CW_VAR
                JMP     cw_tor1
cw_paren
                MOVE    R8++, R8
                CALL    cw_ops0
                JMP     cw_rpar
cw_not
                MOVE    R8++, R8
                CALL    cw_ops
                MOVE    R5, CW_NOT
cw_one                                  ; OP R1, a: the operand R2 and R4 is b, which a 0 is
                MOVE    R1, R2
                MOVE    R3, R4
                MOVE    R2, 0x30        ; R0
                CALL    cw_emit
                MOVE    R2, CW_R1
                RET
cw_neg
                MOVE    R8++, R8
                MOVE    R9, PREC_SIGN
                CALL    cw_ops
                MOVE    R5, CW_NEG
                MOVE    R1, 0x30
                CALL    cw_emit
                MOVE    R1, CT_JV       ; what takes it may fit again
                CALL    cw_slow
                MOVE    R2, CW_R1
                RET
cw_two
                PUSH    R1
                PUSH    R5
                ADD     R8, R8, 2
                CMP     @-1[R8], T_LPAR
        ?!Z     JMP     cw_fail
                CALL    cw_ops0
                CMP     @R8++, T_COMMA
        ?!Z     JMP     cw_fail
                POP     R5
                SHR     R1, @R8, 24
                CMP     R1, K_SMALL
        ?Z      CMP     @1[R8], T_RPAR
        ?Z      OR      @SP, @SP, 0x80000000  ; a constant count
                CLR     R9
                CALL    cw_rhs
                CMP     @R8++, T_RPAR
        ?!Z     JMP     cw_fail
                POP     R9
                CMP     R9, T_MULH
        ?Z      JMP     cw_mulh
                CMP     R9, T_MULH+0x80000000
        ?Z      JMP     cw_mulh
                CMP     R9, T_SAR+0x80000000
        ?Z      JMP     cw_sar
                CMP     R9, T_SAR
        ?!Z     JMP     :+
                CALL    cw_cnt
                JMP     cw_sar
:
                CALL    cw_emit
                MOVE    R2, CW_R1
                RET
; The product, which stays where it is until the next one: an operand that
; is a product itself is read before A or B changes
cw_mulh
                PUSH    R4
                PUSH    R2
                CMP     R2, CW_VAR
        ?Z      CMP     R4, MPU_SHI
        ?Z      JMP     :+
                MOVE    R2, R1
                MOVE    R4, R3
                MOVE    R3, MPU_A
                MOVE    R1, CW_VAR
                CALL    cw_store
                POP     R2
                POP     R4
                MOVE    R3, MPU_B
                JMP     :++
:
                PUSH    R3
                PUSH    R1
                MOVE    R3, MPU_B
                MOVE    R1, CW_VAR
                CALL    cw_store
                POP     R2
                POP     R4
                ADD     SP, SP, 2
                MOVE    R3, MPU_A
:
                MOVE    R1, CW_VAR
                CALL    cw_store
                MOVE    R2, CW_VAR
                MOVE    R4, MPU_SHI
                RET
; The sign of the number goes in at the left, so the code reads it twice
cw_sar
                CMP     R1, CW_TOP
        ?!Z     JMP     :+
                MOVE    R1, CW_POP1
                CALL    cp_put
                MOVE    R1, CW_R1
:
                PUSH    R4
                PUSH    R2
                PUSH    R3
                PUSH    R1
                MOVE    R5, CW_SAR1
                CLR     R2
                ONE     R4
                CALL    cw_emit
                POP     R1
                POP     R3
                POP     R2
                POP     R4
                MOVE    R5, CW_SAR2
                CALL    cw_emit
                MOVE    R2, CW_R1
                RET
cw_rpar
                CMP     @R8++, T_RPAR
        ?Z      RET
                JMP     cw_fail
; cp_wop: V += X and V -= X, R5, of the variable of the token R1 with X a
; word, and Z; or not Z, and no code. Keeps R5 then. Uses R1-R5 and R9.
cp_wop
                TST     @V_CPW
        ?Z      JMP     ca_none
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     RET
                PUSH    R8
                PUSH    R10
                PUSH    R5
                PUSH    R1
                CALL    cp_entry
                CALL    cp_cell
        ?Z      JMP     :+
                CALL    cp_wsrc
                CALL    cp_vcode
                MOVE    R5, CW_SUM
                CMP     @1[SP], T_ADDEQ
        ?!Z     MOVE    R5, CW_DIFF
                CALL    cp_second
        ?!Z     JMP     :+
                MOVE    R2, CT_OVER
                CALL    cp_code
                MOVE    R2, CW_R1
                POP     R1
                POP     R5
                CALL    cp_wvar
                JMP     cw_done
:
                POP     R1
                POP     R5
                JMP     cw_undo
; cp_wcmp: the code of the comparison of two words at R8, with no
; operator after it, and Z, and R1 what to XOR into a jump with ?Z or
; ?!Z, which FPU_ZERO has made for an X of 0; or not Z, and no code.
; Uses R1-R5 and R9.
cp_wcmp
                TST     @V_CPW
        ?Z      JMP     ca_none
                PUSH    R8
                PUSH    R10
                CALL    cp_atom
        ?!Z     JMP     cw_undo
                MOVE    R1, @R8++
                AND     R3, R1, 0xFFFFF8FF
                CMP     R3, T_EQ-0x200
        ?!Z     JMP     cw_undo
                SHR     R1, R1, 8
                AND     R1, R1, 7
                MOVE    R3, @CW_RELS-1[R1]
                SHL     R5, R3, 31      ; B first
                OR      R5, R5, CW_CMP
                PUSH    R3
                CALL    cp_second
                POP     R5
        ?!Z     JMP     cw_undo
                AND     R5, R5, 0xF0000000
                MOVE    R2, CT_SIGN
                AND[M]  R0, R5, 0x70000000
        ?!Z     CALL    cp_code
                MOVE    R1, R5
                JMP     cw_done
CW_RELS                                 ; by the FPU's CMP, from 1: 1 below, 2 equal, 4 above
                .DAT    0x70000000, 0, 0xF0000001, 0x70000001, 0x80000000, 0xF0000000

; IF X THEN statements [ELSE statements], on one line, or a block. The
; two words on the stack are the jumps to the ELSE and to the end.
cp_if
                PUSH    R0              ; where the statements start
                PUSH    R6
                PUSH    R0
                PUSH    R0
                MOVE    R3++, SP
                MOVE    R1, CT_JNZ
                CALL    cp_test
                MOVE    @3[SP], R10
                MOVE    R1, @R8++
                CMP     R1, T_BTHEN
        ?Z      JMP     cp_block
                CMP     R1, T_THEN
        ?Z      JMP     :+
                AND     R1, R1, 0xFFFFFF00
                CMP     R1, K_KW*K+I_GOTO*0x100
        ?!Z     JMP     err_compile
:
                OR      R6, R6, CP_IN+CP_LINE
                CALL    cp_stmts
                CMP     R1, T_ELSE
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    cp_else
                CALL    cp_stmts
                CMP     R1, T_ELSE      ; of an IF before this one
:
        ?!Z     TST     R1
        ?!Z     JMP     err_compile     ; LOOP or NEXT
cp_fi
                MOVE    R3++, SP
                CALL    cp_land
                MOVE    R3, SP
                CALL    cp_land
                ADD     SP, SP, 2
                POP     R6
                POP     R1
                CALL    cp_since
                JMP     cp_end
cp_block
                AND[M]  R0, R6, CP_LINE
        ?!Z     JMP     err_compile
                MOVE    R8++, R8        ; the word of the ELSE's line
                OR      R6, R6, CP_IN
                CALL    cp_lines
                CMP     R1, T_BELSE
        ?!Z     JMP     :+
                CALL    cp_else
                CLR     R12
                ADD     R8, R8, 2
                SHR     R1, @R8, 24
                CMP     R1, K_LINE
        ?Z      JMP     err_compile     ; ELSE N, which does not run
                CALL    cp_lines
:
                CMP     R1, K_KW*K+I_ENDIF*0x100
        ?!Z     JMP     err_endif
                SUB     R1, R8, 2
                CMP     R1, @V_CUR      ; which an IF finds at a line's start alone
        ?!Z     JMP     err_compile
                MOVE    R8++, R8
                CLR     R12
                JMP     cp_fi
; cp_else: the jump over the ELSE, and the ELSE's start, with the two
; words of cp_if above the return address
cp_else
                MOVE    R1, CT_JMP
                MOVE    R3++, SP
                CALL    cp_jump
                MOVE    R1, @4[SP]
                CALL    cp_since
                ADD     R3, SP, 2
                JMP     cp_land

; DO [WHILE X | UNTIL X], the statements up to its LOOP, and LOOP [WHILE
; X | UNTIL X]
cp_do
                PUSH    R7
                PUSH    R6
                PUSH    R8
                PUSH    R0              ; the jumps out of it
                MOVE    R7, SP
                PUSH    R10             ; where the LOOP goes back to
                OR      R6, R6, CP_IN
                CLR     R12
                CALL    cp_clear
                SHL     @V_CPWT, @V_CPWT, 3
                CALL    cp_while
                CALL    cp_lines
                CMP     R1, K_KW*K+I_LOOP*0x100
        ?Z      JMP     :+
                AND[M]  R0, R6, CP_LINE
        ?!Z     JMP     err_compile     ; on a line after an IF's
                JMP     err_noloop
:
                MOVE    R8++, R8
                CALL    cp_while
                POP     R4
                CALL    cp_poll
                MOVE    R3, SP
                CALL    cp_land
                CALL    cp_clear
                SHR     @V_CPWT, @V_CPWT, 3
                ADD     SP, SP, 2
                POP     R6
                POP     R7
                CLR     R12
                JMP     cp_end

; EXIT, out of the DO that it is in, and the FORs in that
cp_exit
                CALL    cp_loop
                CALL    cp_turn
                CALL    cp_jump
                JMP     cp_end
; cp_turn: R1 the jump out. When it is all that IF X THEN has, the IF's
; jump over it goes, and it is that jump with the other condition: then
; a round of a loop that stays in it jumps nowhere. The word of cp_if that
; has the IF's jump is above this return address and that of cp_stmts. In
; a DO or a FOR there is another word, which is not R10 - 1. Uses R2.
cp_turn
                MOVE    R1, CT_JMP
                AND[M]  R0, R6, CP_LINE
        ?Z      RET
                TST     @R8
        ?!Z     RET
                SUB     R2, R10, 1
                CMP     R2, @3[SP]
        ?!Z     RET
                CLR     @3[SP]
                SUB     R10, R10, 2
                XOR     R1, @R10, 0x80000000
                RET
; cp_loop: R3 the DO that an EXIT leaves
cp_loop
                MOVE    R3, R7
:
                TST     R3
        ?Z      JMP     err_compile     ; in no DO
                TST     @R3
        ?!N     RET
                MOVE    R3, @3[R3]
                JMP     :-

; FOR V = X TO Y [STEP Z], the statements up to its NEXT, and NEXT [V],
; or the NEXT, or the comma, of the loop in it. A FOR in one of the same
; variable does not compile, as it ends that one.
cp_for
                CALL    cp_setline
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     JMP     err_compile
                CMP     @R8++, T_EQ
        ?!Z     JMP     err_compile
                OR      R1, R1, 0x80000000
                MOVE    R3, R7
:
                TST     R3
        ?Z      JMP     :+
                TST     @R3
        ?!N     JMP     :+              ; a DO
                CMP     R1, @R3
        ?Z      JMP     err_compile
                MOVE    R3, @3[R3]
                JMP     :-
:
                PUSH    R7
                PUSH    R6
                PUSH    R8
                PUSH    R1
                CALL    cp_assign
                CMP     @R8++, T_TO
        ?!Z     JMP     err_compile
                CALL    cp_wfor
        ?Z      JMP     cp_body
                CALL    cp_expr0
                CALL    cp_flags
                CMP     @R8, T_STEP
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    cp_expr0
                CALL    cp_flags
                JMP     :++
:
                ONE     R4
                CALL    cp_push
:
                CALL    at_end
        ?!Z     JMP     err_compile
                MOVE    R7, SP
                OR      R6, R6, CP_IN
                ADD     R4, R10, CT_UNDEF-CT_FOR-1  ; after the template's words
                PUSH    R4              ; the words that it keeps
                MOVE    R2, CT_FOR
                CALL    cp_code
                ADD     R10, R10, FOR_KEPT
cp_body
                CLR     R12
                CALL    cp_clear
                SHL     @V_CPWT, @V_CPWT, 3
                CALL    cp_lines
                CMP     R1, K_KW*K+I_NEXT*0x100
        ?!Z     JMP     err_compile
                CALL    cp_setline
                MOVE    R1, @R8++       ; NEXT or a comma
                SHR     R2, @R8, 24
                CMP     R2, K_VAR
        ?!Z     JMP     :+
                OR      R2, @R8++, 0x80000000
                CMP     R2, @R7
        ?!Z     JMP     err_compile
                JMP     :++
:
                CMP     R1, T_COMMA
        ?Z      JMP     err_compile
                AND[M]  R0, @2[R7], CP_LEFT
        ?!Z     JMP     err_compile
:
                MOVE    R1, @R7
                CALL    cp_entry
                CALL    cp_cell
        ?!Z     JMP     cp_wnext
                MOVE    R2, CT_VAR
                CALL    cp_code
                PUSH    R4
                MOVE    R4, @1[SP]
                MOVE    R2, CT_STEP
                CALL    cp_code
                POP     R4
                CALL    cp_flags
                CALL    cp_whole
                MOVE    R2, CT_KEEP
                CALL    cp_code
cp_fend
                POP     R4
                MOVE    R2, CT_NEXT
                CALL    cp_code
                MOVE    R1, CW_SKIP+0xB0000000  ; with ?!Z
                CALL    cp_tail
cp_fdone
                SHR     @V_CPWT, @V_CPWT, 3
                ADD     SP, SP, 2
                AND     R6, @SP++, CP_LEFT-1
                POP     R7
                MOVE    R1, K_KW*K+I_NEXT*0x100
                CMP     @R8, T_COMMA
        ?Z      RET                     ; that of the loop around it
                JMP     cp_end

; cp_wnext: the NEXT of a variable with a word, the entry R4 and the word
; R2: with the limit and the step as words, when cp_wfor made them so, or
; else as doubles
cp_wnext
                PUSH    R4
                MOVE    R4, R2
                AND[M]  R0, @2[R7], CP_WFOR
        ?Z      JMP     :+
                CALL    cp_vcode
                MOVE    R1, R2
                MOVE    R3, R4
                MOVE    R4, @1[SP]
                MOVE    R4++, R4        ; the step, where a variable's is,
                MOVE    R2, CW_VAR
                AND[M]  R0, @2[R7], CP_VSTEP
        ?Z      CLR     R2              ; or the constant itself
                TST     R11
        ?!N     CLR     R4              ; which is not there yet
        ?N      AND[M]  R0, @2[R7], CP_VSTEP
        ?Z      MOVE    R4, @R4
                MOVE    R5, CW_SUM
                CALL    cw_emit
                MOVE    R2, CT_OVER
                CALL    cp_code
                MOVE    R2, CW_R1
                POP     R4
                CALL    cp_wput
                POP     R4
                MOVE    R2, CT_WUP
                AND[M]  R0, @2[R7], CP_DOWN
        ?!Z     MOVE    R2, CT_WDOWN
                AND[M]  R0, @2[R7], CP_VSTEP
        ?!Z     MOVE    R2, CT_WVUP
                CALL    cp_code
                MOVE    R2, CT_SIGN
                CALL    cp_code
                MOVE    R1, CW_SKIP+0x40000000  ; with ?N
                CALL    cp_tail
                JMP     cp_fdone
:
                CALL    cw_push
                MOVE    R4, @1[SP]
                MOVE    R2, CT_STEP
                CALL    cp_code
                CALL    cp_flags
                MOVE    R2, CT_FITS
                CALL    cp_code
                POP     R4
                MOVE    R2, CW_R1
                CALL    cp_wput
                MOVE    R2, CT_PUSHW
                CALL    cp_code
                JMP     cp_fend

; cp_tail: the end of a NEXT, of the FOR whose words are at R4: the
; instruction R1, which passes over the rest, and cp_poll, back to the
; loop's body. cp_poll: the jump back to R4, and every V_POLL of them
; poll_tick first, whose RET is the jump, or w_poll, with V_CUR the line,
; as the code of words does not write it (cp_setline). Use R1-R4.
cp_tail
                CALL    cp_put
                MOVE    R1, CT_LEND-CT_LOOP
                TST     @V_CPW
        ?!Z     MOVE    R1, CT_WLEND-CT_WLOOP+2  ; 3 of cp_imm, less the 0 between
                CALL    cp_put
                ADD     R4, R4, FOR_KEPT
cp_poll
                MOVE    R2, CT_LOOP
                TST     @V_CPW
        ?Z      JMP     cp_code
                MOVE    R2, CT_WLOOP
                CALL    cp_code
                PUSH    R4
                MOVE[M] R4, R12
        ?Z      MOVE    R4, @V_CUR
                MOVE    R2, V_CUR
                CALL    cp_imm
                POP     R4
                MOVE    R2, CT_WPOLL
                JMP     cp_code

; cp_wfor: the limit at R8 and the STEP of a FOR whose variable has a
; word, its token on the stack, when the limit is a word and the step a
; whole constant or a variable with a word: Z, with the address of the
; two pushed under the return address and the loop in R7, as cp_for has
; them; or not Z, and no code. A variable's step is read once, as the
; FOR reads it, and its sign is not known here, so the FOR keeps it in
; every bit of a word, and the limit XORed with that: NOT turns the
; order, and NEXT compares as for a step above 0 (CT_WMASK, CT_WVUP).
; Uses R1-R5 and R9.
cp_wfor
                MOVE    R1, @1[SP]
                CALL    cp_entry
                CALL    cp_cell
        ?Z      JMP     ca_none
                PUSH    R8
                PUSH    R10
                CALL    cp_wlimit
        ?!Z     JMP     cw_undo
                CALL    cw_tor1
                ONE     R4
                CLR     R2
                CMP     @R8, T_STEP
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    cp_atom
        ?!Z     JMP     cw_undo
:
                CMP     R2, CW_CELL
        ?Z      JMP     cw_undo         ; an element in R1, which has the limit
                CALL    at_end
        ?!Z     JMP     cw_undo
                ADD     SP, SP, 2
                MOVE    R5, R4          ; the step, or the address of its word
                POP     R9
                MOVE    R7, SP
                MOVE    R1, CP_WFOR+CP_VSTEP
                TST     R2
        ?!Z     JMP     :+              ; a variable's
                MOVE    R1, CP_WFOR
                TST     R5
        ?N      OR      R1, R1, CP_DOWN
:
                OR      @2[R7], @2[R7], R1
                OR      R6, R6, CP_IN
                AND[M]  R0, R1, CP_VSTEP
        ?Z      JMP     :+
                MOVE    R1, CW_R2       ; the step in the code's R2
                MOVE    R4, R5
                CALL    cw_store
                ADD     R4, R10, CT_WMEND-CT_WMASK  ; after the template's words
                MOVE    R2, CT_WMASK
                CLR     R5              ; which the code writes
                JMP     :++
:
                ADD     R4, R10, 3      ; after the template's words
                MOVE    R2, CT_WFOR
:
                PUSH    R4
                PUSH    R9
                CALL    cp_code
                CLR     R1
                CALL    cp_put          ; the limit
                MOVE    R1, R5
                CALL    cp_put          ; the step
                ADD     R10, R10, FOR_KEPT-2
                CMP     R0, R0
                RET

; GOTO N, and THEN N, ELSE N, and IF X GOTO N, with R8 at the line
cp_goto
                SHR     R2, @R8, 24
                CMP     R2, K_LINE
        ?!Z     JMP     err_compile
                CALL    cp_setline      ; for the break key
                AND     R3, @R8, 0xFFFFFF
                ADD     R8, R8, 2
                CALL    find_line
        ?!Z     JMP     err_compile
                ONE     @V_CPGO
                MOVE    R4, R1
                CMP     @V_CPLL, R4
        ?!C     JMP     err_compile     ; back to a LOCAL
                CLR     R5
                CMP     @V_CUR, R4
        ?!C     ONE     R5              ; back, with a poll
                TST     R11
        ?!N     JMP     :++++           ; the table is not whole yet
                MOVE    R3, @V_AEND
:
                MOVE[M] R1, @R3
        ?Z      JMP     err_compile     ; no line of the function
                ADD     R3, R3, 3
                CMP     R1, R4
        ?!Z     JMP     :-
                ADD     R4, R11, @-2[R3]
                AND     R4, R4, 0x7FFFFFFF
                MOVE[M] R2, @-1[R3]     ; the line's loop
        ?Z      JMP     :+++
                CLR     R1
                MOVE    R3, R7
:
                TST     R3
        ?Z      JMP     err_compile     ; the GOTO is not in it
                CMP     R2, @1[R3]
        ?Z      JMP     :+
                TST     @R3
        ?!N     JMP     err_compile     ; out of a DO, in another loop
                MOVE    R1, CP_LEFT
                MOVE    R3, @3[R3]
                JMP     :-
:
                TST     @R3
        ?N      OR      @2[R3], @2[R3], R1
:
                TST     R5
        ?Z      JMP     :+
                CALL    cp_poll
                JMP     cp_end
:
                CALL    cp_turn
                CALL    cp_put
                MOVE    R1, R4
                CALL    cp_put
                JMP     cp_end

; cp_io: R4 the constant at R8, before the token R3, and R8 after that, and
; Z, when it is an address in the I/O page; or not Z, and R8 as it was. No
; variable is there, so PEEK and POKE of it leave the variables words. Not
; so for the registers of the FPU and the math unit, as the code of words
; does not use them where that of doubles does. Uses R2.
IO_PAGE         .EQU    0xFFFFFF00
IO_MPU          .EQU    0x20            ; bits 7..5 of the math unit's addresses
IO_FPU          .EQU    0xFFFFFF88      ; 8 words
cp_io
                SHR     R2, @R8, 24
                CMP     R2, K_HEX       ; no other word is one, as 4294967050 is too large
        ?Z      CMP     @2[R8], R3
        ?!Z     RET
                MOVE    R4, @1[R8]
                CMP     R4, IO_PAGE
        ?C      JMP     ca_none
                AND     R2, R4, 0xE0
                CMP     R2, IO_MPU
        ?Z      JMP     ca_none
                SUB     R2, R4, IO_FPU
                CMP     R2, 8
        ?C      JMP     ca_none
                ADD     R8, R8, 3
                CMP     R0, R0
                RET

; POKE A, X
cp_poke
                MOVE    R3, T_COMMA
                CALL    cp_io
        ?!Z     JMP     :++
                PUSH    R4
                CALL    cp_setline
                CALL    cp_wexpr
        ?Z      JMP     :+
                CALL    cp_expr0
                CALL    cp_flags
                MOVE    R2, CT_FITS
                CALL    cp_code
                MOVE    R2, CW_R1
:
                POP     R3
                MOVE    R1, CW_VAR
                CALL    cw_store
                JMP     cp_end
:
                OR      @V_CPF, @V_CPF, CPF_MEM
                CALL    cp_setline
                CALL    cp_expr0
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_compile
                MOVE    R2, CT_ADDR
                CALL    cp_code
                CALL    cp_expr0
                MOVE    R2, CT_POKE
                CALL    cp_code
                JMP     cp_end

; cp_while: the WHILE X or the UNTIL X at R8, if any: out of the DO when X
; is 0, or is not
cp_while
                MOVE    R2, @R8
                MOVE    R1, CT_JNZ
                CMP     R2, T_WHILE
        ?Z      JMP     :+
                MOVE    R1, CT_JZ
                CMP     R2, T_UNTIL
        ?!Z     JMP     :++
:
                MOVE    R8++, R8
                MOVE    R3, R7
                CALL    cp_test
:
                CALL    at_end
        ?!Z     JMP     err_compile
                RET

; cp_test: the X at R8, and the jump R1, CT_JNZ's when X is 0 or CT_JZ's
; when it is not, for cp_land of the word at R3. Uses R1-R5 and R9.
cp_test
                PUSH    R1
                PUSH    R3
                CALL    cp_setline
                CALL    cp_wcmp
        ?Z      JMP     :+
                CALL    cp_expr0
                MOVE    R2, CT_TEST
                CALL    cp_code
                CLR     R1
:
                POP     R3
                XOR     R1, R1, @SP++
; cp_jump: the jump R1 to where cp_land comes with the word at R3. Those
; that wait are a chain: the word has the address of the last one's
; target, which has that of the one before it, or 0. Uses R1.
cp_jump
                CALL    cp_put
                MOVE    R1, @R3
                MOVE    @R3, R10
                JMP     cp_put
; cp_land: the jumps of the word at R3 come here, and the word is 0. Uses
; R1 and R2.
cp_land
                MOVE    R1, @R3
                CLR     @R3
                TST     R11
        ?!N     RET
:
                TST     R1
        ?Z      RET
                MOVE    R2, @R1
                MOVE    @R1, R10
                MOVE    R1, R2
                JMP     :-

; cp_setline: V_CUR the line, unless it has it. The code of words does not
; write it, which would take a cycle for each line: a table after the words
; has where the code of each line starts, and the line, and the code's jumps
; to an error are calls, whose return address tells ce_go the line.
; cp_needline: V_CUR the line in the code of words too, before a call of a
; routine that may raise an error itself, unless it is known to have it, as
; for cp_check. Uses R1, and cp_setline R2 and R4.
cp_setline
                MOVE    R4, @V_CUR
                CMP     R4, R12
        ?Z      RET
                MOVE    R12, R4
                MOVE    R2, V_CUR
                TST     @V_CPW
        ?Z      JMP     cp_imm
                MOVE    R1, @V_CPLT
                ADD     @V_CPLT, R1, 2
                TST     R11
        ?!N     RET
                MOVE    @R1, R10
                MOVE    @1[R1], R4
                RET
cp_needline
                TST     @V_CPW
        ?Z      RET
                TST     @V_CPNF
        ?!Z     JMP     :+              ; the words' code may not have written it
                TST     @V_CPNA
        ?Z      JMP     cn_new
                CMP     @V_CPNL, @V_CUR
        ?Z      RET
cn_new
                MOVE    @V_CPNL, @V_CUR
                MOVE    @V_CPNA, R10
:
                PUSH    R2
                PUSH    R4
                MOVE    R2, V_CUR
                MOVE    R4, @V_CUR
                CALL    cp_imm
                POP     R4
                POP     R2
                RET

; cp_flags: the FPU's flags checked. Uses R1-R3.
cp_flags
                MOVE    R2, CT_FLAGS
                JMP     cp_code

; cp_expr: the code of an expression, as expr evaluates it: an operand,
; then the operators of precedence R9 and more; cp_expr0: any of them.
; Uses R1-R5 and R9.
cp_expr0
                CLR     R9
cp_expr
                CMP     SP, @V_ELIM
        ?C      JMP     err_complex
                PUSH    R9
                CALL    cp_prim
cp_op
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_OP
        ?!Z     JMP     :++
                SHR     R3, R1, 16
                AND     R3, R3, 0x7F
                CMP     R3, @SP
        ?C      JMP     :++             ; it binds less
                MOVE    R8++, R8
                PUSH    R1
                MOVE    R9++, R3
                CALL    cp_expr
                POP     R5
                AND[M]  R0, R5, P_DIVIDES
        ?Z      JMP     :+
                MOVE    R2, CT_DIV
                CALL    cp_code
:
                CALL    cp_cmd
                JMP     cp_op
:
                POP     R9
                RET

; cp_prim: the code of an operand, by the kind of its token, as primary
; evaluates it
cp_prim
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?Z      JMP     cp_elem
                CMP     R2, K_NOT+1
        ?!C     JMP     err_compile
                JMP     @CP_PRIMS[R2]
CP_PRIMS
                .DAT    err_compile, cp_small, cp_word, cp_word, cp_num, err_compile
                .DAT    cp_var, cp_sign, cp_paren, cp_fn, cp_not
cp_small
                AND     R4, R1, 0xFFFFFF
                JMP     cp_push
cp_word
                MOVE    R4, @R8++
cp_push
                MOVE    R2, FPU_X_W
                JMP     cp_imm
cp_num
                MOVE    R4, @R8++
                MOVE    R2, FPU_X_LO
                CALL    cp_imm
                MOVE    R4, @R8
                ADD     R8, R8, 3
                MOVE    R2, FPU_X_HI
                JMP     cp_imm
; An element: its address, and its value
cp_elem
                PUSH    R1
                PUSH    R6
                OR      R6, R6, CP_PEND
                CALL    cp_sub
                POP     R6
                POP     R1
; cp_var: the value of the variable of the token R1, or that of the
; element whose address the code has in R1
cp_var
                CALL    cp_entry
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?!Z     JMP     :+
                MOVE    R1, CT_DOUBLE
                AND[M]  R0, @2[R4], WHOLE
        ?!Z     MOVE    R1, CT_WORD
                CALL    cp_base
                MOVE    R2, R1
                JMP     cp_code
:
                CALL    cp_cell
        ?!Z     JMP     :+
                CALL    cp_sure
                MOVE    R2, CT_VAR      ; assigned, and it stays so
        ?Z      MOVE    R2, CT_UNDEF
                JMP     cp_code
:
                CALL    cp_wsrc
                JMP     cw_push
cp_sign
                CMP     R1, T_MINUS
        ?!Z     CMP     R1, T_PLUS
        ?!Z     JMP     err_compile
                PUSH    R1
                MOVE    R9, PREC_SIGN
                CALL    cp_expr
                POP     R1
                CMP     R1, T_MINUS
        ?!Z     RET
                MOVE    R5, FPU_NEG
                JMP     cp_cmd
cp_not
                MOVE    R9, PREC_NOT
                CALL    cp_expr
                MOVE    R5, FPU_NOT
                JMP     cp_cmd
cp_paren
                CMP     R1, T_LPAR
        ?!Z     JMP     err_compile
                CALL    cp_expr0
cp_rpar
                CMP     @R8++, T_RPAR
        ?Z      RET
err_compile
                MOVE    R1, S_NOCOMP
                JMP     err

; cp_sub: the code of the subscripts at R8 of the array of the token R1,
; which leaves in R1 what cp_base's constant makes the element's address:
; for an array that has its DIM its words before the element, and else
; the address, with WORD_CELL for an array with %. An array that has no
; DIM yet is tested for one first, as arr_elem does. R4 is the entry
; then. Uses R1-R5 and R9.
cp_sub
                CALL    cp_entry
                MOVE    R2, CT_NODIM
                CMP     @1[R4], 0xFFFFFFFF
        ?Z      CALL    cp_code
                PUSH    R4
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_compile
                CALL    cp_index
                CMP     @R8, T_COMMA
        ?Z      JMP     cs_two
                CALL    cp_data
        ?!Z     TST     @1[R3]          ; of two dimensions, an error
        ?!Z     JMP     cs_line
                CMP     @1[R4], 0xFFFFFFFF
        ?Z      JMP     cs_line
                CALL    cp_bound
cs_fixed
                MOVE    R4, @SP
                AND[M]  R0, @2[R4], WHOLE
                MOVE    R2, CT_TWICE    ; two words for a double
        ?Z      JMP     cs_call
                POP     R4
                JMP     cp_rpar
cs_two
                MOVE    R8++, R8
                CALL    cp_data
        ?!Z     TST     @1[R3]
        ?Z      JMP     :+              ; not made, or of one dimension
                CALL    cp_bound
                MOVE    R4, @SP
                CALL    cp_data
                MOVE    R4, @1[R3]
                MOVE    R2, CT_RMUL
                CALL    cp_code
                MOVE    R4, @SP
                CALL    cp_index
                CALL    cp_data
                MOVE    R3++, R3        ; the second size
                CALL    cp_bound
                MOVE    R2, CT_RADD
                CALL    cp_code
                JMP     cs_fixed
:
                ADD     R2, R2, CT_ROW-CT_ONE
                CALL    cp_needline
                CALL    cp_code
                CALL    cp_index
                ADD     R2, R2, CT_COL-CT_ONE
cs_line
                CALL    cp_needline
cs_call
                CALL    cp_code
                POP     R4
                JMP     cp_rpar
; cp_bound: the code that checks the subscript of the template R2, CT_ONE
; on the FPU or CT_WONE in R1, with the size at R3, and leaves it in R1.
; Uses R1-R4.
cp_bound
                MOVE    R4, @R3
                CMP     R2, CT_ONE
        ?!Z     JMP     :+
                CALL    cp_needline     ; for flag_word
                MOVE    R2, CT_INDEX
                CALL    cp_code
:
                MOVE    R2, CT_BOUND
                JMP     cp_code

; cp_index: the code of a subscript at R8, and R2 the template for it,
; CT_ONE, or CT_WONE for a word, with R4 the array, above the return
; address. A word checks the FPU's flags too in an expression, where an
; operator before the element may have set them.
cp_index
                OR      R6, R6, CP_SUB
                CALL    cp_wexpr
                AND     R6, R6, 0xFFFFFFFF-CP_SUB
        ?Z      JMP     :+
                CALL    cp_expr0
                MOVE    R2, CT_ONE
                JMP     :++
:
                CALL    cw_tor1
                AND[M]  R0, R6, CP_PEND
        ?!Z     CALL    cp_flags
                MOVE    R2, CT_WONE
:
                MOVE    R4, @1[SP]
                RET

; A function that is one command of the FPU, PI, or FRAC, which pushes 1
; first, or TI, PEEK, KEY, RND, SCRCHR, SCRCOL, RDOT, WADD, ROR, MULH, or
; SAR, a call of the evaluator's routine; not
; the others that have no command, as FRE, or that read BASIC's state, as
; ER (the kinds of K_FN, basic_expr.nasm)
cp_fn
                MOVE    R5, R1
                CMP     R1, T_PI
        ?Z      JMP     cp_cmd
                MOVE    R2, CT_TI
                CMP     R1, T_TI
        ?Z      JMP     cp_code
                AND[M]  R0, R1, 0x600000
        ?!Z     JMP     err_compile
                PUSH    R1
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_compile
                MOVE    R3, T_RPAR
                CMP     R1, T_PEEK
        ?Z      CALL    cp_io
        ?Z      ADD     SP, SP, 1
        ?Z      JMP     cw_push
                CALL    cp_expr0
                AND[M]  R0, @SP, FN_TWO
        ?Z      JMP     :+
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_compile
                CALL    cp_expr0
:
                CALL    cp_rpar
                POP     R5
                AND[M]  R0, R5, 0xFFFF
        ?Z      CALL    cp_needline     ; no command
                MOVE    R2, CT_PEEK
                CMP     R5, T_PEEK
        ?Z      OR      @V_CPF, @V_CPF, CPF_MEM
        ?Z      JMP     cp_code
                MOVE    R2, CT_KEY
                CMP     R5, T_KEY
        ?Z      JMP     cp_code
                MOVE    R2, CT_JOY
                CMP     R5, T_JOY
        ?Z      JMP     cp_code
                MOVE    R2, CT_RND
                CMP     R5, T_RND
        ?Z      JMP     cp_code
                AND[M]  R0, R5, 0xFFFF
        ?!Z     JMP     :+
                AND[M]  R0, R5, FN_TWO
        ?Z      JMP     err_compile
                MOVE    R4, R5
                MOVE    R2, CT_SCR
                TST     @V_CPW
        ?!Z     MOVE    R2, CT_WSCR     ; RDOT uses R6 and R7
                JMP     cp_code
:
                CMP     R5, T_FRAC
        ?!Z     JMP     cp_cmd
                ONE     R4
                CALL    cp_push

; cp_cmd: the FPU's command in bits 15..0 of R5. cp_imm: the word R4 to
; the address R2. cp_put: the word R1. Use R1, and cp_cmd R2 and R4 too.
cp_cmd
                AND     R4, R5, 0xFFFF
                MOVE    R2, FPU_CMD
cp_imm
                MOVE    R1, @CT_IMM
                CALL    cp_put
                MOVE    R1, R2
                CALL    cp_put
                MOVE    R1, R4
cp_put
                TST     R11
        ?N      MOVE    @R10, R1
                MOVE    R10++, R10
                RET

; cp_code: the words of the template R2, up to a 0, with R4 the address
; that it has. A jump or a call of one word has its distance, which the
; code has from its own place. Keeps R4. Uses R1-R3.
cp_code
                MOVE[M] R1, @R2++
        ?Z      RET
                AND     R3, R1, 0xFFFF0000
                CMP     R3, CT_A
        ?Z      AND     R1, R1, 7
        ?Z      ADD     R1, R1, R4
                AND     R3, R1, 0x0F800000
                CMP     R3, 0x0C800000  ; JMP, JMPR, or CALL (ISA.md 5.3)
        ?Z      CALL    cp_near
                CALL    cp_put
                JMP     cp_code
; cp_near: the distance of the jump R1 from R10 to the target of the word
; before R2, or of a JMPR to R4 plus its distance. Uses R3.
cp_near
                SUB     R3, R2, R10
                AND[M]  R0, R1, 0x200000
        ?!Z     SUB     R3, R4, R10     ; JMPR
        ?!Z     OR      @V_CPF, @V_CPF, CPF_LOOP
                DEC     R3, R3          ; it counts from the next word
                ADD     R3, R3, R1
                XOR     R3, R3, R1
                AND     R3, R3, 0x1FFFFF  ; the bits of the distance that change
                XOR     R1, R1, R3
                RET

; The templates. cp_code gives a JMP and a CALL here the distance to the
; same label. CT_ON and CT_BACK are a JMPR to the template's address plus
; a constant, CT_BACK with ?!Z, which the core predicts when it goes back
; (MICROARCH.md 5.4), so a round of a loop does not wait for it. The
; jumps of cp_jump are the long form, MOVE to R15, whose second word
; keeps the chain of cp_land.
CT_IMM
                MOVE    @FPU_X_W, CT_A  ; cp_imm reads the first word alone
CT_FOR
                MOVE    R1, CT_A        ; the FOR_KEPT words after these
                CALL    for_set
                .DAT    CT_ON+FOR_KEPT
                .DAT    0               ; cp_for has CT_UNDEF for the end
CT_UNDEF
                CMP     @CT_A1, 0xFFFFFFFF  ; as p_var
        ?Z      CALL    ce_undef
CT_VAR
                MOVE    @FPU_X_LO, @CT_A
                MOVE    @FPU_X_HI, @CT_A1
                .DAT    0
CT_DIV
                AND[M]  R0, @FPU_STATUS, FPU_ZERO  ; as expr_op
        ?!Z     CALL    ce_div
                .DAT    0
CT_END
                JMP     check_flags     ; whose RET is the code's
                .DAT    0
CT_NOEQ
                CALL    ce_noeq
                .DAT    0
CT_FLAGS
                AND[M]  R0, @FPU_STATUS, 0xF00
        ?!Z     CALL    ce_flags        ; which does not return then
                .DAT    0
CT_RET
                MOVE    R1, @V_FP       ; the FN frame, as the code makes none
                JMP     fn_leave
                .DAT    0
CT_LRET
                ADD     R1, @V_FP, CT_A  ; the FN frame, under the LOCALs'
                JMP     fn_leave
                .DAT    0
CT_PRET
                MOVE    R1, CT_A        ; the same for a procedure
                CALL    pc_leave
                .DAT    0
CT_LOCAL
                MOVE    R1, CT_A        ; the variables
                CALL    lc_local
                .DAT    0
CT_FITS
                AND[M]  R0, @FPU_STATUS, FPU_FITS  ; as to_whole
        ?Z      CALL    ce_quant
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                .DAT    0
CT_PUSHW
                MOVE    @FPU_X_W, R1
                .DAT    0
CT_KEEP
                MOVE    @FPU_CMD, FPU_DUP
CT_STORE
                MOVE    @CT_A, @FPU_X_LO
                MOVE    @CT_A1, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                .DAT    0
CT_TEST
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                AND[M]  R0, R1, 0xF00
        ?!Z     CALL    ce_flags
                AND[M]  R0, R1, FPU_ZERO
                .DAT    0
CT_LOOP
                DEC[M]  @V_POLL, @V_POLL  ; as run
                .DAT    CT_BACK
                PUSH    CT_A
                JMP     poll_tick       ; whose RET is the jump back
CT_LEND
                .DAT    0
CT_WLOOP                                ; the same in the code of words,
                DEC[M]  @V_POLL, @V_POLL
                .DAT    CT_BACK
                .DAT    0
CT_WPOLL                                ; with the line between these
                PUSH    CT_A
                JMP     w_poll
CT_WLEND
                .DAT    0
CT_STEP
                MOVE    @FPU_X_LO, @CT_A+4
                MOVE    @FPU_X_HI, @CT_A+5
                MOVE    @FPU_CMD, FPU_ADD
                .DAT    0
CT_NEXT
                MOVE    @FPU_X_LO, @CT_A+2  ; as st_next
                MOVE    @FPU_X_HI, @CT_A+3
                AND     @FPU_CMD, @CT_A, 0xFFFF
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                AND[M]  R0, R1, FPU_ZERO
                .DAT    0
CT_NODIM
                CMP     @CT_A1, 0xFFFFFFFF  ; as arr_elem
        ?Z      CALL    ce_array
                .DAT    0
CT_ONE                                  ; those of a word follow in the same order
                MOVE    R2, CT_A
                CALL    ar_one
                .DAT    0
CT_ROW
                MOVE    R2, CT_A
                CALL    ar_row
CT_PUSH
                PUSH    R1
                .DAT    0
CT_COL
                MOVE    R2, CT_A
                POP     R3
                CALL    ar_col
                .DAT    0
CT_WONE
                MOVE    R2, CT_A
                CALL    as_one
                .DAT    0
                MOVE    R2, CT_A        ; a row
                CALL    as_row
                PUSH    R1
                .DAT    0
                MOVE    R2, CT_A        ; a column
                POP     R3
                CALL    as_col
                .DAT    0
CT_INDEX                                ; those of an array at its place
                CALL    flag_word
                .DAT    0
CT_BOUND
                CMP     R1, CT_A        ; as as_one
CT_SUBSCR
        ?!C     CALL    ce_subscr
                .DAT    0
CT_BOUND2
                CMP     R2, CT_A
        ?!C     CALL    ce_subscr
                .DAT    0
CT_TWICE
                DBL     R1, R1
                .DAT    0
CT_RMUL
                MOVE    @MPU_A, R1      ; as as_row
                MOVE    @MPU_B, CT_A
                PUSH    @MPU_LO
                .DAT    0
CT_RADD
                ADD     R1, R1, @SP++
                .DAT    0
CT_DOUBLE                               ; these have the constant of cp_base
                MOVE    @FPU_X_LO, @CT_A[R1]
                MOVE    @FPU_X_HI, @CT_A1[R1]
                .DAT    0
CT_WORD
                MOVE    @FPU_X_W, @CT_A[R1]
                .DAT    0
CT_ELEM
                POP     R1              ; as store_var
                MOVE    @CT_A[R1], @FPU_X_LO
                MOVE    @CT_A1[R1], @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                .DAT    0
CT_CELL
                AND[M]  R0, @FPU_STATUS, FPU_FITS
        ?Z      CALL    ce_quant
                POP     R1
                MOVE    @CT_A[R1], @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                .DAT    0
CT_ADDR
                CALL    flag_word
                PUSH    R1
                .DAT    0
CT_POKE
                CALL    flag_word
                POP     R2
                MOVE    @R2, R1
                .DAT    0
CT_TI
                CALL    p_ti
                .DAT    0
CT_PEEK
                CALL    p_peek
                .DAT    0
CT_KEY
                CALL    p_key
                .DAT    0
CT_JOY
                CALL    p_joy
                .DAT    0
CT_RND
                CALL    rnd
                .DAT    0
CT_SCR
                MOVE    R1, CT_A        ; the function's token
                CALL    p_scr
                .DAT    0
CT_WSCR
                MOVE    R1, CT_A
                CALL    w_scr
                .DAT    0
CT_WIN
                MOVE    R1, CT_A
                CALL    w_in
                .DAT    0
CT_WOUT
                CALL    w_out
                .DAT    0
CT_UTEST
                CMP     @CT_A1, 0xFFFFFFFF
        ?Z      CALL    ce_undef
                .DAT    0
CT_MADE
                CLR     @CT_A1
                .DAT    0
CT_SIGN
        ?V      XOR     R14, R14, 0x10000000  ; N: below, with a sign
                .DAT    0
CT_WFOR
                MOVE    @CT_A, R1
                .DAT    CT_ON+FOR_KEPT
                .DAT    0
CT_WVGET
                MOVE    R2, @CT_A
                .DAT    0
CT_WMASK
                MOVE    @CT_A1, R2      ; the step,
                CLR     R3
                TST     R2
        ?N      NOT     R3, R0          ; its sign in every bit,
                MOVE    @CT_A+2, R3
                XOR     @CT_A, R1, R3   ; and the limit XORed with it
                .DAT    CT_ON+FOR_KEPT
CT_WMEND
                .DAT    0
CT_OVER
        ?V      CALL    ce_word         ; that of the flags first
                .DAT    0
CT_OVERL
        ?V      CALL    w_limit
                .DAT    0
CT_NEG
        ?N      CALL    ce_word
                .DAT    0
CT_WUP
                CMP     @CT_A, R1
                .DAT    0
CT_WDOWN
                CMP     R1, @CT_A
                .DAT    0
CT_WVUP
                XOR     R2, R1, @CT_A+2  ; as CT_WUP, in the order of CT_WMASK
                CMP     @CT_A, R2
                .DAT    0

; ce_go: an error of the code, whose CALL of one of these tells the line in
; the code of words: that of the last place in the table of the lines
; (cp_setline) below the return address. Before the first, V_CUR has it. Then
; the error R1, as if the code had jumped there, or check_flags, which
; returns when the FPU's flags have none. Keeps R6-R12, which w_out reads.
ce_undef
                MOVE    R1, err_undef
                JMP     ce_go
ce_div
                MOVE    R1, err_div
                JMP     ce_go
ce_noeq
                MOVE    R1, err_noeq
                JMP     ce_go
ce_quant
                MOVE    R1, err_quant
                JMP     ce_go
ce_array
                MOVE    R1, err_array
                JMP     ce_go
ce_subscr
                MOVE    R1, err_subscript
                JMP     ce_go
ce_word
                MOVE    R1, word_err
                JMP     ce_go
ce_flags
                MOVE    R1, check_flags
ce_go
                MOVE[M] R2, @V_WTAB
        ?Z      MOVE    R15, R1         ; V_CUR has it
                ADD     R2, R2, 2*CPR_N  ; past those in registers, which may be fewer
:
                TST     @R2++
        ?!Z     MOVE    R2++, R2
        ?!Z     JMP     :-
:
                MOVE[M] R3, @R2++
        ?Z      MOVE    R15, R1
                CMP     R3, @SP
        ?!C     MOVE    R15, R1
                MOVE    @V_CUR, @R2++
                JMP     :-

; pc_leave: ENDPROC of a compiled procedure, whose FN frame is R1 words
; after V_FP: fn_leave, which returns to st_proc; or ENDPROC without PROC
; when an expression called it, as for its lines
pc_leave
                ADD     R1, R1, @V_FP
                CMP     @4[R1], K_SFNU
        ?Z      JMP     fn_leave
                JMP     err_endproc
; lc_local: LOCAL of compiled code, the variables at R1, as local_frame
; makes it (basic_struct.nasm), with each word written to its double
; first and read again after, as the double may change. Uses R1-R9.
lc_local
                PUSH    @V_WTAB
                PUSH    R1
                CALL    w_out
                POP     R8
                CALL    local_frame
                POP     R1
                TST     R1
        ?!Z     JMP     w_in
                RET
; w_limit: R1 after an overflow, the largest word, or the smallest
w_limit
                TST     R1
                MOVE    R1, 0x80000000
        ?N      DEC     R1, R1
                RET
; w_in: the words of the table R1 from their variables, which w_out
; (basic_struct.nasm) writes back. Uses R1 and R2.
w_in
                MOVE    @V_WTAB, R1
:
                MOVE[M] R2, @R1++
        ?Z      JMP     :+
                MOVE    @FPU_X_LO, @R2
                MOVE    @FPU_X_HI, @1[R2]
                MOVE    @R1++, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                JMP     :-
:
                MOVE    R1, @V_WTAB
; w_regs: R6 to R12 from the first words of the table R1, where w_save
; (basic_struct.nasm) puts them
w_regs
                MOVE    R6, @1[R1]
                MOVE    R7, @3[R1]
                MOVE    R8, @5[R1]
                MOVE    R9, @7[R1]
                MOVE    R10, @9[R1]
                MOVE    R11, @11[R1]
                MOVE    R12, @13[R1]
                RET
; w_poll: poll_tick for the code of words, with the registers in the table
; meanwhile, which bit 31 of V_WTAB tells w_out, as the break key may end
; the code there. Uses R1-R5.
w_poll
                MOVE    R3, @V_WTAB
                CALL    w_save
                OR      @V_WTAB, R3, 0x80000000
                CALL    poll_tick
w_back
                AND     R1, @V_WTAB, 0x7FFFFFFF
                MOVE    @V_WTAB, R1
                JMP     w_regs
; w_scr: the same around p_scr
w_scr
                MOVE    R3, @V_WTAB
                CALL    w_save
                OR      @V_WTAB, R3, 0x80000000
                CALL    p_scr
                JMP     w_back
W_NONE                                  ; no variable, in V_SCR
                .DAT    0
