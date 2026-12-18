; random_fill on a board (doc/TLS.md, stage 1, step 6): fills RB_WORDS
; words at RB_BUF, then runs into rb.done, where random_board.py's
; breakpoint pauses the core while it reads them, and fills them again,
; for ever. random_board.py joins nice_cpu's start_mon.nasm before it,
; and the monitor's mon.nasm and nice_cpu's lib.nasm and muldiv_mpu.nasm
; after it.

RB_BUF          .EQU    0x41000         ; 64K words, below the TLS area
RB_WORDS        .EQU    0x10000

_main
rb.fill         MOVE    R1, RB_BUF
                MOVE    R2, RB_WORDS
                CALL    RANDOM_FILL
rb.done         NOP
                JMPR    rb.fill
