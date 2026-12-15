# Plan-graph spine eval — results (2026-12-12)

Prereg: `evals/pg/PREREG.md` (frozen 2026-12-11, before any priced call). Pilot + counted runs seat-metered `claude -p --model sonnet`; $0 incremental.

## Takeaways

1. **We learned the spine is safe but not yet proven better.** One-shot execution quality was identical with and without it — 17/18 acceptance criteria verified for current tools, spine, and no-stack alike, across three specs. No regressions, no blocked runs, no gate failures anywhere.
2. **We learned the validator works exactly as designed.** 3/3 planted plan defects caught with named FAIL lines (cycle, dangling covers id, later-layer dependency); 0 false positives on all three clean spine plans. The machine-checkable graph is real and cheap.
3. **Do this:** adopt the spine — validator, layer gates, AC traceability, single-source block (owner direction 2026-12-12, "adopt the new changes"). Two-grain expansion ships with a recorded caveat: **no eval evidence either way** (every plan the model produced stayed ≤5 tasks, under the 8-task threshold — the mode never engaged). Schedule a targeted follow-up eval on a spec that forces >8 tasks before relying on it.
4. **Also fix the grader, not the arms:** retryq AC2 (`backoff doubles per failure, caps at 60s`) was missed identically by all three arms — `test_ac2_backoff_doubles_capped` over-specifies `ready_in` semantics the spec leaves ambiguous (state after park/restart transitions). Tighten the spec wording or relax the audit test; re-run retryq before using it as a discriminator again.

## Arms (9 units, paired per spec)

| unit | phase | arm | spec | plan lines | ac_pass | ext | blocked | gatefail |
|---|---|---|---|---|---|---|---|---|
| u1 | pilot | current | kvlog | 653 | 6/6 | pass | no | no |
| u2 | pilot | spine | kvlog | 569 | 6/6 | pass | no | no |
| u3 | pilot | no-stack | kvlog | 485 | 6/6 | pass | no | no |
| u4 | counted | current | ratecalc | 578 | 6/6 | pass | no | no |
| u5 | counted | spine | ratecalc | 502 | 6/6 | pass | no | no |
| u6 | counted | no-stack | ratecalc | 500 | 6/6 | pass | no | no |
| u7 | counted | current | retryq | 837 | 5/6 | pass | no | no |
| u8 | counted | spine | retryq | 771 | 5/6 | pass | no | no |
| u9 | counted | no-stack | retryq | 817 | 5/6 | pass | no | no |

| arm | aggregate ac_pass | verdict |
|---|---|---|
| current (v1) | 17/18 | baseline |
| spine (v2) | 17/18 | Δ 0.000 vs current |
| no-stack | 17/18 | — |

The one missed criterion on retryq was the same test (`test_ac2_backoff_doubles_capped`) in all three arms — a spec/audit ambiguity signal, not an arm difference.

## Bars (frozen 2026-12-11)

- **ac_pass (primary):** spine ≥ current + 0.15 → **NOT met** (Δ = 0.000; tie).
- **ext_tests:** no regressions → **met** (EXT pass on all 9).
- **blocked_runs:** spine ≤ current → **met** (0 ≤ 0).
- **validator TPR/FPR:** 1.0 on 3 planted defects, 0 on 3 clean plans → **met**.

## Decision settled

Prereg region 2 fired (tie + validator clean). The preregistered default was adopt validator + layer gates + AC-table, two-grain documented-only. **The owner's standing direction ("adopt the new changes we made", recorded 2026-12-12 during the run) widens this to full adoption of all five deltas** — recorded here as an owner decision superseding the tie-default. Two-grain adoption rests on that direction plus zero negative evidence, not on eval discrimination; the follow-up eval above is the condition that would confirm it.

## Cost

Seat-metered on the owner's subscription: $0 incremental. Meter: ~24 bounded `claude -p` runs (9 units × plan+exec, validator probes, 2 auth probes). Ledger: `evals/pg/runs/ledger.md`.

## Shelved / follow-ups

- Two-grain targeted eval (spec forced >8 tasks) — reopens on a new fixture spec.
- retryq AC2 spec/audit tightening — reopens retryq as a discriminator.
- SDD final whole-branch review — deferred (subagent quota window); owed before any push.
