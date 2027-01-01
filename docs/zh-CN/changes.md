# 变更日志

[中文](changes.md) | [English](../changes.md)

以下是每个发布版本中用户能够感知到的变化。GitHub 的发布页面列出了对应的拉取请求。

## 0.2.9 (2027-01-01)

- 即使 `etcd` 不在 `PATH` 中，`vfox link --detect etcd` 也能找到 mise 通过内置后端或本插件安装的版本（`-mise`）。检测会跳过 `latest` 等别名，保留 `PATH` 上 failpoint 构建的 `-path` 后缀，并支持 Windows 上以 `~\` 开头的 mise 数据目录。参见 [link.md](link.md)。
- 在 Windows 上，插件无需依赖 `PATH` 就能找到 Chocolatey 安装在 `%ProgramData%\etcd` 中的版本（`-system`）。如果无法核实安装包和所有者，即使这个目录已在 `PATH` 中，插件也会跳过它。
- 在 Linux 和 macOS 上，`vfox link --detect etcd` 会跳过 NixOS 系统目录、Homebrew 共享 `bin` 等公共目录，避免切换 etcd 时把无关命令提到 `PATH` 最前面。插件仍能找到 etcd 专用目录，且只列出切换后会实际运行的那份 `etcd`。已有链接的处理方法见 [link.md](link.md)。

## 0.2.8 (2026-12-30)

- 插件会先检查完整的 `SHA256SUMS` 文件，再采用其中的校验值。如果任一条目格式错误，或目标发布包出现多次，安装就会停止。对于漏列的旧版发布包，插件仍可使用内置的 SHA-256 校验值，但不会用它绕过格式错误或条目重复的问题。

## 0.2.7 (2026-12-27)

- 如果 etcd 只有标签而没有对应的 GitHub 发布版本（例如 `3.8.0-alpha.0` 或 `3.3.16`），插件会在请求校验文件或构建源码前停止安装，并提示该发布版本不存在。
- 在 macOS 和 Windows amd64 上安装 etcd 3.4.15 时，插件会使用固定的校验值核对 `SHA256SUMS` 漏列的两个 ZIP 发布包。
- `vfox use` 支持按版本前缀（如 `etcd@3.5`）选择已安装的版本。在 vfox 1.1.1 中，`vfox exec` 可以自动安装缺少的版本，`--as` 创建的副本可以手动选择，也可以在卸载全局版本后自动接替它。
- 使用 `--as` 安装 failpoint 构建时，插件会克隆指定的发布标签。即使自定义了 `GOBIN` 或 `GOPATH` 有多个条目，3.6 和 3.7 也能找到 gofail。构建失败时，解决报错后可以直接重试安装。
- `vfox link --detect etcd` 可以识别输出 `etcd version 2.0.10` 或 `etcd version 0.4.9` 的旧版二进制文件。
- [版本指南](versions.md) 补充了何时使用 `etcdctl --version` 以及哪些版本包含 `etcdutl`。

## 0.2.6 (2026-12-25)

- `vfox link --detect etcd` 会跳过 `vfox use` 创建的会话、项目和全局链接。使用旧目录 `~/.version-fox` 或单独设置 `VFOX_HOME` 时也生效。这样可以避免重复添加 `3.5.12-path` 之类的条目，防止它们在清理会话后失效。参见 [link.md](link.md)。
- `vfox search etcd` 的版本列表新增了 etcd 3.7.5、3.6.18 和 3.5.37。

## 0.2.5 (2026-11-24)

- 拒绝安装时，插件会打印消息，之后不再出现堆栈回溯。这包括：版本不是发布版本、GitHub 上没有该发布版本、`BUILD_WITH_FAILPOINT` 的值不是 `yes`、failpoint 构建缺少 `git`、`go` 或 `make`，以及发布版本没有 gofail 目标。此前这些情况都在消息之后附带堆栈回溯。参见 [troubleshooting.md](troubleshooting.md)。

## 0.2.4 (2026-11-24)

- 当某个发布版本没有你平台的发布包时，安装会在下载发布包之前停止，写明缺少的平台，例如 `etcd 3.7.4 has no Windows arm64 build`，之后不再出现堆栈回溯。此前它以 `no checksum for ...` 停止，只写出文件名，之后还跟着堆栈回溯。参见 [troubleshooting.md](troubleshooting.md)。

## 0.2.3 (2026-11-22)

- 当 GitHub 上没有该名称的发布版本时，`vfox install etcd@9.9.9` 会以 `there is no etcd release 9.9.9` 停止，并且在下载发布包、校验和或源码之前结束。此前安装会因为该发布版本的 `SHA256SUMS` 返回 HTTP 404 而失败。参见 [troubleshooting.md](troubleshooting.md)。
- `BUILD_WITH_FAILPOINT=yes` 会在克隆 etcd 之前读取该发布版本的 Makefile；若其中没有 gofail 目标（例如 3.5.5），则拒绝该发布版本，并在消息中写明它的名称。此前会先克隆，再以原始的 `make` 错误结束安装。参见 [failpoint.md](failpoint.md)。

## 0.2.2 (2026-11-22)

- `vfox search etcd` 读取插件自身发布标签处的版本列表，因此每个发布版本列出的都是它发布时的版本。默认分支上陈旧的列表副本不再改变某个发布版本的显示结果。刷新后的列表随下一个发布版本到达用户。参见 [versions.md](versions.md)。
- `BUILD_WITH_FAILPOINT=yes` 可以构建带 failpoint 的 etcd 3.6.0。对于有 `gofail-enable` 目标的发布版本，插件会运行 `make gofail-enable`（3.6.0 把该目标定义在被包含的 makefile 中）；若二进制文件中没有 gofail 运行时，构建会被视为错误，而不是显示为成功的安装。参见 [failpoint.md](failpoint.md)。
- `BUILD_WITH_FAILPOINT` 只接受 `yes`。`1` 或 `true` 等其他值会使安装因提示信息而中止。此前它们会悄无声息地安装官方构建版本。未设置或为空的变量，以及 `no`，仍会安装官方构建版本。
- failpoint 构建在克隆 etcd 之前检查 `git`、`go` 和 `make`，并指出缺少的那一个。
- 网站上的 failpoint 示例改用 etcd 3.5.12，该构建已在此版本上测试过。使用 3.5.5 的示例失败了。
- `vfox link --detect etcd` 能找到以标签形式打印版本的 etcd，例如 0.3.0 发布版本输出的 `v0.3.0`。
- 英文版本页面现在说明：早于 3.4.0 的发布版本，其发布包会按插件固定的 SHA-256 进行校验，与代码一致。

## 0.2.1 (2026-11-21)

- `vfox link --detect etcd` 会找到机器上已经安装的 etcd，并将它们链接进来，而不再下载另一份副本。该功能需要 vfox 1.1.0 或更高版本。每个安装都以其版本及发现位置命名，例如 `3.5.12-system` 或 `3.5.12-brew`。参见 [link.md](link.md)。
- `BUILD_WITH_FAILPOINT=yes` 会构建你所安装版本对应的发布标签，而不是默认分支。早期版本克隆的是默认分支，因此 `vfox install etcd@3.4.32` 构建出的 etcd 与所指定的版本不同。该构建会把 gofail 加入 `PATH` 并设置 `FAILPOINTS=true`，缺少其中任何一项，二进制文件中就没有任何 failpoint。该构建已在 etcd 3.4.32 和 3.5.12 上测试，etcd 3.6.0 则会因错误而中止。参见 [failpoint.md](failpoint.md)。
- 在 Windows 上设置 `BUILD_WITH_FAILPOINT=yes` 时，会打印一条提示，并安装官方构建版本。此前该设置会被悄无声息地忽略。
- 若某个发布包的 checksum 不在该发布版本的 `SHA256SUMS` 中，现在将不再在未经校验的情况下安装它。安装会中止，并指出该文件；但早于 3.4.0 的发布版本大多没有校验和，它们的发布包会与插件中固定的 SHA-256 值进行核对，安装时会给出说明。参见 [troubleshooting.md](troubleshooting.md)。
- 不是发布版本的版本号（例如 `3.5` 或 `3.5.12; rm`），会在任何下载开始之前被拒绝。
- 对未安装的版本执行 `vfox use` 时，会说明如何安装该版本，而不再因 Lua 错误而失败。
- 下载版本列表或 `SHA256SUMS` 失败时，安装会中止，并显示 URL 和 HTTP 状态码。此前安装会在没有 checksum 的情况下继续，而版本列表下载失败则会出现 Lua 错误。
- `vfox search etcd` 只列出插件可以在 Linux amd64 上安装的版本：当某个发布版本的 `SHA256SUMS` 列出了该发布包，或该版本早于 3.4.0 且其发布包可以下载时，它才会被列出。没有 linux-amd64 发布包的版本（例如 0.1.0 和 3.8.0-alpha.0），以及 3.4.0 或更高却没有校验和的版本（例如 3.5.0-alpha.0），不再列出，因此 `latest` 会选择一个可以安装的版本。列表从 310 个版本减少到 291 个。参见 [versions.md](versions.md)。
- 插件描述和文档现在写作 `etcdutl`，此前误写为 `etcductl`。

面向维护者：

- 在 Ubuntu、macOS 和 Windows 上运行 lint、离线插件测试、许可证头检查、文档配对检查以及端到端测试套件。中文页面会与英文页面进行对照检查。
- `.github/workflows/e2e_test.yaml` 已被 `.github/workflows/e2e.yml` 取代。
- 无法连接 GitHub 时，版本更新程序会失败。此前它会保留旧的列表，并以成功状态退出。设置了令牌时，它也会发送该令牌。
- 旧版本的 SHA-256 固定值保存在 `lib/pinned_checksums.lua` 中，由 `assets/pin_old_checksums.py` 写入，参见 [development.md](development.md)。

## 0.2.0 (2024-05-19)

- 通过 `BUILD_WITH_FAILPOINT=yes` 构建带 failpoint 的 etcd。
- 将下载的发布包与 etcd 发布的 SHA-256 进行校验。
- 对于以 failpoint 方式构建的版本，`vfox use` 能正常工作。
- `vfox search etcd` 按从新到旧的顺序列出版本，并获取更多版本。
- README 中有一个徽章和一个标志。
