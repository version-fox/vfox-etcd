# vfox-etcd documentation site

[中文演示](https://version-fox.github.io/vfox-etcd/#tour) · [English walkthrough](https://version-fox.github.io/vfox-etcd/en/#tour)

## Preview and test

Run these commands from the repository root. Use Python 3.10+, Node.js 24 with npm, ffprobe, FFmpeg with libx264, libvpx-vp9, AAC, libopus and `cues_to_front` support, and the DejaVu Sans and DejaVu Sans Mono fonts (or Helvetica Neue and Menlo on macOS). On Ubuntu 24.04, install `ffmpeg` and `fonts-dejavu-core`.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -I -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

Run `python3 website/check_browser.py` after building. Set `CHROME_BIN` to the browser executable if it is not available as `google-chrome`. On Windows, use `python website/check_browser.py` with the default code page.

Headless Chrome checks both routes in a temporary copy. It exercises delayed clipboard responses across two buttons and the 2.4-second feedback timers without writing to the system clipboard. First play must start without a seek, and selecting the first chapter after a later one must return to zero. A local HTTP server returns 404 for the MP4 to check the WebM fallback, then for both formats to check that the transcript opens.

Open [Chinese](http://127.0.0.1:8080/) and [English](http://127.0.0.1:8080/en/). Try each tool with arrow keys, copy its version check and jump to the matching chapter. Switch the page language while paused and check that the time, tool and installer are retained. Check the alternate captions in the native player. With scripts disabled, the three examples, both installer guides, video, transcript, downloads and FAQ remain available.

At 568 × 320 and 844 × 390, open each language at `#tour`. Tap Play, then jump to 00:21 to check the server version. After each tap, check that the full picture, captions and seek bar fit without scrolling by hand.

## Edit the guide

- The three glass controls represent the server, client and offline utility in a single release. The active line connects a tool to its version command. Keep its name and the output visible together. Use the same symbols in the video, retain visible keyboard focus and disable transitions for reduced motion.
- The shared template renders both routes. Edit `locales/zh.json` and `locales/en.json` together. The builder rejects missing or unused messages. Each `chapter_*` label and `cue_*` caption feeds both the transcript and the player. Caption-only edits need no video encoding.
- `site.json` supplies pinned preview commands and the canonical URL. Use `--base-url` for another deployment. Plugin version and minimum vfox runtime come from `metadata.lua`. The official logo stays unchanged, with attribution in `assets/LOGO-SOURCE.txt`.

## Regenerate the film and artwork

The 42-second walkthrough uses Bash on macOS with vfox 1.1.1 and the 3.5.5 release archive. It checks versions without starting etcd. Output is abridged. The previews pin the version in each command, while the film uses the project selection from `vfox use -p`. The final three chapters must match the previews in server, client and utility order.

For a version change, verify every command in a clean project. Update `tour.json`, the corresponding `site.json` examples and both translations. Record start times in whole seconds from zero. Edit `tool-art.js` for the glass controls and `render-tour.js` for the animation.

Commit the source files and the npm lockfile when dependencies change. Pages generates `tour.mp4`, `tour.webm`, `tour.webp` and `tools.webp` under `website/assets/` before running the tests. Git ignores these outputs. Run `node website/render-tour.js` again after changing the film, music or artwork. Caption-only edits need just the Python build once the media exists. H.264 MP4 and VP9 WebM cover different browser codecs. The builder checks each film's embedded timeline and music digests before generating both WebVTT tracks. Inspect the last frame of each chapter for clipping and verify both formats can seek.

The Pages workflow tests and builds pull requests, deploys main, and refreshes from trusted main after successful plugin publication, including tag releases.

## Optional background music

The etcd demo starts paused and muted. Toggle **Music** or **音乐** to hear the instrumental track. The switch follows the native volume controls. Both downloads include the music. The captions and transcript cover every step with the sound off.

Edit the two-bar theme and chord voicings in `website/music.js`. The renderer fits the score to `tour.json`, cues the chapter changes and fades out before the last frame. Run `node website/render-tour.js` again after an edit. The local build needs no music service or audio download. Keep generated media out of Git.

Before publishing, check that the music stays on across a chapter jump and that muting the player updates the switch. The tests check for stereo AAC in MP4, stereo Opus in WebM and audible music in every chapter.
