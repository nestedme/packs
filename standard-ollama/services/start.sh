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
OLLAMA_MODEL="${OLLAMA_MODEL:-smollm2:135m}"
OLLAMA_LOG="${OLLAMA_LOG:-${OLLAMA_DIR}/ollama-server.log}"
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

  mkdir -p "${OLLAMA_MODELS}"
  export OLLAMA_HOST OLLAMA_MODELS

  if ! ollama_is_up; then
    nohup ollama serve >>"${OLLAMA_LOG}" 2>&1 &
    echo $! >"${OLLAMA_PID_FILE}"
    ollama_wait_ready || true
  fi

  if [[ -z "${OLLAMA_MODEL}" ]] || ! ollama_is_up; then
    return 0
  fi
  if ollama show "${OLLAMA_MODEL}" >/dev/null 2>&1; then
    return 0
  fi
  echo "pulling ollama model ${OLLAMA_MODEL}..."
  ollama pull "${OLLAMA_MODEL}" || echo "warning: ollama pull ${OLLAMA_MODEL} failed" >&2
  return 0
}

start_ollama
