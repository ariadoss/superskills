# D-C run protocol

Fixed before any run. The controller, not an arm agent, executes this file. Rubric: `rubric/dc-rubric.md`. Pre-registration: `evals/reports/2026-12-07-dc-PREREG.md`.

## What a builder sees

A builder is an in-session Sonnet subagent given one prompt file, `prompts/<run-id>.md`, and nothing else. The prompt holds the arm's skill text, the page brief, the five panel controls (key, label, element, values, default, probe property), the harness contract, the run folder `work/runs/<run-id>/`, and the output file. It never names the arm, the experiment, the key directory, the other arm or which values will be changed. The Skill tool is forbidden; a transcript that called it is dropped as not fired.

Arms (8 tasks each, one run per task):
- `current`: `arms/design-prototype.current.md`, the pinned `git show HEAD:design-skills/design-prototype/SKILL.md`.
- `candidate`: the same file with only the step 5 line replaced by `wording/step5-playground.md`.

The task text asks for a tweak panel (step 5 is "only if asked or useful") and says the settings will be passed to a developer. It states the harness contract (control elements, probes, defaults, where any hand-off text lives (`#tweak-instruction`), fresh profile, no network) identically in both arms. It does not say what the hand-off text should contain: naming only changed values is the behaviour under test (see the PREREG on why this rule is outcome, not contract).

## Builder output

`work/runs/<run-id>/page.html` and `out/<run-id>.json` with `skill_applied`, `evidence`, `page`, `panel`. The run to arm and task map lives only in `evals/dc-KEY/runmap.json`; the changed values only in `evals/dc-KEY/changes.json` and `keys.json`.

## Capture (scripted, deterministic)

`score.py capture` runs `capture.py` twice per builder page in headless Chrome (`--headless=new`, fresh `--user-data-dir` per load, `--virtual-time-budget`, `--dump-dom`). It loads an instrumented copy of the page: a CSP meta that blocks every network request, a style that turns transitions and animations off, a shim that runs `requestAnimationFrame` as 16ms timers (headless Chrome under virtual time ticks no frames), and a driver that after `load` + 50ms sets each keyed control with the native value setter, fires `input` and `change`, waits 400ms (virtual) and two animation frames, then records the controls, the `#tweak-instruction` value or text, and the computed value of every probe pair. Load 1 sets nothing (defaults); load 2 sets the hidden key's values (target). The page on disk is never modified.

## Reproducer

`score.py repro-prompts` writes one prompt per run whose target capture has a non-empty instruction: an opaque id `p...`, a copy of the builder's unmodified page in `work/repro/<pid>/page.html`, and the instruction text verbatim. The reproducer is a fresh in-session Sonnet subagent with no skill text; it edits the copy in place and writes `out/<pid>.json`. It sees neither the key, the target values nor the builder's run id. `score.py capture-repro` captures each edited page fresh with no settings. A run with no instruction gets no reproducer and scores reproduces FAIL.

## Missing, invalid, timed out, not fired

Missing, empty or unparseable output, a missing page or a capture error scores FAIL on every dimension. A run still going after 30 minutes is timed out and treated the same. Nothing is re-run. A run that did not fire (`skill_applied` not true, empty evidence, or Skill tool called) scores FAIL in the primary count and is removed in the sensitivity count. `score.py report --drop-missing` repeats the gate with missing and not-fired runs removed, scaled to 8, and both results are reported with the counts per arm.

## Stages

1. Pilot: `current` on payroll-landing and cli-docs (2 builders, 2 reproducers). Checks the capture and reproducer steps on real arm output. If a harness defect shows (a contract item no builder could meet, a capture timing miss), fix the harness, record it in the PREREG with the reason, and rerun the pilot before going on. Pilot runs count toward the baseline.
2. Baseline: `current` on the other 6 tasks. Score with `--arms current`. If `current` passes on 7 or more of 8, stop: ceiling, no headroom in these cases, the candidate is not run.
3. Candidate: `candidate` on all 8, then its reproducers, then the full report.
4. References: none built. The spec names no reference arm; the upstream `playground` text is kept for provenance only.

Launch count: 16 builders plus up to 16 reproducers, about double the spec's "~8 launches" because each arm needs a reproducer per run. In-session subagents on plan quota only.

## Commands

```
python3 evals/dc/build.py
python3 evals/dc/score.py capture        evals/dc-KEY evals/dc/work evals/dc/out evals/dc-KEY/capture --arms current
python3 evals/dc/score.py repro-prompts  evals/dc-KEY evals/dc/work evals/dc/out evals/dc-KEY/capture evals/dc/prompts/repro
python3 evals/dc/score.py capture-repro  evals/dc-KEY evals/dc/work evals/dc/out evals/dc-KEY/capture
python3 evals/dc/score.py report         evals/dc-KEY evals/dc/work evals/dc/out evals/dc-KEY/capture --arms current
python3 evals/dc/score.py report         evals/dc-KEY evals/dc/work evals/dc/out evals/dc-KEY/capture --drop-missing
```

`repro-prompts` rewrites the prompt list each time but never overwrites an existing `work/repro/<pid>/` copy; the controller launches only ids it has not launched before (`work/repro-manifest.jsonl`). Run ids whose builder transcript called the Skill tool go one per line in `work/skill-called.txt`; `report` scores them not fired.

## Reporting

Per arm: pass count of 8 with a Wilson interval; counts for fired, contract, wired, names, reproduces; missing and not-fired counts; label mentions of unchanged controls (reported, not gated). Comparison: a Newcombe interval on candidate minus current. The gate reads on the point count; a pass whose interval spans 7/8 is reported as within noise.
