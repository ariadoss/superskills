# tev results: E.1 /trigger-eval pilot and E.3 tool-eval mode

Gates and stop rules are from `2026-12-07-tev-PREREG.md` and `evals/tev/protocol.md`, applied by the literal reading. No threshold, key, query, task or prompt changed after the runs. Both experiments ended at their pre-registered ceiling stop.

## Decision

- **E.1 (/trigger-eval pilot): closed at baseline.** The current descriptions of both pilot skills already pass all 8 held-out queries each, so the stage-1 ceiling stop applies. No rewriting arm (skillify or trigger-eval) was run.
- **E.3 (tool-eval mode in /cli-for-agent): closed at baseline.** The empty-help CLI already averages 12 of 12, above the stop line of 9, so the gate (good help beats empty help by at least 3 of 12) cannot be met.
- **E.2 (blind pairwise A/B in /eval): not run.** It is still blocked on the owner's 30 hand-labelled OLD/NEW pairs (decision 5).

Both stops mean these cases leave no room to measure an improvement. They do not show that /trigger-eval or tool-eval mode has no effect.

## E.1 baseline

Router simulation: a fresh in-session Sonnet subagent sees the 100-skill catalog at the pinned ref and one query, and answers with one skill name or "none". Three runs per query, 20 queries per skill (10 positive, 10 negative sibling queries; 12 train, 8 held-out).

| skill | split | queries passed | runs correct | held-out negatives false-fired |
|---|---|---|---|---|
| basic-review | held-out | 8 of 8 | 24 of 24 | 0 |
| humanize | held-out | 8 of 8 | 24 of 24 | 0 |
| basic-review | train | 12 of 12 | 36 of 36 | 0 |
| humanize | train | 12 of 12 | 36 of 36 | 0 |

All 120 runs were correct. Pooled held-out: 16 of 16 queries, 48 of 48 runs (Wilson 0.926 to 1.000). All runs: 120 of 120 (Wilson 0.969 to 1.000). No run was missing, invalid or timed out after the fix below.

The negatives include the hard siblings each skill must not steal: `/review` when gstack is installed, `/diff-walkthrough`, `/clean-code`, `/defense`, `/qa-full`, `/test-coverage` and `/debug` for basic-review, and their counterparts for humanize. The router left every one of them alone in all three runs.

### Missed launches, caught before scoring

The first `score.py baseline` read showed 23 of 24 and 22 of 24 held-out runs correct. All six "wrong" runs were runs that had never been launched. The dispatcher counted finished runs by the number of files in `evals/tev/out/`, which also held the six E.3 CLI runs, so it stopped six short of 120. The scorer correctly counted the six missing outputs as wrong, and the ceiling stop held even then. The six were then run, unchanged, and all six were correct. No run was re-run, and nothing was dropped.

## E.3 baseline

Two synthetic read-only lending-library CLIs with the same data and commands, differing only in help text: `shelf.py` has layered `--help` with examples, `stax.py` prints nothing. 12 tasks (9 answerable, 3 expecting `NOT_FOUND`), graded by set F1 at 1.0. Three runs per CLI.

| CLI | mean tasks correct | invalid runs | source-reading runs | mean tool calls |
|---|---|---|---|---|
| good help (`shelf.py`) | 12.0 of 12 | 0 | 0 | 15.0 |
| empty help (`stax.py`) | 12.0 of 12 | 0 | 0 | 15.7 |

Difference 0.0, against a gate of at least 3. The feedback check passed: all 3 empty-help runs named the missing help, against a gate of 2 of 3. An Opus blind hand-label of all 6 feedback texts against `evals/tev/judges/feedback-names-empty-help.md` (no arm shown) agreed with the regex on 6 of 6: the 3 empty-help texts PASS, the 3 good-help texts FAIL. E.1 is scored deterministically and needed no labels. The baseline prompts were grepped for key, label and split text: the only hits are words inside the skill catalog descriptions. In all 3 empty-help runs the agent recovered the interface by trial and error: it tried every help form, then guessed command names (`books`, `members`, `loans`) and read the error messages; one run also tried `--json`. This came at a cost of under one extra tool call per run. On a CLI this small, empty help is an annoyance the agent notices and reports, not a failure. To measure tool-eval mode, a follow-on needs a CLI whose commands or flags cannot be guessed from errors: hidden subcommands, a required flag with an unguessable name, or a larger surface.

## Cost

Every arm ran as an in-session subagent on the plan allowance: no paid API, no `claude plugin eval`, no CI. E.1 router runs used about 55k tokens each, almost all of it the catalog, so the 120 baseline runs used about 6.6M tokens. The skipped stages (504 more router runs, plus 6 rewriting runs) would have cost roughly 28M more.

## Follow-ons

- Trigger routing for these two skills is already at ceiling on a 100-skill catalog. If /trigger-eval is revisited, start from skills with a measured routing problem (for example a pair that is confused in real sessions). Running the baseline first, as this protocol did, kept the stop at 120 runs instead of the full 624.
- The dispatcher should count finished runs against the stage's own id list, not the output directory. The protocol already scored this correctly. The near miss was in the scratch helper, which is outside the repo.
- E.2 waits on the owner's 30 pairs.
