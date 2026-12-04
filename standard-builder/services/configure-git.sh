#!/bin/bash
# Set up git from GH_TOKEN when it is bound, else remove what that setup left.
#
# With GH_TOKEN (SRS D-12, AG-004): give git HTTPS credentials and an author
# identity from the GitHub account behind the token, as before git
# providers. gh never writes user.name/user.email: git reads the author from
# its own config, and gh only plugs in as a credential helper. Without an
# identity every `git commit` fails with "Author identity unknown". This
# keeps free-form topics, and GitHub automations whose creator has not
# connected GitHub, working with the deployment's token.
#
# Topics bound to a repository, and automation tasks whose event repository
# resolves, are unaffected: GIT_CONFIG_* entries in the agent process env
# send the repository's clone URL to a loopback git proxy in agentmod, so the
# github.com credential helper is never asked, and GIT_AUTHOR_*/
# GIT_COMMITTER_* override the identity below. This holds on GitHub, GitLab,
# and Gitea alike.
#
# Without GH_TOKEN: remove the gh credential helpers, and the identity only
# when the marker shows this service wrote it (an operator's own identity is
# never touched), so nothing is left from a token that was unbound.
#
# Declared in PACK.yaml services without a condition. Services run on every
# boot after setup (so after install-gh.sh) and are never stamped, so a
# rotated token, a different account, or an unbound token is picked up on
# the next pod start.
#
# Service scripts run one after another under a timeout, so the work runs in
# the background and the script exits at once: a slow or unreachable GitHub
# API never holds up agent boot. Its output goes to CONFIGURE_GIT_LOG
# (default ~/.local/state/nested/configure-git.log). CONFIGURE_GIT_FOREGROUND=1
# runs it in the foreground instead (tests).
set -euo pipefail

GH_INSTALL_PREFIX="${GH_INSTALL_PREFIX:-${HOME:-}/.local}"
# Records which GitHub login this script configured, so a later run may
# refresh or remove its own identity but never touches one an operator set.
MARKER_KEY="nested.gitIdentity"

log() {
  printf '%s\n' "configure-git: $*"
}

die() {
  printf '%s\n' "configure-git: error: $*" >&2
  exit 1
}

# install-gh.sh exports PATH only in its own process. Each setup script
# starts from the agent's environment, so add the gh install dir again.
ensure_path() {
  local bin_dir="${GH_INSTALL_PREFIX}/bin"
  case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) PATH="${bin_dir}:${PATH}" ;;
  esac
  export PATH
}

# Prints "<id> <login>" on line 1, name on line 2, public email on line 3.
# Empty lines mean the field is null on the account.
fetch_user() {
  gh api user --jq '"\(.id) \(.login)\n\(.name // "")\n\(.email // "")"'
}

# Removes every global credential.<url>.helper entry whose value runs
# `gh auth git-credential`, keeping helpers anything else configured.
remove_gh_credential_helpers() {
  local key value line
  while IFS= read -r line; do
    key="${line%% *}"
    value="${line#* }"
    [[ "${value}" == *"gh auth git-credential"* ]] || continue
    git config --global --unset-all "${key}" 'gh auth git-credential' || true
    # gh writes an empty reset entry before its helper; drop it when it is
    # all that is left for this URL.
    if [[ -z "$(git config --global --get-all "${key}" | tr -d '[:space:]')" ]]; then
      git config --global --unset-all "${key}" || true
    fi
    log "removed gh credential helper ${key}"
  done < <(git config --global --get-regexp '^credential\..*\.helper$' 2>/dev/null || true)
}

remove_marked_identity() {
  local marker
  marker="$(git config --global --get "${MARKER_KEY}" || true)"
  [[ -n "${marker}" ]] || return 0
  git config --global --unset-all user.name || true
  git config --global --unset-all user.email || true
  git config --global --unset-all "${MARKER_KEY}" || true
  log "removed the git identity set from ${marker}"
}

# configure_git sets up or removes git's GitHub credentials and identity.
configure_git() {
  if [[ -z "${GH_TOKEN:-}" ]]; then
    remove_gh_credential_helpers
    remove_marked_identity
    log "GH_TOKEN is not set; done"
    return 0
  fi

  ensure_path

  if ! command -v gh >/dev/null 2>&1; then
    log "warning: gh is not on PATH; cannot resolve the GitHub identity"
    return 0
  fi

  # HTTPS push/fetch for github.com. The helper reads GH_TOKEN on each call, so
  # it stays correct after a token change. Re-running does not duplicate it.
  if ! gh auth setup-git >/dev/null 2>&1; then
    log "warning: 'gh auth setup-git' failed; HTTPS git credentials not configured"
  fi

  current_email="$(git config --global --get user.email || true)"
  current_marker="$(git config --global --get "${MARKER_KEY}" || true)"
  if [[ -n "${current_email}" && -z "${current_marker}" ]]; then
    log "user.email is already set (${current_email}); leaving it unchanged"
    return 0
  fi

  # GitHub App installation tokens (ghs_*) cannot read /user. Warn instead of
  # failing so one bad token does not block the rest of the pack setup.
  if ! user_info="$(fetch_user 2>&1)"; then
    log "warning: 'gh api user' failed; git identity not configured: ${user_info}"
    return 0
  fi

  {
    read -r user_id login
    IFS= read -r name || true
    IFS= read -r email || true
  } <<<"${user_info}"

  [[ -n "${user_id:-}" && -n "${login:-}" ]] || {
    log "warning: unexpected 'gh api user' output; git identity not configured"
    return 0
  }

  # Use the noreply address when the account hides its email. GitHub still
  # links the commits to the account, and "Block command line pushes that
  # expose my email" does not reject them.
  [[ -n "${name}" ]] || name="${login}"
  [[ -n "${email}" ]] || email="${user_id}+${login}@users.noreply.github.com"

  git config --global user.name "${name}"
  git config --global user.email "${email}"
  git config --global "${MARKER_KEY}" "gh:${login}"

  log "done (user.name=${name} user.email=${email})"
}

[[ -n "${HOME:-}" ]] || die "HOME is not set"
command -v git >/dev/null 2>&1 || die "git is not installed"

if [[ "${CONFIGURE_GIT_FOREGROUND:-}" == 1 ]]; then
  configure_git
  exit 0
fi

LOG_FILE="${CONFIGURE_GIT_LOG:-${HOME}/.local/state/nested/configure-git.log}"
mkdir -p "$(dirname "${LOG_FILE}")"
# The background job writes to the log, not to this script's output: the
# service runner waits until every holder of its output pipe has exited.
configure_git >>"${LOG_FILE}" 2>&1 </dev/null &
log "running in the background (pid $!); log: ${LOG_FILE}"
