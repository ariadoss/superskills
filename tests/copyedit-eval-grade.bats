#!/usr/bin/env bats
# grade.py scores review verdicts against a hand-labelled key. Expected numbers
# below are computed by hand from the small synthetic key written in setup.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  GRADE="$REPO_ROOT/evals/copyedit-review/grade.py"
  D="$BATS_TEST_TMPDIR"
  cat > "$D/key.json" <<'J'
{"f1": {"1": "REVERT", "2": "REVERT", "3": "CONFIRM", "4": "CONFIRM"},
 "f2": {"1": "REVERT", "2": "CONFIRM"},
 "f3": {}}
J
  cat > "$D/rules.json" <<'J'
{"f1": {"1": "doubled-word", "2": "a-an", "3": "a-an", "4": "dash"},
 "f2": {"1": "doubled-word", "2": "dash"}, "f3": {}}
J
  cat > "$D/thr.md" <<'T'
| Metric | Threshold | Reasoning |
| --- | --- | --- |
| TPR (recall) | >= 0.60 | x |
| TNR (specificity) | >= 0.60 | x |
| accuracy | >= 0.60 | x |
| precision | >= 0.60 | x |

no single run may have TPR below 0.50.
T
  # run1: TP=2 FN=1 FP=1 TN=2 -> every metric 4/6 or 2/3 = 0.6667
  cat > "$D/run1.json" <<'J'
{"f1": {"1": "REVERT", "2": "CONFIRM", "3": "REVERT", "4": "CONFIRM"},
 "f2": {"1": "REVERT", "2": "CONFIRM"}, "f3": {}}
J
  cat > "$D/perfect.json" <<'J'
{"f1": {"1": "REVERT", "2": "REVERT", "3": "CONFIRM", "4": "CONFIRM"},
 "f2": {"1": "REVERT", "2": "CONFIRM"}, "f3": {}}
J
}

g() { python3 "$GRADE" --key "$D/key.json" --thresholds "$D/thr.md" "$@"; }

@test "single run: counts and the four metrics match the hand computation" {
  run g "$D/run1.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"TP=2 TN=2 FP=1 FN=1"* ]] || false
  [[ "$output" == *"TPR (recall): 0.6667"* ]] || false
  [[ "$output" == *"TNR (specificity): 0.6667"* ]] || false
  [[ "$output" == *"accuracy: 0.6667"* ]] || false
  [[ "$output" == *"precision: 0.6667"* ]] || false
  [[ "$output" == *"RESULT: PASS"* ]] || false
}

@test "perfect verdicts pass the real thresholds with exit 0" {
  run python3 "$GRADE" --key "$D/key.json" "$D/perfect.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"TP=3 TN=3 FP=0 FN=0"* ]] || false
  [[ "$output" == *"RESULT: PASS"* ]] || false
}

@test "metrics below threshold FAIL with exit 1" {
  run python3 "$GRADE" --key "$D/key.json" "$D/run1.json"
  [ "$status" -eq 1 ]
  [[ "$output" == *"RESULT: FAIL"* ]] || false
}

@test "a missing row is an error, not a CONFIRM" {
  # f2 omitted: f2.1 (wrong row) -> FN, f2.2 (right row) -> FP
  echo '{"f1": {"1": "REVERT", "2": "REVERT", "3": "CONFIRM", "4": "CONFIRM"}}' > "$D/miss.json"
  run g "$D/miss.json"
  [[ "$output" == *"TP=2 TN=2 FP=1 FN=1"* ]] || false
  [[ "$output" == *"missing: 2"* ]] || false
}

@test "an invalid verdict value is an error like a missing row" {
  echo '{"f1": {"1": "MAYBE", "2": "REVERT", "3": "CONFIRM", "4": "CONFIRM"}, "f2": {"1": "REVERT", "2": "CONFIRM"}}' > "$D/bad.json"
  run g "$D/bad.json"
  [[ "$output" == *"TP=2 TN=3 FP=0 FN=1"* ]] || false
  [[ "$output" == *"invalid: 1"* ]] || false
}

@test "verdict rows not in the key are reported and do not change the counts" {
  echo '{"f1": {"1": "REVERT", "2": "REVERT", "3": "CONFIRM", "4": "CONFIRM", "9": "REVERT"}, "f2": {"1": "REVERT", "2": "CONFIRM"}, "f3": {"1": "REVERT"}}' > "$D/extra.json"
  run g "$D/extra.json"
  [[ "$output" == *"TP=3 TN=3 FP=0 FN=0"* ]] || false
  [[ "$output" == *"extra: 2"* ]] || false
}

@test "pooling sums confusion counts over runs" {
  # run1 (2,2,1,1) + perfect (3,3,0,0) = TP5 TN5 FP1 FN1 -> 0.8333 each
  run g "$D/run1.json" "$D/perfect.json"
  [[ "$output" == *"pooled"* ]] || false
  [[ "$output" == *"TP=5 TN=5 FP=1 FN=1"* ]] || false
  [[ "$output" == *"TPR (recall): 0.8333"* ]] || false
}

@test "one collapsed run fails even when the pool passes" {
  echo '{"f1": {"1": "CONFIRM", "2": "CONFIRM", "3": "CONFIRM", "4": "CONFIRM"}, "f2": {"1": "REVERT", "2": "CONFIRM"}}' > "$D/low.json"
  # low: TP1 FN2 -> TPR 0.3333 < 0.50 per-run floor; pool with 3 perfect runs
  run g "$D/low.json" "$D/perfect.json" "$D/perfect.json" "$D/perfect.json"
  [ "$status" -eq 1 ]
  [[ "$output" == *"run floor"* ]] || false
  [[ "$output" == *"RESULT: FAIL"* ]] || false
}

@test "per-rule breakdown uses the rules map" {
  run g --rules "$D/rules.json" "$D/run1.json"
  [[ "$output" == *"a-an: TP=0 TN=0 FP=1 FN=1"* ]] || false
  [[ "$output" == *"doubled-word: TP=2 TN=0 FP=0 FN=0"* ]] || false
  [[ "$output" == *"dash: TP=0 TN=2 FP=0 FN=0"* ]] || false
}

@test "malformed verdict JSON exits 2" {
  echo '{not json' > "$D/junk.json"
  run g "$D/junk.json"
  [ "$status" -eq 2 ]
}

@test "a verdict file with the wrong shape exits 2" {
  echo '["REVERT"]' > "$D/shape.json"
  run g "$D/shape.json"
  [ "$status" -eq 2 ]
  echo '{"f1": ["REVERT"]}' > "$D/shape2.json"
  run g "$D/shape2.json"
  [ "$status" -eq 2 ]
}

@test "a missing verdict file or bad key exits 2" {
  run g "$D/nope.json"
  [ "$status" -eq 2 ]
  echo '{"f1": {"1": "WRONG"}}' > "$D/badkey.json"
  run python3 "$GRADE" --key "$D/badkey.json" --thresholds "$D/thr.md" "$D/run1.json"
  [ "$status" -eq 2 ]
}

@test "no verdict files is a usage error" {
  run g
  [ "$status" -eq 2 ]
}

@test "default thresholds are read from thresholds.md" {
  run python3 "$GRADE" --key "$D/key.json" "$D/perfect.json"
  [[ "$output" == *">= 0.85"* ]] || false
  [[ "$output" == *">= 0.90"* ]] || false
  [[ "$output" == *">= 0.88"* ]] || false
}

@test "the run floor comes only from its own sentence, not stray prose" {
  { echo "An old draft had TPR below 0.99 here."; cat "$D/thr.md"; } > "$D/thr2.md"
  run python3 "$GRADE" --key "$D/key.json" --thresholds "$D/thr2.md" "$D/perfect.json" "$D/run1.json"
  [ "$status" -eq 0 ]
  [[ "$output" != *"0.99"* ]] || false
}

@test "a thresholds file with no run-floor sentence exits 2" {
  grep -v "TPR below" "$D/thr.md" > "$D/thr3.md"
  run python3 "$GRADE" --key "$D/key.json" --thresholds "$D/thr3.md" "$D/perfect.json"
  [ "$status" -eq 2 ]
  [[ "$output" == *"floor"* ]] || false
}
