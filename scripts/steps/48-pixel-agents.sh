#!/usr/bin/env bash
# STEP: pixel-agents
# DESCRIPTION: Build the Pixel Agents viewer and publish it to Harbor
# REQUIRES: harbor
# PROVIDES: A pinned viewer image for the Argo CD root Application
# IDEMPOTENT: yes
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
trap _kcs_pf_stop EXIT

viewer="$ROOT/experiments/pixel-agents"
ref_file="$STATE_DIR/pixel-agents/bootstrap-image-ref"

build_key() {
  {
    ver '.experiments.pixel-agents.revision'
    sha256sum "$viewer"/{Dockerfile,build-image.sh,prepare.sh,observer.ts} \
      "$ROOT/licenses/FS-Pixel-Sans-Unicode-OFL.txt" | awk '{print $1}'
  } | sha256sum | cut -c1-16
}

check() {
  pixel_agents_enabled || return 0
  [[ -z "${PIXEL_AGENTS_IMAGE:-}" ]] || return 0
  [[ "$DRY_RUN" != 1 && -s "$ref_file" ]] || return 1
  local key image
  read -r key image < "$ref_file" || return
  [[ "$key" == "$(build_key)" && "$image" == "$HARBOR_HOST/sandbox-images/pixel-agents@sha256:"* ]] || return 1
  bao_connect && hb_connect || return
  hb_api GET "/projects/sandbox-images/repositories/pixel-agents/artifacts/${image##*@}" >/dev/null 2>&1
}

apply() {
  pixel_agents_enabled || return 0
  [[ -z "${PIXEL_AGENTS_IMAGE:-}" ]] || return 0
  if [[ "$DRY_RUN" == 1 ]]; then
    log 'dry-run: would build the viewer and publish its image to Harbor'
    return 0
  fi

  local key image tag
  key=$(build_key)
  tag="pixel-agents:sandbox-$key"
  if ! docker image inspect "$tag" >/dev/null 2>&1; then
    "$viewer/build-image.sh" "$tag"
  fi
  image=$("$viewer/publish-image.sh" "$tag")
  printf '%s %s\n' "$key" "$image" > "$ref_file.tmp"
  mv "$ref_file.tmp" "$ref_file"
}

verify() {
  check
}

run_step check apply verify
