; BASIC's disassembler, DIS, which the Makefile joins after
; basic_time.nasm (basic.nasm's header). DIS disassembles instructions, a row each, in
; the text of nice_cpu's nicedis.py, with the pairs of a call shown as
; CALL, the return as RET, and the words of NOP, JMP, PUSH, POP, CLR, TST,
; and CMP as those, the pseudo-instructions of nice_cpu's ISA.md §10.1
; (README.md, "The disassembler", in this folder). Its variables, V_UNEXT, V_UF, V_UC,
; and V_UNOPS, are in basic.nasm, with the others, and so are the two
; texts that it shares with the other statements, S_UCOMMA and S_UGAP.

DIS_ROWS        .EQU    20              ; the instructions that DIS shows without a count

; DIS [ADDR] [, N]: R1 ADDR, R2 N, and R3 which of them were given, bit 0
; for ADDR and bit 1 for N, as for st_dump. N instructions from ADDR,
; disassembled, a row each: the address, the instruction's words, 1 to
; 4, and its text, as nicedis.py shows it (README.md). Without ADDR, the
; instructions after the last shown; without N, DIS_ROWS. ADD @--R13, n, R15 and MOVE R15, target,
; with the same condition, no modifier, n the words of the MOVE, and a
; target that is not a constant alone, are one row, CALL target, MOVE
; R15, @R13++ is RET, and the other
; pseudo-instructions of nice_cpu's ISA.md §10.1 are those of U_PSEUDO,
; the first that matches. R7 is the address of the instruction, R8 counts
; the rows left, R9 is the instruction word, R10 its kind, an index of
; DIS_KINDS, and R12 the address after it. The fields are at V_UF, their
; constants at V_UC, and the operands of the mnemonic at V_UNOPS.
st_dis
                AND[M]  R0, R3, 1
        ?!Z     MOVE    @V_UNEXT, R1
                AND[M]  R0, R3, 2
        ?Z      MOVE    R2, DIS_ROWS
                MOVE[M] R8, R2
        ?Z      RET
                CLR     @V_UFILE        ; no file, and the addresses as they are
                CLR     @V_UBIAS
                MOVE    R7, @V_UNEXT
                CALL    hue_on
:
                CALL    dis_row
                DEC[M]  R8, R8
        ?!Z     JMP     :-
                MOVE    @V_UNEXT, R7
                JMP     hue_off         ; which returns to the caller

; dis_row: the row of the instruction at R7, and R7 after it. The
; addresses shown are V_UBIAS more. In DIS of a file, an instruction that
; goes on after the words of V_UWIN is a .DAT of its first word, kind 13.
; R11 = the screen's column at the row's end, and R8 is kept.
dis_row
                MOVE    R9, @R7
                MOVE    R12++, R7
                AND     R1, R9, 0x0C000000
                CMP     R1, 0x0C000000
        ?Z      JMP     dis_ctrl
; An ALU or SHIFT instruction: its fields, and the constant words that
; follow it, in field order dest, s0, s1
                CALL    dis_fields
                CLR     R11
:
                AND     R1, @V_UF[R11], 0x30
                CMP     R1, 0x30
        ?Z      MOVE    @V_UC[R11], @R12++
                MOVE    R11++, R11
                CMP     R11, 3
        ?!Z     JMP     :-
; RET, the first half of a CALL, another pseudo-instruction, or another
; instruction
dis_kind
                AND     R1, R9, 0x0FFFFFFF  ; without the condition
                MOVE    R10, 2
                CMP     R1, 0x0003F680  ; MOVE R15, @R13++
        ?Z      JMP     dis_print
                CMP     R1, 0x0077580F  ; ADD @--R13, n, R15
        ?!Z     JMP     dis_find
                MOVE    R2, @R12        ; the word after it
                XOR     R3, R2, R9
                AND[M]  R0, R3, 0xF0000000
        ?!Z     JMP     dis_find        ; another condition
                AND     R3, R2, 0x0FFFC07F
                CMP     R3, 0x0003C000  ; MOVE R15, s0
        ?!Z     JMP     dis_find
                AND     R3, R2, 0x00003F80
                CMP     R3, 0x00001800  ; s0 a constant alone, the long
        ?Z      JMP     dis_find        ; form of a one-word CALL
                ONE     R4              ; the words of the MOVE
                SHR     R3, R2, 7
                AND     R3, R3, 0x30
                CMP     R3, 0x30
        ?Z      MOVE    R4, 2
                CMP     R4, @V_UC+1
        ?!Z     JMP     dis_find        ; n is not their number
                ADD     R12, R12, R4
                MOVE    R10, 3
                JMP     dis_print
; The first entry of U_PSEUDO whose mask and value match, kind 5 for the
; first, or kind 0, a plain instruction. MOVE R15, a constant alone, is a
; plain instruction, the long form of a one-word JMP.
dis_find
                CLR     R10
                CMP     R1, 0x0003D800  ; MOVE R15, a constant
        ?Z      JMP     dis_print
                MOVE    R10, 5
                MOVE    R2, U_PSEUDO
:
                AND     R3, R1, @R2++   ; the mask
                CMP     R3, @R2++       ; the value
        ?Z      JMP     dis_long
                ADD     R2, R2, 3
                MOVE    R10++, R10
                CMP     R10, 5+U_PSEUDOS
        ?!Z     JMP     :-
                CLR     R10
                JMP     dis_print
; A CLR, TST, or CMP with a constant word that has a quick form (nice_cpu's
; ISA.md §5.4) is a plain instruction, kind 0, as niceasm writes the
; quick one for the pseudo-instruction: MOVE @c, R0 and MOVE[M] R0, @c,
; and SUB[M] R0, Rx, c, with c of 17 bits, and MOVE @c[Ry], R0, with c of
; 13 bits. The other pseudo-instructions have no quick form.
dis_long
                SUB     R1, R12, R7
                CMP     R1, 1
        ?Z      JMP     dis_print       ; no constant word
                MOVE    R2, 0x10000     ; half the range of c
                CMP     R10, 9          ; CLR
        ?!Z     JMP     :+
                MOVE    R1, @V_UF
                AND     R3, R1, 0x70
                CMP     R3, 0x70
        ?!Z     JMP     dis_print       ; not @c or @c[Ry]
                CMP     R1, 0x70
        ?!Z     MOVE    R2, 0x1000      ; @c[Ry]
                MOVE    R1, @V_UC
                JMP     dis_range
:               CMP     R10, 10         ; TST
        ?!Z     JMP     :+
                CMP     @V_UF+1, 0x70
        ?!Z     JMP     dis_print       ; not @c
                MOVE    R1, @V_UC+1
                JMP     dis_range
:               CMP     R10, 11         ; CMP
        ?!Z     JMP     dis_print
                CMP     @V_UF+1, 0x10
        ?!C     JMP     dis_print       ; s0 is no register
                CMP     @V_UF+2, 0x30
        ?!Z     JMP     dis_print       ; s1 is no constant alone
                MOVE    R1, @V_UC+2
dis_range
                ADD     R1, R1, R2
                SHL     R2, R2, 1
                CMP     R1, R2
        ?C      CLR     R10             ; c is in the range
                JMP     dis_print
; A quick instruction, commands 8 to 13 and 16 to 20 (nice_cpu's ISA.md
; §5.4): the instruction word and the constant of the instruction that it
; stands for, in R9 and in each of V_UC, from its entry of U_QUICK. Rx and
; Ry go to dest and s0, or to s0 and dest. It is that instruction, but
; a .DAT, kind 12, where niceasm writes another word for that: Rx R15
; where Rx is the dest, and Ry R0. R1 is the command.
dis_quick
                AND     R4, R9, 0xF0000000  ; the condition
                AND     R2, R3, 0x0FFFFFFF
                OR      R4, R4, R2
                SHR     R5, R9, 17
                AND     R5, R5, 0xF     ; Rx
                SHR     R6, R9, 13
                AND     R6, R6, 0xF     ; Ry
                CLR     R11             ; not 0 for a .DAT
                AND[M]  R0, R3, 0x10000000
        ?Z      SHL     R2, R5, 14      ; Rx is the dest
        ?Z      SHL     R10, R6, 7
        ?!Z     SHL     R2, R5, 7       ; Rx is s0
        ?!Z     SHL     R10, R6, 14
                OR      R4, R4, R2
        ?Z      CMP     R5, 15
        ?Z      ONE     R11             ; the dest R15
                AND[M]  R0, R3, 0x20000000
        ?!Z     JMP     :+
                AND     R2, R9, 0x1FFFF  ; one register: c of 17 bits
                XOR     R2, R2, 0x10000
                SUB     R2, R2, 0x10000
                JMP     dis_qdone
:               OR      R4, R4, R10     ; two registers
                AND[M]  R0, R3, 0x40000000
        ?Z      JMP     :+
                TST     R6
        ?Z      ONE     R11             ; Ry R0
:               AND     R2, R9, 0x1FFF  ; c of 13 bits
                XOR     R2, R2, 0x1000
                SUB     R2, R2, 0x1000
                CMP     R1, 20
        ?!Z     JMP     dis_qdone
                AND     R2, R9, 0xFF    ; a shift: the count n
                SHR     R5, R9, 9
                AND     R5, R5, 0xF     ; the opcode
                SHL     R5, R5, 21
                OR      R4, R4, R5
                AND[M]  R0, R9, 0x100   ; M
        ?!Z     OR      R4, R4, 0x02000000
dis_qdone
                MOVE    R9, R4
                MOVE    @V_UC, R2
                MOVE    @V_UC+1, R2
                MOVE    @V_UC+2, R2
                CALL    dis_fields
                MOVE    R10, 5+U_PSEUDOS
                TST     R11
        ?Z      JMP     dis_kind
                JMP     dis_print
; A control instruction (nice_cpu's ISA.md §5.3): HALT, with bits 20..0
; 0, or JMP, JMPR, or CALL, commands 4 to 6, kind 1; else reserved, kind 4
dis_ctrl
                SHR     R1, R9, 21
                AND     R1, R1, 0x1F    ; the command
                SUB     R2, R1, 8
                CMP     R2, 13
        ?!C     JMP     :+
                MOVE[M] R3, @U_QUICK[R2]
        ?!Z     JMP     dis_quick       ; commands 8 to 13 and 16 to 20
:               MOVE    R10, 4
                TST     R1
        ?!Z     JMP     :+
                AND[M]  R0, R9, 0x001FFFFF
        ?Z      ONE     R10             ; HALT
                JMP     dis_print
:               SUB     R1, R1, 4
                CMP     R1, 3
        ?C      ONE     R10             ; JMP, JMPR, or CALL
; The address, the words, blanks for the words that the instruction does
; not have, and the text of its kind
dis_print
                TST     @V_UFILE
        ?Z      JMP     :+
                ADD     R1, @V_UN, V_UWIN  ; after the file's words
                CMP     R1, R12
        ?C      MOVE    R12++, R7
        ?C      MOVE    R10, 13
:
                MOVE    R1, HUE_LINE
                CALL    hue
                ADD     R1, R7, @V_UBIAS
                MOVE    R2, 8
                CALL    u_hex
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    R11, R7
:
                CMP     R11, R12
        ?Z      JMP     :+
                MOVE    R1, 0x20
                CALL    MON_PUTC
                MOVE    R1, @R11++
                MOVE    R2, 8
                CALL    u_hex
                JMP     :-
:               SUB     R1, R11, R7
                CMP     R1, 4
        ?Z      JMP     :+
                MOVE    R1, S_UBLANK
                CALL    puts_b
                MOVE    R11++, R11
                JMP     :-
:
                CLR     R1
                CALL    hue
                MOVE    R1, S_UGAP
                CALL    puts_b
                JMP     @DIS_KINDS[R10]
; Kind 12, a quick instruction that niceasm writes as another word, a
; .DAT with the instruction that it stands for, and " (quick)", as
; nicedis.py writes it
dis_other
                CALL    dis_nops
                CALL    u_dat
                CALL    u_stmt
                MOVE    R1, S_UQUICK
                CALL    puts_b
                JMP     dis_end
; Kind 0, an ALU or SHIFT instruction, which is a .DAT if a field that its
; mnemonic does not use is not R0
dis_insn
                CALL    dis_nops
                CLR     R3
:
                CMP     R2, 3
        ?Z      JMP     :+
                OR      R3, R3, @V_UF[R2]
                MOVE    R2++, R2
                JMP     :-
:
                TST     R3
        ?Z      JMP     :+
                CALL    u_dat
                CALL    u_stmt
                CALL    u_unused
                JMP     dis_end
:
                CALL    u_stmt
                JMP     dis_end
; Kind 1, HALT, or JMP, JMPR, or CALL with its target, the address after
; it, R12, plus the distance in bits 20..0, in hex
dis_cmd         MOVE    R1, R9
                CALL    u_cond
                SHR     R1, R9, 21
                AND     R11, R1, 0x1F
                MOVE    R1, @U_CTRL[R11]
                CALL    puts_b
                TST     R11
        ?Z      JMP     dis_end         ; HALT
                MOVE    R1, 0x20
                CALL    MON_PUTC
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    R1, S_U0X
                CALL    puts_b
                AND     R1, R9, 0x001FFFFF
                AND[M]  R0, R9, 0x00100000
        ?!Z     OR      R1, R1, 0xFFE00000  ; a distance back
                ADD     R1, R1, R12
                ADD     R1, R1, @V_UBIAS
                ONE     R2
                CALL    u_hex
                JMP     dis_end
; Kind 2, RET
dis_ret         MOVE    R1, R9
                CALL    u_cond
                MOVE    R1, S_URET
                CALL    puts_b
                JMP     dis_end
; Kind 3, CALL, with the operand of the MOVE, the third word, whose
; constant is the fourth
dis_call
                MOVE    R1, R9
                CALL    u_cond
                MOVE    R1, S_UCALL
                CALL    puts_b
                ADD     R1, R7, 2
                SHR     R1, @R1, 7
                AND     R1, R1, 0x7F
                ADD     R2, R7, 3
                MOVE    R2, @R2
                CLR     R3
                CALL    u_op
                JMP     dis_end
; Kind 4, a reserved control word
dis_rsvd
                CALL    u_dat
                MOVE    R1, S_URSVD
                CALL    puts_b
                JMP     dis_end
; Kind 13, an instruction without its last words
dis_cut
                CALL    u_dat
                MOVE    R1, S_UCUT
                CALL    puts_b
                JMP     dis_end
; Kinds 5 and up, the pseudo-instruction of entry R10 - 5 of U_PSEUDO,
; with its fields, from its first, as u_stmt writes them
dis_pseudo
                MOVE    R1, R9
                CALL    u_cond
                SUB     R1, R10, 5
                SHL     R2, R1, 2
                ADD     R2, R2, R1
                ADD     R11, R2, U_PSEUDO+2  ; the name, the first field, and their number
                MOVE    R1, @R11++
                CALL    puts_b
                MOVE    R10, @R11++
                ADD[M]  @V_UNOPS, R10, @R11
        ?Z      JMP     dis_end         ; NOP
                MOVE    R1, 0x20
                CALL    MON_PUTC
                CALL    u_stmt_op
; The end of the row, and the next instruction
dis_end
                CALL    SCR_GETXY
                MOVE    R11, R1
                MOVE    R7, R12
                JMP     _io_crlf        ; which returns to dis_row's caller

; DIS "NAME" [, A [, N]] (issue #273): the .bin file with the name R1,
; from the address at V_ARGS on, disassembled, with nothing loaded: N
; instructions, at V_ARGS+1, or all of them. The file is read as LOAD
; reads it, but bin_call gives each line to dis_line. The words go to
; V_UWIN, UWIN of them, as many as the longest instruction has, so that
; dis_row finds an instruction whole there. An address that does not
; follow the last starts a new block, after an empty line: the words
; before it are shown first. The lines that are no ADDR WORD are counted,
; as LOAD counts them, and shown at the file's end. In direct mode
; type_more waits for a key after each page, as for HELP: a row of dis_row
; may take two of the screen or three, so a page is two shorter than
; TYPE's. V_UNEXT, where DIS alone goes on, stays. R8 is the instructions
; left, R9 the bytes left of a read, and R10 the next.
UWIN            .EQU    4               ; the words of V_UWIN, those of the longest instruction
DIS_COL         .EQU    46              ; the column of dis_row's text
dis_file
                CLR     R2              ; to read
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                ADD     @V_OPEN, R1, 1  ; for files_end, at the break key
                MOVE    @V_UFROM, @V_ARGS
                MOVE    R8, @V_ARGS+1
                CLR     R9
                TST     R8
        ?Z      JMP     df_close        ; no instruction
                CALL    bin_init
                CLR     @V_TLIST
                ONE     @V_UFILE
                CLR     @V_UN
                MOVE    R1, V_UWIN+UWIN
                MOVE    R2, UWIN
:
                CLR     @R1++
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                CALL    page_rows
                SUB     @V_UROWS, R11, 3
                CALL    hue_on
df_read
                PUSH    R8
                MOVE    R8, @V_TP
                CALL    poll_tick
                POP     R8
                DEC     R1, @V_OPEN
                MOVE    R2, V_FBUF
                MOVE    R3, FBUF_BYTES
                CALL    FS_READ
                MOVE[M] R9, R1
        ?N      JMP     df_end          ; an error
        ?Z      JMP     df_last         ; the end
                MOVE    R10, V_FBUF
:
                MOVE    R1, @R10++
                CALL    bin_char
                CALL    df_word
        ?Z      JMP     df_stop
                DEC[M]  R9, R9
        ?!Z     JMP     :-
                JMP     df_read
df_last
                CALL    bin_last
                CALL    df_word
        ?Z      JMP     df_stop
df_end
                CALL    df_flush        ; the words before an error too
        ?Z      JMP     df_stop
                CALL    hue_off
                TST     @V_LSTATS+3
        ?Z      JMP     df_close
                CALL    put_skips
                CALL    _io_crlf
                JMP     df_close
df_stop
                CALL    hue_off         ; Q, or N instructions
                CLR     R9
df_close
                CLR     @V_UFILE
                DEC     R1, @V_OPEN
                CLR     @V_OPEN
                CALL    FS_CLOSE
                MOVE[M] R1, R9
        ?N      JMP     io_fail
                RET

; dis_line: for bin_call, the line at V_LINE of the file of DIS: ADDR and
; WORD at V_ULADDR and V_ULWORD, with V_UFILE 2, when ADDR is V_UFROM or
; above. A line of blanks is passed over, and any other counted as
; skipped, as bin_line does. Uses R1-R6.
dis_line
                ADD     @V_LSTATS+5, @V_LSTATS+5, 1
                MOVE    R1, V_LINE
                CALL    _io_gethex
                MOVE    R6, R1
                TST     R2
        ?Z      TST     @R3
        ?Z      RET                     ; blanks alone
                DEC     R2, R2
                CMP     R2, 8
        ?!C     JMP     :+              ; no digit, or more than 8
                MOVE    R1, R3
                CALL    _io_gethex
                DEC     R2, R2
                CMP     R2, 8
        ?!C     JMP     :+
                CALL    rest_blank
        ?!Z     JMP     :+
                CMP     R6, @V_UFROM
        ?C      RET
                MOVE    @V_ULADDR, R6
                MOVE    @V_ULWORD, R1
                MOVE    @V_UFILE, 2
                RET
:
                TST     @V_LSTATS+3
        ?Z      MOVE    @V_LSTATS+4, @V_LSTATS+5
                ADD     @V_LSTATS+3, @V_LSTATS+3, 1
                RET

; df_word: the word of dis_line, when there is one, into V_UWIN, and the
; row of the instruction there once it is full. Z ends DIS, as for
; df_row, whose registers it uses.
df_word
                CMP     @V_UFILE, 2
        ?!Z     RET
                ONE     @V_UFILE
                TST     @V_LSTATS
        ?Z      JMP     :+              ; the first word
                ADD     R1, @V_UN, V_UWIN
                ADD     R1, R1, @V_UBIAS  ; the address after the last word
                CMP     R1, @V_ULADDR
        ?Z      JMP     :++
                CALL    df_flush
        ?Z      RET
                CALL    df_page
        ?Z      RET
                CALL    _io_crlf        ; between two blocks
                DEC     @V_UROWS, @V_UROWS
:
                SUB     @V_UBIAS, @V_ULADDR, V_UWIN
:
                ONE     @V_LSTATS       ; a word came
                MOVE    R1, @V_UN
                MOVE    @V_UWIN[R1], @V_ULWORD
                ADD     @V_UN, R1, 1
                CMP     @V_UN, UWIN
        ?!Z     RET
; df_row: the row of the instruction at V_UWIN, whose words leave it, and
; those after it move to its start, with words of 0 after them. Z when it
; was the last of N, or type_more's key was Q. Uses R1-R7, R11, and R12.
df_row
                CALL    df_page
        ?Z      RET
                PUSH    R9
                PUSH    R10
                MOVE    R7, V_UWIN
                CALL    dis_row
                POP     R10
                POP     R9
                DEC     @V_UROWS, @V_UROWS
                CMP     R11, DIS_COL
        ?C      DEC     @V_UROWS, @V_UROWS  ; the text went on in the next row
                SUB     R1, R7, V_UWIN  ; the instruction's words
                SUB     @V_UN, @V_UN, R1
                ADD     @V_UBIAS, @V_UBIAS, R1
                MOVE    R1, V_UWIN
                MOVE    R2, UWIN
:
                MOVE    @R1++, @R7++
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                DEC[M]  R8, R8
                RET

; df_flush: the rows of the instructions left in V_UWIN. Z as for df_row.
df_flush
                TST     @V_UN
        ?Z      JMP     df_on
                CALL    df_row
        ?!Z     JMP     df_flush
                RET

; df_page: type_more, when the page is full: Z for Q. Uses R1-R6 and R11.
df_page
                MOVE[M] R11, @V_UROWS
        ?!N     JMP     df_on
                CLR     R1
                CALL    hue
                CALL    type_more
        ?Z      RET
                DEC[M]  R11, R11
        ?!Z     SUB     R11, R11, 2     ; a page, not RETURN's row
                MOVE    @V_UROWS, R11
df_on
                CMP     R0, 1           ; not Z
                RET

; dis_fields: the fields of the ALU or SHIFT instruction R9 at V_UF, in
; field order dest, s0, s1. Uses R1.
dis_fields
                SHR     R1, R9, 14
                AND     @V_UF, R1, 0x7F
                SHR     R1, R9, 7
                AND     @V_UF+1, R1, 0x7F
                AND     @V_UF+2, R9, 0x7F
                RET

; dis_nops: the number of operands of the mnemonic of the ALU or SHIFT
; instruction R9, in R2 and at V_UNOPS. Uses R1 and R2.
dis_nops
                SHR     R1, R9, 21
                AND     R1, R1, 0xF     ; the opcode
                MOVE    R2, 3
                AND[M]  R0, R9, 0x08000000
        ?Z      MOVE    R2, @U_NOPS[R1]  ; an ALU instruction's
                MOVE    @V_UNOPS, R2
                RET

; u_stmt: the condition, the mnemonic with its modifiers, and the operands
; of the ALU or SHIFT instruction R9. Uses R1-R6 and R10.
u_stmt
                MOVE    R1, R9
                CALL    u_cond
                SHR     R1, R9, 21
                AND     R1, R1, 0xF
                AND[M]  R0, R9, 0x08000000
        ?!Z     ADD     R1, R1, 16      ; the SHIFT names follow the ALU's
                MOVE    R1, @U_NAMES[R1]
                CALL    puts_b
                AND[M]  R0, R9, 0x06000000
        ?Z      JMP     :+              ; no modifier
                MOVE    R1, 0x5B        ; [
                CALL    MON_PUTC
                AND[M]  R0, R9, 0x04000000
        ?!Z     MOVE    R1, 0x43        ; C
        ?!Z     CALL    MON_PUTC
                AND[M]  R0, R9, 0x02000000
        ?!Z     MOVE    R1, 0x4D        ; M
        ?!Z     CALL    MON_PUTC
                MOVE    R1, 0x5D        ; ]
                CALL    MON_PUTC
:
                MOVE    R1, 0x20
                CALL    MON_PUTC
                CLR     R10
u_stmt_op
                MOVE    R1, @V_UF[R10]
                MOVE    R2, @V_UC[R10]
                CLR     R3
                TST     R10
        ?Z      ONE     R3              ; the dest
                CALL    u_op
                MOVE    R10++, R10
                CMP     R10, @V_UNOPS
        ?Z      RET
                CLR     R1
                CALL    hue
                MOVE    R1, S_UCOMMA
                CALL    puts_b
                JMP     u_stmt_op

; u_unused: the fields that the mnemonic does not use and that are not
; R0, by name, in brackets, as nicedis.py writes them after the .DAT.
; Uses R1-R6, R10, and R11.
u_unused
                CLR     R1
                CALL    hue
                MOVE    R1, S_UOPEN
                CALL    puts_b
                MOVE    R10, @V_UNOPS
                CLR     R11             ; not 0 after the first
u_unused_f
                CLR     R1
                CALL    hue
                CMP     R10, 3
        ?Z      MOVE    R1, 0x29        ; )
        ?Z      JMP     MON_PUTC        ; which returns to the caller
                TST     @V_UF[R10]
        ?Z      JMP     :+
                TST     R11
        ?!Z     MOVE    R1, S_UCOMMA
        ?!Z     CALL    puts_b
                ONE     R11
                MOVE    R1, @U_FIELDS[R10]
                CALL    puts_b
                MOVE    R1, @V_UF[R10]
                MOVE    R2, @V_UC[R10]
                CLR     R3
                CALL    u_op
:
                MOVE    R10++, R10
                JMP     u_unused_f

; u_dat: .DAT, the words from R7 up to R12 in hex, and the ; of the
; comment that says what they would do. Uses R1-R6 and R11.
u_dat
                CLR     R1
                CALL    hue
                MOVE    R1, S_UDAT
                CALL    puts_b
                MOVE    R11, R7
:
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    R1, S_U0X
                CALL    puts_b
                MOVE    R1, @R11++
                MOVE    R2, 8
                CALL    u_hex
                CLR     R1
                CALL    hue
                CMP     R11, R12
        ?Z      MOVE    R1, S_USEMI
        ?Z      JMP     puts_b          ; which returns to the caller
                MOVE    R1, S_UCOMMA
                CALL    puts_b
                JMP     :-

; u_cond: the condition of the instruction word R1 and a blank, or nothing
; for "always". Uses R1-R5.
u_cond
                SHR[M]  R5, R1, 28      ; NEG and SEL
        ?Z      RET
                MOVE    R1, 0x3F        ; ?
                CALL    MON_PUTC
                AND[M]  R0, R5, 8
        ?Z      JMP     :+
                MOVE    R1, 0x21        ; !
                CALL    MON_PUTC
:
                AND     R1, R5, 7
                CMP     R1, 6
        ?C      JMP     :+
                PUSH    R1              ; F0 or F1
                MOVE    R1, 0x46        ; F
                CALL    MON_PUTC
                POP     R1
                ADD     R1, R1, 0x2A    ; 0 or 1
                JMP     :++
:               MOVE    R1, @TEXT_B+4*S_UFLAGS[R1]
:               CALL    MON_PUTC
                MOVE    R1, 0x20
                JMP     MON_PUTC        ; which returns to the caller

; u_op: the operand of the field R1, with its constant R2, in the syntax
; of nice_cpu's ISA.md §10.2, as nicedis.py writes it, the constant in
; lower-case hex without leading zeros. R3 is not 0 for a dest, whose
; mode 001 is Rx--, which bit 7 of R5 marks. Uses R1-R6.
u_op
                MOVE    R5, R1          ; the field
                MOVE    R6, R2          ; the constant
                TST     R3
        ?Z      JMP     :+
                AND     R4, R1, 0x70
                CMP     R4, 0x10
        ?Z      OR      R5, R5, 0x80    ; Rx--
:
                MOVE    R1, HUE_NAME
                CALL    hue
                AND[M]  R0, R5, 0x40
        ?Z      JMP     :+
                MOVE    R1, 0x40        ; @
                CALL    MON_PUTC
:
                AND     R4, R5, 0x30
                CMP     R4, 0x30
        ?Z      JMP     u_op_const
                CMP     R4, 0x10
        ?!Z     JMP     :+
                AND[M]  R0, R5, 0x80
        ?!Z     JMP     :+
                MOVE    R1, S_UDEC      ; --Rx
                CALL    puts_b
:
                AND     R1, R5, 0xF
                CALL    u_reg
                AND     R4, R5, 0x30
                CMP     R4, 0x20
        ?Z      MOVE    R1, S_UINC      ; Rx++
        ?Z      JMP     puts_b          ; which returns to the caller
                AND[M]  R0, R5, 0x80
        ?Z      RET
                MOVE    R1, S_UDEC      ; Rx--
                JMP     puts_b
u_op_const
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    R1, S_U0X
                CALL    puts_b
                PUSH    R5
                MOVE    R1, R6
                ONE     R2
                CALL    u_hex
                AND[M]  R1, @SP++, 0xF  ; the register
        ?Z      RET                     ; R0: the constant alone
                PUSH    R1
                MOVE    R1, HUE_NAME
                CALL    hue
                MOVE    R1, 0x5B        ; [
                CALL    MON_PUTC
                POP     R1
                CALL    u_reg
                MOVE    R1, 0x5D        ; ]
                JMP     MON_PUTC

; u_reg: R and the number R1 in decimal. Uses R1-R4.
u_reg
                PUSH    R1
                MOVE    R1, 0x52        ; R
                CALL    MON_PUTC
                POP     R1
                JMP     _io_putdec      ; which returns to the caller

; u_hex: R1 in lower-case hex, with R2 digits, 1 to 8, or more if it needs
; them, and no other leading zeros. Uses R1-R6.
u_hex
                MOVE    R5, R1
                MOVE    R6, 8           ; the digits left
:
                CMP     R6, R2
        ?Z      JMP     :+
                AND[M]  R0, R5, 0xF0000000
        ?!Z     JMP     :+
                SHL     R5, R5, 4       ; a leading zero
                DEC     R6, R6
                JMP     :-
:
                ROL     R5, R5, 4       ; the top digit to the bottom
                AND     R1, R5, 0xF
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 0x27    ; a to f
                CALL    MON_PUTC
                DEC[M]  R6, R6
        ?!Z     JMP     :-
                RET

; The text of u: the mnemonics of the ALU instructions by opcode, and then
; the SHIFT instructions', with the aliases, and the control commands; the
; operands of each ALU mnemonic; the names of the fields; and the pieces
; of a row
U_NAMES         .DAT    U_MOVE, U_SUB, U_MDBL, U_ADD, U_DBL, U_DEC, U_NOT, U_NOR
                .DAT    U_IAND, U_NAND, U_XOR, U_IOR, U_XNOR, U_AND, U_ONE, U_OR
                .DAT    U_SHL, U_S1, U_S2, U_S3, U_S4, U_S5, U_ROL, U_BPL
                .DAT    U_SHR, U_S9, U_S10, U_S11, U_S12, U_S13, U_ROR, U_BPR
U_CTRL          .DAT    U_HALT, 0, 0, 0, U_JMP, U_JMPR, U_CALL
U_NOPS          .DAT    2, 3, 3, 3, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 1, 3
U_FIELDS
                .DAT    U_FDEST, U_FS0, U_FS1
DIS_KINDS
                .DAT    dis_insn, dis_cmd, dis_ret, dis_call, dis_rsvd
                .DAT    dis_pseudo, dis_pseudo, dis_pseudo, dis_pseudo
                .DAT    dis_pseudo, dis_pseudo, dis_pseudo, dis_other, dis_cut
; The quick instructions by command, from 8 to 20 (nice_cpu's ISA.md
; §5.4), 0 for the reserved 14 and 15: the word of the instruction that
; each stands for, with R0 in its registers and condition, and above it
; bit 28 for Rx in s0, where it is not the dest, bit 29 for an Ry, in
; the other field, and bit 30 for an Ry that is not to be R0
U_QUICK
                .DAT    0x00001800      ; MOVE Rx, c
                .DAT    0x12200030      ; SUB[M] R0, Rx, c
                .DAT    0x101C0000      ; MOVE @c, Rx
                .DAT    0x00003800      ; MOVE Rx, @c
                .DAT    0x02003800      ; MOVE[M] Rx, @c
                .DAT    0x13A00030      ; AND[M] R0, Rx, c
                .DAT    0, 0
                .DAT    0x20600030      ; ADD Rx, Ry, c
                .DAT    0x21A00030      ; AND Rx, Ry, c
                .DAT    0x701C0000      ; MOVE @c[Ry], Rx
                .DAT    0x60003800      ; MOVE Rx, @c[Ry]
                .DAT    0x28000030      ; SHL Rx, Ry, n, with its opcode and M
; The pseudo-instructions of u, in the order in which they are tried, after
; RET and CALL (README.md): the mask and the value of the instruction word
; without its condition, the name, the first field shown, and the number
; of fields shown. The masks take in the opcode and the modifiers, which
; must be 0 but for the [M] of TST and CMP, and the field that is unused,
; which must be R0.
U_PSEUDO
                .DAT    0x0FFFFFFF, 0x00000000, U_NOP, 0, 0  ; MOVE R0, R0
                .DAT    0x0FFFC07F, 0x0003C000, U_JMP, 1, 1  ; MOVE R15, s0
                .DAT    0x0FFFC07F, 0x00174000, U_PUSH, 1, 1  ; MOVE @--R13, s0
                .DAT    0x0FE03FFF, 0x00003680, U_POP, 0, 1  ; MOVE dest, @R13++
                .DAT    0x0FE03FFF, 0x00000000, U_CLR, 0, 1  ; MOVE dest, R0
                .DAT    0x0FFFC07F, 0x02000000, U_TST, 1, 1  ; MOVE[M] R0, s0
                .DAT    0x0FFFC000, 0x02200000, U_CMP, 1, 2  ; SUB[M] R0, s0, s1
U_PSEUDOS       .EQU    7
U_NOP           .ASCII_B 'NOP'
U_JMP           .ASCII_B 'JMP'
U_PUSH          .ASCII_B 'PUSH'
                .DAT    0
U_POP           .ASCII_B 'POP'
U_CLR           .ASCII_B 'CLR'
U_TST           .ASCII_B 'TST'
U_CMP           .ASCII_B 'CMP'
U_MOVE          .ASCII_B 'MOVE'
                .DAT    0
U_SUB           .ASCII_B 'SUB'
U_MDBL          .ASCII_B 'MDBL'
                .DAT    0
U_ADD           .ASCII_B 'ADD'
U_DBL           .ASCII_B 'DBL'
U_DEC           .ASCII_B 'DEC'
U_NOT           .ASCII_B 'NOT'
U_NOR           .ASCII_B 'NOR'
U_IAND          .ASCII_B 'IAND'
                .DAT    0
U_NAND          .ASCII_B 'NAND'
                .DAT    0
U_XOR           .ASCII_B 'XOR'
U_IOR           .ASCII_B 'IOR'
U_XNOR          .ASCII_B 'XNOR'
                .DAT    0
U_AND           .ASCII_B 'AND'
U_ONE           .ASCII_B 'ONE'
U_OR            .ASCII_B 'OR'
U_SHL           .ASCII_B 'SHL'
U_S1            .ASCII_B '0<1'
U_S2            .ASCII_B '0<C'
U_S3            .ASCII_B 'C<0'
U_S4            .ASCII_B 'C<1'
U_S5            .ASCII_B 'C<C'
U_ROL           .ASCII_B 'ROL'
U_BPL           .ASCII_B 'BPL'
U_SHR           .ASCII_B 'SHR'
U_S9            .ASCII_B '1>0'
U_S10           .ASCII_B 'C>0'
U_S11           .ASCII_B '0>C'
U_S12           .ASCII_B '1>C'
U_S13           .ASCII_B 'C>C'
U_ROR           .ASCII_B 'ROR'
U_BPR           .ASCII_B 'BPR'
U_HALT          .ASCII_B 'HALT'
                .DAT    0
U_JMPR          .ASCII_B 'JMPR'
                .DAT    0
U_CALL          .ASCII_B 'CALL'
                .DAT    0
U_FDEST         .ASCII_B 'dest: '
U_FS0           .ASCII_B 's0: '
                .DAT    0
U_FS1           .ASCII_B 's1: '
                .DAT    0
S_UFLAGS
                .ASCII_B '1XCZNV'
S_URET          .ASCII_B 'RET'
S_UCALL         .ASCII_B 'CALL '
S_URSVD         .ASCII_B 'reserved control word'
S_UCUT          .ASCII_B 'cut off'
S_UQUICK
                .ASCII_B ' (quick)'
                .DAT    0
S_UDAT          .ASCII_B '.DAT '
S_U0X           .ASCII_B '0x'
S_USEMI         .ASCII_B ' ; '
S_UOPEN         .ASCII_B ' ('
S_UDEC          .ASCII_B '--'
S_UINC          .ASCII_B '++'
S_UBLANK
                .ASCII_B '         '
