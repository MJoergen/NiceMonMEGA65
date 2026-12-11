PRINT "["; STRING$(5, "-"); "]["; STRING$(3, "AB"); "]["; STRING$(0, "X"); "]["; STRING$(4, ""); "]"; LEN(STRING$(85, "ABC"))
PRINT STRING$(256, "A")
PRINT STRING$(128, "AB")
PRINT STRING$(-1, "A")
PRINT STRING$("A", 2)
A$ = UPPER$("Hi, z" + CHR$(224) + CHR$(247) + CHR$(254) + CHR$(255))
FOR I = 1 TO LEN(A$): PRINT ASC(MID$(A$, I, 1)); " ";: NEXT: PRINT
A$ = LOWER$("Hi, Z" + CHR$(192) + CHR$(215) + CHR$(222) + CHR$(223))
FOR I = 1 TO LEN(A$): PRINT ASC(MID$(A$, I, 1)); " ";: NEXT: PRINT
PRINT "["; UPPER$(""); LOWER$(""); "]"; UPPER$("connect4") = "CONNECT4"
PRINT "["; TRIM$(CHR$(9) + "  hi there " + CHR$(13) + CHR$(10)); "]["; TRIM$("   "); "]["; TRIM$(""); "]["; TRIM$("x"); "]"
PRINT "["; STR$(7, 3); "]["; STR$(3.14159, 8, 2); "]["; STR$(2, 0, 2); "]["; STR$(-0.001, 0, 2); "]["; STR$(12345, 3); "]"
PRINT STR$(9.996, 0, 2), STR$(0.006, 0, 2), STR$(0.004, 0, 2), STR$(-2.5, 5, 0), STR$(0.95, 0, 1)
PRINT STR$(0.5, 0, 0), STR$(0.51, 0, 0), STR$(1.5, 0, 0), STR$(0, 0, 3), STR$(-0.0049, 0, 2)
PRINT STR$(1E20, 0, 2), STR$(123.456, 0, 12), STR$(0.000123, 0, 6), STR$(-1234.5678, 12, 3)
PRINT LEN(STR$(1, 255)), STR$(1, 0, 14), STR$(1E-300, 0, 15)
PRINT STR$(1, 256)
PRINT STR$(1, 0, 16)
PRINT STR$(1, -1)
PRINT STR$(1, 2, 3, 4)
10 A$ = UPPER$(LOWER$(TRIM$(STRING$(2, " x ")))) + STR$(1, 2, 3) + STR$(PI, 9)
LIST
RUN
PRINT "["; A$; "]"
NEW
10 HIMEM = 0x8400
20 C$ = ""
30 FOR I = 1 TO 300
40 C$ = UPPER$(LOWER$(STRING$(I MOD 9, "aB") + C$))
50 C$ = TRIM$(RIGHT$(C$, 99) + "  ")
60 NEXT
70 PRINT LEN(C$); " "; LEFT$(C$, 12); FRE(0) < 1024
RUN
STRING$ = "A"
TRIM = 1: UPPER = 2: LOWER = 3: PRINT TRIM + UPPER + LOWER
HALT
