# Plan 4: eval tooling and browser (E, B, browser fallback chain)

**Goal:** build the eval toolkit additions and `/trigger-eval`, decide which browser driver the design render checks use, and give QA a deterministic browser tier picker.

**Part of:** the verdict index, [2026-12-05-external-repo-adoption-evals.md](2026-12-05-external-repo-adoption-evals.md). Section 1 there holds the verdict rows; the shared method paragraph (`/eval`, binary dimensions, calibrated judge, PREREG before the first comparative run, in-session Sonnet subagents, no paid API) applies unchanged.

**Depends on:**
- Experiment E's `calibrate.py --ci` is the upstream of plan 2's Wilson-bound reporting (R-A, R-B, R-D): finish the toolkit code first.
- Plan 1's E-0 and E-1 edit `/eval` wording; land them before E's `/eval` additions.
- B needs the owner's OK to install `browser-harness==0.1.15` before its third arm runs.
- The browser picker `scripts/lib/browser-tier.sh` has no caller yet; wiring it into qa-full and the design render checks waits on B.

**Stop point:**
- E: pilot on two skills and stop if the pilot shows no gap (pilot ~520 runs, full ~1,550). Any experiment stops at its pilot or baseline when the baseline is already at ceiling.
- B: a tie keeps the status quo; gstack's browser arm runs serially.

**Owner decisions it needs** (numbers from the index, section 7; text copied verbatim):
4. OK to install browser-harness (free) for Eval B, and a one-off Docker or pyenv pull for Python 2 goldens?
5. Hand-labelling time: 30 pairwise pairs (E), ≥ 30 finance/legal runs (F), 6 blind design picks (D-A).

**Not started:** nothing in this plan has been run and no PREREG is written. The build-only slice covers the toolkit code (its Tasks 9 and 10) and the picker library without wiring (its Task 4). `skills/trigger-eval` does not exist.

---

### E. Eval tooling (pilot ~520, full ~1,550 runs)
- **/trigger-eval** (new): does a description fire on the right requests and stay quiet on near-misses; 3 runs per query, 60/40 train/held-out, best description picked on held-out, blinded improver. Six target skills × {direct, symptom, ambiguous} × {terse, detailed}. Pilot on two skills and stop if the pilot shows no gap. **Gate:** across 48 pooled held-out queries, /trigger-eval descriptions pass ≥ 6 more than /skillify-guided ones; no skill loses more than 1 query against the current description; negatives false-fire no more than now; zero verbatim query strings in the new descriptions; a skill already at ceiling must not drop.
- **Pairwise A/B** in /eval: blind, judged in both orders. Owner hand-labels 30 OLD/NEW pairs; 6 identical pairs as negative controls. **Gates:** TPR and TNR ≥ 0.80; position-consistency ≥ 0.85; ≥ 5/6 identical pairs come back TIE or order-inconsistent.
- **Tool-eval mode** in /cli-for-agent: exact-answer scoring, NOT_FOUND on unanswerable tasks. **Gate:** good-help CLI beats empty-help CLI by ≥ 3/12 and agent feedback names the empty help in ≥ 2/3 runs.
- **Toolkit code** (`pairwise.py`, `discriminate.py`, `calibrate.py --ci`, `setf1.py`, rubric and dataset SHA-256 in each PREREG): deterministic, TDD with bats and exact expected values (Wilson bounds for 44/50 and 0/6; the calibrate anchor unchanged without `--ci`).

### B. Browser evidence for design render checks (~108 runs)
Arms: today's `chrome --headless`, gstack's browser, browser-harness on a throwaway profile with telemetry off (needs the owner's OK to install `browser-harness==0.1.15`; free). Chrome DevTools MCP optional.
Per arm: screenshots at 1280/768/375 on 6 clean pages; 8 planted + 4 clean layout pages; 8 planted + 4 clean console-error pages; 3 broken + 3 working local login flows. Viewport, console and login are script-graded; layout by an arm-blind judge calibrated on 24 hand labels.
**Gate:** a new driver replaces the status quo only with all six screenshot sets correct, ≥ 3 fewer misses on the 16 planted cases and ≤ 1 extra false alarm. A tie keeps the status quo. gstack's browser arm runs serially.

## Browser fallback chain
**Browser fallback chain** (deterministic picker in `scripts/lib/browser-tier.sh`, bats-tested, called by qa-full and the design render checks; the run reports which tier it used): gstack `$B`, then chrome-devtools MCP if the host has it, then Playwright via `npx`, then browser-harness only on explicit opt-in (throwaway profile, telemetry off, pinned version), else SKIPPED. Eval B can promote browser-harness if it earns it.
