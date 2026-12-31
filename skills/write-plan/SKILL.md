---
name: write-plan
description: Use when you have a spec or requirements for a multi-step task, before touching code. Produces an engineering plan complete with TDD tasks, DRY/SOLID/YAGNI principles, a required Test Plan & Verification section, and a coverage target — then auto-runs /plan-eng-review as an independent double-check before execution.
---

# Writing Plans

## Overview

Write comprehensive implementation plans assuming the engineer has zero context for our codebase and questionable taste. Document everything they need to know: which files to touch for each task, code, testing, docs they might need to check, how to test it. Give them the whole plan as bite-sized tasks. DRY. SOLID. YAGNI. TDD. Frequent commits. Every plan ends with a required **Test Plan & Verification** section and a coverage target, then gets an automatic second-pass engineering review (`/plan-eng-review`) before any code is written.

Assume they are a skilled developer, but know almost nothing about our toolset or problem domain. Assume they don't know good test design very well.

**Announce at start:** "I'm using the writing-plans skill to create the implementation plan."

**Context:** This should be run in a dedicated worktree (created by brainstorming skill).

**Save plans to:** `docs/superpowers/plans/YYYY-MM-DD-<feature-name>.md`
- (User preferences for plan location override this default)

## Requirements Intake

Rate the incoming requirements first: can the goal be stated in one sentence, and does the request name at least one **checkable** success criterion?

- **Both hold** → the spec is plan-worthy; continue below.
- **Either fails** → the spec is too vague to plan from. Offer `/deep-interview` once, in one line ("the requirements are fuzzy on X — want an interview to sharpen them, or should I plan on stated assumptions?"). If the user declines — or no interactive user is available (a one-shot request that expects the plan in the reply, a scheduled run) — **proceed, never stall**, and record every guess in the plan's **Assumptions** line (header below): statement, basis, reversible or not. A plan built on unrecorded guesses is a plan nobody can audit.

For a one-shot request that asks for the plan in the reply, repeat those
recorded guesses in a clearly labeled **Assumptions:** section of the final
reply, with each statement's basis and whether it is reversible.

## Scope Check

If the spec covers multiple independent subsystems, it should have been broken into sub-project specs during brainstorming. If it wasn't, suggest breaking this into separate plans — one per subsystem. Each plan should produce working, testable software on its own.

If the spec is a **user-facing feature**, scope the plan as a **vertical slice**: one branch containing every layer the feature needs to work — UI, API, business logic, data, and tests — independently shippable and safely reversible (full definition in `DEVELOPER_WORKFLOW.md` in the superskills install). If it's a **bugfix, refactor, or single-layer change**, scope only the layers it actually touches — do not add layers to make the slice look complete; that's a YAGNI violation.

## File Structure

Before defining tasks, map out which files will be created or modified and what each one is responsible for. This is where decomposition decisions get locked in.

- Design units with clear boundaries and well-defined interfaces. Each file should have one clear responsibility.
- You reason best about code you can hold in context at once, and your edits are more reliable when files are focused. Prefer smaller, focused files over large ones that do too much.
- Files that change together should live together. Split by responsibility, not by technical layer.
- In existing codebases, follow established patterns. If the codebase uses large files, don't unilaterally restructure - but if a file you're modifying has grown unwieldy, including a split in the plan is reasonable.

This structure informs the task decomposition. Each task should produce self-contained changes that make sense independently.

## Dependency Graph (machine-readable)

After the File Structure and before the first task, emit one `plan-graph` fenced block. It is the plan's checkable spine: `/plan-eng-review` reads it, the executing skills validate it before Task 1 and enforce its layer gates, and the ship-time audit walks its `covers` links. `scripts/validate-plan-graph <plan>` is the grammar's referee — a plan whose block fails it is not done.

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

## Design Principles (call these out explicitly in the plan)

> This skill operationalizes the superskills quality standard (TDD, DRY, SOLID,
> YAGNI) at plan time; `/qa-full` enforces it at ship time. The principles are
> defined inline in the sections below — work from those. The canonical written
> copy is `ENGINEERING_STANDARDS.md` in the superskills install (not in the
> project you're planning for), so you don't need to fetch it.

The plan must *show* it respects these — not as a checkbox, but by naming where each applies in the File Structure and tasks:

- **DRY** — before adding code, name the existing helper/module to reuse (Grep for it). If two tasks introduce similar logic, factor the shared piece into its own earlier task. Flag any duplication you knowingly accept and why.
- **SOLID** — each unit has one reason to change (SRP); depend on interfaces/abstractions, not concretions (DIP); keep interfaces narrow (ISP); extend via new code rather than editing stable cores (OCP). For each new unit in the File Structure, note its single responsibility and the seam (interface/boundary) it exposes.
- **YAGNI** — build only what the spec requires. No speculative extensibility, no "might need it later" hooks.

If satisfying these requires restructuring existing code, scope that restructure as its own task — don't smuggle it into a feature task.

## Security & threat model (when the feature crosses a trust boundary)

Threat modeling is a **design-time** activity — it must shape the plan, not be discovered at the ship gate. If this feature does any of the following, run `/cso` (OWASP Top 10 + STRIDE) on the design *before* writing tasks, and fold the result in:

- handles authentication, authorization, sessions, or tokens
- accepts untrusted input (user input, uploads, webhooks, external APIs)
- reads/writes sensitive or regulated data (PII, payments, credentials, health)
- adds a new public endpoint, a new external integration, or deserialization
- changes a trust boundary (new service-to-service call, new cross-tenant path)

What to fold into the plan:
- **Design tasks** for each material threat — input validation, authz checks at the boundary, rate limiting, output encoding, least-privilege, secrets handling. Name them as their own tasks (don't bury them inside feature tasks).
- **Test Plan entries** — abuse/negative cases per threat (e.g. "rejects forged JWT", "blocks IDOR on `/orders/:id`"), so `/qa-full`'s `/defense` step has something concrete to verify against.

If the feature crosses **no** trust boundary, state that in one line and skip — don't manufacture security tasks (YAGNI applies here too).

## Bite-Sized Task Granularity

**Each step is one action (2-5 minutes):**
- "Write the failing test" - step
- "Run it to make sure it fails" - step
- "Implement the minimal code to make the test pass" - step
- "Run the tests and make sure they pass" - step
- "Commit" - step

## Plan Quality Examples

High-quality task lists — every task names its artifact and its completion
signal (these one-liners are the task list; inside each task, the Task
Structure rules below still apply — failing-test-first steps, exact files,
code, and commands):

1. Add `/exports/<model>` route returning `StreamingHttpResponse`
2. Serialize chosen columns via `values_list(*cols).iterator()`
3. Stream 500-row pages; write the CSV header before the first page
4. Cap exported rows at 500k; test truncation at the cap
5. Test: 3-column export of 1,200 rows streams all rows plus header

1. Write failing test: `parse_duration("90s")` → `90_000`
2. Implement unit tokenizer for `s`/`m`/`h` suffixes
3. Handle `m:ss` and `h:mm:ss` behind the same entrypoint
4. Fuzz round-trip: `format(parse(x))` stable for 10k samples
5. Replace the three ad-hoc parsers with the new helper

1. Add `POST /api/tokens` issuing scoped, 24h refresh tokens
2. Reject unsigned requests with 401 plus a machine-readable error code
3. Rotate the refresh token on use; invalidate the old one atomically
4. Test concurrent refresh: one winner, the loser gets 401
5. Load-test 1k concurrent refreshes against the rotation lock

Filler to avoid — no artifact, no completion signal, no reader can tell
done from not-done:

1. Create export feature
2. Add CSV generation
3. Convert to output

1. Add duration parsing
2. Save the result
3. Make parsing robust

1. Build token endpoint
2. Run quick sanity check
3. Summarize usage instructions

## Plan Document Header

**Every plan MUST start with this header:**

```markdown
# [Feature Name] Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use subagent-driven-development (recommended) or executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** [One sentence describing what this builds]

**Architecture:** [2-3 sentences about approach]

**Tech Stack:** [Key technologies/libraries]

**Assumptions:** [Every guess the spec forced on you: statement — basis — reversible or not. "None: the spec was complete" when it didn't]

---
```

## Task Structure

````markdown
### Task N: [Component Name]

**Files:**
- Create: `exact/path/to/file.py`
- Modify: `exact/path/to/existing.py:123-145`
- Test: `tests/exact/path/to/test.py`

- [ ] **Step 1: Write the failing test**

```python
def test_specific_behavior():
    result = function(input)
    assert result == expected
```

- [ ] **Step 2: Run test to verify it fails**

Run: `pytest tests/path/test.py::test_name -v`
Expected: FAIL with "function not defined"

- [ ] **Step 3: Write minimal implementation**

```python
def function(input):
    return expected
```

- [ ] **Step 4: Run test to verify it passes**

Run: `pytest tests/path/test.py::test_name -v`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add tests/path/test.py src/path/file.py
git commit -m "feat: add specific feature"
```

**Done when:**
- [ ] `pytest tests/path/test.py -v` → all pass
- [ ] [observable result a reviewer can check] → [expected]
````

Every task ends with a `Done when` block: one to three checks, each a runnable command or an observable result with its expected outcome. `/verify` runs these lines, and a check nobody can run does not belong there. The graph line's `verify:` is the one command among them that the executor runs to close the task, so `verify:` repeats one of the `Done when` commands; the other checks are what `/verify` grades on top.

**Graph metadata lives in the plan-graph block — not in the task sections.** The block's `TASK <id>` line is the only carrier of layer, deps, covers, grain and verify. Consumers grep it by id: `grep "^TASK 7 |" docs/superpowers/plans/<plan>.md`. The validator enforces id↔`### Task N:` heading sync, so id lookup is reliable; a per-task Graph line would be a second hand-synced list — never add one.

## No Placeholders

Every step must contain the actual content an engineer needs. These are **plan failures** — never write them:
- "TBD", "TODO", "implement later", "fill in details"
- "Add appropriate error handling" / "add validation" / "handle edge cases"
- "Write tests for the above" (without actual test code)
- "Similar to Task N" (repeat the code — the engineer may be reading tasks out of order)
- Steps that describe what to do without showing how (code blocks required for code steps)
- References to types, functions, or methods not defined in any task

## Test Plan & Verification (required section in every plan)

After the tasks, every plan **MUST** end with a `## Test Plan & Verification` section. A plan without it is incomplete. This is the rollup that `/qa-full` and `/verify` consume, and the artifact `/plan-eng-review` double-checks. The per-task TDD steps stay where they are; this section ties them to coverage, critical paths, and acceptance criteria.

```markdown
## Test Plan & Verification

**Coverage target:** [concrete, e.g. "≥90% lines on new modules; every new public function and error path has a test"]

**Critical paths (must pass before ship):**
- [end-to-end flow] → [how it's verified]

**Edge cases & error paths:**
- [input/state] → [expected handling] → [test that covers it]

**Regression guards:**
- [existing behavior that must not break] → [test protecting it]

**Verification commands:**
- Unit: `[exact command]` — expected: all pass
- Coverage: `[exact command]` — expected: ≥ target above
- E2E (if applicable): `[exact command]`

**Acceptance criteria (from spec):** one row per criterion — ids are the graph's `covers` vocabulary:

| id | criterion (pass/fail, no subjective language) | covering task(s) | test | command |
|----|-----------------------------------------------|------------------|------|---------|
| AC1 | Orders older than 30 days return HTTP 410 for all 4 roles | Task 3 | test_expired_410 | pytest tests/test_orders.py -k expired |
```

The coverage-target line is exactly what `/qa-full` Step 9 checks and `/verify` confirms — make it concrete, not "good coverage."

## Remember
- Exact file paths always
- Complete code in every step — if a step changes code, show the code
- Exact commands with expected output
- DRY, SOLID, YAGNI, TDD, frequent commits
- Every plan ends with a `## Test Plan & Verification` section and a coverage target

## Self-Review

After writing the complete plan, look at the spec with fresh eyes and check the plan against it. This is a checklist you run yourself — not a subagent dispatch.

**1. Spec coverage:** Skim each section/requirement in the spec. Can you point to a task that implements it? List any gaps.

**2. Placeholder scan:** Search your plan for red flags — any of the patterns from the "No Placeholders" section above. Fix them.

**3. Type consistency:** Do the types, method signatures, and property names you used in later tasks match what you defined in earlier tasks? A function called `clearLayers()` in Task 3 but `clearFullLayers()` in Task 7 is a bug.

**4. TDD & test-plan completeness:** Does every task that writes code have a failing-test-first step? Is the `## Test Plan & Verification` section present with a concrete coverage target, critical paths, edge cases, and exact verification commands? If any task ships code with no test, fix it. Does every task end with a `Done when` block whose checks a stranger could run?

**5. Principles check (DRY / SOLID / YAGNI):** For each new unit, can you name its single responsibility (SRP) and the existing helper it reuses (DRY)? Any duplicated logic across tasks, god-object, or speculative extensibility (YAGNI)? Fix or justify inline.

**6. Trust-boundary check:** Does the feature cross any trust boundary (auth, untrusted input, sensitive data, new endpoint/integration, deserialization)? If yes, did you run `/cso` and turn each material threat into a design task **and** a negative test? If it crosses none, is that stated? Fix gaps — a trust-boundary feature with no security tasks is an incomplete plan.

**7. Graph consistency:** Run `scripts/validate-plan-graph <saved plan>`. It must PASS. Check the FAIL lines it names (ids, deps, covers, gates) against the task headings and the criteria table, fix inline, and re-run until PASS. The block is the part other agents execute — a stale block is worse than none.

If you find issues, fix them inline. No need to re-review — just fix and move on. If you find a spec requirement with no task, add the task.

## Engineering Review (automatic second pass — do not skip)

Once the plan passes self-review, hand it to `/plan-eng-review` for an independent engineering double-check **before any code is written**. This is automatic — don't ask permission, just run it:

1. Invoke `/plan-eng-review` on the saved plan file. It locks in architecture and data flow, pressure-tests edge cases and **test coverage**, and writes a **Test Plan Artifact** that `/qa-full` consumes as primary test input.
2. It raises issues interactively (one at a time) with opinionated recommendations. Work through each and fold the resolutions back into the plan file — including any gaps it finds in the `## Test Plan & Verification` section or the DRY/SOLID structure.
3. Only after `/plan-eng-review` is satisfied do you offer the execution handoff below.

Full chain: **/write-plan (DRY · SOLID · YAGNI · TDD · Test Plan · coverage) → self-review → /plan-eng-review (double-check + Test Plan Artifact) → execution.**

## Execution Handoff

After saving the plan, offer execution choice:

**"Plan complete and saved to `docs/superpowers/plans/<filename>.md`. Two execution options:**

**1. Subagent-Driven (recommended)** - I dispatch a fresh subagent per task, review between tasks, fast iteration

**2. Inline Execution** - Execute tasks in this session using executing-plans, batch execution with checkpoints

**Which approach?"**

**If Subagent-Driven chosen:**
- **REQUIRED SUB-SKILL:** Use subagent-driven-development
- Fresh subagent per task + two-stage review

**If Inline Execution chosen:**
- **REQUIRED SUB-SKILL:** Use executing-plans
- Batch execution with checkpoints for review
