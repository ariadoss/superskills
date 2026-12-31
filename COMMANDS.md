# Superskills Commands

## Maintenance

| Command | Description |
|---------|-------------|
| `/superskills-upgrade` | Upgrade superskills to the latest version: pulls from GitHub, re-runs setup, reports version change |
| `/superskills` | Load a skill pack or one skill into context on demand: `/superskills design` or `/superskills marketing` loads that pack's index (names, descriptions, paths); `/superskills <skill-name>` loads and follows that skill. Read-only. |
| `/superskills-doctor` | Read-only readiness check (install kind, linked skills, VERSION vs plugin manifests, gstack real-vs-vendor, the ZCode target, bun/optional tools) as a status table with a verdict that is never "ready" while a required check is blocked. Diagnoses only; `/superskills-upgrade` fixes. |

---

## Core Skills

Core skills live in the default `coding` pack; `content` and `startup` are the opt-in add-ons — the README's [packs table](README.md#packs-choose-what-gets-installed) maps every skill to its pack.

### Dev Methodology

| Command | Description |
|---------|-------------|
| `/tdd` | Test-Driven Development: RED-GREEN-REFACTOR enforcement |
| `/debug` | Systematic debugging: 4-phase root cause analysis before proposing fixes |
| `/code-review` | Review the current diff for **correctness bugs** + reuse/simplification/efficiency cleanups. Tiers: `low`/`medium` (fewer, high-confidence), `high`→`max` (broader), `ultra` (deep multi-agent cloud review). `--fix` applies findings; `--comment` posts inline PR comments. The DRY/reuse axis catches duplicated logic. |
| `/simplify` | Apply reuse, simplification, efficiency, and **altitude** (right abstraction level) cleanups to the changed code, and apply the fixes. **Quality only, does not hunt for bugs** (use `/code-review` for that). The reuse axis is DRY enforcement; altitude is the nearest proxy for SOLID-style abstraction. |
| `/daily-qa` | Daily repo health check: scans recent commits, CI failures, dep/SDK drift, perf regressions, and untested paths. Commit bug scan is powered by `/code-review` (local tier); always auto-runs `/defense` (basic OWASP) on changed files; auto-runs `/db-optimize` when DB code changed; recommends `/code-review ultra`, `/pentest`, `/qa-full`, `/web-perf`, `/humanize` (when user-facing docs changed), and `/eval` (when AI-behavior files changed) for heavier follow-up. Evidence-only (no speculation). |
| `/clean-code` | Audit → fix → verify the branch diff against **KISS, DRY, SOLID, YAGNI** (per `ENGINEERING_STANDARDS.md`: duplicated logic, mixed responsibilities, needless abstraction, dead code), applying the smallest safe refactor per finding under a green suite, one atomic commit each. Quality only, no bug hunting. In-tree counterpart to the built-in `/simplify`, invocable from any session or tool; `/qa-full` Step 3 runs it. |
| `/basic-review` | Read-only correctness review of pending changes: correctness, security, reliability/performance and contract risk, each finding cited as `file:line` with why it is wrong and a fix. Needs no external install; `/qa-full` and `/daily-qa` run it when gstack's `/review` is unavailable. |
| `/qa-full` | Pre-ship QA **pipeline**: audit → fix → verify. Runs the full multi-dimensional fan-out (tests, `/review` + `/clean-code`, `/defense`, `/iac-scan`, `/fuzz`, `/db-optimize`, `/web-perf`, a browser test, a visual check, `/a11y`, `/test-coverage` + `/playwright`, `/humanize` warnings-tier on changed user-facing docs, `/eval` ask-first on AI-behavior file diffs) scoped to the branch diff, **fixes what each check finds** (atomic commits, no push), re-runs each check to prove the fix, then emits a **pass/fail ship-readiness verdict** on the repaired branch. Same trigger matrix as `/daily-qa` but branch-scoped, present-human, and fixing instead of recommending. Run it once, after all work is finished and every parallel branch is merged in, before a PR, merge or deploy. |
| `/hostile-qa` | Optional, run by hand: puts a finished change under bad conditions (malformed input, interruption, stale state, hangs, false success), fixes what breaks and proves the fix. Not part of `/qa-full` |
| `/worktrees` | Creates isolated git worktrees for parallel feature development |
| `/cli-for-agent` | Design or review CLIs so coding agents can run them reliably: non-interactive flags first, layered --help with copy-pasteable examples, fail-fast errors carrying a correct invocation, idempotency, --dry-run/--yes |
| `/copyedit` | Mechanical copyedit of markdown prose: doubled words, a/an for known-safe words, space before punctuation, never-valid forms like "could of", and a dash pass. Writes a corrected copy plus a ledger; the model then confirms or reverts each fix. Voice and structure are out of scope |
| `/quota-resilience` | Usage-limit hard stops, handled: commit complete work, clean tree, committed `QUOTA-RESUME.md`, exact-state report, one bounded auto-restart (host scheduler, or a one-shot launchd/systemd/cron entry driving the CLI's headless resume — `claude -c -p`, `codex exec resume --last`, `opencode run -c`); resuming sessions pick up from the note |
| `/finish-branch` | Guides branch cleanup and merge decisions when implementation is complete |
| `/diff-walkthrough` | Present a changeset for comprehension: core logic first, wiring condensed, boilerplate summarized; pseudocode for dense hunks, old-vs-new traces on surprising changes. Explains, does not judge |
| `/verify` | Pre-merge validation: requires running verification commands and confirming output before success claims |
| `/eval` | Measure whether a change to AI behavior (prompt wording, a skill description or body, an agent loop, a RAG pipeline) actually helped, the way a code change is measured: binary quality dimensions, a grid-sampled synthetic eval set with negative controls and a generated response side, a hand-labeled answer key, a judge written like code, then judge calibration via `toolkit/calibrate.py` (TP/TN/FP/FN counts, TPR, TNR, accuracy, precision, harsh/lenient bias reading) before gating on thresholds set before the run. Not the harness command `claude plugin eval`, and not a substitute for code tests. |
| `/autopilot` | Takes one feature from request to a shippable branch by running the existing workflow in order: `/write-plan` with `/plan-eng-review`, `/plan-design-review` when there is UI, `/team` (which falls back to `/subagent-driven-development`), integration, `/qa-full`, then the `/finish-branch` choice. Asks its questions before building; never pushes, merges or deploys. |
| `/deep-interview` | Clarify vague requirements through one question at a time, then save a checkable spec for user approval before `/write-plan`. |
| `/write-plan` | Detailed implementation planning from a spec: embeds TDD tasks, DRY/SOLID/YAGNI principles, a required **Test Plan & Verification** section, and a concrete coverage target. Auto-chains to `/plan-eng-review` for an independent double-check (which emits the Test Plan Artifact `/qa-full` consumes) before execution. |
| `/skillify` | Turn hard-won finished work into a reusable SKILL.md after checking that it is nontrivial, context-specific, and repeatable. |
| `/debrief` | Take the current session apart and route each lesson to a skill edit, rule, memory, script or hook, after checking whether a skill already covers it. Proposes only. |
| `/prune-skills` | Find redundant or superseded skills using overlap, real usage counts and context cost. Proposes only; never deletes without a yes. |
| `/subagent-driven-development` | Executes a `/write-plan` plan in the current session: fresh implementer subagent per task, task-scoped review after each, broad whole-branch review at the end. The **recommended** execution mode when subagents are available. |
| `/tickets` | Markdown ticket board shared by a repo's worktrees: claim by priority, one worker per ticket, fresh-context review gate, decisions queued for you |
| `/team` | Builds a `/write-plan` plan with several agents at once: independent tasks from the plan graph each get a git worktree and an implementer, every task is reviewed, and the lanes are merged into one feature branch. A plan with nothing independent goes to `/subagent-driven-development`. Never pushes or opens a PR. |
| `/executing-plans` | Executes a `/write-plan` plan in a separate session with human-in-the-loop review checkpoints between tasks: the fallback when subagents aren't available. |
| `/handoff` | Write a per-session `handoff-<session-id>.md` for the session that resumes this work: in-progress state, exact next steps, this session's reference (path + resume command). Manual, or auto-triggered at 90% of the context window, 90% of the 5-hour usage window, or 95% of the weekly window (never on a session's first prompt). Composes with `/quota-resilience` (which folds and deletes the file at the hard stop). |

### Performance & Database

| Command | Description |
|---------|-------------|
| `/db-optimize` | Database performance audit: N+1 detection, EXPLAIN analysis, slow query log, join opportunities, per-endpoint DB call counts, missing index flags |
| `/perf-profile` | Application performance profiling: code execution time, DB call time, bottleneck identification across app and DB layers |
| `/web-perf` | Frontend performance audit: Core Web Vitals (LCP, INP, CLS), render-blocking resources, bundle size, layout shifts, against a live dev URL via Chrome DevTools MCP |
| `/cache-strategy` | Implement permanent cache-first strategy: check cache before DB, write on first read, invalidate only on data change (Play Framework model, no TTL) |

### Security

| Command | Description |
|---------|-------------|
| `/pentest` | Authorized security testing — in-harness pipeline by default; clearwing optional: agent-driven on the session via the bundled bridge (no provider spend; session tokens only), MCP network machinery, or provider-driven runs (billed, ask-first); against a live authorized web app, vendored Shannon (Mode 5) attacks it agent-driven on the session and keeps only PoC-proven findings |
| `/fuzz` | Web fuzzing via ffuf |
| `/defense` | Defense-in-depth: OWASP Top 10, secrets, auth, encryption |
| `/iac-scan` | Infrastructure-as-Code security scan: Dockerfiles, docker-compose, Terraform, Pulumi, Bicep, Kubernetes/Helm, CI/CD workflows; flags root containers, open ingress, wildcard IAM, exposed secrets; `drift` compares live settings and ports with the code, read-only and only when asked |
| `/vet-skill` | Vets a third-party skill, plugin or MCP server before install: a read-only scanner plus a reviewer pass that ends in a block, caution or clean verdict with cited lines |

### Startup

| Command | Description |
|---------|-------------|
| `/validate-idea` | Validate a business idea using the minimalist entrepreneur framework before building |
| `/pricing` | SaaS pricing strategy frameworks using minimalist entrepreneur principles |
| `/minimalist-review` | Review any business decision or plan through the minimalist entrepreneur lens |

### Knowledge & Content

| Command | Description |
|---------|-------------|
| `/tapestry` | Extract content from URLs and create action plans |
| `/youtube` | Download YouTube video transcripts from a URL |
| `/article` | Extract clean text from web articles and blog posts |
| `/kb-advisor` | Search and synthesize from connected knowledge bases |
| `/content-writer` | Content creation backed by knowledge base research |

### Testing

| Command | Description |
|---------|-------------|
| `/test-coverage` | Finds complex business logic, edge cases, corner cases, and past regressions that lack tests, then **writes and applies** the missing unit/integration/E2E tests, enforces Google's Testing on the Toilet best practices (see `skills/test-coverage/rules/` for the full checklist). `/qa-full` Step 9 runs it to close the coverage gaps it finds. |
| `/playwright` | E2E testing with Playwright |
| `/a11y` | Accessibility audit: WCAG 2.2 AA, screen-reader compatibility, keyboard navigation, focus management, ARIA correctness, color contrast, reduced-motion; static diff-scoped pass plus optional dynamic axe pass |

### Codebase Context

| Command | Description |
|---------|-------------|
| `/dbmap` | Generate a database schema map (DBMAP.md); its final step offers to enable automatic regeneration after migration commands run (Rails, Django, Alembic, Prisma, Knex, Sequelize, Goose, Dbmate, Flyway, Liquibase, TypeORM, Drizzle — writes `.dbmap-auto`) |
| `/dbmap-auto-off` | Disable automatic database schema map updates |

Historical: `/repomap` (+ its auto toggles) and `/graphify` were removed in 2.39.0 — five eval-gated experiments measured no agent-context utility for static maps against tool-using agents; the repomap tool lives on in the standalone [ariadoss/repomap](https://github.com/ariadoss/repomap) repo.

---

## gstack (by Garry Tan)

> **Prerequisites:** `bun` v1.0+, Claude Code. Installed automatically by `./setup`.
> **Commands install with short names** (e.g. `/review`, `/investigate`, `/browse`); superskills runs gstack's setup with `--no-prefix`. A few names overlap with superskills' own skills (notably `/dbmap`); where they collide, superskills' version is symlinked last and wins. To keep the `gstack-` prefix instead (avoiding all collisions), re-run `~/.claude/skills/gstack/setup --prefix`.
> **Vendor copy:** `vendor/gstack/` in this repo backs up all skill definitions (SKILL.md plus the sections/specialists/checklist markdown they load) in case the upstream repo is removed. Refresh it with `./scripts/sync-gstack.sh` whenever the live install moves ahead. `./setup` installs it only as a stopgap, when the real clone fails or the vet gate holds it, and marks it. A failed clone is retried on every later run; a held one waits for `--upgrade-third-party` or `--accept <sha>` (`scripts/lib/gstack-install-lib.sh`).

### Planning & Strategy

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/office-hours` | YC-style startup validation: six forcing questions that expose assumptions before writing any code | `/validate-idea` (similar intent; gstack is more aggressive/Socratic, superskills is framework-based) |
| `/plan-ceo-review` | Founder-mode plan review: rethinks the problem, finds the 10-star product | `/minimalist-review` (both challenge plans; gstack focuses on product scope, superskills on lean principles) |
| `/plan-eng-review` | Engineering architecture review: locks in data flow, testing strategy, and execution plan | `/write-plan` (both produce implementation plans; gstack is interactive review of an existing plan, superskills generates from scratch) |
| `/plan-design-review` | Designer's eye plan review: rates design dimensions 0–10 before implementation | `/design-polish` (design-skills) (post-build polish vs. pre-implementation review) |
| `/plan-devex-review` | Developer experience plan review: evaluates DX personas and integration surfaces | — |
| `/autoplan` | Automated pipeline: runs CEO → design → eng → DX review chain with auto-decisions | — |
| `/plan-tune` | Self-tuning question sensitivity for gstack reviews based on developer psychographic | — |
| `/spec` | Turn vague intent into a precise, executable spec in five phases | `/write-plan` (**upstream of it**: spec pins down *what*; write-plan produces the *how* with TDD tasks) |

### Development & Review

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/review` | Pre-landing PR review: checks SQL safety, LLM trust boundaries, rate limiting, and production readiness | `/verify` (**different focus**: gstack reviews the diff for security/correctness, superskills enforces running verification commands before declaring done, use both) |
| `/investigate` | Systematic root-cause debugging: four phases: investigate, hypothesize, test, confirm | `/debug` (**very similar**: both 4-phase systematic debugging. gstack uses browser for live investigation; superskills is code-only. **Prefer `/investigate` if browser access matters, `/debug` for pure code issues**) |
| `/health` | Code quality dashboard: runs type checker, linter, test suite, and scores 0–10 with trends | — |
| `/codex` | Cross-model code review: runs the same diff through Claude + OpenAI Codex independently | — |
| `/document-generate` | Generate missing documentation from scratch for a feature, module, or entire project | — |
| `/diagram` | Turn an English description or mermaid source into a diagram triplet: source, editable .excalidraw, rendered SVG + PNG | — |
| `/deslop-shared-libs` | Find worthwhile shared-code extractions in recent work | `/clean-code` (both extract duplicated logic; `/clean-code` is diff-scoped and refactors under a green test suite) |

### QA & Testing

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/browse` | Fast headless Chromium control (~100ms/command): navigate, click, screenshot, assert | — |
| `/open-gstack-browser` | Launch GStack Browser: a visible, AI-controlled Chromium with a live activity sidebar, sidebar chat and anti-bot stealth, so you watch every action. Also available as `/connect-chrome` (gstack's backwards-compatible alias) | `/browse` (same engine, headless) |
| `/setup-browser-cookies` | Import real browser cookies into the headless session for authenticated testing | — |
| `/benchmark` | Performance regression detection: establishes baselines and detects regressions | — |
| `/benchmark-models` | Cross-model benchmark: runs the same prompt through Claude, OpenAI, and others | — |
| `/ios-qa` | Live-device iOS QA for SwiftUI apps | `/qa-full` (its browser test is the web counterpart) |
| `/ios-fix` | Autonomous iOS bug fixer: the fix loop behind `/ios-qa` | — |
| `/ios-design-review` | Visual design audit for iOS apps on real hardware | `/qa-full` (its visual check is the web counterpart) |
| `/ios-sync` | Regenerate the iOS debug bridge against the latest upstream gstack templates | — |
| `/ios-clean` | Remove the DebugBridge SPM package and all `#if DEBUG` wiring from an iOS app before shipping | — |

### Design

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/design-consultation` | Understands your product, researches the landscape, proposes a complete design system (type, color, layout, spacing, motion) with previews | `/design-direction` (design-skills) |
| `/design-shotgun` | Generate several AI design variants, open a comparison board, collect structured feedback, and iterate | — |
| `/design-html` | Design finalization: production-quality HTML/CSS from an approved design | — |

### Security

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/cso` | Chief Security Officer mode: OWASP Top 10, STRIDE threat modeling, secrets archaeology | `/defense` (**very similar**: both cover OWASP Top 10 and secrets/auth. gstack-cso adds STRIDE threat modeling and is more systematic; `/defense` is a lighter checklist pass. **Prefer `/cso` for a deep audit, `/defense` for a quick review**) |
| `/careful` | Safety guardrails: warns before `rm -rf`, `DROP TABLE`, force-push, and other destructive commands | — |
| `/freeze` | Lock edits to a specific directory for the session: blocks `Edit` and `Write` outside the boundary | — |
| `/unfreeze` | Remove the freeze boundary set by `/freeze` | — |
| `/guard` | Combined safety mode: destructive command warnings + directory-scoped edits | — |

### Shipping & Deployment

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/ship` | Full ship workflow: sync base branch, run tests, review diff, bump VERSION, create PR | `/finish-branch` (**similar end goal**: gstack-ship is automated and opinionated (VERSION bump, CI); finish-branch is interactive and guides the decision. **Use `/ship` when you want automation, `/finish-branch` when you want to think it through**) |
| `/land-and-deploy` | Merge PR, wait for CI, verify production | — |
| `/canary` | Post-deploy canary monitoring: watches live app for console errors and regressions | — |
| `/setup-deploy` | Configure deployment settings for `/land-and-deploy` | — |
| `/landing-report` | Read-only dashboard showing VERSION slots and ship queue status | — |
| `/gstack-upgrade` | Upgrade gstack to the latest version from upstream | — |

### Context & Memory

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/context-save` | Save working context: captures git state, decisions made, remaining work | — |
| `/context-restore` | Restore a saved context from `/context-save` | — |
| `/setup-gbrain` | Set up gbrain: persistent knowledge base that survives session resets | — |
| `/learn` | Manage project learnings: review, search, prune, and export what gstack has stored | — |
| `/sync-gbrain` | Keep gbrain current with this repo's code and refresh agent search guidance in CLAUDE.md | `/repomap` (**different layer**: repomap is a static structure map; gbrain is a searchable brain) |

### Codebase Context

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/repomap` | Generate a repository structure map | — |
| `/dbmap` | Generate a database schema map | Shadowed by superskills' own `/dbmap` (Codebase Context above), which is installed last and wins. Both generate `DBMAP.md`; you get superskills' version. |

### Multi-Agent & Collaboration

| Command | Description | Overlaps with |
|---------|-------------|---------------|
| `/pair-agent` | Coordinate a remote AI agent with shared browser access: generates a setup key | `/worktrees` (**different layer**: worktrees isolate code branches; pair-agent shares browser state between agents) |
| `/autoplan` | Automated multi-phase review pipeline (CEO → design → eng → DX) with auto-decisions | See Planning section above |

### Utilities

| Command | Description |
|---------|-------------|
| `/retro` | Weekly engineering retrospective: analyzes commit history and work patterns |
| `/devex-review` | Live developer experience audit using the browse tool to actually test the DX |
| `/document-release` | Post-ship doc update: reads all project docs and cross-references with the release |
| `/make-pdf` | Turn any markdown file into a publication-quality PDF with 1in margins |
| `/openclaw` | OpenClaw integration skills |

---
| `/scrape` | Pull data from a web page with the gstack browser |
| `/skillify` | Codify the most recent successful `/scrape` flow into a permanent browser-skill on disk |

## Design Skills

| Command | Description |
|---------|-------------|
| `/adaptive-communication` | Adjust communication style based on whether the user is in relational or transactional mode |
| `/app-store-screenshots` | Generate App Store and Google Play marketing screenshots using Next.js |
| `/bencium-code-conventions` | Apply Bence's code style, tech stack, and workflow conventions |
| `/vercel-composition-patterns` | React composition patterns that scale: compound components, render props, context providers |
| `/deploy-to-vercel` | Deploy applications and websites to Vercel |
| `/design-principles` | Core design rules for building any UI: no filler, one primary action, hierarchy, tokens, states, accessibility |
| `/design-brief` | Short kickoff questions for new or ambiguous design work; decides sensible defaults when you are unavailable |
| `/design-direction` | Commit to a concrete look (type, color, density, shape, motion) when there is no brand, and avoid the cream-serif-terracotta default |
| `/design-variations` | Three or more genuinely different options, wireframe to hi-fi, to compare side by side |
| `/design-prototype` | Clickable HTML prototype with real interactions and optional live tweak panel |
| `/design-system-extract` | Pull tokens and reusable components from a codebase or screenshots into one documented system |
| `/design-slop-check` | Detect and fix AI-template tropes: rainbow gradients, emoji, left-border cards, default fonts, off-scale spacing |
| `/design-hierarchy` | Review and fix visual hierarchy and rhythm: what reads first, type and spacing scales, repetition |
| `/design-states` | Add and check hover, focus, active, disabled, loading, error and empty states |
| `/design-polish` | Final pre-ship design gate: runs slop check, hierarchy and states, then points to /a11y and a live-browser check |
| `/design-sprint` | Run a structured 5-day GV design sprint to prototype, test, and validate product ideas |
| `/emil-design-eng` | UI polish, animation decisions, and invisible details that make software feel great (Emil Kowalski's philosophy) |
| `/full-output-enforcement` | Override LLM truncation behavior to enforce complete code generation |
| `/hooked-ux` | Design habit-forming product loops using the Hook Model (Trigger, Action, Variable Reward, Investment) |
| `/human-architect-mindset` | Systematic architectural thinking emphasizing irreplaceable human capabilities in system design |
| `/ios-dev` | iOS and Swift development covering SwiftUI, Human Interface Guidelines, accessibility, and app architecture |
| `/apple-design` | Review iOS, macOS and cross-platform UI against Apple's Human Interface Guidelines, with citations to the guideline page |
| `/apple-release-review` | Release review for macOS and iOS apps: security, privacy, UX and distribution issues with fixes |
| `/ios-background-processing` | Background refresh, BGTaskScheduler, background downloads and silent push handling |
| `/ios-cloudkit-sync` | CloudKit sync with CKSyncEngine, conflict resolution, sharing and account monitoring |
| `/ios-paywall-generator` | StoreKit 2 subscription paywall with SwiftUI views |
| `/ios-push-notifications` | APNs registration, handling and rich notifications |
| `/ios-run-device` | Build, install and run an app on a physical device from the CLI |
| `/ios-run-simulator` | Build, install, run and screenshot an app in the iOS Simulator |
| `/ios-subscription-lifecycle` | StoreKit 2 grace periods, billing retry, offer codes, win-back offers and upgrade paths |
| `/macos-capabilities` | macOS sandboxing, app extensions, menu bar apps and background execution |
| `/negentropy-lens` | Evaluate systems through an entropy/negentropy lens. Is this system decaying or growing? |
| `/organic-first-campaign` | Design grassroots-first campaigns for organizations facing spending disadvantages |
| `/vercel-react-best-practices` | React and Next.js performance optimization guidelines from Vercel Engineering |
| `/vercel-react-native-skills` | React Native and Expo best practices for building performant mobile apps |
| `/vercel-react-view-transitions` | Implement smooth animations using React's View Transition API |
| `/relationship-design` | Design AI-first interfaces that build ongoing relationships through memory and trust evolution |
| `/renaissance-architecture` | Software architecture principles for building genuinely new solutions, not derivative work |
| `/swiftui-alarmkit` | Schedule alarms and countdown timers in iOS apps using AlarmKit (iOS 26+, iPhone and iPad) |
| `/swiftui-eventkit` | Read calendar events with EventKit: access, rolling-window fetch, filtering, change handling, meeting links |
| `/swiftui-charts-3d` | Create 3D data visualizations using Swift Charts (iOS/macOS 26+) |
| `/swiftui-text-editing` | SwiftUI text styling and rich text editing patterns with AttributedString |
| `/swiftui-toolbars` | Modern SwiftUI toolbar patterns including customizable toolbars and search integration |
| `/swiftui-webkit` | Embed and control web content in SwiftUI apps using WebView and WebPage (iOS/macOS 26+) |
| `/typography` | Apply professional typographic rules to screen-based UI + non-generic, open-licensed font selection (escapes the AI font monoculture) |
| `/ux-heuristics` | Evaluate and improve interface usability using heuristic analysis (Nielsen) |
| `/vercel-cli-with-tokens` | Deploy and manage Vercel projects using token-based authentication |
| `/web-design-guidelines` | Review UI code for Web Interface Guidelines compliance |

---

## Marketing Skills

### Analytics

| Command | Description |
|---------|-------------|
| `/google-search-console` | Analyze GSC data, use the Search Console API, or interpret search performance |
| `/seo-monitoring` | Build SEO data analysis systems and monitor indexing, traffic, keywords, and backlinks |
| `/ai-traffic` | Track AI search traffic (ChatGPT, Perplexity, Claude referrals) in GA4 or GSC |
| `/traffic` | Analyze website traffic sources, attribution, and dark traffic |
| `/tracking` | Set up, audit, or optimize analytics tracking (GA4, events, conversions) |

### Channels: Community & Distribution

| Command | Description |
|---------|-------------|
| `/community-forum` | Promote via forums and communities (Hacker News, Reddit, Discord, Quora) |
| `/directory-submission` | Submit a product to directories, curated lists, and launch platforms with ready-to-paste copy |
| `/product-hunt-launch` | Launch on Product Hunt: submission, hunter, first comment, timing, upvotes |
| `/distribution-channels` | Plan product distribution via marketplaces, app stores, and third-party platforms |

### Channels: Owned & Partnerships

| Command | Description |
|---------|-------------|
| `/email-marketing` | Plan email marketing, newsletters, and email deliverability (SPF, DKIM, DMARC) |
| `/employee-generated-content` | Plan and optimize employee-generated content and employee advocacy programs |
| `/affiliate-marketing` | Plan, implement, or optimize affiliate marketing strategy and commission structures |
| `/creator-program` | Plan and optimize creator program strategy and content co-creation |
| `/education-program` | Plan student and education discount programs |
| `/influencer-marketing` | Plan, implement, or optimize influencer and KOL marketing strategy |
| `/public-relations` | Plan PR, write press releases, and manage media relations |
| `/referral-program` | Plan, implement, or optimize referral programs and viral loops |

### Components: Branding

| Command | Description |
|---------|-------------|
| `/brand-visual` | Define, audit, or apply visual identity (typography, colors, design tokens) |
| `/favicon` | Implement, optimize, or audit favicon and app icons |
| `/hero` | Design, optimize, or audit hero sections (above-the-fold main visual area) |
| `/logo` | Optimize logo placement, linking, and branding on a website |

### Components: Content

| Command | Description |
|---------|-------------|
| `/comparison-table` | Create, optimize, or audit comparison table sections with feature matrices |
| `/howto-section` | Create, optimize, or audit HowTo sections with ordered steps and Schema.org JSON-LD |
| `/tab-accordion` | Add or optimize tab and accordion components for content organization |

### Components: Conversion

| Command | Description |
|---------|-------------|
| `/cta` | Design, optimize, or audit call-to-action buttons |
| `/newsletter-signup` | Design, optimize, or audit newsletter signup forms |
| `/popup` | Add, optimize, or audit popups and modals for lead capture |
| `/testimonials` | Add, optimize, or design customer testimonial and review sections |
| `/trust-badges` | Add or optimize trust badges, security seals, and social proof elements |

### Components: Layout

| Command | Description |
|---------|-------------|
| `/card` | Design, optimize, or audit card layouts for content display |
| `/carousel` | Design, optimize, or audit carousel/slider layouts |
| `/grid` | Design, optimize, or audit CSS grid layouts |
| `/list` | Design, optimize, or audit vertical list layouts |
| `/masonry` | Design, optimize, or audit masonry (Pinterest-style) layouts |

### Components: Navigation

| Command | Description |
|---------|-------------|
| `/breadcrumb` | Add, optimize, or audit breadcrumb navigation with BreadcrumbList schema |
| `/footer` | Design, optimize, or audit website footers |
| `/navigation-menu` | Design, optimize, or audit site navigation menus (navbar, mega menu, mobile menu) |
| `/sidebar` | Design, optimize, or audit sidebars for blogs, docs, or content pages |
| `/toc` | Add, optimize, or audit table of contents for long-form content |

### Components: Utility

| Command | Description |
|---------|-------------|
| `/social-share` | Add, optimize, or audit social share buttons (X, LinkedIn, Facebook) |
| `/top-banner` | Add, optimize, or audit top announcement bars and sticky banners |
| `/url-slug` | Create, optimize, or validate URL slugs for content pages |

### Content

| Command | Description |
|---------|-------------|
| `/article-content` | Write or generate article body content: blog posts, how-to guides, listicles |
| `/copywriting` | Write or optimize short-form marketing copy: headlines, CTAs, ad copy |
| `/podcast-marketing` | Plan, create, or market a podcast (strategy, SEO, show notes, distribution) |
| `/translation` | Translate content, manage terminology, and optimize translation quality |
| `/video-editing` | Edit raw video by conversation: cut filler/dead space, color grade, burn subtitles, generate overlay animations. Wraps [browser-use/video-use](https://github.com/browser-use/video-use). Requires ffmpeg + uv + a transcription backend (ElevenLabs Scribe key OR local mlx-whisper on Apple Silicon, auto-selected) |
| `/local-tts` | Make a free English voiceover with word timings on an Apple Silicon Mac, no API key. Asks before the one-time model download of about 3 GB |
| `/video-marketing` | Plan video marketing, create video scripts, and optimize short/long-form video |
| `/visual-content` | Plan, create, or repurpose visual content across channels |

### Pages: Brand

| Command | Description |
|---------|-------------|
| `/about-page-generator` | Create, optimize, or audit About page content |
| `/contact-page-generator` | Create, optimize, or audit contact pages and forms |
| `/homepage-generator` | Create, optimize, or audit the main site homepage |

### Pages: Content

| Command | Description |
|---------|-------------|
| `/api-page-generator` | Create, optimize, or audit the API introduction/overview page |
| `/article-page-generator` | Create, optimize, or audit a single article/post page |
| `/blog-page-generator` | Create, optimize, or audit blog index or listing page structure |
| `/docs-page-generator` | Create, optimize, or structure a documentation site |
| `/faq-page-generator` | Create, optimize, or audit FAQ page content with FAQ schema |
| `/features-page-generator` | Create, optimize, or audit features page content |
| `/glossary-page-generator` | Create, optimize, or audit glossary page content and structure |
| `/resources-page-generator` | Create, optimize, or audit resources pages and content hubs |
| `/template-page-generator` | Design template aggregation or detail pages for galleries and marketplaces |
| `/tools-page-generator` | Create, optimize, or audit free tools pages |

### Pages: Legal

| Command | Description |
|---------|-------------|
| `/cookie-policy-page-generator` | Create or optimize a cookie policy page |
| `/legal-page-generator` | Create, optimize, or structure legal pages (Privacy, Terms, etc.) |
| `/privacy-page-generator` | Create, optimize, or structure a Privacy Policy page |
| `/refund-page-generator` | Create or optimize a refund or return policy page |
| `/shipping-page-generator` | Create or optimize a shipping and delivery information page |
| `/terms-page-generator` | Create, optimize, or structure a Terms of Service page |

### Pages: Marketing

| Command | Description |
|---------|-------------|
| `/affiliate-page-generator` | Create, optimize, or audit affiliate program page content |
| `/alternatives-page-generator` | Create alternatives or competitor comparison pages and listicles |
| `/category-page-generator` | Create, optimize, or audit e-commerce category pages and listing pages |
| `/contest-page-generator` | Create, optimize, or audit giveaway and contest campaign pages |
| `/customer-stories-page-generator` | Create, optimize, or audit customer stories and case study pages |
| `/download-page-generator` | Create, optimize, or audit a download page for desktop or mobile apps |
| `/integrations-page-generator` | Create, optimize, or audit integrations, plugins, or extensions pages |
| `/landing-page-generator` | Create, optimize, or audit campaign landing pages for paid ads or email traffic |
| `/media-kit-page-generator` | Create, optimize, or audit media kit and press pages |
| `/migration-page-generator` | Create migration guides for users switching from competitors |
| `/press-coverage-page-generator` | Create an "As Seen In" press coverage or media mentions page |
| `/pricing-page-generator` | Create, optimize, or audit pricing page content and structure |
| `/products-page-generator` | Create, optimize, or audit a product listing or category page |
| `/services-page-generator` | Create, optimize, or audit a services page |
| `/showcase-page-generator` | Create, optimize, or audit a showcase or UGC gallery page |
| `/solutions-page-generator` | Create, optimize, or audit solutions pages by industry or company size |
| `/startups-page-generator` | Create, optimize, or audit a startups or special program page |
| `/use-cases-page-generator` | Create, optimize, or audit use case pages by persona or scenario |

### Pages: Utility

| Command | Description |
|---------|-------------|
| `/404-page-generator` | Create, optimize, or audit 404 error pages |
| `/careers-page-generator` | Create, optimize, or audit a careers and jobs page |
| `/changelog-page-generator` | Create, optimize, or structure a changelog or release notes page |
| `/disclosure-page-generator` | Create, optimize, or audit affiliate and sponsored content disclosure pages |
| `/feedback-page-generator` | Create, optimize, or audit a feedback or product roadmap page |
| `/signup-login-page-generator` | Create, optimize, or audit signup and login pages |
| `/status-page-generator` | Create, optimize, or structure a status and uptime page |

### Paid Ads: Formats

| Command | Description |
|---------|-------------|
| `/app-ads` | Run app install ads and user acquisition (UA) campaigns |
| `/ctv-ads` | Run CTV, OTT, or streaming TV ad campaigns |
| `/directory-listing-ads` | Run paid ads within directories and marketplaces (G2, Capterra, Taaft) |
| `/display-ads` | Run display, banner, or programmatic ad network campaigns |
| `/native-ads` | Run native ads on Taboola, Outbrain, or similar platforms |

### Paid Ads: Platforms

| Command | Description |
|---------|-------------|
| `/google-ads` | Set up, optimize, or manage Google Ads campaigns (Search, RSA, Performance Max) |
| `/linkedin-ads` | Set up, optimize, or manage LinkedIn Ads (Sponsored Content, Lead Gen Forms) |
| `/meta-ads` | Set up, optimize, or manage Meta (Facebook/Instagram) Ads |
| `/reddit-ads` | Set up, optimize, or manage Reddit Ads with subreddit targeting |
| `/tiktok-ads` | Set up, optimize, or manage TikTok Ads with Spark Ads and Events API |
| `/youtube-ads` | Run YouTube ad campaigns (TrueView, Bumper, Discovery) |

### Platforms

| Command | Description |
|---------|-------------|
| `/github` | Use GitHub for SEO, parasite SEO, GEO, open source marketing, and README optimization |
| `/grokipedia-recommendations` | Add recommendations, links, or content to Grokipedia for GEO/AI visibility |
| `/linkedin-posts` | Create LinkedIn post copy or optimize content for LinkedIn |
| `/medium-posts` | Write, publish, republish, or optimize posts on Medium.com |
| `/pinterest-posts` | Create Pinterest Pins, optimize descriptions, and grow Pinterest presence |
| `/reddit-posts` | Create Reddit post copy, comments, or optimize for subreddits |
| `/tiktok-captions` | Create TikTok video captions, scripts, or optimize for TikTok |
| `/twitter-x-posts` | Create X (Twitter) post copy, threads, or optimize for the X platform |
| `/youtube-seo` | Optimize YouTube videos for search: descriptions, tags, titles, thumbnails |

### SEO: Content SEO

| Command | Description |
|---------|-------------|
| `/competitor-research` | Analyze competitors for SEO, content, backlinks, and positioning |
| `/content-optimization` | Optimize content for SEO: word count, H2 keywords, density, multimedia, tables |
| `/content-strategy` | Plan content for SEO, create content calendars, and build topic clusters |
| `/eeat-signals` | Improve E-E-A-T: add trust signals, author bios, citations, and authority markers |
| `/keyword-research` | Research keywords, find target keywords, and analyze search intent |

### SEO: Entity & Local

| Command | Description |
|---------|-------------|
| `/entity-seo` | Optimize for entity recognition, Knowledge Graph, and entity-based SEO |
| `/local-seo` | Optimize for local search, Google Business Profile, and local citations |

### SEO: Off-Page

| Command | Description |
|---------|-------------|
| `/backlink-analysis` | Analyze backlinks, audit link profiles, and identify toxic links |
| `/link-building` | Build backlinks via outreach, guest posting, and broken link building |

### SEO: On-Page

| Command | Description |
|---------|-------------|
| `/meta-description` | Optimize the meta description for search snippets and CTR |
| `/featured-snippet` | Optimize for Featured Snippets and Position Zero |
| `/heading-structure` | Optimize heading hierarchy (H1–H6) and content structure |
| `/image-optimization` | Optimize images for SEO: alt text, WebP, lazy loading, srcset |
| `/internal-links` | Optimize internal linking, fix orphan pages, and improve link equity |
| `/page-metadata` | Optimize meta tags: hreflang, meta robots, viewport, charset |
| `/open-graph` | Add or optimize Open Graph metadata for social sharing previews |
| `/schema-markup` | Add or optimize structured data (Schema.org, JSON-LD, rich results) |
| `/serp-features` | Understand and optimize for SERP feature types (PAA, sitelinks, AI Overviews) |
| `/title-tag` | Optimize title tags for search: length, keyword placement, CTR |
| `/twitter-cards` | Add or optimize Twitter Card metadata for X link previews |
| `/url-structure` | Optimize URL structure, fix URL issues, and plan URL hierarchy |
| `/video-optimization` | Optimize videos for Google Search: video sitemap, VideoObject schema |

### SEO: Platform & Scale

| Command | Description |
|---------|-------------|
| `/parasite-seo` | Choose and execute third-party platform SEO on high-authority sites |
| `/programmatic-seo` | Create SEO pages at scale using templates and data |

### SEO: Technical

| Command | Description |
|---------|-------------|
| `/canonical-tag` | Configure canonical URLs, fix duplicate content, and consolidate URL signals |
| `/core-web-vitals` | Optimize Core Web Vitals: LCP, INP, CLS |
| `/site-crawlability` | Improve crawlability, fix orphan pages, and optimize site structure for bots |
| `/indexing` | Fix indexing issues from Search Console, use noindex, or implement Google Indexing API |
| `/indexnow` | Implement IndexNow to notify search engines of new/updated URLs instantly |
| `/mobile-friendly` | Optimize for mobile-first indexing and fix mobile usability issues |
| `/rendering-strategies` | Choose or optimize rendering strategy for SEO (SSR, SSG, CSR, ISR) |
| `/robots-txt` | Configure, audit, or optimize robots.txt and AI crawler rules |
| `/xml-sitemap` | Create, audit, or optimize sitemap.xml |

### Strategies: Brand

| Command | Description |
|---------|-------------|
| `/brand-monitoring` | Monitor brand mentions, detect trademark infringement, and set up brand watches |
| `/brand-protection` | Respond to brand impersonation, fake websites, phishing, and trademark infringement |
| `/branding` | Define, audit, or apply brand strategy: purpose, values, positioning, voice, narrative |
| `/content-marketing` | Plan content marketing across channels and create content repurposing strategies |
| `/integrated-marketing` | Plan integrated marketing and coordinate channels (IMC, PESO model) |
| `/rebranding-strategy` | Plan or execute a rebrand: domain change, 301 redirects, and brand announcement |

### Strategies: Commercial

| Command | Description |
|---------|-------------|
| `/domain-architecture` | Decide domain structure for multiple products: subfolder vs subdomain vs independent |
| `/domain-selection` | Choose an SEO-friendly domain: brand vs keyword domain, TLD selection |
| `/multi-domain-brand-seo` | Optimize brand search for companies with multiple domains |
| `/generative-engine-optimization` | Optimize for AI search visibility (ChatGPT, Claude, Perplexity, AI Overviews) |
| `/localization-strategy` | Plan localization strategy for multilingual and global growth |
| `/open-source-strategy` | Plan open source strategy, OSS commercialization, and open source growth |
| `/paid-ads-strategy` | Plan paid ads strategy, allocate ad budget, and choose paid channels |
| `/discount-marketing-strategy` | Plan discount and promotional pricing strategy (promo codes, LTDs, BFCM) |
| `/pricing-strategy` | Plan, design, or optimize pricing strategy and structure |

### Strategies: Launch

| Command | Description |
|---------|-------------|
| `/cold-start-strategy` | Plan cold start and get first users with zero traction |
| `/conversion-optimization` | Improve conversion rates, run A/B tests, and optimize funnels |
| `/growth-funnel` | Plan growth using the AARRR framework and diagnose growth bottlenecks |
| `/gtm-strategy` | Plan go-to-market strategy, GTM framework, and market entry |
| `/indie-hacker-strategy` | Indie hacker and bootstrapping founder strategy: Build in Public, solo founder tactics |
| `/pmf-strategy` | Validate product-market fit, measure PMF, and plan before scaling |
| `/product-launch` | Plan a product launch: channels, checklist, and announcement |
| `/research-sources` | Find information sources for content ideation and competitor monitoring |
| `/retention-strategy` | Reduce churn, improve customer retention, and plan lifecycle marketing |

### Strategies: Structure

| Command | Description |
|---------|-------------|
| `/seo-audit` | Run an SEO audit, technical SEO audit, or site health check |
| `/seo-strategy` | Plan SEO strategy, prioritize SEO work, and understand the SEO workflow |
| `/website-structure` | Plan website structure and decide which pages to build | `/dbmap-auto-on` was folded into `/dbmap`'s final step in 2.49.0.
