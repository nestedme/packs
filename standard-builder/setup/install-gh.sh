#!/bin/bash
# Install the pinned, checksum-verified GitHub CLI release.
set -euo pipefail

GH_VERSION="2.103.3"
GH_INSTALL_PREFIX="${GH_INSTALL_PREFIX:-${HOME}/.local}"
MAX_DOWNLOAD_BYTES=268435456

log() {
  printf '%s\n' "install-gh: $*"
}

die() {
  printf '%s\n' "install-gh: error: $*" >&2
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

ensure_path() {
  local bin_dir="${GH_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line
  printf -v line 'export PATH=%s:"${PATH}"' "$(shell_quote "${GH_INSTALL_PREFIX}/bin")"
  local marker='# nested first-party: gh PATH'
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
  [[ "${GH_NO_SYSTEM_LINK:-}" == "1" ]] && return 0
  if [[ -w /usr/local/bin ]]; then
    ln -sfn "${src}" /usr/local/bin/gh
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    sudo ln -sfn "${src}" /usr/local/bin/gh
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

if command -v gh >/dev/null 2>&1 && gh --version 2>/dev/null | head -n 1 | grep -Fq "gh version ${GH_VERSION} "; then
  log "gh ${GH_VERSION} already installed ($(command -v gh))"
else
  case "${arch}" in
    amd64) expected_sha256="4c806978ffce1cec70853302a56d70ac6da4f19bae7adca4e1a8ab00633dd91d" ;;
    arm64) expected_sha256="ee32df2323c8847f5fac6cb6b4b69ca75828e9329a8f22f677021f7b3306ce63" ;;
  esac
  asset="gh_${GH_VERSION}_linux_${arch}.tar.gz"
  url="https://github.com/cli/cli/releases/download/v${GH_VERSION}/${asset}"
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "${tmpdir}"' EXIT

  log "downloading ${asset}"
  download "${url}" "${tmpdir}/${asset}"
  verify_sha256 "${tmpdir}/${asset}" "${expected_sha256}"
  tar -xzf "${tmpdir}/${asset}" -C "${tmpdir}" || die "extract failed: ${asset}"
  extracted="${tmpdir}/gh_${GH_VERSION}_linux_${arch}/bin/gh"
  [[ -f "${extracted}" ]] || die "gh binary missing from archive"
  mkdir -p "${GH_INSTALL_PREFIX}/bin"
  install -m 0755 "${extracted}" "${GH_INSTALL_PREFIX}/bin/gh"
  hash -r
fi

ensure_path
ensure_path_profile
command -v gh >/dev/null 2>&1 || die "gh is not on PATH"
gh --version 2>/dev/null | head -n 1 | grep -Fq "gh version ${GH_VERSION} " || die "gh version is not ${GH_VERSION}"
link_on_path "$(command -v gh)"
log "done (gh=$(command -v gh) version=${GH_VERSION})"
