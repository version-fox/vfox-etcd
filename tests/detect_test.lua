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

-- Only the given directories, files and version responses are visible to the probe.
local function fake(binaries, versions, directories)
    local probed = {}
    local options = {
        list_dirs = function(path)
            return directories and directories[path] or {}
        end,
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

-- The built-in mise backend keeps the archive directory. The vfox backend flattens it.
-- Neither installation has to be on PATH. Never run an alias or an arbitrary child.
local function check_mise(os_type, arch, environment, data, archive_arch)
    local sep = os_type == "windows" and "\\" or "/"
    local binary = sep .. (os_type == "windows" and "etcd.exe" or "etcd")
    local native = data .. sep .. "installs" .. sep .. "etcd"
    local flat = data .. sep .. "installs" .. sep .. "vfox-version-fox-vfox-etcd"
    local archive = sep .. "etcd-v3.7.5-" .. os_type .. "-" .. (archive_arch or arch)
    local first = native .. sep .. "3.7.5" .. archive
    local second = flat .. sep .. "3.8.0-alpha.0"
    local opts, probes = fake({
        [first .. binary] = true,
        [second .. binary] = true,
        [native .. sep .. "latest" .. archive .. binary] = true,
        [native .. sep .. "3.7.5" .. binary] = true,
        [native .. sep .. "3.7.6" .. archive .. binary] = true,
        [flat .. sep .. "3" .. binary] = true,
        [flat .. sep .. "3.7" .. binary] = true,
        [flat .. sep .. "3.7.5;other" .. binary] = true,
    }, {
        [first .. binary] = "3.7.5",
        [second .. binary] = "3.8.0-alpha.0",
    }, {
        [native] = { "latest", "3.7.5", "3.7.6" },
        [flat] = { "3", "3.7", "3.7.5;other", "3.8.0-alpha.0" },
    })
    opts.os, opts.arch = os_type, arch
    opts.getenv = function(name)
        return environment[name]
    end
    local result = detect.find_all(opts)
    assert(names(result) == "3.7.5-mise " .. first .. "; 3.8.0-alpha.0-mise " .. second, names(result))
    assert(result[1].note == first .. binary and result[2].note == second .. binary)
    assert(#probes == 2, table.concat(probes, "; "))
end

check_mise("linux", "amd64", { HOME = "/home/me" }, "/home/me/.local/share/mise")
check_mise("darwin", "arm64", { HOME = "/Users/me" }, "/Users/me/.local/share/mise")
check_mise("darwin", "arm64", { HOME = "/Users/me" }, "/Users/me/.local/share/mise", "amd64")
check_mise("darwin", "amd64", { MISE_DATA_DIR = "", XDG_DATA_HOME = "/my data/", HOME = "/Users/me" }, "/my data/mise")
check_mise("linux", "amd64", {
    MISE_DATA_DIR = "/opt/my mise/",
    XDG_DATA_HOME = "/other",
    HOME = "/home/me",
    PATH = "/opt/my mise/installs/vfox-version-fox-vfox-etcd/3"
        .. ":/opt/my mise/installs/etcd/3.7.5/etcd-v3.7.5-linux-amd64",
}, "/opt/my mise")
check_mise("windows", "amd64", { LOCALAPPDATA = "C:\\Users\\me\\Local" }, "C:\\Users\\me\\Local\\mise")
check_mise("windows", "amd64", { XDG_DATA_HOME = "D:\\data", LOCALAPPDATA = "C:\\local" }, "D:\\data\\mise")
check_mise("windows", "amd64", { MISE_DATA_DIR = "D:\\other\\", XDG_DATA_HOME = "D:\\data" }, "D:\\other")

-- Backends linked under the name "etcd" also put the version root or its bin
-- directory on PATH. Keep the existing link names without probing extra files.
local root = "/home/me/data/installs/etcd"
local flat, bin = root .. "/3.7.5", root .. "/3.5.12/bin"
local paths = { HOME = "/home/me", MISE_DATA_DIR = "/home/me/data", PATH = root .. "/latest:" .. flat .. ":" .. bin }
options, probed = fake({
    [flat .. "/etcd"] = true,
    [bin .. "/etcd"] = true,
    [root .. "/latest/etcd"] = true,
    [root .. "/3.6.8/etcd"] = true,
}, { [flat .. "/etcd"] = "3.7.5", [bin .. "/etcd"] = "3.5.12" }, { [root] = { "3.7.5", "3.5.12", "3.6.8" } })
options.getenv = function(name)
    return paths[name]
end
found = detect.find_all(options)
assert(names(found) == "3.7.5-path " .. flat .. "; 3.5.12-path " .. root .. "/3.5.12", names(found))
assert(#probed == 2, table.concat(probed, "; "))

-- The plugin's failpoint checkout puts etcd/bin on PATH under either tool name.
for _, tool in ipairs({ "etcd", "vfox-version-fox-vfox-etcd" }) do
    local tool_root = paths.MISE_DATA_DIR .. "/installs/" .. tool
    local prefix = tool_root .. "/3.5.12/etcd"
    local binary = prefix .. "/bin/etcd"
    paths.PATH = tool_root .. "/latest/etcd/bin:" .. prefix .. "/bin"
    options, probed = fake({
        [binary] = true,
        [tool_root .. "/latest/etcd/bin/etcd"] = true,
        [tool_root .. "/3.6.8/etcd/bin/etcd"] = true,
    }, { [binary] = "3.5.12" }, { [tool_root] = { "3.5.12", "3.6.8" } })
    options.getenv = function(name)
        return paths[name]
    end
    found = detect.find_all(options)
    assert(names(found) == "3.5.12-path " .. prefix, "missing failpoint build: " .. tool)
    assert(#probed == 1 and probed[1] == binary, table.concat(probed, "; "))
end

check_mise("linux", "amd64", { HOME = "/home/me", MISE_DATA_DIR = "~/my data" }, "/home/me/my data")
check_mise("linux", "amd64", { HOME = "/home/me", XDG_DATA_HOME = "~/data/" }, "/home/me/data/mise")
check_mise("windows", "amd64", { USERPROFILE = [[C:\me]], MISE_DATA_DIR = [[~\data]] }, [[C:\me\data]])
check_mise("windows", "amd64", { USERPROFILE = [[C:\me]], XDG_DATA_HOME = [[~\data]] }, [[C:\me\data\mise]])

-- New candidates go through the same target and activation checks as PATH entries.
local plugin_root = "/mise/installs/vfox-version-fox-vfox-etcd"
options, probed = fake({
    [plugin_root .. "/3.7.3/etcd"] = true,
    [plugin_root .. "/3.7.4/etcd"] = true,
    [plugin_root .. "/3.7.4/bin/etcd"] = true,
    [plugin_root .. "/3.7.5/etcd"] = true,
}, {}, { [plugin_root] = { "3.7.3", "3.7.4", "3.7.5" } })
options.getenv = function(name)
    return name == "MISE_DATA_DIR" and "/mise" or nil
end
options.resolve = function(dir)
    return dir == plugin_root .. "/3.7.3" and "/usr/bin" or dir
end
assert(#detect.find_all(options) == 0, "no valid activation target or version")
assert(#probed == 1 and probed[1] == plugin_root .. "/3.7.5/etcd", table.concat(probed, "; "))

-- A relative data directory would make the current project a source of executables.
-- cmd expands %variables% even inside quotes. Unsafe roots must not reach a shell.
for _, root in ipairs({
    ".",
    "relative",
    "/x/../data",
    "C:project",
    "C:\\x\\..",
    "C:\\%TEMP%",
    'C:\\x" & other',
    "C:\\x\nother",
}) do
    options = fake({}, {})
    options.os = root:match("^C:") and "windows" or "linux"
    options.getenv = function(name)
        if name == "MISE_DATA_DIR" or name == "ProgramData" then
            return root
        end
    end
    options.list_dirs = function(path)
        error("listed an unsafe directory: " .. path)
    end
    options.exists = function(path)
        assert(path:sub(1, #root) ~= root, "checked an unsafe path: " .. path)
        return false
    end
    assert(#detect.find_all(options) == 0)
end

-- Windows: PATH with semicolons and quoted entries, Program Files, Chocolatey and Scoop.
local windows_env = {
    USERPROFILE = "C:\\Users\\me",
    ProgramFiles = "C:\\Program Files",
    ["ProgramFiles(x86)"] = "C:\\Program Files (x86)",
    ProgramData = "D:\\Program Data\\",
    VFOX_HOME = "C:\\Users\\me\\.vfox",
    PATH = '"C:\\tools\\etcd\\bin";C:\\Program Files\\etcd;C:\\Users\\me\\scoop\\apps\\etcd\\current',
}
-- Detection must verify the Chocolatey installation before running a binary
-- under ProgramData. Anyone can create an unclaimed subdirectory there.
local admin, system, installer, other = "S-1-5-32-544", "S-1-5-18", "S-1-5-21-1001", "S-1-5-21-1002"
local popen, owners = io.popen, ""
io.popen = function()
    return {
        read = function()
            return owners
        end,
        close = function()
            return 0
        end,
    }
end
local dir = [[D:\Program Data\etcd]]
local spellings = {
    [[D:\Program Data\\etcd]],
    [[d:/program data/./.\Etcd\.]],
    [[D:\Program Data\other\..\etcd]],
    [[D:\..\Program Data\etcd]],
    [[\\?\D:\Program Data\etcd]],
    dir,
}
local files, versions = {}, {}
for _, path in ipairs(spellings) do
    local exe = path .. [[\etcd.exe]]
    files[exe], versions[exe] = true, "3.7.5"
end
local choco, probes = fake(files, versions)
choco.os = "windows"
choco.getenv = function(name)
    return name == "PATH" and table.concat(spellings, ";") or windows_env[name]
end
for _, values in ipairs({
    {}, -- no package or no access to the owner information
    { admin, installer, other, installer },
    { admin, installer, installer, other },
    { other, other, other, other },
}) do
    owners = table.concat(values, " ")
    assert(#detect.find_all(choco) == 0 and #probes == 0, "untrusted Chocolatey probe: " .. table.concat(probes, "; "))
end
owners = table.concat({ system, installer, admin, system }, " ")
assert(names(detect.find_all(choco)) == "3.7.5-system " .. dir)
assert(#probes == 1, "equivalent PATH entries must share one probe")
owners = table.concat({ admin, installer, installer, installer }, " ") .. "\r\n"
options = fake({
    ["C:\\tools\\etcd\\bin\\etcd.exe"] = true,
    ["C:\\Program Files\\etcd\\etcd.exe"] = true,
    ["C:\\Users\\me\\scoop\\apps\\etcd\\current\\etcd.exe"] = true,
    ["D:\\Program Data\\etcd\\etcd.exe"] = true,
}, {
    ["C:\\tools\\etcd\\bin\\etcd.exe"] = "3.5.12",
    ["C:\\Program Files\\etcd\\etcd.exe"] = "3.4.32",
    ["C:\\Users\\me\\scoop\\apps\\etcd\\current\\etcd.exe"] = "3.5.12",
    ["D:\\Program Data\\etcd\\etcd.exe"] = "3.7.5",
})
options.os = "windows"
options.getenv = function(name)
    return windows_env[name]
end
found = detect.find_all(options)
assert(
    names(found)
        == "3.5.12-path C:\\tools\\etcd; 3.4.32-system C:\\Program Files\\etcd; "
            .. "3.5.12-scoop C:\\Users\\me\\scoop\\apps\\etcd\\current; 3.7.5-system D:\\Program Data\\etcd",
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
io.popen = popen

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
