# etcd with failpoints

[中文](zh-CN/failpoint.md) | [English](failpoint.md)

[Failpoints](https://github.com/etcd-io/etcd/tree/main/tests/robustness#running-locally) let a test make etcd fail at a chosen point, which the robustness tests use for chaos testing. They are compiled in by [gofail](https://github.com/etcd-io/gofail). The official archives have none, so the plugin builds etcd from source when you ask for it:

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12
```

The plugin has been tested with etcd 3.4.32, 3.5.12 and 3.6.0. Only the exact value `yes` turns the build on: any other value, such as `1`, stops the install with a message, and an unset or empty variable installs the official build.

Before it clones etcd, the plugin reads the Makefile at the tag of the release, and the files that it includes. It refuses a release that has no gofail target in them, since make would stop after the clone. Releases that have one include 3.4.29 and later in the 3.4 line, 3.5.12 and later in the 3.5 line, 3.6.0-rc.0 and later in the 3.6 line, and every 3.7 release.

## What the build does

With `BUILD_WITH_FAILPOINT=yes`, the plugin skips the archive download. After vfox has created the install directory, it runs these commands in it:

```bash
git clone --depth 1 --branch v3.5.12 https://github.com/etcd-io/etcd.git etcd
cd etcd
GOPATH="$(go env GOPATH)"
GOPATH="${GOPATH%%:*}"
export GOPATH GOBIN="$GOPATH/bin" PATH="$GOPATH/bin:$PATH"
make install-gofail
# where the release has a gofail-enable target, make gofail-enable runs instead
FAILPOINTS=true make build
```

The clone uses the requested release tag. With vfox 1.1.1, you can keep the official 3.5.12 binary and install a failpoint build of the same release under a separate name.

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12 --as fp
vfox exec etcd@fp -- etcd --version
```

The 3.6 and 3.7 makefiles run `$GOPATH/bin/gofail` directly. Inside the build shell, the plugin uses the first entry in `GOPATH`, sets `GOBIN` to its `bin` directory and puts that directory first on `PATH`. This lets Go and make use the same gofail executable even when your shell sets a different `GOBIN`.

For 3.4 and 3.5 the build runs with `FAILPOINTS=true`, because etcd's build script enables the failpoints only when it is set. A 3.4 or 3.5 build with failpoints reports `-FAILPOINTS` in its Git SHA, which `etcd --version` prints. Later releases can omit that suffix. The plugin checks that the binary links the gofail runtime and stops the install if the check fails.

Some releases have a `gofail-enable` target, which enables the failpoints itself: 3.4 has it in its root Makefile, and 3.6 in a makefile that the root one includes. For those releases the plugin runs `make gofail-enable` in place of `make install-gofail`, and it finds the target wherever it is defined.

The binaries end up in `etcd/bin` inside the install directory, and the plugin puts that directory on the `PATH` when the version is selected.

## What it needs

- Linux or macOS. On Windows, `BUILD_WITH_FAILPOINT` prints a notice and the official build is installed.
- Git, to clone etcd.
- Go, at the version the etcd release asks for, on the `PATH` when `vfox install` runs.
- GNU Make.

The plugin checks for these programs before it clones etcd, and names any that is missing. A build takes several minutes. Its output is printed, so a failure shows the command that failed.

## Use it

```bash
vfox use -g etcd@3.5.12

# start etcd with failpoints enabled
GOFAIL_HTTP="127.0.0.1:22381" etcd

# list the failpoints that were compiled in
curl http://127.0.0.1:22381
```

## After a failed build

vfox 1.1.1 removes the incomplete installation when the build fails. Check the build output, fix the cause and rerun the install command.

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12
```
