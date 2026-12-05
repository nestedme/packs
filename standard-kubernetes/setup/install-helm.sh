#!/bin/bash
# Bootstrap the Helm CLI (helm v3) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

HELM_INSTALL_PREFIX="${HELM_INSTALL_PREFIX:-${HOME}/.local}"
# Pinned release. Override HELM_VERSION only when needed: the default version
# uses the SHA-256 digests below; an override must pass the official
# get.helm.sh digest (or HELM_SHA256), else the install fails.
HELM_DEFAULT_VERSION="v3.22.1"
HELM_SHA256_LINUX_AMD64="896cf63684a42a723d61c980369d6e588330927deb13676ca0d85006dd6da0ea"
HELM_SHA256_LINUX_ARM64="4c29e286b279d170fa048ddfc3e4e83dcd069ca9c52102766ba672d7149e694d"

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
  local version="${HELM_VERSION:-${HELM_DEFAULT_VERSION}}"
  case "${version}" in
    v*) printf '%s\n' "${version}" ;;
    *) printf 'v%s\n' "${version}" ;;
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

# Prints the expected digest: HELM_SHA256, else the pinned digest for the
# default version, else the official digest next to the release asset.
expected_sha256() {
  local tag="$1" os="$2" arch="$3" sum_url="$4" want=""
  if [[ -n "${HELM_SHA256:-}" ]]; then
    want="${HELM_SHA256}"
  elif [[ "${tag}" == "${HELM_DEFAULT_VERSION}" && "${os}" == "linux" ]]; then
    case "${arch}" in
      amd64) want="${HELM_SHA256_LINUX_AMD64}" ;;
      arm64) want="${HELM_SHA256_LINUX_ARM64}" ;;
    esac
  fi
  if [[ -z "${want}" ]]; then
    want="$(curl -fsSL --connect-timeout 10 --max-time 60 "${sum_url}" 2>/dev/null | cut -d' ' -f1 || true)"
  fi
  is_sha256 "${want}" || return 1
  printf '%s\n' "${want}"
}

install_from_release() {
  local os arch tag asset url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  tag="$(resolve_version)"

  asset="helm-${tag}-${os}-${arch}.tar.gz"
  url="https://get.helm.sh/${asset}"
  sum_url="${url}.sha256sum"
  bin_dir="${HELM_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL --connect-timeout 10 --max-time 300 "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    return 1
  }

  # Fail closed: an archive that cannot be checked is never installed.
  want="$(expected_sha256 "${tag}" "${os}" "${arch}" "${sum_url}")" || {
    log "no valid sha256 for ${asset}; refusing an unverified download (set HELM_SHA256)"
    return 1
  }
  got="$(file_sha256 "${tmpdir}/${asset}")" || {
    log "sha256sum and shasum are missing; refusing an unverified download"
    return 1
  }
  [[ "${got}" == "${want}" ]] || {
    log "sha256 mismatch for ${asset} (want ${want}, got ${got})"
    return 1
  }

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
