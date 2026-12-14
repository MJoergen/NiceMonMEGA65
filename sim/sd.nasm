; The SD card controller (nice_cpu's DEVICES.md §5), as nice_cpu's
; emulator/test/sd.nasm uses it, for tb_nicemon. Slot 0 holds a card of
; 1024 sectors, sim/Makefile's sd.img, in which byte o is o mod 251 for o
; < 1024, and 0 after; nice_cpu's image has only the 2 sectors, which no
; CSD can describe. So SD_LAST is 1023, and the Read out of range is of
; sector 1024. Slot 1 is empty. With the controller's G_HOLD_ACK, as in
; niceemu, a command ends in the write that starts it, so busy never reads
; 1. Each result goes to the next word from 0x200:
;
;   0x200  SD_SLOTS                     2
;   0x201  SD_CSR after reset           0x14   present, changed
;   0x202  SD_LAST before Init          0
;   0x203  Read before Init: SD_ERROR   2      not ready
;   0x204  SD_CSR                       0x16   and the error bit
;   0x205  Init: SD_CSR                 0x20C  present, ready, type 2
;   0x206  SD_LAST                      0x3FF  1024 sectors
;   0x207  SD_ERROR                     0
;   0x208  command 7: SD_ERROR          0      ignored
;   0x209  Read sector 1: SD_ERROR      0
;   0x20A  chunk 0, SD_BUF0             0x0D0C0B0A  bytes 512..515: 10..13
;   0x20B  chunk 0, SD_BUF7             0x29282726  bytes 540..543: 38..41
;   0x20C  chunk 15, SD_BUF7            0x13121110  bytes 1020..1023: 16..19
;   0x20D  SD_CHUNK after 0x12          2      bits 3..0
;   0x20E  chunk 2, SD_BUF0             0x4D4C4B4A  bytes 576..579: 74..77
;   0x20F  Read sector 1024: SD_ERROR   7      out of range
;   0x210  SD_CSR                       0x20E  and the error bit
;   0x211  Write sector 0: SD_ERROR     0      the buffer of sector 1, with
;                                              word 29 = 0xCAFEF00D
;   0x212  Read sector 1, chunk 3, SD_BUF5  0x81807F7E  bytes 628..631: 126..129
;   0x213  Read sector 0, chunk 3, SD_BUF5  0xCAFEF00D  as written
;   0x214  chunk 0, SD_BUF0             0x0D0C0B0A  sector 1's, as written
;   0x215  SD_ERROR                     0
;   0x216  SD_SELECT after 0x11         1      bits 3..0
;   0x217  SD_CSR                       0      slot 1 is empty
;   0x218  Init: SD_ERROR               1      no card
;   0x219  SD_CSR                       2      the error bit only
;   0x21A  slot 0 again: SD_CSR         6      present and the error bit;
;                                              not ready, not changed
;   0x21B  SD_LAST                      0      not ready
;   0x21C  Read: SD_ERROR               2      not ready after the change
;   0x21D  slot 5, Init: SD_ERROR       1      above SD_SLOTS: no card
;   0x21E  SD_BUFFER                    0xFFFB0000  the block's address
;   0x21F  SD_ERROR after a write of 9  1      the write is ignored
;
; Then slot 0, Init, Read sector 1, and SD_CHUNK 5, for the block of the
; buffer at 0xFFFB0000 (BLOCK), whose word n is word n mod 8 of chunk n / 8:
;
;   0x220  SD_BUFFER after a write      0xFFFB0000  the write is ignored
;   0x221  BLOCK                        0x0D0C0B0A  bytes 512..515, as 0x20A
;   0x222  BLOCK+127                    0x13121110  bytes 1020..1023, as 0x20C
;   0x223  BLOCK+29                     0x81807F7E  bytes 628..631, as 0x212
;   0x224  BLOCK+42 written, SD_BUF2    0xDEADBEEF  word 2 of chunk 5
;   0x225  SD_BUF7 written, BLOCK+47    0x600DF00D  word 7 of chunk 5
;   0x226  SD_CHUNK                     5      as it was
;   0x227  Write sector 0: SD_ERROR     0      the buffer, with word 100 =
;                                              0x11223344 through the block
;   0x228  Read sector 1, BLOCK+100     0xA2A1A09F  bytes 912..915: 159..162
;   0x229  Read sector 0, BLOCK+100     0x11223344  as written
;   0x22A  BLOCK+42                     0xDEADBEEF  as written
;
; The reserved words of the block read 0 here and are memory in niceemu,
; so tb_nicemon reads them over the link, not this program.
; The dump of the controller at the end shows SD_CSR 0x20C, SD_LBA 0,
; SD_CHUNK 5, SD_ERROR 0, SD_SELECT 0, SD_LAST 0x3FF, SD_SLOTS 2, SD_BUFFER
; 0xFFFB0000, and SD_BUF0-7 of chunk 5 of sector 0, 0xADACABAA first and
; 0x600DF00D last.
SD_CSR          .EQU    0xFFFFFFA0
SD_LBA          .EQU    0xFFFFFFA1
SD_CHUNK        .EQU    0xFFFFFFA2
SD_ERROR        .EQU    0xFFFFFFA3
SD_SELECT       .EQU    0xFFFFFFA4
SD_LAST         .EQU    0xFFFFFFA5
SD_SLOTS        .EQU    0xFFFFFFA6
SD_BUFFER       .EQU    0xFFFFFFA7
SD_BUF0         .EQU    0xFFFFFFA8
SD_BUF2         .EQU    0xFFFFFFAA
SD_BUF5         .EQU    0xFFFFFFAD
SD_BUF7         .EQU    0xFFFFFFAF
BLOCK           .EQU    0xFFFB0000
                MOVE    R1, 0x200
                MOVE    @R1++, @SD_SLOTS
                MOVE    @R1++, @SD_CSR
                MOVE    @R1++, @SD_LAST
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_ERROR
                MOVE    @R1++, @SD_CSR
                MOVE    @SD_CSR, 0
                MOVE    @R1++, @SD_CSR
                MOVE    @R1++, @SD_LAST
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_CSR, 7
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_LBA, 1
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_ERROR
                MOVE    @R1++, @SD_BUF0
                MOVE    @R1++, @SD_BUF7
                MOVE    @SD_CHUNK, 15
                MOVE    @R1++, @SD_BUF7
                MOVE    @SD_CHUNK, 0x12
                MOVE    @R1++, @SD_CHUNK
                MOVE    @R1++, @SD_BUF0
                MOVE    @SD_LBA, 1024
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_ERROR
                MOVE    @R1++, @SD_CSR
                MOVE    @SD_CHUNK, 3
                MOVE    @SD_BUF5, 0xCAFEF00D
                MOVE    @SD_LBA, 0
                MOVE    @SD_CSR, 2
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_LBA, 1
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_BUF5
                MOVE    @SD_LBA, 0
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_BUF5
                MOVE    @SD_CHUNK, 0
                MOVE    @R1++, @SD_BUF0
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_SELECT, 0x11
                MOVE    @R1++, @SD_SELECT
                MOVE    @R1++, @SD_CSR
                MOVE    @SD_CSR, 0
                MOVE    @R1++, @SD_ERROR
                MOVE    @R1++, @SD_CSR
                MOVE    @SD_SELECT, 0
                MOVE    @R1++, @SD_CSR
                MOVE    @R1++, @SD_LAST
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_SELECT, 5
                MOVE    @SD_CSR, 0
                MOVE    @R1++, @SD_ERROR
                MOVE    @R1++, @SD_BUFFER
                MOVE    @SD_ERROR, 9
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_SELECT, 0
                MOVE    @SD_CSR, 0
                MOVE    @SD_LBA, 1
                MOVE    @SD_CSR, 1
                MOVE    @SD_CHUNK, 5
                MOVE    @SD_BUFFER, 0x12345678
                MOVE    @R1++, @SD_BUFFER
                MOVE    @R1++, @BLOCK
                MOVE    @R1++, @BLOCK+127
                MOVE    @R1++, @BLOCK+29
                MOVE    @BLOCK+42, 0xDEADBEEF
                MOVE    @R1++, @SD_BUF2
                MOVE    @SD_BUF7, 0x600DF00D
                MOVE    @R1++, @BLOCK+47
                MOVE    @R1++, @SD_CHUNK
                MOVE    @BLOCK+100, 0x11223344
                MOVE    @SD_LBA, 0
                MOVE    @SD_CSR, 2
                MOVE    @R1++, @SD_ERROR
                MOVE    @SD_LBA, 1
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @BLOCK+100
                MOVE    @SD_LBA, 0
                MOVE    @SD_CSR, 1
                MOVE    @R1++, @BLOCK+100
                MOVE    @R1++, @BLOCK+42
                HALT
