; The certificates of X.509 in DER (doc/TLS.md, stage 4, "The
; certificates"): the fields that the client checks, read into a record,
; and the check of a host's name against a certificate's subjectAltName.
; ../tls/x509.py reads the same fields in Python, for the anchors and the
; tests.
;
; A certificate is bytes, read through the byte window: its address is
; a byte address, TEXT_B + 4 W + b. The record of a certificate has
; C_WORDS words, at a plain address, which the routines keep in R11: the
; byte addresses of its fields and their bytes, the names whole TLVs, so
; that two names compare byte for byte, the dates in seconds since 1970,
; and what its extensions say. An EC key, of P-256 or P-384, has its
; point, 0x04 and x and y, in C_N and C_NLEN, 65 or 97 bytes, which give
; its curve, and C_E and C_ELEN 0. Another key, or an RSA key whose
; exponent has more than 4 bytes, has C_N and C_NLEN 0, and so does C_SAN
; without a subjectAltName. A failure of the parse, a DER that does not fit, or a
; critical extension that the client does not know, unwinds to the
; routine called, with the stack pointer of C_SP, and R1 MON_E_TLSCERT.

C_TBS           .EQU    0               ; tbsCertificate, the bytes signed, its TLV
C_TBSLEN        .EQU    1
C_ISS           .EQU    2               ; the issuer's name
C_ISSLEN        .EQU    3
C_SUB           .EQU    4               ; the subject's name
C_SUBLEN        .EQU    5
C_NB            .EQU    6               ; notBefore, in seconds
C_NA            .EQU    7               ; notAfter
C_N             .EQU    8               ; the RSA key's modulus, as DER has it,
C_NLEN          .EQU    9               ; with its leading 0 byte, or the EC key's point,
C_E             .EQU    10              ; and the RSA key's exponent
C_ELEN          .EQU    11
C_SIG           .EQU    12              ; the signature's bytes
C_SIGLEN        .EQU    13
C_SALG          .EQU    14              ; the signature's algorithm, SALG_*, or 0
C_SAN           .EQU    15              ; the names of subjectAltName, after their SEQUENCE's header
C_SANLEN        .EQU    16
C_CA            .EQU    17              ; CA_CA and CA_NOSRV, or 0
C_KU            .EQU    18              ; keyUsage's first byte, or KU_NONE
C_SP            .EQU    19              ; the stack pointer that a failure unwinds to
C_WORDS         .EQU    20
SALG_RSA256     .EQU    1               ; sha256WithRSAEncryption,
SALG_RSA384     .EQU    2               ; sha384WithRSAEncryption,
SALG_EC256      .EQU    3               ; ecdsa-with-SHA256,
SALG_EC384      .EQU    4               ; and ecdsa-with-SHA384, as x5_o_salg has them
CA_CA           .EQU    1               ; basicConstraints' cA
CA_NOSRV        .EQU    2               ; an extendedKeyUsage without serverAuth or any
KU_NONE         .EQU    0xFFFFFFFF      ; no keyUsage
KU_SIGN         .EQU    0x80            ; digitalSignature
KU_CERT         .EQU    0x04            ; keyCertSign
X5_NOW_MARGIN   .EQU    50400           ; 14 hours, as the clock keeps local time

; x5_parse: the certificate of the R9 bytes at the byte address R8 read
; into the record at the plain address R11. R1 = 0, or MON_E_TLSCERT.
; Uses R1-R6, and keeps R7-R12.
x5_parse
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    @C_SP[R11], SP
                CLR     @C_N[R11]
                CLR     @C_NLEN[R11]
                CLR     @C_E[R11]
                CLR     @C_ELEN[R11]
                CLR     @C_SAN[R11]
                CLR     @C_SANLEN[R11]
                CLR     @C_CA[R11]
                MOVE    @C_KU[R11], KU_NONE
                ADD     R10, R8, R9
                MOVE    R1, 0x30        ; Certificate
                CALL    x5_expect
                MOVE    R9, R3          ; its end
                MOVE    R10, R3
                MOVE    @C_TBS[R11], R8
                MOVE    R1, 0x30        ; tbsCertificate
                CALL    x5_expect
                SUB     @C_TBSLEN[R11], R3, @C_TBS[R11]
                MOVE    R7, R3          ; its end
                MOVE    R10, R3
                MOVE    R6, R8          ; the version, [0], if it is there
                CALL    x5_tl
                CMP     R1, 0xA0
        ?Z      MOVE    R6, R3
                MOVE    R8, R6
                MOVE    R1, 0x02        ; the serial number
                CALL    x5_expect
                MOVE    R8, R3
                MOVE    R1, 0x30        ; the signature's algorithm, again
                CALL    x5_expect
                MOVE    R8, R3
                MOVE    @C_ISS[R11], R8  ; the issuer
                MOVE    R1, 0x30
                CALL    x5_expect
                SUB     @C_ISSLEN[R11], R3, @C_ISS[R11]
                MOVE    R8, R3
                MOVE    R1, 0x30        ; the validity
                CALL    x5_expect
                MOVE    R10, R3
                CALL    x5_time
                MOVE    @C_NB[R11], R1
                CALL    x5_time
                MOVE    @C_NA[R11], R1
                CMP     R8, R10
        ?!Z     JMP     x5_fail
                MOVE    R10, R7
                MOVE    @C_SUB[R11], R8  ; the subject
                MOVE    R1, 0x30
                CALL    x5_expect
                SUB     @C_SUBLEN[R11], R3, @C_SUB[R11]
                MOVE    R8, R3
                MOVE    R1, 0x30        ; subjectPublicKeyInfo
                CALL    x5_expect
                PUSH    R3
                MOVE    R10, R3
                CALL    x5_key
                POP     R8
                MOVE    R10, R7
x5_parse_rest
                CMP     R8, R7          ; the unique ids, and the extensions, [3]
        ?Z      JMP     x5_parse_sig
                CALL    x5_tl
                PUSH    R3
                CMP     R1, 0xA3
        ?Z      CALL    x5_exts
                POP     R8
                MOVE    R10, R7
                JMP     x5_parse_rest
x5_parse_sig
                MOVE    R10, R9
                MOVE    R1, 0x30        ; signatureAlgorithm
                CALL    x5_expect
                PUSH    R3
                MOVE    R10, R3
                MOVE    R1, 0x06
                CALL    x5_expect
                MOVE    R5, x5_o_salg   ; R5 the OIDs, R6 their number
                CLR     R6
x5_salg_next
                MOVE[M] R1, @R5
        ?Z      CLR     R6              ; none
        ?Z      JMPR    :+
                ADD     R6, R6, 1
                MOVE    R1, R5
                ADD     R5, R5, @R5
                ADD     R5, R5, 1
                CALL    x5_oid
                TST     R1
        ?Z      JMPR    x5_salg_next
:
                MOVE    @C_SALG[R11], R6
                POP     R8
                MOVE    R10, R9
                MOVE    R1, 0x03        ; signatureValue, with no unused bits
                CALL    x5_expect
                TST     R2
        ?Z      JMP     x5_fail
                CMP     @R8++, 0
        ?!Z     JMP     x5_fail
                MOVE    @C_SIG[R11], R8
                SUB     @C_SIGLEN[R11], R2, 1
                CLR     R1
x5_end
                POP     R10
                POP     R9
                POP     R8
                POP     R7
                RET
; x5_fail: the failure of a parse, back to the stack of C_SP, whose
; routine called returns with R1 MON_E_TLSCERT
x5_fail
                MOVE    SP, @C_SP[R11]
                MOVE    R1, MON_E_TLSCERT
                JMP     x5_end

; x5_tl: the TLV at the byte address R8, which must end by the byte
; address R10: R1 = its tag, R2 = its content's bytes, R8 = its content's
; first byte, and R3 = the byte after it. A length has the short form, or
; 1 to 3 bytes after 0x81 to 0x83. Uses R1-R4.
x5_tl
                ADD     R1, R8, 2
                CMP     R10, R1
        ?C      JMP     x5_fail
                MOVE    R1, @R8++       ; the tag
                MOVE    R2, @R8++       ; and the length
                AND[M]  R0, R2, 0x80
        ?Z      JMPR    :++
                AND     R3, R2, 0x7F    ; the bytes of a long one
                SUB     R4, R3, 1
                CMP     R4, 3
        ?!C     JMP     x5_fail
                ADD     R4, R8, R3
                CMP     R10, R4
        ?C      JMP     x5_fail
                CLR     R2
:
                SHL     R2, R2, 8
                OR      R2, R2, @R8++
                SUB[M]  R3, R3, 1
        ?!Z     JMPR    :-
:
                ADD     R3, R8, R2
                CMP     R10, R3
        ?C      JMP     x5_fail
                RET

; x5_expect: x5_tl of a TLV whose tag must be R1. Uses R1-R5.
x5_expect
                MOVE    R5, R1
                CALL    x5_tl
                CMP     R1, R5
        ?!Z     JMP     x5_fail
                RET

; x5_oid: R1 = 1 when the R2 bytes at the byte address R8 are the OID at
; the plain address R1, its bytes and then each byte a word, else 0. Uses
; R1-R4.
x5_oid
                CMP     R2, @R1++
        ?!Z     JMPR    x5_oid_no
                MOVE    R3, R8
                MOVE    R4, R2
:
                CMP     @R3++, @R1++
        ?!Z     JMPR    x5_oid_no
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                MOVE    R1, 1
                RET
x5_oid_no
                CLR     R1
                RET

; x5_key: subjectPublicKeyInfo, from the byte address R8 to R10: the
; modulus and the exponent, of 1 to 4 bytes, of an RSA key, rsaEncryption,
; or the point of an EC key, id-ecPublicKey of prime256v1 or secp384r1,
; to the record. Uses R1-R6, R8, and R10.
x5_key
                MOVE    R1, 0x30        ; the algorithm
                CALL    x5_expect
                PUSH    R3
                PUSH    R10
                MOVE    R10, R3
                MOVE    R1, 0x06
                CALL    x5_expect
                PUSH    R3
                MOVE    R1, x5_o_rsa
                CALL    x5_oid
                TST     R1
        ?!Z     JMPR    x5_key_rsa
                MOVE    R1, x5_o_ec
                CALL    x5_oid
                POP     R8              ; the curve
                TST     R1
        ?Z      JMPR    x5_key_none
                CALL    x5_tl
                CMP     R1, 0x06
        ?!Z     JMPR    x5_key_none
                MOVE    R6, 65
                MOVE    R1, x5_o_p256
                CALL    x5_oid
                TST     R1
        ?!Z     JMPR    :+
                MOVE    R6, 97
                MOVE    R1, x5_o_p384
                CALL    x5_oid
                TST     R1
        ?Z      JMPR    x5_key_none
:
                POP     R10
                POP     R8
                MOVE    R1, 0x03        ; the BIT STRING, with no unused bits,
                CALL    x5_expect
                SUB     R2, R2, 1       ; of the point's bytes
                CMP     R2, R6
        ?!Z     RET
                CMP     @R8++, 0
        ?!Z     RET
                MOVE    @C_N[R11], R8
                MOVE    @C_NLEN[R11], R2
                RET
x5_key_none
                POP     R10
                POP     R8
                RET
x5_key_rsa
                POP     R1
                POP     R10
                POP     R8
                MOVE    R1, 0x03        ; the BIT STRING, with no unused bits
                CALL    x5_expect
                TST     R2
        ?Z      RET
                CMP     @R8++, 0
        ?!Z     RET
                MOVE    R10, R3
                MOVE    R1, 0x30        ; RSAPublicKey
                CALL    x5_expect
                MOVE    R10, R3
                MOVE    R1, 0x02        ; the modulus
                CALL    x5_expect
                MOVE    @C_N[R11], R8
                MOVE    @C_NLEN[R11], R2
                MOVE    R8, R3
                MOVE    R1, 0x02        ; and the exponent
                CALL    x5_expect
                MOVE    @C_E[R11], R8
                MOVE    @C_ELEN[R11], R2
                SUB     R1, R2, 1
                CMP     R1, 4
        ?C      RET
                CLR     @C_N[R11]       ; none, or more than 4 bytes: no key for rsa_verify
                CLR     @C_NLEN[R11]
                CLR     @C_E[R11]
                CLR     @C_ELEN[R11]
                RET

; x5_exts: the extensions of [3], the bytes from the byte address R8 to
; R3: subjectAltName, basicConstraints, keyUsage, and extendedKeyUsage
; to the record, and a critical one of another kind, a failure. Uses
; R1-R6, R8, and R10.
x5_exts
                PUSH    R7
                PUSH    R9
                MOVE    R10, R3
                MOVE    R1, 0x30        ; the SEQUENCE of extensions
                CALL    x5_expect
                MOVE    R10, R3
x5_ext_next
                CMP     R8, R10
        ?Z      JMP     x5_exts_end
                MOVE    R1, 0x30        ; an extension
                CALL    x5_expect
                PUSH    R3
                PUSH    R10
                MOVE    R10, R3
                MOVE    R1, 0x06        ; its OID
                CALL    x5_expect
                MOVE    R6, R8
                MOVE    R9, R2
                MOVE    R8, R3
                CLR     R7              ; critical, 0 when not
                CALL    x5_tl
                CMP     R1, 0x01
        ?!Z     JMPR    :++
                TST     R2
        ?Z      JMPR    :+
                MOVE    R7, @R8
:
                MOVE    R8, R3
                CALL    x5_tl
:
                CMP     R1, 0x04        ; its value, an OCTET STRING
        ?!Z     JMP     x5_fail
                MOVE    R10, R3
                PUSH    R8
                MOVE    R8, R6
                MOVE    R2, R9
                MOVE    R1, x5_o_san
                CALL    x5_oid
                MOVE    R5, R1
                MOVE    R1, x5_o_bc
                CALL    x5_oid
                SHL     R1, R1, 1
                OR      R5, R5, R1
                MOVE    R1, x5_o_ku
                CALL    x5_oid
                SHL     R1, R1, 2
                OR      R5, R5, R1
                MOVE    R1, x5_o_eku
                CALL    x5_oid
                SHL     R1, R1, 3
                OR      R5, R5, R1
                POP     R8
                TST     R5
        ?Z      JMPR    x5_ext_other
                CMP     R5, 1
        ?Z      JMPR    x5_ext_san
                CMP     R5, 2
        ?Z      JMPR    x5_ext_bc
                CMP     R5, 8
        ?Z      JMPR    x5_ext_eku
                MOVE    R1, 0x03        ; keyUsage, a BIT STRING
                CALL    x5_expect
                CLR     R1
                CMP     R2, 2
        ?!C     MOVE    R1, @1[R8]      ; its first byte, after the unused bits
                MOVE    @C_KU[R11], R1
                JMPR    x5_ext_end
x5_ext_san
                MOVE    R1, 0x30        ; GeneralNames
                CALL    x5_expect
                MOVE    @C_SAN[R11], R8
                MOVE    @C_SANLEN[R11], R2
                JMPR    x5_ext_end
x5_ext_bc
                MOVE    R1, 0x30        ; BasicConstraints, its cA first
                CALL    x5_expect
                TST     R2
        ?Z      JMPR    x5_ext_end
                MOVE    R10, R3
                CALL    x5_tl
                CMP     R1, 0x01
        ?!Z     JMPR    x5_ext_end
                TST     R2
        ?Z      JMPR    x5_ext_end
                TST     @R8
        ?!Z     OR      @C_CA[R11], @C_CA[R11], CA_CA
                JMPR    x5_ext_end
x5_ext_eku
                MOVE    R1, 0x30        ; ExtKeyUsageSyntax, a SEQUENCE of OIDs,
                CALL    x5_expect       ; CA_NOSRV until one of the two
                MOVE    R10, R3
                OR      @C_CA[R11], @C_CA[R11], CA_NOSRV
x5_eku_next
                CMP     R8, R10
        ?Z      JMPR    x5_ext_end
                MOVE    R1, 0x06
                CALL    x5_expect
                MOVE    R6, R3
                MOVE    R1, x5_o_srv
                CALL    x5_oid
                MOVE    R5, R1
                MOVE    R1, x5_o_any
                CALL    x5_oid
                MOVE    R8, R6
                OR[M]   R1, R1, R5
        ?!Z     AND     @C_CA[R11], @C_CA[R11], CA_CA
                JMPR    x5_eku_next
x5_ext_other
                TST     R7
        ?!Z     JMP     x5_fail         ; critical, and not known
x5_ext_end
                POP     R10
                POP     R8
                JMP     x5_ext_next
x5_exts_end
                POP     R9
                POP     R7
                RET

; x5_time: the Time at the byte address R8, before R10: UTCTime,
; YYMMDDHHMMSSZ, the years 50 to 99 of the 1900s, or GeneralizedTime,
; YYYYMMDDHHMMSSZ. R1 = its seconds since 1970, 0 before 1970 and
; 0xFFFFFFFF from 2106 on, and R8 = the byte after it. Uses R1-R6.
x5_time
                PUSH    R7
                PUSH    R9
                CALL    x5_tl
                PUSH    R3
                CMP     R1, 0x17
        ?!Z     JMPR    :+
                CMP     R2, 13          ; UTCTime
        ?!Z     JMP     x5_fail
                CALL    x5_dig2
                ADD     R9, R1, 1900
                CMP     R1, 50
        ?C      ADD     R9, R9, 100
                JMPR    :++
:
                CMP     R1, 0x18        ; GeneralizedTime
        ?!Z     JMP     x5_fail
                CMP     R2, 15
        ?!Z     JMP     x5_fail
                CALL    x5_dig2
                MOVE    @MPU_A, R1
                MOVE    @MPU_B, 100
                MOVE    R9, @MPU_UMUL_LO
                CALL    x5_dig2
                ADD     R9, R9, R1
:
                CALL    x5_dig2         ; the month, 1 to 12
                SUB     R7, R1, 1
                CMP     R7, 12
        ?!C     JMP     x5_fail
                CALL    x5_dig2         ; the day, 1 to 31
                SUB     R6, R1, 1
                CMP     R6, 31
        ?!C     JMP     x5_fail
                PUSH    R6
                MOVE    R5, R9          ; the days before the year
                CALL    x5_days
                MOVE    R6, R1
                ADD     R1, R7, x5_mdays  ; and before the month
                ADD     R6, R6, @R1
                CMP     R7, 2
        ?C      JMPR    :+
                MOVE    R1, R9
                CALL    x5_leap
                ADD     R6, R6, R1
:
                POP     R1
                ADD     R6, R6, R1
                CALL    x5_dig2         ; the hours
                CMP     R1, 24
        ?!C     JMP     x5_fail
                MOVE    @MPU_A, R6
                MOVE    @MPU_B, 24
                ADD     R6, R1, @MPU_UMUL_LO
                CALL    x5_dig2         ; the minutes
                CMP     R1, 60
        ?!C     JMP     x5_fail
                MOVE    @MPU_A, R6
                MOVE    @MPU_B, 60
                ADD     R6, R1, @MPU_UMUL_LO
                CALL    x5_dig2         ; the seconds
                CMP     R1, 60
        ?!C     JMP     x5_fail
                MOVE    @MPU_A, R6
                MOVE    @MPU_B, 60
                ADD     R6, R1, @MPU_UMUL_LO
                CMP     @R8, 0x5A       ; Z
        ?!Z     JMP     x5_fail
                MOVE    R1, R6
                CMP     R9, 1970
        ?C      CLR     R1
                CMP     R9, 2106
        ?!C     MOVE    R1, 0xFFFFFFFF
                POP     R8
                POP     R9
                POP     R7
                RET

; x5_dig2: R1 = the two decimal digits at the byte address R8, which
; moves past them. Uses R1-R3.
x5_dig2
                SUB     R1, @R8++, 0x30
                CMP     R1, 10
        ?!C     JMP     x5_fail
                SUB     R2, @R8++, 0x30
                CMP     R2, 10
        ?!C     JMP     x5_fail
                SHL     R3, R1, 3       ; 10 R1 + R2
                ADD     R1, R1, R1
                ADD     R1, R1, R3
                ADD     R1, R1, R2
                RET

; x5_days: R1 = the days from 1970 to the start of the year R5, for the
; years 1970 to 2105, and 0 for one before them. Uses R1-R5.
x5_days
                CLR     R3
                MOVE    R4, 1970
:
                CMP     R4, R5
        ?!C     JMPR    :+
                MOVE    R1, R4
                CALL    x5_leap
                ADD     R3, R3, R1
                ADD     R3, R3, 365
                ADD     R4, R4, 1
                JMPR    :-
:
                MOVE    R1, R3
                RET

; x5_leap: R1 = 1 when the year R1 is a leap year, from 1970 to 2105:
; every fourth, but 2100. Uses R1 and R2.
x5_leap
                CMP     R1, 2100
        ?Z      JMPR    :+
                AND     R2, R1, 3
                CLR     R1
                TST     R2
        ?Z      MOVE    R1, 1
                RET
:
                CLR     R1
                RET

; x5_name: R1 = 0 when the host, the name at the byte address R2 up to a
; 0 byte, is a name of the subjectAltName of the record at R11: a DNS
; name, in either case, with a * as its whole first label for one label
; of the host, or for a host of four decimal numbers, a.b.c.d, an IP
; address. Else R1 = MON_E_TLSNAME, or MON_E_TLSCERT when the names cannot
; be parsed. Uses R1-R6, and keeps R7-R12.
x5_name
                PUSH    R7
                PUSH    R8
                PUSH    R9
                PUSH    R10
                MOVE    @C_SP[R11], SP
                MOVE    R7, R2          ; the host,
                CLR     R9              ; its bytes,
                MOVE    R6, 0xFFFFFFFF  ; and the bytes of its first label, -1 for one alone
:
                MOVE[M] R1, @R2++
        ?Z      JMPR    :+
                CMP     R1, 0x2E        ; .
        ?Z      CMP     R6, 0xFFFFFFFF
        ?Z      MOVE    R6, R9
                ADD     R9, R9, 1
                JMPR    :-
:
                MOVE    R8, @C_SAN[R11]
                ADD     R10, R8, @C_SANLEN[R11]
x5_name_next
                CMP     R8, R10
        ?Z      JMP     x5_name_no
                CALL    x5_tl
                PUSH    R3
                CMP     R1, 0x87        ; iPAddress
        ?Z      JMPR    x5_name_ip
                CMP     R1, 0x82        ; dNSName
        ?!Z     JMPR    x5_name_skip
                MOVE    R3, R8          ; the name, and the host, the same
                MOVE    R5, R7
                CMP     R2, R9
        ?!Z     JMPR    :+
                PUSH    R2
                MOVE    R4, R2
                CALL    x5_same
                POP     R2
                TST     R1
        ?Z      JMPR    x5_name_yes
:
                CMP     R6, 0xFFFFFFFF  ; *.REST, and the host past its first label
        ?Z      JMPR    x5_name_skip
                TST     R6
        ?Z      JMPR    x5_name_skip
                CMP     R2, 2
        ?C      JMPR    x5_name_skip
                CMP     @R8, 0x2A       ; *
        ?!Z     JMPR    x5_name_skip
                CMP     @1[R8], 0x2E    ; .
        ?!Z     JMPR    x5_name_skip
                SUB     R4, R2, 1       ; .REST
                SUB     R1, R9, R6
                CMP     R1, R4
        ?!Z     JMPR    x5_name_skip
                ADD     R3, R8, 1
                ADD     R5, R7, R6
                CALL    x5_same
                TST     R1
        ?Z      JMPR    x5_name_yes
x5_name_skip
                POP     R8
                JMP     x5_name_next
x5_name_ip
                CMP     R2, 4
        ?!Z     JMPR    x5_name_skip
                MOVE    R2, R7
                CALL    x5_ip
                TST     R2              ; a host that is no IP address
        ?Z      JMPR    x5_name_skip
                MOVE    R3, R1
                MOVE    R4, 4           ; its bytes, the first in bits 31..24
                CLR     R1
:
                SHL     R1, R1, 8
                OR      R1, R1, @R8++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
                CMP     R1, R3
        ?!Z     JMPR    x5_name_skip
x5_name_yes
                POP     R8
                CLR     R1
                JMP     x5_end
x5_name_no
                MOVE    R1, MON_E_TLSNAME
                JMP     x5_end

; x5_same: R1 = 0 when the R4 bytes at the byte address R3 are those at
; R5 in either case of their letters, else 1. Uses R1-R5.
x5_same
                TST     R4
        ?Z      JMPR    :++
:
                MOVE    R1, @R3++
                CALL    x5_lower
                MOVE    R2, R1
                MOVE    R1, @R5++
                CALL    x5_lower
                CMP     R1, R2
        ?!Z     JMPR    :++
                SUB[M]  R4, R4, 1
        ?!Z     JMPR    :-
:
                CLR     R1
                RET
:
                MOVE    R1, 1
                RET

; x5_lower: R1 in lower case, for A to Z. Uses R1.
x5_lower
                SUB     R1, R1, 0x41
                CMP     R1, 26
        ?C      ADD     R1, R1, 0x20
                ADD     R1, R1, 0x41
                RET

; x5_ip: R1 = the IP address of the host at the byte address R2, four
; decimal numbers of 1 to 3 digits, up to 255, between dots, up to a 0
; byte, the first in bits 31..24, and R2 = 1, or R2 = 0 for another name.
; Uses R1-R5, and keeps R6.
x5_ip
                PUSH    R6
                CLR     R1              ; the address
                MOVE    R3, 4           ; the numbers to come
x5_ip_num
                CLR     R4              ; a number
                CLR     R5              ; and its digits
x5_ip_digit
                SUB     R6, @R2++, 0x30
                CMP     R6, 10
        ?!C     JMPR    x5_ip_end
                MOVE    @MPU_A, R4
                MOVE    @MPU_B, 10
                ADD     R4, R6, @MPU_UMUL_LO
                ADD     R5, R5, 1
                CMP     R5, 4
        ?!C     JMPR    x5_ip_no
                CMP     R4, 256
        ?!C     JMPR    x5_ip_no
                JMPR    x5_ip_digit
x5_ip_end
                TST     R5
        ?Z      JMPR    x5_ip_no
                SHL     R1, R1, 8
                OR      R1, R1, R4
                ADD     R6, R6, 0x30    ; the byte after the number:
                SUB[M]  R3, R3, 1
        ?Z      JMPR    :+
                CMP     R6, 0x2E        ; a dot,
        ?!Z     JMPR    x5_ip_no
                JMPR    x5_ip_num
:
                TST     R6              ; or the end, after the fourth
        ?!Z     JMPR    x5_ip_no
                MOVE    R2, 1
                POP     R6
                RET
x5_ip_no
                CLR     R2
                POP     R6
                RET

; The OIDs, their bytes and then each byte a word
x5_o_rsa
                .DAT    9, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01  ; rsaEncryption
x5_o_salg
                .DAT    9, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0B  ; sha256WithRSAEncryption
                .DAT    9, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x0C  ; sha384WithRSAEncryption
                .DAT    8, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x02  ; ecdsa-with-SHA256
                .DAT    8, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x03  ; ecdsa-with-SHA384
                .DAT    0
x5_o_ec         .DAT    7, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01  ; id-ecPublicKey
x5_o_p256
                .DAT    8, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07  ; prime256v1
x5_o_p384
                .DAT    5, 0x2B, 0x81, 0x04, 0x00, 0x22  ; secp384r1
x5_o_san
                .DAT    3, 0x55, 0x1D, 0x11  ; subjectAltName
x5_o_bc         .DAT    3, 0x55, 0x1D, 0x13  ; basicConstraints
x5_o_ku         .DAT    3, 0x55, 0x1D, 0x0F  ; keyUsage
x5_o_eku
                .DAT    3, 0x55, 0x1D, 0x25  ; extendedKeyUsage
x5_o_any
                .DAT    4, 0x55, 0x1D, 0x25, 0x00  ; anyExtendedKeyUsage
x5_o_srv
                .DAT    8, 0x2B, 0x06, 0x01, 0x05, 0x05, 0x07, 0x03, 0x01  ; serverAuth
; The days of a year before each month, without February's 29th
x5_mdays
                .DAT    0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334
