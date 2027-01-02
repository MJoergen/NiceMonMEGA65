; The routines of BASIC's statements that replace the monitor's commands
; (issue #112, doc/BASIC.md, "The main loop"), which the Makefile joins
; after basic.nasm (its header). basic.nasm scans a line, and calls
; each with its arguments in R1-R3: the numbers, and the word addresses of
; the strings, each ended by a 0. A routine here uses any register but
; SP, as BASIC's main loop starts again after it, and returns with RET.
; Its errors are a line it prints. The variables are in basic.nasm.
;
; LOAD with no name, st_lines, writes words into the RAM from lines of
; ADDR WORD in hex, as a .bin file has them, typed or pasted, up to an
; empty line, so that a program is loaded with no host's tools and no
; storage. Each line is shown in one row of the screen, which the next
; line clears, and not on the line, so that no line scrolls the screen
; and a paste at 2 Mbaud keeps up. SYS, st_sys, calls a program at its
; address as a subroutine, with R1 = the entry of mon_putc, R2 = 0, and R3
; = 0 (ABI.md, "Programs under a monitor"), and at its return
; restores what mon_exit restores and shows the status. DIR lists the
; folder NICE of an SD card's FAT32 file system, LOAD "NAME.BIN" reads a
; .bin file from it as LOAD reads lines, SAVE writes one, LOAD "NAME"
; and SAVE "NAME" read and write a program's text (issue #60), and
; DELETE deletes a file, on the file entries of the dispatch table, 9 to
; 15 and 20, fs_mount, fs_open, fs_read, fs_readdir, fs_close, fs_write,
; fs_delete, and fs_readname, which are monitor_fat.nasm's routines
; (issues #58 and #59); the data files of basic_file.nasm have 42 and
; 43, fs_seek and fs_size, too (issue #184). CD sets the current folder
; of the card, where a name with no leading / is looked up, and shows
; it, on 44 and 45, fs_chdir and fs_cwd (issue #217). TIME, the
; clock of the time of day, is clock_cmd of basic_time.nasm, which
; basic.nasm calls itself (issue #109). DIS, DHCP, NTP, and LOAD and DIR
; from a TFTP server are in basic_dis.nasm and basic_net.nasm, and use
; the routines of this file. MAC$, the MAC address as a string, is the
; one function here, with the digits that MAC shows (issue #265). All of
; them reach the monitor through the entries of the dispatch table alone
; (issue #152).

UART_BAUD       .EQU    0xFFFFFF9F      ; the UART's baud rate in bit/s, memory in niceemu
DUMP_WORDS      .EQU    32              ; the words that DUMP shows without a count
DIR_NAME        .EQU    24              ; DIR's column of the sizes
DIR_REC         .EQU    V_ENT+2         ; for DIR: the record of the entry read, whose name is V_NAME,
DIR_LIST        .EQU    V_FBUF          ; and the records in order, over V_FBUF, V_TBUF, and V_TSRC,
DIR_LIM         .EQU    V_LBEG          ; up to here
FBUF_BYTES      .EQU    128             ; the bytes of a read of LOAD, the words of V_FBUF
ROW_WORDS       .EQU    4               ; the words of a row of DUMP

; puts_crlf: the string at R1, one character a word, and CR LF
puts_crlf
                CALL    _io_puts
                JMP     _io_crlf        ; which returns to the caller

; rest_blank: Z when the line from R3 has only blanks. Uses R3.
rest_blank
                CMP     @R3, 0x20
        ?Z      MOVE    R3++, R3
        ?Z      JMP     rest_blank
                TST     @R3
                RET

; The texts that the statements share, packed: a comma and a blank, and
; two blanks
S_UCOMMA
                .ASCII_B ', '
S_UGAP          .ASCII_B '  '
S_MORE          .ASCII_B 'SPACE page, RETURN line, Q quit'

; CLS: scr_cls, entry 5. VER: the versions of the monitor and BASIC, and that of
; the table, major.minor, from mon_version, entry 2.
st_ver
                CALL    versions
                MOVE    R1, S_TABLE
                CALL    puts_b
                CALL    MON_VERSION
                MOVE    R7, R1
                SHR     R1, R7, 16
                CALL    _io_putdec
                MOVE    R1, 0x2E        ; .
                CALL    MON_PUTC
                AND     R1, R7, 0xFFFF
                CALL    _io_putdec
                JMP     _io_crlf        ; which returns to the caller

; versions: the monitor's version, from mon_build, entry 37, and BASIC's,
; as the banner shows them: NiceMon V2.3.1, BASIC V2.3.2 (issue #153).
; Uses R1-R6.
versions
                MOVE    R1, S_NAME
                CALL    puts_b
                CALL    MON_BUILD
                CALL    puts_b
                MOVE    R1, S_BASIC
                CALL    puts_b
                MOVE    R1, VERSION
                JMP     puts_b          ; which returns to the caller

; HALT: the core halted, until the reset button, or a host starts it
st_halt
                MOVE    R1, S_HALTED
                CALL    puts_b_crlf
                HALT

; DUMP [ADDR] [, N]: R1 ADDR, R2 N, and R3 which of them were given, bit
; 0 for ADDR and bit 1 for N. N words from ADDR, in hex, ROW_WORDS to a
; row, each row with its address first. Without ADDR, the words after
; the last shown; without N, DUMP_WORDS. An N of 0 only moves the next
; DUMP to ADDR.
st_dump
                AND[M]  R0, R3, 1
        ?!Z     MOVE    @V_NEXT, R1
                AND[M]  R0, R3, 2
        ?Z      MOVE    R2, DUMP_WORDS
                MOVE[M] R8, R2          ; the words left
        ?Z      RET
                MOVE    R7, @V_NEXT     ; the next word
                CALL    hue_on
dump_row
                MOVE    R1, HUE_LINE
                CALL    hue
                MOVE    R1, R7
                CALL    _io_puthex
                MOVE    R1, HUE_NUM
                CALL    hue
                MOVE    R9, ROW_WORDS   ; the words left in the row
:
                MOVE    R1, 0x20
                CALL    MON_PUTC
                MOVE    R1, @R7++
                CALL    _io_puthex
                DEC[M]  R8, R8
        ?Z      JMP     :+
                DEC[M]  R9, R9
        ?!Z     JMP     :-
                CALL    _io_crlf
                JMP     dump_row
:
                MOVE    @V_NEXT, R7
                CALL    _io_crlf
                JMP     hue_off         ; which returns to the caller

; IP ["A.B.C.D"]: R1 the string, or 0. The Ethernet station's IP
; address (doc/SYSTEM.md, "The Ethernet station"), written from four
; decimal numbers of 0 to 255 with dots between them, and shown, in
; decimal with dots. Without the string it is only shown. Blanks may come
; before and after the address in the string, and anything else makes it
; no address, which is not written. The address is written with
; net_set, entry 22, with no mask, no gateway, and no DNS server, and so
; with no lease, which only DHCP gives.
st_ip
                TST     R1
        ?Z      JMP     ip_show         ; no address
:
                CMP     @R1, 0x20
        ?Z      MOVE    R1++, R1
        ?Z      JMP     :-
                CALL    get_ip
                TST     R2
        ?Z      JMP     ip_bad
                MOVE    R7, R1
                CALL    rest_blank
        ?!Z     JMP     ip_bad
                MOVE    R1, V_NET
                MOVE    @R1++, R7
                CLR     @R1++
                CLR     @R1++
                CLR     @R1
                MOVE    R1, V_NET
                CALL    NET_SET
ip_show         MOVE    R1, S_IP
                MOVE    R2, @E_IP
                JMP     show_ip         ; which returns to the caller
ip_bad          MOVE    R1, S_BADIP
                JMP     puts_b_crlf     ; which returns to the caller

; show_ip: the string at R1, the IP address R2 in decimal with dots, and
; CR LF, with put_ip. Uses R1-R4, and R7 and R8 across the calls, saved.
show_ip
                CALL    put_ip
                JMP     _io_crlf        ; which returns to the caller

; BAUD [RATE]: R1 RATE, and R2 not 0 when it was given. The UART's baud
; rate (doc/DEBUG_LINK.md, "The baud rate"), written when RATE is one of
; the rates of BAUD_RATES, and shown. Without RATE it is only shown. A
; rate not in the list is not written. The monitor checks the list
; itself, as niceemu has memory at UART_BAUD. The UART takes the new rate
; once it has sent nothing for 1 ms, so what the monitor prints after the
; write, and READY., still go out at the old rate.
st_baud
                TST     R2
        ?Z      JMP     baud_show       ; no rate
                MOVE    R2, BAUD_RATES
:
                MOVE[M] R3, @R2++
        ?Z      JMP     baud_bad        ; not in the list
                CMP     R3, R1
        ?!Z     JMP     :-
                MOVE    @UART_BAUD, R1
baud_show
                MOVE    R1, S_BAUD
                CALL    puts_b
                MOVE    R1, @UART_BAUD
                CALL    _io_putdec
                JMP     _io_crlf        ; which returns to the caller
baud_bad
                MOVE    R1, S_BADBAUD
                JMP     puts_b_crlf     ; which returns to the caller

; MAC ["MAC"]: R1 the string, or 0. The Ethernet station's MAC address
; (doc/SYSTEM.md, "The Ethernet station"), written from six bytes of one
; or two hex digits, in either case, with colons between them, and shown,
; two hex digits a byte with colons. The first byte must be even, as bit
; 0 of it marks a group address, which is no station's. Without the
; string it is only shown; an empty one is no address, as for IP. Blanks may come
; before and after the address in the string, and anything else makes it
; no address, which is not written. R7:R8 gather the address, a byte at a
; time, R9 counts the bytes left, and R10 points into the string.
st_mac
                MOVE[M] R2, R1
        ?Z      JMP     mac_show        ; no string
                CLR     R7
                CLR     R8
                MOVE    R9, 6
:
                CMP     @R2, 0x20
        ?Z      MOVE    R2++, R2
        ?Z      JMP     :-
                MOVE    R10, R2
mac_byte
                CMP     @R10, 0x20      ; no blank inside the address
        ?Z      JMP     mac_bad
                MOVE    R1, R10
                CALL    _io_gethex
                MOVE    R10, R3
                DEC     R2, R2
                CMP     R2, 2
        ?!C     JMP     mac_bad         ; no digit, or more than two
                SHR     R4, R8, 24      ; R7:R8 shifted by a byte, and R1 in
                SHL     R7, R7, 8
                OR      R7, R7, R4
                SHL     R8, R8, 8
                OR      R8, R8, R1
                DEC[M]  R9, R9
        ?Z      JMP     :+
                CMP     @R10, 0x3A      ; :
        ?!Z     JMP     mac_bad
                MOVE    R10++, R10
                JMP     mac_byte
:
                CMP     @R10, 0x20      ; blanks, then the end of the line
        ?Z      MOVE    R10++, R10
        ?Z      JMP     :-
                TST     @R10
        ?!Z     JMP     mac_bad
                AND[M]  R0, R7, 0x100   ; bit 0 of the first byte: a group address
        ?!Z     JMP     mac_bad
                MOVE    @E_MACH, R7
                MOVE    @E_MACL, R8
mac_show
                MOVE    R1, S_MAC
                CALL    puts_b
                MOVE    R9, MON_PUTC
                CALL    mac_put
                JMP     _io_crlf        ; which returns to the caller
mac_bad         MOVE    R1, S_BADMAC
                JMP     puts_b_crlf     ; which returns to the caller

; mac_put: the station's MAC address, two hex digits a byte with colons
; between them, each character through the routine R9, which keeps R5 to
; R7 and R9, as mon_putc and putc do. The bytes go out from the top of
; R5, and R6 fills R5 from below. Uses R1-R7.
mac_put
                AND     R5, @E_MACH, 0xFFFF
                SHL     R5, R5, 16
                MOVE    R6, @E_MACL
                SHR     R1, R6, 16
                OR      R5, R5, R1
                SHL     R6, R6, 16
                MOVE    R7, 6           ; the bytes left
:               SHR     R1, R5, 28      ; the top byte, a digit at a time
                CALL    mac_digit
                SHR     R1, R5, 24
                CALL    mac_digit
                DEC[M]  R7, R7
        ?Z      RET
                SHR     R4, R6, 24
                SHL     R5, R5, 8
                OR      R5, R5, R4
                SHL     R6, R6, 8
                MOVE    R1, 0x3A        ; :
                CALL    R9
                JMP     :-

; mac_digit: bits 3..0 of R1 as a hex digit, through the routine R9
mac_digit
                AND     R1, R1, 0xF
                ADD     R1, R1, 0x30
                CMP     R1, 0x3A
        ?!C     ADD     R1, R1, 7       ; A to F
                JMP     R9              ; which returns to the caller

; MAC$: the station's MAC address, as MAC shows it, through putc into
; V_SCR (issue #265), which sprimary calls through SFNS
f_macs
                MOVE    @V_SPOS, V_SCR
                MOVE    R9, putc
                CALL    mac_put
                JMP     s_scr

; LOAD with no name: words into the memory from lines of ADDR WORD, two
; hex numbers of 1 to 8 digits with blanks between them and around them,
; as a .bin file has them (nice_cpu's ISA.md §10.4), which bin_line,
; entry 33, parses and writes, up to an empty line or CTRL-C, which
; also drops the line it is in. CR, LF, and CR LF end a line, so a
; terminal's lines and a file's both serve; V_LEND starts as a CR, so
; that the LF of a terminal that ends the LOAD line itself with CR LF is
; the LF of that CR LF, not an empty line. A TAB is a blank, as niceemu
; takes it. A line of blanks only is passed over, as niceemu passes it,
; and counted as a line and not as skipped. A line with anything else, or
; with ADDR outside a program's RAM, is skipped. A line with more than
; blanks after its LINE_MAX characters is skipped too: the blanks after
; LINE_MAX are dropped, and the first key that is no blank is kept as
; 0x7F, which no line parses, at LINE_MAX, and not shown; a DEL takes it
; back, and the other keys after it are dropped. A second line for an
; address writes its word over the first's, where niceemu rejects the
; file. The count of the words written and the lowest and highest
; address are shown at the end, and the count of the skipped lines, the
; number of the first, and the last address that a line may have. DEL
; and BS delete the character before the cursor; the other control codes,
; the bytes from 0x80, and the escape sequences of the cursor and function
; keys are dropped. The lines are shown in row R7, which the hint leaves
; the cursor in, and only on the screen: each line clears the row, and its
; end is not shown, so the screen never scrolls. The counts are
; bin_line's, at V_LSTATS, and R6 is the next free word of the line.
st_lines
                MOVE    R1, S_LHINT
                CALL    puts_b_crlf
                MOVE    R1, MON_OUT_SCREEN
                CALL    MON_OUT
                MOVE    @V_LOUT, R1
                CALL    bin_init
                MOVE    @V_LEND, 0x0D   ; as after the CR of the LOAD line
                CALL    SCR_GETXY
                MOVE    R7, R2          ; the row
load_line
                CALL    load_row
                MOVE    R6, V_LINE
load_key
                CALL    _io_getc
                MOVE    R2, @V_LEND
                MOVE    @V_LEND, R1
                CMP     R1, 0x0A
        ?!Z     JMP     :+
                CMP     R2, 0x0D
        ?Z      JMP     load_key        ; the LF of a CR LF
                JMP     load_end
:
                CMP     R1, 0x0D
        ?Z      JMP     load_end
                CMP     R1, 0x7F
        ?Z      JMP     load_del
                CMP     R1, 0x08
        ?Z      JMP     load_del
                CMP     R1, 0x03
        ?Z      JMP     load_done       ; CTRL-C
                CMP     R1, 0x1B
        ?Z      JMP     load_esc
                CMP     R1, 0x09
        ?Z      MOVE    R1, 0x20        ; a TAB is a blank
                CMP     R1, 0x20
        ?C      JMP     load_key        ; another control code
                CMP     R1, 0x80
        ?!C     JMP     load_key        ; 0x80 and above
                CMP     R6, V_LINE+LINE_MAX
        ?!C     JMP     :+              ; the line is full
                MOVE    @R6++, R1
                CALL    MON_PUTC
                JMP     load_key
:
                CMP     R1, 0x20
        ?Z      JMP     load_key        ; a blank after LINE_MAX, dropped
                MOVE    R6, V_LINE+LINE_MAX
                MOVE    @R6++, 0x7F     ; more after LINE_MAX: skipped
                JMP     load_key
load_del
                CMP     R6, V_LINE
        ?Z      JMP     load_key        ; nothing before the cursor
                DEC     R6, R6
                CMP     R6, V_LINE+LINE_MAX
        ?Z      JMP     load_key        ; the 0x7F, which is not shown
                MOVE    R1, S_RUB
                CALL    _io_puts
                JMP     load_key
; BS, a blank, and BS, which take a character off the screen, one a word
S_RUB           .DAT    8, 0x20, 8, 0
; An ESC: with a [ or an O within io.t_esc, a sequence, whose bytes up to
; its final one, 0x40 to 0x7E, are dropped; another byte is dropped with
; the ESC.
load_esc
                CALL    _io_getc.soon
        ?Z      JMP     load_key
                CMP     R1, 0x5B        ; [
        ?Z      JMP     :+
                CMP     R1, 0x4F        ; O
        ?!Z     JMP     load_key
:
                CALL    _io_getc.soon
        ?Z      JMP     load_key
                CMP     R1, 0x40
        ?C      JMP     :-              ; a parameter byte
                JMP     load_key        ; the final byte
; The end of a line: an empty one ends the load, and another goes to
; bin_line
load_end
                CLR     @R6
                CMP     R6, V_LINE
        ?Z      JMP     load_done
                CALL    bin_call
                JMP     load_line

; bin_call: the line at V_LINE to bin_line, entry 33, with the counts at
; V_LSTATS. Uses R1-R6.
bin_call
                TST     @V_UFILE
        ?!Z     JMP     dis_line        ; DIS of a file (basic_dis.nasm)
                MOVE    R1, V_LINE
                MOVE    R2, V_LSTATS
                JMP     BIN_LINE        ; which returns to the caller

; bin_init: the 7 counts of bin_line at V_LSTATS cleared, the line at
; V_LBEG, V_LINE, or V_BLINE for a program's text, with its limit at
; V_LLIM, V_LPOS at it, and V_LEND 0. The lines are a LOAD's, not those
; of DIS, V_UFILE 0. Uses R1 and R2.
bin_init
                CLR     @V_UFILE
                MOVE    R1, V_LSTATS
                MOVE    R2, 7
:
                CLR     @R1++
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                MOVE    R1, V_LINE
                MOVE    R2, V_LINE+LINE_MAX
                TST     @V_LBAS
        ?!Z     MOVE    R1, V_BLINE
        ?!Z     MOVE    R2, V_BLINE+BLINE_MAX
                MOVE    @V_LBEG, R1
                MOVE    @V_LLIM, R2
                MOVE    @V_LPOS, R1
                CLR     @V_LEND
                RET

; bin_char: the byte R1 of a file, from the card or a TFTP server, into
; the line at V_LPOS. CR, LF, or CR LF ends a line, which bin_eol takes.
; TAB is a blank, and a byte that is no character, any other control
; code, DEL, or one from 0x80, is kept as 0x7F, so that bin_line skips
; its line, as niceemu rejects it, and bas_eol fails it. But a program's
; text keeps the bytes from 0xA0, the letters of ISO 8859-1, as gl_ins
; takes them and SAVE writes them (issue #268). In a
; program's text, the blanks before a line's number, and all but one
; after it, which LIST puts there with LISTO's bit 0, are dropped, so
; that they do not count toward the limit. The blanks
; after the line's limit, V_LLIM, are dropped, as niceemu ignores them,
; and the first other byte after it is kept as 0x7F at the limit, and
; the rest dropped. V_LEND is the byte before. A listing of TFTP, when
; V_TLIST is not 0, is shown and not parsed, so it has no 0x7F, which a
; terminal on the line may take as a DEL: a byte that is no character is
; dropped, and the line keeps one character at the limit, LINE_MAX + 1
; in all, and no more. Uses R1-R6.
bin_char
                MOVE    R2, @V_LEND
                MOVE    @V_LEND, R1
                CMP     R1, 0x0A
        ?!Z     JMP     :+
                CMP     R2, 0x0D
        ?Z      RET                     ; the LF of a CR LF
                JMP     bin_eol
:
                CMP     R1, 0x0D
        ?Z      JMP     bin_eol
                CMP     R1, 0x09
        ?Z      MOVE    R1, 0x20
                SUB     R2, R1, 0x20
                CMP     R2, 0x5F
        ?C      JMP     :+              ; a character
                TST     @V_TLIST
        ?!Z     RET                     ; none, of a listing: dropped
                TST     @V_LBAS         ; no character: the line skipped,
        ?Z      MOVE    R1, 0x7F        ; but from 0xA0 in a program's text
                CMP     R1, 0xA0
        ?C      MOVE    R1, 0x7F
:
                TST     @V_LBAS
        ?Z      JMP     bc_keep
                CMP     R1, 0x20
        ?!Z     JMP     bc_keep
                MOVE    R6, @V_LPOS     ; a blank of a program's text:
                MOVE    R2, @V_LBEG
                CMP     R6, R2
        ?Z      RET                     ; dropped first in the line,
                CMP     @-1[R6], 0x20
        ?!Z     JMP     bc_keep
bc_digit
                SUB     R3, @R2, 0x30
                CMP     R3, 10
        ?!C     JMP     bc_blank
                MOVE    R2++, R2
                JMP     bc_digit
bc_blank
                MOVE    R2++, R2
                CMP     R2, R6
        ?Z      RET                     ; and after the blank after its number
bc_keep
                MOVE    R6, @V_LPOS
                MOVE    R3, @V_LLIM
                CMP     R6, R3
        ?C      JMP     :+              ; room
        ?!Z     RET                     ; the limit's word is taken already
                TST     @V_TLIST
        ?!Z     JMP     :+              ; a listing: one more, as it is
                CMP     R1, 0x20
        ?Z      RET                     ; a blank after LINE_MAX, dropped
                MOVE    R1, 0x7F        ; more after LINE_MAX: skipped
:
                MOVE    @R6++, R1
                MOVE    @V_LPOS, R6
                RET
; bin_last: the last line of a file, when it has no end, to bin_eol
bin_last
                CMP     @V_LPOS, @V_LBEG
        ?Z      RET
; bin_eol: the line at V_LBEG, up to V_LPOS, stored by bas_eol for a
; program's text, shown for a listing of TFTP, when V_TLIST is not 0, or
; else to bin_line, or counted and passed over when it is empty. Uses
; R1-R6, and keeps the others.
bin_eol
                MOVE    R6, @V_LPOS
                MOVE    @V_LPOS, @V_LBEG
                CLR     @R6
                TST     @V_LBAS
        ?!Z     JMP     bas_eol
                MOVE    R1, V_LINE
                TST     @V_TLIST
        ?!Z     JMP     list_row        ; a line of a listing, shown
                CMP     R6, V_LINE
        ?!Z     JMP     bin_call        ; which returns to the caller
                ADD     @V_LSTATS+5, @V_LSTATS+5, 1  ; an empty line, passed over
                RET

; list_row: the line of a listing of TFTP at R1, V_LINE, up to the 0 at
; R6, shown, with its file's name in its color. The name ends at the
; blanks before the size, the digits at the line's end; in a line with
; no size it is all of the line. Uses R1-R6.
list_row
                MOVE    R2, R6
:
                CMP     R2, R1
        ?Z      JMP     puts_crlf       ; empty, or digits alone
                DEC     R2, R2
                SUB     R3, @R2, 0x30
                CMP     R3, 10
        ?C      JMP     :-              ; a digit
                CMP     @R2, 0x20
        ?!Z     MOVE    R2, R6          ; no size
:
                CMP     R2, R1
        ?Z      JMP     puts_crlf       ; no name
                CMP     @-1[R2], 0x20
        ?Z      DEC     R2, R2
        ?Z      JMP     :-
                PUSH    @R2             ; the name's end, a 0 for now
                PUSH    R2
                CLR     @R2
                CLR     R2
                CALL    put_name
                CALL    hue_off
                POP     R1
                POP     @R1
                JMP     puts_crlf       ; which returns to the caller

; put_name: the name at R1, a character a word up to a 0, in the color
; R2, or for an R2 of 0 in that of its extension in EXT_HUES, in either
; case, or in the user's for any other, when LISTO's bit 1 is set. The
; color stays until hue_off. Uses R1-R6.
put_name
                PUSH    R1
                TST     R2
        ?!Z     JMP     pn_put
:
                MOVE[M] R3, @R1++
        ?Z      JMP     :+
                SHL     R2, R2, 8       ; the last four characters
                OR      R2, R2, R3
                JMP     :-
:
                OR      R3, R2, 0x20202020  ; in lower case, and the . as it is
                MOVE    R1, EXT_HUES
:
                MOVE[M] R2, @R1++
        ?Z      JMP     pn_put          ; the end: the user's color
                CMP     R2, R3
                MOVE    R2, @R1++
        ?!Z     JMP     :-
pn_put
                PUSH    R2
                CALL    hue_on
                POP     R1
                CALL    hue
                POP     R1
                JMP     _io_puts        ; which returns to the caller

; The extensions that have a color, in ASCII, and their colors, and a 0
EXT_HUES
                .DAT    0x2E626173, HUE_NUM  ; .bas, light green
                .DAT    0x2E62696E, HUE_STR  ; .bin, yellow
                .DAT    0x2E726F6D, HUE_ROM  ; .rom, light magenta
                .DAT    0x2E776176, HUE_REM  ; .wav, cyan
                .DAT    0

; The end of the load: the row blank again, the outputs back, the words
; written, and the lines skipped
load_done
                CALL    load_row
                MOVE    R1, @V_LOUT
                CALL    MON_OUT
load_summary
                TST     @V_LBAS
        ?!Z     RET                     ; a program's text: no summary
                MOVE    R1, S_LOADED
                CALL    puts_b
                MOVE    R1, @V_LSTATS
                CALL    _io_putdec
                TST     @V_LSTATS
        ?Z      JMP     :+
                MOVE    R1, S_LFROM
                CALL    puts_b
                MOVE    R1, @V_LSTATS+1
                CALL    _io_puthex
                MOVE    R1, S_LTO
                CALL    puts_b
                MOVE    R1, @V_LSTATS+2
                CALL    _io_puthex
:
                CALL    _io_crlf
                TST     @V_LSTATS+3
        ?Z      RET
                CALL    put_skips
                MOVE    R1, S_LFORM
                CALL    puts_b
                DEC     R1, @V_LSTATS+6
                CALL    _io_puthex
                JMP     _io_crlf        ; which returns to the caller

; put_skips: the number of the lines skipped, and that of the first
put_skips
                MOVE    R1, S_SKIPPED
                CALL    puts_b
                MOVE    R1, @V_LSTATS+3
                CALL    _io_putdec
                MOVE    R1, S_FIRST
                CALL    puts_b
                MOVE    R1, @V_LSTATS+4
                JMP     _io_putdec      ; which returns to the caller

; load_part: the summary of a LOAD from a file that an error ends, when
; it read a line, so that the words that it wrote are known, but not for
; a listing of TFTP; R1 kept, for the error that follows.
load_part
                CALL    load_new
                TST     @V_LSTATS+5
        ?Z      RET
                TST     @V_TLIST
        ?!Z     RET
                PUSH    R1
                CALL    load_summary
                POP     R1
                RET

; DIR [SLOT] and DIR "PATH": R1 the slot, or one from 2^31 without it,
; and R4 the path, or 0. The folder NICE of the card in SLOT, mounted
; first with fs_mount, entry 9, or of the card mounted, or its folder
; PATH (issue #168), opened with fs_open, entry 10, in mode 2, and read
; with fs_readname, entry 20: a row with its name, NICE, the current
; folder's path unless PATH has a leading / (issue #217, put_cwd), and
; the path, each after a /, and the slot, then a row for each file,
; its name, the long name or the 8.3 name, in DIR_NAME columns and its
; size in decimal in 12, and for each directory, its name and <DIR>,
; then the numbers of both. A name of DIR_NAME characters or more has a
; row of its own. With LISTO's bit 1, a file's name has the color of its
; extension (put_name), and a directory's name and <DIR> have HUE_NAME,
; on the screen.
;
; The rows are the directories and then the files, each in the order of
; the names, in either case, and of the folder for names alike. The RAM
; may hold a program, so the names are sorted in BASIC's own buffers,
; DIR_LIST, which hold about 40 of them. A pass reads the whole folder
; and keeps the first names after the last one shown, as many as fit,
; and shows them; while it left names out, the folder is opened again
; for the next pass. A record is a word with twice the entry's number in
; the folder, from 1 on, plus 1 for a directory, the size, and the name
; up to its 0. The first record of DIR_LIST is the last one shown, and
; at first a directory of number 0 with an empty name, which is before
; every other. An error of a read, as in a damaged folder, ends the
; pass, whose names are shown, and the first one is raised with io_fail
; after the last pass, as a later pass may leave out names that the
; failed one did not read. Between the passes, while the folder is
; closed, poll_tick takes the break key. R8 is the folder's handle, R9
; and R10 count the files and the directories, R11 is the end of the
; records, R12 twice the entry's number, R7 not 0 once a name was left
; out, and the path stays on the stack, with the first error under it.
st_dir
                PUSH    R0              ; no error of a read
                PUSH    R4              ; the path
                TST     R1
        ?N      JMP     :+
                CALL    ch_drop         ; which the mount closes
                CALL    FS_MOUNT
                TST     R1
        ?N      JMP     io_fail
:
                MOVE    R1, @SP
                CALL    dir_open
                CLR     R9
                CLR     R10
                MOVE    R1, S_DIROF
                CALL    puts_b
                MOVE[M] R7, @SP
        ?Z      JMP     :+              ; no path: the current folder
                CMP     @R7, 0x2F
        ?Z      MOVE    R7++, R7        ; a leading /: from NICE
        ?Z      JMP     :++
:
                CALL    put_cwd
:
                TST     R7
        ?!Z     TST     @R7
        ?Z      JMP     :++
                MOVE    R1, 0x2F
:
                CALL    MON_PUTC
                MOVE[M] R1, @R7++
        ?!Z     JMP     :-
:
                MOVE    R1, S_INSLOT
                CALL    puts_b
                MOVE    R1, @SD_SELECT  ; the mounted slot, as a mount is
                CALL    _io_putdec      ; dropped when another is selected
                CALL    _io_crlf
                MOVE    R1, DIR_LIST
                MOVE    @R1++, 1        ; a directory, before every name
                CLR     @R1++
                CLR     @R1
dir_pass
                MOVE    R1, DIR_LIST
                CALL    dir_skip
                MOVE    R11, R1         ; no records but the last one shown
                CLR     R12
                CLR     R7
dir_read
                MOVE    R1, R8
                MOVE    R2, V_ENT
                MOVE    R3, V_NAME
                CALL    FS_READNAME
                CMP     R1, 1
        ?!Z     JMP     dir_show        ; the end, or an error
                ADD     R12, R12, 2
                SHR     R1, @V_ENT+2, 28  ; the attributes, from the directory's on
                AND     R1, R1, 1
                OR      @DIR_REC, R12, R1
                MOVE    R3, DIR_LIST
                CALL    dir_before
        ?C      JMP     dir_read        ; shown already,
        ?Z      JMP     dir_read        ; and the last one shown
:
                MOVE    R1, R3          ; R3 the record that it goes before
                CALL    dir_skip
                MOVE    R3, R1
                CMP     R3, R11
        ?Z      JMP     :+
                CALL    dir_before
        ?!C     JMP     :-
                JMP     :++
:
                TST     R7              ; after all: one left out may be before it
        ?!Z     JMP     dir_read
:
                MOVE    R1, DIR_REC
                CALL    dir_skip
                SUB     R5, R1, DIR_REC  ; its words
dir_fit
                ADD     R4, R11, R5
                CMP     R4, DIR_LIM+1
        ?C      JMP     dir_insert
                ONE     R7
                CMP     R3, R11
        ?Z      JMP     dir_read        ; it is left out itself
                MOVE    R1, R3
                CALL    dir_last
                MOVE    R11, R2         ; the last one is left out
                JMP     dir_fit
dir_insert
                MOVE    R1, R11
                MOVE    R11, R4
:
                CMP     R1, R3
        ?Z      JMP     :+
                DEC     R1, R1
                DEC     R4, R4
                MOVE    @R4, @R1
                JMP     :-
:
                MOVE    R1, DIR_REC
:
                MOVE    @R3++, @R1++
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                JMP     dir_read
dir_show
                TST     @1[SP]
        ?Z      MOVE    @1[SP], R1      ; 0, or the first error, for dir_end
                MOVE    R1, R8
                CALL    FS_CLOSE
                MOVE    R1, DIR_LIST
                CALL    dir_skip
                MOVE    R12, R1
dir_row
                CMP     R12, R11
        ?Z      JMP     dir_next
                AND[M]  R2, @R12, 1
        ?!Z     MOVE    R2, HUE_NAME    ; a directory
                ADD     R1, R12, 2
                CALL    put_name
                MOVE    R1, R12
                CALL    dir_skip
                SUB     R8, R1, R12
                SUB     R8, R8, 3       ; the name's characters
                CMP     R8, DIR_NAME
        ?!C     CLR     R8
        ?!C     CALL    _io_crlf
:               CMP     R8, DIR_NAME
        ?Z      JMP     :+
                MOVE    R1, 0x20
                CALL    MON_PUTC
                MOVE    R8++, R8
                JMP     :-
:               AND[M]  R0, @R12, 1
        ?Z      JMP     :+
                MOVE    R1, S_DIRTAG
                CALL    puts_b
                CALL    hue_off
                MOVE    R10++, R10
                JMP     :++
:               CALL    hue_off
                MOVE    R1, @1[R12]     ; the size
                CALL    decimal
                MOVE    R9++, R9
:               CALL    _io_crlf
                MOVE    R1, R12
                CALL    dir_skip
                MOVE    R12, R1
                JMP     dir_row
dir_next
                TST     R7
        ?Z      JMP     dir_end
                MOVE    R8, @V_TP       ; the break key goes on after DIR
                CALL    poll_tick
                MOVE    R1, DIR_LIST    ; the last one shown to the start
                CALL    dir_last
                MOVE    R1, DIR_LIST
:
                MOVE    @R1++, @R2++
                CMP     R2, R11
        ?!Z     JMP     :-
                MOVE    R1, @SP
                CALL    dir_open
                JMP     dir_pass
dir_end
                POP     R0              ; the path
                POP     R1              ; the first error
                TST     R1
        ?N      JMP     io_fail
                MOVE    R1, S_FILES
                CALL    puts_b
                MOVE    R1, R9
                CALL    _io_putdec
                MOVE    R1, S_DIRS
                CALL    puts_b
                MOVE    R1, R10
                CALL    _io_putdec
                JMP     _io_crlf        ; which returns to the caller

; dir_open: R8 the handle of the folder with the path R1, or of the
; current folder for 0; an error is raised with io_fail. Uses R1-R6.
dir_open
                TST     R1
        ?Z      MOVE    R1, V_ENT
        ?Z      CLR     @R1             ; the folder's name, empty
                MOVE    R2, 2
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                MOVE    R8, R1
                RET

; dir_skip: R1 the word after DIR's record at R1. Uses R1.
dir_skip
                ADD     R1, R1, 2
:               TST     @R1++
        ?!Z     JMP     :-
                RET

; dir_last: R2 the last of DIR's records from the one at R1 up to R11.
; Uses R1 and R2.
dir_last
                MOVE    R2, R1
                CALL    dir_skip
                CMP     R1, R11
        ?!Z     JMP     dir_last
                RET

; dir_before: C when the entry read, DIR_REC, goes before DIR's record at
; R3, and Z when it is the same entry. Keeps R3. Uses R1, R2, and R4-R6.
dir_before
                AND     R4, @DIR_REC, 1
                AND     R5, @R3, 1
                CMP     R5, R4          ; C for a directory before a file
        ?!Z     RET
                ADD     R1, R3, 2
                MOVE    R2, V_NAME
:
                MOVE    R4, @R2++
                SUB     R6, R4, 0x41
                CMP     R6, 26
        ?C      OR      R4, R4, 0x20    ; in lower case
                MOVE    R5, @R1++
                SUB     R6, R5, 0x41
                CMP     R6, 26
        ?C      OR      R5, R5, 0x20
                CMP     R4, R5
        ?!Z     RET
                TST     R4
        ?!Z     JMP     :-
                CMP     @DIR_REC, @R3   ; names alike: the folder's order
                RET

; CD ["PATH"] (issue #217): the current folder set to the folder PATH,
; with fs_chdir, entry 44, whose error is raised with io_fail, or, with
; no path, shown as DIR's header names it: the folder's name, NICE, the
; end of S_DIROF, and put_cwd. It reads its own items, as its keyword is
; after PRINT's.
DIROF_NAME      .EQU    13              ; the characters of S_DIROF before the folder's name
st_cd
                CALL    at_end
        ?Z      JMP     :+
                ONE     R12
                CALL    k_string        ; R1 the path, and a 0 after it
        ?!Z     JMP     err_syntax
                PUSH    R1
                CALL    stmt_end
                POP     R1
                CALL    FS_CHDIR
                TST     R1
        ?N      JMP     io_fail
                RET
:
                MOVE    @V_TP, R8
                MOVE    R1, TEXT_B+4*S_DIROF+DIROF_NAME
                CALL    _io_puts
                CALL    put_cwd
                JMP     _io_crlf        ; which returns to run_next

; put_cwd: the current folder's path inside NICE, of fs_cwd, entry 45,
; in V_NAME, after a /, or nothing in NICE itself. Uses R1-R6.
put_cwd
                MOVE    R1, V_NAME
                CALL    FS_CWD
                TST     R1
        ?Z      RET
                MOVE    R1, 0x2F
                CALL    MON_PUTC
                MOVE    R1, V_NAME
                JMP     _io_puts        ; which returns to the caller

; fs_close_fail: the handle R8 closed, and the error R1 raised with
; io_fail (basic_trap.nasm)
fs_close_fail
                MOVE    R7, R1
                MOVE    R1, R8
                CALL    FS_CLOSE
                MOVE    R1, R7
                JMP     io_fail

; decimal: R1 in decimal, unsigned, right-aligned in 12 columns. Uses R1-R6.
decimal
                MOVE    R5, R1
                MOVE    R6, 12
                MOVE    @io.mpu_b, 10
:               MOVE    @io.mpu_a, R1
                DEC     R6, R6
                MOVE[M] R1, @io.mpu_udivq
        ?!Z     JMP     :-
:               TST     R6
        ?Z      JMP     :+
                MOVE    R1, 0x20
                CALL    MON_PUTC
                DEC     R6, R6
                JMP     :-
:               MOVE    R1, R5
                JMP     _io_putdec

; LOAD "NAME.BIN": R1 the name. The .bin file NAME.BIN of the card's
; folder NICE, opened with fs_open, entry 10, and read with fs_read,
; entry 11, FBUF_BYTES bytes at a time into V_FBUF, whose bytes go to
; bin_char, up to its end, and its last line to bin_last, so that its
; lines of ADDR WORD are written and counted as LOAD with no name writes
; them, but that an empty line is passed over, the end of the file ends
; the load, and a line with a byte that is no character is skipped. They
; are shown as st_lines shows its lines; an error after a line shows
; them before it, with load_part, and leaves the words of the lines
; before it written. The reads start at 0 and a sector has 512 bytes,
; so an error of a sector or a cluster comes at the start of a read, and
; no byte before it is lost. basic.nasm has checked the name's .BIN,
; or set V_LBAS for a program's text, whose lines bas_eol stores. A
; program, a text or what RUN loads, whose name has a / sets the current
; folder to its file's, once the file is open (issue #218, load_enter).
; R8 is the handle, R9 the bytes left of a read, and R10 the next.
st_load
                MOVE    R9, R1          ; the name
                CLR     R2              ; to read
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                MOVE    R8, R1          ; the handle
                TST     @V_LBAS
        ?Z      TST     @V_RUNF
        ?!Z     CALL    load_enter      ; not the words of LOAD "NAME.BIN"
                ADD     @V_OPEN, R8, 1  ; for files_end, at an error of a line
                CALL    bin_init
                CLR     @V_TLIST        ; no listing
load_read
                MOVE    R1, R8
                MOVE    R2, V_FBUF
                MOVE    R3, FBUF_BYTES
                CALL    FS_READ
                MOVE[M] R9, R1
        ?N      JMP     :++             ; an error
        ?Z      JMP     :+              ; the end
                MOVE    R10, V_FBUF
load_byte
                MOVE    R1, @R10++
                CALL    bin_char
                DEC[M]  R9, R9
        ?!Z     JMP     load_byte
                JMP     load_read
:
                CALL    bin_last
                CLR     R9
:
                CLR     @V_OPEN
                MOVE    R1, R8
                CALL    FS_CLOSE
                MOVE    R1, R9
                TST     R1
        ?!N     JMP     load_summary
                CALL    load_part
                JMP     io_fail

; load_enter: the current folder set to that of the name R9, with
; fs_chdir, entry 44, of the name up to its last /, and with it, as / is
; NICE for /NAME; a name with no / changes nothing. The character after
; the / is a 0 for the call alone, as the name may be a string of the
; program's line. An error closes the file R8, before a line of it is
; read, and is raised with io_fail. Uses R1-R7 and R10.
load_enter
                MOVE    R1, R9
                CLR     R10             ; no /
:
                MOVE[M] R2, @R1++
        ?Z      JMP     :+
                CMP     R2, 0x2F
        ?Z      MOVE    R10, R1         ; after the /
                JMP     :-
:
                TST     R10
        ?Z      RET
                MOVE    R7, @R10
                CLR     @R10
                MOVE    R1, R9
                CALL    FS_CHDIR
                MOVE    @R10, R7
                TST     R1
        ?N      JMP     fs_close_fail
                RET

; TYPE "NAME" [, SLOT] (issue #272): the file with the name R1 shown as
; text, and nothing loaded. CR LF, LF, and CR end a line, a TAB goes to
; the next column of 8, and a byte that is no character is dropped, so
; that no control code reaches a terminal on the line. A line of more
; than TYPE_COLS characters goes on in the next row, where mon_putc's
; wrap leaves the cursor (type_crlf). In direct mode, with no WINDOW,
; type_more waits for a key after each TYPE_PAGE rows, once more text
; comes. The break key is polled once a read, and CONT goes on after
; TYPE. R7 is the column, TYPE_COLS after a wrap, R8 the end of the
; statement, for poll_tick, R9 the bytes left of a read, R10 the next,
; R11 the rows left before type_more, of page_rows, and R12 TYPE_COLS, or
; -1 in a WINDOW, which wraps at its own edge.
TYPE_COLS       .EQU    80              ; the screen's columns
TYPE_PAGE       .EQU    ROWS-1          ; the rows of a page, with one for S_MORE
MORE_LEN        .EQU    31              ; the characters of S_MORE
st_type
                CLR     R2              ; to read
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                ADD     @V_OPEN, R1, 1  ; for files_end, at the break key
                CLR     @V_LEND
                CLR     R7
                CALL    page_rows
                NOT     R12, R0
                TST     @V_WIN
        ?Z      MOVE    R12, TYPE_COLS
type_read
                MOVE    R8, @V_TP
                CALL    poll_tick
                DEC     R1, @V_OPEN
                MOVE    R2, V_FBUF
                MOVE    R3, FBUF_BYTES
                CALL    FS_READ
                MOVE[M] R9, R1
        ?N      JMP     type_end        ; an error
        ?Z      JMP     type_end        ; the end
                MOVE    R10, V_FBUF
type_byte
                MOVE    R1, @R10++
                CALL    type_char
        ?Z      JMP     type_quit       ; Q
                DEC[M]  R9, R9
        ?!Z     JMP     type_byte
                JMP     type_read
type_quit
                CLR     R9
                CLR     R7              ; S_MORE's row, blank again
type_end
                TST     R7
        ?!Z     CALL    type_crlf       ; a last line with no end
                DEC     R1, @V_OPEN
                CLR     @V_OPEN
                CALL    FS_CLOSE
                MOVE[M] R1, R9
        ?N      JMP     io_fail
                RET

; type_char: the byte R1 of TYPE's file shown, with R7, R11, and R12 as
; st_type has them: Z when type_more's key was Q. Uses R1-R6.
type_char
                MOVE    R2, @V_LEND
                MOVE    @V_LEND, R1
                CMP     R1, 0x0A
        ?!Z     JMP     :+
                CMP     R2, 0x0D
        ?Z      JMP     type_ok         ; the LF of a CR LF
                JMP     type_eol
:
                CMP     R1, 0x0D
        ?Z      JMP     type_eol
                CMP     R1, 0x09
        ?Z      JMP     :+
                AND     R2, R1, 0x7F
                CMP     R2, 0x20
        ?C      JMP     type_ok         ; a control code, dropped,
                CMP     R1, 0x7F
        ?Z      JMP     type_ok         ; and DEL
:
                TST     R11
        ?!Z     JMP     :+
                PUSH    R1
                CALL    type_more
                POP     R1              ; which keeps the flags
        ?Z      RET
:
                CMP     R7, R12
        ?Z      CLR     R7              ; after a wrap
                CMP     R1, 0x09
        ?!Z     JMP     type_put
:
                MOVE    R1, 0x20        ; a TAB
                CALL    type_put
                AND[M]  R0, R7, 7
        ?!Z     JMP     :-
type_ok
                CMP     R0, 1           ; not Z
                RET
type_put
                CALL    putc
                MOVE    R7++, R7
                CMP     R7, R12
        ?Z      DEC     R11, R11        ; the row is full
                CMP     R0, 1           ; not Z
                RET
type_eol
                CMP     R7, R12         ; after a wrap, no more of the page
        ?Z      JMP     :+
                TST     R11
        ?!Z     JMP     :+
                CALL    type_more
        ?Z      RET
:
                CMP     R7, R12
        ?!Z     DEC     R11, R11
                CALL    type_crlf
                JMP     type_ok

; type_crlf: the end of a line of TYPE, and R7 0. After a full row the
; screen has its cursor in the next one already, so the CR LF goes to the
; line alone, and scr_moveto, to where the cursor is, makes the row below
; a line of its own. Uses R1-R4.
type_crlf
                CMP     R7, R12
                CLR     R7
        ?!Z     JMP     put_eol         ; which returns to the caller
                MOVE    R1, MON_OUT_LINE
                CALL    MON_OUT
                PUSH    R1              ; the outputs before
                AND[M]  R0, R1, MON_OUT_LINE
        ?!Z     CALL    _io_crlf
                POP     R1
                CALL    MON_OUT
                CALL    SCR_GETXY
                JMP     SCR_MOVETO      ; which returns to the caller

; page_rows: R11 the rows of a page of TYPE, LIST, and HELP, which type_more
; waits after: TYPE_PAGE in direct mode with no WINDOW, or else more than
; any text has, for no wait
page_rows
                MOVE    R11, 0x7FFFFFFF
                TST     @V_WIN
        ?Z      TST     @V_CUR
        ?Z      MOVE    R11, TYPE_PAGE
                RET

; type_more: for TYPE, LIST, and HELP, S_MORE in the row after a page, and a
; key: Z for Q, or R11 the rows to show, 1 for RETURN or TYPE_PAGE for a
; blank. Any other key is passed over, and CTRL-C is the break key. The
; row is then blank again. Uses R1-R6.
type_more
                MOVE    R1, S_MORE
                CALL    puts_b
type_key
                ONE     R1              ; wait
                CALL    key
                CLR     R11
                CMP     R1, 0x20
        ?Z      MOVE    R11, TYPE_PAGE
                CMP     R1, 0x0D
        ?Z      ONE     R11
                TST     R11
        ?!Z     JMP     :+
                CMP     R1, 3
                AND     R2, R1, 0xDF
        ?!Z     CMP     R2, 0x51        ; Q
        ?!Z     JMP     type_key        ; another key
:
                PUSH    R1
                MOVE    R1, 0x0D
                CALL    MON_PUTC
                MOVE    R5, MORE_LEN
:
                MOVE    R1, 0x20
                CALL    MON_PUTC
                DEC[M]  R5, R5
        ?!Z     JMP     :-
                MOVE    R1, 0x0D
                CALL    MON_PUTC
                POP     R1
                CMP     R1, 3
        ?Z      JMP     brk
                TST     R11             ; Z for Q
                RET

; BSAVE "NAME", ADDR, N [, "IP"]: R1 the name, R2 ADDR, R3 N, and R4 the
; string of the TFTP server, or 0. The N words from ADDR written with
; out_file, to the file NAME of the card's folder or to the server, as a
; .bin file: lines of ADDR WORD in 8 hex digits each, in lower case,
; ended by LF, as niceasm writes a .bin file, and the words saved shown
; as LOAD shows those loaded. When the card fills up, the file keeps
; what fitted, and the error is 30. basic.nasm has added .BIN to a name
; without an extension. R9 is ADDR and R10 N.
st_save
                MOVE    R9, R2
                MOVE    R10, R3
                MOVE    R2, R4
                MOVE    R12, save_lines
                CALL    out_file
                MOVE    R1, S_SAVED
                CALL    puts_b
                MOVE    R1, R10
                CALL    _io_putdec
                TST     R10
        ?Z      JMP     :+
                MOVE    R1, S_LFROM
                CALL    puts_b
                MOVE    R1, R9
                CALL    _io_puthex
                MOVE    R1, S_LTO
                CALL    puts_b
                ADD     R1, R9, R10
                DEC     R1, R1
                CALL    _io_puthex
:
                JMP     _io_crlf        ; which returns to the caller

; save_lines: the lines of st_save, the words R10 from R9, 18 bytes each,
; into V_FBUF from V_SPOS, which flush writes when another line would
; not fit there, up to the first error of a write. Keeps R9 and R10.
; Uses R1-R7 and R12.
save_lines
                MOVE    R12, R9
                MOVE    R7, R10
:
                TST     R7
        ?Z      RET
                MOVE    R2, @V_SPOS
                MOVE    R1, R12
                CALL    hex8
                MOVE    @R2++, 0x20
                MOVE    R1, @R12
                CALL    hex8
                MOVE    @R2++, 0x0A
                MOVE    @V_SPOS, R2
                MOVE    R12++, R12
                DEC     R7, R7
                CMP     R2, V_FBUF+FBUF_BYTES-17
        ?!C     CALL    flush           ; no room for 18 bytes more
                TST     @V_SERR
        ?Z      JMP     :-
                RET

; bas_eol: a line of a program's text, at V_BLINE up to R6, from LOAD
; "NAME" or RUN "NAME". A line of blanks only is passed over, and one that
; starts with a number is stored, with enter_store (basic_prog.nasm), as
; a line typed in is, after a NEW at the first. Any other line, one with
; a 0x7F of bin_char, and one that cannot be stored, is an error, which
; ends the load: err shows the line after the error, and main closes the
; file with files_end. The lines before it stay. From the NEW on, the
; load is no running program (bas_load), so that no TRAP takes its
; errors; before it the program is whole, and the line that runs stays,
; also over a line of blanks and a first line that is an error. Keeps
; R7-R12, which st_load and st_tftp use.
bas_eol
                MOVE    R5, V_BLINE
:
                MOVE[M] R1, @R5++
        ?Z      JMP     :+
                CMP     R1, 0x7F
        ?!Z     JMP     :-
                CMP     R5, V_BLINE+BLINE_MAX+1
        ?Z      JMP     err_long        ; the 0x7F after the limit
                JMP     err_char
:
                MOVE    R5, V_BLINE
:
                CMP     @R5, 0x20
        ?Z      MOVE    R5++, R5
        ?Z      JMP     :-
                TST     @R5
        ?Z      RET                     ; blanks only
                SUB     R1, @R5, 0x30
                CMP     R1, 10
        ?!C     JMP     err_nonum
                CMP     @V_LBAS, 1      ; the first line:
        ?Z      CLR     @V_CUR          ; direct mode, which keeps the flags,
        ?Z      CALL    new_prog        ; and NEW
                MOVE    @V_LBAS, 2
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    enter_store
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; show_bline: the line of a program's text that an error ended LOAD at,
; at V_BLINE, without its 0x7F, and CR LF. Uses R1-R4, and R7, saved.
show_bline
                PUSH    R7
                MOVE    R7, V_BLINE
:
                MOVE[M] R1, @R7++
        ?Z      JMP     :+
                CMP     R1, 0x7F
        ?!Z     CALL    MON_PUTC
                JMP     :-
:
                POP     R7
                JMP     _io_crlf        ; which returns to the caller

; SAVE "NAME" [, "IP"]: R1 the name, with .BAS when it had no dot, and
; R2 the string of the TFTP server, or 0. The program written with
; out_file, to the file NAME of the card's folder or to the server, as
; the text that LIST gives, each line ended by LF, as niceasm's .bin
; files are. The break key ends the SAVE at its line, and main closes
; the file with files_end.
st_text
                MOVE    R12, text_lines
                JMP     out_file        ; which returns to the caller
text_lines
                CLR     R10             ; from the first line
                MOVE    R11, LINE_LAST  ; to the last
                JMP     list_from       ; which returns to the caller

; out_file: R1 the name, and R2 the string of a TFTP server, or 0. The
; bytes that the routine R12 writes with putc, or into V_FBUF from V_SPOS
; and with flush, written to the file R1 of the card's folder, which
; fs_open, entry 10, makes or truncates, or with R2 to the server, with
; tput_open and tput_close of basic_net.nasm (issue #155). V_FBUF goes to
; the file with flush, when it is full, and at the end. The first error
; of a write is kept in V_SERR, and raised at the end, after the close,
; with io_fail; a write that does not fit on the card is error 30. The
; routine keeps R9 and R10 for the caller, as out_file does.
out_file
                TST     R2
        ?!Z     JMP     :+
                ONE     R2              ; to write
                CALL    FS_OPEN
                TST     R1
        ?N      JMP     io_fail
                ADD     @V_OPEN, R1, 1
                JMP     :++
:
                CALL    tput_open
:
                CLR     @V_SERR
                MOVE    @V_SPOS, V_FBUF
                CALL    R12
                CALL    flush
                CLR     @V_SPOS
                TST     @V_OPEN
        ?N      JMP     tput_close      ; which returns to the caller
                DEC     R1, @V_OPEN
                CLR     @V_OPEN
                CALL    FS_CLOSE
                MOVE[M] R2, @V_SERR
        ?!Z     MOVE    R1, R2          ; the error of a write, before the close's
                TST     R1
        ?N      JMP     io_fail
                RET

; flush: the bytes in V_FBUF up to V_SPOS written to the file of SAVE,
; or to its TFTP server with tput_bytes, unless a write failed before,
; and V_SPOS at V_FBUF again. A write that fails, or writes fewer bytes,
; sets V_SERR. Uses R1-R4.
flush
                SUB[M]  R3, @V_SPOS, V_FBUF
        ?Z      RET
                MOVE    @V_SPOS, V_FBUF
                TST     @V_SERR
        ?!Z     RET
                TST     @V_OPEN
        ?N      JMP     tput_bytes      ; which returns to the caller
                PUSH    R5
                PUSH    R6
                PUSH    R3
                DEC     R1, @V_OPEN
                MOVE    R2, V_FBUF
                CALL    FS_WRITE
                POP     R3
                TST     R1
        ?N      JMP     :+
                CMP     R1, R3
        ?Z      JMP     :++
                MOVE    R1, -30         ; the card is full
:
                MOVE    @V_SERR, R1
:
                POP     R6
                POP     R5
                RET

; putc: the character R1 to mon_putc, entry 3, or into V_FBUF while SAVE
; writes a program's text, and V_FBUF to the file when it is full. LIST
; and the numbers of PRINT write with it. While FIND lists a line into
; V_NAME, a full buffer keeps its last word for the next character, and
; while it lists one on the screen, find_mark comes first (basic_edit.nasm).
; Uses R1-R4, as mon_putc does.
putc
                MOVE[M] R2, @V_SPOS
        ?Z      JMP     :+
                MOVE    @R2++, R1
                MOVE    @V_SPOS, R2
                CMP     R2, V_FBUF+FBUF_BYTES
        ?C      RET
                TST     @V_FLIT
        ?Z      JMP     flush
                DEC     @V_SPOS, R2     ; FIND's line, cut
                RET
:
                TST     @V_FPOS
        ?!Z     CALL    find_mark
                TST     @V_WIN
        ?!Z     JMP     w_putc          ; in a WINDOW (basic_mach.nasm)
                JMP     MON_PUTC

; putdec: R1 in decimal, unsigned, with putc, as _io_putdec writes it
; with mon_putc. Uses R1-R4, and R7 across the calls, saved.
putdec
                PUSH    R7
                CLR     R7              ; the digits pushed
                MOVE    @io.mpu_b, 10
:
                MOVE    @io.mpu_a, R1
                PUSH    @io.mpu_udivr
                MOVE    R7++, R7
                MOVE[M] R1, @io.mpu_udivq
        ?!Z     JMP     :-
:
                ADD     R1, @R13++, 0x30
                CALL    putc
                DEC[M]  R7, R7
        ?!Z     JMP     :-
                POP     R7
                RET

; files_end: the file of LOAD or SAVE, TFTP's endpoint, or the connection
; of HTTP$, that an error or the break key left open, closed, and the load and the save of a
; program's text ended, for main. The lines that SAVE has in V_FBUF are
; written first to the card, and dropped for a TFTP server, which gets an
; ERROR instead, with tput_abort, so that it drops the file. Uses R1-R6.
files_end
                CLR     @V_LBAS
                CMP     @V_OPEN, 0xFFFFFFFE
        ?Z      CLR     @V_SPOS         ; a write of TFTP
                TST     @V_SPOS
        ?!Z     CALL    flush
                CLR     @V_SPOS
                MOVE[M] R1, @V_OPEN
        ?Z      RET
                CLR     @V_OPEN
                CMP     R1, 0xFFFFFFFE
        ?Z      JMP     tput_abort      ; which returns to the caller
                CMP     R1, OPEN_HTTP
        ?Z      JMP     h_close         ; which returns to the caller
                TST     R1
        ?N      JMP     udp_end         ; which returns to the caller, basic_net.nasm
                DEC     R1, R1
                JMP     FS_CLOSE        ; which returns to the caller

; hex8: R1 in 8 hex digits in lower case at R2, one a word, which moves
; on. Uses R1, R3, and R4.
hex8
                MOVE    R4, 8
:               ROL     R1, R1, 4
                AND     R3, R1, 0xF
                ADD     R3, R3, 0x30
                CMP     R3, 0x3A
        ?!C     ADD     R3, R3, 0x27
                MOVE    @R2++, R3
                DEC[M]  R4, R4
        ?!Z     JMP     :-
                RET

; DELETE "NAME": R1 the name. The file NAME of the card's folder deleted,
; with fs_delete of monitor_fat.nasm.
st_delete
                MOVE    R7, R1          ; the name
                CALL    FS_DELETE
                TST     R1
        ?N      JMP     io_fail
                MOVE    R1, S_DELETED
                CALL    puts_b
                MOVE    R1, R7
                JMP     puts_crlf       ; which returns to the caller

; load_row: row R7 blank in the current color, which scr_color, entry 8,
; gives, and the cursor at its column 0, with scr_moveto, entry 6. Uses
; R1-R6.
load_row
                CLR     R1
                CALL    SCR_COLOR
                MOVE    R3, R1          ; the color, which scr_color uses not
                CALL    SCR_COLOR       ; back
                OR      R3, R3, 0x20
                SHL     R2, R7, 6
                SHL     R1, R7, 4
                ADD     R1, R1, R2
                ADD     R1, R1, SCREEN
                MOVE    R2, 80
:
                MOVE    @R1++, R3
                DEC[M]  R2, R2
        ?!Z     JMP     :-
                CLR     R1
                MOVE    R2, R7
                JMP     SCR_MOVETO      ; which returns to the caller

; SYS ADDR: R1 ADDR. The program at ADDR called as ABI.md says, on this
; stack: the return address is pushed, and the program returns with RET
; and its status in R1, which is shown, with what mon_exit restores
; restored. A word of 0 at ADDR is no program: it is NOP, which no
; start-up code begins with. SYS 0 is entry 0 of the dispatch table, the
; cold start. A program that ends with mon_exit goes back to READY. from
; there.
st_sys
                MOVE    R7, R1
                TST     @R7
        ?Z      JMP     :+
                MOVE    R1, MON_PUTC    ; the entry of mon_putc (mon.nasm)
                CLR     R2              ; argc
                CLR     R3              ; argv
                CALL    R7
                JMP     sys_end         ; with the status in R1
:
                MOVE    @V_UADDR, R7    ; No program at A, as USR's error
                CALL    usr_msg         ; (basic_mach.nasm) has it
                JMP     _io_crlf        ; which returns to the caller

; sys_end: for SYS at a program's return, with R1 the status: the state
; after a program, with mon_restore, entry 36, and sys_status. Uses
; R1-R6.
sys_end
                PUSH    R1
                CALL    MON_RESTORE
                POP     R1
; sys_status: the status R1 of a program that returned, or left through
; mon_exit, which restored the state itself: a new line if the cursor,
; which scr_getxy gives, is not in column 0, and the status printed.
; Uses R1-R6.
sys_status
                CALL    snd_forget      ; the sound that mon_restore reset
                PUSH    R1
                CALL    SCR_GETXY
                TST     R1
        ?!Z     CALL    _io_crlf
                MOVE    R1, S_RETURN
                CALL    puts_b
                POP     R1
                CALL    _io_puthex
                JMP     _io_crlf        ; which returns to the caller

; puts_lines: the strings of the table at R1, each with CR LF after it, up
; to a 0 word. Uses R7 across the calls, saved.
puts_lines
                PUSH    R7
                MOVE    R7, R1
lines           MOVE[M] R1, @R7++
        ?Z      POP     R7
        ?Z      RET
                CALL    puts_b_crlf
                JMP     lines

S_RETURN
                .ASCII_B 'Returned '
S_NAME          .ASCII_B 'NiceMon '
                .DAT    0
S_TABLE         .ASCII_B ', dispatch table '
S_BASIC         .ASCII_B ', BASIC '
                .DAT    0
S_HALTED
                .ASCII_B 'Halted'
S_MAC           .ASCII_B 'MAC address '
                .DAT    0
S_BAUD          .ASCII_B 'Baud rate '
S_LHINT         .ASCII_B 'ADDR WORD in hex on each line, as in a .bin file; an empty line ends'
                .DAT    0
S_LOADED
                .ASCII_B 'Words loaded: '
S_LFROM         .ASCII_B ', '
S_LTO           .ASCII_B ' to '
                .DAT    0
S_SKIPPED
                .ASCII_B 'Lines skipped: '
S_FIRST         .ASCII_B ', first line '
S_LFORM         .ASCII_B '; ADDR WORD in hex, ADDR 00040000 to '
S_BADIP         .ASCII_B 'Not an IP address: four numbers from 0 to 255, with dots between them'
S_BADMAC
                .ASCII_B 'Not a MAC address: six bytes in hex with colons, the first one even'
S_BADBAUD
                .ASCII_B 'Not a baud rate: 115200, 230400, 460800, 921600, 1000000, 1500000, or 2000000'
; The rates that UART_BAUD takes, and a 0
BAUD_RATES
                .DAT    115200, 230400, 460800, 921600, 1000000, 1500000, 2000000, 0
S_DIRTAG
                .ASCII_B '       <DIR>'
                .DAT    0
S_FILES         .ASCII_B 'Files: '
S_DIRS          .ASCII_B ', directories: '
S_FSERR         .ASCII_B 'File error '
S_SAVED         .ASCII_B 'Words saved: '
S_DELETED
                .ASCII_B 'Deleted '
                .DAT    0
; The meanings of monitor_fat.nasm's errors FS_ERR0 to FS_ERR0 + FS_ERRS - 1.
; E_FS29 names the folder of the build, so the Makefile writes it, in
; build/folder.nasm.
FS_ERRORS
                .DAT    E_FS16, E_FS17, E_FS18, E_FS19, E_FS20, E_FS21, E_FS22
                .DAT    E_FS23, E_FS24, E_FS25, E_FS26, E_FS27, E_FS28, E_FS29
                .DAT    E_FS30, E_FS31, E_FS32, E_FS33
FS_ERR0         .EQU    16
FS_ERRS         .EQU    18
E_FS16          .ASCII_B 'no FAT32 file system'
                .DAT    0
E_FS17          .ASCII_B 'FAT12, which is not supported'
E_FS18          .ASCII_B 'FAT16, which is not supported'
E_FS19          .ASCII_B 'exFAT, which is not supported'
E_FS20          .ASCII_B 'not a valid name'
                .DAT    0
E_FS21          .ASCII_B 'no such file'
                .DAT    0
E_FS22          .ASCII_B 'a directory, or a file used as one'
E_FS23          .ASCII_B 'too many open files'
E_FS24          .ASCII_B 'not an open file'
                .DAT    0
E_FS25          .ASCII_B 'no such mode'
                .DAT    0
E_FS26          .ASCII_B 'the FAT is damaged'
E_FS27          .ASCII_B 'no such slot'
                .DAT    0
E_FS28          .ASCII_B 'the card has changed'
                .DAT    0
E_FS30          .ASCII_B 'the card or the folder is full'
E_FS31          .ASCII_B 'the file is open'
                .DAT    0
E_FS32          .ASCII_B 'the file is read-only'
E_FS33          .ASCII_B 'the current folder is not on the card'
S_SDERR         .ASCII_B 'SD error '
S_INSLOT
                .ASCII_B ' in slot '
; The meanings of the errors 1 to SD_ERRS of SD_ERROR
SD_ERRORS
                .DAT    E_SD1, E_SD2, E_SD3, E_SD4, E_SD5, E_SD6, E_SD7, E_SD8
SD_ERRS         .EQU    8
E_SD1           .ASCII_B 'no card'
E_SD2           .ASCII_B 'the card is not ready'
E_SD3           .ASCII_B 'timeout, the card did not answer'
                .DAT    0
E_SD4           .ASCII_B 'CRC, the data from the card was corrupted'
E_SD5           .ASCII_B 'the card reported an error'
E_SD6           .ASCII_B 'the card is write-protected'
E_SD7           .ASCII_B 'the sector is after the last, '
E_SD8           .ASCII_B 'Init failed'
