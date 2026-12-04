#!/usr/bin/env bash
# Install n8n globally. Idempotent: skip when `n8n` is already on PATH.
# Run at agent bootstrap (not during pack verify).
set -euo pipefail

log() { printf '%s\n' "install-n8n: $*"; }
die() { printf '%s\n' "install-n8n: error: $*" >&2; exit 1; }

if command -v n8n >/dev/null 2>&1; then
  log "n8n already on PATH ($(command -v n8n))"
  exit 0
fi

command -v npm >/dev/null 2>&1 || die "npm is required"

if [[ "$(id -u)" -eq 0 ]]; then
  npm install -g n8n
else
  sudo npm install -g n8n
fi

command -v n8n >/dev/null 2>&1 || die "n8n not on PATH after install"
log "done ($(command -v n8n))"
