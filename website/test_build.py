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
"""Exercise the exact static artefacts served by Pages."""

import copy
import html
import json
import re
import tempfile
import unittest
from html.parser import HTMLParser
from pathlib import Path
from unittest.mock import patch

import build


class Media(HTMLParser):
    def __init__(self):
        super().__init__()
        self.sources = []
        self.downloads = []
        self.tracks = []
        self.seek = []
        self.ids = set()
        self.controls = set()

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "video":
            self.player = attributes
        if tag == "a" and "download" in attributes:
            self.downloads.append(attributes)
        if tag == "track":
            self.tracks.append(attributes)
        if tag == "source":
            self.sources.append(attributes)
        if "id" in attributes:
            self.ids.add(attributes["id"])
        if "aria-controls" in attributes:
            self.controls.add(attributes["aria-controls"])
        if "data-seek" in attributes:
            self.seek.append(int(attributes["data-seek"]))


class TourTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir=build.ROOT.parent)
        self.addCleanup(folder.cleanup)
        self.site = Path(folder.name)
        self.tour = json.loads((build.ROOT / "tour.json").read_text(encoding="utf-8"))
        self.config = json.loads((build.ROOT / "site.json").read_text(encoding="utf-8"))
        self.commands = [self.config["vfox_run_code"], *self.config["extra_code"].splitlines()]

    def test_score_change_invalidates_the_rendered_video(self):
        source = build.ROOT
        for name in ("site.json", "tour.json"):
            (self.site / name).write_bytes((source / name).read_bytes())
        (self.site / "music.js").write_text("// revised score", encoding="utf-8")
        (self.site / "assets").mkdir()
        for name in ("tour.mp4", "tour.webm"):
            (self.site / "assets" / name).write_bytes((source / "assets" / name).read_bytes())
        with patch.object(build, "ROOT", self.site), self.assertRaisesRegex(ValueError, r"tour\.mp4"):
            build.load_tour(self.config["example_version"])

    def test_clean_checkout_explains_how_to_generate_missing_media(self):
        source = build.ROOT
        for name in ("site.json", "tour.json", "music.js"):
            (self.site / name).write_bytes((source / name).read_bytes())
        assets = self.site / "assets"
        assets.mkdir()
        with patch.object(build, "ROOT", self.site):
            for name in ("tour.mp4", "tour.webm", "tour.webp", "tools.webp"):
                with self.subTest(name=name):
                    with self.assertRaisesRegex(ValueError, f"Missing {name}.*npm ci.*render-tour"):
                        build.load_tour(self.config["example_version"])
                    (assets / name).write_bytes((source / "assets" / name).read_bytes())

    def test_routes_ship_native_media_and_synchronized_chapters(self):
        build.build(self.site, "https://example.org/plugins/etcd/")
        steps = self.tour["steps"]
        starts = [s["at"] for s in steps]
        for route, locale, lang, other in [("", "zh", "zh-CN", "en"), ("en", "en", "en", "zh-CN")]:
            with self.subTest(route=route):
                directory = self.site / route
                page = (directory / "index.html").read_text(encoding="utf-8")
                media = Media()
                media.feed(page)
                self.assertEqual(media.player["preload"], "none")
                self.assertIn("controls", media.player)
                self.assertIn("playsinline", media.player)
                self.assertIn("muted", media.player)
                self.assertNotIn("autoplay", media.player)
                self.assertNotIn("src", media.player)
                self.assertEqual(
                    [s["type"] for s in media.sources],
                    ['video/mp4; codecs="avc1.64001f, mp4a.40.2"', 'video/webm; codecs="vp9, opus"'],
                )
                self.assertTrue((directory / media.player["poster"]).is_file())
                for tag in media.sources + media.tracks:
                    self.assertTrue((directory / tag["src"]).is_file(), tag["src"])
                self.assertEqual([t["srclang"] for t in media.tracks], [lang, other])
                self.assertEqual([t["srclang"] for t in media.tracks if "default" in t], [lang])
                downloads = media.downloads
                self.assertEqual(
                    [a["href"] for a in downloads],
                    [item["src"] for item in media.sources + media.tracks],
                )
                self.assertEqual(
                    [a["download"] for a in downloads],
                    ["vfox-etcd.mp4", "vfox-etcd.webm"] + [f"vfox-etcd-{t['srclang'][:2]}.vtt" for t in media.tracks],
                )
                for link, track in zip(downloads[2:], media.tracks, strict=True):
                    self.assertEqual(link["lang"], track["srclang"])
                    self.assertEqual(link["hreflang"], track["srclang"])
                self.assertEqual(media.seek, starts[-3:] + starts)
                self.assertTrue(
                    {"show-etcd", "show-etcdctl", "show-etcdutl", "panel-vfox", "panel-mise"} <= media.controls
                )
                self.assertFalse(media.controls - media.ids)
                self.assertIn("tour", media.ids)
                track = (directory / media.tracks[0]["src"]).read_text(encoding="utf-8")
                messages = json.loads((build.ROOT / "locales" / f"{locale}.json").read_text(encoding="utf-8"))
                self.assertTrue(track.startswith("WEBVTT\n\n"))
                self.assertEqual(track.count("-->"), len(steps))
                transcript = page.split('<details class="transcript">', 1)[1].split("</details>", 1)[0]
                for step, end in zip(steps, starts[1:] + [self.tour["duration"]], strict=True):
                    cue = messages["cue_" + step["id"]]
                    span = f"00:00:{step['at']:02}.000 --> 00:00:{end:02}.000"
                    self.assertIn(f"{span}\n{cue}\n", html.unescape(track))
                    self.assertIn(html.escape(cue), transcript)
                    if step["commands"]:
                        code = html.escape("\n".join(step["commands"]))
                        self.assertIn(f"<code>{code}</code>", transcript)
                        output = html.escape("\n".join(step["output"]))
                        self.assertIn(f"<samp>{output}</samp>", transcript)
                previews = page.split('<div class="tool-screen">', 1)[1].split('<section class="tour"', 1)[0]
                self.assertEqual(re.findall("<code>(.*?)</code>", previews), self.commands)
                self.assertEqual(
                    re.findall("<samp>(.*?)</samp>", previews, re.DOTALL),
                    ["\n".join(step["output"]) for step in steps[-3:]],
                )

    def render_timeline(self, tour, commands, text):
        return build.tour_sections(tour, text.copy(), commands, self.site / "test.vtt")

    def test_wrong_tool_binding_or_chapter_timing_stops_the_build(self):
        text = json.loads((build.ROOT / "locales" / "en.json").read_text(encoding="utf-8"))
        for index, wrong_start in [(0, 1), (2, 4), (-1, self.tour["duration"])]:
            with self.subTest(index=index):
                invalid = copy.deepcopy(self.tour)
                invalid["steps"][index]["at"] = wrong_start
                with self.assertRaises(ValueError):
                    self.render_timeline(invalid, self.commands, text)
        with self.assertRaisesRegex(ValueError, "preview and chapter"):
            self.render_timeline(self.tour, self.commands[::-1], text)
        with self.assertRaisesRegex(ValueError, "caption"):
            self.render_timeline(self.tour, self.commands, dict(text, cue_client=""))

    def test_edited_chapter_video_requires_reencoding(self):
        updated = copy.deepcopy(self.tour)
        updated["steps"][1]["output"].append("new output")
        (self.site / "tour.json").write_text(json.dumps(updated), encoding="utf-8")
        (self.site / "music.js").write_bytes((build.ROOT / "music.js").read_bytes())
        (self.site / "assets").mkdir()
        for file in ("tour.webm", "tour.mp4"):
            (self.site / "assets" / file).write_bytes((build.ROOT / "assets" / file).read_bytes())
        with patch.object(build, "ROOT", self.site), self.assertRaisesRegex(ValueError, "Stale"):
            build.load_tour(self.config["example_version"])
