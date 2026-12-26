-- Copyright 2026 version-fox and contributors
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--   http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.

-- The published 3.4.15 checksums name and describe the 3.4.9 ZIPs.
local test = require("vfox.test")
local base = "https://github.com/etcd-io/etcd/releases/download/v3.4.15/"
local sums = [[
39932ca56b9821b341ffb00e52de238334ba965a6b03d3d3715d328da57de24d  etcd-v3.4.9-darwin-amd64.zip
cbd2d347cb6b5429edca948a5391f24398a94d1c9e6a4165d1adb17eede8ac3e  etcd-v3.4.9-windows-amd64.zip
]]
local plugin = test.load({
    os = "darwin",
    arch = "amd64",
    http = function(request)
        if request.url == "https://github.com/etcd-io/etcd/releases/tag/v3.4.15" then
            return { status_code = 200, body = "", headers = {} }
        end
        if request.url == base .. "SHA256SUMS" then
            return { status_code = 200, body = sums, headers = {} }
        end
        return { status_code = 404, body = "", headers = {} }
    end,
})

local expected = {
    darwin = "c596709069193bffc639a22558bdea4d801128e635909ea01a6fd5b5c85da729",
    windows = "f25c052d3a36582edbf11a396d617b6f1e3022d90d070a972d83fbb64f932a40",
}
for platform, digest in pairs(expected) do
    RUNTIME.osType = platform
    local info = plugin:PreInstall({ version = "3.4.15" })
    assert(info.url == base .. "etcd-v3.4.15-" .. platform .. "-amd64.zip", info.url)
    assert(info.sha256 == digest, info.sha256)
end

-- A corrected upstream entry takes precedence over the pin.
RUNTIME.osType = "windows"
local published = string.rep("a", 64)
sums = published .. "  etcd-v3.4.15-windows-amd64.zip\n"
assert(plugin:PreInstall({ version = "3.4.15" }).sha256 == published)
RUNTIME.archType = "arm64"
assert(plugin:PreInstall({ version = "3.4.15" }) == nil, "an unsupported platform must still be refused")
