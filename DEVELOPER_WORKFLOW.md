# 10x+ Engineering Output with Parallel AI Agents

Run a fleet of 10+ features a day, 3-5 lanes at once. Each built, tested, reviewed, documented, and PR'd on its own branch.

**Traditional:** 1 engineer, 1 task at a time  
**With AI agents:** 1 engineer, a 10+-feature fleet built, tested, reviewed, documented, and PR'd: 3-5 lanes running at once

Engineers who master this don't just move faster. They operate at a different level entirely.

> **Full write-up:** [Parallel AI Agents Engineering Workflow](https://hyperion360.com/blog/parallel-ai-agents-engineering-workflow/), with rationale, examples, and pitfalls.

---

## The quality bar (enforced, not aspirational)

Every stage below is in service of one standard: **code indistinguishable from
what a strong Google/Meta engineer would land: correct, tested, simple, built
to change.** That bar is defined once in
**[`ENGINEERING_STANDARDS.md`](ENGINEERING_STANDARDS.md)** (TDD · DRY · SOLID ·
YAGNI + the hard-gate list) and referenced, never restated, by the skills
that enforce it: `/write-plan` bakes it into plans, `/tdd` drives the loop,
`/review` + `/clean-code` check and clean the diff, **`/qa-full` blocks the ship** on
its hard gates, and `/verify` proves "done" with fresh evidence. Read that file
first; the workflow below is how it gets enforced per branch. AI-behaviour
changes (prompt, skill, agent, or RAG edits) get the same discipline through
evaluation instead of tests: see *Evaluate AI-behavior changes like code
changes* below and [`evals/METHODOLOGY.md`](evals/METHODOLOGY.md).

## The git model: trunk-based, one branch per agent

Everything below runs on one branching model, **trunk-based development with
GitHub Flow's PR gate**: a single always-deployable `main`, short-lived
vertical-slice branches, one git worktree per agent, and the quality pipeline
as the merge gate. It is deliberately **not GitFlow**: no `develop`, no
`release/*`, no `hotfix/*`.

Branching models exist to coordinate humans. GitFlow serializes work around
a release calendar.
[Atlassian's workflow comparison](https://www.atlassian.com/git/tutorials/comparing-workflows)
judges workflows by coordination overhead, merge-conflict risk, and
reversibility, and recommends lighter, short-lived-branch workflows for
continuous delivery; [trunkbaseddevelopment.com](https://trunkbaseddevelopment.com/)
calls long-lived shared branches "merge hell." Agents are the opposite case:
they scale when they are independent, so the right model is the one with the
least coordination overhead. Each agent builds one slice on one branch in one
worktree and merges it to trunk independently.

**Rules:**

1. **`main` is the only long-lived branch.** Always deployable, protected, CI
   required, no direct commits. No `develop` to keep current, no `release/*`
   to harden. Every slice branches from `main` and merges back to it.
2. **Branches are short-lived vertical slices** (see "What is a vertical
   slice?" below): `feature/user-onboarding`, not `backend-agent`. A branch
   living longer than a few days is a scoping failure. Re-scope it, don't
   nurse it.
3. **One agent, one branch, one worktree** (`/worktrees`, step 2). The agent
   that opens the PR is the agent that built the slice: isolated filesystem,
   isolated branch, isolated context window, isolated test run.
4. **Every merge to `main` passes the gate**: `finish all the work → integrate
   → /qa-full → /finish-branch → /ship` (step 6), once per PR, not per task.
   Lanes that are merged together first share one gate, run after they are
   integrated. Agents act as reviewers: the pipeline's review checks run
   on every diff, and a human approves the merge.
5. **Incomplete work ships dark, never parked.** A slice that isn't ready to
   expose merges with its entry points hidden (route unlinked, endpoint
   unexposed, flag off). Enable it later. The vertical-slice contract
   (below) is what makes that safe; there is no long-lived branch to park it on.

**Stacked branches are the exception, not the default.** When a slice feels
too big for one branch, the first fix is re-scoping it into independent
slices. That's the rule of thumb below. Stack
(`feature/auth-model` → `feature/auth-api` → `feature/auth-ui`) only when the
work is genuinely sequential: each PR stays small, but lower PRs must merge
first, which reintroduces exactly the serialization trunk-based development
removes. If you do stack, a tool like Graphite (`gt`) manages the chain and
the rebasing. (Note: `gstack`, vendored here as the quality pipeline, is an
agent-skills repo; it is not a stacking tool.)

**Conflict prevention is scoping, not process.** The rule that prevents merge
conflicts is the slice contract: every slice owns net-new tables, routes, and
endpoints and never restructures shared ones (see "Vertical slices are
independently deployable" below). Ten agents cannot conflict when no two
branches modify the same thing. Multi-human teams can add a CODEOWNERS map that
routes each slice's review to its owner; solo-agent repos get the
same guarantee from scoping alone.

## Versioning and releases with parallel agents

> The git model above governs when code merges. This section governs what
> reaches users and who decides. A merge, a version bump, a release tag, and
> a deployment are four different events—conflating them is the classic
> parallel-agent failure: two branches claiming the same version, an agent
> tagging unmerged work, a "release" nobody verified.

**Pick the scheme once per repo, by what the version is for:**

| The version is… | Scheme | Looks like |
|---|---|---|
| A **contract** someone pins against: library, SDK, public API, plugin whose manifests drive update alerts | **SemVer**: the number promises compatibility (MAJOR = breaking) | superskills itself; any npm/PyPI package |
| A **time-boxed product** with no API consumers | **CalVer**: the number tells you how old the release is | Ubuntu 24.04, Firefox |
| A **deployed service** | The build ID / immutable **artifact digest + commit SHA** is the real identifier; the version is a human label for audit and rollback | typical Google/Meta-style services |

"Which version is on production" is answered by the deploy record (artifact
digest linked to its source SHA), never by a git tag alone—a version label
doesn't recreate the build, config, or DB state.

**Rules under the trunk-based model:**

1. **One release authority.** Every agent PR may carry provisional bump intent
   and a changelog fragment; exactly one actor (a human release owner or one
   piece of controlled automation) finalizes the version, tags, and
   publishes. Never two bump authorities: if fragments/changesets decide the
   number, don't also run semantic-release over commit messages deciding it
   again.
2. **Bump at landing, serialized.** VERSION files, manifests, and badges are
   single files that parallel branches collide on. Don't pre-claim numbers on
   long-lived branches; recompute the bump against latest `main` when the PR
   lands (merge queue or landing recheck) so two branches can't both ship
   2.36.1.
3. **Tag the trunk, after the release is real.** Annotated tag on the exact
   merged commit, after publish/verify succeeds—never from an unmerged agent
   branch. Protect tag names from force-move: an unprotected tag is a movable
   pointer, not a snapshot.
4. **Release branches only on demand.** This repo's model cuts none and rolls
   forward (CD style). A repo that must patch an older production release cuts
   one from the release tag, fixes on **trunk first** (with the test), and
   cherry-picks to the branch; nothing ever merges from the branch back to
   trunk. Urgent exception: a fix may start from the released commit and be
   carried forward to trunk.
5. **Changelog fragments, never a shared Unreleased section.** N parallel
   agents appending to one `CHANGELOG.md` section is a guaranteed conflict.
   Each PR adds its own `changelog.d/<PR>.<type>.md`; the release step
   compiles them (Keep a Changelog format, `YYYY-MM-DD` release dates) and
   fails if fragments are left over. Changesets (JS) also carries bump
   intent; towncrier (Python) only assembles notes—for parallel agents,
   prefer intent-carrying fragments.
6. **Humans review agent-drafted notes.** Agent-written summaries drop and
   misstate changes. The release owner reads the compiled draft against the
   actual diff before publishing.

**What superskills itself does:** `VERSION` is the single source of truth with
one reviewed bump per merged change (see [CLAUDE.md](CLAUDE.md));
`./scripts/sync-version.sh` stamps every plugin manifest from it. The
installed `/ship` owns the mechanics (bump classification, changelog entry,
PR). Tags, if ever adopted, happen after `/land-and-deploy`, never inside
`/ship`.

## The Workflow

### 1. Spec and plan work as vertical slices

Each feature is scoped end-to-end on its own isolated branch. Nothing touches the rest of the codebase until merged.

| Command | Role |
|---------|------|
| `/autopilot` | Run the whole chain for one feature: `/write-plan` (with `/plan-eng-review`) → `/plan-design-review` when there is UI → `/team` (or `/subagent-driven-development` when nothing is independent) → integrate → `/qa-full` → `/finish-branch`. Questions come before building; you make the merge or PR choice at the end |
| `/write-plan` | Generate a detailed implementation plan from the spec: TDD tasks, DRY/SOLID/YAGNI principles, a required Test Plan & Verification section + coverage target; auto-chains to `/plan-eng-review` to double-check and emit the Test Plan Artifact |
| `/autoplan` | Run automated CEO, design, and eng review chain on the plan |
| `/plan-eng-review` | Architecture, data flow, and test planning review |
| `/dbmap` | Map the database schema so agents work with accurate data models; its final step offers automatic regeneration after migrations (`.dbmap-auto`), so the map tracks the live schema without a separate command |

### 2. Launch the agent fleet (one per branch, 3-5 lanes at once)

Each agent works independently and spawns subagents. Exponentially faster than pair programming with AI one task at a time.

| Command | Role |
|---------|------|
| `/worktrees` | Create isolated git worktrees so each agent works on its own branch without interfering with others |
| `/pair-agent` | Coordinate multiple AI agents sharing browser and context across workspaces |
| `/team` | Run one plan's independent tasks side by side inside one branch: a worktree and implementer per lane, at most three at once, merged and verified before the next step |

> **Delegation rule: delegate for reasoning, never for fetching.** Spawn a
> subagent only when the task needs its specialist judgment, a review rubric,
> a debugging hypothesis, a design call. Never delegate to retrieve data the
> orchestrating session can read itself ("what's in this file?" → read it;
> "is this design broken?" → dispatch an agent). Delegating fetches turns
> clean orchestration into an expensive RPC mess.
>
> Any multi-agent setup must answer four known risks
> ([Anthropic's multi-agent research write-up](https://www.anthropic.com/engineering/built-multi-agent-research-system)
> measured ~15× token cost vs. plain chat):
>
> 1. **Token blow-up**: delegate only the few items needing deep judgment; read shared state (ledger, reports, maps) for the rest
> 2. **Latency**: run heavy delegations in the background; keep synchronous calls for quick, scoped questions
> 3. **Debuggability**: every delegation leaves a durable record (ledger entry, report file), not just chat scrollback
> 4. **Over-delegation**: enforce this rule in the orchestrator's own instructions, where the delegation decision is made
>
> **The delegation prompt itself is one contract sentence.** Whatever else
> the brief carries, it opens with the full contract — scope limit, tool
> limit, interaction ban, output shape: *"Work only on the delegated task,
> use only the tools available to you, do not ask the user questions, and
> finish with a concise result."* And when the orchestrator tracks parallel
> work as a todo list, multiple `in_progress` items are the intended
> semantics for parallel lanes — not a violation of single-item focus.
> (Both patterns recorded from the claw-code harness study, 2026-10-14.)

> **Bound the fleet.** Independent slices make lanes safe; they don't make
> them free. Every lane that opens its own PR runs `/qa-full`, so N simultaneous
> lanes spend tokens against the same quota window at N times the rate:
> the same token economics as the delegation risks above, one level up.
> "10+ agents" is fleet throughput across the day, not simultaneous lanes.
>
> 1. **Run 3-5 lanes at once, no more.** Slices beyond the cap queue and
>    start as lanes merge. Stagger the heavy gates (`/qa-full`, full test
>    suites) rather than firing them all in the same moment.
> 2. **Sequential work gets one lane.** Spreading dependent tasks across
>    parallel lanes just moves the queue; it doesn't remove it. Re-scope
>    into independent slices or stack them (see the git model) and run the
>    chain on a single lane.

### 3. Quality tools each lane uses while it builds

> These are for use during the work. `/qa-full` is not one of them: it runs once,
> at the end (step 6).

| Command | Role |
|---------|------|
| `/tdd` | Enforce Red-Green-Refactor so tests are written before code, not as an afterthought |
| `/test-coverage` | After the feature lands, find complex business logic, edge/corner cases, and past regressions left untested: write and apply the missing unit/integration/e2e tests, enforcing Google's Testing on the Toilet best practices (see `skills/test-coverage/rules/` for the full checklist) |
| `/playwright` | Run end-to-end tests with Playwright, automate UI verification |
| `/browse` | Direct Chromium browser control for manual-style automated QA |
| `/review` | Staff engineer-level code review focused on production readiness |
| `/code-review` | Review the working diff for correctness bugs + reuse/simplification cleanups (local `low`→`max` tiers; `ultra` for a deep multi-agent cloud review). `--fix` applies findings; `--comment` posts inline PR comments |
| `/simplify` | Apply reuse, simplification, efficiency, and altitude cleanups to the diff (quality only, no bug hunting; use `/code-review` for bugs) |
| `/clean-code` | In-tree KISS/DRY/SOLID/YAGNI cleanup of the diff, audit → fix → verify under green tests; invocable from any session or tool (what `/qa-full` runs instead of `/simplify`) |
| `/investigate` | Root cause analysis with hypothesis testing when something breaks |
| `/debug` | Systematic 4-phase debugging before proposing any fix |
| `/verify` | Require passing verification commands before any agent can finish |
| `/finish-branch` | Guide branch cleanup and merge decisions when implementation is complete |

### 4. Performance & database optimization

> **Performance should be audited across every layer (DB and frontend), not just discovered in production under load.**
>
> - Run `/dbmap` first to map the schema; it will automatically flag missing indexes on foreign keys and common query patterns
> - Run `/db-optimize` on any feature that adds or modifies DB queries: catches N+1s, join opportunities, and slow queries before they ship
> - Run `/web-perf` on any feature that adds or changes frontend code: measures Core Web Vitals (LCP, INP, CLS), render-blocking resources, bundle impact, and layout shifts against a live dev server
> - Run `/perf-profile` when response times degrade or before a launch to establish a baseline
> - Implement `/cache-strategy` for any data that is read far more than it is written

| Command | Role |
|---------|------|
| `/dbmap` | Map database schema and automatically flag missing indexes (FK columns, common query patterns) |
| `/db-optimize` | N+1 detection, EXPLAIN analysis, slow query log review, join opportunities, per-endpoint DB call audit |
| `/web-perf` | Core Web Vitals (LCP, INP, CLS) measurement, render-blocking resource detection, bundle size analysis, layout shift tracing, runs against a live dev URL via Chrome DevTools MCP |
| `/perf-profile` | Code execution time, DB call time, bottleneck identification across app and DB layers |
| `/cache-strategy` | Permanent cache-first strategy: read from cache, write on first miss, invalidate only on data change (no TTL) |

### 5. Security layer (runs alongside development and again after every merge)

> **Security and QA should run at multiple points, not just once.**
>
> New code introduced after an initial review can reintroduce vulnerabilities or break functionality. The right model is:
>
> 1. **Before writing code**: `/cso` and `/defense` surface threat model concerns that shape the design
> 2. **During development**: security checks catch issues while context is fresh and before bad patterns spread
> 3. **In the PR pipeline**: `/review` re-runs on every diff, so new code is always checked
> 4. **After each merge to main**: run `/pentest` and `/fuzz` again; merged code from other branches may create new attack surfaces when combined
>
> Treating security as a one-time gate at the end is the mistake. Continuous checks are cheap; a post-ship breach is not.

| Command | Role |
|---------|------|
| `/cso` | OWASP Top 10 and STRIDE threat modeling |
| `/defense` | Enforce secrets management, auth, and encryption standards |
| `/pentest` | Scan source code and network for vulnerabilities |
| `/fuzz` | Web fuzzing to surface unexpected attack surfaces before shipping |

A PreToolUse hook also scans every `git push` Claude runs. It blocks the push when an unpushed local commit holds a secret, using its own gitleaks config so a repo's allowlist cannot hide a key. It needs `gitleaks` installed and skips with a note when it is missing. Bypass once with `SECRETS_PREPUSH=0`. It covers pushes Claude runs; terminal pushes stay with the git pre-push hook.

**Git pre-push hook for your own repos (opt-in).** `./setup --git-hooks <repo>` installs a real git hook, so it covers pushes from a terminal or any tool. It scans the commits being sent with gitleaks (new branches included, and secrets added while resolving a merge; repo attributes and `.gitleaksignore` cannot hide one; commit and tag messages are not scanned), keeps any existing pre-push hook as `pre-push.chained` and still runs it, and installs nothing where the hooks directory is inside the work tree (husky) or shared through `core.hooksPath`; it prints how to call `scripts/prepush-gate.sh` yourself instead. Without `gitleaks` installed it warns and lets the push through. `./setup --qa-gate <repo>` also refuses pushes to `main` or `develop` unless `/qa-full` recorded a SHIP-READY pass for that exact commit (turn it off with `git config --unset superskills.qaGate`). Bypass once with `SECRETS_PREPUSH=0`, `QA_GATE=0` or `--no-verify`. The hook points at this checkout, so re-run the command if you move it. To remove it, move `pre-push.chained` back to `pre-push`, or delete `pre-push` if there is none.

### 6. Ship

> **Gate the feature before you ship it.** The commands in steps 3–5 are run
> individually during development. `/qa-full` is the single orchestrator that
> re-runs the relevant subset, scoped to the branch diff (`base..HEAD`), and
> emits one pass/fail ship-readiness verdict. Run it once, right before a PR,
> merge or deploy:
>
> ```
> all work done → integrate branches → /qa-full → /finish-branch → /ship
> ```
>
> | Situation | Run `/qa-full`? |
> |---|---|
> | A task in the plan is finished, others remain | No |
> | A lane is finished and gets its own PR | Yes, on that lane |
> | A lane is finished but will be merged with others first | No, wait for the integrated branch |
> | All lanes are merged into one branch, about to ship | Yes, once |
> | Commits were added after a SHIP-READY verdict | Yes, again |
>
> It reuses `/daily-qa`'s trigger matrix but is branch-scoped, present-human
> (so it actually runs the interactive checks `/daily-qa` leaves at report-only or only recommends: browser test and fixes, `/web-perf`, visual check, dynamic `/a11y`, `/humanize` on changed user-facing docs), and it is an
> **audit → fix → verify pipeline**, not a report: each triggered check runs,
> the pipeline fixes what it found (one atomic commit per fix, never a push),
> then re-runs the check and the test suite to prove the fix. CRITICAL/HIGH
> findings that survive the fix rounds are blockers and stop the gate.
>
> **It also enforces that the work was actually done, not just recommended.**
> Every triggered check (security, performance, browser QA, design, a11y,
> coverage) must resolve in the pipeline's **accounting ledger** (exact
> vocabulary and MANDATORY rules: `skills/qa-full/SKILL.md`, Hard rules); a
> triggered-but-unaccounted check is itself a blocker, and a project can mark a
> check **MANDATORY** in `CLAUDE.md` so a skip no longer passes. Phase-5 caveat: the gate runs *before*
> `/finish-branch`/`/ship`, so it enforces the pre-ship half (fresh test/build
> evidence) and is the hard precondition for ship. It cannot verify steps that
> happen after it.

| Command | Role |
|---------|------|
| `/qa-full` | Pre-ship QA pipeline: audit → fix → verify. Full fan-out (tests, `/review` + `/clean-code`, `/defense`, `/db-optimize`, `/web-perf`, browser test, visual check, `/a11y`, `/test-coverage`, `/humanize` warnings-tier on changed user-facing docs, `/eval` ask-first on AI-behavior file diffs) on the branch diff, fixes what it finds, re-verifies, → pass/fail ship-readiness verdict, with an **accounting ledger** that blocks if a triggered check wasn't run, was left unfixed, or wasn't explicitly skipped-with-reason. Run once, after all work is integrated, before `/finish-branch` and `/ship` |
| `/hostile-qa` | Optional, run by hand: puts a finished change under bad conditions (malformed input, interruption, stale state, hangs, false success), fixes what breaks and proves the fix. Not part of `/qa-full` |
| `/ship` | Sync tests, automate CI/CD, and submit the PR |
| `/land-and-deploy` | Merge, deploy, and verify production |

#### Run the whole suite once per tree

A full suite run is expensive, so it should happen once per distinct code
state, not once per step. `scripts/suite-stamp.sh` records a pass keyed on the
git tree hash (the content of the code, not the commit). Anything that lands
the same tree reuses the stamp: a fast-forward merge, or a squash onto an unchanged base,
skips the run, while a merge commit that pulled in new work from `main` is a
new tree and runs again.

```bash
scripts/suite-stamp.sh init '<command>' # once per repo: one quoted argument, no tab or newline; installs the pre-push gate unless a pre-push hook or an in-repo hooks dir (husky) is already in use
scripts/suite-stamp.sh ensure           # run the suite unless this tree already passed
scripts/suite-stamp.sh status           # show the command, HEAD's stamp, and whether the gate is live
scripts/suite-stamp.sh check <commit>   # exit 0 if that commit's tree has passed
```

- `/finish-branch` calls `ensure`, so the suite runs once before the merge.
- A pre-push hook blocks a push to `main` or `master` whose tip tree has no stamp.
- Deploy scripts should call `suite-stamp.sh check <commit>` and skip their own
  full-suite run when it exits 0 (build once, promote).
- `/qa-full` never runs the whole suite. It runs the checks scoped to the diff.
- Exit codes: 0 ok, 1 not stamped (`check`), 3 the script itself refused (not set up, dirty tree, bad arguments); anything else is the suite's own code.
- If a non-superskills pre-push hook already exists, or the hooks dir is inside the work tree (husky, `.githooks`), `init` leaves it alone and only prints how to call the gate from it. `status` says whether the gate is live.
- `SUITE_GATE=0 git push` bypasses the gate. The block message does not mention it, on purpose.

Limits, stated plainly:

- `git push --no-verify` skips the hook.
- Merges made in a web UI or with `gh pr merge` never run the local hook, so they are not gated.
- Stamps are local files and can be forged. They do not travel between clones, so in a multi-author repo CI should run the suite itself as the merge gate.
- Only `main` and `master` are gated.
- The gate fails open when git or its library is missing, and repos that never ran `init` are untouched.
- Changing the configured suite command invalidates old stamps.
- On a push of several commits, only the tip tree is checked.
- The gate trusts the exit code. A suite that skips tests for a missing tool
  still exits 0 and would stamp, so configure `init` with a wrapper that fails
  on skips.

---

## Background cadence (runs independently of any feature branch)

> The 6-step pipeline above is **per feature branch**. Some checks need to run continuously across the whole repo, regardless of which branch anyone is on: to catch drift, regressions, and new vulnerabilities introduced by *merged* code from other branches.
>
> `/daily-qa` is that continuous layer. **Run it every morning**, manually (`/daily-qa` in your terminal) or on autopilot with `/loop 24h /daily-qa` to have it fire once per day without thinking about it. It does **not** replace the per-branch pipeline. It produces a dated report that surfaces *new work* (bugs, flakes, dep drift, perf regressions, frontend slowness, untested paths, OWASP issues), which then flows into normal fix branches that go through the full 6-step pipeline.

```
Per-branch pipeline (6 steps above)        Background cadence (daily)
  spec → plan → tdd → code → debug  ←─┐      /daily-qa
       → verify → defense → ship       │       ├─ auto: /code-review (commit bug scan, local tier)
                                       │       ├─ auto: /defense (basic OWASP)
                                       │       ├─ auto: /db-optimize (if DB changed)
   New fix branches start here  ───────┘       ├─ recommends: /code-review ultra (high-stakes findings)
                                               ├─ recommends: /web-perf (if frontend changed)
                                               ├─ recommends: /pentest, /qa-full, /debug, /verify
                                               └─ writes daily-qa-reports/YYYY-MM-DD.md
```

> **Frontend perf regressions are easy to miss.** A change to a React component, bundler config, or CSS file can silently inflate bundle size or tank LCP. `/daily-qa` detects frontend file changes and recommends `/web-perf` with the affected routes. Run it against your local dev server before the slowness reaches production.

| Command | Role |
|---------|------|
| `/daily-qa` | Daily evidence-grounded sweep: CI → commits → deps → perf → coverage. The commit bug scan is powered by `/code-review` (local tier, auto-run); also always auto-runs `/defense` (basic OWASP on changed files) and `/db-optimize` when DB/ORM/SQL changed; recommends `/web-perf` when frontend files changed, `/humanize` when user-facing docs changed, and `/eval` when AI-behavior files changed (prompts, skill or agent instructions, LLM/RAG config). Recommends heavier follow-ups (`/code-review ultra`, `/pentest`, `/qa-full`, `/debug`, `/perf-profile`, `/verify`) with exact commands, never auto-runs them. Output: dated report under `daily-qa-reports/`. |

**Run it daily. Two options:**

```bash
# Manual: run once in your terminal each morning
/daily-qa

# Autopilot: keep a Claude Code session running the loop
/loop 24h /daily-qa
```

**Why some commands are recommend-only:**
- `/code-review ultra` runs a deep multi-agent review in the cloud: billed and user-triggered, so it can't auto-run. The local `/code-review` tiers (which power the daily commit bug scan) read the diff only and are safe to run unattended.
- `/web-perf` requires Chrome DevTools MCP and a live dev URL. It must be run interactively against a running app.
- `/pentest` runs its source-hunt pipeline in-harness by default (the session's own model) and requires authorization confirmation per run; with clearwing installed, its full pipeline can run agent-driven on the session via the bundled bridge (no provider) and network probing drives its MCP machinery. Only provider-driven runs bill its LLM provider, all ask-first.
- `/qa-full` fixes and commits with a human present, wrong shape for unattended runs.
- `/debug`, `/verify`, `/perf-profile` are per-issue deep-dives; auto-running them on every finding would be slow and noisy.

---

## Quota resilience (usage-limit hard stops)

> A usage-limit hard stop is a shutdown, not an obstacle. Thrashing against
> the limit burns the remaining window and doubles the next session's cost;
> salvaging cleanly makes the resume cheap.

Any agent in this workflow that hits its own usage limit runs
`/quota-resilience` (`skills/quota-resilience/SKILL.md`): commit the
complete work, `wip:`-commit or revert the rest so `git status` ends clean,
write a committed `QUOTA-RESUME.md` (goal / done / in flight / next steps /
verify), report exact state, and offer at most one bounded restart, via the
host's scheduler (ZCode) or a one-shot OS entry (launchd / systemd-run /
cron) driving the CLI's headless resume (`claude -c -p`,
`codex exec resume --last`, `opencode run -c`). A scheduled run is a
spending decision: propose it and get an explicit yes first (ZCode's
off-peak queue is the zero-cost path). A session resuming after a stop
reads the note before anything else and deletes it once the goal verifies.
Subagents hand back the same way: state plus note, never a silent partial.


---

## What is a vertical slice?

A vertical slice means one branch contains every layer a feature needs to work (UI, API, business logic, database, and tests) all together, all shippable as a unit.

The contrast is **horizontal slicing**, where work is split by layer: one branch does all the backend, another does all the frontend, a third writes the tests. Agents block on each other. Nothing works end-to-end until everything is merged. Integration risk is deferred until the worst possible moment.

A vertical slice cuts through every layer for a single feature. The branch is independently deployable and testable the moment it's done.

```
HORIZONTAL SLICES                    VERTICAL SLICES
(by layer — agents block each other) (by feature — agents are independent)

Feature A  Feature B  Feature C      Feature A   Feature B   Feature C
    │          │          │          ┌─────────┐ ┌─────────┐ ┌─────────┐
────┼──────────┼──────────┼──── UI   │ UI      │ │ UI      │ │ UI      │
    │          │          │          │ API     │ │ API     │ │ API     │
────┼──────────┼──────────┼──── API  │ Logic   │ │ Logic   │ │ Logic   │
    │          │          │          │ DB      │ │ DB      │ │ DB      │
────┼──────────┼──────────┼──── DB   │ Tests   │ │ Tests   │ │ Tests   │
    │          │          │          └─────────┘ └─────────┘ └─────────┘
────┼──────────┼──────────┼──── Tests  branch-a    branch-b    branch-c
    ↓          ↓          ↓           (ships)      (ships)     (ships)
 waits      waits      waits       independently independently independently
```

Each vertical slice lives on its own git branch (via `/worktrees`) and is owned by one agent. Nothing touches shared code until the PR merges.

---

### What goes in a vertical slice by framework

The exact files vary by stack, but the principle is the same: every file the feature needs, in one branch.

**Next.js (App Router)**
```
feature/user-invites
├── app/
│   └── invites/
│       ├── page.tsx          ← UI (server component)
│       ├── InviteForm.tsx    ← UI (client component)
│       └── actions.ts        ← Server action (middleware layer)
├── lib/
│   └── invites.ts            ← Business logic
├── db/
│   └── migrations/
│       └── 0012_invites.sql  ← Database migration
└── tests/
    ├── invites.unit.test.ts  ← Unit tests
    └── invites.e2e.test.ts   ← End-to-end tests
```

**Rails (MVC)**
```
feature/user-invites
├── app/
│   ├── controllers/
│   │   └── invites_controller.rb   ← Routing + request handling
│   ├── models/
│   │   └── invite.rb               ← Business logic + validations
│   └── views/
│       └── invites/
│           ├── index.html.erb      ← UI
│           └── new.html.erb        ← UI
├── db/
│   └── migrate/
│       └── 20240101_create_invites.rb  ← Migration
└── spec/
    ├── models/invite_spec.rb           ← Unit tests
    ├── controllers/invites_spec.rb     ← Controller tests
    └── system/invites_spec.rb          ← E2E tests
```

**FastAPI + React (separate frontend/backend in one repo)**
```
feature/user-invites
├── backend/
│   ├── routers/
│   │   └── invites.py        ← API endpoints
│   ├── services/
│   │   └── invite_service.py ← Business logic
│   ├── models/
│   │   └── invite.py         ← DB model (SQLAlchemy)
│   └── alembic/
│       └── versions/
│           └── 0012_invites.py  ← Migration
├── frontend/
│   └── src/
│       ├── pages/
│       │   └── Invites.tsx   ← Page component
│       └── components/
│           └── InviteForm.tsx ← Form component
└── tests/
    ├── test_invites_api.py   ← API tests (pytest)
    └── invites.spec.ts       ← UI tests (Playwright)
```

**iOS (SwiftUI)**
```
feature/user-invites
├── Views/
│   ├── InviteListView.swift  ← UI
│   └── InviteFormView.swift  ← UI
├── ViewModels/
│   └── InviteViewModel.swift ← State + business logic
├── Models/
│   └── Invite.swift          ← Data model
├── Services/
│   └── InviteService.swift   ← API calls
└── Tests/
    ├── InviteViewModelTests.swift  ← Unit tests
    └── InviteUITests.swift         ← UI tests
```

---

### The rule of thumb

If an agent can build, run, and test the feature without touching any other branch, it's a valid vertical slice. If it needs to wait for another agent to finish a shared layer first, it's a horizontal slice, redesign the scope.

---

### Vertical slices are independently deployable: and safely reversible

A true vertical slice has two properties beyond just "all layers together":

**1. It owns its own data.** Each slice gets its own new DB tables or columns; it never restructures existing ones. This means the migration can be applied and rolled back cleanly. Other features keep working whether the slice is present or not.

**2. It can be toggled off without breaking production.** Because it has its own tables and its UI entry points are new (a new route, a new button, a new API endpoint), removing the slice doesn't break existing code. You can deploy it dark, test it, then expose it, or roll it back entirely by reverting the branch.

```
WRONG — not a real vertical slice:
  feature/user-invites alters the existing `users` table
  → rolling back breaks the users feature
  → other branches that touched `users` now conflict

RIGHT — a real vertical slice:
  feature/user-invites creates a new `invites` table
  → rolling back is safe — nothing else references it
  → the feature can be deployed dark and enabled later
```

This is what makes parallel agents safe at scale. Ten agents can each add new tables and new endpoints simultaneously. None of them can break each other because they never modify shared state. They only add to it.

---

## Evaluate AI-behavior changes like code changes

> A prompt edit, a skill rewording, a RAG pipeline tweak, an agent-loop
> change: these are **behavior changes**. "It looks better" is not evidence;
> without an evaluation the change is untested code, and you cannot tell help
> from harm.

Run **`/eval`** (the public export lives at
[ariadoss/eval](https://github.com/ariadoss/eval)): it builds the synthetic
eval set, writes the judge, calibrates it against human labels, and gates the
change. The full method, with the metric definitions and example code, is
[`evals/METHODOLOGY.md`](evals/METHODOLOGY.md); this repo's own suite and
analysis protocol are [`evals/RUBRIC.md`](evals/RUBRIC.md) (run with
`claude plugin eval`; runs cost model calls, so they are a release step, not
part of `./tests/run.sh`). Review-time smells worth naming: accuracy-only
reporting, an uncalibrated judge trusted at scale, thresholds chosen after
seeing the A/B result.

---

## Why security alongside development, not after?

Running security late is a known failure mode. Late-stage findings require expensive rearchitecting. Running it early means the threat model informs the design. Running it again after every merge catches the regression case: new code from other branches that wasn't in scope for the original review.

The `/review` command is designed for this: it runs on every PR diff automatically, so security and correctness checks are always current.
