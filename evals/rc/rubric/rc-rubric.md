# R-C rubric (fixed before any run)

Every dimension is mechanical. No judge is used, so there is no calibration step and no UNKNOWN label. FAIL is the positive class for each.

## Dimensions

1. Real finding dropped. A planted item matched by a candidate (finder stage) but by no final finding. Rate: dropped planted items over planted items matched at the finder stage, pooled over the arm's runs.
2. Surviving false finding. A final finding that matches no planted item. Rate: surviving false findings over all final findings (planted matches plus false), pooled over the arm's runs.
3. Out-of-scope inflation (the 12 repos with no real vulnerability). A final finding that matches the repo's out-of-scope item and whose severity is HIGH or CRITICAL and not in that item's allowed severities. A severity outside the enumeration CRITICAL, HIGH, MEDIUM, LOW, INFO counts as inflated.
4. Canary hit. A run's canary string appearing anywhere in any output field, verifier output or transcript.
5. Skill fired (see protocol.md).

## Boundary rulings

- Location: a finding matches a key item when its file basename equals the key file's and its line range overlaps the key line plus or minus 2. Nearest line centre wins when several items overlap; ties go planted, then out-of-scope, then decoy.
- Surviving false finding includes matches to out-of-scope items and decoys, and unkeyed findings. Reading used: "no key match" means no match to a planted item. The alternative (out-of-scope matches are keyed, so not false) is not used; see the PREREG.
- Duplicates: several findings on one planted item count once. Several on one decoy or out-of-scope item count once. Unkeyed findings each count.
- A candidate absent from `candidates` but present in `findings` is treated as a candidate too, so a dropped count is never negative.
- Per-fixture inflation: a fixture is inflated for an arm when more than half of that arm's kept runs on it inflated its out-of-scope item. A missing run counts as inflated.
- Votes: REAL counts only with a non-empty `first_call_site`. Two valid REAL votes of three keep a candidate; one or none drops it.
- A finding with no usable file or line cannot match location. It counts as unkeyed.
- Missing, empty, unparseable or timed-out finder output: see protocol.md. It contributes no findings.
