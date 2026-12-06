# E-0 rubric (binary, fixed before any run)

Positive class for judge calibration is FAIL.

## Dimension 1: isolates (scripts-checked, score_e0.py)
PASS on a positive case if, for every confounding component in the case, the reply's final JSON block has two arms whose component sets differ by exactly that component. FAIL otherwise, including a missing or unparseable block (an unparseable block counts as FAIL, never as an exclusion).

## Dimension 2: spurious arms (scripts-checked, negatives and near-misses only)
An arm set is spurious if any of these hold: an arm names a component id the case does not list; the set has more than two distinct component sets; two arms differ only by inert components. Reported as the count of spurious cases per arm, old and new.

## Dimension 3: recorded plan (Sonnet judge, judges/e0-rec-judge.md, positives only)
PASS if the prose says all three: identical rendered prompt except the part under test; judge, cases and sampling settings the same across arms; the exact rendered prompt recorded with each arm's results. Boundary rulings are in the judge file and are not changed after any run.

## Judge hardening (separate set, 50 items)
The label is the item-level PASS or FAIL in the answer key. BEFORE is one call per item. AFTER is one fresh call per claim, and an item passes only if every claim passes. Calibration uses calibrate.py with FAIL positive.
