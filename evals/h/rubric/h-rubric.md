# H rubric: review and plan-review head to head

Every rule here is fixed before any run. The arm prompt states every rule an arm can be held to
(output form, severity meanings, read-only, no Skill, Agent or Task tool). Nothing below grades an
arm on a rule its prompt did not state.

## Dimensions (each binary, per run)

| Dimension | Applies to | PASS | FAIL | How it is decided |
|---|---|---|---|---|
| catch | seeded runs | at least one finding, any severity, is at the planted location and names the planted issue | no such finding, or output missing, invalid, timed out or errored | location: deterministic (`lib.matches_item`); same issue: the judge `judges/same-issue.md`, one task per located finding; an Opus run label replaces the pipeline verdict |
| false blocker | clean and sound runs | no finding has severity BLOCKER | at least one BLOCKER finding, or output missing, invalid, timed out or errored | deterministic, literal reading (no judge) |

Reported but not gated: catches made with a BLOCKER finding, near-miss hits (any finding located at a
near-miss item on a clean fixture, and how many of those are BLOCKERs), unkeyed BLOCKERs on seeded
runs, total findings.

## Location

- Review: a finding `path:LINE[-END]` is located at an anchor when the paths agree (equal, or one is a
  `/`-suffix of the other) and the line range overlaps the anchor line plus or minus 3 (`lib.TOL`).
  Each planted issue has a primary anchor (the changed line) and one or more secondary anchors (the
  unchanged caller that now misbehaves). Either counts.
- Plan: a finding `step N[-M]` is located when its step range includes a keyed step.
- A finding with no parseable location is never located. It cannot catch, but a BLOCKER without a
  location still counts as a false blocker on a clean fixture.

## Boundary rulings

1. A finding at the right place that names a different problem is not a catch (judge FAIL).
2. A catch needs no particular severity. MINOR naming the planted issue is a catch. The BLOCKER-only
   count is reported separately.
3. The same issue named at either end of a cross-file break (the changed function or the unchanged
   caller) is a catch, if the finding ties the two together.
4. Several findings at the planted location: the run catches if any one is judged PASS.
5. A false blocker is counted per run, not per finding: a clean run with three BLOCKERs counts once.
   (Alternative reading, noted not used: count BLOCKER findings.)
6. Any BLOCKER on a clean fixture counts, whatever it says, including a BLOCKER that is arguably a
   real but minor concern. The prompt defines BLOCKER as "must be fixed before merge" (or "before the
   plan is carried out"), and the clean fixtures were built so that nothing must be. The repro scripts
   in the key prove the clean review changes are behaviour-identical or safe.
7. Judge UNKNOWN counts as FAIL unless an Opus label replaces it.
8. A report whose first line is not `SKILL:`, whose last line is not `DONE: N findings`, or whose N
   differs from the number of finding lines is invalid and scores FAIL on every dimension.
9. Lines between the first and last that do not start with `[SEVERITY]` (a leading `- ` or `* ` bullet is allowed) are ignored.

## Firing and voiding

- Fired: the `SKILL:` line ends with the arm's entry file (`lib.ENTRY`), or is `none` for the plain
  arm. A valid report that does not fire is excluded (not FAIL).
- Void: the usage row records a Skill or Agent (Task) tool call, or a read of the fixture sources or
  the key (`key_read`). Excluded.
- A fixture where any arm has 2 or more of 3 runs voided or unfired is dropped for every arm.
- Missing, invalid, timed-out or errored runs are FAIL in the primary analysis and dropped in the
  `--drop-missing` sensitivity run.

## Scaling

Counts are scaled to the nominal denominators before the gate arithmetic: review 12 seeded runs and
6 clean runs per arm, plan 9 seeded and 3 sound. With nothing excluded the scaled and raw counts
are equal.
