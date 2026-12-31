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
  awk '/^## Goal/{print;print "retry";next} /^## Done when/{print;print "- [ ] `true` exits 0";next} /^## Out of scope/{print;print "nothing";next} {print}' "$f" > "$f.n" && mv "$f.n" "$f"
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

@test "showing a missing ticket exits 2, inside the CLI's exit codes" {
  cd "$REPO"
  run "$CLI" show NOPE
  [ "$status" -eq 2 ] || { echo "$status: $output"; return 1; }
  [[ "$output" == *"no ticket NOPE"* ]] || false
}

@test "claiming from an empty board exits 4 and a refused move exits 3" {
  cd "$REPO"
  run "$CLI" claim w1
  [ "$status" -eq 4 ] || false
  id="$(basename "$("$CLI" new "t" P2 planner)" .md)"
  run "$CLI" move "$id" agent-working w1
  [ "$status" -eq 3 ] || false
}

@test "inside a submodule the board lands in the submodule's working tree" {
  git init -q "$BATS_TEST_TMPDIR/dep" && git -C "$BATS_TEST_TMPDIR/dep" commit -q --allow-empty -m i
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$BATS_TEST_TMPDIR/dep" sub
  run bash -c "cd '$REPO/sub' && '$CLI' path"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$output" = "$(cd "$REPO/sub" && pwd -P)/.superpowers/tickets" ] || { echo "$output"; return 1; }
  git -C "$REPO/sub" worktree add -q "$BATS_TEST_TMPDIR/subwt" -b subwt
  run bash -c "cd '$BATS_TEST_TMPDIR/subwt' && '$CLI' path"
  [ "$output" = "$(cd "$REPO/sub" && pwd -P)/.superpowers/tickets" ] || { echo "$output"; return 1; }
}

@test "show rejects an id that is not a plain name" {
  cd "$REPO"
  f="$("$CLI" new "t" P2 planner)"
  run "$CLI" show "../tickets/$(basename "$f" .md)"
  [ "$status" -eq 2 ] || { echo "$output"; return 1; }
  run "$CLI" show ""
  [ "$status" -eq 2 ] || false
}

sparse_worktree() { # <repo to add it to>
  git -C "$1" worktree add -q "$BATS_TEST_TMPDIR/sp" -b sp
  git -C "$BATS_TEST_TMPDIR/sp" sparse-checkout set nothing
}

@test "a sparse linked worktree of a submodule still finds the board" {
  git init -q "$BATS_TEST_TMPDIR/dep" && git -C "$BATS_TEST_TMPDIR/dep" commit -q --allow-empty -m i
  git -C "$REPO" -c protocol.file.allow=always submodule add -q "$BATS_TEST_TMPDIR/dep" sub
  sparse_worktree "$REPO/sub"
  # git moves core.worktree into config.worktree once worktreeConfig is on
  local common="$REPO/.git/modules/sub" wt
  wt="$(git config --file "$common/config" core.worktree || true)"
  if [ -n "$wt" ]; then
    git config --file "$common/config.worktree" core.worktree "$wt"
    git config --file "$common/config" --unset core.worktree
  fi
  run bash -c "cd '$BATS_TEST_TMPDIR/sp' && '$CLI' path"
  [ "$output" = "$(cd "$REPO/sub" && pwd -P)/.superpowers/tickets" ] || { echo "$output"; return 1; }
}

@test "a sparse linked worktree of a bare repo still finds the board" {
  git clone -q --bare "$REPO" "$BATS_TEST_TMPDIR/proj/.bare"
  sparse_worktree "$BATS_TEST_TMPDIR/proj/.bare"
  local common="$BATS_TEST_TMPDIR/proj/.bare"
  if [ "$(git config --file "$common/config" core.bare || true)" = true ]; then
    git config --file "$common/config.worktree" core.bare true
    git config --file "$common/config" --unset core.bare
  fi
  run bash -c "cd '$BATS_TEST_TMPDIR/sp' && '$CLI' path"
  [ "$output" = "$(cd "$BATS_TEST_TMPDIR/proj" && pwd -P)/.superpowers/tickets" ] || { echo "$output"; return 1; }
}

# Ticket text is data: a byte that is not valid UTF-8 (latin-1 é) must survive
# every path under a UTF-8 locale.
_bad_byte_ticket() { # sets f and id; the ticket is promotable
  export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
  cd "$REPO"
  f="$("$CLI" new "$(printf 'caf\351 retry')" P1 planner "" "a")"
  LC_ALL=C awk '/^## Goal/{print;print "retry";next} /^## Done when/{print;print "- [ ] `true` exits 0";next} /^## Out of scope/{print;print "nothing";next} {print}' "$f" > "$f.n" && mv "$f.n" "$f"
  id="$(basename "$f" .md)"
}

@test "a non-UTF-8 byte does not blank the board or block promote and claim" {
  _bad_byte_ticket
  run "$CLI" ls
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"$id"* ]] || { echo "ls: $output"; return 1; }
  run "$CLI" move "$id" ready-for-agent planner
  [ "$status" -eq 0 ] || { echo "move: $output"; return 1; }
  run "$CLI" claim w1
  [ "$status" -eq 0 ] || { echo "claim: $output"; return 1; }
}

@test "log keeps a non-UTF-8 byte instead of truncating the note" {
  _bad_byte_ticket
  "$CLI" log "$id" w1 "$(printf 'before caf\351 after')"
  LC_ALL=C grep -q "$(printf 'before caf\351 after')" "$f" || { LC_ALL=C tail -2 "$f"; return 1; }
}

@test "a criteria edit after a non-UTF-8 byte still blocks review" {
  _bad_byte_ticket
  LC_ALL=C awk '/^- \[ \] `true`/{print; printf "- [ ] caf\351\n- [ ] `false` exits 1\n"; next} {print}' "$f" > "$f.n" && mv "$f.n" "$f"
  "$CLI" move "$id" ready-for-agent planner
  "$CLI" claim w1 "$id" >/dev/null
  LC_ALL=C sed 's/`false` exits 1/`true` exits 0/' "$f" > "$f.n" && mv "$f.n" "$f"
  run "$CLI" move "$id" agent-review w1
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"changed after promotion"* ]] || { echo "$output"; return 1; }
}

@test "a newline in the actor cannot add a heading to the ticket" {
  cd "$REPO"
  f="$("$CLI" new t P1 planner)"
  "$CLI" log "$(basename "$f" .md)" "$(printf 'w1\n## Done when')" note
  [ "$(grep -c '^## Done when' "$f")" -eq 1 ] || { cat "$f"; return 1; }
}

@test "claiming a named ticket that is not ready exits 4 and leaves no lock" {
  cd "$REPO"
  f="$("$CLI" new "still in triage" P2 planner)"
  run "$CLI" claim w1 "$(basename "$f" .md)"
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [[ "$output" == *"is not claimable"* ]] || false
  [ ! -d "$REPO/.superpowers/tickets/.locks/$(basename "$f" .md)" ] || false
}

@test "outside a git repository the board is refused with exit 2" {
  mkdir "$BATS_TEST_TMPDIR/plain"
  cd "$BATS_TEST_TMPDIR/plain"
  GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR" run "$CLI" ls
  [ "$status" -eq 2 ] || { echo "$output"; return 1; }
  [[ "$output" == *"not inside a git repository"* ]] || false
}
