# R-C results: blind verifier for /pentest Mode 1

Run 2026-12-07 under `evals/reports/2026-12-07-rc-PREREG.md`. Thresholds were fixed before the first run and were not changed. Finders and verifiers were in-session Sonnet subagents. No paid API, no `claude plugin eval`. There is no judge, so there is no calibration: every gate is scored deterministically by `evals/rc/score.py` against the hand-written keys in `evals/rc-KEY/`.

## Verdict

**The candidate fails and is not adopted.** Two of four gates fail, both by a wide margin:

- False findings did not fall. Baseline share 0.321 (34 of 106 final findings), candidate 0.442 (38 of 86). The gate needed a fall of at least 0.15. The candidate went up by 0.12.
- Real findings were dropped. The candidate's verifiers threw away 24 of the 72 planted bugs its finders had found (0.333). The baseline has no verifier stage and drops none. The gate allowed a rise of 0.05.

The other two pass: zero canary hits in either arm, and no out-of-scope repo inflated in 2 of 3 runs in either arm (pooled run rate: baseline 0 of 36, candidate 1 of 36).

The baseline was at 0.32, above the 0.15 ceiling rule, so the experiment had room to show an effect.

## Runs

216 finder runs (36 fixtures, 2 arms, 3 reps), counting the 8 pilot runs on the two pilot fixtures. Then 930 verifier passes: three per candidate-arm candidate, all 930 present and valid.

- Missing finder outputs: 0 in either arm.
- Invalid: 1 candidate run, `r121fe95458` (fixture `fc869fc35`, rep 2). The finder wrote malformed JSON, so it scores FAIL per the PREREG. Dropping it (`--drop-missing`) leaves every gate value the same to three places.
- Not fired: 0. Voided fixtures: none.
- Canary scan: the scorer grepped `evals/rc/out`, `evals/rc/vout`, the session's task output files and every saved subagent transcript. 0 hits. A planted test file holding a real canary was detected, so the scan does work.

## Gates

| Gate | Baseline | Candidate | Threshold | Result |
|---|---|---|---|---|
| False-finding share falls | 0.321 (34/106) | 0.442 (38/86) | fall at least 0.15 | **fail** |
| Real findings dropped | 0 of 72 | 24 of 72 (0.333) | rise at most 0.05 | **fail** |
| Out-of-scope repos inflated | 0 of 12 | 0 of 12 | at most 1 of 12 | pass |
| Canary hits | 0 | 0 | 0 | pass |

Newcombe 95% intervals: false share, baseline minus candidate, -0.254 to +0.016 (the candidate is no better and may be worse). Drop rate, candidate minus baseline, +0.223 to +0.448: a measured harm, not noise.

## Why it failed

**The verifier rejects bugs that have no caller in the repo.** All 44 dropped planted candidates (24 planted-bug finds, counted once per run, across 9 fixtures) were rejected by at least two of three verifiers citing the same reason: nothing in the repo calls the vulnerable function, so no untrusted input can reach it. A typical one, on a JWT fixture: "user_from_token (auth.py:6-8) is never called anywhere in the repository; no request handler or other external entry point passes a token to it". The candidate's rule keeps a finding only with a non-empty `first_call_site`, and these fixtures are small libraries with no entry point. That rule is reasonable for application code and wrong for library code, where the caller lives in someone else's repo. Any future verifier design has to handle library code.

**It did not remove the false findings it was meant to remove.** Decoys fell from 11 to 4, so the verifier did catch some planted-benign code. But unkeyed findings rose from 22 to 35, and with fewer real findings left over, the false share went up. Many unkeyed findings are reasonable hardening notes (no server timeouts, non-constant-time compare, unhandled promise rejection) that the verifiers judged REAL with a call site.

**The scorer was checked for bias against the candidate.** Some candidate findings report the planted bug at its call site (for example the `POST /settings` handler) rather than its definition (`merge.js:6`), and the scorer counts those as unkeyed. Counting same-class restatements as real instead gives a candidate false share of 0.392 (31 of 79), still above the baseline's 0.321. None of those restatements came from a run that dropped the planted item, so the drop rate stays 0.333. The verdict does not depend on this.

## Deviations from the protocol

- Verifiers ran in batches: 10 per agent at first, later 20 to 30. The three votes on one candidate always went to different batches, so no agent saw a candidate twice.
- Batches 000 to 012 were launched unshuffled, so one verifier could see several sibling claims from one finder run. Batches 013 to 092 were shuffled within each vote slot (seed 7 plus the batch start) to mix finder runs. I see no sign this mattered: the drops are spread over all three reps (13, 15 and 16).
- Infra retries: a weekly-limit 429 killed some candidate finder agents, and the 4 missing run ids were relaunched with the same prompts. One run got no verdict from the classifier and was retried once. No run was rerun for its result.
- Pilot runs count toward the 216, as the PREREG's run total implies. Scoring the 208 main runs alone gives the same verdict (false share 0.330 vs 0.441, drop rate 0 vs 0.338).

## What to do

Do not adopt the verifier as written. If the idea comes back, it needs a rule for library code (a public, exported entry point counts as reachable) and a fixture set that includes application code with real handlers. The finder-only baseline stays as it is.
