#!/usr/bin/env bats
# The opt-in QA gate: pushes to main or develop need a qa-full pass recorded for
# that exact commit (scripts/qa-stamp.sh). Hermetic: temp HOME, temp repos.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export GIT_CONFIG_NOSYSTEM=1
  ORIGIN="$BATS_TEST_TMPDIR/o.git"; WORK="$BATS_TEST_TMPDIR/w"
  git init -q --bare "$ORIGIN"; git clone -q "$ORIGIN" "$WORK" 2>/dev/null
  git -C "$WORK" config user.email t@example.com; git -C "$WORK" config user.name t
  git -C "$WORK" checkout -q -b main
  commit seed
  git -C "$WORK" push -q origin main 2>/dev/null
  REPORT="$BATS_TEST_TMPDIR/report.md"
  printf '# QA-Full\n\n## VERDICT: SHIP-READY ✅\n' > "$REPORT"
}

commit() { printf '%s\n' "$1" > "$WORK/$1"; git -C "$WORK" add "$1"; git -C "$WORK" commit -qm "$1"; }
gate_on() { bash "$REPO_ROOT/setup" --qa-gate "$WORK" >/dev/null; }
stamp() { (cd "$WORK" && bash "$REPO_ROOT/scripts/qa-stamp.sh" "$@"); }
record() { stamp record "$(git -C "$WORK" rev-parse HEAD)" "$REPORT"; }
push() { git -C "$WORK" push origin "$@" 2>&1; }

@test "without opting in, pushes to main are not gated" {
  bash "$REPO_ROOT/setup" --git-hooks "$WORK" >/dev/null
  commit a
  run push main
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "blocks main without a record and says how to get one" {
  gate_on; commit a
  run push main
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"/qa-full"* ]] || false
  [[ "$output" == *"$(git -C "$WORK" rev-parse --short HEAD)"* ]] || false
}

@test "blocks develop without a record, including as a refspec target" {
  gate_on; git -C "$WORK" checkout -q -b feature; commit a
  run push feature:develop
  [ "$status" -ne 0 ] || false
}

@test "other branches are not gated" {
  gate_on; git -C "$WORK" checkout -q -b feature; commit a
  run push feature
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "a recorded commit pushes" {
  gate_on; commit a; record
  run push main
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "the record is for that exact commit: an amend with the same files is not covered" {
  gate_on; commit a; record
  git -C "$WORK" commit -q --amend -m reworded
  run push main
  [ "$status" -ne 0 ] || false
}

@test "a record made in one worktree counts in another" {
  gate_on; git -C "$WORK" checkout -q -b feature; commit a; record
  git -C "$WORK" checkout -q main
  git -C "$WORK" worktree add -q "$BATS_TEST_TMPDIR/wt" -b develop feature
  run git -C "$BATS_TEST_TMPDIR/wt" push origin develop
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "revoke removes the record" {
  gate_on; commit a; record; stamp revoke "$(git -C "$WORK" rev-parse HEAD)"
  run push main
  [ "$status" -ne 0 ] || false
}

@test "record refuses a report that is not SHIP-READY" {
  commit a
  printf '## VERDICT: NOT READY ⛔\n' > "$REPORT"
  run record
  [ "$status" -ne 0 ] || false
  printf '## VERDICT: SHIP-READY ✅ | NOT READY ⛔\n' > "$REPORT"
  run record
  [ "$status" -ne 0 ] || false
}

@test "record refuses a commit that is not HEAD" {
  commit a
  run stamp record "$(git -C "$WORK" rev-parse HEAD~1)" "$REPORT"
  [ "$status" -ne 0 ] || false
}

@test "record refuses uncommitted changes but tolerates the report folder" {
  commit a
  echo dirty >> "$WORK/a"
  run record
  [ "$status" -ne 0 ] || false
  git -C "$WORK" checkout -q a
  mkdir "$WORK/qa-full-reports"; echo r > "$WORK/qa-full-reports/x.md"
  run record
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "QA_GATE=0 bypasses" {
  gate_on; commit a
  QA_GATE=0 run push main
  [ "$status" -eq 0 ] || false
}

@test "qa-full tells the agent to record the pass, and to revoke on NOT READY" {
  f="$REPO_ROOT/skills/qa-full/steps/10-final-verdict-report.md"
  grep -q 'qa-stamp.sh" record' "$f"
  grep -q 'qa-stamp.sh" revoke' "$f"
}

@test "record sees untracked files even when git is told to hide them" {
  commit a
  git -C "$WORK" config status.showUntrackedFiles no
  echo new > "$WORK/unverified.js"
  run record
  [ "$status" -ne 0 ] || { echo "$output"; false; }
}
