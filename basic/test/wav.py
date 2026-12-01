#!/usr/bin/env python3
"""The envelope of a WAV file of niceemu's --wav, for BASIC's test of the sound.

Usage: wav.py FILE.wav

Prints the left channel in windows of 50 ms from the first sample that
is not 0: each window's peak, and its frequency from the rises through
0, a window of silence as silence, and a run of equal windows once with
its count. With --step-time the samples are the same in every run, so
make test compares this text with test/snd.expected.
"""

import struct
import sys
import wave

WINDOW_MS = 50


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: wav.py FILE.wav")
    with wave.open(sys.argv[1]) as w:
        rate = w.getframerate()
        n = w.getnframes()
        frames = w.readframes(n)
    left = struct.unpack(f"<{2 * n}h", frames)[0::2]
    first = next((i for i, x in enumerate(left) if x != 0), n)
    print(f"wav: {rate} Hz, {n} samples, the first sound at sample {first}")
    step = rate * WINDOW_MS // 1000
    rows: list[str] = []
    for i in range(first, n - step + 1, step):
        seg = left[i:i + step]
        peak = max(abs(x) for x in seg)
        if peak == 0:
            rows.append("silence")
            continue
        rises = sum(1 for a, b in zip(seg, seg[1:]) if a < 0 <= b)
        rows.append(f"peak {peak:5d}, {rises * 1000 // WINDOW_MS:5d} Hz")
    t = 0
    k = 0
    while k < len(rows):
        j = k
        while j < len(rows) and rows[j] == rows[k]:
            j += 1
        count = f" x{j - k}" if j - k > 1 else ""
        print(f"{t:6d} ms {rows[k]}{count}")
        t += (j - k) * WINDOW_MS
        k = j


if __name__ == "__main__":
    main()
