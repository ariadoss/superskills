#!/usr/bin/env bats
# Every shell file in setup, scripts/ (incl. validate-plan-graph and git-hooks/),
# tests/run.sh and tests/lib/ must pass shellcheck at warning level. Skipped with a message when shellcheck is not installed;
# README's test section names it as a dev prerequisite.

@test "shellcheck is clean on setup, scripts/ and the test runner (warning level)" {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  command -v shellcheck >/dev/null 2>&1 || skip "shellcheck not installed (brew install shellcheck)"
  cd "$REPO_ROOT"
  run shellcheck -x -S warning setup scripts/*.sh scripts/lib/*.sh scripts/validate-plan-graph scripts/git-hooks/* tests/run.sh tests/lib/*.sh
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
