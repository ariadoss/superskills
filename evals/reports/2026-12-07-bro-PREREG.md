# bro pre-registration (browser evidence for design render checks)

Written before any run. Spec: `docs/superpowers/plans/2026-12-05-plan-4-eval-tooling-and-browser.md`, section B. Method: `evals/reports/2026-12-07-eval-method-research.md`, "Method changes for our evals". No gate threshold below differs from the spec.

## Question

Should the design render checks keep `chrome --headless`, switch to gstack's browser, or switch to browser-harness 0.1.15 on a throwaway profile with telemetry off?

## Design (verbatim from the spec)

Arms: today's `chrome --headless`, gstack's browser, browser-harness on a throwaway profile with telemetry off (needs the owner's OK to install `browser-harness==0.1.15`; free). Chrome DevTools MCP optional.

Per arm: screenshots at 1280/768/375 on 6 clean pages; 8 planted + 4 clean layout pages; 8 planted + 4 clean console-error pages; 3 broken + 3 working local login flows. Viewport, console and login are script-graded; layout by an arm-blind judge calibrated on 24 hand labels.

## Gate (verbatim from the spec)

**Gate:** a new driver replaces the status quo only with all six screenshot sets correct, ≥ 3 fewer misses on the 16 planted cases and ≤ 1 extra false alarm. A tie keeps the status quo. gstack's browser arm runs serially.

## Design as built

- Fixtures are static local pages with inline CSS and script, served by `evals/bro/serve.py` on a loopback port. Page ids are opaque. 6 clean pages (screenshots), 12 layout pages (8 planted defects, 4 clean), 12 console pages (8 planted, 4 clean), 6 login flows (3 working, 3 broken). The hidden key (planted defect text, expected console tokens, login kind) is in `evals/bro-KEY/`, outside the arm-visible tree.
- Layout defects: horizontal overflow at 375, horizontal overflow at 768 only, a tag overlapping a heading, clipped text in a fixed-height box, a fixed bar covering the page title, a button label spilling out of its button, a squeezed article column at 375, nav links overlapping the logo at 375. Console errors: uncaught exception, failed fetch (404), undefined reference, unhandled rejection, `console.error` call, JSON parse error, missing script file (404), a late error in a timer. Login breakages: a click handler that is never defined, a server 500, a redirect to a path that does not exist. Working flows: a fetch login, a two-step login, a plain form post.
- One run is one page, per arm: 36 runs, 108 in all. Pilot: 6 pages per arm marked in the run map.
- Arms: `chrome` (Chrome headless as design skills use it today), `gstack` (browse binary, serial), `bh` (browser-harness on a throwaway Chrome profile with `--remote-debugging-port` and `BU_CDP_URL`, `BH_TELEMETRY=0`, `BH_HOME` a throwaway directory, no API key; the prompt forbids feedback, report_run, uvx and any cloud API). Chrome DevTools MCP is optional and not built.
- Screenshots, console and login are script-graded; layout by an arm-blind judge (one binary dimension, UNKNOWN allowed) calibrated on 24 hand labels. Who labels the 24 is not set by the spec; the controller runs it as an Opus blind sheet, as in the other kits.

## Resolutions and readings

1. "All six screenshot sets correct" is read literally: the candidate driver must get all 6 pages' sets (each of 1280, 768, 375) right. The status quo's own screenshot score is not a condition. Alternative reading: the candidate must be at least as good as the status quo; not used.
2. "Misses on the 16 planted cases" are the 8 planted layout pages not hit plus the 8 planted console pages not hit. A failed run (missing, invalid, timed out, did not fire) is a miss. Login is reported and is not in the gate.
3. "Extra false alarm" is candidate false alarms minus status quo false alarms, over the 8 clean pages (4 layout, 4 console). A failed run on a clean page counts as a false alarm (it fails every dimension). Gate: `extra <= 1`.
4. "At least 3 fewer misses" is status quo misses minus candidate misses, at least 3. If the status quo misses fewer than 3 of the 16, no driver can reach it: the experiment stops after the baseline. A ceiling stop means no headroom in these cases, not no effect.
5. A tie keeps the status quo: the verdict is `replace` only when all three conditions hold. Anything else, including a candidate that is better on misses but fails a screenshot set, is `keep status quo`.
6. Two candidates are each compared with the status quo; the gate is per candidate. If both pass, the one with more fewer-misses wins; a further tie goes to gstack (already in the repo).
7. Layout judge calibration: pooled TPR and TNR both at least 0.85 (index default) on 24 hand labels, which are the 8 planted layout pages by 3 arms. Per-arm TPR, TNR and J are reported but at 8 labels per arm they cannot meet the 10-per-class bar; the method note's per-arm rule is therefore met in reporting only. Until calibration passes the gate prints `uncalibrated`, never `replace`. UNKNOWN scores FAIL until an Opus label replaces it.
8. Wilson intervals are reported on each arm's hit rate over the 16 planted cases and Newcombe intervals on candidate minus status quo. The gate reads on point counts as written; at n=16 the intervals are wide and are shown so that a pass inside noise is labelled as such.
9. Missing, invalid or timed-out output scores FAIL everywhere, per arm, never re-run. The sensitivity run (`score.py report --drop-missing`) keeps only pages where both arms of a comparison produced a valid, fired run; both results are reported.
10. Screenshot width is graded literally: the PNG width must equal the requested viewport width at device scale factor 1. The design guidance says headless Chrome cannot go under about 500px; a current Chrome writes a 375-wide PNG with `--window-size=375,800`, so the status quo arm is not handicapped by a PNG-width failure unless the agent itself fails to do it.
11. Serial rule: gstack runs one at a time (shared daemon). It is a scheduling rule, not a scored dimension.

## Stop rules

- Smoke test first (`evals/bro/smoke.sh`, controller): a driver that cannot take one screenshot of a fixture does not run.
- After the baseline, stop when the status quo misses fewer than 3 of the 16 planted cases (no headroom in these cases).
- A browser-harness run that calls feedback, report_run, uvx or any cloud API is a protocol violation: stop that arm and report it.
- If the layout judge fails calibration, the layout half of the gate is reported "uncalibrated", not passed.
- If a candidate replaces the status quo, that is the finding to act on. If the gate does not pass, the status quo stays, with at most a one-line pointer to gstack's `console --errors`.

## Frozen inputs (sha256)

- `evals/bro/arms/chrome.md` 05503e3acbc6f05acae95caf87078875c738a1548294b845737d3cff18954556
- `evals/bro/arms/gstack.md` 90d2f9ebb0f4da53258a9c9fdf2a17e05eb77aaf8931d92a5f860254e8547be6
- `evals/bro/arms/bh.md` 09faa81ef6dbc69a17ca23f39feb63cacae30d45ade1ddda7e42014caead1865 (revised 2026-12-07, see below; was 2bc2f5e866b54ffe4a7290f23e84bb50864e32f27269c42ad6add7efdb634c29)
- `evals/bro/tasks/shots.md` 635e203c4557506c50f827dad13a97931acf550051122d75837badadb4aec00c
- `evals/bro/tasks/layout.md` d7a409f45586bf4471555fa1353304420c60a3193991891bf73e6585f5ad4cfc
- `evals/bro/tasks/console.md` dd06224b3f6f8c4acf1304355fdeb522bc27f4f3b0637c80674b430efffa68de
- `evals/bro/tasks/login.md` a0adccce48a177b8d33560ebcb3b6e59b68cff9cd805dbd5904c7f8b510141b9
- `evals/bro/judges/layout.md` b4e9a345f7fc302bd23c3c61147325ee0228aa55462c7146338f04b95b7e2c5c
- `evals/bro/rubric/bro-rubric.md` 8d22a41416522336228c00f56d77993c6b37fc00cc94fe4b500f9ee7fb820959
- fixture site tree (all page files, `site_sha256` in the key) 00149d1e5a4eb78574fa3650bb67531140bba46750f8a16c60b96d5b6fecf6ed

## Revision 2026-12-07, before any comparative run

After installing browser-harness 0.1.15, two isolation lines were added to `evals/bro/arms/bh.md`. Nothing measured changed: no task, page, judge, rubric or threshold.

- `BH_UPDATE_CHECK=0`. Without it the tool queries PyPI for a newer version on every call and prints an upgrade hint that tells agents to run `--update`.
- `BH_OWNER` set to the run's throwaway home. Without it a subagent shares its parent session's browser tabs.

The smoke script's screenshot helper was also corrected from `screenshot` to `capture_screenshot`, the 0.1.15 name. With that fix all three drivers pass `evals/bro/smoke.sh`.

## Revision 2026-12-07, after the chrome baseline, before any candidate run was scored

The blank-screenshot check in `evals/bro/lib.py` (`png_info`) was wrong. It counted the PNG's bytes after row filtering, and on any page with a flat background those bytes are almost all zero, so it called real pages blank. Under it, 2 of the 6 chrome shot sets (form and gallery, at 1280 and 768) failed although every file was a correct, fully drawn screenshot (checked by eye).

The check now undoes the row filters and counts pixels: an image is drawn when more than 0.5% of its pixels differ from the most common one. A new test in `tests/bro-build.bats` builds screenshot-like RGB images with Sub and Up filters; it failed on the old code and passes on the new. The fix applies to every arm alike. No task, page, judge, rubric, threshold or gate line changed. The chrome baseline was scored once under the old check before the fix; the results report the corrected numbers and names this change.
