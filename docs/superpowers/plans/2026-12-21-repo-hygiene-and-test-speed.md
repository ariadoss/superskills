# Repo Hygiene and Test Speed Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-development (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix the repo health issues found in the 2026-12-21 review: the slow serial test runner, unenforced shellcheck warnings with 17 findings, leaking generated files and an untracked plan/prereg backlog, README skill-count drift, and three tests that already fail on this branch (review D12). (The data-file compaction task was cut in review, D2.)

**Architecture:** Each fix is small and local. The test runner gets a portable bash job pool (no GNU parallel on this machine) so `./tests/run.sh` stays one command and runs files concurrently. A new `tests/shellcheck.bats` turns the static check into a suite gate, and the 17 findings are fixed in place, including retiring the dead `--extend-from` flag (still accepted, prints an ignored notice; review D10). `.gitignore` gains one block for generated eval artifacts and `tests/repo-hygiene.bats` pins it. README counts are corrected and pinned by new tests in `tests/readme-skills.bats`. (The JSON compaction was cut in review, D2.)

**Tech Stack:** bash 3.2-compatible shell (macOS), bats 1.12, shellcheck, git, python3 stdlib (`json`), Markdown.

**Assumptions:**
- Superskills is installed in Freebuff by running `./setup` in this checkout, because Freebuff's skill discovery reads `~/.claude/skills` and `~/.agents/skills` (`orchestrator.js: resolveSkillsDirs`). Already run on 2026-12-21: 106 skills linked (packs `coding,gstack`) from `/Users/danilosapad/Sites/superskills`. Reversible: re-run `./setup` from another checkout to repoint.
- `--extend-from` is dead code: parsed in `setup:45-47` and declared in the usage text, but no variable read exists anywhere (grep across `setup`, `scripts/`, `tests/` finds only the assignments and one test of its missing-argument error). Deleting it would make old callers exit 2 (unknown flag), so it stays accepted as a no-op with a stderr notice (review D10). Reversible.
- GNU `parallel` and `rush` are not installed (bats `--jobs` needs one), so `tests/run.sh` implements its own job pool. Basis: `command -v parallel` and `command -v rush` both miss. Reversible.
- The three untracked plans under `docs/superpowers/plans/` and the untracked `evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md` are finished records (the tree tracks 18 plans and 65 PREREG reports) and should be committed, not ignored. Reversible.
- The shellcheck gate skips with a message when shellcheck is absent, matching the repo's existing skip practice (`tests/pack-gstack-names.bats` skips without a live gstack; Chrome/spaCy tests skip). Reversible.
- CI stays off: GitHub Actions on a private repo costs money and CLAUDE.md forbids paid CI without an explicit decision. No task adds CI. The pre-flight merge brings in main's existing `.github/workflows/release.yml` (released in 2.58.3, already approved there); this plan adds no workflow and changes none.

---

## File Structure

| File | Responsibility (one reason to change) | Seam |
|---|---|---|
| `tests/run.sh` (modify) | CLI for the suite: parse `--jobs`/file args, pick parallelism, dispatch bats, propagate failure | argv + exit status |
| `tests/run-sh.bats` (new) | Tests the runner with a fake `bats` on PATH (barrier for concurrency, serial env override, failure propagation) | fake `bats` binary + marker files |
| `tests/shellcheck.bats` (new) | One gate test: shellcheck warning-level clean on `setup`, `scripts/*.sh`, `scripts/lib/*.sh`, `scripts/validate-plan-graph`, `scripts/git-hooks/*`, `tests/run.sh`, `tests/lib/*.sh` (review D18) | shellcheck exit status |
| `setup` (modify) | Retire `--extend-from`: drop its variable and usage line, keep it accepted with an ignored notice | argv |
| `tests/setup-cli.bats` (modify) | Add a test that `--extend-from <path>` still runs and prints the ignored notice; keep the missing-value test | none |
| `scripts/lib/export-lib.sh` (modify) | Add `shellcheck shell=bash` directive (sourced library, no shebang) | none |
| `scripts/lib/skills-lib.sh` (modify) | Silence SC2034 on `PACK_CODING` (used by `tests/profiles.bats`), drop redundant `".."` case pattern (already matched by `*..*`) | existing functions unchanged |
| `scripts/lib/version-lib.sh` (modify) | Silence SC2034 on `SUPERSKILLS_MANIFESTS` (consumed by `sync-version.sh`, `doctor-lib.sh`) | none |
| `scripts/lib/with-server.sh` (modify) | Use `_` for unused loop variable | none |
| `scripts/lib/qa-full-step-lib.sh` (modify) | Drop unused `roots` local | none |
| `scripts/lib/doctor-lib.sh` (modify) | Split `local` from command substitution (SC2155) | none |
| `scripts/lib/gstack-install-lib.sh` (modify) | Split `local aside` from assignment (SC2155) | none |
| `scripts/lib/destructive-patterns.sh` (modify) | Rename local `raw` to `seg_raw` in `destructive_reason` (clashes with `local -a raw` in `_dp_segment_reason`) | `destructive_reason` output unchanged |
| `scripts/humanize-prepush-hook.sh` (modify) | Explicit `cd ... \|\| exit 0` (fail open, SC2164) and quote `"@{push}..HEAD"` (SC1083) | hook exit status unchanged |
| `scripts/sync-gstack.sh` (modify) | Build an argv array for `git archive` instead of unquoted `$(cat)` (SC2046) | snapshot contents unchanged |
| `.gitignore` (modify) | Remove duplicate `qa-full-reports/`; one block ignoring generated eval artifacts | git ignore rules |
| `evals/README.md` (modify) | One paragraph naming generated (ignored) artifacts vs tracked keys/PREREG | docs |
| `qa.md` (delete) | One-off QA note from commit dbc295d, unreferenced; remove from root | git rm |
| `tests/repo-hygiene.bats` (new) | Pins: no duplicate ignore lines, artifacts ignored, no tracked file shadowed, no root `qa.md`, records tracked | `git check-ignore`, `git ls-files` |
| `docs/superpowers/plans/2026-11-18-debrief-and-skill-pruning.md`, `docs/superpowers/plans/2026-11-19-suite-stamp-gate.md`, `docs/superpowers/plans/2026-12-06-markdown-ticket-board.md`, `evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md` (track) | Commit finished records that are already on disk | git index |
| `README.md` (modify) | Fix coding-pack split (41 in-repo + 6 gstack, drop `/cso`, rename `/ship` to `/gstack-ship`), credits `174 marketing skills`, document `--jobs` and shellcheck | docs |
| `tests/readme-skills.bats` (modify) | Pin intro tree counts, coding-pack prose count against `PACK_CODING_*`, marketing credits count | sources `scripts/lib/skills-lib.sh` |

## Dependency Graph (machine-readable)

```plan-graph
# plan-graph v1
LAYER L0-green
GATE-EXIT L0-green: bats tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats
TASK 5 | deps: - | grain: full | verify: bats tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats | covers: AC11 | files: tests/plugin-manifests.bats,tests/vet-skill-eval-harness.bats

LAYER L1-test-runner
GATE-EXIT L1-test-runner: bats tests/run-sh.bats
TASK 1 | deps: 5 | grain: full | verify: bats tests/run-sh.bats | covers: AC1,AC2 | files: tests/run.sh,tests/run-sh.bats

LAYER L2-shellcheck
GATE-EXIT L2-shellcheck: bats tests/shellcheck.bats && bats tests/setup-cli.bats && bats tests/skills-lib.bats
TASK 2 | deps: 1 | grain: full | verify: bats tests/shellcheck.bats | covers: AC3 | files: tests/shellcheck.bats,setup,tests/setup-cli.bats,scripts/lib/export-lib.sh,scripts/lib/skills-lib.sh,scripts/lib/version-lib.sh,scripts/lib/with-server.sh,scripts/lib/qa-full-step-lib.sh,scripts/lib/doctor-lib.sh,scripts/lib/gstack-install-lib.sh,scripts/lib/destructive-patterns.sh,scripts/humanize-prepush-hook.sh,scripts/sync-gstack.sh,tests/sync-gstack.bats

LAYER L3-hygiene
GATE-EXIT L3-hygiene: bats tests/repo-hygiene.bats
TASK 3 | deps: 1 | grain: full | verify: bats tests/repo-hygiene.bats | covers: AC4,AC5,AC6,AC7 | files: .gitignore,evals/README.md,tests/repo-hygiene.bats,qa.md,docs/superpowers/plans,evals/reports

LAYER L4-readme
GATE-EXIT L4-readme: bats tests/readme-skills.bats && ./tests/run.sh
TASK 4 | deps: 2,3 | grain: full | verify: bats tests/readme-skills.bats | covers: AC8,AC10 | files: README.md,tests/readme-skills.bats
```

**Trust boundary:** This plan crosses none. It changes local test tooling, static-check fixes, ignore rules, and docs. The one security-adjacent edit removes a redundant `case` alternative in `_valid_skill_name` (`..` is already matched by `*..*`); `tests/profiles.bats` symlink-traversal tests guard it.

## Design Principles

- **DRY:** `tests/run-sh.bats` uses one fake `bats` helper; `tests/readme-skills.bats` sources `PACK_CODING_REPO` / `PACK_CODING_GSTACK` from `scripts/lib/skills-lib.sh` (same source as `tests/profiles.bats`) instead of copying counts. `.gitignore` keeps one entry per pattern; the duplicate `qa-full-reports/` is removed.
- **SOLID:** `tests/run.sh` keeps one responsibility (dispatch + collect); each per-file job (started by `xargs -P`, which refills any free slot) writes output and status to its own temp files, so jobs share no mutable state.
- **YAGNI:** No GNU parallel dependency, no new tool, no CI workflow, no extra flags beyond `--jobs`, `--help` and explicit file arguments. The dead `--extend-from` flag is retired (accepted, ignored, noticed) rather than implemented.

---

### Pre-flight: take in main (review D9)

Before Task 1, on `design-pack-gaps`:

```bash
git fetch origin main
git merge origin/main          # VERSION, README badge and plugin manifests conflict: keep this branch's 2.59.0 (main is 2.58.3), then ./scripts/sync-version.sh
shellcheck -f gcc -S warning setup scripts/*.sh scripts/lib/*.sh | wc -l   # expect 17 (the set listed in Task 2)
./tests/run.sh tests/readme-skills.bats
```

If the shellcheck set or README counts differ from this plan's numbers, update Tasks 2 and 4 before starting them.

### Task 5: Make the suite green, runs first (review D16): validate shipped files only, loosen one timing bound (review D12)

**Files:**
- Modify: `tests/plugin-manifests.bats`
- Modify: `tests/vet-skill-eval-harness.bats`

Baseline [measured 2026-12-21]: 3 tests fail in both serial and parallel runs. `claude plugin validate` (2.1.353) stops after 20,000 entries and reports `directory.incomplete`, which `tests/plugin-validation-report.py:24` treats as a failure; this checkout has 61,050 entries, almost all ignored eval output, against 2,924 tracked files. The 1 MB grading test takes 4.83–4.86 s alone against a 5 s bound.

- [ ] **Step 1: Confirm the red baseline**

Run: `bats tests/plugin-manifests.bats; bats -f '1 MB message' tests/vet-skill-eval-harness.bats`
Expected: `not ok 2` and `not ok 3` in plugin-manifests with `plugin directory checks did not complete` (in a checkout with ignored eval output); the timing test passes or fails by a fraction of a second.

- [ ] **Step 2: Validate a copy of what git would ship**

In `tests/plugin-manifests.bats`, add above `setup()`:

```bash
setup_file() {
  # The validator stops after 20,000 entries, and ignored local eval output can
  # push a checkout far past that. Validate only what git would ship: tracked
  # plus untracked-but-not-ignored files (deleted tracked files are skipped).
  # git init makes the copy a repository root, so the root README counts.
  local root
  root="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SHIP="$BATS_FILE_TMPDIR/ship"
  mkdir -p "$SHIP"
  ( cd "$root" && git ls-files -z -co --exclude-standard |
      while IFS= read -r -d '' f; do
        { [ -e "$f" ] || [ -L "$f" ]; } && printf '%s\0' "$f"
      done | tar --null -T - -cf - ) | tar -xf - -C "$SHIP"
  git init -q "$SHIP"
  export SHIP
}
```

In the two validate tests, replace `"$REPO_ROOT/$target"` with `"$SHIP/$target"` and `"$REPO_ROOT/.claude-plugin/plugin.json"` with `"$SHIP/.claude-plugin/plugin.json"`. Keep `$REPO_ROOT` everywhere else (the version and dir-name tests read the live tree).

- [ ] **Step 3: Loosen the grading bound**

In `tests/vet-skill-eval-harness.bats`, rename the test to `a 1 MB message of 2500 lines of 399 characters grades in under 20 seconds` and change `[ $((SECONDS - start)) -lt 5 ]` to `[ $((SECONDS - start)) -lt 20 ]`. It runs in about 4.8 s; a quadratic slowdown would take minutes, so the guard still catches the regression it was written for.

- [ ] **Step 4: Run both files, then the whole suite**

Run: `bats tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats && ./tests/run.sh`
Expected: both files pass, then the whole suite passes on the current serial runner (about 39 min, ending in bats' `ok` lines with no `not ok`). This green baseline is what Tasks 1–4 commit against (review D16). The parallel wall time is recorded at the end of Task 4.

- [ ] **Step 5: Commit**

```bash
git add tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats
git commit -m "tests: validate shipped files only and give the 1 MB grading guard headroom"
```

---

### Task 1: Parallel, argument-aware test runner

**Files:**
- Modify: `tests/run.sh`
- Test: `tests/run-sh.bats`

- [ ] **Step 1: Write the failing test file**

Create `tests/run-sh.bats`:

```bash
#!/usr/bin/env bats
# ./tests/run.sh: parallel file execution, --jobs/env handling, failure
# propagation, and direct single-file runs. Uses a fake `bats` on PATH so these
# tests never recurse into the real suite.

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
  run env PATH="$BIN:/usr/bin:/bin:/usr/sbin:/sbin" bash "$WORK/tests/run.sh"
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
```

- [ ] **Step 2: Run the tests to see them fail**

Run: `bats tests/run-sh.bats`
Expected: FAIL — the current `run.sh` ignores arguments, so `--help` returns bats' error, `--jobs 0` does not exit 2, and the concurrency barrier times out.

- [ ] **Step 3: Replace `tests/run.sh` with the parallel runner**

```bash
#!/usr/bin/env bash
# Run the superskills shell test suite (bats). This is the verification command
# referenced by ENGINEERING_STANDARDS.md and CLAUDE.md — run it before every
# commit that touches setup, scripts/, or the test fixtures.
#
# Usage: ./tests/run.sh [--jobs N] [test files...]
#   --jobs N     run up to N test files at once (default: CPU count, at most 8;
#                SUPERSKILLS_TEST_JOBS overrides; 1 or a single file runs bats directly)
#   test files   paths relative to the repo root; default: tests/*.bats
set -e

SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$SELF")/.."

usage() {
  sed -n '2,9p' "$SELF" | sed 's/^# \{0,1\}//'
}

JOBS=""
files=()
while [ $# -gt 0 ]; do
  case "$1" in
    -j|--jobs)
      [ $# -ge 2 ] && [ -n "$2" ] || { echo "--jobs needs a number" >&2; exit 2; }
      JOBS="$2"; shift 2 ;;
    --jobs=*)
      JOBS="${1#--jobs=}"
      [ -n "$JOBS" ] || { echo "--jobs needs a number" >&2; exit 2; }
      shift ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) files+=("$1"); shift ;;
  esac
done
if [ "${#files[@]}" -eq 0 ]; then
  files=(tests/*.bats)
fi

if ! command -v bats >/dev/null 2>&1; then
  echo "bats is not installed. Install it with:  brew install bats-core" >&2
  echo "(see https://github.com/bats-core/bats-core)" >&2
  exit 127
fi

if [ -z "$JOBS" ]; then
  JOBS="${SUPERSKILLS_TEST_JOBS:-}"
fi
if [ -z "$JOBS" ]; then
  JOBS="$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)"
  # at most 8 by default: the slowest file (~870 s) sets the wall time either way,
  # and less load keeps the suite's few wall-clock bounds steady (review D17)
  case "$JOBS" in *[!0-9]*|'') ;; *) [ "$JOBS" -gt 8 ] && JOBS=8 ;; esac
fi
case "$JOBS" in
  ''|*[!0-9]*|0) echo "--jobs needs a positive number, got: $JOBS" >&2; exit 2 ;;
esac
if [ "$JOBS" -gt "${#files[@]}" ]; then
  JOBS="${#files[@]}"
fi

if [ "$JOBS" -le 1 ] || [ "${#files[@]}" -le 1 ]; then
  echo "Running ${#files[@]} test file(s) serially..."
  exec bats "${files[@]}"
fi

echo "Running ${#files[@]} test files with $JOBS parallel jobs..."
OUTDIR="$(mktemp -d)"
export OUTDIR
trap 'rm -rf "$OUTDIR"' EXIT

# Feed "index file" pairs to xargs, which starts the next file as soon as any of
# the $JOBS slots frees up (bash 3.2 has no `wait -n`, and waiting on the oldest
# job lets one slow file idle every other slot). Each job writes its bats output
# and exit status to private files named by the zero-padded index.
idx=0
for f in "${files[@]}"; do
  idx=$((idx + 1))
  printf '%04d\0%s\0' "$idx" "$f"
done | xargs -0 -n 2 -P "$JOBS" bash -c \
  'rc=0; bats "$2" > "$OUTDIR/$1.out" 2>&1 || rc=$?; echo "$rc" > "$OUTDIR/$1.rc"
   if [ "$rc" = 0 ]; then echo "  done  $2"; else echo "  FAIL  $2 (exit $rc)"; fi' _ ||
  true  # xargs exits 125 and stops starting files when a job dies by signal; the
        # summary below reports that file and any unstarted ones (no .rc) as failed.
        # xargs does not wait for siblings then: they may outlive this script, and
        # their results are counted as not finished. Rare: only a killed worker.

failed=()
idx=0
for f in "${files[@]}"; do
  idx=$((idx + 1))
  num="$(printf '%04d' "$idx")"
  cat "$OUTDIR/$num.out" 2>/dev/null || echo "# $f produced no output"
  rc="$(cat "$OUTDIR/$num.rc" 2>/dev/null || echo missing)"
  if [ "$rc" = missing ]; then echo "# $f did not finish (killed, or never started)"; fi
  if [ "$rc" != 0 ]; then
    failed+=("$f")
  fi
done
if [ "${#failed[@]}" -gt 0 ]; then
  echo "" >&2
  echo "FAILED (${#failed[@]} of ${#files[@]} files):" >&2
  for f in "${failed[@]}"; do echo "  $f" >&2; done
  exit 1
fi
echo "All ${#files[@]} test files passed."
```

(`set -e` without `-u` on purpose: bash 3.2 treats empty array expansion as unbound under `set -u`.)

- [ ] **Step 4: Run the tests to see them pass**

Run: `bats tests/run-sh.bats`
Expected: PASS (10 tests).

- [ ] **Step 5: Smoke-test the real suite with a small selection**

Run: `./tests/run.sh tests/run-sh.bats tests/bats-assertions.bats`
Expected: `Running 2 test files with 2 parallel jobs...` and `All 2 test files passed.`

- [ ] **Step 6: Commit**

```bash
git add tests/run.sh tests/run-sh.bats
git commit -m "tests: run bats files in parallel with --jobs and file arguments"
```

---

### Task 2: Shellcheck gate and clear all 17 findings

**Files:**
- Create: `tests/shellcheck.bats`
- Modify: `setup`, `tests/setup-cli.bats`, `scripts/lib/export-lib.sh`, `scripts/lib/skills-lib.sh`, `scripts/lib/version-lib.sh`, `scripts/lib/with-server.sh`, `scripts/lib/qa-full-step-lib.sh`, `scripts/lib/doctor-lib.sh`, `scripts/lib/gstack-install-lib.sh`, `scripts/lib/destructive-patterns.sh`, `scripts/humanize-prepush-hook.sh`, `scripts/sync-gstack.sh`, `tests/sync-gstack.bats`

- [ ] **Step 1: Write the failing gate test**

Create `tests/shellcheck.bats`:

```bash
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
```

- [ ] **Step 2: Run it to confirm it fails on the 17 current findings**

Run: `bats tests/shellcheck.bats`
Expected: FAIL, output listing the 17 findings (SC2148 in `export-lib.sh`, SC2034 in `setup:47`, `skills-lib.sh:47`, `version-lib.sh:12`, `with-server.sh:31`, `qa-full-step-lib.sh:84`, SC2221/SC2222 in `skills-lib.sh:411`, SC2164/SC1083 in `humanize-prepush-hook.sh`, SC2046 in `sync-gstack.sh`, SC2178/SC2128 in `destructive-patterns.sh`, SC2155 in `doctor-lib.sh:297` and `gstack-install-lib.sh:127`).

- [ ] **Step 3: Fix the sourced-library and unused-variable findings**

`scripts/lib/export-lib.sh` — add the shell directive as the new line 1 (keep it sourced; no shebang):

```bash
# shellcheck shell=bash
# export-lib.sh — the shared source-overlap guard for the pure-copy export
```

`scripts/lib/skills-lib.sh` — replace line 47 with a commented suppression (the constant is consumed by `tests/profiles.bats`, which sources this lib):

```bash
# shellcheck disable=SC2034  # consumed by tests/profiles.bats (sources this file)
PACK_CODING="$PACK_CODING_REPO $PACK_CODING_GSTACK"
```

`scripts/lib/version-lib.sh` — add a commented suppression above `SUPERSKILLS_MANIFESTS` (consumed by `scripts/sync-version.sh` and `scripts/lib/doctor-lib.sh`):

```bash
# shellcheck disable=SC2034  # sourced by sync-version.sh and doctor-lib.sh
SUPERSKILLS_MANIFESTS=(
```

`scripts/lib/with-server.sh` — line 31:

```bash
  for _ in 1 2 3 4 5 6 7 8 9 10; do
```

`scripts/lib/qa-full-step-lib.sh` — line 84:

```bash
  local d r
```

- [ ] **Step 4: Fix the pattern, scoping, quoting and dead-flag findings**

`scripts/lib/skills-lib.sh` — line 411: `*..*` already matches `..`, so drop the redundant alternative:

```bash
    ""|/*|*/*|*..*|-*|".") return 1 ;;
```

`scripts/lib/doctor-lib.sh` — line 297:

```bash
  local g_real_root
  g_real_root="$(_doctor_realpath "$gstack_dir")"
```

`scripts/lib/gstack-install-lib.sh` — line 127:

```bash
            local aside
            aside="${dir}.broken-$(date +%Y%m%d%H%M%S)"
```

`scripts/lib/destructive-patterns.sh` — in `destructive_reason`, rename the scalar `raw` to `seg_raw` (it collides by name with `local -a raw` in `_dp_segment_reason`):

```bash
  local -a flat; local x seg_raw="" have=0 reason blanks=""
  IFS=$'\037\036' read -r -d '' -a flat <<< "$(_dp_segments "$1")"
  for x in "${flat[@]}"; do
    if [ "$have" = 0 ]; then seg_raw="$x"; have=1; continue; fi
    have=0
    case "$1" in *[Dd][Rr][Oo][Pp]*) blanks="$blanks $x" ;; esac
    reason="$(_dp_segment_reason "$seg_raw" "$x")" && { printf '%s' "$reason"; return 0; }
  done
```

`scripts/humanize-prepush-hook.sh` — line 37 (keep fail-open when not in a git repo) and line 53 (quote the refspec):

```bash
if [ -n "$TOP" ]; then cd "$TOP" || exit 0; fi
```

```bash
status="$( { git -c core.quotePath=false diff --name-status "@{push}..HEAD" 2>/dev/null \
              || git -c core.quotePath=false diff --name-status "origin/${branch:-main}..HEAD" 2>/dev/null \
              || git -c core.quotePath=false diff --name-status origin/HEAD..HEAD 2>/dev/null; } || true)"
```

`scripts/sync-gstack.sh` — replace the `files=` block (lines 71-74) with an argv array; keep `files` because line 109 counts it:

```bash
files="$(select_files)"
archive_args=()
while IFS= read -r f; do
    if [ -n "$f" ]; then archive_args+=("$f"); fi
done <<< "$files"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git -C "$UPSTREAM" archive HEAD --format=tar -- "${archive_args[@]}" | tar -x -C "$tmp"
```

`setup` — retire the dead `--extend-from` flag (review D10): delete line 8 `EXTEND_FROM=""` and usage line 22 (`  --extend-from <path>   overlay repo to extend from`), and replace the case arms at lines 45-47 with:

```bash
    --extend-from)     [ $# -ge 2 ] || { echo "--extend-from needs a path" >&2; exit 2; }
                       echo "--extend-from is ignored and will be removed" >&2; shift 2 ;;
    --extend-from=*)   echo "--extend-from is ignored and will be removed" >&2; shift ;;
```

Keep the existing `--extend-from without a value exits 2` test. Add, in `tests/setup-cli.bats` (red first: today the flag is silent):

```bash
@test "--extend-from is still accepted, ignored, and says so" {
  run bash "$REPO_ROOT/setup" --extend-from /nonexistent --list-skills
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"--extend-from is ignored"* ]] || false
}
```

- [ ] **Step 4b: Make a skill-less upstream fail with a reason (review D14)**

Today `skill_dirs=$(... | grep -E ... | ...)` fails under `set -euo pipefail` when the upstream has no `<dir>/SKILL.md`, and the script exits 1 with no message (probed 2026-12-21; `vendor/gstack` is left untouched). Red first: add to `tests/sync-gstack.bats`:

```bash
@test "an upstream with no skills fails with a reason and leaves vendor untouched" {
  NOSK="$BATS_TEST_TMPDIR/noskills"
  mkdir -p "$NOSK"
  echo "1.0" > "$NOSK/VERSION"
  echo "x" > "$NOSK/index.ts"
  git -C "$NOSK" init -q -b main
  git -C "$NOSK" -c user.name=t -c user.email=t@t add .
  git -C "$NOSK" -c user.name=t -c user.email=t@t commit -qm init
  run "$SCRIPT" --upstream "$NOSK" --vendor "$VENDOR"
  [ "$status" -ne 0 ]
  [[ "$output" == *"no skills found"* ]] || false
  [ -f "$VENDOR/old-skill/SKILL.md" ]
}
```

Run `bats -f 'no skills' tests/sync-gstack.bats` and confirm it fails on the message check. Then in `scripts/sync-gstack.sh` append an error branch to the `skill_dirs=` line:

```bash
skill_dirs="$(git -C "$UPSTREAM" ls-tree -r --name-only HEAD | grep -E '^[^/]+/SKILL\.md$' | cut -d/ -f1 | sort -u)" || {
    echo "error: no skills found in $UPSTREAM (no <dir>/SKILL.md at HEAD, or HEAD has no commits); vendor/gstack left unchanged." >&2
    exit 1
}
```

Re-run; it passes. (This also makes `archive_args` non-empty whenever the archive runs, so the array fix needs no empty-list guard.)

- [ ] **Step 5: Run the gate and the affected tests**

Run: `bats tests/shellcheck.bats tests/setup-cli.bats tests/skills-lib.bats tests/profiles.bats tests/humanize-prepush-hook.bats tests/sync-gstack.bats tests/destructive-guard.bats tests/qa-full-step-hook.bats tests/doctor-lib.bats tests/gstack-install-lib.bats`
Expected: PASS (all files). If shellcheck reports a new finding introduced by a fix, fix it before committing.

- [ ] **Step 6: Commit**

```bash
git add tests/shellcheck.bats setup tests/setup-cli.bats scripts/lib/export-lib.sh scripts/lib/skills-lib.sh scripts/lib/version-lib.sh scripts/lib/with-server.sh scripts/lib/qa-full-step-lib.sh scripts/lib/doctor-lib.sh scripts/lib/gstack-install-lib.sh scripts/lib/destructive-patterns.sh scripts/humanize-prepush-hook.sh scripts/sync-gstack.sh tests/sync-gstack.bats
git commit -m "chore: enforce shellcheck in the suite and fix all warning-level findings"
```

---

### Task 3: Repository hygiene — ignore generated eval output, track records, drop root note

**Files:**
- Modify: `.gitignore`, `evals/README.md`
- Create: `tests/repo-hygiene.bats`
- Delete: `qa.md`
- Track: `docs/superpowers/plans/2026-11-18-debrief-and-skill-pruning.md`, `docs/superpowers/plans/2026-11-19-suite-stamp-gate.md`, `docs/superpowers/plans/2026-12-06-markdown-ticket-board.md`, `evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md`

- [ ] **Step 1: Write the failing hygiene test**

Create `tests/repo-hygiene.bats`:

```bash
#!/usr/bin/env bats
# Repository hygiene: .gitignore has no duplicate entries and ignores generated
# eval artifacts without shadowing any tracked file; the root carries no
# one-off QA note; finished plan and PREREG records are tracked.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test ".gitignore has no duplicate non-comment lines" {
  dupes="$(grep -vE '^[[:space:]]*(#|$)' "$REPO_ROOT/.gitignore" | sort | uniq -d)"
  [ -z "$dupes" ] || { echo "duplicate .gitignore lines: $dupes"; return 1; }
}

@test "generated eval artifacts are ignored" {
  cd "$REPO_ROOT"
  for p in \
    evals/bro-KEY/sheets-map.json \
    evals/da-KEY/calibration-pack-vs-fd.jsonl \
    evals/da-KEY/judgemap.json \
    evals/da-KEY/owner-picks-pack-vs-fd.json \
    evals/re-KEY/sheet-map.json \
    evals/ra-rb/judge-out/x.txt \
    evals/ra-rb/judge-prompts/x.txt \
    evals/rc/vout/x.txt \
    evals/rc/vprompts/x.txt; do
    git check-ignore -q "$p" || { echo "not ignored: $p"; return 1; }
  done
}

@test "no tracked file is shadowed by an ignore pattern" {
  cd "$REPO_ROOT"
  shadowed="$(git ls-files -ci --exclude-standard)"
  [ -z "$shadowed" ] || { echo "tracked but ignored: $shadowed"; return 1; }
}

@test "root one-off QA notes are not carried in the tree" {
  [ ! -e "$REPO_ROOT/qa.md" ] || false
}

@test "the three completed plan docs and the design preregistration are tracked" {
  cd "$REPO_ROOT"
  for f in \
    docs/superpowers/plans/2026-11-18-debrief-and-skill-pruning.md \
    docs/superpowers/plans/2026-11-19-suite-stamp-gate.md \
    docs/superpowers/plans/2026-12-06-markdown-ticket-board.md \
    evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md; do
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 || { echo "not tracked: $f"; return 1; }
  done
}
```

- [ ] **Step 2: Run it to see it fail**

Run: `bats tests/repo-hygiene.bats`
Expected: FAIL on the duplicate `qa-full-reports/` line, the un-ignored artifact paths, the existing `qa.md`, and the untracked records.

- [ ] **Step 3: Clean `.gitignore`**

Delete the second `qa-full-reports/` occurrence (line 16; the first stays at line 6). Append this block at the end:

```gitignore
# Generated eval artifacts (run output, scratch maps, calibration scratch).
# Answer keys (evals/*-KEY/keys.json, runmap.json, repro/) and PREREG reports stay tracked.
evals/**/sheets-map.json
evals/**/sheet-map.json
evals/**/judgemap.json
evals/**/repromap.json
evals/**/owner-picks-*.json
evals/*-KEY/calibration-*.jsonl
evals/**/judge-out/
evals/**/judge-prompts/
evals/**/vout/
evals/**/vprompts/
```

- [ ] **Step 4: Document the rule in `evals/README.md`**

Append after the "In-session evals" paragraph:

```markdown
**Generated artifacts are never committed.** `sheets-map.json`, `sheet-map.json`,
`judgemap.json`, `repromap.json`, `owner-picks-*.json`, `calibration-*.jsonl`,
`judge-out/`, `judge-prompts/`, `vout/` and `vprompts/` under `evals/` are run
output; `.gitignore` covers them and `tests/repo-hygiene.bats` pins that they
stay ignored. Answer keys (`evals/*-KEY/keys.json`, `runmap.json`, `repro/`) and
`PREREG` reports are deliberate records and stay tracked. Never `git add -f` run
output.
```

- [ ] **Step 5: Remove the root note and track the finished records**

```bash
git rm qa.md
git add docs/superpowers/plans/2026-11-18-debrief-and-skill-pruning.md \
        docs/superpowers/plans/2026-11-19-suite-stamp-gate.md \
        docs/superpowers/plans/2026-12-06-markdown-ticket-board.md \
        docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md \
        evals/reports/2026-12-01-design-pack-heuristics-loop-PREREG.md
```

- [ ] **Step 6: Run the test and confirm no stray untracked files remain**

Run: `bats tests/repo-hygiene.bats`
Expected: PASS (5 tests).
Run: `git status --short`
Expected: only the intended modifications/staged additions, no `??` entries for eval artifacts or plans.

- [ ] **Step 7: Commit**

```bash
git add .gitignore evals/README.md tests/repo-hygiene.bats
git commit -m "chore: ignore generated eval artifacts, track plan/prereg records, drop root qa.md"
```

---

### Task 4: Fix README counts and pin them with tests

**Files:**
- Modify: `README.md`, `tests/readme-skills.bats`

- [ ] **Step 1: Write the failing tests**

Append these tests to `tests/readme-skills.bats`:

```bash
@test "the intro counts match the four skill trees" {
  line="$(grep -m1 ' in-repo skills + ' "$README")"
  counts="$(printf '%s\n' "$line" | sed -nE 's/^([0-9]+) in-repo skills \+ ([0-9]+) gstack skills \+ ([0-9]+) marketing skills \+ ([0-9]+) design skills.*/\1 \2 \3 \4/p')"
  [ -n "$counts" ] || { echo "intro count line not found"; return 1; }
  read -r inrepo gstack marketing design <<< "$counts"
  [ "$inrepo" = "$(find "$REPO_ROOT/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$gstack" = "$(ls -d "$REPO_ROOT"/vendor/gstack/*/SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$marketing" = "$(find "$REPO_ROOT/marketing-skills" -name SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$design" = "$(find "$REPO_ROOT/design-skills" -name SKILL.md | wc -l | tr -d ' ')" ] || false
}

@test "the coding pack prose count matches PACK_CODING_REPO and PACK_CODING_GSTACK" {
  source "$REPO_ROOT/scripts/lib/skills-lib.sh"
  repo_n="$(wc -w <<< "$PACK_CODING_REPO" | tr -d ' ')"
  gstack_n="$(wc -w <<< "$PACK_CODING_GSTACK" | tr -d ' ')"
  total=$((repo_n + gstack_n))
  line="$(grep -m1 -E '\([0-9]+ skills: [0-9]+ in-repo \+ [0-9]+ via gstack' "$README")"
  [[ "$line" == *"($total skills: $repo_n in-repo + $gstack_n via gstack"* ]] || { echo "coding pack line drift: $line (expected $total/$repo_n/$gstack_n)"; return 1; }
}

@test "the marketing credits line matches the marketing tree count" {
  line="$(grep -m1 '^- \[kostja94/marketing-skills\]' "$README")"
  count="$(find "$REPO_ROOT/marketing-skills" -name SKILL.md | wc -l | tr -d ' ')"
  [[ "$line" == *": $count marketing skills"* ]] || { echo "credits line drift: $line (expected $count)"; return 1; }
}
```

- [ ] **Step 2: Run the tests to see two of them fail**

Run: `bats tests/readme-skills.bats`
Expected: FAIL — the coding-pack test reports `(47 skills: 40 in-repo + 7 via gstack` but expected `47/41/6`; the credits test reports `172` but expected `174`. The intro-counts test passes.

- [ ] **Step 3: Fix the README prose**

In the coding-pack paragraph (README.md:28, the sentence starting "by default**"), replace `(47 skills: 40 in-repo + 7 via gstack when a clone exists)` with:

```markdown
(47 skills: 41 in-repo + 6 via gstack when a clone exists)
```

In the same row, replace `and the seven gstack skills the QA gate executes through (`/review`, `/qa`, `/cso`, `/design-review`, `/ship`, `/browse`, `/setup-browser-cookies`)` with:

```markdown
and the six gstack skills the QA gate executes through (`/review`, `/qa`, `/design-review`, `/gstack-ship`, `/browse`, `/setup-browser-cookies`)
```

(`cso` was deleted upstream and `PACK_CODING_GSTACK` lists `gstack-ship`, not `ship`; `tests/profiles.bats` pins the roster at 47.)

In Credits (line 482), change `172 marketing skills` to `174 marketing skills`.

In "Engineering standards & tests", after the bats code block, add:

````markdown
`shellcheck` (warning level; `brew install shellcheck`) is checked by the suite as
`tests/shellcheck.bats`. `./tests/run.sh` runs test files in parallel across files
(`--jobs N`, default: CPU count, at most 8; `SUPERSKILLS_TEST_JOBS` overrides) and accepts
explicit test files:

```bash
./tests/run.sh                        # all tests, parallel across files
./tests/run.sh --jobs 1               # serial
./tests/run.sh tests/statusline.bats  # one file
```
````

- [ ] **Step 4: Run the tests to see them pass**

Run: `bats tests/readme-skills.bats`
Expected: PASS (5 tests).

Then run the final gate (AC10): `time ./tests/run.sh`. Expected: it ends with `All N test files passed.`. Record its wall time next to the 39 min 14 s serial baseline. Measured 2026-12-21 on the fixed tree: `./tests/run.sh` at the default 8 jobs passed all 126 test files in 11m 25.7s wall (rc=0), against the 39 min 14 s serial baseline.

- [ ] **Step 5: Commit**

```bash
git add README.md tests/readme-skills.bats
git commit -m "docs: fix README skill counts and document parallel runner and shellcheck"
```

---

## Test Plan & Verification

**Coverage target:** Every new branch in `tests/run.sh` (flag parsing, jobs resolution, serial path, parallel path, failure aggregation) is exercised by at least one `tests/run-sh.bats` test; every new bats test asserts its own failure mode; `shellcheck -x -S warning` reports zero findings on `setup`, `scripts/*.sh`, `scripts/lib/*.sh`, `scripts/validate-plan-graph`, `scripts/git-hooks/*`, `tests/run.sh`, `tests/lib/*.sh`.

**Critical paths (must pass before ship):**
- Full suite with default parallel settings → `./tests/run.sh` exits 0 and finishes in one parallel run.
- Concurrency barrier → `bats tests/run-sh.bats -f concurrent` passes (serial would time out the 5 s barrier).
- Shellcheck gate → `bats tests/shellcheck.bats` exits 0 with shellcheck installed.
- Repo hygiene → `bats tests/repo-hygiene.bats` exits 0 and `git status --short` shows no untracked artifact/plan files.
- Humanize scoring → `bats tests/humanize-toolkit.bats tests/lexical-baseline.bats` still exits 0 (the JSON file is untouched: D2 cut its compaction).

**Edge cases & error paths:**
- `--jobs 0` / `--jobs two` → exit 2 with "positive number" → `tests/run-sh.bats` `--jobs rejects 0, non-numbers, empty and missing values, and unknown options with exit 2`.
- `bats` missing → exit 127 with `brew install bats-core` hint → `tests/run-sh.bats` `missing bats exits 127`.
- One failing file among passing files → exit 1, failing output printed, other files still complete → `tests/run-sh.bats` `a failing file makes run.sh exit 1...`.
- More jobs than files → clamped to the file count, so xargs never gets a `-P` above the number of files (code branch covered indirectly by every 2-file test with `--jobs 2`).
- Hook run outside a git repo → still exits 0 silently → existing `tests/humanize-prepush-hook.bats` `degrades to silent allow outside a git repo`.
- Skill name `..` and `a/../b` → still rejected after dropping the redundant `".."` case → existing `tests/skills-lib.bats` / `tests/profiles.bats` traversal tests.
- `sync-gstack.sh` with paths containing spaces → argv array preserves them → existing `tests/sync-gstack.bats` + shellcheck SC2046 gone.
- A new ignore pattern that matches a tracked file → `git ls-files -ci --exclude-standard` non-empty → `tests/repo-hygiene.bats` `no tracked file is shadowed`.

**Regression guards:**
- `setup --bogus` and a valueless `setup --extend-from` exit 2; `setup --extend-from <path>` runs and prints the ignored notice → `tests/setup-cli.bats`.
- `tests/profiles.bats` roster stays 47 and `PACK_CODING` still sourceable → untouched.
- `tests/readme-skills.bats` header/row tests still pass alongside the new count tests.
- `tests/sync-gstack.bats` snapshot and checklist refresh unchanged.
- `tests/export-humanize.bats` byte-identity still passes (no exported file changes in this plan).

**Verification commands:**
- Unit: `./tests/run.sh` — expected: all test files pass (parallel default).
- Static: `shellcheck -x -S warning setup scripts/*.sh scripts/lib/*.sh scripts/validate-plan-graph scripts/git-hooks/* tests/run.sh tests/lib/*.sh` — expected: exit 0, no output.
- Hygiene: `git status --short` — expected: clean after the final commit; no `??` eval artifacts or plans.

**Acceptance criteria:**

| id | criterion (pass/fail, no subjective language) | covering task(s) | test | command |
|----|-----------------------------------------------|------------------|------|---------|
| AC1 | With `--jobs 2`, two test files both reach their start barrier before either exits; run exits 0 | Task 1 | `runs test files concurrently when jobs > 1` | `bats tests/run-sh.bats -f concurrent` |
| AC2 | A failing bats file makes `./tests/run.sh` exit 1, prints its output, lists it under `FAILED`, and still runs the other files | Task 1 | `a failing file makes run.sh exit 1, prints its output, and still runs the rest` | `bats tests/run-sh.bats -f "failing file"` |
| AC3 | `shellcheck -x -S warning setup scripts/*.sh scripts/lib/*.sh scripts/validate-plan-graph scripts/git-hooks/* tests/run.sh tests/lib/*.sh` exits 0 and `tests/shellcheck.bats` passes | Task 2 | `shellcheck is clean on setup, scripts/ and the test runner (warning level)` | `bats tests/shellcheck.bats` |
| AC4 | `.gitignore` has no duplicate non-comment lines and ignores every listed generated eval artifact path | Task 3 | `.gitignore has no duplicate...` and `generated eval artifacts are ignored` | `bats tests/repo-hygiene.bats` |
| AC5 | No tracked file is shadowed by an ignore pattern (`git ls-files -ci --exclude-standard` is empty) | Task 3 | `no tracked file is shadowed by an ignore pattern` | `bats tests/repo-hygiene.bats -f shadowed` |
| AC6 | `evals/README.md` contains the "Generated artifacts are never committed" paragraph naming the ignored artifact patterns and the tracked keys/PREREG | Task 3 | file check | `grep -q "Generated artifacts are never committed" evals/README.md` |
| AC7 | `qa.md` is absent from the working tree and index; the three plan docs and the design PREREG are tracked | Task 3 | `root one-off QA notes...` and `the three completed plan docs...` | `bats tests/repo-hygiene.bats -f tracked` |
| AC8 | README intro tree counts, coding-pack split (47 = 41 in-repo + 6 gstack) and marketing credits (174) match the trees and `PACK_CODING_*` | Task 4 | three new tests in `tests/readme-skills.bats` | `bats tests/readme-skills.bats` |
| AC10 | The full suite passes in one `./tests/run.sh` run with default parallel settings | Task 4 (final gate) | whole suite | `./tests/run.sh` |
| AC11 | `plugin-manifests.bats` validates only shipped files (passes in a checkout with over 20,000 ignored entries) and the 1 MB grading bound is 20 s | Task 5 (runs first) | the two edited tests | `bats tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats` |

## Engineering Review Notes (second pass)

A condensed `/plan-eng-review` pass was run against the draft before saving:

- **Scope / drift:** README originally claimed 40 in-repo + 7 gstack while `PACK_CODING_REPO` has 41 names and `PACK_CODING_GSTACK` has 6 (47 total, matching `tests/profiles.bats:55`); the plan corrects the split and removes the deleted `/cso`. Marketing credits 172 → 174 matches the tree count.
- **Hidden coupling found:** `scripts/sync-gstack.sh:109` still uses `$files` for the file count, so the SC2046 fix keeps `files` and adds a separate `archive_args` array rather than replacing it.
- **Shellcheck suppressions justified:** `PACK_CODING` and `SUPERSKILLS_MANIFESTS` are consumed by callers that source the libs (`tests/profiles.bats`, `scripts/sync-version.sh`, `scripts/lib/doctor-lib.sh`); disable comments carry the reason instead of deleting live constants.
- **Bash 3.2:** `tests/run.sh` avoids `set -u` and `wait -n`; array slicing and `<<<` are 3.2-safe. BSD `xargs -0 -n 2 -P N` caps concurrency and refills each free slot at once, without GNU parallel or `wait -n`.
- **Test isolation:** the runner test copies `run.sh` into `$BATS_TEST_TMPDIR`, so it never globs or recurses into the real suite; the fake `bats` is the only seam.
- **Test plan gap closed:** added AC5 (no tracked file shadowed by new ignore rules) and AC6 (evals README paragraph) so the hygiene change is verified from both sides.
- **Deferred (not in scope):** enabling CI (paid decision); gstack vendor snapshot being behind live (`name: ship` vs live `gstack-ship`) — that belongs to `./scripts/sync-gstack.sh`, not this plan.

## Execution Handoff

Plan complete and saved to `docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md`. Two execution options:

1. **Subagent-Driven (recommended)** — dispatch a fresh subagent per task with review between tasks.
2. **Inline Execution** — execute tasks in this session with checkpoints.

Which approach?

## Decision ledger

### Scope record (plan-eng-review, 2026-12-21)
feature answers: D2 "Cut Task 5 (recommended)"; structure: A "Original arrangement (recommended)" (D3); accepted scope: Tasks 1–4 as written in the original file arrangement (new `tests/run-sh.bats`, `tests/shellcheck.bats`, `tests/repo-hygiene.bats`; rewritten `tests/run.sh`); Task 5 (compact `skills/humanize/toolkit/eq_bench_slop_phrase_prob_adjustments.json`) removed; pending remedies: R1, R2, R3, R4, R5, R6 (all since approved: D4–D9)
Prerequisite: D1 "Skip office-hours (recommended)".

### R1: parallel runner result-file names
Finding: 1, CRITICAL, confidence 10/10, plan Task 1 `tests/run.sh` (plan lines 266–285), reviewer plan-eng-review
Plan baseline: `run_one` writes `$outdir/$idx.out` / `.rc` with the bare index (`1`, `2`); the collector reads `$outdir/$(printf '%04d' "$idx").out` (`0001.out`). Original proposal, unapproved.
Runtime evidence: by reading the plan code: the names never match, so the first `cat "$outdir/0001.out"` fails, and under `set -e` the parallel path exits nonzero after printing nothing. Task 1 Step 4 "PASS (7 tests)", AC1, AC2 and AC10 cannot hold as written.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R1 result-file name | writer `N`, reader `000N` (mismatch) | writer and reader both use the zero-padded `printf '%04d'` name, computed once and passed to `run_one` | leave as written |
| R2–R6 | pending | pending | pending |
Question D4:
D4 — Fix the parallel runner's result-file name mismatch in Task 1?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 1 tests/run.sh.
ELI10: The new runner runs test files side by side and saves each one's output to a temp file. It saves them as `1.out`, `2.out`, but reads them back as `0001.out`, `0002.out`. The names never match, so the very first read fails and the parallel run dies with no test output. The plan's own runner tests would fail on day one.
Stakes if we pick wrong: `./tests/run.sh` breaks for everyone on the default parallel path, which is the whole point of Task 1.
Recommendation: A because one shared padded name in both places fixes it, and the plan's existing concurrency and failing-file tests already prove it.
Completeness: A=10/10, B=2/10
Header: Runner names
Options:
A) Use one padded name (recommended)
✅ Writer and reader both use the same `printf '%04d'` name, computed once in the loop and passed to run_one.
✅ The plan's existing tests (output order, failing file, exit code) cover it, so no new test is needed.
❌ A one-line change to the plan's Task 1 code block, made before anyone executes the plan.
B) Leave as written
✅ No edit to the plan; whoever executes it finds the bug when Task 1's tests go red.
✅ The failure is loud and immediate, so it can't ship silently past Step 4.
❌ Task 1 is known to fail; the executor has to debug and fix it mid-run anyway.

State: approved
Actual answer: A) Use one padded name (recommended), D4 answer 2026-12-21
Accepted scope: Task 1 `tests/run.sh` launch loop passes `"$(printf '%04d' "$idx")"` to `run_one`, so writer and collector use the same `000N` name; no new test (existing run-sh.bats tests cover it). Applied to the Task 1 code block.
History: none

### R2: calibration ignore pattern shadows a tracked file
Finding: 2, CRITICAL, confidence 10/10, plan Task 3 `.gitignore` block (plan line 558), reviewer plan-eng-review
Plan baseline: Task 3 adds `evals/**/calibration-*.jsonl`. Original proposal, unapproved.
Runtime evidence: `git ls-files -ci -x 'evals/**/calibration-*.jsonl'` lists the tracked `evals/debrief-v2/regrade/calibration-pairs.jsonl`, so AC5 ("no tracked file is shadowed") fails once R4 makes that test real. `git ls-files -ci -x 'evals/*-KEY/calibration-*.jsonl'` lists 0 files; no tracked `*-KEY` folder holds a calibration file.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R2 calibration pattern | `evals/**/calibration-*.jsonl` (shadows 1 tracked file) | `evals/*-KEY/calibration-*.jsonl` | `evals/**/calibration-*.jsonl` plus `!evals/debrief-v2/regrade/calibration-pairs.jsonl` |
| R1 | approved (D4 A) | unchanged | unchanged |
| R3–R6 | pending | pending | pending |
Question D5:
D5 — Narrow Task 3's calibration ignore pattern so it stops hiding a tracked file?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 3 .gitignore.
ELI10: Task 3 tells git to ignore every `calibration-*.jsonl` under `evals/`. One such file is already committed on purpose: `evals/debrief-v2/regrade/calibration-pairs.jsonl`. Git keeps tracking it, but the plan's own "no tracked file is hidden by an ignore rule" test would fail, and a future copy next to it would be silently left out of commits. The file the plan wants ignored lives in `evals/da-KEY/`, so limiting the rule to the `*-KEY` folders catches it and nothing tracked.
Stakes if we pick wrong: AC5 fails, or a deliberate calibration record later gets dropped from a commit without anyone noticing.
Recommendation: A because it matches only the generated file and needs no exception list to keep current.
Completeness: A=10/10, B=8/10
Header: Calib pattern
Options:
A) Limit to *-KEY folders (recommended)
✅ `evals/*-KEY/calibration-*.jsonl` still ignores evals/da-KEY/calibration-pack-vs-fd.jsonl, the one stray file.
✅ Probed with git ls-files -ci: it matches 0 tracked files, so AC5 holds with no exception lines.
❌ A calibration file generated outside a *-KEY folder in future would show as untracked again.
B) Keep broad rule plus exception
✅ Ignores calibration files anywhere under evals/, including folders that don't exist yet.
✅ The one deliberate record stays visible through an explicit `!` negation line beside the rule.
❌ Each future deliberate calibration record needs its own `!` line, or it is silently left out.

State: approved
Actual answer: A) Limit to *-KEY folders (recommended), D5 answer 2026-12-21
Accepted scope: Task 3 `.gitignore` uses `evals/*-KEY/calibration-*.jsonl` in place of `evals/**/calibration-*.jsonl`; `evals/debrief-v2/regrade/calibration-pairs.jsonl` stays tracked and unshadowed. Applied to the Task 3 block.
History: none

### R4: shadow test calls `git ls-files -i` without `-c`
Finding: 3, CRITICAL, confidence 10/10, plan Task 3 `tests/repo-hygiene.bats` (plan line 521), AC5 (plan line 789), failure-modes line 766; reviewer plan-eng-review
Plan baseline: `shadowed="$(git ls-files -i --exclude-standard)"`. Original proposal, unapproved.
Runtime evidence: running that test body under bats 1.x here: `not ok 1 ... failed with status 128`, `fatal: ls-files -i must be used with either -o or -c`. `git ls-files -ci --exclude-standard` runs and today prints nothing.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R4 shadow check command | `git ls-files -i --exclude-standard` (exits 128) | `git ls-files -ci --exclude-standard` in the test, AC5 and failure-modes text | drop the shadow test and AC5 |
| R1, R2 | approved (D4 A, D5 A) | unchanged | unchanged |
| R3, R5, R6 | pending | pending | pending |
Question D6:
D6 — Fix the "no tracked file is hidden" test so git can actually run it?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 3 tests/repo-hygiene.bats.
ELI10: The test asks git to list committed files that an ignore rule also matches. As written, git refuses the command (it needs a `-c` flag to say "look at committed files") and exits with an error, so the test always fails. I ran it. Adding `-c` makes it work, and it's the check that would have caught the calibration-pattern bug in D5.
Stakes if we pick wrong: the test always fails, or with no test a future ignore rule can quietly hide a committed file again.
Recommendation: A because one flag makes the guard real, and it's already proven useful by the D5 bug it would have caught.
Completeness: A=10/10, B=4/10
Header: Shadow test
Options:
A) Add the -c flag (recommended)
✅ `git ls-files -ci --exclude-standard` runs cleanly and prints nothing today, so the test passes honestly.
✅ It catches exactly the D5 mistake: a broad ignore rule that matches a committed file.
❌ Three small text edits in the plan: the test, the AC5 command, and the failure-modes line.
B) Drop the test and AC5
✅ One less test file assertion to maintain; .gitignore changes go unchecked as they do today.
✅ No risk of the guard flagging an intentional ignored-but-tracked file someone adds later.
❌ Nothing stops a future broad ignore rule from silently hiding committed files again.

State: approved
Actual answer: A) Add the -c flag (recommended), D6 answer 2026-12-21
Accepted scope: `git ls-files -ci --exclude-standard` replaces `git ls-files -i --exclude-standard` in the Task 3 shadow test, the AC5 row and the failure-modes line. Applied.
History: none

### R3: credits test greps the wrong README line
Finding: 4, CRITICAL, confidence 10/10, plan Task 4 `tests/readme-skills.bats` (plan line 636), reviewer plan-eng-review
Plan baseline: `line="$(grep -m1 'kostja94/marketing-skills' "$README")"`. Original proposal, unapproved.
Runtime evidence: that grep returns README.md:434 ("From [kostja94/marketing-skills](...), stored directly in this repo..."), not the credits line at README.md:482 ("- [kostja94/marketing-skills](...): 172 marketing skills"). The test fails even after the 172 → 174 fix. `grep '^- \[kostja94/marketing-skills\]'` matches exactly one line, :482.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R3 credits-line locator | `grep -m1 'kostja94/marketing-skills'` (hits :434) | `grep -m1 '^- \[kostja94/marketing-skills\]'` (hits :482 only) | `grep -m1 'kostja94/marketing-skills.*marketing skills$'` |
| R1, R2, R4 | approved (D4 A, D5 A, D6 A) | unchanged | unchanged |
| R5, R6 | pending | pending | pending |
Question D7:
D7 — Point Task 4's credits test at the actual credits line in the README?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 4 tests/readme-skills.bats.
ELI10: The new test checks that the README's credits line says 174 marketing skills. It finds that line by searching for the first mention of "kostja94/marketing-skills", but the first mention is a section intro at line 434, not the credits bullet at line 482. So the test always fails, even after the count is fixed. Anchoring the search to the bullet's start (`- [kostja94/...]`) finds only the right line.
Stakes if we pick wrong: Task 4 can never go green, or a looser search could later latch onto another line and stop checking the count.
Recommendation: A because the bullet prefix matches exactly one README line today and reads plainly.
Completeness: A=10/10, B=9/10
Header: Credits grep
Options:
A) Anchor on the bullet prefix (recommended)
✅ `grep -m1 '^- \[kostja94/marketing-skills\]'` matches only README.md:482, the credits bullet.
✅ Rewording the section intro at line 434 can never break or fool the test.
❌ If the credits list is ever reformatted away from `- [name](url)` bullets, the test must change too.
B) Anchor on the line ending
✅ `grep -m1 'kostja94/marketing-skills.*marketing skills$'` keys on the phrase the test is checking.
✅ Survives a change of bullet style in the credits list, as long as the phrase ends the line.
❌ Breaks if a period or extra words are ever added after "marketing skills" on that line.

State: approved
Actual answer: A) Anchor on the bullet prefix (recommended), D7 answer 2026-12-21
Accepted scope: Task 4 credits test uses `grep -m1 '^- \[kostja94/marketing-skills\]' "$README"`, matching only the credits bullet (README.md:482). Applied.
History: none

### R5: the plan's own file stays untracked
Finding: 5, INFORMATIONAL, confidence 9/10, plan Task 3 Step 5 `git add` list (plan line 583) vs Step 6 and verification claims (plan lines 594, 755, 778), reviewer plan-eng-review
Plan baseline: Task 3 tracks three plans and one PREREG; Steps/verification expect `git status --short` to show no `??` plans. Original proposal, unapproved.
Runtime evidence: `git status` lists `docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md` as `??`, and it is in no `git add` list, so the "no `??` plans" checks at lines 594, 755 and 778 cannot pass.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R5 this plan's file | untracked, not in any add list | added to Task 3 Step 5 `git add` (no new bats assertion) | stays untracked; lines 594/755/778 say "except this plan" |
| R1–R4 | approved (D4–D7 A) | unchanged | unchanged |
| R6 | pending | pending | pending |
Question D8:
D8 — Commit this plan file itself in Task 3, alongside the other finished plans?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 3 Step 5.
ELI10: Task 3 commits three older plans so `git status` ends up clean, but it forgets the plan file you're executing. That file shows as untracked, so the plan's own "no untracked plans" checks can't pass. Adding it to the same `git add` line fixes that; the repo already tracks 18 plans in that folder, review notes included.
Stakes if we pick wrong: the clean-tree check fails at the end of Task 3 and in final verification, or the plan's record of its own review is lost.
Recommendation: A because the repo already commits finished plans, and this one now carries its review decisions.
Completeness: A=10/10, B=7/10
Header: Track plan
Options:
A) Add it to Task 3's git add (recommended)
✅ `git status --short` really ends clean, so the checks at plan lines 594, 755 and 778 pass as written.
✅ The plan's decision ledger from this review is kept in history next to the other 18 tracked plans.
❌ The commit carries a plan file that may still get edits while it's being executed.
B) Leave it untracked
✅ Keeps the plan out of history until execution finishes, so mid-run edits never need commits.
✅ The three older plans and the PREREG are still committed exactly as Task 3 planned.
❌ Three verification lines need an "except this plan" carve-out, and the review record stays local.

State: approved
Actual answer: A) Add it to Task 3's git add (recommended), D8 answer 2026-12-21
Accepted scope: Task 3 Step 5 `git add` also stages `docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md`; no new bats assertion. Applied.
History: none

### R6: branch is 10 commits behind main
Finding: 6, INFORMATIONAL, confidence 9/10, reality row already-done; `git log HEAD..origin/main` (10 commits, newest 6b01e44), reviewer plan-eng-review
Plan baseline: the plan executes on `design-pack-gaps` with no step to take in `origin/main`; its README counts and 17-finding shellcheck baseline were measured on this branch. Original proposal, unapproved.
Runtime evidence: `origin/main` changed `README.md` (version line `v2.58.1` → `v2.58.3`) and added or changed `scripts/publish-release.sh`, `scripts/check-upstream-drift.sh`, `scripts/export-design.sh` and `scripts/sync-strix-knowledge.sh`. Shellcheck on main's copies of those four: clean at warning level (one SC1091 info note only). The plan cannot move to a fresh branch off main: `scripts/lib/destructive-patterns.sh`, `scripts/lib/with-server.sh` and `evals/da-KEY/` exist only on this branch (70 commits ahead, no PR open).
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R6 main sync | none | new Step 0: `git merge origin/main`, then re-run `shellcheck -S warning setup scripts/*.sh scripts/lib/*.sh` and the README count checks before Task 1 | none; reconcile with main at /ship |
| R1–R5 | approved (D4–D8 A) | unchanged | unchanged |
Question D9:
D9 — Add a first step that merges main into this branch before Task 1?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, execution order.
ELI10: Main has 10 commits this branch doesn't have, including a README edit and four changed scripts. The plan's README edits and shellcheck counts were measured without them. I checked: main's new scripts are already shellcheck-clean, so the 17-finding count still holds, but the README version line will conflict. The plan can't move to a fresh branch because it fixes files that exist only here. Merging main first means conflicts show up before the work, not after.
Stakes if we pick wrong: a README merge conflict and a re-run of the README and shellcheck checks land at ship time instead of up front.
Recommendation: A because the merge is cheap now and makes the plan's counts true for the code that will actually land.
Completeness: A=9/10, B=6/10
Header: Merge main
Options:
A) Merge main first (recommended)
✅ The README conflict on the version line is settled before Task 4 edits nearby lines in the same file.
✅ The shellcheck gate in Task 2 then covers main's four new scripts too, so nothing slips in after.
❌ Adds one merge commit to design-pack-gaps before the plan's own work starts (human: ~10 min / CC: ~2 min).
B) Execute as written
✅ No merge commit before the work; the plan runs exactly as it was drafted, with no extra step.
✅ Main's four changed scripts are already shellcheck-clean, so the 17-finding count stays correct.
❌ The README version-line conflict and a rerun of the count tests are pushed to ship time.

State: approved
Actual answer: A) Merge main first (recommended), D9 answer 2026-12-21
Accepted scope: new "Pre-flight: take in main" section before Task 1: `git merge origin/main`, keep this branch's 2.59.0 on the VERSION/README/manifest conflicts and re-run `./scripts/sync-version.sh`, re-run warning-level shellcheck and `tests/readme-skills.bats`, adjust Tasks 2/4 if their numbers moved. Applied.
History: none

### R7: removing the public `--extend-from` flag
Finding: 7, P2, confidence 8/10, Section 1 Architecture / surface-check; `setup:22`, `setup:45-47`, reviewer plan-eng-review
Plan baseline: Task 2 deletes `--extend-from` parsing, its variable and usage line, and the `tests/setup-cli.bats:32` missing-value test. Original proposal, unapproved.
Runtime evidence: the flag has shipped in `./setup --help` since the first commit (8803acc) and nothing reads `EXTEND_FROM`. After deletion, `./setup --extend-from x` falls through to the unknown-flag branch added in 118f6f0 and exits 2 before installing anything. A team overlay script that still passes it would stop installing. The README "Extending for Your Team" recipe (README.md:236) does not use the flag.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R7 `--extend-from` | parsed into an unused variable (SC2034) | still accepted, prints `--extend-from is ignored and will be removed` to stderr, no variable; usage line removed; `setup-cli.bats` test changed to assert exit 0 plus the notice | deleted outright; passing it exits 2 as an unknown flag; `setup-cli.bats:32` test deleted |
| R1–R6 | approved (D4–D9) | unchanged | unchanged |
Question D10:
D10 — Should setup keep accepting the dead `--extend-from` flag with a warning, or drop it so it errors?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 2 shellcheck fix in setup.
ELI10: `./setup` has a `--extend-from` option that has been in its help text since day one but never did anything. Shellcheck flags the unused variable. The plan deletes the option, but setup now rejects unknown options with an error, so anyone's install script that still passes it would suddenly fail instead of installing. Keeping it as an ignored option with a warning fixes the shellcheck finding without breaking anyone.
Stakes if we pick wrong: a team's overlay install script that passes the flag stops installing superskills after an upgrade, with exit 2.
Recommendation: A because it clears the shellcheck finding and the misleading help line without breaking any existing caller.
Completeness: A=9/10, B=7/10
Header: extend-from
Options:
A) Ignore it with a warning (recommended)
✅ Old install scripts that pass --extend-from keep working and see a clear notice that it does nothing.
✅ The help text stops advertising it and shellcheck's unused-variable warning goes away all the same.
❌ Keeps two parsing lines for a flag that does nothing, to be removed at a later major version.
B) Delete it outright
✅ Smallest code: the option, its variable, its usage line and its test all go away in one edit.
✅ Matches the plan as written, so Task 2 needs no change to its setup edit or its test edit.
❌ Any caller still passing --extend-from now gets exit 2 and no install, a breaking change in a minor release.

State: approved
Actual answer: A) Ignore it with a warning (recommended), D10 answer 2026-12-21
Accepted scope: Task 2 keeps `--extend-from` accepted (missing value still exits 2), prints `--extend-from is ignored and will be removed` to stderr, drops `EXTEND_FROM` and the usage line; new setup-cli test asserts exit 0 plus the notice via `--list-skills`. Applied.
History: none

### R8: job pool waits on the oldest job, not the first free slot
Finding: 8, P1, confidence 9/10, Section 4 Performance; plan Task 1 launch loop (`wait "${pids[0]}"`), reviewer plan-eng-review
Plan baseline: the pool launches up to `$JOBS` files, then blocks on the oldest pid before launching the next, so one long file stalls every slot behind it. No test checks the concurrency cap. Original proposal, unapproved.
Runtime evidence: [measured: serial `./tests/run.sh`, 2026-12-21] 39 min 14 s wall, 1,885 of 1,888 pass. [measured: all 121 files under `xargs -P 16`] 893 s wall with the same 3 failures, so parallel runs add no new failures. `tests/export-humanize.bats` alone takes 869 s and is file 40 of 121. Simulating the plan's oldest-first pool on those per-file times gives 1,606 s; a pool that refills any free slot gives 892 s. bash 3.2 has no `wait -n`; BSD `xargs` supports `-0 -n 2 -P N` (checked).
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R8 pool | oldest-first `wait "${pids[0]}"` (~1,606 s simulated) | `xargs -0 -n 2 -P "$JOBS"` feeds `idx file` pairs to an inline `bash -c` that writes `$OUTDIR/$idx.out`/`.rc`; collector unchanged; new run-sh.bats test that 3 files under `--jobs 2` never exceed 2 at once and a slow first file does not hold the others back (~892 s simulated) | keep the oldest-first loop as written |
| R1–R7 | approved (D4–D10) | R1's padded name is now produced by the feed loop | unchanged |
Question D11:
D11 — Should the test runner refill any free slot (via xargs) instead of waiting on the oldest job?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 1 parallel runner.
ELI10: The plan's runner starts 16 test files, then waits for the first one it started before starting another. One file, export-humanize, takes 14.5 minutes, so once it is the oldest, the other 15 slots sit idle until it finishes. I measured every file and simulated both designs: the plan's pool takes about 27 minutes, a pool that starts the next file the moment any slot frees takes about 15. Today's serial run is 39 minutes. The built-in `xargs -P` tool does the second kind on macOS with no new dependency.
Stakes if we pick wrong: the suite takes about 27 minutes instead of about 15, and the plan's speed goal is mostly lost.
Recommendation: A because it nearly halves the parallel wall time using a standard tool, with less code than the hand-written loop.
Completeness: A=9/10, B=6/10
Header: Job pool
Options:
A) Use xargs -P (recommended)
✅ Measured file times simulate to about 15 min wall, versus about 27 min for the plan's oldest-first pool.
✅ Fewer lines than the pid-array loop, and a new test pins the 2-at-once cap and the no-stall behaviour.
❌ The per-file command becomes an inline bash -c string, a little less readable than a named function.
B) Keep oldest-first loop
✅ No change to Task 1's code block; the plan runs exactly as drafted and reviewed so far.
✅ Still faster than today's 39 minute serial run, at roughly 27 minutes simulated wall time.
❌ One slow file early in the list idles the other slots, so most of the possible speedup is lost.

State: approved
Actual answer: A) Use xargs -P (recommended), D11 answer 2026-12-21
Accepted scope: Task 1 runner feeds `%04d\0file\0` pairs to `xargs -0 -n 2 -P "$JOBS" bash -c ...`; collector treats a missing `.rc` as a failure and a missing `.out` as a notice; new run-sh.bats test "--jobs caps concurrency and a slow file never holds a free slot" (8 tests total). Prototyped: all 8 pass, the new test fails against the old oldest-first loop, shellcheck clean. Applied.
History: 2026-12-21, Section 3 test review, within this approved contract ("a failing file makes run.sh exit 1, prints its output, and still runs the rest"; "--jobs rejects non-numbers with exit 2"), no new policy: (1) a probe killing one worker with SIGKILL made xargs exit 125 and `set -e` end the script before the summary, with no outputs and no FAILED list; the xargs pipeline now ends `|| true` and the collector prints "# <file> did not finish (killed, or never started)" for a missing `.rc`, pinned by a new test (9 tests total); (2) `--jobs=` and `-j ""` silently fell back to the CPU count; both now exit 2, and the rejection test also covers `-j` with no value and an unknown option. Prototyped: 9/9 green on five runs; each new assertion fails with its fix reverted; shellcheck clean.

### R9: the suite is red before the plan starts
Finding: 9, P1, confidence 9/10, Section 3 Tests; `tests/plugin-manifests.bats:22-40`, `tests/vet-skill-eval-harness.bats:481-490`, reviewer plan-eng-review
Plan baseline: AC10 says "The full suite passes in one `./tests/run.sh` run"; the plan touches neither failing file. Original proposal, unapproved.
Runtime evidence: [measured: serial and `xargs -P 16` runs, 2026-12-21] the same 3 tests fail in both modes. Two in `plugin-manifests.bats`: `claude plugin validate` (2.1.353) reports `directory.incomplete: true` because it stops after 20,000 entries and this working tree has 61,050 (ignored eval output: `evals/bro` 12,813, `evals/rc` 10,486, ...; tracked files: 2,924), and `plugin-validation-report.py:24` turns that into a failure. One in `vet-skill-eval-harness.bats`: "grades in under 5 seconds" takes 4.83–4.86 s alone (3 runs) and fails whenever the machine is busy.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R9 baseline failures | 3 red tests; AC10 unreachable | new Task 5: plugin-manifests validates a temp copy of tracked plus untracked-not-ignored files (`git ls-files -z -co --exclude-standard` into `tar`), timing bound raised from 5 s to 20 s (a quadratic regression still takes minutes); AC10 stays "full suite passes" | no code change; AC10 restated as "no failures beyond the 3 recorded baseline failures"; both causes written to TODOs |
| R1–R8 | approved (D4–D11) | unchanged | unchanged |
Question D12:
D12 — Fix the three tests that already fail on this branch, inside this plan?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, AC10 full-suite gate.
ELI10: Three tests fail today, before any of the plan's work. Two fail because the plugin validator gives up after 20,000 files and this checkout holds 61,000, almost all ignored local eval output, so it passes on a fresh clone but fails here. The third checks that grading a 1 MB message takes under 5 seconds; it takes 4.8 seconds on a quiet machine, so any load tips it over. The plan's last check says the whole suite must pass, which can't happen unless these are fixed or the check is loosened.
Stakes if we pick wrong: either the plan's final gate fails on every run, or a red suite becomes the accepted normal and real breaks hide among known failures.
Recommendation: A because both fixes are a few lines, keep each test's purpose, and make "the suite is green" mean something again.
Completeness: A=9/10, B=6/10
Header: Red tests
Options:
A) Fix them in a new Task 5 (recommended)
✅ The validator sees only files git would ship, so local eval output no longer fails it; the test still checks real edits.
✅ A 20 second bound still catches a slow-down regression but stops failing on a busy machine; AC10 stays strict.
❌ Adds a fifth task touching two test files the plan did not plan to touch (human: ~1 hr / CC: ~10 min).
B) Record them as known
✅ The plan's scope stays at four tasks, and the two test files are left alone for a later change.
✅ The known failures and their causes are written down in TODOs, so they are not forgotten.
❌ The suite stays red, so every run needs a human to check that only the three known tests failed.

State: approved
Actual answer: A) Fix them in a new Task 5 (recommended), D12 answer 2026-12-21
Accepted scope: new Task 5 (deps 4): `plugin-manifests.bats` gets a `setup_file` that copies `git ls-files -co --exclude-standard` files (existing only) into `$BATS_FILE_TMPDIR/ship`, `git init`s it, and validates that copy; the 1 MB grading bound goes from 5 s to 20 s; AC10 moves to Task 5 and AC11 is added. Prototyped: all four validate targets and the plugin.json check pass on the copy. Applied.
History: none

### R10: empty file list in the sync-gstack array fix
Finding: 10, P2, confidence 8/10, Section 2 Code quality; plan Task 2 `scripts/sync-gstack.sh` block, `scripts/sync-gstack.sh:25`, reviewer plan-eng-review
Plan baseline: Task 2 builds `archive_args` from `select_files` and runs `git archive HEAD --format=tar -- "${archive_args[@]}"`. Original proposal, unapproved.
Runtime evidence: the script runs under `set -euo pipefail` and `#!/usr/bin/env bash`. On macOS `/bin/bash` 3.2, `set -u; a=(); echo "${a[@]}"` exits 127 with `a[@]: unbound variable` (probed). Today an empty `$files` makes `git archive HEAD --` archive the whole upstream tree, breaking the markdown-only rule for `vendor/gstack`. An empty list only happens when the upstream clone is broken or reshaped.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R10 empty selection | today: archives everything; plan: `unbound variable` crash on bash 3.2 | guard before the archive: `[ "${#archive_args[@]}" -gt 0 ] \|\| { echo "sync-gstack: no files selected from $UPSTREAM" >&2; exit 1; }`, plus a sync-gstack.bats test with an upstream holding no markdown | plan as written (crash on 3.2, archive-all on bash 4.4+) |
| R1–R9 | approved (D4–D12) | unchanged | unchanged |
Question D13:
D13 — Add an explicit stop when sync-gstack selects no files?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 2 shellcheck fix in scripts/sync-gstack.sh.
ELI10: The plan's shellcheck fix turns sync-gstack's file list into a proper array. If that list is ever empty, the stock macOS shell crashes with a confusing "unbound variable" error, while a newer shell would copy the entire gstack repo, code included, into a folder that must hold only markdown. One explicit check with a clear message, and a test, closes both.
Stakes if we pick wrong: a broken upstream either crashes the sync with a cryptic message or silently vendors gstack's code.
Recommendation: A because a two-line guard turns both bad outcomes into one clear error.
Completeness: A=9/10, B=6/10
Header: Empty list
Options:
A) Add the guard and a test (recommended)
✅ A broken upstream stops the sync with "no files selected", on every bash version, before anything is copied.
✅ The new sync-gstack test pins it, so the vendor folder can never fill with code from an empty selection.
❌ One more test fixture in sync-gstack.bats for a case that only a broken upstream clone triggers.
B) Leave the array fix as is
✅ Task 2's sync-gstack edit stays exactly as drafted, with no extra fixture or test to write.
✅ The empty case needs a broken or reshaped upstream, which has not happened in this repo so far.
❌ On stock macOS bash it crashes with a cryptic error; on newer bash it copies gstack's whole tree.

State: reopened
Actual answer: A) Add the guard and a test (recommended), D13 answer 2026-12-21
Accepted scope: none (reopened before applying)
History: D13 answered A, then reopened before any edit. A probe (`bash -x scripts/sync-gstack.sh` on an upstream with only VERSION and index.ts) showed the evidence above was wrong: with no `*/SKILL.md`, `skill_dirs=$(... | grep -E ... | ...)` fails under `set -euo pipefail` at line 34 and the script exits 1 with no message, before the archive. When any skill folder exists its SKILL.md is selected, so `archive_args` is never empty and the D13 guard would be dead code. Re-asked as D14 with corrected evidence.

Corrected runtime evidence: the real gap is pre-existing: an upstream with no skill folders makes sync-gstack exit 1 silently at line 34; `vendor/gstack` is left untouched (probed).
Question D14:
D14 — Replace the dead empty-list guard with a clear error where the script really stops?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 2 scripts/sync-gstack.sh.
ELI10: You approved a guard for an empty file list, but I tested it and that case can't happen: if the gstack copy has no skill folders, the script already quits earlier, with no message at all. Nothing gets copied, so no harm, but you'd see a bare failure and no reason. The better fix is a one-line message at that earlier exit, with a test.
Stakes if we pick wrong: either the plan carries a guard that never runs, or a broken gstack clone keeps failing with no explanation.
Recommendation: A because it fixes the failure that actually happens, and drops a guard that can never fire.
Completeness: A=9/10, B=7/10, C=6/10
Header: Sync error
Options:
A) Clear error at the real exit (recommended)
✅ "no skills found in <upstream>" replaces a bare exit 1, so a broken gstack clone explains itself.
✅ A sync-gstack.bats test with a skill-less upstream pins the message and that vendor/ stays untouched.
❌ Touches a line of sync-gstack.sh that Task 2's shellcheck fix did not otherwise need to change.
B) Keep the approved guard anyway
✅ Matches the D13 answer as given, guarding the archive call if someone later reshapes the file list.
✅ Costs two lines and one test that build a fixture the suite already has the pieces for.
❌ The guard cannot fire today, and the real silent exit at line 34 stays silent.
C) Drop it; no change
✅ Task 2 stays exactly as drafted, with no extra lines in sync-gstack.sh and no new fixture.
✅ The real failure is already safe: it stops before copying anything into vendor/gstack.
❌ A broken gstack clone still fails with a bare exit 1 and no hint of the cause.

State: approved
Actual answer: A) Clear error at the real exit (recommended), D14 answer 2026-12-21
Accepted scope: Task 2 Step 4b: `skill_dirs=` line in scripts/sync-gstack.sh gets an `|| { echo "error: no skills found in $UPSTREAM ..." >&2; exit 1; }` branch; red-first test in tests/sync-gstack.bats (skill-less upstream: nonzero, message, vendor untouched). No empty-list guard on the archive. Prototyped on a scratch copy: message printed, rc=1, vendor untouched. Applied.
History: D13 answer A superseded by D14 after the probe above.

### R11: no progress output while the parallel suite runs
Finding: 11, P2, confidence 9/10, Section 2 Code quality (DX); plan Task 1 `tests/run.sh` xargs worker, reviewer plan-eng-review
Plan baseline: Task 1 (after D11) prints "Running N test files with J parallel jobs..." and then nothing until every file finishes, when it prints all outputs in file order. Approved D11 scope, unchanged by this finding.
Runtime evidence: the parallel probe on 2026-12-21 took 893 s wall, with `tests/export-humanize.bats` alone at 869 s, so a developer sees no output for about 15 minutes and can't tell a hang from a slow file. Prototype in scratchpad/proto2: worker adds `if [ "$rc" = 0 ]; then echo "  done  $2"; else echo "  FAIL  $2 (exit $rc)"; fi` (one short write per file, under PIPE_BUF so lines don't interleave); the concurrency test asserts b's progress line precedes a's (a starts first but waits for c), and the failing-file test asserts `FAIL  tests/a.bats (exit 1)`. Result: 8 of 8 pass on five consecutive runs; without the change tests 5 and 7 fail; shellcheck clean.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| R11 progress | silent until all files finish | one "done/FAIL <file>" line per file as it finishes, full outputs still printed in file order at the end | as planned (silent) |
| D11 runner shape | xargs -P, approved | unchanged | unchanged |
Question D15:
D15 — Print a one-line progress message as each test file finishes?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 1 parallel tests/run.sh.
ELI10: With the parallel runner the suite takes about 15 minutes, and the plan prints nothing until the very end. That looks the same as a hang. One line per file as it finishes ("done tests/x.bats" or "FAIL tests/x.bats") shows it's moving, and the full output still comes at the end in order.
Stakes if we pick wrong: people kill a healthy 15-minute run thinking it hung, or wait on a hung one.
Recommendation: A because one echo per file turns a silent quarter hour into visible progress.
Completeness: A=9/10, B=7/10
Header: Progress
Options:
A) Print a line per file (recommended)
✅ Each file reports "done" or "FAIL (exit N)" the moment it ends, so a hang or a slow file is obvious.
✅ Two existing runner tests gain assertions that pin the lines and their finishing order (prototyped green).
❌ Output grows by one short line per test file, 121 lines on a full run, before the ordered results.
B) Keep it silent until the end
✅ Output is exactly the bats output in file order, with no extra lines mixed in before it.
✅ Task 1's runner and tests stay as approved in D11, with nothing more to write or review.
❌ A full run shows nothing for about 15 minutes, which looks the same as a hang.

State: approved
Actual answer: A) Print a line per file (recommended), D15 answer 2026-12-21
Accepted scope: Task 1 xargs worker prints "  done  <file>" or "  FAIL  <file> (exit N)" as each file ends; ordered full outputs and the FAILED summary unchanged; concurrency test asserts b's line precedes a's, failing-file test asserts the FAIL line. Plan's runner and test blocks replaced with the prototype (8/8 green on five runs, tests 5 and 7 red without the change). Applied.
History: none

### Outside voice (Claude Plan subagent, 2026-12-21): in-contract corrections
Reviewer: native Plan subagent (Codex unavailable: the probe rejected the endpoint model `gpt-6-astra` as not the policy plan-review tier). Nine findings; these restore already-approved contracts and need no new question:
- Finding 1: Task 2 Step 5 named a missing `tests/qa-full-step-lib.bats`; now `tests/qa-full-step-hook.bats` (verified: only the hook file exists).
- Finding 3: Test Plan lines still described the cut JSON compaction (D2) and the old oldest-pid pool (D11), plus a wrong test name; rewritten to match D2/D11 and the real test name.
- Finding 5: runner comment now notes that on a signal kill xargs does not wait for siblings (D11 history).
- Finding 7: `--help` printed nothing when run as `./run.sh` from `tests/` (the `cd` lost a relative `$0`); runner resolves `SELF` before the `cd`, usage says file paths are relative to the repo root, test 1 gains a from-`tests/` assertion. Prototype 9/9 green; the new assertion fails without the fix. Restores the D11 `--help` contract.
- Finding 8: Assumptions now say the pre-flight merge brings main's existing `release.yml` (approved in 2.58.3) and this plan adds no workflow.
- Finding 9: the D14 error now also names "HEAD has no commits", since `git ls-tree HEAD` failing takes the same branch.

### R12: Tasks 1–4 commit on a red suite
Finding: outside voice 2, P2, confidence 8/10, plan graph and task order; reviewer Claude Plan subagent
Plan baseline: Task 5 (D12) fixes the 3 known failures last, with `deps: 4`; Tasks 1–4 each run `./tests/run.sh`-touching changes and commit before then.
Runtime evidence: the 3 failures (plugin-manifests ×2, vet-skill-eval-harness timing) exist on this branch today; Task 5 touches only `tests/plugin-manifests.bats` and `tests/vet-skill-eval-harness.bats`, which no other task edits. CLAUDE.md:9 asks for `./tests/run.sh` before committing changes to `setup` or `scripts/` (Task 2).
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| Task 5 position | last, deps: 4 | first, deps: - (Tasks 1–4 then commit on a green suite) | last, as planned |
| D12 Task 5 content | approved | unchanged | unchanged |
Question D16:
D16 — Move "make the suite green" (Task 5) to the front of the plan?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, task order.
ELI10: Three tests already fail on this branch, and the plan fixes them last. Until then every commit is checked against a suite that's already red, so a new break from Tasks 1–4 hides among the old ones. The fix touches only two test files no other task edits, so it can go first.
Stakes if we pick wrong: a regression from the runner or shellcheck fixes slips in unnoticed behind the known failures.
Recommendation: A because it costs nothing and gives every later commit a green baseline.
Completeness: A=9/10, B=7/10
Header: Task order
Options:
A) Move it first (recommended)
✅ Tasks 1–4 each commit against a green suite, so any new failure is clearly theirs.
✅ No content changes: Task 5 touches two test files no other task edits, so the move is a graph edit.
❌ Task numbering shifts or reads out of order (Task 5 runs first) unless the tasks are renumbered.
B) Keep it last
✅ The plan's order and numbering stay exactly as approved in D12, with no graph changes.
✅ The suite still ends green after Task 5, which is what AC10 checks.
❌ Four commits land on a red suite, so a new failure can hide behind the three known ones.

State: approved
Actual answer: A) Move it first (recommended), D16 answer 2026-12-21
Accepted scope: plan graph puts Task 5 in a new first layer L0-green (deps: -, gate = its two files); Task 1 deps 5; Task 4 deps 2,3 and its layer gate adds the full `./tests/run.sh` (AC10 moves to Task 4 final gate, AC11 stays on Task 5). The Task 5 section moves before Task 1 with "runs first" in its heading; its Step 4 runs the suite on the serial runner as the green baseline; Task 4 Step 4 records the parallel wall time. Task numbers unchanged. validate-plan-graph PASS (5 tasks, 5 layers, 10 criteria). Applied.
History: none

### R13: default job count and the other timing bounds
Finding: outside voice 4, P2, confidence 7/10, Task 1 default `--jobs`; reviewer Claude Plan subagent
Plan baseline: the default is the CPU count (16 here); D12 loosens only the vet-skill timing bound. `tests/destructive-guard.bats:163` (`-le 4`), `:175` (`-le 12`) and `tests/with-server.bats:81` (`-lt 10`) keep wall-clock bounds.
Runtime evidence: one `-P 16` probe passed those three bounds (893 s wall; only the 3 known failures). Serial total is 2,354 s; minus export-humanize's 869 s leaves about 1,485 s for the other 120 files, about 186 s at 8 jobs. So 8 jobs still finishes in about 870 s, the export-humanize floor, the same wall time as 16, with half the load on the timed tests.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| default jobs | CPU count (16) | CPU count capped at 8; `--jobs`/env still override | CPU count |
| timing bounds | unchanged | unchanged | unchanged |
Question D17:
D17 — Cap the runner's default parallelism at 8 jobs?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 1 tests/run.sh default.
ELI10: Three tests check that something finishes within a few seconds. Running 16 test files at once slows everything down and could make them fail at random. The slowest single file takes about 870 s anyway, so 8 at a time finishes in the same time as 16 with half the load.
Stakes if we pick wrong: random timing failures make people distrust a green-or-red suite.
Recommendation: A because the math says 8 costs no wall time and halves the load on the timed tests.
Completeness: A=9/10, B=7/10
Header: Default jobs
Options:
A) Cap the default at 8 (recommended)
✅ Same wall time (about 870 s, set by export-humanize) with half the concurrent load on timing tests.
✅ `--jobs N` and `SUPERSKILLS_TEST_JOBS` still let anyone run 16 or 1 on purpose.
❌ If export-humanize is ever split, the cap leaves cores idle until someone raises it to match.
B) Keep the CPU count
✅ Uses every core, which matters if export-humanize is ever split and stops being the floor.
✅ No change to the approved D11 runner text or its tests.
❌ The three wall-clock bounds run under 16-way load, and one clean probe is thin evidence they hold.

State: approved
Actual answer: A) Cap the default at 8 (recommended), D17 answer 2026-12-21
Accepted scope: Task 1 runner caps the CPU-count default at 8 (`--jobs` and `SUPERSKILLS_TEST_JOBS` still go higher); usage header and the Task 4 README line say "at most 8"; new test "the default is the CPU count capped at 8; --jobs still goes higher" (fake `sysctl` prints 16, ten files) brings Task 1 to 10 tests. Prototype 10/10 green; the new test fails with the cap removed; shellcheck clean at warning level. Plan runner and test blocks are byte-identical to the prototype. Timing bounds unchanged. Applied.
History: none

### R14: shellcheck gate scope
Finding: outside voice 6, P3, confidence 8/10, Task 2 `tests/shellcheck.bats`; reviewer Claude Plan subagent
Plan baseline: the gate checks `setup scripts/*.sh scripts/lib/*.sh`, and its header says "Every executable shell file in setup and scripts/".
Runtime evidence: not covered: `tests/run.sh` (new, bash 3.2-sensitive), `tests/lib/host-neutral-lib.sh`, `scripts/validate-plan-graph`, `scripts/git-hooks/post-merge`. All have bash shebangs; the reviewer reports 0 warning-level findings today, and the prototype `tests/run.sh` is clean at `-S warning`.
Comparison grid:
| Choice | Current | A | B |
|---|---|---|---|
| gate file list | setup, scripts/*.sh, scripts/lib/*.sh | adds tests/run.sh, tests/lib/*.sh, scripts/validate-plan-graph, scripts/git-hooks/* | as planned, header reworded to match |
Question D18:
D18 — Widen the shellcheck test to the four shell files it skips?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, Task 2 shellcheck gate.
ELI10: The new shellcheck test skips four shell scripts, including the new parallel test runner, which is the one most likely to hit old-bash problems. They are all clean today, so adding them costs nothing now and catches later mistakes.
Stakes if we pick wrong: a bug in the test runner or the git hook ships without the check meant to catch it.
Recommendation: A because the files are clean, so wider coverage is free.
Completeness: A=10/10, B=7/10
Header: Shellcheck
Options:
A) Add the four files (recommended)
✅ The new runner and the post-merge hook get the same warning gate as setup and scripts/.
✅ Zero findings today, so Task 2 gains no fix work, only a longer file list in the test.
❌ A future warning in a test helper now blocks the suite too, not just production scripts.
B) Keep the planned list
✅ The gate stays focused on setup and scripts/, exactly as Task 2 describes it now.
✅ Test helpers can change without passing shellcheck, which some may prefer for fixtures.
❌ The riskiest new script, tests/run.sh, is never shellchecked by the suite.

State: approved
Actual answer: A) Add the four files (recommended), D18 answer 2026-12-21
Accepted scope: `tests/shellcheck.bats` checks `setup scripts/*.sh scripts/lib/*.sh scripts/validate-plan-graph scripts/git-hooks/* tests/run.sh tests/lib/*.sh`; its header comment, test name, File Structure row, Coverage target, Static check and AC3 say the same. The pre-flight count stays the old list (17 findings, all in it). Verified: the four added files report 0 warning-level findings today (prototype runner included). Task 2 runs after Task 1, so `tests/run.sh` exists when the gate is written. Applied.
History: none

### R15: TODO, speed up tests/export-humanize.bats
Finding: Section 4 Performance, P3, confidence 7/10, `tests/export-humanize.bats`; reviewer plan-eng-review
Plan baseline: not in the plan. After Task 1 the parallel suite's wall time equals this one file.
Runtime evidence: 869 s alone of a 893 s parallel probe, out of 2,354 s serial total. The file has 19 tests, and at least 7 call `scripts/export-humanize.sh`, which refuses to finish until the exported tree's own bats suite passes, so each of those runs the humanize toolkit suite again. Likely fix: export once in `setup_file` for the read-only checks; keep separate exports only for tests that mutate a fake tree.
What: cut `tests/export-humanize.bats` wall time by sharing one export across its read-only tests.
Why: it sets the floor of every parallel `./tests/run.sh` (about 14.5 of 15 min).
Pros: a 3–5x faster suite is plausible once the floor drops; no runner change needed.
Cons: a shared export couples tests to one fixture; needs care so mutating tests still use their own copies.
Context: measured 2026-12-21; start with `grep -n 'export-humanize.sh' tests/export-humanize.bats` and time one export.
Depends on / blocked by: Task 1 (parallel runner) lands first so the gain is measurable.
Comparison grid:
| Choice | A | B | C |
|---|---|---|---|
| this TODO | add to TODOS.md | skip | build in this plan as a new task |
Question D19:
D19 — Record a TODO to speed up the slow export-humanize test file?
Project/branch/task: design-pack-gaps, plan 2026-12-21-repo-hygiene-and-test-speed, follow-up after the parallel runner.
ELI10: After this plan, the whole test suite takes about as long as its single slowest file, export-humanize, at about 14.5 minutes. That file re-runs a full export, plus the exported tree's own tests, in many of its 19 tests. Sharing one export would likely make the whole suite several times faster.
Stakes if we pick wrong: the suite stays at about 15 minutes, so people skip it before commits.
Recommendation: A because it's the biggest remaining speed win but is separate work that needs its own measurement.
Note: options differ in kind, not coverage — no completeness score.
Header: TODO
Options:
A) Add to TODOS.md (recommended)
✅ Captures the measured 869 s floor and the likely fix, so the next session starts with a plan.
✅ Keeps this plan's scope as approved, with no new task, fixture risk or extra review cycle.
❌ The suite stays at about 15 minutes until someone picks the TODO up.
B) Skip it
✅ No new tracking file; the measurement still lives in this plan's ledger for anyone who looks.
✅ Fifteen minutes may be fast enough now that the suite runs in parallel at all.
❌ The biggest remaining speed win is likely forgotten once this plan ships.
C) Build it now as a new task
✅ Gets the full speed-up in this same branch, while the measurements are fresh.
✅ The parallel runner from Task 1 makes the before/after easy to measure in one place.
❌ Adds an unreviewed task touching shared test fixtures to a plan that is otherwise ready.

State: approved
Actual answer: A) Add to TODOS.md (recommended), D19 answer 2026-12-21
Accepted scope: one P3 item in a new repo-root `TODOS.md` (## Infrastructure). No plan task added. Applied.
History: none

Approval readiness: PASS. Checked R1 (D4), R2 (D5), R3 (D7), R4 (D6), R5 (D8), R6 (D9), R7 (D10), R8 (D11), R9 (D12), R10 (D13, reopened and superseded by D14), R11 (D15), R12 (D16), R13 (D17), R14 (D18), R15 (D19); scope record D1, D2, D3. Outside-voice findings 1, 3, 5, 7, 8 and 9 restore already-approved contracts (see the in-contract corrections note).

## Review outputs (plan-eng-review, 2026-12-21)

### NOT in scope
- Compacting `eq_bench_slop_phrase_prob_adjustments.json` (old Task 5): cut by D2, since a 300 KB saving does not justify touching a toolkit data file.
- Enabling CI: a paid decision under the global spending rule, and the plan adds no workflow.
- Speeding up `tests/export-humanize.bats`: recorded in `TODOS.md` (D19). It is separate work that needs its own before/after timing.
- Refreshing `vendor/gstack` (`name: ship` vs live `gstack-ship`): owned by `./scripts/sync-gstack.sh`, not this plan.

### What already exists
- `tests/run.sh` (serial loop) is rewritten in place, not wrapped. The new runner keeps its no-argument behavior and exit codes (D11).
- BSD `xargs -0 -n 2 -P N` gives the job pool. No GNU `parallel` and no `wait -n` (bash 3.2), so no new dependency is needed (D11).
- `scripts/lib/skills-lib.sh` stays the one home for shared shell logic. The shellcheck fixes add reasoned `disable` comments for constants that sourcing callers use, rather than deleting them.
- `scripts/validate-plan-graph` already checks the plan graph. It ran after every graph edit (PASS, 5 tasks, 5 layers, 10 criteria).

### Diagrams

Execution order (after D16):
```
pre-flight: merge origin/main (D9)
      |
Task 5  green baseline: plugin-manifests + vet-skill timing bound (D12, D16)
      |
Task 1  tests/run.sh parallel runner + tests/run-sh.bats (10 tests)
      |\
      | \
Task 2  shellcheck gate   Task 3  repo hygiene
      |  /
      | /
Task 4  README counts, then the final ./tests/run.sh gate (AC10)
```

Runner flow (`tests/run.sh`):
```
args --> parse (--jobs N | --help | files) --exit 2 on bad input
  |
  jobs = --jobs | SUPERSKILLS_TEST_JOBS | min(CPU count, 8)
  |
  jobs==1 or one file? --yes--> exec bats directly
  | no
  printf "idx\0file\0" | xargs -0 -n 2 -P jobs worker
       worker: bats file > out/NNN.log; prints "done file" or "FAIL file"
  |
  collector: for each file in order
       no result file -> "did not finish" (signal kill)
       status != 0    -> add to FAILED list, cat its log
  |
  FAILED empty? -> "All N test files passed." exit 0
               else list failures, exit 1
```

Coverage: every branch above maps to a `tests/run-sh.bats` test. That covers flag errors, `--help` from `tests/`, the env override, the 8-job cap and `--jobs` above it, the serial path, ordered output, the failure summary, and "did not finish" after a kill.

### Failure modes
| Path | Realistic failure | Covered by | User sees |
|---|---|---|---|
| runner parse | `--jobs 0` or a typo flag | run-sh test, exit 2 | clear error |
| job pool | a worker killed by a signal | run-sh "did not finish" test | named file, exit 1 |
| result files | two files map to one name | padded index names (D4) | n/a, prevented |
| default jobs | 16 parallel jobs break wall-clock bounds | cap at 8 (D17) plus the bound fix (D12) | n/a, prevented |
| shellcheck gate | shellcheck not installed | `skip` with install hint | clear skip line |
| sync-gstack | upstream has no skills | D14 error at the real exit | clear error, vendor untouched |
| .gitignore | new rule hides a tracked file | `git ls-files -c -i` test (D6) | test failure |
| README | count drifts from the tree | readme-skills pins (D7) | test failure |

Critical gaps: 0. Every path has a test or a clear error.

### Worktree parallelization strategy
| Step | Modules touched | Depends on |
|---|---|---|
| Task 5 green baseline | tests/ | pre-flight |
| Task 1 runner | tests/ | Task 5 |
| Task 2 shellcheck | setup, scripts/, tests/ | Task 1 |
| Task 3 hygiene | repo root, evals/, tests/ | Task 1 |
| Task 4 README | README, tests/ | Tasks 2, 3 |

Lane A: Task 5 → Task 1 → Task 2 (scripts/, tests/). Lane B: Task 3 (repo root, evals/), after Task 1.
Execution order: run Task 5, then Task 1. Launch Task 2 and Task 3 together. Merge both, then Task 4.
Conflict flags: Tasks 2 and 3 both add a new `tests/*.bats` file but touch no shared file. Lane B is small, so sequential execution loses about ten minutes.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific
finding above. Run with Claude Code or Codex; checkbox as you ship.

- [ ] **T1 (P1, human: ~30min / CC: ~5min)** — pre-flight — Merge origin/main into design-pack-gaps
  - Surfaced by: reality row, finding 6 (D9): the branch is 10 commits behind main
  - Files: none (merge)
  - Verify: `git log HEAD..origin/main` prints nothing
- [ ] **T2 (P1, human: ~1h / CC: ~10min)** — tests — Task 5 first: validate shipped files only, 20 s grading bound
  - Surfaced by: Section 3, finding 9 (D12); outside voice 2 (D16)
  - Files: `tests/plugin-manifests.bats`, `tests/vet-skill-eval-harness.bats`
  - Verify: `bats tests/plugin-manifests.bats tests/vet-skill-eval-harness.bats`
- [ ] **T3 (P1, human: ~4h / CC: ~20min)** — tests/run.sh — Parallel runner: xargs -P, padded names, progress lines, 8-job default
  - Surfaced by: findings 1, 8, 11 (D4, D11, D15); outside voice 4 (D17)
  - Files: `tests/run.sh`, `tests/run-sh.bats`
  - Verify: `bats tests/run-sh.bats` (10 tests)
- [ ] **T4 (P1, human: ~3h / CC: ~20min)** — shellcheck — Gate plus 17 fixes, `--extend-from` warning, sync-gstack empty-list error
  - Surfaced by: findings 7, 10 (D10, D14); outside voice 6 (D18)
  - Files: `tests/shellcheck.bats`, `setup`, `scripts/`, `tests/sync-gstack.bats`
  - Verify: `bats tests/shellcheck.bats && bats tests/setup-cli.bats && bats tests/skills-lib.bats`
- [ ] **T5 (P2, human: ~1h / CC: ~10min)** — repo hygiene — `*-KEY` ignores, `ls-files -c`, commit the plan file
  - Surfaced by: findings 2, 3, 5 (D5, D6, D8)
  - Files: `.gitignore`, `tests/repo-hygiene.bats`, `evals/README.md`
  - Verify: `bats tests/repo-hygiene.bats`
- [ ] **T6 (P2, human: ~30min / CC: ~5min)** — README — Fix counts, anchor the credits test
  - Surfaced by: finding 4 (D7)
  - Files: `README.md`, `tests/readme-skills.bats`
  - Verify: `bats tests/readme-skills.bats && ./tests/run.sh`
- [ ] **T7 (P3, human: ~3h / CC: ~20min)** — tests — Speed up `tests/export-humanize.bats` (in `TODOS.md`)
  - Surfaced by: Section 4, R15 (D19)
  - Files: `tests/export-humanize.bats`
  - Verify: time the file alone before and after

Effort assumption: tests about 50x, scaffolding and bug fixes about 20x human ÷ CC.

### Unresolved decisions
None. D13 was reopened and replaced by D14, which is approved.

### Completion summary
- Step 0: Scope Challenge — scope reduced per recommendation (old Task 5 cut, D2)
- Reality rows: branch-behind row emitted and resolved (D9), 0 unverified premises
- Architecture Review: 3 issues found (findings 5, 6, 7)
- Code Quality Review: 3 issues found (findings 1, 10, 11)
- Test Review: diagram produced, 4 gaps identified (findings 2, 3, 4, 9)
- Performance Review: 2 issues found (finding 8, R15)
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 1 item proposed to user (added)
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review
- Outside voice: Codex unavailable (endpoint model not the plan-review tier); native Claude Plan subagent completed, 9 findings (6 in-contract corrections, 3 decisions D16–D18)
- Parallelization: 2 lanes, 2 parallel / 3 sequential
- Lake Score: 15/15 answers picked the 10/10 option (D4–D18 scored; D19 and the setup choices unscored)

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | native Claude Plan subagent (Codex unavailable), via `/plan-eng-review` | Independent 2nd opinion | 1 | issues_found (in-host fallback; Codex unavailable) | 9 findings, all resolved |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 4 | ISSUES OPEN | 12 issues, 0 critical gaps |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** Codex (plan-review phase) unavailable: the endpoint model `gpt-6-astra` is not the policy plan-review tier, so no Codex call was made. A native Claude Plan subagent ran as the fallback and completed with 9 findings. Six were in-contract corrections and three became D16–D18 (all approved). A native fallback does not count as external coverage.
- **VERDICT:** no review is CLEAR. Eng review is ISSUES OPEN because the 12 findings are mapped work: all are resolved into plan changes, with 0 unresolved decisions and 0 critical gaps. The plan is ready to implement. Eng review required (status recorded as issues_open by rule).

NO UNRESOLVED DECISIONS
