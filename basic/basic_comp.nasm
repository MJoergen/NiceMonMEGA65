; BASIC's compiler (issue #219): COMPILE, which turns a function of DEF
; FN of numbers, on one line or over lines, into machine code.
;
; The compiler walks the tokens of an expression as expr and primary of
; basic_expr.nasm do, in the same order, and writes the instructions
; that they run: a push on the FPU's stack for each number and each
; variable, and a command for each operator and each function. So the
; code computes the same bits, and has the same checks: the test for a
; variable never assigned, that of a divisor for zero, and the FPU's
; flags, whose errors go to err as the evaluator's do. The code uses R0
; and R1 alone, and the address of a variable is a constant in it.
;
; The statements are the assignments, IF, DO, LOOP, EXIT, =, and REM
; (stage 2). A block closes at the LOOP, ELSE, or ENDIF that comes for it
; in the text, so a loop is jumps alone, with no frame. The function ends
; at the first = outside every block and IF, or before the next line that
; starts with DEF. A LOOP that goes back counts V_POLL down as run does,
; and calls poll_tick, for the break key and the sound.
;
; Anything else, as a string, an element of an array, TI, a call of
; another function, or another statement, is the error Can't compile,
; and the function stays as it was. The walk runs twice: the first counts
; the words and finds what does not compile, and the second writes them.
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
; so trap, tr_level, and the break key find what they find in a function
; that is interpreted. The walk runs in such a frame too, with V_CUR the
; line that it reads, so an error of COMPILE has that line.
;
; A variable needs no test when it has a value at the COMPILE, as only
; what drops the code takes a value away; when it is a parameter; or when
; the function assigned it before, outside every block and IF. cp_known
; gives the last two a value while the walk lasts, with an L frame. When
; frames are there at the COMPILE, a value may be a LOCAL's, or a
; parameter's, and every variable keeps its test.
;
; While the walk runs, R8 is at the next token, R10 is where the next
; word goes, or the words counted from 0, and R11 is 0 while it counts.

CODE_FN         .EQU    0x80000000      ; in an entry's high word: a block's address
CT_A            .EQU    0x5A5A0000      ; in a template: the address R4,
CT_A1           .EQU    0x5A5A0001      ; and that address plus 1
CP_IN           .EQU    1               ; R6: in a block or an IF,
CP_LINE         .EQU    2               ; in an IF on one line,
CP_ONE          .EQU    4               ; a function on one line,
CP_TEST         .EQU    8               ; and every variable tested

; COMPILE FNNAME [, FNNAME ...]: each function compiled, but one that is
; already
st_compile
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_SFNU
        ?Z      JMP     err_compile     ; a string's
                CMP     R2, K_UFN
        ?!Z     JMP     err_syntax
                MOVE    R9, S_FN
                CALL    fn_entry
                AND     R1, @3[R11], 0xFF
                CMP     R1, 0x46        ; F, not PROCNAME
        ?!Z     JMP     err_compile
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
                JMP     st_compile

; cp_func: the function whose entry is below the return address, in a FN
; frame: the words counted, the block made, and the code written
cp_func
                CLR     R10
                CLR     R11
                CALL    cp_walk
                MOVE    R7, @1[SP]      ; the entry
                MOVE    @V_CUR, @1[R7]  ; the DEF's line, for Out of memory
                CALL    gc              ; so that the block goes as high as it can
                SUB     R2, R7, @V_PEND
                OR      R2, R2, TAG_CODE
                MOVE    R1++, R10
                CALL    salloc
                MOVE    R7, @1[SP]
                MOVE    @R1, @1[R7]     ; the DEF's line
                PUSH    R1
                MOVE    R10++, R1
                ONE     R11
                CALL    cp_walk
                POP     R1
                MOVE    R7, @1[SP]
                OR      @1[R7], R1, CODE_FN
                MOVE    R1, @V_FP
                JMP     fn_leave

; cp_walk: the code of the whole function. Uses R1-R9 and R12.
cp_walk
                PUSH    @V_FP           ; the FN frame
                CALL    himem
                MOVE    R6, CP_TEST     ; in a PROC, an assigned variable may be its LOCAL
                ADD     R1, @V_FP, FN_WORDS
                CMP     R1, R2
        ?Z      CLR     R6
                MOVE    R1, @V_SBASE
                MOVE    R1, @1[R1]      ; the entry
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
                CALL    cp_lines
                CMP     R1, T_EQ
        ?Z      JMP     :+
                TST     R1
        ?!Z     JMP     err_compile     ; a LOOP, an ELSE, or an ENDIF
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
; function's end, the first = outside every block and IF, with R1 T_EQ,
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
                JMP     cp_lines

; cp_stmts: the code of the statements from R8 to the line's end, with R1
; 0, or up to one that ends them, with R1 its token: ELSE, LOOP, or
; ENDIF, or the = that ends the function, whose code is written. R6 has
; the bits CP_*, R7 the address of the jumps out of the DO, or 0, and
; R12 the line that V_CUR has when the code runs, or 0. Uses R1-R5 and
; R9.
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
        ?Z      JMP     cp_let
                AND     R2, R1, 0xFFFFFF00
                CMP     R2, K_KW*K+I_LOOP*0x100
        ?!Z     CMP     R2, K_KW*K+I_ENDIF*0x100
        ?Z      MOVE    R1, R2
        ?Z      RET
                MOVE    R8++, R8
                CMP     R1, T_COLON
        ?Z      JMP     cp_stmt
                CMP     R1, T_EQ
        ?Z      JMP     cp_ret
                CMP     R2, K_KW*K+I_LET*0x100
        ?Z      JMP     cp_let
                CMP     R2, K_KW*K+I_IF*0x100
        ?Z      JMP     cp_if
                CMP     R2, K_KW*K+I_DO*0x100
        ?Z      JMP     cp_do
                CMP     R2, K_KW*K+I_EXIT*0x100
        ?Z      JMP     cp_exit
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

; = X
cp_ret
                CALL    cp_setline
                CALL    cp_expr0
                MOVE    R2, CT_END
                AND[M]  R0, R6, CP_ONE
        ?!Z     JMP     :+
                CALL    cp_flags
                MOVE    R2, CT_RET
:
                CALL    cp_code
                AND[M]  R0, R6, CP_IN
        ?!Z     JMP     cp_end
                CALL    at_end
        ?!Z     JMP     err_compile
                MOVE    R1, T_EQ
                RET

; [LET] V = X, V += X, and V -= X
cp_let
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     JMP     err_compile
                PUSH    R1
                CALL    cp_setline
                MOVE    R5, @R8++
                CMP     R5, T_EQ
        ?!Z     JMP     :+
                CALL    cp_expr0
                JMP     :++
:
                CMP     R5, T_ADDEQ
        ?!Z     CMP     R5, T_SUBEQ
        ?!Z     JMP     err_compile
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
                AND     R4, @SP, 0xFFFFFF
                ADD     R4, R4, @V_PEND
                MOVE    R2, CT_WHOLE
                AND[M]  R0, @2[R4], WHOLE
        ?!Z     CALL    cp_code         ; a variable with %
                MOVE    R2, CT_STORE
                CALL    cp_code
                POP     R2
                AND[M]  R0, R6, CP_IN
        ?Z      CALL    cp_known        ; whatever ran before
                JMP     cp_end

; IF X THEN statements [ELSE statements], on one line, or a block. The
; two words on the stack are the jumps to the ELSE and to the end.
cp_if
                PUSH    R6
                PUSH    R0
                PUSH    R0
                MOVE    R3++, SP
                MOVE    R1, @CT_JNZ
                CALL    cp_test
                MOVE    R1, @R8++
                CMP     R1, T_BTHEN
        ?Z      JMP     cp_block
                CMP     R1, T_THEN
        ?!Z     JMP     err_compile     ; GOTO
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
        ?!Z     JMP     err_compile     ; LOOP
cp_fi
                MOVE    R3++, SP
                CALL    cp_land
                MOVE    R3, SP
                CALL    cp_land
                ADD     SP, SP, 2
                POP     R6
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
                MOVE    R1, @CT_JMP
                MOVE    R3++, SP
                CALL    cp_jump
                ADD     R3, SP, 2
                JMP     cp_land

; DO [WHILE X | UNTIL X], the statements up to its LOOP, and LOOP [WHILE
; X | UNTIL X]
cp_do
                PUSH    R7
                PUSH    R6
                PUSH    R0              ; the jumps out of it
                MOVE    R7, SP
                PUSH    R10             ; where the LOOP goes back to
                OR      R6, R6, CP_IN
                CLR     R12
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
                MOVE    R2, CT_LOOP
                CALL    cp_code
                MOVE    R3, SP
                CALL    cp_land
                POP     R6
                POP     R6
                POP     R7
                CLR     R12
                JMP     cp_end

; EXIT
cp_exit
                MOVE[M] R3, R7
        ?Z      JMP     err_compile     ; in no DO
                MOVE    R1, @CT_JMP
                CALL    cp_jump
                JMP     cp_end

; cp_while: the WHILE X or the UNTIL X at R8, if any: out of the DO when X
; is 0, or is not
cp_while
                MOVE    R2, @R8
                MOVE    R1, @CT_JNZ
                CMP     R2, T_WHILE
        ?Z      JMP     :+
                MOVE    R1, @CT_JZ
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
                CALL    cp_expr0
                MOVE    R2, CT_TEST
                CALL    cp_code
                POP     R3
                POP     R1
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
        ?Z      RET
:
                TST     R1
        ?Z      RET
                MOVE    R2, @R1
                MOVE    @R1, R10
                MOVE    R1, R2
                JMP     :-

; cp_setline: V_CUR the line, unless it has it. Uses R1, R2, and R4.
cp_setline
                MOVE    R4, @V_CUR
                CMP     R4, R12
        ?Z      RET
                MOVE    R12, R4
                MOVE    R2, V_CUR
                JMP     cp_imm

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
cp_var
                AND     R4, R1, 0xFFFFFF
                ADD     R4, R4, @V_PEND
                MOVE    R2, CT_UNDEF
                CMP     @1[R4], 0xFFFFFFFF
        ?!Z     MOVE    R2, CT_VAR      ; assigned, and it stays so
                AND[M]  R0, R6, CP_TEST
        ?!Z     MOVE    R2, CT_UNDEF
                JMP     cp_code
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
; A function that is one command of the FPU, PI, or FRAC, which pushes 1
; first; not those that have no command, as PEEK and RND, or that read
; BASIC's state, as TI and ER (the kinds of K_FN, basic_expr.nasm)
cp_fn
                MOVE    R5, R1
                CMP     R1, T_PI
        ?Z      JMP     cp_cmd
                AND[M]  R0, R1, 0x600000
        ?!Z     JMP     err_compile
                AND[M]  R0, R1, 0xFFFF
        ?Z      JMP     err_compile
                PUSH    R1
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_compile
                CALL    cp_expr0
                AND[M]  R0, @SP, FN_TWO
        ?Z      JMP     :+
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_compile
                CALL    cp_expr0
:
                CALL    cp_rpar
                POP     R5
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
        ?!Z     MOVE    @R10, R1
                MOVE    R10++, R10
                RET

; cp_code: the words of the template R2, up to a 0, with R4 the address
; of its variable. Uses R1-R3.
cp_code
                MOVE[M] R1, @R2++
        ?Z      RET
                AND     R3, R1, 0xFFFF0000
                CMP     R3, CT_A
        ?Z      AND     R1, R1, 1
        ?Z      ADD     R1, R1, R4
                CALL    cp_put
                JMP     cp_code

; The templates. A jump here is the long form, MOVE to R15, with the
; target's address, as a JMP to a label has its distance.
CT_IMM
                MOVE    @FPU_X_W, CT_A  ; cp_imm reads the first word alone
CT_UNDEF
                CMP     @CT_A1, 0xFFFFFFFF  ; as p_var
        ?Z      MOVE    R15, err_undef
CT_VAR
                MOVE    @FPU_X_LO, @CT_A
                MOVE    @FPU_X_HI, @CT_A1
                .DAT    0
CT_DIV
                AND[M]  R0, @FPU_STATUS, FPU_ZERO  ; as expr_op
        ?!Z     MOVE    R15, err_div
                .DAT    0
CT_END
                MOVE    R15, check_flags  ; whose RET is the code's
                .DAT    0
CT_NOEQ
                MOVE    R15, err_noeq
                .DAT    0
CT_FLAGS
                AND[M]  R0, @FPU_STATUS, 0xF00
        ?!Z     MOVE    R15, check_flags  ; which does not return then
                .DAT    0
CT_RET
                MOVE    R1, @V_FP       ; the FN frame, as the code makes none
                MOVE    R15, fn_leave
                .DAT    0
CT_WHOLE
                AND[M]  R0, @FPU_STATUS, FPU_FITS  ; as to_whole
        ?Z      MOVE    R15, err_quant
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    @FPU_X_W, R1
                .DAT    0
CT_STORE
                MOVE    @CT_A, @FPU_X_LO
                MOVE    @CT_A1, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                .DAT    0
CT_TEST
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                AND[M]  R0, R1, 0xF00
        ?!Z     MOVE    R15, check_flags
                AND[M]  R0, R1, FPU_ZERO
                .DAT    0
CT_LOOP
                DEC[M]  @V_POLL, @V_POLL  ; as run
        ?!Z     MOVE    R15, CT_A
                PUSH    CT_A
                MOVE    R15, poll_tick  ; whose RET is the jump back
                .DAT    0
CT_JMP
                MOVE    R15, CT_A       ; cp_jump takes the first word alone
CT_JNZ
        ?!Z     MOVE    R15, CT_A
CT_JZ
        ?Z      MOVE    R15, CT_A

S_NOCOMP
                .ASCII_B "Can't compile"
