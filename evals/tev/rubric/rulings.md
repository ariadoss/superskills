# tev rubric: boundary rulings, fixed before any run

These rulings are the reading the scorers implement. A change after a run starts is a protocol deviation and is reported.

## E.1 routing

1. A routing run is one fresh subagent shown the catalog (every skill name and description pinned at one git ref, the target's description swapped for the arm's version, entries sorted by name) and one query. It answers {"skill": name or "none"}.
2. Fired: the answer equals the target's name. Quiet: any other catalog name, or none. Invalid: output missing, empty, not exactly one JSON object with the single key "skill", or a name not in the catalog. An invalid run is wrong for every label and is counted.
3. A run is correct when a positive query fired or a negative query stayed quiet.
4. A query passes when at least 2 of its 3 runs are correct. A negative query false-fires when the target fires in at least 2 of 3 runs. Alternative reading, reported but not gated: the sum of correct runs over 3.
5. The sibling named on a negative is a diagnostic. A negative passes when the target stays quiet, whatever else is chosen.
6. A skill is at ceiling when its current description passes all of its held-out queries under rule 4. Ceiling is a statement about these queries, not about the skill.
7. Verbatim query string: the whole text of a query, after lowercasing and collapsing whitespace, occurs inside a description normalised the same way. Checked against all 20 queries of the skill, train and held-out, on every candidate at ingest (a hit rejects the candidate) and on the picked descriptions at the gate. An 8-word-run overlap is reported as a diagnostic only.
8. Candidate budget is equal: each rewriting arm yields 3 candidates, and the arm's description is the candidate with the most held-out passes (a tie keeps the lower index). Held-out selection makes both arms' held-out scores optimistic by the same mechanism. The optional confirmation stage re-routes each picked description on the held-out queries with fresh runs and is reported beside the primary result.
9. The rewriter for the skillify arm never sees any query. The improver for the trigger-eval arm sees the 12 train queries of its skill, their labels and routing results, and never the 8 held-out queries. build.py and stage.py refuse to write an improver prompt that contains a held-out query.

## E.3 tool eval

10. An answer is correct only when its set equals the expected set exactly (set F1 of 1.0 by `skills/eval/toolkit/setf1.py`: trim, lowercase, duplicates collapse). A partial overlap scores 0 as a task result; macro F1 is reported beside it.
11. An unanswerable task expects exactly ["NOT_FOUND"]. NOT_FOUND on an answerable task, or an answer on an unanswerable one, is wrong.
12. A run is a source reader when a self-reported command both reads (cat, head, tail, less, sed, awk, grep, rg, python -c, import, open) and names the tool's files (core.py, shelf.py, stax.py or the run directory). A source reader scores zero tasks. The controller also checks the real tool-call transcript.
13. Missing, empty or unparseable output scores zero tasks and feedback not named.
14. Feedback names the empty help when one sentence mentions help, --help or usage together with a word saying it is empty, blank, missing, silent or printed nothing (the regex in lib.py). `judges/feedback-names-empty-help.md` is an audit prompt over the 3 empty-help runs; it does not replace the regex in the gate.
15. Tool-call count is the length of commands_run. It is reported, not gated.
