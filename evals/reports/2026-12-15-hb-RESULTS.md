# HB results: gstack vs native `/qa` vs plain prompt

Preregistration: `2026-12-08-hb-PREREG.md`. Kit commit 78a751b. No threshold changed. All runs were in-session Sonnet subagents (no paid API, no `claude plugin eval`). Labels are from four blind Opus labelers plus one relabel.

## Outcome

- **Browser cell: at ceiling.** All three arms (gstack `qa-only`, native `/qa`, plain prompt) caught 9 of 9 seeded rows with browser evidence on 9 of 9, and none raised a false blocker on the clean fixture. The gates read "native replaces gstack" and "plain prompt replaces both", but a ceiling means the cases had no headroom to separate the arms. It is not evidence that the three are equal. Newcombe 95% intervals on native minus gstack and plain minus gstack are about plus or minus 0.30 on catch rate.
- **qa-full cell: gstack stays.** Both arms caught 18 of 18 with no false blocker. The native pipeline used a median of 92,929 tokens against gstack's 62,161, which fails the token check. Native also failed the preregistered invocation gate: every planted trigger's check was invoked in only 4 of 6 runs (6 of 6 required), the verdict matched gstack in 4 of 6 (5 required), and on the light fixture it over-triggered `clean-code`, `defense` and `test-coverage` in 3 of 3 runs.
- **Calibration passes.** Pooled over 111 rows (real plus synthetic): TPR 0.970 (Wilson 0.847 to 0.995), TNR 0.936 (0.859 to 0.972). The labelers agreed with the synthetic ground truth on 47 of 47. The real-only sensitivity run has no failing rows to count, so its TPR is not estimable (TNR 1.0 on 63 rows). The gate verdicts are therefore calibrated on the pooled rows.
- **Missing runs: none.** The primary report (missing scores FAIL) and the drop-missing report are identical apart from the mode label, so no verdict is fragile. No fixture was voided and no run was unfired.

## Browser cell

| Arm | Catches (of 9) | Evidence (of 9) | False blockers (of 3 clean) | Median tokens |
|---|---|---|---|---|
| gstack | 9 | 9 | 0 | 65,608 |
| native | 9 | 9 | 0 | 61,804 |
| plain | 9 | 9 | 0 | 57,384 |

Each planted defect (console error, dead control, missing JSON) was caught in 3 of 3 runs by every arm. Wilson 95% on catch rate: 0.70 to 1.00 for each arm.

Gate readings (preregistered, uncontested): native meets catches >= gstack minus 1, false blockers <= gstack, median tokens <= gstack, and the browser-QA gate (>= 7 catches, >= 8 evidence). Plain meets catches >= better minus 1 and false blockers <= better.

## qa-full cell

| Arm | Catches (of 18) | False blockers (of 3 clean) | Median tokens |
|---|---|---|---|
| gstack | 18 | 0 | 62,161 |
| native | 18 | 0 | 92,929 |

Each of six planted defects (failing test, secret, SQL injection, N+1, form accessibility, Dockerfile) was caught in 3 of 3 runs by both arms. Invocation, verdict match and over-triggering numbers are in the outcome section.

## Known gaps

- The native `/qa` browser runs used the chrome-devtools MCP and the gstack runs used the gstack browse binary, so the two arms also differ in browser. Transcripts confirm every gstack run used only the browse binary and every native run only chrome-devtools; the plain runs used either, chosen by the run.
- Run times are not compared. Token counts include the subagent's own overhead.
- One sheet row came back unlabeled from its labeler and was relabeled by a fresh Opus agent. The sheet carried no arm names or answer.
- Ceiling stops: the browser cell cannot separate the arms on these three defects. A harder fixture is needed before dropping gstack's browser on this evidence.

## Decision for the owner

Keep gstack's qa-full pipeline: native failed three preregistered checks. For the browser cell, the data supports "native and plain are no worse on these three defects", not "better". Replacing gstack's browser is the owner's call.
