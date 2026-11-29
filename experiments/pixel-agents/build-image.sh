#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo=$(cd "$here/../.." && pwd)
state="$repo/.state/pixel-agents"
bash "$here/prepare.sh"
unset GIT_DIR GIT_WORK_TREE
# Build from tracked upstream files plus the observer and the CLI integration.
context=$(mktemp -d "$state/build.XXXXXX")
trap 'rm -rf -- "$context"' EXIT
git -C "$state/upstream" ls-files -z | tar -C "$state/upstream" --null -T - -cf - | tar -C "$context" -xf -
cp "$state/upstream/server/src/sandboxObserver.ts" "$context/server/src/"
cp "$repo/licenses/FS-Pixel-Sans-Unicode-OFL.txt" "$context/"
docker build -f "$here/Dockerfile" -t "${1:-pixel-agents:sandbox}" "$context"
