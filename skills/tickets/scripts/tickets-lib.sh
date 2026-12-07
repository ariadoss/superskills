#!/usr/bin/env bash
# tickets-lib.sh — rules for the markdown ticket board behind /tickets.
#
# A ticket is <board>/<id>.md: front matter (key: value lines between two
# `---` fences) plus ## Goal / ## Done when / ## Out of scope / ## Log.
# Every rule lives here; skills/tickets/scripts/tickets is only dispatch.
# Ticket text is data: it is read with awk and never sourced or eval'd.
#
# The board lives in the MAIN worktree (derived from git's common dir) so
# every linked worktree shares one board. Like .superpowers/sdd/, it carries
# a self-ignoring .gitignore: tickets stay out of commits by default.
# Unit-tested in tests/tickets-lib.bats. bash 3.2 compatible.

TK_LEASE_SECONDS="${TK_LEASE_SECONDS:-28800}"
TK_REVIEW_CAP="${TK_REVIEW_CAP:-3}"

tk_epoch() { printf '%s\n' "${TK_NOW_EPOCH:-$(date -u +%s)}"; }

tk_now() {
  if [ -n "${TK_NOW_EPOCH:-}" ]; then
    date -u -r "$TK_NOW_EPOCH" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null \
      || date -u -d "@$TK_NOW_EPOCH" +%Y-%m-%dT%H:%M:%SZ
  else
    date -u +%Y-%m-%dT%H:%M:%SZ
  fi
}

# tk_dir — print the board directory, creating it (and .locks/) if needed.
tk_dir() {
  local d common
  if [ -n "${TICKETS_DIR:-}" ]; then
    d="$TICKETS_DIR"
  else
    common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
      || { echo "tickets: not inside a git repository" >&2; return 2; }
    d="$(dirname "$common")/.superpowers/tickets"
  fi
  mkdir -p "$d/.locks" || return 2
  [ -f "$d/.gitignore" ] || printf '*\n' > "$d/.gitignore"
  printf '%s\n' "$d"
}

# tk_get <file> <key> — value of a front-matter key (empty if absent).
tk_get() {
  awk -v k="$2" '
    NR==1 && $0=="---" { f=1; next }
    f && $0=="---"     { exit }
    f && index($0, k": ")==1 { print substr($0, length(k)+3); exit }
  ' "$1"
}

# tk_set <file> <key> <value> — replace one front-matter line in place.
tk_set() {
  local tmp="$1.tmp.$$"
  awk -v k="$2" -v v="$3" '
    NR==1 && $0=="---" { f=1; print; next }
    f && $0=="---"     { f=0; print; next }
    f && (index($0, k": ")==1 || $0==k":") { print k": "v; next }
    { print }
  ' "$1" > "$tmp" && mv "$tmp" "$1"
}

# tk_section <file> <heading> — body lines under "## <heading>", blank lines dropped.
tk_section() {
  awk -v h="## $2" '$0==h { f=1; next } f && /^## / { exit } f && NF' "$1"
}
