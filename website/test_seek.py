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

"""Check chapter keyframes and front-loaded indexes in the encoded walkthrough."""

import json
import subprocess
import unittest
from decimal import Decimal
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def mp4_boxes(data):
    pos = 0
    while pos < len(data):
        start = pos
        if pos + 8 > len(data):
            raise ValueError("Truncated MP4 box")
        size = int.from_bytes(data[pos : pos + 4], "big")
        kind = data[pos + 4 : pos + 8]
        header = 8
        if size == 1:
            header = 16
            size = int.from_bytes(data[pos + 8 : pos + header], "big")
        elif size == 0:
            size = len(data) - pos
        if size < header or pos + size > len(data):
            raise ValueError("Invalid MP4 box size")
        yield kind, start
        pos += size


def vint(data, pos, keep_marker):
    first = data[pos]
    length = 9 - first.bit_length()
    if length > 8 or pos + length > len(data):
        raise ValueError("Invalid EBML variable-length integer")
    value = int.from_bytes(data[pos : pos + length], "big")
    if not keep_marker:
        value &= (1 << (7 * length)) - 1
        if value == (1 << (7 * length)) - 1:
            value = None  # Unknown size (permitted for the Segment).
    return value, pos + length


def ebml_elements(data, start, end):
    pos = start
    while pos < end:
        ident, payload = vint(data, pos, True)
        size, payload = vint(data, payload, False)
        stop = end if size is None else payload + size
        if stop > end or payload > stop:
            raise ValueError("Invalid EBML element size")
        yield ident, pos, payload, stop
        pos = stop


def webm_index(data):
    for ident, _, start, end in ebml_elements(data, 0, len(data)):
        if ident == 0x18538067:  # Segment
            for kind, offset, _, _ in ebml_elements(data, start, end):
                yield kind, offset
            break


class WalkthroughSeeking(unittest.TestCase):
    def test_chapters_are_keyframes_in_both_formats(self):
        tour = json.loads((ROOT / "tour.json").read_bytes())
        starts = {Decimal(str(step["at"])) for step in tour["steps"]}
        for ext in ("mp4", "webm"):
            with self.subTest(container=ext):
                path = ROOT / "assets" / f"tour.{ext}"
                packets = json.loads(
                    subprocess.check_output(
                        [
                            "ffprobe",
                            "-v",
                            "error",
                            "-select_streams",
                            "v:0",
                            "-show_entries",
                            "packet=pts_time,flags",
                            "-of",
                            "json",
                            path,
                        ]
                    )
                )["packets"]
                keys = {Decimal(packet["pts_time"]) for packet in packets if "K" in packet["flags"]}
                self.assertFalse(starts - keys, f"{ext}: chapter(s) without keyframe: {sorted(starts - keys)}")

    def test_indexes_precede_media_data(self):
        for ext, elements, index, media in (
            ("mp4", mp4_boxes, b"moov", b"mdat"),
            ("webm", webm_index, 0x1C53BB6B, 0x1F43B675),
        ):
            with self.subTest(container=ext):
                data = (ROOT / "assets" / f"tour.{ext}").read_bytes()
                offsets = {}
                for kind, offset in elements(data):
                    offsets.setdefault(kind, offset)
                self.assertIn(index, offsets, f"{ext}: missing seek index")
                self.assertIn(media, offsets, f"{ext}: missing media data")
                self.assertLess(offsets[index], offsets[media], f"{ext}: seek index follows media data")
