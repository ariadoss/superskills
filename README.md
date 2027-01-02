# Superskills `v2.68.2`

Curated AI skills pack for Claude Code, ZCode, OpenCode, Codex CLI, DSH (DeepSeek Harness), Continue.dev, Augment Code, Windsurf, Cursor, and Cline/Roo. Integrates [gstack](https://github.com/garrytan/gstack) (Garry Tan's virtual engineering team; an opt-in pack) and extends it with TDD, systematic debugging, security testing, spec workflows, knowledge base integration, and more.

53 in-repo skills + 2 fundraising skills + 64 gstack skills + 175 marketing skills + 48 design skills, selected by [packs](#packs-choose-what-gets-installed). gstack is vendored in this repo so its skills are available even if the upstream repo is removed.

> **[Full command reference →](COMMANDS.md)**: all skills with descriptions and overlap notes
> **[10x+ Engineering Workflow →](DEVELOPER_WORKFLOW.md)**: run a fleet of 10+ parallel AI agents, 3-5 lanes at once, each with a full quality pipeline ([full write-up](https://hyperion360.com/blog/parallel-ai-agents-engineering-workflow/))

## Install

Pick one. A plugin is the quickest: nothing to clone, and updates come through your tool. Use the git clone for any other tool, or to choose your own [packs](#packs-choose-what-gets-installed).

### Claude Code Plugin

Three plugins from one marketplace: `superskills` (the coding
skills), `superskills-design` (the 48 design skills) and `superskills-marketing`
(the 175 marketing skills under their usual names, e.g.
`/superskills-marketing:meta-description`):
```bash
/plugin marketplace add ariadoss/superskills
/plugin install superskills@superskills
/plugin install superskills-design@superskills    # optional
/plugin install superskills-marketing@superskills # optional
/plugin install superskills-fundraising@superskills # optional
/reload-plugins
```
On a new release you'll see *"Plugins updated—run `/reload-plugins`"* at startup
(with auto-update enabled for the marketplace).

> `superskills-marketing` is served from `marketing-skills/plugin-skills/`, a
> committed tree of symlinks. On Windows, enable symlinks before cloning
> (`git config --global core.symlinks true`) or the plugin loads no skills;
> `/superskills-doctor` reports this as a "Marketing shims" warning.

### Codex CLI Plugin

```bash
codex plugin marketplace add ariadoss/superskills
codex plugin install superskills
```

### Cursor Plugin

Register `ariadoss/superskills` as a team marketplace
(Dashboard → Plugins → Add Marketplace → Import from Repo), then install
Superskills from **Cursor Settings → Plugins**. `.cursor-plugin/` carries the
manifests; `./setup --cursor` remains the project-level `.mdc` rules install.

### Git Clone (Every Supported Tool)

```bash
git clone https://github.com/ariadoss/superskills.git ~/.claude/skills/superskills
cd ~/.claude/skills/superskills && ./setup
```

**Project-level installs** (run from your project root):
```bash
~/.claude/skills/superskills/setup --cursor   # Cursor (.cursor/rules/)
~/.claude/skills/superskills/setup --cline    # Cline / Roo Code (.clinerules)
```

### What Setup Does

Setup will:
- Install gstack (Garry Tan's virtual engineering team skills) when the `gstack` pack is selected (off by default; without the pack an existing gstack install is left as-is unless you pass `--upgrade-third-party`). A real clone is the goal, and it is scanned by the vet gate before anything in it runs. A broken partial install is moved aside. If the clone fails or the gate holds it, the vendored snapshot goes in as a stopgap. A failed clone is retried on every later `./setup` run; a held one waits for `--upgrade-third-party` or `--accept <sha>`. A real install is updated only by `./setup --upgrade-third-party`, which `/superskills-upgrade` runs. That upgrade runs gstack's own setup, with or without the `gstack` pack, and it may add or change hooks in `~/.claude/settings.json`: a `Stop` hook that closes unfinished session-timeline entries and a `PreToolUse` hook that asks before destructive shell commands. Turn them off with `~/.claude/skills/gstack/bin/gstack-config set timeline_stop_hook no` and `~/.claude/skills/gstack/bin/gstack-config set destructive_guard off`. gstack's own `auto_upgrade` skips the gate, and setup warns when it is on
- Install `bun` if needed (only when gstack is being installed; required by gstack's browser tool)
- Prompt you to connect knowledge base repos (optional)
- Check for optional dependencies (clearwing, ffuf; Shannon, the autonomous web-app pentester, is vendored in-repo at `vendor/shannon` — nothing to install)
- Auto-detect and install into: **Claude Code**, **ZCode**, **OpenCode**, **Codex CLI**, **DSH (DeepSeek Harness)**, **Continue.dev**, **Augment Code**, **Windsurf**
- Offer to add the developer workflow guide to each detected harness's instruction file (`~/.claude/CLAUDE.md`, plus `~/.zcode/AGENTS.md`, `~/.codex/AGENTS.md`, `~/.dsh/AGENTS.md` when that harness is installed)

### Packs: Choose What Gets Installed

Every skill belongs to exactly one pack. `./setup` installs the **coding pack
by default** (49 skills: 45 in-repo + 4 via gstack when a clone exists). It includes the
spec → plan → TDD → QA → ship spine **plus the security, database, and
web/QA skills**, because most builds are web apps and a default install with
`/qa-full`'s domain checks disarmed would be a trap, not a smaller install.
The genuinely optional packs stay opt-in: `content`, `startup`, and `fundraising` (and, as
the tree grows, platform add-ons like `desktop` or `mobile`).
Skill *descriptions* load on every turn; only a triggered skill's body does. So every extra pack is a real per-token cost in every session. The coding
pack is always on: no pack list excludes it.

| Pack | Contents |
|------|----------|
| `coding` (default, always on) | The workflow spine — `/autopilot`, `/team`, `/deep-interview`, `/write-plan`, `/skillify`, `/debrief`, `/prune-skills`, `/executing-plans`, `/subagent-driven-development`, `/tickets`, `/worktrees`, `/tdd`, `/test-coverage`, `/debug`, `/verify`, `/clean-code`, `/basic-review`, `/diff-walkthrough`, `/qa-full`, `/hostile-qa`, `/finish-branch`, `/eval`, `/daily-qa`, `/quota-resilience`, `/handoff`, `/humanize`, `/copyedit`, `/cli-for-agent`, `/superskills-doctor`, `/superskills-upgrade`, `/superskills` — plus the security skills (`/defense`, `/iac-scan`, `/pentest`, `/fuzz`, `/vet-skill`), the database skills (`/dbmap`, `/dbmap-auto-off`, `/db-optimize`, `/cache-strategy`), the web/QA skills (`/web-perf`, `/perf-profile`, `/a11y`, `/playwright`), `/plan-eng-review`, and the four gstack skills the QA gate executes through (`/review`, `/gstack-ship`, `/browse`, `/setup-browser-cookies`) |
| `content` | `/tapestry`, `/youtube`, `/article`, `/kb-advisor`, `/content-writer` |
| `startup` | `/validate-idea`, `/pricing`, `/minimalist-review` |
| `fundraising` | `/create-pitch-deck`, `/review-pitch-deck` — draft an early-stage investor deck and critique an existing one |
| `core` | legacy alias: every skill in the `skills/` tree (coding + content + startup) |
| `design` | the 48 design skills (UX, typography, SwiftUI, Vercel) |
| `marketing` | the 175 marketing skills (SEO, content, pages, ads) |
| `media` | the video-editing subtree |
| `gstack` | installs/promotes gstack itself and links **every** gstack skill; without it only the four coding-pack gstack skills stay linked. The /qa-full closure (`/review`, `/gstack-ship`) plus the browse toolchain those checks execute through (`/browse`, `/setup-browser-cookies`). The rest of a pre-existing clone's links are pruned, the clone is never touched. Note: a roster skill's end-of-flow suggestions may still name gstack-pack skills (e.g. `/plan-design-review`). They resolve from the clone or are designed skips, but aren't one-keystroke available without this pack |
| `mengto` | [MengTo's skills](https://github.com/MengTo/Skills) (MIT), opt-in and not part of `all`. Setup puts the clone through the vet gate and keeps it in `~/.superskills/third-party/mengto-skills`, outside every tool, so nothing is linked. If the clone fails or is held, the vendored text-only snapshot goes there instead |
| `web`, `3d`, `games`, `film`, `illustration`, `dev` | `/superskills` packs, not `--packs` names: MengTo's skills by theme. They work without the `mengto` pack, from the vendored snapshot |
| `all` | everything except `mengto` (pre-packs behavior) |

The optional packs are the slot where finer-grained packs land as the tree
grows — a future `desktop` or `mobile` pack for platform-specific coding
skills would sit beside `content` and `startup` without touching the default.

**Upgrading from ≤ 2.44.0:** the coding pack gains the skills that used to
sit in the `core` catch-all (`/executing-plans`, `/subagent-driven-development`,
`/diff-walkthrough`, `/cli-for-agent`, `/cache-strategy`, `/dbmap-auto-off`);
a persisted `packs=core` selection still selects the whole `skills/` tree.

Every full `./setup` run persists the effective selection to
`~/.superskills/packs.conf` and prunes this checkout's now-deselected installs
(never another tool's or your own entries; only links into the superskills
checkout are removed). Switching from `all` to a smaller set therefore
actually shrinks your context; switching back re-links on the next run.

```bash
./setup --packs coding,design      # coding + design; persisted for upgrades
./setup                            # re-uses the persisted selection
./setup --list-skills              # print what a selection installs (no changes)
./setup --packs all                # everything except mengto
```

#### Install Any Pack

Name the packs you want, separated by commas. The coding pack always comes along, and the choice is remembered for later upgrades.

| You want | From a checkout | As a Claude Code plugin |
|----------|-----------------|-------------------------|
| Design | `./setup --packs design` | `/plugin install superskills-design@superskills` |
| Marketing | `./setup --packs marketing` | `/plugin install superskills-marketing@superskills` |
| Content | `./setup --packs content` | included in `superskills` |
| Startup | `./setup --packs startup` | included in `superskills` |
| Fundraising | `./setup --packs fundraising` | `/plugin install superskills-fundraising@superskills` |
| Video editing | `./setup --packs media` | checkout only |
| All of gstack | `./setup --packs gstack` | checkout only |
| MengTo's skills | `./setup --packs mengto` | checkout only |
| Several at once | `./setup --packs design,marketing,content` | install each plugin |
| Everything | `./setup --packs all` (MengTo stays opt-in, see above) | install all four plugins |

The fundraising plugin has two commands: `/create-pitch-deck` builds a slide
outline or deck from company facts, and `/review-pitch-deck` critiques an
existing deck with prioritized, slide-specific fixes. Both use [Danilo's
pitching guide](https://hyperion360.com/blog/the-art-and-science-of-pitching-investors-how-to-create-a-pitch-deck-and-raise-like-a-pro/)
and the [early-stage deck template](https://docs.google.com/presentation/d/1K2JOkGaNsUDS2DQLHKI4UHIVX7UnNkqGda-U_k6zJh0/edit?usp=sharing)
as guidance. Template examples are illustrative; company claims need the
founder's evidence.

The two skills are also published in the standalone
[fundraising-skills repository](https://github.com/ariadoss/fundraising-skills).

To use skills without installing them, type `/superskills <pack>` in a session: `design`, `marketing`, `media`, `content`, `startup`, `fundraising`, `gstack`, or one of MengTo's themes: `web`, `3d`, `games`, `film`, `illustration`, `dev`. That loads the pack's index for that session only, and `/superskills <skill-name>` loads one skill. In an index, a `[paid: …]` tag marks a skill that names third-party services that bill you. When a skill calls for a paid voice service and no key is set, superskills makes the voice on your own Apple Silicon Mac for free, and asks before the one-time download of about 3 GB.

The ten `design-*` skills are also published on their own at [ariadoss/design-skills](https://github.com/ariadoss/design-skills), for people who want them without the rest.

### Plugin Versions

The plugin `version` is driven by the repo's `VERSION` file via
`scripts/sync-version.sh`, so every release bumps the version the plugin systems
watch. The `./setup` install above remains the way to get a chosen pack
selection across every supported tool.

## Skills (53)

### Dev Methodology (from [superpowers](https://github.com/obra/superpowers))
| Command | Description |
|---------|-------------|
| `/tdd` | Test-Driven Development: RED-GREEN-REFACTOR enforcement |
| `/debug` | Systematic Debugging: 4-phase root cause analysis |
| `/daily-qa` | Daily evidence-grounded sweep: recent commits, CI failures, dep drift, perf regressions, untested paths; auto-runs `/defense` (basic OWASP) + scoped `/db-optimize` |
| `/clean-code` | KISS/DRY/SOLID/YAGNI cleanup of the branch diff: audits, applies the smallest safe refactor per finding under green tests, one commit each; quality only |
| `/cli-for-agent` | Design or review CLIs so coding agents can run them reliably: non-interactive flags first, layered --help with copy-pasteable examples, fail-fast errors carrying a correct invocation, idempotency, --dry-run/--yes |
| `/diff-walkthrough` | Present a changeset for comprehension: core logic first, wiring condensed, boilerplate summarized; pseudocode for dense hunks, old-vs-new traces on surprising changes |
| `/basic-review` | Read-only correctness review (correctness, security, reliability, contract risk) with `file:line` findings; the fallback `/qa-full` and `/daily-qa` use when gstack's `/review` is unavailable |
| `/qa-full` | Pre-ship QA pipeline: audit → fix → verify across the full fan-out (tests, correctness, security, DB, perf, browser QA, design, a11y, coverage) on the branch diff; fixes what it finds, re-verifies, then emits a pass/fail ship-readiness verdict. Run it once, after all work is finished and integrated, before a PR or deploy |
| `/hostile-qa` | Optional, run by hand: puts a finished change under bad conditions (malformed input, interruption, stale state, hangs, false success), fixes what breaks and proves the fix. Not part of `/qa-full` |
| `/worktrees` | Git Worktrees: isolated parallel development |
| `/quota-resilience` | Usage-limit hard stops, handled: commit complete work, clean tree, committed `QUOTA-RESUME.md`, exact-state report, one bounded auto-restart where the host can schedule one; resume sessions pick up from the note |
| `/finish-branch` | Branch cleanup and merge decisions |
| `/verify` | Pre-merge validation |
| `/eval` | Measure whether a change to AI behavior (prompt wording, skill body, agent loop, RAG pipeline) actually helped: grid-sampled synthetic eval set, hand-labeled answer key, an LLM judge written like code, calibrated with TPR/TNR/accuracy/precision and a harsh/lenient bias reading before gating |
| `/autopilot` | Takes one feature from request to a shippable branch by running the existing workflow in order: plan, engineering and design review, build, integrate, `/qa-full`, then the `/finish-branch` choice |
| `/deep-interview` | Clarify vague requirements one question at a time and save a spec for approval before planning |
| `/write-plan` | Detailed implementation planning |
| `/skillify` | Turn a hard-won procedure from a finished session into a reusable skill after a quality gate |
| `/debrief` | Take the current session apart and route each lesson to a skill edit, rule, memory, script or hook, after checking whether a skill already covers it. Proposes only. |
| `/prune-skills` | Find redundant or superseded skills using overlap, real usage counts and context cost. Proposes only; never deletes without a yes. |
| `/plan-eng-review` | Engineering review of a plan: architecture, edge cases, failure modes, test plan. A local copy, because gstack 1.97 stopped registering it (`/autoplan` still loads its method) |
| `/subagent-driven-development` | Execute a plan in-session via fresh subagent per task + review loop |
| `/tickets` | Markdown ticket board shared across worktrees: claim by priority, a worker per worktree, review-gated, with a queue of decisions waiting on you |
| `/team` | Builds a reviewed plan's independent tasks side by side, one git worktree and agent each, reviews every task and merges them into one feature branch |
| `/executing-plans` | Execute a plan in a separate session with review checkpoints |

### Performance & Database
| Command | Description |
|---------|-------------|
| `/db-optimize` | Database performance audit: N+1 detection, EXPLAIN analysis, missing indexes, join opportunities |
| `/perf-profile` | Application performance profiling: code execution time, DB call time, bottleneck identification |
| `/web-perf` | Frontend performance audit: Core Web Vitals (LCP, INP, CLS), render-blocking resources, bundle size |
| `/cache-strategy` | Permanent cache-first strategy: no TTL, invalidate only on data change |

### Security
| Command | Description |
|---------|-------------|
| `/pentest` | Authorized security testing — in-harness pipeline by default (tiered hunt → adversarial verification → variant loop → patch oracle, on the session's model); with clearwing installed, its full pipeline can run agent-driven on the session via the bundled bridge (no provider spend — session tokens only) or its MCP network machinery; against a live authorized web app, vendored Shannon attacks it agent-driven on the session (Mode 5 — PoC-proven findings only); provider-driven runs bill its LLM provider, ask-first |
| `/vet-skill` | Vets a third-party skill, plugin or MCP server before install: a read-only scanner plus a reviewer pass that ends in a block, caution or clean verdict with cited lines; not for your own diff (use `/defense` or `/code-review`) or a running app (use `/pentest`) |
| `/fuzz` | Web fuzzing via [ffuf](https://github.com/ffuf/ffuf) |
| `/defense` | Defense-in-depth: OWASP Top 10, secrets, auth, encryption |
| `/iac-scan` | Infrastructure-as-Code security scan: Dockerfiles, Terraform, Pulumi, Bicep, Kubernetes/Helm, CI/CD workflows; opt-in read-only live-versus-code drift check |

### Startup (from [slavingia/skills](https://github.com/slavingia/skills))
| Command | Description |
|---------|-------------|
| `/validate-idea` | Test market demand before building |
| `/pricing` | SaaS pricing strategy frameworks |
| `/minimalist-review` | Decision evaluation against core principles |

### Knowledge & Content
| Command | Description |
|---------|-------------|
| `/tapestry` | Extract content from URLs, create action plans |
| `/youtube` | Extract YouTube video transcripts |
| `/article` | Extract clean text from web articles |
| `/kb-advisor` | Search and synthesize from your knowledge bases |
| `/content-writer` | Content creation backed by knowledge base research |
| `/humanize` | Clean text real users read, in any language or stack: READMEs and docs, blog posts, HTML and template engines, locale strings, UI copy, and the pages Go/Rust/PHP/Python/Node generators write. Code, comments, log text, prompts, and agent instructions are out of scope |
| `/copyedit` | Mechanical copyedit of markdown prose: doubled words, a/an for known-safe words, space before punctuation, never-valid forms like "could of", and a dash pass. Writes a corrected copy plus a ledger; the model then confirms or reverts each fix. Voice and structure are out of scope |
| `/handoff` | Write a per-session handoff-<session-id>.md for the session that resumes this work: in-progress state, exact next steps, this session's reference. Manual or auto-triggered at 90% of the context window, 90% of the 5-hour usage window, or 95% of the weekly window |

### Testing
| Command | Description |
|---------|-------------|
| `/test-coverage` | Finds untested complex logic, edge/corner cases, and past regressions, then writes and applies the missing tests, enforces Google's Testing on the Toilet best practices |
| `/playwright` | E2E testing with Playwright |
| `/a11y` | Accessibility audit: WCAG 2.2 AA, screen-reader, keyboard nav, ARIA, contrast |

### Database Schema Map (from [ariadoss/dbmap](https://github.com/ariadoss/dbmap))
| Command | Description |
|---------|-------------|
| `/dbmap` | Generate database schema map (DBMAP.md); its final step offers to enable automatic regeneration after migration commands (writes `.dbmap-auto`) |
| `/dbmap-auto-off` | Disable automatic database schema map updates |

### Superskills itself
| Command | Description |
|---------|-------------|
| `/superskills-doctor` | Read-only health check of the install: linked skills, versions vs manifests, gstack, optional tools |
| `/superskills-upgrade` | Pull the latest superskills, re-run setup, show the version change |
| `/superskills` | Load a pack index (`design`, `marketing`) or one skill's full text into context on demand; read-only |

## Knowledge Bases

During setup, you can connect any git repos as knowledge bases. The `/kb-advisor` and `/content-writer` skills will search and reference them.

Configuration lives in `~/.superskills/knowledge.conf`:

```
# name|path|description|git-url
docs|~/.superskills/knowledge/docs|Internal docs|https://github.com/org/docs.git
research|~/.superskills/knowledge/research|Research notes|https://github.com/org/research.git
```

Add more anytime by editing the file and re-running `./setup`.

## Extending for Your Team

Superskills is designed to be a generic base that teams extend with domain-specific skills:

```bash
# Your team's private repo installs superskills first, then adds custom skills
git clone https://github.com/ariadoss/superskills.git ~/.claude/skills/superskills
cd ~/.claude/skills/superskills && ./setup --quiet --no-knowledge

# Then install your team's overlay
git clone https://github.com/your-org/your-skills.git ~/.claude/skills/your-skills
cd ~/.claude/skills/your-skills && ./setup
```

Your overlay repo can:
- Add domain-specific skills (e.g., `/your-defense` with project-specific checks)
- Pre-configure knowledge bases
- Override generic skills with customized versions

## Optional Dependencies

- `uv tool install clearwing`: for `/pentest`'s clearwing integration: its pipeline runs agent-driven on the session via the bundled bridge (provider-free), its network machinery via MCP, and only provider-driven runs need `clearwing setup` (bills its LLM provider; ask-first)
- Shannon needs no install: vendored and pinned at `vendor/shannon` (`/pentest` Mode 5 drives it with the calling session as its model; refreshes are deliberate via `scripts/sync-shannon.sh`)
- `brew install ffuf`: for `/fuzz` (web fuzzing)
- Playwright: for `/playwright` (`npm install -D @playwright/test`)

## Engineering standards & tests

All executable code in this repo holds to [`ENGINEERING_STANDARDS.md`](ENGINEERING_STANDARDS.md)
(TDD · DRY · SOLID · YAGNI).

The shell tests need [bats](https://github.com/bats-core/bats-core) 1.5 or newer
(`brew install bats-core`). Install ShellCheck
(`brew install shellcheck`) to check shell scripts at warning level. With the Claude CLI
installed, the suite checks the output of `claude plugin validate --json` against
[the plugin warning policy](tests/plugin-validation-report.py).

By default, `./tests/run.sh` runs one test file per CPU core, up to eight at a time.
Set `SUPERSKILLS_TEST_JOBS` or pass `--jobs N` to change the limit.

```bash
./tests/run.sh                        # all tests, parallel across files
./tests/run.sh --jobs 1               # serial
./tests/run.sh tests/statusline.bats  # one file
```

Skill *behaviour* is tested with `claude plugin eval`, a suite under
[`evals/`](evals/) with a sampling plan, binary graders and a no-plugin baseline
so each case reports what the plugin actually contributed (Δ). See
[`evals/RUBRIC.md`](evals/RUBRIC.md). Every eval run is a real model call on your
account, so it is not part of `./tests/run.sh`.

## Updating

```bash
cd ~/.claude/skills/superskills && git pull && ./setup
```

> **Always re-run `./setup` after pulling. `git pull` alone is not enough.**
> Existing skills are live symlinks, so edits to them show up instantly. But a
> **new** skill only becomes visible once `./setup` runs again to create its
> symlink. `setup` installs a git `post-merge` hook that does this automatically
> on every pull, so after your first run you can just `git pull`. The
> `/superskills-upgrade` command also handles this for you.
>
> Not sure what state an install is in? `/superskills-doctor` prints a read-only
> table. Install kind, which skills are linked, VERSION vs manifests, gstack,
> bun, optional tools. And a verdict that is never "ready" while a required check
> is blocked. It changes nothing; the table names the fix.

## Maintenance utilities

### Idle QA browser reaper

gstack's `/browse` and `/benchmark` skills launch a persistent per-project
"Chrome for Testing" browser under `~/.gstack/chromium-profile-<name>`. The profile
dir is meant to persist (it keeps logins/cookies between runs), but the browser
*process* has no idle teardown: when a skill or Claude session ends via SIGTERM,
Ctrl-C, or a crash, the browser is orphaned and can sit for hours pegging a CPU
core. A few of these stacked up will push your load average past your core count
and make the whole machine (Terminal, Claude, everything) feel sluggish.

`scripts/gstack-qa-browser-reaper.sh` kills QA browsers that have been idle past a
threshold. It is:

- **Scoped**: touches only `~/.gstack/chromium-profile-<suffix>` QA profiles. Your
  real Chrome/Firefox and the bare `chromium-profile` browser are never matched.
- **Idle-based**: uses the profile dir mtime (Chrome writes it on navigation /
  cookies; it goes stale when the browser sits idle), so it never kills a browser
  you're actively driving in another window.
- **Graceful**: SIGTERM first (Chrome tears down its own children), SIGKILL only
  if it ignores the polite ask.

Preview what it would reap without killing anything:

```bash
scripts/gstack-qa-browser-reaper.sh --dry-run
```

Install it as a background agent (launchd, runs every 15 min) plus, optionally, a
Claude Code `SessionEnd` hook the installer prints for you:

```bash
scripts/install-qa-browser-reaper.sh            # defaults: idle 30 min, every 15 min
scripts/install-qa-browser-reaper.sh --idle-min 60 --interval 1800
scripts/install-qa-browser-reaper.sh --uninstall
```

The installer is **opt-in** and never run by `./setup`. It installs a background
agent that force-kills processes, so it stays a deliberate choice. macOS only.
Threshold and process list are seam-injectable (`GSTACK_QA_REAP_IDLE_MIN`,
`GSTACK_QA_REAP_PS_FILE`) and covered by `tests/gstack-qa-browser-reaper.bats`.

### Statusline

A fast statusline for Claude Code: model, directory, context %, and (for Pro/Max
accounts) 5-hour, 7-day and spend-limit usage with time-to-reset, plus prompt
cache warmth.

```
Opus  superskills  ctx 23%  5h 41% (2h10m)  7d 63% (3d2h)  spend 104% (11d13h)  cache 1h
```

Install it from your superskills checkout (no `curl | bash`):

```bash
~/.claude/skills/superskills/setup --statusline
# or directly: ~/.claude/skills/superskills/scripts/install-statusline.sh
```

This sets `statusLine` in `~/.claude/settings.json` (or `$CLAUDE_CONFIG_DIR`) to
the checkout's `scripts/statusline.sh`, keeping every other setting and backing
the file up first. It is a no-op when already installed, and it will not replace a
statusline you already have unless you pass `--force` to the installer. Because it
points at the checkout, `/superskills-upgrade` updates the statusline too.

Needs `bash` and `jq` 1.6 or newer (`brew install jq`, `apt install jq`); macOS
and Linux. Set `NO_COLOR=1` for plain output, `STATUSLINE_DEBUG=1` to surface stderr.
When `CLAUDE_CODE_AUTO_COMPACT_WINDOW` is set below the model's context window,
the context % is measured against that window (distance to auto-compaction)
instead of the model window.

If you set `CLAUDE_CODE_AUTO_COMPACT_WINDOW` below your model's window (say 200000 on
a 1M model), context % is measured against that smaller window, so it shows how close
the session is to auto-compaction.

The statusline is on a hot path: Claude Code debounces updates at 300ms and cancels
an in-flight script when a new update arrives. One `jq` call does all parsing, the
cache merge, the clock arithmetic and the rendering. No `awk` (context % is a
documented field, or one division when `CLAUDE_CODE_AUTO_COMPACT_WINDOW` is
set), no `date` (jq has `now`), no `stat`, `tr`, `sleep`, or lock.

`rate_limits` is absent until a session's first API response and Claude Code drops
each window at its `resets_at`, so the last-seen windows are cached under
`${XDG_CACHE_HOME:-~/.cache}/claude-statusline/` (mode 600) and re-shown until they
expire. Staleness is decided by `resets_at` rather than a high-water mark: within a
window usage can rise or fall. The statusline also publishes this session's
context percentage for the `/handoff` hook. Tested in `tests/statusline.bats`
and `tests/install-statusline.bats`.

### Publishing the standalone `humanize` repo

`/humanize` is maintained here and published as a separate repo
([`ariadoss/humanize`](https://github.com/ariadoss/humanize)) by export:

```bash
./scripts/export-humanize.sh [OUTDIR]   # default: dist/humanize (git-ignored)
```

### Publishing the standalone `handoff` repo

`/handoff` is maintained here and published as a separate repo
([`ariadoss/handoff`](https://github.com/ariadoss/handoff)) by export:

```bash
./scripts/export-handoff.sh [OUTDIR]    # default: dist/handoff (git-ignored)
```

The export is a **pure copy**: no path rewriting anywhere. The standalone repo
names the toolkit `toolkit/`, exactly as the skill does, and
`tests/humanize-toolkit.bats` locates its layout at runtime, so the same test file
ships unmodified in both. That is deliberate: a rewriting export is what drifts,
and a half-applied rewrite yields a tree whose tests pass while its docs point at
paths that no longer exist. `tests/export-humanize.bats` asserts byte-identity for
every exported file, and the export refuses to finish unless the exported tree
passes its own tests.

It is idempotent and clears only the paths it owns, so re-exporting over a real
checkout leaves `.git` and local notes alone.

### /qa-full ledger hook

In Claude Code, `/qa-full`'s ledger can say a check ran when the agent did it by
hand instead of loading the sub-skill. In a 2026-09-24 eval, unchanged qa-full
invoked 12 of 21 expected sub-skills and left 10 ledger rows unbacked (see
`evals/reports/2026-09-24-qa-full-skill-invocation.md`).

`scripts/qa-full-ledger-hook.sh` is a Claude Code `Stop`/`SubagentStop` hook. When
the stopping session ran `/qa-full`, it checks each RAN-CLEAN, FIXED or UNFIXED
ledger row for a matching Skill call and, if one is missing, sends the agent back
to invoke it or mark the row SKIPPED(reason). Other sessions exit at once.
Other harnesses read the installed skill file and execute its steps; they do
not need a `Skill` tool call. Their ledger evidence is the file read and the
check's tool results.

- **Plugin installs** get it automatically from `hooks/hooks.json`.
- **`./setup` installs** opt in: `scripts/install-qa-full-ledger-hook.sh` prints
  the snippet for `~/.claude/settings.json` (it never edits the file).

Needs `jq` and fails open without it. Logic lives in
`scripts/lib/qa-full-ledger-lib.sh`, covered by `tests/qa-full-ledger-lib.bats`.

## Marketing Skills (175)

From [kostja94/marketing-skills](https://github.com/kostja94/marketing-skills), stored directly in this repo. SEO, content, paid ads, pages, channels, and strategies:

| Category | Examples |
|----------|---------|
| **SEO** | `/seo-strategy`, `/keyword-research`, `/title-tag`, `/core-web-vitals`, `/backlink-analysis`, `/local-seo` |
| **Content** | `/copywriting`, `/article-content`, `/video-marketing`, `/video-editing`, `/local-tts`, `/visual-content`, `/podcast-marketing` |
| **Paid Ads** | `/google-ads`, `/meta-ads`, `/linkedin-ads`, `/tiktok-ads`, `/paid-ads-strategy` |
| **Pages** | `/landing-page-generator`, `/homepage-generator`, `/pricing-page-generator`, `/blog-page-generator` |
| **Channels** | `/email-marketing`, `/affiliate-marketing`, `/influencer-marketing`, `/distribution-channels` |
| **Strategies** | `/branding`, `/content-marketing`, `/gtm-strategy`, `/pmf-strategy`, `/growth-funnel` |
| **Platforms** | `/linkedin-posts`, `/twitter-x-posts`, `/reddit-posts`, `/tiktok-captions`, `/youtube-seo` |
| **Analytics** | `/google-search-console`, `/seo-monitoring`, `/traffic-analysis`, `/analytics-tracking` |

## Design Skills (37)


| Category | Skills |
|----------|--------|
| **UX Frameworks** | `/ux-heuristics`, `/hooked-ux`, `/design-sprint` |
| **Design Build** | `/design-principles`, `/design-brief`, `/design-direction`, `/design-variations`, `/design-prototype`, `/design-system-extract` |
| **Design Review** | `/design-slop-check`, `/design-hierarchy`, `/design-states`, `/design-polish`, `/emil-design-eng` |
| **Typography** | `/typography` |
| **React / Next.js** | `/vercel-react-best-practices`, `/vercel-react-view-transitions`, `/vercel-composition-patterns`, `/vercel-react-native-skills` |
| **Vercel** | `/deploy-to-vercel`, `/vercel-cli-with-tokens`, `/web-design-guidelines` |
| **Swift / iOS** | `/ios-dev`, `/swiftui-toolbars`, `/swiftui-charts-3d`, `/swiftui-alarmkit`, `/swiftui-text-editing`, `/swiftui-webkit` |
| **App Marketing** | `/app-store-screenshots` |
| **Architecture** | `/renaissance-architecture`, `/human-architect-mindset`, `/negentropy-lens`, `/relationship-design` |
| **Engineering** | `/bencium-code-conventions`, `/full-output-enforcement`, `/adaptive-communication` |
| **Campaigns** | `/organic-first-campaign` |

## Credits

Written by [Danilo Stern-Sapad](https://danilosapad.com):
- [`/dbmap`](https://github.com/ariadoss/dbmap) and its auto-off toggle (also a standalone repo; `/dbmap-auto-on` was folded into `/dbmap`'s final step in 2.49.0). `/repomap` was removed in 2.39.0: five eval-gated experiments (2026-10) measured no agent-context utility for static repo maps against tool-using agents; the tool itself lives on in the standalone repo.
- [`/humanize`](https://github.com/ariadoss/humanize) (also a standalone repo)
- [`/eval`](https://github.com/ariadoss/eval) (also a standalone repo)
- the ten [`design-*` skills](https://github.com/ariadoss/design-skills) (also a standalone repo): `/design-principles`, `/design-brief`, `/design-direction`, `/design-variations`, `/design-prototype`, `/design-system-extract`, `/design-slop-check`, `/design-hierarchy`, `/design-states`, `/design-polish`
- `/qa-full`, `/daily-qa`, `/clean-code`, `/test-coverage`, `/a11y`, `/iac-scan`, `/db-optimize`, `/perf-profile`, `/cache-strategy`, `/basic-review`, `/handoff`, `/quota-resilience`, `/debrief`, `/prune-skills`, `/vet-skill`, `/pentest`, `/defense`, `/fuzz`, `/playwright`, `/local-tts`, `/kb-advisor`, `/content-writer`, `/superskills`, `/superskills-doctor`, `/superskills-upgrade`
- `/autopilot` and `/hostile-qa`, adapted from [oh-my-claudecode](https://github.com/Yeachan-Heo/oh-my-claudecode) (MIT)
- the statusline (`scripts/statusline.sh`)

Skills curated from:
- [garrytan/gstack](https://github.com/garrytan/gstack): virtual engineering team (QA, review, ship, security, planning, browser automation)
- [obra/superpowers](https://github.com/obra/superpowers): TDD, debugging, worktrees, planning
- [slavingia/skills](https://github.com/slavingia/skills): startup methodology
- [tapestry-skills](https://github.com/michalparkola/tapestry-skills-for-claude-code): content extraction
- [clearwing](https://github.com/Lazarus-AI/clearwing): security scanning
- [KeygraphHQ/shannon](https://github.com/KeygraphHQ/shannon): autonomous web-app pentesting (vendored and pinned, AGPL-3.0; see `vendor/shannon/UPSTREAM`)
- [ffuf](https://github.com/ffuf/ffuf): web fuzzing
- [kostja94/marketing-skills](https://github.com/kostja94/marketing-skills): 174 marketing skills
- [wondelai/skills](https://github.com/wondelai/skills): UX heuristics, Hook Model, Design Sprint
- [emilkowalski/skill](https://github.com/emilkowalski/skill): design engineering philosophy
- [vercel-labs/agent-skills](https://github.com/vercel-labs/agent-skills): React, Next.js, Vercel deployment
- [rshankras/claude-code-apple-skills](https://github.com/rshankras/claude-code-apple-skills): Swift/iOS/SwiftUI
- [bencium/bencium-marketplace](https://github.com/bencium/bencium-marketplace): typography, architecture
- [ParthJadhav/app-store-screenshots](https://github.com/ParthJadhav/app-store-screenshots): app store screenshot generator
- [browser-use/video-use](https://github.com/browser-use/video-use): conversation-driven video editor (cut, grade, subtitle, animate)

## License

MIT
