#!/bin/bash
# Bootstrap the Python document stack used by the docx/pptx/xlsx/pdf skills.
# Declared in PACK.yaml setup:; run at agent boot (not during pack verify).
set -euo pipefail

log() {
  printf '%s\n' "install-doc-tools: $*"
}

die() {
  printf '%s\n' "install-doc-tools: error: $*" >&2
  exit 1
}

PACKAGES=(
  python-pptx
  python-docx
  openpyxl
  pypdf
  reportlab
  Pillow
)

ensure_python() {
  if command -v python3 >/dev/null 2>&1; then
    return 0
  fi

  log "python3 not found; attempting install"
  if command -v apt-get >/dev/null 2>&1; then
    local sudo_cmd=""
    if [[ "$(id -u)" -ne 0 ]]; then
      command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1 || die "python3 missing and no passwordless sudo to install it"
      sudo_cmd="sudo"
    fi
    ${sudo_cmd} apt-get update -y
    ${sudo_cmd} DEBIAN_FRONTEND=noninteractive apt-get install -y python3 python3-pip python3-venv
  elif command -v brew >/dev/null 2>&1; then
    brew install python@3
  else
    die "python3 missing and no supported package manager (apt/brew) available"
  fi

  command -v python3 >/dev/null 2>&1 || die "python3 install finished but python3 is not on PATH"
}

pip_install() {
  # Prefer a plain --user install; on PEP 668 externally-managed systems
  # (Debian/Ubuntu python3.11+) retry with --break-system-packages so the
  # agent's python3 can import the libraries without a venv dance.
  if python3 -m pip install --user --upgrade --quiet "${PACKAGES[@]}" 2>/dev/null; then
    return 0
  fi

  log "plain pip install failed (externally-managed?); retrying with --break-system-packages"
  python3 -m pip install --user --upgrade --quiet --break-system-packages "${PACKAGES[@]}"
}

verify_imports() {
  python3 - <<'PY'
import sys
import importlib.util

mods = {
    "pptx": "python-pptx",
    "docx": "python-docx",
    "openpyxl": "openpyxl",
    "pypdf": "pypdf",
    "reportlab": "reportlab",
    "PIL": "Pillow",
}
missing = [pkg for mod, pkg in mods.items() if importlib.util.find_spec(mod) is None]
if missing:
    sys.exit("install-doc-tools: error: missing modules after install: " + ", ".join(missing))
print("install-doc-tools: verified imports: " + ", ".join(mods))
PY
}

ensure_python
python3 -m ensurepip --user >/dev/null 2>&1 || true
pip_install
verify_imports

if command -v libreoffice >/dev/null 2>&1 || command -v soffice >/dev/null 2>&1; then
  log "libreoffice present (render/convert checks enabled)"
else
  log "note: libreoffice not found; deck/doc render verification will be limited (install libreoffice to enable)"
fi

log "done ($(python3 --version 2>&1))"
