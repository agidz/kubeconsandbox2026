#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
here="$repo/experiments/pixel-agents"
state="$repo/.state/pixel-agents"
context=${KUBE_CONTEXT:-kind-kubeconsandbox}
port=${PIXEL_AGENTS_PORT:-3100}
bash "$here/prepare.sh"
mkdir -p "$state/home"
cd "$state/upstream"
if [[ ! -x node_modules/.bin/esbuild ]]; then
  npm ci
fi
npm run asyncapi:generate
npm run check-types
npm run build:extension
npm run build:webview
mkdir -p dist/webview/licenses
cp LICENSE dist/webview/licenses/Pixel-Agents-MIT.txt
cp "$repo/licenses/FS-Pixel-Sans-Unicode-OFL.txt" dist/webview/licenses/

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
export HOME="$state/home"
export SANDBOX_PIXEL_KUBECTL="$repo/bin/kubectl" SANDBOX_PIXEL_CONTEXT="$context"
exec node dist/cli.js --host 127.0.0.1 --port "$port" --no-terminal
