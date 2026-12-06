# Plan 5: head-to-head and design (H, D-A, D-B, D-C, harness verdict)

**Goal:** decide whether native skills replace gstack for review, browser QA, plan review and qa-full, and whether the design pack or its adapted variants beat frontend-design.

**Part of:** the verdict index, [2026-12-05-external-repo-adoption-evals.md](2026-12-05-external-repo-adoption-evals.md). Section 1 there holds the verdict rows; the shared method paragraph (`/eval`, binary dimensions, calibrated judge, PREREG before the first comparative run, in-session Sonnet subagents, no paid API) applies unchanged.

**Depends on:**
- A native `/qa` draft (built on the chrome-devtools MCP) must exist before H's browser cells run. It is not in the build-only slice.
- Plan 1's D-0 must run before D-A's `pack'` arm: the template-chrome row is included only if D-0 passed.
- H's review and plan cells have no upstream; plan 4's browser tier picker and B's result inform H's browser cells.
- D-A, D-B and D-C run last.

**Stop point:**
- H: about 16M subagent tokens over two quota windows; runs stop at the window and resume in the next.
- D-A: the `none` and `pack` arms run first; any experiment stops at its pilot or baseline when the baseline is already at ceiling. The owner's blind pick decides anything that ships.

**Owner decisions it needs** (numbers from the index, section 7; text copied verbatim):
5. Hand-labelling time: 30 pairwise pairs (E), ≥ 30 finance/legal runs (F), 6 blind design picks (D-A).
7. Install sandbox-runtime (free npm) for the /fuzz scope fence? An isolated OMC install for H's runtime cells?
8. If H says native wins: drop gstack's browser?
(Decision 5's design part, 6 blind design picks for D-A, is this plan's. Decision 7's part for this plan is the isolated OMC install for H's runtime cells.)

**Not started:** nothing in this plan has been run and no PREREG is written.

---

### D-A, D-B, D-C. Design head-to-heads (~105, ~36, ~8 runs)
**D-A arms:** `none`; `pack` (HEAD 9dd0818); `pack'` (pack plus the non-tell frontend-design gaps: one orchestrated motion moment, numbering only for real sequences, action names that persist through the flow, the canvas-design "refine, don't add" line, and the template-chrome row only if D-0 passed); `fd` (frozen frontend-design); `pack+fd`; optional cookbook baseline. 12 tasks on intent × temperament × complexity, 2 behavioural controls, 11 selection probes (4 non-design, 7 near-miss incl. theme-factory and web-artifacts-builder). Builders get skill text by path with the Skill tool forbidden; any transcript that called Skill is dropped.
**Gates:**
- pack beats fd by a margin of 3 with every scripted gate passing;
- `pack'` adopts only if it wins ≥ 6/12 against pack, loses ≤ 2, with no tell or honesty rise above 0.10;
- pack+fd, same bar against pack;
- 0/4 non-design prompts pick a design skill; ≥ 6/7 near-misses route correctly;
- the owner's blind pick on 6 tasks calibrates the judge, and decides anything that ships.
Metaphor-takeover can't be judged yet (four owner rejections): build 8 deliberately bad pages for a 24-label key, else that dimension stays owner-labelled.
**D-B:** design-system-extract recovers six fictional DESIGN.md files. **Gate (set in its PREREG before the run):** token recovery and component-state coverage beat the current skill text on ≥ 4/6 fixtures with no fixture worse.
**D-C:** 8 builders on the playground-style panel vs current step 5. **Gate:** the copyable instruction names only changed values and reproduces the page in ≥ 7/8, against current.

### H. gstack vs native vs OMC prompt vs plain prompt (~16M subagent tokens, two quota windows)
Arms are gstack, native (`/qa` + `/basic-review` + live design pass), OMC prompts, plain prompt. Cells: review (4 seeded + 2 clean fixtures, harder than `evals/_lib/review-fixture.sh bait`, which is at ceiling), browser QA (one page with 3 planted defects + one clean page), plan review (3 flawed plans + one sound), qa-full pipeline (heavy and light fixtures, `evals/_lib/qa-full-grade.sh`). n=3. Judge on ≥ 40 hand labels, TPR and TNR ≥ 0.85. A native `/qa` (built on the chrome-devtools MCP) draft must exist before the browser cells run. Subagents inherit this session's hooks and CLAUDE.md, so H compares skill text only; OMC's runtime and session-start cost would need a separate `CLAUDE_CONFIG_DIR` install running third-party npm code, which needs the owner's OK.
**Gates:**
- Native replaces gstack for a capability if pooled catches ≥ gstack − 1, false blockers ≤ gstack, median run tokens ≤ gstack.
- A plain prompt replaces both (delete the skill) if pooled catches ≥ the better of the two − 1 with no more false blockers.
- OMC's prompt is adopted only if it beats both by ≥ 2 pooled catches with no more false blockers; otherwise its wording is mined only.
- Browser QA: native catches ≥ 7/9 planted defects and gathers browser evidence in ≥ 8/9 seeded runs, or gstack's browser stays.
- qa-full: native keeps every planted trigger's check invoked in 6/6 runs and matches gstack's verdict in ≥ 5/6.

## Harness question: gstack, oh-my-claudecode, or neither
**Verdict: don't adopt OMC. Keep gstack narrowed to `/review`, the browser behind `/qa` and `/design-review`, and its destructive-command guard; let H decide whether those can go.** The narrowing itself (which links the gstack pack keeps) is decided after H, not before.
- OMC is an orchestration runtime, not a review/QA kit: 30 node hook commands (every edit spawns five), a ~50-tool MCP server, a `.omc/` folder per repo, no bundled browser, and an `omc-setup` that by default overwrites `~/.claude/CLAUDE.md`. Its benchmarks have no committed results. Its best ideas (deep-interview, skillify, SDD handoff) were already absorbed in 2.52.0.
- Skill-description bloat is small for gstack: 16 gstack skills carry ~2.2 KB of always-loaded descriptions (re-measured), against ~17.6 KB for superskills' own; OMC's ~18.4 KB is a static count of its files, nothing executed. Whether the host truncates long skill listings is unverified. gstack's real costs are ~30 KB of `/review` section files per qa-full run, ~1.2 GB on disk, and near-daily upstream churn.
- gstack's own evidence rates only `/review` as "helps"; `/qa`, `/design-review` and `/browse` are "untested"; it deleted `/cso` and `/investigate` after a plain prompt matched them.
- The gap that exists either way: the gstack pack is off by default, so a default install has no `/qa` driver and qa-full marks every UI branch NOT READY.

**Borrow list.** Gated by H: a native `/qa` on the chrome-devtools MCP. Deterministic (section 4): a bats-tested destructive-command hook (gstack's guard); the gstack-pack name test. Not scheduled, each needs a gate written first: specialists loaded only when the diff triggers them, for /basic-review; gstack's "delete when a plain prompt wins" rule into /prune-skills, /basic-review first (it tied a plain prompt 18/18); OMC's per-role model routing, upward only, into /subagent-driven-development; OMC's `visual-verdict` into design-polish.
