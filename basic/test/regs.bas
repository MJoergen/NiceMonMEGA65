10 REM VARIABLES IN REGISTERS, AS LINES AND COMPILED
20 DIM V%(9), W%(3), Q%(2, 3), F(3): TRAP 90
30 GOSUB 50: COMPILE PROCA, FNB, PROCC, FNE, FNF, PROCL, PROCD: GOSUB 50: VARS: END
50 FOR I = 0 TO 9: V%(I) = I * 2 - 3: NEXT: FOR I = 0 TO 3: W%(I) = 5 - I: F(I) = I / 2: NEXT: FOR I = 0 TO 2: Q%(I, 1) = I: NEXT
60 A% = 1: B% = 2: C% = 3: D% = 4: E% = 5: F% = 6: G% = 7: H% = 8: J% = 9: Z = 0: PROCA: GOSUB 80
65 FOR K = 1 TO 8: Z = FNB(K): PRINT Z;: GOSUB 80: NEXT: PROCL: GOSUB 80: PROCC: GOSUB 80: GRAPHIC 1: DOT 3, 5, 1: PROCD: GRAPHIC 0: GOSUB 80
70 FOR K = 1 TO 16: A% = 1: B% = 2: C% = 0: PRINT K; " "; FNE(K);: PRINT " "; FNF(K);: GOSUB 80: NEXT: RETURN
80 PRINT " "; A%; " "; B%; " "; C%; " "; D%; " "; E%; " "; F%; " "; G%; " "; H%; " "; J%; "/"; V%(0); V%(5); V%(9); W%(0); W%(3): RETURN
90 PRINT "E"; ER; " "; EL; " ";: RESUME NEXT
100 DEF PROCA: REM MORE THAN SEVEN, AND SWAPS
110 FOR I% = 0 TO 5: A% = B% + C%: B% = C% - D%: C% = D% XOR E%: D% = E% + F%: E% = F% - G%
120 F% = G% << 1: G% = H% AND 0xFFFF: H% = J% - A%: J% = MULH(A% << 20, B% << 20) + SAR(C%, 2) + ROR(D%, 3)
130 IF A% > B% THEN A% = B%: B% = A% + 1 ELSE A% = -C%
140 NEXT: ENDPROC
200 DEF FNB(K%): REM WHAT A CHECK TELLS ENDS WITH A CHANGE, AND OUTSIDE ITS IF
210 DO: A% = 3: D% = V%(A%): A% = A% + K%: D% = V%(A%): A% = 2: D% = W%(A%): D% = V%(A% + 7)
220 IF K% = 2 THEN B% = 12 ELSE B% = 2
230 IF K% = 3 THEN D% = V%(B%)
240 IF K% > 3 THEN D% = V%(B% + 1) ELSE D% = W%(B% - 1)
250 D% = V%(B%): C% = K% + 3: IF C% < 9 THEN
260 D% = V%(C%)
270 ELSE
280 D% = W%(C% - 8)
290 ENDIF: D% = V%(C%): D% = W%(C% - 6)
300 FOR E% = 1 TO 3: D% = V%(C%): C% += 1: D% = V%(C%): NEXT: D% = V%(C% - 1)
310 LOOP UNTIL 1
320 = A% + D%
400 DEF PROCL: REM LOCAL BEFORE A LOOP
410 A% = A% + B%: LOCAL B%, C%, F%: FOR I% = 1 TO 3: A% = A% + I%: B% = I% * 2: C% = V%(B%) + A%: A% = A% + C%: F% = V%(B%): NEXT: D% = V%(I% + 1)
420 ENDPROC
500 DEF PROCC: REM A LIMIT AND A STEP OF VARIABLES, AND A PRODUCT OF PRODUCTS
510 C% = -2: FOR I% = A% + 20 TO B% STEP C%: D% = D% + MULH(MULH(I% << 20, 0x12345678), MULH(D% << 9, I% << 22)) - I%: NEXT
520 FOR I% = 0x7FFFFFFD TO 0x7FFFFFFE: E% = I%: NEXT: DO WHILE G% < 30: G% = G% + 3: IF G% > 20 THEN EXIT
530 LOOP: H% = I% - 0x7FFFFFF0: ENDPROC
600 DEF FNE(K%): REM ERRORS, EACH IN ITS LINE
610 FOR I% = 1 TO 3: C% = C% + I%
620 IF K% = 1 THEN A% = V%(C% + 8)
630 IF K% = 2 THEN A% = C% + 0x7FFFFFFF
640 IF K% = 3 THEN A% = C% DIV (I% - 2)
650 IF K% = 4 THEN A% = C% << (I% - 3)
660 IF K% = 5 THEN A% = NONE%
670 IF K% = 6 THEN A% = NOTDIM(I%)
680 IF K% = 7 THEN A% = F(I% + 2)
690 IF K% = 8 THEN A% = Q%(I%, 1)
700 IF K% = 9 THEN A% = C% * 1E9
710 IF K% = 10 THEN A% = V%(0x7FFFFFFF + I%)
720 IF K% = 11 THEN A% = V%(I%, 1)
730 IF K% = 12 THEN A% = V%(I% * 1E9)
740 IF K% = 13 THEN A% = SQR(1 - I%)
750 IF K% = 14 THEN FOR J% = 1 TO 2: B% = B% + J%: V%(J% + B%) = B%: NEXT J%
760 B% = B% + I%: NEXT
770 = A%
800 DEF FNF(K%): REM ERRORS OF ROUTINES, AND AT THE END
810 FOR I% = 1 TO 2: B% = B% + 1: C% = SCRCHR(0, 0) * 0 + I%
820 IF K% = 1 THEN A% = SCRCHR(99, I%)
830 IF K% = 2 THEN A% = RND(0) * 0 + B% DIV (I% - 2)
840 IF K% = 3 THEN FOR J% = 0x7FFFFFFE TO 0x7FFFFFFF: A% = J% - B%: NEXT J%
850 IF K% = 4 THEN A% = RDOT(I%, 999)
860 NEXT: = A% + B%
900 DEF PROCD: REM RDOT USES REGISTERS OF ITS OWN
910 FOR I% = 0 TO 4: A% = A% + RDOT(I%, 5) + I%: B% = B% + A%: NEXT: ENDPROC
RUN
