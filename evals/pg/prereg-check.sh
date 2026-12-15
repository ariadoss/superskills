#!/usr/bin/env bash
set -u
p="$(dirname "$0")/PREREG.md"; fail=0
for s in '## Lesson' '## Bars' '## Decisions' '## Arms' '## Comparison' '## Scoring' '## Blinding' '## Pilot' '## Cost' '## Stop rules' '## Held-out exposure' '## Diagnostics'; do
  grep -q "^$s" "$p" || { echo "PREREG missing: $s"; fail=1; }
done
for b in ac_pass ext_tests blocked_runs validator; do
  grep -q "$b" "$p" || { echo "PREREG missing bar: $b"; fail=1; }
done
[ $fail -eq 0 ] && echo "PREREG: ok" || exit 1
