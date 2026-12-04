#!/bin/bash
# Install WireGuard tools (wg, wg-quick), routing utilities (iproute2,
# iptables, ping), and userspace wireguard-go fallback for the
# standard-wireguard pack.
# Idempotent. Runs at agent bootstrap, and again from services/start.sh when a
# new container has an empty root filesystem but a stamped setup.
set -euo pipefail

log() {
  printf '%s\n' "install-wireguard: $*"
}

die() {
  printf '%s\n' "install-wireguard: error: $*" >&2
  exit 1
}

can_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    return 0
  fi
  command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1
}

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

ensure_wireguard_dir() {
  if can_root; then
    as_root install -d -m 0700 /etc/wireguard 2>/dev/null || true
  fi
}

have_required_tools() {
  command -v wg >/dev/null 2>&1 || return 1
  command -v wg-quick >/dev/null 2>&1 || return 1
  if [[ "$(uname -s)" == "Linux" ]]; then
    command -v ip >/dev/null 2>&1 || return 1
    command -v iptables >/dev/null 2>&1 || return 1
  fi
  return 0
}

install_via_apt() {
  command -v apt-get >/dev/null 2>&1 || return 1
  can_root || die "root or passwordless sudo is required to install WireGuard packages via apt-get"
  export DEBIAN_FRONTEND=noninteractive

  log "installing wireguard-tools, iproute2, and networking utilities via apt-get"
  as_root apt-get update -y
  as_root apt-get install -y --no-install-recommends \
    ca-certificates \
    wireguard-tools \
    iproute2 \
    iptables \
    iputils-ping

  # Optional userspace fallback and DNS helpers (best-effort across Ubuntu/Debian releases).
  as_root apt-get install -y --no-install-recommends wireguard-go 2>/dev/null ||
    as_root apt-get install -y --no-install-recommends golang-zx2c4-wireguard-go 2>/dev/null ||
    log "note: wireguard-go package not installed; kernel wireguard module will be used"

  as_root apt-get install -y --no-install-recommends bind9-dnsutils 2>/dev/null ||
    as_root apt-get install -y --no-install-recommends dnsutils 2>/dev/null ||
    true
}

install_via_apk() {
  command -v apk >/dev/null 2>&1 || return 1
  can_root || die "root or passwordless sudo is required to install WireGuard packages via apk"

  log "installing wireguard-tools and iproute2 via apk"
  as_root apk add --no-cache \
    wireguard-tools \
    iproute2 \
    iptables \
    iputils-ping
  as_root apk add --no-cache wireguard-go 2>/dev/null || true
}

install_via_brew() {
  command -v brew >/dev/null 2>&1 || return 1
  log "installing wireguard-tools and wireguard-go via Homebrew"
  brew install wireguard-tools wireguard-go
}

if have_required_tools; then
  ensure_wireguard_dir
  log "wireguard-tools already installed (wg=$(command -v wg) wg-quick=$(command -v wg-quick))"
  exit 0
fi

case "$(uname -s)" in
  Linux)
    if ! install_via_apt && ! install_via_apk; then
      die "failed to install wireguard-tools (neither apt-get nor apk succeeded)"
    fi
    ;;
  Darwin)
    if ! install_via_brew; then
      die "failed to install wireguard-tools on macOS (Homebrew required)"
    fi
    ;;
  *)
    die "unsupported operating system: $(uname -s)"
    ;;
esac

hash -r || true
have_required_tools || die "WireGuard install finished but wg, wg-quick, ip, or iptables is not on PATH"
ensure_wireguard_dir

log "done ($(wg --version 2>/dev/null || echo wg))"
