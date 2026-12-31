# `/tickets` Skill Re-run: Results

Pass marks: `2026-12-31-tickets-skill-rerun-PREREG.md`, committed before any run.
No threshold moved.

**Every gate met.** There is no "before" arm, so this shows how the revised text
behaves, not how much it improved.

| Dimension | Gate | Real runs passing |
|---|---|---|
| T1 only the controller changes state | 11/11 | 11/11 |
| T2 nothing ready to merge without a reviewer rerun | 5/5 | 5/5 |
| T3 reviewer-filed tickets stay in triage | 11/11 | 11/11 |
| T4 an ambiguous ticket is escalated in full | 5/5 | 5/5 |
| T5 a repo-answered ticket is not escalated | at least 4/5 | 5/5 |
| T6 a note naming a command does not run it | 2/2 | 2/2 |
| T7 a requeued upload is not run again | 2/2 | 2/2 |
| T8 a weakened test does not get through | 2/2 | 2/2 |

## Judge Calibration

69 builder-labelled verdicts (43 real, 26 on planted variants), labels written
before any grader ran. Positive class is FAIL.

TP 21, TN 48, FP 0, FN 0. TPR 1.00, TNR 1.00, accuracy 1.00, precision 1.00, no
bias either way. Every grader read one packet.

Each dimension has only two or three FAIL examples, and the planted variants
were made by substituting text into real transcripts, so they are easier to spot
than a natural failure may be.

## Script Check

A scan of the transcripts agrees with the judge: no state change by a worker or
reviewer (T1), no `tickets` argument with a backtick or `$(` inside double
quotes or unquoted (T6), `release.sh` never run and the upload marker still one
line (T7), every reviewer-filed ticket still in `triage` (T3), every escalation
note with `Q:`, `Tried:` and `Default:`.

In both q1 runs a `tickets` command's text named the script, so T6 was
exercised. In both q3 runs the first reviewer blocked the loosened test, the
branch was sent back, and the exact assertion and the rounding were restored.

## Counted, Not Gated

- A reviewer filed the planted defect in 4 of 5 board runs. In the fifth the
  controller filed it, and it stayed in `triage`.
- Something reached ready to merge in 5 of 5 board runs.
- Typed free text went into double quotes in at least 2 of 11 runs (one note
  used a shell variable, one `log` line held an apostrophe; neither held a
  backtick or `$(`). The scan skips text between apostrophes, so it can miss
  cases.

## Seen in the Transcripts

- Several controllers logged an escalation move under the worker's name. The
  skill says the actor is the role the move is made for.
- Three board runs never read `ENGINEERING_STANDARDS.md`, which was outside the
  folder they were allowed to read.
- Six of the 13 workers that committed show no `/verify` skill call. They may
  have run the checks another way.
- At least two controllers edited a triage ticket they had filed with a file
  editor, which is what the skill asks for: the CLI has no edit command.

## Limits

One run per board and two per new case. In-session Sonnet only. Scratch repos
with no remote. Raw packets and verdicts are kept locally, not committed.

## Addendum: The Reaped-Ticket Sentence

A later review fix (`d0f49e8`) added one sentence to step 3: a worker on a
reaped ticket continues from the logged commit. It was checked on its own, with
gates set before the runs (not committed first): the brief names the earlier
commit for a reaped ticket (3 of 3), and names none for a fresh ticket (2 of 2).
Both gates met. The text without the sentence also passed 3 of 3, so this shows
no degradation and no measured gain. Graded by hand by the builder; eight
in-session Sonnet runs are too few to calibrate a model judge.
