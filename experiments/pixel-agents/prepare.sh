#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
here="$repo/experiments/pixel-agents"
state="$repo/.state/pixel-agents"
source_dir="$state/upstream"
version=$("$repo/bin/yq" -er '.experiments.pixel-agents.version' "$repo/versions.yaml")
revision=$("$repo/bin/yq" -er '.experiments.pixel-agents.revision' "$repo/versions.yaml")
mkdir -p "$state"

# Use ordinary Git metadata for the separate upstream checkout.
unset GIT_DIR GIT_WORK_TREE
if [[ ! -d "$source_dir/.git" ]]; then
  git clone --branch "$version" --depth 1 https://github.com/pixel-agents-hq/pixel-agents.git "$source_dir"
fi
if [[ "$(git -C "$source_dir" rev-parse HEAD)" != "$revision" ]]; then
  echo "Expected Pixel Agents $version at $revision" >&2
  exit 1
fi

cd "$source_dir"
cp "$here/observer.ts" server/src/sandboxObserver.ts
python3 - <<'PY'
from pathlib import Path
import subprocess

path = Path('server/src/cli.ts')
source = subprocess.check_output(['git', 'show', 'HEAD:server/src/cli.ts'], text=True)
shebang, source = source.split("\n", 1)
source = shebang + "\nimport { observeSandbox } from './sandboxObserver.js';\n" + source
source = source.replace(
    "    const dirs = claudeProvider.getSessionDirs?.(cwd);",
    """    const kubectl = process.env.SANDBOX_PIXEL_KUBECTL;
    const jaeger = process.env.SANDBOX_PIXEL_JAEGER_URL;
    const observe = kubectl || jaeger;
    const stopObserver = observe
      ? observeSandbox(store, { kubectl, jaeger, context: process.env.SANDBOX_PIXEL_CONTEXT ?? 'kind-kubeconsandbox' })
      : undefined;
    const dirs = observe ? undefined : claudeProvider.getSessionDirs?.(cwd);""",
)
source = source.replace("      shuttingDown = true;", "      shuttingDown = true;\n      stopObserver?.();")
source = source.replace(
    'http://${displayHost}:${config.port}/?token=${config.token}',
    'http://${displayHost}:${config.port}/',
)
path.write_text(source)
PY
