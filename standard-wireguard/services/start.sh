#!/bin/bash
# Install WireGuard tools when the root filesystem is empty, refresh wg-vpn
# from this pack, and connect every configured tunnel.
# Runs on every agent boot. A non-zero exit is a warning; the agent still starts.
set -uo pipefail

log() {
  printf '%s\n' "wireguard-service: $*"
}

tools_ready() {
  command -v wg >/dev/null 2>&1 || return 1
  command -v wg-quick >/dev/null 2>&1 || return 1
  if [[ "$(uname -s)" == "Linux" ]]; then
    command -v ip >/dev/null 2>&1 || return 1
    command -v iptables >/dev/null 2>&1 || return 1
  fi
  return 0
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pack_root="$(cd "${script_dir}/.." && pwd)"

if [[ -z "${HOME:-}" ]]; then
  log "warning: HOME is not set; WireGuard not started"
  exit 1
fi

if ! tools_ready; then
  log "wireguard tools missing; running install"
  if ! bash "${pack_root}/setup/install-wireguard.sh"; then
    log "warning: wireguard install failed"
    exit 1
  fi
fi

src="${pack_root}/skills/wireguard/scripts/wg-vpn"
dest="${HOME}/.local/bin/wg-vpn"
mkdir -p "${HOME}/.local/bin"
if ! install -m 755 "${src}" "${dest}"; then
  log "warning: failed to install wg-vpn"
  exit 1
fi

if ! "${dest}" sync; then
  log "warning: one or more WireGuard tunnels failed"
  exit 1
fi

log "sync complete"
