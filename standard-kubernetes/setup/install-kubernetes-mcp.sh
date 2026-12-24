#!/bin/bash
# Install containers/kubernetes-mcp-server and a stdio wrapper.
# The wrapper writes ~/.config/kubernetes-mcp-server/config.toml on each start
# so read-only mode and toolsets follow the process environment.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUBERNETES_MCP_PREFIX="${KUBERNETES_MCP_PREFIX:-${HOME}/.local}"
KUBERNETES_MCP_REPO_URL="https://github.com/containers/kubernetes-mcp-server"
KUBERNETES_MCP_API_URL="https://api.github.com/repos/containers/kubernetes-mcp-server"
# Pinned release. Override KUBERNETES_MCP_VERSION only when needed: the default
# version uses the SHA-256 digests below and needs no GitHub API call; an
# override must pass the digest GitHub publishes for the release asset (or
# KUBERNETES_MCP_SHA256), else the install fails.
KUBERNETES_MCP_DEFAULT_VERSION="v0.1.3"
KUBERNETES_MCP_SHA256_LINUX_AMD64="363e43a7d865ad2d487f88a827b7d37cdd5b56b4ca6fd86affcd0e231a4104a6"
KUBERNETES_MCP_SHA256_LINUX_ARM64="262d3f3d7800b88574b6be30c1cb4663f81481fa12bd41e02c10d43a66069d3e"

log() {
  printf '%s\n' "install-kubernetes-mcp: $*"
}

die() {
  printf '%s\n' "install-kubernetes-mcp: error: $*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

ensure_path() {
  local bin_dir="${KUBERNETES_MCP_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

ensure_path_profile() {
  local line="export PATH=\"${KUBERNETES_MCP_PREFIX}/bin:\$PATH\""
  local marker='# nested standard-kubernetes: kubernetes-mcp PATH'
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

resolve_tag() {
  local raw="${KUBERNETES_MCP_VERSION:-${KUBERNETES_MCP_DEFAULT_VERSION}}"
  case "${raw}" in
    v*) printf '%s\n' "${raw}" ;;
    *) printf 'v%s\n' "${raw}" ;;
  esac
}

release_json() {
  local tag="$1"
  curl -fsSL --connect-timeout 10 --max-time 60 -H "Accept: application/vnd.github+json" \
    "${KUBERNETES_MCP_API_URL}/releases/tags/${tag}"
}

is_sha256() {
  [[ "$1" =~ ^[0-9a-f]{64}$ ]]
}

# Prints download URL on line 1 and sha256 digest (without the sha256: prefix) on line 2.
extract_asset() {
  local json="$1" asset="$2"
  jq -r --arg asset "${asset}" '
    .assets[]
    | select(.name == $asset)
    | .browser_download_url,
      ((.digest // "") | sub("^sha256:"; ""))
  ' <<<"${json}"
}

install_binary() {
  local os arch tag asset lib_dir bin_path stamp url digest got json

  read -r os arch <<<"$(detect_platform)" || return 1
  tag="$(resolve_tag)"

  asset="kubernetes-mcp-server-${os}-${arch}"
  lib_dir="${KUBERNETES_MCP_PREFIX}/lib/kubernetes-mcp-server"
  bin_path="${lib_dir}/kubernetes-mcp-server"
  stamp="${lib_dir}/VERSION"

  if [[ -x "${bin_path}" && -f "${stamp}" && "$(cat "${stamp}")" == "${tag}" ]]; then
    log "kubernetes-mcp-server ${tag} already installed"
    return 0
  fi

  url="${KUBERNETES_MCP_REPO_URL}/releases/download/${tag}/${asset}"
  digest=""
  if [[ -n "${KUBERNETES_MCP_SHA256:-}" ]]; then
    digest="${KUBERNETES_MCP_SHA256}"
  elif [[ "${tag}" == "${KUBERNETES_MCP_DEFAULT_VERSION}" && "${os}" == "linux" ]]; then
    case "${arch}" in
      amd64) digest="${KUBERNETES_MCP_SHA256_LINUX_AMD64}" ;;
      arm64) digest="${KUBERNETES_MCP_SHA256_LINUX_ARM64}" ;;
    esac
  fi
  if [[ -z "${digest}" ]]; then
    json="$(release_json "${tag}")" || {
      log "failed to read GitHub release ${tag}"
      return 1
    }
    {
      read -r url
      read -r digest || true
    } < <(extract_asset "${json}" "${asset}") || {
      log "release ${tag} has no asset ${asset}"
      return 1
    }
  fi
  # Fail closed: a binary that cannot be checked is never installed.
  is_sha256 "${digest}" || {
    log "no valid sha256 for ${asset} ${tag}; refusing an unverified download (set KUBERNETES_MCP_SHA256)"
    return 1
  }

  log "downloading ${asset} (${tag})"
  mkdir -p "${lib_dir}"
  curl -fsSL --connect-timeout 10 --max-time 300 "${url}" -o "${bin_path}.partial" || {
    log "download failed: ${url}"
    rm -f "${bin_path}.partial"
    return 1
  }

  got="$(file_sha256 "${bin_path}.partial")" || {
    log "sha256 tool missing; refusing unverified ${asset}"
    rm -f "${bin_path}.partial"
    return 1
  }
  [[ "${got}" == "${digest}" ]] || {
    log "sha256 mismatch for ${asset} (want ${digest}, got ${got})"
    rm -f "${bin_path}.partial"
    return 1
  }

  chmod 0755 "${bin_path}.partial"
  mv "${bin_path}.partial" "${bin_path}"
  printf '%s\n' "${tag}" >"${stamp}"
}

write_wrapper() {
  local wrapper="${KUBERNETES_MCP_PREFIX}/bin/kubernetes-mcp-server"
  local lib_bin="${KUBERNETES_MCP_PREFIX}/lib/kubernetes-mcp-server/kubernetes-mcp-server"
  local template

  mkdir -p "${KUBERNETES_MCP_PREFIX}/bin"
  template="$(cat <<'EOF'
#!/bin/bash
# stdio launcher for kubernetes-mcp-server. Rewritten by install-kubernetes-mcp.sh.
set -euo pipefail

bin="__BIN__"
config_dir="${HOME}/.config/kubernetes-mcp-server"
config="${config_dir}/config.toml"

die() {
  printf '%s\n' "kubernetes-mcp-server: error: $*" >&2
  exit 1
}

is_true() {
  local value
  value="$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')"
  case "${value}" in
    1|true|yes) return 0 ;;
    *) return 1 ;;
  esac
}

toml_bool() {
  if is_true "$1"; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}

toolsets_toml() {
  local raw="$1" part
  local -a parts=() items=()
  local IFS=','
  read -ra parts <<<"${raw}"
  for part in "${parts[@]}"; do
    part="${part#"${part%%[![:space:]]*}"}"
    part="${part%"${part##*[![:space:]]}"}"
    [[ -n "${part}" ]] || continue
    [[ "${part}" =~ ^[A-Za-z0-9_./-]+$ ]] || die "invalid KUBERNETES_MCP_TOOLSETS entry: ${part}"
    items+=("\"${part}\"")
  done
  ((${#items[@]} > 0)) || die "KUBERNETES_MCP_TOOLSETS is empty"
  local joined="" item
  for item in "${items[@]}"; do
    if [[ -n "${joined}" ]]; then
      joined+=", "
    fi
    joined+="${item}"
  done
  printf '[%s]\n' "${joined}"
}

[[ -x "${bin}" ]] || die "binary missing: ${bin}"
mkdir -p "${config_dir}"

read_only="$(toml_bool "${KUBERNETES_MCP_READ_ONLY:-}")"
disable_destructive="$(toml_bool "${KUBERNETES_MCP_DISABLE_DESTRUCTIVE:-}")"
toolsets="$(toolsets_toml "${KUBERNETES_MCP_TOOLSETS:-core,config,helm}")"

cat >"${config}" <<TOML
log_file = "stderr"
list_output = "yaml"
read_only = ${read_only}
disable_destructive = ${disable_destructive}
toolsets = ${toolsets}
TOML

helper="__KUBECONFIG_HELPER__"
[[ -f "${helper}" ]] || die "kubeconfig helper missing: ${helper}"
# shellcheck disable=SC1090
source "${helper}"
prepare_kubeconfig

# In a pod, the server takes the in-cluster address before KUBECONFIG. An agent
# often cannot reach that address, and then the server never answers.
if [[ -n "${KUBECONFIG:-}" ]]; then
  unset KUBERNETES_SERVICE_HOST KUBERNETES_SERVICE_PORT
fi

exec "${bin}" --config "${config}" "$@"
EOF
)"
  template="${template//__BIN__/${lib_bin}}"
  template="${template//__KUBECONFIG_HELPER__/${HOME}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh}"
  printf '%s\n' "${template}" >"${wrapper}"
  chmod 0755 "${wrapper}"
  [[ -x "${lib_bin}" ]] || die "binary missing after install: ${lib_bin}"
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
require_cmd curl
require_cmd uname
# install-jq.sh puts jq in ~/.local/bin, which may not be on the agent's PATH
# yet. Each setup script starts from the agent environment, so add the
# directory before the check.
ensure_path
require_cmd jq
ensure_path_profile
install_binary
write_wrapper
ensure_path

log "done (wrapper=${KUBERNETES_MCP_PREFIX}/bin/kubernetes-mcp-server version=$(cat "${KUBERNETES_MCP_PREFIX}/lib/kubernetes-mcp-server/VERSION"))"
