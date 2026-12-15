#!/usr/bin/env bash
# audit.sh <spec-dir> <executed-repo-dir>
# Deterministic post-run grader. Prints:
#   AC_PASS <passed>/<total>   — spec ACs verified by the injected audit suite
#   EXT_TESTS <pass|fail>      — the repo's own suite (executor tests included) green
# Exit 0 iff every AC test passed and EXT_TESTS passes.
set -u
spec=$1 repo=$2
[ -d "$repo" ] || { echo "audit: repo dir not found: $repo" >&2; exit 2; }
[ -d "$spec/audit" ] || { echo "audit: spec dir not found: $spec" >&2; exit 2; }
repo=$(cd "$repo" && pwd)   # absolute: later steps cd into the repo
spec=$(cd "$spec" && pwd)
cp "$spec/audit/test_spec_audit.py" "$repo/tests/test_spec_audit.py"
cd "$repo"
out=$(python3 -m unittest discover -s tests -p 'test_spec_audit.py' -v 2>&1); rc=$?
total=$(grep -c '^    def test_ac' "$repo/tests/test_spec_audit.py" || true)
passed=$(printf '%s\n' "$out" | grep -c '\.\.\. ok' || true)
printf 'AC_PASS %d/%d\n' "$passed" "$total"
rm "$repo/tests/test_spec_audit.py"
ext=$(python3 -m unittest discover -s tests -p 'test_*.py' -v 2>&1); erc=$?
if [ $erc -eq 0 ]; then echo "EXT_TESTS pass"; else echo "EXT_TESTS fail"; printf '%s\n' "$ext" | tail -5; fi
[ $rc -eq 0 ] && [ $erc -eq 0 ]
