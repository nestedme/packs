#!/bin/bash
# Ensure Docker CE is on PATH, then start dockerd.
# Runs on every agent boot. A failure here must not abort the agent.
set -uo pipefail

log() {
  printf '%s\n' "docker-service: $*"
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v docker >/dev/null 2>&1 || ! command -v dockerd >/dev/null 2>&1; then
  log "docker is not installed; running setup"
  if ! bash "${script_dir}/../setup/install-docker.sh"; then
    log "warning: docker install failed; dockerd not started"
    exit 1
  fi
fi

helper="${NESTED_HOME:-/nested}/bin/docker-daemon.sh"
if [[ ! -f "${helper}" ]]; then
  log "warning: ${helper} missing; dockerd not started"
  exit 1
fi

# shellcheck source=/dev/null
source "${helper}"
start_docker
