; The entry of MANDELC.BIN, in front of the code that nicewasm translates
; from mandelc.c (Makefile). mandelc.bas calls USR(0xB000, ...), so the
; file starts at 0xB000 with a jump to the function, _mandel, which is a
; C function of nice_cpu's ABI.md: it takes R1 to R3, returns R1, and
; keeps R7 to R13, as USR requires.
;
; The translated code is a program's module, as nicewasm's --library
; takes no floats, but it has no start-up code: BASIC is the program, and
; the function uses no memory of the module, so nothing needs to start.
; Its code names the FPU's registers, and its check of the FPU, which
; only the start-up code calls, names the trap vector, so both are here.
; The routine needs the FPU, which every board and niceemu have.

                .ORG    0xB000
                JMP     _mandel                 ; 0xB000, which USR calls

__fpu.x_lo      .EQU    0xFFFFFF88
__fpu.x_hi      .EQU    0xFFFFFF89
__fpu.x_w       .EQU    0xFFFFFF8B
__fpu.cmd       .EQU    0xFFFFFF8C

___wasm_trap_vector
                .DAT    ___wasm_trap            ; never used: no trap is called
___wasm_trap    HALT
