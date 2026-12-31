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

# Ticket text is bytes. Under a UTF-8 locale macOS awk, sort, tr and sed abort
# on one invalid byte, which emptied `ls` and truncated `log` with exit 0.
export LC_ALL=C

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

# _tk_common_config <common dir> <key> — read the repo's own config. With
# extensions.worktreeConfig (sparse checkout turns it on) git moves core.bare
# and core.worktree into config.worktree.
_tk_common_config() {
  git config --file "$1/config.worktree" "$2" 2>/dev/null \
    || git config --file "$1/config" "$2" 2>/dev/null
}

# _tk_main_root — print the directory that holds the shared board: the main
# worktree's root. The git common dir is <root>/.git only in a plain checkout;
# a submodule's lives under the superproject's .git/modules and records its
# working tree in core.worktree.
_tk_main_root() {
  local common gitdir wt
  common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
    || { echo "tickets: not inside a git repository" >&2; return 2; }
  case "$common" in */.git) dirname "$common"; return ;; esac
  wt="$(_tk_common_config "$common" core.worktree)"
  if [ -n "$wt" ]; then ( cd "$common" && cd "$wt" && pwd -P ); return; fi
  # Bare repo with linked worktrees: they share the directory around it.
  if [ "$(_tk_common_config "$common" core.bare)" = true ]; then
    dirname "$common"; return
  fi
  gitdir="$(git rev-parse --path-format=absolute --git-dir 2>/dev/null)"
  [ "$gitdir" = "$common" ] && git rev-parse --show-toplevel 2>/dev/null && return
  echo "tickets: cannot find the main worktree; set TICKETS_DIR" >&2; return 2
}

# tk_dir — print the board directory, creating it (and .locks/) if needed.
tk_dir() {
  local d root
  if [ -n "${TICKETS_DIR:-}" ]; then
    d="$TICKETS_DIR"
  else
    root="$(_tk_main_root)" || return 2
    d="$root/.superpowers/tickets"
  fi
  mkdir -p "$d/.locks" || return 2
  [ -f "$d/.gitignore" ] || printf '*\n' > "$d/.gitignore"
  printf '%s\n' "$d"
}

# _tk_valid_id <id> — an id names one file in the board, never a path.
_tk_valid_id() {
  case "$1" in ""|*/*|.*) echo "tickets: bad ticket id '$1'" >&2; return 2 ;; esac
}

# _tk_files <dir> — set TK_FILES to the readable ticket files; 1 if none. awk
# aborts on a dangling link or unreadable file, which would blank the board.
_tk_files() {
  local f
  TK_FILES=()
  for f in "$1"/*.md; do
    [ -f "$f" ] && [ -r "$f" ] && TK_FILES[${#TK_FILES[@]}]="$f"
  done
  [ "${#TK_FILES[@]}" -gt 0 ]
}

# tk_get <file> <key> — value of a front-matter key (empty if absent).
tk_get() {
  awk -v k="$2" '
    NR==1 && $0=="---" { f=1; next }
    f && $0=="---"     { exit }
    f && index($0, k": ")==1 { print substr($0, length(k)+3); exit }
  ' "$1"
}

# tk_set <file> <key> <value> — set one front-matter line, inserting it if the
# key is missing. Exit 2, file untouched, when there is no front matter.
tk_set() {
  local tmp="$1.tmp.$$"
  awk -v k="$2" -v v="$3" '
    NR==1 && $0=="---" { f=1; print; next }
    f && $0=="---"     { if (!done) print k": "v; done=1; closed=1; f=0; print; next }
    f && (index($0, k": ")==1 || $0==k":") { print k": "v; done=1; next }
    { print }
    END { exit !closed }
  ' "$1" > "$tmp" || {
    rm -f "$tmp"; echo "tickets: cannot set '$2': $1 has no front matter" >&2; return 2; }
  mv "$tmp" "$1"
}

# tk_section <file> <heading> — body lines under "## <heading>", blank lines
# dropped. A "## " line inside a ``` or ~~~ fence is content, not a heading.
tk_section() {
  awk -v h="## $2" '
    {
      line=$0; sub(/^[ \t]+/, "", line)
      if (match(line, /^(```+|~~~+)/)) {
        run=substr(line, 1, RLENGTH); rest=substr(line, RLENGTH+1)
        if (fence=="") fence=run
        else if (index(run, fence)==1 && rest ~ /^[ \t]*$/) fence=""
        if (f && NF) print
        next
      }
    }
    fence=="" && $0==h   { f=1; next }
    f && fence=="" && /^## / { exit }
    f && NF
  ' "$1"
}

# tk_new <title> <priority> <filed_by> [parent] [touches] — create a triage
# ticket and print its path. filed_by is "planner", "human" or "review:<id>".
tk_new() {
  local title="$1" prio="$2" by="$3" parent="${4:-}" touches="${5:-}" dir
  case "$prio" in P0|P1|P2|P3) ;; *)
    echo "tickets: priority must be P0-P3, got '$prio'" >&2; return 2 ;;
  esac
  [ -n "$title" ] || { echo "tickets: title must be one non-empty line" >&2; return 2; }
  case "$title$by$parent$touches" in *"
"*) echo "tickets: title, filed_by, parent and touches must each be one line" >&2; return 2 ;;
  esac
  dir="$(tk_dir)" || return
  case "$by" in
    review:*)
      [ -n "$parent" ] || { echo "tickets: a review-filed ticket needs its parent id" >&2; return 2; }
      # Count and create in one step, or findings filed at once all pass the cap.
      _tk_locked "$dir" _tk_new_review "$dir" "$title" "$prio" "$by" "$parent" "$touches" ;;
    *) _tk_write_ticket "$dir" "$title" "$prio" "$by" "$parent" "$touches" ;;
  esac
}

_tk_new_review() { # <dir> <title> <priority> <filed_by> <parent> <touches>
  local n
  n="$(grep -lFx "filed_by: $4" "$1"/*.md 2>/dev/null | wc -l | tr -d ' ')"
  [ "$n" -lt "$TK_REVIEW_CAP" ] || {
    echo "tickets: review cap reached ($TK_REVIEW_CAP tickets from $4); put the rest in the review report" >&2
    return 3; }
  _tk_write_ticket "$@"
}

_tk_write_ticket() { # <dir> <title> <priority> <filed_by> <parent> <touches>
  local dir="$1" title="$2" prio="$3" by="$4" parent="$5" touches="$6" id f now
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
  tk_section "$1" "Goal" | grep '[^[:space:]]' >/dev/null \
    || missing="$missing 'Goal' is empty;"
  tk_section "$1" "Done when" | grep '^- \[[ xX]\] [^[:space:]]' >/dev/null \
    || missing="$missing 'Done when' needs at least one '- [ ] <check>' line;"
  tk_section "$1" "Out of scope" | grep '[^[:space:]]' >/dev/null \
    || missing="$missing 'Out of scope' is empty;"
  case "$(tk_get "$1" touches)" in
    "") missing="$missing 'touches' lists no paths;" ;;
    *","*|*"*"*|*"?"*) missing="$missing 'touches' takes space-separated literal paths, no ',' '*' or '?';" ;;
  esac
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
  _tk_valid_id "${1:-}" || return
  local dir; dir="$(tk_dir)" || return
  _tk_locked "$dir" _tk_log "$dir" "$@"
}

_tk_log() { # <dir> <id> <actor> <text>; caller holds the board mutex
  local f="$1/$2.md"
  [ -f "$f" ] || { echo "tickets: no ticket $2" >&2; return 2; }
  # An editor may have dropped the final newline; do not glue onto that line.
  [ -z "$(tail -c1 "$f")" ] || echo >> "$f"
  printf -- '- %s %s: %s\n' "$(tk_now)" "$3" "$(printf '%s' "$4" | tr '\r\n' '  ')" >> "$f"
}

# tk_move <id> <to> <actor> [note] — validated transition.
# Exit: 0 moved, 2 bad input / missing ticket, 3 refused by a rule.
tk_move() {
  _tk_valid_id "${1:-}" || return
  local dir; dir="$(tk_dir)" || return
  _tk_locked "$dir" _tk_move "$dir" "$@"
}

_tk_move() { # <dir> <id> <to> <actor> [note]; caller holds the board mutex
  local dir="$1" id="$2" to="$3" actor="$4" note="${5:-}" f from stamped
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
    case "$from" in triage|ready-for-human)
      tk_set "$f" criteria_sha "$(tk_criteria_sha "$f")" || return ;;
    esac
  fi
  case "$from>$to" in agent-working\>agent-review|agent-review\>ready-for-human)
    stamped="$(tk_get "$f" criteria_sha)"
    # agent-review>ready-for-human is this gated move, so name the two-step route.
    local route="move it to ready-for-human"
    [ "$from" != agent-review ] || route="move it to agent-working first, then to ready-for-human"
    if [ -z "$stamped" ]; then
      echo "tickets: $id has no criteria stamp; $route, and promote it from there" >&2
      return 3
    fi
    if [ "$stamped" != "$(tk_criteria_sha "$f")" ]; then
      echo "tickets: $id 'Done when' changed after promotion; $route to change criteria" >&2
      return 3
    fi ;;
  esac
  tk_set "$f" state "$to" || return
  if _tk_active "$from" && ! _tk_active "$to"; then rm -rf "$dir/.locks/$id"; fi
  _tk_log "$dir" "$id" "$actor" "$from -> $to by $actor${note:+: $note}"
}

# tk_ls [state] — "<id>\t<state>\t<priority>\t<title>" per ticket, sorted by id.
# One awk pass over the board, however many tickets it holds.
tk_ls() {
  local dir; dir="$(tk_dir)" || return
  _tk_files "$dir" || return 0
  awk -v want="${1:-}" '
    function emit() {
      if (seen && (want=="" || v["state"]==want))
        printf "%s\t%s\t%s\t%s\n", v["id"], v["state"], v["priority"], v["title"]
    }
    FNR==1 { emit(); seen=1; split("", v); fm=($0=="---"); next }
    fm && $0=="---" { fm=0 }
    fm && (i=index($0, ": ")) { k=substr($0, 1, i-1); if (!(k in v)) v[k]=substr($0, i+2) }
    END { emit() }
  ' "${TK_FILES[@]}" | sort
}

# _tk_free <dir> [id] — the overlap guard, in one pass over the board. Print
# "<priority>\t<id>" for each ready-for-agent ticket (or for <id>, whatever its
# state) whose touches are clear of every OTHER active ticket. Two paths clash
# when equal or one is a directory prefix of the other; "." is the whole repo;
# ./ and doubled or trailing slashes are ignored, and so is case (macOS file
# systems ignore it too). Paths are split by awk, so app/[id] is never globbed.
_tk_free() {
  local dir="$1" want="${2:-}"
  _tk_files "$dir" || return 0
  awk -v want="$want" '
    function norm(p) {
      p=tolower(p); gsub(/\/+/, "/", p)
      while (sub(/^\.\//, "", p)) ;
      while (sub(/\/\.\//, "/", p)) ;
      sub(/\/\.$/, "", p); sub(/\/$/, "", p)
      return p=="" ? "." : p
    }
    function clash(a, b) {
      return a=="." || b=="." || a==b || index(b, a "/")==1 || index(a, b "/")==1
    }
    FNR==1 {
      n++; id=FILENAME; sub(/.*\//, "", id); sub(/\.md$/, "", id)
      name[n]=id; fm=($0=="---"); next
    }
    fm && $0=="---" { fm=0 }
    fm && index($0, "state: ")==1    { state[n]=substr($0, 8) }
    fm && index($0, "priority: ")==1 { prio[n]=substr($0, 11) }
    fm && index($0, "touches: ")==1  { touches[n]=substr($0, 10) }
    END {
      for (i=1; i<=n; i++) {
        if (state[i]!="agent-working" && state[i]!="agent-review") continue
        c=split(touches[i], t, " ")
        for (j=1; j<=c; j++) { held++; path[held]=norm(t[j]); by[held]=name[i] }
      }
      for (i=1; i<=n; i++) {
        if (want!="" ? name[i]!=want : state[i]!="ready-for-agent") continue
        c=split(touches[i], t, " "); busy=0
        for (j=1; j<=c && !busy; j++) {
          p=norm(t[j])
          for (h=1; h<=held; h++)
            if (by[h]!=name[i] && clash(p, path[h])) { busy=1; break }
        }
        if (!busy) printf "%s\t%s\n", prio[i], name[i]
      }
    }
  ' "${TK_FILES[@]}"
}

# tk_touches_free <id> — 0 if no active ticket's touches overlap this one's.
tk_touches_free() {
  local dir; dir="$(tk_dir)" || return
  [ -n "$(_tk_free "$dir" "$1")" ]
}

_tk_try_claim() { # <dir> <id> <actor>; caller holds the mutex and ran _tk_free
  local f="$1/$2.md" lock="$1/.locks/$2"
  [ -f "$f" ] && [ "$(tk_get "$f" state)" = ready-for-agent ] || return 1
  mkdir "$lock" 2>/dev/null || return 1
  printf '%s\n' "$3" > "$lock/owner"
  printf '%s\n' "$(( $(tk_epoch) + TK_LEASE_SECONDS ))" > "$lock/expires"
  _tk_move "$1" "$2" agent-working "$3" >/dev/null || { rm -rf "$lock"; return 1; }
}

# The board mutex (.locks/.board) serializes every check-then-write. It holds
# `at` (wall-clock stamp, never TK_NOW_EPOCH), `owner` (its holder's token) and
# `pid`. A mutex whose holder process is alive is never cleared, however old.
# Otherwise one older than 30 s is a crashed holder's: clear it. So is one seen
# without its stamp for 1 s running (crash between the mkdir and the write);
# the count restarts whenever a stamp is seen, so a long queue never clears a
# new holder's mutex.

# _tk_break_stale <mutex> <stamp seen> — remove a stale mutex. .board.break lets
# one waiter at a time do it, and the stamp is re-read inside, so a second
# waiter cannot delete the mutex the first one has since taken.
_tk_break_stale() {
  local b="$1.break"
  if ! mkdir "$b" 2>/dev/null; then
    # A breaker that crashed leaves this behind; it is only ever held for ms.
    [ -z "$(find "$b" -maxdepth 0 -mmin +1 2>/dev/null)" ] || rmdir "$b" 2>/dev/null
    return 1
  fi
  [ "$(cat "$1/at" 2>/dev/null)" != "$2" ] || rm -rf "$1"
  rmdir "$b"
}

# _tk_holder_alive <mutex> — 0 if the recorded holder process still runs.
_tk_holder_alive() {
  local pid; pid="$(cat "$1/pid" 2>/dev/null)"
  # kill -0 0 and non-numbers must not count as a live holder.
  case "$pid" in ""|0*|*[!0-9]*) return 1 ;; esac
  kill -0 "$pid" 2>/dev/null
}

_tk_board_lock() { # <dir>
  local m="$1/.locks/.board" i=0 bare=0 at stale
  mkdir -p "$1/.locks"
  until mkdir "$m" 2>/dev/null; do
    at="$(cat "$m/at" 2>/dev/null)"
    if [ -n "$at" ]; then bare=0; else bare=$((bare + 1)); fi
    stale=""
    # A non-number would be run as code by $(( )); treat it as long expired.
    case "$at" in
      "") [ "$bare" -le 10 ] || stale=1 ;;
      *[!0-9]*) stale=1 ;;
      *) [ $(( $(date -u +%s) - at )) -le 30 ] || stale=1 ;;
    esac
    if [ -n "$stale" ] && ! _tk_holder_alive "$m" && _tk_break_stale "$m" "$at"; then bare=0; continue; fi
    i=$((i + 1)); [ "$i" -ge 50 ] && return 1
    sleep 0.1
  done
  TK_LOCK_TOKEN="$$.$RANDOM$RANDOM"
  printf '%s\n' "$TK_LOCK_TOKEN" > "$m/owner"
  # $$ names the parent shell inside a subshell; ask a child for its parent.
  ( exec sh -c 'echo "$PPID"' ) > "$m/pid"
  date -u +%s > "$m/at"
}

# _tk_board_unlock <dir> — release the mutex only if it is still ours.
_tk_board_unlock() {
  local m="$1/.locks/.board"
  [ "$(cat "$m/owner" 2>/dev/null)" != "$TK_LOCK_TOKEN" ] || rm -rf "$m"
}

# _tk_locked <dir> <function> [args...] — run it holding the board mutex.
# Exit 4 if the board stays busy for 5 s. Functions run this way must not call
# the public (locking) commands, and must check their own errors: set -e is off
# inside them.
_tk_locked() {
  local dir="$1" rc; shift
  _tk_board_lock "$dir" || { echo "tickets: board busy, try again" >&2; return 4; }
  # `&& rc=0 || rc=$?` keeps a set -e caller from skipping the release.
  "$@" && rc=0 || rc=$?
  _tk_board_unlock "$dir"
  return "$rc"
}

# tk_claim <actor> [id] — claim one ticket (the given one, else the best
# candidate) and print its id. Exit 4 when nothing is claimable or the board
# stays busy for 5 s.
tk_claim() {
  local dir
  if [ $# -ge 2 ] && [ -z "$2" ]; then echo "tickets: empty ticket id" >&2; return 2; fi
  dir="$(tk_dir)" || return
  _tk_locked "$dir" _tk_claim_locked "$dir" "$@"
}

_tk_claim_locked() { # <dir> <actor> [id]
  local dir="$1" actor="$2" want="${3:-}" id
  if [ -n "$want" ]; then
    [ -n "$(_tk_free "$dir" "$want")" ] && _tk_try_claim "$dir" "$want" "$actor" \
      && { printf '%s\n' "$want"; return 0; }
    echo "tickets: $want is not claimable" >&2; return 4
  fi
  for id in $(_tk_free "$dir" | sort | cut -f2); do
    _tk_try_claim "$dir" "$id" "$actor" && { printf '%s\n' "$id"; return 0; }
  done
  echo "tickets: nothing claimable" >&2; return 4
}

# tk_renew <id> <actor> — push the lease out by TK_LEASE_SECONDS; owner only,
# and only while the ticket is active.
tk_renew() {
  _tk_valid_id "${1:-}" || return
  local dir; dir="$(tk_dir)" || return
  _tk_locked "$dir" _tk_renew_locked "$dir" "$@"
}

_tk_renew_locked() { # <dir> <id> <actor>
  local lock="$1/.locks/$2" st
  [ "$(cat "$lock/owner" 2>/dev/null)" = "$3" ] \
    || { echo "tickets: $3 does not hold $2" >&2; return 3; }
  st="$(tk_get "$1/$2.md" state 2>/dev/null)"
  _tk_active "$st" || { echo "tickets: $2 is not active (${st:-missing})" >&2; return 3; }
  printf '%s\n' "$(( $(tk_epoch) + TK_LEASE_SECONDS ))" > "$lock/expires"
}

# tk_reap — on demand only. Print each ticket returned to ready-for-agent
# because its lease expired; silently drop locks whose ticket is not active.
# It holds the board mutex: a claim in progress has made its lock but not yet
# moved the ticket, which would otherwise look like an orphan. Exit 4 if the
# board stays busy, 3 if a rule refused to requeue an expired ticket.
tk_reap() {
  local dir; dir="$(tk_dir)" || return
  _tk_locked "$dir" _tk_reap_locked "$dir"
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
    if _tk_move "$dir" "$id" ready-for-agent reaper "lease expired (owner ${owner:-unknown}, whose worker may still be running)" >/dev/null; then
      printf '%s\n' "$id"
    else
      rc=3
    fi
  done
  return "$rc"
}
