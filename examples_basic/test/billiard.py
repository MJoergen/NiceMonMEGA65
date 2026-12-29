#!/usr/bin/env python3
"""Play billiard.bas in niceemu over the debug link, and check the balls.

    billiard.py ROM_TEST

It runs "niceemu --link 0 --step-rate 8000000 --input FILE ROM_TEST", where
FILE types examples_basic/billiard.bas into BASIC, runs it, and starts the
game. A write watchpoint on the position of the last sprite that the game
writes in each frame, the shadow of ball 15, stops it once a frame. At each
stop the bot here compares the sprites with a model of the game, holds
keys down with writes to 0xFFFC0000 (nice_cpu's DEVICES.md section 14, and
issue #216), and goes on, so each run is the same.

The model is the physics of Ball.rb, the game in Ruby that billiard.bas is
a port of, in doubles as BASIC's, so every ball must be where the model has
it in every frame, to the pixel that a rounding may differ by. The checks:

- the first shot turns the aim, shoots at full power, and pots a ball or
  more, which go to the tray, with the balls checked in each frame, also
  while the game is paused, and the sprites of the aim before the shot and
  after it,
- Q moves the balls one step in a pause,
- Z puts the balls back,
- a shot that is let down to nothing with cursor down moves no ball,
- a shot into a pocket puts the cue ball back on its spot,
- ESC ends the game with the text shown and no sprite.

A failure prints what it got, and the status is 1.
"""

import math
import os
import re
import subprocess
import sys
import tempfile
import time

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "tools"))

from lib.boardlink import HOLD, PAUSE, RAM, Link, Tcp  # noqa: E402
# After boardlink, which puts nice_cpu's debugger/ on the path
from nicelink import WCH_WRITE  # noqa: E402

NICEEMU = os.path.join(REPO, "nice_cpu", "emulator", "zig-out", "bin", "niceemu")
GAME = os.path.join(REPO, "examples_basic", "billiard.bas")

SPRITES = 0xFFFD0000        # a position and a control word of each sprite
COLORS = 0xFFFD1000         # 16 words of colors of each sprite
KEYS = 0xFFFC0000           # the keys held down, a bit each
MODE = 0xFFFFFF87
STEP_RATE = "8000000"
# The sprites (billiard.bas, line 6040), and the USB HID IDs of the keys
SPOT, AFTERS, BALLS, WHITES, REDS, SHADOWS = 0, 1, 2, 18, 46, 56
P, Q, Z, ESC, SPACE, RIGHT, LEFT, DOWN, SHIFT = 19, 20, 29, 41, 44, 79, 80, 81, 225
TURN_1, TURN_2 = 13, 50     # the frames of turning that pot a ball, and the cue ball
SETTLE = 2000               # more frames than a shot takes

CORNERS = [(26, 0), (0, 26), (774, 0), (800, 26), (800, 374), (774, 400),
           (26, 400), (0, 374), (379, 0), (421, 0), (379, 400), (421, 400)]
ENDS = [(0, -26), (-26, 0), (800, -26), (826, 0), (826, 400), (800, 426),
        (0, 426), (-26, 400), (384, -25), (416, -25), (384, 425), (416, 425)]
POCKETS = [(-4, -4), (804, -4), (804, 404), (-4, 404), (400, -17), (400, 417)]


class Table:
    """The balls, as Ball.rb and Billiard.rb of the Ruby game move them."""

    def __init__(self) -> None:
        self.x = [600.0] + [110 + 19.1 * i for i in range(5) for _ in range(5 - i)]
        self.y = [200.0] + [156.0 + 11 * i + 22 * j for i in range(5) for j in range(5 - i)]
        self.vx, self.vy = [0.0] * 16, [0.0] * 16
        self.potted: list[int] = []
        self.cue_potted = 0
        self.aim = math.pi

    def bounce(self, n: int, dx: float, dy: float) -> None:
        """Ball n off a point at rest that is (dx, dy) before it"""
        d2 = dx * dx + dy * dy
        if d2 < 121:
            t = self.vx[n] * dx + self.vy[n] * dy
            if t < 0:
                self.vx[n] -= 2 * t / d2 * dx
                self.vy[n] -= 2 * t / d2 * dy

    def move(self, n: int) -> None:
        self.x[n] += self.vx[n]
        self.y[n] += self.vy[n]
        x, y = self.x[n], self.y[n]
        if 26 < y < 374 and (x > 789 and self.vx[n] > 0 or x < 11 and self.vx[n] < 0):
            self.vx[n] = -self.vx[n]
        if (26 < x < 378 or 422 < x < 774) and (
                y > 389 and self.vy[n] > 0 or y < 11 and self.vy[n] < 0):
            self.vy[n] = -self.vy[n]
        for (x1, y1), (x2, y2) in zip(CORNERS, ENDS):
            u, v = x2 - x1, y2 - y1
            s = ((x - x1) * u + (y - y1) * v) / (u * u + v * v)
            if 0 < s < 1:
                self.bounce(n, x - x1 - s * u, y - y1 - s * v)
        for x1, y1 in CORNERS:
            self.bounce(n, x - x1, y - y1)
        for hx, hy in POCKETS:
            if (self.x[n] - hx) ** 2 + (self.y[n] - hy) ** 2 < 289:
                self.vx[n] = self.vy[n] = 0.0
                if n == 0:
                    self.x[0], self.y[0] = 600.0, 200.0
                    self.cue_potted += 1
                else:
                    self.x[n], self.y[n] = 10 + 22.5 * len(self.potted), -100.0
                    self.potted.append(n)
        speed = self.vx[n] ** 2 + self.vy[n] ** 2
        slow = math.sqrt(0.995 if speed > 0.25 else 0.96) if speed >= 1e-8 else 0.0
        self.vx[n] *= slow
        self.vy[n] *= slow

    def step(self) -> None:
        for n in range(16):
            if self.vx[n] or self.vy[n]:
                self.move(n)
        for n in range(15):
            for j in range(n + 1, 16):
                dx, dy = self.x[n] - self.x[j], self.y[n] - self.y[j]
                d2 = dx * dx + dy * dy
                if d2 < 484:
                    t = (self.vx[n] - self.vx[j]) * dx + (self.vy[n] - self.vy[j]) * dy
                    if t < 0:
                        t /= d2
                        self.vx[n] -= t * dx
                        self.vy[n] -= t * dy
                        self.vx[j] += t * dx
                        self.vy[j] += t * dy

    def shoot(self, pull: float) -> None:
        self.vx[0] += math.cos(self.aim) * pull * 0.02
        self.vy[0] += math.sin(self.aim) * pull * 0.02

    def turn(self, held: int) -> None:
        """The aim after another frame of cursor right, the held-th"""
        self.aim += min(2, 0.1 + 0.03 * held) * math.pi / 180

    def at_rest(self) -> bool:
        return not any(self.vx) and not any(self.vy)

    def first(self) -> tuple[float, int]:
        """How far the cue ball goes along the aim, and the ball it meets
        first, or 0 for a rail or a pocket"""
        ax, ay = math.cos(self.aim), math.sin(self.aim)
        best, ball = 900.0, 0
        for n in range(1, 16):
            dx, dy = self.x[n] - self.x[0], self.y[n] - self.y[0]
            along, off = dx * ax + dy * ay, dx * ay - dy * ax
            if n not in self.potted and along > 0 and abs(off) < 22:
                there = max(0.0, along - math.sqrt(484 - off * off))
                if there < best:
                    best, ball = there, n
        return best, ball


def pixel(x: float, y: float) -> tuple[int, int]:
    """The place of (x, y) of the table on the sprites' grid"""
    return math.floor((x + 40) * 8 / 11 + 0.5), math.floor(y * 8 / 11 + 110.5)


class Game:
    """The game in niceemu, stopped once a frame, beside the model."""

    def __init__(self, link: Link) -> None:
        self.link, self.table = link, Table()
        self.wrong: list[str] = []
        self.frame = 0
        link.control(HOLD | RAM)
        link.set_watches([(SPRITES + 2 * (SHADOWS + 15), WCH_WRITE)])
        link.control(RAM | HOLD)
        self.next_stop()

    def next_stop(self) -> None:
        n = len(self.link.watches)
        self.link.control(RAM)
        while len(self.link.watches) == n:
            if not self.link.poll(60.0) and len(self.link.watches) == n:
                sys.exit("FAIL billiard: no frame in a minute")
        self.frame += 1

    def keys(self, *keys: int) -> None:
        words = [0] * 8
        for key in keys:
            words[key // 32] |= 1 << key % 32
        self.link.write(KEYS, words)

    def sprite(self, n: int) -> tuple[int, int, int]:
        """The center of sprite n, and its control word"""
        place, control = self.link.read(SPRITES + 2 * n, 2)
        x, y = ((v ^ 0x8000) - 0x8000 + 16 for v in (place & 0xFFFF, place >> 16))
        return x, y, control

    def check(self) -> None:
        """The sprites of the 16 balls against the model"""
        words = self.link.read(SPRITES + 2 * BALLS, 32)
        for n in range(16):
            x, y = ((v ^ 0x8000) - 0x8000 + 16
                    for v in (words[2 * n] & 0xFFFF, words[2 * n] >> 16))
            want = pixel(self.table.x[n], self.table.y[n])
            if max(abs(x - want[0]), abs(y - want[1])) > 1 or not words[2 * n + 1] >> 31:
                self.fail(f"ball {n} is at ({x}, {y}), and not at {want}")

    def fail(self, text: str) -> None:
        self.wrong.append(f"frame {self.frame}: {text}")

    def go(self, frames: int, *keys: int, steps: int = 2) -> None:
        """Frames with the keys held, each with steps of the model"""
        self.keys(*keys)
        for _ in range(frames):
            for _ in range(steps):
                self.table.step()
            self.next_stop()
            if len(self.wrong) < 5:
                self.check()

    def turn(self, frames: int) -> None:
        for held in range(1, frames + 1):
            self.table.turn(held)
        self.go(frames, RIGHT)
        self.go(1)

    def shoot(self) -> None:
        """A shot at full power, up to the frame that lets it go"""
        self.go(121, SPACE)
        self.table.shoot(300)
        self.go(1)

    def settle(self) -> None:
        for _ in range(SETTLE):
            if self.table.at_rest():
                return
            self.go(1)
        self.fail("the balls of the model still roll")

    def check_aim(self, pull: float) -> None:
        """The lines of the aim, shown in the frame before, and the ball that
        they meet, in green"""
        t = self.table
        reach, ball = t.first()
        ax, ay = math.cos(t.aim), math.sin(t.aim)
        whites = [self.sprite(WHITES + i) for i in range(28)]
        reds = [self.sprite(REDS + i) for i in range(10)]
        for name, line, sign, length in (("white", whites, 1, reach * 8 / 11),
                                         ("red", reds, -1, pull * 8 / 11)):
            shown = [s for s in line if s[2] >> 31]
            if len(shown) != math.ceil(length / 24):
                self.fail(f"the {name} line of {length:.1f} has {len(shown)} sprites")
            if shown:
                x, y, _ = shown[-1]
                far = sign * (length - 12) * 11 / 8
                want = pixel(t.x[0] + far * ax, t.y[0] + far * ay)
                if max(abs(x - want[0]), abs(y - want[1])) > 1:
                    self.fail(f"the {name} line ends at ({x}, {y}), and not at {want}")
        green = self.link.read_word(COLORS + 16 * (BALLS + ball) + 1) == 0x00FF00
        if ball == 0 or not green:
            self.fail(f"the aim meets ball {ball}, which is green: {green}")
        ex, ey = t.x[0] + reach * ax, t.y[0] + reach * ay
        x, y, control = self.sprite(SPOT)
        want = pixel((ex + t.x[ball]) / 2, (ey + t.y[ball]) / 2)
        if not control >> 31 or max(abs(x - want[0]), abs(y - want[1])) > 1:
            self.fail(f"the black spot is at ({x}, {y}), and not at {want}")
        # Off the ball, the cue ball goes on at a right angle to the line
        # between the two, so the middle of its way of 40 is 20 along that
        nx, ny = (t.x[ball] - ex) / 22, (t.y[ball] - ey) / 22
        side = math.copysign(1, ax * -ny + ay * nx)
        x, y, control = self.sprite(AFTERS)
        want = pixel(ex - side * ny * 20, ey + side * nx * 20)
        if not control >> 31 or max(abs(x - want[0]), abs(y - want[1])) > 1:
            self.fail(f"the way after the hit is at ({x}, {y}), and not at {want}")

    def check_no_aim(self) -> None:
        for n in [SPOT, AFTERS, *range(WHITES, SHADOWS)]:
            if self.sprite(n)[2] >> 31:
                self.fail(f"sprite {n} of the aim shows while the balls roll")


def play(link: Link) -> list[str]:
    """Plays the shots, and returns what is wrong"""
    game = Game(link)
    game.go(3)

    # The first shot, with a pause in it, and a step in the pause
    game.turn(TURN_1)
    game.go(60, SPACE)
    game.go(1, SPACE)
    game.check_aim(150)
    game.go(60, SPACE)
    game.table.shoot(300)
    game.go(1)
    game.go(60)
    game.check_no_aim()
    game.go(5, P, steps=0)
    game.go(5, steps=0)
    game.go(1, Q, steps=1)
    game.go(5, Q, steps=0)
    game.go(1, steps=0)
    game.go(5, P)
    game.settle()
    game.go(2)
    potted = game.table.potted
    if not potted:
        game.fail("the first shot pots no ball in the model")
    for n in potted:
        color = link.read_word(COLORS + 16 * (SHADOWS + n) + 1)
        if color != 0x24180E:
            game.fail(f"the shadow of ball {n} in the tray is {color:06X}")
    if not game.sprite(WHITES)[2] >> 31:
        game.fail("no aim after the shot")

    # The balls back, a shot let down to nothing, and the cue ball potted
    game.table = Table()
    game.go(2, Z)
    game.go(1)
    game.go(20, SPACE)
    game.go(30, SPACE, DOWN)
    game.go(5)
    game.turn(TURN_2)
    game.shoot()
    game.settle()
    if game.table.cue_potted == 0:
        game.fail("the second shot does not pot the cue ball in the model")
    print(f"billiard: {game.frame} frames, balls {', '.join(map(str, potted))} potted")

    # The end
    game.keys(ESC)
    link.set_watches([])
    for _ in range(50):
        link.control(RAM)
        time.sleep(0.2)
        link.control(PAUSE | RAM)       # only a paused core shows its sprites
        if link.read_word(SPRITES + 2 * BALLS + 1) == 0 and link.read_word(MODE) & 0xFF == 0:
            break
    else:
        game.fail("ESC does not end the game")
    return game.wrong


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit(f"usage: {sys.argv[0]} ROM_TEST")
    with open(GAME, "rb") as f:
        text = f.read() + b"RUN\n "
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
                sys.exit("FAIL billiard: niceemu --link did not name its port")
            link = Link(Tcp(int(m.group(1))))
            try:
                wrong = play(link)
            finally:
                link.close()
        finally:
            emu.terminate()
            emu.wait()
    for line in wrong:
        print(f"FAIL billiard: {line}")
    if wrong:
        sys.exit(1)
    print("PASS billiard")


if __name__ == "__main__":
    main()
