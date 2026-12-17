; The program of the ROM in the tests: it prints a greeting and halts, like
; hello.nasm of nice_cpu. Its stack is at the top of the memory, as the
; runtime's is (start.nasm), which is RAM. hello.nasm's stack at 0x1000 is
; in the ROM on the board, where a push is dropped and the return address
; reads back as 0, so that program restarts forever.
;
; The ROM of tb_nicemon has 2K words, so BASIC's part, which takes the
; core's writes until the lock (issue #153), is 0x300-0x7FF. PUTS runs
; from there, so a fetch from it, which does not close the lock, comes
; first. Then the program adds 1 to the word at 0x7FF, and reads it back
; right behind the write, to RESULT; writes word 0 back to itself, which
; closes the lock; and adds 1 to the word at 0x7FE, which is dropped, and
; reads it back to RESULT+1. At the first start the ROM has 0 and
; 0x5A5A0000 there, and RESULT and RESULT+1 get 1 and 0x5A5A0000; at any
; later start the lock is closed, so they get 1 and 0x5A5A0000 again.
;
; Each write to the ROM also wrote the RAM under it, which is a
; program's on a board (issue #238), and which the program shows next: it
; copies UNDER to COPY, 0x780, in the RAM under BASIC's part, as the ROM's
; lock is closed, and reads the RAM under 0x7FE to RESULT+2, where the
; write after the lock went, 0x5A5A0001 at the first start. While the ROM
; is shown, the RAM under it is at the RAM's 4K words plus its address
; (issue #210), so the program reads it there, and calls the copy there:
; the fetch reads the RAM. The copy writes 0x77 to RESULT+3, 0x1234 to
; word 0x10, which writes the RAM under it, reads that back from the RAM's
; 4K words plus 0x10 to RESULT+4, and reads the ROM's word 0x10 to
; RESULT+5.
SP              .EQU    R13
CONSOLE         .EQU    0xFFFFFF00
RESULT          .EQU    0x900           ; in the RAM above the ROM
COPY            .EQU    0x780           ; UNDER's copy, in the RAM under BASIC's part
RAM_WORDS       .EQU    0x1000          ; the RAM of the testbenches, which repeats

                MOVE    SP, 0xFFFFFF00  ; the stack, at the top of the memory
                MOVE    R1, TEXT        ; the argument: the string's address
                CALL    PUTS            ; push the return address and jump
                MOVE    @CONSOLE, 10    ; a newline
                MOVE    R2, @0x7FF      ; BASIC's part takes the write
                ADD     R2, R2, 1
                MOVE    @0x7FF, R2
                MOVE    @RESULT, @0x7FF
                MOVE    @0, @0          ; the lock
                MOVE    R2, @0x7FE      ; the write is dropped
                ADD     R2, R2, 1
                MOVE    @0x7FE, R2
                MOVE    @RESULT+1, @0x7FE
                MOVE    R1, UNDER       ; the copy, into the RAM under the ROM,
                MOVE    R2, COPY        ; as the ROM's lock is closed
:
                MOVE    @R2++, @R1++
                CMP     R1, UNDER_END
        ?!Z     JMP     :-
                MOVE    @RESULT+2, @RAM_WORDS+0x7FE  ; the RAM under 0x7FE
                CALL    RAM_WORDS+COPY  ; the copy, from the RAM under the ROM
                HALT

; UNDER, which runs as its copy at COPY, from the RAM: it has no jump
UNDER
                MOVE    @RESULT+3, 0x77
                MOVE    @0x10, 0x1234   ; the RAM under the ROM's word 0x10
                MOVE    @RESULT+4, @RAM_WORDS+0x10
                MOVE    @RESULT+5, @0x10  ; the ROM's word
                RET
UNDER_END

TEXT            .ASCII_L 'Hello from the ROM!'

; PUTS prints the string at R1. The string ends with a 0 word.
                .ORG    0x300
PUTS            MOVE[M] R2, @R1++       ; next character, and set Z if it is 0
        ?Z      RET                     ; at the end: return
                MOVE    @CONSOLE, R2    ; print the character
                JMP     PUTS            ; and loop

                .ORG    0x7FE
                .DAT    0x5A5A0000, 0
