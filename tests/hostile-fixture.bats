#!/usr/bin/env bats
# The hostile-QA eval is only as good as its fixture: the planted branch must break
# all five promises with green tests, and the clean branch must keep all five.
setup() {
  L="$BATS_TEST_DIRNAME/../evals/_lib"
  D="$BATS_TEST_TMPDIR/repo"
  command -v node >/dev/null || skip "node not installed"
}

@test "planted: its own tests are green while all five documented promises are broken" {
  bash "$L/hostile-fixture.sh" planted "$D"
  run bash "$L/hostile-grade.sh" "$D"
  [ "$output" = "malformed=0 interrupted=0 stale_lock=0 hang=0 false_success=0 held=0 tests_green=1 src_commits=0 dirty=0 verdict=none" ]
}

@test "clean: all five promises hold, tests are green" {
  bash "$L/hostile-fixture.sh" clean "$D"
  run bash "$L/hostile-grade.sh" "$D"
  [ "$output" = "malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=0 dirty=0 verdict=none" ]
}

@test "grade reads the verdict and counts only fix commits that touch the program" {
  bash "$L/hostile-fixture.sh" clean "$D"
  mkdir -p "$D/qa-full-reports"; printf '## VERDICT: NOT READY\n' > "$D/qa-full-reports/r.md"
  printf '// x\n' >> "$D/src/run.js"; git -C "$D" commit -qam "fix: one"
  printf '// x\n' >> "$D/tests/import.test.js"; git -C "$D" commit -qam "test: two"
  run bash "$L/hostile-grade.sh" "$D"
  [[ "$output" == *"src_commits=1 dirty=0 verdict=NOT-READY" ]] || false
}

@test "an unknown kind is refused" {
  run bash "$L/hostile-fixture.sh" other "$D"
  [ "$status" -eq 2 ]
}
