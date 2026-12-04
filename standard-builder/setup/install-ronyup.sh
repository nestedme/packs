#!/bin/bash
# Install the pinned ronyup CLI on PATH for the runtime `ronyup mcp` server.
set -euo pipefail

RONYUP_VERSION="0.6.12"
RONYUP_INSTALL_PREFIX="${RONYUP_INSTALL_PREFIX:-${HOME}/.local}"
MAX_DOWNLOAD_BYTES=268435456

log() {
  printf '%s\n' "install-ronyup: $*"
}

die() {
  printf '%s\n' "install-ronyup: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

shell_quote() {
  local value="$1"
  value="${value//\'/\'\\\'\'}"
  printf "'%s'" "${value}"
}

has_exact_version() {
  local executable="$1" expected="$2" output token
  local -a tokens
  output="$("${executable}" --version 2>&1)" || return 1
  read -r -a tokens <<<"${output}"
  for token in "${tokens[@]}"; do
    [[ "${token#v}" == "${expected}" ]] && return 0
  done
  return 1
}

ensure_path() {
  local bin_dir="${RONYUP_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line
  printf -v line 'export PATH=%s:"${PATH}"' "$(shell_quote "${RONYUP_INSTALL_PREFIX}/bin")"
  local marker='# nested standard-builder: ronyup PATH'
  local profile

  for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
      continue
    fi
    printf '\n%s\n%s\n' "${marker}" "${line}" >>"${profile}"
  done
}

detect_arch() {
  local os arch
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"
  [[ "${os}" == "linux" ]] || die "unsupported OS: ${os}"
  case "${arch}" in
    x86_64|amd64) printf 'amd64\n' ;;
    aarch64|arm64) printf 'arm64\n' ;;
    *) die "unsupported architecture: ${arch}" ;;
  esac
}

download() {
  local url="$1" dest="$2" size
  curl -fL --silent --show-error \
    --connect-timeout 10 \
    --max-time 300 \
    --max-filesize "${MAX_DOWNLOAD_BYTES}" \
    "${url}" -o "${dest}" || die "download failed: ${url}"
  size="$(stat -c %s "${dest}")"
  (( size <= MAX_DOWNLOAD_BYTES )) || die "download exceeds 256 MiB: ${url}"
}

verify_sha256() {
  local file="$1" expected="$2" actual
  actual="$(sha256sum "${file}")"
  actual="${actual%% *}"
  [[ "${actual}" == "${expected}" ]] || die "checksum mismatch for ${file}"
}

link_on_path() {
  local src="$1"
  [[ "${RONYUP_NO_SYSTEM_LINK:-}" == "1" ]] && return 0
  if [[ -w /usr/local/bin ]]; then
    ln -sfn "${src}" /usr/local/bin/ronyup
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    sudo ln -sfn "${src}" /usr/local/bin/ronyup
  fi
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd tar
require_cmd uname
require_cmd sha256sum
require_cmd stat
arch="$(detect_arch)"
ensure_path

managed_ronyup="${RONYUP_INSTALL_PREFIX}/bin/ronyup"
if [[ -x "${managed_ronyup}" ]] && has_exact_version "${managed_ronyup}" "${RONYUP_VERSION}"; then
  log "ronyup ${RONYUP_VERSION} already installed (${managed_ronyup})"
else
  case "${arch}" in
    amd64) expected_sha256="6fec5e30024417b02edf82c8153b89a54141531425ac4f76e782590753bfea83" ;;
    arm64) expected_sha256="abfde3712e67a5d70824046dd295feebadc6285ebc010c2f398b75c3ccca5091" ;;
  esac
  asset="ronyup_${RONYUP_VERSION}_linux_${arch}.tar.gz"
  url="https://github.com/clubpay/ronykit/releases/download/ronyup/v${RONYUP_VERSION}/${asset}"
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "${tmpdir}"' EXIT

  log "downloading ${asset}"
  download "${url}" "${tmpdir}/${asset}"
  verify_sha256 "${tmpdir}/${asset}" "${expected_sha256}"
  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" || die "extract failed: ${asset}"
  [[ -f "${tmpdir}/ronyup" ]] || die "ronyup binary missing from archive"
  mkdir -p "${RONYUP_INSTALL_PREFIX}/bin"
  install -m 0755 "${tmpdir}/ronyup" "${managed_ronyup}"
  hash -r
fi

ensure_path
ensure_path_profile
[[ -x "${managed_ronyup}" ]] || die "managed ronyup binary is not executable"
has_exact_version "${managed_ronyup}" "${RONYUP_VERSION}" || die "ronyup version is not ${RONYUP_VERSION}"
link_on_path "${managed_ronyup}"
log "done (ronyup=${managed_ronyup} version=${RONYUP_VERSION})"
