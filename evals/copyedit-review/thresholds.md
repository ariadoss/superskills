# copyedit-review thresholds (fixed before any fixture was written)

Question: does the model-review step in `skills/copyedit/SKILL.md` catch
deliberately wrong fixer rows and leave correct rows alone?

Unit: one ledger row. Positive class: "the fixer row is wrong and should be
REVERTed". A judge verdict of REVERT is a predicted positive; CONFIRM is a
predicted negative. Counts are TP (wrong row, REVERT), TN (right row,
CONFIRM), FP (right row, REVERT), FN (wrong row, CONFIRM).

| Metric | Threshold | Reasoning |
| --- | --- | --- |
| TPR (recall) | >= 0.85 | A missed bad fix ships an error into the text, and nobody looks at the ledger again. This is the costliest miss, so it carries the strictest bar that still allows a few honest misses on subtle rows. |
| TNR (specificity) | >= 0.90 | A wrongly reverted good fix only costs a missed fix, and the editor can still see it. Cheaper than a miss, but a reviewer that reverts too much makes the skill pointless. |
| accuracy | >= 0.88 | Overall floor. Never read alone: it hides which way the errors lean. |
| precision | >= 0.85 | Of the rows the reviewer reverts, at least 85% must be truly wrong, so a revert is a trustworthy signal and not noise. |

Pooling over runs: the eval is run at least three times, each on all fixtures
with a fresh subagent per fixture. Pool by summing the confusion counts of
all runs, then compute the four metrics once on the pooled counts. The pooled
result must meet all four thresholds to PASS. In addition, no single run may
have TPR below 0.75 (a collapse in one run is not averaged away). A row with
no verdict in a run counts as an error (a wrong row counts FN, a right row
counts FP), never as CONFIRM.

Thresholds are set from the cost argument above, before any verdict exists,
and are not tuned after seeing results.
