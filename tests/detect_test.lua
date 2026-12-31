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

-- Detect looks at PATH and the usual directories, names each installation <version>-<source>, and skips
-- what vfox manages, version-manager shims, and whatever does not answer to --version.
package.path = "./lib/?.lua;" .. package.path
local test = require("vfox.test")
test.load({ os = "linux", arch = "amd64", env = {} })
local detect = require("detect_etcd")

-- The file system and the probe are replaced: binaries maps a path to true, versions maps it to the
-- version it reports.
local function fake(binaries, versions)
    local probed = {}
    local options = {
        exists = function(path)
            return binaries[path] ~= nil
        end,
        resolve = function(dir)
            return dir
        end,
        probe = function(binary)
            table.insert(probed, binary)
            return versions[binary]
        end,
    }
    return options, probed
end

local function names(found)
    local result = {}
    for _, item in ipairs(found) do
        table.insert(result, item.version .. " " .. item.path)
    end
    return table.concat(result, "; ")
end

-- Linux: PATH first, then the fixed directories. A duplicate name or prefix is kept once, and what vfox
-- manages (sdks/etcd and cache/etcd under its home) is never probed.
local env = {
    HOME = "/home/me",
    PATH = "/usr/local/etcd/bin:/usr/lib/etcd/bin:/home/me/tools/bin:/home/me/.vfox/sdks/etcd-tools/bin"
        .. ":/usr/lib/etcd/bin/"
        .. ":/home/me/.vfox/cache/etcd/v-3.5.12/etcd-3.5.12/bin:/home/me/.vfox/sdks/etcd/v-3.5.12/bin"
        .. ":/home/me/.local/share/mise/shims",
}
local options, probed = fake({
    ["/usr/local/etcd/bin/etcd"] = true,
    ["/usr/lib/etcd/bin/etcd"] = true,
    ["/home/me/tools/bin/etcd"] = true,
    ["/home/me/.vfox/sdks/etcd-tools/bin/etcd"] = true,
    ["/home/me/.vfox/cache/etcd/v-3.5.12/etcd-3.5.12/bin/etcd"] = true,
    ["/home/me/.vfox/sdks/etcd/v-3.5.12/bin/etcd"] = true,
    ["/home/me/.local/share/mise/shims/etcd"] = true,
    ["/opt/homebrew/opt/etcd/bin/etcd"] = true,
    ["/usr/local/opt/etcd/bin/etcd"] = true,
    ["/home/linuxbrew/.linuxbrew/opt/etcd/bin/etcd"] = true,
}, {
    ["/usr/local/etcd/bin/etcd"] = "3.4.32",
    ["/usr/lib/etcd/bin/etcd"] = "3.5.12",
    ["/home/me/tools/bin/etcd"] = "3.5.12",
    ["/home/me/.vfox/sdks/etcd-tools/bin/etcd"] = "3.6.0",
    ["/opt/homebrew/opt/etcd/bin/etcd"] = "3.8.0-alpha.0",
    ["/usr/local/opt/etcd/bin/etcd"] = "3.5.12",
    ["/home/linuxbrew/.linuxbrew/opt/etcd/bin/etcd"] = "3.6.0",
})
options.os = "linux"
options.getenv = function(name)
    return env[name]
end
local found = detect.find_all(options)
assert(
    names(found)
        == "3.4.32-local /usr/local/etcd; 3.5.12-system /usr/lib/etcd; 3.5.12-path /home/me/tools; "
            .. "3.6.0-path /home/me/.vfox/sdks/etcd-tools; 3.8.0-alpha.0-brew /opt/homebrew/opt/etcd; "
            .. "3.5.12-brew /usr/local/opt/etcd; 3.6.0-brew /home/linuxbrew/.linuxbrew/opt/etcd",
    names(found)
)
assert(found[2].note == "/usr/lib/etcd/bin/etcd", found[2].note)
for _, binary in ipairs(probed) do
    assert(binary ~= "/home/me/.local/share/mise/shims/etcd", "shims are not probed")
    assert(binary ~= "/home/me/.vfox/sdks/etcd/v-3.5.12/bin/etcd", "vfox installs are not probed")
    assert(binary ~= "/home/me/.vfox/cache/etcd/v-3.5.12/etcd-3.5.12/bin/etcd", "vfox caches are not probed")
end

-- A binary that does not report an etcd version is left out.
options = fake({ ["/opt/etcd/bin/etcd"] = true }, {})
options.os = "linux"
options.getenv = function(name)
    return name == "PATH" and "/opt/etcd/bin" or nil
end
assert(#detect.find_all(options) == 0, "no version, no installation")

-- Windows: PATH with semicolons and quoted entries, Program Files and Scoop.
local windows_env = {
    USERPROFILE = "C:\\Users\\me",
    ProgramFiles = "C:\\Program Files",
    ["ProgramFiles(x86)"] = "C:\\Program Files (x86)",
    VFOX_HOME = "C:\\Users\\me\\.vfox",
    PATH = '"C:\\tools\\etcd\\bin";C:\\Program Files\\etcd;C:\\Users\\me\\scoop\\apps\\etcd\\current',
}
options = fake({
    ["C:\\tools\\etcd\\bin\\etcd.exe"] = true,
    ["C:\\Program Files\\etcd\\etcd.exe"] = true,
    ["C:\\Users\\me\\scoop\\apps\\etcd\\current\\etcd.exe"] = true,
}, {
    ["C:\\tools\\etcd\\bin\\etcd.exe"] = "3.5.12",
    ["C:\\Program Files\\etcd\\etcd.exe"] = "3.4.32",
    ["C:\\Users\\me\\scoop\\apps\\etcd\\current\\etcd.exe"] = "3.5.12",
})
options.os = "windows"
options.getenv = function(name)
    return windows_env[name]
end
found = detect.find_all(options)
assert(
    names(found)
        == "3.5.12-path C:\\tools\\etcd; 3.4.32-system C:\\Program Files\\etcd; "
            .. "3.5.12-scoop C:\\Users\\me\\scoop\\apps\\etcd\\current",
    names(found)
)

-- A vfox install on Windows is skipped, whatever the case of the PATH entry that points at it.
local vfox_dir = "c:\\users\\ME\\.VFOX\\sdks\\etcd\\v-3.5.12"
options = fake({ [vfox_dir .. "\\etcd.exe"] = true }, { [vfox_dir .. "\\etcd.exe"] = "3.5.12" })
options.os = "windows"
options.getenv = function(name)
    if name == "PATH" then
        return vfox_dir
    end
    return windows_env[name]
end
assert(#detect.find_all(options) == 0, "vfox installs are skipped")

local function check_skipped_paths(os_type, env, dirs, unmanaged)
    local separator = os_type == "windows" and "\\" or "/"
    local path_separator = os_type == "windows" and ";" or ":"
    local binary = os_type == "windows" and "etcd.exe" or "etcd"
    local binaries, versions = {}, {}
    local entries = {}
    for _, dir in ipairs(dirs) do
        local path = dir .. separator .. binary
        binaries[path], versions[path] = true, "3.5.12"
        table.insert(entries, dir)
    end
    local unmanaged_binary = unmanaged .. separator .. binary
    binaries[unmanaged_binary], versions[unmanaged_binary] = true, "3.5.12"
    table.insert(entries, unmanaged)
    env.PATH = table.concat(entries, path_separator)
    local opts, probes = fake(binaries, versions)
    opts.os = os_type
    opts.getenv = function(name)
        return env[name]
    end
    local result = detect.find_all(opts)
    assert(#probes == 1 and probes[1] == unmanaged_binary, table.concat(probes, "; "))
    assert(#result == 1 and result[1].note == unmanaged_binary, names(result))
end

-- Linking a shared directory would put all its commands ahead of the user's own tools.
check_skipped_paths("linux", {}, {
    "/",
    "/bin",
    "/sbin",
    "/usr",
    "/usr/bin",
    "/usr/sbin",
    "/usr/local",
    "/usr/local/bin",
    "/usr/local/sbin",
    "/usr//local/bin",
    "/home/linuxbrew/.linuxbrew",
    "/home/linuxbrew/.linuxbrew/bin",
    "/home/linuxbrew/.linuxbrew/sbin",
    "/run/current-system/sw",
    "/run/current-system/sw/bin",
    "/run/current-system/sw/sbin",
}, "/usr/local/etcd/bin")
check_skipped_paths("darwin", {}, {
    "/usr/local/bin",
    "/opt/homebrew",
    "/opt/homebrew/bin",
    "/opt/homebrew/sbin",
}, "/opt/homebrew/Cellar/etcd/3.5.12/bin")

-- EnvKeys prefers bin/etcd to a second executable at the root of the same prefix.
-- Only the directory that would be activated may supply the version.
check_skipped_paths("linux", {}, { "/tmp/mixed" }, "/tmp/mixed/bin")

-- A directory symlink can put the same shared commands on PATH under an unrelated name.
options, probed = fake({ ["/home/me/bin/etcd"] = true }, { ["/home/me/bin/etcd"] = "3.5.12" })
options.os = "linux"
options.getenv = function(name)
    return name == "PATH" and "/home/me/bin" or nil
end
options.resolve = function()
    return "/usr/bin"
end
assert(#detect.find_all(options) == 0 and #probed == 0, "a link to /usr/bin is shared too")

-- Session, project and legacy user links can point at an installed etcd. A separate
-- VFOX_HOME only changes the shared directories, not these user/project links.
check_skipped_paths("linux", { HOME = "/home/me", VFOX_HOME = "/mnt/sdk/" }, {
    "/home/me/.vfox/sdks/etcd",
    "/home/me/.version-fox/sdks/etcd",
    "/home/me/.vfox/tmp/20261223-42/etcd",
    "/home/me/.version-fox/tmp/20261223-42/etcd",
    "/projects/game/.vfox/sdks/etcd",
    "/mnt/sdk/cache/etcd/v-3.5.12/etcd-3.5.12",
}, "/projects/game/.vfox/sdks/etcd-tools")

check_skipped_paths("windows", { USERPROFILE = "C:\\Users\\me", VFOX_HOME = "D:\\vfox-sdk\\" }, {
    "C:\\Users\\me\\.VFOX\\sdks\\etcd",
    "C:\\Users\\me\\.version-fox\\tmp\\20261223-42\\etcd",
    "C:\\Projects\\game\\.vfox\\sdks\\etcd",
    "D:\\vfox-sdk\\cache\\etcd\\v-3.5.12\\etcd-3.5.12",
}, "C:\\Projects\\game\\.vfox\\sdks\\etcd-tools")
