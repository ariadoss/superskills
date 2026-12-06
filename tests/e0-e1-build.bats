#!/usr/bin/env bats
# Light checks for evals/e0-e1/build.py: the manifest size, and that no
# generated prompt names the hidden key directory.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  BUILD="$REPO_ROOT/evals/e0-e1/build.py"
  P="$BATS_TEST_TMPDIR/prompts"
  M="$BATS_TEST_TMPDIR/manifest.jsonl"
}

# 24 E-0 cases x 2 arms = 48; judge hardening: 50 BEFORE calls plus 129 AFTER
# calls (one per claim) = 179; 24 E-1 cases x 2 arms = 48. Total 275.
@test "manifest has the hand-computed line count" {
  run timeout 60 python3 "$BUILD" --prompts-dir "$P" --manifest "$M"
  [ "$status" -eq 0 ]
  run timeout 10 wc -l < "$M"
  [ "$status" -eq 0 ]
  [ "$(tr -d ' ' <<< "$output")" = "275" ]
}

@test "no prompt file mentions the key directory" {
  run timeout 60 python3 "$BUILD" --prompts-dir "$P" --manifest "$M"
  [ "$status" -eq 0 ]
  run timeout 30 grep -rl "KEY" "$P"
  [ "$status" -eq 1 ]
}
