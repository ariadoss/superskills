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

# tk_transition_allowed <from> <to> — the state machine's only definition.
tk_transition_allowed() {
  case "$1>$2" in
    "triage>ready-for-agent"|"triage>ready-for-human"|"triage>done"|\
    "ready-for-agent>agent-working"|"ready-for-agent>done"|\
    "agent-working>agent-review"|"agent-working>ready-for-human"|"agent-working>ready-for-agent"|\
    "agent-review>agent-working"|"agent-review>ready-for-human"|"agent-review>ready-for-agent"|\
    "ready-for-human>ready-for-agent"|"ready-for-human>done") return 0 ;;
  esac
  return 1
}

_tk_active() { case "$1" in agent-working|agent-review) return 0 ;; esac; return 1; }

# tk_log <id> <actor> <text> — append one line to ## Log (always the last
# section). Newlines in the text become spaces: the log is one line per entry,
# and a note must not be able to add headings to the ticket.
tk_log() {
  local dir f; dir="$(tk_dir)" || return
  f="$dir/$1.md"
  [ -f "$f" ] || { echo "tickets: no ticket $1" >&2; return 2; }
  # An editor may have dropped the final newline; do not glue onto that line.
  [ -z "$(tail -c1 "$f")" ] || echo >> "$f"
  printf -- '- %s %s: %s\n' "$(tk_now)" "$2" "$(printf '%s' "$3" | tr '\r\n' '  ')" >> "$f"
}

# tk_move <id> <to> <actor> [note] — validated transition.
# Exit: 0 moved, 2 bad input / missing ticket, 3 refused by a rule.
tk_move() {
  local id="$1" to="$2" actor="$3" note="${4:-}" dir f from stamped
  dir="$(tk_dir)" || return
  f="$dir/$id.md"
  [ -f "$f" ] || { echo "tickets: no ticket $id" >&2; return 2; }
  from="$(tk_get "$f" state)"
  tk_transition_allowed "$from" "$to" || { echo "tickets: $id cannot go $from -> $to" >&2; return 3; }
  # Only a claim starts work: without its lock there is no owner or lease, the
  # overlap guard was never run, and the reaper would never see the ticket.
  if [ "$from>$to" = "ready-for-agent>agent-working" ] && [ ! -d "$dir/.locks/$id" ]; then
    echo "tickets: start $id with 'claim', not 'move'" >&2; return 3
  fi
  case "$to" in ready-for-human|done)
    [ -n "$note" ] || { echo "tickets: moving to $to needs a note" >&2; return 2; } ;;
  esac
  if [ "$to" = ready-for-agent ]; then
    tk_ready_ok "$f" || return 3
    case "$from" in triage|ready-for-human) tk_set "$f" criteria_sha "$(tk_criteria_sha "$f")" ;; esac
  fi
  case "$from>$to" in agent-working\>agent-review|agent-review\>ready-for-human)
    stamped="$(tk_get "$f" criteria_sha)"
    if [ -z "$stamped" ]; then
      echo "tickets: $id has no criteria stamp; promote it from triage or ready-for-human first" >&2
      return 3
    fi
    if [ "$stamped" != "$(tk_criteria_sha "$f")" ]; then
      echo "tickets: $id 'Done when' changed after promotion; send it to ready-for-human to change criteria" >&2
      return 3
    fi ;;
  esac
  if _tk_active "$from" && ! _tk_active "$to"; then rm -rf "$dir/.locks/$id"; fi
  tk_set "$f" state "$to"
  tk_log "$id" "$actor" "$from -> $to by $actor${note:+: $note}"
}

# tk_ls [state] — "<id>\t<state>\t<priority>\t<title>" per ticket, sorted by id.
tk_ls() {
  local dir f st; dir="$(tk_dir)" || return
  for f in "$dir"/*.md; do
    [ -f "$f" ] || continue
    st="$(tk_get "$f" state)"
    [ -z "${1:-}" ] || [ "$st" = "$1" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$(tk_get "$f" id)" "$st" "$(tk_get "$f" priority)" "$(tk_get "$f" title)"
  done | sort
}

# _tk_paths_overlap <a> <b> — equal, or one is a directory prefix of the other.
# A leading ./ or trailing / is ignored.
_tk_paths_overlap() {
  local a="${1#./}" b="${2#./}"
  a="${a%/}"; b="${b%/}"
  [ "$a" = "$b" ] && return 0
  case "$b" in "$a"/*) return 0 ;; esac
  case "$a" in "$b"/*) return 0 ;; esac
  return 1
}

# tk_touches_free <id> — 0 if no active ticket's touches overlap this one's.
# The body is a subshell so `set -f` stays local: splitting a touches list must
# never expand a path like app/[id] against the current directory.
tk_touches_free() (
  set -f
  dir="$(tk_dir)" || exit
  mine="$(tk_get "$dir/$1.md" touches)"
  set +f; files=("$dir"/*.md); set -f
  for f in "${files[@]}"; do
    [ "$f" = "$dir/$1.md" ] && continue
    _tk_active "$(tk_get "$f" state)" || continue
    other="$(tk_get "$f" touches)"
    for p in $mine; do for q in $other; do
      _tk_paths_overlap "$p" "$q" && exit 1
    done; done
  done
  exit 0
)

_tk_try_claim() { # <dir> <id> <actor>
  local f="$1/$2.md" lock="$1/.locks/$2"
  [ -f "$f" ] && [ "$(tk_get "$f" state)" = ready-for-agent ] || return 1
  tk_touches_free "$2" || return 1
  mkdir "$lock" 2>/dev/null || return 1
  printf '%s\n' "$3" > "$lock/owner"
  printf '%s\n' "$(( $(tk_epoch) + TK_LEASE_SECONDS ))" > "$lock/expires"
  # The state may have changed between the read above and winning mkdir.
  [ "$(tk_get "$f" state)" = ready-for-agent ] || { rm -rf "$lock"; return 1; }
  tk_move "$2" agent-working "$3" >/dev/null || { rm -rf "$lock"; return 1; }
}

# _tk_board_lock <dir> — serialize check-and-claim across processes, so the
# overlap guard cannot be passed by two claimers at once. A mutex older than
# 30 s (by the wall clock, never TK_NOW_EPOCH) is a crashed claimer's: clear it.
# So is one seen without its `at` stamp for 1 s running (crash between the
# mkdir and the write); the count restarts whenever a stamp is seen, so a long
# queue never clears a new holder's mutex.
_tk_board_lock() {
  local m="$1/.locks/.board" i=0 bare=0 at
  mkdir -p "$1/.locks"
  until mkdir "$m" 2>/dev/null; do
    at="$(cat "$m/at" 2>/dev/null)"
    if [ -n "$at" ]; then bare=0; else bare=$((bare + 1)); fi
    if { [ -n "$at" ] && [ $(( $(date -u +%s) - at )) -gt 30 ]; } \
      || [ "$bare" -gt 10 ]; then
      rm -rf "$m"; bare=0; continue
    fi
    i=$((i + 1)); [ "$i" -ge 50 ] && return 1
    sleep 0.1
  done
  date -u +%s > "$m/at"
}

# tk_claim <actor> [id] — claim one ticket (the given one, else the best
# candidate) and print its id. Exit 4 when nothing is claimable or the board
# stays busy for 5 s.
tk_claim() {
  local dir rc
  dir="$(tk_dir)" || return
  _tk_board_lock "$dir" || { echo "tickets: board busy, try again" >&2; return 4; }
  # `&& rc=0 || rc=$?` keeps a set -e caller from skipping the release.
  _tk_claim_locked "$dir" "$@" && rc=0 || rc=$?
  rm -rf "$dir/.locks/.board"
  return "$rc"
}

_tk_claim_locked() { # <dir> <actor> [id]
  local dir="$1" actor="$2" want="${3:-}" id
  if [ -n "$want" ]; then
    _tk_try_claim "$dir" "$want" "$actor" && { printf '%s\n' "$want"; return 0; }
    echo "tickets: $want is not claimable" >&2; return 4
  fi
  for id in $(tk_ls ready-for-agent | awk -F'\t' '{print $3"\t"$1}' | sort | cut -f2); do
    _tk_try_claim "$dir" "$id" "$actor" && { printf '%s\n' "$id"; return 0; }
  done
  echo "tickets: nothing claimable" >&2; return 4
}

# tk_renew <id> <actor> — push the lease out by TK_LEASE_SECONDS; owner only.
tk_renew() {
  local dir lock; dir="$(tk_dir)" || return; lock="$dir/.locks/$1"
  [ "$(cat "$lock/owner" 2>/dev/null)" = "$2" ] \
    || { echo "tickets: $2 does not hold $1" >&2; return 3; }
  printf '%s\n' "$(( $(tk_epoch) + TK_LEASE_SECONDS ))" > "$lock/expires"
}

# tk_reap — on demand only. Print each ticket returned to ready-for-agent
# because its lease expired; silently drop locks whose ticket is not active.
# It holds the board mutex: a claim in progress has made its lock but not yet
# moved the ticket, which would otherwise look like an orphan. Exit 4 if the
# board stays busy, 3 if a rule refused to requeue an expired ticket.
tk_reap() {
  local dir rc
  dir="$(tk_dir)" || return
  _tk_board_lock "$dir" || { echo "tickets: board busy, try again" >&2; return 4; }
  _tk_reap_locked "$dir" && rc=0 || rc=$?
  rm -rf "$dir/.locks/.board"
  return "$rc"
}

_tk_reap_locked() { # <dir>
  local dir="$1" lock id exp owner st now rc=0; now="$(tk_epoch)"
  for lock in "$dir"/.locks/*; do
    [ -d "$lock" ] || continue
    id="$(basename "$lock")"
    st="$(tk_get "$dir/$id.md" state 2>/dev/null)"
    if ! _tk_active "$st"; then rm -rf "$lock"; continue; fi
    exp="$(cat "$lock/expires" 2>/dev/null)"
    [ -n "$exp" ] && [ "$exp" -gt "$now" ] && continue
    owner="$(cat "$lock/owner" 2>/dev/null)"
    if tk_move "$id" ready-for-agent reaper "lease expired (owner ${owner:-unknown}, whose worker may still be running)" >/dev/null; then
      printf '%s\n' "$id"
    else
      rc=3
    fi
  done
  return "$rc"
}
