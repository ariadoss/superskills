#!/usr/bin/env bash
# prepush-gate.sh — git pre-push checks, run by the dispatcher that
# ./setup --git-hooks installs. Args: <remote name> <url>. Stdin: one
# "<local ref> <local sha> <remote ref> <remote sha>" line per ref.
#   1. QA gate (only with git config superskills.qaGate true): a push to main or
#      develop needs a /qa-full record for that exact commit. Bypass: QA_GATE=0.
#   2. Secret scan with gitleaks of the commits being sent. Bypass: SECRETS_PREPUSH=0.
# `git push --no-verify` skips both.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib/qa-stamp-lib.sh
. "$HERE/lib/qa-stamp-lib.sh"
# shellcheck source=scripts/lib/secrets-gate-lib.sh
. "$HERE/lib/secrets-gate-lib.sh"
remote="${1:-}"
input="$(cat)"
zero() { [[ "$1" =~ ^0+$ ]]; }

if [ "${QA_GATE:-1}" != "0" ] && qs_enabled; then
  while read -r _lref lsha rref _rsha; do
    case "$rref" in refs/heads/main|refs/heads/develop) : ;; *) continue ;; esac
    zero "$lsha" && continue   # branch deletion sends no code
    commit="$(qs_commit "$lsha")" || commit="$lsha"
    qs_has "$commit" && continue
    {
      echo "Blocked: ${rref#refs/heads/} would receive commit ${commit:0:7}, which has no recorded /qa-full pass."
      echo "Check out that commit and run /qa-full; a SHIP-READY verdict records it. Then push again."
      echo "A new commit (amend, merge, rebase) needs its own pass. One-off bypass: QA_GATE=0 git push"
    } >&2
    exit 1
  done <<< "$input"
fi

[ "${SECRETS_PREPUSH:-1}" = "0" ] && exit 0
if ! sg_available; then echo "secrets pre-push gate: gitleaks not installed, scan skipped" >&2; exit 0; fi

# Only a configured remote's tracking refs say what it already holds. A push to
# a bare URL excludes nothing and scans the whole history.
exclude=()
if git remote | grep -qxF -- "$remote"; then exclude=(--not "--remotes=$remote"); fi

while read -r _lref lsha _rref rsha; do
  [ -n "$lsha" ] || continue
  zero "$lsha" && continue
  # A tag on a bare file or tree has no commits to scan.
  if [ "$(git cat-file -t "$lsha^{}" 2>/dev/null)" != commit ]; then
    echo "Blocked: $lsha is not a commit, so it cannot be scanned. Push once with SECRETS_PREPUSH=0 if it is safe." >&2
    exit 1
  fi
  if ! zero "$rsha" && git cat-file -e "$rsha^{commit}" 2>/dev/null; then
    range=("$rsha..$lsha")
  else
    # New branch, or a remote tip this clone does not have.
    range=("$lsha" ${exclude[@]+"${exclude[@]}"})
  fi
  report="$(sg_scan_log "$HERE/gitleaks-gate.toml" "${range[@]}")"; rc=$?
  [ "$rc" -eq 0 ] && continue
  if [ "$rc" -eq 1 ]; then
    echo "Blocked: gitleaks found secrets in the commits being pushed (values redacted):" >&2
  else
    echo "Blocked: gitleaks could not finish, so the gate fails closed:" >&2
  fi
  printf '%s\n' "$report" >&2
  echo "Remove it from the commits (and rotate it if real). For a false positive, push once with SECRETS_PREPUSH=0." >&2
  exit 1
done <<< "$input"
exit 0
