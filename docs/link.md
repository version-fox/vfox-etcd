# Use an etcd that is already installed

[中文](zh-CN/link.md) | [English](link.md)

If etcd has its own installation directory, `vfox link --detect etcd` can use it without downloading another copy. It needs vfox 1.1.0 or later (`vfox --version`):

```bash
vfox link --detect etcd
```

vfox lists what the plugin found and asks which ones to link. Use `-y` to link all of them without asking:

```bash
vfox link --detect etcd -y
```

A linked version is a symlink to the installation. Nothing is copied, the installation stays where it is and stays its owner's, and `vfox uninstall` removes only the link. `vfox list etcd` marks linked versions.

## Where it looks

The plugin checks `PATH` first, then the usual places for each system. A directory counts when it holds an `etcd` binary (`etcd.exe` on Windows) that prints its version for `--version`, such as `etcd Version: 3.5.12` or the tag `v0.3.0`.

| Source | Where the plugin looks | Name suffix |
| --- | --- | --- |
| `PATH` | Installation directories such as `/opt/etcd/bin` | by location, as below |
| mise: `etcd` | `<mise data>/installs/etcd/<version>/etcd-v<version>-<os>-<arch>` | `-mise` |
| mise: `vfox:version-fox/vfox-etcd` | `<mise data>/installs/vfox-version-fox-vfox-etcd/<version>` | `-mise` |
| Homebrew on Linux and macOS | `/opt/homebrew/opt/etcd/bin`, `/usr/local/opt/etcd/bin`, `/home/linuxbrew/.linuxbrew/opt/etcd/bin` | `-brew` |
| Windows | `%ProgramFiles%\etcd`, `%ProgramFiles(x86)%\etcd` | `-system` |
| Chocolatey on Windows | `%ProgramData%\etcd` | `-system` |
| Scoop | `%USERPROFILE%\scoop\apps\etcd\current` | `-scoop` |

The plugin skips `%ProgramData%\etcd` unless it can verify a Chocolatey installation, **even if the directory is on `PATH`**. It uses Windows PowerShell to check ownership before running `etcd.exe`. Administrators or SYSTEM must own `%ChocolateyInstall%` (default `%ProgramData%\chocolatey`). Its `lib\etcd` package must exist. The `etcd` directory and `etcd.exe` must each belong to the package owner, Administrators or SYSTEM. The plugin skips links.

**Check write permissions before linking on a shared PC.** Ownership alone does not prevent other users from adding files. `vfox use` puts the whole directory first on `PATH`. If other users can write there, use a private installation instead.

`<mise data>` is `MISE_DATA_DIR` if set, otherwise `XDG_DATA_HOME/mise`. A leading `~/` in either variable refers to your home directory. Windows also accepts `~\`. If both variables are empty or unset, the default is `~/.local/share/mise` on Linux and macOS or `%LOCALAPPDATA%\mise` on Windows. Use trusted directories: detection runs `etcd --version` before asking what to link.

If another mise backend puts `<mise data>/installs/etcd/<version>` or its `bin` directory on `PATH`, the plugin still offers that installation as `<version>-path`. On Linux and macOS, this also works for a failpoint build under either mise tool name when `<version>/etcd/bin` is on `PATH`. The plugin skips version directories that are symbolic links.

On Apple silicon, mise can install the Intel build of etcd. The plugin checks both `darwin-arm64` and `darwin-amd64` directories and only offers a build if it runs on your Mac.

For a directory on `PATH`, or one of the places above, the suffix comes from where it is:

- `-mise` for either mise layout above, even when the version is on `PATH`,
- `-system` under `/usr` and on Windows under Program Files or in `%ProgramData%\etcd`,
- `-local` under `/usr/local`,
- `-brew` under a Homebrew or Cellar directory,
- `-opt` under `/opt`,
- `-scoop` under a Scoop directory,
- `-path` anywhere else.

## Names

The name is `<version>-<source>`, such as `3.5.12-opt` or `3.8.0-alpha.0-brew`. `vfox use` selects a linked version by that name:

```bash
vfox use -g etcd@3.5.12-opt
```

After linking etcd 3.7.5 from mise, check it without changing your global version:

```bash
vfox exec etcd@3.7.5-mise -- etcd --version
```

If two installations would get the same name, the first one found wins, and `PATH` comes before the fixed directories. The same version under `/opt/etcd/bin` and `/usr/local/etcd/bin` gets two names: `3.5.12-opt` and `3.5.12-local`.

## What is left out

The plugin skips:

- mise aliases such as `3`, `3.7` and `latest`, rather than linking a name that can move to another version,
- on Linux and macOS, `/`, `/usr`, `/usr/local`, `/opt/homebrew`, `/home/linuxbrew/.linuxbrew`, the NixOS system profile `/run/current-system/sw`, their shared `bin` and `sbin` directories, and symlinks to those directories,
- an `etcd` at the root of an installation if `vfox use` would run a different binary in `bin` or `etcd/bin`,
- vfox's own etcd installations and links under `.vfox` or the older `.version-fox` directory (including session, project and global links), and etcd under `VFOX_HOME/sdks` or `VFOX_HOME/cache`,
- shim directories, such as the ones version managers put on `PATH`, because a shim only forwards to an installation somewhere else,
- a binary that does not print an etcd version,
- a directory that is already listed.

## Link a directory by hand

**Link only a directory dedicated to etcd.** Linking `/usr` would put all of `/usr/bin` first on `PATH` when you select the version. Unrelated commands could then override your own tools. If your distribution only provides `/usr/bin/etcd`, use it directly or install a separate copy with `vfox install etcd@3.5.12`.

For an installation outside the search locations, link the parent of its `bin` directory or the directory that holds `etcd` or `etcd.exe` at its root:

```bash
vfox link etcd@3.5.12-opt /opt/etcd-3.5.12
vfox use -g etcd@3.5.12-opt
```

A name that is already linked can be pointed somewhere else with `--force`:

```bash
vfox link --force etcd@3.5.12-opt /opt/tools/etcd-3.5.12
```

`--force` never replaces a version vfox installed. Uninstall that version first.

Updating the plugin leaves existing links in place. If `vfox list etcd` shows a link to a shared directory, remove just that link with `vfox uninstall etcd@<linked-name>`.

## System installations

An etcd from a package manager is maintained by that package manager. A linked version follows the installation, so after an upgrade of the system package its reported version changes. Run `vfox link --detect etcd` again to get a name for the new version.
