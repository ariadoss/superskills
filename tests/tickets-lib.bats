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

@test "tk_new rejects a newline in filed_by, parent or touches too" {
  local bad; bad="$(printf 'a\nstate: done')"
  run tk_new t P2 "$bad"
  [ "$status" -eq 2 ] || false
  run tk_new t P2 planner "$bad"
  [ "$status" -eq 2 ] || false
  run tk_new t P2 planner "" "$bad"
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

@test "a very long Done when section is still ready under pipefail" {
  write_fixture T1 triage "touches: a"
  awk '/^## Done when/ { print; for (i = 0; i < 20000; i++) print "- [ ] check number " i " passes"; next } { print }' \
    "$TICKETS_DIR/T1.md" > "$BATS_TEST_TMPDIR/big" && cp "$BATS_TEST_TMPDIR/big" "$TICKETS_DIR/T1.md"
  set -o pipefail
  run tk_ready_ok "$TICKETS_DIR/T1.md"
  set +o pipefail
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "ticking a Done-when box does not change the criteria hash" {
  write_fixture T1 triage "touches: a"
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/T1.md")"
  sed -i.bak 's/^- \[ \]/- [x]/' "$TICKETS_DIR/T1.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" = "$before" ] || false
}

@test "ticking an indented sub-check does not change the criteria hash" {
  write_fixture T1 triage "touches: a"
  awk '{ print } /^- \[ \]/ { print "  - [ ] and logs it" }' "$TICKETS_DIR/T1.md" > "$BATS_TEST_TMPDIR/n" \
    && cp "$BATS_TEST_TMPDIR/n" "$TICKETS_DIR/T1.md"
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/T1.md")"
  sed -i.bak 's/^  - \[ \]/  - [X]/' "$TICKETS_DIR/T1.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" = "$before" ] || false
}

@test "rewording a Done-when check changes the criteria hash" {
  write_fixture T1 triage "touches: a"
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/T1.md")"
  sed -i.bak 's/exits 0/prints ok/' "$TICKETS_DIR/T1.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/T1.md")" != "$before" ] || false
}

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

@test "move cannot start work without a claim's lock" {
  write_fixture T1 ready-for-agent "touches: a" "criteria_sha:"
  run tk_move T1 agent-working w1
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"claim"* ]] || { echo "$output"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = ready-for-agent ] || false
}

@test "a multi-line note stays one log line" {
  write_fixture T1 agent-working "touches: a" "criteria_sha:"
  tk_move T1 ready-for-human w1 "$(printf 'Q: which?\n## Done when\nDefault: 3')"
  tail -1 "$TICKETS_DIR/T1.md" | grep -q "Q: which? ## Done when Default: 3" || false
  [ "$(grep -cx '## Done when' "$TICKETS_DIR/T1.md")" -eq 1 ] || false
}

@test "tk_log starts a new line when the file lost its final newline" {
  write_fixture T1 agent-working "touches: a"
  printf '%s' "$(cat "$TICKETS_DIR/T1.md")" > "$TICKETS_DIR/T1.md.n" && mv "$TICKETS_DIR/T1.md.n" "$TICKETS_DIR/T1.md"
  tk_log T1 w1 "next"
  grep -qx -- '- created' "$TICKETS_DIR/T1.md" || false
  tail -1 "$TICKETS_DIR/T1.md" | grep -q '^- .* w1: next$' || false
}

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

@test "a touches path with glob characters is compared literally" {
  write_fixture ACTIVE agent-working "touches: app/[id]/page.tsx"
  ready_fixture OVER P0 'app/[id]'
  mkdir -p "$BATS_TEST_TMPDIR/cwd/app/i"   # what app/[id] would glob to
  cd "$BATS_TEST_TMPDIR/cwd"
  run tk_claim w1 OVER
  [ "$status" -eq 4 ] || false
}

@test "a trailing slash or leading ./ does not hide an overlap" {
  write_fixture ACTIVE agent-working "touches: ./skills/x/"
  ready_fixture OVER P0 skills/x/SKILL.md
  run tk_claim w1 OVER
  [ "$status" -eq 4 ] || false
}

@test "a new holder's not-yet-stamped mutex is not cleared after a long wait" {
  ready_fixture A P2 a
  local m="$TICKETS_DIR/.locks/.board"
  mkdir -p "$m"; date -u +%s > "$m/at"
  # The waiter has waited over 1 s when the mutex changes hands and is seen
  # once between the new holder's mkdir and its stamp.
  ticks=0
  sleep() {
    ticks=$((ticks + 1))
    if [ "$ticks" -eq 15 ]; then rm "$m/at"; fi
    if [ "$ticks" -eq 16 ]; then date -u +%s > "$m/at"; fi
  }
  run tk_claim w1
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [ -d "$m" ] || false
}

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

@test "reap waits for a claim in progress instead of deleting its new lock" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/A" "$TICKETS_DIR/.locks/.board"   # mid-claim
  date -u +%s > "$TICKETS_DIR/.locks/.board/at"
  run tk_reap
  [ "$status" -eq 4 ] || false
  [ -d "$TICKETS_DIR/.locks/A" ] || false
}

@test "reap succeeds and releases the board mutex" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  run tk_reap
  [ "$status" -eq 0 ] || false
  [ ! -d "$TICKETS_DIR/.locks/.board" ] || false
}
