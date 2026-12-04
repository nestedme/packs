# standard-docker

Nested Docker for an agent: Docker CE (CLI, `dockerd`, buildx, compose) and a boot-time daemon start.

The cloud-agent image does not contain Docker. Attach this pack to the deployment that needs `docker build` / `docker run`. The daemon still needs Sysbox (`runtimeClassName=sysbox-runc`) or a privileged container. Graph data stays on the deployment's `/var/lib/docker` volume.

`agentmod.docker.enabled: false` sets `DOCKER_ENABLED=false`. The CLI stays installed; `dockerd` does not start.

`docker pull` inside the agent can fail under Sysbox when that volume is idmapped. The overlay snapshotter remounts with `MS_REC|MS_SLAVE` and returns `ENOSYS`.

## Setup

| Script | When | What |
|---|---|---|
| `setup/install-docker.sh` | Once per script hash, and again if the CLI is missing | Apt-installs Docker CE into `/usr` |
| `services/start.sh` | Every boot | Installs the CLI if a new container lost `/usr`, then sources `/nested/bin/docker-daemon.sh` and starts `dockerd` |

The image keeps `docker-daemon.sh` because the overlay2-to-vfs fallback is specific to Sysbox. The entrypoint does not start the daemon.

## Build and verify

```sh
make -C cluster/packs verify PACK=standard-docker
make -C cluster/packs build   PACK=standard-docker
# → cluster/packs/dist/standard-docker-0.1.0.tar.gz
```
