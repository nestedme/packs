#!/bin/bash
# Install the Nested X (mcp-x) and LinkedIn (mcp-linkedin) MCP servers from
# nestedme/mcp (pinned commit, checksum-verified) into ~/.local/bin.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

SOCIAL_MCP_REF="${SOCIAL_MCP_REF:-e248f80619b583ba6f32f64a1679cc5784bd8d9d}"
SOCIAL_MCP_SHA256="${SOCIAL_MCP_SHA256:-a13227166980c7a749c1b903c7816f4075b262c9f3603ac2e86b576bb6d28ded}"
SOCIAL_MCP_ARCHIVE_URL="${SOCIAL_MCP_ARCHIVE_URL:-https://github.com/nestedme/mcp/archive/${SOCIAL_MCP_REF}.tar.gz}"
SOCIAL_MCP_PREFIX="${SOCIAL_MCP_PREFIX:-${HOME}/.local}"

BUN_VERSION="${BUN_VERSION:-1.4.5}"
BUN_SHA256_AMD64="${BUN_SHA256_AMD64:-94559b3b528995a49452f9f2404cec74f2efd7d06e0a000a8cd214b02c3666eb}"
BUN_SHA256_ARM64="${BUN_SHA256_ARM64:-18656a3bf0ea5641f5796ae4213b75255579a70a0fded2f337933785568cdf84}"

log() {
  printf '%s\n' "install-social-mcp: $*"
}

die() {
  printf '%s\n' "install-social-mcp: error: $*" >&2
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
  local line="export PATH=\"${SOCIAL_MCP_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-social: social MCP PATH'
  local profile

  for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
      continue
    fi
    printf '\n%s\n%s\n' "${marker}" "${line}" >>"${profile}"
  done
}

find_or_install_bun() {
  local bin_dir="${SOCIAL_MCP_PREFIX}/bin"
  if command -v bun >/dev/null 2>&1; then
    command -v bun
    return 0
  fi
  if [[ -x "${HOME}/.bun/bin/bun" ]]; then
    printf '%s\n' "${HOME}/.bun/bin/bun"
    return 0
  fi
  if [[ -x "${bin_dir}/bun" ]]; then
    printf '%s\n' "${bin_dir}/bun"
    return 0
  fi

  local asset want url tmp got
  case "$(uname -m)" in
    x86_64|amd64) asset="bun-linux-x64.zip"; want="${BUN_SHA256_AMD64}" ;;
    aarch64|arm64) asset="bun-linux-aarch64.zip"; want="${BUN_SHA256_ARM64}" ;;
    *) die "unsupported architecture for Bun: $(uname -m)" ;;
  esac

  command -v unzip >/dev/null 2>&1 || die "bun is missing and unzip is not installed"

  tmp="$(mktemp -d)"
  url="https://github.com/oven-sh/bun/releases/download/bun-v${BUN_VERSION}/${asset}"
  log "downloading Bun ${BUN_VERSION} (${asset})" >&2
  if ! curl -fsSL "${url}" -o "${tmp}/${asset}"; then
    rm -rf "${tmp}"
    die "failed to download ${asset}"
  fi

  if ! got="$(file_sha256 "${tmp}/${asset}")"; then
    rm -rf "${tmp}"
    die "sha256 tool missing; refusing unverified ${asset}"
  fi
  if [[ "${got}" != "${want}" ]]; then
    rm -rf "${tmp}"
    die "sha256 mismatch for ${asset} (want ${want}, got ${got})"
  fi

  if ! unzip -q "${tmp}/${asset}" -d "${tmp}/out"; then
    rm -rf "${tmp}"
    die "failed to extract ${asset}"
  fi
  local bun_extracted
  bun_extracted="$(find "${tmp}/out" -type f -name bun | head -n 1)"
  if [[ -z "${bun_extracted}" ]]; then
    rm -rf "${tmp}"
    die "bun binary not found in ${asset}"
  fi

  mkdir -p "${bin_dir}"
  install -m 0755 "${bun_extracted}" "${bin_dir}/bun.partial"
  mv "${bin_dir}/bun.partial" "${bin_dir}/bun"
  rm -rf "${tmp}"
  printf '%s\n' "${bin_dir}/bun"
}

write_wrapper() {
  local target="$1"
  local bun_bin="$2"
  local entrypoint="$3"

  cat >"${target}.partial" <<EOF
#!/bin/sh
set -eu
exec "${bun_bin}" "${entrypoint}" "\$@"
EOF
  chmod 0755 "${target}.partial"
  mv "${target}.partial" "${target}"
}

main() {
  [[ "$(uname -s)" == "Linux" ]] || die "unsupported OS: $(uname -s)"

  local bin_dir lib_dir app_dir stamp tmp got extracted bun_bin
  bin_dir="${SOCIAL_MCP_PREFIX}/bin"
  lib_dir="${SOCIAL_MCP_PREFIX}/lib/nestedme-mcp"
  app_dir="${lib_dir}/src"
  stamp="${lib_dir}/VERSION"

  if [[ -x "${bin_dir}/mcp-x" && -x "${bin_dir}/mcp-linkedin" && -f "${stamp}" && "$(cat "${stamp}")" == "${SOCIAL_MCP_REF}" ]]; then
    log "mcp-x and mcp-linkedin (${SOCIAL_MCP_REF:0:12}) already installed"
    ensure_path_profile
    return 0
  fi

  bun_bin="$(find_or_install_bun)"
  log "using bun at ${bun_bin}"

  TMP_WORK_DIR="$(mktemp -d)"
  trap 'rm -rf "${TMP_WORK_DIR:-}"' EXIT

  log "downloading nestedme/mcp (${SOCIAL_MCP_REF:0:12})"
  curl -fsSL "${SOCIAL_MCP_ARCHIVE_URL}" -o "${TMP_WORK_DIR}/mcp.tar.gz" ||
    die "download failed: ${SOCIAL_MCP_ARCHIVE_URL}"

  got="$(file_sha256 "${TMP_WORK_DIR}/mcp.tar.gz")" || die "sha256 tool missing; refusing unverified archive"
  [[ "${got}" == "${SOCIAL_MCP_SHA256}" ]] ||
    die "sha256 mismatch for nestedme/mcp archive (want ${SOCIAL_MCP_SHA256}, got ${got})"

  mkdir -p "${TMP_WORK_DIR}/extract"
  tar -xzf "${TMP_WORK_DIR}/mcp.tar.gz" -C "${TMP_WORK_DIR}/extract" || die "failed to extract nestedme/mcp archive"
  extracted="$(find "${TMP_WORK_DIR}/extract" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
  [[ -n "${extracted}" ]] || die "extracted archive directory not found"

  mkdir -p "${bin_dir}" "${lib_dir}"
  rm -rf "${app_dir}.next"
  mv "${extracted}" "${app_dir}.next"

  log "installing dependencies and building MCP servers"
  (
    cd "${app_dir}.next"
    "${bun_bin}" install --frozen-lockfile >/dev/null
    "${bun_bin}" run build >/dev/null
  )

  rm -rf "${app_dir}"
  mv "${app_dir}.next" "${app_dir}"

  write_wrapper "${bin_dir}/mcp-x" "${bun_bin}" "${app_dir}/servers/x/dist/index.js"
  write_wrapper "${bin_dir}/mcp-linkedin" "${bun_bin}" "${app_dir}/servers/linkedin/dist/index.js"
  printf '%s\n' "${SOCIAL_MCP_REF}" >"${stamp}"
  ensure_path_profile

  log "installed mcp-x and mcp-linkedin (${SOCIAL_MCP_REF:0:12}) in ${bin_dir}"
}

main "$@"
