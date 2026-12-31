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

//go:build linux

// Package linux runs the plugin in a bare Ubuntu container, built from Dockerfile and
// discarded after each scenario, so the results do not depend on the host's tools.
package linux

import (
	"os/exec"
	"path/filepath"
	"testing"

	"github.com/version-fox/vfox-etcd/tests/e2e/common"
)

const image = "vfox-etcd-e2e:linux"

// TestContainerE2E runs each scenario in a fresh container from tests/e2e/linux/Dockerfile.
// The image has vfox and curl but no build packages, so the archive install is proven to
// need none. It is skipped under -short, and when Docker is not installed.
func TestContainerE2E(t *testing.T) {
	if testing.Short() {
		t.Skip("the container suite builds an image and needs Docker")
	}
	if _, err := exec.LookPath("docker"); err != nil {
		t.Skip("docker is not installed")
	}
	repoRoot := common.RepoRoot(t)
	buildImage(t, repoRoot)
	plugin := common.BuildPluginZip(t, repoRoot)

	t.Run("archive install without build packages", func(t *testing.T) {
		output := runContainer(t, repoRoot, plugin, `
set -euo pipefail
eval "$(vfox activate bash)"
vfox add --source /tmp/etcd-plugin.zip
vfox install etcd@3.5.12
vfox use -g etcd@3.5.12
eval "$(vfox activate bash)"
etcd --version
etcdctl version
etcdutl version
`)
		common.RequireContains(t, output, "etcd Version: 3.5.12", "etcd")
		common.RequireContains(t, output, "etcdctl version: 3.5.12", "etcdctl")
		common.RequireContains(t, output, "etcdutl version: 3.5.12", "etcdutl")
	})

	t.Run("system install detected in the container", func(t *testing.T) {
		output := runContainer(t, repoRoot, plugin, `
set -euo pipefail
eval "$(vfox activate bash)"
vfox add --source /tmp/etcd-plugin.zip
vfox install etcd@3.5.12
vfox use -g etcd@3.5.12
eval "$(vfox activate bash)"
mkdir -p /opt/etcd-system/bin
cp "$(command -v etcd)" "$(command -v etcdctl)" "$(command -v etcdutl)" /opt/etcd-system/bin/
export PATH=/opt/etcd-system/bin:$PATH
vfox link --detect etcd -y
vfox use -g etcd@3.5.12-opt
eval "$(vfox activate bash)"
echo "linked etcd: $(command -v etcd)"
etcd --version
`)
		common.RequireContains(t, output, "3.5.12-opt", "detection names the install by its location")
		common.RequireContains(t, output, "etcd Version: 3.5.12", "the linked etcd runs")
	})

	t.Run("detection skips shared directories behind symlinks", func(t *testing.T) {
		output := runContainer(t, repoRoot, plugin, `
set -euo pipefail
vfox add --source /tmp/etcd-plugin.zip
mkdir -p /tmp/alias /tmp/flat /nix/store/profile /nix/store/system-path/bin /nix/store/etcd/bin
ln -s /usr/bin /tmp/alias/bin
ln -s /usr/bin /tmp/flat/bin
ln -s /nix/store/profile /run/current-system
ln -s /nix/store/system-path /run/current-system/sw

# A mise installation must not lead the probe out of its version directory.
export MISE_DATA_DIR=/tmp/mise
native=$MISE_DATA_DIR/installs/etcd/3.5.16
flat=$MISE_DATA_DIR/installs/vfox-version-fox-vfox-etcd
mkdir -p "$native" "$flat/3.5.16" /tmp/unrelated /tmp/repo/bin
ln -s /tmp/unrelated "$native/etcd-v3.5.16-linux-amd64"
ln -s /tmp/unrelated/etcd "$flat/3.5.16/etcd"
ln -s /tmp/unrelated "$flat/3.5.17"
ln -s /tmp/unrelated "$native/bin"
ln -s /tmp/repo "$native/etcd"
export PATH="$native/bin:$native/etcd/bin:$PATH"

# Only the dedicated package should be probed, even though the profile resolves into /nix/store too.
for file in /usr/bin/etcd /tmp/flat/etcd /run/current-system/sw/bin/etcd /tmp/unrelated/etcd /tmp/repo/bin/etcd; do
    printf '#!/bin/sh\n: > /tmp/probed\necho "etcd Version: 3.5.16"\n' > "$file"
    chmod +x "$file"
done
printf '#!/bin/sh\necho "etcd Version: 3.6.1"\n' > /nix/store/etcd/bin/etcd
chmod +x /nix/store/etcd/bin/etcd
export PATH=/tmp/alias/bin:/tmp/flat:/run/current-system/sw/bin:/nix/store/system-path/bin:/nix/store/etcd/bin:$PATH
vfox link --detect etcd -y
[[ ! -e /tmp/probed ]]
linked=$(vfox list etcd)
echo "$linked"
[[ "$linked" != *3.5.16* ]]
`)
		common.RequireContains(t, output, "3.6.1-path", "the dedicated Nix package is still detected")
	})
}

// buildImage builds the image from the Dockerfile, with an empty build context.
func buildImage(t *testing.T, repoRoot string) {
	t.Helper()
	context := t.TempDir()
	common.RunOK(t, repoRoot, nil, "docker", "build",
		"--tag", image,
		"--file", filepath.Join(repoRoot, "tests", "e2e", "linux", "Dockerfile"),
		context)
}

// runContainer runs script in a new container with the plugin archive mounted read-only.
func runContainer(t *testing.T, repoRoot, plugin, script string) string {
	t.Helper()
	return common.RunOK(t, repoRoot, nil, "docker", "run", "--rm",
		"--volume", plugin+":/tmp/etcd-plugin.zip:ro",
		image, "bash", "-c", script)
}
