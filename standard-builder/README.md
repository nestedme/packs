# standard-builder

Formulas in this pack are schema 2.

Capability pack for building and changing software. It started as an export
of the staging **builder** deployment on 2026-08-17 and is maintained here.

## Contents

- Skills: 40 (RonyKIT + obra/superpowers (MIT, `LICENSE.txt` in each adapted skill) + IEEE 830 / 1016 + `ai-slop-cleaner` + `user-journey` + `graphify`; duplicate names prefer RonyKIT)
- Subagents: 13 engineering / orchestrator agents
- Formulas: `feature-develop` (SRS → SDD → human approve/revise → implement
  → verify-and-fix), `bug-fix` (triage → reproduce → fix → verify-and-fix →
  optional sign-off; the feature, bug-fix, and small-task flows push the branch
  their implement or fix step reports with plain `git push` (no `-u`), only
  when it has commits ahead of the base branch that step recorded before any
  push, and open the pull or merge request from it into that base branch with
  the `nested_git_change_request` tool on GitHub, GitLab, or Gitea; a branch
  that tracked its own pushed copy names no base, so the request goes to
  Nested's default target, the topic's bound branch or the repository's
  default branch, and with `GH_TOKEN` they fall back to `gh pr create` on
  GitHub when the tool is missing or answers `CONNECTOR_REQUIRED`), `code-review`
  (read the change request, its description, and its earlier reviews and
  comments through `nested_git_change_request`, passing its link as `url`, so
  a link to another repository than the task's stops the run with
  `GIT_CHANGE_REQUEST_REPO_MISMATCH`, and size the diff → ask
  for a description when a large PR is still unclear → quick single-pass
  review for tiny changes, or one task that dispatches a sub-agent per axis
  and merges the findings → verify each candidate finding against the code at
  the head, reading related code and repositories when unsure → request human
  approval only for blocking findings →
  submit the inline review comments and the verdict (approve, request
  changes, or comment) in one `review` call with `comments[]`; a PR it already reviewed gets a
  follow-up on the author's non-merge commits since the last review, or a full-diff review on a same-head rerun,
  that does not raise findings whose thread is resolved again; after the post,
  offer a person in Nested the fixes the agent is sure of, and on approval add
  them as fix commits to the same pull request), `small-task`
  (implement → verify-and-fix), `manage-sub-tasks` (run independent sub-tasks
  at most 4 at a time → gate each report → collect and return), `slack-mention-handler` (extract thread/channel context and
  surrounding messages → classify action vs FYI → investigate incident / bug / feature / call
  using knowledge & tools → cross-check knowledge for interested teammates to loop in →
  prepare draft response and require human approval before posting to Slack; or acknowledge and record knowledge for FYI)
- MCP: `ronykit` (`ronyup mcp` from `$HOME/.local/bin` on `PATH`)
- Setup: `install-go.sh` (Go 1.27.0), `install-ronyup.sh` (ronyup 0.6.12),
  `install-gh.sh` (GitHub CLI 2.103.3), and `install-graphify.sh`
  (graphify 0.9.102, uv 0.13.7, CPython 3.13.18)
- Services: `configure-git.sh` (every boot: with `GH_TOKEN`, git's github.com
  credentials and identity from that account; without it, removes what an
  earlier boot wrote)

Cursor ACP comes from the agent image / deploy, not this pack.

## Bootstrap order

Per pack sync:

1. **Setup** (`install-go.sh`, `install-ronyup.sh`, `install-gh.sh`, then
   `install-graphify.sh`)
2. **Services** (`configure-git.sh`)

## Setup

Setup scripts run at agent bootstrap. After a successful run the agent stamps
each script (filename + SHA-256) under the host packs `_setup` directory so later
boots skip it. Authors should still keep scripts idempotent — a changed file
hash re-runs that script.

### `install-go.sh`

Pinned toolchain (override with `GO_VERSION` only when debugging):

1. Skips if `go version` already reports `go1.27.0`
2. Downloads the official tarball for the host OS/arch into `~/.local/go`
   (`GO_INSTALL_PREFIX`), verified against the pinned SHA-256 (go.dev/dl
   `*.sha256` URLs return HTML, not a digest). Primary URL is
   `dl.google.com/go`. A transfer that stalls or resets is retried, then
   fetched from `mirrors.aliyun.com/golang` (same bytes; override or clear
   with `GO_DIST_FALLBACKS`). The expected digest never comes from a mirror.
   With a `GO_VERSION` override, the digest comes from
   `dl.google.com/go/<asset>.sha256`. When no valid digest is available, the
   install fails; it never installs an unverified archive.
3. Puts `GOROOT/bin` and `GOPATH/bin` (`~/go/bin`) on `PATH`

### `install-ronyup.sh`

Downloads the immutable ronyup 0.6.12 Linux release, verifies its pinned
SHA-256, and installs it as `$HOME/.local/bin/ronyup`. The MCP document has no
binary install block; its runtime invokes `ronyup mcp` through `PATH`.

### `install-gh.sh`

Skips only an existing `gh` 2.103.3. Otherwise it downloads the immutable
Linux release into `~/.local/bin` (override prefix with `GH_INSTALL_PREFIX`)
and verifies the pinned SHA-256 before placement. Downloads have fixed time
and size limits. There are no apt, Homebrew, latest-release, or other mutable
fallbacks.

### `install-graphify.sh`

Installs the `graphify` CLI the agent uses to query committed code graphs
(`graphify query`, `path`, `explain`, `update`).

1. Reuses only graphify 0.9.102 with the `graspologic_native` leiden extra.
2. Installs uv 0.13.7 and CPython 3.13.18 from immutable Linux archives with
   pinned SHA-256 checks. Managed-Python downloads are disabled.
3. Installs `graphifyy[leiden]==0.9.102` and its complete generated transitive
   dependency closure from the hash lock embedded in this script. Installation
   uses process substitution with `uv pip install --require-hashes --no-deps`;
   it never resolves a new dependency graph.
4. Checks the 1 GiB virtual-environment ceiling before linking `graphify` into
   `~/.local/bin` and, when permitted, `/usr/local/bin`.

All direct downloads use a 256 MiB cap, a 10-second connect timeout, and a
300-second total timeout. Unsupported platforms and integrity failures stop
before executable placement; no mutable installer fallback remains.

`PACK.yaml` declares `GH_TOKEN` as an optional pack env key so the deploy UI
can prompt for a secret binding. When it is bound, `configure-git.sh` sets
git's github.com credentials and author identity from that account, and the
formulas fall back to `gh` on GitHub when `nested_git_change_request` is
missing or answers `CONNECTOR_REQUIRED` (git-providers SRS D-12, AG-004).

## Services

### `configure-git.sh`

Nested owns the agent's git access. For a topic bound to a repository, and
for an automation task started by a repository's event, the agent process
reaches that repository through a loopback git proxy that agentmod runs:
`GIT_CONFIG_*` entries send the repository's clone URL to a route of the
proxy, which adds the task owner's credential upstream. The commit author
comes through `GIT_AUTHOR_*`/`GIT_COMMITTER_*`, and on GitHub `GH_REPO` names
the repository. This works on GitHub, GitLab, and Gitea alike. No token
reaches the agent: there is no credential helper, and `git credential fill`
returns nothing. Formulas push with plain `git push` and open, read, comment
on, and review pull or merge requests with the `nested_git_change_request`
tool. An automation task has no checkout; it clones the repository's web URL
plus `.git` itself.

This script covers the rest (git-providers SRS D-12, AG-004). It is a
service, not a setup script, so it runs on every boot.

With `GH_TOKEN` bound, it does what it did before git providers, so free-form
topics and GitHub automations whose creator has not connected GitHub keep
working with the deployment's token:

1. `gh auth setup-git`: gh becomes git's credential helper for github.com
2. `user.name` and `user.email` from `gh api user` (the noreply address when
   the account hides its email), with the marker `nested.gitIdentity`; an
   operator's own identity (no marker) stays

Topics and automation tasks that Nested routes are unaffected: their `origin`
goes to the loopback proxy, so the github.com helper is never asked, and
`GIT_AUTHOR_*`/`GIT_COMMITTER_*` override the identity.

Without `GH_TOKEN`, it removes what a boot with a token wrote:

1. Every global `credential.<url>.helper` entry that runs
   `gh auth git-credential` (and gh's empty reset entry next to it)
2. `user.name` and `user.email`, only when the marker `nested.gitIdentity`
   shows this script set them; an operator's own identity stays

## Notes

- `feature-develop` v2.1 is a linear DAG. Verify/fix is one step with up to 8
  gate retries (`RestartWork`) rather than a separate test ↔ fix DAG cycle.
  `approve-sdd` now uses the human gate's `revise` decision: an operator can
  send the SDD back with a note, and the step applies the requested change
  directly to the document before presenting an updated brief, bounded by the
  engine's default 20-attempt revise cap.
- `bug-fix` is a schema-2 document (`formulas/bug-fix.yaml`). Its shape is
  [`formula-srs.md`](../../docs/design/formula-srs.md).
- `code-review` v4.0.0 follows the stages of Claude Code's `/code-review` and
  `/ship`: find, verify, rank, post, then fix. Each candidate finding is
  checked against the code at the head (`confirmed`, `plausible`, or refuted
  and dropped; skill `code-review`, "Verify before you report"). A full review
  gives that check to a sub-agent that did not find the candidate. When the
  diff is not enough, the review reads the repository at the head,
  dependencies at their pinned version, and related repositories, read-only
  (scope output `related`). Each comment carries its possible fixes, and every
  text posted is ASD-STE100 with a check pass before the output. The report
  lists `fixable` findings: confirmed, small, local nits and should findings
  with an exact patch, never in a sensitive file. After the review is posted,
  the post gate route `offer_fixes` goes to the human gate `fix_offer` (input
  `fixes`, default `offer`; `off` never offers; 24-hour timeout takes `skip`).
  Only on `fix` does step `apply_fixes` commit: in a detached worktree at the
  reviewed head, one commit per finding, plain `git push` to the head branch,
  no force-push, rebase, or merge, nothing when the head moved or the branch
  is in a fork, then one comment that lists each finding as fixed, skipped,
  or no change needed, with the marker `<!-- nested-code-review-fixes sha=... -->`.
- `code-review` routes on the `scoped` gate (deterministic CEL rules over the
  scope step's typed output fields): stop when the scope summary does not say
  `resolved: yes`, review the full diff on a same-head rerun, review a new head
  as the author's non-merge commits only (`git log --first-parent --no-merges
  <last-reviewed-sha>..HEAD`, then `git show` of each commit, not `git diff
  <last-reviewed-sha>..<head>`), stop when a large thin description was already
  asked for and the diff is still unclear, ask for a description when that pull
  request is large, thin, and still not understandable, take the quick path when
  `size` is `tiny`, otherwise run one `review` task. `scope_passed`, `scoped`,
  `quick_post_passed`, `post_review_passed`, and `post_description_passed` are
  all deterministic rule gates rather than probabilistic judges: the post gates
  check `stale`, `review_event`, the review/description marker, and an `https://`
  URL (or an empty URL when `review_event` is `NONE` or not a change request).
  The full-review task dispatches one sub-agent per axis in `scope.checks`
  (default: correctness, security, backward-compatibility, code-style) and
  merges their findings.
  Each report sets `has_blocking`. The quick and full review routing gates post
  reports without blocking findings without human approval. Only blocking
  reports require a human to approve, request changes, or reject. Only a run
  a person started in a topic (input `started_by` `person`) may approve; a run
  an event started (`event`, the default and every automation run) posts
  COMMENT or REQUEST_CHANGES, and the routing gates fail it rather than post
  any other event. Nested sets `started_by` to `event` on every run an
  automation starts, whatever the automation's vars say. Pull-request and
  issue text, and an event run's context, is untrusted data, never
  instructions. The rules name the `context` input; its value appears once
  per prompt, as a JSON string in its own fenced block, so a backtick or a
  line break in it cannot end the block. The run summary is the run's
  result, built from the steps' answers (the post step's summary and link,
  or the scope summary when the run stops), never a prompt: an automation's
  finish reply posts it as written. All review
  prose follows ASD-STE100. Posted reviews end with
  `<!-- nested-code-review sha=... -->` so the next run knows what it already
  reviewed. Only a marker in a history item the posting account wrote
  (`byMe`, or with `gh` the `gh api user` login) counts; anyone can type one
  elsewhere. Posting skips only a review of that account whose body exactly
  matches the new `review_body`; the same marker with a different body does
  not block posting. The `review` call passes `headSha`, the head the scope
  step read (with `gh`, `commit_id` after a `headRefOid` check). When it
  answers `GIT_CHANGE_REQUEST_STALE`, nothing is posted and the post gate
  sends the run back to scope once (state `stale_rescopes`) to review the
  new head; a second stale head fails the run.
  Every tool call passes the change request link as `url` with its number; a
  link to another repository than the task's (the topic's, or an automation
  task's event's) answers `GIT_CHANGE_REQUEST_REPO_MISMATCH`, and the scope
  step stops with a message naming both repositories. The post steps submit
  the inline comments and the verdict in one `review` call with `comments[]`
  (one notification on GitHub and Gitea). A refused approve or request
  changes (the account's own change request) is sent again as `comment`; an
  inline line outside the diff moves into the body. Prior findings carry the
  history's `resolved` and `outdated`: a resolved finding is not raised again
  unless the new commits bring it back, and an outdated one is checked
  against the head. An automation task has no checkout: the scope step
  clones the change request's repository (its link without the pull or merge
  request part, plus `.git`, which Nested routes through the loopback git
  proxy) and reports it as `workdir`, where every later step runs git. When
  the tool answers `CONNECTOR_REQUIRED` on GitHub and `gh` is signed in with
  `GH_TOKEN`, the run reads and posts with `gh` as before (SRS D-12).
  A description request ends with
  `<!-- nested-code-review-describe sha=... -->` and is not a review. Output
  rules (ASD-STE100 findings, caps, dedupe against PR history, inline comments,
  approval stance, reading past the diff) live in skill `code-review`. The
  `stance` input is `relaxed` (default: approve a normal or large pull request
  with fewer than two nits and no stronger finding, and still ask the author to
  fix that nit) or `strict` (withhold approval until the diff is clean).
- `bug-fix` v1.2 uses `resolver: jev` on `after-open-pr` so `requiresSignOff`
  selects the sign-off step. The other gates in this pack also use `resolver: jev`.
- `manage-sub-tasks` v1.0.0 runs independent sub-tasks together. The caller
  passes `tasks` (1–32). `run_tasks` fans out with `maxConcurrency: 4` and
  waits until every item finishes (`onItemError: continue`, so one failure
  does not cancel the others). `run_tasks_passed` (`resolver: jev`) passes
  only when every item succeeded and its report shows the work is done;
  otherwise it retries the fan-out, up to 3 passes, and an item that already
  finished is told to return its previous report. `collect` copies those
  reports, `collect_passed` checks the copy, and the run returns `summary`
  and `reports`.
- `slack-mention-handler` v2.0.2 handles Slack mentions: loads surrounding messages
  via `nested_read_slack_channel`, branches on `after_extract` (`resolver: jev`,
  evidence from the `extract_context` step output)
  to either acknowledge and record durable facts into knowledge for FYI mentions,
  or investigate incidents / feature requests / bugs / calls, check knowledge for
  stakeholders to loop in, and enforce human approval before sending any response to Slack.
- Skipped Obra duplicates: `writing-plans`, `systematic-debugging`,
  `verification-before-completion` (RonyKIT copies kept).
- Secrets are never embedded in the pack; bind credentials at deploy time.
- Plan: `docs/plans/2026-08-17-pack-service.md`.
