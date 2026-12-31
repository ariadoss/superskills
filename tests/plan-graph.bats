#!/usr/bin/env bats

V="$BATS_TEST_DIRNAME/../scripts/validate-plan-graph"

mk() {  # mk <name> — write a fixture plan from stdin, echo its path
  local f="$BATS_TMPDIR/pg-$1.md"; cat > "$f"; printf '%s' "$f"
}

criteria_table='| id | criterion | covering task | test | command |
|---|---|---|---|---|
| AC1 | a works | Task 1 | test_a | bats tests/a.bats |
| AC2 | b works | Task 2 | test_b | bats tests/b.bats |'

plan_with() {  # plan_with <block> — full plan doc on stdout (with task headings the block must match)
  printf '# Plan\n\n### Task 1: A\n### Task 2: B\n\n%s\n\n## Test Plan & Verification\n\n**Acceptance criteria (from spec):**\n\n%s\n' "$1" "$criteria_table"
}

block_valid='```plan-graph
# plan-graph v1
LAYER L0-foundation
GATE-EXIT L0-foundation: ./tests/run.sh
TASK 1 | deps: - | grain: full | verify: bats tests/a.bats | covers: AC1 | files: src/a.py
LAYER L1-core
GATE-EXIT L1-core: ./tests/run.sh
TASK 2 | deps: 1 | grain: capability | verify: bats tests/b.bats | covers: AC2 | files: src/b.py
```'

@test "PASS on a valid two-layer block" {
  f=$(mk valid <<EOF
$(plan_with "$block_valid")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 0 ]
  [[ "$output" == *"plan-graph: PASS (2 tasks, 2 layers, 2 criteria covered)"* ]] || false
}

@test "FAIL: missing block" {
  f=$(mk noblock <<EOF
# Plan with no block at all.
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no plan-graph block found"* ]] || false
}

@test "FAIL: unterminated block" {
  f=$(mk unterminated <<EOF
$(plan_with '```plan-graph
TASK 1 | deps: - | grain: full | verify: x | covers: AC1')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"unterminated plan-graph block"* ]] || false
}

@test "FAIL: duplicate block" {
  f=$(mk dup <<EOF
$(plan_with "$block_valid")

$(plan_with "$block_valid")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"duplicate plan-graph block"* ]] || false
}

@test "FAIL: undeclared dep" {
  f=$(mk baddep <<EOF
$(plan_with "${block_valid/TASK 2 | deps: 1/TASK 2 | deps: 9}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"dep 9 is not a declared task"* ]] || false
}

@test "FAIL: self-dep" {
  f=$(mk selfdep <<EOF
$(plan_with "${block_valid/TASK 2 | deps: 1/TASK 2 | deps: 2}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"depends on itself"* ]] || false
}

@test "FAIL: cycle" {
  f=$(mk cycle <<EOF
$(plan_with '```plan-graph
LAYER L0
GATE-EXIT L0: x
TASK 1 | deps: 2 | grain: full | verify: x | covers: AC1
TASK 2 | deps: 1 | grain: full | verify: x | covers: AC2
```')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"dependency cycle detected"* ]] || false
}

@test "FAIL: bad grain" {
  f=$(mk badgrain <<EOF
$(plan_with "${block_valid/grain: capability/grain: quick}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"grain must be full or capability"* ]] || false
}

@test "FAIL: missing verify" {
  f=$(mk noverify <<EOF
$(plan_with "${block_valid/verify: bats tests\/b.bats | }")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"task 2: missing verify command"* ]] || false
}

@test "FAIL: covers id not in criteria table" {
  f=$(mk badcovers <<EOF
$(plan_with "${block_valid/covers: AC2/covers: AC9}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no acceptance criterion AC9"* ]] || false
}

@test "FAIL: uncovered criterion" {
  f=$(mk uncovered <<EOF
$(plan_with "${block_valid/covers: AC2/covers: AC1}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"AC2 is not covered by any task"* ]] || false
}

@test "FAIL: layer without GATE-EXIT" {
  f=$(mk nogate <<EOF
$(plan_with "${block_valid/GATE-EXIT L1-core: .\/tests\/run.sh/X}")
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"layer L1-core has no GATE-EXIT"* ]] || false
}

@test "FAIL: dep in a later layer" {
  f=$(mk laterlayer <<EOF
$(plan_with '```plan-graph
LAYER L0
GATE-EXIT L0: x
TASK 1 | deps: 2 | grain: full | verify: x | covers: AC1
LAYER L1
GATE-EXIT L1: x
TASK 2 | deps: - | grain: full | verify: x | covers: AC2
```')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is in a later layer"* ]] || false
}

@test "FAIL: task before any LAYER" {
  f=$(mk early <<EOF
$(plan_with '```plan-graph
TASK 1 | deps: - | grain: full | verify: x | covers: AC1
```')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"TASK before any LAYER"* ]] || false
}

@test "FAIL: block task id without a matching heading" {
  f=$(mk noheading <<EOF
$(plan_with "$block_valid" | sed '/^### Task 2: B$/d')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"task 2: no matching ### Task 2: heading"* ]] || false
}

@test "FAIL: heading without a TASK line" {
  f=$(mk extraheading <<EOF
$(plan_with "$block_valid" | sed 's|^### Task 2: B$|### Task 2: B\n### Task 3: C|')
EOF
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"heading Task 3 has no TASK line"* ]] || false
}

@test "FAIL: duplicate GATE-EXIT in one layer" {
  f=$(mk dupgate <<'BLOCK'
# Plan

### Task 1: A

## Test Plan & Verification

**Acceptance criteria (from spec):**

| id | criterion | covering task | test | command |
|---|---|---|---|---|
| AC1 | a works | Task 1 | test_a | bats tests/a.bats |

```plan-graph
LAYER L0
GATE-EXIT L0: x
GATE-EXIT L0: y
TASK 1 | deps: - | grain: full | verify: x | covers: AC1
```
BLOCK
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"layer L0 has 2 GATE-EXIT lines"* ]] || false
}

@test "FAIL: GATE-EXIT naming the wrong layer" {
  f=$(mk wronggate <<'BLOCK'
# Plan

### Task 1: A

## Test Plan & Verification

**Acceptance criteria (from spec):**

| id | criterion | covering task | test | command |
|---|---|---|---|---|
| AC1 | a works | Task 1 | test_a | bats tests/a.bats |

```plan-graph
LAYER L0
GATE-EXIT L9: x
TASK 1 | deps: - | grain: full | verify: x | covers: AC1
```
BLOCK
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"GATE-EXIT names layer <L9> inside layer <L0>"* ]] || false
}

@test "FAIL: unrecognized plan-graph line" {
  f=$(mk junkline <<'BLOCK'
# Plan

### Task 1: A

## Test Plan & Verification

**Acceptance criteria (from spec):**

| id | criterion | covering task | test | command |
|---|---|---|---|---|
| AC1 | a works | Task 1 | test_a | bats tests/a.bats |

```plan-graph
LAYER L0
GATE-EXIT L0: x
NOT-A-DIRECTIVE here
TASK 1 | deps: - | grain: full | verify: x | covers: AC1
```
BLOCK
)
  run bash "$V" "$f"
  [ "$status" -eq 1 ]
  [[ "$output" == *"unrecognized plan-graph line: NOT-A-DIRECTIVE here"* ]] || false
}

# --lanes: which tasks /team may build side by side.
t() { printf 'TASK %s | deps: %s | grain: full | verify: true | covers: AC1 | files: %s' "$1" "$2" "$3"; }

lanes_of() {  # lanes_of <name> <TASK lines>: one layer, ids 1..n, criterion AC1
  local f="$BATS_TEST_TMPDIR/$1.md" n i
  n=$(printf '%s\n' "$2" | grep -c '^TASK ')
  {
    printf '# Plan\n\n'
    for ((i=1; i<=n; i++)); do printf '### Task %d: T\n' "$i"; done
    printf '\n```plan-graph\nLAYER L0\nGATE-EXIT L0: make check\n%s\n```\n\n| AC1 | c | Task 1 | t | cmd |\n' "$2"
  } > "$f"
  bash "$V" --lanes "$f"
}

@test "lanes: independent tasks share a wave, dependents wait, the gate is printed" {
  run lanes_of diamond "$(t 1 - a.py)
$(t 2 1 b.py)
$(t 3 1 c.py)
$(t 4 2,3 d.py)"
  [ "$status" -eq 0 ]
  [ "$output" = "LAYER L0
WAVE: 1
WAVE: 2 | 3
WAVE: 4
GATE: make check" ]
}

@test "lanes: tasks that share a file, a directory or a line range stay in one lane" {
  run lanes_of shared "$(t 1 - 'src/a.py:1-9,x.py')
$(t 2 - '`./src/a.py`')
$(t 3 - lib/)
$(t 4 - lib/util.py)
$(t 5 - z.py)"
  [ "$status" -eq 0 ]
  [[ "$output" == *"WAVE: 1,2 | 3,4 | 5"* ]] || false
}

@test "lanes: a task with no files or a glob cannot be proven independent" {
  run lanes_of nofiles "$(t 1 - a.py)
$(t 2 - '')
$(t 3 - c.py)"
  [[ "$output" == *"WAVE: 1,2,3"* ]] || false
  run lanes_of glob "$(t 1 - a.py)
$(t 2 - 'src/*.py')"
  [[ "$output" == *"WAVE: 1,2"* ]] || false
}

@test "lanes: layers come out in order and an invalid plan prints no lanes" {
  f=$(mk lanes-two <<EOF
$(plan_with "$block_valid")
EOF
)
  run bash "$V" --lanes "$f"
  [ "$status" -eq 0 ]
  [ "$output" = "LAYER L0-foundation
WAVE: 1
GATE: ./tests/run.sh
LAYER L1-core
WAVE: 2
GATE: ./tests/run.sh" ]
  run lanes_of cyc "$(t 1 2 a.py)
$(t 2 1 b.py)"
  [ "$status" -eq 1 ]
  [[ "$output" != *"WAVE:"* ]] || false
}
