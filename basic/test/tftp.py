#!/usr/bin/env python3
"""Run BASIC's LOAD and DIR from a TFTP server, and its SAVE and BSAVE
to one, in niceemu, against frames of --eth-in.

Usage: test/tftp.py NICEEMU ROM.bin EXPECTED OUT

Each run has --step-time, so that it takes the same steps each time, and
the port that udp_open picks from the microseconds is the same in each
run with the input RUN: IP "10.0.0.9", LOAD "prog.bin", "10.0.0.2", DUMP
0x41000, 4, and HALT. The first run, none, has only the server's ARP reply: the monitor
sends the RRQ TFTP_TRIES times and says that the server did not answer.
The script takes the client's port from its RRQ and builds the frames of
the next runs with it, each line waiting for the frames sent before it
(nice_cpu's DEVICES.md §7), from the server 10.0.0.2 with the TID 3456:
- ok: PROG, 40 lines of .bin text in two blocks, with a CR LF line, an
  empty line, a line that is skipped, and a last line with no LF. After
  the RRQ, a datagram of another host, which is passed over, so the RRQ
  goes again a second later; then DATA 1. After ACK 1, a DATA 2 of
  another TID, which is passed over, so ACK 1 goes again; then DATA 1
  again, which is answered with ACK 1 again; then DATA 2. Each comes
  alone, as the poll holds one datagram for the endpoint, and drops a
  second that comes with it.
- lost: no answer to the first RRQ, which is sent again; DATA 1; no
  answer to ACK 1, which is sent again; DATA 2.
- error: an ERROR 1, File not found, to the RRQ.
- half: DATA 1, and an ERROR 2, Access violation, after ACK 1, so the
  summary of the lines of block 1 comes before the error (issue #151,
  L4).
- exact: a file of 512 bytes, 25 lines ended by CR LF and 37 empty
  lines, whose DATA 2 is empty.
- empty: an empty file, one empty DATA 1.
The runs list, with the input LIST, CLS and DIR "10.0.0.2", "*.bin", and port,
with PORT, LOAD "prog.bin", "10.0.0.2:6969", have ports of their own, which a run
with only the ARP reply gives first: list gets a listing as
tools/lib/tftpd.py sends it, which is shown, and port gets the first block
of PROG from the RRQ to port 6969. The listing has a name in UTF-8, whose
bytes from 0x80 are dropped, one with a control code and a DEL, which
are dropped too, so that no 0x7F goes to a terminal, and a line of 81
characters, of which 77 are shown; names with a blank, with no size,
and digits alone. The input then reads the colors of each row's name and
size from the screen with PEEK.
The runs bas and basbad, with the inputs BAS and BASBAD, have ports of
their own too: bas loads a program's text, games/prog.BAS, as LOAD
"games/prog", "10.0.0.2" asks for it, with lines ended by CR LF, shows
with CD that the card's current folder stays NICE (issue #218), and
lists and runs it (issue #60); basbad gets a text whose second line has
no number, which ends the load there, and shows the line, with the
first line loaded.
The runs of the writes (issue #155) have ports of their own too, each
from a run with only the ARP reply, which is the run wnone: its WRQ
goes TFTP_TRIES times, and the SAVE says that the server did not
answer. The text of a program of 4 lines of 128 bytes, each 10 REM and
120 x, is 512 bytes, and one of 8 such lines 1024. After the WRQ, the
server's ACK 0, from the TID 3456, comes in each but wnone and wref:
- w0: BSAVE of 0 words, an empty DATA 1, and its ACK.
- w512: SAVE of 512 bytes, DATA 1 of 512 bytes, and an empty DATA 2.
- w1024: SAVE of 1024 bytes. DATA 1 gets no answer, as if it was lost,
  and is sent again, which an ACK 1 of another TID answers, which is
  passed over, so DATA 1 goes a third time, and gets its ACK. DATA 2
  gets an ACK 1 again, which is passed over, so DATA 2 goes again, and
  gets its ACK; then the empty DATA 3.
- werr: BSAVE of 300 words, whose DATA 1 gets an ERROR 3, Disk full,
  which ends it, with no summary.
- wref: SAVE, whose WRQ gets an ERROR 2, as tools/lib/tftpd.py without
  --write sends it.
- wbrk: SAVE of 4 lines and a CTRL-C typed after it, which LIST takes
  at its first line, so the SAVE ends with Break, and an ERROR 0, Break,
  goes to the TID, so that the server drops the file.
The run trap has a port of its own too, and the input TRAP, a program
whose TRAP takes the failure of its LOAD (issue #158): an ERROR 1, File
not found, with a message of 116 characters, of which DS$ keeps the
first 87, File not found in ER, and 64, the TFTP error, in DS.
The run args has the input ARGS, with no frames: a DIR with no IP
address after a LOAD of a word below HIMEM, which keeps the program
typed after it, the servers that are not, the lines that are no
statements, LOAD and SAVE with no IP address, and LOAD and BSAVE to a
server that does not answer ARP.
Each run's console output, up to the halt, and the frames sent, 16 bytes
a row with the client's port as pp pp, and the IPv4 identification and
checksum as ii ii and cc cc, as they change with the steps of the code,
are written to OUT and compared with EXPECTED. The script also checks
each frame's IPv4 checksum, that the identification counts up by one
from frame to frame, and
that each TFTP packet comes from the port of the first RRQ or WRQ, the RRQs
and the WRQs to port 69, or 6969 in the run port, and the ACKs, the
DATA, and the ERRORs to the TID. Exits with status 1 when a check fails.
Only the Python standard library is used.
"""

import os
import struct
import subprocess
import sys
import tempfile
from typing import List, Optional, Tuple

MAC = bytes.fromhex("024E49434500")      # the station's after reset
SERVER_MAC = bytes.fromhex("0A0000000002")
RUN = b'ip "10.0.0.9"\rload "prog.bin", "10.0.0.2"\rdump 0x41000, 4\rhalt\r'
LIST = (b'ip "10.0.0.9"\rcls: dir "10.0.0.2", "*.bin"\r'
        b'for r = 0 to 9: a = 0xffff0000 + 80 * r: '
        b'print hex$(peek(a)); " "; hex$(peek(a + 34)): next\rhalt\r')
PORT = b'ip "10.0.0.9"\rload "prog.bin", "10.0.0.2:6969"\rdump 0x41000, 4\rhalt\r'
BAS = b'ip "10.0.0.9"\rload "games/prog", "10.0.0.2"\rcd\rlist\rrun\rhalt\r'
BASBAD = b'ip "10.0.0.9"\rload "bad", "10.0.0.2"\rlist\rhalt\r'
BAS_TEXT = b'10 print "from tftp"\r\n20 end\r\n'
BASBAD_TEXT = b'10 print "before"\nx\n20 print "after"\n'
TRAP = (b'ip "10.0.0.9"\r10 trap 100\r20 load "nope.bin", "10.0.0.2"\r30 end\r'
        b'100 print er, el, ds, err$(er)\r110 print ds$\r120 print len(ds$)\r'
        b'run\rhalt\r')
TRAP_TEXT = b"File not found: " + b"x" * 100
ARGS = (b'load\r41000 1\r\r10 print "kept"\rdir "10.0.0.2"\rlist\r'
        b'load "a.bin", "x"\rload "a.bin", 10\rdir "10.0.0.2", "a", "b"\r'
        b'load "a.bin", "10.0.0.256"\rload "a.bin", "10.0.0.2x"\r'
        b'load "a.bin", "10.0.0.2:"\rload "a.bin", "10.0.0.2:0"\r'
        b'load "a.bin", "10.0.0.2:65536"\rload "a.bin", "10.0.0.2:6x"\r'
        b'dir "10.0.0.2" "*"\rload "a.txt", "10.0.0.2"\r'
        b'load "a.bin", "10.0.0.2"\rdir "10.0.0.2"\rsave "a", "10.0.0.2"\r'
        b'ip "10.0.0.9"\rload "a.bin", "10.0.0.3"\r'
        b'bsave "a", 0x41000, 1, "10.0.0.3"\rhalt\r')
REM_LINES = b"".join(b"%d rem %s\r" % (10 * (n + 1), b"x" * 120) for n in range(8))
W0 = b'ip "10.0.0.9"\rbsave "e", 0x41000, 0, "10.0.0.2"\rhalt\r'
W512 = b'ip "10.0.0.9"\r' + REM_LINES[:4 * 128] + b'save "t512", "10.0.0.2"\rhalt\r'
W1024 = b'ip "10.0.0.9"\r' + REM_LINES + b'save "t1024", "10.0.0.2"\rhalt\r'
WERR = b'ip "10.0.0.9"\rbsave "w", 0x41000, 300, "10.0.0.2"\rhalt\r'
WREF = b'ip "10.0.0.9"\rsave "t", "10.0.0.2"\rhalt\r'
WBRK = (b'ip "10.0.0.9"\r' + REM_LINES[:4 * 128] + b'save "t", "10.0.0.2"\r\x03'
        b'halt\r')
LISTING = b"".join(f"{n:<24} {size:>10}\n".encode() for n, size in (
    ("demo.bin", 41022), ("hello.bin", 13374), ("a-long-name-of-a-program.bin", 7),
    ("bl\u00e5b\u00e6r.bin", 12), ("ctl\x01del\x7f.bin", 3),
    ("a-name-of-70-characters-" + "x" * 42 + ".bin", 1234567890),
    ("Game 2.BAS", 5), ("old.rom", 80))) + b"tune.wav\n123\n"
STEPS = 40_000_000
TID = 3456
PORT_AT = 34                             # the client's port in a frame sent
ID_AT = 18                               # the IPv4 identification in a frame
SUM_AT = 24                              # and the IPv4 header's checksum


def ip(text: str) -> bytes:
    return bytes(int(n) for n in text.split("."))


def checksum(header: bytes) -> int:
    total: int = sum(struct.unpack(f">{len(header) // 2}H", header))
    while total >> 16:
        total = (total & 0xFFFF) + (total >> 16)
    return ~total & 0xFFFF


def datagram(port: int, data: bytes, src: str = "10.0.0.2", sport: int = TID) -> str:
    """A datagram to the client's port, as a line of --eth-in."""
    udp = struct.pack(">HHHH", sport, port, 8 + len(data), 0) + data
    hdr = struct.pack(">BBHHHBBH4s4s", 0x45, 0, 20 + len(udp), 0, 0, 64, 17,
                      0, ip(src), ip("10.0.0.9"))
    hdr = hdr[:10] + struct.pack(">H", checksum(hdr)) + hdr[12:]
    return (MAC + SERVER_MAC + b"\x08\x00" + hdr + udp).hex()


def data(port: int, block: int, payload: bytes, sport: int = TID) -> str:
    return datagram(port, struct.pack(">HH", 3, block) + payload, sport=sport)


def ack(port: int, block: int, sport: int = TID) -> str:
    return datagram(port, struct.pack(">HH", 4, block), sport=sport)


def error(port: int, code: int, text: bytes) -> str:
    return datagram(port, struct.pack(">HH", 5, code) + text + b"\x00")


WRITES = (("w0", W0), ("w512", W512), ("w1024", W1024), ("werr", WERR),
          ("wref", WREF), ("wbrk", WBRK))


def write_in(name: str, port: int) -> List[str]:
    """The lines of --eth-in of the run of a write, but wnone, after the
    ARP reply, to the client's port."""
    return {
        "w0": ["2:" + ack(port, 0), "3:" + ack(port, 1)],
        "w512": ["2:" + ack(port, 0), "3:" + ack(port, 1), "4:" + ack(port, 2)],
        "w1024": [
            "2:" + ack(port, 0),
            "# DATA 1 is lost; after it again: an ACK 1 of another TID",
            "4:" + ack(port, 1, sport=TID + 1),
            "5:" + ack(port, 1),
            "# after DATA 2: ACK 1 again; after DATA 2 again: ACK 2",
            "6:" + ack(port, 1),
            "7:" + ack(port, 2),
            "8:" + ack(port, 3)],
        "werr": ["2:" + ack(port, 0), "3:" + error(port, 3, b"Disk full")],
        "wref": ["2:" + error(port, 2, b"Writing is not allowed: tftpd --write allows it")],
        "wbrk": ["2:" + ack(port, 0)],
    }[name]


def arp_reply() -> str:
    return (MAC + SERVER_MAC + b"\x08\x06" + bytes.fromhex("0001080006040002")
            + SERVER_MAC + ip("10.0.0.2") + MAC + ip("10.0.0.9")).hex()


def prog() -> bytes:
    """40 lines in 692 bytes that write 9000 to 9025, with the edits of
    the header."""
    lines = [f"{0x41000 + i:08X} {i * 0x01010101:08X}\n".encode() for i in range(37)]
    lines[3] = lines[3].replace(b"\n", b"\r\n")
    lines.insert(10, b"\n")
    lines.insert(20, b"90XX 1\n")
    lines.append(b"00041025 FFFFFFFF")
    text = b"".join(lines)
    assert 512 < len(text) < 1024, len(text)
    return text


def run(emu: str, monitor: str, inp: bytes, eth_in: Optional[str], tmp: str,
        name: str) -> Tuple[List[str], List[bytes]]:
    """The console output of a run, and its frames sent."""
    path = os.path.join(tmp, name + ".input")
    with open(path, "wb") as f:
        f.write(inp)
    out = os.path.join(tmp, name + ".out")
    args = [emu, "-n", str(STEPS), "--step-time", "-i", path, "--eth-out", out]
    if eth_in is not None:
        path = os.path.join(tmp, name + ".in")
        with open(path, "w") as f:
            f.write(eth_in)
        args += ["--eth-in", path]
    res = subprocess.run(args + [monitor], capture_output=True)
    text = res.stdout.decode("latin-1").replace("\r", "").split("\n")
    lines: List[str] = []
    for line in text:
        if line.startswith("Halted (HALT)"):
            break
        lines.append(line)
    lines.append(f"exit {res.returncode}")
    with open(out) as f:
        frames = [bytes.fromhex(line) for line in f if line.strip()]
    return lines, frames


def show(frames: List[bytes]) -> List[str]:
    rows = []
    for n, frame in enumerate(frames):
        rows.append(f"frame {n + 1}, {len(frame)} bytes")
        ipv4 = frame[12:14] == b"\x08\x00"
        text = ["pp" if PORT_AT <= i < PORT_AT + 2 and ipv4
                else "ii" if ID_AT <= i < ID_AT + 2 and ipv4
                else "cc" if SUM_AT <= i < SUM_AT + 2 and ipv4
                else f"{b:02x}" for i, b in enumerate(frame)]
        for at in range(0, len(text), 16):
            rows.append(f"{at:03x}  " + " ".join(text[at:at + 16]))
    return rows


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(str(__doc__).split("\n\n")[1])
    emu, monitor, expected, out = sys.argv[1:]
    fails = 0

    def check(name: str, ok: bool) -> None:
        nonlocal fails
        print(f"[{'PASS' if ok else 'FAIL'}] {name}")
        fails += not ok

    report: List[str] = []
    with tempfile.TemporaryDirectory() as tmp:
        lines, frames = run(emu, monitor, RUN, "1:" + arp_reply() + "\n", tmp, "none")
        udp = [f for f in frames if f[12:14] == b"\x08\x00"]
        check("tftp none: an RRQ sent", len(udp) > 0)
        if not udp:
            sys.exit(1)
        port: int = struct.unpack(">H", udp[0][PORT_AT:PORT_AT + 2])[0]
        runs = [("none", lines, frames)]
        port_of = {"none": port}
        text = prog()
        first, second = text[:512], text[512:]
        ok_in = "\n".join([
            "1:" + arp_reply(),
            "# after the RRQ: another host's datagram; after the RRQ again: DATA 1",
            "2:" + datagram(port, struct.pack(">HH", 3, 1) + first, src="10.0.0.3"),
            "3:" + data(port, 1, first),
            "# after ACK 1: DATA 2 of another TID; after ACK 1 again: DATA 1 again",
            "4:" + data(port, 2, b"00041000 DEADBEEF\n", sport=TID + 1),
            "5:" + data(port, 1, first),
            "# after ACK 1 once more: DATA 2",
            "6:" + data(port, 2, second),
            ""])
        runs.append(("ok", *run(emu, monitor, RUN, ok_in, tmp, "ok")))
        lost_in = "\n".join([
            "1:" + arp_reply(),
            "3:" + data(port, 1, first),
            "5:" + data(port, 2, second),
            ""])
        runs.append(("lost", *run(emu, monitor, RUN, lost_in, tmp, "lost")))
        err_in = "\n".join([
            "1:" + arp_reply(),
            "2:" + datagram(port, struct.pack(">HH", 5, 1) + b"File not found\x00"),
            ""])
        runs.append(("error", *run(emu, monitor, RUN, err_in, tmp, "error")))
        half_in = "\n".join([
            "1:" + arp_reply(),
            "2:" + data(port, 1, first),
            "3:" + datagram(port, struct.pack(">HH", 5, 2) + b"Access violation\x00"),
            ""])
        runs.append(("half", *run(emu, monitor, RUN, half_in, tmp, "half")))
        exact = b"".join(f"{0x41000 + i:08X} {i:08X}\r\n".encode() for i in range(25)) + b"\n" * 37
        assert len(exact) == 512
        exact_in = "\n".join([
            "1:" + arp_reply(),
            "2:" + data(port, 1, exact),
            "3:" + data(port, 2, b""),
            ""])
        runs.append(("exact", *run(emu, monitor, RUN, exact_in, tmp, "exact")))
        empty_in = "\n".join(["1:" + arp_reply(), "2:" + data(port, 1, b""), ""])
        runs.append(("empty", *run(emu, monitor, RUN, empty_in, tmp, "empty")))
        for name, inp, payload in (("list", LIST, LISTING), ("port", PORT, first),
                                   ("bas", BAS, BAS_TEXT), ("basbad", BASBAD, BASBAD_TEXT)):
            _, probe = run(emu, monitor, inp, "1:" + arp_reply() + "\n", tmp, name + "0")
            sent = [f for f in probe if f[12:14] == b"\x08\x00"]
            check(f"tftp {name}: an RRQ sent", len(sent) > 0)
            if not sent:
                sys.exit(1)
            at: int = struct.unpack(">H", sent[0][PORT_AT:PORT_AT + 2])[0]
            port_of[name] = at
            eth_in = "\n".join(["1:" + arp_reply(), "2:" + data(at, 1, payload[:500]), ""])
            runs.append((name, *run(emu, monitor, inp, eth_in, tmp, name)))
        _, probe = run(emu, monitor, TRAP, "1:" + arp_reply() + "\n", tmp, "trap0")
        sent = [f for f in probe if f[12:14] == b"\x08\x00"]
        check("tftp trap: an RRQ sent", len(sent) > 0)
        if not sent:
            sys.exit(1)
        port_of["trap"] = struct.unpack(">H", sent[0][PORT_AT:PORT_AT + 2])[0]
        trap_in = "\n".join(["1:" + arp_reply(), "2:" + error(port_of["trap"], 1, TRAP_TEXT), ""])
        runs.append(("trap", *run(emu, monitor, TRAP, trap_in, tmp, "trap")))
        for name, inp in WRITES:
            _, probe = run(emu, monitor, inp, "1:" + arp_reply() + "\n", tmp, name + "0")
            sent = [f for f in probe if f[12:14] == b"\x08\x00"]
            check(f"tftp {name}: a WRQ sent", len(sent) > 0)
            if not sent:
                sys.exit(1)
            port_of[name] = struct.unpack(">H", sent[0][PORT_AT:PORT_AT + 2])[0]
            if name == "wref":
                port_of["wnone"] = port_of[name]
                runs.append(("wnone", *run(emu, monitor, inp, "1:" + arp_reply() + "\n",
                                           tmp, "wnone")))
        for name, inp in WRITES:
            eth_in = "\n".join(["1:" + arp_reply(), *write_in(name, port_of[name]), ""])
            runs.append((name, *run(emu, monitor, inp, eth_in, tmp, name)))
        runs.append(("args", *run(emu, monitor, ARGS, None, tmp, "args")))

    for name, lines, frames in runs:
        report.append(f"== {name}")
        report += lines
        report += show(frames)
        udp = [f for f in frames if f[12:14] == b"\x08\x00"]
        sums = [checksum(f[14:34]) == 0 for f in udp]
        check(f"tftp {name}: the IPv4 checksums", all(sums))
        ids = [struct.unpack(">H", f[ID_AT:ID_AT + 2])[0] for f in udp]
        check(f"tftp {name}: the identification counts up by one",
              all((b - a) & 0xFFFF == 1 for a, b in zip(ids, ids[1:])))
        check(f"tftp {name}: DF clear", all(f[20:22] == b"\0\0" for f in udp))
        ports = {struct.unpack(">H", f[PORT_AT:PORT_AT + 2])[0] for f in udp}
        check(f"tftp {name}: one client port, its probe's",
              name == "args" or ports == {port_of.get(name, port)})
        dst = [struct.unpack(">HH", f[36:38] + f[42:44]) for f in udp]
        rrq = 6969 if name == "port" else 69
        if name.startswith("w"):
            check(f"tftp {name}: WRQs to port 69, DATA and ERRORs to the TID",
                  all((d, op) in ((69, 2), (TID, 3), (TID, 5)) for d, op in dst))
            sizes = [len(f) - 46 for f in udp if f[42:44] == b"\x00\x03"]
            want = {"w0": [0], "w512": [512, 0], "w1024": [512] * 3 + [512] * 2 + [0],
                    "werr": [512], "wnone": [], "wref": [], "wbrk": []}[name]
            check(f"tftp {name}: the sizes of the DATA {want}", sizes == want)
        else:
            check(f"tftp {name}: RRQs to port {rrq}, ACKs to the TID",
                  all((d, op) in ((rrq, 1), (TID, 4)) for d, op in dst))
    with open(out, "w") as f:
        f.write("\n".join(report) + "\n")
    try:
        with open(expected) as f:
            same = f.read() == "\n".join(report) + "\n"
    except FileNotFoundError:
        same = False
    check(f"tftp: the output as {os.path.basename(expected)}", same)
    if not same:
        subprocess.run(["diff", expected, out])
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
