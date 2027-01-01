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

local etcd_utils = require("etcd_utils")

local detect = {}

local BREW_PREFIXES = { "/opt/homebrew", "/usr/local", "/home/linuxbrew/.linuxbrew" }
local NIX_PROFILE = "/run/current-system/sw"
-- vfox prepends the entire linked bin directory to PATH, including unrelated commands.
local SHARED_DIRS = {
    ["/"] = true,
    ["/bin"] = true,
    ["/sbin"] = true,
    ["/usr"] = true,
    ["/usr/bin"] = true,
    ["/usr/sbin"] = true,
    [NIX_PROFILE] = true,
    [NIX_PROFILE .. "/bin"] = true,
    [NIX_PROFILE .. "/sbin"] = true,
}
for _, prefix in ipairs(BREW_PREFIXES) do
    SHARED_DIRS[prefix] = true
    SHARED_DIRS[prefix .. "/bin"] = true
    SHARED_DIRS[prefix .. "/sbin"] = true
end

-- Compare drive paths by their Windows spelling, including when a PATH entry
-- uses a device prefix, repeated separators or dot segments. Leave UNC roots intact.
local function normalize(path, windows)
    local result = string.gsub(path, "\\", "/")
    if not windows then
        return result
    end
    result = result:lower():gsub("^//[?.]/(%a:/)", "%1")
    if not result:match("^%a:/") then
        return result
    end
    local parts = {}
    for part in result:sub(4):gmatch("[^/]+") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    return result:sub(1, 3) .. table.concat(parts, "/")
end

-- Drops trailing slashes, but keeps a bare root such as "/".
local function strip_trailing(dir)
    local stripped = string.gsub(dir, "[/\\]+$", "")
    if stripped == "" then
        return dir
    end
    return stripped
end

-- Never resolve a configured data directory relative to the current project or
-- let it introduce another PATH entry. cmd expands % and ! even inside quotes.
local function data_root(path, windows)
    if not path or path:find("%c") or (path .. "/"):find("[/\\]%.%.[/\\]") then
        return nil
    end
    if windows then
        if not path:match("^%a:[/\\]") or path:sub(3):find('["%%!&|^<>:*?;]') then
            return nil
        end
        path = path:gsub("/", "\\")
    elseif path:sub(1, 1) ~= "/" or path:find(":", 1, true) then
        return nil
    end
    return strip_trailing(path)
end

local function mise_data_dir(windows, getenv)
    local base = getenv("MISE_DATA_DIR")
    local suffix = ""
    if not base or base == "" then
        base = getenv("XDG_DATA_HOME")
        suffix = windows and "\\mise" or "/mise"
    end
    if not base or base == "" then
        base = getenv(windows and "LOCALAPPDATA" or "HOME")
        suffix = windows and "\\mise" or "/.local/share/mise"
    elseif base:sub(1, 2) == "~/" or (windows and base:sub(1, 2) == "~\\") then
        local home = getenv(windows and "USERPROFILE" or "HOME")
        if not home or home == "" then
            return nil
        end
        base = strip_trailing(home) .. base:sub(2)
    end
    base = data_root(base, windows)
    return base and base .. suffix
end

-- Only list direct, non-link children of the two known tool directories. Use
-- shell builtins so enumeration itself never runs a program found on PATH.
local function list_dirs(parent, windows)
    local command
    if windows then
        command = 'dir /b /a:d-l "' .. parent .. '" 2>nul'
    else
        -- A newline in a Unix directory name must not introduce another candidate.
        command = "for d in "
            .. etcd_utils.shell_quote(parent)
            .. [[/*; do if [ -d "$d" ] && [ ! -L "$d" ]; then printf '%s\000' "${d##*/}"; fi; done]]
    end
    local handle = io.popen and io.popen(command, "r")
    local dirs = {}
    if handle then
        for name in (handle:read("*a") or ""):gmatch(windows and "[^\r\n]+" or "[^%z]+") do
            table.insert(dirs, name)
        end
        handle:close()
    end
    return dirs
end

--- Returns the directories to probe, PATH first, and known sources by normalized path.
--- @param os_type string
--- @param getenv function
--- @param list function|nil
--- @param arch string|nil
--- @return table, table
function detect.candidate_dirs(os_type, getenv, list, arch)
    local windows = os_type == "windows"
    local sep = windows and "\\" or "/"
    local fixed, sources = {}, {}
    local chocolatey_dir
    if windows then
        for _, name in ipairs({ "ProgramFiles", "ProgramFiles(x86)" }) do
            local root = getenv(name)
            if root ~= nil and root ~= "" then
                table.insert(fixed, root .. "\\etcd")
            end
        end
        local program_data = data_root(getenv("ProgramData"), true)
        if program_data then
            chocolatey_dir = program_data .. "\\etcd"
            table.insert(fixed, chocolatey_dir)
            sources[normalize(chocolatey_dir, true)] = "system"
        end
        local home = getenv("USERPROFILE")
        if home ~= nil and home ~= "" then
            table.insert(fixed, home .. "\\scoop\\apps\\etcd\\current")
        end
    else
        for _, prefix in ipairs(BREW_PREFIXES) do
            table.insert(fixed, prefix .. "/opt/etcd/bin")
        end
    end

    local data = mise_data_dir(windows, getenv)
    local roots = {}
    if data then
        list = list or list_dirs
        arch = arch or RUNTIME.archType
        local function add_mise(dir)
            table.insert(fixed, dir)
            sources[normalize(dir, windows)] = "mise"
        end
        for _, tool in ipairs({ "etcd", "vfox-version-fox-vfox-etcd" }) do
            local root = data .. sep .. "installs" .. sep .. tool
            table.insert(roots, normalize(root, windows) .. "/")
            for _, version in ipairs(list(root, windows)) do
                if etcd_utils.is_valid_version(version) then
                    local dir = root .. sep .. version
                    local key = normalize(dir, windows)
                    if not windows then
                        -- A failpoint build puts its checkout's bin on PATH under either tool name.
                        sources[key .. "/etcd/bin"] = "path"
                    end
                    if tool == "etcd" then
                        -- Other backends put the version root or its bin directory
                        -- on PATH. Keep those links without probing them off PATH.
                        sources[key], sources[key .. "/bin"] = "path", "path"
                        local prefix = dir .. sep .. "etcd-v" .. version .. "-" .. os_type .. "-"
                        add_mise(prefix .. arch)
                        -- mise's aqua backend can select the Intel build for Rosetta.
                        if os_type == "darwin" and arch == "arm64" then
                            add_mise(prefix .. "amd64")
                        end
                    else
                        add_mise(dir)
                    end
                end
            end
        end
    end

    local dirs = {}
    local separator = windows and ";" or ":"
    for entry in string.gmatch(getenv("PATH") or "", "[^" .. separator .. "]+") do
        local dir = etcd_utils.trim((string.gsub(entry, '"', "")))
        local key = normalize(strip_trailing(dir), windows)
        if sources[key] == "system" then
            -- Probe the exact path whose owner we check, keeping its place in PATH.
            dir = chocolatey_dir
        end
        -- Even an active mise alias (3, 3.7, latest) must not become a moving link.
        for _, root in ipairs(roots) do
            if key:sub(1, #root) == root and not sources[key] then
                dir = ""
            end
        end
        if dir ~= "" then
            table.insert(dirs, dir)
        end
    end
    for _, dir in ipairs(fixed) do
        table.insert(dirs, dir)
    end
    return dirs, sources
end

-- An ordinary user can create a missing directory under ProgramData. Check
-- the package and the candidate without launching either choco or etcd. Pass
-- paths through the environment and use SIDs independent of the UI language.
-- Use Windows PowerShell's .NET APIs so a minimal PATH needs no ACL module.
local chocolatey_owners = [[
    $ErrorActionPreference = 'Stop';
    $root = $env:ChocolateyInstall;
    if (-not $root) { $root = $env:ProgramData + '\chocolatey' };
    $lib = $root + '\lib';
    $dir = $env:ProgramData + '\etcd';
    $exe = $dir + '\etcd.exe';
    $owners = foreach ($path in $root, $lib, ($lib + '\etcd'), $dir, $exe) {
        $item = if ($path -eq $exe) { [IO.FileInfo]::new($path) } else { [IO.DirectoryInfo]::new($path) };
        if (-not $item.Exists -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { exit 1 };
        if ($path -ne $lib) {
            $acl = $item.GetAccessControl([Security.AccessControl.AccessControlSections]::Owner);
            $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value
        }
    };
    [Console]::WriteLine($owners -join ' ')
]]

local function trusted_chocolatey(getenv)
    local root = getenv("ChocolateyInstall")
    if not io.popen or (root and root ~= "" and not data_root(root, true)) then
        return false
    end
    local cmd = [[""%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command "]]
        .. chocolatey_owners:gsub("\n", " ")
        .. '" 2>nul"'
    local handle = io.popen(cmd, "r")
    if not handle then
        return false
    end
    local output = handle:read("*a") or ""
    local status = handle:close()
    local owner, installer, dir, exe = output:match("^(%S+) (%S+) (%S+) (%S+)%s*$")
    local trusted = { ["S-1-5-18"] = true, ["S-1-5-32-544"] = true } -- SYSTEM and Administrators
    if (status ~= 0 and status ~= true) or not trusted[owner] then
        return false
    end
    -- The installing administrator can own the package and its extracted files.
    trusted[installer] = true
    return trusted[dir] and trusted[exe]
end

-- Check the directory behind a symlink, but link the original path so a Homebrew opt link tracks upgrades.
local function physical_dir(dir, mise)
    if io.popen == nil then
        return nil
    end
    local command = "d=" .. etcd_utils.shell_quote(dir) .. "; "
    if mise then
        -- Do not leave the listed version through a linked checkout, bin or executable.
        command = command .. [[ [ ! -L "${d%/bin}" ] && [ ! -L "$d" ] && [ ! -L "$d/etcd" ] && ]]
    end
    local handle = io.popen(command .. [[CDPATH= cd -P -- "$d" 2>/dev/null && pwd -P]], "r")
    if handle == nil then
        return nil
    end
    local path = handle:read("*l")
    handle:close()
    return path
end

local function can_link_unix_dir(dir, resolve, mise)
    local key = string.gsub(dir, "/+", "/")
    if SHARED_DIRS[key] then
        return false
    end
    local target = resolve(dir, mise)
    if target == nil or SHARED_DIRS[target] then
        return false
    end
    -- An alias to the NixOS system profile resolves into the store, just like a dedicated package.
    if target:match("^/nix/store/") then
        for _, suffix in ipairs({ "", "/bin", "/sbin" }) do
            if target == resolve(NIX_PROFILE .. suffix) then
                return false
            end
        end
    end
    return true
end

-- Link bin's parent for a dedicated install, or the directory itself for a flat archive.
local function prefix_of(dir)
    local parent = string.match(dir, "^(.*)[/\\]bin$")
    if parent == nil or parent == "" then
        return dir
    end
    return parent
end

-- Vfox keeps user/project links under .vfox (or the old .version-fox), even
-- when VFOX_HOME moves its shared install directory elsewhere.
local function is_managed(dir, os_type, getenv)
    local windows = os_type == "windows"
    local normalized = normalize(dir, windows)
    local path = "/" .. normalized .. "/"
    for _, root in ipairs({ ".vfox", ".version-fox" }) do
        for _, sub in ipairs({ "sdks", "cache" }) do
            if string.find(path, "/" .. root .. "/" .. sub .. "/etcd/", 1, true) then
                return true
            end
        end
        local pattern = "/" .. string.gsub(root, "([%.%-])", "%%%1") .. "/tmp/[^/]+/etcd/"
        if string.match(path, pattern) then
            return true
        end
    end
    local vfox_home = getenv("VFOX_HOME")
    if vfox_home ~= nil and vfox_home ~= "" then
        local root = normalize(strip_trailing(vfox_home), windows)
        for _, sub in ipairs({ "sdks", "cache" }) do
            local managed = root .. "/" .. sub .. "/etcd"
            -- Whole path segments only: .../sdks/etcd-tools is not an installation of vfox.
            if normalized == managed or string.sub(normalized, 1, #managed + 1) == managed .. "/" then
                return true
            end
        end
    end
    return string.match(normalized, "([^/]+)$") == "shims"
end

local function is_homebrew(dir)
    for _, marker in ipairs({ "/homebrew/", "linuxbrew", "/Cellar/", "/usr/local/opt/etcd/" }) do
        if string.find(dir, marker, 1, true) then
            return true
        end
    end
    return false
end

-- The source named after the version, so `vfox use` can tell the installations apart.
local function source_of(dir, os_type, getenv)
    if os_type == "windows" then
        local normalized = normalize(dir, true)
        if string.find(normalized, "/scoop/", 1, true) then
            return "scoop"
        end
        for _, name in ipairs({ "ProgramFiles", "ProgramFiles(x86)" }) do
            local root = normalize(getenv(name) or "", true)
            if root ~= "" and string.sub(normalized, 1, #root) == root then
                return "system"
            end
        end
        return "path"
    end
    if is_homebrew(dir) then
        return "brew"
    end
    if string.sub(dir, 1, 10) == "/usr/local" then
        return "local"
    end
    if string.sub(dir, 1, 4) == "/usr" then
        return "system"
    end
    if string.sub(dir, 1, 5) == "/opt/" then
        return "opt"
    end
    return "path"
end

--- Finds etcd installations that are on this machine and that vfox did not install. Each result is
--- named <version>-<source>, such as 3.5.12-system or 3.5.12-brew, and the first one of a name wins.
--- @param options table|nil os, arch, getenv, list_dirs, exists, resolve and probe replace the host's values for tests
--- @return table list of { version = name, path = prefix, note = binary }
function detect.find_all(options)
    options = options or {}
    local os_type = options.os or RUNTIME.osType
    local getenv = options.getenv or os.getenv
    local exists = options.exists or etcd_utils.file_exists
    local resolve = options.resolve or physical_dir
    local probe = options.probe or function(binary)
        return etcd_utils.probe_version(binary, os_type)
    end
    local windows = os_type == "windows"
    local binary_name = windows and "etcd.exe" or "etcd"
    local separator = windows and "\\" or "/"

    local found = {}
    local seen_dirs, seen_names, seen_prefixes = {}, {}, {}
    local dirs, sources = detect.candidate_dirs(os_type, getenv, options.list_dirs, options.arch)
    for _, candidate in ipairs(dirs) do
        local dir = strip_trailing(candidate)
        local key = normalize(dir, windows)
        if not seen_dirs[key] and not is_managed(dir, os_type, getenv) then
            seen_dirs[key] = true
            local binary = dir .. separator .. binary_name
            local prefix = prefix_of(dir)
            if
                (sources[key] ~= "system" or trusted_chocolatey(getenv))
                and exists(binary)
                and normalize(etcd_utils.bin_dir(prefix, os_type, exists), windows) == key
                and (windows or can_link_unix_dir(dir, resolve, sources[key] ~= nil))
            then
                local version = probe(binary)
                if version ~= nil then
                    local name = version .. "-" .. (sources[key] or source_of(dir, os_type, getenv))
                    local prefix_key = normalize(prefix, windows)
                    if not seen_names[name] and not seen_prefixes[prefix_key] then
                        seen_names[name] = true
                        seen_prefixes[prefix_key] = true
                        table.insert(found, { version = name, path = prefix, note = binary })
                    end
                end
            end
        end
    end
    return found
end

return detect
