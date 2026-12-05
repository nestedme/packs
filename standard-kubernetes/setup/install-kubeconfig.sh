#!/bin/bash
# KUBECONFIG may be a file path or the kubeconfig text. kubectl, helm,
# kustomize, and kubernetes-mcp-server only open a path. Wrappers on
# ~/.local/bin save the text to ~/.kube/config and exec the real binary
# with that path. A path is left unchanged.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

KUBECONFIG_BIN_DIR="${HOME}/.local/bin"
KUBECONFIG_LIB_DIR="${HOME}/.local/lib/standard-kubernetes"
KUBECONFIG_HELPER="${KUBECONFIG_LIB_DIR}/prepare-kubeconfig.sh"
KUBECONFIG_WRAPPER_MARK="nested standard-kubernetes: kubeconfig wrapper"

log() {
  printf '%s\n' "install-kubeconfig: $*"
}

die() {
  printf '%s\n' "install-kubeconfig: error: $*" >&2
  exit 1
}

kubeconfig_die() {
  printf '%s\n' "kubeconfig: error: $*" >&2
  exit 1
}

kubeconfig_is_path_segment() {
  local part="$1"

  [[ -z "${part}" ]] && return 0
  case "${part}" in
    *$'\n'*|*' '*|*$'\t'*) return 1 ;;
  esac
  case "${part}" in
    /*|./*|../*|~|~/*|.|..) return 0 ;;
  esac
  [[ "${part}" =~ ^[A-Za-z0-9._@/+-]+$ ]] || return 1
  if [[ "${part}" == */* ]]; then
    [[ "${part}" == *"+"* || "${part}" == *"="* ]] && return 1
    ((${#part} <= 128)) || return 1
    return 0
  fi
  [[ "${part}" == *"+"* || "${part}" == *"/"* || "${part}" == *"="* ]] && return 1
  ((${#part} <= 64)) || return 1
  return 0
}

kubeconfig_is_path_list() {
  local value="$1" part
  local -a parts=()

  [[ "${value}" == *$'\n'* ]] && return 1
  case "${value}" in
    "{"*|apiVersion:*) return 1 ;;
  esac

  IFS=':' read -ra parts <<<"${value}"
  ((${#parts[@]} > 0)) || return 1
  for part in "${parts[@]}"; do
    kubeconfig_is_path_segment "${part}" || return 1
  done
}

kubeconfig_looks_like() {
  local body="$1"

  [[ "${body}" == *"apiVersion:"* && "${body}" == *"clusters:"* ]] && return 0
  [[ "${body}" == *"\"apiVersion\""* && "${body}" == *"\"clusters\""* ]] && return 0
  return 1
}

# A kubeconfig pasted into a single-line field loses its breaks (spaces replace
# them). That text still contains apiVersion: and clusters:, but kubectl
# rejects it with "yaml: mapping values are not allowed in this context".
# JSON and base64 stay valid on one line.
kubeconfig_is_flattened_yaml() {
  local body="$1"

  [[ "${body}" == *$'\n'* ]] && return 1
  [[ "${body}" == "{"* ]] && return 1
  [[ "${body}" == *"apiVersion:"* && "${body}" == *"clusters:"* ]]
}

kubeconfig_b64decode() {
  local raw="$1" out

  if out="$(printf '%s' "${raw}" | base64 -d 2>/dev/null)"; then
    [[ -n "${out}" ]] || return 1
    printf '%s' "${out}"
    return 0
  fi
  if out="$(printf '%s' "${raw}" | base64 -D 2>/dev/null)"; then
    [[ -n "${out}" ]] || return 1
    printf '%s' "${out}"
    return 0
  fi
  return 1
}

kubeconfig_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s\n' "$1" | sha256sum | cut -d' ' -f1
  elif command -v shasum >/dev/null 2>&1; then
    printf '%s\n' "$1" | shasum -a 256 | cut -d' ' -f1
  else
    return 1
  fi
}

# Writes the kubeconfig text to ~/.kube/config only when the text differs from
# the text this helper wrote last time (recorded as a SHA-256 stamp). Without
# the stamp check every kubectl call would replace the file, and changes such
# as `kubectl config use-context` would be lost on the next call.
kubeconfig_write() {
  local body="$1" dir dest stamp tmp digest=""

  [[ -n "${HOME:-}" ]] || kubeconfig_die "HOME is not set"
  dir="${HOME}/.kube"
  dest="${dir}/config"
  stamp="${dir}/.nested-kubeconfig.sha256"
  mkdir -p "${dir}"
  chmod 700 "${dir}"
  if digest="$(kubeconfig_sha256 "${body}")" && [[ -n "${digest}" && -f "${dest}" && -f "${stamp}" ]] &&
    [[ "$(cat "${stamp}" 2>/dev/null)" == "${digest}" ]]; then
    export KUBECONFIG="${dest}"
    return 0
  fi
  tmp="$(mktemp "${dir}/config.XXXXXX")"
  if ! printf '%s\n' "${body}" >"${tmp}"; then
    rm -f "${tmp}"
    kubeconfig_die "failed to write kubeconfig"
  fi
  chmod 600 "${tmp}"
  mv "${tmp}" "${dest}"
  if [[ -n "${digest}" ]]; then
    printf '%s\n' "${digest}" >"${stamp}" 2>/dev/null || true
  else
    rm -f "${stamp}"
  fi
  export KUBECONFIG="${dest}"
}

prepare_kubeconfig() {
  local value body decoded

  value="${KUBECONFIG:-}"
  value="${value//$'\r'/}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  if [[ -z "${value}" ]]; then
    unset KUBECONFIG
    return 0
  fi
  if kubeconfig_is_path_list "${value}"; then
    export KUBECONFIG="${value}"
    return 0
  fi

  body="${value}"
  if ! kubeconfig_looks_like "${body}"; then
    if ! decoded="$(kubeconfig_b64decode "${value}")"; then
      kubeconfig_die "KUBECONFIG is not a file path or a kubeconfig"
    fi
    if ! kubeconfig_looks_like "${decoded}"; then
      kubeconfig_die "KUBECONFIG is not a file path or a kubeconfig"
    fi
    body="${decoded}"
  fi
  if kubeconfig_is_flattened_yaml "${body}"; then
    kubeconfig_die "KUBECONFIG is YAML with no line breaks. Save the kubeconfig as multiple lines; a single-line paste is not valid YAML."
  fi
  kubeconfig_write "${body}"
}

is_wrapper() {
  local line

  [[ -f "$1" ]] || return 1
  line="$(head -n 5 "$1" || true)"
  [[ "${line}" == *"${KUBECONFIG_WRAPPER_MARK}"* ]]
}

ensure_path_profile() {
  local line="export PATH=\"${KUBECONFIG_BIN_DIR}:\$PATH\""
  local marker='# nested standard-kubernetes: kubeconfig PATH'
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

write_helper() {
  mkdir -p "${KUBECONFIG_LIB_DIR}"
  {
    printf '%s\n' '#!/bin/bash'
    printf '%s\n' '# nested standard-kubernetes: prepare kubeconfig'
    declare -f kubeconfig_die
    declare -f kubeconfig_is_path_segment
    declare -f kubeconfig_is_path_list
    declare -f kubeconfig_looks_like
    declare -f kubeconfig_is_flattened_yaml
    declare -f kubeconfig_b64decode
    declare -f kubeconfig_sha256
    declare -f kubeconfig_write
    declare -f prepare_kubeconfig
  } >"${KUBECONFIG_HELPER}"
  chmod 644 "${KUBECONFIG_HELPER}"
}

resolve_real() {
  local name="$1" wrapper lib dir candidate

  wrapper="${KUBECONFIG_BIN_DIR}/${name}"
  lib="${KUBECONFIG_LIB_DIR}/${name}"
  if [[ -f "${lib}" && -x "${lib}" ]] && ! is_wrapper "${lib}"; then
    printf '%s\n' "${lib}"
    return 0
  fi
  if [[ -e "${wrapper}" ]] && ! is_wrapper "${wrapper}"; then
    mkdir -p "${KUBECONFIG_LIB_DIR}"
    mv "${wrapper}" "${lib}"
    printf '%s\n' "${lib}"
    return 0
  fi

  local IFS=':'
  for dir in ${PATH}; do
    [[ -n "${dir}" ]] || continue
    candidate="${dir}/${name}"
    [[ "${candidate}" == "${wrapper}" || "${candidate}" == "${lib}" ]] && continue
    [[ -f "${candidate}" && -x "${candidate}" ]] || continue
    if is_wrapper "${candidate}"; then
      continue
    fi
    printf '%s\n' "${candidate}"
    return 0
  done
  return 1
}

write_wrapper() {
  local name="$1" real="$2" wrapper quoted

  wrapper="${KUBECONFIG_BIN_DIR}/${name}"
  quoted="$(printf '%q' "${real}")"
  mkdir -p "${KUBECONFIG_BIN_DIR}"
  cat >"${wrapper}" <<EOF
#!/bin/bash
# ${KUBECONFIG_WRAPPER_MARK}
set -euo pipefail
# shellcheck disable=SC1090
source "${KUBECONFIG_HELPER}"
prepare_kubeconfig
exec ${quoted} "\$@"
EOF
  chmod 755 "${wrapper}"
  bash -n "${wrapper}"
}

install_wrappers() {
  local name real

  [[ -n "${HOME:-}" ]] || die "HOME is not set"
  command -v bash >/dev/null 2>&1 || die "required command not found: bash"
  write_helper
  bash -n "${KUBECONFIG_HELPER}"
  ensure_path_profile
  for name in kubectl helm kustomize; do
    real="$(resolve_real "${name}")" || die "required command not found: ${name}"
    write_wrapper "${name}" "${real}"
    log "wrapper ${KUBECONFIG_BIN_DIR}/${name} -> ${real}"
  done
}

self_test() {
  local root home fake yaml b64 out mode

  root="$(mktemp -d)"
  # shellcheck disable=SC2064
  trap "rm -rf '${root}'" RETURN
  home="${root}/home"
  fake="${root}/fake"
  mkdir -p "${home}" "${fake}"
  yaml=$'apiVersion: v1\nkind: Config\nclusters:\n- name: c\n  cluster:\n    server: https://127.0.0.1\n'
  b64="$(printf '%s' "${yaml}" | base64 | tr -d '\n')"

  for name in kubectl helm kustomize; do
    cat >"${fake}/${name}" <<'EOF'
#!/bin/bash
printf '%s\n' "$KUBECONFIG"
printf '%s\n' "$1"
EOF
    chmod 755 "${fake}/${name}"
  done

  env HOME="${home}" PATH="${fake}:${PATH}" bash "$0"

  [[ -f "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh" ]]
  [[ -x "${home}/.local/bin/kubectl" ]]
  head -n 5 "${home}/.local/bin/kubectl" | grep -q "${KUBECONFIG_WRAPPER_MARK}"

  (
    # shellcheck disable=SC1090
    source "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh"
    HOME="${home}"
    unset KUBECONFIG
    prepare_kubeconfig
    [[ -z "${KUBECONFIG:-}" ]]
    [[ ! -e "${home}/.kube/config" ]]
  )

  (
    # shellcheck disable=SC1090
    source "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh"
    HOME="${home}"
    KUBECONFIG="/tmp/no-such-kubeconfig"
    prepare_kubeconfig
    [[ "${KUBECONFIG}" == "/tmp/no-such-kubeconfig" ]]
    [[ ! -e "${home}/.kube/config" ]]
  )

  (
    # shellcheck disable=SC1090
    source "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh"
    HOME="${home}"
    KUBECONFIG="/tmp/a:/tmp/b"
    prepare_kubeconfig
    [[ "${KUBECONFIG}" == "/tmp/a:/tmp/b" ]]
  )

  (
    # shellcheck disable=SC1090
    source "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh"
    HOME="${home}"
    KUBECONFIG="myconfig"
    prepare_kubeconfig
    [[ "${KUBECONFIG}" == "myconfig" ]]
  )

  (
    # shellcheck disable=SC1090
    source "${home}/.local/lib/standard-kubernetes/prepare-kubeconfig.sh"
    HOME="${home}"
    KUBECONFIG='{"apiVersion":"v1","kind":"Config","clusters":[{"name":"c","cluster":{"server":"https://127.0.0.1"}}]}'
    prepare_kubeconfig
    [[ "${KUBECONFIG}" == "${home}/.kube/config" ]]
    grep -q '"clusters"' "${home}/.kube/config"
  )

  out="$(HOME="${home}" KUBECONFIG="${yaml}" "${home}/.local/bin/kubectl" get)"
  [[ "${out}" == "${home}/.kube/config"$'\n'"get" ]]
  mode="$(stat -c '%a' "${home}/.kube/config" 2>/dev/null || stat -f '%OLp' "${home}/.kube/config")"
  [[ "${mode}" == "600" ]]
  mode="$(stat -c '%a' "${home}/.kube" 2>/dev/null || stat -f '%OLp' "${home}/.kube")"
  [[ "${mode}" == "700" ]]
  grep -q 'clusters:' "${home}/.kube/config"

  # Same text again: the file is not replaced, so local edits (for example
  # `kubectl config use-context`) survive the next call.
  printf '%s\n' '# edited by kubectl config use-context' >>"${home}/.kube/config"
  out="$(HOME="${home}" KUBECONFIG="${yaml}" "${home}/.local/bin/kubectl" get)"
  [[ "${out}" == "${home}/.kube/config"$'\n'"get" ]]
  grep -q 'edited by kubectl config use-context' "${home}/.kube/config"

  # Different text: the file is replaced.
  out="$(HOME="${home}" KUBECONFIG="${yaml}"$'current-context: c\n' "${home}/.local/bin/kubectl" get)"
  [[ "${out}" == "${home}/.kube/config"$'\n'"get" ]]
  if grep -q 'edited by kubectl config use-context' "${home}/.kube/config"; then
    die "changed KUBECONFIG text did not replace the file"
  fi
  grep -q 'current-context: c' "${home}/.kube/config"

  rm -f "${home}/.kube/config"
  out="$(HOME="${home}" KUBECONFIG="${b64}" "${home}/.local/bin/helm" list)"
  [[ "${out}" == "${home}/.kube/config"$'\n'"list" ]]
  grep -q 'server: https://127.0.0.1' "${home}/.kube/config"

  printf 'original\n' >"${home}/.kube/config"
  if HOME="${home}" KUBECONFIG="this is not a kubeconfig" "${home}/.local/bin/kustomize" build >/dev/null 2>&1; then
    die "garbage KUBECONFIG was accepted"
  fi
  [[ "$(cat "${home}/.kube/config")" == "original" ]]

  if HOME="${home}" KUBECONFIG="apiVersion: v1 kind: Config clusters: - name: c cluster: server: https://127.0.0.1" "${home}/.local/bin/kubectl" get >/dev/null 2>&1; then
    die "flattened YAML KUBECONFIG was accepted"
  fi
  [[ "$(cat "${home}/.kube/config")" == "original" ]]

  env HOME="${home}" PATH="${fake}:${PATH}" bash "$0"
  out="$(HOME="${home}" KUBECONFIG="/tmp/keep-path" "${home}/.local/bin/kubectl" version)"
  [[ "${out}" == "/tmp/keep-path"$'\n'"version" ]]

  wrapped="$(printf '%s\n%s\n' "${b64:0:40}" "${b64:40}")"
  out="$(HOME="${home}" KUBECONFIG="${wrapped}" "${home}/.local/bin/helm" list)"
  [[ "${out}" == "${home}/.kube/config"$'\n'"list" ]]

  cp "${fake}/kubectl" "${home}/.local/bin/kubectl"
  env HOME="${home}" PATH="${home}/.local/bin:${fake}:${PATH}" bash "$0"
  grep -q "${home}/.local/lib/standard-kubernetes/kubectl" "${home}/.local/bin/kubectl"
  [[ -x "${home}/.local/lib/standard-kubernetes/kubectl" ]]
  out="$(HOME="${home}" KUBECONFIG="/tmp/moved-bin" "${home}/.local/bin/kubectl" version)"
  [[ "${out}" == "/tmp/moved-bin"$'\n'"version" ]]

  log "self-test ok"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  case "${1:-}" in
    --self-test) self_test ;;
    "") install_wrappers ;;
    *) die "unknown argument: $1" ;;
  esac
fi
