---
name: nested-docker
description: >-
  Use the local Docker engine installed by the standard-docker pack. Use for
  docker build, docker run, and docker compose inside this agent.
---

# Local Docker

This pack installs Docker CE and starts `dockerd` during agent bootstrap. The socket is `/var/run/docker.sock` in this container. It is not the host's Docker.

- **CLI:** `docker`, including buildx and compose
- **Graph:** `/var/lib/docker` (the deployment volume)
- **Off switch:** `DOCKER_ENABLED=false` leaves the CLI installed and does not start the daemon

The engine needs a system container (Sysbox, `runtimeClassName=sysbox-runc`) or a privileged container. A plain `docker run` of the agent image cannot start `dockerd`. If `docker info` fails, say the local engine is down. Do not point commands at a host socket.

`docker pull` and `docker build` can fail under Sysbox when `/var/lib/docker` is an idmapped volume: overlay mounts return `ENOSYS`. Say so when the daemon log shows that error. Do not retry the pull in a loop.

Prefer `docker build` and `docker run` for images this agent owns. Do not prune the graph or remove volumes unless the user named that cleanup.
