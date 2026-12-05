#!/usr/bin/env bash
# Install n8n globally. Idempotent: skip when `n8n` is already on PATH.
# Run at agent bootstrap (not during pack verify).
#
# The version is pinned (npm "stable" dist-tag when chosen); npm checks the
# registry integrity hash of every package. N8N_INSTALL_VERSION selects
# another release. services/start.sh drives n8n's REST API to create the
# owner and the MCP key, so test a new major before you change the pin.
set -euo pipefail

N8N_INSTALL_VERSION="${N8N_INSTALL_VERSION:-2.49.9}"

log() { printf '%s\n' "install-n8n: $*"; }
die() { printf '%s\n' "install-n8n: error: $*" >&2; exit 1; }

if command -v n8n >/dev/null 2>&1; then
  log "n8n already on PATH ($(command -v n8n))"
  exit 0
fi

command -v npm >/dev/null 2>&1 || die "npm is required"

[[ "${N8N_INSTALL_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "N8N_INSTALL_VERSION must be an exact version (got ${N8N_INSTALL_VERSION})"
log "installing n8n ${N8N_INSTALL_VERSION}"
if [[ "$(id -u)" -eq 0 ]]; then
  npm install -g "n8n@${N8N_INSTALL_VERSION}"
else
  sudo npm install -g "n8n@${N8N_INSTALL_VERSION}"
fi

command -v n8n >/dev/null 2>&1 || die "n8n not on PATH after install"
log "done ($(command -v n8n))"
