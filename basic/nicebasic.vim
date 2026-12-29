" Vim syntax file
" Language:    The BASIC of NiceMonMEGA65 (.bas), see basic/README.md
" Install:     copy to ~/.vim/syntax/nicebasic.vim, and add to ~/.vimrc,
"              after any "filetype on":
"                autocmd BufRead,BufNewFile *.bas,*.BAS set filetype=nicebasic
"              (Vim's own filetype detection takes *.bas for other BASICs.)
"
" The keywords are those of OPS in basic.nasm, and each is here once. The
" parts of a line are those that LIST shows in colors of their own.

if exists("b:current_syntax")
  finish
endif

" Keywords and names ignore case.
syn case ignore
" A name is letters and digits, and a $ after it belongs to it, so TIME$
" is a keyword, and PRINT$ is none. An _ is in no name.
syn iskeyword 48-57,65-90,97-122,$

" Names: variables, and the functions and procedures of DEF. A keyword
" wins over them.
syn match nicebasicVariable "\<\a[A-Za-z0-9]*[$%]\="
syn match nicebasicUser     "\<\(FN\|PROC\)[A-Za-z0-9]\+\$\="

" Numbers, and the line number at the start of a line
syn match nicebasicNumber   "\<\d\+\(\.\d*\)\=\(E[-+]\=\d\+\)\="
syn match nicebasicNumber   "\.\d\+\(E[-+]\=\d\+\)\="
syn match nicebasicNumber   "\<0x\x\+\>"
syn match nicebasicNumber   "\<0b[01]\+\>"
syn match nicebasicLine     "^\s*\d\+"

" The statements, with the words that belong to them
syn keyword nicebasicStatement SYS LOAD SAVE BSAVE DELETE DIR CD IP DHCP MAC
syn keyword nicebasicStatement TIME NTP BAUD DUMP DIS CLS VER HELP HALT POKE
syn keyword nicebasicStatement NEW CLR END STOP CONT RETURN PRINT LET RUN LIST
syn keyword nicebasicStatement LISTO GOTO GOSUB INPUT GET GETKEY DIM HIMEM AUTO
syn keyword nicebasicStatement RENUMBER READ RESTORE DEF ON OFF ENDPROC LOCAL
syn keyword nicebasicStatement SLEEP FOREGROUND BACKGROUND CURSOR RCURSOR TRAP
syn keyword nicebasicStatement RESUME SWAP FIND CHANGE COMPILE
syn keyword nicebasicStatement TRACE VARS WHERE BREAK PROFILE
syn keyword nicebasicStatement OPM SOUND VOL ENVELOPE INSTRUMENT PLAY TEMPO
syn keyword nicebasicStatement SAMPLE
syn keyword nicebasicStatement DOPEN DCLOSE LINE SEEK BPUT APPEND
syn keyword nicebasicStatement SPRITE MOVSPR SPRCOLOR SPRDEF SPRCHAR
syn keyword nicebasicStatement CHAR SCROLL WINDOW GRAPHIC DOT PALETTE
syn keyword nicebasicStatement UDP TCP OPEN SEND CLOSE LISTEN TLS SSH
syn match   nicebasicStatement "?"

syn keyword nicebasicConditional IF THEN ELSE ENDIF
syn keyword nicebasicRepeat      FOR TO STEP NEXT DO LOOP WHILE UNTIL EXIT
syn keyword nicebasicOperator    AND OR XOR NOT DIV MOD

" The functions, and the values without parentheses
syn keyword nicebasicFunction ABS SGN INT FRAC SQR PEEK SIN COS TAN ASIN ACOS
syn keyword nicebasicFunction ATAN ATAN2 HYPOT LOG LOG2 LOG10 EXP RND PI MIN MAX
syn keyword nicebasicFunction WADD ROR FRE USR POINTER TAB SPC
syn keyword nicebasicFunction LEN ASC VAL INSTR RINSTR CHR$ STR$ HEX$ BIN$
syn keyword nicebasicFunction LEFT$ MID$ RIGHT$ STRING$ UPPER$ LOWER$ TRIM$
syn keyword nicebasicFunction PACK UNPACK$ TIME$ TI ER EL ERR$ DS DS$
syn keyword nicebasicFunction BGET EOF LOF DIR$ HTTP$ URL$ IP$ MAC$
syn keyword nicebasicFunction UDP$ UDPIP$ UDPPORT TCP$ TCPIP$ TCPSTATE TCPUSER$
syn keyword nicebasicFunction TCPCOLS TCPROWS SSHKEY$
syn keyword nicebasicFunction RPLAY RSAMPLE KEY FRAME FRAMELINE SCRCHR SCRCOL
syn keyword nicebasicFunction RDOT

" A string without its closing quote ends with the line.
syn region nicebasicString start=+"+ end=+"+ end=+$+ oneline

" DATA's items, up to the end of the line or a colon that is not in quotes
syn keyword nicebasicStatement DATA nextgroup=nicebasicData
syn match   nicebasicData  +\([^":]\|"[^"]*\("\|$\)\)\++ contained

" REM and the rest of the line. A section of LISTO 4 starts with a line
" whose REM has 1 to 4 hashtags after it, and a blank or the end after them.
syn match nicebasicComment "\<REM\>.*$" contains=nicebasicTodo
syn match nicebasicSection "\(^\s*\d\+\s*\)\@<=REM\s*#\{1,4}\(\s.*\)\=$"
syn keyword nicebasicTodo  TODO FIXME XXX contained

hi def link nicebasicVariable    Identifier
hi def link nicebasicUser        Function
hi def link nicebasicNumber      Number
hi def link nicebasicLine        LineNr
hi def link nicebasicStatement   Statement
hi def link nicebasicConditional Conditional
hi def link nicebasicRepeat      Repeat
hi def link nicebasicOperator    Operator
hi def link nicebasicFunction    Type
hi def link nicebasicString      String
hi def link nicebasicData        String
hi def link nicebasicComment     Comment
hi def link nicebasicSection     Title
hi def link nicebasicTodo        Todo

let b:current_syntax = "nicebasic"
