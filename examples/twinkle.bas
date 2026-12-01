10 REM TWINKLE, TWINKLE, LITTLE STAR, ON TWO VOICES
20 REM VOICE 1, THE TUNE, ON THE PIANO; VOICE 2, THE BASS, ON THE GUITAR
30 TEMPO 12
40 PLAY "T0 U15 O4", "T5 U11 O3"
50 FOR L = 1 TO 6
60 READ T$, M$, B$
70 PRINT T$
80 PLAY M$, B$
90 DO WHILE RPLAY(1) OR RPLAY(2): LOOP
100 NEXT
110 END
200 DATA "Twinkle, twinkle, little star,", "Q C C G G A A H G M", "H C E F C M"
210 DATA "How I wonder what you are!", "Q F F E E D D H C M", "H F C O2 G O3 C M"
220 DATA "Up above the world so high,", "Q G G F F E E H D M", "H C F C O2 G O3 M"
230 DATA "Like a diamond in the sky.", "Q G G F F E E H D M", "H C F C O2 G O3 M"
240 DATA "Twinkle, twinkle, little star,", "Q C C G G A A H G M", "H C E F C M"
250 DATA "How I wonder what you are!", "Q F F E E D D H C M", "H F C O2 G O3 C M"
