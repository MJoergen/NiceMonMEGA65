#!/usr/bin/env python3
"""Put the WAV files of BASIC's test wav on a card (issue #178).

Usage: test/wav_card.py IMG

IMG is a copy of ../monitor/build/fat/super.img, a FAT32 image with the
folder NICE. The script writes these files into NICE with mtools' mcopy:
- M8.WAV: 8-bit mono at 8000 Hz, a square of 1000 Hz for 1 second,
  8000 samples, more than the player's FIFO of 4096.
- S8.WAV: 8-bit stereo, a square of 2000 Hz for 0.25 seconds.
- M16.WAV: 16-bit mono, a square of 4000 Hz for 0.25 seconds.
- S16.WAV: 16-bit stereo, a square of 1000 Hz for 0.25 seconds, with a
  LIST chunk of an odd size, and its pad byte, before its fmt chunk.
- F17.WAV: 8-bit mono, a square of 500 Hz for 0.25 seconds, whose fmt
  chunk has 17 bytes, an odd size, and its pad byte.
- SHORT.WAV: 8-bit mono whose data chunk says 4000 bytes, and has 100.
- RATE.WAV: 16-bit mono at 500 Hz, below the player's rates.
- FLOAT.WAV: format 3, floating point, which is no PCM.
- B24.WAV: 24 bits a sample.
- NODATA.WAV: a fmt chunk and no data chunk.
- NOTWAV.WAV: text.
All are at 8000 Hz but RATE.WAV, so that niceemu's --pcm-wav has one
rate. Only the Python standard library is used.
"""

import os
import struct
import subprocess
import sys
import tempfile

RATE = 8000


def square(n: int, period: int, high: int, low: int) -> list[int]:
    """n values of a square wave of period samples."""
    return [high if i % period < period // 2 else low for i in range(n)]


def riff(*chunks: bytes) -> bytes:
    """A RIFF file of the form WAVE with these chunks."""
    body = b"WAVE" + b"".join(chunks)
    return b"RIFF" + struct.pack("<I", len(body)) + body


def chunk(name: bytes, data: bytes, size: int | None = None) -> bytes:
    """A chunk, with its pad byte when its size is odd."""
    pad = b"\0" if len(data) % 2 else b""
    return name + struct.pack("<I", len(data) if size is None else size) + data + pad


def fmt(tag: int, channels: int, rate: int, bits: int,
        extra: bytes = b"") -> bytes:
    """A fmt chunk of 16 bytes, and those of extra after them."""
    align = channels * bits // 8
    return chunk(b"fmt ", struct.pack("<HHIIHH", tag, channels, rate,
                                      rate * align, align, bits) + extra)


def files() -> dict[str, bytes]:
    """The names and the contents of the files."""
    m8 = bytes(square(RATE, 8, 0xFF, 0x00))
    s8 = bytes(b for v in square(RATE // 4, 4, 0xF0, 0x10) for b in (v, 0x80))
    m16 = b"".join(struct.pack("<h", v)
                   for v in square(RATE // 4, 2, 0x4000, -0x4000))
    s16 = b"".join(struct.pack("<hh", v, -v)
                   for v in square(RATE // 4, 8, 0x2000, -0x2000))
    f17 = bytes(square(RATE // 4, 16, 0xE0, 0x20))
    return {
        "M8.WAV": riff(fmt(1, 1, RATE, 8), chunk(b"data", m8)),
        "S8.WAV": riff(fmt(1, 2, RATE, 8), chunk(b"data", s8)),
        "M16.WAV": riff(fmt(1, 1, RATE, 16), chunk(b"data", m16)),
        "S16.WAV": riff(chunk(b"LIST", b"INFOISFTlavf"[:11]),
                        fmt(1, 2, RATE, 16), chunk(b"data", s16)),
        "F17.WAV": riff(fmt(1, 1, RATE, 8, b"\0"), chunk(b"data", f17)),
        "SHORT.WAV": riff(fmt(1, 1, RATE, 8),
                          chunk(b"data", bytes(square(100, 8, 0xC0, 0x40)), 4000)),
        "RATE.WAV": riff(fmt(1, 1, 500, 16), chunk(b"data", bytes(100))),
        "FLOAT.WAV": riff(fmt(3, 1, RATE, 32), chunk(b"data", bytes(100))),
        "B24.WAV": riff(fmt(1, 1, RATE, 24), chunk(b"data", bytes(99))),
        "NODATA.WAV": riff(fmt(1, 1, RATE, 8)),
        "NOTWAV.WAV": b"This is no WAV file.\r\n",
    }


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: wav_card.py IMG")
    img = sys.argv[1]
    with tempfile.TemporaryDirectory() as tmp:
        for name, data in files().items():
            path = os.path.join(tmp, name)
            with open(path, "wb") as f:
                f.write(data)
            subprocess.run(["mcopy", "-i", img, path, f"::NICE/{name}"],
                           check=True)


if __name__ == "__main__":
    main()
