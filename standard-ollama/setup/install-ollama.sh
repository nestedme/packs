#!/usr/bin/env bash
# Install the official Ollama Linux release, pinned and checksum-verified.
# Idempotent: skip when `ollama` is already on PATH. Run at agent bootstrap
# (not during pack verify).
#
# OLLAMA_INSTALL_VERSION (for example v0.40.21) selects another release. The
# default version uses the SHA-256 digests below; an override is checked
# against the release's official sha256sum.txt (or OLLAMA_INSTALL_SHA256),
# and the install fails without a valid digest.
set -euo pipefail

OLLAMA_DEFAULT_VERSION="v0.40.21"
OLLAMA_SHA256_LINUX_AMD64="cd138f8e33433ad7d5c227859e7dc04f6333e69fb1ad1729da5d972602064d7b"
OLLAMA_SHA256_LINUX_ARM64="3c1ea88ea926ff2996ded5d2062a4fca3cccde198b2b3997603b10d121a8be67"
OLLAMA_RELEASES="https://github.com/ollama/ollama/releases/download"

log() { printf '%s\n' "install-ollama: $*"; }
die() { printf '%s\n' "install-ollama: error: $*" >&2; exit 1; }

is_sha256() {
  [[ "$1" =~ ^[0-9a-f]{64}$ ]]
}

file_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | cut -d' ' -f1
  else
    return 1
  fi
}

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

version="${OLLAMA_INSTALL_VERSION:-${OLLAMA_DEFAULT_VERSION}}"
[[ "${version}" == v* ]] || version="v${version}"
asset="ollama-linux-${arch}.tar.zst"
base="${OLLAMA_RELEASES}/${version}"

want=""
if [[ -n "${OLLAMA_INSTALL_SHA256:-}" ]]; then
  want="${OLLAMA_INSTALL_SHA256}"
elif [[ "${version}" == "${OLLAMA_DEFAULT_VERSION}" ]]; then
  case "${arch}" in
    amd64) want="${OLLAMA_SHA256_LINUX_AMD64}" ;;
    arm64) want="${OLLAMA_SHA256_LINUX_ARM64}" ;;
  esac
else
  want="$(curl -fsSL --connect-timeout 10 --max-time 60 "${base}/sha256sum.txt" 2>/dev/null |
    awk -v a="./${asset}" -v b="${asset}" '$2 == a || $2 == b { print $1; exit }' || true)"
fi
is_sha256 "${want}" || die "no valid sha256 for ${asset} ${version}; refusing an unverified download (set OLLAMA_INSTALL_SHA256)"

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

url="${base}/${asset}"
log "downloading ${url}"
curl -fsSL --connect-timeout 10 --max-time 1800 "${url}" -o "${tmp}/ollama.tar.zst" ||
  die "download failed: ${url}"

got="$(file_sha256 "${tmp}/ollama.tar.zst")" || die "sha256sum and shasum are missing; refusing an unverified download"
[[ "${got}" == "${want}" ]] || die "sha256 mismatch for ${asset} (want ${want}, got ${got})"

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
