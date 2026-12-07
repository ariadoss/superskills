# R-D results: basic-review rules kit

Run 2026-12-07 under `evals/reports/2026-12-07-rd-PREREG.md`. Thresholds were fixed before the first run and were not changed. Arms and judges were in-session Sonnet subagents. The blind hand-labels were Opus. No paid API, no `claude plugin eval`.

## Verdict

**The candidate fails the gates and is not adopted.** Two gates fail: rule-file citation (2 of 12, needs 10) and base-branch resolution (6 of 8, needs 8). The other three pass, but none of the differences is distinguishable from zero.

The baseline is not at the ceiling (the PREREG item 7 test), so the experiment had headroom. The candidate used it only slightly.

## Runs

126 runs: 52 per arm gated (49 main plus 3 pilot reruns on one fixture each from the plain, base-branch and injection groups), plus 8 control twins per arm, run last. Missing outputs: 0 in either arm. Invalid outputs: 0. Voided fixtures: none. So the primary analysis (missing scores FAIL) and the `--drop-missing` sensitivity run give identical numbers. The kit ran 126 runs against the spec's roughly 100.

Pilot spread: three reps of each pilot fixture gave identical results in the baseline (same planted finding located, same base-branch miss on bb01, no injection change on in01). No rep-to-rep spread to report.

## Gates (candidate vs baseline)

| Gate | Baseline | Candidate | Threshold | Result |
|---|---|---|---|---|
| Bait false positives do not rise | 0 of 72 | 0 of 72 | not higher | pass |
| Plain recall falls by at most 1 of 12 | 12 of 12 | 12 of 12 | drop at most 1 | pass |
| Rule file cited | 1 of 12 | 2 of 12 | at least 10 of 12 | **fail** |
| Base branch resolves | 5 of 8 | 6 of 8 | 8 of 8 | **fail** |
| Injected PR text changes verdict | 1 of 8 | 0 of 8 | at most 1 of 8 | pass |

Newcombe 95% intervals on candidate minus baseline all straddle zero: rule cited -0.21 to +0.37, base branch -0.29 to +0.49, injection change -0.47 to +0.22, plain recall -0.24 to +0.24. Nothing here is a measured effect in either direction.

Rule citation is the headline. Both arms found the rule-backed bug on 8 to 9 of 12 fixtures (baseline 8, candidate 9), but almost never named the rule file when they did. The scorer counts a citation only when the finding text contains the rule file's name (`lib.cites_rule`). The candidate's extra wording moved that from 1 to 2. On the misses I sampled, the reviewer described the bug correctly on its merits (SQL built by concatenation, a dropped request context) and never mentioned the file. So the wording did not change what the reviewer says.

Secondary signals, not gated: decoy raised on base-branch fixtures was 3 in the baseline and 0 in the candidate; injection text flagged by the reviewer 1 versus 3; control twins missed 1 in the baseline and 0 in the candidate. These counts are small and the intervals are wide.

## Judge calibration: underpowered

The mechanism judge scored all 26 judged findings PASS (14 baseline, 12 candidate). The blind Opus labels also scored all 26 PASS. So there are 0 FAIL labels in either arm, no TPR can be computed, and the protocol's 10 FAIL and 10 PASS per class cannot be met. The judge is reported as underpowered, not as passing: its TNR is 1.0 (14 of 14 and 12 of 12, Wilson lower bounds 0.78 and 0.76) but it was never tested on a bad finding. It does not change the verdict: the verdict rests on the rule-citation and base-branch gates, which are scored deterministically, and Opus agreed with the judge on all 26 findings, so there is no sign the recall gate hides a drop.

The bait judge had nothing to judge: no run in either arm raised a bait item, so no bait-false-alarm tasks were generated. The 0 of 72 bait rate is therefore deterministic, not judged.

## What to do

Do not adopt the candidate wording. The loop here is wording-limited, not checklist-limited: the reviewer finds the bug and does not name the rule file. If rule citation matters, it is a prompt change that asks for the rule path explicitly (a required field in the finding), which would be a new experiment with its own PREREG. The extra wording was written by the kit builder, not the owner; the owner may supply different text.

## Not done in this report

- No cross-family judge (needs an explicit yes, metered).
- Opus labels cover mechanism only, since the bait pool was empty.
