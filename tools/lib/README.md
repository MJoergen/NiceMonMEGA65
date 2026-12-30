# The tools' libraries

`tools/lib/` holds the modules of the host tools that are not commands
of their own. The
commands in `tools/` import them as a package, as
`from lib.boardlink import ...` and `from lib import cli`, and
`nicemon.py` imports the module of a subcommand only when it runs. The
commands are described in [tools/README.md](../README.md).

| Module | What it does |
|---|---|
| `boardlink.py` | The debug link, which the other tools use: nice_cpu's `debugger/nicelink.py`, over TCP to `niceemu --link` and on the UART, with the board's own links over TCP to its Ethernet port and to `make cosim`. It puts nice_cpu's `debugger/` on the path, so the tools import it first. |
| `cli.py` | The messages, the exit codes, and the `--listen` option that the subcommands share. |
| `load.py` | `nicemon.py load`: loads a `.bin` file into cleared memory and starts it, or with `--hold` leaves the core held in reset. With `--monitor`, it runs a program at `0x40000` under the monitor in the ROM, and with `--bas` it types a BASIC program's text into the ROM's BASIC and runs it. With `--basic`, it puts an image of BASIC into BASIC's part of the ROM. |
| `run.py` | `nicemon.py run`: runs a program on the board and prints what `niceemu` prints, for diffing, also one under the monitor with `--monitor`, and a BASIC program's text with `--bas`. |
| `mon.py` | `nicemon.py mon`: an interactive shell on the link: memory, registers, pause, step, breakpoints, and the console. It is nice_cpu's `debugger/nicedbg.py` with the board's links. |
| `view.py` | `nicemon.py view`: shows the board's screen in a web browser, and types on the board from there. It serves the page of `tools/view/`, sends it the words of the screen that changed, and takes its keys. |
| `screen.py` | The words of the board's screen, with its fonts, palettes, and sprites, read over the link: in one pause for `screenshot.py`, and a part at a time for `view.py`. |
| `websock.py` | The handshake and the frames of a WebSocket, for `view.py` and its test. |
| `sdcard.py` | `nicemon.py sd`: lists, copies, writes, and deletes the files of the folder `NICE` on the board's SD card, and of the folders inside it by their paths, with no PC slot, makes the folder and those inside it, deletes an empty folder inside it, and formats a card as FAT32. `hwtest.py` reads the card with it. |
| `sdnbd.py` | `nicemon.py nbd`: serves the board's SD card as a block device over NBD, so that Linux mounts it as a folder, all of the card, for the file manager. |
| `flash.py` | `nicemon.py flash`: writes a bitstream into the Nexys4DDR's flash, or a core file into a slot of the MEGA65's, from which the board starts. |
| `tftpd.py` | `nicemon.py tftpd`: a TFTP server for BASIC's `LOAD` and `DIR`, which also lists the files of its folder for a name with `*` or `?`, and with `--write` for its `SAVE` and `BSAVE`. |
| `jtag.py` | The JTAG cable of the board's UART, and the check that the board is the one a bitstream or core file was built for, which `hwtest.py` and `flash.py` use. |
| `spiflash.py` | The MEGA65's flash through openFPGALoader's bridge, which `flash.py` uses to clear the protection of its sectors. It needs pyftdi. |
| `tcppeer.py` | A TCP peer of its own on `niceemu`'s frames, with a script for each port, and for each connection it opens to a port where the board listens, for `tcptest.py`, `httptest.py`, `weathertest.py`, and `basic/test/web.py`, the test of BASIC's `HTTP$`. |
| `sshpeer.py` | SSH clients and hosts on `tcppeer.py`'s connections for `sshtest.py`, `sshcltest.py`, `basic/test/ssh.py`, and `basic/test/sshcl.py`: `Ssh`, a client of raw packets with `cryptography`, which checks the server's signature, and breaks the protocol in the ways that the server must refuse, `SshHost`, a host of raw packets for the ROM's client, which breaks it in the ways that the client must refuse, `Bridge`, which joins a socket of the PC, from OpenSSH's `ssh`, to a connection to the board, and `OpenSsh` and `Sshd`, which run OpenSSH's `ssh` and `sshd`. `hwtest.py` runs `Sshd` too. `host_card` makes a card image with a host key in `NICE/SSH`. |
| `tlspeer.py` | TLS 1.3 servers on `tcppeer.py`'s connections for `tlstest.py`: one of Python's `ssl` over memory, with its key log, an echo and a page, and `Raw`, one of its own records, which breaks the protocol in the ways that the client must refuse, and sends the chains of `chains()`. It makes the certificates with `cryptography`, good and bad, and a card image with the test's root in `NICE/ROOTS` (`root_card`). |
