# 使用已安装的 etcd

[中文](link.md) | [English](../link.md)

如果 etcd 有独立的安装目录，`vfox link --detect etcd` 可以直接使用它，无需再下载一份。该功能需要 vfox 1.1.0 或更高版本（可通过 `vfox --version` 查看）：

```bash
vfox link --detect etcd
```

vfox 会列出插件找到的安装，并询问要链接其中的哪些。使用 `-y` 可以不经询问，直接全部链接：

```bash
vfox link --detect etcd -y
```

已链接的版本是指向该安装的符号链接。不会复制任何内容：安装仍保留在原处，所有权也仍归其原所有者，`vfox uninstall` 只会删除链接本身。`vfox list etcd` 会标出已链接的版本。

## 查找位置

插件会先检查 `PATH`，然后检查各系统的常见位置。只有当某个目录中包含 `etcd` 可执行文件（Windows 上为 `etcd.exe`），且该文件执行 `--version` 时能打印出版本（例如 `etcd Version: 3.5.12`，或标签形式的 `v0.3.0`）时，这个目录才会被计入。

| 来源 | 插件查找的位置 | 名称后缀 |
| --- | --- | --- |
| `PATH` | `/opt/etcd/bin` 等安装目录 | 依位置决定，见下文 |
| mise：`etcd` | `<mise data>/installs/etcd/<version>/etcd-v<version>-<os>-<arch>` | `-mise` |
| mise：`vfox:version-fox/vfox-etcd` | `<mise data>/installs/vfox-version-fox-vfox-etcd/<version>` | `-mise` |
| Linux 和 macOS 上的 Homebrew | `/opt/homebrew/opt/etcd/bin`、`/usr/local/opt/etcd/bin`、`/home/linuxbrew/.linuxbrew/opt/etcd/bin` | `-brew` |
| Windows | `%ProgramFiles%\etcd`、`%ProgramFiles(x86)%\etcd` | `-system` |
| Windows 上的 Chocolatey | `%ProgramData%\etcd` | `-system` |
| Scoop | `%USERPROFILE%\scoop\apps\etcd\current` | `-scoop` |

**即使 `%ProgramData%\etcd` 已在 `PATH` 中**，插件也会跳过无法核实为 Chocolatey 安装的目录。插件会在运行 `etcd.exe` 前通过 Windows PowerShell 检查所有者。`%ChocolateyInstall%`（默认 `%ProgramData%\chocolatey`）必须属于 Administrators 或 SYSTEM，且其中必须存在 `lib\etcd` 包目录。`etcd` 目录和 `etcd.exe` 的所有者都必须是包目录的所有者、Administrators 或 SYSTEM。插件会跳过链接。

**在多人共用的电脑上，链接前请检查写入权限。** 仅检查所有者无法阻止其他用户添加文件。`vfox use` 会把整个目录放到 `PATH` 最前面。如果其他用户能写入这个目录，请改用个人安装目录。

`<mise data>` 优先使用 `MISE_DATA_DIR`，其次是 `XDG_DATA_HOME/mise`。两个变量开头的 `~/` 都表示用户主目录，Windows 也支持 `~\`。如果两个变量都为空或未设置，Linux 和 macOS 使用 `~/.local/share/mise`，Windows 使用 `%LOCALAPPDATA%\mise`。请使用可信目录：插件会先执行 `etcd --version`，然后才询问要链接哪些安装。

如果其他 mise 后端将 `<mise data>/installs/etcd/<version>` 或其 `bin` 子目录加入 `PATH`，插件仍会以 `<version>-path` 列出这份安装。在 Linux 和 macOS 上，无论使用上表中的哪个 mise 工具名，只要将 failpoint 构建的 `<version>/etcd/bin` 加入 `PATH`，插件也会按这个名称列出它。插件会跳过本身是符号链接的版本目录。

在搭载 Apple 芯片的 Mac 上，mise 可能会安装 Intel 版 etcd。插件会检查 `darwin-arm64` 和 `darwin-amd64` 两种目录，只列出能在当前 Mac 上运行的版本。

对于 `PATH` 中的目录，或上表中的某个位置，后缀取决于该目录所在的位置：

- `-mise`：上面两种 mise 安装，即使该版本已在 `PATH` 中也使用这个后缀；
- `-system`：`/usr` 下的安装，以及 Windows 上 Program Files 下或 `%ProgramData%\etcd` 中的安装；
- `-local`：`/usr/local` 下的安装；
- `-brew`：Homebrew 或 Cellar 目录下的安装；
- `-opt`：`/opt` 下的安装；
- `-scoop`：Scoop 目录下的安装；
- `-path`：其他任何位置的安装。

## 名称

名称的格式为 `<version>-<source>`，例如 `3.5.12-opt` 或 `3.8.0-alpha.0-brew`。`vfox use` 通过该名称选择已链接的版本：

```bash
vfox use -g etcd@3.5.12-opt
```

链接 mise 安装的 etcd 3.7.5 后，可以不切换全局版本就检查它：

```bash
vfox exec etcd@3.7.5-mise -- etcd --version
```

如果两个安装会得到相同的名称，插件只列出先找到的那个，且 `PATH` 优先于固定目录。同一版本位于 `/opt/etcd/bin` 和 `/usr/local/etcd/bin` 下时，会得到两个名称：`3.5.12-opt` 和 `3.5.12-local`。

## 不计入的内容

插件会跳过以下内容：

- mise 的 `3`、`3.7`、`latest` 等别名，避免链接将来可能指向其他版本的目录；
- Linux 和 macOS 上的 `/`、`/usr`、`/usr/local`、`/opt/homebrew`、`/home/linuxbrew/.linuxbrew` 和 NixOS 系统目录 `/run/current-system/sw`，这些目录下共享的 `bin` 和 `sbin` 目录，以及指向上述目录的符号链接；
- 安装根目录中的 `etcd`，如果 `vfox use` 实际会运行 `bin` 或 `etcd/bin` 中的另一份 `etcd`；
- vfox 自己的 etcd 安装和链接，包括 `.vfox` 或旧版 `.version-fox` 目录下的会话、项目和全局链接，以及 `VFOX_HOME/sdks` 和 `VFOX_HOME/cache` 下的 etcd；
- shim 目录，例如版本管理器加入 `PATH` 的那些目录，因为 shim 只会转发到其他位置的安装；
- 不会打印 etcd 版本的可执行文件；
- 已经列出过的目录。

## 手动链接目录

**只链接 etcd 专用目录。** 如果链接 `/usr`，选择该版本时就会把整个 `/usr/bin` 放到 `PATH` 最前面，导致系统里的其他命令优先于你自己的同名工具。如果发行版只提供 `/usr/bin/etcd`，可以直接使用它，或通过 `vfox install etcd@3.5.12` 单独安装一份。

对于搜索范围之外的安装，可以链接其 `bin` 目录的上级目录，或直接包含 `etcd` 或 `etcd.exe` 的目录：

```bash
vfox link etcd@3.5.12-opt /opt/etcd-3.5.12
vfox use -g etcd@3.5.12-opt
```

已链接的名称可以通过 `--force` 改为指向其他位置：

```bash
vfox link --force etcd@3.5.12-opt /opt/tools/etcd-3.5.12
```

`--force` 绝不会替换 vfox 安装的版本，请先卸载该版本。

更新插件会保留已有链接。如果 `vfox list etcd` 显示某个版本链接到了共享目录，可以用 `vfox uninstall etcd@<linked-name>` 只移除该链接。

## 系统安装

通过包管理器安装的 etcd 由该包管理器维护。已链接的版本会跟随安装本身，因此系统包升级之后，它报告的版本也会随之改变。请再次运行 `vfox link --detect etcd`，为新版本获取一个名称。
