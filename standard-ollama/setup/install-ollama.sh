#!/usr/bin/env bash
# Install the official Ollama Linux tarball. Idempotent: skip when `ollama` is
# already on PATH. Run at agent bootstrap (not during pack verify).
set -euo pipefail

log() { printf '%s\n' "install-ollama: $*"; }
die() { printf '%s\n' "install-ollama: error: $*" >&2; exit 1; }

if command -v ollama >/dev/null 2>&1; then
  log "ollama already on PATH ($(command -v ollama))"
  exit 0
fi

os="$(uname -s | tr '[:upper:]' '[:lower:]')"
[[ "${os}" == "linux" ]] || die "official tarball is Linux-only (this host is ${os})"

arch="$(uname -m)"
case "${arch}" in
  x86_64|amd64) arch="amd64" ;;
  aarch64|arm64) arch="arm64" ;;
  *) die "unsupported architecture: ${arch}" ;;
esac

if ! command -v zstd >/dev/null 2>&1 && ! command -v unzstd >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    if [[ "$(id -u)" -eq 0 ]]; then
      apt-get update && apt-get install -y --no-install-recommends zstd
    else
      sudo apt-get update && sudo apt-get install -y --no-install-recommends zstd
    fi
  fi
fi
command -v zstd >/dev/null 2>&1 || command -v unzstd >/dev/null 2>&1 || die "zstd is required"

tmp="$(mktemp -d)"
trap 'rm -rf "${tmp}"' EXIT

url="https://ollama.com/download/ollama-linux-${arch}.tar.zst"
log "downloading ${url}"
curl -fsSL "${url}" -o "${tmp}/ollama.tar.zst"

decompress() {
  if command -v zstd >/dev/null 2>&1; then
    zstd -d -c "${tmp}/ollama.tar.zst"
  else
    unzstd -c "${tmp}/ollama.tar.zst"
  fi
}

if [[ "$(id -u)" -eq 0 ]]; then
  decompress | tar -xf - -C /usr
else
  decompress | sudo tar -xf - -C /usr
fi

command -v ollama >/dev/null 2>&1 || die "ollama binary not on PATH after install"
log "done ($(ollama --version 2>/dev/null || echo ollama))"
