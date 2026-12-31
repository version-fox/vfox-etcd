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

package.path = "./lib/?.lua;" .. package.path
local test = require("vfox.test")
local etcd_utils = require("etcd_utils")

-- Emptying PATH alone still leaves the host's Homebrew formula and mise installs visible.
etcd_utils.file_exists = function()
    return false
end
io.popen = function()
    return nil
end

local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = { PATH = "", HOME = "/nonexistent/vfox-etcd-test" },
})
local found = plugin:Detect({})
assert(type(found) == "table" and #found == 0, "no installed etcd, no links")
