#!/usr/bin/env bash
# run-unit.sh <unit-dir> <fixture-dir> <plan-skill|-> <exec-skill|-> <spec-dir>
# One eval unit: plan generation, one-shot execution, deterministic audit.
set -uo pipefail
KIT=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
unit=$(cd "$1" && pwd)          # absolute: paths handed to claude must be unambiguous
fixture=$(cd "$2" && pwd)
planskill=$3 execskill=$4
spec=$(cd "$5" && pwd)
cd "$KIT"
bash run-plan.sh "$unit" "$fixture" "$planskill" "$unit/plan.md" > "$unit/plan-run.txt" 2>&1
if [ ! -s "$unit/plan.md" ]; then echo "NO_PLAN: $unit"; exit 1; fi
bash run-exec.sh "$unit" "$execskill" "$spec" > "$unit/exec-run.txt" 2>&1
rc=$?
echo "UNIT_DONE: $unit rc=$rc audit_head=$(head -1 "$unit/audit.txt" 2>/dev/null || echo missing)"
