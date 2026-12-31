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

local http = require("http")
local pinned_checksums = require("pinned_checksums")

local etcd_utils = {}

--- Release archives and their SHA256SUMS are published on GitHub, one directory per tag.
etcd_utils.RELEASE_URL = "https://github.com/etcd-io/etcd/releases/download/v"
--- GitHub also serves this page for a tag with no release.
etcd_utils.RELEASE_PAGE_URL = "https://github.com/etcd-io/etcd/releases/tag/v"
--- The Makefile of each release, read at its tag. A tag does not move, so this is the Makefile that the clone gets.
etcd_utils.MAKEFILE_URL_PREFIX = "https://raw.githubusercontent.com/etcd-io/etcd/v"
--- The source of the failpoint build.
etcd_utils.REPOSITORY_URL = "https://github.com/etcd-io/etcd.git"
--- The start of the URL of the released versions, one per line: see versions_url for the rest.
etcd_utils.VERSIONS_URL_PREFIX = "https://fastly.jsdelivr.net/gh/version-fox/vfox-etcd@v"
--- From this version on, releases must publish SHA256SUMS. The 3.4.15 file omits two ZIPs, which the plugin pins.
--- An older release may publish no SHA256SUMS, so its archives are checked against the SHA-256 values pinned in
--- pinned_checksums.lua. Keep it in step with CHECKSUMS_FROM in assets/get_all_etcd_versions.py.
etcd_utils.CHECKSUMS_FROM = "3.4.0"

-- A release number, with an optional pre-release suffix such as 3.8.0-alpha.0. Only
-- strings of this shape reach a download URL or the shell of the failpoint build.
local VERSION_PATTERN = "^%d+%.%d+%.%d+[%w%.%-]*$"

--- Reports whether version is a release number the plugin can download or build.
--- @param version any
--- @return boolean
function etcd_utils.is_valid_version(version)
    return type(version) == "string" and string.match(version, VERSION_PATTERN) ~= nil
end

--- Removes spaces and line breaks at both ends of value.
--- @param value string
--- @return string
function etcd_utils.trim(value)
    local result = string.gsub(value, "^%s+", "")
    result = string.gsub(result, "%s+$", "")
    return result
end

--- Downloads url and returns the response. Network failures and HTTP errors stop the hook with the URL in the
--- message, except allowed_status, which is returned for the caller to handle.
--- @param url string
--- @param allowed_status integer|nil an HTTP status to return instead of failing, such as 404
--- @return table
local function fetch(url, allowed_status)
    local resp, err = http.get({ url = url })
    if err ~= nil then
        error("could not download " .. url .. ": " .. tostring(err))
    end
    local allowed = allowed_status ~= nil and resp ~= nil and resp.status_code == allowed_status
    if resp == nil or (resp.status_code ~= 200 and not allowed) then
        error("could not download " .. url .. ": HTTP " .. tostring(resp and resp.status_code))
    end
    return resp
end

--- Returns the URL of assets/versions.txt at the release tag of plugin_version. A tag does not move, so every
--- release lists the versions it was released with. The default branch is not read: jsDelivr can serve an old copy
--- of it, and two hosts can disagree. The update_etcd_versions workflow refreshes the file on the default branch, and
--- a release carries that refreshed list once it is tagged.
--- @param plugin_version string the plugin version from metadata.lua, such as 0.2.1
--- @return string
function etcd_utils.versions_url(plugin_version)
    if type(plugin_version) ~= "string" or string.match(plugin_version, "^%d+%.%d+%.%d+$") == nil then
        error("invalid plugin version " .. tostring(plugin_version) .. ", expected a release such as 0.2.1")
    end
    return etcd_utils.VERSIONS_URL_PREFIX .. plugin_version .. "/assets/versions.txt"
end

--- Returns the released versions for `vfox search etcd`, as the release tag of plugin_version lists them.
--- @param plugin_version string
--- @return table
function etcd_utils.get_release_versions(plugin_version)
    local body = fetch(etcd_utils.versions_url(plugin_version)).body
    local result = {}
    for line in string.gmatch(body, "[^\n]+") do
        local version = etcd_utils.trim(line)
        if etcd_utils.is_valid_version(version) then
            table.insert(result, { version = version })
        end
    end
    return result
end

--- Returns the name of the release archive etcd publishes for a platform, such as
--- etcd-v3.5.12-linux-amd64.tar.gz or etcd-v3.5.12-windows-amd64.zip.
--- @param version string
--- @param os_type string vfox's RUNTIME.osType: linux, darwin or windows
--- @param arch_type string vfox's RUNTIME.archType: amd64 or arm64
--- @return string
function etcd_utils.archive_name(version, os_type, arch_type)
    local extension = os_type == "linux" and ".tar.gz" or ".zip"
    return "etcd-v" .. version .. "-" .. string.lower(os_type) .. "-" .. string.lower(arch_type) .. extension
end

--- The operating systems as the messages name them. vfox reports macOS as darwin.
local OS_NAMES = { linux = "Linux", darwin = "macOS", windows = "Windows" }

--- Returns the message for a platform that a release publishes no archive for, such as "etcd 3.7.4 has no Windows
--- arm64 build, see https://github.com/etcd-io/etcd/releases/tag/v3.7.4 for the archives it has". It names the release
--- page, which lists the archives that the release has. A release older than CHECKSUMS_FROM may publish no SHA256SUMS,
--- and the plugin knows only the archives it pins. For such a release the message says that the plugin has no checksum
--- for the platform, and does not say that the release has no build.
--- @param version string a release number that passed is_valid_version
--- @param os_type string vfox's RUNTIME.osType
--- @param arch_type string vfox's RUNTIME.archType
--- @return string
function etcd_utils.no_build_message(version, os_type, arch_type)
    local platform = (OS_NAMES[os_type] or os_type) .. " " .. arch_type
    local page = etcd_utils.RELEASE_PAGE_URL .. version
    if etcd_utils.is_before_checksums(version) then
        return string.format(
            "etcd %s has no %s build that the plugin has a checksum for, see %s for the archives it has",
            version,
            platform,
            page
        )
    end
    return string.format("etcd %s has no %s build, see %s for the archives it has", version, platform, page)
end

--- Reports whether version is older than CHECKSUMS_FROM. A pre-release sorts before its release, so 3.4.0-rc.1 is
--- older than 3.4.0.
--- @param version string a release number that passed is_valid_version
--- @return boolean
function etcd_utils.is_before_checksums(version)
    local function parts(value)
        local major, minor, patch, rest = string.match(value, "^(%d+)%.(%d+)%.(%d+)(.*)$")
        if major == nil then
            return nil
        end
        return { tonumber(major), tonumber(minor), tonumber(patch), rest == "" and 1 or 0 }
    end
    local current = parts(version)
    local limit = parts(etcd_utils.CHECKSUMS_FROM)
    if current == nil or limit == nil then
        return false
    end
    for i = 1, 4 do
        if current[i] ~= limit[i] then
            return current[i] < limit[i]
        end
    end
    return false
end

--- Returns the pinned SHA-256 for this exact archive, or nil when the plugin has none.
--- @param version string
--- @param file_name string
--- @return string|nil
local function pinned_checksum(version, file_name)
    local pins = pinned_checksums[version]
    if pins == nil then
        return nil
    end
    return pins[file_name]
end

--- GitHub returns 404 for a missing tag, but 200 with the Tags tab selected for a tag without a release.
--- Check the selected tab on the page we already fetch, before looking for checksums or a Makefile.
--- @param version string
--- @return string|nil refusal nil when GitHub has a release named version
function etcd_utils.release_refusal(version)
    local resp = fetch(etcd_utils.RELEASE_PAGE_URL .. version, 404)
    if resp.status_code == 404 or string.match(resp.body, '<meta%s+name="selected%-link"%s+value="repo_tags"') then
        return "there is no etcd release "
            .. version
            .. ", see https://github.com/etcd-io/etcd/releases for the releases that exist"
    end
    return nil
end

--- Prefer the published checksum for the exact archive. Fall back to a pin only when no entry matches.
--- PreInstall refuses archives with neither checksum because vfox would otherwise skip verification.
--- @param version string
--- @param file_name string
--- @return string|nil checksum nil when the release publishes no archive for file_name
--- @return string|nil source "published" or "pinned"
function etcd_utils.get_sha256sums(version, file_name)
    local url = etcd_utils.RELEASE_URL .. version .. "/SHA256SUMS"
    local before = etcd_utils.is_before_checksums(version)
    local resp = fetch(url, before and 404 or nil)
    if resp.status_code ~= 404 then
        local published
        for line in string.gmatch(resp.body, "[^\r\n]+") do
            local checksum, name = line:match("^%s*(%x+)%s+%*?(%S+)%s*$")
            if not checksum or #checksum ~= 64 then
                error("invalid SHA-256 entry in " .. url)
            end
            -- Some releases name each archive by its download URL rather than by its file name.
            if string.match(name, "([^/]+)$") == file_name then
                if published then
                    error("duplicate entries for " .. file_name .. " in " .. url)
                end
                published = checksum:lower()
            end
        end
        if published then
            return published, "published"
        end
    end
    local pinned = pinned_checksum(version, file_name)
    if pinned ~= nil then
        return pinned, "pinned"
    end
    return nil
end

--- Returns the note PreInstall prints when an archive is checked against a pinned SHA-256.
--- @param version string
--- @param file_name string
--- @return string
function etcd_utils.pinned_notice(version, file_name)
    return string.format(
        "etcd %s publishes no checksum for %s, so the archive is checked against the SHA-256 pinned in this plugin.",
        version,
        file_name
    )
end

--- Reports whether a file can be opened at path. The check is portable, unlike `[ -d ]`, which
--- does not exist in Windows' cmd and breaks on paths with spaces.
--- @param path string
--- @return boolean
function etcd_utils.file_exists(path)
    local file = io.open(path, "rb")
    if file == nil then
        return false
    end
    file:close()
    return true
end

--- Detect must probe the same directory that EnvKeys puts on PATH. A linked prefix uses bin,
--- a source build uses etcd/bin, and a flat archive keeps its binaries at the root.
--- @param path string
--- @param os_type string
--- @param exists function|nil
--- @return string
function etcd_utils.bin_dir(path, os_type, exists)
    exists = exists or etcd_utils.file_exists
    local separator = os_type == "windows" and "\\" or "/"
    local binary = os_type == "windows" and "etcd.exe" or "etcd"
    for _, dir in ipairs({ path .. separator .. "bin", path .. separator .. "etcd" .. separator .. "bin" }) do
        if exists(dir .. separator .. binary) then
            return dir
        end
    end
    return path
end

--- Older binaries print "etcd version 2.0.10" or just a tag such as v0.3.0.
--- @param output string
--- @return string|nil
function etcd_utils.parse_version(output)
    local version = string.match(output, "etcd Version:%s*(%S+)")
    if version == nil then
        version = string.match(output, "^%s*etcd version%s+(%S+)")
    end
    if version == nil then
        version = string.match(output, "^%s*v(%d+%.%d+%.%d+[%w%.%-]*)%s*$")
    end
    if version ~= nil and etcd_utils.is_valid_version(version) then
        return version
    end
    return nil
end

--- Quotes value for a POSIX shell.
--- @param value string
--- @return string
function etcd_utils.shell_quote(value)
    return "'" .. string.gsub(value, "'", "'\\''") .. "'"
end

--- Runs the etcd binary with --version and returns the version it reports, or nil when it does not run.
--- @param binary string path of the executable
--- @param os_type string vfox's RUNTIME.osType
--- @return string|nil
function etcd_utils.probe_version(binary, os_type)
    if io.popen == nil then
        return nil
    end
    local quoted = os_type == "windows" and ('"' .. binary .. '"') or etcd_utils.shell_quote(binary)
    local handle = io.popen(quoted .. " --version 2>&1", "r")
    if handle == nil then
        return nil
    end
    local output = handle:read("*a") or ""
    handle:close()
    return etcd_utils.parse_version(output)
end

--- Returns the shell command that builds etcd with failpoints in path. The clone is the release tag of
--- version, so the build matches the version that vfox reports, and not the default branch.
---
--- The 3.6 and 3.7 makefiles run $(GOPATH)/bin/gofail directly. Use one GOPATH entry and point GOBIN and PATH at
--- its bin directory for the build, so `go install` and older makefiles using PATH find the same executable.
--- Some lines have a `gofail-enable` target, which enables the failpoints itself: 3.4 has it in the root
--- Makefile, 3.6 in the makefile that the root Makefile includes. Others, such as 3.5, have none, so the command
--- installs gofail and lets the build enable the failpoints. `make -q` finds the target wherever it is defined: it
--- exits 2 when there is no such target, and 0 or 1 when there is. For 3.4 and 3.5 the build also needs
--- FAILPOINTS=true, or etcd's build script switches the failpoints off again.
--- @param path string the vfox install directory
--- @param version string
--- @return string
function etcd_utils.failpoint_build_command(path, version)
    if not etcd_utils.is_valid_version(version) then
        error("invalid etcd version " .. tostring(version))
    end
    return "cd "
        .. etcd_utils.shell_quote(path)
        .. " && git clone --depth 1 --branch v"
        .. version
        .. " "
        .. etcd_utils.REPOSITORY_URL
        .. " etcd"
        .. " && cd etcd"
        .. ' && GOPATH="$(go env GOPATH)" && GOPATH="${GOPATH%%:*}" && [ -n "$GOPATH" ]'
        .. ' && export GOPATH GOBIN="$GOPATH/bin" PATH="$GOPATH/bin:$PATH"'
        .. " && if make -q gofail-enable >/dev/null 2>&1 || [ $? -eq 1 ]; then make gofail-enable; else make install-gofail; fi"
        .. " && FAILPOINTS=true make build"
end

--- The programs a failpoint build runs. They have to be on PATH before the plugin clones etcd.
etcd_utils.BUILD_TOOLS = { "git", "go", "make" }

--- Reports whether name can be run from PATH. `command -v` is a builtin of the POSIX shells that the failpoint
--- build runs in, so the check is for Linux and macOS.
--- @param name string
--- @return boolean
function etcd_utils.has_command(name)
    return os.execute("command -v " .. name .. " >/dev/null 2>&1") == 0
end

--- Returns the BUILD_TOOLS that are not on PATH, in their order.
--- @return table
function etcd_utils.missing_build_tools()
    local missing = {}
    for _, name in ipairs(etcd_utils.BUILD_TOOLS) do
        if not etcd_utils.has_command(name) then
            table.insert(missing, name)
        end
    end
    return missing
end

--- Returns the message that refuses the value of BUILD_WITH_FAILPOINT, or nil for a value the plugin accepts. Only
--- "yes" turns on the failpoint build, and unset, empty and "no" install the official build. Any other value stops the
--- install, so that "1" or "true" cannot install the official build without a word.
--- @param value string|nil the value of BUILD_WITH_FAILPOINT
--- @return string|nil refusal
function etcd_utils.failpoint_refusal(value)
    if value == nil or value == "" or value == "no" or value == "yes" then
        return nil
    end
    return 'BUILD_WITH_FAILPOINT is "'
        .. value
        .. '", but only yes turns on the failpoint build. Unset it to install the official build.'
end

--- Reports whether the value of BUILD_WITH_FAILPOINT asks for the failpoint build. Only "yes" does. A value that
--- failpoint_refusal refuses raises its message.
--- @param value string|nil the value of BUILD_WITH_FAILPOINT
--- @return boolean
function etcd_utils.failpoint_requested(value)
    local refusal = etcd_utils.failpoint_refusal(value)
    if refusal ~= nil then
        error(refusal)
    end
    return value == "yes"
end

--- How many levels of Makefiles are read for a gofail target: the Makefile at the tag is level 1, and the files it
--- includes are the levels after it.
local MAKEFILE_DEPTH = 3

--- Reports whether a Makefile defines a gofail target, which the failpoint build runs: install-gofail, or gofail-enable
--- in the releases that have it. A definition starts a line, so a prerequisite or a line of a recipe does not count.
--- @param text string the Makefile
--- @return boolean
function etcd_utils.makefile_defines_gofail_target(text)
    local lines = "\n" .. text
    return string.find(lines, "\ninstall%-gofail[ \t]*:") ~= nil or string.find(lines, "\ngofail%-enable[ \t]*:") ~= nil
end

--- Returns the files that a Makefile includes, in order. The $(REPOSITORY_ROOT)/ that etcd's includes start with is
--- removed, so the path is the one in the repository. A path that still holds a variable is returned as it is.
--- @param text string the Makefile
--- @return table
function etcd_utils.makefile_includes(text)
    local result = {}
    for list in string.gmatch("\n" .. text, "\n%-?include[ \t]+([^\n]*)") do
        for path in string.gmatch(list, "%S+") do
            table.insert(result, (string.gsub(path, "%$%(REPOSITORY_ROOT%)/", "")))
        end
    end
    return result
end

--- Reports whether the failpoint build of version can run a gofail target. It reads the Makefile at the tag of version,
--- then the files that it includes, up to MAKEFILE_DEPTH levels. A Makefile that is not at the tag has no target. An
--- include that still holds a variable cannot be read here, so it is taken as a target, and the build decides.
--- @param version string a release number that passed is_valid_version
--- @return boolean
function etcd_utils.has_failpoint_target(version)
    local function defines(path, depth)
        local resp = fetch(etcd_utils.MAKEFILE_URL_PREFIX .. version .. "/" .. path, 404)
        if resp.status_code == 404 then
            return false
        end
        if etcd_utils.makefile_defines_gofail_target(resp.body) then
            return true
        end
        if depth >= MAKEFILE_DEPTH then
            return false
        end
        for _, included in ipairs(etcd_utils.makefile_includes(resp.body)) do
            if string.find(included, "$", 1, true) ~= nil then
                return true
            end
            if defines(included, depth + 1) then
                return true
            end
        end
        return false
    end
    return defines("Makefile", 1)
end

--- The gofail runtime package. The code that a failpoint build instruments imports it, and a build without
--- failpoints does not link it.
local GOFAIL_RUNTIME = "go.etcd.io/gofail/runtime"

--- Reports whether the binary at path links the gofail runtime, which only a build with failpoints does. The file is
--- read rather than run, so the check is the same for every release line, whatever its Git SHA shows.
--- @param path string
--- @return boolean
function etcd_utils.has_failpoints(path)
    local file = io.open(path, "rb")
    if file == nil then
        return false
    end
    local content = file:read("*a") or ""
    file:close()
    return string.find(content, GOFAIL_RUNTIME, 1, true) ~= nil
end

return etcd_utils
