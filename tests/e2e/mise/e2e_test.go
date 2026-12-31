// Copyright 2026 version-fox and contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Package mise checks both directions of mise and vfox interoperability.
package mise

import (
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/version-fox/vfox-etcd/tests/e2e/common"
)

const (
	miseVersion = "2026.12.22"
	vfoxVersion = "1.1.1"
	etcdVersion = "3.7.5"
	miseURL     = "https://github.com/jdx/mise/releases/download/v" + miseVersion + "/mise-v" + miseVersion + "-"
	vfoxURL     = "https://github.com/version-fox/vfox/releases/download/v" + vfoxVersion + "/vfox_" + vfoxVersion + "_"
)

// From the releases' SHASUMS256.txt (mise) and checksums.txt (vfox).
var releases = map[string]struct {
	miseArchive, miseSHA256 string
	vfoxArchive, vfoxSHA256 string
}{
	"linux/amd64": {
		"linux-x64.tar.gz", "e810b35ce0d97bb8c8d06c4f2eff8561c3106086d95dc910f9da4f1c4c85a991",
		"linux_x86_64.tar.gz", "d8a103937b0f883d1ea629da7554e5761b2f55445bb4eccdfebb31f1c1cde159",
	},
	"darwin/amd64": {
		"macos-x64.tar.gz", "63e8688eda8d70d0f51a475af9f8f32352e8bfecb17f55b42f476d8cd57e9211",
		"macos_x86_64.tar.gz", "4fd1fd30440296d77f65a590a001345e79ba83b4160c5bff01b73366d3295301",
	},
	"darwin/arm64": {
		"macos-arm64.tar.gz", "5f069de9007abb83030a9044e1c5e421fc42e2608b7ead4a60b7409ac359802d",
		"macos_aarch64.tar.gz", "69eb342c4cddddfd57c24f70e36da72eb42746e8419ba155e2499019198d35a9",
	},
	"windows/amd64": {
		"windows-x64.zip", "a9686bc4b07b2cc3c8e400491ee571ab87936ce71622382e22cc5ff8a0c6afa1",
		"windows_x86_64.zip", "1066032b873911e01b43cb7c2b67b1941f146662267cb7d1442ce6dac34e9b77",
	},
}

func TestMiseE2E(t *testing.T) {
	if testing.Short() {
		t.Skip("the mise suite downloads mise, vfox and etcd")
	}
	platform := runtime.GOOS + "/" + runtime.GOARCH
	release, ok := releases[platform]
	if !ok {
		t.Fatalf("no pinned mise and vfox releases for %s", platform)
	}
	ext := ""
	if runtime.GOOS == "windows" {
		ext = ".exe"
	}
	bin := t.TempDir()
	mise := common.InstallTool(t, bin, miseURL+release.miseArchive, release.miseSHA256, "mise"+ext)
	vfox := common.InstallTool(t, bin, vfoxURL+release.vfoxArchive, release.vfoxSHA256, "vfox"+ext)
	repo := common.RepoRoot(t)
	plugin := common.BuildPluginZip(t, repo)

	// Use the flat install name mise gives vfox:version-fox/vfox-etcd. Linking
	// the checkout as "etcd" could silently select the built-in backend instead.
	const localPlugin = "vfox-version-fox-vfox-etcd"
	for _, tool := range []string{localPlugin, "etcd"} {
		t.Run(tool, func(t *testing.T) {
			home := t.TempDir()
			env := common.HomeEnv(home, bin)
			env["MISE_CONFIG_DIR"] = filepath.Join(home, "config")
			env["MISE_CACHE_DIR"] = filepath.Join(home, "cache")
			env["MISE_STATE_DIR"] = filepath.Join(home, "state")
			env["XDG_DATA_HOME"] = filepath.Join(home, "data")
			env["MISE_DATA_DIR"] = filepath.Join(env["XDG_DATA_HOME"], "mise")
			env["MISE_YES"] = "1"
			if tool == localPlugin {
				common.RunOK(t, home, env, mise, "plugins", "link", "--force", tool, repo)
			}
			spec := tool + "@" + etcdVersion
			common.RunOK(t, home, env, mise, "install", spec)
			target := filepath.Join(env["MISE_DATA_DIR"], "installs", tool, etcdVersion)
			if tool == localPlugin {
				for _, cmd := range []struct{ name, arg, want string }{
					{"etcd", "--version", "etcd Version: "},
					{"etcdctl", "version", "etcdctl version: "},
					{"etcdutl", "version", "etcdutl version: "},
				} {
					output := common.RunOK(t, home, env, mise, "exec", spec, "--", cmd.name, cmd.arg)
					common.RequireContains(t, output, cmd.want+etcdVersion, cmd.name)
				}
				env["MISE_DATA_DIR"] = "" // Detect must use XDG_DATA_HOME here.
			} else {
				// Check the archive mise actually installed. On Apple silicon its
				// architecture can differ from the Go test binary's architecture.
				archives, err := filepath.Glob(filepath.Join(target, "etcd-v"+etcdVersion+"-"+runtime.GOOS+"-*"))
				if err != nil || len(archives) != 1 {
					t.Fatalf("expected one etcd archive directory under %s, got %v: %v", target, archives, err)
				}
				target = archives[0]
			}

			// Do not put either installation or any host etcd on PATH. Reproduce
			// Chocolatey's layout on Windows without changing the runner's packages.
			env["PATH"] = bin
			env["ProgramData"] = filepath.Join(home, "ProgramData")
			env["ChocolateyInstall"] = filepath.Join(home, "Chocolatey root")
			common.RunOK(t, home, env, vfox, "add", "--source", plugin, "etcd")
			chocolatey := filepath.Join(env["ProgramData"], "etcd")
			if runtime.GOOS == "windows" && tool == localPlugin {
				if err := os.CopyFS(chocolatey, os.DirFS(target)); err != nil {
					t.Fatal(err)
				}
				env["MISE_DATA_DIR"] = t.TempDir()
				checkSkipped := func(reason string) {
					t.Helper()
					output := common.RunOK(t, home, env, vfox, "link", "--detect", "etcd", "-y")
					if strings.Contains(common.StripANSI(output), "etcd@"+etcdVersion+"-") {
						t.Fatalf("detected %s: %s", reason, output)
					}
				}
				root := env["ChocolateyInstall"]
				pkg := filepath.Join(root, "lib", "etcd")
				if err := os.MkdirAll(filepath.Dir(pkg), 0o755); err != nil {
					t.Fatal(err)
				}
				// Only the temporary root belongs to Administrators. Leave the package
				// and the binaries owned by the account that installed them.
				icacls := filepath.Join(os.Getenv("SystemRoot"), "System32", "icacls.exe")
				common.RunOK(t, home, env, icacls, root, "/setowner", "*S-1-5-32-544")
				checkSkipped("a directory without a Chocolatey package")
				// Use the raw spelling: filepath.Join would clean it before detection.
				env["PATH"] = bin + ";" + env["ProgramData"] + `\\.\etcd`
				checkSkipped("an unverified ProgramData directory on PATH")
				env["PATH"] = bin
				if err := os.Symlink(target, pkg); err != nil {
					t.Fatal(err)
				}
				checkSkipped("a redirected Chocolatey package")
				if err := os.Remove(pkg); err != nil {
					t.Fatal(err)
				}
				if err := os.Mkdir(pkg, 0o755); err != nil {
					t.Fatal(err)
				}
				env["MISE_DATA_DIR"] = ""
				env["XDG_DATA_HOME"] = `~\data`
			}
			if runtime.GOOS != "windows" && tool == "etcd" {
				// An alias can have a full version name and a real archive below it.
				data := env["MISE_DATA_DIR"]
				env["MISE_DATA_DIR"] = t.TempDir()
				alias := filepath.Join(env["MISE_DATA_DIR"], "installs", tool, etcdVersion)
				if err := os.MkdirAll(filepath.Dir(alias), 0o755); err != nil {
					t.Fatal(err)
				}
				if err := os.Symlink(filepath.Dir(target), alias); err != nil {
					t.Fatal(err)
				}
				output := common.RunOK(t, home, env, vfox, "link", "--detect", "etcd", "-y")
				if strings.Contains(output, "etcd@"+etcdVersion+"-mise") {
					t.Fatalf("detected an alias instead of a real installation: %s", output)
				}
				env["MISE_DATA_DIR"] = data
			}
			linked := common.RunOK(t, home, env, vfox, "link", "--detect", "etcd", "-y")
			checkLink := func(source, dir string) {
				t.Helper()
				name := "etcd@" + etcdVersion + "-" + source
				common.RequireContains(t, linked, "Linked "+name+" -> "+dir, "vfox link --detect")
				output := common.RunOK(t, home, env, vfox, "exec", name, "--", "etcd", "--version")
				common.RequireContains(t, output, "etcd Version: "+etcdVersion, name)
			}
			checkLink("mise", target)
			if runtime.GOOS == "windows" && tool == localPlugin {
				checkLink("system", chocolatey)
			}
		})
	}
}
