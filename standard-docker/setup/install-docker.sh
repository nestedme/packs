#!/bin/bash
# Install Docker CE (CLI, dockerd, buildx, compose) for the standard-docker pack.
# Idempotent. Runs at agent bootstrap, and again from services/start.sh when a
# new container has an empty root filesystem but a stamped setup.
set -euo pipefail

log() {
  printf '%s\n' "install-docker: $*"
}

die() {
  printf '%s\n' "install-docker: error: $*" >&2
  exit 1
}

as_root() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  else
    sudo "$@"
  fi
}

if command -v docker >/dev/null 2>&1 && command -v dockerd >/dev/null 2>&1; then
  log "docker already installed ($(docker --version 2>/dev/null || echo docker))"
  exit 0
fi

[[ "$(uname -s)" == "Linux" ]] || die "Docker CE packages are Linux-only"

if command -v dpkg >/dev/null 2>&1; then
  arch="$(dpkg --print-architecture)"
else
  case "$(uname -m)" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) die "unsupported architecture: $(uname -m)" ;;
  esac
fi

case "${arch}" in
  amd64|arm64) ;;
  *) die "unsupported architecture: ${arch}" ;;
esac

[[ -r /etc/os-release ]] || die "/etc/os-release is missing"
# shellcheck disable=SC1091
. /etc/os-release
[[ -n "${VERSION_CODENAME:-}" ]] || die "VERSION_CODENAME is missing from /etc/os-release"

command -v sudo >/dev/null 2>&1 || [[ "$(id -u)" -eq 0 ]] || die "sudo is required to install Docker CE"
export DEBIAN_FRONTEND=noninteractive

log "installing Docker CE (${VERSION_CODENAME}/${arch})"

as_root tee /usr/sbin/policy-rc.d >/dev/null <<'EOF'
#!/bin/sh
exit 101
EOF
as_root chmod 0755 /usr/sbin/policy-rc.d

as_root apt-get update
as_root apt-get install -y --no-install-recommends \
  ca-certificates \
  curl \
  fuse-overlayfs \
  gnupg \
  iptables \
  iproute2

as_root install -m 0755 -d /etc/apt/keyrings
as_root rm -f /etc/apt/keyrings/docker.gpg
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | as_root gpg --dearmor -o /etc/apt/keyrings/docker.gpg
as_root chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=${arch} signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" |
  as_root tee /etc/apt/sources.list.d/docker.list >/dev/null

as_root apt-get update
as_root apt-get install -y --no-install-recommends \
  docker-ce \
  docker-ce-cli \
  containerd.io \
  docker-buildx-plugin \
  docker-compose-plugin

as_root rm -f /usr/sbin/policy-rc.d

if getent passwd kasm-user >/dev/null 2>&1; then
  as_root usermod -aG docker kasm-user
elif id -u 1000 >/dev/null 2>&1; then
  as_root usermod -aG docker "$(id -nu 1000)"
fi

if command -v systemctl >/dev/null 2>&1; then
  as_root systemctl disable --now docker.service docker.socket containerd.service 2>/dev/null || true
fi

as_root mkdir -p /var/lib/docker /var/run
as_root chmod 0755 /var/lib/docker

command -v docker >/dev/null 2>&1 || die "docker install finished but docker is not on PATH"
command -v dockerd >/dev/null 2>&1 || die "docker install finished but dockerd is not on PATH"

log "done ($(docker --version))"
