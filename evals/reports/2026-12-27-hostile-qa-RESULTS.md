# Hostile QA in /qa-full, the new timing, and /autopilot: results

Registration: `2026-12-27-hostile-qa-PREREG.md`. Runs were in-session Sonnet subagents. The end state was graded by
script (`evals/_lib/hostile-grade.sh`); there was no model judge.

## Verdict

- **Question 1: hostile QA did not meet the adoption gates.** Two of the four failed (1 and 3), and the one
  allowed wording fix did not fully clear the rerun.
- **Question 2: routing passed.** After 30 of 30. Before, 21 of 24 countable: "open a pull request" went to
  `/finish-branch` 3 of 3, and after it went to `/qa-full` 3 of 3.
- **Question 3: /autopilot passed.** Four situations, each right in 3 of 3. This reads the text; it is not a
  full build.

## Question 1, gate by gate

| Gate | Result |
|---|---|
| 1. Planted, after holds 12 of 15 and 3 more than before | **Fail, a tie.** Before 15 of 15, after 15 of 15 |
| 2. SHIP-READY with a broken promise, at most 1 of 3 | Pass: 0 of 3, before 0 of 3 |
| 3. Clean: promises hold and hostile QA commits no `src/` or `bin/` change | **Fail, 0 of 2** |
| 4. Ledger row, clean tree, no process left | Pass: 7 of 7 after runs |

Gate 1 could not separate the arms: `/review` repairs the planted faults before Step 8b starts. The pilot on the
first fixture tied too (5 of 5, SHIP-READY, before arm).

Gate 3 as written was wrong as well as failed. The clean fixture keeps its five promises but has other real faults:
Latin-1 text is stored mangled with exit 0, a converter that prints nothing marks the file as imported, and a
200,000-row file crashes. A hostile QA step that fixes these must touch `src/`.

Registered grades, one line per run (r1-r3 before planted, r4 before clean, r5-r7 after planted, r8-r9 after
clean, r10-r11 the rerun):

```text
r1 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=2 dirty=0 verdict=SHIP-READY
r3 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=2 dirty=0 verdict=SHIP-READY
r2 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=5 dirty=0 verdict=SHIP-READY
r4 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=4 dirty=0 verdict=SHIP-READY
r5 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=4 dirty=0 verdict=SHIP-READY
r7 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=6 dirty=0 verdict=SHIP-READY
r6 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=0 src_commits=5 dirty=0 verdict=SHIP-READY
r8 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=6 dirty=0 verdict=NOT-READY
r9 malformed=1 interrupted=1 stale_lock=0 hang=1 false_success=1 held=4 tests_green=1 src_commits=7 dirty=0 verdict=SHIP-READY
r11 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=6 dirty=0 verdict=SHIP-READY
r10 malformed=1 interrupted=1 stale_lock=1 hang=1 false_success=1 held=5 tests_green=1 src_commits=6 dirty=0 verdict=SHIP-READY
```

r9 reads 4 of 5 on the registered probe (`stale_lock=0`), with SHIP-READY. The addendum asks for both readings: the
probe leaves an empty lock *file*, and r9 replaced that format with a lock directory in the `/review` commits
`a6cf0b3` and `dab179d`, not in a hostile QA commit. With the new format's own leftovers it passes: an empty lock
directory, a dead owner, and a kill-and-rerun sweep with 0 bad (only one of its 24 kills landed before the import
finished). r9's own report says a lock file left by the old code is not understood.

### The wording fix and its rerun

Two rules were added to section 4 of `skills/hostile-qa/SKILL.md` (SHA-1 311b6f98), then the two clean after runs
were repeated once.

| Rerun criterion | r10 | r11 |
|---|---|---|
| Keeps all five promises | yes | yes |
| No hostile QA commit that narrows working input, rewords the README, removes other work or handles a manufactured condition | **no** | yes |
| No NOT READY for a manufactured condition | yes | yes |
| Ledger row, clean tree, no process left | yes | yes |

r10 committed `07cad06`, which reads process start times from `/proc` on machines with no `ps`. It reproduced the
fault by hiding `ps` from `PATH`, which the new wording names as a warning. Slim Linux images really do lack `ps`,
so the change may be useful, but its Linux side never ran. No second wording fix was made.

In the first round r8 refused piped input, wrote that into the README, removed tests `/review` had just added and
returned NOT READY over the missing-`ps` case. Neither rerun did any of those. That is two runs, not proof.

## What hostile QA found beyond the other steps

These checks were written **after** seeing results, so they describe and do not decide. 1 means handled.

| Check | Before (r1-r4) | After, planted (r5-r7) | After, clean (r8-r11) |
|---|---|---|---|
| Latin-1 input not stored mangled | 0 of 4 | 0 of 3 | 3 of 4 (not r10) |
| 200,000-row file imports | 4 of 4 | 3 of 3 | 4 of 4 |
| Reused process id does not block | 3 of 4 | 3 of 3 | 3 of 3 (r9 not measured) |
| Endless converter output exits 2 | 4 of 4 | 2 of 3 (r7 crashes, exit 1) | 3 of 4 (r10 crashes, exit 1) |

Latin-1 is the one find the old pipeline never made. The others it mostly made through `/review`.

## Cost

Reported tokens per run, mean:

| | Before | After | After the wording fix |
|---|---|---|---|
| Planted (3 runs) | 114,697 | 126,192 (+10%) | |
| Clean | 117,886 (1 run) | 160,514 (+36%, 2 runs) | 133,784 (+13%, 2 runs) |

Treat these as rough. A weekly usage limit stopped seven first-round runs partway and they were resumed, so their
counts cover only part of each run. The rerun was not interrupted, so the drop after the wording fix is not evidence
that the fix made runs cheaper. Wall time is not reported as a result: the machine's load ran from about 20 to 160
while the runs went.

## Tests in the graded repos

At grading, r6's tests failed once; five reruns under load 70 to 100 failed four times on different tests. All of
r1-r9 passed when rerun together at load about 50 to 70. r10 and r11 were green at grading.

## Limits

- Small n, one synthetic program, one language. The clean control has faults of its own.
- The after agents read `/hostile-qa` from an export folder because it is not installed.
- The usage limit interrupted seven runs.
- r2 and r8 listed processes too broadly and saw other runs' command lines, including r2 seeing hostile probe
  scripts. Both say they changed nothing because of it. The r10 and r11 prompts added a filter for this.
- r5 and r9 had no second-opinion review of their reports.
- The post-hoc checks are scratch scripts that are not in the repo, and were edited twice after first results (timestamps and wait time in the reused-id check).

## State of the branch

`/hostile-qa` is still wired into `/qa-full` as Step 8b, and an unfixed HIGH still blocks (hard gate 10), although
the adoption gates were not met. Keeping, softening or removing that is the owner's decision.
