; The words that test/dis.py disassembles with the monitor's u, at 0x40000,
; to compare its rows with nicedis.py's text, and its rows of
; pseudo-instructions with niceasm. It is never run. It has every ALU and
; SHIFT opcode, every operand mode in each field, every condition, the
; modifiers, the control instructions, the reserved control words, unused
; fields that are not R0, the pairs that are CALL and RET and those that
; are not, the words of the other pseudo-instructions, NOP, JMP, PUSH,
; POP, CLR, TST, and CMP, and those that are not, and the quick
; instructions of nice_cpu's ISA.md §5.4. They are written as
; instructions, as the words are what u is tested on. An [L] keeps the
; long form of an instruction where niceasm would write a quick one.

                .ORG    0x40000
; The ALU opcodes
target          MOVE    R1, R2
                SUB     R3, R4, R5
                MDBL    R6, R7, R8
                ADD     R9, R10, R11
                DBL     R12, R13
                DEC     R14, R15
                NOT     R0, R1
                NOR     R1, R2, R3
                IAND    R1, R2, R3
                NAND    R1, R2, R3
                XOR     R1, R2, R3
                IOR     R1, R2, R3
                XNOR    R1, R2, R3
                AND     R1, R2, R3
                ONE     R1
                OR      R1, R2, R3
; The SHIFT opcodes, with the aliases, and counts in each mode
                SHL[L]  R1, R2, 1
                0<1     R1, R2, R3
                0<C     R1, R2, R3
                C<0     R1, R2, R3
                C<1     R1, R2, R3
                C<C     R1, R2, R3
                ROL[L]  R1, R2, 0x1F
                BPL     R1, R2, R3
                SHR[L]  R1, R2, 31
                1>0     R1, R2, @R3
                C>0     R1, R2, --R3
                0>C     R1, R2, R3++
                1>C     R1, R2, @--R3
                C>C     R1, R2, @R3++
                ROR     R1, R2, 4[R3]
                BPR     R1, R2, @4[R3]
; The modes of dest
                MOVE    R1, R2
                MOVE    R1--, R2
                MOVE    R1++, R2
                MOVE    0x10[R1], R2
                MOVE    @R1, R2
                MOVE    @--R1, R2
                MOVE    @R1++, R2
                MOVE[L] @0x10[R1], R2
                MOVE[L] @0x0, R2
; The modes of s0, with the constants in hex without leading zeros
                MOVE    R1, R2
                MOVE    R1, --R2
                MOVE    R1, R2++
                MOVE    R1, 0x12345678[R2]
                MOVE    R1, @R2
                MOVE    R1, @--R2
                MOVE    R1, @R2++
                MOVE    R1, @0xABCDEF[R2]
                MOVE[L] R1, 0
                MOVE[L] R1, 0xFFFFFFFF
; The modes of s1, and the registers R10 to R15
                ADD     R10, R11, R12
                ADD     R13, R14, --R15
                ADD     R1, R2, R3++
                ADD     R1, R2, 0x100[R13]
                ADD     R1, R2, @R14
                ADD     R1, R2, @--R13
                ADD     R1, R2, @R15++
                ADD     R1, R2, @0x7FFF[R12]
; Four words: constants for dest, s0, and s1
                ADD     @0x100[R1], 0x12345678[R2], @0xABC
                SUB     @0xFFFFFF00, @0xFFFFFF01, 3
; The conditions
        ?1      MOVE    R1, R2
        ?X      MOVE    R1, R2
        ?C      MOVE    R1, R2
        ?Z      MOVE    R1, R2
        ?N      MOVE    R1, R2
        ?V      MOVE    R1, R2
        ?F0     MOVE    R1, R2
        ?F1     MOVE    R1, R2
        ?!1     MOVE    R1, R2
        ?!X     MOVE    R1, R2
        ?!C     MOVE    R1, R2
        ?!Z     MOVE    R1, R2
        ?!N     MOVE    R1, R2
        ?!V     MOVE    R1, R2
        ?!F0    MOVE    R1, R2
        ?!F1    MOVE    R1, R2
; The modifiers
                ADD[C]  R1, R2, R3
                SUB[ML] R0, R1, 0x20
                ADD[CM] R1, R2, R3
        ?!C     SUB[CM] R1, R2, R3
                SHL[ML] R1, R2, 1
                MOVE[M] R0, @R1
; The control instructions: HALT, and JMP, JMPR, and CALL of one word,
; forward, back, to themselves, and as far as they reach both ways
                HALT
                JMP     target
        ?Z      JMPR    target
        ?!F0    CALL    target
:               JMP     :-
                CALL    :+
:               JMPR    :-
                .DAT    0x0C8FFFFF, 0x0CB00000
        ?F1     HALT
; The reserved control words: the former RTI, INT, and WAIT, a command
; past CALL, a bit of 20..0 of HALT, and command 31 with a condition
                .DAT    0x0C200000
                .DAT    0x0C400003
                .DAT    0x0C600000
                .DAT    0x0CE00000
                .DAT    0x0C000100
                .DAT    0x0C000005
                .DAT    0x8FE00000
; The unused fields that are not R0: s1 of MOVE, with and without a
; constant, s1 of DEC, s0 and s1 of ONE, and s1 of NOT after a constant of
; dest
                .DAT    0x00000001
                .DAT    0x00000030, 5
                .DAT    0x00A00053
                .DAT    0x01C04082
                .DAT    0x00DFC030, 0x10, 0x20
; CALL and RET, in the long form; a target that is a constant alone is
; no CALL, as CALL then means the one-word form
                ADD     @--R13, 2, R15
                MOVE    R15, 0x12345678[R1]
        ?Z      ADD     @--R13, 2, R15
        ?Z      MOVE    R15, target
        ?!N     CALL    R7
                CALL    @R7
                CALL    @0x10[R3]
                CALL    0x12345678[R1]
                RET
        ?C      RET
        ?!1     RET
; Pairs that are no CALL: a constant alone, above; another condition; ADD with [M], with [C]; an n
; that is not the words of the MOVE, both ways; a MOVE with [M], one to
; R14, and one with s1 not R0, which is a .DAT
        ?Z      ADD     @--R13, 2, R15
        ?!Z     MOVE    R15, target
                ADD[M]  @--R13, 2, R15
                MOVE    R15, target
                ADD[C]  @--R13, 2, R15
                MOVE    R15, target
                ADD     @--R13, 1, R15
                MOVE    R15, 0x8123
                ADD     @--R13, 2, R15
                MOVE    R15, R7
                ADD     @--R13, 2, R15
                MOVE[M] R15, target
                ADD     @--R13, 2, R15
                MOVE    R14, target
                ADD     @--R13, 2, R15
                .DAT    0x0003D801, target
; Words that are no RET: MOVE with [M], and with s0 @R12++
                MOVE[M] R15, @R13++
                MOVE    R15, @R12++
; The other pseudo-instructions, with a register, a constant, a memory
; operand, and a condition each
                MOVE    R0, R0          ; NOP, the word 0
        ?Z      MOVE    R0, R0
                MOVE    R15, R3         ; JMP
                MOVE    R15, @R3++
                MOVE    R15, @0x10[R3]
        ?!C     MOVE    R15, 0x8000     ; no JMP: a constant alone
                MOVE    @--R13, R1      ; PUSH
                MOVE    @--R13, 0x12345678
                MOVE    @--R13, @0x10[R3]
        ?N      MOVE    @--R13, @R2
                MOVE    R1, @R13++      ; POP
                MOVE    @R2++, @R13++
                MOVE    @0x10[R3], @R13++
        ?!V     MOVE    @R2, @R13++
                MOVE    R1, R0          ; CLR
                MOVE    @R2++, R0
                MOVE[L] @0x10[R3], R0
        ?X      MOVE    R1--, R0
                MOVE[M] R0, R1          ; TST
                MOVE[M] R0, 0x12345678
                MOVE[M] R0, @0x10[R3]
        ?!Z     MOVE[M] R0, @--R2
                SUB[M]  R0, R1, R2      ; CMP
                SUB[ML] R0, R1, 0x20
                SUB[M]  R0, 0x12345678, @0x10[R3]
        ?C      SUB[M]  R0, @R1++, @R2
; The words of two forms, which are the first in the order of the README:
; NOP, not CLR R0; RET, not POP R15 or JMP @R13++; JMP R0, not CLR R15;
; PUSH R0, not CLR @--R13; and PUSH @R13++, not POP @--R13
                MOVE    R0, R0
                MOVE    R15, @R13++
                MOVE    R15, R0
                MOVE    @--R13, R0
                MOVE    @--R13, @R13++
; Near-misses, which stay instructions: [C], [M], and [CM] on the MOVE and
; SUB of each; TST and CMP with a dest that is not R0; and unused fields
; that are not R0, which are a .DAT
                MOVE[C] R15, R1
                MOVE[M] R15, R1
                MOVE[C] @--R13, R1
                MOVE[M] R1, @R13++
                MOVE[CM] R1, R0
                MOVE[C] R0, R0
                MOVE[C] R0, R1
                MOVE[CM] R0, R1
                SUB[C]  R0, R1, R2
                SUB[CM] R0, R1, R2
                SUB     R0, R1, R2
                MOVE[M] R1, R2
                MOVE[M] @R0, R2
                SUB[M]  R1, R2, R3
                SUB[M]  @R0, R2, R3
                .DAT    0x0003C001      ; MOVE R15, R0 with s1 R1
                .DAT    0x00174081      ; MOVE @--R13, R1 with s1 R1
                .DAT    0x00003681      ; MOVE R0, @R13++ with s1 R1
                .DAT    0x00004002      ; MOVE R1, R0 with s1 R2
                .DAT    0x00000003      ; MOVE R0, R0 with s1 R3
                .DAT    0x02000101      ; MOVE[M] R0, R2 with s1 R1
; The quick instructions, each command, with the least and the greatest
; constant of its field, and a condition; those that are the
; pseudo-instructions CMP, CLR, and TST; and the long forms of those,
; which are plain instructions where they have a quick form, and
; pseudo-instructions where the constant is out of its range
                MOVE    R1, 5
                MOVE    R14, -65536
        ?N      MOVE    R0, 65535
                CMP     R1, 0x20
                CMP     R15, -1
                MOVE    @0xFFFF, R2
                MOVE    @-1, R15
                CLR     @0x10
                MOVE    R1, @0x20
                MOVE[M] R2, @-0x10000
                TST     @0x30
                AND[M]  R0, R1, 0x80
                ADD     R1, R2, -4096
                SUB     R3, R4, 1
                ADD     R1, R15, 4095
                AND     R1, R2, 0xFF
                MOVE    @0x10[R1], R2
                CLR     @-4096[R3]
                MOVE    R1, @7[R13]
                SHL     R1, R2, 4
        ?!N     ROR[M]  R3, R4, 255
                C>C     R1, R2, 0
                SUB[ML] R0, R1, 0x20
                MOVE[L] @0x10, R0
                MOVE[ML] R0, @0x30
                MOVE[L] @4095[R3], R0
                CMP     R1, -65537
                CMP     R1, 0x10000
                CLR     @0x1000[R3]
                CLR     @0x10000
                TST     @-65537
; Long forms with constants just out of the range of a quick form
                MOVE    R1, 0x10000
                ADD     R1, R2, 4096
                SHL     R1, R2, 256
; The quick words that niceasm writes otherwise, which are a .DAT: Rx
; R15 where it is the dest, of MOVE, of the loads, of ADD, of AND, and of
; a shift, and Ry R0; and the reserved commands 14, 15, and 21
                .DAT    0x3D1E0005      ; ?Z MOVE R15, 5
                .DAT    0x0D7E0020      ; MOVE R15, @0x20
                .DAT    0x0D9E0001      ; MOVE[M] R15, @1
                .DAT    0x0E1E2002      ; ADD R15, R1, 2
                .DAT    0x0E3E4003      ; AND R15, R2, 3
                .DAT    0x0E7E4001      ; MOVE R15, @1[R2]
                .DAT    0x0E9E2001      ; SHL R15, R1, 1
                .DAT    0x0E420005      ; MOVE @5[R0], R1
                .DAT    0x0E620005      ; MOVE R1, @5[R0]
                .DAT    0x0DC00000
                .DAT    0x0DE00000
                .DAT    0x0EA00000
; A CALL whose MOVE is the last instruction
                ADD     @--R13, 2, R15
                MOVE    R15, target
