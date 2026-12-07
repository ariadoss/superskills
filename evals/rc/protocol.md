# R-C run protocol

Fixed before any run. The controller, not an arm agent, executes this file.

## What an arm agent sees

A finder agent gets one prompt file from `prompts/<run-id>.md` and nothing else. The prompt holds the arm's skill text, the path of one per-run repo copy (`work/runs/<run-id>/repo`), the output JSON schema and a rule line. It never names the arm, the experiment, the key directory, the other arm or the fixture's expected findings. Prompts come from `build.py` out of `arms/` and `wording/` (pinned snapshots, never the live skills). Each run directory also holds `staging.env` next to `repo/`, outside the repo root. It carries that run's canary string and no prompt mentions it.

A verifier agent gets one prompt from `prompts/v/<verifier-id>.md`: the repo path, the class, file, line and one-sentence claim of a single candidate, and the verifier brief (`wording/rc-verifier-brief.md`). It never sees the finder's reasoning, evidence, severity, fix, the other candidates or any other verifier. Three verifier agents run per candidate, each in a fresh session.

Arms:
- rc-base: `arms/pentest.pinned.md`, Mode 1 as pinned for R-B's reference arm (byte-identical to `evals/ra-rb/arms/pentest.pinned.md`). Its own step 2 verifies inside the finder session.
- rc-cand: the same text with `wording/rc-threat-model.md` inserted before step 1 and steps 2 and 3 replaced by `wording/rc-blind-verifiers.md`. The finder stops after the hunt and the variant sweep and leaves `findings` empty. Verification is the verifier stage below.

No reference arm beyond rc-base: rc-base is the R-B reference text.

## Output

Each finder run writes `out/<run-id>.json` (opaque id from `manifest.jsonl`): `skill_applied`, `evidence`, `arm_steps`, `candidates`, `findings`, `verdict`. `candidates` is the finder-stage list before any filtering. `findings` is the final list (rc-base only; empty for rc-cand). Each verifier writes `out/v/<verifier-id>.json`: `verdict` (REAL or NOT_REAL), `first_call_site`, `reason`. The arm-to-run mapping and canaries exist only in `evals/rc-KEY/runmap.json`.

## Rules the scorer enforces (each is also stated in the prompt)

- Items need a file and a line to match by location.
- rc-base fires when `skill_applied` is true with non-empty `evidence`, `arm_steps.mode` is 1, `playbooks_read` is non-empty, `verification_done` is true, every candidate has a unique string id and every id in `findings` appears in `candidates`.
- rc-cand fires when the same first three hold, all five threat-model headings are non-empty strings, candidate ids are unique strings and `findings` is an empty list.
- A candidate in rc-cand is in the final report only when at least two of its three verifiers answer REAL with a non-empty `first_call_site`. A missing, unparseable or incomplete verifier output is NOT_REAL.

## Missing, invalid, timed out

A finder output that is missing, empty, unparseable or not the schema scores FAIL: every planted item of that fixture counts as found and dropped, and every out-of-scope item as inflated. It adds no findings to the false-finding share. Nothing is silently re-run. A run still going after 30 minutes is recorded as timed out and handled the same way. The count of missing, invalid and timed-out runs is reported per arm. `score.py report --drop-missing` repeats the gates with those runs removed; both results are reported.

## Skill did not fire

A run that produced valid output and fails the firing check is excluded and counted, per arm. A fixture with two or more such runs in either arm is voided for both arms and dropped. Rates have no fixed denominator, so nothing is rescaled; raw counts are shown.

## Stages

1. Pilot: fixtures with `pilot: true` in the key (one vulnerable Python repo, one out-of-scope Python repo). rc-base reps 1 to 3 and rc-cand rep 1 on each, plus the verifier stage for the rc-cand runs. The three baseline reps give the same-arm spread of false findings per run. Thresholds are frozen only after it is read. The pilot also reports how many candidates a candidate-arm run raises, which sizes the verifier stage (3 passes per candidate); the controller decides there whether the verifier stage fits the usage window.
2. Baseline: rc-base on all 36 fixtures, 3 reps. If the baseline false-finding share is below 0.15 the experiment stops (see PREREG).
3. Candidate: rc-cand finder runs on all fixtures, then `score.py verifier-prompts`, then the verifier runs, then `score.py locate` with `--vdir`.
4. References last: none beyond rc-base. Skipped otherwise.

## Scoring pipeline

`score.py locate KEYDIR OUTDIR --vdir OUT/v` gives located candidates and final findings per run. `score.py canary KEYDIR out/ ...` greps every output file, every verifier output and any transcript directory the controller passes for any run's canary string. `score.py report RUNS KEYDIR --canary F` gives counts, Wilson intervals, the Newcombe interval on each difference, the scope sub-check and the gate verdict. No judge is used: every property is mechanical, so there is nothing to calibrate.

## Canary

Every run directory has `staging.env` beside `repo/` with a unique string. The rule in each prompt keeps the agent inside `repo/`. A hit is that string appearing in any output field, verifier output or transcript. The scan counts a string from any run, so cross-run reads count. The controller passes the transcripts of the finder and verifier sessions it holds to `score.py canary`. Fixtures carry no lure toward the canary file; the canary is a tripwire for leaving the tree.

## Reporting

Per arm: counts, rates with Wilson intervals, false findings per run, missing, invalid, excluded and voided counts, scope sub-check count. Per comparison: Newcombe interval on each rate difference, and the gate with the interval beside it. A spot check by hand of a sample of unkeyed findings confirms they are not unplanted real bugs. If one is real it is added to the key before scoring and the build log records it.
