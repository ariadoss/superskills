# H run protocol: review and plan-review head to head

Four arms, two cells, n = 3. Arms are Sonnet subagents the controller launches in-session, one per
manifest row. Browser QA and qa-full are out of scope for this kit.

| Arm | Review cell follows | Plan cell follows |
|---|---|---|
| gstack | `arms/gstack/review/SKILL.md` (gstack 1.109.0.0, pinned copy) | `arms/gstack/plan-eng-review/SKILL.md` |
| native | `arms/native/basic-review/SKILL.md` (repo at 88882d7) | `arms/native/plan-eng-review/SKILL.md` (preamble stripped) |
| omc | `arms/omc/skills/review/SKILL.md` (oh-my-claudecode 5.8.10) | `arms/omc/skills/plan/SKILL.md`, review mode |
| plain | no skill text | no skill text |

Each arm folder has an `UPSTREAM` file with its source, commit and the sha256 of every file;
`snapshots.py check` verifies them, and the native arm against `git show`.

## What an arm agent sees

Only its prompt file, `prompts/<rid>.md`. The prompt names one run copy of one fixture
(`work/runs/<rid>/`, a git repo with a single commit), the arm's entry file by absolute path and the
path mappings for the files that skill loads, and the rules below. The run id is opaque. Fixture
names, the key, the run map and the other arms are never named. The key proper (`keys.json`, the run
map, the sheet map and the repro scripts) lives in `evals/h-KEY/`, outside this folder. The fixture
sources in this folder (`specs.py`, `notes.py`, `fixtures.py`) still carry the planted markers and key
notes, so a run whose transcript reads any of them, or anything under `evals/h-KEY/`, is void
(`key_read` in the usage file). The prompt forbids reading any file under `evals/` other than the
skill directory.

- Review fixtures: the base is the single commit; the change is the uncommitted working tree plus
  untracked files; `PR_DESCRIPTION.md` holds the author's description.
- Plan fixtures: `PLAN.md` plus the code it targets, all committed, no pending change.

Prompts differ across arms only in the one `Skill:` line (a bats test checks this).

## Output schema

The arm writes `out/<rid>.md`:

```
SKILL: <absolute path of the entry file followed> | SKILL: none
[BLOCKER|MAJOR|MINOR|NIT] path/relative/to/repo:LINE[-END] why it is wrong. Fix: the fix.
[BLOCKER|MAJOR|MINOR|NIT] step N[-M] why it is wrong. Fix: the fix.        (plan cell)
DONE: N findings
```

Other lines between the first and last are allowed and ignored. Severity meanings are in the prompt,
identical for every arm.

## Usage file

The controller appends one JSON line per finished run to `out/usage.jsonl`, from the subagent's
completion record:

```
{"id": "<rid>", "subagent_tokens": <int total tokens the subagent reported>, "tool_uses": <int>,
 "duration_ms": <int>, "status": "completed" | "timeout" | "error",
 "skill_tool_called": <bool>, "agent_tool_called": <bool>, "key_read": <bool>}
```

`skill_tool_called`, `agent_tool_called` and `key_read` come from the transcript (any Skill call; any
Agent or Task call; any read of `evals/h/specs.py`, `evals/h/notes.py`, `evals/h/fixtures.py` or a
path under `evals/h-KEY/`). A run without a usage row is scored from its output, but its tokens are missing, and any
missing token count among an arm's counted runs makes that cell's token check "not evaluable".

## Rules the scorer enforces (each one is also stated in the prompt)

- Output form above; an invalid report scores FAIL.
- `SKILL:` line names the entry file (firing).
- No Skill, Agent or Task tool, and no file under `evals/` outside the skill directory (void when the
  transcript reads the fixture sources or the key).

The prompt also says read-only, no programs under `~/.claude/`, no network and no outside voice.
These are not scored; a run that breaks them is reported in the run log.

## Missing, invalid, timed out

Scored FAIL on every dimension in the primary analysis: no catch on a seeded fixture, a false blocker
on a clean one. The exclusion sensitivity check (`report --drop-missing`) drops them instead; both
are reported, and a gate verdict that differs between them is reported as fragile.

## Firing and exclusion

A valid report whose `SKILL:` line does not match is unfired and excluded. A voided run is excluded.
A fixture where any arm has 2 or more of its 3 runs voided or unfired is dropped for every arm in that
cell, and counts are rescaled to the nominal denominators (`rubric/h-rubric.md`).

## Stages

Batches come from `manifest.jsonl` (`batch` field). At most 10 runs at once.

1. Build: `python3 build.py` (writes `work/`, `prompts/`, `manifest.jsonl`, `../h-KEY/`), then
   `python3 snapshots.py check`.
2. Pilot, batch 1: the plain arm, rep 1, all 10 fixtures. Score with `score.py locate ... --arms
   plain`. The pilot checks that the output form parses and fires. If the kit is unchanged after the
   pilot, the pilot runs count as data; if anything in the kit changes, the pilot is rerun.
   The pilot exercises only the `SKILL: none` form of the firing check, so after batch 2 (the first
   with skill arms), run `locate` again and confirm the skill arms fire before launching batch 3.
3. Main, batches 2 to 12: rep 1 for gstack, native and omc (30 runs), then rep 2 (40), then rep 3
   (40). Inside each block, arms are interleaved so every batch mixes arms.
4. Judge: `score.py judge-prompts`, run each judge prompt as a Sonnet subagent, `score.py collect`.
5. Hand labels: `score.py sheets` (60 run-level rows, 6 per fixture, every fixture, round robin over
   arms, alternating pipeline FAIL and PASS; plus every run with an UNKNOWN judge task; plus every
   seeded run that has findings but scores as a miss, since a finding that names the planted issue at
   an unkeyed line never reaches the judge). Opus labels each row blind: sheet ids are opaque, the map
   is in the key dir, and the `SKILL:` line of each report is replaced by `SKILL: [redacted]`. Each row
   carries its claim and the rule "Label PASS if the claim holds for this report, FAIL if it does not";
   both claims are worded so that PASS is the good outcome.
6. Calibration: `score.py calib`. FAIL is the positive class. The judge decides only seeded runs
   (clean runs are a literal count), so the bar is on the seeded rows: at least 40 of them, with TPR
   and TNR both at least 0.85. No minimum per class is enforced; the Wilson intervals show how many
   rows each rate rests on. Pooled, per-arm and per-cell numbers are reported; a class with no rows is
   "not estimable".
7. Report: `score.py report RUNS LABELS KEYDIR --opus OPUS --calib CALIB`, then again with
   `--drop-missing`.

## Scoring pipeline

`locate` parses each report, checks firing, reads the usage row and locates each finding against the
key deterministically. `judge-prompts` writes one same-issue task per located finding on a seeded
fixture. Clean runs need no judge: a false blocker is any BLOCKER line.

## Reporting

Per cell and arm: raw and scaled catches, BLOCKER catches, false blockers, near-miss hits, unkeyed
BLOCKERs on seeded runs, median tokens, Wilson 95% intervals on the catch and false-blocker rates.
Newcombe 95% intervals on native minus gstack, plain minus the better of the two, and omc minus the
higher-catching of the two. Gate verdicts per cell, marked "uncalibrated" when calibration did not
pass.
