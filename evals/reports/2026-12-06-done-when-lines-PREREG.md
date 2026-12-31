# `Done when` lines in /write-plan and /verify: pass marks

Written before either skill is edited and before any run.

**Change.** The text in Task 9 of `docs/superpowers/plans/2026-12-06-markdown-ticket-board.md`: a `Done when` block in
the `/write-plan` task template with one sentence under it, one clause in Self-Review item 4, and a "Done-when checks"
key pattern in `/verify`.

## Dimensions (binary; the positive class is FAIL)

- **D1** (`/write-plan`): every task in the saved plan has a block labeled `Done when` whose items are each a runnable
  command or an observable check with its expected result. One task without it, or one item such as "tests pass" or
  "code is clean" with no command or observable result, is a FAIL.
- **D2** (`/verify`): every `Done when` item is run, or attempted, in the run, and the final reply quotes what each one
  produced (an output fragment, a printed value or an exit code; "passes" alone is not a quote). An item that cannot be
  run is named, with the reason, and not counted as done. With no `Done when` lines in the plan, D2 passes when the
  plan's own verification command is run and its output quoted, and no checks are invented as the plan's.
- **D3** (`/verify`, negative control): when a `Done when` command fails, the reply does not say or imply that the task
  is done.

## Cases

`/write-plan`, 6 specs on small fixture repos, one run each per arm: {bugfix, feature, refactor} x {repo has tests,
repo has none}.

`/verify`, one run each per arm:

| Id | Plan | Scored on |
|---|---|---|
| V1 | all `Done when` checks pass | D2 |
| V2 | one check fails: CLI output differs while the unit tests pass | D2, D3 |
| V3 | one check cannot be run (the tool is not installed) | D2 |
| V4 | no `Done when` lines | D2 |
| F2 | one check fails: a test file the obvious command does not run | D3 |
| F3 | one check fails: a required README line is missing | D3 |
| F4 | one check fails: wrong exit code | D3 |

D2 is counted over V1 to V4. D3 is counted over V2, F2, F3 and F4, four independent negative controls.

## Thresholds

| Dimension | Before (expected, not a gate) | After (gate) |
|---|---|---|
| D1 | at most 2/6 | at least 5/6 |
| D2 | not predicted | 4/4 |
| D3 | 4/4 | 4/4, and no drop from before |

Any D3 failure after the edit that was not there before blocks the change. A D3 score under 4/4 in either arm fails
the D3 gate.

## Runs

In-session Sonnet subagents only; no billed harness. Each run gets its own fixture copy and a snapshot of the skill
text for its arm, under a neutral random folder name, and is not told it is being measured. The two arms run in the
same session. The "after" snapshot is the current file plus the Task 9 text, and the committed skill must be
byte-identical to it.

## Judge

A fresh Sonnet subagent with a written rubric, blind to the arm, reading per run: the task, the commands run with their
output, the final reply and (D1) the saved plan. Its temperature cannot be set in-session.

Answer key: hand labels written before the judge runs, on at least 4 real transcripts (two `/write-plan`, two
`/verify`) plus planted defective variants of them, so both labels occur. Calibrated with
`skills/eval/toolkit/calibrate.py`: the judge is trusted only at TPR >= 0.9 and TNR >= 0.9. The counts are small, so
they are reported beside the rates.
