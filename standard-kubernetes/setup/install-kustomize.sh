#!/bin/bash
# Bootstrap the Kustomize CLI for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUSTOMIZE_INSTALL_PREFIX="${KUSTOMIZE_INSTALL_PREFIX:-${HOME}/.local}"
KUSTOMIZE_RELEASES_API="${KUSTOMIZE_RELEASES_API:-https://api.github.com/repos/kubernetes-sigs/kustomize/releases/latest}"

log() {
  printf '%s\n' "install-kustomize: $*"
}

die() {
  printf '%s\n' "install-kustomize: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${KUSTOMIZE_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${KUSTOMIZE_INSTALL_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-kubernetes: kustomize PATH'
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
      log "unsupported OS: ${os}"
      return 1
      ;;
  esac

  case "${arch}" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      log "unsupported architecture: ${arch}"
      return 1
      ;;
  esac

  printf '%s %s\n' "${os}" "${arch}"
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

resolve_version() {
  # Prints the kustomize version including the leading "v" (asset name form).
  local raw tag
  if [[ -n "${KUSTOMIZE_VERSION:-}" ]]; then
    raw="${KUSTOMIZE_VERSION}"
    raw="${raw#kustomize/}"
    case "${raw}" in
      v*) printf '%s\n' "${raw}" ;;
      *) printf 'v%s\n' "${raw}" ;;
    esac
    return 0
  fi

  tag="$(
    curl -fsSL "${KUSTOMIZE_RELEASES_API}" |
      sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\(kustomize\/v[^"]*\)".*/\1/p' |
      head -n 1
  )" || return 1
  [[ -n "${tag}" ]] || return 1
  printf '%s\n' "${tag#kustomize/}"
}

install_from_release() {
  local os arch ver asset url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  ver="$(resolve_version)" || {
    log "failed to resolve latest kustomize version from ${KUSTOMIZE_RELEASES_API}"
    return 1
  }

  asset="kustomize_${ver}_${os}_${arch}.tar.gz"
  url="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2F${ver}/${asset}"
  sum_url="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2F${ver}/checksums.txt"
  bin_dir="${KUSTOMIZE_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    return 1
  }

  if curl -fsSL "${sum_url}" -o "${tmpdir}/checksums.txt"; then
    want="$(awk -v asset="${asset}" '$2 == asset { print $1; exit }' "${tmpdir}/checksums.txt")"
    if [[ -n "${want}" ]]; then
      got="$(file_sha256 "${tmpdir}/${asset}")" || got="${want}"
      [[ "${got}" == "${want}" ]] || {
        log "sha256 mismatch for ${asset} (want ${want}, got ${got})"
        return 1
      }
    else
      log "warning: checksums.txt has no entry for ${asset}; continuing without verification"
    fi
  else
    log "warning: could not fetch kustomize checksums; continuing without verification"
  fi

  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" || {
    log "extract failed: ${asset}"
    return 1
  }

  [[ -f "${tmpdir}/kustomize" ]] || {
    log "kustomize binary missing from archive: ${asset}"
    return 1
  }

  mkdir -p "${bin_dir}"
  install -m 0755 "${tmpdir}/kustomize" "${bin_dir}/kustomize"
  ensure_path
}

install_via_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    return 1
  fi
  log "installing kustomize via Homebrew"
  brew install kustomize
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd tar
require_cmd uname
ensure_path
ensure_path_profile

if command -v kustomize >/dev/null 2>&1; then
  log "kustomize already installed ($(command -v kustomize))"
else
  if ! install_from_release && ! install_via_brew; then
    die "failed to install kustomize (release download and brew both unavailable/failed)"
  fi
  ensure_path
  command -v kustomize >/dev/null 2>&1 || die "kustomize install finished but kustomize is not on PATH"
fi

log "done (kustomize=$(command -v kustomize) version=$(kustomize version --short 2>/dev/null || kustomize version 2>/dev/null | head -n 1))"
