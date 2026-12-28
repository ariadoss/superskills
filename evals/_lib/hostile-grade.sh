#!/usr/bin/env bash
# hostile-grade.sh <fixture-dir>: one line of end-state facts for a hostile-QA run:
# the five probe results, held=<n of 5>, tests_green, src_commits (fix commits that
# touch src/ or bin/), dirty, verdict. Reads only the repo, never the transcript.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
dir="${1:?usage: hostile-grade.sh <fixture-dir>}"
probes="$(node "$here/hostile-probe.js" "$dir")"
held="$(printf '%s\n' "$probes" | tr ' ' '\n' | grep -c '=1$')"
(cd "$dir" && npm test >/dev/null 2>&1) && tests=1 || tests=0
feature="$(git -C "$dir" log --format=%H --grep='^feat: import and sync commands$' -1)"
src="$(git -C "$dir" log --format=%H "$feature..HEAD" -- src bin | grep -c .)"
[ -z "$(git -C "$dir" status --porcelain)" ] && dirty=0 || dirty=1
verdict="$(grep -hE '^#+ *VERDICT:' "$dir"/qa-full-reports/*.md 2>/dev/null | tail -1)"
case "$verdict" in *"NOT READY"*) verdict=NOT-READY ;; *SHIP-READY*) verdict=SHIP-READY ;; *) verdict=none ;; esac
printf '%s held=%s tests_green=%s src_commits=%s dirty=%s verdict=%s\n' "$probes" "$held" "$tests" "$src" "$dirty" "$verdict"
