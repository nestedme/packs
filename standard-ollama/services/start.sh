#!/usr/bin/env bash
# Start Ollama on loopback and ensure the default model is present.
# Runs on every agent boot. Failures must not abort the agent.
set -uo pipefail

NESTED_HOME="${NESTED_HOME:-}"
if [[ -z "${NESTED_HOME}" && -d /nested && -w /nested ]]; then
  NESTED_HOME=/nested
fi
if [[ -z "${NESTED_HOME}" || ! -w "${NESTED_HOME}" ]]; then
  NESTED_HOME="${HOME:-/tmp}/.nested"
fi

OLLAMA_DIR="${OLLAMA_DIR:-${NESTED_HOME}/ollama}"
OLLAMA_MODELS="${OLLAMA_MODELS:-${OLLAMA_DIR}/models}"
OLLAMA_HOST="${OLLAMA_HOST:-127.0.0.1:11434}"
# No colon: an OLLAMA_MODEL that is set but empty skips the pull. Only an
# unset variable falls back to the small default model.
OLLAMA_MODEL="${OLLAMA_MODEL-smollm2:135m}"
OLLAMA_LOG="${OLLAMA_LOG:-${OLLAMA_DIR}/ollama-server.log}"
OLLAMA_PULL_LOG="${OLLAMA_PULL_LOG:-${OLLAMA_DIR}/ollama-pull.log}"
OLLAMA_PID_FILE="${OLLAMA_PID_FILE:-${OLLAMA_DIR}/ollama.pid}"
OLLAMA_URL="http://${OLLAMA_HOST}"

ollama_is_up() {
  curl -fsS --max-time 2 "${OLLAMA_URL}/api/tags" >/dev/null 2>&1
}

ollama_wait_ready() {
  local attempts="${OLLAMA_WAIT_ATTEMPTS:-60}"
  local i
  for ((i = 1; i <= attempts; i++)); do
    if ollama_is_up; then
      return 0
    fi
    sleep 1
  done
  echo "warning: ollama did not become ready at ${OLLAMA_URL}" >&2
  return 1
}

start_ollama() {
  if ! command -v ollama >/dev/null 2>&1; then
    echo "warning: ollama not installed; skipping local LLM server" >&2
    return 0
  fi

  mkdir -p "${OLLAMA_DIR}" "${OLLAMA_MODELS}"
  export OLLAMA_HOST OLLAMA_MODELS

  if ! ollama_is_up; then
    nohup ollama serve >>"${OLLAMA_LOG}" 2>&1 </dev/null &
    echo $! >"${OLLAMA_PID_FILE}"
    ollama_wait_ready || true
  fi

  if [[ -z "${OLLAMA_MODEL}" ]] || ! ollama_is_up; then
    return 0
  fi
  if ollama show "${OLLAMA_MODEL}" >/dev/null 2>&1; then
    return 0
  fi
  # Pull in the background: services run one after another under a timeout,
  # and a large model can take many minutes. Output goes to a log file, not
  # to this script's output, so the service runner does not wait for it.
  echo "pulling ollama model ${OLLAMA_MODEL} in the background (log: ${OLLAMA_PULL_LOG})"
  nohup ollama pull "${OLLAMA_MODEL}" >>"${OLLAMA_PULL_LOG}" 2>&1 </dev/null &
  return 0
}

unit_main() {
  local failures=0 tmp bin out i
  pass() { echo "PASS: $1"; }
  fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

  tmp="$(mktemp -d)"
  bin="${tmp}/bin"
  mkdir -p "${bin}"
  # Ollama is "up"; `show` reports a missing model; `pull` records its model.
  cat >"${bin}/curl" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  cat >"${bin}/ollama" <<EOF
#!/usr/bin/env bash
case "\$1" in
  show) exit 1 ;;
  pull) sleep 1; printf '%s\n' "\$2" >>"${tmp}/pulled" ;;
esac
exit 0
EOF
  chmod +x "${bin}/curl" "${bin}/ollama"
  PATH="${bin}:${PATH}"
  OLLAMA_DIR="${tmp}/ollama"
  OLLAMA_MODELS="${OLLAMA_DIR}/models"
  OLLAMA_LOG="${OLLAMA_DIR}/ollama-server.log"
  OLLAMA_PULL_LOG="${OLLAMA_DIR}/ollama-pull.log"
  OLLAMA_PID_FILE="${OLLAMA_DIR}/ollama.pid"

  OLLAMA_MODEL=""
  start_ollama >/dev/null 2>&1
  sleep 2
  if [[ -e "${tmp}/pulled" ]]; then
    fail "empty OLLAMA_MODEL skips the pull"
  else
    pass "empty OLLAMA_MODEL skips the pull"
  fi

  OLLAMA_MODEL="tiny:1b"
  SECONDS=0
  start_ollama >/dev/null 2>&1
  if ((SECONDS < 1)) && [[ ! -e "${tmp}/pulled" ]]; then
    pass "pull runs in the background"
  else
    fail "pull runs in the background"
  fi
  for ((i = 0; i < 50; i++)); do
    [[ -e "${tmp}/pulled" ]] && break
    sleep 0.1
  done
  out="$(cat "${tmp}/pulled" 2>/dev/null || true)"
  if [[ "${out}" == "tiny:1b" ]]; then
    pass "background pull fetches OLLAMA_MODEL"
  else
    fail "background pull fetches OLLAMA_MODEL (got '${out}')"
  fi

  rm -rf "${tmp}"
  if ((failures > 0)); then
    echo "ollama-service unit FAILED (${failures} check(s))" >&2
    exit 1
  fi
  echo "ollama-service unit PASSED"
}

if [[ "${1:-}" == "unit" ]]; then
  unit_main
  exit $?
fi

start_ollama
