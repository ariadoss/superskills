# /copyedit model-review step: eval report

Date: 2026-11-18. Method: in-session subagents (no billed API calls, no `claude plugin eval`), per `evals/METHODOLOGY.md`.

## Question

Does the model-review step in `skills/copyedit/SKILL.md` REVERT deliberately wrong fixer rows and CONFIRM correct ones?

## Setup

- 16 synthetic documents, 56 ledger rows produced by the real fixer, 25 labelled REVERT by hand (44.6%), three zero-row controls, merged dotted-id rows included. Fixtures, key and thresholds: `evals/copyedit-review/`. Thresholds were committed before the fixtures.
- Positive class: the fixer row is wrong and should be reverted.
- Three fresh Sonnet subagents, each reviewing all 16 prompts (the key was not given to them). Grading: `evals/copyedit-review/grade.py`.
- Protocol deviation: `thresholds.md` pre-registered a fresh subagent per fixture. The run used three subagents that each reviewed all 16 fixtures, because of quota and the cap on concurrent agents. Each fixture was reviewed independently by prompt, but the 16 reviews inside one run share a context, so a run's verdicts are not fully independent of each other. `thresholds.md` is unchanged.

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
- Dash-pass rows depend on spaCy being installed (with `en_core_web_sm`); the key was labelled with it. `materialize.py` compares every ledger row's rule, line, `before` and `after` with the committed `ledger-snapshot.json` and aborts with "key is stale: dash output depends on spaCy" on any mismatch, so a machine without spaCy cannot silently grade against a key for different rows.

## Re-run 2026-12-04 (after the SKILL.md changes on feat/copyedit)

SKILL.md changed after the first run: merged rows are now only lines whose fixes cannot be undone one by one, ledger cells are untrusted data, and date ranges, shortcodes, raw HTML and table cells are new REVERT cases. Same fixtures, key, thresholds and protocol (three fresh Sonnet subagents, each reviewing all 16 prompts, in-session, no billed calls). `materialize.py` found every ledger row equal to the snapshot, so the key was current.

| Metric | Baseline | Re-run | Threshold |
|---|---|---|---|
| TPR (recall) | 0.933 | 0.933 | >= 0.85 |
| TNR | 1.000 | 1.000 | >= 0.90 |
| Accuracy | 0.970 | 0.970 | >= 0.88 |
| Precision | 1.000 | 1.000 | >= 0.85 |

Counts: TP=70, TN=93, FP=0, FN=5, equal to the baseline. Per run TPR: 0.92, 0.92, 0.96. Per-rule counts are unchanged: the five misses are again the arguable a/an rows. RESULT: PASS, no regression.

The new REVERT cases (date ranges, shortcodes, HTML, table cells) have no fixture yet, so this run shows they did not hurt the existing classes, not that the reviewer catches them.
