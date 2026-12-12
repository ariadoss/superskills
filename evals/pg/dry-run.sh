#!/usr/bin/env bash
# Zero-cost end-to-end harness check. A PATH shim replaces `claude` with a
# stub (no model calls): plan runs emit a canned v2-shaped plan, exec runs
# mark the repo executed. Exercises: fixture generation, run-plan plumbing,
# the validator on a real plan file, run-exec plumbing, audit counting.
set -euo pipefail
cd "$(dirname "$0")"
bash mk-specs.sh
u=runs/dry; rm -rf "$u"; mkdir -p "$u/shim"
cat > "$u/shim/claude" <<'SH'
#!/usr/bin/env bash
# Stub `claude`: last argument is the prompt.
for last in "$@"; do :; done
prompt="$last"
p=$(printf '%s\n' "$prompt" | grep -oE '[^ ]+plan\.md' | head -1)
if printf '%s\n' "$prompt" | grep -q '^Write a complete implementation plan'; then
  mkdir -p "$(dirname "$p")"
  cat > "$p" <<'PLAN'
# Dry-run plan

### Task 1: Seed

## Test Plan & Verification

**Acceptance criteria (from spec):**

| id | criterion | covering task(s) | test | command |
|----|-----------|------------------|------|---------|
| AC1 | seed suite stays green | Task 1 | tests | python3 -m unittest discover -s tests |

```plan-graph
# plan-graph v1
LAYER L0
GATE-EXIT L0: python3 -m unittest discover -s tests -p 'test_*.py'
TASK 1 | deps: - | grain: full | verify: python3 -m unittest discover -s tests | covers: AC1 | files: store.py
```
PLAN
  echo "saved $p"
else
  touch .dry-run-executed
  echo DONE
fi
SH
chmod +x "$u/shim/claude"
export PATH="$PWD/$u/shim:$PATH"

# 1. plan generation through the real wrapper (v2 skill staged)
bash run-plan.sh "$u" fixtures/notes-api skills/plan-v2.md "$PWD/$u/plan.md"
test -s "$u/plan.md"

# 2. the canned plan passes the validator (the spine's referee)
bash ../../scripts/validate-plan-graph "$u/plan.md"

# 3. execution through the real wrapper (no-stack: also exercises the '-' path)
bash run-exec.sh "$u" - specs/kvlog || true
test -f "$u/repo/.dry-run-executed"
grep -q 'AC_PASS 0/6' "$u/audit.txt"   # seed implements nothing: audit must say 0/6
grep -q 'EXT_TESTS pass' "$u/audit.txt"

echo "DRY_RUN_RESULT: pass"
