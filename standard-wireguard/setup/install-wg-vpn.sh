#!/bin/bash
# Install wg-vpn onto ~/.local/bin and run its offline self-test.
# Idempotent. The boot service copies the script again so a new container
# picks it up even when this stamped setup is skipped.
set -euo pipefail

log() {
  printf '%s\n' "install-wg-vpn: $*"
}

die() {
  printf '%s\n' "install-wg-vpn: error: $*" >&2
  exit 1
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pack_root="$(cd "${script_dir}/.." && pwd)"
src="${pack_root}/skills/wireguard/scripts/wg-vpn"
dest="${HOME}/.local/bin/wg-vpn"
marker='# nested standard-wireguard: wg-vpn PATH'
path_line='export PATH="${HOME}/.local/bin:${PATH}"'

[[ -f "${src}" ]] || die "missing ${src}"

mkdir -p "${HOME}/.local/bin"
install -m 755 "${src}" "${dest}"

profile=""
for profile in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.zshrc"; do
  if [[ -f "${profile}" ]] && grep -Fqx "${marker}" "${profile}"; then
    continue
  fi
  printf '\n%s\n%s\n' "${marker}" "${path_line}" >>"${profile}"
done

log "installed ${dest}"
"${dest}" --self-test
log "self-test ok"
