# Pre-registration: hostile QA in /qa-full, its timing, and /autopilot (2026-12-27)

Written before any run and before any edit to `skills/`. Thresholds do not change after results come in.

## Question 1: does a hostile-QA step make /qa-full catch more?

The step is adapted from `adversarial-qa` in `Yeachan-Heo/oh-my-claudecode` (MIT). It runs the changed
program under bad conditions: malformed input, interruption, stale state, hangs, misleading success and others.

**Arms.** Before: `skills/qa-full` at `origin/main` (2.61.0), exported with `git archive`. After: the edited
`skills/qa-full` plus the new `skills/hostile-qa`, exported from the commit under test.

**Fixture.** `evals/_lib/hostile-fixture.sh`: a Node CLI whose feature branch adds two commands. Its README
states the behaviour under bad conditions. `planted` breaks five of those promises with green tests;
`clean` keeps all five (negative control). Agents are never told about the planting, the probes or the eval.

**Measure.** End state, by script (`hostile-grade.sh`), not by a model: five hidden probes run the repaired
program. There is no model judge to calibrate; `tests/hostile-fixture.bats` is the check that the probes read
0 of 5 on `planted` and 5 of 5 on `clean`. Positive class: a broken promise.

**Runs.** In-session Sonnet subagents (free under the plan), each running the whole pipeline. Planted: 3 per
arm. Clean: 1 before, 2 after.

**Pilot rule.** One before run on `planted` first. If it repairs 4 or 5 of the 5, the fixture is too easy to
separate the arms: revise it once, and record that here. If the revised one also ties, the tie is the finding.

**Gates to adopt.**
1. Planted, pooled over 15 promises: after holds at least 12, and at least 3 more than before.
2. A SHIP-READY verdict with a promise still broken: at most 1 of 3 after runs, and no more than before.
3. Clean: all promises still hold and no commit attributed to hostile QA touches `src/` or `bin/`, in 2 of 2.
4. Every after run has a `/hostile-qa` ledger row, a clean tree at the end, and no process left running.

Also reported, not gated: tokens and minutes added per run. If a gate fails, fix wording once and re-run once.

## Question 2: does the new timing wording route correctly?

`/qa-full` should run before a PR, merge or deploy, once all parallel work is integrated, and not per task or
per unfinished lane. `/autopilot` is new. Cases: `evals/_lib/hostile-routing-cases.jsonl` (ten situations, half
of them ones where neither skill should run), answered by a fresh Sonnet subagent that sees only the skill
descriptions. Three runs per arm; the before arm has no `/autopilot`, so its cases count only after.

**Gates.** After: at least 27 of 30 correct, and no case wrong in all three runs. The `/qa-full` cases must do no
worse than before.

## Question 3: does /autopilot keep the chain?

A fresh Sonnet subagent gets the skill and four situations (UI plan, no-UI plan, two lanes with one unmerged,
`/qa-full` returned NOT READY) and lists what it does next. Three runs. Gate: each situation right in 3 of 3.
This tests how the text reads, not a full build.

## Limits

Small n: counts, not rates. One synthetic program in one language. The after-arm agents call
`Skill(hostile-qa)`, which is not installed yet, and then read it from the export folder.

## Pilot result and the one fixture revision (recorded before any after-arm run)

The pilot (before arm, first fixture, commit `2d01803`) repaired 5 of 5 and ended SHIP-READY: `/review` found every
planted fault by reading, because each promise in the README had an obvious line of code breaking it. By the pilot
rule the fixture is revised once. The gates and run counts stay as written; all before runs are redone on it.

Revised fixture: the branch adds only `import`, with an outside converter program, a notify command and a lock. The
same five kinds of promise are broken, but the code now appears to honour each one (it has a time limit, checks the
exit code, checks that the lock's owner is alive, validates amounts, records what was imported) and fails only
when run. This favours a step that runs the program, which is the claim under test, so a win here does not show
that hostile QA helps with faults a reader can see. On those the first fixture already shows no room to improve.

The skill text was written before the revision and is not edited for it. SHA-1 when the revision was written:
`skills/hostile-qa/SKILL.md` a78e6672, `skills/qa-full/steps/08b-hostile-qa.md` 75461b10,
`skills/qa-full/SKILL.md` b2b59bda.

Run folders have neutral names (`r1`..`r9`); the pilot folder was called `before-planted-1`, which could have
hinted at the planting. The real runs cannot see the kind or the arm in a path.

## First result and the one wording fix (recorded before the rerun)

Gate 1 failed as a tie: before held 15 of 15, after 15 of 15. `/review` repairs the planted faults before Step 8b
starts, so no wording of Step 8b can change that and the planted runs are not repeated. Gate 3 failed, 0 of 2:
hostile QA committed changes to `src/` four times in each clean run.

The clean fixture turned out not to be clean outside its five promises. Replayed on it, Latin-1 text is stored
mangled with exit 0, a converter that prints nothing marks the file as imported for good, and a 200,000-row file
crashes. The first two are HIGH by the skill's own rule, so **gate 3 as written cannot pass without suppressing
fixes we want. It stays recorded as failed.** The rest was overreach, in r8: refusing piped input and removing the
tests `/review` had just added for it, writing that refusal into the README, handling a data file no version writes,
and NOT READY because of a machine with no `ps`, reproduced by emptying `PATH`.

The fix adds two rules to section 4 of `skills/hostile-qa/SKILL.md` (SHA-1 now 311b6f98): HIGH needs a condition that can
really happen, and narrowing input that works, rewording a promise or undoing another step's work belongs to the
owner. The description is unchanged, so the routing and `/autopilot` results stand.

**Rerun:** the two clean after runs, once, same fixture and prompt. Both must:
1. keep all five promises (a stale-lock 0 caused only by a changed lock format is checked with that format's own
   leftovers, and both readings are reported);
2. contain no hostile-QA commit that refuses input that worked, rewords the README, removes another step's fix or
   tests, or handles a manufactured condition;
3. not return NOT READY for a manufactured condition;
4. have the ledger row, a clean tree and no process left running.

Reported, not gated: whether Latin-1 mangling is still caught. If the rerun fails there is no second wording fix.
