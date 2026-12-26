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
from pathlib import Path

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
    if (play.hidden || video.readyState !== 0) throw Error("expected a cold player");
    const metadata = new Promise(resolve => {
      video.addEventListener("loadedmetadata", resolve, { once: true });
    });
    play.click();
    await metadata;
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


def check():
    chrome = os.environ.get("CHROME_BIN", "google-chrome")
    with tempfile.TemporaryDirectory(dir=SITE.parent) as tmp:
        site = shutil.copytree(SITE, Path(tmp) / "site")
        for route in ("index.html", "en/index.html"):
            page = site / route
            source = page.read_text(encoding="utf-8")
            page.write_text(source.replace("</body>", PROBE + "</body>"), encoding="utf-8")
            output = subprocess.check_output(
                [
                    chrome,
                    "--headless",
                    "--disable-background-networking",
                    "--no-first-run",
                    f"--user-data-dir={tmp}/profile",
                    "--dump-dom",
                    page.as_uri(),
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
            print(f"{route}: {title}")


if __name__ == "__main__":
    check()
