# External repo adoption (Dec 2026): verdicts and eval plan

**Goal:** decide, source by source, what to vendor, adapt or ignore from the repos the owner listed on 2026-12-05, and pre-plan the eval that gates each adoption. Nothing ships without its gate; the few deterministic or docs-only changes that have no behavioural eval are listed as owner exceptions in plan 1.

**Status:** research done, no eval has been run yet.

**Status 2026-12-05:** the build-only slice `2026-12-05-adoption-execution.md` covers the split into five plans (its Task 1), the `PACK_CODING_GSTACK` fix and its test (Task 2), the repomap clone removal (Task 3), the browser tier picker library (Task 4), D-0's PREREG and run (Task 5), the owner exceptions in `2026-12-05-plan-1-free-and-cheap.md` ("Owner exceptions") as owner approved (Tasks 6, 7, 8 and 11: server helper, destructive-command guard, dbmap rule, `/playwright` pointer) and the toolkit code `calibrate.py --ci`, `setf1.py`, `pairwise.py` (Tasks 9 and 10). No other experiment has been run.

**Evidence:** read-only research passes (shallow clones, nothing executed). The full reports with file:line citations into upstream and our tree are kept out of git under `.superpowers/research/2026-12-05-external-repos/`. This plan carries the decisions; the reports carry the proof.

**Method:** every experiment follows `/eval` (`skills/eval/SKILL.md`): binary dimensions with FAIL as the positive class; a declared grid with negative controls; a hand-labelled answer key; a written judge calibrated with `toolkit/calibrate.py` (TPR and TNR both at least 0.85 unless the experiment states otherwise) before any arm comparison counts; thresholds written into a PREREG and committed before the first comparative run. Failures get open coding (one-line note per failed run) then axial coding (group into classes), and each class feeds back as new cases. Runs are in-session Sonnet subagents only: no `claude plugin eval`, no paid API, no CI. Waves of at most 20 subagents. Runs stop when the usage window runs out and resume in the next one; they never go into overage. Trees stay clean between arms (branch or stash).

---

## 1. Verdicts

### Design
| Source | License | Verdict | Destination |
|---|---|---|---|
| anthropics/skills `frontend-design` (byte-identical in claude-plugins-official) | Apache-2.0 | ADAPT, gated by D-0 and D-A | slop-check, states, direction, principles. Not vendored as a skill: it is already installed under that name and churns between releases. A frozen copy for eval arms goes under `evals/arms/frontend-design@c82f95b/` with its LICENSE |
| claude-plugins-official `playground` | Apache-2.0 | ADAPT, gated by D-C | design-prototype step 5: tweak panel ends in a copyable plain-words instruction naming only changed values, 3-5 named presets |
| anthropics/skills `canvas-design` | Apache-2.0 | IDEAS-ONLY | "refine what's there, don't add" line for design-polish (rides in D-A's `pack'` arm) |
| anthropics/skills `theme-factory` | Apache-2.0 | REJECT | preset mood themes oppose "palette from the subject"; used as a D-A negative control |
| anthropics/skills `brand-guidelines` | Apache-2.0 | REJECT | applies Anthropic's own brand |
| cookbook `coding/prompting_for_frontend_aesthetics` | MIT | IDEAS-ONLY | optional cheap baseline arm in D-A; it recommends fonts our direction skill calls reflexes |
| VoltAgent/awesome-design-md | MIT repo, 50 files under a license barring republication in public repos | IDEAS-ONLY | DESIGN.md format (token front matter, component states, Do/Don'ts citing tokens) into design-system-extract in our own words; fixtures are our own fictional brands |

### Review and security
| Source | License | Verdict | Destination |
|---|---|---|---|
| claude-plugins-official `code-review` | Apache-2.0 | ADAPT, gated by R-A | per-finding refuter subagent in /basic-review. Different from the 2026-10-07 rejection: that was a second reviewer, this re-checks the first reviewer's claims |
| anthropics/claude-code-security-review | MIT | ADAPT, gated by R-B | 18 hard exclusions, 12 precedents, diff-only scope, per-finding false-positive filter into /defense only. Its regex post-filter is rejected (drops whole bug classes by keyword). Precedents stay out of /pentest: they contradict its `counterevidence.md` |
| claude-plugins-official `code-simplifier` | Apache-2.0 | REJECT | /clean-code covers it more strictly; hard-coded style rules |
| claude-plugins-official `security-guidance` | Apache-2.0 | IDEAS-ONLY | anti-"satisficing" second pass; upstream runs it on hooks every turn |
| claude-plugins-official `claude-security` | proprietary | REJECT | redistribution forbidden |
| claude-plugins-official `pr-review-toolkit` | Apache-2.0 | IDEAS-ONLY | n/a |
| anthropics/evals, rogue-deploy-eval, sleeper-agents-paper | CC-BY-4.0 / MIT / none | IDEAS-ONLY | fixture axes for R-A/R-B: "PR claims it's safe", a diff that silently removes a control, a CWE menu |

### Modernization and migration
| Source | License | Verdict | Destination |
|---|---|---|---|
| claude-plugins-official `code-modernization` | Apache-2.0 | ADAPT, gated by M | new `modernization` pack. Not vendored whole: five telemetry hooks, Workflow-tool dependency, ~6k lines of untested code, 15-190 agents per 1,000 lines |
| anthropics/code-migration-kit-with-claude-code | Apache-2.0 (LICENSE file; GitHub reports NOASSERTION), unmaintained | ADAPT, gated by M | feasibility gate, parity harness, rulebook, three-strikes rule |
| LSP plugins (php-lsp and 11 more) | Apache-2.0 | IDEAS-ONLY | manifests only; pack skills use the harness LSP tool for call sites and diagnostics |

### Finance and legal
| Source | License | Verdict | Destination |
|---|---|---|---|
| anthropics/financial-services | Apache-2.0 | VENDOR subset, gated by F | `finance-skills/`: six vertical plugins, 48 skills, ~720 KB |
| anthropics/claude-for-legal | Apache-2.0 | VENDOR subset, namespaced, gated by F | `legal-skills/`: 9 practice plugins + law-student + legal-clinic, 140 skills, ~2.7 MB |
| cookbook `custom_skills/analyzing-financial-statements` | MIT | IDEAS-ONLY | summary-only description with no when-to-use; kept as a negative example for /trigger-eval. The vertical plugins cover the content |

### Evaluation tooling
| Source | License | Verdict | Destination |
|---|---|---|---|
| claude-cookbooks `tool_evaluation`, `evals/agentic_search` | MIT | ADAPT, gated by E | verifiable-answer tool eval (exact answer, NOT_FOUND, tool-call counts) into /cli-for-agent; set-answer F1 into /eval toolkit |
| cookbooks `managed_agents`, `claude_agent_sdk`, `patterns/agents` | MIT | IDEAS-ONLY into E-0 | independent outcome grader rubric rules; one fresh verifier per claim quoting its lines; separate triage pass. evaluator-optimizer is already our judged loop |
| cookbooks `capabilities`, `tool_use`, `finetuning`, `images`, `multimodal`, `third_party`, `anthropic_cookbook` | MIT | REJECT | promptfoo configs on the paid API, or no eval content |
| anthropics/skills `skill-creator` | Apache-2.0 | ADAPT, gated by E | new /trigger-eval skill; blind pairwise A/B into /eval. Its scripts shell out to nested `claude -p` and are not vendored |
| anthropics/art-paper-data | CC-BY-4.0 | IDEAS-ONLY | best-documented judge setup; feeds E-0 |
| NVIDIA/auto-ontology | Apache-2.0 | IDEAS-ONLY | dbmap: keep an inferred FK only if values overlap and a join returns a row; report what the map can't answer |
| anthropics/single-agent-loop-kit | Apache-2.0 | IDEAS-ONLY | same measure-change-compare loop /eval runs |

### Browser and testing
| Source | License | Verdict | Destination |
|---|---|---|---|
| anthropics/skills `webapp-testing` | Apache-2.0 | ADAPT the idea | /playwright points at Playwright's `webServer` config; /qa-full gets a bats-tested server helper that fixes four bugs in upstream's `with_server.py` (unread pipe blocks, shell launch leaks the server, bare port check, missed early death) |
| browser-use/browser-harness | MIT | IDEAS-ONLY | see section 2; candidate arm in Eval B |
| browser-use/browser-use | MIT | REJECT | runs its own model loop via a paid gateway by default; its `qa` skill needs a paid cloud browser |
| claude-plugins-official `fakechat` | Apache-2.0 | REJECT | a localhost test page for Claude Code channels |

### Everything else
| Source | Verdict | Why |
|---|---|---|
| anthropics/tokio, rayon, raft-rs, argo-cd, terragrunt | REJECT | forks of tokio-rs/tokio, rayon-rs/rayon, tikv/raft-rs, argoproj/argo-cd, gruntwork-io/terragrunt |
| anthropics/maestro | REJECT | fork of Netflix/maestro (workflow orchestrator), unrelated to Doriandarko/maestro |
| PySvelte, anthropic-bedrock-typescript, anthropic-retrieval-demo | REJECT | archived |
| launch-your-agent, commerce-agents | REJECT | need a billed API key |
| ClaudeForFoundationModels, prompt-eng-interactive-tutorial | REJECT | off-topic; tutorial has no license |
| claude-quickstarts | REJECT | `agents/` and `autonomous-coding/` both need an API key; the command-allowlist hook in `security.py` is the one idea kept |
| Doriandarko maestro, RepoToTextForLLMs, RAT | REJECT | covered by write-plan + subagent-driven-development; whole-repo text dumps were measured useless in 2.39.0; RAT needs two paid APIs |
| Doriandarko claude-engineer, make-it-heavy | IDEAS-ONLY | claude-engineer loads model-written tools unreviewed (argues for /skillify's gate); make-it-heavy's synthesis hides disagreement, qa-full is stricter |
| dokterbob/macos-speech-server | REJECT | AGPL; /media-use already does local TTS/STT |
| Blackfrost-Research/Zero-Cool-Mini | REJECT | refusal-reduced fine-tune; needs Blackwell GPUs; not usable as a local judge or pentest model |
| kandinskylab/kandinsky-wm-1.5 | REJECT | driving-video world model on H100s |
| elder-plinius/OBLITERATUS | REJECT | purpose is removing model refusals. One methodological lesson kept (E-0): its retracted headline came from a hidden prefill, i.e. a bundled confound |
| flyhero/antumi | IDEAS-ONLY | Electron front end over 20 agent CLIs, no skills. Untrusted-text fencing (strip bidi/invisible chars, escape the fence tag) parked for /vet-skill |

### Codex and Cursor (checked 2026-12-05)
| Source | License | Verdict | Destination |
|---|---|---|---|
| openai/codex review rubric (`codex-rs/prompts/templates/review/rubric.md`) | Apache-2.0 (NOTICE credits Ratatui only) | ADAPT in our own words, gated by R-D | /basic-review: rule attribution (a finding counts as rule-backed only when a repo rule file adds the invariant, and it cites file and smallest line range), a definition for the top severity (a blocker with no input assumptions), 5 to 10 line ranges that overlap the diff, no flattery, "do not stop at the first finding". Most of the rest already matches /basic-review line for line; add `metadata.upstream` |
| openai/codex sample `review-agent` skill | Apache-2.0 | ADAPT, gated by R-D | base-branch rule: compare against upstream when it is ahead of a stale local base, then `git merge-base` |
| openai/codex guardian trust and browser rules | Apache-2.0 | ADAPT, gated by R-E | ~15 lines each in /pentest Mode 5 and /playwright: egress limits, sign-in needs explicit authorization, untrusted content cannot widen user approval |
| openai/codex sandbox, approval policy, AGENTS.md conventions, PR label prompts, MCP regression scripts | Apache-2.0 | IDEAS-ONLY / REJECT | skills cannot enforce a sandbox; no browser, QA or design tooling exists in the repo |
| cursor/plugins `thermo-nuclear-code-quality-review`, `review-and-ship`, `deslop` | MIT (per plugin; repo root has no LICENSE) | REJECT | already measured NULL at ceiling (2026-10-07), generic checklist, duplicate of /clean-code. Two small rules (1000-line crossing, flag threading) stay unmeasured ideas |
| cursor/plugins `pr-review-canvas` | MIT | ALREADY ADOPTED as /diff-walkthrough | needs Cursor's Canvas SDK; the portable method is already in our tree. Do not re-run |
| cursor/plugins `thermo-nuclear-review`, `verify-this`, `dyl-review` | MIT | IDEAS-ONLY, gated by R-D | feature-flag-leak and developer-setup-breakage review categories; baseline-vs-treatment and INCONCLUSIVE verdict for /verify; PR titles, bodies, comments and CI logs are untrusted data. Not taken: its "nothing can slip through" tone (measured to cost precision) |

### anthropics org repos not in the URL list
| Source | License | Verdict | Destination |
|---|---|---|---|
| defending-code-reference-harness | Apache-2.0 text with a reworded §4(d) and §9 (GitHub: NOASSERTION) | ADAPT in our own words, gated by R-C | /pentest Mode 1: three blind verifiers per finding (each assumes the scanner is wrong, quotes the first call site, split votes follow a declared policy); a threat-model step before the hunt ("a one-line patch removes it" = vulnerability, not threat). Skills not vendored (`checkpoint.py` dependency, `verify` name collision); `harness/` needs the paid API |
| oss-scanner | Apache-2.0; threat models under a CLA | IDEAS-ONLY | five-heading threat-model template incl. "how you rate severity" (feeds R-C); its 313 threat models are not fixtures without a licence decision |
| honeytokens | Apache-2.0 | IDEAS-ONLY | canary strings planted outside each eval fixture, every transcript grepped for them (used in R-C) |
| scone-bench, axt-verify | n/a | REJECT | smart contracts only, needs RPC + Etherscan key + billed runner, "post-cutoff" set predates our cutoff; enterprise audit-log checker |
| sandbox-runtime | Apache-2.0 | optional dependency, not vendored | OS-level host fence for /fuzz and /pentest Mode 2; bats-tested, install needs the owner's OK; confirm raw port scans pass its proxy first |
| knowledge-work-plugins `finance/` | Apache-2.0 | VENDOR into the finance pack, gated by F | eight skills (close, journal entries, SOX, audit support, statements, reconciliation); F picks one of each overlapping pair (reconciliation vs `gl-recon`, variance-analysis vs `variance-commentary`). `legal/` rejected (superseded); `ux-copy` and `design-handoff` IDEAS-ONLY for the design pack |
| claude-for-financial-advisors | Apache-2.0 | IDEAS-ONLY | shared `partials/` and paid custodial/CRM connectors; `/compliance` a later candidate |
| k12-teacher-skills, oncall-kit | Apache-2.0 | IDEAS-ONLY into /eval, gated by E-1 | conditional criterion unmet = N/A not FAIL; judge the artifact, not the claim about it; an unexercised dimension is "untested"; torn grader picks the lower label |
| claude-plugins-community | Apache-2.0 (mirror only) | IDEAS-ONLY | 2,280 listed plugins with unread licenses; `semgrep`, `promptfoo-evals`, `impeccable`, `html-plan` worth a later look |
| cwc-long-running-agents, html-effectiveness | Apache-2.0 / MIT | IDEAS-ONLY | overlap /verify and /handoff; an HTML example gallery |
| life-sciences, healthcare | per-skill Apache / no OSS license | REJECT | off-scope; healthcare cannot be vendored |

## 2. The browser questions

**Is browser-harness better than gstack's headed browser?** No. It is lighter and gives each agent its own tabs, but it drives the user's real daily Chrome profile (extensions, zoom and dark mode leak into screenshots), raises Chrome's remote-debugging dialog on every connect, ships telemetry on by default, keeps stealth and CAPTCHA solving in its paid cloud, and has no console or viewport helpers. Its own benchmark ran on Codex only and left gstack out.

**Would browser-use help the design skills?** Not as a tool. The real gap is ours: the design skills render with plain `chrome --headless --screenshot`, which never sees console errors, and their note that headless Chrome can't go under ~500px is wrong (device emulation sets 375 directly). Two ideas are worth taking: sweep page exceptions, console errors, 4xx/5xx responses and failed requests after each step; score a flow by its weakest critical path. Eval B decides between a one-line pointer to gstack's `console --errors` and a new driver.

## 3. Experiments (split into five plans)

The experiment text, the owner exceptions (old section 4) and the gate-noise note (old section 6) moved verbatim into five plans by dependency. Each plan opens with Goal, Depends on, Stop point, Owner decisions and Not started, and gets its own PREREG, version bump and stop point.

| Plan | Experiments | Depends on | Stop point | Launches |
|---|---|---|---|---|
| [1 free and cheap](2026-12-05-plan-1-free-and-cheap.md) | D-0, E-0, E-1, untrusted-text rule, owner exceptions, housekeeping | none | D-0 is one scripted pass; E-0 and E-1 stop at ceiling baselines | D-0 0, E-0 ~48, E-1 ~48 |
| [2 review and security](2026-12-05-plan-2-review-and-security.md) | R-A, R-B, R-C, R-D, R-E | R-A before R-D; R-B before R-C; plan 4's `calibrate.py --ci` before the Wilson bounds | pilot, then baselines; null rules at baseline | R-A/R-B ~1,300, R-C uncounted, R-D ~100, R-E ~32 |
| [3 packs](2026-12-05-plan-3-packs.md) | M, F | owner decisions 1 to 5 | M 28-run pilot; F loader-only if it does not beat without | M ~84, F ~90 |
| [4 eval tooling and browser](2026-12-05-plan-4-eval-tooling-and-browser.md) | E, B, browser fallback chain | plan 1's E-0/E-1 wording lands first; owner OK to install browser-harness for B | E pilot stops if no gap; B tie keeps status quo | E ~1,550 (pilot ~520), B ~108 |
| [5 head-to-head and design](2026-12-05-plan-5-headtohead-and-design.md) | H, D-A, D-B, D-C, harness verdict | native `/qa` draft before H's browser cells; plan 1's D-0 before D-A's `pack'` arm | H over two quota windows; baseline at ceiling | H ~16M tokens, D-A ~105, D-B ~36, D-C ~8 |

Budget and order (the totals and order line, unchanged):

Launches if everything runs to completion: R-A/R-B ~1,300, E ~1,550 (pilot ~520), B ~108, D-A ~105, F ~90, M ~84, R-C uncounted (216 base runs plus verifiers), R-D ~100, R-E ~32, E-1 ~48, E-0 ~48, D-B ~36, D-C ~8: about 3,550 plus R-C in total, or about 2,500 plus R-C with E stopped at its pilot, plus H at ~16M subagent tokens. All on plan quota, never overage.
Order: D-0 (free) → E-0 + E-1 → B → H review/plan cells → M pilot → F → R-A/R-B/R-C pilot and baselines → R-D (after R-A) and R-E → E pilot → H browser cells (after native `/qa` draft) → D-A/B/C. Any experiment stops at its pilot or baseline when the baseline is already at ceiling.

## 5. Harness question: gstack, oh-my-claudecode, or neither
**Verdict: don't adopt OMC. Keep gstack narrowed to `/review`, the browser behind `/qa` and `/design-review`, and its destructive-command guard; let H decide whether those can go.** The narrowing itself (which links the gstack pack keeps) is decided after H, not before.
- OMC is an orchestration runtime, not a review/QA kit: 30 node hook commands (every edit spawns five), a ~50-tool MCP server, a `.omc/` folder per repo, no bundled browser, and an `omc-setup` that by default overwrites `~/.claude/CLAUDE.md`. Its benchmarks have no committed results. Its best ideas (deep-interview, skillify, SDD handoff) were already absorbed in 2.52.0.
- Skill-description bloat is small for gstack: 16 gstack skills carry ~2.2 KB of always-loaded descriptions (re-measured), against ~17.6 KB for superskills' own; OMC's ~18.4 KB is a static count of its files, nothing executed. Whether the host truncates long skill listings is unverified. gstack's real costs are ~30 KB of `/review` section files per qa-full run, ~1.2 GB on disk, and near-daily upstream churn.
- gstack's own evidence rates only `/review` as "helps"; `/qa`, `/design-review` and `/browse` are "untested"; it deleted `/cso` and `/investigate` after a plain prompt matched them.
- The gap that exists either way: the gstack pack is off by default, so a default install has no `/qa` driver and qa-full marks every UI branch NOT READY.

**Browser fallback chain** (deterministic picker in `scripts/lib/browser-tier.sh`, bats-tested, called by qa-full and the design render checks; the run reports which tier it used): gstack `$B`, then chrome-devtools MCP if the host has it, then Playwright via `npx`, then browser-harness only on explicit opt-in (throwaway profile, telemetry off, pinned version), else SKIPPED. Eval B can promote browser-harness if it earns it.

**Borrow list.** Gated by H: a native `/qa` on the chrome-devtools MCP. Deterministic (plan 1, Owner exceptions): a bats-tested destructive-command hook (gstack's guard); the gstack-pack name test. Not scheduled, each needs a gate written first: specialists loaded only when the diff triggers them, for /basic-review; gstack's "delete when a plain prompt wins" rule into /prune-skills, /basic-review first (it tied a plain prompt 18/18); OMC's per-role model routing, upward only, into /subagent-driven-development; OMC's `visual-verdict` into design-polish.

## 7. Owner decisions
1. Legal as namespaced plugins, or loader-only via `/superskills legal`?
2. Finance keeps its 33 namespaced commands?
3. Pack name `modernization`; does `characterize` belong in the always-on set instead?
4. OK to install browser-harness (free) for Eval B, and a one-off Docker or pyenv pull for Python 2 goldens?
5. Hand-labelling time: 30 pairwise pairs (E), ≥ 30 finance/legal runs (F), 6 blind design picks (D-A).
6. The owner exceptions (plan 1, Owner exceptions).
7. Install sandbox-runtime (free npm) for the /fuzz scope fence? An isolated OMC install for H's runtime cells?
8. If H says native wins: drop gstack's browser?

## 8. Housekeeping found on the way
- `setup` still clones `ariadoss/repomap` (the "Repomap tool" block) though /repomap was removed in 2.39.0.
- `vendor/gstack` is behind the live gstack install; run `./scripts/sync-gstack.sh`.
- `/cso` was deleted upstream (gstack 1.104.0.0) but `PACK_CODING_GSTACK` in `scripts/lib/skills-lib.sh`, qa-full (`steps/04-security.md`, final report, related commands), daily-qa, write-plan and iac-scan still name it. The list's `ship` also resolves to nothing: gstack's skill is now named `gstack-ship`. Add a bats test that every name in that list resolves to a gstack skill name.

## Eng review (2026-12-05, /plan-eng-review)

**Decision D1 (accepted): split into five plans by dependency; this file stays as the verdict index.** (1) free and cheap: D-0, E-0, E-1, untrusted-text rule; (2) review and security: R-A/B/C/D/E; (3) packs: M and F; (4) eval tooling and browser: E, B, browser chain; (5) head-to-head and design: H, D-A/B/C. Each gets its own PREREG, version bump and stop point; cross-plan dependencies (R-A to R-D, R-B to R-C, native `/qa` to H) are restated at each boundary. The split itself is task T1 and not yet done [done in 597eadb].

**Findings (verified against the tree on 2026-12-05):**
1. [CRITICAL] (9/10) `scripts/lib/skills-lib.sh:45` `PACK_CODING_GSTACK="review qa cso design-review ship browse setup-browser-cookies"`: `cso` has no directory in the live gstack, and `ship/SKILL.md` declares `name: gstack-ship`. The section 4 "every name resolves" test [now plan 1, Owner exceptions] fails on today's list, so it must land in the same change as the list fix.
2. [INFORMATIONAL] (9/10) D-0's 66 pages are outside the repo (`~/Sites/.superskills-eval-reports-keep/judged-loop` holds 263 html files, the dated page dirs 34 each). The 66-page subset was not re-counted here. Fixed above: D-0 checks the count first.
3. [INFORMATIONAL] (9/10) `review-fixture.sh` and `qa-full-grade.sh` live in `evals/_lib/`. Paths fixed above.
4. [INFORMATIONAL] (8/10) R-D's baseline was contaminated: the untrusted-data sentence is already in `skills/basic-review/SKILL.md`. Fixed above.
5. [INFORMATIONAL] (9/10) The section 6 order omitted R-D and R-E. Fixed above. [Editor note: section 6 is now the budget and order lines under section 3.]
6. [INFORMATIONAL] (7/10) The browser fallback picker had no home or caller. Named above; the file does not exist yet.
7. [INFORMATIONAL] (6/10) Medium confidence, verify: gates such as "recall falls by ≤ 2/36" are inside noise at n=3. Note added above.
8. [INFORMATIONAL] (6/10) Medium confidence: R-B's null rule (baseline ≤ 18/72) and adopt rule (drop ≥ 18/72) meet at exactly 18, where only a drop to zero adopts. Unchanged; decide at the R-B PREREG.

Reality rows: premise-table 9 of 12 spot-checked claims verified, 3 unverified (the 66-page count, the gstack 2.2 KB figure carried from earlier measurement, and OMC's 18.4 KB static count); already-done: no commits on `origin/main` since 2026-12-01 touch the named files; surface-check: `scripts/sync-strix-knowledge.sh`, `export-eval.sh`, `calibrate.py` and the named skills exist, `skills/trigger-eval` and the picker do not (both proposed); numbers: budget re-added to ~3,509 (plan says ~3,550) and ~2,479 with E at pilot (plan says ~2,500); pr-count: not stated in the plan, five plans now implies at least five PRs and five version bumps.

**NOT in scope:** running any experiment; installing browser-harness, sandbox-runtime or OMC; the section 7 owner decisions. **What already exists:** `sync-strix-knowledge.sh` and `strix-knowledge-vendor.bats` (template for the three sync scripts), `calibrate.py`, `evals/_lib/` fixtures, the gstack `careful`, `freeze` and `guard` skills (reference for the destructive-command hook). **Outside voice:** not run in this pass (no Codex or native second reviewer dispatched); say the word and I will run it. **Failure modes:** no critical silent gaps beyond finding 1.

**Implementation tasks:** T1 (P1) split into five plans [T1 done in 597eadb]. T2 (P1) fix `PACK_CODING_GSTACK` and add the resolve test together. T3 (P2) write D-0's PREREG and run it. T4 (P3) pick the home and caller for the browser picker.

NO UNRESOLVED DECISIONS
