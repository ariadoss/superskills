#!/usr/bin/env bats
# ./tests/run.sh: parallel file execution, --jobs/env handling, failure
# propagation, and direct single-file runs. Uses a fake `bats` on PATH so these
# tests never recurse into the real suite.

bats_require_minimum_version 1.5.0

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  WORK="$BATS_TEST_TMPDIR/repo"
  BIN="$BATS_TEST_TMPDIR/bin"
  MARK="$BATS_TEST_TMPDIR/mark"
  mkdir -p "$WORK/tests" "$BIN" "$MARK"
  cp "$REPO_ROOT/tests/run.sh" "$WORK/tests/run.sh"
  chmod +x "$WORK/tests/run.sh"
  printf '# a\n' > "$WORK/tests/a.bats"
  printf '# b\n' > "$WORK/tests/b.bats"
  PATH="$BIN:$PATH"
  export PATH MARK WORK
}

fake_bats() { # write a fake bats script from stdin
  cat > "$BIN/bats"
  chmod +x "$BIN/bats"
}

@test "--help documents --jobs and exits 0" {
  run bash "$WORK/tests/run.sh" --help
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"--jobs"* ]] || false
  # run as ./run.sh from inside tests/: the cd to the repo root must not lose the script
  run bash -c 'cd "$WORK/tests" && ./run.sh --help'
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"--jobs"* ]] || false
}

@test "--jobs rejects 0, non-numbers, empty and missing values, and unknown options with exit 2" {
  run bash "$WORK/tests/run.sh" --jobs 0
  [ "$status" -eq 2 ] || false
  [[ "$output" == *"positive number"* ]] || false
  for args in "--jobs two" "--jobs=" "-j" "--bogus"; do
    # shellcheck disable=SC2086 # split the flag list on purpose
    run bash "$WORK/tests/run.sh" $args
    [ "$status" -eq 2 ] || { echo "$args gave $status: $output"; return 1; }
  done
  run bash "$WORK/tests/run.sh" -j ""
  [ "$status" -eq 2 ] || { echo "-j '' gave $status"; return 1; }
}

@test "missing bats exits 127 with the install hint" {
  rm -f "$BIN/bats"
  run -127 env PATH="$BIN:/usr/bin:/bin:/usr/sbin:/sbin" bash "$WORK/tests/run.sh"
  [ "$status" -eq 127 ] || false
  [[ "$output" == *"brew install bats-core"* ]] || false
}

@test "runs test files concurrently when jobs > 1" {
  fake_bats <<'EOF'
#!/usr/bin/env bash
f="$(basename "$1")"
: > "$MARK/$f.started"
if [ "$f" = a.bats ]; then other=b.bats; else other=a.bats; fi
i=0
until [ -f "$MARK/$other.started" ] || [ "$i" -ge 50 ]; do
  sleep 0.1; i=$((i + 1))
done
[ -f "$MARK/$other.started" ]
EOF
  run bash "$WORK/tests/run.sh" --jobs 2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"parallel jobs"* ]] || false
}

@test "--jobs caps concurrency and a slow file never holds a free slot" {
  printf '# c\n' > "$WORK/tests/c.bats"
  fake_bats <<'EOF'
#!/usr/bin/env bash
f="$(basename "$1")"
: > "$MARK/$f.running"
ls "$MARK" | grep -c 'running$' > "$MARK/$f.count"
if [ "$f" = a.bats ]; then   # a finishes only once c has started
  i=0
  until [ -e "$MARK/c.bats.running" ] || [ -e "$MARK/c.bats.done" ] || [ "$i" -ge 50 ]; do
    sleep 0.1; i=$((i + 1))
  done
  [ -e "$MARK/c.bats.running" ] || [ -e "$MARK/c.bats.done" ] || exit 1
else
  sleep 0.2
fi
mv "$MARK/$f.running" "$MARK/$f.done"
EOF
  run bash "$WORK/tests/run.sh" --jobs 2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  for f in a b c; do
    [ "$(cat "$MARK/$f.bats.count")" -le 2 ] || { echo "$f saw $(cat "$MARK/$f.bats.count") running"; return 1; }
  done
  # progress lines come in finishing order: a starts first but waits for c, so b ends first
  b_line="$(printf '%s\n' "$output" | grep -n 'done  tests/b.bats' | cut -d: -f1)"
  a_line="$(printf '%s\n' "$output" | grep -n 'done  tests/a.bats' | cut -d: -f1)"
  [ -n "$b_line" ] && [ -n "$a_line" ] && [ "$b_line" -lt "$a_line" ] || { echo "$output"; return 1; }
}

@test "the default is the CPU count capped at 8; --jobs still goes higher" {
  printf '#!/bin/sh\necho 16\n' > "$BIN/sysctl"; chmod +x "$BIN/sysctl"
  for n in 3 4 5 6 7 8 9 10; do printf '# f\n' > "$WORK/tests/f$n.bats"; done
  fake_bats <<'EOF2'
#!/usr/bin/env bash
exit 0
EOF2
  run bash "$WORK/tests/run.sh"
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"with 8 parallel jobs"* ]] || false
  run bash "$WORK/tests/run.sh" --jobs 10
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"with 10 parallel jobs"* ]] || false
}

@test "SUPERSKILLS_TEST_JOBS=1 runs one serial bats invocation over all files" {
  fake_bats <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$MARK/args"
EOF
  run env SUPERSKILLS_TEST_JOBS=1 bash "$WORK/tests/run.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$MARK/args")" = "tests/a.bats
tests/b.bats" ] || false
}

@test "a failing file makes run.sh exit 1, prints its output, and still runs the rest" {
  fake_bats <<'EOF'
#!/usr/bin/env bash
if [ "$(basename "$1")" = a.bats ]; then echo "not ok 1 boom"; exit 1; fi
echo "ok 1 fine"
: > "$MARK/b-ran"
EOF
  run bash "$WORK/tests/run.sh" --jobs 2
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"not ok 1 boom"* ]] || false
  [[ "$output" == *"FAILED (1 of 2 files)"* ]] || false
  [[ "$output" == *"FAIL  tests/a.bats (exit 1)"* ]] || false
  [[ "$output" == *"tests/a.bats"* ]] || false
  [ -f "$MARK/b-ran" ] || false
}

@test "a file killed by a signal still ends in the FAILED summary, unstarted files too" {
  printf '# c\n' > "$WORK/tests/c.bats"
  fake_bats <<'EOF2'
#!/usr/bin/env bash
case "$1" in *a.bats) kill -9 "$PPID"; sleep 1 ;; esac
echo "ok 1 $1"
EOF2
  run bash "$WORK/tests/run.sh" --jobs 2
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAILED ("* ]] || false
  [[ "$output" == *"tests/a.bats did not finish"* ]] || false
  [[ "$output" == *"FAILED ("*"  tests/a.bats"* ]] || false
}

@test "an explicit test file runs only that file" {
  fake_bats <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$MARK/args"
EOF
  run bash "$WORK/tests/run.sh" --jobs 1 tests/b.bats
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$MARK/args")" = "tests/b.bats" ] || false
}
