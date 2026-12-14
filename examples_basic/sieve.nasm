; SIEVE.BIN: the sieve of Eratosthenes, as BYTE's benchmark has it, in
; machine code that a BASIC program calls with USR, beside it in the
; RAM (sieve.bas, and basic/README.md, "Machine code beside a program").
;
; The program sets HIMEM = 0x1B000, so that BASIC keeps below 0x1B000, and
; loads this file, all of whose words are at 0x1B000 or above, so the
; program goes on after the LOAD. 0x1B000 to 0x1DBFF is the room between
; that HIMEM and the stack's room on both boards, the MEGA65 and the
; Nexys4DDR, whose RAM is at 0x10000 again (issue #212). The program
; calls USR(0x1B000, SIZE), which passes the size in R1, and gives the
; number of primes, which the routine returns in R1.
;
; The flags are a word each, from FLAGS. Flag i stands for the odd
; number i + i + 3, and the sieve counts the primes among them, 1899 for
; the size 8190, as BYTE's benchmark does. A size above MAX_SIZE, whose
; flags would reach the stack, is not sieved, and the count is -1.
;
; It is a C function of nice_cpu's ABI.md, int sieve(int size): it
; returns with RET, and keeps R7 to R13, as BASIC's own registers are
; there. Uses R1-R6: R1 the size and then the count, R2 the flag that
; is struck out, R3 the flag of the number that is tested, R4 the last
; flag, and R6 the prime.

FLAGS           .EQU    0x1B100         ; the flags, up to 0x1DBFF
MAX_SIZE        .EQU    0x1DBFF-FLAGS   ; 11007

                .ORG    0x1B000
sieve                                   ; 0x1B000, which USR calls
                MOVE    R4, R1          ; the size
                MOVE    R1, -1          ; the count of a size too big
                CMP     R4, MAX_SIZE+1
        ?!C     RET                     ; too big
                ADD     R4, R4, FLAGS   ; the last flag
                MOVE    R3, FLAGS
:               ONE     @R3++           ; every flag set
                CMP     R4, R3
        ?!C     JMP     :-
                CLR     R1
                MOVE    R3, FLAGS
sv_test
                TST     @R3
        ?Z      JMP     sv_next         ; struck out: not a prime
                ADD     R1, R1, 1
                SUB     R6, R3, FLAGS
                ADD     R6, R6, R6
                ADD     R6, R6, 3       ; the prime, i + i + 3
                ADD     R2, R3, R6
sv_strike
                CMP     R4, R2
        ?C      JMP     sv_next         ; past the last flag
                CLR     @R2             ; a multiple of the prime
                ADD     R2, R2, R6
                JMP     sv_strike
sv_next
                ADD     R3, R3, 1
                CMP     R4, R3
        ?!C     JMP     sv_test
                RET                     ; the count in R1
