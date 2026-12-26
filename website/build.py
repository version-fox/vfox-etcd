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
"""Build the bilingual documentation site using Python's standard library."""

import argparse
import hashlib
import html
import json
import re
import shutil
from pathlib import Path
from urllib.parse import urlsplit, urlunsplit

ROOT = Path(__file__).resolve().parent
TOKEN = re.compile(r"\{\{([a-z0-9_]+)\}\}")


def rendered_asset(name):
    path = ROOT / "assets" / name
    if not path.is_file() or not path.stat().st_size:
        raise ValueError(
            f"Missing {name}. Run npm ci --prefix website --ignore-scripts "
            "and then node website/render-tour.js from the repository root."
        )
    return path


def load_tour(version):
    timeline = (ROOT / "tour.json").read_bytes()
    tour = json.loads(timeline)
    if tour["release"] != version:
        raise ValueError("The example version in site.json must match the walkthrough")
    # Commands are rendered into the film. Translations stay in the two locale files.
    marker = b"tour.json:" + hashlib.sha256(timeline).hexdigest().encode("ascii")
    marker += b" music.js:" + hashlib.sha256((ROOT / "music.js").read_bytes()).hexdigest().encode("ascii")
    for filename in ("tour.mp4", "tour.webm"):
        if marker not in rendered_asset(filename).read_bytes():
            raise ValueError(f"Stale {filename}. Run node website/render-tour.js")
    for filename in ("tour.webp", "tools.webp"):
        rendered_asset(filename)
    return tour


def timestamp(seconds):
    return f"{seconds // 60:02}:{seconds % 60:02}"


def tour_sections(tour, messages, commands, captions):
    """Generate the three command previews, chapter links, transcript and subtitles together."""
    steps = tour["steps"]
    if not steps or steps[0]["at"] != 0 or type(tour["duration"]) is not int:
        raise ValueError("A tour must start at zero and have a duration in seconds")
    tools = ["etcd", "etcdctl", "etcdutl"]
    if [s["title"] for s in steps[-3:]] != tools or len(commands) != len(tools):
        raise ValueError("Each bundled tool needs a command and a chapter")

    pinned_commands = dict(zip(tools, commands, strict=True))
    tabs, panels, chapters, transcript = [], [], [], []
    cues = ["WEBVTT\n"]
    copy = html.escape(messages["copy"])
    seek = html.escape(messages.pop("watch_step"))
    for index, step in enumerate(steps):
        start = step["at"]
        end = steps[index + 1]["at"] if index + 1 < len(steps) else tour["duration"]
        if type(start) is not int or type(end) is not int or not 0 <= start < end:
            raise ValueError("Chapter times must increase and fit the film")
        key = step["id"]
        title = html.escape(messages.pop(f"chapter_{key}"))
        caption = messages.pop(f"cue_{key}")
        if not caption.strip() or "\n" in caption or "\r" in caption or "-->" in caption:
            raise ValueError("Every chapter needs a single non-empty caption")
        label = timestamp(start)
        cues.append(f"00:{label}.000 --> 00:{timestamp(end)}.000\n{html.escape(caption, quote=False)}\n")
        time = f'<time datetime="PT{start}S">{label}</time>'
        chapters.append(f'<li><button type="button" data-seek="{start}">{time}<span>{title}</span></button></li>')
        command = "\n".join(step["commands"])
        output = html.escape("\n".join(step["output"]))
        copy_button = f'<button type="button" class="copy-button" aria-label="{copy} · {title}">{copy}</button>'
        block = (
            f'<div class="command-block"><div class="command-title">Bash {copy_button}</div>'
            f"<pre><code>{html.escape(command)}</code>\n<samp>{output}</samp></pre></div>"
            if command
            else ""
        )
        transcript.append(f"<li>{time}<div><strong>{title}</strong><p>{html.escape(caption)}</p>{block}</div></li>")

        if index < len(steps) - 3:
            continue
        tool = step["title"]
        # Preview commands pin the same release without requiring project activation.
        pinned = pinned_commands[tool]
        prefix = f"vfox exec etcd@{tour['release']} -- "
        if not pinned.startswith(prefix) or pinned.replace(prefix, "vfox exec etcd -- ", 1) != command:
            raise ValueError(f"{tool} preview and chapter do not match")
        pinned = html.escape(pinned)
        tabs.append(
            f'<button id="tool-{tool}" type="button" aria-controls="show-{tool}" data-tab="{tool}">'
            f'<span class="optic" aria-hidden="true"></span><span>{tool}</span></button>'
        )
        panels.append(
            f'<section id="show-{tool}" class="command-block" data-panel="{tool}" aria-labelledby="tool-{tool}">'
            f'<div class="command-title"><strong>{title}</strong>{copy_button}</div>'
            f"<pre><code>{pinned}</code>\n<samp>{output}</samp></pre>"
            f'<button type="button" class="watch-step" hidden data-seek="{start}">{seek} {time}</button></section>'
        )

    captions.write_text("\n".join(cues), encoding="utf-8")
    return {"tools": tabs, "previews": panels, "chapters": chapters, "transcript": transcript}


def build(destination, base_url=None):
    config = json.loads((ROOT / "site.json").read_text(encoding="utf-8"))
    tour = load_tour(config.pop("example_version"))
    commands = [config["vfox_run_code"], *config["extra_code"].splitlines()]
    default_url = config.pop("site_url")
    base_url = (base_url or default_url).rstrip("/")
    parts = urlsplit(base_url)
    if parts.scheme not in {"http", "https"} or not parts.netloc or parts.query or parts.fragment:
        raise ValueError("base URL must be an HTTP(S) URL without query or fragment")
    base_url = urlunsplit(parts._replace(scheme="https"))
    metadata = (ROOT.parent / "metadata.lua").read_text(encoding="utf-8")
    version = re.search(r'PLUGIN.version = "([0-9.]+)"', metadata).group(1)
    minimum = re.search(r'PLUGIN.minRuntimeVersion = "([0-9.]+)"', metadata).group(1)
    template = (ROOT / "template.html").read_text(encoding="utf-8")
    keys = set(TOKEN.findall(template))
    destination.mkdir(parents=True, exist_ok=True)
    shutil.copytree(ROOT / "assets", destination / "assets", dirs_exist_ok=True)
    locale_keys = []
    for locale, route, lang in [("zh", "", "zh-CN"), ("en", "en/", "en")]:
        messages = json.loads((ROOT / "locales" / f"{locale}.json").read_text(encoding="utf-8"))
        locale_keys.append(set(messages))
        messages = {key: value.format(min_version=minimum) for key, value in messages.items()}
        copy_data = json.dumps({key: messages[key] for key in ("copy", "copied", "copy_error")}, ensure_ascii=False)
        messages.pop("copied")
        messages.pop("copy_error")
        sections = tour_sections(tour, messages, commands, destination / "assets" / f"tour-{locale}.vtt")
        messages.update(
            config,
            locale=locale,
            other_locale="zh" if route else "en",
            duration=timestamp(tour["duration"]),
            lang=lang,
            version=version,
            copy_data=copy_data,
            asset_prefix="../" if route else "",
            language_href="../" if route else "en/",
            language_lang="zh-CN" if route else "en",
            canonical=base_url + "/" + route,
            site_url=base_url,
        )
        if set(messages) != keys:
            raise ValueError(f"{locale}: missing {keys - set(messages)}, unused {set(messages) - keys}")
        rendered = TOKEN.sub(lambda m, values=messages: html.escape(values[m[1]], quote=True), template)
        for key, parts in sections.items():
            rendered = rendered.replace(f"<!-- {key} -->", "\n".join(parts))
        output = destination / route
        output.mkdir(parents=True, exist_ok=True)
        (output / "index.html").write_text(rendered, encoding="utf-8")
    if locale_keys[0] != locale_keys[1]:
        raise ValueError("Chinese and English translation keys differ")
    (destination / ".nojekyll").touch()
    (destination / "robots.txt").write_text(
        f"User-agent: *\nAllow: /\nSitemap: {base_url}/sitemap.xml\n", encoding="utf-8"
    )
    urls = "".join(f"<url><loc>{html.escape(base_url + '/' + route)}</loc></url>\n" for route in ("", "en/"))
    (destination / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' + urls + "</urlset>\n",
        encoding="utf-8",
    )
    print(f"Built Chinese and English pages for plugin {version}: {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT.parent / "_site")
    parser.add_argument("--base-url")
    args = parser.parse_args()
    build(args.output, args.base_url)
