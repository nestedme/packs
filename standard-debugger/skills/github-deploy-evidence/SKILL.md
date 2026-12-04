---
name: github-deploy-evidence
description: >-
  Search GitHub repositories with the gh CLI to find how and where a service
  is deployed — Helm charts and values, kustomize overlays, Argo CD/Flux
  manifests, CI deploy workflows. Use when the deploy source of truth for a
  service is unknown or must be confirmed against the cluster.
---

# GitHub Deployment Evidence

Clusters show *what* runs; GitHub shows *what was supposed to run* and *who
changed it last*. You need both.

## Auth

`gh` reads `GH_TOKEN` (or `GITHUB_TOKEN`) from the environment — never print
it, never commit it.

```bash
[ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ] || echo "bind GH_TOKEN on the deployment"
gh api user --jq .login        # confirms the token works
```

## Find the right repositories

```bash
gh repo list <org> --limit 200 --json name,description,updatedAt \
  | jq -r '.[] | [.name, .description // ""] | @tsv' | grep -i "<service>"

gh search repos "org:<org> <service>" --json fullName,description
```

If the org is unknown, ask the operator — do not brute-force search all of
GitHub.

## Code search for deployment artifacts

The code-search API indexes default branches only — perfect for "what is
deployed now".

```bash
# Helm values naming the service
gh search code "org:<org> <service> kind:yaml" \
  --json repository,path --jq '.[] | [.repository.fullName, .path] | @tsv'

# Targeted: values files, charts, overlays
gh search code "org:<org> filename:values <service>"
gh search code "org:<org> filename:Chart.yaml <service>"
gh search code "org:<org> filename:kustomization.yaml <service>"
gh search code "org:<org> kind:Application <service>"        # Argo CD
gh search code "org:<org> kind:HelmRelease <service>"        # Flux
gh search code "org:<org> path:.github/workflows <service> deploy"
```

## Read files without cloning

```bash
gh api "repos/<owner>/<repo>/contents/<path>" \
  -H "Accept: application/vnd.github.raw"
```

For heavy digging, shallow-clone and grep locally:

```bash
gh repo clone <org>/<repo> -- --depth 1
grep -RIn --include='*.yaml' --include='*.yml' -e 'image:' -e 'release' -e 'namespace' <repo>/
```

## What counts as deployment evidence

| Artifact | What it proves |
|----------|----------------|
| `values*.yaml` / `values-<env>.yaml` | image repo+tag, replicas, ingress hosts, env-specific overrides |
| `Chart.yaml` + `templates/` | the chart; default release-name and label conventions |
| `kustomization.yaml` overlays | which images/tags each environment pins |
| Argo CD `Application`/`ApplicationSet` | **the** deploy record: repo, path, values, destination cluster+namespace, sync policy |
| Flux `HelmRelease`/`Kustomization` | same for Flux: release name, chart source, interval |
| `.github/workflows/*deploy*` / `.gitlab-ci.yml` | who deploys, when, with what tag; last runs via `gh run list` |
| `docker-compose*.yml` | non-Kubernetes deployments (then helm/k8s skills do not apply) |

Extract and carry forward: **release-name candidates**, **namespace
candidates**, **cluster hints**, **image tag**, and **last deploy time** —
that is exactly what `helm-release-discovery` needs.

## Recent change evidence

```bash
gh api "repos/<owner>/<repo>/commits?path=<deploy/path>&per_page=5" \
  --jq '.[] | [.sha[0:8], .commit.author.date, .commit.message] | @tsv'

gh run list --repo <owner>/<repo> --workflow deploy --limit 5
```

A deploy minutes before the incident window is a prime suspect — say so, with
the commit SHA.

## Guardrails

- Read-only GitHub usage: search, contents, commits, runs. No PRs, issues,
  comments, or workflow triggers unless the operator asks.
- Rate limits: code search is capped (~30 req/min authenticated); batch
  queries, prefer precise terms, and clone instead of hammering `contents`.
- Private code stays private: quote only the lines that matter in reports.
