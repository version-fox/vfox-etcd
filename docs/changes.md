# Changes

[中文](zh-CN/changes.md) | [English](changes.md)

What changed in each release, as a user notices it. GitHub's release pages list the pull requests.

## 0.2.9 (2027-01-01)

- `vfox link --detect etcd` finds installations made by mise's built-in backend or this plugin (`-mise`), even off `PATH`. It skips aliases such as `latest`, keeps failpoint builds on `PATH` as `-path` and accepts `~\` in Windows mise data paths. See [link.md](link.md).
- On Windows, detection finds Chocolatey installations in `%ProgramData%\etcd` (`-system`) without relying on `PATH`. It skips this directory if it cannot verify the package and its ownership, even when the directory is on `PATH`.
- On Linux and macOS, `vfox link --detect etcd` skips shared system directories, including the NixOS system profile and Homebrew's shared `bin`, so selecting etcd does not move unrelated commands to the front of `PATH`. It still finds dedicated etcd packages and skips links that would run a different binary. See [link.md](link.md) for existing links.

## 0.2.8 (2026-12-30)

- The plugin now checks the entire `SHA256SUMS` file before accepting a checksum. Installation stops if any entry is malformed or the requested archive appears more than once. A pinned SHA-256 can still cover a missing entry for a known older archive, but cannot override an invalid or duplicate entry.

## 0.2.7 (2026-12-27)

- An etcd tag without a GitHub release, such as `3.8.0-alpha.0` or `3.3.16`, now stops installation with a missing-release message before any checksum request or source build.
- etcd 3.4.15 installs on macOS and Windows amd64 using the plugin's pinned checksums for the two ZIPs omitted from `SHA256SUMS`.
- `vfox use` accepts an installed version prefix such as `etcd@3.5`. On vfox 1.1.1, `vfox exec` can install a missing release and copies created with `--as` can be selected or take over when the global version is uninstalled.
- Failpoint builds use the requested release tag even with `--as`. Builds of 3.6 and 3.7 can find gofail with a custom `GOBIN` or multiple `GOPATH` entries. After a build fails, fix the cause and retry the installation directly.
- `vfox link --detect etcd` recognizes older binaries that print `etcd version 2.0.10` or `etcd version 0.4.9`.
- The [version guide](versions.md) now explains when to use `etcdctl --version` and which releases include `etcdutl`.

## 0.2.6 (2026-12-25)

- `vfox link --detect etcd` skips the session, project and global links created by `vfox use`, including links under `~/.version-fox` or with a separate `VFOX_HOME`. This prevents duplicate entries such as `3.5.12-path` that can break when a session is cleaned up. See [link.md](link.md).
- `vfox search etcd` now lists etcd 3.7.5, 3.6.18 and 3.5.37.

## 0.2.5 (2026-11-24)

- A refusal of an install prints its message without a stack traceback: an invalid version, a release that GitHub does not have, a `BUILD_WITH_FAILPOINT` value other than `yes`, a missing `git`, `go` or `make` for the failpoint build, and a release with no gofail target. Before, each of them printed its message with a stack traceback below it. See [troubleshooting.md](troubleshooting.md).

## 0.2.4 (2026-11-24)

- An install of a release that has no archive for your platform stops before the archive is downloaded. The message names the platform, such as `etcd 3.7.4 has no Windows arm64 build`, and no stack traceback follows it. Before, it stopped with `no checksum for ...`, which named the file, and a stack traceback followed. See [troubleshooting.md](troubleshooting.md).

## 0.2.3 (2026-11-22)

- `vfox install etcd@9.9.9` stops with `there is no etcd release 9.9.9` when GitHub has no release with that name, before the archive, its checksum or the source is downloaded. Before, the install failed with an HTTP 404 for the release's `SHA256SUMS`. See [troubleshooting.md](troubleshooting.md).
- `BUILD_WITH_FAILPOINT=yes` reads the Makefile of the release before it clones etcd, and refuses a release that has no gofail target in it, such as 3.5.5, with a message that names the release. Before, the clone ran and the install ended with a raw `make` error. See [failpoint.md](failpoint.md).

## 0.2.2 (2026-11-22)

- `vfox search etcd` reads the version list at the release tag of the plugin, so each release lists the versions it was released with. A stale copy of the list on the default branch no longer changes what a release shows. A refreshed list reaches users with the next release. See [versions.md](versions.md).
- `BUILD_WITH_FAILPOINT=yes` builds etcd 3.6.0 with failpoints. The plugin runs `make gofail-enable` for a release that has that target, and 3.6.0 defines it in a makefile that the root one includes. A build whose binary has no gofail runtime is an error, not an install that looks complete. See [failpoint.md](failpoint.md).
- `BUILD_WITH_FAILPOINT` accepts only `yes`. Another value, such as `1` or `true`, stops the install with a message. Before, it installed the official build without a word. An unset or empty variable, or `no`, still installs the official build.
- The failpoint build checks for `git`, `go` and `make` before it clones etcd, and names the one that is missing.
- The failpoint example on the website uses etcd 3.5.12, which the build is tested with. The example with 3.5.5 failed.
- `vfox link --detect etcd` finds an etcd that prints its version as a tag, such as `v0.3.0` from release 0.3.0.
- The English versions page says that an archive from a release before 3.4.0 is checked against the SHA-256 that the plugin pins, as the code does.

## 0.2.1 (2026-11-21)

- `vfox link --detect etcd` finds the etcd installations that are already on the machine and links them, instead of downloading another copy. It needs vfox 1.1.0 or later. Each one is named after its version and where it was found, such as `3.5.12-system` or `3.5.12-brew`. See [link.md](link.md).
- `BUILD_WITH_FAILPOINT=yes` builds the release tag of the version you install, not the default branch. Earlier releases cloned the default branch, so `vfox install etcd@3.4.32` built a different etcd from the one named. The build puts gofail on `PATH` and sets `FAILPOINTS=true`, without which the binary has no failpoints. It is tested with etcd 3.4.32 and 3.5.12, and etcd 3.6.0 stops with an error. See [failpoint.md](failpoint.md).
- `BUILD_WITH_FAILPOINT=yes` on Windows prints a notice and installs the official build. Before, it was ignored without a word.
- An archive whose checksum is missing from the release's `SHA256SUMS` is no longer installed without verification. The install stops and names the file, except for releases before 3.4.0, which mostly publish no checksum: their archives are checked against SHA-256 values pinned in the plugin, and the install says so. See [troubleshooting.md](troubleshooting.md).
- A version that is not a release, such as `3.5` or `3.5.12; rm`, is refused before anything is downloaded.
- `vfox use` of a version that is not installed says how to install it, instead of failing with a Lua error.
- A failed download of the version list or of `SHA256SUMS` stops with the URL and the HTTP status. Before, the install went on without a checksum, and a failed version list was a Lua error.
- `vfox search etcd` lists the versions the plugin can install on Linux amd64. A release is listed when its `SHA256SUMS` lists the archive, or when it is older than 3.4.0 and the archive can be downloaded. Releases with no linux-amd64 archive, such as 0.1.0 and 3.8.0-alpha.0, and releases from 3.4.0 on without a checksum, such as 3.5.0-alpha.0, are no longer listed, so `latest` picks one that installs. The list went from 310 versions to 291. See [versions.md](versions.md).
- The plugin description and the docs name `etcdutl`, where they said `etcductl`.

For maintainers:

- Lint, offline plugin tests, license headers, documentation pairs and end-to-end suites on Ubuntu, macOS and Windows. The Chinese pages are checked against the English ones.
- `.github/workflows/e2e_test.yaml` is replaced by `.github/workflows/e2e.yml`.
- The version updater fails when GitHub cannot be reached. Before, it kept the old list and exited successfully. It also sends a token when one is set.
- The SHA-256 values pinned for the old releases are in `lib/pinned_checksums.lua`. `assets/pin_old_checksums.py` writes them, see [development.md](development.md).

## 0.2.0 (2024-05-19)

- Builds etcd with failpoints, with `BUILD_WITH_FAILPOINT=yes`.
- Checks the downloaded archive against the SHA-256 that etcd publishes.
- `vfox use` works for a version that was built with failpoints.
- `vfox search etcd` lists the versions newest first, and fetches more of them.
- The README has a badge and a logo.
