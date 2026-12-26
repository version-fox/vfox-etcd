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

const labels = JSON.parse(document.body.dataset.copy);
const query = new URLSearchParams(location.search);

// The tool preview and the installer have independent tab stops and selection.
function setupTabs(group, initial) {
  const tabs = [...group.querySelectorAll("[data-tab]")];
  const panels = [...group.querySelectorAll("[data-panel]")];
  group.querySelector("[data-tab-list]").setAttribute("role", "tablist");

  function select(tab) {
    group.dataset.choice = tab.dataset.tab;
    for (const button of tabs) {
      button.setAttribute("role", "tab");
      button.setAttribute("aria-selected", String(button === tab));
      button.tabIndex = button === tab ? 0 : -1;
    }
    for (const panel of panels) {
      panel.setAttribute("role", "tabpanel");
      panel.hidden = panel.dataset.panel !== group.dataset.choice;
      panel.tabIndex = 0;
    }
  }

  tabs.forEach((tab, index) => {
    tab.addEventListener("click", () => select(tab));
    tab.addEventListener("keydown", (event) => {
      let target;
      if (event.key === "ArrowRight") target = tabs[(index + 1) % tabs.length];
      if (event.key === "ArrowLeft") target = tabs[(index + tabs.length - 1) % tabs.length];
      if (event.key === "Home") target = tabs[0];
      if (event.key === "End") target = tabs[tabs.length - 1];
      if (target) {
        event.preventDefault();
        select(target);
        target.focus();
      }
    });
  });
  select(tabs.find(tab => tab.dataset.tab === initial) || tabs[0]);
}

const tools = document.querySelector(".tool-picker");
const installer = document.querySelector(".install-commands");
setupTabs(tools, query.get("tool"));
setupTabs(installer, query.get("manager"));
document.body.classList.add("enhanced");

const status = document.getElementById("copy-status");
let statusTimer;
let latestCopy = 0;
for (const button of document.querySelectorAll(".copy-button")) {
  const code = button.closest(".command-block").querySelector("code");
  let reset;
  button.addEventListener("click", async () => {
    const request = ++latestCopy;
    clearTimeout(reset);
    clearTimeout(statusTimer);
    button.textContent = labels.copy;
    status.textContent = "";
    status.classList.remove("notice");

    let copied;
    try {
      await navigator.clipboard.writeText(code.textContent);
      copied = true;
    } catch {
      copied = false;
    }
    // A permission prompt may finish after another command was clicked.
    if (request !== latestCopy) return;
    if (copied) {
      button.textContent = labels.copied;
      status.textContent = labels.copied;
      reset = setTimeout(() => { button.textContent = labels.copy; }, 2400);
    } else {
      window.getSelection()?.selectAllChildren(code);
      status.textContent = labels.copy_error;
      status.classList.add("notice");
    }
    statusTimer = setTimeout(() => {
      status.classList.remove("notice");
      status.textContent = "";
    }, 2400);
  });
}

const movie = document.querySelector(".film video");
const music = document.querySelector(".music");
function syncMusic() {
  const on = !movie.muted && movie.volume > 0;
  music.setAttribute("aria-pressed", String(on));
  music.querySelector("span").textContent = on ? music.dataset.on : music.dataset.off;
}

const sources = [...movie.querySelectorAll("source")];
const start = document.querySelector(".play");
const list = document.querySelector(".chapters");
const chapters = [...list.querySelectorAll("button")];
const jumpLinks = document.querySelectorAll(".watch-step");
let pendingTime = null;

function enableChapters() {
  list.hidden = false;
  movie.controls = false;
  start.hidden = false;
  for (const jump of jumpLinks) jump.hidden = false;

  function seekWhenReady() {
    if (pendingTime === null || movie.readyState === 0) return;
    movie.currentTime = Math.min(pendingTime, movie.duration);
    pendingTime = null;
  }

  movie.addEventListener("loadedmetadata", () => {
    // Some engines leave captions off even with a default track.
    if (![...movie.textTracks].some(t => t.mode === "showing")) {
      movie.querySelector("track[default]").track.mode = "showing";
    }
    seekWhenReady();
  }, { once: true });

  function cue(seconds, play, align = "nearest") {
    start.hidden = true;
    movie.controls = true;
    // A fresh load starts at zero. Seeking there on loadedmetadata can stall playback.
    pendingTime = movie.readyState === 0 && seconds === 0 ? null : seconds;
    if (movie.readyState === 0) movie.load();
    else seekWhenReady();
    if (play) {
      // Leave native controls available if playback needs another gesture.
      movie.play().catch(() => {});
      movie.focus({ preventScroll: true });
      movie.scrollIntoView({ block: align });
    }
  }

  start.addEventListener("click", () => cue(0, true));
  document.querySelector(".watch-link").addEventListener("click", event => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    cue(0, true, "center");
  });
  for (const button of [...chapters, ...jumpLinks]) {
    button.addEventListener("click", () => {
      const at = Number(button.dataset.seek);
      // Seek just inside a cue, avoiding two active captions on its boundary.
      cue(at ? at + .04 : 0, true, list.contains(button) ? "nearest" : "center");
    });
  }

  function highlight() {
    let active = chapters[0];
    for (const button of chapters) {
      if (Number(button.dataset.seek) <= movie.currentTime) active = button;
    }
    if (active.hasAttribute("aria-current")) return;
    for (const button of chapters) button.removeAttribute("aria-current");
    active.setAttribute("aria-current", "step");
  }
  highlight();
  movie.addEventListener("timeupdate", highlight);
  function showTranscript() {
    music.hidden = true;
    start.hidden = true;
    list.hidden = true;
    for (const jump of jumpLinks) jump.hidden = true;
    document.querySelector(".transcript").open = true;
  }
  movie.addEventListener("error", showTranscript);
  // Source errors don't bubble. The browser tries each format in order and
  // can reject the same format again on load(), so don't count error events.
  sources[sources.length - 1].addEventListener("error", showTranscript);

  const resume = Number(query.get("t"));
  if (Number.isFinite(resume) && resume > 0) cue(resume, false);
}

if (sources.some(source => movie.canPlayType(source.type))) {
  music.addEventListener("click", () => {
    if (movie.volume === 0) {
      movie.volume = 0.5;
      movie.muted = false;
    } else {
      movie.muted = !movie.muted;
    }
    syncMusic();
  });
  movie.addEventListener("volumechange", syncMusic);
  syncMusic();
  music.hidden = false;
  enableChapters();
}

const language = document.querySelector("[data-language]");
language.addEventListener("click", () => {
  const target = new URL(language.href);
  target.hash = location.hash;
  target.search = "";
  if (tools.dataset.choice !== "etcd") target.searchParams.set("tool", tools.dataset.choice);
  if (installer.dataset.choice !== "vfox") target.searchParams.set("manager", installer.dataset.choice);
  const position = pendingTime ?? movie.currentTime;
  if (position > 0 && !movie.ended) {
    target.searchParams.set("t", position.toFixed(2));
    if (!target.hash) target.hash = "tour";
  }
  language.href = target.href;
});
