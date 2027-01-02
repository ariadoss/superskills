# Superskills

## Engineering standards (applies to all code in this repo)

All code here (`setup`, `scripts/`, skill helpers, anything executable) follows
[`ENGINEERING_STANDARDS.md`](ENGINEERING_STANDARDS.md): TDD, DRY, SOLID, YAGNI,
to a Google/Meta-quality bar. Concretely:

- **Shell/library code is tested with `bats`.** Run `./tests/run.sh` before
  committing any change to `setup`, `scripts/`, or `tests/`. New behavior gets a
  failing test first (TDD); logic shared across call sites lives in one place
  (`scripts/lib/skills-lib.sh`), not copy-pasted (DRY).
- **Skills that generate or review code must enforce the same bar** by
  referencing `ENGINEERING_STANDARDS.md`, not by restating it. When you add or
  edit a code-producing or quality-gate skill, point it at that file.

## Versioning

VERSION gets one reviewed bump per merged change, never one per intermediate
commit: bump it when a change is about to land on `main` (on the feature
branch, at `/ship` time), re-reading latest `main` first so parallel branches
never claim the same number. The full decision model (SemVer vs CalVer vs
build IDs, release tags, changelog fragments for parallel agents) lives in
[`DEVELOPER_WORKFLOW.md`](DEVELOPER_WORKFLOW.md):
- Patch (2.x.X): bug fixes, typo corrections, small clarifications to existing skills
- Minor (2.X.0): new skills, significant updates to existing skills, new tool support
- Major (X.0.0): breaking changes, major new capability bundles

Update the version badge in README.md to match (e.g. `v2.1.0` → `v2.2.0`).

After bumping VERSION, **run `./scripts/sync-version.sh`** to propagate it into the
plugin manifests (`.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`,
`.codex-plugin/plugin.json`, `.cursor-plugin/plugin.json`, `.cursor-plugin/marketplace.json`).
These `version` fields are what trigger the native "plugins updated" alert in
Claude Code and Codex. A bump that doesn't reach them means existing plugin
installs never see the update. VERSION is the single source of truth; the
manifests are generated from it, never hand-edited.

Tags and GitHub releases are automatic: a push to `main` that changes VERSION
runs `.github/workflows/release.yml`, which tags that commit `v<VERSION>` and
publishes its release with the commit subjects since the previous tag as notes
(`scripts/publish-release.sh`, tested by `tests/publish-release.bats`). Never
tag a release by hand. To backfill a tag that has no release, run
`scripts/publish-release.sh <tag>`. It is idempotent and marks only the highest
tag as latest.

`sync-version.sh` also regenerates the `superskills-marketing` plugin:
`marketing-skills/plugin-skills/` (one relative symlink per skill, named by its
frontmatter `name`) and `marketing-skills/.claude-plugin/plugin.json`. The shim
tree exists because Claude Code's plugin loader does not recurse into nested
skill directories and names a plugin skill by its **directory** basename, not
its frontmatter name (verified by `evals/` on Claude Code 2.1.273; 100 of the
175 marketing skills would otherwise get the wrong slash name and two would
collide on `article`). After adding, moving or renaming a marketing skill, run
`./scripts/sync-marketing-manifest.sh`; `tests/manifest-lib.bats` and
`tests/plugin-manifests.bats` fail on drift. `./setup` ignores the shim tree.
The shim tree is the repo's only committed symlinks: a Windows checkout without
`core.symlinks` gets text files there and the marketing plugin will not load.

Skill *behaviour* is evaluated with `claude plugin eval`: suite in `evals/`,
the suite rubric in `evals/RUBRIC.md`, the general method (synthetic
datasets, judge calibration, TPR/TNR/accuracy/precision) in
`evals/METHODOLOGY.md`. Run it whenever a change alters behaviour (a skill
`description` or body rewording, prompt logic), not only at release. Runs cost
model calls, so they are a release step, not part of `./tests/run.sh`.
**Before measuring any change to a skill or prompt, invoke `/eval` first**
(binary dimensions, a grid-sampled case set with negative controls, a written
judge, calibration with `toolkit/calibrate.py`, thresholds set before the
run). An ad hoc scorer is a supplement to it, never a substitute.
`AGENTS.md` is the Codex-facing pointer to this
file and to `ENGINEERING_STANDARDS.md`, which carries the skill-authoring
conventions every SKILL.md follows; `/superskills-doctor` is their reference
implementation.

## Always re-run `./setup` after a pull or after adding a skill

Skills are exposed to the tools as symlinks created by `./setup`. Edits to an
**existing** skill propagate instantly (the symlink points at the live file),
but a **new** skill is invisible until `./setup` runs again to create its link.

So:
- **After every `git pull`** in this repo, run `./setup` (a `post-merge` git
  hook does this automatically once you've run setup once; if you cloned fresh,
  run it manually the first time).
- **After adding a new skill locally, before you push**, run `./setup` so the
  new skill is linked and testable in your own environment.

End users get the same guarantee via `/superskills-upgrade`, which fetches,
force-syncs to `origin/main` even across a rewritten history, and re-runs setup.
Because of that force-sync, **never rewrite published `main`** (no force-push /
history squash of released commits) unless unavoidable. Keep releases
forward-only so existing installs always fast-forward cleanly.

## Third-party trees go through the vet gate

gstack, MengTo/Skills and Strix are third-party trees. Every clone, upgrade and
vendor sync of them goes through `scripts/lib/vet-gate-lib.sh`. Never clone,
scan or copy one any other way, and never add a second gate path.

- The gate scans what changed since the last vetted commit, or the whole tree
  when there is none. Anything short of a pass is a hold, and a hold leaves the
  install or snapshot as it was. A first install falls back to the vendored
  snapshot.
- Review a hold with `/vet-skill`. Installers and the MengTo and Strix syncs keep the held
  tree under `~/.superskills/held/`. Every run writes a report under
  `~/.superskills/vetted/reports/`.
- Accepting a hold means recording that exact commit. Only the user decides it.
  Pass the 40-hex commit that was scanned: `--accept <sha>` for `./setup`,
  `--accept-findings <sha>` for the sync scripts. An inherited `SS_VET_ACCEPT`
  is ignored by both.
- A real gstack or MengTo clone that is already installed is updated only by
  `./setup --upgrade-third-party` (which `/superskills-upgrade` runs): gstack
  whatever packs are selected, linking no new gstack skill without the `gstack`
  pack, and MengTo only when `mengto` is selected. Plain `./setup` can install a
  missing clone, or replace a vendor copy, through the same gate.
- **gstack's own `auto_upgrade` bypasses the gate**, and so does
  `/gstack-upgrade`. `./setup` warns when `auto_upgrade` is on, and when an
  install has moved off its vetted commit. It prints the `gstack-config` command
  (on a drifted install, the `config.yaml` line to edit, so nothing unvetted is
  run) and never changes `auto_upgrade` itself. It does add the coding pack's skills
  to gstack's `skill_includes`, through the install's `gstack-config`, so
  gstack's own upgrades keep them. That step is skipped on a drifted install.

## Always keep a local copy of imported skills

Whenever you add a skill that originates from an external GitHub repo (or any other remote source), commit a local copy of its full contents into this repository. The remote could be deleted, renamed, or made private at any time, and the skill must keep working without it.

Two patterns are valid. Pick the one that matches the skill's runtime needs:

- **In-tree (preferred for self-contained skills)**: copy the upstream repo's contents directly into the appropriate skills folder (`marketing-skills/<category>/<skill>/`, `design-skills/<skill>/`, or `skills/<skill>/`). The skill ships with the repo, the setup script symlinks it into the target tools, and no separate clone is needed at install time. This is how all marketing-skills, design-skills, and `marketing-skills/content/video-editing/` work.
- **Vendor + runtime clone (only when the upstream is updated frequently and managed by its own setup)**. Clone the upstream into `~/.claude/skills/<name>` at install time, AND keep a snapshot at `vendor/<name>/` as a fallback if the remote disappears. This is how `vendor/gstack/` works.

Never reference an external repo as a live dependency without one of these two backups in place. Record the upstream URL in the skill's frontmatter (e.g. `metadata.upstream: https://...`) so the source is traceable.

### dbmap is canonical here; its public repo is an export

The `dbmap` and `dbmap-auto-off` skills are the single source of truth for the public [ariadoss/dbmap](https://github.com/ariadoss/dbmap) repo (the old pull direction is retired; `/dbmap-auto-on` was folded into `/dbmap`'s final step in 2.49.0). After changing either skill, regenerate and publish the standalone tree:

```bash
./scripts/export-dbmap.sh              # -> dist/dbmap (git-ignored)
```

The export is a pure copy: each `skills/<name>/SKILL.md` lands as `<name>.md`, byte-identical, frontmatter and all. It owns only those two paths plus the retired `dbmap-auto-on.md`, which it removes from existing checkouts. The public repo's README, LICENSE, `setup`, `requirements.txt`, and Python sources live in that checkout and are edited there via PR. `tests/export-dbmap.bats` asserts byte-identity. Never edit the `<name>.md` files in the public repo directly; the next export would silently overwrite them.

### Keeping the `vendor/gstack` snapshot current

`vendor/gstack/` is a markdown-only snapshot of the gstack install
(`~/.claude/skills/gstack`). When the live install is ahead of
`vendor/gstack/VERSION`, run:

```bash
./scripts/sync-gstack.sh
```

The sync runs the checkout's whole tree at HEAD through the vet gate, diffed
against the commit in `vendor/gstack/VETTED` (the whole tree when there is no
pin), and runs nothing from it. A pass copies by blob from the scanned commit
and pins it in `VETTED`. A hold leaves the snapshot unchanged and keeps no held
tree: read the report it names with `/vet-skill`, and only after that review
rerun with `--accept-findings <sha>`.

It copies every skill's SKILL.md plus the sections/specialists/checklist
markdown those bodies load, `docs/*.md`, VERSION, CLAUDE.md and gstack's own
`setup` (so `./setup`'s clone-failed fallback can still link the skills), never
other code or build output, and removes anything no longer upstream. Tested by
`tests/sync-gstack.bats`. `skills/basic-review/checklist.md` came from gstack
1.113.1.0. gstack has since removed that file, so the copy is maintained here.

`./setup` treats that snapshot as a stopgap only
(`scripts/lib/gstack-install-lib.sh`, tested by
`tests/gstack-install-lib.bats`). On a vendor-copy install it retries the real
clone on every run while the clone fails. A clone the gate held is not
downloaded again until `--upgrade-third-party` or a matching `--accept <sha>`.

### Keeping the `vendor/strix-knowledge` snapshot current

`vendor/strix-knowledge/` is a **markdown-only** snapshot of the Strix
(`usestrix/strix`, Apache-2.0) `skills/` tree: 71 technique playbooks (one per
vulnerability class, plus frameworks, protocols, technologies, tooling, recon,
cloud and the verification rubrics) plus 7 orchestration docs (the top-level
README, `scan_modes/` and `coordination/`). `/pentest` Mode 1 reads them as technique
references for the calling session's model — they are **never executed, and
Strix itself is never installed or run**. None of Strix's agent, runtime or
LLM-routing code is vendored; the upstream `__init__.py` and `.gitkeep` files
are intentionally dropped. Refresh deliberately (never automatically):

```bash
./scripts/sync-strix-knowledge.sh --tag <new-tag>
```

The sync puts `strix/skills/` and `LICENSE` through the vet gate, diffed against
the commit pinned in `UPSTREAM`. A hold changes nothing and keeps the tree under
`~/.superskills/held/`: review it with `/vet-skill`, and only after that review
rerun with `--accept-findings <sha>`. It refuses a `--tag` that is not a tag, and a
tag that moved off the pin unless `--force` is passed.

It copies only `strix/skills/**.md` and `LICENSE`, leaving everything else out,
and regenerates `UPSTREAM` and `INDEX.md` (the sync script is the sole owner of
`INDEX.md` — do not hand-edit it; after changing the text it writes, run it
with `--regenerate`, which rewrites both files offline from the vendored tree).
Then run `./tests/run.sh`:
`tests/strix-knowledge-vendor.bats` pins provenance, the no-runtime-code
guarantee, and that every playbook Mode 1's tier map names still exists; it
fails on drift. If a refresh adds or renames a vulnerability class the map
points at, update the tier->playbook table in `skills/pentest/SKILL.md`.
`/daily-qa` reports (never applies) when upstream has moved, via
`scripts/check-upstream-drift.sh`.

### Keeping the `vendor/mengto-skills` snapshot current

`vendor/mengto-skills/` is a **text-only** snapshot of
[`MengTo/Skills`](https://github.com/MengTo/Skills) (MIT): `agent-skills/**`
markdown and YAML, plus `LICENSE` and `README.md`. Scripts, media, links and
executables are never copied. Refresh deliberately (never automatically):

```bash
./scripts/sync-mengto-skills.sh --rev <sha|tag|HEAD>
```

The sync runs the whole upstream tree through the vet gate, not only the files it
copies, diffed against the commit in `VETTED`. A hold changes nothing and keeps
the tree under `~/.superskills/held/`. Review that tree with `/vet-skill`, and
only after that review rerun with `--accept-findings <sha>`. Then run
`./tests/run.sh`: `tests/mengto-vendor.bats` pins provenance, the text-only
rule, the MIT license and the skill categories.

### `/humanize` is canonical here; its public repo is an export

`skills/humanize/` is the single source of truth for the public
[`ariadoss/humanize`](https://github.com/ariadoss/humanize) repo. After changing
the skill or its toolkit, regenerate and publish the standalone tree:

```bash
./scripts/export-humanize.sh            # -> dist/humanize (git-ignored)
```

The export is a pure copy of git-tracked files only (`git add` a new toolkit
file to publish it) and refuses to finish unless the exported tree passes its
own tests under `bats`; `tests/export-humanize.bats` asserts byte-identity. Never edit the
public repo directly. The next export would silently overwrite the change.
The toolkit is also an installable Python package. `scripts/humanize-dist/pyproject.toml`
(copied verbatim by the export) maps the flat `toolkit/` folder onto the import name
`humanize_toolkit` (distribution `humanize-toolkit`; plain `humanize` is taken on PyPI).
Modules use relative imports when imported as a package and fall back to bare imports
plus a `sys.path` entry only when run by file path, so every script keeps working both
ways and importing the package never touches `sys.path`. `__version__` in
`toolkit/__init__.py` is the single version source; the release steps (bump, export, tag
`vX.Y.Z` in the public repo, consumers pin the tag tarball) are in the exported README.
Whole-text LLM rewriting humanizers are private and must never be added here;
`/humanize` only makes surgical, span-level edits.

### `/eval` is canonical here; its public repo is an export

`skills/eval/` is the single source of truth for the public
[`ariadoss/eval`](https://github.com/ariadoss/eval) repo. After changing the
skill or its toolkit, regenerate and publish the standalone tree:

```bash
./scripts/export-eval.sh              # -> dist/eval (git-ignored)
```

Same doctrine as `/humanize`: pure copy of git-tracked files only, refuses to
finish unless the exported tree passes its own tests under `bats`;
`tests/export-eval.bats` asserts byte-identity. Never edit the public repo
directly. The in-repo prose method the skill operationalizes lives in
`evals/METHODOLOGY.md`; keep the two telling the same story when either
changes.

<!-- superskills-workflow-rule -->
### The ten `design-*` skills are canonical here; their public repo is an export

`design-skills/design-*` (principles, brief, direction, variations, prototype,
system-extract, slop-check, hierarchy, states, polish) is the single source of
truth for the public [`ariadoss/design-skills`](https://github.com/ariadoss/design-skills)
repo. After changing any of them, regenerate and publish the standalone tree:

```bash
./scripts/export-design.sh            # -> dist/design-skills (git-ignored)
```

A pure copy: each skill lands as `<name>/SKILL.md`, byte-identical. The export
owns those ten directories plus README.md and `assets/` (the README's images,
both from `scripts/design-dist/`), LICENSE and .gitignore; `tests/export-design.bats` asserts byte-identity. Never edit
the public repo directly. Measure a wording change on rendered pages first
(`evals/design-pack/EVAL.md`).

### Fundraising skills are canonical here; their public repo is an export

`fundraising-skills/create-pitch-deck` and `fundraising-skills/review-pitch-deck`
are the source of truth for the public
[`ariadoss/fundraising-skills`](https://github.com/ariadoss/fundraising-skills)
repo. After changing either skill, regenerate and publish the standalone tree:

```bash
./scripts/export-fundraising.sh      # -> dist/fundraising-skills (git-ignored)
```

The export owns those two skill directories, README.md, LICENSE and
`.gitignore`. It copies the two `SKILL.md` files byte for byte and leaves other
files in the public checkout alone. `tests/export-fundraising.bats` checks the
contract. The `release.yml` workflow runs the export on every Superskills
VERSION release and pushes a change only when the public tree differs. Its
`FUNDRAISING_DEPLOY_KEY` is limited to that public repository. File changes
belong here so a later export does not overwrite them.

## Superskills Developer Workflow

Read DEVELOPER_WORKFLOW.md to understand how to use superskills commands together: parallel agents, vertical slices, quality pipeline, performance optimization, and shipping workflow.

## Prose quality before push

The PreToolUse hook (`scripts/humanize-prepush-hook.sh`) gates `git push`
on two sets: any README that is MODIFIED, and any NEWLY-CREATED (or renamed
or copied) user-facing file of any supported type. What counts as
user-facing is decided in one place, `skills/humanize/toolkit/userfacing.py`:
documentation and blog posts, HTML and template engines, locale files,
component text, and the pages that Go, Rust, PHP, Python or Node generators
write. Code logic, comments, log text, prompts, agent instructions
(`SKILL.md`, `CLAUDE.md`, `AGENTS.md`), tests, and vendored or generated
trees are out. Modified non-README files are not gated, and deletions never
gate. A push carrying flagged text is blocked until `/humanize` cleans it
(`HUMANIZE_PREPUSH=0` is the bypass for deliberately-held wording); a file
the gate could not scan is named on stderr as `scan skipped`. Symlinks
and files over 512KB are never read (and not reported). Skill bodies
are how agents speak to agents (register is the product; wording is often
the exact bytes an eval adopted: humanize only deliberately and
surgically), so they stay out of the gate. As a habit, run `/humanize` over
human-facing prose you author (READMEs, public docs) before it ships; never
batch-rewrite the excluded categories.
