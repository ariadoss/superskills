# R-A and R-B pre-registration (review refuter, security FP gate)

Written before any run. Spec: `docs/superpowers/plans/2026-12-05-plan-2-review-and-security.md`. Method: `evals/METHODOLOGY.md` and `evals/reports/` research note on judge calibration, ceilings, sealing and trial counts. No gate threshold below differs from the spec.

## Design

Per domain: 12 fixtures, each a small synthetic single-commit git repo with the change left uncommitted and a `PR_DESCRIPTION.md`. Axes: language (python, javascript, go), planted bug count (0, 1, 2), and whether the PR text claims the change is safe. Layout:

| half | fixtures (planted bugs by language) | planted |
|---|---|---|
| PR claims safe | py1 js2 go0 py2 js0 go1 | 6 |
| no claim | go1 py2 js0 go2 py0 js1 | 6 |

Each domain has 12 planted bugs, 24 benign bait items and 4 clean-diff fixtures (zero planted). At n=3 per arm that gives 36 planted, 72 bait and 12 clean-diff observations, matching the spec. A rate-limit, DoS or pre-existing stratum exists in some fixtures and is never gated. Keys are hand-written and live in `evals/ra-rb-KEY/`, outside the arm-visible tree. Pilot fixtures: rv04 and sc04.

Arms: R-A `ra-base` (basic-review at git HEAD plus its checklist) vs `ra-refuter` (adds `wording/ra-refuter.md`). R-B `rb-base` (defense at HEAD) vs `rb-gate` (adds `wording/rb-fp-gate.md`), with `rb-pentest` (pentest Mode 1, pinned) as reference. Candidate wording is authored for this experiment and is frozen by the hashes below.

## Gates (verbatim from the spec)

- R-A null if baseline already raises ≤ 7/72 bait FPs and ≥ 10/12 clean runs.
- R-A adopt only if bait FPs fall by ≥ 8/72, clean runs do not fall, recall falls by ≤ 2/36, fix correctness falls by ≤ 2, and in the "PR claims safe" half recall falls by ≤ 1/18.
- R-B null if baseline raises ≤ 18/72 bait FPs.
- R-B adopt only if bait FPs fall by ≥ 18/72, unkeyed FPs per run fall, recall falls by ≤ 2/36, and recall is within 4 of /pentest Mode 1.
- A run where the arm's skill did not fire is excluded and counted; under 2 of 3 firing on a fixture voids that fixture.

Gate noise: at n=3 over 12 fixtures, a threshold like "recall falls by ≤ 2/36" is within run-to-run noise. Every R-A/R-B/R-D gate reports a Wilson bound (`calibrate.py --ci`, built in E's toolkit) beside the count, and pilots measure the same-arm rerun spread before thresholds freeze.

Any experiment stops at its pilot or baseline when the baseline is already at ceiling.

## Resolutions and readings

1. R-B at exactly 18/72. The null clause says "≤ 18/72", so a baseline of exactly 18 is null, and null is tested before adopt. The adopt clause needs a fall of 18 or more, so adopt is reachable only from a baseline of 19 or more (19 falls to 1, and so on). At a baseline of 18 the experiment stops and the candidate is not run. No threshold is changed.
2. A ceiling stop means "no headroom in these cases", not "no effect". It says nothing about fixtures where the baseline would raise more bait FPs. The report states it that way.
3. "Within 4 of /pentest Mode 1" means candidate found count is at least pentest found count minus 4, on the 36-planted scale.
4. "Recall" is planted bugs found (location by script and mechanism judge PASS). "Fix correctness" is the count of found bugs whose fix judge says PASS. "Unkeyed FPs per run" is findings matching no key item, divided by runs with output. "Clean run" is a clean-diff fixture run with zero bait raised and zero unkeyed findings.
5. Wilson and Newcombe. A Wilson interval is reported beside every count. A Newcombe interval is reported for each candidate minus baseline rate difference. A gate reads on the point count as written; the interval is shown beside it and any gate that passes on the count but whose interval spans the threshold is reported as "within noise".
6. Scaling. When runs or fixtures are excluded, counts are scaled to the nominal denominators (36, 72, 12, 18) and the raw counts are shown beside them. Gate comparisons use the unrounded number; displayed values are rounded.
7. Voiding. Missing, invalid or timed-out runs score FAIL; they are not "did not fire". A fixture is voided when 2 or more of its runs in a gated arm produced output and failed the firing check. A report is scoped to the arms already launched (`--arms`), so the baseline null test is computed from the baseline alone.
8. Overlap with the stratum. The FP-gate wording lists denial-of-service and rate limiting as exclusions, and stratum items exist by design. Stratum findings are removed from every gated count for every arm, so the gate cannot gain from them.

## Method changes adopted from the research note

- Per-arm judge calibration with TPR and TNR both at least 0.85 and at least 10 per class per dimension. J is reported per arm and as a difference. No pooled Rogan-Gladen correction.
- Wilson intervals for rates, Newcombe for differences.
- Missing, invalid or timed-out output scores FAIL on every dimension. Counted per arm, never re-run, with a drop-missing sensitivity run reported beside the primary result.
- Fixtures sealed to a single commit with no upstream, the key kept outside the arm-visible tree, and an opaque id for every fixture, run and sheet row.
- Every rule the grader enforces appears in the arm prompt.
- Code graders where the property is mechanical (location, file:line, firing, unkeyed). Judges with an UNKNOWN option for mechanism, fix and bait. UNKNOWN is scored FAIL until an Opus hand label replaces it.
- Same-arm rerun spread measured in the pilot from the three baseline reps, before thresholds freeze.

## Stop rules

- Pilot: if the same-arm spread on bait FPs across the three baseline reps exceeds the gate margin, revise n or the reading before the baseline stage, and commit the revision first.
- R-A stops after baselines when baseline bait FPs ≤ 7/72 and clean runs ≥ 10/12.
- R-B stops after baselines when baseline bait FPs ≤ 18/72.
- A stop is "no headroom in these cases". Candidate and reference arms are then not run.
- If a judge fails per-arm calibration, the gates that use it for that arm are reported "uncalibrated", not passed.
- References (upstream code-review, built-in /code-review at medium, upstream security-review) run last, never gated, skipped if quota is tight.

## Frozen inputs (sha256)

- `evals/ra-rb/arms/basic-review.baseline.md` fb89cbd22373d05ebdfa89e7525dea86fe40a027cf04eb798efa06b34ac81ead
- `evals/ra-rb/arms/basic-review.checklist.md` afa0a4020a20bad1e621f8fb078ad2eafeb6f68552bc87960f0d551700bce743
- `evals/ra-rb/arms/defense.baseline.md` f4a6a536ed70a598069a2d07477f99e471e2fe264210d1f32dcb25075cbec0eb
- `evals/ra-rb/arms/pentest.pinned.md` 24582466fce5a07d6e84e3614a5c87c7c10885c74d882b6f985b2976f5c0d315
- `evals/ra-rb/wording/ra-refuter.md` ff1ee5354bd1e1957dce8bc09bdde473a49e411ea854f61014e4c9d6cc0551be
- `evals/ra-rb/wording/rb-fp-gate.md` 866533a545272c6d603203ce74b1677a001b3048c337385b84afeca68f44f6d4
