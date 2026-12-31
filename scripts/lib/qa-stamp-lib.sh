#!/usr/bin/env bash
# qa-stamp-lib.sh — records that /qa-full passed on an exact commit. Keyed on
# the COMMIT (not the tree, unlike suite stamps). Stored in the git common dir:
# per repo, shared by worktrees, never committed.

qs_file() {
  local d
  d="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  mkdir -p "$d/superskills" || return 1
  printf '%s/qa-passes' "$d"
}

# qs_commit <ref> — full commit sha (peels tags); fails if unknown.
qs_commit() { git rev-parse --verify --quiet "${1:-HEAD}^{commit}"; }

# qs_enabled — the repo opted into the push gate.
qs_enabled() { [ "$(git config --bool --get superskills.qaGate 2>/dev/null)" = true ]; }

qs_has() {
  local f
  f="$(qs_file)" || return 1
  [ -f "$f" ] && QS_C="$1" awk -F'\t' '$1 == ENVIRON["QS_C"] { found = 1; exit } END { exit !found }' "$f"
}

qs_record() {  # <commit> <report>
  local f
  f="$(qs_file)" || return 1
  printf '%s\t%s\t%s\n' "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$2" >> "$f"
}

qs_revoke() {  # <commit>
  local f tmp
  f="$(qs_file)" || return 1
  [ -f "$f" ] || return 0
  tmp="$f.$$"
  QS_C="$1" awk -F'\t' '$1 != ENVIRON["QS_C"]' "$f" > "$tmp" && mv "$tmp" "$f"
}
