# Engineering Standards

The single source of truth for the quality bar every superskills command must
hold code to. Both the code in this repo and the code the skills generate for
users. Skills **reference** this file rather than restating it, so the bar is
defined once and stays consistent (that is itself the DRY rule applied to
governance).

> **The bar:** code should be indistinguishable from what a strong engineer at
> Google or Meta would land: correct, tested, simple, and built to be changed.
> "It works" is the floor, not the bar.

These standards are **enforced, not aspirational.** `/qa-full` fixes what it
can and blocks on any hard gate below that survives the fix rounds; `/write-plan` bakes them into every plan; `/code-review`,
`/simplify`, `/review`, and `/clean-code` check against them; `/verify` confirms them before
anything is called done.

---

## TDD: tests come first, always

- **Red → Green → Refactor.** Write a failing test, make it pass with the
  minimal change, then refactor under green. No production code is written
  without a failing test that demanded it. (`/tdd` enforces the loop.)
- **Every new public function, branch, and error path has a test.** New public
  surface with zero tests is a **hard gate**. It blocks the ship (`/qa-full`
  Step 9).
- **Coverage target is concrete and stated**, not "good coverage." Default:
  ≥90% lines on new/changed modules, every error path exercised. Plans declare
  the target in their `## Test Plan & Verification` section.
- **Tests must actually run in CI / a runner.** A test that can't be executed
  doesn't count. Shell code in this repo is tested with `bats` via
  `./tests/run.sh`; application code uses the project's own runner.
- **A bats assertion that is not a test's last line ends in `|| false`**
  (`[[ … ]] || false`, `! grep … || false`). macOS ships bash 3.2, where a
  failing `[[ ]]`, `!` or `a && b` mid-test does not fail the test at all;
  `tests/bats-assertions.bats` rejects a bare one.

## DRY: one source of truth

- Before adding code, **name the existing helper/module to reuse** (Grep for
  it). If you'd write the same logic twice, extract it once and call it twice.
- Duplicated logic across call sites is a **defect**, not a style preference.
  (Example in this repo: `scripts/lib/skills-lib.sh` exists because `setup` had
  the skill-linking logic copy-pasted across six per-tool blocks.)
- Knowingly-accepted duplication must be flagged with the reason inline.
- Applies to docs and governance too: define a rule once (this file) and link
  to it; don't paste it into every skill.

## SOLID: built to change

- **S: Single Responsibility.** Each unit has one reason to change. Name that
  responsibility for every new module/function in a plan.
- **O: Open/Closed.** Extend via new code; don't edit stable cores to bolt on
  variants.
- **L: Liskov.** Subtypes/implementations honor their interface's contract:
  no surprises when one is swapped for another.
- **I: Interface Segregation.** Keep interfaces narrow; callers shouldn't
  depend on methods they don't use.
- **D: Dependency Inversion.** Depend on abstractions/seams, not concretions.
  This is what makes units testable in isolation (see the `skills-lib.sh`
  extraction: pure functions with no `$HOME`/network coupling, so `bats` can
  test them hermetically).

## YAGNI: build only what's required

- Implement what the spec needs and nothing more. No speculative extensibility,
  no "might need it later" hooks, no config nobody asked for.
- Over-refactoring is a YAGNI violation too: don't restructure code you can't
  test or don't have a reason to touch.

---

## Skill-authoring conventions (how a SKILL.md behaves)

The standards above govern code. These govern the **instructions** a skill gives
the agent, so every skill fails safe the same way. Adapted from Spotify's
[portal-ai-plugins](https://github.com/spotify/portal-ai-plugins) workflows
(Apache-2.0). `/superskills-doctor` is the reference implementation.

- **State the trigger precisely, and its boundary.** The `description` says when
  to fire *and* names the neighbouring skill it must not be confused with
  (`doctor` diagnoses; `upgrade` changes things). Overlapping triggers are a
  defect that `evals/` measures. Write the boundary clause when a skill has a
  real neighbour, but write it to document intent: an in-session baseline (45
  runs, at that instrument's ~22% invocation floor) found **no false triggers to
  fix**, so there is no measured routing defect for the clause to repair here,
  and any production precision claim for it is untested either way. See
  `evals/reports/2026-09-25-waza-negative-scope.md`.
- **Behaviour edits are measured, not eyeballed.** A change to a skill's
  `description` or body is a behaviour change: evaluate it before pushing
  (suite: `evals/RUBRIC.md`; method for building a run: `evals/METHODOLOGY.md`).
  Fix wording first, structure only if the measured category rate does not move.
- **Scripts over prose pipelines.** Multi-step shell logic lives in a tested
  script under `scripts/` that the skill calls with named flags; the skill never
  asks the agent to assemble the pipeline from a description.
- **The frontmatter `name` equals the directory name.** Clients match a
  skill on either identifier, and Claude Code's plugin loader names a
  plugin skill by its *directory* basename while slash invocation keys on
  the frontmatter name — a mismatch is drift that shadows or mis-routes.
  Enforced mechanically by `scripts/lint-skills.sh`
  (`tests/skills-lint.bats`).
- **When a skill must win a selection contest, say so in the description.**
  If the agent would otherwise reach for a default (a built-in tool, a
  neighbouring skill), the `description` redirects explicitly: "Use this
  instead of X to get Y." A description that only describes never wins the
  contest.
- **Decide skill vs script by whether judgement is needed.** Before adding a
  capability, ask which half it belongs to. Needs to weigh context, adapt to the
  project, or ask the user a question? That is a skill. Same input always gives
  the same output, and the work is checking or enumerating? That is a script or a
  hook, called *by* a skill. Do not ship a lint check as a skill, and do not try
  to compress "how to investigate an unfamiliar system" into a script. Borrowed
  from [tw93/Waza](https://github.com/tw93/Waza)'s latent-vs-deterministic
  split; `/superskills-doctor` (judgement in the SKILL.md, checks in
  `scripts/doctor.sh`) is the shape to copy.
- **Read-only means read-only.** A diagnostic skill never installs, pulls,
  resets, logs in, or re-runs setup. It names the fix; a separate skill applies it.
- **Run `--help` before relying on a flag** of any external CLI, and prefer
  `--json` whenever the agent consumes the output.
- **Never infer success.** A dry run is not a run; "unavailable" is not
  "healthy"; a probe that could not execute is *unverified*, never *ready*. An
  overall "ready" is only reported when every required check passed.
- **Evidence in the report.** Tables with `status | evidence / next action`
  per check; reproduce tool output rather than summarising it away.
- **Never ask for credentials in chat.** Tokens, codes and passwords go through
  the tool's own login flow, never through the conversation.
- **Ask before mutating on the user's behalf** when the action is hard to
  reverse (force-sync, reset, delete), and show exactly what will change first.

### Skill usage rules (runtime contract every skill implies)

- A skill fires on an explicit name or a clear description match for that
  turn; it is not carried into later turns without being re-invoked.
- When a skill runs as part of a pipeline, the reply names it and why in one
  line; a skipped obvious skill gets its reason stated.
- The agent executing a skill reads the SKILL.md itself before acting on it.
  Never hand a subagent a summary of a skill in place of the skill —
  subagents do task work, the orchestrator holds the instructions.
- If a skill cannot be applied (missing, blocked, wrong shape for the task),
  say so briefly and continue with the best fallback.

## Hard gates (these block a ship: `/qa-full`)

A change is **NOT READY** if any of these is true:

1. A failing test or broken build.
2. New public surface with **zero tests** (TDD gate).
3. A `/review` CRITICAL correctness finding (or a `/code-review` CRITICAL/HIGH
   one, when that built-in is run by hand).
4. A CRITICAL/HIGH security finding from `/defense`, `/fuzz`, `/pentest`, or
   `/iac-scan`.
5. An N+1 / missing index on a hot path (`/db-optimize`).
6. A CRITICAL/HIGH browser-QA bug in a user-facing flow.
7. A hard perf-gate breach, when `CLAUDE.md` defines one.
8. Tests/build not freshly run in the gate invocation (no stale "should pass").
9. An `/a11y` CRITICAL finding: a control unusable by screen-reader or
   keyboard users.
10. Outside text decoded lossily: text read from a file, a request or another
    program is refused or kept intact, never silently replaced or dropped.
11. Any **triggered** check left unaccounted, neither run with evidence nor
    explicitly skipped with a stated reason. (Projects may mark a check
    MANDATORY in `CLAUDE.md`; then a skip is itself a blocker.)

Everything else (MEDIUM/LOW findings, non-hot-path perf, internal-helper test
gaps, style) is a **warning** that ships with a written follow-up note.

## Warnings (fix or consciously defer, with a note)

- DRY/SOLID smells that aren't yet defects (a second near-duplicate, a unit
  doing slightly too much), fixed by `/clean-code` (or the built-in `/simplify`).
- Coverage below target on internal helpers.
- Naming, dead code, and altitude/abstraction-level inconsistencies.

---

## Where each standard is enforced in the workflow

| Stage | Command | Enforces |
|-------|---------|----------|
| Plan | `/write-plan` → `/plan-eng-review` | TDD tasks, DRY/SOLID/YAGNI structure, coverage target, Test Plan |
| Build | `/tdd` | Red-Green-Refactor loop |
| Review | `/code-review`, `/review` | Correctness + DRY/SOLID/efficiency on the diff |
| Cleanup | `/clean-code` (or built-in `/simplify`) | KISS, DRY, SOLID, YAGNI on the diff, test-verified (quality only) |
| Gate | `/qa-full` | Audit → fix → verify every check; the hard gates above → pass/fail verdict on the repaired branch |
| Done | `/verify` | Verification commands actually pass before "done" |

See `DEVELOPER_WORKFLOW.md` for how these chain together per feature branch.
