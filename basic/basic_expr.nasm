; BASIC's numbers (stage 2, issue #113, doc/BASIC.md): the tokenizer of a
; line, the evaluator of an expression on the FPU, with the functions of
; stage 6 (issue #117), the variables, the errors, and PRINT, LET, and
; POKE. basic.nasm's main loop tokenizes each
; line into V_TOK and runs its statements from there, as stage 3 runs a
; stored line.
;
; A token is a word with its kind in bits 31..24 (K_*), and the words
; after it that the kind has:
;
;   K_SMALL  a whole number of 0 to 0xFFFFFF, in bits 23..0
;   K_WORD   a whole number in decimal, a signed word, in the word after
;   K_HEX    a number in hex, a signed word, in the word after; or with
;            HEX_BIN, one in binary, with the count of its digits typed,
;            up to 32, in bits 5..0, which LIST shows (issue #206)
;   K_NUM    any other number: the exponent e in bits 15..0, then the
;            double, low word first, then up to 16 digits in BCD, low
;            word first, the first digit in bits 31..28 of the second, as
;            DIGITS gives them (nice_cpu's DEVICES.md 11.3), so that the
;            value is the digits read by FROMBCD, times 10^(e - 15)
;   K_STR    a string: its length n in bits 23..0, its n characters, one
;            a word, and a 0
;   K_VAR    a variable: its offset from V_PEND in bits 23..0
;   K_OP     an operator on two numbers: its precedence in bits 22..16,
;            bit 23 for one that divides, and its FPU command in 15..0
;   K_PUNCT  ( ) , ; : and #, the character in bits 7..0
;   K_FN     a function: its FPU command, 0 for PEEK, 0x800000 for RND,
;            0x400000 for TI, 0x400001 for RSAMPLE, 0x200000 to 0x200003 for ER, EL, DS,
;            and UDPPORT (issue #194), and CONST 3 for PI; TI, RSAMPLE, ER, EL,
;            DS, UDPPORT, and PI take no argument,
;            and with FN_TWO, HYPOT and ATAN2 take two, Y and X (issue #197);
;            0x10000 for KEY (issue #191), which takes one, as PEEK;
;            0x400002 for FRAME (issue #193) and 0x400003 for FRAMELINE
;            (issue #228), which take none; with FN_TWO
;            and no FPU command, 0x10000 for SCRCHR and 0x20000 for SCRCOL
;            (issue #196), 0x30000 for RDOT (issue #204), and 0x40000 for
;            WADD and 0x50000 for ROR (issue #224), and 0x60000 for MULH
;            and 0x70000 for SAR (issue #279); with FN_TWO, MIN and MAX; 0x20000 for FRE, and
;            0x30000 and FMOD for FRAC, which pushes 1 first, and
;            0x40000 for POINTER, which takes a variable (issue #206)
;   K_NOT    NOT, with its FPU command
;   K_KW     a statement: its index in KEYWORDS in bits 15..8, and the
;            byte after its keyword, its program of ops, in bits 7..0
;   K_PRT    TAB and SPC, which only PRINT takes
;   K_SEP    THEN, ELSE, TO, STEP, WHILE, UNTIL, OFF, and UDP's OPEN, SEND,
;            and CLOSE, which TCP takes too, with LISTEN (issue #207), and
;            TLS, after TCP OPEN (issue #235), and SSH, after TCP LISTEN
;            (issue #245) and TCP OPEN (issue #250)
;   K_LINE   a line number after GOTO, GOSUB, RUN, RESTORE, THEN, ELSE,
;            TRAP, or RESUME, or in ON's list, in
;            bits 23..0, and the address of its line in the word after,
;            0 until a jump finds it (basic_prog.nasm)
;   K_REM    the text after REM: its length n in bits 23..0, then its
;            n characters packed four a word, the first in bits 7..0, and
;            a 0 byte, in (n + 4) / 4 words (issue #209)
;   K_ARR    an array: its entry's offset from V_PEND in bits 23..0
;   K_SVAR   a string variable, as K_VAR
;   K_SARR   an array of strings, as K_ARR
;   K_SFN    a function that gives a string, its index in SFNS
;            (basic_str.nasm) in bits 7..0: CHR$, STR$, HEX$, LEFT$, MID$,
;            RIGHT$, TIME$, ERR$, DS$, HTTP$, URL$, DIR$, UDP$, UDPIP$,
;            STRING$, UPPER$, LOWER$, TRIM$, and BIN$ (issue #206), and
;            TCP$ and TCPIP$ (issue #207), and UNPACK$ (issue #225),
;            and TCPUSER$ and SSHKEY$ (issue #245), and TCPKEY$ (issue
;            #250)
;   K_SNUM   a function of strings that gives a number, its index in
;            SNUMS: LEN, ASC, VAL, INSTR, RINSTR, and PACK (issue #225),
;            and USR, which calls a
;            routine with words (basic_mach.nasm), RPLAY, BGET, EOF,
;            and LOF of the files (basic_file.nasm), and TCPSTATE,
;            TCPCOLS, and TCPROWS (basic_net.nasm)
;   K_DATA   the text of DATA, as K_REM has it, up to the end of the line
;            or a colon that is not in quotes
;   K_UFN    a function of DEF FN, as K_VAR (basic_struct.nasm)
;   K_SFNU   a function of DEF FN that gives a string, FNNAME$, as K_VAR
;   K_BLK    a THEN that ends its line, T_BTHEN, or an ELSE that starts
;            it, T_BELSE, of a block IF, and the line where the block
;            goes on in the word after, 0 until a run finds it
;   K_FTXT   the text after FIND or CHANGE, as K_STR has it, which st_find
;            parses where it is, in V_TOK too (basic_edit.nasm)
;
; The line ends with a 0 word, T_END. A name is a keyword only as a
; whole name, up to 16 letters and digits.
;
; A variable is its double, then its name: the name's length, with
; STRING for a string's and WHOLE for one with %, then its characters in
; upper case, packed four to a word, as .ASCII_B packs them. A variable
; with % holds a whole number in its double, which a store rounds
; toward zero, and must fit a word (store_var, basic_prog.nasm). An
; element of an array with % is one word. A string variable has its string's
; address and length in the place of the double (basic_str.nasm). A
; variable that was never assigned has 0xFFFFFFFF, a NaN, in the
; high word of its double. An array's entry has ARRAY in its length, and
; the offset of its data from V_VEND in the place of the double's low
; word, and its high word is 0xFFFFFFFF until DIM makes the array
; (basic_prog.nasm). A name with ( after it is an array's. The variables go from V_PEND, the end of the
; program, to V_VEND. The tokenizer makes a variable for each name of a
; line to store (basic_prog.nasm), and in a direct line for a name after
; GET, INPUT, READ, or RCURSOR, or a comma of INPUT, READ, RCURSOR,
; DOPEN, or TCP, and with = after it at the start of a statement, or
; after LET, FOR, THEN, or ELSE, and an array's name in a direct line after DIM, or a comma of DIM. Any other name without a variable is a K_VAR of NO_VAR, an
; Undefined variable when it runs, so that a line that only reads a
; name, or has a typo, does not write over a .bin program at PROGRAM. The walk
; of the table stops at V_VEND and at a length of 0 or above 16, where
; it cuts the table, so that a program that SYS ran and that wrote over
; the table never loses it. LOAD clears the table, and the program.
;
; The evaluator takes the tokens from R8, and pushes the operands on the
; FPU's stack, where an operator is one command. It recurses on the
; processor's stack, and an expression that would take more than
; EXPR_ROOM words of it is Formula too complex, as is one with more
; than 16 values pending on the FPU's stack. Its errors, and every
; other of BASIC's, go through err, which clears the FPU's stack and its
; flags, sets SP again, prints the message, and goes back to main.

FPU_X_LO        .EQU    0xFFFFFF88      ; the FPU: X, bits 31..0, a write pushes
FPU_X_HI        .EQU    0xFFFFFF89      ; X, bits 63..32
FPU_X_W         .EQU    0xFFFFFF8B      ; X as a signed word, a write pushes
FPU_CMD         .EQU    0xFFFFFF8C      ; a command
FPU_STATUS      .EQU    0xFFFFFF8D      ; the depth, the flags in bits 11..8, and the class of X
FPU_CLEAR       .EQU    0x101           ; the commands: CLEAR 1, the stack and the flags,
FPU_DROP        .EQU    0x03            ; DROP,
FPU_NEG         .EQU    0x15            ; NEG,
FPU_ABS         .EQU    0x16            ; ABS,
FPU_XMUL        .EQU    0x1E            ; XMUL,
FPU_NOT         .EQU    0x63            ; NOT,
FPU_SCALE10     .EQU    0x39            ; SCALE10,
FPU_DIGITS15    .EQU    0x0F3A          ; DIGITS 15,
FPU_DIGITS      .EQU    0x3A            ; DIGITS n,
FPU_DUP         .EQU    0x02            ; DUP,
FPU_FROMBCD     .EQU    0x3B            ; FROMBCD,
FPU_SCALE2      .EQU    0x38            ; SCALE2,
FPU_PI          .EQU    0x0330          ; and CONST 3, pi
CYCLE_LO        .EQU    0xFFFFFF40      ; the cycle counter, bits 31..0, a snapshot
CYCLE_HI        .EQU    0xFFFFFF41      ; and bits 63..32 of the snapshot
RND_SEED_LO     .EQU    0x4F6CDD1D      ; RND's state at a cold start, bits 31..0,
RND_SEED_HI     .EQU    0x2545F491      ; and bits 63..32, which a seed is XORed with
RND_MIX         .EQU    4               ; the steps that mix a new seed
FPU_ZERO        .EQU    0x20000         ; the class of X: zero,
FPU_NEGATIVE    .EQU    0x10000         ; negative,
FPU_FITS        .EQU    0x200000        ; and fits a word

EXPR_ROOM       .EQU    0x100           ; the words of the stack that an expression may take
RAM_NONE        .EQU    0x20000         ; the words of the RAM where RAM_WORDS reads 0, as on the MEGA65

V_TOK           .EQU    0xFFFFECB0      ; the tokens of the line, TOK_MAX words
TOK_MAX         .EQU    160             ; which V_TLIM holds a line to: the editor's EDIT_MAX characters, or a file's line, may make more, a Line too long
V_TP            .EQU    0xFFFFED50      ; the next statement's token
V_VEND          .EQU    0xFFFFED51      ; the end of the variables
V_KW            .EQU    0xFFFFED52      ; the statement's index in KEYWORDS plus 1, or 0
V_EKW           .EQU    0xFFFFED6B      ; a Syntax error's keyword where a name goes, or 0
V_TBEG          .EQU    0xFFFFED53      ; for the tokenizer: the first token,
V_TTHEN         .EQU    0xFFFFED67      ; and the word after the last THEN, or 0
V_PNAME         .EQU    0xFFFFED54      ; a name, packed, 4 words

NO_VAR          .EQU    0xFFFFFF        ; the offset of a name that has no variable
K_SMALL         .EQU    1               ; the kinds of a token
K_WORD          .EQU    2
K_HEX           .EQU    3
HEX_BIN         .EQU    0x800000        ; in K_HEX's token: a number in binary
K_NUM           .EQU    4
K_STR           .EQU    5
K_VAR           .EQU    6
K_OP            .EQU    7
K_PUNCT         .EQU    8
K_FN            .EQU    9
K_NOT           .EQU    10
K_KW            .EQU    11
K_PRT           .EQU    12
K_SEP           .EQU    13
K_LINE          .EQU    14
K_REM           .EQU    15
K_ARR           .EQU    16
K_SVAR          .EQU    17
K_SARR          .EQU    18
K_SFN           .EQU    19
K_SNUM          .EQU    20
K_DATA          .EQU    21
K_UFN           .EQU    22
K_SFNU          .EQU    23
K_BLK           .EQU    24
K_FTXT          .EQU    25
ARRAY           .EQU    0x100           ; in the length of an array's name,
STRING          .EQU    0x200           ; of a string's,
WHOLE           .EQU    0x800           ; and of a whole number's, with %
INT_VAR         .EQU    0x40000000      ; in lvalue's address: a variable with %,
WORD_CELL       .EQU    0x80000000      ; and an element of an array with %, one word
NAME_LEN        .EQU    0xFF            ; the length alone
K               .EQU    0x1000000       ; a kind's unit
P               .EQU    0x10000         ; a precedence's unit
P_DIVIDES       .EQU    0x800000        ; an operator that divides

T_END           .EQU    0
T_LPAR          .EQU    K_PUNCT*K+0x28
T_RPAR          .EQU    K_PUNCT*K+0x29
T_COMMA         .EQU    K_PUNCT*K+0x2C
T_SEMI          .EQU    K_PUNCT*K+0x3B
T_COLON         .EQU    K_PUNCT*K+0x3A
T_ADDEQ         .EQU    K_PUNCT*K+0x10*0x10000+0x3D2B  ; += and ADD, -= and SUB, whose
T_SUBEQ         .EQU    K_PUNCT*K+0x11*0x10000+0x3D2D  ; characters LIST shows (issue #206)
T_OR            .EQU    K_OP*K+1*P+0x61  ; the operators, by precedence
T_XOR           .EQU    K_OP*K+1*P+0x62
T_AND           .EQU    K_OP*K+2*P+0x60
PREC_NOT        .EQU    4               ; NOT takes the comparisons
T_EQ            .EQU    K_OP*K+4*P+0x021C  ; CMP 2
T_NE            .EQU    K_OP*K+4*P+0x051C  ; CMP 5
T_LT            .EQU    K_OP*K+4*P+0x011C  ; CMP 1
T_GT            .EQU    K_OP*K+4*P+0x041C  ; CMP 4
T_LE            .EQU    K_OP*K+4*P+0x031C  ; CMP 3
T_GE            .EQU    K_OP*K+4*P+0x061C  ; CMP 6
T_SHL           .EQU    K_OP*K+5*P+0x64
T_SHR           .EQU    K_OP*K+5*P+0x65
T_PLUS          .EQU    K_OP*K+6*P+0x10
T_MINUS         .EQU    K_OP*K+6*P+0x11
T_MUL           .EQU    K_OP*K+7*P+0x12
T_DIV           .EQU    K_OP*K+P_DIVIDES+7*P+0x13
T_IDIV          .EQU    K_OP*K+P_DIVIDES+7*P+0x66
T_MOD           .EQU    K_OP*K+P_DIVIDES+7*P+0x67
PREC_SIGN       .EQU    8               ; the signs take what binds more than * and /
T_POW           .EQU    K_OP*K+9*P+0x4E  ; POW, which binds more than the signs
T_PEEK          .EQU    K_FN*K
T_RND           .EQU    K_FN*K+0x800000
T_PI            .EQU    K_FN*K+FPU_PI
T_KEY           .EQU    K_FN*K+0x10000
T_JOY           .EQU    K_FN*K+0x50000
T_FRE           .EQU    K_FN*K+0x20000
T_POINTER       .EQU    K_FN*K+0x40000
T_FRAC          .EQU    K_FN*K+0x30000+FPU_FMOD
FPU_FMOD        .EQU    0x1D
T_FRAME         .EQU    K_FN*K+0x400002
T_FRAMEL        .EQU    K_FN*K+0x400003
T_SCRCHR        .EQU    K_FN*K+FN_TWO+0x10000
T_SCRCOL        .EQU    K_FN*K+FN_TWO+0x20000
T_RDOT          .EQU    K_FN*K+FN_TWO+0x30000
T_WADD          .EQU    K_FN*K+FN_TWO+0x40000
T_ROR           .EQU    K_FN*K+FN_TWO+0x50000
T_MULH          .EQU    K_FN*K+FN_TWO+0x60000
T_SAR           .EQU    K_FN*K+FN_TWO+0x70000
FPU_MIN         .EQU    0x17
FPU_MAX         .EQU    0x18
FN_TWO          .EQU    0x100000        ; a function of two arguments
T_TAB           .EQU    K_PRT*K
T_SPC           .EQU    K_PRT*K+1
T_PRINT         .EQU    K_KW*K+I_PRINT*0x100
T_THEN          .EQU    K_SEP*K
T_ELSE          .EQU    K_SEP*K+1
T_TO            .EQU    K_SEP*K+2
T_STEP          .EQU    K_SEP*K+3
T_WHILE         .EQU    K_SEP*K+4
T_UNTIL         .EQU    K_SEP*K+5
T_BTHEN         .EQU    K_BLK*K
T_BELSE         .EQU    K_BLK*K+1

; The tokens of the keywords that are no statements, from index N_STMT of
; KEYWORDS on
KW_TOK
                .DAT    T_AND, T_OR, T_XOR, K_NOT*K+FPU_NOT, T_IDIV, T_MOD
                .DAT    K_FN*K+0x16, K_FN*K+0x1B, K_FN*K+0x20, K_FN*K+0x14, K_FN*K
                .DAT    K_FN*K+0x40, K_FN*K+0x41, K_FN*K+0x42, K_FN*K+0x43, K_FN*K+0x44
                .DAT    K_FN*K+0x45, K_FN*K+0x48, K_FN*K+0x49, K_FN*K+0x4A, K_FN*K+0x4C
                .DAT    T_RND, T_PI
                .DAT    T_TAB, T_SPC, T_THEN, T_ELSE, T_TO, T_STEP, T_WHILE, T_UNTIL
                .DAT    K_SNUM*K, K_SNUM*K+1, K_SNUM*K+2, K_SNUM*K+3
                .DAT    K_SFN*K, K_SFN*K+1, K_SFN*K+2, K_SFN*K+3, K_SFN*K+4, K_SFN*K+5, T_TIMES
                .DAT    T_TI, T_OFF, T_ER, T_EL, T_ERRS, T_DS, T_DSS, K_SFN*K+9, K_SFN*K+10
                .DAT    K_SNUM*K+4, K_SNUM*K+5, T_RSAMPLE
                .DAT    K_SNUM*K+6, K_SNUM*K+7, K_SNUM*K+8, T_DIRS
                .DAT    K_FN*K+FN_TWO+0x4F, K_FN*K+FN_TWO+0x46, T_KEY, T_FRAME, T_SCRCHR, T_SCRCOL
                .DAT    T_OPEN, T_SEND, T_CLOSE, T_UDPS, T_UDPIPS, T_UDPPORT
                .DAT    K_FN*K+FN_TWO+0x17, K_FN*K+FN_TWO+0x18, T_FRAC, T_FRE
                .DAT    K_SFN*K+14, K_SFN*K+15, K_SFN*K+16, K_SFN*K+17, K_SFN*K+18, T_POINTER
                .DAT    T_LISTEN, T_TCPS, T_TCPSTATE, T_TCPIPS, T_RDOT
                .DAT    K_SNUM*K+10, T_WADD, T_ROR, T_FRAMEL, K_SNUM*K+11, K_SFN*K+21, T_TLS
                .DAT    T_SSH, K_SFN*K+22, K_SNUM*K+12, K_SNUM*K+13, T_SSHKS
                .DAT    T_IPS, T_MACS, K_SFN*K+26, T_MULH, T_SAR, T_JOY
KW_TOK_END

; The characters of one-character tokens, each with its token
PUNCTS
                .DAT    0x2B, T_PLUS, 0x2D, T_MINUS, 0x2A, T_MUL, 0x2F, T_DIV
                .DAT    0x3D, T_EQ, 0x28, T_LPAR, 0x29, T_RPAR, 0x2C, T_COMMA
                .DAT    0x3B, T_SEMI, 0x3A, T_COLON, 0x3F, T_PRINT, 0x5E, T_POW
                .DAT    0x23, T_HASH, 0

; tokenize: the line at V_LINE as tokens at V_TOK, and R8 at their 0.
; tokenize_at: the same, from R5; tokenize_to: from R5 to R8, with the
; limit of the tokens at V_TLIM. A token starts below the limit, and a
; character of a string or of REM goes below it, so that the line's
; tokens end below the limit plus 6, or else the line is too long, which
; a line of a file may be, and one of the editor, whose EDIT_MAX
; characters may make a token each. An error goes to err, with the last
; statement's keyword before it in V_KW, for its lines of HELP. Uses
; R1-R12.
tokenize
                MOVE    R5, V_LINE
tokenize_at
                MOVE    R8, V_TOK
                MOVE    @V_TLIM, V_TOK+TOK_MAX-6
tokenize_to
                MOVE    @V_KW, R0
                MOVE    @V_TBEG, R8
                MOVE    @V_TTHEN, R0
tok_next
                CMP     R8, @V_TLIM
        ?!C     JMP     err_long
                MOVE    R1, @R5
                CMP     R1, 0x20
        ?Z      MOVE    R5++, R5
        ?Z      JMP     tok_next
                TST     R1
        ?Z      JMP     tok_end
                SUB     R2, R1, 0x30
                CMP     R2, 10
        ?C      JMP     tok_number
                CMP     R1, 0x2E        ; .
        ?Z      JMP     tok_number
                AND     R2, R1, 0xDF
                SUB     R2, R2, 0x41
                CMP     R2, 26
        ?C      JMP     tok_name
                CMP     R1, 0x22        ; "
        ?Z      JMP     tok_string
                MOVE    R3, @1[R5]      ; the next character
                CMP     R1, 0x3C        ; <
        ?Z      JMP     tok_less
                CMP     R3, 0x3D        ; += and -=
        ?!Z     JMP     :+
                MOVE    R4, T_ADDEQ
                CMP     R1, 0x2B
        ?!Z     MOVE    R4, T_SUBEQ
        ?!Z     CMP     R1, 0x2D
        ?Z      MOVE    R5++, R5
        ?Z      JMP     tok_put
:
                CMP     R1, 0x3E        ; >
        ?Z      JMP     tok_more
                MOVE    R3, PUNCTS
:
                MOVE[M] R4, @R3++
        ?Z      JMP     err_syntax
                CMP     R4, R1
                MOVE    R4, @R3++
        ?!Z     JMP     :-
tok_put
                CMP     R4, T_PRINT
        ?Z      MOVE    @V_KW, I_PRINT+1  ; ?, for the lines of HELP of PRINT
                MOVE    @R8++, R4
                MOVE    R5++, R5
                JMP     tok_next
tok_less
                MOVE    R4, T_LT
                CMP     R3, 0x3D        ; =
        ?Z      MOVE    R4, T_LE
                CMP     R3, 0x3E        ; >
        ?Z      MOVE    R4, T_NE
                CMP     R3, 0x3C        ; <
        ?Z      MOVE    R4, T_SHL
                CMP     R4, T_LT
        ?!Z     MOVE    R5++, R5
                JMP     tok_put
tok_more
                MOVE    R4, T_GT
                CMP     R3, 0x3D        ; =
        ?Z      MOVE    R4, T_GE
                CMP     R3, 0x3E        ; >
        ?Z      MOVE    R4, T_SHR
                CMP     R4, T_GT
        ?!Z     MOVE    R5++, R5
                JMP     tok_put

; The end of the line: its 0, and a THEN before it a block's, T_BTHEN,
; with its word
tok_end
                CMP     R8, @V_TTHEN
        ?!Z     JMP     :+
                MOVE    @-1[R8], T_BTHEN
                MOVE    @R8++, R0
:
                MOVE    @R8, R0
                RET

; A string in quotes, one without its closing quote ending with the line
tok_string
                MOVE    R5++, R5
                MOVE    R6, R8          ; its token
                MOVE    R8++, R8
                CLR     R2              ; its length
:
                MOVE[M] R1, @R5
        ?Z      JMP     :+
                MOVE    R5++, R5
                CMP     R1, 0x22
        ?Z      JMP     :+
                CMP     R8, @V_TLIM
        ?!C     JMP     err_long
                MOVE    @R8++, R1
                MOVE    R2++, R2
                JMP     :-
:
                MOVE    @R8++, R0
                ADD     @R6, R2, K_STR*K
                JMP     tok_next

; A name: a keyword, or a variable, found or made. R9 its first
; character, R10 its length.
tok_name
                MOVE    R9, R5
:
                MOVE    R1, @R5
                CALL    dval
        ?C      MOVE    R5++, R5
        ?C      JMP     :-
                SUB     R10, R5, R9
                CMP     R10, 17
        ?!C     JMP     err_syntax      ; longer than 16
                MOVE    R3, TEXT_B+4*OPS+KEYWORDS
                CLR     R11             ; the index
:
                MOVE    R5, R9
                CALL    match
        ?Z      JMP     :+
                MOVE    R11++, R11
                TST     @R3
        ?!Z     JMP     :-
                JMP     tok_var
:
                CMP     R11, N_STMT
        ?!C     JMP     tok_kwtok
                ADD     @V_KW, R11, 1
                SHL     R1, R11, 8
                OR      R1, R1, R4
                OR      @R8++, R1, K_KW*K
                MOVE    R7, K_DATA*K
                CMP     R11, I_DATA
        ?Z      JMP     tok_pack
                MOVE    R7, K_REM*K
                CMP     R11, I_REM
        ?Z      JMP     tok_pack
                CMP     R11, I_FIND
        ?!Z     CMP     R11, I_CHANGE
        ?!Z     JMP     tok_next
                MOVE    R6, R8          ; FIND, CHANGE: the rest of the line as it is
                MOVE    R8++, R8
                CLR     R2
:
                MOVE[M] R1, @R5++
        ?Z      JMP     :+
                CMP     R8, @V_TLIM
        ?!C     JMP     err_long
                MOVE    @R8++, R1
                MOVE    R2++, R2
                JMP     :-
:
                MOVE    @R8++, R0
                ADD     @R6, R2, K_FTXT*K
                MOVE    @R8, R0
                RET
; A keyword that is no statement, its token from KW_TOK, and an ELSE
; that starts the line a block's, T_BELSE, with its word
tok_kwtok
                MOVE    R1, @KW_TOK-N_STMT[R11]
                CMP     R1, T_ELSE
        ?Z      CMP     R8, @V_TBEG
        ?!Z     JMP     :+
                MOVE    @R8++, T_BELSE
                MOVE    R1, R0          ; its word
:
                MOVE    @R8++, R1
                CMP     R1, T_THEN
        ?Z      MOVE    @V_TTHEN, R8
                JMP     tok_next
; REM's text, the rest of the line, and DATA's, up to the end or a colon
; that is not in quotes, packed four characters a word, the first in
; bits 7..0, and a 0 byte after it (issue #209): R7 the kind, K_REM*K or
; K_DATA*K. The tokenizer packs with shifts, as no byte window reaches
; V_TOK.
tok_pack
                MOVE    R6, R8
                MOVE    R8++, R8
                CLR     R2              ; the length
                CLR     R3              ; 1 in quotes
                CLR     R4              ; the shift
:
                MOVE[M] R1, @R5
        ?Z      JMP     :+
                CMP     R7, K_DATA*K
        ?!Z     JMP     tp_put
                CMP     R1, 0x22
        ?Z      XOR     R3, R3, 1
                CMP     R1, 0x3A        ; :
        ?Z      TST     R3
        ?Z      JMP     :+
tp_put
                TST     R4
        ?!Z     JMP     tp_or
                CMP     R8, @V_TLIM     ; a new word
        ?!C     JMP     err_long
                MOVE    @R8, R0
tp_or
                SHL     R1, R1, R4
                OR      @R8, @R8, R1
                MOVE    R5++, R5
                MOVE    R2++, R2
                ADD     R4, R4, 8
                CMP     R4, 32
        ?Z      CLR     R4
        ?Z      MOVE    R8++, R8
                JMP     :-
:
                TST     R4              ; the 0 byte, a word of its own
        ?Z      MOVE    @R8, R0         ; after four characters
                MOVE    R8++, R8
                ADD     @R6, R2, R7
                CMP     R7, K_DATA*K
        ?Z      JMP     tok_next
                MOVE    @R8, R0         ; REM: the end of the line
                RET
tok_var
                ADD     R5, R9, R10
                CLR     R7              ; 1 after a $ or a %
                CMP     @R5, 0x24       ; $: a string's name
        ?Z      OR      R10, R10, STRING
        ?Z      ONE     R7
                CMP     @R5, 0x25       ; %: a whole number's
        ?Z      OR      R10, R10, WHOLE
        ?Z      ONE     R7
                AND     R1, R10, NAME_LEN  ; FN and more: a function's name
                CMP     R1, 3
        ?C      JMP     :+
                AND     R1, @R9, 0xDF
                CMP     R1, 0x46        ; F
        ?Z      AND     R1, @1[R9], 0xDF
        ?Z      CMP     R1, 0x4E        ; N
        ?Z      OR      R10, R10, FUNC
:
                AND     R1, R10, NAME_LEN  ; PROC and more: a procedure's
                CMP     R1, 5
        ?C      JMP     tv_store
                AND     R1, @R9, 0xDF
                CMP     R1, 0x50        ; P
        ?Z      AND     R1, @1[R9], 0xDF
        ?Z      CMP     R1, 0x52        ; R
        ?Z      AND     R1, @2[R9], 0xDF
        ?Z      CMP     R1, 0x4F        ; O
        ?Z      AND     R1, @3[R9], 0xDF
        ?Z      CMP     R1, 0x43        ; C
        ?Z      OR      R10, R10, FUNC
tv_store
                AND     R1, R10, FUNC+WHOLE
                CMP     R1, FUNC+WHOLE
        ?Z      JMP     err_syntax      ; no % in a function's name
                MOVE    R11, @V_STORE   ; not 0 to make the variable: in a
                MOVE    R2, @-1[R8]     ; line to store, after GET, INPUT,
                AND     R3, R2, 0xFFFFFF00  ; READ, or RCURSOR, or after a comma of DOPEN, or with = after it, at the
                CMP     R3, K_KW*K+I_INPUT*0x100  ; start of a statement
        ?!Z     CMP     R3, K_KW*K+I_GET*0x100
        ?!Z     CMP     R3, K_KW*K+I_GETKEY*0x100
        ?!Z     CMP     R3, K_KW*K+I_READ*0x100
        ?!Z     CMP     R3, K_KW*K+I_RCURSOR*0x100
        ?Z      ONE     R11
                CMP     R2, T_COMMA     ; and after a comma of INPUT, READ,
        ?!Z     JMP     :+              ; RCURSOR, or DOPEN, whose W is a name,
                CMP     @V_KW, I_INPUT+1  ; or of TCP, whose K is a variable
        ?!Z     CMP     @V_KW, I_READ+1
        ?!Z     CMP     @V_KW, I_RCURSOR+1
        ?!Z     CMP     @V_KW, I_DOPEN+1
        ?!Z     CMP     @V_KW, I_TCP+1
        ?Z      ONE     R11
:
                ADD     R1, R5, R7
:
                CMP     @R1, 0x20
        ?Z      MOVE    R1++, R1
        ?Z      JMP     :-
                AND[M]  R0, R10, FUNC
        ?!Z     JMP     tv_name
                CMP     @R1, 0x28       ; (: an array's name
        ?!Z     JMP     tv_eq
                OR      R10, R10, ARRAY
                MOVE    R2, @-1[R8]
                AND     R3, R2, 0xFFFFFF00
                CMP     R3, K_KW*K+I_DIM*0x100
        ?Z      ONE     R11
                CMP     R2, T_COMMA
        ?Z      CMP     @V_KW, I_DIM+1
        ?Z      ONE     R11
                JMP     :+
tv_eq
                CMP     @R1, 0x3D       ; =, or += and -=
        ?Z      JMP     :+
                CMP     @1[R1], 0x3D
        ?!Z     JMP     :++
                CMP     @R1, 0x2B
        ?!Z     CMP     @R1, 0x2D
        ?!Z     JMP     :++
:
                CMP     R8, V_TOK
        ?Z      ONE     R11
                MOVE    R2, @-1[R8]
                CMP     R2, T_COLON
        ?!Z     CMP     R2, T_THEN
        ?!Z     CMP     R2, T_ELSE
        ?Z      ONE     R11
                AND     R2, R2, 0xFFFFFF00
                CMP     R2, K_KW*K+I_LET*0x100
        ?!Z     CMP     R2, K_KW*K+I_FOR*0x100
        ?Z      ONE     R11
:
tv_name
                MOVE    R2, V_PNAME     ; the name, packed in upper case
                MOVE    @R2, R0
                MOVE    @1[R2], R0
                MOVE    @2[R2], R0
                MOVE    @3[R2], R0
                MOVE    R3, R9
                CLR     R4              ; the shift
:
                MOVE    R1, @R3++
                CMP     R1, 0x61        ; a
        ?!C     AND     R1, R1, 0xDF
                SHL     R1, R1, R4
                OR      @R2, @R2, R1
                ADD     R4, R4, 8
                CMP     R4, 32
        ?Z      CLR     R4
        ?Z      MOVE    R2++, R2
                CMP     R3, R5
        ?!Z     JMP     :-
                CALL    var_find
                ADD     R5, R5, R7      ; after the $ or the %
                SUB     R1, R1, @V_PEND
                SHR     R2, R10, 8
                AND     R2, R2, 7       ; not WHOLE
                OR      @R8++, R1, @VAR_KINDS[R2]
                JMP     tok_next
; The kinds of a name's token, by its bits ARRAY, STRING, and FUNC
VAR_KINDS
                .DAT    K_VAR*K, K_ARR*K, K_SVAR*K, K_SARR*K, K_UFN*K, 0, K_SFNU*K

; var_find: R1 = the variable of the name at V_PNAME, of length R10,
; with ARRAY for an array's, STRING for a string's, and WHOLE for one
; with %, found, or made at
; V_VEND when R11 is not 0, else V_PEND + NO_VAR. Uses R1-R4, R6, and
; R12.
var_find
                AND     R6, R10, NAME_LEN
                ADD     R6, R6, 3
                SHR     R6, R6, 2       ; the name's words
                MOVE    R1, @V_PEND
                MOVE    R4, @V_VEND
var_next
                CMP     R1, R4
        ?!C     JMP     var_new
                MOVE    R2, @2[R1]      ; the length, ARRAY, STRING, and WHOLE
                AND[M]  R3, R2, NAME_LEN
        ?Z      JMP     var_cut
                CMP     R3, 17
        ?!C     JMP     var_cut
                CMP     R2, R10
        ?!Z     JMP     var_skip
                CLR     R3
:
                ADD     R12, R1, R3
                CMP     @3[R12], @V_PNAME[R3]
        ?!Z     JMP     var_skip
                MOVE    R3++, R3
                CMP     R3, R6
        ?!Z     JMP     :-
                RET                     ; found
var_skip
                AND     R2, R2, NAME_LEN
                ADD     R2, R2, 3
                SHR     R2, R2, 2
                ADD     R1, R1, R2
                ADD     R1, R1, 3
                JMP     var_next
var_cut
                MOVE    @V_VEND, R1     ; a length of 0 or above 16: the table ends here,
                MOVE    @V_AEND, R1     ; and the arrays go
var_new
                TST     R11
        ?Z      ADD     R1, @V_PEND, NO_VAR
        ?Z      RET
                ADD     R3, R6, 3       ; the words of the new variable
                ADD     R4, @V_AEND, R3
                PUSH    R3
                MOVE    R3, R4
                CALL    room
                PUSH    R1
                PUSH    R4
                CALL    fn_moved        ; the code that has their place goes
                POP     R4
                POP     R1
                POP     R3
                MOVE    @V_AEND, R4     ; the arrays move up
                PUSH    R1
                PUSH    R5
                ADD     R2, R1, R3
                MOVE    @V_VEND, R2
                SUB     R3, R4, R3
                CALL    mem_move
                POP     R5
                POP     R1
                MOVE    @R1, R0
                MOVE    @1[R1], 0xFFFFFFFF  ; not assigned
                MOVE    @2[R1], R10
                CLR     R3
:
                ADD     R12, R1, R3
                MOVE    @3[R12], @V_PNAME[R3]
                MOVE    R3++, R3
                CMP     R3, R6
        ?!Z     JMP     :-
                RET

; A number in decimal or in hex. A decimal one is up to 16 significant
; digits in BCD, R1:R2, right-aligned, the count R3 of them, and the
; power of ten R4 of the last; the 17th digit, R7, or -1, rounds the
; 16th. R6 is not 0 after the point, R9 after a digit, and R10 after a
; point or an exponent, which make the number a K_NUM.
tok_number
                CMP     R8, V_TOK
        ?Z      JMP     :+
                MOVE    R2, @-1[R8]     ; after GOTO, GOSUB, RUN, RESTORE, TRAP,
                CMP     R2, T_THEN      ; RESUME, THEN, or ELSE a line number
        ?!Z     CMP     R2, T_ELSE
        ?Z      JMP     tok_line
                CMP     R2, T_COMMA     ; and after a comma that a line
        ?!Z     JMP     tn_kw           ; number has before it, in ON's list
                MOVE[M] R2, @-2[R8]
        ?!Z     JMP     :+
                SHR     R2, @-3[R8], 24
                CMP     R2, K_LINE
        ?Z      JMP     tok_line
                JMP     :+
tn_kw
                AND     R2, R2, 0xFFFFFF00
                CMP     R2, K_KW*K+I_GOTO*0x100
        ?!Z     CMP     R2, K_KW*K+I_GOSUB*0x100
        ?!Z     CMP     R2, K_KW*K+I_RUN*0x100
        ?!Z     CMP     R2, K_KW*K+I_RESTORE*0x100
        ?!Z     CMP     R2, K_KW*K+I_TRAP*0x100
        ?!Z     CMP     R2, K_KW*K+I_RESUME*0x100
        ?Z      JMP     tok_line
:
                CMP     R1, 0x30
        ?!Z     JMP     :+
                AND     R2, @1[R5], 0xDF
                CMP     R2, 0x58        ; X
        ?Z      JMP     tok_hex
                CMP     R2, 0x42        ; B
        ?Z      JMP     tok_bin
:
                CLR     R1
                CLR     R2
                CLR     R3
                CLR     R4
                CLR     R6
                NOT     R7, R0
                CLR     R9
                CLR     R10
tok_digit
                MOVE    R12, @R5
                CMP     R12, 0x2E       ; .
        ?!Z     JMP     :+
                TST     R6
        ?!Z     JMP     tok_numend      ; a second point
                ONE     R6
                ONE     R10
                MOVE    R5++, R5
                JMP     tok_digit
:
                SUB     R12, R12, 0x30
                CMP     R12, 10
        ?!C     JMP     tok_numend
                ONE     R9
                MOVE    R5++, R5
                OR[M]   R0, R3, R12
        ?!Z     JMP     :+
                TST     R6              ; a leading 0
        ?!Z     DEC     R4, R4
                JMP     tok_digit
:
                CMP     R3, 16
        ?!C     JMP     :+
                SHL     R1, R1, 4       ; R1:R2 times 16 plus the digit
                SHR     R11, R2, 28
                OR      R1, R1, R11
                SHL     R2, R2, 4
                OR      R2, R2, R12
                MOVE    R3++, R3
                TST     R6
        ?!Z     DEC     R4, R4
                JMP     tok_digit
:
                TST     R7              ; a digit after the 16th
        ?N      MOVE    R7, R12
                TST     R6
        ?Z      MOVE    R4++, R4
                JMP     tok_digit
tok_numend
                TST     R9
        ?Z      JMP     err_syntax      ; a point alone
                AND     R12, @R5, 0xDF
                CMP     R12, 0x45       ; E
        ?!Z     JMP     tok_digits
                ONE     R10             ; 1 for +, 2 for -
                MOVE    R5++, R5
                MOVE    R12, @R5
                CMP     R12, 0x2D       ; -
        ?Z      MOVE    R10, 2
        ?!Z     CMP     R12, 0x2B       ; +
        ?Z      MOVE    R5++, R5
                CLR     R9              ; the exponent, up to 9999
                MOVE    R6, R5
:
                SUB     R12, @R5, 0x30
                CMP     R12, 10
        ?!C     JMP     :+
                MOVE    R5++, R5
                CMP     R9, 1000
        ?!C     MOVE    R9, 999
                DBL     R11, R9         ; 10 * R9 + the digit
                SHL     R9, R9, 3
                ADD     R9, R9, R11
                ADD     R9, R9, R12
                JMP     :-
:
                CMP     R5, R6
        ?Z      JMP     err_syntax      ; an E without digits
                CMP     R10, 2
        ?Z      SUB     R4, R4, R9
        ?!Z     ADD     R4, R4, R9
tok_digits
                MOVE    R12, @R5        ; no letter, digit, or point after it
                SUB     R11, R12, 0x30
                CMP     R11, 10
        ?C      JMP     err_syntax
                AND     R11, R12, 0xDF
                SUB     R11, R11, 0x41
                CMP     R11, 26
        ?C      JMP     err_syntax
                CMP     R12, 0x2E
        ?Z      JMP     err_syntax
                TST     R7
        ?!N     CMP     R7, 5
        ?N      JMP     :+              ; no rounding
        ?C      JMP     :+
                ONE     R12             ; R1:R2 plus 1, in BCD
                CALL    bcd_inc
                MOVE    R9, R2
                MOVE    R2, R1
                CALL    bcd_inc
                MOVE    R1, R2
                MOVE    R2, R9
                TST     R12
        ?!Z     MOVE    R1, 0x10000000  ; 16 nines and 1: 10^16
        ?!Z     MOVE    R4++, R4
:
                ADD     R4, R4, R3      ; the exponent of the first digit
                DEC     R4, R4
                TST     R3
        ?Z      CLR     R4
:
                CMP     R3, 16          ; left-aligned
        ?Z      JMP     :+
                SHL     R1, R1, 4
                SHR     R11, R2, 28
                OR      R1, R1, R11
                SHL     R2, R2, 4
                MOVE    R3++, R3
                JMP     :-
:
                MOVE    @FPU_X_LO, R2
                MOVE    @FPU_X_HI, R1
                MOVE    @FPU_CMD, FPU_FROMBCD
                SUB     @FPU_X_W, R4, 15
                MOVE    @FPU_CMD, FPU_SCALE10
                PUSH    R1
                CALL    check_flags
                POP     R1
                TST     R10
        ?!Z     JMP     :+
                AND[M]  R0, @FPU_STATUS, FPU_FITS
        ?Z      JMP     :+
                MOVE    R3, @FPU_X_W    ; a whole number in a word
                MOVE    @FPU_CMD, FPU_DROP
                CMP     R3, 0x1000000
        ?C      OR      @R8++, R3, K_SMALL*K
        ?C      JMP     tok_next
                MOVE    @R8++, K_WORD*K
                MOVE    @R8++, R3
                JMP     tok_next
:
                AND     R4, R4, 0xFFFF
                OR      @R8++, R4, K_NUM*K
                MOVE    @R8++, @FPU_X_LO
                MOVE    @R8++, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    @R8++, R2
                MOVE    @R8++, R1
                JMP     tok_next

; A line number, digits only, and no letter, digit, or point after it
tok_line
                MOVE    R6, R5
                CALL    get_lineno
                CMP     R5, R6
        ?Z      JMP     err_syntax      ; no digit
                MOVE    R1, @R5
                CALL    dval
        ?C      JMP     err_syntax
                CMP     R1, 0x2E
        ?Z      JMP     err_syntax
                OR      @R8++, R3, K_LINE*K
                MOVE    @R8++, R0
                JMP     tok_next

; A number in hex after 0x or 0X, of at most 8 significant digits, or
; in binary after 0b or 0B, of at most 32 (issue #206): R4 the bits of a
; digit, R7 the digits' base, and R9 the shift that leaves the bits that
; would go past 32
tok_hex
                MOVE    R4, 4
                JMP     :+
tok_bin
                ONE     R4
:
                ONE     R7
                SHL     R7, R7, R4
                MOVE    R9, 32
                SUB     R9, R9, R4
                ADD     R5, R5, 2
                MOVE    R6, R5
                CLR     R3
:
                MOVE    R1, @R5
                CALL    dval
                CMP     R2, R7
        ?!C     JMP     :+
                SHR[M]  R0, R3, R9
        ?!Z     JMP     err_quant       ; 33 bits or more
                SHL     R3, R3, R4
                OR      R3, R3, R2
                MOVE    R5++, R5
                JMP     :-
:
                CMP     R5, R6
        ?Z      JMP     err_syntax      ; no digits
                CMP     R2, 36
        ?C      JMP     err_syntax      ; a letter or a digit after it
                CMP     @R5, 0x2E
        ?Z      JMP     err_syntax
                MOVE    R1, K_HEX*K
                CMP     R4, 1
        ?!Z     JMP     :+
                SUB     R2, R5, R6      ; the digits typed
                CMP     R2, 33
        ?!C     MOVE    R2, 32
                OR      R1, R2, K_HEX*K+HEX_BIN
:
                MOVE    @R8++, R1
                MOVE    @R8++, R3
                JMP     tok_next

; bcd_inc: R2 plus the carry R12, 0 or 1, in BCD, and R12 the carry out.
; Uses R6 and R11.
bcd_inc
                MOVE    R11, 8
:
                AND     R6, R2, 0xF
                TST     R12
        ?Z      JMP     :+
                CMP     R6, 9
        ?Z      AND     R2, R2, 0xFFFFFFF0
        ?!Z     MOVE    R2++, R2
        ?!Z     CLR     R12
:
                ROR     R2, R2, 4
                DEC[M]  R11, R11
        ?!Z     JMP     :--
                RET

; The evaluator. eval_num: an expression from R8, its value on the FPU's
; stack, with its flags checked. eval_word: the same, as a signed word in
; R1, taken off the stack. Both use R1-R7 and R9. flag_word: that of a
; number there already, for compiled code (basic_comp.nasm), which reads
; the flags and the class at once, as a RET costs as much as 7
; instructions. Uses R1. word_err: the error of one that fails, that
; of the flags first.
flag_word
                AND     R1, @FPU_STATUS, 0xF00+FPU_FITS
                CMP     R1, FPU_FITS
        ?!Z     JMP     word_err
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                RET
word_err
                CALL    check_flags     ; which returns when there is none
                JMP     err_quant
eval_word
                CALL    eval_num
x_word
                AND[M]  R0, @FPU_STATUS, FPU_FITS
        ?Z      JMP     err_quant
                MOVE    R1, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                RET
eval_num
                CLR     R9
                CALL    expr
; check_flags: the error of the FPU's flags, if any. Uses R1.
check_flags
                AND[M]  R1, @FPU_STATUS, 0xF00
        ?Z      RET
                AND[M]  R0, R1, 0x800   ; stack fault
        ?!Z     JMP     err_complex
                AND[M]  R0, R1, 0x200
        ?!Z     JMP     err_div
                AND[M]  R0, R1, 0x400
        ?!Z     JMP     err_over
                JMP     err_quant

; expr: an operand, then the operators of precedence R9 and more, each
; with an operand of its precedence plus 1, so that they group to the
; left. expr_more: the operators alone, after an operand on the stack.
expr
                CMP     SP, @V_ELIM
        ?C      JMP     err_complex
                PUSH    R9
                CALL    primary
expr_op
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_OP
        ?!Z     JMP     :+
                SHR     R3, R1, 16
                AND     R3, R3, 0x7F
                CMP     R3, @SP
        ?C      JMP     :+              ; it binds less
                MOVE    R8++, R8
                PUSH    R1
                MOVE    R9++, R3
                CALL    expr
                POP     R1
                AND[M]  R0, R1, P_DIVIDES
        ?!Z     AND[M]  R0, @FPU_STATUS, FPU_ZERO
        ?!Z     JMP     err_div
                AND     @FPU_CMD, R1, 0xFFFF
                JMP     expr_op
:
                POP     R9
                RET
expr_more
                PUSH    R9
                JMP     expr_op

; primary: an operand, by the kind of its token
primary
                MOVE    R1, @R8++
                SHR     R2, R1, 24
                CMP     R2, K_ARR
        ?Z      JMP     p_arr
                CMP     R2, K_PRT
        ?!C     JMP     p_more
                JMP     @PRIMS[R2]
PRIMS
                .DAT    err_syntax, p_small, p_word, p_word, p_num, p_scmp, p_var
                .DAT    p_op, p_punct, p_fn, p_not, p_kw
; p_more: a string, compared with another, a function of strings, or one
; of DEF FN
p_more
                CMP     R2, K_SNUM
        ?Z      JMP     p_snum
                CMP     R2, K_UFN
        ?Z      JMP     p_ufn
                CMP     R2, K_SFNU
        ?Z      JMP     p_scmp
                SUB     R3, R2, K_SVAR
                CMP     R3, 3
        ?C      JMP     p_scmp          ; K_SVAR, K_SARR, and K_SFN
                JMP     err_syntax
p_small
                AND     @FPU_X_W, R1, 0xFFFFFF
                RET
p_word
                MOVE    @FPU_X_W, @R8++
                RET
p_num
                MOVE    @FPU_X_LO, @R8++
                MOVE    @FPU_X_HI, @R8++
                ADD     R8, R8, 2
                RET
p_var
                AND     R1, R1, 0xFFFFFF
                CMP     R1, NO_VAR
        ?Z      JMP     err_undef
                ADD     R1, R1, @V_PEND
                CMP     @1[R1], 0xFFFFFFFF
        ?Z      JMP     err_undef
                MOVE    @FPU_X_LO, @R1
                MOVE    @FPU_X_HI, @1[R1]
                RET
p_arr
                CALL    arr_elem
                TST     R1
        ?N      JMP     :+
                MOVE    @FPU_X_LO, @R1
                MOVE    @FPU_X_HI, @1[R1]
                RET
:
                AND     R1, R1, 0x7FFFFFFF  ; a word, of an array with %
                MOVE    @FPU_X_W, @R1
                RET
p_kw
                CMP     R1, T_HIMEM
        ?!Z     JMP     err_syntax
                CALL    himem
                MOVE    @FPU_X_W, R2
                RET
p_op
                CMP     R1, T_MINUS
        ?!Z     CMP     R1, T_PLUS
        ?!Z     JMP     err_syntax
                PUSH    R1
                MOVE    R9, PREC_SIGN
                CALL    expr
                POP     R1
                CMP     R1, T_MINUS
        ?Z      MOVE    @FPU_CMD, FPU_NEG
                RET
p_punct
                CMP     R1, T_LPAR
        ?!Z     JMP     err_syntax
                CLR     R9
                CALL    expr
rpar
                CMP     @R8++, T_RPAR
        ?!Z     JMP     err_syntax
                RET
p_fn
                CMP     R1, T_PI
        ?Z      MOVE    @FPU_CMD, FPU_PI
        ?Z      RET
                CMP     R1, T_TI
        ?Z      JMP     p_ti            ; basic_mach.nasm
                CMP     R1, T_FRAME
        ?Z      JMP     p_frame         ; basic_mach.nasm
                CMP     R1, T_FRAMEL
        ?Z      JMP     p_framel        ; basic_prog.nasm
                CMP     R1, T_RSAMPLE
        ?Z      JMP     p_rsample       ; basic_snd.nasm
                CMP     R1, T_POINTER
        ?Z      JMP     p_pointer       ; basic_mach.nasm
                AND[M]  R0, R1, 0x200000
        ?!Z     JMP     p_er            ; ER and EL, basic_trap.nasm
                PUSH    R1
                AND[M]  R0, R1, FN_TWO
        ?!Z     JMP     p_two
                CALL    paren
                POP     R1
                CMP     R1, T_RND
        ?Z      JMP     rnd
                CMP     R1, T_KEY
        ?Z      JMP     p_key
                CMP     R1, T_JOY
        ?Z      JMP     p_joy
                CMP     R1, T_FRE
        ?Z      JMP     p_fre
                CMP     R1, T_FRAC
        ?Z      ONE     @FPU_X_W        ; FRAC(X), FMOD of X and 1
                AND[M]  R1, R1, 0xFFFF
        ?!Z     MOVE    @FPU_CMD, R1
        ?!Z     RET
p_peek
                CALL    x_word          ; PEEK
                MOVE    @FPU_X_W, @R1
                RET

; p_key: KEY(N), with N on the FPU's stack: -1 while the key with the HID
; ID N is held, bit N mod 32 of the word at KEYS + N / 32 (DEVICES.md
; §14), and else 0. N from 0 to 255; a system without the keys reads 0.
KEYS            .EQU    0xFFFC0000
p_key
                CALL    x_word
                AND[M]  R0, R1, 0xFFFFFF00
        ?!Z     JMP     err_quant
                SHR     R2, R1, 5
                ADD     R2, R2, KEYS
                AND     R1, R1, 31
                SHR     R2, @R2, R1
                AND     R2, R2, 1
                CLR     R1
                SUB     @FPU_X_W, R1, R2
                RET

; p_joy: JOY(N), with N, 1 or 2, on the FPU's stack: the switches of
; joystick N (issue #277), the word at JOYS + N - 1 (DEVICES.md §14), bit
; 0 up, 1 down, 2 left, 3 right, and 4 fire. A board without the
; joysticks reads 0.
JOYS            .EQU    0xFFFC0010
p_joy
                CALL    x_word
                SUB     R1, R1, 1
                AND[M]  R0, R1, 0xFFFFFFFE
        ?!Z     JMP     err_quant
                ADD     R1, R1, JOYS
                MOVE    @FPU_X_W, @R1
                RET

; p_fre: FRE(X), with X on the FPU's stack, which it drops: the words
; free for the variables, the arrays, and the strings, from the end of
; the arrays to the heap's bottom, after a sweep (issue #206)
p_fre
                MOVE    @FPU_CMD, FPU_DROP
                CALL    gc
                MOVE    R1, @V_SBOT
                SUB     @FPU_X_W, R1, @V_AEND
                RET

; p_two: HYPOT(Y, X), ATAN2(Y, X), MIN(A, B), and MAX(A, B), with the
; token on the stack: both pushed, and the FPU's command on them; or SCRCHR(C, R),
; SCRCOL(C, R), RDOT(X, Y), WADD(A, B), ROR(X, N), MULH(A, B), and
; SAR(X, N), whose token has no command
p_two
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CLR     R9
                CALL    expr
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CLR     R9
                CALL    expr
                CALL    rpar
                POP     R1
                AND[M]  R2, R1, 0xFFFF
        ?Z      JMP     p_scr           ; those, basic_mach.nasm
                MOVE    @FPU_CMD, R2
                RET

; rnd: RND(X), with X on the FPU's stack. X < 0 seeds the generator with
; X's 64 bits, so that the same X gives the same numbers after it, and X
; = 0 with two of the board's random words, or the cycle counter's where
; they read 0; X > 0 leaves it. A seed is XORed with the
; state of the cold start, so that it has as many 1s as 0s, and the
; generator takes RND_MIX steps, so that seeds that differ in a few bits,
; as -1 and -2 do, give numbers that do not. The state is never 0: the
; bits of an X < 0 have bit 63 set, which RND_SEED_HI has clear, and the
; cycle counter would take centuries to reach RND_SEED_HI. Two random
; words are RND_SEED_LO and RND_SEED_HI once in 2^64 times, when every
; number is 0 until the next seed. Then the
; generator's next state S, a xorshift of 64 bits (Marsaglia's 13, 7,
; 17), and S's top 53 bits as a whole number, times 2^-53, both exact, so
; that RND is each multiple of 2^-53 from 0 to below 1, as alike as the
; generator gives them. Uses R1-R5.
rnd
                MOVE    R1, @FPU_STATUS
                MOVE    R2, @FPU_X_LO
                MOVE    R3, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R4, RND_MIX+1
                AND[M]  R0, R1, FPU_ZERO
        ?Z      JMP     :+
                MOVE    R3, @RANDOM
                MOVE[M] R2, @RANDOM
        ?Z      MOVE    R2, @CYCLE_LO   ; no generator, as on an older board
        ?Z      MOVE    R3, @CYCLE_HI
                JMP     :++
:
                AND[M]  R0, R1, FPU_NEGATIVE
        ?!Z     JMP     :+
                MOVE    R2, @V_RND      ; the next step alone
                MOVE    R3, @V_RND+1
                ONE     R4
                JMP     :++
:
                XOR     R2, R2, RND_SEED_LO
                XOR     R3, R3, RND_SEED_HI
:
                SHL     R1, R3, 13      ; S ^= S << 13, R3 the high word, R2 the low
                SHR     R5, R2, 19
                OR      R1, R1, R5
                XOR     R3, R3, R1
                SHL     R1, R2, 13
                XOR     R2, R2, R1
                SHR     R1, R2, 7       ; S ^= S >> 7
                SHL     R5, R3, 25
                OR      R1, R1, R5
                XOR     R2, R2, R1
                SHR     R1, R3, 7
                XOR     R3, R3, R1
                SHL     R1, R3, 17      ; S ^= S << 17
                SHR     R5, R2, 15
                OR      R1, R1, R5
                XOR     R3, R3, R1
                SHL     R1, R2, 17
                XOR     R2, R2, R1
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                MOVE    @V_RND, R2
                MOVE    @V_RND+1, R3
                SHR     R2, R2, 11      ; S >> 11, pushed
                SHL     R1, R3, 21
                OR      @FPU_X_LO, R2, R1
                SHR     @FPU_X_HI, R3, 11
                MOVE    @FPU_CMD, FPU_UTOF
                MOVE    @FPU_X_W, -53
                MOVE    @FPU_CMD, FPU_SCALE2
                RET
p_not
                MOVE    R9, PREC_NOT
                CALL    expr
                MOVE    @FPU_CMD, FPU_NOT
                RET

; paren: ( and an expression and ), on the FPU's stack. paren_word: the
; same, as a word in R1.
paren
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CLR     R9
                CALL    expr
                JMP     rpar
paren_word
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    eval_word
                JMP     rpar

; stmt_end: the end of a statement at R8, where the next statement
; starts, at V_TP, and the return to run_next. Uses R1.
stmt_end
                CALL    at_end
        ?!Z     JMP     err_syntax
                MOVE    @V_TP, R8
                RET

; at_end: Z when the token at R8, R1, ends a statement: the end of the
; line, a colon, or ELSE
at_end
                MOVE    R1, @R8
                TST     R1
        ?!Z     CMP     R1, T_COLON
        ?!Z     CMP     R1, T_ELSE
                RET

; LET V = X, and V = X, which run goes to with R8 at V, a variable or an
; array's element
st_let
                SHR     R2, @R8, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     assign_str
                JMP     assign
st_assign
                CMP     R2, K_ARR
        ?!Z     CMP     @1[R8], T_EQ
        ?!Z     JMP     sa_op
sa_let
                MOVE    @V_KW, I_LET+1  ; for the lines of HELP of LET
assign
                CALL    lvalue
                CMP     @R8++, T_EQ
        ?!Z     JMP     as_op
                PUSH    R1
                CALL    eval_num
                POP     R1
as_store
                CALL    store_var
                JMP     stmt_end
; as_op: V += X and V -= X (issue #206), with R8 after their token: V,
; X, and ADD or SUB
as_op
                MOVE    R3, @-1[R8]
                CMP     R3, T_ADDEQ
        ?!Z     CMP     R3, T_SUBEQ
        ?!Z     JMP     err_syntax
                PUSH    R1
                PUSH    R3
                CALL    load_var
                CALL    eval_num
                POP     R3
                SHR     R3, R3, 16
                AND     @FPU_CMD, R3, 0xFF
                CALL    check_flags
                POP     R1
                JMP     as_store

; sa_op: V += X, else an unknown statement; is_opeq: Z when the token
; after R8 is += or -=. Uses R3.
sa_op
                CALL    is_opeq
        ?Z      JMP     sa_let
                JMP     err_unknown
is_opeq
                MOVE    R3, @1[R8]
                CMP     R3, T_ADDEQ
        ?!Z     CMP     R3, T_SUBEQ
                RET

; lv_def: lvalue of a number's variable or element at R8, where a
; string's is a Type mismatch, and a name with no variable, of a line
; typed, an Undefined variable. Uses R1-R12.
lv_def
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     err_type
                AND     R1, R1, 0xFFFFFF
                CMP     R2, K_VAR
        ?Z      CMP     R1, NO_VAR
        ?Z      JMP     err_undef
                JMP     lvalue

; load_var: the value of the variable or the element at R1, as lvalue
; gives it, on the FPU's stack; a variable never assigned is an
; Undefined variable. Uses R2.
load_var
                TST     R1
        ?N      JMP     :+
                AND     R2, R1, 0x3FFFFFFF
                CMP     @1[R2], 0xFFFFFFFF
        ?Z      JMP     err_undef
                MOVE    @FPU_X_LO, @R2
                MOVE    @FPU_X_HI, @1[R2]
                RET
:
                AND     R2, R1, 0x7FFFFFFF  ; a word, of an array with %
                MOVE    @FPU_X_W, @R2
                RET

; SWAP V, W: the values of the two variables or elements exchanged, each
; stored as an assignment stores it; SWAP V$, W$ in basic_str.nasm,
; swap_str (issue #206)
st_swap
                SHR     R2, @R8, 24
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     swap_str
                CALL    lv_def
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    lv_def
                PUSH    R1
                CALL    stmt_end
                MOVE    R1, @1[SP]
                CALL    load_var
                MOVE    R1, @SP
                CALL    load_var
                POP     R3
                POP     R1
                PUSH    R3
                CALL    store_var       ; V the value of W
                POP     R1
                JMP     store_var       ; and W that of V

; POKE A, X: X to the word at A
bas_poke
                MOVE    @R1, R2
                RET

; PRINT and ?: the items, strings and numbers, each an expression of
; either (eval_any), with ; between them, or a
; comma, which goes to the next column of 8, and TAB(N), which goes to
; column N, and SPC(N), N blanks. A ; or a comma at the end leaves the
; cursor after the last item; else a CR LF ends the line. All of it goes
; through putc, and so into a WINDOW, whose columns count from its left
; edge. PRINT#
; writes a file (basic_file.nasm, pr_file).
st_printk
                CMP     @R8, T_HASH
        ?Z      JMP     pr_file
st_print
                CALL    at_end
        ?Z      JMP     pr_end
                CMP     R1, T_SEMI
        ?Z      JMP     pr_next
                CMP     R1, T_COMMA
        ?Z      JMP     pr_comma
                SHR     R2, R1, 24
                CMP     R2, K_PRT
        ?Z      JMP     pr_tab
                CALL    eval_any
        ?Z      JMP     pr_str
                CALL    put_num
                JMP     st_print
pr_end
                CALL    put_eol
                JMP     stmt_end
; put_eol: CR LF with putc, and so in a WINDOW too. Uses R1-R4.
put_eol
                MOVE    R1, 0x0D
                CALL    putc
                MOVE    R1, 0x0A
                JMP     putc            ; which returns to the caller
pr_comma
                MOVE    R1, 0x20
                CALL    putc
                CALL    pr_col
                AND[M]  R0, R1, 7
        ?!Z     JMP     pr_comma
pr_next
                MOVE    R8++, R8
                CALL    at_end
        ?Z      JMP     stmt_end
                JMP     st_print
pr_str
                CALL    s_top
                DEC     @V_SSP, @V_SSP
                MOVE    R5, R1
                MOVE    R6, R2
:
                DEC[M]  R6, R6
        ?N      JMP     st_print
                MOVE    R1, @R5++
                CALL    putc
                JMP     :-
pr_tab
                MOVE    R8++, R8
                PUSH    R1
                CALL    paren_word
                MOVE    R7, R1
                CMP     R7, 256
        ?!C     JMP     err_quant       ; not 0 to 255
                POP     R1
                CMP     R1, T_TAB
        ?!Z     JMP     :+
                CALL    pr_col
                SUB[M]  R7, R7, R1
        ?N      CLR     R7
:
                TST     R7
        ?Z      JMP     st_print
                MOVE    R1, 0x20
                CALL    putc
                DEC     R7, R7
                JMP     :-
; pr_col: R1 PRINT's column, the cursor's on the screen, or in a WINDOW
; from its left edge. Uses R1 and R2.
pr_col
                MOVE[M] R2, @V_WIN
        ?Z      JMP     SCR_GETXY
                AND     R1, @V_WCUR, 0xFFFF
                AND     R2, R2, 0x7F
                SUB     R1, R1, R2
                RET

; put_num: X, taken off the FPU's stack, as %.15G writes it: DIGITS 15
; with the trailing zeros dropped, in fixed notation for the exponents
; -4 to 14, and else in E notation, with a sign and two digits at least.
; A zero, -0 too, is 0. Uses R1-R7 and R9-R12.
put_num
                MOVE    R1, @FPU_STATUS
                AND[M]  R0, R1, FPU_ZERO
        ?!Z     MOVE    @FPU_CMD, FPU_DROP
        ?!Z     MOVE    R1, 0x30
        ?!Z     JMP     putc            ; which returns to the caller
                AND[M]  R0, R1, FPU_NEGATIVE
        ?!Z     MOVE    R1, 0x2D        ; -
        ?!Z     CALL    putc
                MOVE    @FPU_CMD, FPU_DIGITS15
                MOVE    R7, @FPU_X_W    ; the exponent
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R10, @FPU_X_LO  ; the digits, R9:R10
                MOVE    R9, @FPU_X_HI
                MOVE    @FPU_CMD, FPU_DROP
; put_bcd: the 16 digits in BCD R9:R10, the first in bits 31..28 of R9,
; not all 0, with the exponent R7 of the first, as put_num writes them.
; Uses R1-R7 and R9-R12.
put_bcd
                MOVE    R1, R10         ; R11 the digits without the trailing zeros
                MOVE    R2, R9
                MOVE    R11, 16
:
                AND[M]  R0, R1, 0xF
        ?!Z     JMP     :+
                SHR     R1, R1, 4
                SHL     R3, R2, 28
                OR      R1, R1, R3
                SHR     R2, R2, 4
                DEC     R11, R11
                JMP     :-
:
                ADD     R1, R7, 4
                CMP     R1, 19
        ?!C     JMP     pn_exp
                TST     R7
        ?N      JMP     pn_small
                MOVE    R12++, R7       ; the digits before the point
                SUB     R11, R11, R12
                CALL    put_digits
                TST     R11
        ?N      RET
        ?Z      RET
                JMP     pn_frac
pn_small
                MOVE    R1, 0x30        ; 0.
                CALL    putc
                MOVE    R1, 0x2E
                CALL    putc
                NOT     R12, R7         ; -e - 1 zeros
:
                TST     R12
        ?Z      JMP     :+
                MOVE    R1, 0x30
                CALL    putc
                DEC     R12, R12
                JMP     :-
:
                MOVE    R12, R11
                JMP     put_digits      ; which returns to the caller
pn_exp
                ONE     R12
                CALL    put_digits
                DEC[M]  R11, R11
        ?!Z     CALL    pn_frac
                MOVE    R1, 0x45        ; E
                CALL    putc
                MOVE    R1, 0x2B        ; +
                TST     R7
        ?N      MOVE    R1, 0x2D        ; -
        ?N      SUB     R7, R0, R7
                CALL    putc
                CMP     R7, 10
        ?C      MOVE    R1, 0x30
        ?C      CALL    putc
                MOVE    R1, R7
                JMP     putdec          ; which returns to the caller
pn_frac
                MOVE    R1, 0x2E        ; the point, and R11 digits
                CALL    putc
                MOVE    R12, R11
; put_digits: the first R12 digits of R9:R10, which move up. Uses R1-R6.
put_digits
:
                TST     R12
        ?Z      RET
                SHR     R1, R9, 28
                SHL     R9, R9, 4
                SHR     R2, R10, 28
                OR      R9, R9, R2
                SHL     R10, R10, 4
                ADD     R1, R1, 0x30
                CALL    putc
                DEC     R12, R12
                JMP     :-

; put_fix: X, taken off the FPU's stack, rounded to R2 decimals, 0 to
; 15, and written with all of them, as C's %.Df: DIGITS n, n the digits
; before the point and R2, which may round up to one digit more, as 9.996
; does to 10.00. When n is above 15, as PRINT writes it; when n is below
; 0, X rounds to 0; and when n is 0, to 10^-R2 or to 0, as |X| 10^(R2+1)
; is above 5 or not, and a half to 0, as DIGITS rounds a tie to even.
; XMUL gives that product exactly, rounded and with its error, as 15
; digits do not tell 0.05, which is above the half, from a half. A
; result of 0 has no sign (issue #206). With R2 < 0, put_num. Uses
; R1-R7 and R9-R12.
put_fix
                TST     R2
        ?N      JMP     put_num
                MOVE    R11, R2         ; the decimals
                MOVE    R12, @FPU_STATUS
                CLR     R9              ; a result of 0,
                CLR     R10
                SUB     R7, R0, R11     ; with its last digit at 10^-D
                AND[M]  R0, R12, FPU_ZERO
        ?!Z     JMP     pf_drop
                MOVE    @FPU_CMD, FPU_DUP
                MOVE    @FPU_CMD, FPU_DIGITS15
                ADD     R5, R11, @FPU_X_W
                MOVE    R5++, R5        ; n
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    @FPU_CMD, FPU_DROP
                DEC[M]  R0, R5
        ?N      JMP     pf_small
                CMP     R5, 16
        ?!C     JMP     put_num
                SHL     R5, R5, 8
                OR      @FPU_CMD, R5, FPU_DIGITS
                MOVE    R7, @FPU_X_W
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R10, @FPU_X_LO
                MOVE    R9, @FPU_X_HI
                JMP     pf_drop
pf_small
                TST     R5
        ?!Z     JMP     pf_drop         ; n < 0: 0
                MOVE    @FPU_CMD, FPU_ABS
                MOVE    @FPU_X_W, 1
                ADD     @FPU_X_W, R11, 1
                MOVE    @FPU_CMD, FPU_SCALE10  ; 10^(D+1), which is exact
                MOVE    @FPU_CMD, FPU_XMUL  ; |X| 10^(D+1), and its error,
                MOVE    R1, @FPU_STATUS
                MOVE    @FPU_CMD, FPU_DROP
                MOVE    R4, @FPU_X_HI
                MOVE    R6, @FPU_X_LO
                AND[M]  R0, R1, FPU_ZERO+FPU_NEGATIVE
        ?Z      OR      R6, R6, 1       ; which, above 0, is a bit more
                CMP     R4, 0x40140000  ; against 5
        ?Z      TST     R6
        ?Z      JMP     pf_drop         ; a half, to the even 0
        ?!C     MOVE    R9, 0x10000000  ; 10^-D
pf_drop
                MOVE    @FPU_CMD, FPU_DROP
                AND[M]  R0, R12, FPU_NEGATIVE
        ?Z      JMP     :+
                OR[M]   R0, R9, R10
        ?!Z     MOVE    R1, 0x2D        ; -
        ?!Z     CALL    putc
:
                TST     R7
        ?N      ADD     R11, R11, R7
        ?N      MOVE    R11++, R11      ; the digits after the zeros
        ?N      JMP     pn_small
                MOVE    R12++, R7
                CALL    put_digits
                TST     R11
        ?!Z     JMP     pn_frac
                RET

; The errors: each a message, after a CR LF if the cursor is not in
; column 0. A Syntax error in a statement shows its lines of HELP too,
; and one before a statement's keyword says that HELP lists them.
err_unknown
                MOVE    R1, S_UNKNOWN
                JMP     err
; err_name: a Syntax error at the token R1, or at R8 from err_name8,
; where a variable's name goes. A keyword there, a name that a later
; version made one, is named in the error (issue #164): its token is
; kept in V_EKW for put_msg. Its number is 11, as any Syntax error's.
err_name8
                MOVE    R1, @R8
err_name
                SHR     R2, R1, 24
                SHR     R3, KW_KINDS, R2
                AND[M]  R0, R3, 1
        ?Z      JMP     err_syntax
                CMP     R2, K_OP
        ?!Z     JMP     :++
                MOVE    R3, KW_TOK      ; AND, OR, XOR, DIV, and MOD, not + or <
:
                CMP     R3, KW_TOK_END
        ?Z      JMP     err_syntax
                CMP     @R3++, R1
        ?!Z     JMP     :-
:
                MOVE    @V_EKW, R1
                MOVE    R1, S_SYNTAX
                JMP     err
; The kinds of the tokens of keywords, a bit each, K_OP's only some
KW_KINDS        .EQU    0x80+0x200+0x400+0x800+0x1000+0x2000+0x80000+0x100000
err_syntax
                CLR     @V_EKW
                MOVE    R1, S_SYNTAX
                JMP     err
err_quant
                MOVE    R1, S_QUANT
                JMP     err
err_div
                MOVE    R1, S_DIVZERO
                JMP     err
err_over
                MOVE    R1, S_OVERFLOW
                JMP     err
err_complex
                MOVE    R1, S_COMPLEX
                JMP     err
err_undef
                MOVE    R1, S_UNDEF
                JMP     err
err_memory
                MOVE    R1, S_MEMORY
                JMP     err
err_line
                MOVE    R1, S_LINE
                JMP     err
err_next
                MOVE    R1, S_NEXT
                JMP     err
err_return
                MOVE    R1, S_RETNG
                JMP     err
err_array
                MOVE    R1, S_ARRAY
                JMP     err
err_subscript
                MOVE    R1, S_SUBSCR
                JMP     err
err_redim
                MOVE    R1, S_REDIM
                JMP     err
err_cont
                MOVE    R1, S_CONT
                JMP     err
err_long
                MOVE    R1, S_LONG
                JMP     err
err_nonum
                MOVE    R1, S_NONUM
                JMP     err
err_char
                MOVE    R1, S_CHAR
err
                MOVE    @FPU_CMD, FPU_CLEAR
                CLR     @V_SSP
                MOVE    SP, STACK
                CALL    w_out           ; a compiled function's words (basic_comp.nasm)
                TST     @V_ETOK         ; in the line typed: where, for ed_redo,
        ?Z      JMP     :+
                MOVE    @V_EPOS, R5
                CLR     @V_ETOK
                MOVE    R7, R1
                MOVE    R8, V_TOK+TOK_MAX  ; and the typed lines before it gone, as
                CALL    typed_gone      ; the tokenizer wrote over their tokens
                MOVE    R1, R7
:
                MOVE[M] R8, @V_REDO
        ?!Z     JMP     in_redo         ; in INPUT's line
                CMP     R1, S_SYNTAX
        ?Z      TST     @V_KW
        ?Z      TST     @V_EKW          ; nor one that names a keyword
        ?Z      MOVE    R1, S_UNKNOWN   ; not in a statement
                MOVE    R7, R1
                CALL    hue_off         ; the user's color, after a listing's
                CALL    trap            ; ER and EL, and the TRAP's line (basic_trap.nasm)
                CALL    gr_stop         ; the text, before the message (basic_mach.nasm)
                PUSH    R7
                CALL    tr_level        ; the frames as a TRAP's handler has them, for WHERE,
                POP     R7
                CALL    drop_state      ; and no CONT
                ONE     @V_EFR          ; up to the next typed line (tr_typed)
                CALL    snd_reset       ; and no note goes on sounding
                MOVE    R1, R7
                CALL    put_msg         ; with the line's number in a program
                TST     @V_LBAS
        ?!Z     CALL    show_bline      ; the line of LOAD's file
                CMP     R7, S_SYNTAX
        ?!Z     JMP     main
                MOVE[M] R1, @V_KW
        ?Z      JMP     main
                DEC     R1, R1
                CALL    kw_addr         ; the statement's keyword
                MOVE    R7, R3
                CALL    help_lines      ; its lines, with no colors, after hue_off
                JMP     main

S_DIVZERO
                .ASCII_B 'Division by zero'
                .DAT    0
S_OVERFLOW
                .ASCII_B 'Overflow'
                .DAT    0
S_COMPLEX
                .ASCII_B 'Formula too complex'
S_UNDEF         .ASCII_B 'Undefined variable'
S_MEMORY
                .ASCII_B 'Out of memory'
S_LONG          .ASCII_B 'Line too long'
S_NONUM         .ASCII_B 'Line without a number'
S_CHAR          .ASCII_B 'A byte that is no character'
