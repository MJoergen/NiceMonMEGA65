; BASIC's data files (issues #180 and #186, doc/BASIC.md, "Data files"):
; DOPEN#, APPEND#, DCLOSE, PRINT#, INPUT#, LINE INPUT#, GET#, BPUT#,
; SEEK#, BGET, EOF, DIR$, and LOF, on the monitor's file entries.
;
; A channel, 1 or 2, holds a handle of the monitor while it is open, to
; read or to write, and DIR$ one while it lists a folder, so the two
; channels take both of the monitor's handles. Each channel has a buffer
; of CBUF bytes, one a word, and its state of CH_WORDS words at V_CH:
; the handle plus 1, or 0 when it is closed; the mode, 0 to read and 1
; to write; the next byte's word in the buffer; the word after the last
; byte that fs_read gave; the buffer's first word; a word not used; and
; the column of a channel to write, for PRINT#'s comma and TAB, as on a
; screen of 80 columns. A channel to read
; fills its buffer with fs_read when it is empty, and EOF fills it
; to see whether a byte comes, so that a byte read ahead is a byte of
; the buffer. A channel to write writes its buffer with fs_write when it
; is full, and at its close, which finishes the file.
;
; An error of a channel's handle closes the channel, as the monitor may
; have dropped its file, and is raised with io_fail (basic_trap.nasm).
; DCLOSE raises the first error of its closes. drop_run (RUN, CLR, NEW,
; LOAD of a program, an edit, and an error that no TRAP takes), the break
; key, END, the end of a program, and a mount close the channels and
; DIR$'s folder with ch_drop, which drops the errors: STOP keeps them,
; so that CONT goes on.

V_CBUF          .EQU    0xFFFFE700      ; the channels' buffers, CBUF words each,
CBUF            .EQU    110
V_CH            .EQU    0xFFFFE7E0      ; and their states, CH_WORDS words each,
CH_WORDS        .EQU    8
V_DHAND         .EQU    0xFFFFE7F0      ; DIR$'s folder, its handle plus 1, or 0,
V_DSIZE         .EQU    0xFFFFE7F1      ; and the size of the entry it gave last, LOF(0),
V_DPAT          .EQU    0xFFFFE7F2      ; and its pattern, DPAT_MAX characters and a 0, to 0xFFFFE7FF
DPAT_MAX        .EQU    13
V_INCH          .EQU    0xFFFFE899      ; the channel's state that INPUT# reads, or 0 for INPUT
NO_SLOT         .EQU    0x80000000      ; DOPEN#'s slot when it has none
T_HASH          .EQU    K_PUNCT*K+0x23  ; #
T_DIRS          .EQU    K_SFN*K+11      ; DIR$
I_DOPEN         .EQU    68              ; the index of DOPEN in KEYWORDS
W_NAME          .EQU    0x57            ; W, the name of DOPEN's mode, packed

; DOPEN#N, "NAME" [, W] [, S] and APPEND#N, "NAME" [, S]: the file NAME
; of the card's folder, a path too, opened as channel N with fs_open,
; entry 10: DOPEN# to read, or with W to write, which makes the file or
; truncates it, and APPEND# to write at its end, mode 3, which makes it
; when it is not there (issue #186). W is a variable's name, which the
; tokenizer makes after a comma of DOPEN, and any other expression is S,
; a slot, whose card is mounted first with slot_mount, which closes the
; channels. An open channel is File open, and a failure of the mount or
; of fs_open is raised with io_fail. R10 is the mode, and R11 the slot,
; or NO_SLOT.
st_append
                MOVE    R10, 3
                JMP     :+
st_dopen
                CLR     R10             ; to read
:
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                ONE     R12
                CALL    k_string        ; R1 the name, and a 0 after it
        ?!Z     JMP     err_syntax
                PUSH    R1
                MOVE    R11, NO_SLOT
                CMP     @R8, T_COMMA
        ?!Z     JMP     do_end
                MOVE    R8++, R8
                TST     R10
        ?!Z     JMP     do_slot         ; APPEND# has no W
                MOVE    R1, @R8
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     JMP     do_slot
                AND     R1, R1, 0xFFFFFF
                CMP     R1, NO_VAR
        ?Z      JMP     do_slot
                ADD     R1, R1, @V_PEND
                CMP     @2[R1], 1       ; a name of one letter,
        ?Z      CMP     @3[R1], W_NAME  ; W
        ?!Z     JMP     do_slot
                MOVE    R8++, R8
                ONE     R10             ; to write
                CMP     @R8, T_COMMA
        ?!Z     JMP     do_end
                MOVE    R8++, R8
do_slot
                CALL    eval_word       ; S
                TST     R1
        ?N      MOVE    R1, 0x7FFFFFFF  ; no such slot
                MOVE    R11, R1
do_end
                CALL    stmt_end
                POP     R7              ; the name
                POP     R1
                CALL    ch_addr
                TST     @R9
        ?!Z     JMP     err_fopen
                CMP     R11, NO_SLOT
        ?Z      JMP     :+
                MOVE    R1, R11
                CALL    slot_mount      ; which keeps R7-R12
                TST     R1
        ?N      JMP     io_fail
:
                MOVE    R1, R7
                MOVE    R2, R10
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                ADD     @R9, R1, 1
                AND     @1[R9], R10, 1  ; 0 to read, 1 to write
                MOVE    R2, V_CBUF
                CMP     R9, V_CH
        ?!Z     ADD     R2, R2, CBUF
                MOVE    @2[R9], R2      ; an empty buffer
                MOVE    @3[R9], R2
                MOVE    @4[R9], R2
                CLR     @6[R9]          ; column 0
                RET

; DCLOSE [#N]: channel N closed, or every channel and DIR$'s folder, and
; a file written finished. A channel that is not open stays closed. The
; first error is raised after the closes, with io_fail.
st_dclose
                CALL    at_end
        ?Z      JMP     :+
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                CALL    eval_word
                PUSH    R1
                CALL    stmt_end
                POP     R1
                CALL    ch_addr
                CALL    ch_close
                JMP     :++
:
                CALL    stmt_end
                CALL    ch_shut
:
                TST     R1
        ?N      JMP     io_fail
                RET

; PRINT#N [, ITEMS]: for st_print, with R8 at #, the items into the file
; of channel N, open to write: strings and numbers, with ; between them,
; as PRINT writes them, a string's bytes as they are, and a LF after
; them, unless a ; or a comma ends them. A comma writes blanks to the
; next column of 8, TAB(N) to column N, and SPC(N) N blanks, with the
; channel's own column, as PRINT has the screen's (issue #186). R10 is
; the channel's state, and R11 and R12 the bytes of an item.
pr_file
                MOVE    R8++, R8
                CALL    eval_word
                CALL    ch_wr
                MOVE    R10, R9
                CALL    at_end
        ?Z      JMP     pf_eol
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
pf_item
                CALL    at_end
        ?Z      JMP     pf_eol
                CMP     R1, T_SEMI
        ?Z      JMP     pf_semi
                CMP     R1, T_COMMA
        ?Z      JMP     pf_comma
                SHR     R2, R1, 24
                CMP     R2, K_PRT
        ?Z      JMP     pf_tab
                CALL    eval_any
        ?Z      JMP     pf_str
                PUSH    R10
                MOVE    @V_SPOS, V_SCR  ; the number, as STR$ writes it
                CALL    put_num
                POP     R10
                MOVE    R1, V_SCR
                SUB     R2, @V_SPOS, R1
                CLR     @V_SPOS
                JMP     :+
pf_str
                CALL    s_top
                DEC     @V_SSP, @V_SSP
:
                MOVE    R11, R1
                MOVE    R12, R2
:
                DEC[M]  R12, R12
        ?N      JMP     pf_item
                MOVE    R1, @R11++
                MOVE    R9, R10
                CALL    ch_put
                JMP     :-
pf_comma
                MOVE    R1, 0x20
                MOVE    R9, R10
                CALL    ch_put
                AND[M]  R0, @6[R10], 7
        ?!Z     JMP     pf_comma
pf_semi
                MOVE    R8++, R8
                CALL    at_end
        ?Z      JMP     stmt_end
                JMP     pf_item
pf_eol
                MOVE    R1, 0x0A
                MOVE    R9, R10
                CALL    ch_put
                JMP     stmt_end
pf_tab
                MOVE    R8++, R8
                PUSH    R1
                CALL    paren_word
                MOVE    R7, R1
                CMP     R7, 256
        ?!C     JMP     err_quant       ; not 0 to 255
                POP     R1
                CMP     R1, T_TAB
        ?!Z     JMP     :+
                SUB[M]  R7, R7, @6[R10]
        ?N      CLR     R7
:
                DEC[M]  R7, R7
        ?N      JMP     pf_item
                MOVE    R1, 0x20
                MOVE    R9, R10
                CALL    ch_put
                JMP     :-

; INPUT#N, V [, W$ ...]: st_input (basic_prog.nasm), with R8 at #, which
; takes its lines from channel N, open to read, with ch_line, instead of
; the console (issue #186): V_INCH is the channel's state. An item that
; is no number where one goes is File data, too few items take the next
; line, and the items left on a line are dropped.
in_file
                MOVE    R8++, R8
                CALL    eval_word
                CALL    ch_rd
                MOVE    @V_INCH, R9
                CLR     @V_REDO
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                JMP     in_vars
; in_fline: for in_ask, the next line of the channel at V_NAME, and a 0
in_fline
                MOVE    R9, @V_INCH
                CALL    ch_line
                MOVE    @R10, R0
                MOVE    R5, V_NAME
                JMP     in_var

; GET#N, A$: A$ the next byte of channel N, open to read, as a character,
; CHR$(0) too, or "" at the end of the file (issue #186); with an element
; of an array with %, get_bytes
get_file
                MOVE    R8++, R8
                CALL    eval_word
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                SHR     R2, @R8, 24
                CMP     R2, K_ARR
        ?Z      JMP     get_bytes
                CALL    lvalue_s
                PUSH    R1
                CALL    stmt_end
                POP     R7
                POP     R1
                CALL    ch_rd
                CALL    ch_byte
                MOVE    @V_NAME, R1
                CLR     R2
                TST     R1
        ?!N     ONE     R2              ; one character, or none at the end
                MOVE    R1, V_NAME
                CALL    s_text
                MOVE    R1, R7
                JMP     store_str       ; which returns to run_next

; get_bytes: GET#N, A%(I), C%, with N on the stack: up to C% bytes of
; channel N, one in each element from A%(I) on, row by row, and C% those
; read, fewer at the end of the file, and 0 there (issue #279). The
; elements must be there, or it is a Bad subscript, and nothing is read.
; The bytes in the channel's buffer come first, and fs_read puts the rest
; into the array itself. R9 is the channel, R10 the next element, R11 the
; bytes to come, and R12 the first element.
get_bytes
                AND     R1, @R8, 0xFFFFFF
                ADD     R1, R1, @V_PEND
                PUSH    R1              ; the entry, and lvalue checks it
                MOVE    R1, @R8
                CALL    lvalue
                TST     R1
        ?!N     JMP     err_type        ; an array without %
                AND     R1, R1, 0x3FFFFFFF  ; without WORD_CELL
                POP     R2
                PUSH    R1              ; the element
                ADD     R2, @R2, @V_VEND  ; the array's data
                MOVE    @MPU_A, @R2
                MOVE[M] @MPU_B, @1[R2]
        ?Z      ONE     @MPU_B          ; one dimension
                ADD     R2, R2, 2
                ADD     R2, R2, @MPU_LO
                SUB     R2, R2, @SP
                PUSH    R2              ; the elements from there on
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                SHR     R2, @R8, 24
                CMP     R2, K_VAR
        ?!Z     JMP     err_name8
                PUSH    R8
                CALL    eval_word       ; its value
                POP     R8
                PUSH    R1
                CALL    lvalue
                PUSH    R1
                CALL    stmt_end
                POP     R7              ; the variable
                POP     R11
                POP     R2
                POP     R10
                POP     R1
                TST     R11
        ?N      JMP     err_quant
                CMP     R2, R11
        ?C      JMP     err_subscript
                CALL    ch_rd
                MOVE    R12, R10
                MOVE    R2, @2[R9]
                SUB     R3, @3[R9], R2  ; the bytes in the buffer
                CMP     R3, R11
        ?!C     MOVE    R3, R11         ; not all of them
                SUB     R11, R11, R3
:
                DEC[M]  R3, R3
        ?!N     MOVE    @R10++, @R2++
        ?!N     JMP     :-
                MOVE    @2[R9], R2
:
                MOVE[M] R3, R11
        ?Z      JMP     :+
                DEC     R1, @R9
                MOVE    R2, R10
                CALL    FS_READ
                TST     R1
        ?N      JMP     ch_fail
                ADD     R10, R10, R1
                SUB     R11, R11, R1
                TST     R1
        ?!Z     JMP     :-
:
                SUB     @FPU_X_W, R10, R12
                MOVE    R1, R7
                JMP     store_var

; BPUT#N, X [, K]: the word X as K bytes into the file of channel N, open
; to write, 1 to 4, and 1 without K, the lowest first, as BGET reads
; them (issue #186)
st_bput
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; X
                PUSH    R1
                ONE     R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word       ; K
:
                PUSH    R1
                CALL    stmt_end
                POP     R7              ; K
                POP     R10             ; X
                POP     R1
                DEC     R2, R7
                CMP     R2, 4
        ?!C     JMP     err_quant
                CALL    ch_wr
:
                AND     R1, R10, 0xFF
                CALL    ch_put
                SHR     R10, R10, 8
                DEC[M]  R7, R7
        ?!Z     JMP     :-
                RET

; LINE INPUT#N, A$: A$ the next line of channel N, open to read, up to a
; CR, a LF, or a CR LF, or the end of the file, and STR_MAX characters
; at most: the character after them is read too, so that the end of a
; line of STR_MAX characters is taken with it, and one that is no end is
; put back into the buffer, which it came from, as the first of the next
; line. At the end of the file it is Input past end. R10 is the next
; character's word at V_NAME, and R7 A$.
st_line
                AND     R1, @R8++, 0xFFFFFF00
                CMP     R1, K_KW*K+I_INPUT*0x100
        ?!Z     JMP     err_syntax
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                CALL    eval_word
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    lvalue_s
                PUSH    R1
                CALL    stmt_end
                POP     R7
                POP     R1
                CALL    ch_rd
                CALL    ch_line
                MOVE    R1, V_NAME
                SUB     R2, R10, R1
                CALL    s_text
                MOVE    R1, R7
                JMP     store_str       ; which returns to run_next

; ch_line: the next line of channel R9, open to read, at V_NAME, as LINE
; INPUT# takes it, and R10 the word after its last character; Input past
; end at the end of the file. Uses R1-R6.
ch_line
                MOVE    R10, V_NAME
                CALL    ch_byte
                TST     R1
        ?N      JMP     err_past
li_char
                CMP     R1, 0x0A
        ?Z      RET
                CMP     R1, 0x0D
        ?Z      JMP     li_cr
                CMP     R10, V_NAME+STR_MAX
        ?Z      DEC     @2[R9], @2[R9]  ; a longer line: put back
        ?Z      RET
                MOVE    @R10++, R1
                CALL    ch_byte
                TST     R1
        ?!N     JMP     li_char
                RET
li_cr
                MOVE    R2, @2[R9]      ; the LF of a CR LF, when it comes
                CMP     R2, @3[R9]
        ?Z      CALL    ch_fill
        ?Z      RET                     ; the end of the file
                MOVE    R2, @2[R9]
                CMP     @R2, 0x0A
        ?Z      ADD     @2[R9], R2, 1
                RET

; SEEK#N, P: the next read of channel N, open to read, from the byte P
; of its file, from 0, with fs_seek, entry 42, and its buffer emptied. A
; P past the file's size is its end. P is a signed word, as eval_word
; gives it, so a negative P, or one of 2^31 or more, is an Illegal
; quantity: SEEK# reaches the first 2 GiB of a file. A failure closes
; the channel, raised with io_fail.
st_seek
                CMP     @R8++, T_HASH
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N
                PUSH    R1
                CMP     @R8++, T_COMMA
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; P
                PUSH    R1
                CALL    stmt_end
                POP     R10
                POP     R1
                CALL    ch_rd
                TST     R10
        ?N      JMP     err_quant
                DEC     R1, @R9
                MOVE    R2, R10
                CALL    FS_SEEK
                TST     R1
        ?N      JMP     ch_fail
                MOVE    R2, @4[R9]      ; an empty buffer
                MOVE    @2[R9], R2
                MOVE    @3[R9], R2
                RET

; BGET(N [, K]): K bytes of channel N, open to read, 1 to 4, and 1
; without it, the first the lowest, as a number, which is signed for K
; 4, as PEEK gives a word; past the end of the file it is Input past
; end. For primary's p_snum, with R8 after BGET. Keeps R10-R12. Uses
; R1-R7 and R9.
f_bget
                CMP     @R8++, T_LPAR
        ?!Z     JMP     err_syntax
                CALL    eval_word       ; N
                PUSH    R1
                ONE     R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     :+
                MOVE    R8++, R8
                CALL    eval_word       ; K
:
                CALL    rpar
                DEC     R2, R1
                CMP     R2, 4
        ?!C     JMP     err_quant
                SHL     R7, R1, 3       ; the bits to read
                POP     R1
                CALL    ch_rd
                PUSH    R10
                PUSH    R11
                CLR     R10             ; the number
                CLR     R11             ; the shift of the next byte
:
                CALL    ch_byte
                TST     R1
        ?N      JMP     err_past
                SHL     R1, R1, R11
                OR      R10, R10, R1
                ADD     R11, R11, 8
                CMP     R11, R7
        ?!Z     JMP     :-
                MOVE    @FPU_X_W, R10
                POP     R11
                POP     R10
                RET

; EOF(N): -1 at the end of the file of channel N, open to read, which
; ch_fill finds when the buffer is empty, and 0 before it. For p_snum.
; Uses R1-R6 and R9.
f_eof
                CALL    paren_word
                CALL    ch_rd
                MOVE    R2, @2[R9]
                CMP     R2, @3[R9]
        ?Z      CALL    ch_fill
                MOVE    R1, 0xFFFFFFFF
        ?!Z     CLR     R1
                MOVE    @FPU_X_W, R1
                RET

; LOF(N): the size of the file of channel N, unsigned, with fs_size,
; entry 43, whose failure closes the channel, raised with io_fail; for a
; channel to write the bytes in its buffer too, which fs_size takes from
; table 1.10 on (issue #186). LOF(0): the size of the entry that DIR$
; gave last, or 0 before the first. For p_snum. Uses R1-R7 and R9.
f_lof
                CALL    paren_word
                TST     R1
        ?Z      MOVE    R1, @V_DSIZE
        ?Z      JMP     :+
                CALL    ch_open
                DEC     R1, @R9
                MOVE    R2, V_ENT       ; the position and the size
                CALL    FS_SIZE
                TST     R1
        ?N      JMP     ch_fail
                MOVE    R1, @V_ENT+1
                TST     @1[R9]
        ?Z      JMP     :+
                SUB     R2, @2[R9], @4[R9]  ; the bytes in the buffer
                ADD     R1, R1, R2
:
                MOVE    @FPU_X_LO, R1
                MOVE    @FPU_X_HI, R0
                MOVE    @FPU_CMD, FPU_UTOF
                RET

; DIR$("PATH" [, "PAT"] [, S]): the first name in the folder PATH of the
; card, as DIR takes it, opened with fs_open, entry 10, in mode 2, after
; the end of a listing before it, with the card in slot S mounted first
; with slot_mount, which closes the channels; DIR$: the next name, with
; fs_readname, entry 20. Only the names that match PAT come, with wild
; (issue #186), which V_DPAT keeps, up to DPAT_MAX characters, or String
; too long. A folder's name has a / after it, and . and .. are passed
; over. At the end the folder is closed, and DIR$ is an empty string, as
; it is with no folder open. The entry's size is kept for LOF(0). A
; failure closes the folder, and is raised with io_fail. For sprimary,
; with R8 after DIR$. Uses R1-R7 and R9.
f_dirs
                CMP     @R8, T_LPAR
        ?!Z     JMP     dirs_next
                CALL    s_lpar          ; PATH
                CLR     @V_DPAT         ; no pattern
                MOVE    R1, NO_SLOT
                PUSH    R1
                CMP     @R8, T_COMMA
        ?!Z     JMP     dirs_rpar
                MOVE    R8++, R8
                MOVE    R1, @R8
                CALL    is_str
        ?Z      JMP     dirs_slot
                CALL    sexpr           ; PAT
                CALL    s_top
                DEC     @V_SSP, @V_SSP
                CMP     R2, DPAT_MAX+1
        ?!C     JMP     err_strlong
                MOVE    R3, V_DPAT
:
                DEC[M]  R2, R2
        ?N      JMP     :+
                MOVE    @R3++, @R1++
                JMP     :-
:
                MOVE    @R3, R0
                CMP     @R8, T_COMMA
        ?!Z     JMP     dirs_rpar
                MOVE    R8++, R8
dirs_slot
                CALL    eval_word       ; S
                TST     R1
        ?N      MOVE    R1, 0x7FFFFFFF  ; no such slot
                MOVE    @SP, R1
dirs_rpar
                CALL    rpar
                MOVE    R1, V_NAME
                CALL    s_zero
                CALL    dirs_close
                POP     R1
                CMP     R1, NO_SLOT
        ?Z      JMP     :+
                CALL    slot_mount
                TST     R1
        ?N      JMP     io_fail
:
                MOVE    R1, V_NAME
                MOVE    R2, 2           ; a folder
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                ADD     @V_DHAND, R1, 1
dirs_next
                MOVE[M] R1, @V_DHAND
        ?Z      JMP     dirs_none
                DEC     R1, R1
                MOVE    R2, V_ENT
                MOVE    R3, V_NAME
                CALL    FS_READNAME
                TST     R1
        ?N      JMP     dirs_fail
        ?Z      JMP     dirs_end
                MOVE    R1, V_NAME
                CMP     @R1, 0x2E       ; .
        ?Z      CMP     @1[R1], 0x2E    ; ..
        ?Z      MOVE    R1++, R1
                CMP     @R1, 0x2E
        ?Z      TST     @1[R1]
        ?Z      JMP     dirs_next       ; . or ..
                TST     @V_DPAT
        ?Z      JMP     :+
                MOVE    R1, V_NAME
                MOVE    R2, V_DPAT
                CALL    wild
        ?!Z     JMP     dirs_next       ; no match
:
                MOVE    @V_DSIZE, @V_ENT+3
                MOVE    R1, V_NAME
:
                TST     @R1
        ?!Z     MOVE    R1++, R1
        ?!Z     JMP     :-
                SHR     R2, @V_ENT+2, 24  ; the attributes
                AND[M]  R0, R2, 0x10
        ?!Z     MOVE    @R1++, 0x2F     ; a folder's /
                MOVE    R2, V_NAME
                SUB     R2, R1, R2
                CMP     R2, STR_MAX+1
        ?!C     MOVE    R2, STR_MAX
                MOVE    R1, V_NAME
                JMP     s_text          ; which returns to the caller
dirs_end
                CALL    dirs_close
dirs_none
                CLR     R2              ; an empty string
                JMP     s_push          ; which returns to the caller
dirs_fail
                PUSH    R1
                CALL    dirs_close
                POP     R1
                JMP     io_fail

; wild: Z when the name at R1, up to a 0, matches the pattern at R2, one
; character a word each: a * matches any characters, none too, a ? any
; one, and a letter the same in either case. On a mismatch after a *, the
; * takes one character more of the name, from R6, which R5, the pattern
; after the *, goes on with. Uses R1-R7.
wild
                CLR     R5              ; no * yet
wild_go
                MOVE    R3, @R2
                CMP     R3, 0x2A        ; *
        ?!Z     JMP     :+
                MOVE    R2++, R2
                MOVE    R5, R2
                MOVE    R6, R1
                JMP     wild_go
:
                MOVE[M] R4, @R1
        ?Z      JMP     wild_end
                CMP     R3, 0x3F        ; ?
        ?Z      JMP     wild_one
                XOR[M]  R7, R3, R4
        ?Z      JMP     wild_one
                CMP     R7, 0x20        ; the same letter in the other case
        ?!Z     JMP     wild_back
                OR      R7, R3, 0x20
                SUB     R7, R7, 0x61
                CMP     R7, 26
        ?C      JMP     wild_one
wild_back
                TST     R5
        ?Z      JMP     wild_no
                MOVE    R2, R5
                MOVE    R6++, R6
                MOVE    R1, R6
                JMP     wild_go
wild_one
                MOVE    R1++, R1
                MOVE    R2++, R2
                JMP     wild_go
wild_end
                CMP     @R2, 0x2A
        ?Z      MOVE    R2++, R2
        ?Z      JMP     wild_end
                TST     @R2             ; Z when the pattern ends too
                RET
wild_no
                CMP     R0, 1           ; not Z
                RET

; dirs_close: DIR$'s folder closed, if it is open. Uses R1-R6.
dirs_close
                MOVE[M] R1, @V_DHAND
        ?Z      RET
                CLR     @V_DHAND
                DEC     R1, R1
                JMP     FS_CLOSE        ; which returns to the caller

; ch_addr: R9 the state of channel R1, which must be 1 or 2, or an
; Illegal quantity. ch_open: the same, for a channel that is open, or
; File not open. ch_rd: for a channel open to read, or Not input file;
; ch_wr: open to write, or Not output file. Use R1.
ch_rd
                CALL    ch_open
                TST     @1[R9]
        ?!Z     JMP     err_notin
                RET
ch_wr
                CALL    ch_open
                TST     @1[R9]
        ?Z      JMP     err_notout
                RET
ch_open
                CALL    ch_addr
                TST     @R9
        ?Z      JMP     err_fnopen
                RET
ch_addr
                DEC     R1, R1
                CMP     R1, 2
        ?!C     JMP     err_quant
                SHL     R1, R1, 3
                ADD     R9, R1, V_CH
                RET

; ch_byte: R1 the next byte of channel R9, open to read, or -1 at the
; end of its file. Uses R1-R6.
ch_byte
                MOVE    R2, @2[R9]
                CMP     R2, @3[R9]
        ?Z      CALL    ch_fill
        ?Z      JMP     :+              ; the end
                MOVE    R2, @2[R9]
                MOVE    R1, @R2++
                MOVE    @2[R9], R2
                RET
:
                NOT     R1, R0
                RET

; ch_fill: the buffer of channel R9, open to read, filled with fs_read,
; entry 11: Z at the end of the file, when it gives no byte. A failure
; closes the channel, and is raised with io_fail. Uses R1-R6.
ch_fill
                DEC     R1, @R9
                MOVE    R2, @4[R9]
                MOVE    R3, CBUF
                CALL    FS_READ
                TST     R1
        ?N      JMP     ch_fail
                MOVE    R2, @4[R9]
                MOVE    @2[R9], R2
                ADD     @3[R9], R2, R1
                TST     R1
                RET

; ch_put: the byte R1 into the buffer of channel R9, open to write,
; which is written when it is full, and the column after it, 0 after a
; LF or a CR, as a screen of 80 columns has it. A failure closes the channel, and is
; raised with io_fail. Uses R1-R6.
ch_put
                MOVE    R2, @6[R9]      ; the column, 0 to 79
                MOVE    R2++, R2
                CMP     R2, 80
        ?Z      CLR     R2
                CMP     R1, 0x0A
        ?Z      CLR     R2
                CMP     R1, 0x0D
        ?Z      CLR     R2
                MOVE    @6[R9], R2
                MOVE    R2, @2[R9]
                MOVE    @R2++, R1
                MOVE    @2[R9], R2
                SUB     R2, R2, @4[R9]
                CMP     R2, CBUF
        ?C      RET
                CALL    ch_flush
                TST     R1
        ?N      JMP     ch_fail
                RET

; ch_fail: the failure R1 of channel R9, which is closed, raised with
; io_fail
ch_fail
                PUSH    R1
                CALL    ch_close
                POP     R1
                JMP     io_fail

; ch_flush: the bytes in the buffer of channel R9, open to write,
; written with fs_write, entry 14, and the buffer empty again: R1 0, or
; the error, -30 when the card is full and it writes fewer. Uses R1-R6.
ch_flush
                MOVE    R2, @4[R9]
                SUB[M]  R3, @2[R9], R2
        ?Z      JMP     :+
                MOVE    @2[R9], R2
                PUSH    R3
                DEC     R1, @R9
                CALL    FS_WRITE
                POP     R3
                TST     R1
        ?N      RET
                CMP     R1, R3
                MOVE    R1, -30         ; the card is full
        ?Z      CLR     R1
                RET
:
                CLR     R1
                RET

; ch_close: channel R9 closed with fs_close, entry 13, after its buffer
; was written, if it is open to write: R1 0, or the first error. Uses
; R1-R6.
ch_close
                MOVE[M] R1, @R9
        ?Z      RET                     ; closed
                TST     @1[R9]
        ?!Z     CALL    ch_flush
                PUSH    R1
                DEC     R1, @R9
                CLR     @R9
                CALL    FS_CLOSE
                POP     R2
                TST     R2
        ?N      MOVE    R1, R2          ; the write's error first
                RET

; ch_shut: DIR$'s folder and the channels closed: R1 0, or the first
; error of the channels. Uses R1-R7 and R9.
ch_shut
                CALL    dirs_close
                MOVE    R9, V_CH
                CALL    ch_close
                MOVE    R7, R1
                MOVE    R9, V_CH+CH_WORDS
                CALL    ch_close
                TST     R7
        ?N      MOVE    R1, R7
                RET

; ch_drop: ch_shut, with its error dropped, for drop_run, the break key,
; END, the end of a program, and a mount, which keeps every register
ch_drop
                TST     @V_CH
        ?Z      TST     @V_CH+CH_WORDS
        ?Z      TST     @V_DHAND
        ?Z      RET                     ; nothing open
                PUSH    R1
                PUSH    R2
                PUSH    R3
                PUSH    R4
                PUSH    R5
                PUSH    R6
                PUSH    R7
                PUSH    R9
                CALL    ch_shut
                POP     R9
                POP     R7
                POP     R6
                POP     R5
                POP     R4
                POP     R3
                POP     R2
                POP     R1
                RET

err_fopen
                MOVE    R1, S_FOPEN
                JMP     err
err_fnopen
                MOVE    R1, S_FNOPEN
                JMP     err
err_notin
                MOVE    R1, S_NOTIN
                JMP     err
err_notout
                MOVE    R1, S_NOTOUT
                JMP     err
err_past
                MOVE    R1, S_PAST
                JMP     err
err_fdata
                MOVE    R1, S_FDATA
                JMP     err

S_FOPEN         .ASCII_B 'File open'
S_FNOPEN
                .ASCII_B 'File not open'
S_NOTIN         .ASCII_B 'Not input file'
S_NOTOUT
                .ASCII_B 'Not output file'
S_PAST          .ASCII_B 'Input past end'
S_FDATA         .ASCII_B 'File data'
