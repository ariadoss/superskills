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
