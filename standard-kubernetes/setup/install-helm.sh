#!/bin/bash
# Bootstrap the Helm CLI (helm v3) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

HELM_INSTALL_PREFIX="${HELM_INSTALL_PREFIX:-${HOME}/.local}"
HELM_RELEASES_API="${HELM_RELEASES_API:-https://api.github.com/repos/helm/helm/releases/latest}"

log() {
  printf '%s\n' "install-helm: $*"
}

die() {
  printf '%s\n' "install-helm: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${HELM_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${HELM_INSTALL_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-kubernetes: helm PATH'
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

resolve_version() {
  # Prints the helm tag including the leading "v" (get.helm.sh URL form).
  if [[ -n "${HELM_VERSION:-}" ]]; then
    case "${HELM_VERSION}" in
      v*) printf '%s\n' "${HELM_VERSION}" ;;
      *) printf 'v%s\n' "${HELM_VERSION}" ;;
    esac
    return 0
  fi

  local tag
  tag="$(
    curl -fsSL "${HELM_RELEASES_API}" |
      sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\(v[^"]*\)".*/\1/p' |
      head -n 1
  )" || return 1
  [[ -n "${tag}" ]] || return 1
  printf '%s\n' "${tag}"
}

install_from_release() {
  local os arch tag asset url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  tag="$(resolve_version)" || {
    log "failed to resolve latest helm release tag from ${HELM_RELEASES_API}"
    return 1
  }

  asset="helm-${tag}-${os}-${arch}.tar.gz"
  url="https://get.helm.sh/${asset}"
  sum_url="${url}.sha256sum"
  bin_dir="${HELM_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    return 1
  }

  if want="$(curl -fsSL "${sum_url}" 2>/dev/null | cut -d' ' -f1)" && [[ -n "${want}" ]]; then
    if command -v sha256sum >/dev/null 2>&1; then
      got="$(sha256sum "${tmpdir}/${asset}" | cut -d' ' -f1)"
    elif command -v shasum >/dev/null 2>&1; then
      got="$(shasum -a 256 "${tmpdir}/${asset}" | cut -d' ' -f1)"
    else
      got="${want}"
    fi
    [[ "${got}" == "${want}" ]] || {
      log "sha256 mismatch for ${asset} (want ${want}, got ${got})"
      return 1
    }
  else
    log "warning: could not fetch helm sha256; continuing without verification"
  fi

  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" || {
    log "extract failed: ${asset}"
    return 1
  }

  [[ -f "${tmpdir}/${os}-${arch}/helm" ]] || {
    log "helm binary missing from archive: ${asset}"
    return 1
  }

  mkdir -p "${bin_dir}"
  install -m 0755 "${tmpdir}/${os}-${arch}/helm" "${bin_dir}/helm"
  ensure_path
}

install_via_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    return 1
  fi
  log "installing helm via Homebrew"
  brew install helm
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd tar
require_cmd uname
ensure_path
ensure_path_profile

if command -v helm >/dev/null 2>&1; then
  log "helm already installed ($(command -v helm))"
else
  if ! install_from_release && ! install_via_brew; then
    die "failed to install helm (release download and brew both unavailable/failed)"
  fi
  ensure_path
  command -v helm >/dev/null 2>&1 || die "helm install finished but helm is not on PATH"
fi

log "done (helm=$(command -v helm) version=$(helm version --short 2>/dev/null))"
