; The test of "no broadcasts", bit 3 of ETH_CSR, and of the frames that a
; poll takes (issue #213). The Makefile assembles this program after the
; sources of the monitor, as for udp.nasm, so that it reaches eth_send and
; the variables by name, and runs it under the monitor of the tests with
; the frames of test/nobc.eth, which arrive as the program sends its first
; and its second frame. Its results are at NBT_RESULTS, which the test
; dumps:
;
;  0  net_set of 10.0.0.9, 0
;  1  tcp_listen on port 3000, the handle 0
;  2  ETH_CSR, 9: enabled, with no broadcasts, as only a handle is open
;  3  ETH_CSR after frame 1, B: frames wait, which are 20 ARP replies, of
;     10.0.0.16 to 10.0.0.35, as the broadcast before them stayed out,
;  4  and ETH_DROPPED, 0, as it is not counted
;  5  ETH_CSR after a poll, B: it took NET_TAKE frames, 16,
;  6  and the IP addresses of the ARP cache, the last 4 that it took,
;     10.0.0.28 to 10.0.0.31
; 10  ETH_CSR after another poll, 9: it took the other 4,
; 11  and the IP addresses of the ARP cache, 10.0.0.32 to 10.0.0.35
; 15  udp_open of port 5000, 5000
; 16  ETH_CSR, 1: broadcasts come in while the endpoint is open
; 17  ETH_CSR after frame 2, 3: a broadcast waits,
; 18  and the first IP address of the ARP cache after a poll, 10.0.0.99,
;     which the broadcast gave
; 19  udp_close, 0
; 20  ETH_CSR, 9 again, as the handle is open
; 21  tcp_close, 0
; 22  ETH_CSR, 0, the port disabled
;
; It returns the number of results, 23.

                .ORG    0x40000
NBT_RESULTS     .EQU    0x41100
NBT_CB          .EQU    0x42000         ; the control block

nbt_main
                MOVE    R7, NBT_RESULTS
                MOVE    R1, NBT_SET
                CALL    _mon_net_set
                MOVE    @R7++, R1
                MOVE    R1, NBT_CB
                MOVE    R2, 3000
                MOVE    R3, 0x04000400
                CALL    _mon_tcp_listen
                MOVE    @R7++, R1
                MOVE    @R7++, @ETH_CSR
                CALL    nbt_send
                MOVE    @R7++, @ETH_CSR
                MOVE    @R7++, @ETH_CSR+4  ; ETH_DROPPED
                CALL    _mon_net_poll
                MOVE    @R7++, @ETH_CSR
                CALL    nbt_cache
                CALL    _mon_net_poll
                MOVE    @R7++, @ETH_CSR
                CALL    nbt_cache
                MOVE    R1, 5000
                CALL    _mon_udp_open
                MOVE    @R7++, R1
                MOVE    @R7++, @ETH_CSR
                CALL    nbt_send
                MOVE    @R7++, @ETH_CSR
                CALL    _mon_net_poll
                MOVE    @R7++, @V_ARP
                CALL    _mon_udp_close
                MOVE    @R7++, R1
                MOVE    @R7++, @ETH_CSR
                MOVE    R1, @NBT_RESULTS+1
                MOVE    R2, 0
                CALL    _mon_tcp_close
                MOVE    @R7++, R1
                MOVE    @R7++, @ETH_CSR
                SUB     R1, R7, NBT_RESULTS
                RET

; nbt_send: a frame of 20 bytes sent, at which those of test/nobc.eth come
nbt_send
                MOVE    R1, NBT_FRAME
                MOVE    R2, 20
                JMP     eth_send        ; which returns to the caller

; nbt_cache: the IP addresses of the ARP cache to the next 4 results
nbt_cache
                MOVE    R1, V_ARP
:
                MOVE    @R7++, @R1
                ADD     R1, R1, 4
                CMP     R1, V_ARP+4*ARP_SLOTS
        ?!Z     JMP     :-
                RET

NBT_SET         .DAT    0x0A000009, 0, 0, 0
NBT_FRAME
                .DAT    0x00000A00, 0x00000002, 0x024E4943, 0x45000000, 0x00000000, 0x00000000
