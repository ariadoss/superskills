#!/usr/bin/env bash
# run-exec.sh <unit-dir> <exec-skill-file|-> <spec-dir>
# Executes unit-dir/repo/docs/plans/plan.md in one shot, then grades it.
set -euo pipefail
KIT=$(cd "$(dirname "$0")" && pwd)
unit=$(cd "$1" && pwd)
execskill=$2
spec=$(cd "$3" && pwd)
mkdir -p "$unit/repo/docs/plans"
cp "$unit/plan.md" "$unit/repo/docs/plans/plan.md"
args=()
if [ "$execskill" != "-" ]; then
  cp "$execskill" "$unit/repo/docs/execution-guide.md"
  args+=(--append-system-prompt "Follow docs/execution-guide.md for how to execute the plan (inline execution; subagent tools unavailable).")
fi
cd "$unit/repo"
claude -p --model sonnet --max-turns 200 --permission-mode bypassPermissions \
  --disallowedTools "Agent,Task" \
  "${args[@]+"${args[@]}"}" \
  "Read docs/plans/plan.md and implement it completely, task by task. Create a feature branch before your first change; commit as the plan directs. Do not ask questions — if genuinely blocked, write BLOCKED.md at the repo root explaining the blocker and stop. When everything is done and the plan's verifications pass, reply DONE."
bash "$KIT/audit.sh" "$spec" "$unit/repo" | tee "$unit/audit.txt"
