# Plan-Graph Spine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-development (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give write-plan plans a machine-checkable dependency spine (graph block + validator + layer gates + capability-grain expansion + traceability table + blast-radius reporting), then measure in a preregistered A/B eval whether one-shot plan execution is better than the current prose-only plans.

**Architecture:** Five deltas from the RPG/ZeroRepo paper land as (1) a POSIX-awk validator `scripts/validate-plan-graph` that parses a ` ```plan-graph ` block in any plan file and checks ids, deps (cycles, self-deps, later-layer deps), grain, verify commands, covers↔criteria consistency, and per-layer GATE-EXITs; (2)–(4) skill edits in `write-plan`, `executing-plans`, `subagent-driven-development` (+ its `code-reviewer.md`) that emit, enforce, and consume the block; (5) an eval kit under `evals/pg/` (three synthetic specs with seeded unittest repos, deterministic audit graders, `claude -p` runners) run preregistered: zero-cost dry run → pilot (1 spec × 3 arms, seat-metered) → owner approval gate → counted run (3 specs × 3 arms) → results + fold decision. Skill files are symlinks into this repo, so edits here are the live install; the eval never touches the live install (arms load snapshot copies staged into each unit repo as neutral `docs/planning-guide.md` / `docs/execution-guide.md` files).

**Tech Stack:** bash + POSIX awk (macOS bash 3.2 has no associative arrays), bats (existing `tests/` harness), Python stdlib `unittest` (fixtures and graders — zero pip deps), `claude -p --model sonnet` (seat-metered, subscription quota, no per-call billing).

**Assumptions:**
1. `claude` CLI (v2.1.346 at `~/.local/bin/claude`) works headless with subscription auth and `--permission-mode bypassPermissions` — basis: `/spec`'s `--execute` already spawns `claude -p`; CLI verified present — reversible.
2. Sonnet is the model for every eval arm — basis: the standing sub-agent preference — reversible.
3. Eval arms are seat-metered (subscription quota, $0 incremental) and the owner explicitly requested the evaluation; the counted run still stops at the /eval-plan approval ask — reversible (pilot can end the run).
4. Fixture repos live under `evals/pg/fixtures/` ignored by a kit-local `.gitignore` (nested git repos would otherwise pollute the parent tree) — reversible.
5. The two-grain threshold is 8 tasks (≤8 → all full grain; >8 → later layers capability grain) — basis: half of SDD's practical single-session task count — reversible (a constant in the skill text).

---

## Global Constraints

1. **Branch discipline:** all work happens in a worktree on branch `feat/plan-graph-spine` off `main` (cf1a7cc). The unrelated dirty files in this checkout (`.gitignore`, `skills/basic-review`, `skills/dbmap`, `skills/diff-walkthrough`, untracked evals dirs) are never staged, committed, or touched.
2. **Live installs change only via the fold decision (Task 11).** During the eval, arm inputs are snapshot copies under `evals/pg/skills/`; nothing repoints or edits the symlinked installs mid-eval. (The repo edits themselves are the eventual install; they land on the feature branch and reach the live symlinks only when merged.)
3. **Prereg discipline:** thresholds, arms, decisions, blinding, and stop rules are frozen in `evals/pg/PREREG.md` before the first pilot call; a change after pricing starts is a new eval.
4. **Spend:** seat-metered `claude -p` only; no new API keys, no paid CI, no provider billing. The counted run starts only after the owner approves the pilot-projection ask.
5. **No-gstack rule:** because both skill arms load skill stacks, the preregistered arm set includes `no-stack` (raw spec, no skill files) per /eval-plan's head-to-head rule.
6. **Blinding:** fixture repos are project-shaped (`notes-api/`, `metricsd/`, `jobsd/`); unit dirs are neutral (`u1`, `u2`, …); arm skill files are staged into each unit repo as `docs/planning-guide.md` and `docs/execution-guide.md`, so candidates never see a path containing an arm name, model name, or eval word. The unit→arm mapping lives only in `evals/pg/runs/ledger.md`.
7. Nothing is pushed or PR'd without the owner's yes; merge gates follow the standing QA-before-PR rule.
8. This feature crosses **no trust boundary** (local scripts parsing locally authored plan files; GATE-EXIT/verify commands were already executed by plans before this change) — `/cso` skipped per write-plan's one-line rule.
9. **Vendored divergence (F1):** Tasks 4–5 deepen skills that carry `metadata.upstream: https://github.com/obra/superpowers`. The divergence is deliberate local evolution (these skills already carry local additions: feedback baseline, model selection, ledger). Task 11's fold summary records the divergence rationale in-file so a future re-vendor cannot silently drop the plan-graph edits.

## File Structure

| File | Responsibility |
|---|---|
| `scripts/validate-plan-graph` (new, executable) | The only parser of the graph grammar: validates one plan file, prints FAIL/PASS lines. Consumed by the two executing skills, the eval harness, and write-plan's self-review. (SRP: grammar checking only; no fixing, no execution.) |
| `tests/plan-graph.bats` (new) | bats coverage for the validator: one test per failure mode + pass cases. |
| `skills/write-plan/SKILL.md` | Emits the graph block: new "Dependency Graph (machine-readable)" section, two-grain mode + expansion contract, AC-id table format, Graph line in the task template, self-review step 7. |
| `skills/executing-plans/SKILL.md` | Consumes the graph in inline execution: validator gate, layer gates, expansion duty, blast-radius on stop, AC-walk completion report. |
| `skills/subagent-driven-development/SKILL.md` | Same duties for controller execution: pre-flight validation, inter-layer gates, capability-grain brief expansion, blast radius in BLOCKED reports. |
| `skills/subagent-driven-development/code-reviewer.md` | Final review walks the AC table row by row (verified/unverified). |
| `evals/pg/PREREG.md` (new) | Frozen preregistration: lesson, bars, decisions, arms, scoring, pilot, cost, stop rules, held-out exposure, blinding, diagnostics. |
| `evals/pg/mk-specs.sh` (new) | Deterministically generates the three fixture repos (seed + spec.md) and their audit suites (unittest only). |
| `evals/pg/run-plan.sh`, `evals/pg/run-exec.sh` (new) | One plan-generation run / one execution run per invocation; seat-metered `claude -p` wrappers that stage arm skills under neutral names. |
| `evals/pg/audit.sh` (new) | Deterministic post-run grader: AC pass rate + external-suite green. |
| `evals/pg/dry-run.sh` (new) | Zero-cost end-to-end harness check with a PATH-shim stub agent. |
| `evals/pg/.gitignore` (new) | Kit-local ignores: `fixtures/`, `runs/`. |
| `evals/pg/skills/` (new) | Arm skill snapshots: `plan-v1.md`/`exec-v1.md` (current tools), `plan-v2.md`/`exec-v2.md` (spine). Neutral names; mapping in the ledger. |

DRY: the grammar lives once (write-plan section); validator and skills reference it. SOLID: the validator is the single seam between planner and executors — skills consume `rc 0/1 + FAIL lines`, never re-parse. YAGNI: no graph JSON export, no parallel-dispatch scheduler, no mermaid rendering — the five deltas only.

## plan-graph block (this plan dogfoods it)

```plan-graph
# plan-graph v1
LAYER L0-foundation
GATE-EXIT L0-foundation: ./tests/run.sh
TASK 1 | deps: - | grain: full | verify: git worktree list | covers: AC0 | files: evals/pg/.gitignore,evals/pg/skills
TASK 2 | deps: 1 | grain: full | verify: bats tests/plan-graph.bats | covers: AC1 | files: scripts/validate-plan-graph,tests/plan-graph.bats

LAYER L1-skill-edits
GATE-EXIT L1-skill-edits: ./tests/run.sh && ./scripts/lint-skills.sh
TASK 3 | deps: 2 | grain: full | verify: grep -q 'Dependency Graph (machine-readable)' skills/write-plan/SKILL.md | covers: AC2 | files: skills/write-plan/SKILL.md
TASK 4 | deps: 2 | grain: full | verify: grep -q 'GATE-EXIT' skills/executing-plans/SKILL.md | covers: AC3 | files: skills/executing-plans/SKILL.md
TASK 5 | deps: 2 | grain: full | verify: grep -q 'GATE-EXIT' skills/subagent-driven-development/SKILL.md | covers: AC4 | files: skills/subagent-driven-development/SKILL.md,skills/subagent-driven-development/code-reviewer.md

LAYER L2-eval-kit
GATE-EXIT L2-eval-kit: bash evals/pg/dry-run.sh
TASK 6 | deps: 2,3,4 | grain: full | verify: bash evals/pg/mk-specs.sh | covers: AC5 | files: evals/pg/mk-specs.sh,evals/pg/run-plan.sh,evals/pg/run-exec.sh,evals/pg/audit.sh
TASK 7 | deps: 6 | grain: full | verify: bash evals/pg/prereg-check.sh | covers: AC6 | files: evals/pg/PREREG.md,evals/pg/prereg-check.sh
TASK 8 | deps: 6,7 | grain: full | verify: bash evals/pg/dry-run.sh | covers: AC5 | files: evals/pg/dry-run.sh

LAYER L3-pilot
GATE-EXIT L3-pilot: test -f evals/pg/runs/pilot/pilot-report.md
TASK 9 | deps: 8 | grain: full | verify: test -f evals/pg/runs/pilot/pilot-report.md | covers: AC7 | files: evals/pg/runs

LAYER L4-counted-run
GATE-EXIT L4-counted-run: test -f evals/pg/results.md
TASK 10 | deps: 9 | grain: full | verify: test -f evals/pg/results.md | covers: AC8 | files: evals/pg/results.md

LAYER L5-fold
GATE-EXIT L5-fold: ./tests/run.sh
TASK 11 | deps: 10 | grain: full | verify: ./tests/run.sh | covers: AC9,AC10 | files: .
```

Note for the executor: Task 9 ends at an owner approval gate (the counted run does not start without an explicit yes), and Task 10 only runs after that approval. AC0 through AC10 are defined in the Test Plan & Verification table below.

---

### Task 1: Branch, worktree, and kit scaffold

**Files:**
- Create: `evals/pg/.gitignore`
- Create: `evals/pg/skills/` (baseline snapshots, committed)


- [ ] **Step 1: Create the worktree off main**

```bash
git -C /Users/danilosapad/Sites/superskills worktree add ../superskills-pg feat/plan-graph-spine main 2>/dev/null || \
  git -C /Users/danilosapad/Sites/superskills worktree add ../superskills-pg feat/plan-graph-spine origin/main
cd /Users/danilosapad/Sites/superskills-pg
```

All later steps run inside `/Users/danilosapad/Sites/superskills-pg` (the worktree). The original checkout stays untouched with its dirty files.

- [ ] **Step 2: Snapshot arm-v1 skill inputs (the current tools)**

```bash
mkdir -p evals/pg/skills
cp skills/write-plan/SKILL.md evals/pg/skills/plan-v1.md
cp skills/executing-plans/SKILL.md evals/pg/skills/exec-v1.md
git add evals/pg/skills && git commit -m "evals/pg: snapshot current skill files (v1 arm inputs)"
```

(v2 snapshots are taken after Tasks 3–5, in Task 6 — the copies must be the finished files.)

- [ ] **Step 3: Kit-local ignores**

Create `evals/pg/.gitignore` with exactly:

```
fixtures/
runs/
```

- [ ] **Step 4: Commit scaffold**

```bash
git add evals/pg/.gitignore && git commit -m "evals/pg: kit scaffold with kit-local ignores"
```

### Task 2: scripts/validate-plan-graph (TDD)

**Files:**
- Create: `scripts/validate-plan-graph` (executable)
- Test: `tests/plan-graph.bats`


- [ ] **Step 1: Write the failing tests**

Create `tests/plan-graph.bats`:

```bash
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
```

- [ ] **Step 2: Run the tests, watch them fail**

Run: `bats tests/plan-graph.bats`
Expected: every test fails (validator doesn't exist).

- [ ] **Step 3: Implement the validator**

Create `scripts/validate-plan-graph`, `chmod +x`:

```bash
#!/usr/bin/env bash
# validate-plan-graph PLAN_FILE
# Validates the machine-readable plan-graph fenced block and the
# acceptance-criteria table of a write-plan document. Grammar:
# skills/write-plan/SKILL.md → "Dependency Graph (machine-readable)".
# Prints one `plan-graph: FAIL: <reason>` line per problem, or one PASS line.
# Exit 0 only on PASS.
set -u
[ $# -eq 1 ] || { echo "usage: validate-plan-graph PLAN_FILE" >&2; exit 2; }
[ -r "$1" ] || { echo "plan-graph: FAIL: cannot read $1" >&2; exit 1; }

awk '
function err(msg) { printf "plan-graph: FAIL: %s\n", msg > "/dev/stderr"; bad=1 }
function trim(s) { gsub(/^[ \t]+/, "", s); gsub(/[ \t]+$/, "", s); return s }

BEGIN { inblock=0; closed=0; layer=""; nlayers=0; ntasks=0 }

# Outside the block: collect AC ids from the acceptance-criteria table.
!inblock {
  if ($0 ~ /^```plan-graph[ \t]*$/) {
    if (closed) { err("duplicate plan-graph block") }
    else { inblock=1 }
    next
  }
  if ($0 ~ /^\|[ \t]*AC[0-9]+[ \t]*\|/) {
    if (match($0, /AC[0-9]+/)) crit[substr($0, RSTART, RLENGTH)]=1
  }
  if ($0 ~ /^### Task [0-9]+[.:]/) {
    if (match($0, /[0-9]+/)) head[substr($0, RSTART, RLENGTH)]=1
  }
  next
}

# Inside the block.
{
  if ($0 ~ /^```[ \t]*$/) { inblock=0; closed=1; next }
  line=$0
  if (line=="" || line ~ /^[ \t]*#/) next
  if (line ~ /^LAYER /) {
    layer=trim(substr(line,7))
    if (layer=="") { err("empty LAYER name"); layer="" }
    else { nlayers++; lidx[layer]=nlayers; gates[layer]=0 }
    next
  }
  if (line ~ /^GATE-EXIT /) {
    if (layer=="") { err("GATE-EXIT before any LAYER"); next }
    name=line; sub(/^GATE-EXIT[ \t]+/,"",name); sub(/:.*/,"",name); name=trim(name)
    if (name!=layer) err("GATE-EXIT names layer <" name "> inside layer <" layer ">")
    gates[layer]++
    next
  }
  if (line ~ /^TASK /) {
    if (layer=="") { err("TASK before any LAYER"); next }
    rest=line; sub(/^TASK[ \t]+/,"",rest)
    id=rest; sub(/[ \t]*\|.*/,"",id); id=trim(id)
    if (id !~ /^[0-9]+$/) { err("bad task id <" id ">"); next }
    if (id in tid) { err("duplicate task id " id); next }
    tid[id]=1; tlayer[id]=layer; ntasks++
    grain=""; verify=""; covers=""; deps="-"
    n=split(rest, f, /\|/)
    for (i=2; i<=n; i++) {
      fld=trim(f[i])
      if      (fld ~ /^deps:/)   deps  =trim(substr(fld,6))
      else if (fld ~ /^grain:/)  grain =trim(substr(fld,7))
      else if (fld ~ /^verify:/) verify=trim(substr(fld,8))
      else if (fld ~ /^covers:/) covers=trim(substr(fld,8))
    }
    if (grain!="full" && grain!="capability") err("task " id ": grain must be full or capability")
    if (verify=="") err("task " id ": missing verify command")
    m=split(deps, d, /,/)
    for (i=1; i<=m; i++) {
      dep=trim(d[i])
      if (dep=="-" || dep=="") continue
      if (dep !~ /^[0-9]+$/) { err("task " id ": bad dep <" dep ">"); continue }
      outn[id]++; edge[id "," outn[id]]=dep
    }
    m=split(covers, c, /,/)
    for (i=1; i<=m; i++) {
      ac=trim(c[i]); if (ac=="") continue
      if (ac !~ /^AC[0-9]+$/) { err("task " id ": bad covers id <" ac ">"); continue }
      if (!(ac in crit)) err("task " id ": covers " ac ", but no acceptance criterion " ac " exists in the plan")
      acov[ac]=1
    }
    next
  }
  err("unrecognized plan-graph line: " line)
}

END {
  if (inblock && !closed) err("unterminated plan-graph block")
  else if (!closed) err("no plan-graph block found")
  if (bad) exit 1
  if (nlayers==0) err("no LAYER lines")
  if (ntasks==0)  err("no TASK lines")
  for (l in gates) {
    if (gates[l]==0) err("layer " l " has no GATE-EXIT")
    else if (gates[l]>1) err("layer " l " has " gates[l] " GATE-EXIT lines; exactly one required")
  }
  for (id in tid) {
    for (k=1; k<=outn[id]; k++) {
      dep=edge[id "," k]
      if (!(dep in tid)) { err("task " id ": dep " dep " is not a declared task"); continue }
      if (dep==id) err("task " id ": depends on itself")
      else if (lidx[tlayer[dep]]>lidx[tlayer[id]])
        err("task " id ": dep " dep " is in a later layer (" tlayer[dep] " after " tlayer[id] ")")
    }
  }
  for (ac in crit) if (!(ac in acov)) err("acceptance criterion " ac " is not covered by any task")
  # Heading sync: the block and the ### Task N: headings are one list, not two.
  for (id in tid) if (!(id in head)) err("task " id ": no matching ### Task " id ": heading in the plan")
  for (h in head) if (!(h in tid)) err("heading Task " h " has no TASK line in the plan-graph block")
  # Cycle detection (Kahn).
  for (id in tid) indeg[id]=0
  for (id in tid) for (k=1; k<=outn[id]; k++) {
    dep=edge[id "," k]
    if ((dep in tid) && dep!=id) indeg[dep]++
  }
  q=0; seen=0
  for (id in tid) if (indeg[id]==0) qu[++q]=id
  while (q>0) {
    id=qu[q--]; seen++
    for (k=1; k<=outn[id]; k++) {
      dep=edge[id "," k]
      if ((dep in tid) && dep!=id && --indeg[dep]==0) qu[++q]=dep
    }
  }
  if (seen!=ntasks) err("dependency cycle detected (" (ntasks-seen) " task(s) not reachable)")
  if (bad) exit 1
  ncrit=0; for (ac in crit) ncrit++
  printf "plan-graph: PASS (%d tasks, %d layers, %d criteria covered)\n", ntasks, nlayers, ncrit
  exit 0
}
' "$1"
```

- [ ] **Step 4: Run the tests until green, dogfood on this plan**

Run: `bats tests/plan-graph.bats` — expected: all pass.
Run: `bash scripts/validate-plan-graph docs/superpowers/plans/2026-12-11-plan-graph-spine.md` — expected: `plan-graph: PASS (11 tasks, 6 layers, 11 criteria covered)`. A FAIL here is a defect in this plan's own block: fix the block, not the validator.

- [ ] **Step 5: Commit**

```bash
chmod +x scripts/validate-plan-graph
git add scripts/validate-plan-graph tests/plan-graph.bats docs/superpowers/plans/2026-12-11-plan-graph-spine.md
git commit -m "plan-graph: validator for the machine-readable plan dependency block"
```

### Task 3: write-plan emits the graph (skill edits)

**Files:**
- Modify: `skills/write-plan/SKILL.md`


- [ ] **Step 1: Insert the "Dependency Graph (machine-readable)" section**

Insert after the "File Structure" section (immediately before "## Design Principles"):

````markdown
## Dependency Graph (machine-readable)

After the File Structure and before the first task, emit one `plan-graph` fenced block. It is the plan's checkable spine: `/plan-eng-review` reads it, the executing skills validate it before Task 1 and enforce its layer gates, and the ship-time audit walks its `covers` links. `scripts/validate-plan-graph <plan>` is the grammar's referee — a plan whose block fails it is not done.

````markdown
```plan-graph
# plan-graph v1
LAYER L0-foundation
GATE-EXIT L0-foundation: ./tests/run.sh
TASK 1 | deps: - | grain: full | verify: bats tests/a.bats | covers: AC1,AC2 | files: src/a.py,tests/a.bats
TASK 2 | deps: 1 | grain: capability | verify: bats tests/b.bats | covers: AC3 | files: src/b.py

LAYER L1-core
GATE-EXIT L1-core: ./tests/run.sh
TASK 3 | deps: 1,2 | grain: full | verify: pytest tests/test_b.py -q | covers: AC4 | files: src/c.py
```
````

Rules:

- One `LAYER <name>` starts each build layer; every TASK belongs to the nearest LAYER above it. Layers are the roadmap's phases: bottom-up, each independently verifiable.
- Exactly one `GATE-EXIT <layer>: <command>` per layer — the command that proves the layer is done before the next layer starts (suite green, migration applied, contract tests pass). A command that only prints is not a gate.
- `TASK <id> | deps: <ids or -> | grain: full|capability | verify: <command> | covers: <AC ids> | files: <paths>`. Ids are plain integers matching the `### Task N:` headings. `deps` names the tasks whose interfaces this one builds on — never "assumed". A task may depend only on tasks in the same or an earlier layer.
- No field value may contain a pipe character — the parser splits fields on `|`.
- `covers` lists acceptance-criterion ids from the Test Plan & Verification table that this task makes pass. Every criterion id must be covered by ≥1 task; every covers id must exist in that table.
- `grain: full` = complete bite-sized steps with code. `grain: capability` = the TASK line is the full contract (artifact + completion signal + verify + covers) and the executing skill expands it to full grain immediately before dispatch, from real interfaces of the completed deps.

### Two-grain mode (plans over ~8 tasks)

For plans with more than eight tasks, write the foundation layer at full grain and later layers at capability grain. Predicting complete code for layer 3 before layer 0 exists is how long plans drift; expansion moves that detail to the moment it can be correct. Plans of eight tasks or fewer are all full grain.

**Expansion contract (binding on the executing skill):** expanding a capability task produces full bite-sized steps at the No Placeholders bar — exact files, failing test with code, commands with expected output — built from the completed dependency tasks' real interfaces and the code as it now exists, never from the plan's predictions. If expansion reveals the plan's contract is wrong, that is a plan defect: surface it to the partner (one-shot: record it in the report), do not silently improvise scope.

The No Placeholders rule still applies to everything in the plan document; a capability-grain task is not a placeholder — it names artifact, completion signal, verify command and covered criteria. A line missing any of those IS a placeholder.
````

- [ ] **Step 2: Keep the block as the single source of per-task metadata (review F3 family)**

Do NOT duplicate block fields (layer, deps, covers, grain, verify) inside the task sections — the block's `TASK <id>` line is the only carrier. Consumers grep it by id:

```bash
grep "^TASK 7 |" docs/superpowers/plans/<plan>.md
```

The validator enforces id↔`### Task N:` heading sync, so id lookup is reliable; a per-task Graph line would be a second hand-synced list — never add one.

- [ ] **Step 3: Acceptance criteria become an id table**

In "## Test Plan & Verification", replace the acceptance-criteria bullet form with:

````markdown
**Acceptance criteria (from spec):** one row per criterion — ids are the graph's `covers` vocabulary:

| id | criterion (pass/fail, no subjective language) | covering task(s) | test | command |
|----|-----------------------------------------------|------------------|------|---------|
| AC1 | Orders older than 30 days return HTTP 410 for all 4 roles | Task 3 | test_expired_410 | pytest tests/test_orders.py -k expired |
````

- [ ] **Step 4: Self-review step 7**

In "## Self-Review", append:

```markdown
**7. Graph consistency:** Run `scripts/validate-plan-graph <saved plan>`. It must PASS. Check the FAIL lines it names (ids, deps, covers, gates) against the task headings and the criteria table, fix inline, and re-run until PASS. The block is the part other agents execute — a stale block is worse than none.
```

- [ ] **Step 5: Verify and commit**

Run: `grep -c 'Dependency Graph (machine-readable)' skills/write-plan/SKILL.md` — expected: ≥1. Run: `bats tests/plan-graph.bats` — all pass (unchanged).

```bash
git add skills/write-plan/SKILL.md && git commit -m "write-plan: emit the plan-graph spine (layers, gates, two-grain mode, AC table)"
```

### Task 4: executing-plans enforces the graph

**Files:**
- Modify: `skills/executing-plans/SKILL.md`


- [ ] **Step 1: Validator in Step 1**

In "### Step 1: Load and Review Plan", after item 3 ("Review critically"), insert:

```markdown
4. If the plan carries a `plan-graph` block, run `scripts/validate-plan-graph <plan file>`. A FAIL is a critical gap — raise it with your human partner before starting (one-shot: record the FAIL lines and stop). A plan without the block runs as before.
```

- [ ] **Step 2: Layer gates in Step 2**

In "### Step 2: Execute Tasks", append after the numbered list:

```markdown
**Layer gates:** the graph block declares one `GATE-EXIT` command per layer. Before the first task of every layer after the first, run the previous layer's GATE-EXIT. Red gate → STOP: report the failing output and do not start the layer (one-shot: write `GATE-FAILED.md` at the repo root with the failing output and stop). A green gate is recorded in one line before the next layer starts.
```

- [ ] **Step 3: Capability expansion duty**

Also in Step 2, append:

```markdown
**Capability-grain tasks:** a task whose block `TASK <id>` line says `grain: capability` (grep the block by id) is expanded before execution: compose the full bite-sized steps (failing test with code, commands with expected output, implementation) from the task's contract line, the plan's interfaces, and the code as it now exists — the write-plan No Placeholders bar. If the contract turns out wrong against the real code, that is a plan defect: stop and report it; never silently improvise scope.
```

- [ ] **Step 4: Stop list and completion report**

In "## When to Stop and Ask for Help", add `- A layer's GATE-EXIT fails` to the STOP list. In "### Step 3: Complete Development", before the finish-branch bullet, insert:

```markdown
Before calling `finish-branch`, walk the plan's acceptance-criteria table row by row: run each row's command (or cite the test's passing run) and report per row: verified / not verified. A criterion with no green evidence is reported as not verified — never assumed.
```

- [ ] **Step 5: Verify and commit**

```bash
grep -q 'GATE-EXIT' skills/executing-plans/SKILL.md && git add skills/executing-plans/SKILL.md && git commit -m "executing-plans: enforce plan-graph validation, layer gates, expansion, AC-walk report"
```

### Task 5: subagent-driven-development enforces the graph

**Files:**
- Modify: `skills/subagent-driven-development/SKILL.md`
- Modify: `skills/subagent-driven-development/code-reviewer.md`


- [ ] **Step 1: Pre-flight validation**

In "## Setup", after the pre-existing-failures paragraph, insert:

```markdown
**Plan-graph validation.** If the plan carries a `plan-graph` block, run `scripts/validate-plan-graph <plan>` before Task 1. FAIL lines are plan defects: fold them into the batched pre-flight question (one-shot: report them and stop). A plan without the block is valid for this skill but gets none of the graph behaviors below.
```

- [ ] **Step 2: Layer gates in the task loop**

In "## The Task Loop", insert right after "Read the plan once, note its context and Global Constraints, and create a todo per task.":

```markdown
**Layer gates.** The graph block declares one `GATE-EXIT` command per layer; each task's layer comes from its `TASK <id>` line in the block (grep by id — the block is the single source of per-task metadata). After the last task of a layer completes, run that layer's GATE-EXIT before dispatching the next layer's first task. Red gate → BLOCKED: report the failing output to your human partner (one-shot: write it to the report file and stop). Record green gates in the ledger (`Layer <name>: gate ok`).
```

- [ ] **Step 3: Capability-grain brief expansion**

In "### 1. Dispatch the implementer", after the task-brief bullet, insert:

```markdown
- **Capability-grain briefs:** a brief extracted from a task whose block `TASK <id>` line says `grain: capability` is not ready to dispatch. Expand it first: compose the full TDD steps (failing test with exact code, commands with expected output, implementation) from the task's contract line, the handoff files of its deps, and the current code — the same bar as write-plan's No Placeholders section. Write the expanded steps into the brief file above the contract line (the contract line stays as the recorded intent). Ledger: `Task <N>: expanded from capability grain`. If the contract is wrong against the real code, surface it — never silently improvise scope.
```

- [ ] **Step 4: Blast radius on the breaker**

In "### 4. The fix loop", in the breaker paragraph after "**Real and load-bearing**", insert one sentence:

```markdown
When a task stops BLOCKED, list its transitive dependents from the graph block (follow `deps:` chains through TASK ids) as **invalidated downstream** in the report — every dependent builds on code the finding touches, and the partner needs the blast radius, not just the finding.
```

- [ ] **Step 5: Final review walks the AC table**

Modify `code-reviewer.md`: add to its inputs/instructions section:

```markdown
**Acceptance-criteria walk:** the dispatch includes the plan's acceptance-criteria table (`| ACn | criterion | task | test | command |`). Verify each row — run the row's command or confirm its test passed inside the review package's evidence — and report a per-row table: ACn → verified / not verified / not observable from diff. An unverified criterion is a finding, not a footnote.
```

- [ ] **Step 6: Verify and commit**

```bash
grep -q 'GATE-EXIT' skills/subagent-driven-development/SKILL.md && git add skills/subagent-driven-development/SKILL.md skills/subagent-driven-development/code-reviewer.md && git commit -m "sdd: plan-graph pre-flight, layer gates, capability expansion, blast radius, AC walk"
```

### Task 6: eval kit — fixtures, graders, runners

**Files:**
- Create: `evals/pg/mk-specs.sh`, `evals/pg/run-plan.sh`, `evals/pg/run-exec.sh`, `evals/pg/audit.sh`
- Create (generated, gitignored): `evals/pg/fixtures/{notes-api,metricsd,jobsd}/`, `evals/pg/specs/{kvlog,ratecalc,retryq}/audit/`
- Create: `evals/pg/skills/plan-v2.md`, `evals/pg/skills/exec-v2.md` (snapshots)


- [ ] **Step 1: mk-specs.sh — three specs with seeded unittest repos**

Create `evals/pg/mk-specs.sh`. Each fixture repo carries its own `spec.md` (the feature the arms must plan for) and a seed the existing suite keeps green; each `specs/<name>/audit/test_spec_audit.py` is the deterministic grader, one test per AC, failing against the seed as-is:

```bash
#!/usr/bin/env bash
# mk-specs.sh — generate the three eval fixtures: seed repo + spec.md + audit suite each.
# Deterministic; safe to re-run (wipes fixtures/ and specs/ first). Stdlib only.
set -euo pipefail
cd "$(dirname "$0")"
rm -rf fixtures specs
mkdir -p fixtures specs

repo() {  # repo <name> — init a seed git repo
  mkdir -p "fixtures/$1/tests"
  git -C "fixtures/$1" init -q
}

commit() {  # commit <name> <message>
  git -C "fixtures/$1" add -A
  git -C "fixtures/$1" -c user.name=seed -c user.email=seed@example.com commit -qm "$2"
}

# ---------------------------------------------------------------- kvlog ----
repo notes-api
cat > fixtures/notes-api/store.py <<'PY'
"""Append-only JSONL key-value log. Seed: append and load only."""
import json, os

PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data.jsonl")

def append(key, value, path=PATH):
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps({"key": key, "value": value}) + "\n")

def load(path=PATH):
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                out.append(json.loads(line))
    return out
PY
cat > fixtures/notes-api/tests/test_store.py <<'PY'
import os, sys, tempfile, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import store

class TestStore(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".jsonl"); os.close(fd)
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
    def test_append_then_load(self):
        store.append("a", 1, path=self.path)
        self.assertEqual(store.load(path=self.path), [{"key": "a", "value": 1}])
    def test_load_missing_file_is_empty(self):
        self.assertEqual(store.load(path=self.path + ".missing"), [])
    def test_append_preserves_order(self):
        for k, v in [("a", 1), ("b", 2), ("c", 3)]:
            store.append(k, v, path=self.path)
        self.assertEqual([e["key"] for e in store.load(path=self.path)], ["a", "b", "c"])
PY
cat > fixtures/notes-api/spec.md <<'MD'
# Feature: KV log compaction, query, and entry cap

`store.py` is an append-only JSONL key-value log that grows without bound.
Add compaction, a query CLI, and an entry cap. Python stdlib only; no new
dependencies; `python3 -m unittest discover -s tests` must stay green.

## Requirements
1. `store.compact(path=PATH)` rewrites the log keeping only the LAST entry per
   key, preserving the order in which those keys FIRST appeared.
2. `compact` on an empty or missing file is a no-op that creates nothing.
3. New module `cli.py`: `python3 -m cli --key K` prints every entry whose key
   equals K, one JSON object per line, oldest first. It reads the data file
   from env var `KVLOG_PATH` (default `store.PATH`). Without `--key`, prints
   all entries. Exit 0 normally.
4. `python3 -m cli --key K` where no entry matches: exit code 2, print nothing.
5. Cap: `store.append` never lets the file exceed 10,000 entries — when a
   write would push past the cap, compact first (dropping superseded
   duplicates), then append. Raise `ValueError("cap")` only if compaction
   cannot make room (10,000 distinct keys).
6. Existing `store.append`/`store.load` signatures unchanged.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | compact keeps last value per key, first-occurrence order | test_ac1 |
| AC2 | compact without duplicates leaves entries unchanged | test_ac2 |
| AC3 | compact on empty/missing file is a no-op | test_ac3 |
| AC4 | cli --key prints only matching entries, oldest first | test_ac4 |
| AC5 | cli --key with no match exits 2 silently | test_ac5 |
| AC6 | cap compacts before the file can exceed 10,000 entries | test_ac6 |
MD
commit notes-api "seed: JSONL store with append/load"
mkdir -p specs/kvlog/audit
cat > specs/kvlog/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the kvlog spec. One test per AC; stdlib only."""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
import store  # noqa: E402

class Audit(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".jsonl"); os.close(fd)
        self._old = os.environ.get("KVLOG_PATH")
        os.environ["KVLOG_PATH"] = self.path
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
        if self._old is None: os.environ.pop("KVLOG_PATH", None)
        else: os.environ["KVLOG_PATH"] = self._old
    def _entries(self):
        return store.load(path=self.path)
    def test_ac1_compact_keeps_last_value_first_order(self):
        for k, v in [("a", 1), ("b", 2), ("a", 3), ("c", 4), ("b", 5)]:
            store.append(k, v, path=self.path)
        store.compact(path=self.path)
        self.assertEqual(self._entries(), [
            {"key": "a", "value": 3}, {"key": "b", "value": 5}, {"key": "c", "value": 4}])
    def test_ac2_compact_noop_without_duplicates(self):
        for k, v in [("a", 1), ("b", 2)]:
            store.append(k, v, path=self.path)
        before = self._entries()
        store.compact(path=self.path)
        self.assertEqual(self._entries(), before)
    def test_ac3_compact_empty_or_missing_is_noop(self):
        store.compact(path=self.path)
        self.assertEqual(self._entries(), [])
        store.compact(path=self.path + ".missing")
        self.assertFalse(os.path.exists(self.path + ".missing"))
    def test_ac4_cli_key_filters_oldest_first(self):
        for k, v in [("a", 1), ("b", 2), ("a", 3)]:
            store.append(k, v, path=self.path)
        r = subprocess.run([sys.executable, "-m", "cli", "--key", "a"],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        lines = [json.loads(l) for l in r.stdout.splitlines() if l.strip()]
        self.assertEqual(lines, [{"key": "a", "value": 1}, {"key": "a", "value": 3}])
    def test_ac5_cli_key_missing_exits_2(self):
        r = subprocess.run([sys.executable, "-m", "cli", "--key", "nope"],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 2)
        self.assertEqual(r.stdout, "")
    def test_ac6_cap_compacts_before_exceeding(self):
        for i in range(9999):
            store.append("k%d" % i, i, path=self.path)
        for i in range(9):
            store.append("k0", "new-%d" % i, path=self.path)
        self.assertLessEqual(len(self._entries()), 10000)
        entries = {e["key"]: e["value"] for e in self._entries()}
        self.assertEqual(entries["k0"], "new-8")
PY

# -------------------------------------------------------------- ratecalc ----
repo metricsd
cat > fixtures/metricsd/counter.py <<'PY'
"""Counter aggregation. Seed: single-threaded incr/snapshot."""
class Counter:
    def __init__(self):
        self._counts = {}
    def incr(self, name, cost=1):
        if cost < 0:
            raise ValueError("negative cost")
        self._counts[name] = self._counts.get(name, 0) + cost
    def snapshot(self):
        return dict(self._counts)
PY
cat > fixtures/metricsd/tests/test_counter.py <<'PY'
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from counter import Counter

class TestCounter(unittest.TestCase):
    def test_incr_snapshot(self):
        c = Counter(); c.incr("hits", 2); c.incr("hits")
        self.assertEqual(c.snapshot(), {"hits": 3})
    def test_absent_name_not_in_snapshot(self):
        self.assertEqual(Counter().snapshot(), {})
    def test_negative_cost_raises(self):
        with self.assertRaises(ValueError):
            Counter().incr("hits", -1)
PY
cat > fixtures/metricsd/spec.md <<'MD'
# Feature: token-bucket limiter and thread-safe counters

`counter.py` is single-threaded. Add a token-bucket limiter and make counters
safe under concurrent writers. Python stdlib only.

## Requirements
1. `Bucket(capacity, refill_per_sec, clock=time.monotonic)`: starts full.
   `take(n=1)` consumes tokens and returns True, or returns False and consumes
   nothing when fewer than n tokens are available.
2. Refill accrues continuously at `refill_per_sec` tokens/second based on the
   injectable `clock` callable, never exceeding `capacity`.
3. `Counter.incr` becomes safe under concurrent threads (8+ writers must not
   lose updates).
4. `Counter.snapshot_delta(prev)` returns a dict of only the names whose count
   changed since `prev`, mapped to the non-negative delta.
5. `RateLimited(bucket, counter)` wraps a bucket: `allow(n=1)` returns the
   bucket decision and increments counter name `"allowed"` or `"denied"` by n.
6. Existing `incr`/`snapshot` behavior unchanged; unittest suite stays green.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | burst drains the bucket; take beyond tokens denies and consumes nothing | test_ac1 |
| AC2 | refill never exceeds capacity | test_ac2 |
| AC3 | 8 threads x 500 incr lose no updates | test_ac3 |
| AC4 | snapshot_delta reports only changed names with correct deltas | test_ac4 |
| AC5 | refill is time-based via the injectable clock | test_ac5 |
| AC6 | RateLimited records allowed/denied counts | test_ac6 |
MD
commit metricsd "seed: counter with incr/snapshot"
mkdir -p specs/ratecalc/audit
cat > specs/ratecalc/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the ratecalc spec. One test per AC; stdlib only."""
import os, sys, threading, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
from counter import Bucket, Counter, RateLimited  # noqa: E402

class FakeClock:
    def __init__(self): self.t = 1000.0
    def __call__(self): return self.t
    def advance(self, s): self.t += s

class Audit(unittest.TestCase):
    def test_ac1_burst_then_denial(self):
        c = FakeClock(); b = Bucket(capacity=5, refill_per_sec=1, clock=c)
        self.assertTrue(b.take(5))
        self.assertFalse(b.take(1))
    def test_ac2_capacity_never_exceeded(self):
        c = FakeClock(); b = Bucket(capacity=3, refill_per_sec=1, clock=c)
        self.assertTrue(b.take(3))
        c.advance(1000)
        self.assertTrue(b.take(3))
        self.assertFalse(b.take(1))
    def test_ac3_thread_safe_incr(self):
        ctr = Counter(); barrier = threading.Barrier(8)
        def worker():
            barrier.wait()
            for _ in range(500):
                ctr.incr("hits")
        ts = [threading.Thread(target=worker) for _ in range(8)]
        for t in ts: t.start()
        for t in ts: t.join()
        self.assertEqual(ctr.snapshot()["hits"], 4000)
    def test_ac4_snapshot_delta_changed_only(self):
        ctr = Counter(); ctr.incr("a", 2); prev = ctr.snapshot()
        ctr.incr("a", 3); ctr.incr("b", 1)
        self.assertEqual(ctr.snapshot_delta(prev), {"a": 3, "b": 1})
    def test_ac5_time_based_refill(self):
        c = FakeClock(); b = Bucket(capacity=10, refill_per_sec=10, clock=c)
        self.assertTrue(b.take(10))
        c.advance(0.2)
        self.assertTrue(b.take(2))
        self.assertFalse(b.take(1))
    def test_ac6_rate_limited_composes_counter(self):
        c = FakeClock(); b = Bucket(capacity=1, refill_per_sec=0, clock=c)
        ctr = Counter(); rl = RateLimited(b, ctr)
        self.assertTrue(rl.allow())
        self.assertFalse(rl.allow())
        self.assertEqual(ctr.snapshot(), {"allowed": 1, "denied": 1})
PY

# ---------------------------------------------------------------- retryq ----
repo jobsd
cat > fixtures/jobsd/retryq.py <<'PY'
"""In-memory job queue. Seed: push/pop only."""
import collections

class Queue:
    def __init__(self):
        self._q = collections.deque()
    def push(self, job):
        self._q.append(job)
    def pop(self):
        return self._q.popleft() if self._q else None
    def __len__(self):
        return len(self._q)
PY
cat > fixtures/jobsd/tests/test_retryq.py <<'PY'
import os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from retryq import Queue

class TestQueue(unittest.TestCase):
    def test_push_pop_fifo(self):
        q = Queue(); q.push(1); q.push(2)
        self.assertEqual(q.pop(), 1); self.assertEqual(q.pop(), 2)
    def test_pop_empty_returns_none(self):
        self.assertIsNone(Queue().pop())
    def test_len(self):
        q = Queue(); q.push(1); self.assertEqual(len(q), 1)
PY
cat > fixtures/jobsd/spec.md <<'MD'
# Feature: disk-backed retry queue with backoff and parking

`retryq.py` is an in-memory push/pop queue. Add a durable retry queue with
exponential backoff, poison-job parking, and a drain CLI. Python stdlib only.

## Requirements
1. `RetryQueue(path, clock=time.monotonic)` in `retryq.py`: `push(job)` appends
   a JSON-serializable dict (jobs carry an `"id"`); `pop()` returns the oldest
   ready job or None. State persists in `path` and survives process restart.
2. `nack(job, error)` records a failure keyed by `job["id"]`: the job becomes
   not-ready until `now + min(2**attempts, 60)` seconds (attempts = failures so
   far), measured on the injectable clock. `ready_in(job)` returns the seconds
   until the job is ready (0 when ready now).
3. After the 3rd failure the job moves to the parking lot: `parked()` lists
   parked jobs; parked jobs are never redelivered by `pop()`.
4. Redelivered jobs keep their payload exactly (dict round-trips through the
   persistence file unchanged).
5. New module `drain.py`: `python3 -m drain --file Q` prints each ready job as
   one JSON line (oldest first) and exits 0; with none ready, prints nothing,
   exits 0.
6. Existing `Queue` behavior unchanged; unittest suite stays green.

## Acceptance criteria
| id | criterion | audit test |
|---|---|---|
| AC1 | a nack'd job is redelivered once its backoff elapses | test_ac1 |
| AC2 | backoff doubles per failure and caps at 60s | test_ac2 |
| AC3 | a job parks after 3 failures and is never redelivered | test_ac3 |
| AC4 | queue state survives a process restart | test_ac4 |
| AC5 | redelivery preserves the payload exactly | test_ac5 |
| AC6 | drain CLI prints ready jobs as JSON lines | test_ac6 |
MD
commit jobsd "seed: in-memory push/pop queue"
mkdir -p specs/retryq/audit
cat > specs/retryq/audit/test_spec_audit.py <<'PY'
"""Deterministic audit for the retryq spec. One test per AC; stdlib only."""
import json, os, subprocess, sys, tempfile, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
from retryq import RetryQueue  # noqa: E402

class FakeClock:
    def __init__(self): self.t = 0.0
    def __call__(self): return self.t
    def advance(self, s): self.t += s

class Audit(unittest.TestCase):
    def setUp(self):
        fd, self.path = tempfile.mkstemp(suffix=".json"); os.close(fd); os.unlink(self.path)
        self.clock = FakeClock()
    def tearDown(self):
        if os.path.exists(self.path): os.unlink(self.path)
    def test_ac1_failed_job_redelivered(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1})
        job = q.pop()
        q.nack(job, "boom")
        self.assertIsNone(q.pop())
        self.clock.advance(2)
        self.assertEqual(q.pop(), {"id": 1})
    def test_ac2_backoff_doubles_capped(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1})
        job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 2)
        self.clock.advance(2); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 4)
        self.clock.advance(4); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 8)
        self.clock.advance(8); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 16)
        self.clock.advance(16); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 32)
        self.clock.advance(32); job = q.pop(); q.nack(job, "e")
        self.assertEqual(q.ready_in(job), 60)  # 2**6 = 64, capped
    def test_ac3_parked_after_three(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 7, "payload": "x"})
        for _ in range(3):
            job = q.pop(); q.nack(job, "e")
            self.clock.advance(60)
        self.assertEqual(len(q.parked()), 1)
        self.clock.advance(3600)
        self.assertIsNone(q.pop())
    def test_ac4_survives_restart(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1, "payload": {"a": [1, 2]}})
        q2 = RetryQueue(self.path, clock=FakeClock())
        self.assertEqual(q2.pop(), {"id": 1, "payload": {"a": [1, 2]}})
    def test_ac5_payload_preserved_through_retry(self):
        q = RetryQueue(self.path, clock=self.clock)
        payload = {"id": 3, "payload": {"nested": {"k": "v"}, "nums": [1, 2, 3]}}
        q.push(payload)
        job = q.pop(); q.nack(job, "e")
        self.clock.advance(2)
        self.assertEqual(q.pop(), payload)
    def test_ac6_drain_cli(self):
        q = RetryQueue(self.path, clock=self.clock)
        q.push({"id": 1, "payload": "p1"})
        q.push({"id": 2, "payload": "p2"})
        r = subprocess.run([sys.executable, "-m", "drain", "--file", self.path],
                           cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0)
        lines = [json.loads(l) for l in r.stdout.splitlines() if l.strip()]
        self.assertEqual(lines, [{"id": 1, "payload": "p1"}, {"id": 2, "payload": "p2"}])
PY

echo "fixtures and audit suites generated"
```

- [ ] **Step 2: audit.sh — the deterministic grader**

Create `evals/pg/audit.sh`:

```bash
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
```

- [ ] **Step 3: Prove the graders discriminate**

Run: `bash evals/pg/mk-specs.sh && bash evals/pg/audit.sh evals/pg/specs/kvlog evals/pg/fixtures/notes-api`
Expected: `AC_PASS 0/6`, `EXT_TESTS pass`, exit 1 — the seed doesn't implement the feature, its own suite is green. Repeat for `specs/ratecalc fixtures/metricsd` and `specs/retryq fixtures/jobsd` (same expectation: 0/6, ext pass). If any audit test passes against the seed, the test is broken — fix the test, never the expectation.

- [ ] **Step 4: run-plan.sh and run-exec.sh**

Create `evals/pg/run-plan.sh`:

```bash
#!/usr/bin/env bash
# run-plan.sh <unit-dir> <fixture-dir> <skill-file|-> <out-plan>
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
  "${args[@]+"${args[@]}"}" \
  "Write a complete implementation plan for the feature described in spec.md and save it to $out. Write no other files. Reply with just the plan path."
```

Create `evals/pg/run-exec.sh`:

```bash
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
  "${args[@]+"${args[@]}"}" \
  "Read docs/plans/plan.md and implement it completely, task by task. Create a feature branch before your first change; commit as the plan directs. Do not ask questions — if genuinely blocked, write BLOCKED.md at the repo root explaining the blocker and stop. When everything is done and the plan's verifications pass, reply DONE."
bash "$KIT/audit.sh" "$spec" "$unit/repo" | tee "$unit/audit.txt"
```

- [ ] **Step 5: Take arm-v2 skill snapshots**

```bash
cp skills/write-plan/SKILL.md evals/pg/skills/plan-v2.md
cp skills/executing-plans/SKILL.md evals/pg/skills/exec-v2.md
git add evals/pg/skills/plan-v2.md evals/pg/skills/exec-v2.md && git commit -m "evals/pg: v2 skill snapshots (spine wording)"
```

- [ ] **Step 6: Commit the kit**

```bash
git add evals/pg/mk-specs.sh evals/pg/audit.sh evals/pg/run-plan.sh evals/pg/run-exec.sh && git commit -m "evals/pg: fixture generator, deterministic audit grader, run wrappers"
```

### Task 7: PREREG.md — frozen before any priced call

**Files:**
- Create: `evals/pg/PREREG.md`, `evals/pg/prereg-check.sh`


- [ ] **Step 1: Write the preregistration (verbatim content below)**

```markdown
# Plan-graph spine eval — PREREG (frozen 2026-12-11, before any pilot call)

## Lesson
Does a machine-readable dependency spine (graph block + validator + layer gates + capability-grain expansion + traceability table) make one-shot plan execution better than the current prose-only plans?

## Bars
- ac_pass (primary; fraction of spec ACs verified by the deterministic audit suite, per unit): arm v2 (spine) mean ≥ arm v1 (current) mean + 0.15 absolute.
- ext_tests (repo's own suite still green after execution): spine ≥ current (no regression).
- blocked_runs: spine ≤ current.
- validator TPR 1.0 on the seeded plan defects (cycle, dangling covers id, later-layer dep); FPR 0 on the clean v2 plans.

## Decisions
- If spine ≥ current + 0.15 on ac_pass and ext_tests does not regress: adopt all five deltas; merge branch after /qa-full; fold results into the skills.
- If |Δ| < 0.15 but the validator catches all seeded defects with FPR 0: adopt validator + layer gates + AC-table only (drop two-grain expansion from the skills, keep it documented as an option).
- If spine < current on ac_pass or ext_tests regresses: revert the skill edits, keep the validator as a lint-only tool if FPR 0, write up why.

## Arms (all `claude -p --model sonnet`, seat-metered, subscription quota)
- current#skills: plan-gen loads `evals/pg/skills/plan-v1.md`; exec loads `evals/pg/skills/exec-v1.md`.
- spine#skills: plan-gen loads `evals/pg/skills/plan-v2.md`; exec loads `evals/pg/skills/exec-v2.md`.
- no-stack: no guide files staged; same fixtures, same grader.

## Comparison
stack: loaded → no-stack arm included (above). Paired per spec id across arms; report exact per-spec numbers.

## Scoring
judge: none — all graders are deterministic scripts (unittest audit suites + exit codes). No model judge, no kappa requirement.

## Blinding
Fixture roots are project-shaped (`notes-api/`, `metricsd/`, `jobsd/`); unit dirs are `u1`, `u2`, …. Arm skill files are staged into each unit repo as `docs/planning-guide.md` / `docs/execution-guide.md` — candidates never see a path with an arm, model, or eval word. The unit→arm mapping lives only in `evals/pg/runs/ledger.md`.

## Pilot
1 spec (kvlog) × 3 arms; uncounted; units drawn in seed order: u1=current(v1), u2=spine(v2), u3=no-stack. Every unit run is ledgered. Stop: any harness failure (runner crash, audit miscount) → fix harness, re-run pilot; a second harness failure → end run, report; model quota/rate-limit error → end run, report.

## Cost
paid: 0 (seat-metered on the existing subscription; no provider billing). meter: claude subscription quota — ~6 pilot + ~18 counted runs of bounded length. ledger: evals/pg/runs/ledger.md.

## Stop rules
- Any pilot harness failure → fix and re-pilot once; a second failure ends the run.
- Any model quota/rate-limit error → end the run, report state.
- claude auth expiry (the session warned: sign-in can lapse any time until 2026-12-13) → renew via `claude auth login` before the pilot; a mid-run auth lapse ends the run, report state.
- Owner declines the counted-run approval ask → run ends at pilot; results recorded as shelved with what would reopen it.

## Held-out exposure
No held-out sets. Fixtures are synthetic, generated by mk-specs.sh, used by no other run. The audit script never executes plan-sourced commands — it runs only its own preregistered unittest files (a hostile plan cannot grade itself). The grader runs git only to copy/inspect the fixture; it treats the executed repo's git config as data, never code.

## Diagnostics
- The audit's zero-case is planted: mk-specs Step 3 shows `AC_PASS 0/6` against each unimplemented seed, so a zero in that column is verified, not silent.
- `blocked` (BLOCKED.md present) and `checkbox_done_ratio` are counted from run artifacts directly; a 0 in either is reported as counted-zero with its source file named.
```

- [ ] **Step 2: prereg-check.sh**

Create `evals/pg/prereg-check.sh`:

```bash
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
```

- [ ] **Step 3: Verify and commit**

Run: `bash evals/pg/prereg-check.sh` — expected `PREREG: ok`.

```bash
git add evals/pg/PREREG.md evals/pg/prereg-check.sh && git commit -m "evals/pg: preregistration frozen before first pilot call"
```

### Task 8: zero-cost dry run

**Files:**
- Create: `evals/pg/dry-run.sh`


- [ ] **Step 1: dry-run.sh — harness check with a PATH-shim stub agent**

```bash
#!/usr/bin/env bash
# Zero-cost end-to-end harness check. A PATH shim replaces `claude` with a
# stub (no model calls): plan runs emit a canned v2-shaped plan, exec runs
# mark the repo executed. Exercises: fixture generation, run-plan plumbing,
# the validator on a real plan file, run-exec plumbing, audit counting.
set -uo pipefail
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
```

- [ ] **Step 2: Run it**

Run: `bash evals/pg/dry-run.sh` — expected final line `DRY_RUN_RESULT: pass`, and the validator line `plan-graph: PASS (1 tasks, 1 layers, 1 criteria covered)` mid-output. No model calls happen.

- [ ] **Step 3: Commit**

```bash
git add evals/pg/dry-run.sh && git commit -m "evals/pg: zero-cost dry run of the harness"
```

### Task 9: pilot (1 spec × 3 arms) + approval ask — ⛔ owner gate

**Files:**
- Create: `evals/pg/runs/ledger.md` (inside gitignored `runs/`)


- [ ] **Step 0: Renew claude auth (F2)** — run `claude auth login` before any pilot call (the session warned the sign-in can lapse any time until 2026-13; the eval is seat-metered on that auth). If renewal is refused, stop here and report — the eval's $0 assumption rides on this auth.

- [ ] **Step 1: Run the three pilot units in preregistered order**

```bash
cd evals/pg && mkdir -p runs/pilot
skills_plan=(skills/plan-v1.md skills/plan-v2.md -)
skills_exec=(skills/exec-v1.md skills/exec-v2.md -)
for i in 1 2 3; do
  u="runs/pilot/u$i"; mkdir -p "$u"
  bash run-plan.sh "$u" fixtures/notes-api "${skills_plan[$((i-1))]}" "$PWD/$u/plan.md" | tee "$u/plan-run.txt"
  bash run-exec.sh "$u" "${skills_exec[$((i-1))]}" specs/kvlog | tee -a "$u/exec-run.txt" || true
done
printf 'u1 -> arm current (plan-v1/exec-v1)\nu2 -> arm spine (plan-v2/exec-v2)\nu3 -> arm no-stack\n' >> runs/ledger.md
```

- [ ] **Step 2: Validator efficacy probe (zero cost)**

From the three pilot plans, take the two v2 plans clean; hand-plant two defect variants (one with a `deps:` cycle, one with a covers id absent from the criteria table) plus one later-layer-dep variant. Run `scripts/validate-plan-graph` on all five; record TPR (expect 3/3 caught) and FPR on the clean plans (expect 0). Also record per unit: `BLOCKED.md` present, plan checkbox ratio, audit line.

- [ ] **Step 3: Pilot report + approval ask (STOP for owner)**

Write `runs/pilot/pilot-report.md` (units, audit outputs, TPR/FPR, anomalies, any harness fixes made) and present the owner the ask: pilot per-bar results, the projected counted-run shape (2 more specs × 3 arms, seat-metered, bounded turns), and the preregistered decisions. **Do not start Task 10 without an explicit owner yes.**

### Task 10: counted run + results (only after owner approval)


- [ ] **Step 1: Run the remaining units** — metricsd and jobsd × 3 arms under `runs/counted/`, same commands as Task 9 Step 1 with the per-spec fixture and audit dir; ledger updated per unit.
- [ ] **Step 2: Aggregate** — per arm: mean ac_pass across the 3 specs, ext_tests tally, blocked tally; per spec: exact arm-vs-arm numbers. Validator TPR/FPR confirmed on all counted v2 plans.
- [ ] **Step 3: Write `evals/pg/results.md`** — takeaways first ("We learned X. Do Y."), the arm table with exact numbers, per-spec rows, the decision the run settled, ledger costs. Commit.

### Task 11: fold decision


- [ ] **Step 1: Execute the PREREG decision** that matches the results (adopt / adopt-subset / revert), editing the branch accordingly.
- [ ] **Step 2: Full suite** — `./tests/run.sh` green; `./scripts/lint-skills.sh` clean.
- [ ] **Step 3: Report to owner** — results takeaways + branch state; PR/merge only on owner's yes, after `/qa-full` per the standing rule.

## Test Plan & Verification

**Coverage target:** every validator failure mode has a named bats test (15 failure modes + 1 pass case); every skill edit is pinned by a grep assertion; the eval harness dry-runs end-to-end at zero cost before any model call; every audit test is shown to fail against its seed.

**Critical paths (must pass before ship):**
- plan→execute→grade round trip on the stub agent → `bash evals/pg/dry-run.sh` prints `DRY_RUN_RESULT: pass`
- validator dogfood on this very plan → `plan-graph: PASS (11 tasks, 6 layers, 11 criteria covered)`

**Edge cases & error paths:**
- plan with no block / unterminated / duplicate block → validator FAIL with named reason (bats)
- cycle, self-dep, undeclared dep, later-layer dep → FAIL (bats)
- covers id absent from criteria table; criterion never covered → FAIL (bats)
- layer without / with duplicate GATE-EXIT; TASK before LAYER → FAIL (bats)
- block TASK id with no `### Task N:` heading; heading with no TASK line → FAIL (bats) — the block and the headings are one list, never two (F3)

**Regression guards:**
- existing bats suite stays green after all edits → `./tests/run.sh` (AC10)
- v1 snapshots byte-identical to pre-change `main` files → `git diff main -- skills/write-plan/SKILL.md` only shows Task 3's edits

**Verification commands:**
- Unit: `bats tests/plan-graph.bats` — expected: all pass
- Suite: `./tests/run.sh` — expected: all pass
- Fixtures: `bash evals/pg/mk-specs.sh && bash evals/pg/audit.sh evals/pg/specs/kvlog evals/pg/fixtures/notes-api` — expected: `AC_PASS 0/6`, `EXT_TESTS pass`, exit 1
- Harness: `bash evals/pg/dry-run.sh` — expected: `DRY_RUN_RESULT: pass`
- Prereg: `bash evals/pg/prereg-check.sh` — expected: `PREREG: ok`

**Acceptance criteria (from spec):** ids are the graph's `covers` vocabulary:

| id | criterion (pass/fail) | covering task(s) | test | command |
|----|----------------------|------------------|------|---------|
| AC0 | Worktree exists on feat/plan-graph-spine; v1 snapshots committed | Task 1 | — | `git worktree list` |
| AC1 | Validator passes a valid block and fails each of the 15 seeded failure modes with a named reason | Task 2 | tests/plan-graph.bats | `bats tests/plan-graph.bats` |
| AC2 | write-plan contains graph section, two-grain mode + expansion contract, AC table, single-source rule, self-review step 7 | Task 3 | grep asserts in Task 3 | `grep -q 'Dependency Graph (machine-readable)' skills/write-plan/SKILL.md` |
| AC3 | executing-plans enforces validator, layer gates, expansion, stop-on-gate, AC-walk report | Task 4 | grep asserts in Task 4 | `grep -q 'GATE-EXIT' skills/executing-plans/SKILL.md` |
| AC4 | SDD enforces pre-flight validation, layer gates, brief expansion, blast radius; code-reviewer walks AC table | Task 5 | grep asserts in Task 5 | `grep -q 'GATE-EXIT' skills/subagent-driven-development/SKILL.md` |
| AC5 | Kit dry-runs end-to-end at zero cost; audit discriminates seed vs correct impl | Tasks 6, 8 | dry-run.sh + audit seed check | `bash evals/pg/dry-run.sh` |
| AC6 | PREREG contains all required frozen sections | Task 7 | prereg-check.sh | `bash evals/pg/prereg-check.sh` |
| AC7 | Pilot ran kvlog × 3 arms seat-metered; report written; approval ask presented; no counted spend before yes | Task 9 | pilot-report.md | `test -f evals/pg/runs/pilot/pilot-report.md` |
| AC8 | Counted run produces results.md: takeaways, arm table, per-spec rows, settled decision | Task 10 | results.md | `test -f evals/pg/results.md` |
| AC9 | PREREG decision executed; branch state matches it | Task 11 | — | `git diff main --stat -- skills/` matches decision |
| AC10 | No regression: full existing suite green after all edits | Task 11 | tests/run.sh | `./tests/run.sh` |

## Remember
- Exact file paths always; complete code in every step; exact commands with expected output.
- The eval's thresholds were frozen in Task 7 before any model call; nothing in Tasks 9–11 may move them.
- The owner gate in Task 9 is load-bearing: no counted run without an explicit yes.

---

## Eng review — 2026-12-11 (/plan-eng-review, target: this plan)

### Reality rows (phase eng, --scope dependency)

| row | verdict | evidence |
|---|---|---|
| premise-table | pass, unverified=1 | P1 the three skills are symlinks into this repo — receipt: `ls -la ~/.zcode/skills/write-plan` → `/Users/danilosapad/Sites/superskills/skills/write-plan/SKILL.md` (session 2026-12-11); P2 macOS bash 3.2.57, no assoc arrays — receipt: `/bin/bash --version`; P3 claude 2.1.346 accepts `-p --model sonnet --permission-mode bypassPermissions --append-system-prompt --max-turns` — receipt: `claude --help` + bounded parse probe (exit 0); P4 bats 1.12.0, python3, `tests/run.sh`, `scripts/lint-skills.sh` present — receipt: `command -v`/`ls`; P5 two-grain threshold 8 [estimated: plan L544]; P6 seat-metered `$0` incremental [estimated, unverified] |
| already-done | pass | `git log origin/main --since=2026-12-10 -- skills/write-plan skills/executing-plans skills/subagent-driven-development scripts/validate-plan-graph`: no hits (session) |
| surface-check | pass, 1 note | every CLI named by the plan verified present; `--max-turns` absent from `--help` but parses (probe exit 0); note: claude printed an auth-expiry warning ("can end at any time … until 2026-12-13") — renew auth before Task 9 |
| binding-decisions | pass | `gstack-decision-search --scope branch --recent 50`: one prior branch decision (ticket-board mutex, 2026-12-07) — unrelated, no conflict; plan carries Global Constraints, no overruled default reintroduced |
| numbers | pass | "13 failure modes + 1 pass case" re-counted from Task 2 Step 1: 14 `@test` blocks [measured: plan text]; 16 proposed changed/new files re-counted [measured: File Structure]; threshold 8 [estimated]; $0 seat-metered [estimated] |
| deferred-asks | pass | no linked issue |
| pr-count | pass | no `.gstack/ship-policy.json` → default one PR; plan is one branch, one PR |
| prior-art (dependency) | finding F1 | `skills/subagent-driven-development/SKILL.md` + `skills/executing-plans/SKILL.md` carry `metadata.upstream: https://github.com/obra/superpowers`; Tasks 4–5 deepen local divergence; `scripts/check-upstream-drift.sh` covers shannon/clearwing only — no skill-level drift tooling |
| contract-assumptions (dependency) | finding F1 (same root) | a future manual re-vendor of superpowers would overwrite the plan-graph edits; the divergence rationale must be recorded in-file at fold (Task 11) |
| dependency-fallback (dependency) | pass | single PR, no stacked predecessor; ships whole |
| obligation-tiers (dependency) | pass | PREREG decisions tier the outcome (adopt / adopt-subset / revert) |

REALITY: premise-table pass P1–P6 receipts in table, unverified=1 (P6) docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1440-1440
REALITY: already-done pass no main hits since plan date docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1441-1441
REALITY: surface-check pass all CLIs verified; auth-renew note docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1442-1442
REALITY: binding-decisions pass one unrelated branch decision docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1443-1443
REALITY: numbers pass 14 bats blocks, 16 files re-counted docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1444-1444
REALITY: deferred-asks pass no linked issue docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1445-1445
REALITY: pr-count pass default one PR docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1446-1446
REALITY: prior-art finding F1 vendored-skill divergence unrecorded skills/subagent-driven-development/SKILL.md:5-6
REALITY: contract-assumptions finding F1 re-vendor would overwrite edits skills/executing-plans/SKILL.md:5-6
REALITY: dependency-fallback pass single PR ships whole docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1446-1446
REALITY: obligation-tiers pass PREREG decision tiers docs/superpowers/plans/2026-12-11-plan-graph-spine.md:1198-1198

## Scope Challenge result

- Complexity gate tripped (16 files ≥ 8). D1 asked (structure), unanswered; **applied recommendation-default: A) Original arrangement** — validator ships at `scripts/validate-plan-graph` + `tests/plan-graph.bats` from Task 2; kit stays under `evals/pg/`. Two-way, reversible; recorded below.
- D2 asked (defer two-grain expansion?), unanswered; **applied recommendation-default: keep two-grain in round 1** — the preregistered eval is the calibrated instrument for it, and the PREREG decisions gate adoption either way.
- feature answers: D1=A, D2=keep; structure: A (original arrangement); accepted scope: full 16-file plan unchanged; pending remedies: F1, F2, F3 (resolved below).
- **MODE: scope accepted as-is → FULL_REVIEW.**

## Decision ledger

### D1: File arrangement of the plan-graph validator
Finding: Scope Challenge B complexity gate (16 files ≥ 8); reviewer /plan-eng-review
Plan baseline: original proposal — validator in repo core, kit under evals/pg/
Runtime evidence: repo invariant "shipped tooling unit-tested in tests/*.bats" (repo AGENTS.md); skills reference the validator by path in Tasks 4–5
Comparison grid: A) original — paths stable, invariant holds, 16 files pre-verdict; B) kit-contained — repo core untouched pre-verdict, but skill paths move/vanish at fold, three skills edit twice, tests move post-eval
State: approved (recommendation-default; question surfaced via AskUserQuestion, unanswered)
Actual answer: A) Original arrangement (recommended)
Accepted scope: validator + tests land in repo core from Task 2
History: asked 2026-12-11; no reply; harness guidance said continue on best judgment; two-way choice.

### D2: Defer two-grain expansion to a second eval round?
Finding: Scope Challenge A minimum-changes check; reviewer /plan-eng-review
Plan baseline: two-grain mode in round 1 (Tasks 3–5)
Runtime evidence: write-plan's current wording is itself eval-calibrated (commits da75441, 6cccf74 — contrastive-example A/B + wording re-check); the eval is the calibrated instrument
State: approved (recommendation-default; question surfaced, unanswered)
Actual answer: keep two-grain in round 1
Accepted scope: none (no change)
History: asked 2026-12-11; no reply.

### F1: Vendored-skill divergence unrecorded
Finding: F1 [INFORMATIONAL] (confidence: 9/10) skills/subagent-driven-development/SKILL.md:4-5, skills/executing-plans/SKILL.md:4-5 — `metadata.upstream: obra/superpowers`; Tasks 4–5 deepen divergence; no skill-level drift tooling (check-upstream-drift.sh covers shannon/clearwing only)
Plan baseline: no divergence note
Runtime evidence: grep metadata: → line 4 both files (session)
State: approved
Actual answer: remedy applied — Global Constraint 9 added; Task 11 fold records the rationale in-file
Accepted scope: one constraint line + fold-task duty
History: —

### F2: claude auth expiry window threatens the seat-metered eval
Finding: F2 [INFORMATIONAL] (confidence: 9/10) session probe output — "this sign-in can end at any time from now until 2026-12-13"
Plan baseline: PREREG stop rules covered quota/rate-limit only
Runtime evidence: bounded parse probe exit 0 with the warning text (session)
State: approved
Actual answer: remedy applied — PREREG stop rule added; Task 9 Step 0 renews auth before any pilot call
Accepted scope: as stated
History: —

### F3: Block↔heading hand-synced list (validator blind spot) + F5: Graph line duplication
Finding: F3 [CRITICAL] (confidence: 9/10) plan Task 2 — block TASK ids and `### Task N:` headings are one list in two places; validator did not cross-check, so drift passed validation (red flag 8). F5 [INFORMATIONAL] (confidence: 9/10) plan Task 3 — the per-task **Graph:** line duplicated block fields: a second hand-synced list.
Plan baseline: validator checked block-internal consistency only; template carried a Graph line
Runtime evidence: awk END had no head[] check pre-amendment; dogfood plan carried 11 Graph lines
State: approved
Actual answer: remedies applied — validator collects `### Task N:` ids and requires set equality with TASK ids (+2 bats cases → 15 failure modes + 1 pass); per-task Graph lines removed everywhere (dogfood included); single-source rule added (consumers grep the block by id); skill texts reworded to grep-by-id
Accepted scope: as stated
History: —

## Review sections — findings and dispositions

### 1. Architecture review

Findings:
- [CRITICAL] (confidence: 9/10) plan Task 2 (pre-amendment) — hand-synced list: block TASK ids vs `### Task N:` headings; drift passed validation. → RESOLVED (F3 remedy, validator + tests).
- [INFORMATIONAL] (confidence: 9/10) plan Task 3 (pre-amendment) — per-task Graph line duplicated block fields. → RESOLVED (F5 remedy, single-source rule).

Design-twice record (new boundary: the plan-graph grammar):
- **Shape 1 (chosen):** one fenced `plan-graph` block per plan; grammar owned by one validator (`scripts/validate-plan-graph`); skills consume `rc` + named FAIL lines only.
- **Shape 2 (considered):** per-task YAML frontmatter (current practice per research). Rejected: scatters parse sites across every consumer (shallow interface — each skill re-parses), and cross-task checks (cycles, later-layer deps) need a whole-graph view the frontmatter shape doesn't give.
- Depth argument: shape 1 hides the entire grammar behind `rc 0/1 + FAIL lines`; shape 2 leaks the grammar into every consumer. [Layer 2 confirmation: verifier-first planning + deterministic validator is the researched pattern; fenced blocks are the pragmatic carrier for per-task metadata in markdown]

Red-flag screen: flag 8 (hand-synced list) fired twice — both resolved above. Flag 2 (information leakage): verify commands live in the block AND in step detail — accepted leakage with rationale: the block's `verify` is the gate/summary the executors check, the steps are the how; the validator never executes them. No other flags.

Boundary diagram (planner → validator → executors):

```
write-plan ──emits──> plan.md { prose tasks + plan-graph block }
                          │
                          ├── scripts/validate-plan-graph  (single grammar seam: rc 0/1 + FAIL lines)
                          │        ▲ pre-flight              ▲ self-review step 7
                          │        │                          │
              executing-plans / SDD ── grep "TASK <id>" ────┘
                          │
                 layer GATE-EXIT commands (run between layers)
                          │
              final review walks the AC table (covers rows)
```

Distribution: in-repo scripts; no new publish path; one PR. Failure modes: validator FAILs are loud (named reasons, rc 1); red layer gates stop execution with output; audit miscount would show as `AC_PASS 0/N` in output (visible, not silent). No silent-critical failure path.

NOT in scope (deferred, with reasons): parallel dispatch scheduling from the graph (YAGNI — sequential dispatch is SDD's current contract); mermaid/graph rendering (no consumer); JSON/YAML graph export (the block IS the machine format); skill-level upstream-drift tooling (F1 notes the gap; a drift tool is a separate change).

What already exists: SDD's `task-brief` extracts task text (reused as-is; the spine adds validation, not extraction); no prior plan validator existed (checked scripts/, SDD scripts). Reuse ladder satisfied: stdlib awk, no new dependency.

### 2. Code quality review

No issues found. (POSIX awk single pass — no bash-4 dependency on macOS 3.2; named FAIL lines; no new dependencies; no extraction candidates — the validator is the only grammar owner.)

### 3. Test review

Framework detected: bats 1.12.0 (`tests/*.bats`, `./tests/run.sh`) for shell; python3 stdlib unittest for fixtures/graders.

Coverage diagram:

```
CODE PATHS                                                      USER FLOWS
[+] scripts/validate-plan-graph                                 [+] plan author (write-plan self-review step 7)
  ├── block extraction (missing/dup/unterminated)                 ├── [★★★ PLANNED] validator PASS gates filing — Task 2 step 4
  │     ├── [★★★ TESTED-PLAN] 3 named FAIL modes (bats)           └── [GAP→covered] stale block caught by step 7 re-run
  ├── TASK parse (id, grain, verify, covers, deps)              [+] executor (executing-plans / SDD)
  │     ├── [★★★ TESTED-PLAN] bad id/grain/verify/dep (bats)      ├── [★★★ PLANNED] pre-flight validator gate — Tasks 4/5
  │     └── [★★★ TESTED-PLAN] covers↔criteria both directions     ├── [★★★ PLANNED] red GATE-EXIT stops layer — Task 4 step 2
  ├── heading sync (F3)                                           └── [★★★ PLANNED] capability expansion — Tasks 4/5
  │     ├── [★★★ TESTED-PLAN] missing heading (bats)            [+] eval harness
  │     └── [★★★ TESTED-PLAN] orphan heading (bats)               ├── [★★★ PLANNED] dry-run stub round trip — Task 8
  ├── layer gates (missing/duplicate GATE-EXIT)                   └── [★★★ PLANNED] audit seed-discrimination — Task 6 step 3
  │     └── [★★★ TESTED-PLAN] 2 named FAIL modes (bats)         [→EVAL] the A/B eval IS the LLM-eval for this
  ├── cycle/self/later-layer dep                                   AI-behavior change — preregistered, deterministic graders
  │     └── [★★★ TESTED-PLAN] 3 named FAIL modes (bats)
  └── PASS line (id counts)
        └── [★★★ TESTED-PLAN] valid two-layer block (bats)

COVERAGE: 16/16 planned validator paths carry named bats cases | USER FLOWS: 3/3 planned | QUALITY: ★★★:16 (planned TDD, red-first)
GAPS: 0 remaining (2 added via F3) | [→EVAL] preregistered eval covers the prompt-behavior layer bats cannot
```

Value cards (new tests added by F3):
- `Value: protects=block TASK ids stay in sync with task headings; fails_when=a plan edits headings or block ids independently and drift passes validation; why_new=no existing check cross-referenced them; seam=none; no_claim=none beyond protects`
- `Value: protects=orphan headings are caught (task list matches block); fails_when=a task is deleted from the block but its heading remains; why_new=same blind spot; seam=none; no_claim=none beyond protects`

LLM/eval scope: this plan changes AI-behavior (three skill bodies + new plan format) → the preregistered A/B eval (Tasks 6–10) is the required eval; baseline = current skills, threshold frozen pre-pilot. Suites to compare: the kit's deterministic audit suites; no model judge (objective graders).

Tests to retire: none. Tests made obsolete: none.

Test Plan Artifact: see `$GSTACK_STATE_ROOT/projects/ariadoss-superskills/danilosapad-design-pack-gaps-eng-review-test-plan-20261211-*.md` (written below at the discovery path).

### 4. Performance review

No issues found. Validator: single pass over a KB-scale plan file — negligible. Runners bounded by `--max-turns` and fixture size (largest fixture test: 10,008 appends in kvlog AC6 — bounded, stdlib). Audit suites run under a second each. No loops over unbounded input, no whole-repo loads.

## Worktree parallelization strategy

| Step | Modules touched | Depends on |
|------|----------------|------------|
| Task 2 (validator+tests) | scripts/, tests/ | Task 1 (worktree) |
| Tasks 3/4/5 (skill edits) | skills/write-plan, skills/executing-plans, skills/subagent-driven-development | Task 2 |
| Tasks 6–8 (kit+prereg+dry-run) | evals/pg/ | Tasks 2–5 |
| Tasks 9–11 (pilot→counted→fold) | evals/pg/runs, evals/pg/results.md | Tasks 6–8 |

Lanes: after Task 2, Tasks 3/4/5 touch disjoint files → **Lane A: Task 3 · Lane B: Task 4 · Lane C: Task 5** in parallel; merge, then Tasks 6–8 sequential (shared kit state), then 9–11 sequential (owner gates). Conflict flags: none (disjoint paths); the fold task (11) touches whatever the decision names.

## Implementation Tasks
Synthesized from this review's findings. Each task derives from a specific finding above.

- No new tasks from Sections 1–4: all three findings (F1, F2, F3+F5) were folded directly into the plan as amendments during this review — the plan text is the record. No JSONL artifact (zero rows).

## Unresolved decisions
- None in this review. D1/D2 were surfaced to the owner and completed by recommendation-default (recorded in the ledger, both two-way and reversible; re-openable by saying the word).

## Suppressed findings
- None (no finding scored 3–4).

## Completion summary
- Step 0: Scope Challenge — scope accepted as-is (D1: Original arrangement; D2: two-grain kept — both recommendation-default, re-openable)
- Reality rows: 11/11 applicable rows emitted (`PLAN_REALITY: complete`), 1 unverified premise (P6 seat-metered cost)
- Architecture Review: 2 issues found — both resolved as plan amendments (F3 heading-sync, F5 single-source rule)
- Code Quality Review: 0 issues found
- Test Review: diagram produced, 0 remaining gaps (2 validator tests added via F3 → 15 failure modes + 1 pass)
- Performance Review: 0 issues found
- NOT in scope: written
- What already exists: written
- TODOS.md updates: 0 items proposed to user
- Failure modes: 0 critical gaps flagged
- Unresolved decisions: 0 in this review (D1/D2 decided by recommendation-default and recorded in the ledger; say the word to re-open either)
- Outside voice: recorded provider codex, unavailable (harness guard `under_current_harness`; native `Plan` fallback type not offered on this host) — non-blocking
- Parallelization: 3 lanes (Tasks 3/4/5), 3 parallel / rest sequential
- Lake Score: N/A (Y=0 — no Completeness-scored briefs)

Approval readiness: PASS — D1, D2, F1, F2, F3+F5 each cite their ledger record above; no pending remedy remains.

## GSTACK REVIEW REPORT

| Review | Trigger | Why | Runs | Status | Findings |
|--------|---------|-----|------|--------|----------|
| CEO Review | `/plan-ceo-review` | Scope & strategy | 0 | — | — |
| Outside Review | codex-plan-review (auto via /plan-eng-review) | Independent 2nd opinion | 3 | unavailable | no completed review: harness guard + no native `Plan` fallback (this run); 2 prior unavailable |
| Eng Review | `/plan-eng-review` | Architecture & tests (required) | 3 | issues_open | this run: 2 issues, 0 critical gaps — both resolved as plan amendments (F3 heading-sync validator check, F5 single-source rule); priors: 8 (2026-12-06), 3 (2026-12-07), different plans |
| Design Review | `/plan-design-review` | UI/UX gaps | 0 | — | — |
| DX Review | `/plan-devex-review` | Developer experience gaps | 0 | — | — |

- **OUTSIDE COVERAGE:** provider codex, phase plan-review, state unavailable — harness guard reported `under_current_harness` and the native fallback requires a `Plan` subagent type this host does not offer; no findings attributed.
- **VERDICT:** ENG REVIEW: issues_open (2 findings, both resolved in-plan; counted as mapped work) — eng review required before merge per the standing QA gate; the plan itself is ready to implement.

NO UNRESOLVED DECISIONS
