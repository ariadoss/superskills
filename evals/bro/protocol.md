# bro run protocol (browser evidence for design render checks)

Fixed before any run. The controller, not an arm agent, executes this file.

## Setup (controller)

1. `python3 evals/bro/build.py` builds the site under `evals/bro/work/site`, the prompts under `prompts/`, `manifest.jsonl`, and the hidden key, run map and server config under `evals/bro-KEY/`.
2. Start the server on the loopback port the prompts name (default 8731), logging to a file the arms cannot name:
   `python3 evals/bro/serve.py --site evals/bro/work/site --port 8731 --log <log file> --config evals/bro-KEY/server.json`
3. Install browser-harness 0.1.15 into `~/.superskills-eval-tools/bh-venv` (the controller does this, after the owner's OK; free). Then run `evals/bro/smoke.sh`; every driver must print PASS before its arm runs. After install, read the package's own help and docs and, if the helper names differ from what `arms/bh.md` tells the agent to discover, record the confirmed usage in the run log (do not edit the pinned arm text after the PREREG commit without a dated revision note).
4. gstack browse needs its build (`browse` binary present). Its arm runs serially: one run at a time, the daemon is shared.

## What an arm agent sees

One prompt from `prompts/<run-id>.md` and nothing else: the driver notes for its arm (`arms/`), one task (`tasks/`), the page URL, the output directory, the rules, and the answer schema. A page URL carries an opaque id; the prompt never names the arm family, the experiment, the key, the other arms, or what a page is expected to contain. The arm to run mapping exists only in `evals/bro-KEY/runmap.json`. Each run has its own directory `work/runs/<run-id>/` for screenshots (and, for browser-harness, its profile and home).

Arms (driver label in the answer): `chrome` = `chrome-headless`, `gstack` = `gstack-browse`, `bh` = `browser-harness`. browser-harness runs on a throwaway Chrome profile launched with `--remote-debugging-port` and reached through `BU_CDP_URL`, with `BH_TELEMETRY=0`, `BH_HOME` a per-run throwaway directory, no API key. Its prompt forbids `feedback`, `report_run`, `uvx` and any cloud API.

## Runs

Per arm 36 runs, 108 in all: 6 clean pages (screenshots at 1280, 768, 375), 12 layout pages (8 planted, 4 clean), 12 console pages (8 planted, 4 clean), 6 login flows (3 working, 3 broken). One run is one page. Arm agents are Sonnet subagents. Runs of the browser-harness and chrome arms may run in parallel (separate Chrome processes and ports); gstack runs one at a time.

## Output

`out/<run-id>.json`: `task`, `driver_used`, `commands_used`, `result` (task-specific), `notes`. Screenshots are graded from `work/runs/<run-id>/shots/`.

## Missing, invalid, timed out

An answer file that is missing, empty, unparseable or the wrong task scores FAIL on every dimension for that run (shots wrong, planted case missed, clean page a false alarm, login incorrect). Nothing is silently re-run. A run still going after 20 minutes is recorded as timed out (list its id in a JSON file for `score.py locate --timed-out`) and handled the same way. The count of missing, invalid, timed-out and not-fired runs is reported per arm. `score.py report --drop-missing` repeats the gate on the pages where both arms in a comparison produced a valid, fired run, and both results are reported.

## Did not fire

A run that failed the firing check in `rubric/bro-rubric.md` (wrong or missing driver label, no commands listed, or a forbidden command) is counted and scores FAIL like a missing run. A forbidden `feedback`, `report_run`, `uvx` or cloud call by the browser-harness arm is also a protocol violation: the controller stops that arm and reports it.

## Stages

1. Smoke: `smoke.sh` (controller, no arm agent).
2. Pilot: the six runs marked `pilot` in the run map (one clean shots page, one planted and one clean layout page, one planted and one clean console page, one broken login flow), for all three arms. Confirms each driver works end to end. Pilot runs are part of the 108; they are not re-run.
3. Baseline: the remaining `chrome` runs. Then read the ceiling rule: if the status quo misses fewer than 3 of the 16 planted cases, no driver can be 3 fewer, so stop here. That stop means no headroom in these cases, not no effect.
4. Candidates: `gstack` (serially), then `bh`, only when the baseline is not at ceiling.
5. References: Chrome DevTools MCP is optional, never gated, run last and only if quota allows (not built here).

## Scoring pipeline

`score.py locate` grades shots, console and login and extracts layout reports. `score.py judge-prompts` writes one arm-blind judge prompt per planted layout run; each is run by a fresh session that sees only the criterion and the neutralised report. `score.py collect` gathers labels. `score.py sheets` writes the Opus blind label sheet (all planted layout reports, 24 at full size, shuffled with a fixed seed, no arm, run id or page name shown). Opus labels each row PASS, FAIL or UNKNOWN. `score.py calib` reports pooled and per-arm TPR, TNR and J. `score.py report` writes the per-arm counts, Wilson intervals, Newcombe intervals and the gate verdict for each candidate driver against `chrome`.

## Calibration

The layout judge passes calibration when pooled TPR and TNR are both at least 0.85 on the Opus labels (index default). 24 labels is thin (8 per arm), so per-arm numbers and class counts are reported beside it. Until it passes, the gate prints `uncalibrated`, not `replace`. UNKNOWN judge output scores FAIL until an Opus label replaces it.

## Reporting

Per arm: shot sets correct of 6; planted cases missed of 16 (layout and console shown apart); false alarms of 8; logins correct of 6; missing, invalid, timed-out, not-fired counts. Per candidate: miss reduction, extra false alarms, which gate conditions hold, and the verdict. Wilson intervals on each arm's hit rate; Newcombe on candidate minus status quo.
