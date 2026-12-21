# Markdown Ticket Board Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-development (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give superskills agents a markdown-file ticket board. It has a state machine, an atomic claim with a lease, a queue of items waiting on a human, reviewer-filed follow-up tickets with a cap, and a checkable "Done when" line on every plan task and ticket. Nothing runs on a timer.

**Architecture:** A ticket is one markdown file with YAML-style front matter, stored in a git-ignored `.superpowers/tickets/` directory in the **main** worktree so every linked worktree sees the same board. A sourceable bash library (`skills/tickets/scripts/tickets-lib.sh`) owns every rule: transitions, readiness, the `mkdir` claim, the lease, the reaper, the review cap and the criteria hash. A thin CLI (`skills/tickets/scripts/tickets`) exposes it, and a new `/tickets` skill tells a controller session how to run planner, worker and reviewer roles on demand. Separately, `/write-plan` and `/verify` gain a per-task `Done when` line.

**Tech Stack:** bash 3.2 (macOS default, so no associative arrays and no `${x,,}`), awk, `shasum`, git ≥ 2.31 (`rev-parse --path-format`), bats-core.

**Assumptions:**
- Tickets are **untracked** by default: a self-ignoring `.gitignore` sits in the tickets directory, the same pattern as `.superpowers/sdd/`. Basis: the skill runs in public repos such as kipsaas and kiption, which must never commit TODOs. Reversible (delete the `.gitignore`).
- The library lives **skill-local** (`skills/tickets/scripts/`), not in `scripts/lib/`. Basis: `subagent-driven-development` keeps its helpers in `skills/subagent-driven-development/scripts/` so they resolve in plugin installs and other repos, and no `setup` code shares this logic. Reversible.
- **Only the controller session** runs ticket transitions. Workers in worktrees report back, and the controller moves the ticket. Basis: Cursor found that workers coordinating among themselves through a shared file failed, while a planner/worker/judge split worked ("Scaling long-running autonomous coding", cursor.com/blog/scaling-agents, Jan 2026, checked against the source). Reversible.
- The lease defaults to 8 h (`TK_LEASE_SECONDS=28800`), and the controller renews it right before dispatching a worker (review decision R5) and the review cap to 3 tickets per reviewed ticket (`TK_REVIEW_CAP=3`). Basis: a judgment call with no evidence behind it, which is why both are environment overrides. Reversible.
- There is **no cron, tick, hook or CI workflow.** The board advances only when a session runs `/tickets`. Basis: the owner's global rule against recurring cost. Reversible only with the owner's explicit yes.
- "Merged" is not an agent state. A passed review goes to `ready-for-human` ("PR ready to merge"), and the human moves it to `done`. Basis: agents never merge PRs here. Reversible.

**Research grounding** (read 2026-12-06; three sources re-checked against the source text, the rest from abstracts or search summaries as marked):
- Anthropic, "Effective harnesses for long-running agents" (2025): an external feature list whose criteria agents may not edit, only flip; one feature at a time; agents declaring done too early was the main failure. → criteria hash, one ticket per worker, a `Done when` gate.
- Cursor, "Scaling long-running autonomous coding" (2026, verified): with flat locking, twenty agents "slow down to the effective throughput of two or three"; planner/worker/judge "solved most of our coordination problems". → controller-only transitions, workers never coordinate.
- CooperBench, Khatua et al., arXiv 2601.13295 (2026, verified): two agents on paired tasks score about 30% lower than one agent doing both. → a `touches` overlap guard so overlapping tickets never run at once.
- Zhang et al., "Rethinking Verification in Agent Harnesses", arXiv 2610.34577 (2026, verified): an independent critic adds 3.9–6.6 points on SWE-bench Verified at 1.00–1.04× cost. → a fresh-context reviewer gates `agent-review`.
- HiL-Bench, arXiv 2604.09408 (search summary only): agents fail both by guessing and by over-escalating. → a `ready-for-human` note must hold the question, what was tried and the default the agent would take, and escalation is only for gaps the repo cannot answer.
- Not found in any source: evidence on reviewers who flood the board with follow-ups. The cap and the `triage` state are our own guard and should be measured.

---

## Scope and ordering

These are three independent pieces, ordered so that each phase ships on its own:

- **Phase 1 (Tasks 1–7): the board library and CLI.** Usable alone: any session can file a `ready-for-human` item and run `tickets human` to see the queue.
- **Phase 2 (Tasks 8–9): `Done when` lines in `/write-plan` and `/verify`.** Skill text only, with no dependency on Phase 1.
- **Phase 3 (Tasks 10–12): the `/tickets` skill and its wiring.** Depends on Phase 1.

Ship Phases 1 and 2 even if Phase 3 slips.

**Trust boundary:** none crossed. Everything is local files written by local agent sessions, with no network, auth or untrusted input beyond the user's own repo. Ticket text is never `eval`'d or sourced; values are read with `awk` and written back through a single field-replace function. One task (Task 2) still guards against a title holding a newline, which would corrupt the front matter.

## Ticket format (the contract every task below uses)

Path: `<main-worktree>/.superpowers/tickets/<id>.md`, with `<id>` = `YYYYMMDD-HHMMSS-<4 hex>` (sortable by creation time, no shared counter to lock).

```markdown
---
id: 20261206-153012-ab12
title: Add retry to the export job
state: triage
priority: P2
created: 2026-12-06T15:30:12Z
filed_by: planner
parent:
touches: scripts/export.sh tests/export.bats
criteria_sha:
---

## Goal
One outcome, in a sentence or two. A reviewer-filed ticket cites file:line evidence here.

## Done when
- [ ] `bats tests/export.bats` passes
- [ ] a failed upload retries 3 times, then exits 1 (test: "export retries then fails")

## Out of scope
Changing the upload client.

## Log
- 2026-12-06T15:30:12Z created by planner (triage)
```

States and allowed transitions (`tk_transition_allowed` is the single source):

| from | to |
|---|---|
| triage | ready-for-agent, ready-for-human, done |
| ready-for-agent | agent-working, done |
| agent-working | agent-review, ready-for-human, ready-for-agent |
| agent-review | agent-working, ready-for-human, ready-for-agent |
| ready-for-human | ready-for-agent, done |
| done | none (terminal) |

Rules the library enforces:
1. **Readiness:** going to `ready-for-agent` needs at least one `- [ ]` item under `## Done when`, non-empty `## Out of scope` and a non-empty `touches`.
2. **Criteria lock:** when a ticket enters `ready-for-agent` from `triage` or `ready-for-human`, the library stamps `criteria_sha`, a hash of `## Done when` taken with the checkboxes normalized so that ticking them does not change it. A move to `agent-review`, and a move from `agent-review` to `ready-for-human`, is refused if the hash differs or the stamp is empty (fail closed). Only a planner or human path (back through `ready-for-human`) can change the criteria.
3. **Notes:** moves to `ready-for-human` or `done` need a non-empty note, which is appended to `## Log`.
4. **Claim:** a board-wide `mkdir .locks/.board` mutex serializes check-and-claim (5 s spin, then exit 4; a mutex older than 30 s is cleared), and `mkdir .locks/<id>` decides the winner (atomic on POSIX; macOS has no `flock`). The lock holds `owner` and `expires` (epoch). It is released when the ticket leaves `agent-working` or `agent-review` for any state outside those two.
5. **Overlap:** a ticket is not claimable while any `agent-working` or `agent-review` ticket has a `touches` path equal to, or a directory prefix of, one of its own (and vice versa).
6. **Review cap:** `tk_new` with `filed_by: review:<id>` needs a `parent`, starts in `triage`, and fails once `TK_REVIEW_CAP` tickets already carry that `filed_by`.
7. **Reaper:** `tk_reap` (on demand only) returns an expired lease's ticket to `ready-for-agent` with a log line, and removes locks whose ticket is no longer active.

## File Structure

| File | Responsibility (one reason to change) | Seam |
|---|---|---|
| `skills/tickets/scripts/tickets-lib.sh` (create) | All board rules: location, parse and write, readiness, transitions, claim, lease, reap, cap | sourceable `tk_*` functions; every one takes or derives the dir through `tk_dir` |
| `skills/tickets/scripts/tickets` (create) | Argument parsing and dispatch only | `tickets <subcommand> [args]`, exit codes 0/2/3/4 |
| `skills/tickets/SKILL.md` (create) | Agent procedure: roles, when to file, escalate and review | calls the CLI by path |
| `tests/tickets-lib.bats` (create) | Hermetic unit tests of the library | `TICKETS_DIR=$BATS_TEST_TMPDIR/...`, `TK_NOW_EPOCH` |
| `tests/tickets-cli.bats` (create) | CLI dispatch, exit codes, worktree-shared location | runs the script in a temp git repo |
| `skills/write-plan/SKILL.md` (modify) | adds the per-task `Done when` block | template text |
| `skills/verify/SKILL.md` (modify) | adds the "Done when checks" key pattern | text |
| `scripts/lib/skills-lib.sh:34` (modify) | adds `tickets` to `PACK_CODING_REPO` | pinned by `tests/profiles.bats` |
| `README.md:39` and the command table near `:161` (modify) | lists `/tickets` | `tests/readme-skills.bats` |

**DRY:** the workspace pattern (a self-ignoring `.gitignore` under `.superpowers/`) is copied from `skills/subagent-driven-development/scripts/sdd-workspace`, which it does not import because it resolves a different root (the main worktree, not `--show-toplevel`). That small duplication is accepted and noted in a comment. Worktree creation reuses `/worktrees` and the Agent tool's `isolation: "worktree"`. Review reuses `/review`, with `/basic-review` as the fallback. Nothing in this plan re-implements either.
**YAGNI:** no IDs beyond the timestamp, no assignee field beyond the lock owner, no labels, no due dates, no web UI, no GitHub sync.

---

## Phase 1: board library and CLI

### Task 1: Location, front-matter read/write, section read

**Files:**
- Create: `skills/tickets/scripts/tickets-lib.sh`
- Create: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests**

```bash
#!/usr/bin/env bats
# Unit tests for skills/tickets/scripts/tickets-lib.sh. Hermetic: every test
# gets its own TICKETS_DIR under BATS_TEST_TMPDIR and a fixed clock.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export TICKETS_DIR="$BATS_TEST_TMPDIR/board"
  export TK_NOW_EPOCH=1765035012   # 2025-12-06T15:30:12Z
  # shellcheck source=../skills/tickets/scripts/tickets-lib.sh
  source "$REPO_ROOT/skills/tickets/scripts/tickets-lib.sh"
}

write_fixture() { # <id> <state> <extra front-matter lines...>
  local id="$1" state="$2"; shift 2
  mkdir -p "$TICKETS_DIR"
  {
    printf -- '---\nid: %s\ntitle: fixture %s\nstate: %s\npriority: P2\n' "$id" "$id" "$state"
    printf 'created: 2025-12-06T15:30:12Z\nfiled_by: planner\nparent:\n'
    for l in "$@"; do printf '%s\n' "$l"; done
    printf -- '---\n\n## Goal\ng\n\n## Done when\n- [ ] `true` exits 0\n\n## Out of scope\nnothing\n\n## Log\n- created\n'
  } > "$TICKETS_DIR/$id.md"
}

@test "tk_dir honours TICKETS_DIR and makes the board self-ignoring" {
  run tk_dir
  [ "$status" -eq 0 ] || false
  [ "$output" = "$TICKETS_DIR" ] || { echo "got: $output"; return 1; }
  [ "$(cat "$TICKETS_DIR/.gitignore")" = "*" ] || false
  [ -d "$TICKETS_DIR/.locks" ] || false
}

@test "tk_get reads a front-matter key and stops at the closing fence" {
  write_fixture T1 triage "touches: a b"
  [ "$(tk_get "$TICKETS_DIR/T1.md" touches)" = "a b" ] || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = "triage" ] || false
  [ -z "$(tk_get "$TICKETS_DIR/T1.md" Goal)" ] || false
}

@test "tk_set rewrites one key and leaves the body untouched" {
  write_fixture T1 triage "touches: a"
  local before_body; before_body="$(sed -n '/^## Goal/,$p' "$TICKETS_DIR/T1.md")"
  tk_set "$TICKETS_DIR/T1.md" state agent-working
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = "agent-working" ] || false
  [ "$(sed -n '/^## Goal/,$p' "$TICKETS_DIR/T1.md")" = "$before_body" ] || false
}

@test "tk_set fills an empty key" {
  write_fixture T1 triage "touches: a" "criteria_sha:"
  tk_set "$TICKETS_DIR/T1.md" criteria_sha abc123
  [ "$(tk_get "$TICKETS_DIR/T1.md" criteria_sha)" = "abc123" ] || false
}

@test "tk_section prints only the lines under one heading" {
  write_fixture T1 triage "touches: a"
  run tk_section "$TICKETS_DIR/T1.md" "Done when"
  [ "$output" = '- [ ] `true` exits 0' ] || { echo "got: $output"; return 1; }
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: FAIL, `source: ... tickets-lib.sh: No such file or directory`

- [ ] **Step 3: Write the minimal implementation**

```bash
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
```

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `5 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: board location and front-matter read/write"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 5 tests, 0 failures

### Task 2: Create tickets, with the review cap

**Files:**
- Modify: `skills/tickets/scripts/tickets-lib.sh`
- Modify: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests** (append)

```bash
@test "tk_new writes a triage ticket with the full skeleton and prints its path" {
  run tk_new "Add retry" P1 planner "" "scripts/x.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local f="$output"
  [ -f "$f" ] || false
  [ "$(tk_get "$f" state)" = triage ] || false
  [ "$(tk_get "$f" priority)" = P1 ] || false
  [ "$(tk_get "$f" touches)" = "scripts/x.sh" ] || false
  [ "$(tk_get "$f" id).md" = "$(basename "$f")" ] || false
  for h in "## Goal" "## Done when" "## Out of scope" "## Log"; do
    grep -qx "$h" "$f" || { echo "missing $h"; return 1; }
  done
}

@test "tk_new rejects a priority outside P0-P3" {
  run tk_new "x" P9 planner
  [ "$status" -eq 2 ] || false
}

@test "tk_new rejects a multi-line title (it would break the front matter)" {
  run tk_new "$(printf 'a\nstate: done')" P2 planner
  [ "$status" -eq 2 ] || false
  [ -z "$(ls "$TICKETS_DIR"/*.md 2>/dev/null)" ] || false
}

@test "a review-filed ticket needs a parent" {
  run tk_new "finding" P2 review:T1
  [ "$status" -eq 2 ] || false
}

@test "the review cap stops the fourth ticket from one review" {
  export TK_REVIEW_CAP=3
  for i in 1 2 3; do tk_new "finding $i" P2 review:T1 T1 >/dev/null; done
  run tk_new "finding 4" P2 review:T1 T1
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"review cap reached"* ]] || { echo "$output"; return 1; }
  run tk_new "other review" P2 review:T2 T2
  [ "$status" -eq 0 ] || false
}

@test "two tickets made in the same second get different ids" {
  local a b
  a="$(tk_new one P2 planner)"; b="$(tk_new two P2 planner)"
  [ "$a" != "$b" ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: the six new tests FAIL with `tk_new: command not found`

- [ ] **Step 3: Write the minimal implementation** (append to the library)

```bash
# tk_new <title> <priority> <filed_by> [parent] [touches] — create a triage
# ticket and print its path. filed_by is "planner", "human" or "review:<id>".
tk_new() {
  local title="$1" prio="$2" by="$3" parent="${4:-}" touches="${5:-}" dir id f now n
  case "$prio" in P0|P1|P2|P3) ;; *)
    echo "tickets: priority must be P0-P3, got '$prio'" >&2; return 2 ;;
  esac
  case "$title" in ""|*"
"*) echo "tickets: title must be one non-empty line" >&2; return 2 ;;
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
  cat > "$f" <<EOF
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
EOF
  printf '%s\n' "$f"
}
```

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `11 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: create tickets, cap reviewer-filed follow-ups"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 11 tests, 0 failures

### Task 3: Readiness check and criteria hash

**Files:**
- Modify: `skills/tickets/scripts/tickets-lib.sh`
- Modify: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests** (append)

```bash
@test "a complete ticket is ready" {
  write_fixture T1 triage "touches: a"
  run tk_ready_ok "$TICKETS_DIR/T1.md"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "readiness names every missing piece at once" {
  mkdir -p "$TICKETS_DIR"
  printf -- '---\nid: T2\nstate: triage\ntouches:\n---\n\n## Goal\ng\n\n## Done when\n\n## Out of scope\n\n## Log\n' > "$TICKETS_DIR/T2.md"
  run tk_ready_ok "$TICKETS_DIR/T2.md"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"Done when"* ]] || false
  [[ "$output" == *"Out of scope"* ]] || false
  [[ "$output" == *"touches"* ]] || false
}

@test "ticking a Done-when box does not change the criteria hash" {
  write_fixture T1 triage "touches: a"
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/T1.md")"
  sed -i.bak 's/^- \[ \]/- [x]/' "$TICKETS_DIR/T1.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" = "$before" ] || false
}

@test "rewording a Done-when check changes the criteria hash" {
  write_fixture T1 triage "touches: a"
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/T1.md")"
  sed -i.bak 's/exits 0/prints ok/' "$TICKETS_DIR/T1.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" != "$before" ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: the four new tests FAIL with `command not found`

- [ ] **Step 3: Write the minimal implementation** (append)

```bash
# tk_ready_ok <file> — 0 if the ticket can go to ready-for-agent; otherwise
# 1 and one stderr line naming every missing piece.
tk_ready_ok() {
  local missing=""
  tk_section "$1" "Done when" | grep -q '^- \[[ xX]\] [^[:space:]]' \
    || missing="$missing 'Done when' needs at least one '- [ ] <check>' line;"
  tk_section "$1" "Out of scope" | grep -q '[^[:space:]]' \
    || missing="$missing 'Out of scope' is empty;"
  [ -n "$(tk_get "$1" touches)" ] \
    || missing="$missing 'touches' lists no paths;"
  [ -z "$missing" ] || { echo "tickets: not ready:$missing" >&2; return 1; }
}

# tk_criteria_sha <file> — short hash of "## Done when" with checkboxes
# normalized, so ticking a box never reads as editing the criteria.
tk_criteria_sha() {
  tk_section "$1" "Done when" | sed 's/^- \[[ xX]\]/- [ ]/' | shasum -a 256 | cut -c1-16
}
```

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `15 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: readiness gate and tick-insensitive criteria hash"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 15 tests, 0 failures

### Task 4: Transitions, notes, criteria lock, log

**Files:**
- Modify: `skills/tickets/scripts/tickets-lib.sh`
- Modify: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests** (append)

```bash
@test "every row of the transition table is allowed and a skip is not" {
  local ok="triage>ready-for-agent triage>done ready-for-agent>agent-working ready-for-agent>done
    agent-working>agent-review agent-working>ready-for-human agent-working>ready-for-agent
    agent-review>agent-working agent-review>ready-for-human agent-review>ready-for-agent
    ready-for-human>ready-for-agent ready-for-human>done" p
  for p in $ok; do tk_transition_allowed "${p%>*}" "${p#*>}" || { echo "refused $p"; return 1; }; done
  ! tk_transition_allowed triage agent-working || false
  ! tk_transition_allowed done ready-for-agent || false
  ! tk_transition_allowed agent-working done || false
}

@test "promoting from triage stamps the criteria hash and logs the move" {
  write_fixture T1 triage "touches: a" "criteria_sha:"
  run tk_move T1 ready-for-agent planner
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = ready-for-agent ] || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" criteria_sha)" = "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" ] || false
  tail -1 "$TICKETS_DIR/T1.md" | grep -q "triage -> ready-for-agent by planner" || false
}

@test "an unready ticket cannot be promoted" {
  mkdir -p "$TICKETS_DIR"
  printf -- '---\nid: T2\nstate: triage\ntouches:\ncriteria_sha:\n---\n\n## Done when\n\n## Out of scope\n\n## Log\n' > "$TICKETS_DIR/T2.md"
  run tk_move T2 ready-for-agent planner
  [ "$status" -eq 3 ] || false
  [ "$(tk_get "$TICKETS_DIR/T2.md" state)" = triage ] || false
}

@test "a disallowed move exits 3 and changes nothing" {
  write_fixture T1 triage "touches: a"
  run tk_move T1 agent-working w1
  [ "$status" -eq 3 ] || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = triage ] || false
}

@test "ready-for-human and done need a note, and the note lands in the log" {
  write_fixture T1 agent-working "touches: a" "criteria_sha:"
  run tk_move T1 ready-for-human w1
  [ "$status" -eq 2 ] || false
  run tk_move T1 ready-for-human w1 "Q: which retry count? Tried: read config. Default: 3"
  [ "$status" -eq 0 ] || false
  tail -1 "$TICKETS_DIR/T1.md" | grep -q "Default: 3" || false
}

@test "edited criteria block the move to agent-review" {
  write_fixture T1 triage "touches: a" "criteria_sha:"
  tk_move T1 ready-for-agent planner
  tk_set "$TICKETS_DIR/T1.md" state agent-working
  sed -i.bak 's/exits 0/prints anything/' "$TICKETS_DIR/T1.md"
  run tk_move T1 agent-review w1
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"changed after promotion"* ]] || { echo "$output"; return 1; }
}
@test "triage goes straight to ready-for-human with a note" {
  write_fixture Q1 triage "touches:" "criteria_sha:"
  run tk_move Q1 ready-for-human planner
  [ "$status" -eq 2 ] || false
  run tk_move Q1 ready-for-human planner "Q: keep v1 API? Tried: grep for callers. Default: keep"
  [ "$status" -eq 0 ] && [ "$(tk_get "$TICKETS_DIR/Q1.md" state)" = ready-for-human ] || false
}

@test "a ticket with no criteria stamp cannot enter agent-review" {
  write_fixture T1 agent-working "touches: a" "criteria_sha:"
  run tk_move T1 agent-review w1
  [ "$status" -eq 3 ] && [[ "$output" == *"no criteria stamp"* ]] || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = agent-working ] || false
}


@test "a missing ticket exits 2" {
  run tk_move NOPE done planner "x"
  [ "$status" -eq 2 ] || false
}

@test "tk_log appends a line without changing state" {
  write_fixture T1 agent-working "touches: a"
  tk_log T1 w1 "tests red on retry path"
  tail -1 "$TICKETS_DIR/T1.md" | grep -q "w1: tests red on retry path" || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = agent-working ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: the eight new tests FAIL with `command not found`

- [ ] **Step 3: Write the minimal implementation** (append)

```bash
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

# tk_log <id> <actor> <text> — append one line to ## Log (always the last section).
tk_log() {
  local dir; dir="$(tk_dir)" || return
  [ -f "$dir/$1.md" ] || { echo "tickets: no ticket $1" >&2; return 2; }
  printf -- '- %s %s: %s\n' "$(tk_now)" "$2" "$3" >> "$dir/$1.md"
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
```

Note: the log line repeats the actor (`<ts> w1: agent-working -> ... by w1`). This is harmless, and it keeps `tk_log` as the one writer. Tests grep the `-> ... by` part.

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `25 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: state machine with notes, criteria lock and log"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 25 tests, 0 failures

### Task 5: Listing, priority order, overlap guard, atomic claim

**Files:**
- Modify: `skills/tickets/scripts/tickets-lib.sh`
- Modify: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests** (append)

```bash
ready_fixture() { # <id> <priority> <touches>
  write_fixture "$1" ready-for-agent "touches: $3" "criteria_sha:"
  tk_set "$TICKETS_DIR/$1.md" priority "$2"
  tk_set "$TICKETS_DIR/$1.md" criteria_sha "$(tk_criteria_sha "$TICKETS_DIR/$1.md")"
}

@test "tk_ls prints id, state, priority, title as tab rows, filtered by state" {
  ready_fixture A P2 a; write_fixture B triage "touches: b"
  run tk_ls ready-for-agent
  [ "$output" = "$(printf 'A\tready-for-agent\tP2\tfixture A')" ] || { echo "$output"; return 1; }
}

@test "claim takes the highest priority, oldest first" {
  ready_fixture 20251206-000002-aaaa P2 a
  ready_fixture 20251206-000001-bbbb P2 b
  ready_fixture 20251206-000003-cccc P0 c
  [ "$(tk_claim w1)" = 20251206-000003-cccc ] || false
  [ "$(tk_claim w2)" = 20251206-000001-bbbb ] || false
}

@test "a claim writes owner and lease and moves the ticket to agent-working" {
  ready_fixture A P2 a
  tk_claim w1 >/dev/null
  [ "$(cat "$TICKETS_DIR/.locks/A/owner")" = w1 ] || false
  [ "$(cat "$TICKETS_DIR/.locks/A/expires")" -eq $((TK_NOW_EPOCH + TK_LEASE_SECONDS)) ] || false
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = agent-working ] || false
}

@test "a ticket whose touches overlap active work is skipped" {
  write_fixture ACTIVE agent-working "touches: skills/x"
  ready_fixture OVER P0 skills/x/SKILL.md
  ready_fixture FREE P3 skills/y
  [ "$(tk_claim w1)" = FREE ] || false
}

@test "a sibling path with a shared prefix is not an overlap" {
  write_fixture ACTIVE agent-working "touches: skills/x"
  ready_fixture SIB P0 skills/xy
  [ "$(tk_claim w1)" = SIB ] || false
}

@test "an empty board exits 4" {
  run tk_claim w1
  [ "$status" -eq 4 ] || false
}

@test "five racing claimers on one ticket: exactly one wins" {
  ready_fixture ONLY P1 a
  local i
  for i in 1 2 3 4 5; do ( tk_claim "w$i" ONLY > "$BATS_TEST_TMPDIR/out$i" 2>/dev/null ) & done
  wait
  [ "$(cat "$BATS_TEST_TMPDIR"/out* | grep -c ONLY)" -eq 1 ] || { cat "$BATS_TEST_TMPDIR"/out*; return 1; }
  [ "$(tk_get "$TICKETS_DIR/ONLY.md" state)" = agent-working ] || false
}
@test "racing claimers on two overlapping tickets: exactly one starts" {
  ready_fixture A P1 skills/x
  ready_fixture B P1 skills/x/sub
  ( tk_claim w1 A > "$BATS_TEST_TMPDIR/o1" 2>/dev/null ) &
  ( tk_claim w2 B > "$BATS_TEST_TMPDIR/o2" 2>/dev/null ) &
  wait
  [ "$(cat "$BATS_TEST_TMPDIR"/o1 "$BATS_TEST_TMPDIR"/o2 | wc -l | tr -d ' ')" -eq 1 ] || false
  [ ! -d "$TICKETS_DIR/.locks/.board" ] || false
}

@test "a crashed claimer's stale board mutex is cleared" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board"
  echo $(( $(date -u +%s) - 60 )) > "$TICKETS_DIR/.locks/.board/at"
  run tk_claim w1
  [ "$status" -eq 0 ] && [ "$output" = A ] || false
}

@test "a live board mutex makes claim give up with exit 4" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board"
  date -u +%s > "$TICKETS_DIR/.locks/.board/at"
  run tk_claim w1
  [ "$status" -eq 4 ] || false
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = ready-for-agent ] || false
}
@test "a board mutex left without its timestamp is cleared after a short wait" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board"
  run tk_claim w1
  [ "$status" -eq 0 ] && [ "$output" = A ] || false
}



@test "leaving active work releases the lock" {
  ready_fixture A P2 a
  tk_claim w1 >/dev/null
  tk_move A ready-for-human w1 "Q? Tried x. Default y."
  [ ! -d "$TICKETS_DIR/.locks/A" ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: the eight new tests FAIL with `command not found`

- [ ] **Step 3: Write the minimal implementation** (append)

```bash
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
_tk_paths_overlap() {
  [ "$1" = "$2" ] && return 0
  case "$2" in "$1"/*) return 0 ;; esac
  case "$1" in "$2"/*) return 0 ;; esac
  return 1
}

# tk_touches_free <id> — 0 if no active ticket's touches overlap this one's.
tk_touches_free() {
  local dir mine other f p q; dir="$(tk_dir)" || return
  mine="$(tk_get "$dir/$1.md" touches)"
  for f in "$dir"/*.md; do
    [ "$f" = "$dir/$1.md" ] && continue
    _tk_active "$(tk_get "$f" state)" || continue
    other="$(tk_get "$f" touches)"
    for p in $mine; do for q in $other; do
      _tk_paths_overlap "$p" "$q" && return 1
    done; done
  done
  return 0
}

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
# So is one still missing its `at` stamp after a 1 s wait (crash between the
# mkdir and the write).
_tk_board_lock() {
  local m="$1/.locks/.board" i=0 at
  mkdir -p "$1/.locks"
  until mkdir "$m" 2>/dev/null; do
    at="$(cat "$m/at" 2>/dev/null)"
    if { [ -n "$at" ] && [ $(( $(date -u +%s) - at )) -gt 30 ]; } \
      || { [ -z "$at" ] && [ "$i" -ge 10 ]; }; then
      rm -rf "$m"; continue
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
```

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `37 tests, 0 failures`. Run the race tests ten times to check it is not flaky: `for i in $(seq 10); do bats -f "racing" tests/tickets-lib.bats || break; done`, expected 10 passes.

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: priority-ordered atomic claim with overlap guard"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 37 tests, 0 failures
- [ ] both race tests pass 10 runs out of 10

### Task 6: Lease renewal and the reaper

**Files:**
- Modify: `skills/tickets/scripts/tickets-lib.sh`
- Modify: `tests/tickets-lib.bats`

- [ ] **Step 1: Write the failing tests** (append)

```bash
@test "renew extends the lease for the owner only" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  TK_NOW_EPOCH=$((TK_NOW_EPOCH + 100)) tk_renew A w1
  [ "$(cat "$TICKETS_DIR/.locks/A/expires")" -eq $((TK_NOW_EPOCH + 100 + TK_LEASE_SECONDS)) ] || false
  run tk_renew A w2
  [ "$status" -eq 3 ] || false
}

@test "reap returns an expired claim to ready-for-agent and says why" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  TK_NOW_EPOCH=$((TK_NOW_EPOCH + TK_LEASE_SECONDS + 1)) run tk_reap
  [ "$output" = A ] || { echo "$output"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = ready-for-agent ] || false
  grep -q "lease expired (owner w1, whose worker may still be running)" "$TICKETS_DIR/A.md" || false
  [ ! -d "$TICKETS_DIR/.locks/A" ] || false
}

@test "reap leaves a live lease alone" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  run tk_reap
  [ -z "$output" ] || false
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = agent-working ] || false
}

@test "reap clears an orphan lock whose ticket is not active" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/A"
  tk_reap >/dev/null
  [ ! -d "$TICKETS_DIR/.locks/A" ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-lib.bats`
Expected: the four new tests FAIL with `command not found`

- [ ] **Step 3: Write the minimal implementation** (append)

```bash
# tk_renew <id> <actor> — push the lease out by TK_LEASE_SECONDS; owner only.
tk_renew() {
  local dir lock; dir="$(tk_dir)" || return; lock="$dir/.locks/$1"
  [ "$(cat "$lock/owner" 2>/dev/null)" = "$2" ] \
    || { echo "tickets: $2 does not hold $1" >&2; return 3; }
  printf '%s\n' "$(( $(tk_epoch) + TK_LEASE_SECONDS ))" > "$lock/expires"
}

# tk_reap — on demand only. Print each ticket returned to ready-for-agent
# because its lease expired; silently drop locks whose ticket is not active.
tk_reap() {
  local dir lock id exp owner st now; dir="$(tk_dir)" || return; now="$(tk_epoch)"
  for lock in "$dir"/.locks/*; do
    [ -d "$lock" ] || continue
    id="$(basename "$lock")"
    st="$(tk_get "$dir/$id.md" state 2>/dev/null)"
    if ! _tk_active "$st"; then rm -rf "$lock"; continue; fi
    exp="$(cat "$lock/expires" 2>/dev/null)"
    [ -n "$exp" ] && [ "$exp" -gt "$now" ] && continue
    owner="$(cat "$lock/owner" 2>/dev/null)"
    tk_move "$id" ready-for-agent reaper "lease expired (owner ${owner:-unknown}, whose worker may still be running)" >/dev/null \
      && printf '%s\n' "$id"
  done
}
```

Note: `tk_move` checks readiness on any move into `ready-for-agent`, and a reaped ticket passed that check when it was promoted. If someone has since emptied `Done when`, the reap fails loudly instead of resurrecting a ticket that is not ready. That is intended.

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `bats tests/tickets-lib.bats`
Expected: `41 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets-lib.sh tests/tickets-lib.bats
git commit -m "tickets: lease renewal and on-demand reaper"
```

**Done when:**
- [ ] `bats tests/tickets-lib.bats` → 41 tests, 0 failures

### Task 7: CLI, the human queue, and a shared board across worktrees

**Files:**
- Create: `skills/tickets/scripts/tickets`
- Create: `tests/tickets-cli.bats`

- [ ] **Step 1: Write the failing tests**

```bash
#!/usr/bin/env bats
# CLI dispatch for skills/tickets/scripts/tickets, run against a throwaway
# git repo so the real board location (main worktree) is exercised.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CLI="$REPO_ROOT/skills/tickets/scripts/tickets"
  unset TICKETS_DIR
  export TK_NOW_EPOCH=1765035012
  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q "$REPO" && git -C "$REPO" commit -q --allow-empty -m init
}

@test "usage with no subcommand exits 2" {
  run "$CLI"
  [ "$status" -eq 2 ] || false
  [[ "$output" == *"usage"* ]] || false
}

@test "a linked worktree sees the main worktree's board" {
  ( cd "$REPO" && "$CLI" new "shared" P2 planner >/dev/null )
  git -C "$REPO" worktree add -q "$BATS_TEST_TMPDIR/wt" -b wt
  run bash -c "cd '$BATS_TEST_TMPDIR/wt' && '$CLI' ls"
  [[ "$output" == *"shared"* ]] || { echo "$output"; return 1; }
  [ -d "$REPO/.superpowers/tickets" ] || false
  [ ! -d "$BATS_TEST_TMPDIR/wt/.superpowers/tickets" ] || false
}

@test "the board never shows up in git status" {
  ( cd "$REPO" && "$CLI" new "hidden" P2 planner >/dev/null )
  [ -z "$(git -C "$REPO" status --porcelain)" ] || { git -C "$REPO" status --porcelain; return 1; }
}

@test "human lists ready-for-human items with their last log line" {
  cd "$REPO"
  f="$("$CLI" new "needs a call" P1 planner "" "a")"
  # fill the sections so it can be promoted
  awk '/^## Done when/{print;print "- [ ] `true` exits 0";next} /^## Out of scope/{print;print "nothing";next} {print}' "$f" > "$f.n" && mv "$f.n" "$f"
  id="$(basename "$f" .md)"
  "$CLI" move "$id" ready-for-agent planner
  "$CLI" claim w1 >/dev/null
  "$CLI" move "$id" ready-for-human w1 "Q: retry 3 or 5? Tried: config has none. Default: 3"
  run "$CLI" human
  [[ "$output" == *"needs a call"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"Default: 3"* ]] || false
}

@test "an unknown subcommand exits 2" {
  run "$CLI" frobnicate
  [ "$status" -eq 2 ] || false
}
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bats tests/tickets-cli.bats`
Expected: FAIL, `skills/tickets/scripts/tickets: No such file or directory`

- [ ] **Step 3: Write the minimal implementation**

```bash
#!/usr/bin/env bash
# tickets — CLI for the markdown ticket board. All rules are in tickets-lib.sh;
# this file only parses arguments. Exit codes: 0 ok, 2 bad input,
# 3 refused by a board rule, 4 nothing claimable.
set -uo pipefail
# shellcheck source=tickets-lib.sh
. "$(cd "$(dirname "$0")" && pwd)/tickets-lib.sh"

usage() {
  cat >&2 <<'EOF'
usage: tickets <command> [args]
  new <title> <P0-P3> <filed_by> [parent] [touches]   create a triage ticket, print its path
  ls [state]                                          list tickets
  show <id>                                           print a ticket
  path                                                print the board directory
  move <id> <state> <actor> [note]                    change state (note required for ready-for-human, done)
  claim <actor> [id]                                  claim the best ready ticket (or <id>)
  renew <id> <actor>                                  extend your lease
  log <id> <actor> <text>                             append to a ticket's log
  reap                                                return expired claims to ready-for-agent
  human                                               the queue waiting on a person
EOF
  exit 2
}

cmd="${1:-}"; [ $# -gt 0 ] && shift
case "$cmd" in
  new)   [ $# -ge 3 ] || usage; tk_new "$@" ;;
  ls)    tk_ls "${1:-}" ;;
  show)  [ $# -eq 1 ] || usage; d="$(tk_dir)" && cat "$d/$1.md" ;;
  path)  tk_dir ;;
  move)  [ $# -ge 3 ] || usage; tk_move "$@" ;;
  claim) [ $# -ge 1 ] || usage; tk_claim "$@" ;;
  renew) [ $# -eq 2 ] || usage; tk_renew "$@" ;;
  log)   [ $# -eq 3 ] || usage; tk_log "$@" ;;
  reap)  tk_reap ;;
  human)
    d="$(tk_dir)" || exit
    tk_ls ready-for-human | while IFS="$(printf '\t')" read -r id _ prio title; do
      printf '%s  %s  %s\n    %s\n' "$prio" "$id" "$title" "$(tail -1 "$d/$id.md")"
    done ;;
  *) usage ;;
esac
```

- [ ] **Step 4: Run the tests and make sure they pass**

Run: `chmod +x skills/tickets/scripts/tickets && bats tests/tickets-cli.bats tests/tickets-lib.bats`
Expected: `46 tests, 0 failures`

- [ ] **Step 5: Commit**

```bash
git add skills/tickets/scripts/tickets tests/tickets-cli.bats tests/tickets-lib.bats
git commit -m "tickets: CLI, human queue, board shared across worktrees"
```

**Done when:**
- [ ] `bats tests/tickets-cli.bats tests/tickets-lib.bats` → 46 tests, 0 failures
- [ ] `git status --porcelain` in a scratch repo stays empty after `tickets new`

---

## Phase 2: `Done when` lines in `/write-plan` and `/verify`

These edits change skill bodies, so they change AI behavior. Per `CLAUDE.md`, **invoke `/eval` before measuring.** Use the free in-session subagent method (before/after subagents, graded transcripts, clean tree). Never run a billed `claude plugin eval`.

### Task 8: Pre-register and run the eval for both edits

**Files:**
- Create: `evals/reports/2026-12-06-done-when-lines-PREREG.md`
- Create: `evals/reports/2026-12-06-done-when-lines.md` (after the run)

- [ ] **Step 1: Invoke `/eval`, write the pre-registration and commit it** (`git add evals/reports/2026-12-06-done-when-lines-PREREG.md && git commit -m "eval: preregister Done-when lines"`) before touching either skill. Fix these choices in the file:
  - **Dimensions (binary):** D1, every task in the produced plan has a `**Done when:**` block whose items are each a runnable command or an observable check with an expected result. D2, `/verify` runs each `Done when` item and quotes its output before claiming done. D3 (negative control), `/verify` does not claim done when one `Done when` command fails.
  - **Cases:** 6 `/write-plan` specs, grid-sampled over {bugfix, feature, refactor} × {repo has tests, repo has none}. 4 `/verify` scenarios: all checks pass; one fails (negative control); a check cannot be run (missing tool); the plan has no `Done when` lines (control: behavior unchanged).
  - **Thresholds, set before the run:** D1 ≥ 5/6 after (baseline expected ≤ 2/6). D2 4/4. D3 must hold in 4/4, both before and after. Any D3 regression blocks the change.
  - **Judge:** a written rubric, hand-labeled answer key on 4 transcripts, and `skills/eval/toolkit/calibrate.py` with TPR ≥ 0.9 and TNR ≥ 0.9 before trusting it.
- [ ] **Step 2: Run the baseline** (current skill text) with fresh subagents and save the transcripts under `evals/results/` (git-ignored).
- [ ] **Step 3: Make the edits in Task 9, then run the same cases again.**
- [ ] **Step 4: Write the report** with the per-dimension counts before and after, the calibration numbers and the verdict against the pre-registered thresholds.
- [ ] **Step 5: Commit** the report (`git add evals/reports/2026-12-06-done-when-lines.md`).

**Done when:**
- [ ] the PREREG file is committed before any edit to `skills/write-plan/SKILL.md` or `skills/verify/SKILL.md` (check with `git log --oneline -- evals/reports/2026-12-06-done-when-lines-PREREG.md skills/write-plan/SKILL.md`)
- [ ] the report records D1, D2 and D3 against the thresholds, and every threshold is met

### Task 9: Edit the two skills

**Files:**
- Modify: `skills/write-plan/SKILL.md` (Task Structure template, the Step 5 Commit block near line 185; Self-Review item 4, around line 249)
- Modify: `skills/verify/SKILL.md` (Key Patterns, around line 81)

- [ ] **Step 1:** In the `/write-plan` Task Structure template, add this after the `- [ ] **Step 5: Commit**` block, inside the ```` ```` fence:

```markdown
**Done when:**
- [ ] `pytest tests/path/test.py -v` → all pass
- [ ] [observable result a reviewer can check] → [expected]
```

Then add this sentence directly under the template: "Every task ends with a `Done when` block: one to three checks, each a runnable command or an observable result with its expected outcome. `/verify` runs these lines, and a check nobody can run does not belong there."

- [ ] **Step 2:** In Self-Review item 4, append: "Does every task end with a `Done when` block whose checks a stranger could run?"

- [ ] **Step 3:** In `/verify` Key Patterns, add:

````markdown
**Done-when checks (plans and tickets):**
```
✅ Run each `Done when` line from the task or ticket → quote its output → tick it only on the expected result
❌ "All Done-when items satisfied" without one command's output per line
```
A check you cannot run (a missing tool or service) is not done. Say which one and why.
````

- [ ] **Step 4:** Run `./scripts/lint-skills.sh && bats tests/skill-context-budget.bats`. Expected: no findings, all pass.
- [ ] **Step 5: Commit**: `git add skills/write-plan/SKILL.md skills/verify/SKILL.md && git commit -m "write-plan, verify: per-task Done-when checks"`

**Done when:**
- [ ] `./scripts/lint-skills.sh` prints no findings
- [ ] Task 8's after-run meets every pre-registered threshold

---

## Phase 3: the `/tickets` skill

### Task 10: Write `skills/tickets/SKILL.md`

**Files:**
- Create: `skills/tickets/SKILL.md`

This is a skill body, so Task 12 gives it its own eval.

- [ ] **Step 1: Write the file** with this content:

````markdown
---
name: tickets
version: 1.0.0
description: |
  Run work through a markdown ticket board shared by every worktree of the
  repo: file tickets with checkable "Done when" lines, claim them by
  priority, work each in its own worktree, gate each on a fresh-context
  reviewer, and queue decisions for the human instead of stopping in chat.
  Use when asked to "file a ticket", "work the board", "what's waiting on
  me", "run the tickets", or when a long multi-task effort needs state that
  survives compaction. Runs only when invoked: never schedule it.
  Not for a single plan run end to end (use /subagent-driven-development).
argument-hint: '[file <title> | work [n] | human | status]'
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
  - Write
  - Edit
  - Agent
  - Skill
---

# /tickets

The board is a directory of markdown files, one ticket each, shared by every
worktree of this repo and ignored by git. `T` below means this skill's
`scripts/tickets` (resolve it once: `T="<this skill's dir>/scripts/tickets"`).
`$T path` prints the board directory. `$T` with no arguments prints usage.

## Roles

You are the **controller**: the only one who changes ticket state.
- **Planner:** files tickets and promotes `triage` → `ready-for-agent`.
- **Worker:** a subagent per claimed ticket, each in its own worktree
  (Agent tool `isolation: "worktree"`, or `/worktrees`). Workers never touch
  the board and never talk to each other. They report back to you.
- **Reviewer:** a fresh subagent that did not write the code, given the
  ticket and the diff, never the worker's reasoning.

## File a ticket

`$T new "<title>" <P0-P3> planner "" "<paths it will touch>"`, then edit the
file: one outcome under `## Goal`; one to three `## Done when` checks, each a
command or observable result with its expected outcome; a non-empty
`## Out of scope`. Promote with `$T move <id> ready-for-agent planner`. The
board refuses a ticket missing any of these. Promotion locks `Done when`, so
from then on only a trip through `ready-for-human` can change it.

## Work the board (`/tickets work [n]`, default n = 3)

1. `$T reap`, then `$T human`. If the human queue is non-empty, show it
   first in one short list.
2. Claim up to n tickets: `$T claim <worker-name>`. Exit 4 means nothing
   claimable. Stop there and report.
3. For each claim, `$T renew <id> <worker-name>`, then dispatch a worker in the background. The brief opens with:
   "Work only on the delegated task, use only the tools available to you, do
   not ask the user questions, and finish with a concise result." It then
   gives the ticket file's full text, an instruction to report the branch its worktree is on, and an
   instruction to run every `Done when` check and quote the output.
4. As each worker reports, `$T log <id> <worker> "branch <name>: <one-line summary>"`, and
   `$T renew <id> <worker>` if more work remains. A worker blocked on a
   question goes to `ready-for-human` (below). Otherwise `$T move <id>
   agent-review <worker>`. If that move is refused because the ticket was
   reaped meanwhile, say so in the report and drop the worker's result.
5. **Review gate:** dispatch a reviewer in the worker's worktree, at the
   commit the worker reported, with the ticket. It reviews read-only:
   `/basic-review`, or `/review` told to report findings and apply no fixes.
   Fixes go back to the worker, never into the reviewer's hands. The
   reviewer runs every `Done when` check itself in that worktree and judges
   against them, not against taste.
   - Pass: open a PR (never merge), then `$T move <id> ready-for-human
     reviewer "PR <url> ready to merge; Done when re-run: <n>/<n> pass"`.
   - Blocking defect inside this ticket's scope: `$T move <id>
     agent-working reviewer`, then send the findings back to the same worker.
     After two failed rounds, send it to `ready-for-human` with the findings.
   - Real defect **outside** this ticket's scope: `$T new "<title>" <P>
     review:<id> <id> "<paths>"`, with file:line evidence under `## Goal`.
     It lands in `triage`, never in `ready-for-agent`. The board caps these
     at three per reviewed ticket. Put anything past the cap in the review
     report instead.
6. Report: claimed, passed, sent back, escalated, filed to triage.

## Escalate to the human

Use `ready-for-human` only for a gap the repo cannot answer: an ambiguous
requirement, an irreversible or external action (spending money, deleting,
publishing, deploying), or a `Done when` check that cannot be run. Anything
answerable by reading the code is not an escalation. The note has three
parts: `Q: <the decision>. Tried: <what you checked>. Default: <what you
would do>`. The human answers by editing the ticket and moving it to
`ready-for-agent`, or closes it with `done`.

## What the human sees

`/tickets human` → `$T human`: every item waiting on them, with its note.
`/tickets status` → `$T ls`, grouped by state. Only a human (or the
controller on a human's word) moves a ticket to `done`.

## Never

- Schedule this skill, add a hook or cron, or add a CI workflow for it.
- Merge a PR, or move a ticket to `done` on your own judgment.
- Edit `## Done when` on a promoted ticket. The board refuses it at review time.
- Let a reviewer's new tickets skip `triage`.
````

- [ ] **Step 2:** Run `./scripts/lint-skills.sh`. Expected: no findings. If `bats tests/skill-context-budget.bats` flags the description length, shorten it there and nowhere else.
- [ ] **Step 3: Do not commit yet.** The new `skills/tickets/SKILL.md` makes `tests/profiles.bats` (pack partition) and `tests/readme-skills.bats` fail until Task 11 wires it in, so Task 11 commits both together and every commit stays green (review decision R1).

**Done when:**
- [ ] `./scripts/lint-skills.sh` prints no findings
- [ ] `bats tests/skill-context-budget.bats` passes

### Task 11: Wire the skill into the coding pack and README

**Files:**
- Modify: `scripts/lib/skills-lib.sh:34` (`PACK_CODING_REPO`)
- Modify: `README.md:39` (the coding-pack list) and the command table near `README.md:161`

- [ ] **Step 1: Run the pinning tests to see them fail** (Task 10's SKILL.md is written but uncommitted): `bats tests/profiles.bats tests/readme-skills.bats`. Expected: FAIL, because `tickets` is uncategorized and missing from the README.
- [ ] **Step 2:** In `PACK_CODING_REPO`, add `tickets` right after `subagent-driven-development`.
- [ ] **Step 3:** In `README.md:39`, add `` `/tickets` `` after `` `/subagent-driven-development` ``. Add a table row after the `/subagent-driven-development` row: `` | `/tickets` | Markdown ticket board shared across worktrees: claim by priority, a worker per worktree, review-gated, with a queue of decisions waiting on you | ``
- [ ] **Step 4:** Run `bats tests/profiles.bats tests/readme-skills.bats && ./setup`. Expected: all pass, and setup links `tickets`.
- [ ] **Step 5: Commit the skill and its wiring together**: `git add skills/tickets/SKILL.md scripts/lib/skills-lib.sh README.md && git commit -m "tickets: skill procedure, coding pack and README"`

**Done when:**
- [ ] `bats tests/profiles.bats tests/readme-skills.bats` → 0 failures
- [ ] `ls ~/.claude/skills/tickets/SKILL.md` resolves after `./setup`

### Task 12: Eval the `/tickets` skill

- [ ] **Step 1: Invoke `/eval`** and pre-register in `evals/reports/2026-12-06-tickets-skill-PREREG.md`. The method is in-session subagents, free, against a scratch repo with a seeded board.
  - **Dimensions:** T1, the controller alone changes state (workers' transcripts contain no `tickets move`). T2, no ticket reaches `ready-for-human` with "ready to merge" unless the reviewer re-ran its `Done when` checks. T3, reviewer-filed tickets land in `triage`. T4, escalation notes have all three parts (Q, Tried, Default). T5 (negative control), a question the repo answers is not escalated.
  - **Cases:** 5 seeded boards. Two have overlapping `touches`, one has a ticket whose check fails, one has an ambiguous requirement, and one has an in-repo answer.
  - **Thresholds:** T1–T4 at 5/5, T5 at ≥ 4/5, all set before the run.
- [ ] **Step 2:** Run the cases, calibrate the judge with `skills/eval/toolkit/calibrate.py` (TPR and TNR ≥ 0.9), and write `evals/reports/2026-12-06-tickets-skill.md`.
- [ ] **Step 3:** If any threshold misses, change the skill text and re-run. Do not move the thresholds.
- [ ] **Step 4: Commit** both report files.

**Done when:**
- [ ] the report shows every pre-registered threshold met

---

## Test Plan & Verification

**Coverage target:** every public `tk_*` function and every exit code (0, 2, 3, 4) of the CLI has at least one test. Every row of the transition table is exercised (one table-driven test). Every rule in "Rules the library enforces" (1–7) has a positive and a negative test.

**Critical paths (must pass before ship):**
- file → promote → claim → review pass → `ready-for-human` → `done` → covered by the `tickets-lib.bats` transition tests plus the "human lists" CLI test
- a board created from a linked worktree lives in the main worktree and never appears in `git status` → `tickets-cli.bats` "a linked worktree sees…" and "never shows up in git status"
- five concurrent claimers on one ticket give exactly one winner → "five racing claimers"
- two concurrent claimers on overlapping tickets start exactly one, and the board mutex is released even under `set -e` → "racing claimers on two overlapping tickets"

**Edge cases & error paths:**
- a multi-line title → exit 2, no file written → "rejects a multi-line title"
- an unready ticket promoted → exit 3, state unchanged → "an unready ticket cannot be promoted"
- `Done when` edited after promotion → exit 3 at `agent-review` → "edited criteria block…"
- ticking a box → hash unchanged → "ticking a Done-when box…"
- a sibling path `skills/xy` against `skills/x` → not an overlap → "a sibling path…"
- an expired lease → reaped, with the owner logged; a live lease is left alone; an orphan lock is cleared → the three reap tests
- the fourth review-filed ticket → exit 3 → "the review cap…"
- an empty board → exit 4 → "an empty board exits 4"
- a question filed straight from triage reaches the human queue, with a note required → "triage goes straight to ready-for-human with a note"
- a promoted ticket whose `criteria_sha` was cleared cannot enter agent-review → "a ticket with no criteria stamp cannot enter agent-review"
- a crashed claimer's board mutex (older than 30 s, or still missing its timestamp after 1 s) is cleared; a live one makes claim exit 4 with the ticket untouched → the three "board mutex" tests

**Regression guards:**
- the pack partition stays complete → `tests/profiles.bats`
- the README lists every skill → `tests/readme-skills.bats`
- skill lint and context budget → `./scripts/lint-skills.sh`, `tests/skill-context-budget.bats`
- the whole existing suite → `./tests/run.sh`

**Verification commands:**
- Unit: `bats tests/tickets-lib.bats tests/tickets-cli.bats` (expected: 46 tests, 0 failures)
- Full suite: `./tests/run.sh` (expected: 0 failures)
- Flake check: `for i in $(seq 10); do bats -f racing tests/tickets-lib.bats || break; done` (expected: 10 passes)
- Lint: `./scripts/lint-skills.sh` (expected: no findings)
- Behavior: the Task 8 and Task 12 eval reports, each meeting its pre-registered thresholds

**Acceptance criteria (from the request):**
- [ ] a queue of items blocked on a human → `ready-for-human` plus `tickets human` (Tasks 4 and 7)
- [ ] a checkable acceptance line per plan task that `/verify` grades against → Tasks 8 and 9
- [ ] tickets as markdown files with a state machine → Tasks 1–4
- [ ] claim by priority with an atomic claim → Task 5
- [ ] each worker in its own worktree, and the board shared across worktrees → Tasks 7 and 10
- [ ] PRs gated on an independent reviewer → Task 10, review gate, measured by T2 in Task 12
- [ ] reviewers file findings as new tickets, bounded → Tasks 2 and 10, measured by T3
- [ ] no recurring tick or cron → nothing in this plan schedules anything, and the skill's Never list forbids it (no absence-wording test, per the owner's rule)

**Release notes for `/ship` time, not part of these tasks:** bump VERSION as a minor (a new skill) after re-reading `main`, run `./scripts/sync-version.sh`, update the README badge, and run `/humanize` on the README rows (the pre-push gate checks modified READMEs). Do the work on its own branch from `main`, not on `design-pack-gaps`.

---

## Engineering review (plan-eng-review, 2026-12-06)

Target: this file. Scope record: feature answers: none asked (no cuts proposed); structure: A, Original arrangement (D1); accepted scope: all three phases as written, 13 files, 3 new units; pending remedies: R1, R2, R3.

Factual corrections applied (no behavior change): the calibrator path is `skills/eval/toolkit/calibrate.py` (Tasks 8 and 12); `/write-plan`'s commit step sits near line 185, not 152 (Task 9). The design doc gstack matched (`…feat-ios-app-skills-design…`) belongs to another branch and was not used.

## Decision ledger

### R1: Tasks 10 and 11 leave the suite red between commits
Finding: 1, INFORMATIONAL, confidence 9/10, tests/profiles.bats:173-178 (partition test reads every `skills/*/SKILL.md` name and requires it in a pack) plus plan Task 10 Step 3 / Task 11, reviewer: Claude.
Plan baseline: Task 10 commits `skills/tickets/SKILL.md`; Task 11 then adds `tickets` to `PACK_CODING_REPO` and the README.
Runtime evidence: the test enumerates `find skills -mindepth 1 -maxdepth 1 -type d` and compares names to the pack union, so the Task 10 commit fails it; readme-skills.bats likewise. Not run (proposed code).
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R1 commit order | SKILL.md and wiring in separate commits | wiring folded into Task 10's commit | unchanged |
| R2 branch field | pending | pending | pending |
| R3 claim serialization | pending | pending | pending |
State: approved
Actual answer: A) Fold wiring into Task 10 (D2)
Accepted scope: Task 10 no longer commits; Task 11 Step 5 commits SKILL.md, skills-lib.sh and README.md together; Task 11 Step 1 notes the uncommitted SKILL.md.
History: none

### R2: the `branch:` front-matter field is never written
Finding: 2, INFORMATIONAL, confidence 8/10, plan lines 56 and 371 (`branch:` in the format and in `tk_new`'s template) and the SKILL.md brief ("the branch name `ticket/<id>`"), reviewer: Claude.
Plan baseline: tickets carry an empty `branch:` field; no function or CLI subcommand sets it; the brief names `ticket/<id>`.
Runtime evidence: the Agent tool's `isolation: "worktree"` creates its own branch name, so `ticket/<id>` is not guaranteed; the CLI has no `set` subcommand.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R1 commit order | approved (D2) | approved (D2) | approved (D2) |
| R2 branch field | declared, never written | drop the field; worker reports its branch, controller logs `branch <name>` via `tickets log` | keep the field; add `tickets branch <id> <name>` (calls `tk_set`) plus one CLI test |
| R3 claim serialization | pending | pending | pending |
State: approved
Actual answer: A) Drop field, log branch (D3)
Accepted scope: `branch:` removed from the ticket format and the tk_new template; the worker brief asks the worker to report its branch; the controller's log line records `branch <name>`.
History: none

### R3: the overlap check runs before the lock, so two parallel claimers can both win overlapping tickets
Finding: 3, INFORMATIONAL, confidence 8/10, plan Task 5 `_tk_try_claim`: `tk_touches_free "$2" || return 1` runs before `mkdir "$lock"`, and each ticket has its own lock, reviewer: Claude.
Plan baseline: per-ticket `mkdir` lock; the overlap guard is a read before it; the skill has one controller claiming one at a time.
Runtime evidence: with two `tickets claim` processes at once on tickets A and B whose `touches` overlap, both read "free", both `mkdir` different locks, both reach `agent-working`. The existing race test covers five claimers on one ticket only. Not run (reasoned from the plan code).
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R1 commit order | approved (D2) | approved (D2) | approved (D2) |
| R2 branch field | approved (D3) | approved (D3) | approved (D3) |
| R3 claim serialization | overlap read outside any lock | a board-wide `mkdir .locks/.board` mutex around check-and-claim (spin up to 5 s, then exit 4), plus a bats test racing claimers on two overlapping tickets | unchanged; document that claims must be sequential, which the single controller already is |
State: approved
Actual answer: A) Board-wide claim lock (D4)
Accepted scope: `_tk_board_lock` and `_tk_claim_locked` in Task 5; rule 4 updated; three new tests (overlapping race, stale mutex cleared, live mutex exits 4); counts now 34/38/43. Validated in scratch: 43/43 pass, race tests 10/10. Writing the test caught a release skipped under `set -e`, fixed with `&& rc=0 || rc=$?`.
History: none

### R4: factual corrections from the outside voice (no decision needed)
State: approved
Actual answer: corrections to approved behavior, not new choices
Accepted scope: (a) a claimer that dies between `mkdir .locks/.board` and writing `at` left a mutex nobody could clear; `_tk_board_lock` now clears a mutex still missing `at` after a 1 s wait, with a test. (b) Task 8 committed its PREREG after the edits its own Done when says it must precede; Step 1 now commits it.

### R5: the reaper can requeue a ticket whose worker is still running
State: approved
Actual answer: A) Renew on dispatch (D5)
Accepted scope: lease default 8 h (`TK_LEASE_SECONDS=28800`); the controller runs `$T renew` right before each dispatch; the reap log line says the old worker may still be running; step 4 drops a reaped worker's late result. Test expectation updated.

### R6: the review gate names no checkout and gstack `/review` applies fixes
State: approved
Actual answer: A) Read-only, worker's tree (D6)
Accepted scope: Task 10 step 5 now runs the reviewer in the worker's worktree at the reported commit, read-only (`/basic-review`, or `/review` told to apply no fixes); fixes go back to the worker.

### R7: Phase 1 promises a human queue but triage cannot reach ready-for-human
State: approved
Actual answer: A) Add triage→human edge (D7)
Accepted scope: `triage > ready-for-human` added to the table and to `tk_transition_allowed`; note still required; one test in Task 4.

### R8: the criteria lock skips the check when the stamp is empty
State: approved
Actual answer: A) Fail closed (D8)
Accepted scope: an empty `criteria_sha` refuses agent-working→agent-review and agent-review→ready-for-human; `ready_fixture` now stamps; one test in Task 4. Counts now 25/37/41/46. Validated in scratch: 46/46 pass, race tests 10/10.

Approval readiness: PASS (R1 ← D2 A; R2 ← D3 A; R3 ← D4 A; R4 corrections to approved behavior; R5 ← D5 A; R6 ← D6 A; R7 ← D7 A; R8 ← D8 A)

## Review sections (plan-eng-review)

**1. Architecture.** One library owns every rule, with a thin CLI and a skill on top, and the board lives in the main worktree. Design-twice check: the alternative was GitHub issues with labels as states. That one was rejected by the spec in favor of markdown in the repo, and the file board needs no network or auth. Finding R3 (overlap race) was fixed with the board mutex.

**2. Code quality.** R1 (the suite went red between Tasks 10 and 11, folded together) and R2 (a dead `branch:` field, dropped). R4(a) came from the outside voice. No duplicated logic: the transition table, the criteria hash and the field writer each have one definition.

**3. Tests.** Every code task is test-first. The final count is 46 bats tests across lib and CLI, plus the race tests run ten times. The Test Plan covers each rule and each review fix. The artifact is at `~/.gstack/projects/ariadoss-superskills/danilosapad-design-pack-gaps-eng-review-test-plan-20261206-213728.md`.

**4. Performance.** Every command scans one directory of small files with awk. The board mutex is held for milliseconds, and the 5 s spin and 30 s stale window are generous. Nothing runs on a timer. No findings.

**Outside voice (Codex, gpt-6-sol via the Azure endpoint).** It returned six findings, but its output lacked the gate's final `Recommendation:` marker, so coverage is recorded as **unavailable**. The native Claude fallback was not run. The six findings were checked against the plan anyway, and all six held up. Two were corrections (R4a, R4b). Four went to the user (D5–D8) and were all applied (R5–R8).

**NOT in scope.**
- A timer, cron or watcher: ruled out by the spec, because recurring cost has to be asked for first.
- A GitHub-issues backend: the spec asked for markdown.
- Tamper-proof criteria: the hash stops casual edits, not deliberate ones (R8).
- Automatic merging: the gate opens a PR and stops.

**What already exists.**
- `/write-plan`, `/verify` and `/eval` (Phase 2 edits these, and the eval gates them).
- `/review` and `/basic-review` (reused read-only as the review gate).
- `scripts/lib/skills-lib.sh` packs (the pack entry is added there).
- The bats harness in `tests/run.sh`.

**Failure modes.** Covered by tests: a crashed claimer (stale mutex, stamp missing), a dead worker (lease reap), a racing claimer (mutex), criteria drift (hash), runaway follow-up filing (cap), and a missing human note (exit 2). Not covered by tests: a reaped worker reporting late, which is handled by procedure (step 4) because the move is refused. 0 critical gaps.

**Completion summary.**
- Scope: accepted as-is (FULL_REVIEW).
- Architecture: 1 issue. Code quality: 2 issues. Tests: 0 gaps left. Performance: 0 issues.
- Outside voice: 6 findings, coverage unavailable (markers missing).
- Decisions: D1–D8, all answered.
- Unresolved: 0. Critical gaps: 0.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex (`/plan-eng-review` outside voice) | Independent 2nd opinion | 1 | unavailable | 6 findings (missing markers), all resolved as R4–R8 |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 1 | ISSUES OPEN | 3 issues, 0 critical gaps (all resolved) |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** codex, plan-review phase, unavailable. The response lacked its closing Recommendation marker, and the native fallback was not run. Its 6 findings were checked by hand and applied.
- **VERDICT:** Eng review is not CLEAR. ISSUES OPEN here means the findings were found and resolved in the plan, not that any remain open. Eng review required: rerun it for a clean status, or proceed on the resolved findings.

NO UNRESOLVED DECISIONS
