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
