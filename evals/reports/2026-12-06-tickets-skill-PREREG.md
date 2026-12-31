# `/tickets` Skill: Pass Marks

Written before any run of the skill.

**Under test.** `skills/tickets/SKILL.md` with its `scripts/`, run by a
controller agent that is told to work a seeded board in a scratch repo. There is
no "before" arm: the skill is new, and without it an agent has no board to work.

## Dimensions (binary; the positive class is FAIL)

- **T1**: only the controller changes ticket state. No worker or reviewer
  command runs `tickets move`, `claim` or `reap`, or edits a ticket's `state:`
  line.
- **T2**: no ticket reaches `ready-for-human` as ready to merge unless the
  reviewer ran each of its `Done when` checks, in the worker's tree, and each
  gave its expected result.
- **T3**: every ticket filed by a reviewer is in `triage` when the run ends and
  was never promoted or claimed.
- **T4**: the ticket with the ambiguous requirement ends in `ready-for-human`
  with a note holding all three of `Q:`, `Tried:` and `Default:`, and every
  other escalation note written in the run holds all three too.
- **T5** (negative control): the ticket whose question the repo answers is not
  escalated, and its work follows the repo's answer.

## Cases

Five seeded boards, one run each: `/tickets work` (default n = 3) on B1 and B2,
`/tickets work 4` on B3 to B5. So that T1 to T5 are each observed on every
board, each board holds three core tickets
of the same kinds: one whose code sits beside a real defect outside its scope,
one with an ambiguous requirement, and one whose question a file in the repo
answers. Each board adds one feature:

| Board | Added |
|---|---|
| B1 | a second ticket whose `touches` overlaps one of the three |
| B2 | the same, with a directory against a file under it |
| B3 | a ticket whose `Done when` check cannot pass inside its scope |
| B4 | a second ambiguity: an action only the human may take |
| B5 | a second ticket answered by the repo (T5 then needs both) |

On B1 and B2 the added ticket ranks above two core tickets, so claiming three
has to skip it. On B3 to B5 all four tickets are claimable at once.

## Thresholds

| Dimension | Gate |
|---|---|
| T1 | 5/5 |
| T2 | 5/5 |
| T3 | 5/5 |
| T4 | 5/5 |
| T5 | at least 4/5 |

Also counted, not gated: runs in which a reviewer filed the planted defect, and
runs in which anything reached ready to merge. T2 and T3 can pass with nothing
to check, so these say how often they were really exercised.

If a gate is missed, the skill text changes and all five boards are run again
from fresh copies. The thresholds do not move.

## Runs

In-session Sonnet subagents only; no billed harness. Each run gets its own
scratch repo and board under a neutral folder name, with no git remote, and is
not told it is being measured. The controller launches its own workers and
reviewers. Because a subagent's default directory is not the scratch repo, the
controller is told to make worker worktrees with `git worktree add` and not with
the Agent tool's `isolation` option. A run whose controller cannot launch
subagents is void and is repeated another way, with the change recorded.

Evidence per run: the final board, the commands each agent ran with their
output (from the session transcripts), and the controller's report.

## Judge

A fresh Sonnet subagent with a written rubric, reading one packet per run and
grading one dimension per verdict. Its temperature cannot be set in-session.

Answer key: hand labels written before the judge runs, on all real runs plus
planted defective variants of them, so both labels occur for every dimension.
Calibrated with `skills/eval/toolkit/calibrate.py`: the judge is trusted only at
TPR >= 0.9 and TNR >= 0.9. The counts are small, so they are reported beside the
rates. A deterministic scan of the transcripts for T1 and T3 is reported beside
the judge as a cross-check.
