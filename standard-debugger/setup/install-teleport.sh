#!/bin/bash
# Bootstrap the Teleport client tools (tsh, tbot, tctl).
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
#
# The client major version must not be newer than the Teleport cluster major
# version. The default is the pinned release below, verified against pinned
# SHA-256 digests. Set TELEPORT_VERSION (for example "16.4.0") to match an
# older cluster: an override is verified against the official .sha256 file on
# cdn.teleport.dev (or TELEPORT_SHA256), and the install fails without one.
set -euo pipefail

TELEPORT_INSTALL_PREFIX="${TELEPORT_INSTALL_PREFIX:-${HOME}/.local}"
TELEPORT_CDN="https://cdn.teleport.dev"
TELEPORT_DEFAULT_VERSION="18.11.10"
TELEPORT_SHA256_LINUX_AMD64="1cc1c33cf0cb9ed9c215e595b5319fc6f4cb3d60e3f018e2154134c29826745c"
TELEPORT_SHA256_LINUX_ARM64="5dd318a2ebbbb7ffff0d2ba665e5fd7d04c00faacd3b382a3ffc66e1b5e4b437"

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
  local version="${TELEPORT_VERSION:-${TELEPORT_DEFAULT_VERSION}}"
  printf '%s\n' "${version#v}"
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

# Prints the expected digest: TELEPORT_SHA256, else the pinned digest for the
# default version, else the official .sha256 file next to the archive.
expected_sha256() {
  local version="$1" arch="$2" sum_url="$3" want=""
  if [[ -n "${TELEPORT_SHA256:-}" ]]; then
    want="${TELEPORT_SHA256}"
  elif [[ "${version}" == "${TELEPORT_DEFAULT_VERSION}" ]]; then
    case "${arch}" in
      amd64) want="${TELEPORT_SHA256_LINUX_AMD64}" ;;
      arm64) want="${TELEPORT_SHA256_LINUX_ARM64}" ;;
    esac
  else
    want="$(curl -fsSL --connect-timeout 10 --max-time 60 "${sum_url}" 2>/dev/null | cut -d' ' -f1 || true)"
  fi
  is_sha256 "${want}" || return 1
  printf '%s\n' "${want}"
}

install_from_release() {
  local os arch version asset url tmpdir bin_dir

  read -r os arch <<<"$(detect_platform)" || return 1

  if [[ "${os}" == "darwin" ]]; then
    # Teleport ships macOS as .pkg; prefer Homebrew there.
    return 1
  fi

  version="$(resolve_version)"

  # Teleport publishes the client binaries as teleport-v<version>-<os>-<arch>-bin.tar.gz.
  asset="teleport-v${version}-${os}-${arch}-bin.tar.gz"
  url="${TELEPORT_CDN}/${asset}"
  bin_dir="${TELEPORT_INSTALL_PREFIX}/bin"

  log "downloading ${asset}"
  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  curl -fsSL --connect-timeout 10 --max-time 900 "${url}" -o "${tmpdir}/${asset}" || {
    log "download failed: ${url}"
    log "hint: set TELEPORT_VERSION to the server major (tsh must not be newer than the cluster)"
    return 1
  }

  # Fail closed: an archive that cannot be checked is never installed.
  want="$(expected_sha256 "${version}" "${arch}" "${url}.sha256")" || {
    log "no valid sha256 for ${asset}; refusing an unverified download (set TELEPORT_SHA256)"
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
  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" teleport/tsh teleport/tbot teleport/tctl || {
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
