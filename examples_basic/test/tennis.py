#!/usr/bin/env python3
"""Play tennis.bas in niceemu over the debug link, and check the game.

    tennis.py ROM_TEST

It runs "niceemu --link 0 --step-rate 8000000 --input FILE ROM_TEST", where FILE
types examples_basic/tennis.bas into BASIC and runs it. A write watchpoint
on the position of sprite 2, which the game's handler writes last in each
frame, stops the game once a frame. At each stop the bot here reads the
sprites, holds Left or Right with a write to the keys held down
(nice_cpu's DEVICES.md section 14, and issue #216), and goes on. It acts
only at the stops, so with --step-rate each run is the same.

The bot computes where the ball comes down on its half, with the game's
physics, and then which point of its semicircle to hit it with, so that
the ball comes down farthest from the computer's player. The game's
random turns of the ball, of up to 2 degrees, are all that it does not
know.

Between the points it holds Up too, so that the player jumps.

The checks: the player moves as the keys say, 4 pixels a frame, it jumps
50 pixels high, only with Up, and lands on the ground, the computer jumps
too, and as high, the bot wins the game, and the rows of the score and of the keys read as the
score of the end says.

Then it presses 2 and plays a game of two players, in which player 1 runs
away from each ball and player 2 stands still. Each player's keys move
that player alone, and player 2 wins 7 to 0. Last, it presses 1, and the
computer plays again. A failure prints what it got, and the status is 1.
"""

import math
import os
import re
import subprocess
import sys
import tempfile
from typing import NamedTuple, Optional

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "tools"))

from lib.boardlink import HOLD, RAM, Link, Tcp  # noqa: E402
# After boardlink, which puts nice_cpu's debugger/ on the path
from nicelink import WCH_WRITE  # noqa: E402

NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
GAME = os.path.join(REPO, "examples_basic", "tennis.bas")

SPRITES = 0xFFFD0000        # a position and a control word of each sprite
KEYS_0 = 0xFFFC0000         # the keys held down 0x00 to 0x1F
KEYS_2 = 0xFFFC0002         # the keys held down 0x40 to 0x5F
SCREEN = 0xFFFF0000
LEFT, RIGHT, UP = 1 << 16, 1 << 15, 1 << 18     # 0x50, 0x4F, and 0x52 in KEYS_2
KEY_A, KEY_D, KEY_W, KEY_1, KEY_2 = 1 << 4, 1 << 7, 1 << 26, 1 << 30, 1 << 31

# The game's constants (tennis.bas, lines 110 to 165), in pixels and frames
GRAV, SPEED, AIM, JUMP = 0.08, 4, 6, 50
BALL, PLAYER = 8, 16
WALL_L, WALL_R, CEILING, GROUND = 8, 632, 32, 480
NET_L, NET_R, NET_TOP, MIDDLE = 312, 328, 384, 320
P1_L, P1_R = WALL_L + PLAYER, NET_L - PLAYER
P2_L, P2_R = NET_R + PLAYER, WALL_R - PLAYER
REACH = BALL + PLAYER
# The steps of a second: the game's work takes some 80000 steps of the
# 133333 of a frame then, so the ball moves in each frame, as on a board.
STEP_RATE = "8000000"
MAX_FRAMES = 60000          # some 16 minutes of play
FALL_MAX = 500
SETTLE = 3                  # frames before a hit in which the bot stands still
TURN = math.radians(2)      # the most that the game turns the ball


class Ball(NamedTuple):
    x: float
    y: float
    vx: float
    vy: float


def bounce(b: Ball, x: float, y: float, r: float) -> Ball:
    """The ball off a circle of radius r at (x, y) that does not move."""
    d = math.hypot(b.y - y, b.x - x) or 1.0
    nx, ny = (b.x - x) / d, (b.y - y) / d
    vn = min(0.0, b.vx * nx + b.vy * ny)
    return Ball(x + nx * r, y + ny * r, b.vx - 2 * vn * nx, b.vy - 2 * vn * ny)


def step(b: Ball) -> Ball:
    """The ball a tenth of a frame later, with the walls and the net, as
    lines 870 to 1160 of the game, without the random turn."""
    vx, vy = b.vx, b.vy + GRAV / 10
    x, y = b.x + vx / 10, b.y + vy / 10
    if x < WALL_L + BALL:
        x, vx = WALL_L + BALL, abs(vx)
    if x > WALL_R - BALL:
        x, vx = WALL_R - BALL, -abs(vx)
    if y < CEILING + BALL:
        y, vy = CEILING + BALL, abs(vy)
    if y > NET_TOP:
        if NET_L - BALL < x <= MIDDLE:
            x, vx = NET_L - BALL, -abs(vx)
        elif MIDDLE < x < NET_R + BALL:
            x, vx = NET_R + BALL, abs(vx)
    elif NET_L <= x <= NET_R:
        if y > NET_TOP - BALL:
            y, vy = NET_TOP - BALL, -abs(vy)
    else:
        for corner in (NET_L, NET_R):
            if math.hypot(y - NET_TOP, x - corner) < BALL:
                return bounce(Ball(x, y, vx, vy), corner, NET_TOP, BALL)
    return Ball(x, y, vx, vy)


def fall(b: Ball, cx: float) -> tuple[Ball, int, float]:
    """The ball when it has come down to the height of a hit from straight
    above, the frames until then, and where the computer's player is then
    that was at cx, as PROCAI of the game moves it. After FALL_MAX frames
    the ball is still up, as one that bounces on top of the net would be
    for ever without the game's random turns."""
    for frame in range(FALL_MAX):
        aim = b.x + AIM if b.x > MIDDLE - 40 else (P2_L + P2_R) / 2
        cx = max(P2_L, min(P2_R, cx + max(-SPEED, min(SPEED, aim - cx))))
        for _ in range(10):
            b = step(b)
            if b.vy > 0 and b.y >= GROUND - REACH:
                return b, frame, cx
    return b, FALL_MAX, cx


def turned(b: Ball, angle: float) -> Ball:
    """The ball with its way turned, as PROCJITTER of the game does"""
    c, s = math.cos(angle), math.sin(angle)
    return Ball(b.x, b.y, b.vx * c - b.vy * s, b.vx * s + b.vy * c)


def plan(b: Ball, px: float, cx: float) -> Optional[float]:
    """Where the player at px is to stand for the ball b, with the computer's
    player at cx, or None when the ball does not come down on this half."""
    down, frames, cx = fall(b, cx)
    if down.x > MIDDLE or frames == FALL_MAX:
        return None
    if frames < SETTLE:
        return px
    best, target = -math.inf, down.x
    for off in range(-16, 17, 4):
        x = max(P1_L, min(P1_R, down.x - off))
        if abs(x - px) > SPEED * frames:
            continue
        hit = down
        while hit.y < GROUND and math.hypot(hit.y - GROUND, hit.x - x) > REACH:
            hit = step(hit)
        if hit.y >= GROUND:
            continue
        worth = math.inf
        for angle in (-TURN, 0.0, TURN):
            there, time, cx_then = fall(turned(bounce(hit, x, GROUND, REACH), angle), cx)
            # How far from the computer's player it comes down at worst, or
            # that it stays on this half
            far = there.x > MIDDLE and time < FALL_MAX
            worth = min(worth, abs(there.x - cx_then) if far else -1.0)
        if worth > best:
            best, target = worth, x
    return target


class Jumps:
    """The jumps of one player, from its height in each frame."""

    def __init__(self, name: str) -> None:
        self.name = name
        self.count = 0
        self.top = self.was = GROUND

    def frame(self, y: int) -> Optional[str]:
        """Takes the height, and returns what is wrong with a jump that ends."""
        if y < GROUND and self.was == GROUND:
            self.count += 1
            self.top = y
        self.top, landed = min(self.top, y), y == GROUND and self.was < GROUND
        self.was = y
        if y > GROUND or landed and abs(GROUND - JUMP - self.top) > 1:
            return f"{self.name} jumped to {self.top} and came down to {y}"
        return None


class Bot:
    """It sees the ball once a frame, in whole pixels, and gives the keys."""

    def __init__(self) -> None:
        self.seen: list[tuple[int, int]] = []
        self.target: float = (P1_L + P1_R) / 2

    def ball(self) -> Ball:
        """The ball now, with its speed over the frames seen since it last
        turned."""
        n = len(self.seen) - 1
        (x0, y0), (x, y) = self.seen[0], self.seen[-1]
        return Ball(x + 0.5, y + 0.5, (x - x0) / n, (y - y0) / n + GRAV * n / 2)

    def keys(self, ball: Optional[tuple[int, int]], px: int, cx: int) -> int:
        if ball is None:
            self.seen = []
            self.target = (P1_L + P1_R) / 2
        else:
            if len(self.seen) > 2:
                b = self.ball()
                if abs(b.x + b.vx - ball[0]) > 2 or abs(b.y + b.vy - ball[1]) > 2:
                    self.seen = self.seen[-1:]      # it turned
            self.seen.append(ball)
            n = len(self.seen)
            if n == 5 or n > 5 and n % 20 == 0:
                target = plan(self.ball(), px, cx)
                self.target = (P1_L + P1_R) / 2 if target is None else target
        if px - self.target > 2:
            return LEFT
        if self.target - px > 2:
            return RIGHT
        return 0


def next_stop(link: Link) -> None:
    """The game on to its next write of sprite 2's position"""
    n = len(link.watches)
    link.control(RAM)
    while len(link.watches) == n:
        if not link.poll(20.0) and len(link.watches) == n:
            sys.exit("FAIL tennis: no frame in 20 seconds")


def row(link: Link, n: int) -> str:
    return "".join(chr(w & 0x7F) if 32 <= w & 0xFF < 127 else "."
                   for w in link.read(SCREEN + 80 * n, 80))


def play(link: Link) -> list[str]:
    """Plays a game, prints its end, and returns what is wrong with it."""
    link.control(HOLD | RAM)
    link.set_watches([(SPRITES + 4, WCH_WRITE)])
    link.control(RAM | HOLD)
    bot, wrong = Bot(), []
    keys, px_was, moves = 0, 0, 0
    you, cpu = Jumps("the player"), Jumps("the computer")
    for frame in range(MAX_FRAMES):
        next_stop(link)
        ball, (px, py), (cx, cy) = positions(link)
        if frame and px != px_was:
            moves += 1
            if abs(px - px_was) > SPEED + 1:    # in whole pixels
                wrong.append(f"frame {frame}: the player went from {px_was} to {px}")
        px_was = px
        if py < GROUND and you.was == GROUND and not keys & UP:
            wrong.append(f"frame {frame}: the player jumped without the key")
        wrong += [f"frame {frame}: {w}" for w in (you.frame(py), cpu.frame(cy)) if w]
        if ball is None:
            m = re.search(r"(YOU|CPU) WINS? (\d)-(\d)", row(link, 0))
            if m:
                print(f"tennis: {m.group(0)} after {frame} frames")
                wrong += [f"{j.name} never jumped" for j in (you, cpu) if not j.count]
                return wrong + check_end(link, m, moves)
        now = bot.keys(ball, px, cx) | (UP if ball is None else 0)
        if now != keys:
            keys = now
            link.write(KEYS_2, [keys])
            if link.read_word(KEYS_2) != keys:
                return wrong + ["the link's write of the keys is not read back"]
    return wrong + [f"no end of the game in {MAX_FRAMES} frames: {row(link, 0)}"]


def positions(link: Link) -> tuple[Optional[tuple[int, int]], tuple[int, int], tuple[int, int]]:
    """Where the ball, or None, and the two players are at a stop"""
    words = link.read(SPRITES, 6)
    ball, p1, p2 = [((w & 0xFFFF) + 16, (w >> 16) + 16) for w in words[::2]]
    return ball if words[1] >> 31 else None, p1, p2


def hold(link: Link, letters: int, cursor: int, frames: int) -> None:
    """Holds these keys alone, for so many frames"""
    link.write(KEYS_0, [letters])
    link.write(KEYS_2, [cursor])
    for _ in range(frames):
        next_stop(link)


def two_players(link: Link) -> list[str]:
    """A game of two players after the first game, and then one player again"""
    wrong = []
    hold(link, KEY_2, 0, 3)
    hold(link, 0, 0, 3)
    top, keys = row(link, 0), row(link, 31)
    if not top.startswith(" P1 0 ") or not top.rstrip().endswith(" 0 P2"):
        wrong.append(f"the row of the score for two: {top!r}")
    if not keys.startswith(" P1 A D W  P2 ...  1 2: PLAYERS"):
        wrong.append(f"the row of the keys for two: {keys!r}")
    # The keys, and how they move player 1 and player 2 in x, and in y
    for name, letters, cursor, want in (
            ("A", KEY_A, 0, (-1, 0, 0, 0)), ("D", KEY_D, 0, (1, 0, 0, 0)),
            ("W", KEY_W, 0, (0, -1, 0, 0)), ("Left", 0, LEFT, (0, 0, -1, 0)),
            ("Right", 0, RIGHT, (0, 0, 1, 0)), ("Up", 0, UP, (0, 0, 0, -1)),
            ("A, W, Right, and Up", KEY_A | KEY_W, RIGHT | UP, (-1, -1, 1, -1))):
        hold(link, 0, 0, 60)            # until both stand on the ground
        _, p1, p2 = positions(link)
        hold(link, letters, cursor, 8)
        _, q1, q2 = positions(link)
        got = tuple((b > a) - (b < a) for a, b in zip(p1 + p2, q1 + q2))
        if got != want:
            wrong.append(f"{name} moved the players by {got}, not {want}")
    hold(link, KEY_2, 0, 3)             # from 0 to 0 again
    hold(link, 0, 0, 3)
    for frame in range(MAX_FRAMES):
        ball, (x, _), _ = positions(link)
        m = re.search(r"(P1|P2) WINS (\d)-(\d)", row(link, 0)) if ball is None else None
        if m:
            print(f"tennis: {m.group(0)} after {frame} frames")
            if m.groups() != ("P2", "7", "0"):
                wrong.append(f"player 1 ran away, and {m.group(0)}")
            break
        # To the middle between the points, and then to the farther end
        aim = (P1_L + P1_R) // 2 if ball is None else P1_R if ball[0] < 160 else P1_L
        hold(link, KEY_A if x - aim > 2 else KEY_D if aim - x > 2 else 0, 0, 1)
    else:
        wrong.append(f"no end of the game of two: {row(link, 0)}")
    hold(link, KEY_1, 0, 3)
    hold(link, 0, 0, 3)
    top = row(link, 0)
    if not top.startswith(" YOU 0 ") or not top.rstrip().endswith(" 0 CPU"):
        wrong.append(f"the row of the score for one again: {top!r}")
    seen = set()
    for _ in range(6000):               # it waits until the ball comes over
        next_stop(link)
        seen.add(positions(link)[2][0])
        if len(seen) > 1:
            break
    else:
        wrong.append("the computer does not move after 1")
    return wrong


def check_end(link: Link, m: re.Match[str], moves: int) -> list[str]:
    wrong = []
    you, cpu = m.group(2), m.group(3)
    if m.group(1) == "CPU":
        you, cpu = cpu, you
        wrong.append("the computer won")
    top, keys = row(link, 0), row(link, 31)
    if not top.startswith(f" YOU {you} ") or not top.rstrip().endswith(f" {cpu} CPU"):
        wrong.append(f"the row of the score: {top!r}")
    if not re.match(r" ... A D W: MOVE  1 2: PLAYERS  O: ONLINE  N: NEW  P: PAUSE  M: MUSIC  Q: QUIT *$", keys):
        wrong.append(f"the row of the keys: {keys!r}")
    if moves < 100:
        wrong.append(f"the player moved in {moves} frames only")
    return wrong


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(f"usage: {sys.argv[0]} ROM_TEST")
    with open(GAME, "rb") as f:
        text = f.read() + b"RUN\n"
    with tempfile.NamedTemporaryFile(suffix=".in") as typed:
        typed.write(text.replace(b"\n", b"\r"))
        typed.flush()
        emu = subprocess.Popen(
            [NICEEMU, "--link", "0", "--step-rate", STEP_RATE, "--input", typed.name, sys.argv[1]],
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        try:
            assert emu.stderr is not None
            m = re.search(rb"link: port (\d+)", emu.stderr.readline())
            if not m:
                sys.exit("FAIL tennis: niceemu --link did not name its port")
            link = Link(Tcp(int(m.group(1))))
            try:
                wrong = play(link)
                wrong += two_players(link)
            finally:
                link.close()
        finally:
            emu.terminate()
            emu.wait()
    for line in wrong:
        print(f"FAIL tennis: {line}")
    if wrong:
        sys.exit(1)
    print("PASS tennis")


if __name__ == "__main__":
    main()
