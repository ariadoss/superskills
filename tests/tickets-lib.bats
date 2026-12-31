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

hold_board() { # a live mutex owned by someone else
  mkdir -p "$TICKETS_DIR/.locks/.board"
  date -u +%s > "$TICKETS_DIR/.locks/.board/at"
  echo someone-else > "$TICKETS_DIR/.locks/.board/owner"
}

@test "renew refuses a ticket that is no longer active" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  tk_set "$TICKETS_DIR/A.md" state ready-for-agent   # requeued, lock not yet gone
  run tk_renew A w1
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"not active"* ]] || { echo "$output"; return 1; }
}

@test "renew, move and log all wait for the board mutex" {
  ready_fixture A P2 a; tk_claim w1 >/dev/null
  local before; before="$(cat "$TICKETS_DIR/A.md" "$TICKETS_DIR/.locks/A/expires")"
  hold_board
  TK_NOW_EPOCH=$((TK_NOW_EPOCH + 9)) run tk_renew A w1
  [ "$status" -eq 4 ] || false
  date -u +%s > "$TICKETS_DIR/.locks/.board/at"
  run tk_move A agent-review w1
  [ "$status" -eq 4 ] || false
  date -u +%s > "$TICKETS_DIR/.locks/.board/at"
  run tk_log A w1 hello
  [ "$status" -eq 4 ] || false
  [ "$(cat "$TICKETS_DIR/A.md" "$TICKETS_DIR/.locks/A/expires")" = "$before" ] || false
}

@test "racing moves from one state: exactly one succeeds" {
  local r
  for r in 1 2 3 4 5 6 7 8; do
    write_fixture A agent-working "touches: a" "criteria_sha:"
    tk_set "$TICKETS_DIR/A.md" criteria_sha "$(tk_criteria_sha "$TICKETS_DIR/A.md")"
    rm -f "$BATS_TEST_TMPDIR"/won*
    ( tk_move A ready-for-human w q >/dev/null 2>&1 && : > "$BATS_TEST_TMPDIR/won1" ) &
    ( tk_move A agent-review w >/dev/null 2>&1 && : > "$BATS_TEST_TMPDIR/won2" ) &
    wait
    # agent-review -> ready-for-human is legal, so both may win in that order only
    if [ -f "$BATS_TEST_TMPDIR/won1" ] && [ -f "$BATS_TEST_TMPDIR/won2" ]; then
      [ "$(grep -c 'agent-working -> ' "$TICKETS_DIR/A.md")" -eq 1 ] || { cat "$TICKETS_DIR/A.md"; return 1; }
    fi
  done
}

@test "racing logs and a rewrite lose no log lines" {
  write_fixture A agent-working "touches: a" "criteria_sha:"
  local i
  for i in $(seq 20); do ( tk_log A w "n$i" >/dev/null 2>&1 ) & done
  ( tk_move A ready-for-human w q >/dev/null 2>&1 ) &
  wait
  [ "$(grep -c ' w: n' "$TICKETS_DIR/A.md")" -eq 20 ] || { grep -c ' w: n' "$TICKETS_DIR/A.md"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = ready-for-human ] || false
}

@test "racing claimers starting from a stale mutex: exactly one starts" {
  local r i
  for r in 1 2 3 4 5 6; do
    rm -rf "$TICKETS_DIR"
    for i in 1 2 3 4 5 6 7 8; do ready_fixture "T$i" P2 same; done
    mkdir -p "$TICKETS_DIR/.locks/.board"; echo 1 > "$TICKETS_DIR/.locks/.board/at"
    for i in 1 2 3 4 5 6 7 8; do ( tk_claim "w$i" "T$i" >/dev/null 2>&1 ) & done
    wait
    [ "$(tk_ls agent-working | wc -l | tr -d ' ')" -eq 1 ] || { echo "round $r"; tk_ls agent-working; return 1; }
  done
}

@test "a release leaves a mutex that now belongs to someone else" {
  ready_fixture A P2 a
  _tk_claim_locked() { echo someone-else > "$TICKETS_DIR/.locks/.board/owner"; }
  tk_claim w1
  [ "$(cat "$TICKETS_DIR/.locks/.board/owner")" = someone-else ] || false
}

@test "only one waiter at a time may break a stale mutex" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board" "$TICKETS_DIR/.locks/.board.break"
  echo 1 > "$TICKETS_DIR/.locks/.board/at"
  run tk_claim w1
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [ -d "$TICKETS_DIR/.locks/.board" ] || false
}

@test "a break marker left by a crash does not wedge the board" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board" "$TICKETS_DIR/.locks/.board.break"
  echo 1 > "$TICKETS_DIR/.locks/.board/at"
  touch -t 202001010000 "$TICKETS_DIR/.locks/.board.break"
  run tk_claim w1
  [ "$status" -eq 0 ] && [ "$output" = A ] || { echo "$output"; return 1; }
}

@test "a mutex timestamp is never evaluated as arithmetic" {
  ready_fixture A P2 a
  mkdir -p "$TICKETS_DIR/.locks/.board"
  # shellcheck disable=SC2016
  echo 'x[$(touch '"$BATS_TEST_TMPDIR"'/PWN)]' > "$TICKETS_DIR/.locks/.board/at"
  run tk_claim w1
  [ ! -e "$BATS_TEST_TMPDIR/PWN" ] || false
}

@test "a heading inside a code fence does not truncate the criteria" {
  mkdir -p "$TICKETS_DIR"
  printf -- '---\nid: F\nstate: triage\ntouches: a\ncriteria_sha:\n---\n\n## Done when\n- [ ] output is:\n````\n```\n## Summary\n3 passed\n```\n````\n- [ ] retries 3 times\n\n## Out of scope\nx\n\n## Log\n' > "$TICKETS_DIR/F.md"
  run tk_section "$TICKETS_DIR/F.md" "Done when"
  [[ "$output" == *"3 passed"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"retries 3 times"* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"Out of scope"* ]] || false
  local before; before="$(tk_criteria_sha "$TICKETS_DIR/F.md")"
  sed -i.bak 's/retries 3 times/retries 0 times/' "$TICKETS_DIR/F.md"
  [ "$(tk_criteria_sha "$TICKETS_DIR/F.md")" != "$before" ] || false
}

@test "other spellings of a path still overlap" {
  local t
  for t in . ./ skills//x Skills/X ././skills/x skills/./x 'docs skills/x'; do
    rm -rf "$TICKETS_DIR"
    write_fixture ACTIVE agent-working "touches: $t"
    ready_fixture B P2 skills/x/a
    run tk_claim w1 B
    [ "$status" -eq 4 ] || { echo "missed overlap for [$t]"; return 1; }
  done
}

@test "a ready ticket touching . overlaps any active work" {
  write_fixture ACTIVE agent-working "touches: docs"
  ready_fixture B P2 .
  run tk_claim w1 B
  [ "$status" -eq 4 ] || false
}

@test "readiness rejects commas and wildcards in touches but keeps [id]" {
  local t
  for t in 'a,b' 'skills/*' 'skills/**' 'a?.sh'; do
    write_fixture T1 triage "touches: $t"
    run tk_ready_ok "$TICKETS_DIR/T1.md"
    [ "$status" -eq 1 ] || { echo "accepted [$t]"; return 1; }
    [[ "$output" == *"touches"* ]] || false
  done
  write_fixture T1 triage 'touches: app/[id]/page.tsx'
  run tk_ready_ok "$TICKETS_DIR/T1.md"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the review cap holds when findings are filed at once" {
  local r i
  for r in 1 2 3; do
    rm -rf "$TICKETS_DIR"; tk_dir >/dev/null
    for i in $(seq 12); do ( tk_new "f$i" P2 review:T1 T1 >/dev/null 2>&1 ) & done
    wait
    [ "$(find "$TICKETS_DIR" -name '*.md' | wc -l | tr -d ' ')" -eq 3 ] || { ls "$TICKETS_DIR"; return 1; }
  done
}

@test "tk_set inserts a missing key into the front matter" {
  write_fixture T1 triage "touches: a"
  tk_set "$TICKETS_DIR/T1.md" criteria_sha abc123
  [ "$(tk_get "$TICKETS_DIR/T1.md" criteria_sha)" = abc123 ] || false
}

@test "tk_set fails on a file without front matter and leaves it alone" {
  mkdir -p "$TICKETS_DIR"; printf 'just text\n' > "$TICKETS_DIR/N.md"
  run tk_set "$TICKETS_DIR/N.md" state done
  [ "$status" -eq 2 ] || false
  [ "$(cat "$TICKETS_DIR/N.md")" = "just text" ] || false
  [ -z "$(find "$TICKETS_DIR" -name 'N.md.tmp*')" ] || false
}

@test "claim with an empty ticket id fails instead of taking the best one" {
  ready_fixture A P2 a
  run tk_claim w1 ""
  [ "$status" -eq 2 ] || { echo "$output"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = ready-for-agent ] || false
}

@test "claim stays fast on a board with many tickets" {
  tk_dir >/dev/null
  local i
  for i in $(seq 1000 1599); do
    printf -- '---\nid: D%s\nstate: done\npriority: P2\ntouches: z\n---\n' "$i" > "$TICKETS_DIR/D$i.md"
  done
  write_fixture ACTIVE agent-working "touches: skills"
  for i in $(seq 10 24); do ready_fixture "B$i" P1 "skills/$i"; done
  ready_fixture ZFREE P2 other
  SECONDS=0
  [ "$(tk_claim w1)" = ZFREE ] || false
  [ "$SECONDS" -le 5 ] || { echo "claim took ${SECONDS}s"; return 1; }
}

@test "a dangling or unreadable ticket file does not blank the board" {
  ready_fixture A P2 a
  ln -s "$BATS_TEST_TMPDIR/nowhere" "$TICKETS_DIR/0dangling.md"
  printf 'x\n' > "$TICKETS_DIR/0locked.md"; chmod 000 "$TICKETS_DIR/0locked.md"
  run tk_ls ready-for-agent
  [ "$output" = "$(printf 'A\tready-for-agent\tP2\tfixture A')" ] || { echo "$output"; return 1; }
  run tk_claim w1
  chmod 600 "$TICKETS_DIR/0locked.md"
  [ "$status" -eq 0 ] && [ "$output" = A ] || { echo "$output"; return 1; }
}

@test "move, log and renew reject ids that are not plain names" {
  ready_fixture A P2 a
  local id
  for id in "" ../board/A sub/A .hidden; do
    run tk_move "$id" done planner x
    [ "$status" -eq 2 ] || { echo "move [$id] $status $output"; return 1; }
    run tk_log "$id" w x
    [ "$status" -eq 2 ] || { echo "log [$id] $status $output"; return 1; }
    run tk_renew "$id" w
    [ "$status" -eq 2 ] || { echo "renew [$id] $status $output"; return 1; }
  done
  [ "$(tk_get "$TICKETS_DIR/A.md" state)" = ready-for-agent ] || false
}

@test "a stale-looking mutex whose holder is still alive is not broken" {
  ready_fixture A P2 a
  local m="$TICKETS_DIR/.locks/.board" holder
  mkdir -p "$m"; echo 1 > "$m/at"
  sleep 60 3>&- & holder=$!
  echo "$holder" > "$m/pid"
  run tk_claim w1
  kill "$holder"; wait "$holder" 2>/dev/null || true
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [ -d "$m" ] || false
  # the holder is gone now, so the same mutex is stale
  run tk_claim w1
  [ "$status" -eq 0 ] && [ "$output" = A ] || { echo "$output"; return 1; }
}

@test "the mutex records the pid of the process holding it, subshells included" {
  _tk_claim_locked() {
    cat "$TICKETS_DIR/.locks/.board/pid" > "$BATS_TEST_TMPDIR/recorded"
    ( exec sh -c 'echo "$PPID"' ) > "$BATS_TEST_TMPDIR/actual"
  }
  ( tk_claim w1; true ) &
  wait
  [ "$(cat "$BATS_TEST_TMPDIR/recorded")" = "$(cat "$BATS_TEST_TMPDIR/actual")" ] || {
    cat "$BATS_TEST_TMPDIR/recorded" "$BATS_TEST_TMPDIR/actual"; return 1; }
}

@test "a ticket with an empty Goal cannot be promoted" {
  write_fixture T1 triage "touches: a" "criteria_sha:"
  sed '/^g$/d' "$TICKETS_DIR/T1.md" > "$TICKETS_DIR/T1.new" && mv "$TICKETS_DIR/T1.new" "$TICKETS_DIR/T1.md"
  run tk_move T1 ready-for-agent planner
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"'Goal' is empty"* ]] || { echo "$output"; return 1; }
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = triage ] || false
}

@test "edited criteria at agent-review: the refusal names a route that works" {
  write_fixture T1 agent-review "touches: a" "criteria_sha: 0000"
  run tk_move T1 ready-for-human reviewer "PR ready"
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"move it to agent-working first, then to ready-for-human"* ]] || { echo "$output"; return 1; }
  tk_move T1 agent-working reviewer
  tk_move T1 ready-for-human planner "Q: keep the edit? Tried: the gate. Default: revert"
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = ready-for-human ] || false
}

@test "no criteria stamp at agent-review: the refusal names a route that works" {
  write_fixture T1 agent-review "touches: a" "criteria_sha:"
  run tk_move T1 ready-for-human reviewer "PR ready"
  [ "$status" -eq 3 ] || false
  [[ "$output" == *"no criteria stamp"*"move it to agent-working first"* ]] || { echo "$output"; return 1; }
}
