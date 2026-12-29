// The page of nicemon.py view: the picture on a canvas, and the keys.
//
// draw.mjs has the words of the screen and draws them. The bridge
// (tools/lib/view.py) sends the words that changed as binary messages,
// and its status as JSON. The page answers each update with "taken", so
// that a slow connection is sent fewer, and sends the keys.

import { HEIGHT, Screen, WIDTH } from "./draw.mjs";

const BLINK_TIME = 250;     // half a blink, in ms, as in niceemu's window
const RETRY_TIME = 1000;    // until the page connects again
const TAKEN_OVER = 4001;    // websock.py: another page shows the screen

const canvas = document.getElementById("canvas");
const typed = document.getElementById("typed");
const bar = document.getElementById("bar");
const line = document.getElementById("status");
const context = canvas.getContext("2d", { alpha: false });
const image = context.createImageData(WIDTH, HEIGHT);
const imageWords = new Uint32Array(image.data.buffer);

let socket = null;
let screen = new Screen();
let changed = false;        // the picture is to be drawn again
let lastBlink = true;

function send(message) {
  if (socket && socket.readyState === WebSocket.OPEN) {
    socket.send(JSON.stringify(message));
  }
}

// The picture

function draw(now) {
  requestAnimationFrame(draw);
  const blink = Math.floor(now / BLINK_TIME) % 2 === 0;
  if (blink !== lastBlink && screen.blinks()) changed = true;
  lastBlink = blink;
  if (!changed) return;
  changed = false;
  imageWords.set(screen.draw(blink));
  context.putImageData(image, 0, 0);
}

function connect() {
  socket = new WebSocket(`ws://${location.host}/socket`);
  socket.binaryType = "arraybuffer";
  socket.onopen = () => {
    screen = new Screen();
    line.textContent = "Connected";
    sendVisible();
  };
  socket.onmessage = (event) => {
    if (typeof event.data === "string") {
      showStatus(JSON.parse(event.data));
      return;
    }
    screen.apply(event.data);
    changed = true;
    send({ type: "taken" });
  };
  socket.onclose = (event) => {
    if (event.code === TAKEN_OVER) {
      line.textContent = "Another page shows the screen now. " +
        "Reload this one to show it here.";
      return;
    }
    line.textContent = "Not connected: is nicemon.py view running?";
    setTimeout(connect, RETRY_TIME);
  };
}

function showStatus(status) {
  if (status.type !== "status") return;
  const keys = status.keys ? "" : ". This core shows no keys held down";
  line.textContent = `The core is ${status.core}. The view paused it for ` +
    `${status.paused.toFixed(1)}% of the time, for ` +
    `${status.pictures.toFixed(1)} pictures a second${keys}`;
}

function sendVisible() {
  send({ type: "visible", visible: !document.hidden });
}

// The keys. The box "typed" has the focus, not the canvas, so that dead
// keys and other ways to type, which only work in a box, reach it.

function sendKey(event, down) {
  send({
    type: "key", code: event.code, key: event.key, down,
    ctrl: event.ctrlKey, alt: event.altKey, meta: event.metaKey,
  });
}

// What was typed into the box and is no key of its own, such as a ^ of a
// dead key
function sendTyped() {
  if (typed.value) send({ type: "text", text: typed.value });
  typed.value = "";
}

typed.addEventListener("keydown", (event) => {
  // The browser composes a character: the box gets it, and the key is
  // only held
  const composing = event.isComposing || event.key === "Dead" ||
    event.key === "Process" || event.key === "Unidentified";
  if (composing) {
    send({ type: "key", code: event.code, key: "", down: true });
    return;
  }
  if (!event.metaKey) event.preventDefault();
  sendKey(event, true);
});
typed.addEventListener("keyup", (event) => {
  event.preventDefault();
  sendKey(event, false);
  // macOS sends no release of a key that Command was held with
  if (event.key === "Meta") send({ type: "release" });
});
typed.addEventListener("input", (event) => {
  if (!event.isComposing) sendTyped();
});
typed.addEventListener("compositionend", sendTyped);
typed.addEventListener("focus", () => bar.classList.add("typing"));
typed.addEventListener("blur", () => {
  bar.classList.remove("typing");
  send({ type: "release" });
});
document.addEventListener("visibilitychange", () => {
  if (document.hidden) send({ type: "release" });
  sendVisible();
});

// The buttons: the keys that a PC lacks, held while the button is
for (const button of document.querySelectorAll("button")) {
  const key = { code: button.dataset.key, key: button.dataset.key };
  const press = (down) => {
    if (button.classList.contains("down") === down) return;
    button.classList.toggle("down", down);
    sendKey(key, down);
  };
  button.addEventListener("pointerdown", (event) => {
    event.preventDefault();
    button.setPointerCapture(event.pointerId);
    press(true);
  });
  // The focus stays where the keys go
  button.addEventListener("mousedown", (event) => event.preventDefault());
  for (const name of ["pointerup", "pointercancel", "lostpointercapture"]) {
    button.addEventListener(name, () => press(false));
  }
}

typed.focus();
connect();
requestAnimationFrame(draw);
