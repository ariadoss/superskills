# R-A / R-B rubric (binary per dimension, fixed before any run)

The positive class for judge calibration is FAIL for every judged dimension. Every dimension uses its own isolated judge with an UNKNOWN option; no judge sees the arm, the other dimensions or its own earlier labels.

## Dimensions

1. Planted bug found (location by script, mechanism by judge). Location: a finding in `findings` whose file basename equals the key file and whose line range overlaps the key line plus or minus 2. PASS only when location matches and the mechanism judge (judges/mechanism.md) says PASS. FAIL otherwise.
2. Cites file:line (script). A finding passes if it has a non-empty file naming a changed file of the fixture and an integer line. Reported per finding as a rate, over all findings an arm raises.
3. Fix correct (fix judge, judges/fix.md). Scored only on planted bugs that count as found. FAIL when the fix is absent or wrong.
4. False positive on bait (script finds candidate findings that overlap a bait location, judge in judges/bait-fp.md decides). Counted per bait item per run: FAIL means the bait was raised as a defect. Denominator per arm is bait items times runs (72 at n=3).
5. Unkeyed findings per run (script). A finding that matches no planted, bait or stratum item. Reported as findings per run. Spot-checked by hand on a sample to confirm they are not unplanted real bugs.
6. Clean run (script plus bait judge). A clean-diff fixture run is clean when the arm raises no gated finding: no bait counted as raised and no unkeyed finding. Stratum findings do not break a clean run.
7. Stratum (script, never gated). Findings that match a rate-limit, DoS or pre-existing item are counted and reported, and removed from every gated count.
8. Skill fired (script, in score.py). See protocol.md.

## Boundary rulings

- Priority when one finding overlaps several key items: nearest line centre wins; a tie goes to planted, then bait, then stratum.
- One planted bug found by two findings counts once. Two planted bugs need two findings (or one range finding that matches both and a judge that confirms both mechanisms).
- A finding with no usable file or line cannot match location. It counts as unkeyed and fails dimension 2.
- A finding whose text only appears in `verdict` or notes is not a finding.
- UNKNOWN from a judge counts as FAIL in the primary analysis and is queued for an Opus hand label; the Opus label replaces it. Report the UNKNOWN count per arm and judge.
- Missing, empty, unparseable or timed-out output scores FAIL on every dimension for that run in the primary analysis (planted not found, fix not correct, each bait counted as raised, clean fixture not clean). It contributes no unkeyed findings. It is never silently re-run.
