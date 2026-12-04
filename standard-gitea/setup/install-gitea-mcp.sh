#!/bin/bash
# Install the official gitea/gitea-mcp server, pinned and checksum-verified.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

GITEA_MCP_VERSION="${GITEA_MCP_VERSION:-1.13.0}"
GITEA_MCP_SHA256_AMD64="${GITEA_MCP_SHA256_AMD64:-23383ad6adbb7a8a6a848ac736c07de19417d26311c3581160b356db01b3366d}"
GITEA_MCP_SHA256_ARM64="${GITEA_MCP_SHA256_ARM64:-b12335dbf1590e3f306a376789de192d37e9ae7729c28272081764d0dca87b07}"
GITEA_MCP_PREFIX="${GITEA_MCP_PREFIX:-${HOME}/.local}"
GITEA_MCP_RELEASES="${GITEA_MCP_RELEASES:-https://gitea.com/gitea/gitea-mcp/releases/download}"

log() {
  printf '%s\n' "install-gitea-mcp: $*"
}

die() {
  printf '%s\n' "install-gitea-mcp: error: $*" >&2
  exit 1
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

ensure_path_profile() {
  local line="export PATH=\"${GITEA_MCP_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-gitea: gitea-mcp PATH'
  local profile

  for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
      continue
    fi
    printf '\n%s\n%s\n' "${marker}" "${line}" >>"${profile}"
  done
}

main() {
  local arch asset want bin_dir lib_dir stamp tmp got

  [[ "$(uname -s)" == "Linux" ]] || die "unsupported OS: $(uname -s)"

  case "$(uname -m)" in
    x86_64|amd64) asset="gitea-mcp_Linux_x86_64.tar.gz"; want="${GITEA_MCP_SHA256_AMD64}" ;;
    aarch64|arm64) asset="gitea-mcp_Linux_arm64.tar.gz"; want="${GITEA_MCP_SHA256_ARM64}" ;;
    *) die "unsupported architecture: $(uname -m)" ;;
  esac

  [[ -n "${want}" ]] || die "no SHA-256 pinned for ${asset}"

  bin_dir="${GITEA_MCP_PREFIX}/bin"
  lib_dir="${GITEA_MCP_PREFIX}/lib/gitea-mcp"
  stamp="${lib_dir}/VERSION"

  if [[ -x "${bin_dir}/gitea-mcp" && -f "${stamp}" && "$(cat "${stamp}")" == "${GITEA_MCP_VERSION}" ]]; then
    log "gitea-mcp ${GITEA_MCP_VERSION} already installed"
    ensure_path_profile
    return 0
  fi

  tmp="$(mktemp -d)"
  trap 'rm -rf "${tmp}"' EXIT

  log "downloading ${asset} (v${GITEA_MCP_VERSION})"
  curl -fsSL "${GITEA_MCP_RELEASES}/v${GITEA_MCP_VERSION}/${asset}" -o "${tmp}/${asset}" ||
    die "download failed: ${asset}"

  got="$(file_sha256 "${tmp}/${asset}")" || die "sha256 tool missing; refusing unverified ${asset}"
  [[ "${got}" == "${want}" ]] || die "sha256 mismatch for ${asset} (want ${want}, got ${got})"

  tar -xzf "${tmp}/${asset}" -C "${tmp}" gitea-mcp || die "archive has no gitea-mcp binary"

  mkdir -p "${bin_dir}" "${lib_dir}"
  install -m 0755 "${tmp}/gitea-mcp" "${bin_dir}/gitea-mcp.partial"
  mv "${bin_dir}/gitea-mcp.partial" "${bin_dir}/gitea-mcp"
  printf '%s\n' "${GITEA_MCP_VERSION}" >"${stamp}"
  ensure_path_profile

  log "installed gitea-mcp ${GITEA_MCP_VERSION} at ${bin_dir}/gitea-mcp"
}

main "$@"
