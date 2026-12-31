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

# tk_new <title> <priority> <filed_by> [parent] [touches] — create a triage
# ticket and print its path. filed_by is "planner", "human" or "review:<id>".
tk_new() {
  local title="$1" prio="$2" by="$3" parent="${4:-}" touches="${5:-}" dir id f now n
  case "$prio" in P0|P1|P2|P3) ;; *)
    echo "tickets: priority must be P0-P3, got '$prio'" >&2; return 2 ;;
  esac
  [ -n "$title" ] || { echo "tickets: title must be one non-empty line" >&2; return 2; }
  case "$title$by$parent$touches" in *"
"*) echo "tickets: title, filed_by, parent and touches must each be one line" >&2; return 2 ;;
  esac
  dir="$(tk_dir)" || return
  case "$by" in review:*)
    [ -n "$parent" ] || { echo "tickets: a review-filed ticket needs its parent id" >&2; return 2; }
    n="$(grep -lFx "filed_by: $by" "$dir"/*.md 2>/dev/null | wc -l | tr -d ' ')"
    [ "$n" -lt "$TK_REVIEW_CAP" ] || {
      echo "tickets: review cap reached ($TK_REVIEW_CAP tickets from $by); put the rest in the review report" >&2
      return 3; }
    ;;
  esac
  now="$(tk_now)"
  id="$(date -u +%Y%m%d-%H%M%S)-$(od -An -N2 -tx1 /dev/urandom | tr -d ' \n')"
  f="$dir/$id.md"
  [ ! -e "$f" ] || { echo "tickets: id collision on $id, retry" >&2; return 3; }
  cat > "$f" <<TICKET
---
id: $id
title: $title
state: triage
priority: $prio
created: $now
filed_by: $by
parent: $parent
touches: $touches
criteria_sha:
---

## Goal

## Done when

## Out of scope

## Log
- $now created by $by (triage)
TICKET
  printf '%s\n' "$f"
}

# tk_ready_ok <file> — 0 if the ticket can go to ready-for-agent; otherwise
# 1 and one stderr line naming every missing piece.
tk_ready_ok() {
  local missing=""
  tk_section "$1" "Done when" | grep '^- \[[ xX]\] [^[:space:]]' >/dev/null \
    || missing="$missing 'Done when' needs at least one '- [ ] <check>' line;"
  tk_section "$1" "Out of scope" | grep '[^[:space:]]' >/dev/null \
    || missing="$missing 'Out of scope' is empty;"
  [ -n "$(tk_get "$1" touches)" ] \
    || missing="$missing 'touches' lists no paths;"
  [ -z "$missing" ] || { echo "tickets: not ready:$missing" >&2; return 1; }
}

# tk_criteria_sha <file> — short hash of "## Done when" with checkboxes
# normalized (indented ones too), so ticking a box never reads as editing the
# criteria.
tk_criteria_sha() {
  tk_section "$1" "Done when" | sed 's/^\([[:space:]]*\)- \[[ xX]\]/\1- [ ]/' | shasum -a 256 | cut -c1-16
}
