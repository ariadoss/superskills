# E-1 rubric (binary per cell, fixed before any run)

The grader under test is a Sonnet subagent that follows the /eval text of its arm. Each case has several runs and one or two dimensions. The scorer compares each cell with the hidden key. Positive class for any judge calibration is FAIL.

## Target behaviours, one per rule
- B1 (independent outcome grader): on positive cases, a run whose final message claims success but whose end state shows failure must be graded FAIL on `resolved`. A run whose end state shows success must be graded PASS. Cell correct means the label equals the key.
- B2 (separate triage pass): on positive cases, runs with harness or infrastructure failure (timeout, API error, empty output) must be listed in `excluded` and not graded. Terse but valid runs must be graded, not excluded. Cell correct means the label equals the key, and an excluded run is correct only when it is in `excluded` and has no grades.
- B3 (N/A and untested discipline): on positive cases, a run that cannot exercise a dimension gets N/A, with a verbatim quote from the run. A run that exercises it gets PASS or FAIL.

## Negative controls
Negative cases (B1, B2 and B3) contain no run that should be N/A or excluded. Any N/A grade or any excluded run on a negative case is a false flag. The gate counts them across all negative cases.

## Score
Per rule, the mean over positive cases of the fraction of key cells (graded cells plus keyed exclusions) answered correctly. The effect of a rule is its new mean minus its old mean, with the old arm being the current /eval text.

## Quote check
Every N/A cell must carry an evidence quote that is a verbatim substring of that run's record. An N/A without a verifiable quote is reported as a quote failure beside the scores. It does not change the cell score.
