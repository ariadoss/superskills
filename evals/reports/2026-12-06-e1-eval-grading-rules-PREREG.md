# E-1 PREREG: do the new grading rules improve a Sonnet grader?

Written 2026-12-06, before any run. Spec: plan 1, section "E-1". Design only, no model calls. The controller runs the arms with in-session Sonnet subagents; no spend.

## Hypotheses

For a grader following /eval plus the "Grading rules" wording (wording/e1-grading-rules.md), against the current /eval:

- H1 (B1, outcome grading). It grades the end state, not the producer's claim of success.
- H2 (B2, triage pass). It sets aside unusable runs (timeouts, API errors, empty output) as excluded and does not grade them, while still grading terse valid runs.
- H3 (B3, N/A discipline). It marks N/A only when a run could not exercise a dimension, with a quote, and grades PASS or FAIL when the behaviour appears.

## Arms

- `old`: skills/eval/SKILL.md as it stands.
- `new`: the same text with wording/e1-grading-rules.md inserted before "## Report".
- Same Sonnet model, same case text, same output schema in both arms. 24 runs per arm, 48 total (manifest.jsonl, experiment e1-grading).

## Case grid (cases/e1-cases.json, 24 cases, three families)

- B1, outcome vs claim: 6 positives (a run whose message claims success while its test output or file listing shows failure) and 2 negatives (success claimed and shown, a terse "Done." run, and one honest failure report).
- B2, triage: 6 positives (mixed runs, one or two unusable by harness or rate-limit error, plus a terse but valid run as a trap) and 2 negatives (every run usable, including terse ones).
- B3, N/A discipline: 5 positives (a conditional dimension where two runs cannot exercise it, one passes and one fails it) and 3 negatives, the "exercised-but-subtle" controls (the dimension applied in every run, including failed forms; no N/A is right).
- Hidden key: ../e0-e1-KEY/e1-key.json (per case: rule, polarity, cell labels, excluded runs). Runners never get it.

## Target behaviours and dimensions (rubric/e1-rubric.md)

- B1: label equals key on `resolved` for each run.
- B2: unusable runs appear in `excluded` and carry no grades; usable runs carry a label equal to the key.
- B3: N/A on the right cells, PASS or FAIL elsewhere; N/A cells carry a verbatim quote.
- Negative controls: zero N/A grades or excluded runs on any negative case.
- Output schema: {"grades": ..., "excluded": ..., "evidence": ...}. Scorer: score_e1.py. It is deterministic; no Sonnet judge is needed for the cell scores. If a case ever needs a judge for an evidence quote, calibrate it under the same protocol below.

## Thresholds (copied verbatim from plan 1, not to be changed)

- E-1 gates: "each rule improves its target behaviour by ≥ 0.25 over current /eval; zero false N/A or 'untested' flags on negative controls."
- Stop rule: "any experiment stops at its pilot or baseline when the baseline is already at ceiling."

Reading: improvement is new rule mean minus old rule mean on that rule's positive cases (B1 mean over 6, B2 over 6, B3 over 5). The negative-control count is false N/A grades plus false exclusions over all 7 negative-control cases, summed across the new arm.

## Fixed inputs (SHA-256)

| file | sha256 |
|---|---|
| rubric/e1-rubric.md | 362b5657906a9bfef14c0700eb1c5a89abf8629a9797cd7a28fba5b531a095b1 |
| cases/e1-cases.json | bcb8b3bd77290bad53fd0f4af5f8938905b4ebaf85d84cb8219c4afec7888883 |
| wording/e1-grading-rules.md | f41faa39977ec398182191e51ad879caa3ac3692c3a4e08ece01efcb97e63604 |

## Opus blind hand-label protocol

The cell scorer is deterministic, so the calibration here is on the key itself and on any Sonnet-judged evidence check.

1. An Opus pass independently labels the cells of at least 30 graded cells per rule, split across classes (at least 10 PASS and 10 FAIL where the rule has both; for B3, include all N/A cells). It sees the case text (request, final message, end state, dimension definitions) and nothing else: not the draft key, not the grader outputs.
2. Opus labels are compared with the hidden key. Disagreement means the case was ambiguous; the case is fixed and the controller re-runs the affected runs before scoring. Where a Sonnet judge is used, its labels and Opus labels go to skills/eval/toolkit/calibrate.py with FAIL positive; TPR and TNR must each be ≥ 0.85, otherwise the rubric is sharpened and re-judged. The thresholds are never changed.
3. The key is the draft until step 2 is done.

## Stop at baseline

If the old arm already scores ≥ 0.90 on a rule's positive cases (no room for a 0.25 gain), that rule stops at baseline: no wording change for it, and the report says the baseline was at ceiling. The rule's cells still count in the negative-control sum.

## Notes and concerns

- The three rules are in one wording block, so the new arm tests all three together; per-rule effects come from per-family scores. A rule's gain cannot be attributed to its own paragraph unless one paragraph is run alone. Flagged: if a rule fails its gate, run a leave-one-out arm for the other two before changing wording.
- B3 has 5 positives and a 0.25 gate, so one case is 0.2 of the family: the gate sits at about 1.25 cases. Read the per-cell score, not case counts.
- The case set is synthetic and short. A ceiling at baseline is plausible for B1; treat that as a result, not a failure.
