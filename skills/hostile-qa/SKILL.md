---
name: hostile-qa
description: |
  Run a finished change under bad conditions and repair what breaks: malformed input,
  interruption, stale state, a dirty working tree, hangs, flaky tests, output that says
  success when the work failed, and hostile text reaching a model. Every scenario is a
  real command with a timeout, an exit code and a saved artifact. /qa-full runs it as
  Step 8b before a PR or deploy. Use alone when asked to "break this", "hostile QA",
  "adversarial QA", or "what happens if it is killed halfway". Not for a code read
  (/review), web endpoint fuzzing (/fuzz), or exploit hunting (/pentest).
triggers:
  - hostile qa
  - adversarial qa
  - try to break this
  - what happens if it is killed halfway
allowed-tools:
  - Bash
  - Read
  - Edit
  - Write
  - Grep
  - Glob
metadata:
  upstream: https://github.com/Yeachan-Heo/oh-my-claudecode
  credits: "Adapted from adversarial-qa (MIT), which credits oh-my-codex and openclaw (both MIT)"
---

# Hostile QA

Tests prove the change works when everything goes right. This skill runs it when things
go wrong, fixes what breaks, and proves the fix. Run the program; reading the code and
deciding it would survive is not a result.

Fixes meet the bar in `ENGINEERING_STANDARDS.md` (superskills install).

## 1. List what the change promises

From the diff, the README, help text, comments and the plan, write one line per promise
the changed behavior makes about failure: exit codes, "only once", "nothing is saved",
time limits, "can be run again". No written promise for a class? Use the ordinary one: a
failure exits nonzero, says what failed, loses no data, leaves nothing half-written, and
does not block the next run.

## 2. Build the matrix

Write it to `qa-full-reports/hostile-<branch>.md` (git-ignored), with artifacts beside it.
At least one row for every class that can reach the changed code, and one for every
promise. For a class that cannot, one row: `N/A` and why.

| Class | Try |
|---|---|
| Malformed input | wrong type, partly valid values, empty, truncated, huge, odd encoding; one bad item among good ones |
| Interruption | kill it at several points during the work, then run it again and compare with an uninterrupted run |
| Stale state | leftovers from a dead, older or half-finished run: locks, temp files, caches, old schema |
| Dirty working tree | only if the program touches a repo or user files: run it in a scratch copy with uncommitted edits, which must survive |
| Hangs | a dependency that never answers, answers slowly, or stops partway; input that never ends |
| Flaky | run the tests this branch added or changed three times; any failure is a finding |
| False success | make each dependency fail and check that the exit code, the message and the stored state all say so; a check that processed zero items is not a pass |
| Hostile text | only if input reaches a model: text that tells the model to ignore its instructions, with a harmless marker as the payload |

Columns: Class, Scenario, Exact command, Expected, Observed (exit code and state),
Verdict, Artifact. Fill Expected before you run the row.

## 3. Run every row

- Put a timeout on every command and a kill on every helper. Reaching the timeout is a FAIL.
- Use scratch copies, temp folders and local stand-in servers. Never production, real
  credentials, destructive commands, or unbounded load. Stop only processes you started.
- Check the stored state as well as the exit code.
- **PASS** needs the expected exit code, the expected state and an artifact. Success text
  with the wrong exit code is a **FAIL**. No artifact, or zero items processed, is
  **INCONCLUSIVE**: fix the scenario and rerun it.

## 4. Repair what failed

Severity: **HIGH** when it breaks a written promise, loses or corrupts data, reports
success on failure, hangs with no limit, or needs a person to clean up before the next
run. Otherwise a warning.

HIGH also needs a condition that can really happen: input someone could send, a crash, a
kill, a slow or failing dependency, state that this or an earlier version can leave
behind. A condition you had to manufacture (a standard system command removed, a data
file no version writes) is a warning. So is waiting for input the sender has not finished
sending, as `cat` does.

For each HIGH: find the cause, write a regression test that replays the scenario and
fails, fix the cause where the rule is owned, and commit both together naming the
scenario. Then rerun the failed row and every row that shares the changed code. At most
two rounds; what is still red is UNFIXED, with what you tried.

Change only what a HIGH row proves broken. If none does, commit nothing. Refusing data the
program would otherwise store wrong is a repair. These are the owner's decisions, so
report them and leave the code alone: refusing input that works, rewording a written
promise, or undoing another step's fix or its tests. A HIGH that only such a change would
cure stays UNFIXED.

## 5. Finish

Remove scratch copies, helpers and processes; the working tree ends as it started, plus
your commits. Report rows run per class, each FAIL with its cause, fix commit and rerun
result, INCONCLUSIVE and N/A rows with reasons, and the matrix path.
