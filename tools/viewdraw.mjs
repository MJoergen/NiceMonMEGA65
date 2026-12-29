// The page's drawing without a browser, for tools/viewtest.py: draws the
// updates of nicemon.py view as the page does, with tools/view/draw.mjs.
//
//   node tools/viewdraw.mjs UPDATES ON OFF
//
// UPDATES has the updates, each after its length in bytes, 32 bits with
// the low byte first. ON and OFF get the picture in the two halves of the
// blink, 1280x1024 pixels of the bytes R, G, B, and A.

import { readFileSync, writeFileSync } from "node:fs";
import { Screen } from "./view/draw.mjs";

const [updates, on, off] = process.argv.slice(2);
const data = readFileSync(updates);
const screen = new Screen();
for (let at = 0; at < data.length;) {
  const n = data.readUInt32LE(at);
  at += 4;
  // A copy, as an update of the WebSocket is an ArrayBuffer of its own
  screen.apply(new Uint8Array(data.subarray(at, at + n)).buffer);
  at += n;
}
for (const [path, half] of [[on, true], [off, false]]) {
  writeFileSync(path, new Uint8Array(screen.draw(half).buffer));
}
