# End-to-end tests

[中文](zh-CN/e2e.md) | [English](e2e.md)

The end-to-end suites install vfox, add the plugin from a ZIP made of this checkout, and drive the plugin the way a user does. They live in `tests/e2e`, one Go package per platform, and use only the Go standard library.

## The suites

| Package | Runs on | What it proves |
| --- | --- | --- |
| `unix` | Ubuntu and macOS, on the host | An archive install with `etcd`, `etcdctl` and `etcdutl` on `PATH`; a system etcd adopted with `vfox link --detect etcd` and used; a failpoint build of etcd 3.5.12, whose gofail endpoint lists failpoints. |
| `linux` | A bare Ubuntu 24.04 container, built from `tests/e2e/linux/Dockerfile` | An archive install needs no build packages. Detection accepts dedicated installations but skips links to `/usr/bin` and a simulated NixOS system profile. |
| `windows` | Windows, on the host, with PowerShell | An archive install with the three commands on `PATH`; a system etcd adopted with `vfox link --detect etcd` and used. |
| `mise` | Ubuntu, macOS and Windows | mise runs all three tools from the checkout. vfox links both mise layouts and the Windows Chocolatey layout without etcd on `PATH`. See [development.md](development.md). |

The `mise` suite pins mise v2026.12.22, vfox 1.1.1 and the archive checksums in `tests/e2e/mise/e2e_test.go`. The other suites use vfox 1.1.0. To update those, change `VfoxVersion` and its checksums in `tests/e2e/common/common.go`, the `VFOX_VERSION` and `VFOX_SHA256` arguments of `tests/e2e/linux/Dockerfile`, and the same two values in `.github/workflows/test.yml`.

The system installation is simulated: the suite copies the etcd binaries into a directory of its own and puts that directory on `PATH` before it runs `vfox link --detect etcd -y`. The name it expects is `<version>-path`, or `-opt` for `/opt`, as the location decides.

Every script activates vfox before it selects a version, because `vfox use` refuses to run without the hook: `eval "$(vfox activate bash)"` in Bash, and `Invoke-Expression "$(vfox activate pwsh)"` in PowerShell.

## Running them

On Windows, run the `mise` suite from an elevated shell on a disposable machine with a trusted checkout. It uses `icacls /setowner` to make Administrators the owner of a temporary Chocolatey root. It does not change the system installation.

```bash
cd tests/e2e

# unit tests of the helpers; no network, no Docker
go test -short ./...

# mise and vfox with etcd 3.7.5
go test -v -count=1 -timeout 15m ./mise

# the native suite on this host; downloads vfox and etcd, and builds a failpoint etcd
go test -v -timeout 60m ./unix

# the container suite; builds the image and needs Docker
go test -v -timeout 40m -run TestContainerE2E ./linux

# the Windows suite, on a Windows host
go test -v -timeout 60m ./windows
```

The failpoint build needs Git, Go and GNU Make, and takes several minutes. `go test -run 'TestNativeE2E/(archive|system)' ./unix` runs the faster scenarios alone.

The suites set `HOME` and `USERPROFILE` to a temporary directory, so they do not touch your vfox installations. They keep your Go build cache and module cache, so a failpoint build does not compile from nothing, and they put the gofail binary in the temporary directory. The failpoint scenario has a vfox home of its own, because the archive install already holds etcd 3.5.12.

## In CI

The `e2e.yml` workflow runs the `mise` suite on all three runners, the `unix` suite on `ubuntu-latest` and `macos-latest`, the container suite on `ubuntu-latest`, and the `windows` suite on `windows-latest`. A push to a pull request replaces the run before it.
