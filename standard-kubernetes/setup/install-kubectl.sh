#!/bin/bash
# Bootstrap the Kubernetes CLI (kubectl) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUBECTL_INSTALL_PREFIX="${KUBECTL_INSTALL_PREFIX:-${HOME}/.local}"

log() {
  printf '%s\n' "install-kubectl: $*"
}

die() {
  printf '%s\n' "install-kubectl: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${KUBECTL_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${KUBECTL_INSTALL_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-kubernetes: kubectl PATH'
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
  if [[ -n "${KUBECTL_VERSION:-}" ]]; then
    printf '%s\n' "${KUBECTL_VERSION}"
    return 0
  fi

  curl -fsSL "https://dl.k8s.io/release/stable.txt" || return 1
}

install_from_release() {
  local os arch version url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  version="$(resolve_version)" || {
    log "failed to resolve latest kubectl version"
    return 1
  }

  url="https://dl.k8s.io/release/${version}/bin/${os}/${arch}/kubectl"
  sum_url="${url}.sha256"
  bin_dir="${KUBECTL_INSTALL_PREFIX}/bin"

  log "downloading kubectl ${version} (${os}/${arch})"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL "${url}" -o "${tmpdir}/kubectl" || {
    log "download failed: ${url}"
    return 1
  }

  if want="$(curl -fsSL "${sum_url}" 2>/dev/null)" && [[ -n "${want}" ]]; then
    if command -v sha256sum >/dev/null 2>&1; then
      got="$(sha256sum "${tmpdir}/kubectl" | cut -d' ' -f1)"
    elif command -v shasum >/dev/null 2>&1; then
      got="$(shasum -a 256 "${tmpdir}/kubectl" | cut -d' ' -f1)"
    else
      got="${want}"
    fi
    [[ "${got}" == "${want}" ]] || {
      log "sha256 mismatch for kubectl (want ${want}, got ${got})"
      return 1
    }
  else
    log "warning: could not fetch kubectl sha256; continuing without verification"
  fi

  mkdir -p "${bin_dir}"
  install -m 0755 "${tmpdir}/kubectl" "${bin_dir}/kubectl"
  ensure_path
}

install_via_apt() {
  if ! command -v apt-get >/dev/null 2>&1; then
    return 1
  fi
  if ! command -v sudo >/dev/null 2>&1 || ! sudo -n true >/dev/null 2>&1; then
    return 1
  fi

  log "installing kubectl via apt (pkgs.k8s.io)"
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.34/deb/Release.key |
    sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg --yes
  printf 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.34/deb/ /\n' |
    sudo tee /etc/apt/sources.list.d/kubernetes.list >/dev/null
  sudo apt-get update -y
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y kubectl
}

install_via_brew() {
  if ! command -v brew >/dev/null 2>&1; then
    return 1
  fi
  log "installing kubectl via Homebrew"
  brew install kubectl
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd uname
ensure_path
ensure_path_profile

if command -v kubectl >/dev/null 2>&1; then
  log "kubectl already installed ($(command -v kubectl))"
else
  if ! install_from_release; then
    log "release binary install failed; trying package managers"
    if ! install_via_apt && ! install_via_brew; then
      die "failed to install kubectl (release download, apt, and brew all unavailable/failed)"
    fi
  fi
  ensure_path
  command -v kubectl >/dev/null 2>&1 || die "kubectl install finished but kubectl is not on PATH"
fi

log "done (kubectl=$(command -v kubectl) version=$(kubectl version --client -o json 2>/dev/null | grep -m1 '\"gitVersion\"' || true))"
