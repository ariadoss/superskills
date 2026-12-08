# D-C results (playground-style tweak panel vs design-prototype's current step 5)

PREREG: `evals/reports/2026-12-07-dc-PREREG.md`. Kit: `evals/dc/`, hidden key `evals/dc-KEY/`. All 16 builder runs and all 16 reproducer runs were in-session Sonnet subagents; the frozen inputs still match the PREREG hashes. Scoring is code only (`evals/dc/score.py report`); there is no judge, so no calibration step applies.

## Verdict: adopt (within noise)

Gate: the copyable instruction names only changed values and reproduces the page in at least 7 of 8, against current.

| Arm | Pass | Wilson 95% | Names only changed values | Reproduces | Fired / wired |
|---|---|---|---|---|---|
| current | 0/8 | [0.000, 0.324] | 0/8 | 8/8 | 8/8 / 8/8 |
| candidate | 7/8 | [0.529, 0.978] | 7/8 | 8/8 | 8/8 / 8/8 |

Newcombe interval on candidate minus current: [0.401, 0.978]. The candidate is clearly better than current. It meets the 7/8 point count, but its Wilson interval spans 7/8, so per reading 8 the pass is reported as within noise. The drop-missing sensitivity report is identical (no run was missing, invalid or unfired).

The baseline did not hit the ceiling (current 0/8), so the candidate ran as planned.

## What failed and why

- **Current, 8 of 8 fail on names.** Every current page wrote a hand-off, and every hand-off reproduced the page, but each one listed every setting, changed or not. That is what the current step 5 implies: it asks for no hand-off at all, so builders dump the full state. Reproduction alone was never the problem.
- **Candidate, 1 of 8 fails (`analytics-dashboard`).** The instruction rendered the density change as a pixel value ("12px (was 18px)") instead of naming the keyed value `compact`. The page still reproduced. Under reading 2 the changed control's new value was not named, so this counts as a fail. A reader could argue the px value is an equivalent name; we did not take that reading.
- Label mentions of unchanged controls without their values (reported, not gated) appear in all 8 current runs and in 1 candidate run (`pricing`, the `headline` label).

## Run hygiene

- Two candidate reproducer prompts (`p34ff6a66bf`, `pedcf1b4619`) were missed in the first launch wave and launched later from the same frozen prompts. Each ran once and has no re-runs. Both reproduced.
- No run called the Skill tool or read the key.
- **Side effect outside the repo:** one candidate builder subagent found a running Electron app with a remote-debugging port (9333) and used it to load its prototype. It wrote the localStorage key `dotsync-tweaks-v1` into that app's profile and reloaded the app. The run's scored output is unaffected, because capture uses its own fresh headless profile. The app may need a reload or that key removed.

## Applied

`design-skills/design-prototype/SKILL.md` step 5 is replaced with the frozen candidate wording (`evals/dc/wording/step5-playground.md`), byte for byte. `tests/dc-build.bats` and `tests/export-design.bats` pass. The public `ariadoss/design-skills` export is not regenerated or pushed here; that waits for the owner's push decision.

## Limits

- n=8 per arm, one run per task. Every interval is wide.
- The tasks fix five controls and a known harness contract; pages with free-form panels may behave differently.
- Presets (3 to 5 in the new wording) were not scored.
