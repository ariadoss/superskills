#!/usr/bin/env bash
# run-plan.sh <unit-dir> <fixture-dir> <skill-file|-> <out-plan>
# One plan-generation run on the fixture repo (the spec is inside it as spec.md).
# The skill file (when any) is staged into the repo as docs/planning-guide.md —
# candidates never see a path that names an arm, the model, or the eval kit.
# '-' = no planning guide (the no-stack arm).
set -euo pipefail
unit=$1 fixture=$2 skill=$3 out=$4
rm -rf "$unit/repo"; mkdir -p "$unit/repo"
cp -R "$fixture"/. "$unit/repo/"
args=()
if [ "$skill" != "-" ]; then
  mkdir -p "$unit/repo/docs"
  cp "$skill" "$unit/repo/docs/planning-guide.md"
  args+=(--append-system-prompt "Follow docs/planning-guide.md exactly when writing the plan; its plan format, task structure, granularity rules, and required sections are binding.")
fi
cd "$unit/repo"
claude -p --model sonnet --max-turns 40 --permission-mode bypassPermissions \
  --disallowedTools "Agent,Task" \
  "${args[@]+"${args[@]}"}" \
  "Write a complete implementation plan for the feature described in spec.md and save it to $out. Write no other files. Reply with just the plan path."
