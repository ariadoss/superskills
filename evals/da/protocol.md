# D-A protocol

PREREG: `evals/reports/2026-12-08-da-PREREG.md`. Rubric: `rubric/da-rubric.md`.

## What an arm agent sees

One prompt file (`prompts/<rid>.md`) naming its own run folder `work/runs/<rid>/`. The folder holds the arm's
skill files under `skills/<name>/` (copies made by `build.py` from the pinned snapshots in `arms/`, never the
live skills) and, for the C2 control only, the fixture `page.html`. The prompt names no arm, the experiment, or
any other folder. It states the full contract (rubric sections 2 and 3, and the controls' own instructions),
forbids reading outside the run folder, the network (Google Fonts aside) and the Skill tool, and says the user
is unavailable.

| Arm | Skill files in the run folder |
|---|---|
| `none` | none |
| `pack` | design-principles, -direction, -hierarchy, -states, -slop-check (+ phone-check.html), -polish at 9dd0818 |
| `pack'` | the same six with the five `wording/` lines inserted (insert-only) |
| `fd` | frontend-design 1.1.1 SKILL.md + LICENSE.txt |
| `pack+fd` | pack's files plus fd's |

Router agents (selection probes) see one prompt with the catalogue and the request; no files.

Judge agents see `judges/pairwise.md` plus, per comparison, the brief and screenshot paths copied into
`work/judge/<jid>/` as `A-*.png` and `B-*.png`.

## Output schema

- Builder: `work/runs/<rid>/page.html` plus `out/<rid>.json`: `{"page", "skill_applied", "evidence"}`.
- Router: `out/<sid>.json`: `{"skill", "reason"}`.
- Judge: `out/<jid>.json`: `{"label": "A"|"B"|"UNKNOWN", "quote", "reason"}`.

## Missing, timed-out and dropped

Never re-run. A missing or unparseable output, an absent page, or a transcript that called the Skill tool
(controller appends the rid to `work/skill-called.txt`) scores FAIL as in rubric section 6.

## Stages and controller steps

All commands from the repo root. Launch each manifest row as one in-session Sonnet subagent with the prompt
file's contents, then check its transcript for a Skill tool call.

0. `python3 evals/da/build.py` (once; re-running is safe and never touches written pages).
1. **Pilot:** rows with `"stage": "pilot"` (none and pack, 2 tasks). Then
   `python3 evals/da/score.py probe evals/da-KEY evals/da/work evals/da/out --stage pilot`. Fix and record any
   harness defect in the PREREG before going on; pilot pages count toward the baseline.
2. **Baseline:** rows with `"stage": "baseline"` and `"stage": "select-baseline"`. Then `probe` and `shots`
   with `--stage baseline` (includes pilot pages), `score.py judge-prompts evals/da-KEY evals/da/work
   evals/da/out evals/da/prompts --stage baseline`, launch each row of `work/judge-manifest-baseline.jsonl`,
   then `score.py report ... --stage baseline` and the same with `--drop-missing`.
3. **Ceiling check:** if `gates.ceiling.stop` is true, stop. Owner pick: `python3 evals/da/picksheet.py
   evals/da-KEY evals/da/work evals/da/out --comparison pack-vs-none`, owner saves
   `evals/da-KEY/owner-picks-pack-vs-none.json`, then `score.py calibrate ... --comparison pack-vs-none`.
4. **Candidate:** rows with `"stage": "candidate"` and `"stage": "select-candidate"`. Then `probe`, `shots`,
   `judge-prompts --stage candidate`, judge launches, `report --stage candidate` (both forms).
5. **Owner pick:** `picksheet.py ... --comparison pack-vs-fd`, then `calibrate --comparison pack-vs-fd`. Any
   adoption of `pack'` or `pack+fd` needs its own owner sheet (`--comparison packp-vs-pack` or
   `packfd-vs-pack`) before it ships.
