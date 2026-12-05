#!/bin/bash
# Bootstrap the Kustomize CLI for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUSTOMIZE_INSTALL_PREFIX="${KUSTOMIZE_INSTALL_PREFIX:-${HOME}/.local}"
# Pinned release. Override KUSTOMIZE_VERSION only when needed: the default
# version uses the SHA-256 digests below; an override must pass the official
# checksums.txt of that release (or KUSTOMIZE_SHA256), else the install fails.
KUSTOMIZE_DEFAULT_VERSION="v5.8.3"
KUSTOMIZE_SHA256_LINUX_AMD64="cb9e31198d3f63b44848bd0afc4c8efc56e6cfef9c93a4a39a211940e6decd61"
KUSTOMIZE_SHA256_LINUX_ARM64="9867b76482cfc6d25b546abc1d2b5a32bd137505aba640649b4b378f64f6d68f"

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
  local raw="${KUSTOMIZE_VERSION:-${KUSTOMIZE_DEFAULT_VERSION}}"
  raw="${raw#kustomize/}"
  case "${raw}" in
    v*) printf '%s\n' "${raw}" ;;
    *) printf 'v%s\n' "${raw}" ;;
  esac
}

is_sha256() {
  [[ "$1" =~ ^[0-9a-f]{64}$ ]]
}

# Prints the expected digest: KUSTOMIZE_SHA256, else the pinned digest for
# the default version, else the entry in the release's official checksums.txt.
expected_sha256() {
  local ver="$1" os="$2" arch="$3" asset="$4" sum_url="$5" want=""
  if [[ -n "${KUSTOMIZE_SHA256:-}" ]]; then
    want="${KUSTOMIZE_SHA256}"
  elif [[ "${ver}" == "${KUSTOMIZE_DEFAULT_VERSION}" && "${os}" == "linux" ]]; then
    case "${arch}" in
      amd64) want="${KUSTOMIZE_SHA256_LINUX_AMD64}" ;;
      arm64) want="${KUSTOMIZE_SHA256_LINUX_ARM64}" ;;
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
  local os arch ver asset url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  ver="$(resolve_version)"

  asset="kustomize_${ver}_${os}_${arch}.tar.gz"
  url="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2F${ver}/${asset}"
  sum_url="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2F${ver}/checksums.txt"
  bin_dir="${KUSTOMIZE_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL --connect-timeout 10 --max-time 300 "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    return 1
  }

  # Fail closed: an archive that cannot be checked is never installed.
  want="$(expected_sha256 "${ver}" "${os}" "${arch}" "${asset}" "${sum_url}")" || {
    log "no valid sha256 for ${asset}; refusing an unverified download (set KUSTOMIZE_SHA256)"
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
