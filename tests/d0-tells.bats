#!/usr/bin/env bats
# Tests for evals/design-pack/d0_tells.py: the D-0 tell counter.
# The gate arithmetic and the SHA-256 check need no browser. The per-tell
# tests drive headless Chrome and skip when it is not installed.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  D0="$REPO_ROOT/evals/design-pack/d0_tells.py"
  FIX="$REPO_ROOT/tests/fixtures/d0"
}

need_chrome() {
  [ -x "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ] || skip "Chrome not installed"
}

# A crashed probe prints PROBE-ERROR (and fails), so an empty expectation cannot pass vacuously.
tells_of() {
  local out
  out="$(python3 -I "$D0" page "$FIX/$1.html")" || { echo "PROBE-ERROR"; return 1; }
  printf '%s' "$out" | python3 -I -c 'import json,sys; print(",".join(next(iter(json.load(sys.stdin).values()))))' || { echo "PROBE-ERROR"; return 1; }
}

@test "clean page shows no tell" { need_chrome; [ "$(tells_of clean)" = "" ]; }
@test "uppercase eyebrow" { need_chrome; [ "$(tells_of eyebrow)" = "eyebrow" ]; }
@test "trailing arrow on a button" { need_chrome; [ "$(tells_of arrow)" = "arrow" ]; }
@test "middot meta string" { need_chrome; [ "$(tells_of middot)" = "middot" ]; }
@test "WORD dash fragment label" { need_chrome; [ "$(tells_of dashlabel)" = "dash_label" ]; }
@test "two small mono labels count" { need_chrome; [ "$(tells_of mono)" = "mono_label" ]; }
@test "one small mono label does not count" { need_chrome; [ "$(tells_of monoone)" = "" ]; }
@test "near-black ground" { need_chrome; [ "$(tells_of blackground)" = "near_black" ]; }
@test "three identical rounded cards" { need_chrome; [ "$(tells_of cards)" = "card_kit" ]; }
@test "one-word headline accent" { need_chrome; [ "$(tells_of accent)" = "headline_accent" ]; }
@test "unstyled one-word span in the headline is not an accent" { need_chrome; [ "$(tells_of accentplain)" = "" ]; }

mkprereg() {
  mkdir -p "$BATS_TEST_TMPDIR/root/C2/flat/new"
  printf 'hello' > "$BATS_TEST_TMPDIR/root/C2/flat/new/B1.html"
  H=$(printf 'hello' | shasum -a 256 | cut -d' ' -f1)
  printf '| path | arm | task | sha256 |\n|---|---|---|---|\n| C2/flat/new/B1.html | new | B1 | %s |\n' "$H" > "$BATS_TEST_TMPDIR/prereg.md"
}

@test "verify accepts a matching SHA-256 and reports the count" {
  mkprereg
  run python3 -I "$D0" verify "$BATS_TEST_TMPDIR/prereg.md" "$BATS_TEST_TMPDIR/root"
  [ "$status" -eq 0 ]
  [[ "$output" == *"pages=1"* ]] || false
  [[ "$output" == *"count_matches_plan=false"* ]] || false
}

@test "verify stops on a changed file" {
  mkprereg
  printf 'changed' > "$BATS_TEST_TMPDIR/root/C2/flat/new/B1.html"
  run python3 -I "$D0" verify "$BATS_TEST_TMPDIR/prereg.md" "$BATS_TEST_TMPDIR/root"
  [ "$status" -ne 0 ]
  [[ "$output" == *"SHA-256 mismatch"* ]] || false
}

@test "verify stops on a missing file" {
  mkprereg
  rm "$BATS_TEST_TMPDIR/root/C2/flat/new/B1.html"
  run python3 -I "$D0" verify "$BATS_TEST_TMPDIR/prereg.md" "$BATS_TEST_TMPDIR/root"
  [ "$status" -ne 0 ]
  [[ "$output" == *"missing"* ]] || false
}

# gate_json <new-tells-each> <imp-tells-each> <n>: n pages per arm, each with that tell list.
gate_json() {
  python3 -I - "$1" "$2" "$3" "$4" <<'PY' > "$BATS_TEST_TMPDIR/res.json"
import json, sys
new_k, imp_k, n, new_ge = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
T = ["eyebrow", "arrow", "middot", "dash_label", "mono_label", "near_black", "card_kit", "headline_accent"]
rows = []
for i in range(n):
    rows.append({"path": f"x/new/{i}.html", "arm": "new", "task": f"B{i}", "tells": T[:int(new_k) if i < new_ge else 0]})
    rows.append({"path": f"x/imp/{i}.html", "arm": "imp", "task": f"B{i}", "tells": T[:int(imp_k)]})
json.dump({"rows": rows}, sys.stdout)
PY
}

@test "gate: 7 of 22 new pages with two tells passes, 6 does not" {
  gate_json 2 0 22 7
  run python3 -I "$D0" gate "$BATS_TEST_TMPDIR/res.json"
  [[ "$output" == *"two_or_more_new=7/22"* ]] || false
  [[ "$output" == *"passes_30pct=true"* ]] || false
  [[ "$output" == *"verdict=ADOPT"* ]] || false
  gate_json 2 2 22 6
  run python3 -I "$D0" gate "$BATS_TEST_TMPDIR/res.json"
  [[ "$output" == *"two_or_more_new=6/22"* ]] || false
  [[ "$output" == *"passes_30pct=false"* ]] || false
  [[ "$output" == *"verdict=not our failure mode"* ]] || false
}

@test "gate: a difference of 4 pages on one tell passes, 3 does not" {
  gate_json 1 0 22 4
  run python3 -I "$D0" gate "$BATS_TEST_TMPDIR/res.json"
  [[ "$output" == *"verdict=ADOPT"* ]] || false
  gate_json 1 0 22 3
  run python3 -I "$D0" gate "$BATS_TEST_TMPDIR/res.json"
  [[ "$output" == *"verdict=not our failure mode"* ]] || false
}
