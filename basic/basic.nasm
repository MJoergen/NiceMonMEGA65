; BASIC in the ROM (issue #54, doc/BASIC.md), an image of its own at
; BASIC_BASE, 0x2800, assembled apart from the monitor's (issue #152).
; It calls the monitor through the entries of the dispatch table alone,
; their .EQUs in ../monitor/mon.nasm, as a program does. The Makefile
; here joins the sources of ../rom.mk, BAS_SOURCES: this file first, then
; basic_expr.nasm, basic_prog.nasm, basic_cmd.nasm, basic_net.nasm,
; basic_time.nasm, basic_dis.nasm, basic_edit.nasm, basic_str.nasm,
; basic_struct.nasm, basic_mach.nasm, basic_trap.nasm,
; basic_snd.nasm, basic_file.nasm, and basic_dbg.nasm, and the
; monitor's common.nasm, monlib.nasm, and mon.nasm, of which BASIC has
; copies of its own, of the last two the parts that it calls.
;
; This file has the main loop, the scanner of a statement's items, and
; BASIC's keywords, messages, and help, packed with .ASCII_B and read
; through the byte window, so that they take no RAM. Stage 1 (issue #112)
; is the shell: the monitor's commands as statements, on the routines
; that the commands had, in basic_cmd.nasm, basic_dis.nasm,
; basic_net.nasm, and basic_time.nasm, with the scanner of issue #115.
; Stage 2 (issue #113) has the numbers, in basic_expr.nasm: the
; tokenizer, the expressions, the variables, the errors, and PRINT, LET,
; and POKE. Stage 3 (issue #114) has the programs, in basic_prog.nasm.
; Stage 4 (issue #60) has the programs' texts on a card and from a TFTP
; server: SAVE "NAME", LOAD "NAME", and RUN "NAME", in basic_cmd.nasm.
; Stage 5 (issue #116) has the strings, DATA, and READ, in basic_str.nasm.
; Stage 6 (issue #117) has the functions, in basic_expr.nasm, stage 7
; (issue #118) the screen editor, in basic_edit.nasm, and stage 8 (issue
; #119) the structure, ON, DEF FN, DEF PROC, LOCAL, DO and LOOP, and the
; block IF, in basic_struct.nasm, stage 9 (issue #120) the errors in a
; program, TRAP and RESUME, in basic_trap.nasm, and stage 10 (issue
; #121) the machine, TI, SLEEP, the colors, and the cursor, in
; basic_mach.nasm. The sound (issue #178), OPM, SOUND, and VOL, is in
; basic_snd.nasm, and the data files (issue #180), DOPEN#, DCLOSE,
; PRINT#, LINE INPUT#, BGET, EOF, LOF, and DIR$, in basic_file.nasm.
; The debugger (issue #200), TRACE, STEP, the line at a stop, VARS,
; WHERE, and BREAK, is in basic_dbg.nasm. FIND and CHANGE (issue #162)
; are in basic_edit.nasm.
;
; The image starts with two vectors, which the monitor jumps to: at
; BAS_COLD, the end of its cold start, which goes to bas_start, and at
; BAS_WARM, mon_exit, which goes to bas_warm. bas_start prints the
; banner and goes to main, and bas_warm prints the status and goes to
; main. main is where BASIC starts again: it sets SP to STACK, prints
; READY., and reads lines with getline (basic_prog.nasm). A line that starts
; with a number is stored (basic_prog.nasm), and any other is made tokens
; by tokenize (basic_expr.nasm) and run. An empty line, or one of blanks
; only, runs nothing and prints no READY. run runs the statements of the
; line, with colons between them, and then those of the next line while
; a program runs.
;
; The scanner. R8 is the next token of the statement. A keyword is a
; whole name, in either case. The byte after each keyword, below "A",
; gives its program: the offset of its first op in OPS, plus 0x20. An op
; is a byte, with the kind of the item in bits 2..1: a number (OP_N),
; which is an expression, a string in quotes (OP_S), a comma (OP_C), or
; the end of the statement (OP_E). A string is a string expression, and
; a number one that does not start as a string does. When the item is there, the next op
; follows, and the end of the statement runs it. When it is not there,
; the op says what follows: with OP_F the statement fails, with OP_SKIP
; the next op is passed over, and with neither the next op follows. A
; statement that fails prints Syntax error and the lines of HELP that
; start with its keyword, as err does for every Syntax error in a
; statement. An item that is not there leaves R8 where it was, so that
; the next op looks at the same token. The scan goes from the left, and
; the first item that fails decides: SAVE "X", "Y", 1/0 is a Syntax
; error at its second comma, before its number is computed.
;
; The values of the items go to the slots at V_ARGS, slot 1 first, and a
; comma moves to the next, slot 2, then slot 4, then slot 8: R12 has the
; slot's number, and its value is at V_ARGS-1 + R12. R11 has the bits of
; the slots that got a number. When the statement ends, R1, R2, R3, and
; R4 are slots 1, 2, 4, and 8, and the statement's routine of ACTS runs, with R11
; and with R8 at the end of the statement, and returns to run_next. The
; routines use any register, as run_next takes the end from V_TP. Slots
; 1, 2, and 8 are 0 for a statement that has no string or number there.

; BASIC's RAM, BASIC_WORDS words from STACK (common.nasm), below the
; monitor's, which BASIC reaches through the entries alone (issue #152)
V_NEXT          .EQU    0xFFFFE800      ; the address that the next DUMP goes on at
V_UNEXT         .EQU    0xFFFFE801      ; the address that the next DIS goes on at
V_LOUT          .EQU    0xFFFFE802      ; the outputs of mon_out while LOAD reads its lines
V_LEND          .EQU    0xFFFFE803      ; the last byte that LOAD read, for the LF of a CR LF
V_LPOS          .EQU    0xFFFFE804      ; for LOAD from a file: the next free word of V_LINE
V_TLIST         .EQU    0xFFFFE805      ; not 0 for a listing of TFTP, of DIR, which bin_eol shows
V_LBAS          .EQU    0xFFFFE806      ; while LOAD reads a program's text: 1 before its first line, 2 after, else 0
V_OPEN          .EQU    0xFFFFE807      ; the file that LOAD or SAVE has open, its handle plus 1, -1 for TFTP's endpoint, -2 for that of a write, -3 for HTTP$'s connection, or 0
V_ARGS          .EQU    0xFFFFE808      ; the values of a statement, 8 words, slots 1, 2, 4, and 8 at V_ARGS, +1, +3, and +7
V_LSTATS        .EQU    0xFFFFE810      ; for LOAD: the counts of bin_line, 7 words
V_NET           .EQU    0xFFFFE818      ; for IP, DHCP, and NTP: the words of net_config and net_servers, 6 words
V_BI            .EQU    0xFFFFE820      ; for the clock, BASIC's block of common.nasm's conversions: the fields of a date and a time to set, and a 7th word,
V_BF            .EQU    0xFFFFE826      ; the fields of the clock's time, which is the 7th of V_BI, and its days since 1970
V_UF            .EQU    0xFFFFE830      ; for DIS: the fields dest, s0, and s1,
V_UC            .EQU    0xFFFFE833      ; their constant words,
V_UNOPS         .EQU    0xFFFFE836      ; and the operands of the mnemonic
V_ECOL          .EQU    0xFFFFE840      ; for the screen editor: the color of the characters typed,
V_ESR           .EQU    0xFFFFE841      ; the row where the line's first key came, less the rows scrolled since,
V_ESC           .EQU    0xFFFFE842      ; and its column,
V_EMOV          .EQU    0xFFFFE843      ; not 0 once a key did more than type at the end of the text,
V_EKEY          .EQU    0xFFFFE844      ; and not 0 once the line's first key came
V_EWANT         .EQU    0xFFFFE84D      ; the position in its line that the cursor keys up and down keep, or -1,
V_ETR           .EQU    0xFFFFE84E      ; the cursor's row of the text while rows back are shown, below 0 in the scrollback,
V_ETC           .EQU    0xFFFFE84F      ; and its column
V_ETOK          .EQU    0xFFFFE845      ; not 0 while the line typed is tokenized,
V_EPOS          .EQU    0xFFFFE846      ; and where in V_LINE its error was, for ed_redo, or 0
V_AUTO          .EQU    0xFFFFE847      ; AUTO's step, or 0 when it is off, after the line V_LNUM
V_TSRV          .EQU    0xFFFFE8A0      ; for TFTP: the server's IP address,
V_TTID          .EQU    0xFFFFE8A1      ; its port, its TID, 0 before its first DATA,
V_TBLK          .EQU    0xFFFFE8A2      ; the block waited for,
V_TLEN          .EQU    0xFFFFE8A3      ; the bytes of the packet at V_TPKT,
V_TTIME         .EQU    0xFFFFE8A4      ; the microseconds when it was sent,
V_TEND          .EQU    0xFFFFE8A5      ; the bytes of the DATA's block, or of an ERROR,
V_TPORT         .EQU    0xFFFFE8A6      ; the server's port for the RRQ or the WRQ,
V_TOP           .EQU    0xFFFFE8A7      ; the request's opcode, 1 for an RRQ or 2 for a WRQ,
V_HBODY         .EQU    0xFFFFE8A8      ; for HTTP$, with TFTP's server, TID, time, and port: the body's first character,
V_HN            .EQU    0xFFFFE8A9      ; its characters, or the request's end until it is sent,
V_HCP           .EQU    0xFFFFE8AA      ; the code point of a sequence of UTF-8,
V_HNEED         .EQU    0xFFFFE8AB      ; and its bytes still to come,
V_HLINE         .EQU    0xFFFFE8AC      ; the characters of a header's line at V_TPKT, or -1 in the body,
V_HCL           .EQU    0xFFFFE8AD      ; the bytes of the body that Content-Length leaves, or -1,
V_HSTAT         .EQU    0xFFFFE8AE      ; the status, or 0 before the status line,
V_HDS           .EQU    0xFFFFE8AF      ; and the characters of the text for DS$ at V_HDST
V_TPKT          .EQU    0xFFFFE8B0      ; and the packet sent, a byte per word, up to TFTP_PKT, or in a write the one received
V_NTPIP         .EQU    0xFFFFE910      ; for NTP: the server's IP address, which dns_lookup writes
V_ENT           .EQU    0xFFFFE920      ; for DIR: an entry of fs_readname, 4 words,
V_NAME          .EQU    0xFFFFE924      ; and its name, 256 words
V_BLINE         .EQU    0xFFFFE924      ; for LOAD and SAVE of a program's text: the name, then a line of the file, in V_NAME
BLINE_MAX       .EQU    254             ; the characters of that line, with one over and a 0
V_FBUF          .EQU    0xFFFFEA24      ; for LOAD and SAVE: the bytes of fs_read and fs_write, FBUF_BYTES words
V_TBUF          .EQU    0xFFFFEAA4      ; for TFTP: a packet that udp_recv copied, or in a write the one sent, TFTP_MAX words,
V_TSRC          .EQU    0xFFFFECA8      ; and its source's IP address and port, 2 words, to 0xFFFFECA9
V_LBEG          .EQU    0xFFFFECAA      ; for LOAD from a file: the line, V_LINE or V_BLINE,
V_LLIM          .EQU    0xFFFFECAB      ; and the word after its last character
V_SPOS          .EQU    0xFFFFECAC      ; while SAVE writes a program's text: the next free word of V_FBUF, else 0,
V_SERR          .EQU    0xFFFFECAD      ; and the error of a write, or 0
V_RUNF          .EQU    0xFFFFECAE      ; not 0 for RUN "NAME", which runs what LOAD loads
V_TLIM          .EQU    0xFFFFECAF      ; for the tokenizer: the last word of its tokens less 6, which a token starts below
V_NTPQ          .EQU    0xFFFFEAA4      ; for NTP, in V_TBUF: the query, 48 words,
V_NTPA          .EQU    0xFFFFEAD4      ; and the answer, 48 words

; The vectors, at BAS_COLD and BAS_WARM (common.nasm), which the monitor
; jumps to, and the header (issue #153, doc/BASIC_ROM.md, "The image").
; The words that are 0 here, the length, the checksum, the version as a
; number, and the flags, ../tools/basic_rom.py fills in after assembly.
; Each vector is the long form of a jump, two words, as the header's
; layout has it from before nice_cpu V3.0, where a JMP to a label became
; one word.
                .ORG    BASIC_BASE
                MOVE    R15, bas_start  ; +0: the cold start
                MOVE    R15, bas_warm   ; +2: the warm start
                .DAT    BAS_MAGIC       ; +4: the magic word, NBAS in packed ASCII
                .DAT    65536*MON_LAYOUT+MON_ENTRIES  ; +5: the interface
                .DAT    0               ; +6: the length in words, from BASIC_BASE
                .DAT    0               ; +7: the checksum, the sum over the length is 0
                .DAT    VERSION         ; +8: the version text, as the banner shows it
                .DAT    0               ; +9: the version as a number
                .DAT    0               ; +10: the flags, bit 0 "keep"
                .DAT    BASIC_WORDS     ; +11: the words of BASIC's RAM, from STACK

; bas_warm: where mon_exit goes, with R1 the status of the program that
; left: the endpoint of UDP and the channels of TCP forgotten, which
; mon_exit closed, the status shown, as SYS shows it, and then the main
; loop
bas_warm
                MOVE    SP, STACK
                CLR     @V_UDP          ; mon_exit closed the endpoint of UDP,
                CALL    tch_forget      ; and TCP's handles
                CALL    sys_status
                JMP     main

; bas_start: where the cold start goes, at its end: the banner, and DUMP
; and DIS at 0x8000, and then the main loop
bas_start
                CLR     @V_HIMEM        ; the RAM's top
                CLR     @V_CH           ; no channel open, and no folder of DIR$,
                CLR     @V_CH+CH_WORDS  ; as the monitor's cold start closed them,
                CLR     @V_DHAND
                CLR     @V_DSIZE        ; and no entry of DIR$, so LOF(0) is 0
                CLR     @V_UDP          ; no endpoint of UDP, as the cold start closed it,
                CLR     @V_USRC         ; and no datagram yet,
                CLR     @V_USRC+1
                CALL    tch_forget      ; and no channel of TCP, as it freed their handles
                MOVE    @V_RND, RND_SEED_LO  ; the same numbers of RND at each cold start
                MOVE    @V_RND+1, RND_SEED_HI
                CALL    new_prog        ; no program, and no variables
                CLR     @V_RHEAD        ; no keys typed ahead
                CLR     @V_EPOS         ; no line to show again
                CLR     @V_ER           ; no error yet, ER 0 and EL -1,
                MOVE    @V_EL, 0xFFFFFFFF
                CLR     @V_DS           ; and no failure, DS 0
                CLR     @V_RTAIL
                MOVE    @V_LISTO, 3     ; LIST indented and in colors
                MOVE    @V_VOL, 15      ; the voices' own volume,
                CALL    snd_reset       ; and no note,
                CALL    snd_init        ; and the program's instruments the plain tone
                CLR     @V_LCOL
                MOVE    @V_POLL, POLL_EVERY
                CALL    dbg_init        ; the debugger off (basic_dbg.nasm)
                MOVE    @V_NEXT, PROGRAM
                MOVE    @V_UNEXT, PROGRAM
                CALL    versions
                CALL    _io_crlf
                MOVE    R1, S_HINT
                CALL    puts_b_crlf

; main: READY., on a row of its own, with the cursor shown and blinking,
; as a program may have hidden it (CURSOR), the row after it blank, whatever
; was left there (ed_fresh), and the lines, each tokenized and run with a
; fresh SP. A PRINT with ; that filled its row left the cursor at the
; next row's start, which goes on from it (scr_links): scr_moveto to
; where the cursor is forgets that wrap, so READY. is no part of the
; line that was printed.
main            CLR     @V_AUTO         ; READY. ends AUTO
main_auto
                MOVE    SP, STACK
                CMP     @V_SBASE, STACK
        ?!Z     CALL    drop_run        ; in a FN over lines: no frames, no CONT
                MOVE    @V_SBASE, STACK
                MOVE    @V_ELIM, STACK-EXPR_ROOM
                MOVE    @V_SFP, @V_FP   ; an error before a statement runs unwinds none
                CLR     @V_SSB
                CALL    files_end       ; what an error or the break key left open
                CALL    hue_off         ; and the colors of a listing
                CALL    gr_text         ; and the text, which a line typed hid (basic_mach.nasm)
                CLR     @V_CUR          ; direct mode
                CLR     @V_DSTEP        ; no STEP that an END or an error ended
                CLR     @V_SSP          ; no strings
                CLR     @V_STORE
                CLR     @V_ETOK
                CLR     @V_REDO
                CLR     @V_FBEG         ; no FIND that the break key ended
                AND     R1, @SCR_CTL, 0xFFFFFF8F  ; the cursor shown and blinking,
                OR      @SCR_CTL, R1, 0x60  ; which a program may have changed
                CALL    SCR_GETXY
                TST     R1
        ?!Z     CALL    _io_crlf        ; after PRINT with ; or , at its end
                CALL    SCR_GETXY       ; where a wrap left the cursor, READY. or
                CALL    SCR_MOVETO      ; AUTO's number starts a line of its own
                TST     @V_AUTO
        ?!Z     JMP     main_line       ; AUTO, with no READY.
                MOVE    R1, S_READY
                CALL    puts_b_crlf
                CALL    ed_fresh        ; the line on a row of blanks
                TST     @V_EPOS         ; after an error of the tokenizer,
        ?!Z     CALL    ed_redo         ; the line again, the cursor at the error
main_line
                TST     @V_AUTO
        ?!Z     CALL    auto_put        ; the next line's number
                CLR     R1              ; CTRL-C empties the line
                CALL    getline
                ONE     @V_ETOK         ; an error of the tokenizer shows it again
                MOVE    R5, V_LINE
:
                CMP     @R5, 0x20
        ?Z      MOVE    R5++, R5
        ?Z      JMP     :-
                TST     @V_AUTO
        ?!Z     CALL    auto_end        ; a number alone, or nothing, ends AUTO
                SUB     R1, @R5, 0x30
                CMP     R1, 10
        ?C      JMP     enter_line      ; a number: a line to store
                CALL    tokenize
                CLR     @V_ETOK
                CALL    typed_gone      ; the frames of the typed lines it took the place of
                MOVE    R8, V_TOK
                TST     @R8
        ?Z      JMP     main_line       ; blanks only
; run: the statements from R8, with colons between them. A statement is
; a keyword, or a variable and =. Each returns to run_next, with the end
; of the statement at V_TP. At the end of a line, the next line of the
; program runs, while one runs, and an ELSE at a statement's start, after
; the statements of THEN, ends the line.
run
                MOVE    @V_KW, R0
                MOVE    R1, @R8
                CMP     R1, T_COLON
        ?Z      MOVE    R8++, R8
        ?Z      JMP     run
                TST     R1
        ?Z      JMP     run_eol
                CMP     R1, T_ELSE
        ?Z      JMP     run_else
                DEC[M]  @V_POLL, @V_POLL
        ?Z      CALL    poll            ; the break key, and the debugger's hook
                TST     @V_SON
        ?!Z     CALL    snd_tick        ; the end of a note (basic_snd.nasm)
                TST     @V_FLINE
        ?!Z     JMP     frame_chk       ; ON FRAME's handler (basic_prog.nasm)
run_stmt
                MOVE    @V_STMT, R8     ; for TRAP: the statement,
                MOVE    @V_SFP, @V_FP   ; and its frames
                MOVE    R1, @R8
                PUSH    run_next
                SHR     R2, R1, 24
                CMP     R2, K_VAR
        ?!Z     CMP     R2, K_ARR
        ?Z      JMP     st_assign
                CMP     R2, K_KW
        ?!Z     JMP     run_other
                MOVE    R8++, R8
                SHR     R2, R1, 8
                AND     R2, R2, 0xFF    ; the index of the keyword
                ADD     @V_KW, R2, 1
                DBL     R3, R2
                MOVE    R3, @H_ACTS[R3]  ; its routine
                CMP     R2, I_DELETE
        ?Z      CALL    del_kind        ; DELETE of lines, or of a file
                CMP     R2, I_PRINT
        ?!C     JMP     R3              ; PRINT and LET read their own items
                PUSH    R3              ; the routine, which k_end returns to
                AND     R1, R1, 0xFF
                ADD     R10, R1, TEXT_B+4*OPS-0x20
                CLR     R11
                ONE     R12
                MOVE    @V_ARGS, R0
                MOVE    @V_ARGS+1, R0
                MOVE    @V_ARGS+7, R0
; The ops, from R10
bas_op
                MOVE    R3, @R10++
                AND     R5, R3, 6
                MOVE    R5, @H_KINDS[R5]
                CALL    R5
        ?!Z     JMP     :+
                MOVE    @V_ARGS-1[R12], R1
                JMP     bas_op
:
                AND[M]  R0, R3, OP_SKIP
        ?!Z     MOVE    R10++, R10
        ?!Z     JMP     bas_op
                AND[M]  R0, R3, OP_F
        ?Z      JMP     bas_op
                JMP     err_syntax      ; with the lines of HELP of the statement
run_next
                MOVE    R8, @V_TP
                JMP     run
; run_other: a statement that is no keyword's and no number's assignment:
; a string's, a block's ELSE, PROCNAME, = of a FN, or TIME$ =
run_other
                CMP     R2, K_SVAR
        ?!Z     CMP     R2, K_SARR
        ?Z      JMP     st_sassign
                CMP     R1, T_BELSE
        ?Z      JMP     blk_else
                CMP     R2, K_UFN
        ?Z      JMP     st_proc
                CMP     R1, T_EQ
        ?Z      JMP     st_fnret
                CMP     R1, T_TIMES
        ?Z      JMP     st_timeset
                CMP     R1, T_STEP
        ?Z      JMP     st_step         ; basic_dbg.nasm
                CMP     @1[R8], T_EQ
        ?Z      JMP     err_name        ; TI = 5: a keyword as a variable
                JMP     err_unknown
run_else
                CALL    tok_skip
                TST     @R8
        ?!Z     JMP     run_else
run_eol
                MOVE[M] R1, @V_CUR
        ?Z      JMP     main            ; direct mode
                MOVE    R1++, R8        ; the next line
                CMP     R1, @V_PEND
        ?!C     JMP     run_end         ; the program's end
                MOVE    @V_CUR, R1
                ADD     R8, R1, 2
                JMP     run

; run_end: the program's end, which is FN without = in a FN over lines,
; and closes the channels and UDP's endpoint, as END does
run_end
                CMP     @V_SBASE, STACK
        ?!Z     JMP     err_noeq
                CALL    prog_drop
                JMP     main

; match: Z when the text at R5 starts with the keyword at R3, in either
; case, and no letter, digit, or $ follows it. R3 is then after the byte that
; ends the keyword, R4 that byte, and R5 after the keyword's length in
; the text. Uses R1, R2, and R6.
match
                CLR     R6
:
                MOVE    R4, @R3++
                CALL    kw_ends
        ?C      JMP     :+
                AND     R1, @R5++, 0xDF  ; in upper case, for a letter
                AND     R2, R4, 0xDF    ; and a digit as the text's
                CMP     R1, R2
        ?!Z     ONE     R6
                JMP     :-
:
                MOVE    R1, @R5
                CALL    dval
        ?C      ONE     R6
                CMP     R1, 0x24        ; $: a name goes on, as TIME$ does
        ?Z      ONE     R6
                TST     R6
                RET

; kw_addr: R3 the byte address of the keyword of index R1. Uses R1-R4.
kw_addr
                MOVE    R3, TEXT_B+4*OPS+KEYWORDS
:
                TST     R1
        ?Z      RET
:
                MOVE    R4, @R3++
                CALL    kw_ends
        ?!C     JMP     :-
                DEC     R1, R1
                JMP     :--

; kw_ends: C when R4, the byte of a keyword before R3, ends it: a byte
; below A with a letter after it, the next keyword's first, or the 0
; after the last. A byte below A with another after it is a digit of the
; keyword, as in LOG10. Uses R2.
kw_ends
                CMP     R4, 0x41        ; A
        ?!C     RET                     ; a letter
                DEC     R2, @R3
                CMP     0x3F, R2        ; the byte after is 0 or from A
                RET

; dval: the character R1 as a digit: R2 0 to 9, or 10 to 35 for a letter
; in either case, and C; or R2 0xFFFFFFFF, and no C, for any other
dval
                SUB     R2, R1, 0x30
                CMP     R2, 10
        ?C      RET
                AND     R2, R1, 0xDF
                SUB     R2, R2, 0x41
                CMP     R2, 26
                ADD     R2, R2, 10
        ?!C     NOT     R2, R0
                RET

; The items, each called by bas_op with R8 at its token: Z when it is
; there, with R1 its value and R8 after it.

; k_number: an expression, as a signed word, which sets the bit of the
; slot R12 in R11. It is not there at the end of the statement, a comma,
; or a string's start. Keeps R3 and R10-R12.
k_number
                MOVE    R1, @R8
                TST     R1
        ?!Z     CMP     R1, T_COLON
        ?!Z     CMP     R1, T_COMMA
        ?!Z     CMP     R1, T_ELSE
        ?Z      JMP     k_no
                CALL    is_str
        ?!Z     JMP     k_no
                PUSH    R3
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    eval_word
                POP     R12
                POP     R11
                POP     R10
                POP     R3
                OR      R11, R11, R12
                CMP     R0, R0          ; Z
                RET
k_no
                CMP     R0, 1           ; not Z
                RET

; k_string: a string: R1 its first character, and a 0 after its last.
; A string in quotes alone is that of its token, and any other string
; expression is copied to a buffer of the slot's (basic_str.nasm,
; k_str_expr). Keeps R3 and R10-R12.
k_string
                MOVE    R1, @R8
                CALL    is_str
        ?Z      JMP     k_no
                SHR     R2, R1, 24
                CMP     R2, K_STR
        ?!Z     JMP     :+
                AND     R2, R1, 0xFFFFFF
                ADD     R2, R8, R2
                CMP     @2[R2], T_PLUS
        ?Z      JMP     :+
                MOVE    R1++, R8
                ADD     R8, R2, 2
                CMP     R0, R0          ; Z
                RET
:
                CALL    k_str_expr
                CMP     R0, R0          ; Z
                RET

; k_comma: a comma, after which the values go to the next slot
k_comma
                CMP     @R8, T_COMMA
        ?Z      MOVE    R8++, R8
        ?Z      ADD     R12, R12, R12
                RET

; k_end: the end of the statement, a colon or the end of the line, which
; runs it: it returns to the routine, with R1-R3 the slots, instead of
; to bas_op, and the end at V_TP
k_end
                CALL    at_end
        ?!Z     RET
                POP     R0
                MOVE    @V_TP, R8
                MOVE    R1, @V_ARGS
                MOVE    R2, @V_ARGS+1
                MOVE    R3, @V_ARGS+3
                MOVE    R4, @V_ARGS+7
                RET

; The routines of the statements that are not those of basic_cmd.nasm,
; basic_dis.nasm, basic_net.nasm, or basic_time.nasm alone

; TIME ["D T"]: clock_cmd with the string, or the end of the line
bas_time
                TST     R1
        ?Z      MOVE    R1, ZERO        ; an empty string
                JMP     clock_cmd
ZERO            .DAT    0

; NTP ["S"] [, "Z"]: an empty S is none
bas_ntp
                TST     R1
        ?!Z     TST     @R1
        ?Z      CLR     R1
                JMP     st_ntp

; BAUD [RATE], DUMP [A] [, N], and DIS [A] [, N], with the bits of the
; numbers given
bas_baud
                MOVE    R2, R11
                JMP     st_baud
bas_dump
                MOVE    R3, R11
                JMP     st_dump
bas_dis
                MOVE    R3, R11
                JMP     st_dis

; DIR, DIR SLOT, DIR "PATH", and DIR "IP" [, "PAT"]. A negative SLOT,
; which st_dir would take as none, is one that no board has. A string
; is a TFTP server's when it is an IP address, as tftp_req takes it,
; with a port or not, or when a pattern comes after it; any other is the
; path of a folder of the card mounted (issue #168).
bas_dir
                CLR     R4              ; no path
                TST     R11
        ?Z      JMP     :+
                TST     R1
        ?N      MOVE    R1, 0x7FFFFFFF  ; no such slot
                JMP     st_dir          ; the slot
:
                TST     R1
        ?Z      NOT     R1, R0          ; the card mounted
        ?Z      JMP     st_dir
                TST     R2
        ?!Z     JMP     :+              ; a pattern
                PUSH    R1
                CALL    ip_like
                POP     R4
                TST     R2
        ?!Z     MOVE    R1, R4
        ?!Z     CLR     R2
        ?!Z     JMP     :+              ; an IP address
                NOT     R1, R0          ; a path, of the card mounted
                JMP     st_dir
:
                ONE     R3
                JMP     st_tftp

; ip_like: R2 = 1 when the string at R1 is an IP address after blanks,
; with a : or only blanks after it, as tftp_req takes it, or else 0.
; Uses R1-R6.
ip_like
                CMP     @R1, 0x20
        ?Z      MOVE    R1++, R1
        ?Z      JMP     ip_like
                CALL    get_ip
                TST     R2
        ?Z      RET
                CMP     @R3, 0x3A       ; :
        ?Z      RET
                CALL    rest_blank
        ?!Z     CLR     R2
                RET

; LOAD, LOAD "NAME", LOAD "NAME", SLOT, and LOAD "NAME", "IP". A name that ends with .BIN,
; in either case, is a .bin file. A load that wrote a word below HIMEM,
; which may be over the program or its variables, ends with NEW, and at
; READY., and one that wrote no word ends the line; one that wrote above
; HIMEM alone goes on. Any other name is a program's text, NAME.BAS
; when NAME has no dot, which is copied to V_BLINE, as the statements
; after it may go. Its lines are stored as lines typed in, after a NEW
; at the first (basic_cmd.nasm, bas_eol), so that a file that is not
; there keeps the program; then READY. The line that runs stays until
; bas_eol's NEW, at the file's first line with a number, so that a
; failure before it, of the card, the file, or the server, or of a first
; line with no number, is an error that a TRAP takes, with the program
; whole; from the NEW on, the load is no running program, and its
; errors are not trapped. With SLOT, a number, the card in
; it is mounted first, with slot_mount. RUN "NAME" comes to bas_lrun,
; with V_RUNF set, and load_fin runs what was loaded.
bas_load
                CLR     @V_RUNF
bas_lrun
                CLR     @V_LSTATS       ; no word written yet
                PUSH    load_fin        ; where the load returns
                TST     R1
        ?Z      JMP     st_lines
                MOVE    R4, R1
:
                TST     @R4++
        ?!Z     JMP     :-
                SUB     R4, R4, 5       ; the name's last four characters
                CMP     R4, R1
        ?C      JMP     :++             ; fewer than four
                MOVE    R5, TEXT_B+4*S_DOTBIN
:
                MOVE[M] R6, @R5++
        ?Z      JMP     load_go
                XOR     R6, R6, @R4++
                AND[M]  R0, R6, 0xDF
        ?Z      JMP     :-
:
                MOVE    R3, TEXT_B+4*S_DOTBAS
                CALL    name_copy
                ONE     @V_LBAS         ; NEW at the first line
load_go
                AND[M]  R0, R11, 2
        ?!Z     JMP     :+              ; SLOT
                TST     R2
        ?Z      JMP     st_load
                MOVE    R3, R1          ; st_tftp: the server, the name, 0
                MOVE    R1, R2
                MOVE    R2, R3
                CLR     R3
                JMP     st_tftp
:
                CALL    name_slot
        ?!N     JMP     st_load
                JMP     io_fail

; slot_mount: the card in the slot R1 mounted with fs_mount, entry 9, as
; DIR SLOT does: R1 0, or the error. A negative slot, which fs_mount
; would take as none, is one that no board has. The mount closes the
; monitor's files, so the channels are closed first.
slot_mount
                CALL    ch_drop
                TST     R1
        ?N      MOVE    R1, 0x7FFFFFFF  ; no such slot
                JMP     FS_MOUNT        ; which returns to the caller

; name_copy: the name R1 copied to V_BLINE, with the extension at the
; byte address R3 after it when its last part, after its last /, has no
; dot, and R1 = V_BLINE. An empty last part, as in "" or "GAMES/", gets
; none, so that it stays no name of a file, error 20 of fs_open, and
; does not become the file .BAS. Keeps R2. Uses R1, R3, R4, and R5.
name_copy
                MOVE    R4, V_BLINE
                CLR     R5              ; no dot
:
                MOVE[M] @R4++, @R1++
        ?Z      JMP     :+
                CMP     @-1[R4], 0x2E   ; .
        ?Z      ONE     R5
                CMP     @-1[R4], 0x2F   ; /, after which a dot is the last part's (issue #168)
        ?Z      CLR     R5
                JMP     :-
:
                MOVE    R1, V_BLINE
                TST     R5
        ?!Z     RET
                DEC     R4, R4          ; over the 0
                CMP     R4, R1
        ?Z      RET                     ; an empty name
                CMP     @-1[R4], 0x2F
        ?Z      RET                     ; an empty last part
:
                MOVE[M] @R4++, @R3++
        ?!Z     JMP     :-
                RET

; SAVE "NAME" [, SLOT] and SAVE "NAME", "IP", the program's text, with
; .BAS added when the name has no dot (basic_cmd.nasm, st_text), to the
; card, with the card in SLOT mounted first, or to the TFTP server at IP
; (issue #155)
bas_save
                MOVE    R3, TEXT_B+4*S_DOTBAS
                CALL    name_copy
                TST     R11
        ?Z      JMP     st_text         ; R2 the server, or 0
                CALL    name_slot       ; R2 0 when it mounts
        ?!N     JMP     st_text
                JMP     io_fail

; name_slot: the card in the slot R2 mounted with slot_mount, with R1,
; the name, kept: N and R1 the error when it fails. Uses R1-R12.
name_slot
                PUSH    R1
                MOVE    R1, R2
                CALL    slot_mount
                MOVE    R2, R1
                POP     R1
                TST     R2
        ?N      MOVE    R1, R2
                RET

; BSAVE "NAME", A, N [, SLOT] and BSAVE "NAME", A, N, "IP": the words,
; with .BIN added when the name has no dot (basic_cmd.nasm, st_save), to
; the card, with the card in SLOT mounted first, or to the TFTP server at
; IP (issue #155)
bas_bsave
                PUSH    R4              ; SLOT or IP, and N, which name_copy uses
                PUSH    R3
                MOVE    R3, TEXT_B+4*S_DOTBIN
                CALL    name_copy
                POP     R3
                POP     R4
                AND[M]  R0, R11, 8
        ?Z      JMP     st_save         ; R4 the server, or 0
                PUSH    R2              ; A
                PUSH    R3              ; N
                MOVE    R2, R4
                CALL    name_slot       ; whose flags POP keeps
                POP     R3
                POP     R2
                CLR     R4              ; to the card, which keeps the flags too
        ?!N     JMP     st_save
                JMP     io_fail

; DELETE "NAME" [, SLOT]: st_delete, with the card in SLOT mounted
; first. It shares SAVE's ops, so a string after the comma is a Syntax
; error here.
bas_delete
                TST     R11
        ?!Z     JMP     :+
                TST     R2
        ?!Z     JMP     err_syntax      ; a string
                JMP     st_delete
:
                CALL    name_slot
        ?!N     JMP     st_delete
                JMP     io_fail

; HELP: the lines of the statements, in LISTO's colors
st_help
                CALL    hue_on
                MOVE    R7, HELP
:
                MOVE[M] R1, @R7++
        ?Z      JMP     hue_off         ; which returns to run_next
                CALL    help_line
                JMP     :-

; help_line: the line of HELP at R1, packed, and CR LF. Its syntax ends
; at two blanks, and blanks up to column HELP_COL, two at least, come
; before the text after it, so that the texts keep two blanks alone
; (#198). In LISTO's colors, the syntax has the keywords in the user's
; color, the other names in HUE_NAME, and the strings in HUE_STR, and the
; text after it is in the user's color. Uses R1-R6 and R9-R12.
HELP_COL        .EQU    20              ; the column of the texts
help_line
                SHL     R9, R1, 2
                ADD     R9, R9, TEXT_B  ; the next byte
                MOVE    R12, R9         ; column 0
                CLR     R10             ; 0 in the syntax, 1 in a string, 2 after
                CLR     R11             ; not 0 in a name
hl_char
                MOVE[M] R1, @R9
        ?Z      JMP     hl_end
                CMP     R10, 2
        ?Z      JMP     hl_put
                CMP     R1, 0x22        ; "
        ?!Z     JMP     :+
                CMP     R10, 1
        ?Z      JMP     hl_put0         ; the string's end, put in HUE_STR
                ONE     R10
                CLR     R11
                MOVE    R1, HUE_STR
                CALL    hue
                JMP     hl_put
:
                CMP     R10, 1
        ?Z      JMP     hl_put
                CMP     R1, 0x20
        ?!Z     JMP     :+++
                MOVE    R1++, R9
                CMP     @R1, 0x20
        ?!Z     JMP     hl_user         ; one blank, in the syntax
                MOVE    R10, 2          ; two blanks: the text
                CLR     R1
                CALL    hue
                SUB     R6, R9, R12
                MOVE    R6++, R6        ; the column after the first blank
                MOVE    R1, 0x20
                CALL    MON_PUTC
:
                MOVE    R1, 0x20
                CALL    MON_PUTC
                MOVE    R6++, R6
                CMP     R6, HELP_COL
        ?C      JMP     :-
:
                CMP     @R9, 0x20       ; past the text's blanks
        ?!Z     JMP     hl_char
                MOVE    R9++, R9
                JMP     :-
:
                TST     @V_LCOL
        ?Z      JMP     hl_put          ; no colors, so no names
                CMP     R1, 0x24        ; $
        ?Z      JMP     :+
                CALL    dval
        ?!C     JMP     hl_user         ; no name
:
                TST     R11
        ?!Z     JMP     hl_put          ; more of the name
                ONE     R11
                MOVE    R3, TEXT_B+4*OPS+KEYWORDS
:
                MOVE    R5, R9
                CALL    match
        ?Z      JMP     hl_user0        ; a keyword
                TST     @R3
        ?!Z     JMP     :-
                MOVE    R1, HUE_NAME
                CALL    hue
                JMP     hl_put
hl_user
                CLR     R11
hl_user0
                CLR     R1
                CALL    hue
                JMP     hl_put
hl_put0
                CLR     R10
hl_put
                MOVE    R1, @R9++
                CALL    MON_PUTC
                JMP     hl_char
hl_end
                CLR     R1
                CALL    hue
                JMP     _io_crlf        ; which returns to the caller

; The routines of the statements, a halfword each, in the order of
; KEYWORDS, which the halfword window reads
ACTS
                .DAT    st_sys+65536*bas_load, bas_save+65536*bas_bsave
                .DAT    bas_delete+65536*bas_dir, st_ip+65536*st_dhcp
                .DAT    st_mac+65536*bas_time, bas_ntp+65536*bas_baud
                .DAT    bas_dump+65536*bas_dis, SCR_CLS+65536*st_ver
                .DAT    st_help+65536*st_halt, bas_poke+65536*st_new
                .DAT    st_clr+65536*st_end, st_stop+65536*st_cont
                .DAT    st_return+65536*st_printk, st_let+65536*st_run
                .DAT    st_list+65536*st_goto, st_gosub+65536*st_if
                .DAT    st_for+65536*st_next, st_rem+65536*st_input
                .DAT    st_get+65536*st_dim, st_himem+65536*st_auto
                .DAT    st_renum+65536*st_data, st_read+65536*st_restore
                .DAT    st_def+65536*st_on, st_do+65536*st_loop
                .DAT    st_exit+65536*st_endif, st_endproc+65536*st_local
                .DAT    st_sleep+65536*st_fg, st_bg+65536*st_cursor, st_rcursor+65536*st_trap
                .DAT    st_resume+65536*st_listo, st_opm+65536*st_sound
                .DAT    st_vol+65536*st_env, st_instr+65536*st_play, st_tempo+65536*st_sample
                .DAT    st_dopen+65536*st_dclose, st_line+65536*st_seek
                .DAT    st_sprite+65536*st_movspr, st_sprcolor+65536*st_sprdef
                .DAT    st_char+65536*st_udp, st_bput+65536*st_append
                .DAT    st_trace+65536*st_vars, st_where+65536*st_break
                .DAT    st_find+65536*st_change, st_getkey+65536*st_swap
                .DAT    st_tcp+65536*st_graphic, st_dot+65536*st_palette
I_DELETE        .EQU    4               ; the index of DELETE,
I_CLR           .EQU    20              ; of CLR, also after GRAPHIC,
I_PRINT         .EQU    25              ; the index of PRINT, the first statement without ops,
I_LET           .EQU    26              ; of LET,
I_RUN           .EQU    27              ; of RUN,
I_GOTO          .EQU    29              ; of GOTO,
I_GOSUB         .EQU    30              ; of GOSUB,
I_IF            .EQU    31              ; of IF,
I_FOR           .EQU    32              ; of FOR,
I_NEXT          .EQU    33              ; of NEXT,
I_REM           .EQU    34              ; of REM,
I_INPUT         .EQU    35              ; of INPUT,
I_GET           .EQU    36              ; of GET,
I_DIM           .EQU    37              ; of DIM,
I_HIMEM         .EQU    38              ; of HIMEM, which is also a number,
T_HIMEM         .EQU    K_KW*K+I_HIMEM*0x100+0x22  ; whose token this is,
I_DATA          .EQU    41              ; of DATA,
I_READ          .EQU    42              ; of READ,
I_RESTORE       .EQU    43              ; of RESTORE,
I_DEF           .EQU    44              ; of DEF,
I_ON            .EQU    45              ; of ON,
I_DO            .EQU    46              ; of DO,
I_LOOP          .EQU    47              ; of LOOP,
I_ENDIF         .EQU    49              ; of ENDIF,
I_ENDPROC       .EQU    50              ; of ENDPROC,
I_RCURSOR       .EQU    56              ; of RCURSOR,
I_TRAP          .EQU    57              ; of TRAP,
I_RESUME        .EQU    58              ; of RESUME,
I_LISTO         .EQU    59              ; of LISTO,
I_FIND          .EQU    84              ; of FIND,
I_CHANGE        .EQU    85              ; of CHANGE,
I_GETKEY        .EQU    86              ; of GETKEY,
I_TCP           .EQU    88              ; of TCP,
N_STMT          .EQU    92              ; and of AND, the first keyword that is no statement
H_ACTS          .EQU    0x40000000+4*ACTS
; The routines of the items, by the kind of an op, which bas_op calls
KINDS
                .DAT    k_number+65536*k_string, k_comma+65536*k_end
H_KINDS         .EQU    0x40000000+4*KINDS

; The ops, a letter each, and the keywords, each in upper case and the
; byte of its program after it. A keyword may end in digits, as LOG10
; does, since a byte below A ends it only with a letter or the 0 after it
; (kw_ends). The bits of an op: 0x40, so that it is a
; letter; the kind in bits 2..1, OP_N, OP_S, OP_C, or OP_E; OP_SKIP, and
; OP_F. The programs, at the offset in OPS that a keyword's byte less
; 0x20 gives:
;
;   0  IP, MAC, TIME  F J N    the end, or a string and the end
;   2  DHCP, CLS, VER, HELP, HALT   N   the end
;   3  BAUD           @ N      a number or not, and the end
;   5  DUMP, DIS      @ E H N  a number or not, a comma and a number or
;                              not, and the end
;   9  POKE           H L H N  a number, a comma, a number, and the end
;  11  SYS            H N      a number and the end
;  13  DIR            F A N F J E J N  the end, a number and the end, or
;                                      the ops of NTP
;  16  NTP            F J E J N        the end, or a string, a comma and
;                                      a string or not, and the end
;  21  LOAD           F J F L C N H N  the end, or the ops of SAVE
;  22  SAVE, DELETE   J F L C N H N    a string, and the end, or a
;                                      comma, and a string or a number,
;                                      and the end
;  29  BSAVE          J L H L H F L C N H N  a string, a comma, a number,
;                                            a comma, a number, and the
;                                            end, or a comma, and a
;                                            string or a number, and the
;                                            end
;
; A number is an expression, which must fit a signed word. PRINT and LET
; read their own items, and their byte is that of the end, 2, as is that
; of each keyword that is no statement, whose token is in KW_TOK.
OP_N            .EQU    0
OP_S            .EQU    2
OP_C            .EQU    4
OP_E            .EQU    6
OP_SKIP         .EQU    1
OP_F            .EQU    8
KEYWORDS        .EQU    40              ; the first keyword's byte in OPS
OPS
                .ASCII_B 'FJN@N@EHNHLHNFANFJEJNFJFLCNHNJLHLHFLCNHNSYS+LOAD5SAVE6BSAVE=DELETE6DIR-IP DHCP"MAC TIME NTP0BAUD#DUMP%DIS%CLS"VER"HELP"HALT"POKE)NEW"CLR"END"STOP"CONT"RETURN"PRINT"LET"RUN"LIST"GOTO"GOSUB"IF"FOR"NEXT"REM"INPUT"GET"DIM"HIMEM"AUTO"RENUMBER"DATA"READ"RESTORE"DEF"ON"DO"LOOP"EXIT"ENDIF"ENDPROC"LOCAL"SLEEP"FOREGROUND"BACKGROUND"CURSOR"RCURSOR"TRAP"RESUME"LISTO"OPM"SOUND"VOL"ENVELOPE"INSTRUMENT"PLAY"TEMPO"SAMPLE"DOPEN"DCLOSE"LINE"SEEK"SPRITE"MOVSPR"SPRCOLOR"SPRDEF"CHAR"UDP"BPUT"APPEND"TRACE"VARS"WHERE"BREAK"FIND"CHANGE"GETKEY"SWAP"TCP"GRAPHIC"DOT"PALETTE"AND"OR"XOR"NOT"DIV"MOD"ABS"SGN"INT"SQR"PEEK"SIN"COS"TAN"ASIN"ACOS"ATAN"LOG"LOG2"LOG10"EXP"RND"PI"TAB"SPC"THEN"ELSE"TO"STEP"WHILE"UNTIL"LEN"ASC"VAL"INSTR"CHR$"STR$"HEX$"LEFT$"MID$"RIGHT$"TIME$"TI"OFF"ER"EL"ERR$"DS"DS$"HTTP$"URL$"USR"RPLAY"RSAMPLE"BGET"EOF"LOF"DIR$"HYPOT"ATAN2"KEY"FRAME"SCRCHR"SCRCOL"OPEN"SEND"CLOSE"UDP$"UDPIP$"UDPPORT"MIN"MAX"FRAC"FRE"STRING$"UPPER$"LOWER$"TRIM$"BIN$"POINTER"LISTEN"TCP$"TCPSTATE"TCPIP$"RDOT"'
                .DAT    0

S_HINT          .ASCII_B 'HELP lists the statements'
S_READY         .ASCII_B 'READY.'
S_SYNTAX
                .ASCII_B 'Syntax error'
                .DAT    0
S_UNKNOWN
                .ASCII_B 'Syntax error; HELP lists the statements'
S_QUANT         .ASCII_B 'Illegal quantity'
                .DAT    0
S_DOTBIN
                .ASCII_B '.BIN'
                .DAT    0
S_DOTBAS
                .ASCII_B '.BAS'
                .DAT    0

; The lines of HELP, which a Syntax error also prints, those that start
; with the statement's keyword and a blank
HELP            .DAT    H_SYS, H_USR, H_PTR, H_L, H_LOAD, H_TFTP, H_SAVET, H_SAVE, H_TFTPS, H_TFTPB, H_DEL, H_DELL, H_DIR, H_DIRP, H_TFTPL, H_SLOT, H_D, H_U
                .DAT    H_I, H_ID, H_M, H_B, H_T, H_TN, H_C, H_V, H_H, H_Q, H_PR, H_LET, H_LETA, H_SWAP
                .DAT    H_POKE, H_RUN, H_RUNF, H_RUNT, H_LIST, H_LISTO, H_NEW, H_CLR, H_GOTO, H_GOSUB, H_RET, H_IF
                .DAT    H_FOR, H_NEXT, H_END, H_STOP, H_CONT, H_STEP, H_TRACE, H_VARS, H_WHERE, H_BREAK, H_BOFF, H_REM, H_INPUT, H_GET, H_GETK, H_DIM, H_HIMEM, H_AUTO, H_REN, H_FIND, H_CHANGE
                .DAT    H_DATA, H_READ, H_REST, H_STR, H_STRF, H_HTTP, H_UDP, H_UDPS, H_UDPR, H_UDPC, H_TCPL, H_TCPO, H_TCPS, H_TCPR, H_TCPC, H_ON, H_ONF, H_DEF, H_DO, H_LOOP, H_EXIT
                .DAT    H_BIF, H_ELSE, H_PROC, H_FNL, H_LOCAL, H_SLEEP, H_FG, H_BG, H_CUR, H_CURP, H_RCUR, H_CHAR, H_SCRCHR
                .DAT    H_TRAP, H_RESUME, H_ER, H_DS
                .DAT    H_DOPEN, H_APPEND, H_DCLOSE, H_PRF, H_INF, H_LINE, H_GETF, H_BPUT, H_SEEK, H_BGET, H_DIRS, H_LOF, H_OPM, H_SOUND, H_SOUNDR, H_VOL, H_ENV, H_INSTR, H_PLAY, H_PLAYS, H_TEMPO, H_RPLAY, H_SAMPLE, H_SAMPLEW, H_SAMPLES, H_RSAMPLE
                .DAT    H_SPRITE, H_SPROFF, H_MOVSPR, H_SPRCOL, H_SPRDEF, H_KEY, H_FRAME, H_GRAPH, H_DOT, H_RDOT, H_PAL
                .DAT    H_P, H_PU, H_PG, 0
H_SYS           .ASCII_B 'SYS A  call the program at A, such as SYS 0x8000; SYS 0 restarts'
                .DAT    0
H_USR           .ASCII_B 'USR(A, X, ...)  R1 of the routine at A, called quietly with up to 4 words X'
H_PTR           .ASCII_B 'POINTER(V)  the address of the value of V, A(0), or A$, to pass to USR'
H_L             .ASCII_B 'LOAD  enter lines of ADDR WORD in hex, as a .bin file has them'
H_LOAD          .ASCII_B 'LOAD "NAME" [, S]  load the program NAME.BAS, or NAME.BIN, from the SD card'
H_TFTP          .ASCII_B 'LOAD "NAME", "IP"  load it from the TFTP server at IP'
H_SAVET         .ASCII_B 'SAVE "NAME" [, S]  save the program as the text NAME.BAS'
                .DAT    0
H_SAVE          .ASCII_B 'BSAVE "NAME", A, N [, S]  save N words from A as the .bin file NAME'
H_TFTPS         .ASCII_B 'SAVE "NAME", "IP"  save it to the TFTP server at IP (nicemon.py tftpd --write)'
H_TFTPB         .ASCII_B 'BSAVE "NAME", A, N, "IP"  save the words to the TFTP server at IP'
H_DEL           .ASCII_B 'DELETE "NAME" [, S]  delete the file NAME of the SD card'
                .DAT    0
H_DELL          .ASCII_B 'DELETE N [- M]  delete the lines from N to M'
                .DAT    0
H_DIR           .ASCII_B 'DIR [S]  list the files of the card in slot S, or of the one mounted'
                .DAT    0
H_DIRP          .ASCII_B 'DIR "PATH"  list the files of the folder PATH, such as "GAMES/OLD"'
H_SLOT          .ASCII_B '  S, a slot, mounts its card first, for the statements after it too'
H_TFTPL         .ASCII_B 'DIR "IP" [, "PAT"]  list the files of nicemon.py tftpd at IP, or those of PAT'
H_D             .ASCII_B 'DUMP [A] [, N]  show N words from A, in hex, or the next ones'
H_U             .ASCII_B 'DIS [A] [, N]  disassemble N instructions from A, or the next ones'
H_I             .ASCII_B 'IP ["A.B.C.D"]  show the IP address, or set it, such as "192.168.1.65"'
H_ID            .ASCII_B 'DHCP  get the IP address from a DHCP server'
H_M             .ASCII_B 'MAC ["MAC"]  show the MAC address, or set it, "02:4E:49:43:45:01"'
H_B             .ASCII_B 'BAUD [RATE]  show the UART baud rate, or set it, such as 921600'
H_T             .ASCII_B 'TIME ["D T"]  show the local time, or set it, "2026-11-11 14:30:00"'
H_TN            .ASCII_B 'NTP ["S"] [, "Z"]  set it from time server S, Z local time less UTC, "+01:00"'
H_C             .ASCII_B 'CLS  clear the screen'
H_V             .ASCII_B 'VER  the version'
                .DAT    0
H_H             .ASCII_B 'HALT  halt the core'
H_Q             .ASCII_B 'HELP  the statements'
                .DAT    0
H_PR            .ASCII_B 'PRINT X; "T", ...  print numbers and strings, ; and , between them; ? is PRINT'
H_LET           .ASCII_B 'LET V = X  set the variable V, or V$ to a string; LET may be left out'
H_LETA          .ASCII_B 'LET V += X  add X to V, and V -= X subtracts it; A$ += B$ adds B$ to A$'
H_SWAP          .ASCII_B 'SWAP V, W  exchange the values of V and W, two numbers or two strings'
H_POKE          .ASCII_B 'POKE A, X  write X to the word at A, which PEEK(A) reads'
                .DAT    0
H_RUN           .ASCII_B 'RUN [N]  run the program, from line N or its first, after CLR'
H_RUNF          .ASCII_B 'RUN "NAME" [, S]  load NAME and run it; NAME.BIN at 0x8000'
H_RUNT          .ASCII_B 'RUN "NAME", "IP"  load NAME from the TFTP server at IP and run it'
H_LIST          .ASCII_B 'LIST [N] [- M]  list the lines of the program, those from N to M'
                .DAT    0
H_LISTO         .ASCII_B 'LISTO N  1 indents LIST, 2 colors LIST, DIS, DUMP, DIR, HELP; 3 both'
                .DAT    0
H_NEW           .ASCII_B 'NEW  delete the program and its variables'
H_CLR           .ASCII_B 'CLR  clear the variables'
                .DAT    0
H_GOTO          .ASCII_B 'GOTO N  go on at line N'
H_GOSUB         .ASCII_B 'GOSUB N  go on at line N, and back after it at RETURN'
H_RET           .ASCII_B 'RETURN  go back after the last GOSUB'
                .DAT    0
H_IF            .ASCII_B 'IF X THEN S ELSE T  S when X is not 0, else T; each statements or a line N'
H_FOR           .ASCII_B 'FOR V = A TO B  V from A to B, by 1 or by STEP C after B, up to NEXT'
                .DAT    0
H_NEXT          .ASCII_B 'NEXT [V]  the loop of FOR again, or its end'
H_END           .ASCII_B 'END  end the program'
                .DAT    0
H_STOP          .ASCII_B 'STOP  stop the program, which CONT goes on with'
H_CONT          .ASCII_B 'CONT  go on after STOP, END, or the break key'
H_STEP          .ASCII_B 'STEP  after a stop, run one statement, and stop again'
H_TRACE         .ASCII_B 'TRACE ON | OFF  print [N], the number of each line, as the program comes to it'
H_VARS          .ASCII_B 'VARS  list the variables with their values, and the arrays with their sizes'
H_WHERE         .ASCII_B 'WHERE  list the GOSUBs, PROCs, FNs, FORs, and DOs that run, the last first'
H_BREAK         .ASCII_B 'BREAK [N]  stop before line N, as STOP does; BREAK alone lists them'
H_BOFF          .ASCII_B 'BREAK OFF [N]  no breakpoint at line N, or none at all'
H_REM           .ASCII_B 'REM TEXT  a remark, the rest of the line'
                .DAT    0
H_INPUT         .ASCII_B 'INPUT ["P";] V, ...  the items of a line typed into V, ..., after the prompt P'
H_GET           .ASCII_B 'GET V  V the code of the next key typed, 0 when none; V$ the key'
                .DAT    0
H_GETK          .ASCII_B 'GETKEY V  wait for a key, and V its code; V$ the key'
                .DAT    0
H_DIM           .ASCII_B 'DIM A(N), B$(N, M)  the arrays A of N + 1 elements, B$ of N + 1 rows of M + 1'
H_HIMEM         .ASCII_B 'HIMEM = A  the top of the program, its variables, and arrays; and CLR'
H_AUTO          .ASCII_B 'AUTO [N] [, S]  number the lines typed from N, by S; a number alone ends it'
H_REN           .ASCII_B 'RENUMBER [N] [, S]  number the lines from N, by S, and the jumps with them'
H_FIND          .ASCII_B 'FIND /T/ [, N-M]  list the lines that hold the text T; with "T", in strings'
H_CHANGE
                .ASCII_B 'CHANGE /T/ TO /U/ [, N-M]  replace T with U, asking for each line'
H_DATA          .ASCII_B 'DATA 1, "A,B", C  the items that READ reads, numbers and strings'
                .DAT    0
H_READ          .ASCII_B 'READ V, W$, ...  V and W$ the next items of DATA'
                .DAT    0
H_REST          .ASCII_B 'RESTORE [N]  READ from the first DATA again, or from line N'
H_STR           .ASCII_B 'A$ + B$  LEN ASC VAL INSTR CHR$ STR$ HEX$ BIN$ LEFT$ MID$ RIGHT$ TIME$'
H_STRF          .ASCII_B 'STR$(X, W, D)  X in W columns, D decimals; STRING$(N, A$) UPPER$ LOWER$ TRIM$'
H_HTTP          .ASCII_B 'HTTP$(H$, P$)  the body of http://H$P$; URL$(S$) S$ encoded for a path'
H_UDP           .ASCII_B 'UDP OPEN [P]  open UDP on port P, or on a free one; UDP shows the port'
H_UDPS          .ASCII_B 'UDP SEND A$, P, D$  the bytes of D$, a datagram to port P of the address A$'
H_UDPR          .ASCII_B 'UDP$  the next datagram, or ""; UDPIP$ and UDPPORT its source'
H_UDPC          .ASCII_B 'UDP CLOSE  close UDP, as RUN, NEW, END, and SYS do'
H_TCPL          .ASCII_B 'TCP LISTEN#N, P [, R, S]  make channel N, 1 to 4, wait for a peer on port P'
H_TCPO          .ASCII_B 'TCP OPEN#N, H$, P [, R, S]  open channel N to port P of the host H$'
H_TCPS          .ASCII_B 'TCP SEND#N, A$ [, K]  send A$; with K, send what fits, and K is its bytes'
H_TCPR          .ASCII_B 'TCP$(N [, M])  up to M bytes that came, or ""; TCPSTATE(N), TCPIP$(N)'
H_TCPC          .ASCII_B 'TCP CLOSE [#N [, 1]]  close channel N, with 1 a reset, or every channel'
H_ON            .ASCII_B 'ON X GOTO N, M, ...  go on at the line of the X-th number, or GOSUB it'
H_ONF           .ASCII_B 'ON FRAME GOSUB N  call line N before a statement once a frame; ON FRAME OFF'
H_DEF           .ASCII_B 'DEF FNA(X) = E  the function FNA of X, as FNA(2); FNA$ gives a string'
H_DO            .ASCII_B 'DO [WHILE X]  the statements up to LOOP while X, or DO UNTIL X'
H_LOOP          .ASCII_B 'LOOP [UNTIL X]  back to DO, until X, or LOOP WHILE X'
                .DAT    0
H_EXIT          .ASCII_B 'EXIT  on after the LOOP of the latest DO'
                .DAT    0
H_BIF           .ASCII_B 'IF X THEN  the lines up to ELSE or ENDIF when X, with THEN last'
H_ELSE          .ASCII_B 'ELSE ... ENDIF  the lines up to ENDIF when not, each first in its line'
H_PROC          .ASCII_B 'DEF PROCA(X)  the lines up to ENDPROC, run by PROCA(2)'
H_FNL           .ASCII_B 'DEF FNA(X)  the lines up to = E, whose E is the value of FNA(2)'
H_LOCAL         .ASCII_B 'LOCAL X, Y$  X 0 and Y$ empty in a PROC or FN, until it ends'
                .DAT    0
H_SLEEP         .ASCII_B 'SLEEP S  wait S seconds, such as 0.5; TI is the microseconds counted'
                .DAT    0
H_FG            .ASCII_B 'FOREGROUND N  the color of the characters, 0 to 15, or of R, G, B 0 to 15'
H_BG            .ASCII_B 'BACKGROUND N  their background, likewise; 0 black, 1 white, 6 blue'
H_CUR           .ASCII_B 'CURSOR ON | OFF  show the cursor, or hide it'
                .DAT    0
H_CURP          .ASCII_B 'CURSOR C, R [, S]  the cursor to column C, row R; S 0 solid, 1 blinking'
H_RCUR          .ASCII_B 'RCURSOR C, R  C and R the column and the row of the cursor'
H_CHAR          .ASCII_B 'CHAR C, R, A$ [, F [, B]]  A$ at column C, row R, in colors 0 to 15; no cursor'
H_SCRCHR
                .ASCII_B 'SCRCHR(C, R)  the character at column C, row R; SCRCOL(C, R) its colors'
H_TRAP          .ASCII_B 'TRAP N  on an error, go on at line N; TRAP alone, stop at errors'
                .DAT    0
H_RESUME
                .ASCII_B 'RESUME [NEXT | N]   after TRAP: the statement again, the one after it, or line N'
                .DAT    0
H_ER            .ASCII_B "ER, EL, ERR$(N)     the last error's number and line, and the text of error N"
H_DS            .ASCII_B "DS, DS$             the last file or network failure: its number and text"
H_DOPEN         .ASCII_B 'DOPEN#N, "NAME" [, W] [, S]  open the file NAME as channel N, 1 or 2; W writes'
H_APPEND
                .ASCII_B 'APPEND#N, "NAME" [, S]  open the file NAME as channel N to write at its end'
H_DCLOSE
                .ASCII_B 'DCLOSE [#N]         close channel N, or every channel; a file written is done'
H_PRF           .ASCII_B 'PRINT#N, X; "T", TAB(9)  write the items to channel N, as PRINT'
H_INF           .ASCII_B 'INPUT#N, V, W$, ...  the items of the next line of channel N, as INPUT'
H_LINE          .ASCII_B 'LINE INPUT#N, A$  A$ the next line of channel N, up to a CR, a LF, or CR LF'
H_GETF          .ASCII_B 'GET#N, A$  A$ the next byte of channel N as a character, "" at the end'
H_BPUT          .ASCII_B 'BPUT#N, X [, K]  K bytes of X to channel N, 1 to 4, low first; 1 without K'
H_BGET          .ASCII_B 'BGET(N [, K])  K bytes of channel N, 1 to 4, low first; EOF(N) -1 at end'
                .DAT    0
H_DIRS          .ASCII_B 'DIR$("PATH" [, "*.TXT"] [, S]), DIR$  the first name in PATH, then the next'
H_SEEK          .ASCII_B 'SEEK#N, P  the next read of channel N from byte P, the first byte 0'
H_LOF           .ASCII_B "LOF(N)              the bytes of channel N's file; LOF(0): of DIR$'s last name"
H_OPM           .ASCII_B 'OPM R, V  write V to the register R of the sound chip, a YM2151'
H_SOUND         .ASCII_B 'SOUND C, F, D [, I] F Hz on channel C, 0-7, for D seconds, 0 held; instrument I'
H_SOUNDR
                .ASCII_B 'SOUND [C, 0]        release channel C, or every channel'
                .DAT    0
H_VOL           .ASCII_B 'VOL N  the volume of the sound, 0 to 15'
H_ENV           .ASCII_B 'ENVELOPE N, A, D, S, R [, CON, FB]  instrument N, 10 to 15: carriers and CON'
                .DAT    0
H_INSTR         .ASCII_B 'INSTRUMENT N, P()  instrument N, 10 to 15, from P(0) to P(45)'
H_PLAY          .ASCII_B 'PLAY "S1", ...  voices 1-8 play: V O T U, A-G # $, W H Q I S ., R M L'
H_PLAYS         .ASCII_B 'PLAY  stop the music'
                .DAT    0
H_TEMPO         .ASCII_B "TEMPO N             PLAY's tempo, 1 to 255: a whole note is 19.22 / N seconds"
H_RPLAY         .ASCII_B 'RPLAY(V)  the notes and rests that voice V of PLAY, 1 to 8, has to play'
                .DAT    0
H_SAMPLE
                .ASCII_B 'SAMPLE A, N, R [, M] N words at A at R Hz; M: 0 stereo, 1 16-bit, 2 8-bit mono'
H_SAMPLEW
                .ASCII_B 'SAMPLE "NAME" [, S]  play the WAV file NAME.WAV of the card, PCM, 8 or 16 bits'
H_SAMPLES
                .ASCII_B 'SAMPLE              stop the sample player'
H_RSAMPLE
                .ASCII_B 'RSAMPLE             the samples that SAMPLE has left to play'
                .DAT    0
H_SPRITE
                .ASCII_B 'SPRITE N, ON [, B]  show sprite N, 0 to 127, with bitmap B, by default N'
                .DAT    0
H_SPROFF
                .ASCII_B 'SPRITE N, OFF       hide sprite N; SPRITE OFF hides all the sprites'
H_MOVSPR
                .ASCII_B 'MOVSPR N, X, Y      the top left of sprite N to X, Y, on a grid of 640 by 512'
H_SPRCOL
                .ASCII_B 'SPRCOLOR N, I, R, G, B  color I, 1 to 15, of sprite N: R, G, B each 0 to 255'
                .DAT    0
H_SPRDEF
                .ASCII_B 'SPRDEF B, R, A$     row R, 0 to 31, of bitmap B: 32 hex digits, . for 0, clear'
H_KEY           .ASCII_B 'KEY(N)              -1 while the key with USB HID ID N is held, else 0'
H_FRAME         .ASCII_B 'FRAME               the frames that the screen has shown, about 60 a second'
H_GRAPH         .ASCII_B 'GRAPHIC N [, CLR]   0 text, 1 chunky 160x128, 2 bitmap 320x256; CLR clears it'
H_DOT           .ASCII_B 'DOT X, Y, C         pixel X, Y to C: 0xRGB in mode 1, color 0 to 255 in mode 2'
H_RDOT          .ASCII_B 'RDOT(X, Y)          the color of pixel X, Y, as DOT takes it'
                .DAT    0
H_PAL           .ASCII_B 'PALETTE I, R, G, B  color I, 0 to 255, of mode 2: R, G, B each 0 to 255'
H_P             .ASCII_B 'CRSR keys, HOME  move the cursor; RETURN takes the line it is in'
                .DAT    0
H_PU            .ASCII_B 'CRSR up at the top  scroll back a row; CRSR up and down then move it by a row'
H_PG            .ASCII_B 'PgUp PgDn  scroll back; on the MEGA65 CTRL and MEGA with CRSR up, down'
