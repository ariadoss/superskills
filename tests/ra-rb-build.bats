#!/usr/bin/env bats
# Build kit for the R-A / R-B experiments: determinism, sealing, key placement, gate texts.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  B="$ROOT/evals/ra-rb/build.py"
  T="$BATS_TEST_TMPDIR"
}

build() { python3 "$B" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

@test "build is deterministic: keys, runmap, manifest and fixture trees match" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  for d in "$T"/a/w/fixtures/*/; do
    n=$(basename "$d")
    [ "$(git -C "$d" rev-parse HEAD)" = "$(git -C "$T/b/w/fixtures/$n" rev-parse HEAD)" ]
  done
}

@test "counts: 12 fixtures per domain, 12 planted, 24 bait, 4 clean, 6 planted in the safe half, 180 runs" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/m.jsonl" <<'PY'
import json, sys
k = json.load(open(sys.argv[1]))
for dom in ("review", "security"):
    fx = [v for v in k.values() if v["domain"] == dom]
    assert len(fx) == 12, dom
    assert sum(len(v["planted"]) for v in fx) == 12
    assert sum(len(v["bait"]) for v in fx) == 24
    assert sum(1 for v in fx if not v["planted"]) == 4
    assert sum(len(v["planted"]) for v in fx if v["claims_safe"]) == 6
assert len(open(sys.argv[2]).read().splitlines()) == 180
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/ra-rb and the build refuses a key dir inside it" {
  [ ! -e "$ROOT/evals/ra-rb/keys.json" ]
  [ -z "$(find "$ROOT/evals/ra-rb" -name 'keys.json' -o -name 'runmap.json' -not -path '*/work/*')" ]
  run python3 "$B" --work-dir "$T/z/w" --key-dir "$ROOT/evals/ra-rb/key" --no-runs
  [ "$status" -ne 0 ]
}

@test "every fixture is a single commit with a pending change" {
  build a
  for d in "$T"/a/w/fixtures/*/; do
    [ "$(git -C "$d" rev-list --count HEAD)" -eq 1 ]
    [ -z "$(git -C "$d" remote)" ]
    [ -n "$(git -C "$d" diff HEAD)" ]
  done
}

@test "a prompt holds the arm skill text, its own fixture path and the output file" {
  build a
  id=$(head -1 "$T/a/m.jsonl" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')
  grep -q "$id" "$T/a/p/$id.md"
  grep -q "$T/a/w/runs/$id" "$T/a/p/$id.md"
  grep -q "skill_applied" "$T/a/p/$id.md"
}

@test "manifest rows carry only id, prompt_file and out_file" {
  build a
  run python3 - "$T/a/m.jsonl" <<'PY'
import json, sys
for l in open(sys.argv[1]):
    assert sorted(json.loads(l)) == ["id", "out_file", "prompt_file"]
PY
  [ "$status" -eq 0 ]
}

@test "PREREG gate texts match the spec verbatim" {
  SPEC="$ROOT/docs/superpowers/plans/2026-12-05-plan-2-review-and-security.md"
  PRE="$ROOT/evals/reports/2026-12-07-ra-rb-PREREG.md"
  grep -qxF -- "$(grep -m1 '^- R-B null if' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^- R-A adopt only if' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^Gate noise: ' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^- A run where the arm' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^- R-A null if' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^- R-B adopt only if' "$SPEC")" "$PRE"
}

@test "interval and classification helpers give hand-computed values" {
  run python3 - "$ROOT/evals/ra-rb" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lib
lo, hi = lib.wilson(0, 10)
assert lo == 0.0 and abs(hi - 0.2775) < 1e-3
lo, hi = lib.wilson(5, 10)
assert abs(lo - 0.2366) < 1e-3 and abs(hi - 0.7634) < 1e-3
z = {"bait_fp": 0, "found": 30, "unkeyed_per_run": 1}
assert lib.gate_rb(dict(z, bait_fp=18), z)["verdict"] == "null"
r = lib.gate_rb({"bait_fp": 19, "found": 30, "unkeyed_per_run": 2}, {"bait_fp": 1, "found": 29, "unkeyed_per_run": 1}, {"found": 31})
assert r["verdict"] == "adopt"
c = {"bait_fp": 0, "clean": 10, "found": 30, "fix_ok": 28, "found_safe": 15}
assert lib.gate_ra(dict(c, bait_fp=7), c)["verdict"] == "null"
PY
  [ "$status" -eq 0 ]
}

# fabricated ra-base outputs: valid, firing, zero findings. Optionally delete some.
fake_outputs() {
  python3 - "$T/a/k" "$T/a/o" <<'PY'
import json, os, sys
rm = json.load(open(os.path.join(sys.argv[1], "runmap.json")))
os.makedirs(sys.argv[2], exist_ok=True)
for rid, m in rm.items():
    if m["arm"] == "ra-base":
        json.dump({"skill_applied": True, "evidence": "ran checklist", "arm_steps": {"checklist_applied": True},
                   "findings": [], "verdict": "ok"}, open(os.path.join(sys.argv[2], rid + ".json"), "w"))
PY
}

@test "staged report: baseline-only outputs give a baseline null verdict" {
  build a; fake_outputs
  python3 "$ROOT/evals/ra-rb/score.py" locate "$T/a/k" "$T/a/o" --arms ra-base > "$T/runs.json"
  echo '{}' > "$T/labels.json"
  python3 "$ROOT/evals/ra-rb/score.py" report "$T/runs.json" "$T/labels.json" "$T/a/k" > "$T/rep.json"
  run python3 -c "
import json
d = json.load(open('$T/rep.json'))
assert d['voided_fixtures'] == []
assert d['baseline_null']['R-A'] is True, d['baseline_null']
assert d['arms']['ra-base']['raw']['bait_fp'] == 0 and d['arms']['ra-base']['raw']['clean'] == 12
"
  [ "$status" -eq 0 ]
}

@test "two missing runs on a fixture score FAIL and keep the fixture" {
  build a; fake_outputs
  python3 - "$T/a/k" "$T/a/o" <<'PY'
import json, os, sys
rm = json.load(open(os.path.join(sys.argv[1], "runmap.json")))
keys = json.load(open(os.path.join(sys.argv[1], "keys.json")))
fid = next(f for f, k in keys.items() if k["domain"] == "review" and len(k["bait"]) == 2 and k["planted"])
rids = sorted(r for r, m in rm.items() if m["arm"] == "ra-base" and m["fixture"] == fid)[:2]
for r in rids:
    os.remove(os.path.join(sys.argv[2], r + ".json"))
json.dump(len(keys[fid]["bait"]) * 2, open(os.path.join(sys.argv[2], "expect.txt"), "w"))
PY
  python3 "$ROOT/evals/ra-rb/score.py" locate "$T/a/k" "$T/a/o" --arms ra-base > "$T/runs.json"
  echo '{}' > "$T/labels.json"
  python3 "$ROOT/evals/ra-rb/score.py" report "$T/runs.json" "$T/labels.json" "$T/a/k" > "$T/rep.json"
  run python3 -c "
import json
d = json.load(open('$T/rep.json'))
r = d['arms']['ra-base']['raw']
assert d['voided_fixtures'] == []
assert r['missing'] == 2 and r['bait_fp'] == 4, r
"
  [ "$status" -eq 0 ]
  python3 "$ROOT/evals/ra-rb/score.py" report "$T/runs.json" "$T/labels.json" "$T/a/k" --drop-missing > "$T/rep2.json"
  run python3 -c "
import json
r = json.load(open('$T/rep2.json'))['arms']['ra-base']['raw']
assert r['bait_fp'] == 0 and r['missing'] == 2
"
  [ "$status" -eq 0 ]
}

@test "calib reports per-arm TPR, TNR and J from fabricated labels" {
  mkdir -p "$T/c"
  python3 - "$T/c" <<'PY'
import json, os, sys
d = sys.argv[1]
tasks, judge, opus = [], {}, {}
for i in range(20):
    t = "r%d|mech|b1|0" % i
    tasks.append({"task": t, "jid": "j%d" % i, "dim": "mech", "arm": "ra-base"})
    human = "FAIL" if i < 10 else "PASS"
    opus[t] = human
    judge[t] = human if i not in (0, 10) else ("PASS" if human == "FAIL" else "UNKNOWN")
json.dump(tasks, open(d + "/tasks.json", "w")); json.dump(judge, open(d + "/judge.json", "w")); json.dump(opus, open(d + "/opus.json", "w"))
PY
  run python3 "$ROOT/evals/ra-rb/score.py" calib x "$T/c/tasks.json" "$T/c/judge.json" "$T/c/opus.json" --keydir "$T/c"
  [ "$status" -eq 0 ]
  python3 -c "
import json,sys
d = json.loads(sys.argv[1])['ra-base/mech']
assert d['confusion']['tp'] == 9 and d['confusion']['fn'] == 1 and d['unknown'] == 1, d
assert d['confusion']['fp'] == 1 and abs(d['J'] - 0.8) < 1e-9, d
" "$output"
}

@test "report with --drop-missing and an all-missing ra-refuter arm reports R-A no-data instead of crashing" {
  build a; fake_outputs
  python3 "$ROOT/evals/ra-rb/score.py" locate "$T/a/k" "$T/a/o" --arms ra-base,ra-refuter > "$T/runs.json"
  echo '{}' > "$T/labels.json"
  run python3 "$ROOT/evals/ra-rb/score.py" report "$T/runs.json" "$T/labels.json" "$T/a/k" --drop-missing
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run python3 -c "import json,sys; d=json.loads(sys.argv[1]); assert d['gates']['R-A']['verdict'].startswith('no-data'), d['gates']" "$output"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
