; The test of TLS's entries in the ROM (doc/TLS.md, stage 1): a program
; at 0x40000 that calls each of the entries 46 to 79, but the monitor's
; own 73 to 76, through the dispatch table, as a program does. tls_open to tls_close, with the handle 0,
; which is free, give MON_E_THANDLE, -50, as no connection holds the TLS
; area: tools/tlstest.py tests the client. The others get a vector each:
; SHA-256 of "abc"
; (FIPS 180-4), the AEAD of RFC 8439 §2.8.2, sealed, opened, and opened
; with a wrong tag, MON_E_TLSTAG, -63, X25519 of RFC 7748 §5.2, a valid
; signature of Wycheproof's rsa_signature_2048_sha256_test.json, test
; 1, random_fill of 4 words, SHA-384 of "abc", and a valid signature of
; Wycheproof's ecdsa_secp256r1_sha256_test.json, test 1, SHA-512 of
; "abc", Ed25519's signature of RFC 8032 §7.1, test 1, and its check, 0,
; and with a bit changed MON_E_SSHSIG, -77. SSH's entries, 63 to 69, with
; R1 to R4 0, give MON_E_TSIZE, ssh_connect MON_E_SSHPROTO, -70, until
; its stage of doc/SSH.md writes it, and ssh_image 0. Each line is the entry and the
; words that it gives. test/vectors.py's units test the pieces in full.
; The Makefile joins nice_cpu's start_mon.nasm before it, and the
; monitor's monlib.nasm, mon.nasm, and nice_cpu's lib.nasm after it.

_main           MOVE    R1, ent.stub    ; tls_open to tls_close
                CALL    ent.zeros
                MOVE    R1, SHA256_INIT  ; SHA-256 of "abc"
                CALL    ent.head
                MOVE    R1, ent.ctx
                CALL    SHA256_INIT
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, 0x20000000+4*ent.abc
                MOVE    R3, 3
                CALL    SHA256_ADD
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, ent.out
                CALL    SHA256_END
                CALL    ent.word
                MOVE    R1, ent.out
                MOVE    R2, 8
                CALL    ent.dump
                MOVE    R1, AEAD_SEAL   ; the AEAD: the tag, and the first
                CALL    ent.head        ; words of the text, sealed
                MOVE    R1, ent.aead
                CALL    AEAD_SEAL
                CALL    ent.word
                MOVE    R1, ent.tag
                MOVE    R2, 4
                CALL    ent.dump
                MOVE    R1, ent.text
                MOVE    R2, 2
                CALL    ent.dump
                MOVE    R1, AEAD_OPEN   ; and opened
                CALL    ent.head
                MOVE    R1, ent.aead
                CALL    AEAD_OPEN
                CALL    ent.word
                MOVE    R1, ent.text
                MOVE    R2, 2
                CALL    ent.dump
                MOVE    R1, AEAD_OPEN   ; and sealed again, and opened with a
                CALL    ent.head        ; wrong tag: the text is kept
                MOVE    R1, ent.aead
                CALL    AEAD_SEAL
                XOR     @ent.tag, @ent.tag, 1
                MOVE    R1, ent.aead
                CALL    AEAD_OPEN
                CALL    ent.word
                MOVE    R1, ent.text
                MOVE    R2, 2
                CALL    ent.dump
                MOVE    R1, X25519      ; X25519
                CALL    ent.head
                MOVE    R1, ent.out
                MOVE    R2, ent.scalar
                MOVE    R3, ent.point
                CALL    X25519
                CALL    ent.word
                MOVE    R1, ent.out
                MOVE    R2, 8
                CALL    ent.dump
                MOVE    R1, RSA_VERIFY  ; RSA
                CALL    ent.head
                MOVE    R1, ent.rsa
                CALL    RSA_VERIFY
                CALL    ent.word
                CALL    _io_crlf
                MOVE    R1, RANDOM_FILL  ; random words
                CALL    ent.head
                MOVE    R1, ent.out
                MOVE    R2, 4
                CALL    RANDOM_FILL
                CALL    ent.word
                CALL    _io_crlf
                MOVE    R1, SHA384_INIT  ; SHA-384 of "abc"
                CALL    ent.head
                MOVE    R1, ent.ctx
                CALL    SHA384_INIT
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, 0x20000000+4*ent.abc
                MOVE    R3, 3
                CALL    SHA384_ADD
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, ent.out
                CALL    SHA384_END
                CALL    ent.word
                MOVE    R1, ent.out
                MOVE    R2, 12
                CALL    ent.dump
                MOVE    R1, ECDSA_VERIFY  ; ECDSA
                CALL    ent.head
                MOVE    R1, ent.ecdsa
                CALL    ECDSA_VERIFY
                CALL    ent.word
                CALL    _io_crlf
                MOVE    R1, SHA512_INIT  ; SHA-512 of "abc"
                CALL    ent.head
                MOVE    R1, ent.ctx
                CALL    SHA512_INIT
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, 0x20000000+4*ent.abc
                MOVE    R3, 3
                CALL    SHA384_ADD
                CALL    ent.word
                MOVE    R1, ent.ctx
                MOVE    R2, ent.out
                CALL    SHA512_END
                CALL    ent.word
                MOVE    R1, ent.out
                MOVE    R2, 16
                CALL    ent.dump
                MOVE    R1, ED25519_SIGN  ; Ed25519
                CALL    ent.head
                MOVE    R1, ent.ed
                CALL    ED25519_SIGN
                CALL    ent.word
                MOVE    R1, ent.out
                MOVE    R2, 16
                CALL    ent.dump
                MOVE    R1, ED25519_VERIFY  ; its check, and with a byte of
                CALL    ent.head        ; the signature changed
                MOVE    R1, ent.edv
                CALL    ED25519_VERIFY
                CALL    ent.word
                XOR     @ent.out, @ent.out, 1
                MOVE    R1, ent.edv
                CALL    ED25519_VERIFY
                CALL    ent.word
                CALL    _io_crlf
                MOVE    R1, ent.ssh     ; SSH's entries, with a block out of
                CALL    ent.zeros       ; its place
                CLR     R1
                RET

; ent.zeros: each entry of the list at R1, up to a 0, called with R1 to
; R4 0, and what it gives in R1, a line each
ent.zeros
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
:
                MOVE[M] R8, @R7++
        ?Z      JMPR    :+
                MOVE    R1, R8
                CALL    ent.head
                CLR     R1
                CLR     R2
                CLR     R3
                CLR     R4
                CALL    R8
                CALL    ent.word
                CALL    _io_crlf
                JMPR    :-
:
                POP     R8
                POP     R7
                RET

; ent.head: the entry R1 and a blank
ent.head
                CALL    _io_puthex
                MOVE    R1, 0x20
                JMP     _mon_putc

; ent.word: R1 in hex and a blank, and R1 kept
ent.word
                PUSH    R1
                CALL    _io_puthex
                MOVE    R1, 0x20
                CALL    _mon_putc
                POP     R1
                RET

; ent.dump: the R2 words at R1 in hex, and the end of the line
ent.dump
                PUSH    R7
                PUSH    R8
                MOVE    R7, R1
                MOVE    R8, R2
:
                MOVE    R1, @R7++
                CALL    _io_puthex
                SUB[M]  R8, R8, 1
        ?!Z     JMPR    :-
                POP     R8
                POP     R7
                JMP     _io_crlf

ent.stub
                .DAT    TLS_OPEN, TLS_SEND, TLS_RECV, TLS_STATE, TLS_CLOSE, 0
ent.ssh
                .DAT    SSH_LISTEN, SSH_STATE, SSH_SEND, SSH_RECV, SSH_CLOSE
                .DAT    SSH_INFO, SSH_HOSTKEY, SSH_CONNECT, SSH_IMAGE, 0
ent.ctx         .BLK    50
ent.out         .BLK    16
ent.ed
                .DAT    ent.seed, ent.pub, 0x20000000+4*ent.abc, 0, ent.out
ent.edv
                .DAT    ent.pub, 0x20000000+4*ent.abc, 0, ent.out
ent.seed
                .DAT    0x9DB1619D, 0x605AFDEF, 0xF44A84BA, 0xC42CEC92, 0x69C54944, 0x1969327B, 0x03AC3B70, 0x607FAE1C
ent.pub
                .DAT    0x01985AD7, 0xB70AB182, 0xD3FE4BD5, 0x3A0764C9, 0xF372E10E, 0x2523A6DA, 0x681A02AF, 0x1A5107F7
ent.aead
                .DAT    ent.key, ent.nonce, ent.ad, 12, ent.text, 114, ent.tag
ent.tag         .BLK    4
ent.rsa         .DAT    0x20000000+4*ent.n, 257, 0x20000000+4*ent.e, 3, 0x20000000+4*ent.sig, 256, ent.hash, 0, ent.work
ent.ecdsa
                .DAT    256, 0x20000000+4*ent.eckey, 65, 0x20000000+4*ent.ecsig, 71, ent.echash, 32, ent.work
ent.work
                .BLK    684
ent.eckey
                .DAT    0xECAA0404, 0x26576373, 0x8AFB13F2, 0x3BDA649E, 0x14E43286, 0xD044A995
                .DAT    0x2E525B04, 0xFA4072BA, 0x31D987D5, 0xA3AA9857, 0x7701BAA5, 0xD0CE8757
                .DAT    0xB4F7AA5E, 0x1DC89FE0, 0x46A51A6D, 0x525D36E8, 0x0000005D
ent.ecsig
                .DAT    0x21024530, 0xA692B200, 0x6E9F3319, 0x5C307A56, 0xCB0D1C95, 0x6ED142CC
                .DAT    0xF919F247, 0xE0768EE9, 0xB370879D, 0x0120024A, 0x9204E677, 0x2F24A8C5
                .DAT    0xFE7BF076, 0xE5BD6136, 0x7CA1C29E, 0xAB2DBDE5, 0xF8BDBE2A, 0x00E2629A
ent.echash
                .DAT    0x42C4B0E3, 0x141CFC98, 0xC8F4FB9A, 0x24B96F99, 0xE441AE27, 0x4C939B64
                .DAT    0x1B9995A4, 0x55B85278
ent.abc
                .DAT    0x00636261
ent.key
                .DAT    0x83828180, 0x87868584, 0x8B8A8988, 0x8F8E8D8C, 0x93929190, 0x97969594, 0x9B9A9998, 0x9F9E9D9C
ent.nonce
                .DAT    0x00000007, 0x43424140, 0x47464544
ent.ad
                .DAT    0x53525150, 0xC3C2C1C0, 0xC7C6C5C4
ent.text
                .DAT    0x6964614C, 0x61207365, 0x4720646E, 0x6C746E65, 0x6E656D65, 0x20666F20, 0x20656874, 0x73616C63
                .DAT    0x666F2073, 0x39392720, 0x6649203A, 0x63204920, 0x646C756F, 0x66666F20, 0x79207265, 0x6F20756F
                .DAT    0x20796C6E, 0x20656E6F, 0x20706974, 0x20726F66, 0x20656874, 0x75747566, 0x202C6572, 0x736E7573
                .DAT    0x65657263, 0x6F77206E, 0x20646C75, 0x69206562, 0x00002E74
ent.scalar
                .DAT    0x6BE346A5, 0x9D7C52F0, 0x4B15163B, 0xDD5E4682, 0x0A4C1462, 0x185AFCC1, 0x44226A50, 0xC49A44BA
ent.point
                .DAT    0x6768DBE6, 0xDB303058, 0xA4C19435, 0x7C5FB124, 0xEC246672, 0x3B35B326, 0xA603A910, 0x4C1CABD0
ent.n
                .DAT    0x51B4A200, 0xA50A7DA0, 0x56456EF9, 0x50355171, 0x5B8A4A51, 0xF7BE2E46, 0xA14F0917, 0x2422E8FE
                .DAT    0x74F937E6, 0xAF7C3F6D, 0xD87818D3, 0xEFB62503, 0xF600175A, 0x69B40359, 0xD6899E42, 0x5084C8EA
                .DAT    0x39ABB597, 0x92DB8931, 0xA7D82E51, 0x53121A71, 0xF720CDFA, 0x24E8159C, 0x423E3D7F, 0xC9486EE4
                .DAT    0x2F4A258E, 0x135376E9, 0x8FFF3EA0, 0x29A0E117, 0xA21F7A39, 0x26CE8D6A, 0x81ED90F4, 0xD9159629
                .DAT    0xDA224C81, 0xE0280461, 0x58967D9C, 0xF5664259, 0xFCD021C0, 0x948DA0EC, 0x82BE125A, 0xCE1E4DDE
                .DAT    0x14034C6B, 0x95345D5B, 0x1154EDD4, 0xAF8D87EB, 0xFC7AFD05, 0xA0AD093E, 0x226412F1, 0x5A9790F5
                .DAT    0x6F816919, 0xCB8B6948, 0x9C4D1BBA, 0x60D479AE, 0x5EF8F9D8, 0x5D007579, 0x4E2CC29B, 0xC1F7C05A
                .DAT    0x56125DA4, 0x7D80629A, 0xE5029A3B, 0x73E730A5, 0x3D456F06, 0x2E4C5B1F, 0x0282F79C, 0xB942F783
                .DAT    0x000000D5
ent.e
                .DAT    0x00010001
ent.sig
                .DAT    0xAC5D0F84, 0xD16D1053, 0x1972C5F9, 0x12F54C22, 0x420C2989, 0x876604F2, 0x30E8A85B, 0xE59056AC
                .DAT    0xCC6F5341, 0x733BB08A, 0x66BF821F, 0x4E193FD8, 0x390B187E, 0x2F7AEC63, 0xA704793F, 0xD4AE49CE
                .DAT    0xB7D4A47D, 0xF9EA2194, 0xB301D337, 0x921696E6, 0xC397B797, 0x126A072C, 0xB5E04DBE, 0x513C008E
                .DAT    0x841A0523, 0xF8620CA1, 0x2AF4C2DA, 0x8E004086, 0xCDCCC7B3, 0x5BFF6067, 0x7689B651, 0x28582239
                .DAT    0xFB48F045, 0xA7E55081, 0xCC2ECAA6, 0x53C8BDC7, 0x265BAD49, 0xA73721C5, 0x5CFEA39F, 0xD75CAB29
                .DAT    0x21135061, 0xB641199C, 0x3C9C8E70, 0x5FFFFE23, 0x8E0CAFEB, 0x0B75A5BC, 0xE9E6E354, 0x6B873E9A
                .DAT    0x86276F39, 0xC43E7F0B, 0x031719E9, 0x942D33C6, 0x75696F4F, 0x0C686711, 0xB5F6C479, 0x75C81C7F
                .DAT    0xECB6245D, 0xBACD8C15, 0x0731B2CD, 0xB3B63CA3, 0x136C5132, 0x9D1F4D27, 0xCE1DC2CC, 0x86E469D8
ent.hash
                .DAT    0x42C4B0E3, 0x141CFC98, 0xC8F4FB9A, 0x24B96F99, 0xE441AE27, 0x4C939B64, 0x1B9995A4, 0x55B85278
