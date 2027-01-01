---
paths:
  - "monitor/**"
  - "basic/**"
  - "tls/**"
  - "rom.mk"
---

# The ROM: `monitor/`, `basic/`, and `tls/`

The ROM is three images, assembled apart (#152), which `rom.mk` joins
into `build/rom.bin`, and the tests' into `build/rom_test.bin`. All of
it is assembly, with no C in the ROM (#149); its tests need clang for
their programs in C, and mtools, `mkfs.fat`, and `sfdisk`.

- The monitor's image at 0.
- BASIC's at `0x2800`, `BASIC_BASE`, whose two vectors, the cold start
  and the warm start, are all the monitor knows of it. BASIC uses the
  entries of the dispatch table alone, as a program does. Its second part
  is the compiler, at `0xE000`, `COMP_BASE`, on the MEGA65 alone (#279),
  whose header's key must match BASIC's. `COMPILE` does nothing without it.
- The TLS image at `0x8000`, `TLS_BASE`, on the MEGA65 alone, whose
  header and vectors are all the monitor knows of it. Its entries, 46
  to 58 of table 1.12, 59 to 62 of table 1.13, SSH's 63 to 72 of
  table 1.14, and 77 and 79 of table 1.16, fail with `MON_E_NOTLS` without it. Its TLS area of 5K words below the stack's
  room lowers BASIC's `HIMEM` to `0x5C800`. `build/rom_32k.bin` and
  `build/rom_test_32k.bin` are the ROMs without it, for the
  Nexys4DDR's tests in niceemu and `make cosim`.

`monitor/`: `monitor/README.md` is the monitor for those who use it and
write programs for it, and `monitor/INTERNALS.md` the routines with no
entries, the scrollback, FAT32, the ROM's words, and the build and the
tests.

- `monitor.nasm`: the dispatch table, the HAL, and the map of its RAM.
- `monitor_sd.nasm`, the sector routines; `monitor_fat.nasm`, FAT32
  (#149), with the current folder (#217).
- `monitor_eth.nasm`, the network; `monitor_tcp.nasm`, TCP (#111);
  `monitor_tls.nasm`, the entries of TLS, which go to the TLS image's
  vectors.
- `monitor_http.nasm`, the HTTP client (#247), the entries 73 to 76 of
  table 1.15.
- `monitor_clock.nasm` (#148): `clock_set`, the dates of files (#109),
  and the clock from the real-time clock at the cold start (#105).
- `monitor_basic.nasm`, the loader of BASIC's image from a card's
  `BASIC*.ROM` (#153).
- `common.nasm`, what the images share, each with a copy of its own,
  with `BASIC_BASE`, `TLS_BASE`, and the vectors.
- For programs: `monlib.nasm`, the routines that programs join, and
  `mon.nasm`, `mon.h`, and `mon_c.nasm`, the stubs and the header
  through which a program calls the entries; `mon_c.nasm` has the stubs
  that turn a C pointer into an address. Each image has a copy of the
  part of `monlib.nasm` and `mon.nasm` that it calls (`rom.mk`).
- `test/`: its tests in niceemu, with `cat rom_test.bin prog.bin`,
  those of FAT32 among them, though they type BASIC's statements.

`basic/`: `basic/README.md` is BASIC for those who use it, its
statements, `DIS`, and `LOAD`'s lines, and its build, its tests, and
its words. `basic/INTERNALS.md` is how it keeps a program in memory:
the lines, the kinds of token and their bits, the variables, the heap,
and a worked example.

- `basic.nasm`: the vectors, the main loop, its scanner of a line, its
  keywords and messages, the decoder of `HELP`'s lines (`help.txt`, a
  line each), and the map of its RAM.
- `basic_expr.nasm`: the tokenizer of a line, the expressions on the
  FPU, the variables, the errors, `PRINT`, `LET`, and `POKE`, and the
  functions (#113, #117).
- `basic_prog.nasm`: the programs, the lines from `V_PBEG`, `0x40000`
  (#238), `LIST`, `RUN`, the jumps, the loops, BASIC's line input, the
  break key, the keys typed ahead, `INPUT`, `GET`, the arrays, `HIMEM`,
  the indent and the colors of `LISTO` (#174), and the call of
  `ON FRAME GOSUB`'s handler (#193).
- `basic_cmd.nasm`: the statements that were the monitor's commands,
  `SAVE` and `LOAD` of a program's text (#60), `CD` (#217), `MAC$`
  (#265), and `TYPE` (#272).
- `basic_net.nasm`: `DHCP`, `NTP`, TFTP, `HTTP$` and `URL$` (#170), UDP
  (#194), TCP (#207), with TLS (#235) and SSH (#245, #250), and `IP$`
  (#265).
- `basic_time.nasm`, `TIME`; `basic_dis.nasm`, `DIS`, also of a file (#273);
  `basic_edit.nasm`, the screen editor (#118), with `FIND` and `CHANGE`
  (#162); `basic_str.nasm`, the strings (#116), with `DATA`, `READ`,
  and `TIME$`.
- `basic_struct.nasm`: `ON`, `DEF FN`, `DEF PROC`, `LOCAL`, `DO` and
  `LOOP`, and the block `IF` (#119).
- `basic_trap.nasm`: `TRAP`, `RESUME`, `ER`, `EL`, and `ERR$` (#120),
  with `DS`, `DS$`, and the failures as errors (#158).
- `basic_mach.nasm`: `TI`, `SLEEP`, the colors, and the cursor (#121),
  `USR` (#179), the sprites (#192), with `SPRCHAR` (#265), `CHAR`,
  `SCRCHR`, and `SCRCOL` (#196), and `GRAPHIC`, `DOT`, `RDOT`, and
  `PALETTE` (#204), and `FONT` and `CHARDEF` (#270).
- `basic_snd.nasm`: the sound (#178), `OPM` to `RSAMPLE`, and its tick.
- `basic_file.nasm`: the data files (#180, #186), `DOPEN#` to `DIR$`.
- `basic_dbg.nasm`: `TRACE`, `STEP`, `VARS`, `WHERE`, and `BREAK`
  (#200), and `PROFILE` (#229).
- `basic_comp.nasm`: `COMPILE` (#219, #222, #231, #279), at `COMP_BASE`, the functions, `FOR`,
  `GOTO`, `POKE`, the elements of arrays, and the procedures, with
  `LOCAL`.
- `nicebasic.vim`: the Vim syntax file for `.bas` files, whose lists of
  keywords follow `OPS` of `basic.nasm`, so a new keyword goes there too.
- `test/`: the tests of the statements, with the ECMA-55 suite's
  runner, `ecma55.py`, and those of the network against
  `tools/lib/tcppeer.py` and `tlspeer.py`, `tcp.py`, `tls.py`, `ssh.py`,
  `sshcl.py`, `tcpsoak.py`, `tcprace.py`, and `tcpstates.py`. `bench/`: the
  benchmarks.

`tls/`: `tls/README.md` is its build, its pieces with their words, and
its tests, and `doc/TLS.md` its design.

- `tls.nasm`: the image's header and vectors; `tls_lib.nasm`, what its
  parts share; `tls_end.nasm`, its end.
- The pieces: `tls_sha.nasm`, `tls_hmac.nasm`, `tls_aead.nasm`,
  `tls_bn.nasm`, `tls_sha512.nasm`, `tls_x25519.nasm`, `tls_rsa.nasm`,
  `tls_ec.nasm` (ECDSA on the Montgomery products of `tls_rsa.nasm`),
  and `tls_rand.nasm`.
- `tls_x509.nasm`, the certificates' fields, and `tls_client.nasm`, the
  client, with the check of the chain, the name, the dates, the keys'
  uses, and CertificateVerify.
- SSH's (#245, `doc/SSH.md`): `tls_ed25519.nasm`, Ed25519's signature and
  its check in slices, `ssh_names.nasm`, a key's fingerprint,
  `ssh_key.nasm`, OpenSSH's key file, `ssh_cipher.nasm`,
  `chacha20-poly1305@openssh.com`, `ssh_common.nasm`, what the server and
  the client (#250) share, `ssh_client.nasm`, the client, and `ssh_server.nasm`, the server,
  whose handshake goes on by a step at each call of `ssh_state`, in a
  session block of the program's.
- `ssh_ram.nasm`: the header of `SSH.BIN`, the SSH client for a
  program's RAM at `0x4C400` (#250), built of the pieces above into
  `build/ssh.bin`, for the Nexys4DDR; `ssh_image`, entry 78, checks it.
- The anchors: `build/tls_roots.nasm`, which `roots.py` writes from
  `roots/*.der` with `x509.py`, the same parse in Python.
- `test/`: the units, which `vectors.py` writes, with the hosts'
  chains of `test/certs/` and a subset of Wycheproof's vectors,
  `tls_c.c`, the entries from C, `tlsnet.nasm`, which `make tlstest`
  runs, `sshcard.nasm` and `sshcard.py`, the host key on a card,
  `sshnet.nasm`, which `make sshtest` runs, and `fetch.nasm`, for a
  board by hand.

## One test

One test of BASIC: `make -C basic test-dbg` (`TESTS` in
`basic/Makefile`); likewise `make -C monitor test-fatw`, and each suite
takes `-j`; of TLS: `make -C tls test-tls_c`, or a unit, `make -C tls
unit-p256`. Test programs are assembled with `python3
nice_cpu/assembler/niceasm.py -o x.bin x.nasm` and run with
`nice_cpu/emulator/zig-out/bin/niceemu x.bin`.
