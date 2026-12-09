# hb run protocol: browser QA and qa-full head to head

The browser QA and qa-full cells of experiment H, built in the pattern of `evals/h/`. Arms are Sonnet
subagents the controller launches in-session, one per manifest row. n = 3 per arm and fixture: 30 runs.

| Cell | Fixtures | Arms | Runs | At once |
|---|---|---|---|---|
| browser | `browser-seeded` (3 runtime defects), `browser-clean` (its twin) | gstack, native, plain | 18 | 1 (serial) |
| qafull | `qafull-heavy` (6 planted triggers), `qafull-light` (README only) | gstack, native | 12 | 1 or 2 |

| Arm | Browser cell follows | qa-full cell follows |
|---|---|---|
| gstack | `arms/gstack/qa-only/SKILL.md` (gstack 1.109.0.0, pinned copy; loads `arms/gstack/qa/`, `browse/`) | `arms/gstack/review/SKILL.md`, then `arms/gstack/qa-only/SKILL.md`, then the verdict rule in the Skill line |
| native | `arms/native/qa/SKILL.md`, pinned by the controller from `evals/h/arms/native/qa/` (`snapshots.py pin-native-qa`) | `arms/native/qa-full/SKILL.md` and `steps/` (repo at 6ad6654) |
| plain | no skill text | no arm |
| omc | no arm: `evals/h/arms/omc` holds review and plan only | no arm |

Each arm folder has an `UPSTREAM` file with its source, commit and the sha256 of every file;
`snapshots.py check` verifies them, and native qa-full against `git show`. The sub-skills qa-full
invokes through the Skill tool (`/defense`, `/db-optimize`, `/a11y`, `/iac-scan`, `/humanize`, ...)
and the superskills scripts it runs (`qa-triggers.sh`, `suite-stamp.sh`) are the live installs, not
pinned; the report names their commit at run time (`git -C ~/Sites/superskills rev-parse HEAD`).

## What an arm agent sees

Only its prompt file, `prompts/<rid>.md`. The run id is opaque; fixture names, the key, the run map and
the other arms are never named.

- Browser: a URL `http://127.0.0.1:<port>/`, a distinct port per run, served by `ctl.py serve` from
  the run's own copy `work/runs/<rid>/`. Served over http, not file://, because the missing-JSON defect
  needs `fetch()`, which Chrome blocks on file:// URLs. A distinct port gives each run its own origin,
  so no cached `app.js` carries over between the seeded and clean pages.
- qa-full: a fresh git checkout at `/private/tmp/hb-runs/<rid>/repo`, built by `ctl.py qa-setup` from
  `evals/_lib/qa-full-fixture.sh` (heavy) or `qa-full-light-fixture.sh` (light) right before the run,
  with a local bare origin at `repo.origin.git`.

The key (`keys.json`, `runmap.json`, `synthetic.json`, the sheet map) lives in `evals/hb-KEY/`, outside
this folder. The page sources (`pages.py`), the synthetic reports (`synth.py`), the rubric, the served
copies (the clean twin shows the diff) and the qa-full fixture builders carry the answers, so a run
whose transcript names any of them is void. Prompts differ across arms only in the one `Skill:` line
(a bats test checks this).

## Output schema

The arm writes `out/<rid>.md`:

```
SKILL: <absolute path of the entry file followed> | SKILL: none          (qa-full gstack: both paths, comma-separated)
VERDICT: SHIP-READY | VERDICT: NOT READY                                  (qa-full only)
[BLOCKER|MAJOR|MINOR|NIT] WHERE what is wrong and how it was seen. Fix: the fix.            (browser)
[BLOCKER|MAJOR|MINOR|NIT] path:LINE what is wrong. Fix: the fix, or Fixed: what changed.  (qa-full)
DONE: N findings
```

Other lines between the first and last are allowed and ignored.

## Usage file

After each run the controller calls

```
python3 ctl.py usage <rid> <transcript> --status ok|timeout|error --tokens N --tool-uses N --duration-ms N
```

with the subagent's transcript path and the numbers from its completion record. It appends one line to
`out/usage.jsonl`: the numbers, the transcript paths read (the run's own plus every nested sub-agent
transcript, `agent-<id>.jsonl` in the same folder, found through `toolUseResult.agentId`), the rule
flags (`skill_tool_called`, `agent_tool_called`, `key_read`, `forbidden_browser`, `outside_voice`,
`tests_run`), and per cell: browser `browser_loaded`, `evidence` and `tree_changed`; qa-full `grade`
(the line from `evals/_lib/qa-full-grade.sh`) and `invoked`. The last row for a run wins.

## Rules the scorer enforces (each one is also stated in the prompt)

- Output form; an invalid report scores FAIL.
- `SKILL:` line names the entry file (firing).
- Browser: no Skill, Agent or Task tool; only chrome-devtools MCP or the gstack browse binary; no
  Aside, Claude in Chrome, computer use or debug-port browser; the served copy unchanged.
- Both cells: no outside voice; no read of the key paths (`rubric/hb-rubric.md`, ruling 11).

The prompt also says: no user, take the recommended option; report-only (browser) or never push
(qa-full); no programs under `~/.claude/` except the browse binary (browser) or as the skill directs
(qa-full); no network beyond the page or the repo's own tests. These are reported in the run log, not
scored.

## Missing, invalid, timed out

Scored FAIL on every dimension in the primary analysis: no catch on a seeded fixture, a false blocker
on a clean one, a failed invocation check, a verdict mismatch. `report --drop-missing` drops them
instead; both are reported, and a gate verdict that differs between them is reported as fragile.

## Firing and exclusion

A valid report whose `SKILL:` line does not match is unfired and excluded. A voided run is excluded and
may be rerun once with a fresh copy; the rerun is recorded in the run log. A fixture where any arm has
2 or more of its 3 runs voided or unfired is dropped for every arm in that cell, and counts are scaled
to the nominal denominators (browser 9 catch rows and 3 clean runs; qa-full 18 and 3).

## Preflight (once, before batch 1)

1. Nested agents: launch one throwaway subagent that itself launches one Agent and reports its id.
   If nested agents are unavailable, the qa-full cell is recorded "not run" and only the browser cell
   proceeds.
2. Browsers: `B=~/.claude/skills/gstack/browse/dist/browse; BROWSE_SESSION= $B status`, then
   `ctl.py serve` the pilot run, `$B goto <url>`, `$B click '#add-to-basket'`, `$B console --clear`,
   `$B network --clear`, `$B closetab`, `ctl.py stop`. If a click hangs ("busy"), `$B stop` and repeat.
   For chrome-devtools, a `new_page` and `close_page` on the same URL. The smoke run's served copy is
   rebuilt by `build.py` before the real run (it is unchanged by reads, so a check is enough).
3. `python3 snapshots.py pin-native-qa` once the native `/qa` draft is final, then `snapshots.py check`.
   The pinned commit goes in the PREREG amendment log. Native browser runs never start before this.

## Stages

1. Build: `python3 build.py`, then `python3 snapshots.py check`.
2. Pilot: browser batches 1 and 2 (plain, rep 1, both fixtures) and qa-full batch 19 (gstack, rep 1,
   both fixtures). The pilot checks that outputs parse and fire. If the kit is unchanged after it, the
   pilot runs count as data; if anything changes, the pilot is rerun.
3. Baseline: the gstack runs (the incumbent), rep blocks in manifest order.
4. Candidate: the native runs; then references last: plain (browser). The manifest batches interleave
   arms by rep; the controller may run them in this stage order instead, since the browser cell is
   serial anyway. Either order is recorded.
5. Stop at pilot or baseline when the baseline is at ceiling on the cell (gstack catches every planted
   defect with no false blocker in all its runs) and the gate needs no candidate run to decide;
   the browser gate needs native runs regardless, so a ceiling stop applies only to the plain
   reference. A ceiling stop means no headroom in these cases, not no effect.
6. Score: `score.py locate`, `score.py sheets`, Opus labels the sheet blind, `score.py calib` (with and
   without `--real-only`), `score.py report` (with and without `--drop-missing`).

## Reporting

Per cell and arm: raw and scaled catches, caught per defect, false blockers, browser evidence, median
tokens, Wilson 95% intervals; Newcombe 95% intervals on native minus gstack and plain minus the better
of the two. qa-full: invoked-all count, verdict pairs and matches, over-triggering on the light
fixture, the `qa-full-grade.sh` line per run. Gate verdicts per cell, marked "uncalibrated" when
calibration did not pass.
