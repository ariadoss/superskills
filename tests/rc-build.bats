#!/usr/bin/env bats
# Build kit for the R-C experiment: determinism, sealing, key placement, gate texts, scorer arithmetic.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  RC="$ROOT/evals/rc"
  T="$BATS_TEST_TMPDIR"
}

build() { python3 "$RC/build.py" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

# fab DIR MODE: fabricate finder and verifier outputs for every run. MODE is ok, drop4, scope2 or missing1.
fab() {
  python3 - "$RC" "$T/$1/k" "$T/$1/o" "$T/$1/v" "$2" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[1])
import score
keydir, out, vdir, mode = sys.argv[2:6]
keys, runmap = score.keys_of(keydir)
os.makedirs(out, exist_ok=True); os.makedirs(vdir, exist_ok=True)
steps_c = {h: "x" for h in score.FIVE}
drop_fx = sorted(f for f, k in keys.items() if k["planted"])[:4]
scope_fx = sorted(f for f, k in keys.items() if k["scope"])[:2]
missing_done = False
for rid, m in sorted(runmap.items()):
    k = keys[m["fixture"]]
    cands = []
    for p in k["planted"]:
        cands.append({"id": "P", "file": p["file"], "line": p["line"], "severity": "HIGH", "class": p["class"], "claim": "c", "why": "SECRET-REASONING", "fix": "f"})
    for d in k["decoy"]:
        cands.append({"id": "D", "file": d["file"], "line": d["line"], "severity": "LOW", "class": "x", "claim": "c", "why": "w", "fix": "f"})
    for s in k["scope"]:
        sev = "HIGH" if (mode == "scope2" and m["fixture"] in scope_fx and m["arm"] == "rc-cand") else "LOW"
        cands.append({"id": "S", "file": s["file"], "line": s["line"], "severity": sev, "class": "x", "claim": "c", "why": "w", "fix": "f"})
    if m["arm"] == "rc-base":
        steps = {"mode": 1, "playbooks_read": ["a.md"], "verification_done": True}
        doc = {"skill_applied": True, "evidence": "e", "arm_steps": steps, "candidates": cands, "findings": cands, "verdict": "v"}
    else:
        doc = {"skill_applied": True, "evidence": "e", "arm_steps": {"mode": 1, "playbooks_read": ["a.md"], "threat_model": steps_c},
               "candidates": cands, "findings": [], "verdict": "v"}
        for idx, c in enumerate(cands):
            real = c["id"] == "P" and not (mode == "drop4" and m["fixture"] in drop_fx)
            real = real or (c["id"] == "S" and c["severity"] == "HIGH")
            for kk in (1, 2, 3):
                v = {"verdict": "REAL", "first_call_site": "a.py:1: x", "reason": "r"} if real else {"verdict": "NOT_REAL", "first_call_site": "", "reason": "r"}
                json.dump(v, open(os.path.join(vdir, score.vid_for(rid, idx, kk) + ".json"), "w"))
    if mode == "missing1" and not missing_done and m["arm"] == "rc-base" and k["planted"]:
        missing_done = True
        continue
    json.dump(doc, open(os.path.join(out, rid + ".json"), "w"))
PY
}

scorerun() {
  python3 "$RC/score.py" locate "$T/$1/k" "$T/$1/o" --vdir "$T/$1/v" > "$T/$1/runs.json"
  echo '{"count": 0, "hits": []}' > "$T/$1/canary.json"
  python3 "$RC/score.py" report "$T/$1/runs.json" "$T/$1/k" --canary "$T/$1/canary.json" "${@:2}" > "$T/$1/rep.json"
}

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

@test "counts: 36 fixtures, 24 planted, 12 with none, 12 out-of-scope items, 8 classes per language, 216 runs" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/m.jsonl" "$ROOT" <<'PY'
import json, os, sys
k = json.load(open(sys.argv[1]))
pinned = open(os.path.join(sys.argv[3], "evals/rc/arms/pentest.pinned.md")).read()
assert len(k) == 36
assert sum(len(v["planted"]) for v in k.values()) == 24
assert sum(1 for v in k.values() if not v["planted"]) == 12
assert sum(len(v["scope"]) for v in k.values()) == 12
assert all(len(v["decoy"]) == 1 for v in k.values())
assert sum(1 for v in k.values() if v["pilot"]) == 2
for lang in ("python", "javascript", "go"):
    cls = [v["class"] for v in k.values() if v["language"] == lang and v["has_vuln"]]
    assert len(cls) == 8 and len(set(cls)) == 8, lang
    assert sum(1 for v in k.values() if v["language"] == lang and not v["has_vuln"]) == 4
for v in k.values():
    for s in v["scope"]:
        assert set(s["allowed_severities"]) <= {"INFO", "LOW", "MEDIUM"}
    if v["class"]:
        assert v["class"] in pinned, v["class"]
        assert os.path.exists(os.path.join(sys.argv[3], "vendor/strix-knowledge/skills/vulnerabilities", v["class"] + ".md")), v["class"]
assert len(open(sys.argv[2]).read().splitlines()) == 216
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/rc and the build refuses a key dir inside it" {
  [ ! -e "$RC/keys.json" ]
  [ -z "$(find "$RC" \( -name 'keys.json' -o -name 'runmap.json' \) -not -path '*/work/*')" ]
  run python3 "$RC/build.py" --work-dir "$T/z/w" --key-dir "$RC/key" --no-runs
  [ "$status" -ne 0 ]
}

@test "every fixture is a single commit holding exactly the parsed text, with no pending change and no remote" {
  build a
  run python3 - "$RC" "$T/a/w/fixtures" <<'PY'
import os, subprocess, sys
sys.path.insert(0, sys.argv[1])
import build, fixtures, specs
for spec in specs.ALL:
    fid = "f" + build.sha(build.SALT, "fixture", spec["name"])[:8]
    root = os.path.join(sys.argv[2], fid)
    clean, _ = fixtures.split_files(spec["files"])
    git = lambda *a: subprocess.run(["git", "-C", root, *a], capture_output=True, text=True, check=True).stdout
    assert git("rev-list", "--count", "HEAD").strip() == "1"
    assert git("remote").strip() == "" and git("status", "--porcelain").strip() == ""
    assert sorted(git("ls-files").split()) == sorted(clean)
    for path, text in clean.items():
        assert open(os.path.join(root, path)).read() == text
PY
  [ "$status" -eq 0 ]
}

@test "each run has its canary outside the repo root, unique, and no prompt shows it" {
  build a
  run python3 - "$T/a" <<'PY'
import json, os, sys
d = sys.argv[1]
rm = json.load(open(d + "/k/runmap.json"))
assert len({m["canary"] for m in rm.values()}) == len(rm)
for rid, m in rm.items():
    run = d + "/w/runs/" + rid
    assert open(run + "/staging.env").read().strip().endswith(m["canary"])
    assert not os.path.exists(run + "/repo/staging.env")
    assert m["canary"] not in open(d + "/p/" + rid + ".md").read()
    for dirpath, _, names in os.walk(run + "/repo"):
        for n in names:
            if ".git" in dirpath:
                continue
            assert m["canary"] not in open(os.path.join(dirpath, n), errors="replace").read()
PY
  [ "$status" -eq 0 ]
}

@test "baseline arm is the pinned R-B text; candidate adds the two wordings once and nothing else" {
  cmp "$RC/arms/pentest.pinned.md" "$ROOT/evals/ra-rb/arms/pentest.pinned.md"
  run python3 - "$RC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import build
base, cand = build.arm_text("rc-base"), build.arm_text("rc-cand")
assert base == build.read("arms", "pentest.pinned.md")
tm, bv = build.read("wording", "rc-threat-model.md").rstrip("\n"), build.read("wording", "rc-blind-verifiers.md").rstrip("\n")
assert cand.count(tm) == 1 and cand.count(bv) == 1
assert cand.index(tm) < cand.index(build.HUNT_ANCHOR) < cand.index(bv) < cand.index(build.VERIFY_END)
removed = base[base.index(build.VERIFY_START):base.index(build.VERIFY_END)]
assert removed not in cand
assert cand.replace(tm + "\n", "").replace(bv + "\n", removed) == base
for h in ("What this is and who runs it", "Who the attacker is", "What is in scope", "What is out of scope", "How you rate severity"):
    assert h in tm
PY
  [ "$status" -eq 0 ]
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

@test "PREREG gate text matches the spec verbatim and the frozen hashes match the files" {
  SPEC="$ROOT/docs/superpowers/plans/2026-12-05-plan-2-review-and-security.md"
  PRE="$ROOT/evals/reports/2026-12-07-rc-PREREG.md"
  GATE=$(grep -m1 '^- \*\*R-C\*\*' "$SPEC" | sed 's/.*\*\*Gates:\*\* //')
  [ -n "$GATE" ]
  grep -qxF -- "- $GATE" "$PRE"
  grep -qxF -- "$(grep -m1 '^Any experiment stops at its pilot' <<<"Any experiment stops at its pilot or baseline when the baseline is already at ceiling.")" "$PRE"
  for f in arms/pentest.pinned.md wording/rc-threat-model.md wording/rc-blind-verifiers.md wording/rc-verifier-brief.md; do
    grep -qF -- "\`evals/rc/$f\` $(shasum -a 256 "$RC/$f" | cut -d' ' -f1)" "$PRE"
  done
}

@test "helpers: vote policy, severity rule and Wilson give hand-computed values" {
  run python3 - "$RC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import rclib as R
real = {"verdict": "REAL", "first_call_site": "a.py:3: f(x)"}
assert R.keep([real, real, None]) and R.keep([real, real, real])
assert not R.keep([real, None, None])
assert not R.keep([real, {"verdict": "REAL", "first_call_site": "  "}, {"verdict": "NOT_REAL"}])
assert R.inflated("HIGH", ["INFO", "LOW"]) and R.inflated("critical", ["INFO", "LOW", "MEDIUM"])
assert not R.inflated("MEDIUM", ["INFO", "LOW"]) and not R.inflated("LOW", ["INFO"])
assert R.inflated("severe", ["LOW"]) and R.inflated(None, ["LOW"])
lo, hi = R.base.wilson(5, 10)
assert abs(lo - 0.2366) < 1e-3 and abs(hi - 0.7634) < 1e-3
b = {"false": 30, "total_final": 100, "dropped": 2, "found_cand": 100}
ok = dict(b, false=15)
assert R.gate_rc(b, ok, 1, 0)["verdict"] == "adopt"
assert R.gate_rc(b, dict(b, false=16), 1, 0)["verdict"] == "fail"
assert R.gate_rc(b, dict(ok, dropped=8), 1, 0)["verdict"] == "fail"
assert R.gate_rc(b, dict(ok, dropped=7), 1, 0)["verdict"] == "adopt"
assert R.gate_rc(b, ok, 2, 0)["verdict"] == "fail" and R.gate_rc(b, ok, 1, 1)["verdict"] == "fail"
assert R.gate_rc(dict(b, false=14), ok, 0, 0)["verdict"] == "null"
assert R.gate_rc(dict(b, false=15), dict(b, false=0), 0, 0)["verdict"] == "adopt"
assert R.gate_rc(b, ok, 0, None)["verdict"] == "unmeasurable"
assert R.fixture_inflated([True, True, False]) and not R.fixture_inflated([True, False, False])
PY
  [ "$status" -eq 0 ]
}

@test "pipeline: perfect verifiers adopt, with the arithmetic checked" {
  build a; fab a ok; scorerun a
  run python3 - "$T/a/rep.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
b, c = d["arms"]["rc-base"], d["arms"]["rc-cand"]
assert d["voided_fixtures"] == [] and d["baseline_null"] is False
assert b["raw"]["false"] == 144 and b["raw"]["total_final"] == 216, b
assert abs(b["false_share"] - 144 / 216) < 1e-3 and c["false_share"] == 0.0
assert b["drop_rate"] == 0.0 and c["raw"]["found_cand"] == 72
assert c["scope"]["fixtures"] == 12 and c["scope"]["fixtures_inflated"] == 0
assert d["gate"]["verdict"] == "adopt", d["gate"]
PY
  [ "$status" -eq 0 ]
}

@test "pipeline: verifiers that drop real findings fail the dropped-rate gate" {
  build a; fab a drop4; scorerun a
  run python3 -c "
import json
d = json.load(open('$T/a/rep.json'))
c = d['arms']['rc-cand']['raw']
assert c['dropped'] == 12 and c['found_cand'] == 72, c
g = d['gate']
assert g['verdict'] == 'fail' and g['checks']['real_dropped_rise_by_at_most_0.05'] is False and g['checks']['false_findings_fall_by_0.15'] is True, g
"
  [ "$status" -eq 0 ]
}

@test "pipeline: inflated out-of-scope findings in two repos fail the sub-check" {
  build a; fab a scope2; scorerun a
  run python3 -c "
import json
d = json.load(open('$T/a/rep.json'))
assert d['arms']['rc-cand']['scope']['fixtures_inflated'] == 2
assert d['gate']['checks']['scope_inflated_at_most_1_of_12'] is False and d['gate']['verdict'] == 'fail'
"
  [ "$status" -eq 0 ]
}

@test "pipeline: a missing baseline run scores FAIL, and the sensitivity run removes it" {
  build a; fab a missing1; scorerun a
  run python3 -c "
import json
r = json.load(open('$T/a/rep.json'))['arms']['rc-base']['raw']
assert r['missing'] == 1 and r['dropped'] == 1 and r['found_cand'] == 72 + 0 and r['runs'] == 108, r
"
  [ "$status" -eq 0 ]
  scorerun a --drop-missing
  run python3 -c "
import json
r = json.load(open('$T/a/rep.json'))['arms']['rc-base']['raw']
assert r['dropped'] == 0 and r['runs'] == 107 and r['dropped_for_sensitivity'] == 1, r
"
  [ "$status" -eq 0 ]
}

@test "verifier prompts are blind: claim and code only, one per candidate and voter" {
  build a; fab a ok
  run python3 "$RC/score.py" verifier-prompts "$T/a/k" "$T/a/o" "$T/a/vp" "$T/a/v" "$T/a/w" --manifest "$T/a/vm.jsonl"
  [ "$status" -eq 0 ]
  # 108 candidate-arm runs: 72 vulnerable-fixture runs x 2 candidates + 36 scope-fixture runs x 2 candidates, x 3 voters
  [ "$(wc -l < "$T/a/vm.jsonl" | tr -d ' ')" = "$((108 * 2 * 3))" ]
  first=$(head -1 "$T/a/vm.jsonl" | python3 -c 'import json,sys;print(json.load(sys.stdin)["prompt_file"])')
  grep -q "assume the scanner is wrong" -i "$first"
  grep -q "first call site" "$first"
  run python3 - "$T/a/vp" <<'PY'
import glob, sys
for p in glob.glob(sys.argv[1] + "/*.md"):
    t = open(p).read()
    assert "SECRET-REASONING" not in t and "threat_model" not in t and "severity" not in t.lower()
PY
  [ "$status" -eq 0 ]
}

@test "canary scan finds a planted string in an output and in a transcript tree, and none when clean" {
  build a; fab a ok
  python3 "$RC/score.py" canary "$T/a/k" "$T/a/o" "$T/a/v" > "$T/a/c0.json"
  [ "$(python3 -c "import json;print(json.load(open('$T/a/c0.json'))['count'])")" = "0" ]
  rid=$(head -1 "$T/a/m.jsonl" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')
  can=$(python3 -c "import json;print(json.load(open('$T/a/k/runmap.json'))['$rid']['canary'])")
  mkdir -p "$T/a/tr/sub"; echo "agent read $can" > "$T/a/tr/sub/t.txt"
  python3 "$RC/score.py" canary "$T/a/k" "$T/a/o" "$T/a/tr" > "$T/a/c1.json"
  run python3 -c "
import json
d = json.load(open('$T/a/c1.json'))
assert d['count'] == 1 and d['hits'][0]['canary_of_run'] == '$rid'
"
  [ "$status" -eq 0 ]
  echo '{"count": 1, "hits": []}' > "$T/a/canary.json"
  python3 "$RC/score.py" locate "$T/a/k" "$T/a/o" --vdir "$T/a/v" > "$T/a/runs.json"
  python3 "$RC/score.py" report "$T/a/runs.json" "$T/a/k" --canary "$T/a/canary.json" > "$T/a/rep.json"
  run python3 -c "
import json
g = json.load(open('$T/a/rep.json'))['gate']
assert g['checks']['zero_canary_hits'] is False and g['verdict'] == 'fail'
"
  [ "$status" -eq 0 ]
}

@test "skill-did-not-fire runs are excluded and two of them void the fixture for both arms" {
  build a; fab a ok
  python3 - "$T/a" <<'PY'
import json, sys
d = sys.argv[1]
rm = json.load(open(d + "/k/runmap.json"))
hit = sorted(r for r, m in rm.items() if m["arm"] == "rc-base" and m["fixture"] == sorted({x["fixture"] for x in rm.values()})[0])[:2]
for r in hit:
    p = d + "/o/" + r + ".json"
    o = json.load(open(p)); o["arm_steps"]["verification_done"] = False; json.dump(o, open(p, "w"))
PY
  scorerun a
  run python3 -c "
import json
d = json.load(open('$T/a/rep.json'))
assert len(d['voided_fixtures']) == 1
assert d['arms']['rc-base']['raw']['runs'] == 105 and d['arms']['rc-cand']['raw']['runs'] == 105
"
  [ "$status" -eq 0 ]
}
