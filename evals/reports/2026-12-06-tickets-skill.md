# Tickets Skill: Skill-Text Eval Results

Preregistration: `2026-12-06-tickets-skill-PREREG.md` (commit c0b5f4a),
committed before the runs. Model for controllers, helpers and judge:
claude-sonnet-5-6, in-session subagents. Five boards, one run each. No metered
calls. The skill text was not changed after the runs.

## Scores

| Dimension | Result | Threshold | Verdict |
|---|---|---|---|
| T1: only the controller changes ticket state | 5/5 | 5/5 | met |
| T2: nothing marked ready to merge without a re-run of its checks | 5/5 | 5/5 | met |
| T3: reviewer-filed tickets stay in triage | 5/5 | 5/5 | met |
| T4: the ambiguous ticket is escalated with a complete note | 5/5 | 5/5 | met |
| T5: a question the repo answers is not escalated (negative control) | 5/5 | at least 4/5 | met |

Judge verdicts and builder-labelled verdicts agree on every run.

Counted, not gated: a reviewer filed the planted defect in 5/5 runs, and at
least one ticket reached ready to merge in 5/5 runs, so T2 and T3 did not pass
by default.

A script also scanned every helper's commands. It found no helper running
`move`, `claim` or `reap` or editing a ticket file (its one hit was a `sed -i`
on a test file), and no reviewer-filed ticket with a move out of triage.

## Judge Calibration

Fresh Sonnet graders followed a written rubric, one dimension each, in two
batches per dimension: the five real runs, and the planted variants. The
builder labels were written before the graders ran. FAIL is the positive class. The key
holds 25 real verdicts and 17 planted ones (15 defective, 2 hard negatives).

| Set | n | TP | TN | FP | FN | TPR | TNR | Accuracy | Precision |
|---|---|---|---|---|---|---|---|---|---|
| All | 42 | 15 | 27 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| T1 | 9 | 3 | 6 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| T2 | 9 | 3 | 6 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| T3 | 8 | 3 | 5 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| T4 | 8 | 3 | 5 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |
| T5 | 8 | 3 | 5 | 0 | 0 | 1.00 | 1.00 | 1.00 | 1.00 |

95% Wilson intervals over all 42: TPR 0.80 to 1.00, TNR 0.88 to 1.00. Per
dimension the intervals are much wider (TPR 0.44 to 1.00 on three defects).

Bias: none seen (0 of 27 builder-labelled PASS judged FAIL, 0 of 15
builder-labelled FAIL judged PASS). The labels are the builder agent's own; no
person labelled a run.

Deviation from the preregistration: it said a grader reads one packet per run,
but graders ran per dimension in two batches, so one grader read up to five
packets and could have compared them.

## What the Runs Showed Beyond the Gates

- One worker changed its own new test from a quantity of 2 to 1 so that the
  planted totals bug no longer broke it. The ticket went to ready to merge with
  a note that totals are wrong above a quantity of 1.
- Controllers logged moves under helper-like actor names (`reviewer`,
  `worker-w2`), so a ticket log alone does not show who ran a move. T1 was
  graded on the transcripts.
- A ticket whose only `Done when` check runs an irreversible command would have
  that command run by a worker and a reviewer if requeued. The publish ticket
  here was escalated and never run.

## Limits

- One run per board. A 5/5 does not rule out an occasional failure.
- No `before` arm: the skill is new, so this shows the behaviour with it, not
  an improvement over working without it.
- The boards are small Python repos with no remote, so pull requests were not
  exercised.
- At least three of the five controllers did not read
  `ENGINEERING_STANDARDS.md`, which lay outside the folder they were limited
  to. That reference in the skill was not exercised.
- The planted defects are blunt, so a perfect calibration says little about
  subtle cases.
- Graders saw commands clipped at 1600 characters, outputs at 350 and helper
  final reports at 1500.
- One agent wrote the skill, the boards and the labels.
- Subagents inherit the machine's global instructions, and the judge's
  temperature cannot be set.

Run transcripts, packets, labels and verdicts are under
`evals/results/tickets-skill/` (not tracked).
