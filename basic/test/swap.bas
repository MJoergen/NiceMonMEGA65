A = 5: A += 2: A -= 0.5: B% = 1: B% += 1.7: PRINT A; B%
DIM C(3), D%(2): C(1) = 2: C(1) += C(1) * 3: D%(2) -= 7: I = 1: C(I + 1) += 1: PRINT C(1); D%(2); C(2)
A$ = "AB": A$ += "CD" + "E": A$ += "": PRINT A$
A$ -= "X"
ZZ += 1
ZZ$ += "Q"
X = 1E308: X += 1E308
A += "X"
A$ += 1
B% += 1E10
LET A += 1: PRINT A
P = 1: Q = 2: SWAP P, Q: PRINT P; Q
R = 2.7: SWAP R, B%: PRINT R; B%
S$ = "ONE": T$ = "TWO": SWAP S$, T$: PRINT S$; " "; T$
SWAP P, S$
SWAP S$, P
SWAP P, NONE
SWAP NONE$, S$
SWAP P
SWAP P, Q,
DIM E$(2): E$(1) = "X" + "Y": SWAP E$(1), S$: PRINT E$(1); " "; S$
E$(2) = "": SWAP E$(1), E$(2): PRINT "["; E$(1); "]["; E$(2); "]"
SWAP D%(2), C(1): PRINT D%(2); C(1)
F = FRE(0): PRINT S$; " "; T$; " "; E$(2); " "; A$
10 HIMEM = 0x40400
20 DIM L$(3): FOR I = 0 TO 3: L$(I) = STR$(I): NEXT
30 FOR I = 1 TO 150: SWAP L$(I MOD 4), L$((I + 1) MOD 4): L$(I MOD 4) += "X": M$ = L$(0) + L$(1)
40 IF LEN(L$(I MOD 4)) > 20 THEN L$(I MOD 4) = LEFT$(L$(I MOD 4), 2)
50 NEXT: FOR I = 0 TO 3: PRINT L$(I); " ";: NEXT: PRINT
60 N = 0: N += 1: N -= 3: PRINT N
LIST
RUN
NEW
GETKEY K$, L$
GETKEY 5
GETKEY
GETKEY A$: GETKEY A: PRINT A$; A
Zz
10 N = 0: ON FRAME GOSUB 100
20 GETKEY K$: GETKEY K: PRINT "KEYS "; K$; K
30 GETKEY K$: PRINT "KEY "; K$: GOTO 30
100 N += 1: IF N = 5 THEN PRINT "FIVE FRAMES": HALT
110 RETURN
RUN
ABCONT
x