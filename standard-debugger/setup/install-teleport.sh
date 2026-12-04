#!/bin/bash
# Bootstrap the Teleport client tools (tsh, tbot, tctl).
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
#
# The client major version must not be newer than the Teleport cluster major
# version. Set TELEPORT_VERSION (e.g. "17.2.1") to pin; otherwise the latest
# upstream release is installed.
set -euo pipefail

TELEPORT_INSTALL_PREFIX="${TELEPORT_INSTALL_PREFIX:-${HOME}/.local}"
TELEPORT_RELEASES_API="${TELEPORT_RELEASES_API:-https://api.github.com/repos/gravitational/teleport/releases/latest}"

log() {
  printf '%s\n' "install-teleport: $*"
}

die() {
  printf '%s\n' "install-teleport: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${TELEPORT_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${TELEPORT_INSTALL_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-debugger: teleport PATH'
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

detect_platform() {
  local os arch

  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"

  case "${os}" in
    linux|darwin) ;;
    *)
      log "unsupported OS for release binary: ${os}"
      return 1
      ;;
  esac

  case "${arch}" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      log "unsupported architecture for release binary: ${arch}"
      return 1
      ;;
  esac

  printf '%s %s\n' "${os}" "${arch}"
}

resolve_version() {
  # Prints the version without the leading "v".
  if [[ -n "${TELEPORT_VERSION:-}" ]]; then
    printf '%s\n' "${TELEPORT_VERSION#v}"
    return 0
  fi

  local tag
  tag="$(
    curl -fsSL "${TELEPORT_RELEASES_API}" |
      sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([^"]*\)".*/\1/p' |
      head -n 1
  )" || return 1
  [[ -n "${tag}" ]] || return 1
  printf '%s\n' "${tag}"
}

install_from_release() {
  local os arch version asset url tmpdir bin_dir

  read -r os arch <<<"$(detect_platform)" || return 1

  if [[ "${os}" == "darwin" ]]; then
    # Teleport ships macOS as .pkg; prefer Homebrew there.
    return 1
  fi

  version="$(resolve_version)" || {
    log "failed to resolve teleport version (set TELEPORT_VERSION explicitly)"
    return 1
  }

  asset="teleport-v${version}-${os}-${arch}.tar.gz"
  url="https://cdn.teleport.dev/${asset}"
  bin_dir="${TELEPORT_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    log "hint: set TELEPORT_VERSION to the server major (tsh must not be newer than the cluster)"
    return 1
  }
  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" || {
    log "extract failed: ${asset}"
    return 1
  }

  mkdir -p "${bin_dir}"
  local tool
  for tool in tsh tbot tctl; do
    [[ -f "${tmpdir}/teleport/${tool}" ]] || {
      log "${tool} missing from archive: ${asset}"
      return 1
    }
    install -m 0755 "${tmpdir}/teleport/${tool}" "${bin_dir}/${tool}"
  done
  ensure_path
}

install_via_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    return 1
  fi
  log "installing teleport via Homebrew"
  brew install teleport
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd tar
require_cmd uname
ensure_path
ensure_path_profile

if command -v tsh >/dev/null 2>&1 && command -v tbot >/dev/null 2>&1; then
  log "teleport already installed (tsh=$(command -v tsh) tbot=$(command -v tbot))"
else
  if ! install_from_release && ! install_via_brew; then
    die "failed to install teleport (release download and brew both unavailable/failed)"
  fi
  ensure_path
  command -v tsh >/dev/null 2>&1 || die "teleport install finished but tsh is not on PATH"
  command -v tbot >/dev/null 2>&1 || die "teleport install finished but tbot is not on PATH"
fi

log "done (tsh=$(command -v tsh) version=$(tsh version 2>/dev/null | head -n 1))"
