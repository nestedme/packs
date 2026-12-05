#!/bin/bash
# Bootstrap the Kubernetes CLI (kubectl) for the standard-kubernetes pack.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUBECTL_INSTALL_PREFIX="${KUBECTL_INSTALL_PREFIX:-${HOME}/.local}"
# Pinned release. Override KUBECTL_VERSION only when needed: the default
# version uses the SHA-256 digests below; an override must pass the official
# dl.k8s.io digest (or KUBECTL_SHA256), else the install fails.
KUBECTL_DEFAULT_VERSION="v1.37.3"
KUBECTL_SHA256_LINUX_AMD64="9a1b55af2795b25dd288dbef62387db9b5530087ab918d28c6ad067f2e3cb07c"
KUBECTL_SHA256_LINUX_ARM64="da160b41491cc5c5e575d78bb665810fb900f70fad666d834094b24ec56d304f"
# Signed apt repository used only when the release download fails.
KUBECTL_APT_MINOR="v1.37"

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
  local version="${KUBECTL_VERSION:-${KUBECTL_DEFAULT_VERSION}}"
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

# Prints the expected digest: KUBECTL_SHA256, else the pinned digest for the
# default version, else the official dl.k8s.io digest.
expected_sha256() {
  local version="$1" os="$2" arch="$3" sum_url="$4" want=""
  if [[ -n "${KUBECTL_SHA256:-}" ]]; then
    want="${KUBECTL_SHA256}"
  elif [[ "${version}" == "${KUBECTL_DEFAULT_VERSION}" && "${os}" == "linux" ]]; then
    case "${arch}" in
      amd64) want="${KUBECTL_SHA256_LINUX_AMD64}" ;;
      arm64) want="${KUBECTL_SHA256_LINUX_ARM64}" ;;
    esac
  fi
  if [[ -z "${want}" ]]; then
    want="$(curl -fsSL --connect-timeout 10 --max-time 60 "${sum_url}" 2>/dev/null | cut -d' ' -f1 || true)"
  fi
  is_sha256 "${want}" || return 1
  printf '%s\n' "${want}"
}

install_from_release() {
  local os arch version url sum_url tmpdir bin_dir want got

  read -r os arch <<<"$(detect_platform)" || return 1
  version="$(resolve_version)"

  url="https://dl.k8s.io/release/${version}/bin/${os}/${arch}/kubectl"
  sum_url="${url}.sha256"
  bin_dir="${KUBECTL_INSTALL_PREFIX}/bin"

  log "downloading kubectl ${version} (${os}/${arch})"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL --connect-timeout 10 --max-time 300 "${url}" -o "${tmpdir}/kubectl" || {
    log "download failed: ${url}"
    return 1
  }

  # Fail closed: a binary that cannot be checked is never installed.
  want="$(expected_sha256 "${version}" "${os}" "${arch}" "${sum_url}")" || {
    log "no valid sha256 for kubectl ${version}; refusing an unverified download (set KUBECTL_SHA256)"
    return 1
  }
  got="$(file_sha256 "${tmpdir}/kubectl")" || {
    log "sha256sum and shasum are missing; refusing an unverified download"
    return 1
  }
  [[ "${got}" == "${want}" ]] || {
    log "sha256 mismatch for kubectl (want ${want}, got ${got})"
    return 1
  }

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
  curl -fsSL "https://pkgs.k8s.io/core:/stable:/${KUBECTL_APT_MINOR}/deb/Release.key" |
    sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg --yes
  printf 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/%s/deb/ /\n' "${KUBECTL_APT_MINOR}" |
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
