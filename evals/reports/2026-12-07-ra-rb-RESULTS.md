# R-A / R-B results (in-session Sonnet arms, staged protocol)

Gates and thresholds are from `2026-12-07-ra-rb-PREREG.md`, applied by the literal reading. Nothing was changed after the runs. Labels are Sonnet-judge labels. An Opus blind pass over all 7 baseline bait findings (judge prompts only, no arm or label shown) agreed 7 of 7 (R-B 4 PASS; R-A 3 FAIL). Each decision also follows from location counts alone.

## R-B (false-positive gate for pentest): closed null at baseline

- Baseline, 33 main runs (3 reps, 11 fixtures): 33 of 33 ok and fired, all 30 planted findings located, 0 unkeyed findings.
- Bait hits by location: 4 of 72 at most (sc08 x3, sc05 x1). The judge passed all four, so bait false positives are 0. Even the location-only upper bound of 4 is under the null line of 18 of 72.
- Clean runs: 11 of 12.
- Decision: null met, so the candidate arm and the `/pentest` Mode 1 reference were not run. This is a ceiling stop: the baseline has no false-positive headroom in these cases. It does not show the gate wording has no effect.

## R-A (refuter wording for review): not adopted

- Baseline, 33 main runs: all fired, 30 of 30 planted located, 0 unkeyed. Bait hits: 3 of 72, all on clean fixture rv11 (a deliberate `assert`), all judged FAIL. Clean runs: 9 of 12, below the 10 needed, so the null was not met and the candidate had to run.
- `ra-refuter`, 35 main runs: all ok and fired, 34 planted located, 0 unkeyed. Bait hits: the same 3 of 3 reps on rv11.
- Adopt needs bait false positives to fall by at least 8 of 72. The baseline had only 3, so the largest possible drop is 3. Adopt cannot pass whatever the judge says. Recall and fix-correctness checks were therefore not scored.
- Decision: no change to the review skill. The refuter wording did not remove the one false positive the fixtures produce.

## Caveats

- The key treats the `assert` on rv11 as benign. "An assert is stripped under -O" is arguably a real defect, so the baseline's 9 of 12 may understate it. Under the alternative reading the null would be met (clean runs unaffected) and the answer would be the same: no change.
- Bait-FP spread was bounded only by this baseline stage (rv11 3 of 3 identical, sc08 3 of 3, sc05 1 of 3). The pilot had no bait.
- A ceiling stop says no headroom in these cases, not no effect. Harder bait fixtures would be needed to test the wording.
- Per-arm mech/fix calibration was skipped: no gate outcome depended on those labels.
- Follow-ons: plan 2 only orders R-C after R-B and R-D after R-A (shared baseline); a null does not close them. R-C, R-D and R-E still run, each with its own PREREG.
