#!/bin/bash
# Bootstrap jq (JSON output from kubectl and helm) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

JQ_INSTALL_PREFIX="${JQ_INSTALL_PREFIX:-${HOME}/.local}"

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

install_from_release() {
  local asset url tmpdir bin_dir

  asset="$(detect_asset)" || return 1
  url="https://github.com/jqlang/jq/releases/latest/download/${asset}"
  bin_dir="${JQ_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL "${url}" -o "${tmpdir}/jq" || {
    log "download failed: ${url}"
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
