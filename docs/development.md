# Development

[中文](zh-CN/development.md) | [English](development.md)

This page is for people who change the plugin. For using it, see the [README](../README.md).

## Layout

| Path | What it holds |
| --- | --- |
| `metadata.lua` | The plugin name, version and minimum vfox version. The release workflow sets the version. |
| `hooks/` | One file per vfox hook: `available.lua`, `pre_install.lua`, `post_install.lua`, `env_keys.lua` and `detect.lua`. |
| `lib/` | Helpers the hooks require: `etcd_utils.lua` for downloads, checksums and version strings, `pinned_checksums.lua` for the SHA-256 of old releases, and `detect_etcd.lua` for finding installations. |
| `tests/` | `*_test.lua` files, which `vfox plugin test` runs offline, and `tests/e2e`, the Go suites that install the plugin. |
| `assets/` | `versions.txt`, the released versions that `vfox search` shows, the script that refreshes it, and `pin_old_checksums.py`, which writes `lib/pinned_checksums.lua`. |
| `website/` | The landing pages, in Chinese and English, built by `website/build.py`. |
| `docs/` | This documentation, in English, with the Chinese pages under `docs/zh-CN/`. |
| `.github/` | The workflows, the documentation check and the pull request template. |

## What the hooks do

- `Available` lists the versions in `assets/versions.txt` at the release tag of the plugin's version, so a release lists the versions it was released with.
- `PreInstall` checks the version and that GitHub has the release, and returns the archive URL and the checksum from the release's `SHA256SUMS`. A release older than `3.4.0` may have no checksum for its archive; then the checksum is the one pinned in `lib/pinned_checksums.lua`. With `BUILD_WITH_FAILPOINT=yes` on Linux or macOS, it checks that `git`, `go` and `make` are on `PATH`, and that the Makefile at the release tag has a gofail target, and returns no archive, so the source is built. Each refusal, such as a version that is not a release, a release that GitHub does not have, a release with no archive for the platform, or a `BUILD_WITH_FAILPOINT` value other than `yes`, `no` or empty, prints its reason and returns nothing, because vfox prints a stack traceback below an error that a hook raises.
- `PostInstall` runs the failpoint build when it is asked for, then checks that the binary links the gofail runtime.
- `EnvKeys` puts the binaries on `PATH`. They sit in `bin/` for a linked system install, in `etcd/bin` for a source build, and at the root for an archive.
- `Detect` scans for etcd installations for `vfox link --detect etcd`. See [link.md](link.md).

vfox resolves versions itself. A `PreUse` hook that requires an exact match in `installedSdks` would block prefixes, named copies and automatic installation by `vfox exec`.

## Checks

CI runs these, and a pull request must pass them. Run the ones for the files you changed:

| Check | Command | Where it runs |
| --- | --- | --- |
| Lua format | `stylua --check .` | `lint.yml` |
| Lua diagnostics | `lua-language-server --check . --checklevel=Warning` | `lint.yml` |
| Plugin tests | `vfox plugin test .` (vfox 1.1.0) | `test.yml` |
| Workflow files | `actionlint` | `lint.yml` |
| Python format and lint | `ruff format --check .` and `ruff check .` | `lint.yml` |
| Go format, vet and unit tests | `gofmt -l .`, `go vet ./...` and `go test -short ./...` in `tests/e2e` | `lint.yml` |
| Documentation pairs | `python3 -I .github/scripts/check_docs_parity.py .` | `lint.yml` |
| License headers | `license-eye header check -c .licenserc.yaml` (skywalking-eyes) | `license.yml` |
| End to end | see [e2e.md](e2e.md) | `e2e.yml` |

The tools are pinned: stylua 2.6.0, lua-language-server 3.19.1, actionlint 1.7.12, ruff 0.17.6, vfox 1.1.0 for the offline tests and Go 1.27.1. Keep this page in step with the pins.

## Check mise and vfox together

Run the same check as the Linux, macOS and Windows CI jobs from the repository root. Use a clean environment with Go and network access. The suite downloads mise v2026.12.22 and vfox 1.1.1, verifies the SHA-256 values pinned in `tests/e2e/mise/e2e_test.go`, and uses temporary homes.

On Windows, run only a trusted checkout in an elevated shell on a disposable machine. The test creates a temporary Chocolatey root, uses `icacls /setowner` to give Administrators ownership of that root and checks that detection rejects a linked package directory. It leaves the machine's Chocolatey installation alone.

```bash
go -C tests/e2e test -v -count=1 -timeout 15m ./mise
```

1. `mise plugins link --force` links this checkout as `vfox-version-fox-vfox-etcd`, not `etcd`, so mise must use the plugin. The test installs 3.7.5 and checks the output of `etcd --version`, `etcdctl version` and `etcdutl version` through `mise exec`.
2. In a separate home, `mise install etcd@3.7.5` uses mise's own backend. For each layout the suite adds a ZIP of this checkout with `vfox add --source`, checks the exact directory linked by `vfox link --detect etcd -y` without etcd on `PATH`, then runs `vfox exec etcd@3.7.5-mise -- etcd --version`. Windows also checks `3.7.5-system` with the binaries copied to a temporary `%ProgramData%\etcd`.

## Tests

`vfox plugin test .` runs each `tests/**/*_test.lua` in a VM of its own, and the rules are these:

- A test file calls `require("vfox.test")` and `test.load(...)` once. `test.load` takes the platform, the environment, and an `http` handler that answers the plugin's requests.
- Helpers in `lib/` are loaded with `require`, after `package.path = "./lib/?.lua;" .. package.path`.
- A test may replace a function it needs, such as `os.execute` or `etcd_utils.file_exists`, before it calls the hook.
- `os.execute` cannot run a real command here, so the build, the tool check and the binary check are tested with replacements. The end-to-end suites run the real ones.

## Writing documentation

Every page in `docs/` has a page in `docs/zh-CN/` with the same name, and `README.md` has `README_CN.md`. The documentation check fails when:

- a page has no partner,
- the two pages name different `VFOX_*`, `ETCD_*`, `BUILD_WITH_FAILPOINT` or `GOFAIL_*` variables,
- they have a different number of fenced code blocks,
- a relative link does not resolve.

Translate the sentences, and keep the commands and the code blocks the same. Each page has a language line under its title, with 中文 first on both pages: `[中文](zh-CN/<page>) | [English](<page>)` on an English page, and `[中文](<page>) | [English](../<page>)` on a Chinese page.

## Changes

Every user-visible change adds a line to `docs/changes.md` and to `docs/zh-CN/changes.md`, under `## Unreleased` above the newest release. Before running the release workflow or pushing a version tag, replace that heading in both files with the version and date, for example `## 0.2.7 (2026-12-27)`. The workflow stops unless the first headings match each other and the version being published.

## License headers

Every file that can hold a comment carries the Apache 2.0 header with `Copyright 2026 version-fox and contributors`. Among them are the Lua, Go, Python, YAML, TOML and Dockerfile files, and `.gitignore`. The `license.yml` workflow checks it with the configuration in `.licenserc.yaml`. Files that cannot take a comment, such as JSON, Markdown and the official logo, are listed there as ignored.

## Website

Render the video and artwork before the first preview. See the [site guide](../website/README.md) for the Node.js, FFmpeg and font requirements. For translation-only edits, rerun the Python build.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -I -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

See [website/README.md](../website/README.md) for the deployment.

## Releasing

Maintainers publish from **Actions → Plugin → Run workflow** on the default branch, by entering a stable plugin version without the `v` prefix. The shared workflow updates `metadata.lua`, creates the version commit and tag, and publishes the ZIP and manifest in this repository. No local tag or extra release token is needed. Pull requests run checks only.

Existing version-tag pushes are supported when `PLUGIN.version` already matches the tag. If publication fails, re-run the original failed job to resume it.

The workflow follows the shared `@v1` release-tool version. Updating the tool does not release this plugin. See the [shared workflow documentation](https://github.com/version-fox/plugin-manifest-action) for the package contract.

## Versions list

`assets/versions.txt` is refreshed by the `update_etcd_versions` workflow every Monday. It reads the etcd tags with the GitHub API, and keeps a version when its linux-amd64 archive can be installed: the release's `SHA256SUMS` lists the archive, or the release is older than `3.4.0` and the archive can be downloaded; the plugin then checks that archive against `lib/pinned_checksums.lua`. The checks run 16 at a time. It fails, without touching the list, when GitHub cannot be reached or answers with an error other than 404 for `SHA256SUMS` or the archive, because a 404 means the release does not publish that file. A plugin release reads the file at its own tag, `v<version>`, so a refreshed list reaches users with the next release. To refresh it by hand, run it from the `assets` directory with a token in `GITHUB_TOKEN`:

```bash
cd assets && python3 -m pip install requests packaging && python3 get_all_etcd_versions.py
```

## Pinned checksums

The 3.4.15 `SHA256SUMS` lists 3.4.9 ZIPs for macOS and Windows amd64. The generator also includes 3.4.15 so that it preserves the hashes of the actual 3.4.15 ZIPs. If upstream corrects the entries, the published checksums take precedence.

Releases before `3.4.0` mostly publish no `SHA256SUMS`, so the plugin checks their archives against the SHA-256 values in `lib/pinned_checksums.lua`. `assets/pin_old_checksums.py` writes that file. For every listed old release, it downloads each archive of the supported platforms that the release's `SHA256SUMS` does not list, and records the hash of the archive as GitHub served it. GitHub publishes no digest for these assets, so nothing independent confirms the values. The downloads total about 6 GB. The script keeps its progress in the system temporary directory, so an interrupted run resumes. Run it from the repository root:

```bash
python3 assets/pin_old_checksums.py
```

Rerun it only when the list of old releases changes, and review the diff of `lib/pinned_checksums.lua`.
