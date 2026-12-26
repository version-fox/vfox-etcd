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

// The Pages build renders the videos and artwork before generating localized HTML.
const { createCanvas } = require("@napi-rs/canvas");
const { createHash } = require("node:crypto");
const { spawn } = require("node:child_process");
const { music } = require("./music");
const { once } = require("node:events");
const { readFileSync, renameSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");
const { nodes, sprite } = require("./tool-art.js");
const { duration, release, steps } = require("./tour.json");

const folder = join(__dirname, "assets");
const timeline = readFileSync(join(__dirname, "tour.json"));
const signature = createHash("sha256").update(timeline).digest("hex");
const width = 1280, height = 720, fps = 24;
const canvas = createCanvas(width, height);
const g = canvas.getContext("2d");
const mono = 'Menlo, "DejaVu Sans Mono", monospace';
const font = '"Helvetica Neue", "DejaVu Sans", sans-serif';
const ice = "#e7f8ff";
const blue = "#71ccff";
const ease = t => 1 - Math.pow(1 - Math.min(1, Math.max(0, t)), 3);
const tools = steps.slice(-3);

function type(value, x, y, size, color = ice, face = mono, weight = 500) {
  g.fillStyle = color;
  g.font = weight + " " + size + "px " + face;
  if (g.measureText(value).width + x > width - 20) throw Error("Line too wide: " + value);
  g.fillText(value, x, y);
}

function box(x, y, w, h, color, r = 0) {
  g.beginPath();
  g.roundRect(x, y, w, h, r);
  g.fillStyle = color;
  g.fill();
}

// Keep the relief map still while the tools animate. This also avoids
// encoding movement across the entire background during the introduction.
function makeBackdrop() {
  const surface = createCanvas(width, height);
  const g = surface.getContext("2d");
  const sea = g.createRadialGradient(905, 186, 70, 905, 186, 930);
  sea.addColorStop(0, "#125b9c");
  sea.addColorStop(.5, "#083868");
  sea.addColorStop(1, "#041930");
  g.fillStyle = sea;
  g.fillRect(0, 0, width, height);
  for (let i = 0; i < 44; i++) {
    g.beginPath();
    for (let x = -6; x < width + 8; x += 6) {
      const wave = Math.sin(x / 165 + i / 13 + 1.28) - .52 * Math.cos(x / 88 - i / 8 + 2.36);
      g.lineTo(x, 110 + i * 13 + wave * 52 + (x - 640) * -.19);
    }
    g.strokeStyle = "rgba(103,201,255," + (.06 + i / 260) + ")";
    g.lineWidth = 1.4;
    g.stroke();
  }
  return surface;
}
const backdrop = makeBackdrop();

function intro(time) {
  const reveal = ease(time / .7);
  g.save();
  g.translate(0, (1 - reveal) * 54);
  type("vfox-etcd", 72, 119, 36, blue);
  type("etcd", 59, 323, 193, ice, font, 700);
  type(release, 70, 434, 92, blue, mono, 700);
  type("macOS  /  Bash", 75, 553, 34);
  g.restore();

  // Three distinct tools fan out from the same package.
  const positions = [[797, 135], [962, 316], [695, 455]].map(([x, y], i) => [
    x, y - 122 * (1 - ease((time - i * .12) / .6)) + 8 * Math.sin(time * 2 - i)
  ]);
  g.save();
  g.globalAlpha = ease(time / .9);
  for (const [i, [x, y]] of positions.entries()) {
    const [dx, dy] = positions[(i + 1) % 3];
    g.beginPath();
    g.moveTo(x, y);
    g.lineTo(dx, dy);
    g.strokeStyle = "#7cdeff8a";
    g.lineWidth = 3;
    g.stroke();
    const f = (time * .62 + i / 3) % 1;
    box(x + (dx - x) * f - 5, y + (dy - y) * f - 5, 10, 10, "#99eaf7", 5);
  }
  for (const [i, [x, y]] of positions.entries()) {
    g.drawImage(nodes[i], x - 91, y - 91, 182, 182);
    type(tools[i].title, x + 108, y + 12, 33, ice, mono, 700);
  }
  g.restore();
}

function terminal(index, seconds) {
  const { title, commands, output } = steps[index];
  const selected = tools.findIndex(tool => tool.title === title);
  type("vfox-etcd    /    macOS  ·  Bash", 66, 68, 27, blue);
  type(title, 59, 178 + (1 - ease(seconds / .42)) * 29, 88, ice, font, 700);
  nodes.forEach((image, i) => {
    const focus = selected === i;
    const size = 82 + (focus ? 36 * ease(seconds / .35) : 0);
    g.globalAlpha = selected < 0 || focus ? 1 : .4;
    g.drawImage(image, 911 + i * 120 - size / 2, 116 - size / 2, size, size);
  });
  g.globalAlpha = 1;

  box(55, 219, 1170, 305, "#03152de8", 24);
  for (let j = 1; j < steps.length; j++) {
    box(93 + (j - 1) * 66, 255, 53, 7, j === index ? "#95ffeb" : "#244973", 4);
  }
  type("0" + index + " / 0" + (steps.length - 1), 1026, 270, 27, blue);
  let remaining = Math.floor(Math.max(0, seconds - .3) * 18);
  let y = 338;
  for (const cmd of commands) {
    if (remaining < 0) break;
    type("$", 90, y, 46, blue);
    type(cmd.slice(0, remaining), 143, y, 46);
    if (remaining < cmd.length) {
      box(146 + g.measureText(cmd.slice(0, remaining)).width, y - 34, 6, 42, blue);
    }
    remaining -= cmd.length + 6;
    y += 64;
  }
  g.globalAlpha = ease(remaining / 5);
  for (const line of output) {
    type(line, 93, y + 12, 43, "#95ffeb");
    y += 58;
  }
  g.globalAlpha = 1;
}

function draw(t) {
  const i = steps.findLastIndex(step => step.at <= t);
  g.drawImage(backdrop, 0, 0);
  if (i === 0) intro(t);
  else terminal(i, t - steps[i].at);
}

async function render() {
  const temporary = ext => join(__dirname, "tour.partial." + ext);
  // Give every chapter a keyframe. A short first group helps the player start
  // while the rest of the video is still downloading.
  const keyframes = [0, 1, ...steps.slice(1).map(step => step.at)];
  const scoreHash = createHash("sha256").update(readFileSync(join(__dirname, "music.js"))).digest("hex");
  const track = music(duration, steps);
  const shared = [
    "-map", "0:v:0", "-map", "1:a:0",
    "-fflags", "+bitexact", "-pix_fmt", "yuv420p", "-g", String(5 * fps),
    "-force_key_frames", keyframes.join(","), "-metadata", "comment=tour.json:" + signature + " music.js:" + scoreHash
  ];
  const video = spawn("ffmpeg", [
    "-loglevel", "error", "-y", "-f", "rawvideo", "-pixel_format", "rgba", "-video_size", width + "x" + height,
    "-framerate", String(fps), "-i", "-", ...track.input,
    ...shared, ...track.mp4, "-c:v", "libx264", "-threads", "4", "-profile:v", "high", "-level:v", "3.1",
    "-preset", "slow", "-crf", "19", "-movflags", "+faststart", temporary("mp4"),
    ...shared, ...track.webm, "-c:v", "libvpx-vp9", "-crf", "31", "-b:v", "0", "-row-mt", "1",
    "-threads", "4", "-cpu-used", "2",
    // Let browsers seek to a chapter before the full WebM has downloaded.
    "-cues_to_front", "1", temporary("webm")
  ], { stdio: ["pipe", "inherit", "inherit"] });
  video.once("close", track.remove);
  const done = once(video, "close");
  for (let frame = 0; frame < duration * fps; frame++) {
    draw(frame / fps);
    if (!video.stdin.write(canvas.data())) await once(video.stdin, "drain");
  }
  video.stdin.end();
  if ((await done)[0] !== 0) throw Error("FFmpeg failed");
  for (const ext of ["mp4", "webm"]) renameSync(temporary(ext), join(folder, "tour." + ext));
  draw(2);
  writeFileSync(join(folder, "tour.webp"), canvas.toBuffer("image/webp", 92));
  writeFileSync(join(folder, "tools.webp"), sprite());
}

render().catch(error => { console.error(error); process.exitCode = 1; });
