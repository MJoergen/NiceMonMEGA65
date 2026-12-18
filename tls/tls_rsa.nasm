; RSA's check of a signature with SHA-256 (doc/TLS.md, stage 1), the entry
; rsa_verify: PKCS#1 v1.5 and PSS of RFC 8017, as TLS 1.3 and the
; certificates of its chains sign. The public key's modulus has 1024 to
; 4096 bits, a multiple of 32, as real keys do: its top word has its top
; bit set. s^e mod n is computed with Montgomery's products, of CIOS, the
; numbers in words, the lowest first, and R = 2^(32 k) for a modulus of k
; words.
;
; The control block of rsa_verify has RV_WORDS words: the modulus, big-
; endian bytes, at a byte address, and their number, and so the exponent,
; up to 4 bytes, and the signature, as many bytes as the modulus, then the
; hash, 32 bytes, 4 a word, at a word address, the kind, 0 for PKCS#1
; v1.5 and 1 for PSS with a salt of 32 bytes, or 2 for PKCS#1 v1.5 with
; SHA-384, whose hash has 48 bytes, and the word address of a
; workspace of RW_WORDS words, below 0x04000000, where the byte window
; reaches. A leading 0 byte of the modulus, as DER writes it, is skipped.

RV_N            .EQU    0               ; the control block
RV_NLEN         .EQU    1
RV_E            .EQU    2
RV_ELEN         .EQU    3
RV_SIG          .EQU    4
RV_SIGLEN       .EQU    5
RV_HASH         .EQU    6
RV_KIND         .EQU    7
RV_WORK         .EQU    8
RV_WORDS        .EQU    9
RW_K            .EQU    0               ; the workspace: k, the modulus' words,
RW_N0           .EQU    1               ; -1 / n mod 2^32,
RW_E            .EQU    2               ; the exponent,
RW_BYTES        .EQU    3               ; the modulus' bytes,
RW_HASH         .EQU    4               ; the hash's plain address,
RW_N            .EQU    8               ; n,
RW_S            .EQU    136             ; the signature, then in R's form,
RW_RR           .EQU    264             ; R^2 mod n, then the message's bytes,
RW_ACC          .EQU    392             ; the power,
RW_T            .EQU    520             ; the product of CIOS, k + 2 words,
RW_SHA          .EQU    650             ; a context of SHA-256,
RW_H            .EQU    676             ; and a hash
RW_WORDS        .EQU    684
RSA_MAXK        .EQU    128             ; 4096 bits

; t_rsa: entry 57. R1 the address of a control block. R1 = 0 when the
; signature fits, MON_E_TLSSIG when it does not, and MON_E_TLSCERT for a
; key that cannot be used.
t_rsa
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R12
                CALL    t_waddr
                MOVE    R7, R1          ; the control block
                MOVE    R1, @RV_WORK[R7]
                CALL    t_waddr
                MOVE    R12, R1         ; the workspace
                MOVE    R1, @RV_HASH[R7]
                CALL    t_waddr
                MOVE    @RW_HASH[R12], R1
                MOVE    R8, @RV_N[R7]   ; the modulus' bytes, but a leading 0
                MOVE    R9, @RV_NLEN[R7]
:
                TST     R9
        ?Z      JMP     rsa_bad_key
                CMP     @R8, 0
        ?!Z     JMPR    :+
                ADD     R8, R8, 1
                SUB     R9, R9, 1
                JMPR    :-
:
                AND[M]  R0, R9, 3       ; a multiple of 4 bytes, 128 to 512
        ?!Z     JMP     rsa_bad_key
                CMP     R9, 128
        ?C      JMP     rsa_bad_key
                CMP     R9, 4*RSA_MAXK+1
        ?!C     JMP     rsa_bad_key
                CMP     @R8, 0x80       ; and the top bit set
        ?C      JMP     rsa_bad_key
                MOVE    @RW_BYTES[R12], R9
                SHR     R1, R9, 2
                MOVE    @RW_K[R12], R1
                MOVE    R1, R8
                MOVE    R2, R9
                ADD     R3, R12, RW_N
                CALL    rsa_load
                MOVE    R1, @RV_E[R7]   ; the exponent, odd, 3 or more
                MOVE    R2, @RV_ELEN[R7]
                CMP     R2, 5
        ?!C     JMP     rsa_bad_key
                CLR     R3
                TST     R2
        ?Z      JMPR    :++
:
                SHL     R3, R3, 8
                OR      R3, R3, @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
:
                MOVE    @RW_E[R12], R3
                AND[M]  R0, R3, 1
        ?Z      JMP     rsa_bad_key
                CMP     R3, 3
        ?C      JMP     rsa_bad_key
                MOVE    R1, MON_E_TLSSIG  ; the signature: k bytes, below n
                CMP     @RV_SIGLEN[R7], @RW_BYTES[R12]
        ?!Z     JMP     rsa_end
                MOVE    R1, @RV_SIG[R7]
                MOVE    R2, @RW_BYTES[R12]
                ADD     R3, R12, RW_S
                CALL    rsa_load
                ADD     R1, R12, RW_S
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
                MOVE    R1, MON_E_TLSSIG
        ?!C     JMP     rsa_end
                CALL    rsa_power       ; the message, EM, big-endian bytes
                CALL    rsa_em
                CMP     @RV_KIND[R7], 1
        ?Z      JMP     rsa_pss
                MOVE    R1, rsa_di
                CMP     @RV_KIND[R7], 2
        ?Z      MOVE    R1, rsa_di384
                CALL    rsa_pkcs1
                JMP     rsa_end
rsa_pss
                CALL    rsa_pss_check
                JMP     rsa_end
rsa_bad_key
                MOVE    R1, MON_E_TLSCERT
rsa_end
                POP     R12
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; rsa_load: the R2 big-endian bytes at the byte address R1, a multiple of
; 4, as a number of R2 / 4 words, the lowest first, at the plain address
; R3. Uses R1-R5.
rsa_load
                ADD     R1, R1, R2      ; from the last byte
                SHR     R2, R2, 2
:
                MOVE    R4, @--R1
                MOVE    R5, @--R1
                SHL     R5, R5, 8
                OR      R4, R4, R5
                MOVE    R5, @--R1
                SHL     R5, R5, 16
                OR      R4, R4, R5
                MOVE    R5, @--R1
                SHL     R5, R5, 24
                OR      @R3++, R4, R5
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                RET

; rsa_cmp: C = 1 when the number at R1 is below that at R2, of k words,
; the workspace's at R12, and else C = 0. Uses R1-R4.
rsa_cmp
                MOVE    R3, @RW_K[R12]
                ADD     R1, R1, R3      ; from the top word
                ADD     R2, R2, R3
:
                MOVE    R4, @--R1
                CMP     R4, @--R2
        ?!Z     RET
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                CMP     R0, R0          ; equal: not below
                RET

; rsa_power: the signature S of the workspace at R12, below n, to the
; power e: n0 = -1 / n mod 2^32, R^2 mod n, S in R's form, the power by
; squares and products from e's top bit down, and the power out of R's
; form, at RW_ACC. Uses R1-R11.
rsa_power
                CALL    rsa_n0
                CALL    rsa_rmod
                CALL    rsa_rr
                ADD     R1, R12, RW_S   ; S R mod n
                ADD     R2, R12, RW_S
                ADD     R3, R12, RW_RR
                CALL    rsa_mont
                ADD     R1, R12, RW_ACC  ; the power, from e's top bit
                ADD     R2, R12, RW_S
                CALL    rsa_copy
                MOVE    R10, @RW_E[R12]
                MOVE    R11, 31
:
                SUB     R11, R11, 1
                SHR     R1, R10, R11
                TST     R1
        ?Z      JMPR    :-
:
                SUB[M]  R11, R11, 1
        ?N      JMPR    :+
                ADD     R1, R12, RW_ACC
                ADD     R2, R12, RW_ACC
                ADD     R3, R12, RW_ACC
                CALL    rsa_mont
                SHR     R1, R10, R11
                AND[M]  R0, R1, 1
        ?Z      JMPR    :-
                ADD     R1, R12, RW_ACC
                ADD     R2, R12, RW_ACC
                ADD     R3, R12, RW_S
                CALL    rsa_mont
                JMPR    :-
:
                ADD     R1, R12, RW_RR  ; 1, for the power out of R's form
                MOVE    R2, @RW_K[R12]
                MOVE    @R1++, 1
:
                SUB[M]  R2, R2, 1
        ?Z      JMPR    :+
                CLR     @R1++
                JMPR    :-
:
                ADD     R1, R12, RW_ACC
                ADD     R2, R12, RW_ACC
                ADD     R3, R12, RW_RR
                JMP     rsa_mont

; rsa_n0: RW_N0 = -1 / n mod 2^32, of the n of the workspace at R12: 1 / n0
; mod 8 is n0, and each step of Newton's doubles the bits. Uses R1-R4.
rsa_n0
                MOVE    R1, @RW_N[R12]
                MOVE    R2, R1
                MOVE    R3, 4
:
                MOVE    @MPU_A, R1      ; x = x (2 - n x)
                MOVE    @MPU_B, R2
                SUB     R4, 2, @MPU_UMUL_LO
                MOVE    @MPU_A, R2
                MOVE    @MPU_B, R4
                MOVE    R2, @MPU_UMUL_LO
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                SUB     @RW_N0[R12], R0, R2
                RET

; rsa_rmod: RW_RR = R mod n = R - n, as n > R / 2: the words of n
; inverted, plus 1, with the carry in R4. Uses R1-R5.
rsa_rmod
                ADD     R1, R12, RW_RR
                ADD     R2, R12, RW_N
                MOVE    R3, @RW_K[R12]
                MOVE    R4, 1
:
                NOT     R5, @R2++
                ADD[M]  @R1++, R5, R4
                ADD[C]  R4, R0, 0
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; rsa_rr: RW_RR, R mod n, which is 1 in R's form, made R^2 mod n, which is
; 2^(32 k) in R's form: doubled once, which is 2 in it, and then, for each
; bit of 32 k below its top bit, squared, and doubled for a 1. Uses R1-R6
; and R10-R11.
rsa_rr
                ADD     R1, R12, RW_RR
                CALL    rsa_double
                MOVE    R10, @RW_K[R12]
                SHL     R10, R10, 5     ; 32 k, and its top bit
                MOVE    R11, 31
:
                SUB     R11, R11, 1
                SHR     R1, R10, R11
                TST     R1
        ?Z      JMPR    :-
:
                SUB[M]  R11, R11, 1
        ?N      RET
                ADD     R1, R12, RW_RR
                ADD     R2, R12, RW_RR
                ADD     R3, R12, RW_RR
                CALL    rsa_mont
                SHR     R1, R10, R11
                AND[M]  R0, R1, 1
        ?Z      JMPR    :-
                ADD     R1, R12, RW_RR
                CALL    rsa_double
                JMPR    :-

; rsa_double: the number at R1, below n, doubled mod n: 2 x, less n when
; that carries out or is no less than n. Uses R1-R6.
rsa_double
                PUSH    R1
                MOVE    R3, @RW_K[R12]
                CLR     R4              ; the carry
:
                SHL     R5, @R1, 1
                OR      R5, R5, R4
                SHR     R4, @R1, 31
                MOVE    @R1++, R5
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                POP     R1
                TST     R4
        ?!Z     JMP     rsa_subn
                PUSH    R1
                ADD     R2, R12, RW_N
                CALL    rsa_cmp
                POP     R1
        ?C      RET                     ; and else on to rsa_subn

; rsa_subn: the number at R1 less n, in place, mod R. Uses R1-R6.
rsa_subn
                ADD     R2, R12, RW_N
                MOVE    R3, @RW_K[R12]
                CLR     R4              ; the borrow
:
                SUB[M]  R5, @R1, @R2++
                ADD[C]  R6, R0, 0
                SUB[M]  R5, R5, R4
                ADD[C]  R4, R6, 0
                MOVE    @R1++, R5
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; rsa_copy: the k words at R2 copied to R1. Uses R1-R3.
rsa_copy
                MOVE    R3, @RW_K[R12]
:
                MOVE    @R1++, @R2++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; rsa_mont: Montgomery's product of the numbers of k words at R2 and R3,
; a b / R mod n, written to R1, which may be either, by CIOS: for each
; word b_i, t += a b_i, then t += m n with m = t_0 n0 mod 2^32, which
; makes t_0 0, and t shifted down a word. t has k + 2 words, and is below
; 2 n at the end, so one subtraction of n takes it below n. The MPU's B
; holds b_i, and then m, through each loop. Uses R1-R6, and keeps R7-R12.
rsa_mont
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                PUSH    R11
                PUSH    R1
                MOVE    R7, R2          ; a
                MOVE    R8, R3          ; b, word by word
                ADD     R10, R12, RW_T
                MOVE    R11, @RW_K[R12]
                MOVE    R1, R10         ; t = 0
                ADD     R2, R11, 2
:
                CLR     @R1++
                SUB[M]  R2, R2, 1
        ?!Z     JMPR    :-
                MOVE    R9, R11
rsa_mont_i
                MOVE    @MPU_B, @R8++   ; t += a b_i
                MOVE    R1, R7
                MOVE    R2, R10
                MOVE    R3, R11
                CLR     R4
:
                MOVE    @MPU_A, @R1++
                ADD[M]  R5, R4, @MPU_UMUL_LO
                ADD[C]  R4, R0, @MPU_UMUL_HI
                ADD[M]  @R2++, @R2, R5
                ADD[C]  R4, R4, 0
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD[M]  @R2++, @R2, R4  ; t_k, and t_k+1 the carry
                ADD[C]  @R2, R0, 0
                MOVE    @MPU_A, @R10    ; m = t_0 n0
                MOVE    @MPU_B, @RW_N0[R12]
                MOVE    @MPU_B, @MPU_UMUL_LO
                ADD     R1, R12, RW_N   ; t = (t + m n) / 2^32
                MOVE    @MPU_A, @R1++
                MOVE    R2, R10
                ADD[M]  R5, @R2++, @MPU_UMUL_LO
                ADD[C]  R4, R0, @MPU_UMUL_HI
                SUB     R3, R11, 1
:
                MOVE    @MPU_A, @R1++
                ADD[M]  R5, R4, @MPU_UMUL_LO
                ADD[C]  R4, R0, @MPU_UMUL_HI
                ADD[M]  R5, R5, @R2++
                ADD[C]  R4, R4, 0
                MOVE    @-2[R2], R5
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD[M]  R5, R4, @R2++   ; t_k-1 = t_k + the carry, and t_k
                MOVE    @-2[R2], R5     ; = t_k+1 + its carry
                ADD[C]  R5, R0, @R2
                MOVE    @-1[R2], R5
                SUB[M]  R9, R9, 1
        ?!Z     JMP     rsa_mont_i
                POP     R1              ; the result: t - n, or t when that
                MOVE    R2, R10         ; borrows and t_k is 0
                ADD     R3, R12, RW_N
                MOVE    R9, R11
                CLR     R4
:
                SUB[M]  R5, @R2++, @R3++
                ADD[C]  R6, R0, 0
                SUB[M]  R5, R5, R4
                ADD[C]  R4, R6, 0
                MOVE    @R1++, R5
                SUB[M]  R9, R9, 1
        ?!Z     JMPR    :-
                TST     @R2             ; t_k
        ?!Z     JMPR    :+
                TST     R4
        ?Z      JMPR    :+
                SUB     R1, R1, R11     ; t itself
                MOVE    R2, R10
                CALL    rsa_copy
:
                POP     R11
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET

; rsa_em: the power at RW_ACC, the message EM, written as its big-endian
; bytes, packed, at RW_RR, which then hold no number. Uses R1-R4.
rsa_em
                ADD     R1, R12, RW_ACC  ; the bytes of the number, the
                SHL     R1, R1, 2       ; lowest first, read from the top
                ADD     R1, R1, TEXT_B
                ADD     R1, R1, @RW_BYTES[R12]
                ADD     R2, R12, RW_RR
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, @RW_BYTES[R12]
:
                MOVE    @R2++, @--R1
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                RET

; rsa_pkcs1: R1 = 0 when EM is that of PKCS#1 v1.5 for the hash, 0, 1,
; bytes 0xFF, 0, the DigestInfo, and the hash, of RFC 8017 §9.2, and else
; MON_E_TLSSIG. R1 is the DigestInfo's table, the hash's bytes and then
; its 19 bytes. Uses R1-R7.
rsa_pkcs1
                MOVE    R6, R1          ; R6 the table, R7 the hash's bytes,
                MOVE    R7, @R6++       ; R1 EM, R2 the bytes compared, R3
                ADD     R1, R12, RW_RR  ; the bytes of 0xFF, k - 22 - R7
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                CLR     R2
                SUB     R3, @RW_BYTES[R12], 22
                SUB     R3, R3, R7
                OR      R2, R2, @R1++   ; 0
                XOR     R4, @R1++, 1    ; 1
                OR      R2, R2, R4
:
                XOR     R4, @R1++, 0xFF
                OR      R2, R2, R4
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                OR      R2, R2, @R1++   ; 0
                MOVE    R3, R6          ; the DigestInfo
                MOVE    R5, 19
:
                XOR     R4, @R1++, @R3++
                OR      R2, R2, R4
                SUB[M]  R5, R5, 1
        ?!Z     JMPR    :-
                MOVE    R3, @RW_HASH[R12]  ; the hash
                SHL     R3, R3, 2
                ADD     R3, R3, TEXT_B
:
                XOR     R4, @R1++, @R3++
                OR      R2, R2, R4
                SUB[M]  R7, R7, 1
        ?!Z     JMPR    :-
                CLR     R1
                TST     R2
        ?!Z     MOVE    R1, MON_E_TLSSIG
                RET

; The DigestInfos of SHA-256 and SHA-384 of RFC 8017 §9.2, after the
; bytes of their hash, a byte a word
rsa_di          .DAT    32
                .DAT    0x30, 0x31, 0x30, 0x0D, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01
                .DAT    0x65, 0x03, 0x04, 0x02, 0x01, 0x05, 0x00, 0x04, 0x20
rsa_di384
                .DAT    48
                .DAT    0x30, 0x41, 0x30, 0x0D, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01
                .DAT    0x65, 0x03, 0x04, 0x02, 0x02, 0x05, 0x00, 0x04, 0x30

; rsa_pss_check: R1 = 0 when EM is that of PSS for the hash with SHA-256,
; MGF1, and a salt of 32 bytes, of RFC 8017 §9.1.2, and else MON_E_TLSSIG.
; EM is maskedDB, of k - 33 bytes, H, of 32, and 0xBC. DB = maskedDB XOR
; MGF1(H), its top bit cleared, is zeros, 1, and the salt, and H is the
; hash of 8 zero bytes, the hash, and the salt. Uses R1-R11.
rsa_pss_check
                ADD     R8, R12, RW_RR  ; EM through the byte window
                SHL     R8, R8, 2
                ADD     R8, R8, TEXT_B
                MOVE    R9, @RW_BYTES[R12]
                SUB     R9, R9, 33      ; the bytes of DB
                ADD     R1, R8, R9      ; the last byte 0xBC
                CMP     @32[R1], 0xBC
        ?!Z     JMP     rsa_pss_bad
                AND[M]  R0, @R8, 0x80   ; EM's top bit 0
        ?!Z     JMP     rsa_pss_bad
                CLR     R10             ; MGF1: the counter, and the bytes
                MOVE    R11, R8         ; of DB to go
rsa_mgf
                ADD     R1, R12, RW_SHA  ; the hash of H and the counter
                CALL    sha_init
                ADD     R1, R12, RW_SHA
                ADD     R2, R8, R9
                MOVE    R3, 32
                CALL    sha_add
                MOVE    R2, R10
                CALL    rsa_put32
                ADD     R1, R12, RW_SHA
                ADD     R2, R12, RW_H
                CALL    sha_end
                ADD     R1, R12, RW_H   ; XOR into DB
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                MOVE    R3, 32
:
                ADD     R2, R8, R9
                CMP     R11, R2
        ?Z      JMPR    :+
                XOR     @R11++, @R11, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                ADD     R10, R10, 1
                JMP     rsa_mgf
:
                AND     @R8, @R8, 0x7F  ; DB: zeros, 1, and the salt
                SUB     R3, R9, 33
                MOVE    R1, R8
                CLR     R2
:
                OR      R2, R2, @R1++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
                XOR     R4, @R1++, 1
                OR      R2, R2, R4
                TST     R2
        ?!Z     JMP     rsa_pss_bad
                MOVE    R11, R1         ; the salt
                ADD     R1, R12, RW_SHA  ; H' = the hash of 8 zeros, the
                CALL    sha_init        ; hash, and the salt
                MOVE    R10, 8
:
                ADD     R1, R12, RW_SHA
                CLR     R2
                CALL    rsa_byte
                SUB[M]  R10, R10, 1
        ?!Z     JMPR    :-
                ADD     R1, R12, RW_SHA
                MOVE    R2, @RW_HASH[R12]
                SHL     R2, R2, 2
                ADD     R2, R2, TEXT_B
                MOVE    R3, 32
                CALL    sha_add
                ADD     R1, R12, RW_SHA
                MOVE    R2, R11
                MOVE    R3, 32
                CALL    sha_add
                ADD     R1, R12, RW_SHA
                ADD     R2, R12, RW_H
                CALL    sha_end
                ADD     R1, R12, RW_H   ; H' = H
                SHL     R1, R1, 2
                ADD     R1, R1, TEXT_B
                ADD     R2, R8, R9
                CLR     R3
                MOVE    R5, 32
:
                XOR     R4, @R1++, @R2++
                OR      R3, R3, R4
                SUB[M]  R5, R5, 1
        ?!Z     JMPR    :-
                CLR     R1
                TST     R3
        ?Z      RET
rsa_pss_bad
                MOVE    R1, MON_E_TLSSIG
                RET

; rsa_put32: the word R2 added to the hash of RW_SHA as 4 bytes, big-
; endian. Uses R1-R6.
rsa_put32
                PUSH    R7
                PUSH    R8
                ADD     R7, R12, RW_SHA
                MOVE    R8, @SHA_COUNT[R7]
                CALL    sha_put32
                MOVE    @SHA_COUNT[R7], R8
                POP     R8
                POP     R7
                RET

; rsa_byte: the byte R2 added to the hash at R1. Uses R1-R6.
rsa_byte        .EQU    hmac_byte
