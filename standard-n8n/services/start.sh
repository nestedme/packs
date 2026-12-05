#!/usr/bin/env bash
# Start n8n (editor UI + API + built-in MCP) and write the instance MCP token
# to runtime/mcp-headers.json so the agent can attach the n8n HTTP MCP server.
#
# Runs on every agent boot. Failures must not abort the agent.
set -uo pipefail

NESTED_HOME="${NESTED_HOME:-}"
if [[ -z "${NESTED_HOME}" && -d /nested && -w /nested ]]; then
  NESTED_HOME=/nested
fi
if [[ -z "${NESTED_HOME}" || ! -w "${NESTED_HOME}" ]]; then
  NESTED_HOME="${HOME:-/tmp}/.nested"
fi

N8N_HOST="${N8N_HOST:-127.0.0.1}"
# N8N_HOST only sets the host name n8n puts in its URLs. The listen address is
# N8N_LISTEN_ADDRESS, and n8n listens on every interface when it is unset.
N8N_LISTEN_ADDRESS="${N8N_LISTEN_ADDRESS:-127.0.0.1}"
N8N_PORT="${N8N_PORT:-5678}"
N8N_URL="http://${N8N_HOST}:${N8N_PORT}"
N8N_MCP_URL="${N8N_MCP_URL:-${N8N_URL}/mcp-server/http}"
N8N_USER_FOLDER="${N8N_USER_FOLDER:-${NESTED_HOME}/n8n}"
N8N_LOG="${N8N_LOG:-${N8N_USER_FOLDER}/n8n-server.log}"
N8N_PID_FILE="${N8N_PID_FILE:-${N8N_USER_FOLDER}/n8n.pid}"
N8N_MCP_HEADERS_FILE="${N8N_MCP_HEADERS_FILE:-runtime/mcp-headers.json}"

N8N_OWNER_EMAIL="${N8N_OWNER_EMAIL:-agent@nested.local}"
N8N_OWNER_FIRST_NAME="${N8N_OWNER_FIRST_NAME:-Nested}"
N8N_OWNER_LAST_NAME="${N8N_OWNER_LAST_NAME:-Agent}"

# Previous in-image sidecar used this key and password. Reuse them only when
# an existing database is already encrypted with them.
N8N_LEGACY_ENCRYPTION_KEY="nested-agent-n8n-encryption-key"
N8N_LEGACY_OWNER_PASSWORD="n8n-PASS1"

N8N_STARTING_MARKER="n8n is starting up"

# Private directory (mode 0700) for HTTP response bodies. Login and MCP key
# responses hold credentials, so they never go to a shared /tmp path.
N8N_TMP_DIR=""

n8n_tmp_init() {
  [[ -n "${N8N_TMP_DIR}" && -d "${N8N_TMP_DIR}" ]] && return 0
  N8N_TMP_DIR="$(mktemp -d)" || return 1
  chmod 700 "${N8N_TMP_DIR}" 2>/dev/null || true
  # shellcheck disable=SC2064
  trap "rm -rf '${N8N_TMP_DIR}'" EXIT
}

n8n_is_up() {
  curl -fsS --max-time 2 "${N8N_URL}/healthz" >/dev/null 2>&1
}

n8n_body_still_starting() {
  local body="${1:-}"
  [[ "${body}" == *"${N8N_STARTING_MARKER}"* ]]
}

n8n_body_is_json() {
  local body="${1:-}"
  body="$(printf '%s' "${body}" | sed -e 's/^[[:space:]]*//')"
  [[ "${body}" == \{* || "${body}" == \[* ]]
}

n8n_http_json() {
  local out_file="$1"
  shift
  curl -sS -o "${out_file}" -w '%{http_code}' --max-time 5 "$@" 2>/dev/null || echo "000"
}

n8n_rest_ready() {
  local code body
  code="$(n8n_http_json "${N8N_TMP_DIR}/n8n-rest-ready.json" \
    -X POST -H 'Content-Type: application/json' -d '{}' \
    "${N8N_URL}/rest/login")"
  body="$(cat "${N8N_TMP_DIR}/n8n-rest-ready.json" 2>/dev/null || true)"

  if n8n_body_still_starting "${body}"; then
    return 1
  fi

  case "${code}" in
    200|400|401)
      n8n_body_is_json "${body}" && return 0
      ;;
  esac
  return 1
}

n8n_wait_ready() {
  local i
  local attempts="${N8N_WAIT_ATTEMPTS:-180}"
  for ((i = 1; i <= attempts; i++)); do
    if n8n_is_up && n8n_rest_ready; then
      return 0
    fi
    sleep 1
  done
  echo "warning: n8n did not become ready at ${N8N_URL}" >&2
  return 1
}

n8n_read_secret_file() {
  local file="$1"
  if [[ -f "${file}" ]]; then
    tr -d '\n' < "${file}"
    return 0
  fi
  return 1
}

n8n_write_secret_file() {
  local file="$1"
  local value="$2"
  printf '%s' "${value}" > "${file}"
  chmod 600 "${file}" 2>/dev/null || true
}

n8n_ensure_encryption_key() {
  local file="${N8N_USER_FOLDER}/.encryption_key"
  if [[ -n "${N8N_ENCRYPTION_KEY:-}" ]]; then
    export N8N_ENCRYPTION_KEY
    return 0
  fi
  if N8N_ENCRYPTION_KEY="$(n8n_read_secret_file "${file}")"; then
    export N8N_ENCRYPTION_KEY
    return 0
  fi
  if [[ -e "${N8N_USER_FOLDER}/database.sqlite" ]]; then
    N8N_ENCRYPTION_KEY="${N8N_LEGACY_ENCRYPTION_KEY}"
  else
    N8N_ENCRYPTION_KEY="$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')"
  fi
  n8n_write_secret_file "${file}" "${N8N_ENCRYPTION_KEY}"
  export N8N_ENCRYPTION_KEY
}

n8n_ensure_owner_password() {
  local file="${N8N_USER_FOLDER}/.owner_password"
  if [[ -n "${N8N_OWNER_PASSWORD:-}" ]]; then
    export N8N_OWNER_PASSWORD
    return 0
  fi
  if N8N_OWNER_PASSWORD="$(n8n_read_secret_file "${file}")"; then
    export N8N_OWNER_PASSWORD
    return 0
  fi
  if [[ -e "${N8N_USER_FOLDER}/database.sqlite" ]]; then
    N8N_OWNER_PASSWORD="${N8N_LEGACY_OWNER_PASSWORD}"
  else
    # 128 random bits. The fixed "Nested1-" prefix meets n8n's password rule
    # (one upper-case letter and one digit) for every random value.
    N8N_OWNER_PASSWORD="Nested1-$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  fi
  n8n_write_secret_file "${file}" "${N8N_OWNER_PASSWORD}"
  export N8N_OWNER_PASSWORD
}

n8n_start_server() {
  if n8n_is_up; then
    return 0
  fi

  if ! command -v n8n >/dev/null 2>&1; then
    echo "warning: n8n not installed; skipping headless server" >&2
    return 1
  fi

  mkdir -p "${N8N_USER_FOLDER}"
  n8n_ensure_encryption_key
  n8n_ensure_owner_password

  export N8N_HOST N8N_PORT N8N_LISTEN_ADDRESS N8N_USER_FOLDER
  export N8N_DISABLE_UI="${N8N_DISABLE_UI:-false}"
  export N8N_MCP_MANAGED_BY_ENV="${N8N_MCP_MANAGED_BY_ENV:-true}"
  export N8N_MCP_ACCESS_ENABLED="${N8N_MCP_ACCESS_ENABLED:-true}"
  export N8N_SECURE_COOKIE="${N8N_SECURE_COOKIE:-false}"
  export N8N_DIAGNOSTICS_ENABLED="${N8N_DIAGNOSTICS_ENABLED:-false}"
  export N8N_PERSONALIZATION_ENABLED="${N8N_PERSONALIZATION_ENABLED:-false}"

  nohup n8n start >>"${N8N_LOG}" 2>&1 &
  echo $! >"${N8N_PID_FILE}"
}

n8n_write_mcp_headers() {
  local token="${1:-}"
  local dest="${N8N_MCP_HEADERS_FILE}"
  [[ -n "${token}" ]] || return 0
  mkdir -p "$(dirname "${dest}")" "${N8N_USER_FOLDER}"
  n8n_write_secret_file "${N8N_USER_FOLDER}/mcp-token" "${token}"
  if ! command -v jq >/dev/null 2>&1; then
    echo "warning: jq missing; n8n MCP headers not written" >&2
    return 0
  fi
  jq -n --arg token "${token}" '{n8n:{Authorization:("Bearer "+$token)}}' > "${dest}"
  chmod 600 "${dest}" 2>/dev/null || true
}

n8n_saved_token() {
  local token=""
  token="$(n8n_read_secret_file "${N8N_USER_FOLDER}/mcp-token" || true)"
  if [[ -n "${token}" && "${token}" != "null" && "${token}" != *'*'* ]]; then
    printf '%s' "${token}"
    return 0
  fi
  return 1
}

n8n_extract_mcp_token() {
  local key_json="${1:-}"
  local token
  if ! n8n_body_is_json "${key_json}" || n8n_body_still_starting "${key_json}"; then
    return 1
  fi
  token="$(printf '%s' "${key_json}" | jq -r '.data.apiKey // .apiKey // empty' 2>/dev/null || true)"
  if [[ -z "${token}" || "${token}" == "null" || "${token}" == *'*'* ]]; then
    return 1
  fi
  printf '%s' "${token}"
}

n8n_bootstrap_mcp_token() {
  local token
  if ! n8n_is_up; then
    return 0
  fi

  if token="$(n8n_saved_token)"; then
    n8n_write_mcp_headers "${token}"
    return 0
  fi

  if ! command -v curl >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
    echo "warning: curl/jq required to bootstrap n8n MCP token" >&2
    return 0
  fi

  n8n_ensure_owner_password

  local cookie_jar
  cookie_jar="$(mktemp)"
  # shellcheck disable=SC2064
  trap "rm -f '${cookie_jar}'" RETURN

  local setup_code login_code setup_body login_body auth_ok
  local key_json key_code
  setup_code="000"
  login_code="000"
  auth_ok=0

  for _ in {1..30}; do
    auth_ok=0
    setup_code="$(n8n_http_json "${N8N_TMP_DIR}/n8n-owner-setup.json" \
      -c "${cookie_jar}" -b "${cookie_jar}" \
      -H 'Content-Type: application/json' \
      -X POST "${N8N_URL}/rest/owner/setup" \
      -d "$(jq -n \
        --arg email "${N8N_OWNER_EMAIL}" \
        --arg firstName "${N8N_OWNER_FIRST_NAME}" \
        --arg lastName "${N8N_OWNER_LAST_NAME}" \
        --arg password "${N8N_OWNER_PASSWORD}" \
        '{email:$email,firstName:$firstName,lastName:$lastName,password:$password}')")"
    setup_body="$(cat "${N8N_TMP_DIR}/n8n-owner-setup.json" 2>/dev/null || true)"

    if [[ "${setup_code}" == "200" ]] && n8n_body_is_json "${setup_body}" && ! n8n_body_still_starting "${setup_body}"; then
      auth_ok=1
    else
      login_code="$(n8n_http_json "${N8N_TMP_DIR}/n8n-login.json" \
        -c "${cookie_jar}" -b "${cookie_jar}" \
        -H 'Content-Type: application/json' \
        -X POST "${N8N_URL}/rest/login" \
        -d "$(jq -n \
          --arg emailOrLdapLoginId "${N8N_OWNER_EMAIL}" \
          --arg password "${N8N_OWNER_PASSWORD}" \
          '{emailOrLdapLoginId:$emailOrLdapLoginId,password:$password}')")"
      login_body="$(cat "${N8N_TMP_DIR}/n8n-login.json" 2>/dev/null || true)"
      if [[ "${login_code}" == "200" ]] && n8n_body_is_json "${login_body}" && ! n8n_body_still_starting "${login_body}"; then
        auth_ok=1
      fi
    fi

    if [[ "${auth_ok}" != "1" ]]; then
      sleep 2
      continue
    fi

    token=""
    key_code="$(n8n_http_json "${N8N_TMP_DIR}/n8n-mcp-key.json" \
      -b "${cookie_jar}" -X POST "${N8N_URL}/rest/mcp/api-key/rotate")"
    key_json="$(cat "${N8N_TMP_DIR}/n8n-mcp-key.json" 2>/dev/null || true)"
    if [[ "${key_code}" == "200" ]]; then
      token="$(n8n_extract_mcp_token "${key_json}" || true)"
    fi
    if [[ -z "${token}" ]]; then
      key_code="$(n8n_http_json "${N8N_TMP_DIR}/n8n-mcp-key.json" \
        -b "${cookie_jar}" "${N8N_URL}/rest/mcp/api-key")"
      key_json="$(cat "${N8N_TMP_DIR}/n8n-mcp-key.json" 2>/dev/null || true)"
      token="$(n8n_extract_mcp_token "${key_json}" || true)"
    fi
    if [[ -z "${token}" ]]; then
      sleep 2
      continue
    fi

    n8n_write_mcp_headers "${token}"
    return 0
  done

  echo "warning: n8n MCP token was not written (owner/setup=${setup_code} login=${login_code})" >&2
  return 0
}

start_n8n() {
  n8n_tmp_init || {
    echo "warning: cannot create a private temp directory; n8n not started" >&2
    return 1
  }
  # Missing binary must not poll readiness (that wait is minutes).
  if n8n_start_server; then
    n8n_wait_ready || true
    n8n_bootstrap_mcp_token || true
  fi
}

unit_main() {
  local failures=0
  pass() { echo "PASS: $1"; }
  fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

  local tmp bin out saved_path dir new_path
  tmp="$(mktemp -d)"
  bin="${tmp}/bin"
  mkdir -p "${bin}" "${tmp}/nested"

  cat >"${bin}/curl" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
  chmod +x "${bin}/curl"

  saved_path="${PATH}"
  new_path="${bin}"
  IFS=':'
  for dir in ${saved_path}; do
    unset IFS
    if [[ -n "${dir}" && ! -x "${dir}/n8n" ]]; then
      new_path="${new_path}:${dir}"
    fi
  done
  unset IFS

  PATH="${new_path}"
  NESTED_HOME="${tmp}/nested"
  N8N_USER_FOLDER="${NESTED_HOME}/n8n"
  N8N_LOG="${N8N_USER_FOLDER}/n8n-server.log"
  N8N_PID_FILE="${N8N_USER_FOLDER}/n8n.pid"
  N8N_MCP_HEADERS_FILE="${tmp}/runtime/mcp-headers.json"
  N8N_WAIT_ATTEMPTS=2
  export PATH NESTED_HOME N8N_USER_FOLDER N8N_LOG N8N_PID_FILE
  export N8N_MCP_HEADERS_FILE N8N_WAIT_ATTEMPTS

  if command -v n8n >/dev/null 2>&1; then
    fail "host n8n leaked onto PATH"
  else
    pass "n8n absent from PATH"
  fi

  out="$(start_n8n 2>&1 || true)"
  if printf '%s' "${out}" | grep -q 'n8n not installed'; then
    pass "missing n8n prints skip warning"
  else
    fail "missing n8n prints skip warning"
    printf '%s\n' "${out}" | sed 's/^/    /' >&2
  fi
  if printf '%s' "${out}" | grep -q 'did not become ready'; then
    fail "missing n8n must not wait for readiness"
    printf '%s\n' "${out}" | sed 's/^/    /' >&2
  else
    pass "missing n8n does not wait for readiness"
  fi

  cat >"${bin}/n8n" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\${N8N_LISTEN_ADDRESS:-unset}" >"${tmp}/n8n-listen"
exit 0
EOF
  chmod +x "${bin}/n8n"
  N8N_WAIT_ATTEMPTS=1
  export N8N_WAIT_ATTEMPTS
  out="$(start_n8n 2>&1 || true)"
  if printf '%s' "${out}" | grep -q 'did not become ready'; then
    pass "installed n8n still waits for readiness"
  else
    fail "installed n8n still waits for readiness"
    printf '%s\n' "${out}" | sed 's/^/    /' >&2
  fi
  if [[ "$(cat "${tmp}/n8n-listen" 2>/dev/null)" == "127.0.0.1" ]]; then
    pass "n8n listens on loopback by default"
  else
    fail "n8n listens on loopback by default (got $(cat "${tmp}/n8n-listen" 2>/dev/null || echo none))"
  fi
  if grep -Eq '^Nested1-[0-9a-f]{32}$' "${N8N_USER_FOLDER}/.owner_password" 2>/dev/null; then
    pass "new owner password has 128 random bits"
  else
    fail "new owner password has 128 random bits"
  fi
  if [[ "$(stat -c '%a' "${N8N_USER_FOLDER}/.owner_password" 2>/dev/null)" == "600" ]]; then
    pass "owner password file is mode 600"
  else
    fail "owner password file is mode 600"
  fi

  PATH="${saved_path}"
  export PATH
  rm -rf "${tmp}"

  if [[ ${failures} -gt 0 ]]; then
    echo "n8n-server unit FAILED — ${failures} check(s)" >&2
    exit 1
  fi
  echo "n8n-server unit PASSED"
}

if [[ "${1:-}" == "unit" ]]; then
  unit_main
  exit $?
fi

start_n8n
