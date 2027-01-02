// The board's screen, kept as its words and drawn from them.
//
// The bridge of nicemon.py view sends the words that changed, by the
// addresses of nice_cpu's DEVICES.md: the screen's registers, the screen
// as the display shows it, from 0xFFFF0000, the fonts, the palette, and
// the sprites. draw() makes the picture of 1280x1024 pixels that niceemu
// --snap writes of the same words (its frame.zig), as picture() of
// tools/screenshot.py does.
//
// It uses nothing of the browser, so tools/viewtest.py runs it in
// Node.js too (viewdraw.mjs), and compares its pixels with niceemu's.

export const WIDTH = 1280;
export const HEIGHT = 1024;

const COLS = 80, ROWS = 32, CELL_W = 16, CELL_H = 32;

// The memories, each from an address, with its number of words
const REGS = 0xFFFFFF80, SCREEN = 0xFFFF0000, FONTS = 0xFFFE0000;
const PALETTE = 0xFFFD2000, SPRITES = 0xFFFD0000;
const SPR_PAL = 0xFFFD1000, SPR_BMP = 0xFFFD4000, ROW_PALS = 0xFFFD3000;
const SIZES = [[REGS, 8], [SCREEN, 40960], [FONTS, 16384], [PALETTE, 256],
               [ROW_PALS, 512], [SPRITES, 256], [SPR_PAL, 2048], [SPR_BMP, 16384]];

// The screen's registers, from REGS: the cursor's state, column, and row,
// the font base, and the mode word
const CUR_STATE = 0, CUR_COL = 1, CUR_ROW = 2, FONT_BASE = 6, MODE = 7;
const CUR_SHOW = 0x40, CUR_BLINK = 0x20, CUR_SMALL = 0x10, SMALL_LINES = 4;
const TEXT = 0, CHUNKY = 1, BITMAP = 2, HIRES = 3;
const MODE_SPRITES = 0x100, MODE_ATTRS = 0x200;
// Each row of the high-resolution mode has 16 colors of its own
const MODE_ROW_PALS = 0x400;
// The attributes of a word of the text, and the rows of the underline
const UNDERLINE = 1 << 8, BLINK = 1 << 20, UNDER_FIRST = 28, UNDER_LAST = 29;

const SPRITE_COUNT = 128, SPRITE_SIZE = 32;
const SHOW = 1 << 31, BIT8 = 1 << 13, BEHIND = 1 << 12;
const MAGNIFY_Y = 1 << 11, MAGNIFY_X = 1 << 10;
const MIRROR_Y = 1 << 9, MIRROR_X = 1 << 8;
const WIDTH_SHIFT = 14, HEIGHT_SHIFT = 21;

// A pixel as a canvas has it, the bytes R, G, B, and A, in a word whose
// low byte comes first
const OPAQUE = 0xFF000000;

// The pixel of a color 0x00RRGGBB of a palette
function rgb24(w) {
  return (OPAQUE | (w & 0xFF) << 16 | w & 0xFF00 | w >>> 16 & 0xFF) >>> 0;
}

// The pixel of the 12 bits of a color of the screen, 0xRGB
function rgb12(c) {
  return (OPAQUE | (c & 15) * 0x11 << 16 | (c >>> 4 & 15) * 0x11 << 8 |
          (c >>> 8 & 15) * 0x11) >>> 0;
}

// The 12 bits of a color with the attributes on: its blue has 3 bits
function blue3(c) {
  return c & 0xFFE | c >>> 3 & 1;
}

// The column of a sprite's image that each column of the grid that the
// sprite covers shows, or the row for each row: size of them, its width or
// its height, or with size 0 as many as the image has, or twice as many
// when magnified
function spriteLines(size, magnify, mirror) {
  const n = size || SPRITE_SIZE * (magnify ? 2 : 1);
  const lines = Array.from({length: n}, (_, k) => Math.floor(k * SPRITE_SIZE / n));
  return mirror ? lines.reverse() : lines;
}

export class Screen {
  constructor() {
    this.memory = new Map(SIZES.map(([addr, n]) => [addr, new Uint32Array(n)]));
    this.pixels = new Uint32Array(WIDTH * HEIGHT);
    // Whether a pixel is foreground, which hides a sprite behind it
    this.fore = new Uint8Array(WIDTH * HEIGHT);
  }

  // Takes an update of the bridge, an ArrayBuffer: runs of words, each
  // after its address and its number of words, the low byte of each first
  apply(buffer) {
    const view = new DataView(buffer);
    let at = 0;
    while (at < buffer.byteLength) {
      const addr = view.getUint32(at, true), n = view.getUint32(at + 4, true);
      at += 8;
      const [first] = SIZES.find(([a, size]) => addr >= a && addr + n <= a + size);
      const words = this.memory.get(first);
      for (let i = 0; i < n; i++, at += 4) {
        words[addr - first + i] = view.getUint32(at, true);
      }
    }
  }

  // The mode, whether the sprites show, and whether the text has its
  // attributes. A word that is no mode shows the text.
  mode() {
    const word = this.memory.get(REGS)[MODE];
    const mode = (word & ~(MODE_SPRITES | MODE_ATTRS | MODE_ROW_PALS)) >>> 0;
    if (mode > HIRES) return [TEXT, false, false];
    return [mode, (word & MODE_SPRITES) !== 0,
            mode === TEXT && (word & MODE_ATTRS) !== 0];
  }

  // Whether the picture has anything that blinks
  blinks() {
    const [mode, , attrs] = this.mode();
    if (mode !== TEXT) return false;
    const state = this.memory.get(REGS)[CUR_STATE];
    if ((state & CUR_SHOW) && (state & CUR_BLINK)) return true;
    return attrs && this.memory.get(SCREEN).subarray(0, COLS * ROWS)
      .some((w) => w & BLINK);
  }

  // Draws the picture into this.pixels, and returns it. blinkOn is the
  // half of the blink that shows the cursor.
  draw(blinkOn) {
    const [mode, sprites, attrs] = this.mode();
    if (mode === CHUNKY) {
      this.drawBlocks(160, (words, i) => words[i] >>> 20, rgb12);
    } else if (mode === BITMAP) {
      const colors = this.memory.get(PALETTE).map(rgb24);
      this.drawBlocks(320, (words, i) => words[i >> 2] >>> 8 * (i & 3) & 255,
                      (v) => colors[v]);
    } else if (mode === HIRES) {
      const colors = this.memory.get(PALETTE).map(rgb24);
      const rows = this.memory.get(REGS)[MODE] & MODE_ROW_PALS
        ? this.memory.get(ROW_PALS) : new Uint32Array(512);
      this.drawBlocks(640, (words, i) => words[i >> 3] >>> 4 * (i & 7) & 15,
                      (v, row) => colors[16 * (rows[row] & 15) + v]);
    } else {
      this.drawText(attrs, blinkOn);
    }
    if (sprites) this.drawSprites();
    return this.pixels;
  }

  // The modes of pixels: cols pixels in a row, whose value is
  // value(words, i), each a square of the picture, in color(value, row)
  drawBlocks(cols, value, color) {
    const words = this.memory.get(SCREEN), size = WIDTH / cols;
    for (let y = 0, i = 0; y < HEIGHT; y += size) {
      const line = y * WIDTH;
      for (let x = line; x < line + WIDTH; x += size, i++) {
        const v = value(words, i);
        this.pixels.fill(color(v, y / size), x, x + size);
        this.fore.fill(v ? 1 : 0, x, x + size);
      }
      for (let r = 1; r < size; r++) {
        this.pixels.copyWithin(line + r * WIDTH, line, line + WIDTH);
        this.fore.copyWithin(line + r * WIDTH, line, line + WIDTH);
      }
    }
  }

  drawText(attrs, blinkOn) {
    const regs = this.memory.get(REGS), words = this.memory.get(SCREEN);
    const fonts = this.memory.get(FONTS);
    const font = regs[FONT_BASE] === FONTS ? 0 : 256 * CELL_H;
    const state = regs[CUR_STATE];
    const cursor = (state & CUR_SHOW) && (blinkOn || !(state & CUR_BLINK)) &&
      regs[CUR_COL] < COLS && regs[CUR_ROW] < ROWS
      ? regs[CUR_ROW] * COLS + regs[CUR_COL] : -1;
    const swapFrom = state & CUR_SMALL ? CELL_H - SMALL_LINES : 0;
    for (let i = 0; i < COLS * ROWS; i++) {
      const w = words[i];
      let fg = w >>> 8 & 0xFFF, bg = w >>> 20;
      if (attrs) [fg, bg] = [blue3(fg), blue3(bg)];
      const colors = [rgb12(bg), rgb12(fg)];
      const under = attrs && (w & UNDERLINE);
      const hidden = attrs && !blinkOn && (w & BLINK);
      let at = Math.floor(i / COLS) * CELL_H * WIDTH + i % COLS * CELL_W;
      for (let r = 0; r < CELL_H; r++, at += WIDTH) {
        let bits = fonts[font + (w & 255) * CELL_H + r];
        if (under && r >= UNDER_FIRST && r <= UNDER_LAST) bits = 0xFFFF;
        if (hidden) bits = 0;
        const swap = i === cursor && r >= swapFrom ? 1 : 0;
        for (let x = 0; x < CELL_W; x++) {
          const on = bits >>> (CELL_W - 1 - x) & 1;
          this.fore[at + x] = on;
          this.pixels[at + x] = colors[on ^ swap];
        }
      }
    }
  }

  // Sprite 127 first, so that a lower number is in front, each pixel a
  // square of 2x2 pixels, and value 0 transparent. Where a sprite behind
  // the foreground meets it, the picture shows again, over the sprites
  // drawn before too.
  drawSprites() {
    const regs = this.memory.get(SPRITES), bitmaps = this.memory.get(SPR_BMP);
    const palettes = this.memory.get(SPR_PAL).map(rgb24);
    const colors = this.memory.get(PALETTE).map(rgb24);
    const below = this.pixels.slice();
    for (let n = SPRITE_COUNT - 1; n >= 0; n--) {
      const ctl = regs[2 * n + 1];
      if (!(ctl & SHOW)) continue;
      const x0 = regs[2 * n] << 16 >> 16, y0 = regs[2 * n] >> 16;
      const cols = spriteLines(ctl >>> WIDTH_SHIFT & 0x7F, ctl & MAGNIFY_X,
                               ctl & MIRROR_X);
      const rows = spriteLines(ctl >>> HEIGHT_SHIFT & 0x7F, ctl & MAGNIFY_Y,
                               ctl & MIRROR_Y);
      const bit8 = (ctl & BIT8) !== 0, behind = (ctl & BEHIND) !== 0;
      const bitmap = 128 * (ctl & (bit8 ? 0x7E : 0x7F));
      for (let h = 0; h < rows.length; h++) {
        const gy = y0 + h;
        if (gy < 0 || gy >= HEIGHT / 2) continue;
        const r = rows[h];
        for (let g = 0; g < cols.length; g++) {
          const gx = x0 + g;
          if (gx < 0 || gx >= WIDTH / 2) continue;
          const c = cols[g];
          const v = bit8
            ? bitmaps[bitmap + 8 * r + (c >> 2)] >>> 8 * (c & 3) & 255
            : bitmaps[bitmap + 4 * r + (c >> 3)] >>> 28 - 4 * (c & 7) & 15;
          if (v === 0) continue;
          const color = bit8 ? colors[v] : palettes[16 * n + v];
          const at = 2 * gy * WIDTH + 2 * gx;
          for (const p of [at, at + 1, at + WIDTH, at + WIDTH + 1]) {
            this.pixels[p] = behind && this.fore[p] ? below[p] : color;
          }
        }
      }
    }
  }
}
