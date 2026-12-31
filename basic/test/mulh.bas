? MULH(0x7FFFFFFF, 0x7FFFFFFF); MULH(-1, 1); MULH(-1, -1); MULH(0x80000000, 0x80000000); MULH(0x80000000, 1); MULH(1518500250, -100000); MULH(65536.9, -65536.9)
? SAR(-16, 2); SAR(16, 2); SAR(-1, 31); SAR(-5, 1); SAR(0x80000000, 31); SAR(0x80000000, 32); SAR(-7, 0); SAR(7, 100); SAR(-9.9, 1.9)
? MULH(2147483648, 1)
? MULH(1, 1E10)
? SAR(1E10, 1)
? SAR(1, -1)
? SAR(1)
? MULH(1, 2, 3)
? MULH("A", 1)
MULH = 1
SAR% = 1
10 X = SAR(MULH(A%, B%), 2) + 1
LIST
NEW
10 REM WHAT PASSES A WORD ON THE WAY, COUNTS BY A VARIABLE, AND THE ERRORS, BOTH WAYS
20 DIM W%(3), Q%(3, 1): FOR J = 0 TO 1: FOR M = 1 TO 17: A% = 0x7FFFFFFF: B% = -9: C% = 3: D% = 0x80000000: W%(1) = 77: W%(2) = 2: Q%(2, 1) = -100: TRAP 60
30 PRINT FNA(M); " "; A%; " "; B%
40 NEXT: IF J = 0 THEN COMPILE FNA
50 NEXT: END
60 PRINT ERR$(ER); EL: RESUME 40
100 DEF FNA(M%): FOR I% = 1 TO 2
110 IF M% = 1 THEN A% = A% + C% - 10: B% = D% - C% + 5 AND 0xFF
120 IF M% = 2 THEN A% = W%(1) - (A% + W%(2) - A%) + Q%(2, 1): B% = -D% - 1
130 IF M% = 3 THEN A% = SAR(D%, C%) + (D% >> C%) + (B% << C%): B% = SAR(B%, 1)
140 IF M% = 4 THEN A% = MULH(A%, B%) - MULH(D%, A% - C% + W%(2)) << 1
150 IF M% = 5 THEN A% = SAR(1, 32) + SAR(-1, 32) + (1 << C% + 29) + (1 << C% + 28 >> C%)
160 IF M% = 6 THEN A% = W%(A% + 1 - A%) + W%(A% + C% - A% - 1)
170 IF M% = 7 THEN A% = A% + C% + 1
180 IF M% = 8 THEN A% = A% - (B% - 1) + 0
190 IF M% = 9 THEN A% = 1 << B%
200 IF M% = 10 THEN A% = SAR(C%, B%)
210 IF M% = 11 THEN A% = (1 >> B%) + W%(4)
220 IF M% = 12 THEN A% = (A% + C% - 1) + W%(4)
230 IF M% = 13 THEN A% = (A% + C% - 1) + N%
240 IF M% = 14 THEN A% = (A% + 1 + 0) AND W%(-1)
250 IF M% = 15 THEN B% = 0: FOR K% = A% - 2 TO A% + C% - 1 - 0: B% += 1: NEXT
260 IF M% = 16 THEN B% = 0: FOR K% = D% + 1 TO D% - C% - 1 STEP -1: B% += 1: NEXT
270 IF M% = 17 THEN B% = 0: FOR K% = 5 TO A% + C% - A% + 4: B% += K%: NEXT
280 NEXT: = A% XOR B%
RUN
NEW
10 REM A LOOP OF AN MP3 DECODER, AS LINES AND COMPILED
20 DIM G%(63): T = TI: PROCB: T = TI - T: S = G%(9): COMPILE PROCB: FOR I = 0 TO 63: G%(I) = 0: NEXT
30 U = TI: PROCB: U = TI - U: PRINT S; G%(9); " "; T > 12 * U: END
100 DEF PROCB: FOR X% = 0 TO 62 STEP 2
110 U% = X% << 20: D% = 0x12345678 - U%
120 G%(X%) = (MULH(U%, 0x6DC2540D) - MULH(D%, 0x41DAFF40)) << 1
130 G%(X% + 1) = SAR((MULH(U%, 0x41DAFF40) + MULH(D%, 0x6DC2540D)) << 1, X% AND 7)
140 NEXT: ENDPROC
RUN
