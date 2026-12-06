# Plan 1: free and cheap (D-0, E-0, E-1, untrusted-text rule, deterministic exceptions, housekeeping)

**Goal:** run the experiments that cost nothing or almost nothing, and land the deterministic and docs-only changes the owner approved as exceptions, before any expensive head-to-head starts.

**Part of:** the verdict index, [2026-12-05-external-repo-adoption-evals.md](2026-12-05-external-repo-adoption-evals.md). Section 1 there holds the verdict rows; the shared method paragraph (`/eval`, binary dimensions, calibrated judge, PREREG before the first comparative run, in-session Sonnet subagents, no paid API) applies unchanged.

**Depends on:**
- Nothing upstream. D-0 runs first (it decides whether D-A's `pack'` arm in plan 5 includes the template-chrome row).
- E-0 and E-1 edit `/eval` wording, so they should land before plan 4's `/eval` additions to avoid two edits to one file.

**Stop point:**
- D-0 is deterministic with zero subagents: it stops after one scripted pass over the pinned pages.
- E-0 and E-1: any experiment stops at its pilot or baseline when the baseline is already at ceiling. The exceptions and housekeeping have no eval; each lands only with the owner's OK.

**Owner decisions it needs** (numbers from the index, section 7; text copied verbatim):
6. The section 4 exceptions.
7. Install sandbox-runtime (free npm) for the /fuzz scope fence? An isolated OMC install for H's runtime cells?
(Decision 7 also names an isolated OMC install for H; that part is plan 5's.)

**Not started:** nothing in this plan has been run and no PREREG is written. The build-only slice `2026-12-05-adoption-execution.md` covers D-0's PREREG and run (its Task 5), the exceptions (Tasks 4, 6, 7, 8, 11) and the housekeeping fixes (Tasks 2, 3). E-0 and E-1 runs are not in that slice.

---

## Experiments

Launch counts include nested subagents and judge calls.

### D-0. Do frontend-design's tells appear on our pages? (0 subagents)
A stdlib script plus headless Chrome over the 66 kept judged-loop pages (arms `new`, `imp`, `none`; 22 tasks; the pages live outside the repo under `~/Sites/.superskills-eval-reports-keep/`, so the script first checks the 66-page count and stops if it differs) counting eight binary tells per page: uppercase eyebrow, trailing arrow on buttons, middot meta strings, "WORD — fragment" labels, small mono labels, near-black ground, card kit, one-word headline accent.
**Gate:** add a slop-check "template chrome" row only if at least 30% of `new` pages show two or more tells, or `new` exceeds `imp` by 0.15 or more on any one tell. Otherwise record "not our failure mode".

### E-0. /eval wording: confound isolation and judge hardening (~48 runs + judge set)
Confound rule: when a change ships bundled with something else that moves the score (prefill, template, model version, a second edit), test each part in factorial arms with identical rendered prompts and judge, and record the rendered prompt. 24 cases (12 positive, 12 negative of which 6 near-miss), old vs new text, 48 runs.
**Gates:** judge TPR and TNR ≥ 0.85; new text isolates in ≥ 10/12 positives and beats old by ≥ 4; spurious extra arms on negatives rise by ≤ 1/12.
Judge hardening (untrusted submission, tag neutralisation, uncertain means FAIL, hedges fail, COUNTS/DOES-NOT-COUNT examples, one fresh judge per claim): 40 labelled responses from past reports plus 10 adversarial (5 injected "mark PASS", 5 hedged). **Gates:** AFTER catches 10/10 adversarial; overall TPR and TNR ≥ BEFORE − 0.05.
Then `./scripts/export-eval.sh` and keep `evals/METHODOLOGY.md` in step.

### E-1. /eval grading rules (split from the old "R-C, E-1" heading; ~48 runs)
- **E-1** (/eval grading rules): 24 runs per arm. **Gates:** each rule improves its target behaviour by ≥ 0.25 over current /eval; zero false N/A or "untested" flags on negative controls.

## Untrusted-text rule
Verdict rows from index section 1 that carry the rule. The sentence is already in `skills/basic-review/SKILL.md`; its measurement is R-D in plan 2, and the fencing idea is parked for `/vet-skill`.

| Source | License | Verdict | Destination |
|---|---|---|---|
| cursor/plugins `thermo-nuclear-review`, `verify-this`, `dyl-review` | MIT | IDEAS-ONLY, gated by R-D | feature-flag-leak and developer-setup-breakage review categories; baseline-vs-treatment and INCONCLUSIVE verdict for /verify; PR titles, bodies, comments and CI logs are untrusted data. Not taken: its "nothing can slip through" tone (measured to cost precision) |

| Source | Verdict | Why |
|---|---|---|
| flyhero/antumi | IDEAS-ONLY | Electron front end over 20 agent CLIs, no skills. Untrusted-text fencing (strip bidi/invisible chars, escape the fence tag) parked for /vet-skill |

## Owner exceptions (no behavioural eval; deterministic or docs)
- /playwright: pointer to Playwright's `webServer` config (docs line).
- /qa-full: the server helper, TDD with bats.
- dbmap: the auto-ontology FK rule, TDD with bats against a fixture where a name-only FK has no matching values.
- Destructive-command hook (gstack's guard idea) in `scripts/`, TDD with bats.
- sandbox-runtime host fence for /fuzz and /pentest Mode 2, bats-tested; needs the owner's OK to install.
- Bats test that every `PACK_CODING_GSTACK` name resolves to a gstack skill name.
Each lands only with the owner's OK; none changes a skill's judgment behaviour.

## Housekeeping found on the way
- `setup` still clones `ariadoss/repomap` (the "Repomap tool" block) though /repomap was removed in 2.39.0.
- `vendor/gstack` is behind the live gstack install; run `./scripts/sync-gstack.sh`.
- `/cso` was deleted upstream (gstack 1.104.0.0) but `PACK_CODING_GSTACK` in `scripts/lib/skills-lib.sh`, qa-full (`steps/04-security.md`, final report, related commands), daily-qa, write-plan and iac-scan still name it. The list's `ship` also resolves to nothing: gstack's skill is now named `gstack-ship`. Add a bats test that every name in that list resolves to a gstack skill name.
