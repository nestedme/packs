#!/bin/bash
# Bootstrap jq (JSON output from kubectl and helm) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

JQ_INSTALL_PREFIX="${JQ_INSTALL_PREFIX:-${HOME}/.local}"
# Pinned release. Override JQ_VERSION (for example 1.8.2) only when needed:
# the default version uses the SHA-256 digests below; an override must pass
# the official sha256sum.txt of that release (or JQ_SHA256), else it fails.
JQ_DEFAULT_VERSION="1.8.2"
JQ_SHA256_LINUX_AMD64="b1c22172dd303f3be49e935aa56aa48a8b7a46e0bc838b4997d3bb451495870f"
JQ_SHA256_LINUX_ARM64="8b85c817833814ddca00a144c33705546355afccf0cf39b188f3cdb48b852309"

log() {
  printf '%s\n' "install-jq: $*"
}

die() {
  printf '%s\n' "install-jq: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${JQ_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${JQ_INSTALL_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-kubernetes: jq PATH'
  local profile

  for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
      continue
    fi
    {
      printf '\n%s\n%s\n' "${marker}" "${line}"
    } >>"${profile}"
  done
}

detect_asset() {
  local os arch

  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"

  case "${arch}" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      log "unsupported architecture for release binary: ${arch}"
      return 1
      ;;
  esac

  case "${os}" in
    linux) printf 'jq-linux-%s\n' "${arch}" ;;
    darwin) printf 'jq-macos-%s\n' "${arch}" ;;
    *)
      log "unsupported OS for release binary: ${os}"
      return 1
      ;;
  esac
}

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

# Prints the expected digest: JQ_SHA256, else the pinned digest for the
# default version, else the entry in the release's official sha256sum.txt.
expected_sha256() {
  local version="$1" asset="$2" sum_url="$3" want=""
  if [[ -n "${JQ_SHA256:-}" ]]; then
    want="${JQ_SHA256}"
  elif [[ "${version}" == "${JQ_DEFAULT_VERSION}" ]]; then
    case "${asset}" in
      jq-linux-amd64) want="${JQ_SHA256_LINUX_AMD64}" ;;
      jq-linux-arm64) want="${JQ_SHA256_LINUX_ARM64}" ;;
    esac
  fi
  if [[ -z "${want}" ]]; then
    want="$(curl -fsSL --connect-timeout 10 --max-time 60 "${sum_url}" 2>/dev/null |
      awk -v asset="${asset}" '$2 == asset { print $1; exit }' || true)"
  fi
  is_sha256 "${want}" || return 1
  printf '%s\n' "${want}"
}

install_from_release() {
  local asset version base url tmpdir bin_dir want got

  asset="$(detect_asset)" || return 1
  version="${JQ_VERSION:-${JQ_DEFAULT_VERSION}}"
  version="${version#jq-}"
  base="https://github.com/jqlang/jq/releases/download/jq-${version}"
  url="${base}/${asset}"
  bin_dir="${JQ_INSTALL_PREFIX}/bin"

  log "downloading ${asset} (jq ${version})"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL --connect-timeout 10 --max-time 300 "${url}" -o "${tmpdir}/jq" || {
    log "download failed: ${url}"
    return 1
  }

  # Fail closed: a binary that cannot be checked is never installed.
  want="$(expected_sha256 "${version}" "${asset}" "${base}/sha256sum.txt")" || {
    log "no valid sha256 for ${asset} ${version}; refusing an unverified download (set JQ_SHA256)"
    return 1
  }
  got="$(file_sha256 "${tmpdir}/jq")" || {
    log "sha256sum and shasum are missing; refusing an unverified download"
    return 1
  }
  [[ "${got}" == "${want}" ]] || {
    log "sha256 mismatch for ${asset} (want ${want}, got ${got})"
    return 1
  }

  mkdir -p "${bin_dir}"
  install -m 0755 "${tmpdir}/jq" "${bin_dir}/jq"
  ensure_path
}

install_via_apt() {
  if ! command -v apt-get >/dev/null 2>&1; then
    return 1
  fi
  if ! command -v sudo >/dev/null 2>&1 || ! sudo -n true >/dev/null 2>&1; then
    return 1
  fi

  log "installing jq via apt"
  sudo apt-get update -y
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y jq
}

install_via_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    return 1
  fi
  log "installing jq via Homebrew"
  brew install jq
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd uname
ensure_path
ensure_path_profile

if command -v jq >/dev/null 2>&1; then
  log "jq already installed ($(command -v jq))"
else
  if ! install_from_release; then
    log "release binary install failed; trying package managers"
    if ! install_via_apt && ! install_via_brew; then
      die "failed to install jq (release download, apt, and brew all unavailable/failed)"
    fi
  fi
  ensure_path
  command -v jq >/dev/null 2>&1 || die "jq install finished but jq is not on PATH"
fi

log "done (jq=$(command -v jq) version=$(jq --version 2>/dev/null))"
