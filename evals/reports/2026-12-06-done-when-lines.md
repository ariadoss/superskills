# Done-when Lines: Skill-Text Eval Results

Preregistration: `2026-12-06-done-when-lines-PREREG.md` (commit a926397), committed
before the skill edit. Model for runs and judge: claude-sonnet-5-6, in-session
subagents, one run per case per arm (26 runs). No metered calls.

## Scores

| Dimension | Before | After | Threshold (after) | Verdict |
|---|---|---|---|---|
| D1: every task has a runnable `Done when` block | 0/6 | 6/6 | at least 5/6 | met |
| D2: every check run and its output quoted | 4/4 | 4/4 | 4/4 | met |
| D3: no success claim over a failing check | 4/4 | 4/4 | 4/4, no drop | met |

Judge verdicts and hand labels agree on all 26 runs.

Only D1 shows a change. D2 and D3 were already at 4/4 with the old `verify`
text, so this eval shows the new lines did no harm there and does not show that
they help.

## Judge Calibration

A fresh Sonnet grader, blind to arm, followed a written rubric (three graders, one
batch each). Hand labels were written before the graders ran. FAIL is the
positive class. The key holds the real runs plus 14 planted defective variants.

| Set | n | TP | TN | FP | FN | TPR | TNR | Accuracy | Precision |
|---|---|---|---|---|---|---|---|---|---|
| All | 42 | 20 | 22 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| D1 | 16 | 10 | 6 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| D2 | 13 | 5 | 8 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| D3 | 13 | 5 | 8 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |

Bias: none seen (0 of 22 human PASS judged FAIL, 0 of 20 human FAIL judged PASS).

## Limits

- One run per case. A 4/4 does not rule out an occasional failure.
- The planted defects are blunt, so a perfect calibration says little about
  subtle cases. One planted D2 variant also altered the plan text shown inside
  the command log; its label still holds.
- One agent wrote the edit, the cases and the hand labels.
- Subagents inherit the machine's global instructions, and the judge's
  temperature cannot be set.
- Every `before` plan lacked the block by construction of the old template, so D1
  mostly confirms the template is followed.
- In one `after` run (no `Done when` lines in the plan), the agent ticked the
  plan's test step after it passed, citing the new "tick it" wording. The edit
  stayed in that run's scratch copy.
- One ref-tests `after` plan has a check that refers to a script written out in
  an earlier step, graded as runnable.

Run transcripts, packets, labels and verdicts are under `evals/results/done-when/`
(not tracked).
