#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$here/../../scripts/lib/common.sh"
image=${1:-pixel-agents:sandbox}
project=sandbox-images
registry="$HARBOR_HOST:$HB_PORT"
staging=$(mktemp -d "$STATE_DIR/pixel-agents/publish.XXXXXX")
trap '_kcs_pf_stop; rm -rf -- "$staging"' EXIT

docker image save --output "$staging/image.tar" "$image"
digest=$(tar -xOf "$staging/image.tar" index.json | jq -er '.manifests[0].digest')
tag=${digest#sha256:}
destination="$project/pixel-agents:$tag"

bao_connect >&2
hb_connect >&2
if ! hb_project_exists "$project"; then
  jq -n --arg name "$project" '{project_name: $name, metadata: {public: "true"}}' |
    hb_api POST /projects >/dev/null
fi
bao_kv_get platform/harbor adminPassword |
  oras login "$registry" -u admin --password-stdin --ca-file "$CA_CRT" \
    --registry-config "$staging/auth.json" >/dev/null
oras cp --from-oci-layout "$staging/image.tar@$digest" "$registry/$destination" \
  --to-ca-file "$CA_CRT" --to-registry-config "$staging/auth.json" >&2
printf '%s/%s/pixel-agents@%s\n' "$HARBOR_HOST" "$project" "$digest"
