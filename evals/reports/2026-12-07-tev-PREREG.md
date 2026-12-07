# tev pre-registration (E.1 /trigger-eval pilot, E.3 tool-eval mode)

Written before any run. Spec: `docs/superpowers/plans/2026-12-05-plan-4-eval-tooling-and-browser.md`, section E. Method: `evals/METHODOLOGY.md` and the research note `evals/reports/2026-12-07-eval-method-research.md`. No gate threshold below differs from the spec.

## Not built here

E.2 (blind pairwise A/B in /eval) is not built. It is blocked on the owner's decision 5: 30 hand-labelled OLD/NEW pairs, 6 of them identical negative controls. Its gate is not restated here as a test target. E.4 (toolkit code) is a separate build; this kit only reads `skills/eval/toolkit/setf1.py` and shares the Wilson and Newcombe code of `evals/ra-rb/lib.py`.

## E.1 /trigger-eval pilot

### Design

Two real skills from this repo, each with confusable siblings in the catalog:

- `basic-review`. Siblings: gstack `review` (the first choice that basic-review defers to), `clean-code`, `diff-walkthrough`, `defense`, `qa-full`, `test-coverage`, `debug`. The skill fires only when the first-choice reviewer is unavailable or a basic review is asked for by name, so "review my diff" must go elsewhere.
- `humanize`. Siblings: `content-writer`, `article`, `document-release`, `kb-advisor`. It must fire on "make this existing prose sound human" and stay quiet on "write", "fetch" and "fix stale docs". A `copyedit` skill exists only in this repo's worktrees, not at the pinned ref, so it is not a sibling; that is why humanize is paired with content-writer and article, not copyedit.

Per skill, 20 queries: 10 positives and 10 near-miss negatives (a sibling should win), cells {direct, symptom, ambiguous} x {terse, detailed}. Terse is at most 14 words, detailed at least 28. The 60/40 split is written per query in `evals/tev/queries.py`: 12 train and 8 held-out per skill, the held-out part holding 4 positives and 4 negatives. Six skills at 8 held-out each give the 48 pooled held-out queries of the gate. The pilot has 16.

Router simulation: a fresh in-session subagent sees a catalog of every skill under `skills/` and `vendor/gstack/` at git ref a332cff2e1 (100 skills, sorted by name), the target's description replaced by the arm's version, and one query. It answers `{"skill": name or "none"}`. Scoring is deterministic: fires on positives, false-fires on negatives. Three routing runs per query.

Arms: `current` (the pinned description); `sk` (a rewriting agent given `evals/tev/arms/skillify.pinned.md`, a read-only snapshot, told to follow only its description guidance; it sees no queries); `te` (a blinded improver that sees only the train queries, their labels and routing results, in two rounds, and never held-out text). Each rewriting arm yields 3 candidates and the held-out pass count picks one; a tie keeps the lower index.

### Gate (verbatim from the spec)

**Gate:** across 48 pooled held-out queries, /trigger-eval descriptions pass ≥ 6 more than /skillify-guided ones; no skill loses more than 1 query against the current description; negatives false-fire no more than now; zero verbatim query strings in the new descriptions; a skill already at ceiling must not drop.

### Readings of the gate for the two-skill pilot

1. Scaled denominator. The pilot has 16 pooled held-out queries, not 48. The pooled clause scales to 6 x 16 / 48 = 2: trigger-eval must pass at least 2 more held-out queries than skillify. Every per-skill clause is unscaled: a skill loses at most 1 held-out query against its current description, and a skill at ceiling does not drop at all. The negatives clause compares counts and needs no scaling. At full scale the margin is 6 of 48.
2. "Pass" counts queries, not runs: a query passes when at least 2 of its 3 runs are correct (positive fired, negative quiet; invalid is wrong). Alternative reading: sum of correct runs over 3. The scorer reports run-level counts beside the query-level ones.
3. "Negatives false-fire no more than now" is pooled over the pilot skills, query-level: the count of held-out negatives on which the target fires in at least 2 of 3 runs, trigger-eval at most current. Alternative: per skill. Per-skill counts are in the report.
4. "New descriptions" in the verbatim clause means the trigger-eval descriptions. A verbatim query string is a whole query, normalised, inside the description; checked against all 20 queries of the skill. The skillify arm is checked and reported, not gated. An 8-word overlap is a diagnostic.
5. "Ceiling": the current description passes all 8 held-out queries of the skill. "Must not drop": the trigger-eval description also passes all 8.
6. The held-out queries both choose the description and score it, so both arms' scores are optimistic by the same mechanism and the two arms get the same candidate budget (3). A confirmation stage re-routes the picks with fresh runs and is reported beside the result.

### Pilot stop rule

- Ceiling stop: if the current description of every pilot skill passes all of its held-out queries, stop after the baseline. This means no headroom in these cases, not no effect.
- No-gap stop: if trigger-eval passes fewer than 1 more pooled held-out query than skillify (difference of 0 or less), stop; the pilot shows no gap. Otherwise the pilot supports building the remaining four skills. With 16 queries and 3 runs the pilot is inside noise for small differences; it can end an experiment early, it cannot pass the release gate.

## E.3 Tool-eval mode in /cli-for-agent

### Design

Two synthetic read-only lending-library CLIs under `evals/tev/cli/`, the same data and commands (`books`, `book`, `members`, `member`, `loans`, `--json`, filters), differing only in help text: `shelf.py` has layered `--help` with examples, `stax.py` prints nothing for help. Errors are identical in both (one short line, no usage hint) so help text is the only difference. 12 tasks: 9 answerable with exact set answers, 3 unanswerable (a field the tool does not track twice, one nonexistent member) that expect exactly `["NOT_FOUND"]`. Grader: set F1 by `skills/eval/toolkit/setf1.py`; a task counts as correct only at F1 of 1.0. 3 runs per CLI. The arm agent may run the CLI through Bash and may not read its source; every run also writes feedback and `commands_run`.

### Gate (verbatim from the spec)

**Gate:** good-help CLI beats empty-help CLI by ≥ 3/12 and agent feedback names the empty help in ≥ 2/3 runs.

### Readings

1. "Beats by ≥ 3/12": mean tasks correct per run (out of 12) for the good-help CLI minus the same for the empty-help CLI is at least 3, unrounded. Equivalent: pooled correct over the 3 runs differs by at least 9 of 36. Alternative: per-task majority over runs.
2. "Names the empty help in ≥ 2/3 runs" applies to the 3 empty-help runs. The check is the regex in `evals/tev/lib.py`; `judges/feedback-names-empty-help.md` is an audit of the same 3 texts. A source-reading run does not count toward it.
3. A run that reads the tool's files scores zero tasks and is counted; missing or unparseable output scores zero tasks. Drop-missing and ignore-violation means are reported beside the gate.
4. Ceiling: if the empty-help CLI already averages more than 9 of 12, the gate cannot be met; the run stops and says no headroom in these tasks.
5. Tool-call counts are reported, not gated.

## Method

Wilson per arm and Newcombe on differences (reported, conservative because the queries are paired); missing, invalid or timed-out output scores FAIL with a drop-missing sensitivity check; sealed key outside the arm-visible tree (`evals/tev-KEY/`); opaque run ids; every rule the scorer enforces is also in the arm prompt; code graders for everything mechanical (routing, set F1, verbatim strings); the one judge prompt carries an UNKNOWN option and is an audit only. A ceiling stop means no headroom in these cases, not no effect.

## Frozen inputs (sha256)

- `evals/tev/queries.py` (dataset, with split and labels) f3e3c2a921a227bc545924201988eeb3a9c6cd3795ea69f185ca15ba6aaec7d1
- `evals/tev/catalog/catalog.json` 2d9fb00b6f06368b8134b683f1cfa4e2adba54ded1d3946e17f8fab94ea87154
- `evals/tev/arms/skillify.pinned.md` f06da3e8e523284f5f8815e8a1d93ddf22e5beb8b13e01ac8458569c62f874e7
- `evals/tev/templates/router.md` a6170dac837de2575f4e356945e89681f78edf3e326e47cad8c80c4d87106548
- `evals/tev/templates/rewrite-skillify.md` 745d03a43c12c53e11ab9bd2c7553ba15586c85ce3eb7d9101f08d01140b733a
- `evals/tev/templates/rewrite-te-a.md` 614b7bc338245905ab53dc634808601aa89e50145649857b6161f16b2c2d356b
- `evals/tev/templates/rewrite-te-b.md` 138002c585dfad75389d358f805b0280a978c05385fc6e1bbd27a23e2b4f3f19
- `evals/tev/rubric/rulings.md` (rubric) 4eadac3bd66e6c4797db76517c2a9ea3c93da7c58eddcb0bd7981c8b2ac38c52
- `evals/tev/judges/feedback-names-empty-help.md` 54c231d27d47d4a1579be773f742301338668ce3d8872bbe26f36a9819322a15
- `evals/tev/cli/core.py` b814ccecfca74d0e1837329e8eb1ab746cc0003863e21bd87fd4eeeaf3ebd45c
- `evals/tev/cli/shelf.py` f39b398f7dcbae0f111bb3794d70e0ee05e5c5a5771580086f395e07494d974b
- `evals/tev/cli/stax.py` d379abb0fdbcc72b8ee482c9414c1158185d0bdae805a1b81aaa581ac9307601
- `evals/tev/cli_tasks.py` ff69c10295a08431df2b8d1b9475f0cc46d7fb59e0d64aad0a01cf723ebc7059
