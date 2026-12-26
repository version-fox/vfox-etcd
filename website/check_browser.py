# Copyright 2026 version-fox and contributors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#   http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
"""Exercise clipboard feedback and the video player on both built routes in Chrome."""

import os
import shutil
import subprocess
import tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

SITE = Path(__file__).resolve().parents[1] / "_site"
PROBE = """
<script>
document.addEventListener("DOMContentLoaded", async () => {
  const button = document.querySelector(".copy-button");
  const code = button.closest(".command-block").querySelector("code");
  const status = document.getElementById("copy-status");
  const labels = JSON.parse(document.body.dataset.copy);
  let payload, result;
  Object.defineProperty(navigator, "clipboard", { value: {
    writeText(text) { payload = text; return result; }
  }});
  const click = async (promise) => {
    payload = null;
    result = promise;
    button.click();
    await promise.catch(() => {});
    if (!code.textContent || payload !== code.textContent) throw Error("wrong command");
  };

  try {
    await click(Promise.resolve());
    if (button.textContent !== labels.copied || status.textContent !== labels.copied)
      throw Error("missing success");
    await click(Promise.reject(new DOMException("denied", "NotAllowedError")));
    if (button.textContent !== labels.copy || status.textContent !== labels.copy_error ||
        getSelection().toString() !== code.textContent) throw Error("stale success after rejection");

    let finish;
    const pending = click(new Promise(resolve => { finish = resolve; }));
    await click(Promise.reject(new DOMException("denied", "NotAllowedError")));
    finish();
    await pending;
    if (button.textContent !== labels.copy || status.textContent !== labels.copy_error)
      throw Error("late completion replaced a newer result");

    const video = document.querySelector(".film video");
    const play = document.querySelector(".play");
    const chapters = document.querySelector(".chapters");
    const jumps = [...document.querySelectorAll(".watch-step")];
    const transcript = document.querySelector(".transcript");
    if (play.hidden || video.readyState !== 0 || chapters.hidden ||
        jumps.length !== 3 || jumps.some(jump => jump.hidden) || transcript.open)
      throw Error("expected a cold player");

    const sources = [...video.querySelectorAll("source")];
    const missing = Number(new URLSearchParams(location.search).get("missing"));
    const once = (target, event) =>
      new Promise(resolve => target.addEventListener(event, resolve, { once: true }));
    const failures = sources.slice(0, missing).map(source => {
      source.src = "http://127.0.0.1:PORT/" + source.src.split("/").pop();
      return once(source, "error");
    });
    const metadata = once(video, "loadedmetadata");
    play.click();
    await Promise.all(failures);
    if (missing === sources.length) {
      if (!play.hidden || !chapters.hidden || jumps.some(jump => !jump.hidden) || !transcript.open)
        throw Error("the transcript did not replace the unavailable player");
      document.title = "browser checks passed";
      return;
    }
    await metadata;
    if (chapters.hidden || jumps.some(jump => jump.hidden) || transcript.open ||
        (missing && video.currentSrc !== sources[1].src))
      throw Error("a playable source lost the chapter controls");
    if (video.seeking) throw Error("first play sought back to zero");
    if (!video.controls || !play.hidden) throw Error("player controls not enabled");

    const steps = document.querySelectorAll(".chapters button");
    steps[1].click();
    const target = Number(steps[1].dataset.seek);
    if (!(target > 0 && Math.abs(video.currentTime - target) < .1))
      throw Error("chapter did not advance playback");
    steps[0].click();
    if (video.currentTime !== 0) throw Error("could not return to the first chapter");
    document.title = "browser checks passed";
  } catch (error) {
    document.title = error.message;
  }
});
</script>
"""


class MissingFilm(BaseHTTPRequestHandler):
    def do_GET(self):
        self.server.missing.add(self.path)
        self.send_response_only(404)
        self.end_headers()


def probe(route, url, profile):
    chrome = os.environ.get("CHROME_BIN", "google-chrome")
    output = subprocess.check_output(
        [
            chrome,
            "--headless",
            "--disable-background-networking",
            "--no-first-run",
            f"--user-data-dir={profile}",
            "--dump-dom",
            url,
        ],
        timeout=40,
    )
    # Decode in the main thread so a Windows pipe reader can't hide the error.
    try:
        dom = output.decode("utf-8")
    except UnicodeDecodeError as error:
        raise RuntimeError(f"{route}: Chrome returned invalid UTF-8 at byte {error.start}") from error
    title = dom.partition("<title>")[2].partition("</title>")[0]
    if title != "browser checks passed":
        raise RuntimeError(f"{route}: browser checks failed ({title})")


def check():
    with (
        tempfile.TemporaryDirectory(dir=SITE.parent) as tmp,
        ThreadingHTTPServer(("127.0.0.1", 0), MissingFilm) as server,
    ):
        site = shutil.copytree(SITE, Path(tmp) / "site")
        script = PROBE.replace(":PORT/", f":{server.server_port}/")
        server.missing = set()
        Thread(target=server.serve_forever, daemon=True).start()
        try:
            for route in ("index.html", "en/index.html"):
                page = site / route
                source = page.read_text(encoding="utf-8")
                page.write_text(source.replace("</body>", script + "</body>"), encoding="utf-8")
                films = ["/tour.mp4", "/tour.webm"]
                for count in range(len(films) + 1):
                    server.missing.clear()
                    case = f"{route} ({count}/{len(films)} sources unavailable)"
                    probe(case, f"{page.as_uri()}?missing={count}", Path(tmp) / "profile")
                    if server.missing != set(films[:count]):
                        raise RuntimeError(f"{case}: expected HTTP 404 for {films[:count]}, got {server.missing}")
                    print(f"{case}: browser checks passed")
        finally:
            server.shutdown()


if __name__ == "__main__":
    check()
