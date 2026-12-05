#!/bin/bash
# Bootstrap the Go toolchain (pinned). Declared in PACK.yaml setup:; run at
# agent boot (not during pack verify).
set -euo pipefail

# Match Nested backend / go-modern (override only when debugging).
GO_VERSION="${GO_VERSION:-1.27.0}"
GO_INSTALL_PREFIX="${GO_INSTALL_PREFIX:-${HOME}/.local}"
# go.dev/dl/*.sha256 returns an HTML page (golang/go#41894). The real
# tarball and checksum live on dl.google.com/go. Some clusters reset or stall
# that large transfer; GO_DIST_FALLBACKS are mirrors of the same official
# bytes (checksum still pinned). Set GO_DIST_FALLBACKS empty to disable them.
GO_DIST_BASE="${GO_DIST_BASE:-https://dl.google.com/go}"
GO_DIST_FALLBACKS="${GO_DIST_FALLBACKS-https://mirrors.aliyun.com/golang}"

log() {
  printf '%s\n' "install-go: $*"
}

die() {
  printf '%s\n' "install-go: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

go_bin_dir() {
  printf '%s\n' "${GO_INSTALL_PREFIX}/go/bin"
}

gopath_bin_dir() {
  printf '%s\n' "${GOPATH:-${HOME}/go}/bin"
}

ensure_path() {
  local dir
  for dir in "$(go_bin_dir)" "$(gopath_bin_dir)"; do
    case ":${PATH}:" in
      *":${dir}:"*) ;;
      *) PATH="${dir}:${PATH}" ;;
    esac
  done
  export PATH
}

ensure_path_profile() {
  local goroot="${GO_INSTALL_PREFIX}/go"
  local gopath="${HOME}/go"
  local marker='# nested standard-builder: go PATH'
  local profile
  local block

  block="$(
    cat <<EOF
export GOROOT="${goroot}"
export GOPATH="${gopath}"
export PATH="\$GOROOT/bin:\$GOPATH/bin:\$PATH"
EOF
  )"

  for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
      continue
    fi
    {
      printf '\n%s\n%s\n' "${marker}" "${block}"
    } >>"${profile}"
  done
}

# Official SHA-256 for the pinned toolchain (go.dev/dl). Used when the
# remote .sha256 is missing or is HTML.
pinned_sha256() {
  case "$1" in
    go1.27.0.linux-amd64.tar.gz)
      printf '%s\n' "675c26c449cbb18fc24b74650de1eabbae6e16f64326fd85a283fb3b58280685"
      ;;
    go1.27.0.linux-arm64.tar.gz)
      printf '%s\n' "51798d2c42d0e1c6ed7fd9f48728b4193abac9e8aad6dbac2fe96a81f5909bda"
      ;;
    go1.27.0.darwin-amd64.tar.gz)
      printf '%s\n' "d3314e25496e4381d71a5c51d2907e7af655d199f6780b549f015bd85fef4986"
      ;;
    go1.27.0.darwin-arm64.tar.gz)
      printf '%s\n' "90493b3bbd5e10f91d12153198bf1994fd756399b4fec93b49b0c6e2acdeeb3e"
      ;;
    *)
      return 1
      ;;
  esac
}

is_sha256() {
  [[ "$1" =~ ^[0-9a-fA-F]{64}$ ]]
}

# Prefer a pinned digest, then a 64-hex remote checksum. HTML from go.dev/dl
# must never be treated as the expected hash (that crash-looped agent pods).
resolve_sha256() {
  local asset="$1"
  local sum_url="$2"
  local want fetched

  want="$(pinned_sha256 "${asset}" 2>/dev/null || true)"
  if is_sha256 "${want}"; then
    printf '%s\n' "${want}"
    return 0
  fi

  fetched="$(curl -fsSL --connect-timeout 10 --max-time 60 "${sum_url}" 2>/dev/null | awk '{print $1}' || true)"
  if is_sha256 "${fetched}"; then
    printf '%s\n' "${fetched}"
    return 0
  fi

  return 1
}

# Official base first, then mirrors. Empty GO_DIST_FALLBACKS disables mirrors.
dist_bases() {
  printf '%s\n' "${GO_DIST_BASE}"

  local rest="${GO_DIST_FALLBACKS}"
  local base
  # Intentional split on whitespace so callers can pass several bases.
  # shellcheck disable=SC2086
  for base in ${rest}; do
    printf '%s\n' "${base}"
  done
}

# Drop a transfer that sits under 10KB/s for 20s. A blackholed dl.google.com
# connection otherwise burns the setup timeout before a mirror can run.
download_url() {
  local url="$1"
  local dest="$2"
  local attempt size

  rm -f "${dest}"
  for attempt in 1 2 3; do
    if curl -fsSL \
      --connect-timeout 10 \
      --max-time 60 \
      --speed-limit 10240 \
      --speed-time 20 \
      -C - \
      -o "${dest}" \
      "${url}"; then
      return 0
    fi
    size=0
    if [[ -f "${dest}" ]]; then
      size="$(wc -c < "${dest}" | tr -d '[:space:]')"
    fi
    log "download attempt ${attempt} failed: ${url} (${size} bytes)"
    # A zero-byte stall will not resume. Leave this host and try the next base.
    if [[ "${size}" -eq 0 ]]; then
      return 1
    fi
    if [[ "${attempt}" -lt 3 ]]; then
      sleep $((attempt * 2))
    fi
  done
  return 1
}

verify_download() {
  local file="$1"
  local asset="$2"
  local sum_url="$3"
  local want got

  # Fail closed: an archive that cannot be checked is never installed.
  if ! want="$(resolve_sha256 "${asset}" "${sum_url}")"; then
    log "no valid sha256 for ${asset}; refusing an unverified download"
    return 1
  fi

  if command -v sha256sum >/dev/null 2>&1; then
    got="$(sha256sum "${file}" | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    got="$(shasum -a 256 "${file}" | awk '{print $1}')"
  else
    log "sha256sum and shasum are missing; refusing an unverified download"
    return 1
  fi

  [[ "${got}" == "${want}" ]] || {
    log "sha256 mismatch for ${asset} (want ${want}, got ${got})"
    return 1
  }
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

  printf '%s-%s\n' "${os}" "${arch}"
}

installed_version() {
  local out
  if ! command -v go >/dev/null 2>&1; then
    return 1
  fi
  out="$(go version 2>/dev/null || true)"
  # "go version go1.27.0 darwin/arm64"
  printf '%s\n' "${out}" | sed -n 's/^go version go\([^ ]*\).*/\1/p'
}

install_from_release() {
  local plat asset tmpdir dest base url sum_url downloaded

  plat="$(detect_platform)" || return 1
  asset="go${GO_VERSION}.${plat}.tar.gz"
  dest="${GO_INSTALL_PREFIX}/go"

  tmpdir="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${tmpdir}'" RETURN

  downloaded=""
  while IFS= read -r base; do
    [[ -n "${base}" ]] || continue
    url="${base%/}/${asset}"
    # The checksum always comes from the official base, never from a mirror,
    # so a mirror cannot supply both the archive and its expected digest.
    sum_url="${GO_DIST_BASE%/}/${asset}.sha256"
    log "downloading ${asset} from ${base}"
    if ! download_url "${url}" "${tmpdir}/${asset}"; then
      log "download failed: ${url}"
      rm -f "${tmpdir}/${asset}"
      continue
    fi
    if ! verify_download "${tmpdir}/${asset}" "${asset}" "${sum_url}"; then
      log "checksum failed: ${url}"
      rm -f "${tmpdir}/${asset}"
      continue
    fi
    downloaded="${url}"
    break
  done < <(dist_bases)

  [[ -n "${downloaded}" ]] || {
    log "download failed for ${asset}"
    return 1
  }

  mkdir -p "${GO_INSTALL_PREFIX}"
  rm -rf "${dest}"
  tar -xzf "${tmpdir}/${asset}" -C "${GO_INSTALL_PREFIX}" || {
    log "extract failed: ${asset}"
    return 1
  }
  [[ -x "${dest}/bin/go" ]] || {
    log "go binary missing after extract: ${dest}/bin/go"
    return 1
  }

  mkdir -p "$(gopath_bin_dir)"
  ensure_path
}

if [[ "${1:-}" == "--self-test" ]]; then
  html='<!DOCTYPE html><html>'
  is_sha256 "${html}" && die "html must not parse as sha256"
  is_sha256 "" && die "empty must not parse as sha256"
  is_sha256 "675c26c449cbb18fc24b74650de1eabbae6e16f64326fd85a283fb3b58280685" || die "valid digest rejected"
  got="$(pinned_sha256 go1.27.0.linux-amd64.tar.gz)"
  [[ "${got}" == "675c26c449cbb18fc24b74650de1eabbae6e16f64326fd85a283fb3b58280685" ]] || die "pinned linux-amd64 digest"

  GO_DIST_BASE="https://dl.example/go"
  GO_DIST_FALLBACKS="https://mirrors.example/golang https://mirrors.example/other"
  bases=()
  while IFS= read -r line; do
    bases+=("${line}")
  done < <(dist_bases)
  [[ "${bases[0]}" == "https://dl.example/go" ]] || die "primary dist base"
  [[ "${bases[1]}" == "https://mirrors.example/golang" ]] || die "first fallback dist base"
  [[ "${bases[2]}" == "https://mirrors.example/other" ]] || die "second fallback dist base"
  GO_DIST_FALLBACKS=""
  bases=()
  while IFS= read -r line; do
    bases+=("${line}")
  done < <(dist_bases)
  [[ "${#bases[@]}" == 1 ]] || die "empty fallbacks must disable mirrors"
  log "self-test ok"
  exit 0
fi

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd tar
require_cmd uname
export GOPATH="${GOPATH:-${HOME}/go}"
ensure_path
ensure_path_profile

have="$(installed_version || true)"
if [[ "${have}" == "${GO_VERSION}" ]]; then
  log "go ${GO_VERSION} already installed ($(command -v go))"
else
  if [[ -n "${have}" ]]; then
    log "go ${have} installed; installing pinned ${GO_VERSION}"
  else
    log "installing Go ${GO_VERSION}"
  fi
  install_from_release || die "failed to install Go ${GO_VERSION} from ${GO_DIST_BASE}"
  ensure_path
  command -v go >/dev/null 2>&1 || die "Go install finished but go is not on PATH"
  have="$(installed_version || true)"
  [[ "${have}" == "${GO_VERSION}" ]] || die "Go install finished but version is ${have:-unknown} (want ${GO_VERSION})"
fi

log "done (go=$(command -v go) version=$(go version 2>/dev/null))"
