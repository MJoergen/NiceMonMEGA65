; BASIC's compiler (issue #219): COMPILE, which turns a function of DEF
; FN on one line, an expression of numbers, into machine code.
;
; The compiler walks the tokens of the function's X, as expr and primary
; of basic_expr.nasm do, in the same order, and writes the instructions
; that they run: a push on the FPU's stack for each number and each
; variable, and a command for each operator and each function. So the
; code computes the same bits, and has the same checks: the test for a
; variable never assigned, that of a divisor for zero, and check_flags at
; the end, whose errors go to err as the evaluator's do. The code uses R0
; and R1 alone, and the address of a variable is a constant in it.
;
; Anything else in X, as a string, an element of an array, TI, or a call
; of another function, is the error Can't compile, and the function
; stays as it was. The walk runs twice: the first counts the words and
; finds what does not compile, and the second writes them.
;
; The code is a block of the heap (basic_str.nasm): the address of the
; DEF's line, and then the code, which ends with a jump to check_flags,
; whose RET returns to p_ufn. The block's back word is TAG_CODE and the
; offset of the function's entry from V_PEND. The entry's high word, the
; DEF's line of a function that is not compiled, is the block's address
; with bit 31 set, so fn_args gives a negative R11, and p_ufn calls the
; code in the place of fn_eq. The block is pinned: the sweep leaves it in
; its place while the entry has its address. An edit, RENUMBER, RUN,
; CLR, NEW, and HIMEM set the entry to 0xFFFFFFFF again, so the function
; runs as its line again, and the next sweep frees the block.
;
; While the walk runs, R8 is at the next token, R10 is where the next
; word goes, or the words counted from 0, and R11 is 0 while it counts.

CODE_FN         .EQU    0x80000000      ; in an entry's high word: a block's address
CT_A            .EQU    0x5A5A0000      ; in a template: the variable's address,
CT_A1           .EQU    0x5A5A0001      ; and that address plus 1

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
                MOVE    R8, @R11        ; the DEF's tokens after its name
                CMP     @R8, T_LPAR
        ?!Z     JMP     :++
:
                MOVE[M] R1, @R8++       ; past the parameters
        ?Z      JMP     err_compile
                CMP     R1, T_RPAR
        ?!Z     JMP     :-
:
                CMP     @R8++, T_EQ
        ?!Z     JMP     err_compile     ; over lines
                PUSH    R8
                CLR     R10
                CLR     R11
                CALL    cp_body         ; the words counted
                CALL    gc              ; so that the block goes as high as it can
                MOVE    R7, @1[SP]      ; the entry
                SUB     R2, R7, @V_PEND
                OR      R2, R2, TAG_CODE
                MOVE    R1++, R10
                CALL    salloc
                POP     R8
                MOVE    @R1, @1[R7]     ; the DEF's line
                PUSH    R1
                MOVE    R10++, R1
                ONE     R11
                CALL    cp_body         ; and written
                POP     R1
                POP     R7
                OR      @1[R7], R1, CODE_FN
                POP     R8
cp_next
                CMP     @R8, T_COMMA
        ?!Z     JMP     stmt_end
                MOVE    R8++, R8
                JMP     st_compile

; cp_body: the code of the X at R8 of = X, up to the end of its
; statement. Uses R1-R5 and R9.
cp_body
                CALL    cp_expr0
                CALL    at_end
        ?!Z     JMP     err_compile
                MOVE    R2, CT_END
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
                MOVE    R2, CT_VAR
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
CT_VAR
                CMP     @CT_A1, 0xFFFFFFFF  ; as p_var
        ?Z      MOVE    R15, err_undef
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

S_NOCOMP
                .ASCII_B "Can't compile"
