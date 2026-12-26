# 带 failpoint 的 etcd

[中文](failpoint.md) | [English](../failpoint.md)

[Failpoints](https://github.com/etcd-io/etcd/tree/main/tests/robustness#running-locally) 可以让测试在选定的位置使 etcd 失败，健壮性测试借此进行混沌测试。它们由 [gofail](https://github.com/etcd-io/gofail) 编译进来。官方发布包中都没有 failpoint，因此插件会在你需要时从源码构建 etcd：

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12
```

插件已在 etcd 3.4.32、3.5.12 和 3.6.0 上测试过。只有精确的值 `yes` 才会启用构建：其他任何值（例如 `1`）都会中止安装并输出一条提示，未设置或为空的变量则会安装官方构建版本。

在克隆 etcd 之前，插件会读取该发布版本标签处的 Makefile，以及该 Makefile 所包含的文件。如果其中都没有 gofail 目标，插件会拒绝该发布版本，因为 make 会在克隆之后停止。带有该目标的发布版本包括：3.4 系列中的 3.4.29 及之后的版本、3.5 系列中的 3.5.12 及之后的版本、3.6 系列中的 3.6.0-rc.0 及之后的版本，以及每个 3.7 发布版本。

## 构建会做什么

设置 `BUILD_WITH_FAILPOINT=yes` 后，插件会跳过发布包的下载。vfox 创建安装目录之后，会在该目录中依次运行以下命令：

```bash
git clone --depth 1 --branch v3.5.12 https://github.com/etcd-io/etcd.git etcd
cd etcd
GOPATH="$(go env GOPATH)"
GOPATH="${GOPATH%%:*}"
export GOPATH GOBIN="$GOPATH/bin" PATH="$GOPATH/bin:$PATH"
make install-gofail
# 若发布版本有 gofail-enable 目标，则改为运行 make gofail-enable
FAILPOINTS=true make build
```

插件会克隆你指定的发布标签。在 vfox 1.1.1 中，可以保留官方的 3.5.12 二进制文件，同时用另一个名称安装同一版本的 failpoint 构建。

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12 --as fp
vfox exec etcd@fp -- etcd --version
```

3.6 和 3.7 的 Makefile 直接执行 `$GOPATH/bin/gofail`。插件只在构建子进程中取 `GOPATH` 的第一项，将其 `bin` 目录设为 `GOBIN` 并放在 `PATH` 最前面。即使你的 shell 另设了 `GOBIN`，Go 和 make 也能使用同一个 gofail 可执行文件。

对于 3.4 和 3.5，构建会设置 `FAILPOINTS=true`，因为只有设置了该变量，etcd 的构建脚本才会启用 failpoint。这两个系列的 failpoint 构建会在 `etcd --version` 输出的 Git SHA 中显示 `-FAILPOINTS`。后续版本可能省略这个后缀。插件会检查二进制文件是否链接了 gofail 运行时，检查失败就会中止安装。

部分发布版本有 `gofail-enable` 目标，它自身就会启用 failpoint：3.4 把它放在根 Makefile 中，3.6 则放在根 Makefile 所包含的 makefile 中。对于这些发布版本，插件会运行 `make gofail-enable`，代替 `make install-gofail`，并且无论该目标定义在哪里，插件都能找到它。

二进制文件最终位于安装目录中的 `etcd/bin`，选定该版本时，插件会把该目录加入 `PATH`。

## 所需条件

- Linux 或 macOS。在 Windows 上，`BUILD_WITH_FAILPOINT` 会打印一条提示，并安装官方构建版本。
- Git，用于克隆 etcd。
- Go，版本须符合该 etcd 发布版本的要求，并且在运行 `vfox install` 时已位于 `PATH` 中。
- GNU Make。

插件会在克隆 etcd 之前检查上述程序，并指出缺少的程序。一次构建需要几分钟。构建输出会被打印出来，因此失败时会显示失败的命令。

## 使用方法

```bash
vfox use -g etcd@3.5.12

# start etcd with failpoints enabled
GOFAIL_HTTP="127.0.0.1:22381" etcd

# list the failpoints that were compiled in
curl http://127.0.0.1:22381
```

## 构建失败之后

如果构建失败，vfox 1.1.1 会清理未完成的安装。请检查构建输出，解决报错后重新运行安装命令。

```bash
BUILD_WITH_FAILPOINT=yes vfox install etcd@3.5.12
```
