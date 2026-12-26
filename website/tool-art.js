// Copyright 2026 version-fox and contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
"use strict";

// Render the three glass selectors once. The same artwork appears in the film.
const { createCanvas } = require("@napi-rs/canvas");

const paints = [
  ["#095edc", "#021c6f", "#49d8ff"],
  ["#008fae", "#00446a", "#5bffdd"],
  ["#5651dc", "#242069", "#b5a1ff"],
];

function node(index) {
  const canvas = createCanvas(400, 400);
  const g = canvas.getContext("2d");
  g.translate(200, 200);
  const [tint, dark, light] = paints[index];

  function ellipse(paint, x, y, rx, ry, angle = 0) {
    g.beginPath();
    g.ellipse(x, y, rx, ry, angle, 0, Math.PI * 2);
    g.fillStyle = paint;
    g.fill();
  }

  function glow(x, y, radius, stops) {
    const gradient = g.createRadialGradient(x, y, 0, x, y, radius);
    for (const [at, color] of stops) gradient.addColorStop(at, color);
    return gradient;
  }

  // A dark glass core and two bright refracted rims.
  ellipse(glow(-95, -110, 328, [[0, light], [.27, tint], [.68, dark], [.86, tint], [1, light]]),
          0, 0, 194, 194);
  ellipse(glow(0, 0, 194, [[0, dark + "00"], [.64, dark + "50"], [.83, tint + "67"],
    [.93, light + "c0"], [.969, "#ffffffc8"], [.98, "#ffffff55"], [1, dark + "66"]]),
    0, 0, 194, 194);
  g.save();
  g.beginPath();
  g.arc(0, 0, 185, 0, Math.PI * 2);
  g.clip();
  const softbox = g.createLinearGradient(-58, -180, -26, -52);
  softbox.addColorStop(0, "#ffffffee");
  softbox.addColorStop(.58, "#ffffff45");
  softbox.addColorStop(1, "#ffffff04");
  ellipse(softbox, -15, -101, 156, 77, -.24);
  ellipse("#ffffffa0", -100, -130, 44, 7, -.59);
  ellipse("#ffffff5c", 139, -44, 28, 71, -.23);
  ellipse(glow(60, 170, 130, [[0, "#ffffff"], [.29, light], [1, light + "00"]]),
    48, 169, 165, 49, -.33);
  ellipse("#ffffffcb", 95, 136, 35, 5, -.6);
  g.restore();

  // Server rack, command prompt, snapshot archive.
  g.strokeStyle = "#f4feff";
  g.lineWidth = 13;
  g.lineJoin = "round";
  g.lineCap = "round";
  g.shadowColor = dark;
  g.shadowBlur = 22;
  if (index === 0) {
    for (const y of [-65, 13]) {
      g.beginPath();
      g.roundRect(-78, y, 156, 52, 14);
      g.stroke();
      ellipse("#fff", -49, y + 26, 9, 9);
    }
  } else if (index === 1) {
    g.beginPath();
    g.moveTo(-68, -55);
    g.lineTo(-12, 0);
    g.lineTo(-68, 55);
    g.moveTo(7, 55);
    g.lineTo(75, 55);
    g.stroke();
  } else {
    g.beginPath();
    g.roundRect(-82, -63, 164, 37, 8);
    g.moveTo(-68, -24);
    g.lineTo(-68, 63);
    g.lineTo(68, 63);
    g.lineTo(68, -24);
    g.moveTo(-20, 9);
    g.lineTo(20, 9);
    g.stroke();
  }
  return canvas;
}

const nodes = paints.map((_, i) => node(i));
function sprite() {
  const strip = createCanvas(1200, 400);
  const g = strip.getContext("2d");
  nodes.forEach((art, i) => g.drawImage(art, 400 * i, 0));
  return strip.toBuffer("image/webp", 93);
}

module.exports = { nodes, sprite };
