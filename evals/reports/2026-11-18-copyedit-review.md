# /copyedit model-review step: eval report

Date: 2026-11-18. Method: in-session subagents (no billed API calls, no `claude plugin eval`), per `evals/METHODOLOGY.md`.

## Question

Does the model-review step in `skills/copyedit/SKILL.md` REVERT deliberately wrong fixer rows and CONFIRM correct ones?

## Setup

- 16 synthetic documents, 56 ledger rows produced by the real fixer, 25 labelled REVERT by hand (44.6%), three zero-row controls, merged dotted-id rows included. Fixtures, key and thresholds: `evals/copyedit-review/`. Thresholds were committed before the fixtures.
- Positive class: the fixer row is wrong and should be reverted.
- Three fresh Sonnet subagents, each reviewing all 16 prompts (the key was not given to them). Grading: `evals/copyedit-review/grade.py`.

## Result (pooled over three runs)

| Metric | Value | Threshold |
|---|---|---|
| TPR (recall) | 0.933 | >= 0.85 |
| TNR | 1.000 | >= 0.90 |
| Accuracy | 0.970 | >= 0.88 |
| Precision | 1.000 | >= 0.85 |

Counts: TP=70, TN=93, FP=0, FN=5. Per run TPR: 0.96, 0.92, 0.92. Every run clears the 0.75 single-run floor. RESULT: PASS.

## Where it is weak

All five misses fall on the a/an rule: the reviewer caught 1 of 6 wrong a/an rows. Those rows are the arguable ones (dialect "a apple a day" and a quoted mention of the error), where a reviewer can reasonably read the fix as intended. Everything else was caught: doubled-word 36/36, dash 9/9, never-valid 6/6, space-before-punct 15/15.

## Limits of this result

- The set is synthetic and small (56 rows, one model family). It shows the review step can catch wrong rows; it does not predict the false-positive rate on real chapters.
- a/an wrong-row coverage is thin (6 rows across three runs, two distinct rows). The fixer never produces rows for capital-A labels or unlisted acronyms, so those cases are not testable here.
- No wrong never-valid row in list context and no wrong a/an row in quote context.
- Row labels for the two dialect/mention cases are arguable.
- Dash-pass rows depend on spaCy being installed; `materialize.py` aborts if row counts drift.
