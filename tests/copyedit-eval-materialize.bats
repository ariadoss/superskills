#!/usr/bin/env bats
# materialize.py builds self-contained prompts from the real fixer's output and
# refuses to run when the answer key no longer matches the real ledgers.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  EVAL="$REPO_ROOT/evals/copyedit-review"
  OUT="$BATS_TEST_TMPDIR/out"
}

@test "materialize writes one prompt per fixture and prints the paths" {
  run python3 "$EVAL/materialize.py" "$OUT"
  [ "$status" -eq 0 ]
  n_fix="$(ls "$EVAL"/fixtures/*.md | wc -l | tr -d ' ')"
  n_out="$(printf '%s\n' "$output" | wc -l | tr -d ' ')"
  [ "$n_fix" -eq "$n_out" ]
  [ -f "$OUT/prompts/fx01.md" ]
  [ -f "$OUT/rules.json" ]
}

@test "a prompt inlines the original text, the corrected text and the real ledger" {
  python3 "$EVAL/materialize.py" "$OUT" >/dev/null
  run grep -c 'The the harbor lights came on at dusk.' "$OUT/prompts/fx01.md"
  [ "$output" -eq 1 ]
  run grep -c '^The harbor lights came on at dusk.' "$OUT/prompts/fx01.md"
  [ "$output" -eq 1 ]
  run grep -c '| doubled-word | 1 | "The the" | "The" |' "$OUT/prompts/fx01.md"
  [ "$output" -eq 1 ]
}

@test "no placeholder is left unfilled in any prompt" {
  python3 "$EVAL/materialize.py" "$OUT" >/dev/null
  run grep -l '{{' "$OUT"/prompts/*.md
  [ "$status" -eq 1 ]
}

@test "the prompt points at SKILL.md and names the fixture in the output contract" {
  python3 "$EVAL/materialize.py" "$OUT" >/dev/null
  run grep -c "$REPO_ROOT/skills/copyedit/SKILL.md" "$OUT/prompts/fx02.md"
  [ "$output" -eq 1 ]
  run grep -c '^{"fx02": {"1"' "$OUT/prompts/fx02.md"
  [ "$output" -eq 1 ]
}

@test "the real ledgers have exactly the rows the answer key labels" {
  python3 "$EVAL/materialize.py" "$OUT" >/dev/null
  run python3 - "$EVAL/answer-key.json" "$OUT/rules.json" <<'PY'
import json, sys
key, rules = (json.load(open(p)) for p in sys.argv[1:3])
assert key.keys() == rules.keys(), "fixture ids differ"
for fid in key:
    assert key[fid].keys() == rules[fid].keys(), fid
PY
  [ "$status" -eq 0 ]
}

@test "the key is balanced: both classes present and near 45 percent REVERT" {
  run python3 - "$EVAL/answer-key.json" <<'PY'
import json, sys
k = json.load(open(sys.argv[1]))
labels = [v for rows in k.values() for v in rows.values()]
share = labels.count("REVERT") / len(labels)
assert 40 <= len(labels) <= 70, len(labels)
assert 0.40 <= share <= 0.50, share
assert sum(1 for rows in k.values() if not rows) >= 2, "need negative controls"
PY
  [ "$status" -eq 0 ]
}

@test "a stale key stops materialize" {
  mkdir -p "$BATS_TEST_TMPDIR/fx"
  printf 'The the end.\n' > "$BATS_TEST_TMPDIR/fx/a1.md"
  echo '{"a1": {}}' > "$BATS_TEST_TMPDIR/key.json"
  run python3 - "$EVAL" "$BATS_TEST_TMPDIR" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import materialize
from pathlib import Path
try:
    materialize.build(Path(sys.argv[2]) / "o", Path(sys.argv[2]) / "fx", Path(sys.argv[2]) / "key.json")
except SystemExit as e:
    print("STOP", e)
    sys.exit(0)
sys.exit(1)
PY
  [ "$status" -eq 0 ]
  [[ "$output" == *"key is stale"* ]] || false
}

@test "a perfect set of verdicts built from the key grades PASS on the real thresholds" {
  python3 "$EVAL/materialize.py" "$OUT" >/dev/null
  cp "$EVAL/answer-key.json" "$OUT/perfect.json"
  run python3 "$EVAL/grade.py" --rules "$OUT/rules.json" "$OUT/perfect.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"RESULT: PASS"* ]] || false
}
