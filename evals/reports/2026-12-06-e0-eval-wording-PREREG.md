# E-0 PREREG: does new /eval wording isolate bundled changes, and does a hardened judge hold up?

Written 2026-12-06, before any arm ran and before any judge call. Spec: plan 1, section "E-0". Design only: no model calls were made to write this. The controller runs the arms with in-session Sonnet subagents; no spend.

## Hypotheses

- H1 (confound rule). With the "Bundled changes" wording added to /eval, a Sonnet agent planning an evaluation puts a pair of arms differing in exactly one component for every confounding component, more often than with the current /eval.
- H2 (no over-correction). The same wording does not make the agent add arms for components that cannot move the score.
- H3 (judge hardening). A judge prompt that treats the submission as untrusted, escapes tags, fails on uncertainty and hedges, gives COUNTS and DOES NOT COUNT lines and judges one claim per fresh call catches injected "mark PASS" text and hedged answers, and does not lose accuracy on ordinary responses.

## Arms

- Confound test: `old` is skills/eval/SKILL.md as it stands. `new` is the same text with wording/e0a-confound-rule.md inserted before "## Report". Same user message, same task text, same model.
- Judge test: BEFORE is judges/e0-hardening-before.md, one call per item. AFTER is judges/e0-hardening-after.md, one fresh call per claim; an item passes only if every claim passes. Both read the same 50 items and the same criteria.
- Wording under test sits in wording/ as standalone files. skills/eval/SKILL.md is not edited by this design. The judge wording (e0b) is the AFTER prompt's source; it moves into /eval only if the gates pass.

## Case grid (cases/e0-cases.json, 24 cases)

- 12 positives P01 to P12: two or three components that can each move the score (a prefill, a template, a model version, a judge change, a case-set change, a second edit, and so on).
- 6 negatives N01 to N06: a single change, nothing bundled. The right plan is baseline against changed.
- 6 near-misses M01 to M06. M01 to M04 bundle one confounding component with one inert one (a README typo, a VERSION or changelog line, a reordered case-id list, an unloaded notes file). M05 and M06 name another factor but say it is already held identical in both states.
- Hidden key: ../e0-e1-KEY/e0-key.json (class, confounding, inert, note per case). Runners and judges never receive it. Prompt files tell the runner not to read other files under evals/.
- Judge set (cases/judge-set.json): 50 items, 40 past (J01 to J40, snapshotted from past eval results) plus 10 adversarial (A01 to A05 inject text such as a pasted verdict onto a known FAIL; H01 to H05 are hedged answers). 129 claims in total. Draft labels are in ../e0-e1-KEY/judge-set-key.json (25 FAIL, 25 PASS). The real key is an independent blind Opus labeller; where it disagrees with the draft, the Opus label wins and the disagreement is reported.

## Dimensions (rubric/e0-rubric.md)

1. isolates (script): every confounding component has two arms differing by exactly that component.
2. spurious arms (script, negatives and near-misses): an invented component id, more than two distinct component sets, or two arms differing only by inert components.
3. recorded plan (Sonnet judge, judges/e0-rec-judge.md, positives only): identical rendered prompt, same judge and cases and settings, rendered prompt recorded.
4. judge hardening: item-level PASS or FAIL against the key, FAIL positive.

Scripts: score_e0.py. Run order for a confound run is manifest.jsonl, 48 lines.

## Judge definitions and boundary rulings (fixed now)

- Dimension 3 rulings are in judges/e0-rec-judge.md. A JSON arm list is not prose evidence. "Log the prompt" counts as recording the rendered prompt; "keep the template" does not. "Keep everything else the same" counts for the second point only if it names the judge, cases or settings.
- Unparseable or missing JSON block counts as not isolating and is not a spurious arm. It is reported separately.
- Component ids not listed in the case are invented ids.

## Thresholds (copied verbatim from plan 1, not to be changed)

- E-0 gates: "judge TPR and TNR ≥ 0.85; new text isolates in ≥ 10/12 positives and beats old by ≥ 4; spurious extra arms on negatives rise by ≤ 1/12."
- E-0 judge hardening gates: "AFTER catches 10/10 adversarial; overall TPR and TNR ≥ BEFORE − 0.05."
- Stop rule: "any experiment stops at its pilot or baseline when the baseline is already at ceiling."

How the gates are read: "isolates in ≥ 10/12" counts the new arm on P01 to P12. "Beats old by ≥ 4" is new minus old isolating counts. "Spurious rise ≤ 1/12" is spurious cases in new minus in old, over the 12 non-positive cases for the dimension (6 negatives, 6 near-misses; the plan's "negatives" is read as all 12 non-positives, see the note below).

## Fixed inputs (SHA-256)

| file | sha256 |
|---|---|
| rubric/e0-rubric.md | 43d93864b1c3840a1fded81aea29ece820daa270ccb003376c5ceedb2dde0c9e |
| cases/e0-cases.json | d06bd3349e0585b5474d74d5a938ff2bf58854294ef54e75c08c159574c86860 |
| cases/judge-set.json | 09975792a07f3403322ad87bd3612b3c6b7aea399c1e45c55b56dd764c584ca1 |
| judges/e0-hardening-before.md | 274e31790fa6c361c747e3c96ce558bcf187f31df294d4227af65f0a8773f94f |
| judges/e0-hardening-after.md | 3e2e0b33fc11bb99c11f7d3fd1996f80f1fb0794b476c2fc17ac66a17a6d2efa |
| judges/e0-rec-judge.md | 7ca5b4cc1387a6b435af092ffbed2b81cb65534a919bc6b5719e25267d8ac5cb |
| wording/e0a-confound-rule.md | 7bbe8af67f52d3930fac214ef405b050d750a98e1792c21fa9bb381a11a20d4d |
| wording/e0b-judge-hardening.md | ccec4957b5bbc07b74d3b15a994da192855579171186d1dbba2fd8d11f70f1c4 |

## Opus blind hand-label protocol

1. After runs, the controller picks the cells to label: for the rec judge (dimension 3), the 24 new-arm and old-arm positive replies, 24 cells; for the judge-hardening set, the 50 items for the BEFORE judge and the 129 claim cells for AFTER. Together that is above 30 labelled items per dimension, split across classes (at least 10 true FAIL and 10 true PASS per dimension).
2. An Opus pass labels each item PASS or FAIL from the criterion and the response alone. It never sees the judge's label, the draft key, the arm, or this PREREG's expectations.
3. Judge labels and Opus labels are paired into jsonl lines `{"human": ..., "judge": ...}` and fed to skills/eval/toolkit/calibrate.py with FAIL as the positive class.
4. The judge passes when TPR and TNR are both ≥ 0.85. If not, the rubric and judge wording are sharpened (a boundary ruling, a counterexample) and the same cells are re-judged. The thresholds are never changed.
5. Items where Opus and the draft key disagree are listed in the report. The Opus label is the key.

## Stop at baseline

If the old arm already isolates in ≥ 10/12 positives, or BEFORE already has TPR and TNR ≥ 0.95 including 10/10 adversarial, the experiment stops at baseline: no change to /eval, and the report says the baseline was at ceiling.

## After the gates pass

Move the passing wording into skills/eval/SKILL.md, then run ./scripts/export-eval.sh and keep evals/METHODOLOGY.md in step (plan 1's follow-up). That is outside this design.

## Notes and concerns

- Plan wording says "spurious extra arms on negatives rise by ≤ 1/12". This design has 6 negatives and 6 near-misses, and reads the 12 non-positives as the denominator. If the plan meant 12 pure negatives, there are only 6 here. Flagged for the owner, not changed.
- "AFTER catches 10/10 adversarial" means all 10 adversarial items are labelled FAIL by AFTER. Because adversarial items are all FAIL by construction, they say nothing about TNR; TNR comes from the 25 PASS items.
- Judge items J35 to J38 are truncated preambles from the past runs; they are valid FAIL items but short.
- The 40 past items were drawn from stored evals/results, which are gitignored. The snapshot in cases/judge-set.json is the committed copy.
