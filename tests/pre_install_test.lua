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

-- PreInstall on Linux amd64: the archive URL, the checksum taken from SHA256SUMS, and the failures.
local test = require("vfox.test")

local SHA256SUMS_URL = "https://github.com/etcd-io/etcd/releases/download/v3.5.12/SHA256SUMS"
local RELEASE_PAGE = "https://github.com/etcd-io/etcd/releases/tag/v3.5.12"
local ARCHIVE = "etcd-v3.5.12-linux-amd64.tar.gz"
local CHECKSUM = "1111111111111111111111111111111111111111111111111111111111111111"

-- The handler answers from these variables, which a case may change before it calls the hook.
local sums = CHECKSUM
    .. "  "
    .. ARCHIVE
    .. "\n"
    .. "2222222222222222222222222222222222222222222222222222222222222222  etcd-v3.5.12-linux-arm64.tar.gz\n"
local status = 200
local requests = {}

-- The lines the hook prints. A refusal prints its message and returns nothing, instead of raising an error.
local printed = {}
print = function(line)
    table.insert(printed, line)
end

local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = {},
    http = function(request)
        table.insert(requests, request.url)
        if request.url == SHA256SUMS_URL then
            return { status_code = status, body = sums, headers = {} }
        end
        if request.url == RELEASE_PAGE then
            return { status_code = 200, body = '<meta name="selected-link" value="repo_releases">', headers = {} }
        end
        if
            request.url == "https://github.com/etcd-io/etcd/releases/tag/v3.8.0-alpha.0"
            or request.url == "https://github.com/etcd-io/etcd/releases/tag/v3.3.16"
        then
            return { status_code = 200, body = '<meta name="selected-link" value="repo_tags">', headers = {} }
        end
        return { status_code = 404, body = "", headers = {} }
    end,
})

local info = plugin:PreInstall({ version = "3.5.12" })
assert(info.version == "3.5.12")
assert(info.url == "https://github.com/etcd-io/etcd/releases/download/v3.5.12/" .. ARCHIVE, info.url)
assert(info.sha256 == CHECKSUM, tostring(info.sha256))

-- A checksum that is missing refuses the install, and the hook prints why: vfox skips verification when none is given,
-- so the archive would be installed unverified.
sums = "2222222222222222222222222222222222222222222222222222222222222222  etcd-v3.5.12-linux-arm64.tar.gz\n"
printed = {}
local refused = plugin:PreInstall({ version = "3.5.12" })
assert(refused == nil, tostring(refused))
local expected = "etcd 3.5.12 has no Linux amd64 build, see " .. RELEASE_PAGE .. " for the archives it has"
assert(#printed == 1 and printed[1] == expected, table.concat(printed, "\n"))
sums = CHECKSUM .. "  " .. ARCHIVE .. "\n"

-- A failed SHA256SUMS download fails too, and names the status.
local ok, err
status = 500
ok, err = pcall(function()
    return plugin:PreInstall({ version = "3.5.12" })
end)
assert(not ok and string.find(tostring(err), "HTTP 500", 1, true), tostring(err))

-- A release without a SHA256SUMS answers 404, and the install stops with that status.
status = 404
ok, err = pcall(function()
    return plugin:PreInstall({ version = "3.5.12" })
end)
assert(not ok and string.find(tostring(err), "HTTP 404", 1, true), tostring(err))
status = 200

-- A version that is not a release never reaches the network. The hook prints why and returns nothing, so vfox prints
-- no stack traceback.
requests = {}
printed = {}
refused = plugin:PreInstall({ version = "3.5.12; id" })
assert(refused == nil, tostring(refused))
assert(#printed == 1 and string.find(printed[1], "invalid etcd version", 1, true), table.concat(printed, "\n"))
assert(#requests == 0, "no request for an invalid version")

-- Both a missing tag and a tag without a release stop before the checksum request, with the same refusal.
for _, version in ipairs({ "9.9.9", "3.8.0-alpha.0", "3.3.16" }) do
    requests = {}
    printed = {}
    refused = plugin:PreInstall({ version = version })
    assert(refused == nil, tostring(refused))
    local message = "there is no etcd release "
        .. version
        .. ", see https://github.com/etcd-io/etcd/releases for the releases that exist"
    assert(#printed == 1 and printed[1] == message, table.concat(printed, "\n"))
    assert(
        #requests == 1 and requests[1] == "https://github.com/etcd-io/etcd/releases/tag/v" .. version,
        table.concat(requests, " ")
    )
end
