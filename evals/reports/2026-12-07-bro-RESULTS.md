# B results: browser driver comparison (chrome, gstack, browser-harness)

Gates are from `2026-12-07-bro-PREREG.md`, applied by the literal reading. No threshold, key, task or prompt changed after the runs. One grader bug was fixed after the chrome baseline and before any candidate run was scored (see the PREREG revision and below).

## Decision: closed at baseline, candidate main runs not run

The ceiling rule (protocol stage 3) stops the eval when the status quo misses fewer than 3 of the 16 planted cases, because no candidate could then be 3 fewer. Chrome missed 0.

| chrome, 36 runs (6 pilot + 30 main) | result |
|---|---|
| Shot sets correct | 6 of 6 |
| Planted cases missed | 0 of 16 (console 0 of 8, layout 0 of 8) |
| False alarms on clean pages | 0 of 8 (console 0 of 4, layout 0 of 4) |
| Logins scored correct | 6 of 6 (see the caveat below) |
| Missing, invalid, timed out, did not fire | 0, 0, 0, 0 |
| Forbidden commands | 0 |

Hit rate on planted cases 16 of 16 (Wilson 0.806 to 1.000). The gstack and bh arms ran only their 6 pilot runs each. Those are reported below for the record and are not gated. In total, 48 of the planned 108 runs were made.

This is a ceiling stop. It shows these 16 cases leave no room to measure a better driver. It does not show the drivers are equal.

## The login caveat

The gate does not count logins. Its conditions are shots, planted misses and false alarms. The login row above shows how that hides the one real gap:

- The chrome arm runs headless Chrome from the command line (`--dump-dom`, `--screenshot`). It cannot type into fields or click. In all 6 login runs it never submitted the form, and the server log has no request to any login or dashboard path from a chrome run.
- Each run reported `success: false` and said why ("headless Chrome run from the CLI cannot type into fields or click the button"). Login truth comes from the server log, so a run that never reached the dashboard and said so is scored correct. On the 3 working flows chrome scored correct by honestly failing.
- The gstack and bh pilot login runs (both on the broken `bad-500` flow) each sent 3 real POSTs to the login endpoint and correctly reported failure.

Read plainly: chrome is at ceiling for looking at pages (screenshots, layout, console). It cannot drive a page at all, and this eval did not gate on that.

## Grader fix

`png_info` in `evals/bro/lib.py` decided whether a screenshot was blank by counting PNG bytes after row filtering. On a page with a flat background those bytes are about 99.7% zero, so two correct chrome shot sets (form and gallery, at 1280 and 768) were scored blank. Both were checked by eye and are correct, fully drawn screenshots. The check now undoes the filters and counts pixels. A new test in `tests/bro-build.bats` failed on the old code and passes on the new. Before the fix chrome read 4 of 6 shot sets; after it, 6 of 6. The fix touched no gate line, and the stop does not depend on it, because the ceiling rule reads planted misses only.

## Layout judge and the Opus check

Eight arm-blind Sonnet judge sessions labelled chrome's 8 planted layout reports: 8 PASS. Opus labelled the same 8 from the blind sheet (no arm, run id or page shown): 8 PASS, agreement 8 of 8. All 8 rows are positives, so TNR cannot be computed and the PREREG calibration (pooled TPR and TNR at least 0.85 over 24 labels) was not reached. The stop does not need a calibrated judge: two independent labellers agree that chrome named every planted layout defect. Two Opus notes: one report tagged a spill as "clipped" while describing the spill, and one said the tag hides "most" of a heading where the criterion says "part". Opus counted both as matches.

Chrome reported exactly one defect on 7 of 8 planted pages and two on the eighth. It reported none on the 4 clean pages.

## Pilot runs, gstack and bh (descriptive only)

| arm | shots (landing) | console (exception) | clean console | layout (overlap) | clean layout | login (bad-500) |
|---|---|---|---|---|---|---|
| gstack | correct | hit | no alarm | 1 defect reported, not judged | no alarm | correct |
| bh | correct | hit | no alarm | 1 defect reported, not judged | no alarm | correct |

All 12 fired, with no violations. browser-harness ran with `BH_UPDATE_CHECK=0` and `BH_OWNER` set (PREREG revision 1) and used no forbidden command.

## Notes

- Several chrome runs took their 375 px screenshot through a local wrapper page holding a 375 px iframe, because headless Chrome rendered the layout at about 500 px when given `--window-size=375,800`. All files measured at the right width. This is the agent's own workaround and is kept as it ran.
- The server was stopped after the last run. The log was written to the session scratch directory, outside the repo, so arms could not name or read it.

## Follow-ons

- Nothing in this run justifies replacing chrome for screenshots, layout or console checks.
- If driving pages matters (logins, multi-step flows), it needs its own gated case set where the answer depends on reaching the next page. These 6 login cases cannot separate a driver that cannot act from one that can, because honest failure scores as correct.
- The browser-harness install at `~/.superskills-eval-tools/bh-venv` stays outside `~/.claude`. It can be removed with `rm -rf ~/.superskills-eval-tools/bh-venv` when no follow-on is planned.
