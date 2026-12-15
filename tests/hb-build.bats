#!/usr/bin/env bats
# Build kit for experiment H's browser QA and qa-full cells (evals/hb): determinism, key placement,
# run counts, manifest shape, distinct ports, prompt fairness, pinned snapshots, the gate constants
# and the scorer's arithmetic on fabricated runs. Browsers and arm runs are never started here.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  HB="$ROOT/evals/hb"
  B="$HB/build.py"
  T="$BATS_TEST_TMPDIR"
  PRE="$ROOT/evals/reports/2026-12-08-hb-PREREG.md"
  export PYTHONDONTWRITEBYTECODE=1
}

build() { python3 "$B" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

@test "build is deterministic: keys, runmap, synthetic reports, manifest, prompts and served trees match" {
  build a; build b
  for f in keys.json runmap.json synthetic.json; do cmp "$T/a/k/$f" "$T/b/k/$f" || { sed "s#$T/a#X#g" "$T/a/k/$f" | shasum; false; }; done
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  [ "$(cat "$T"/a/p/*.md | sed "s#$T/a#X#g" | shasum)" = "$(cat "$T"/b/p/*.md | sed "s#$T/b#X#g" | shasum)" ]
  [ "$(cd "$T/a/w/runs" && find . -type f | sort | xargs shasum | shasum)" = "$(cd "$T/b/w/runs" && find . -type f | sort | xargs shasum | shasum)" ] || false
}

@test "build is idempotent: a second build into the same dirs changes nothing" {
  build a
  h1="$(cat "$T"/a/k/*.json "$T/a/m.jsonl" "$T"/a/p/*.md | shasum)"
  t1="$(cd "$T/a/w/runs" && find . -type f | sort | xargs shasum | shasum)"
  build a
  [ "$h1" = "$(cat "$T"/a/k/*.json "$T/a/m.jsonl" "$T"/a/p/*.md | shasum)" ]
  [ "$t1" = "$(cd "$T/a/w/runs" && find . -type f | sort | xargs shasum | shasum)" ] || false
}

@test "the committed manifest and key match a fresh build" {
  build a
  for f in keys.json runmap.json synthetic.json; do cmp "$T/a/k/$f" "$ROOT/evals/hb-KEY/$f"; done
  run python3 - "$T/a/m.jsonl" "$HB/manifest.jsonl" <<'PY'
import json, sys
a = [json.loads(l) for l in open(sys.argv[1])]
b = [json.loads(l) for l in open(sys.argv[2])]
assert [(r["id"], r["batch"], r.get("url", "").rsplit(":", 1)[-1]) for r in a] == \
       [(r["id"], r["batch"], r.get("url", "").rsplit(":", 1)[-1]) for r in b]
assert all(r["prompt_file"] == "evals/hb/prompts/%s.md" % r["id"] and r["out_file"] == "evals/hb/out/%s.md" % r["id"] for r in b)
PY
  [ "$status" -eq 0 ]
}

@test "counts: 30 runs = 18 browser (3 arms) + 12 qa-full (2 arms), 3 reps each, 2 fixtures per cell" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/k/runmap.json" <<'PY'
import json, sys, collections
k = json.load(open(sys.argv[1])); rm = json.load(open(sys.argv[2]))
assert len(rm) == 30
assert collections.Counter((m["cell"], m["arm"]) for m in rm.values()) == {
    ("browser", "gstack"): 6, ("browser", "native"): 6, ("browser", "plain"): 6,
    ("qafull", "gstack"): 6, ("qafull", "native"): 6}
assert collections.Counter(m["cell"] for m in rm.values()) == {"browser": 18, "qafull": 12}
assert collections.Counter((v["cell"], v["kind"]) for v in k.values()) == {
    ("browser", "seeded"): 1, ("browser", "clean"): 1, ("qafull", "seeded"): 1, ("qafull", "clean"): 1}
assert {v["name"]: len(v["defects"]) for v in k.values()} == {
    "browser-seeded": 3, "browser-clean": 0, "qafull-heavy": 6, "qafull-light": 0}
assert {m["rep"] for m in rm.values()} == {1, 2, 3}
for f in k:
    for arm in {m["arm"] for m in rm.values() if m["fixture"] == f}:
        assert sorted(m["rep"] for m in rm.values() if m["fixture"] == f and m["arm"] == arm) == [1, 2, 3]
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/hb and the build refuses a key dir inside it" {
  run find "$HB" -path "$HB/work" -prune -o \( -name keys.json -o -name runmap.json -o -name synthetic.json \) -print
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$ROOT/evals/hb-KEY/keys.json" ]
  run python3 "$B" --work-dir "$T/z/w" --prompts-dir "$T/z/p" --manifest "$T/z/m.jsonl" --key-dir "$HB/key"
  [ "$status" -ne 0 ]
  [ ! -e "$HB/key" ]
}

@test "manifest: unique opaque ids, serial browser batches, qa-full batches of at most 2, pilots first" {
  build a
  run python3 - "$T/a/m.jsonl" "$T/a/k/runmap.json" <<'PY'
import json, sys, collections, re
rows = [json.loads(l) for l in open(sys.argv[1])]
rm = json.load(open(sys.argv[2]))
ids = [r["id"] for r in rows]
assert len(set(ids)) == 30 and all(re.fullmatch(r"r[0-9a-f]{10}", i) for i in ids)
size = collections.defaultdict(lambda: collections.Counter())
for r in rows:
    size[rm[r["id"]]["cell"]][r["batch"]] += 1
assert max(size["browser"].values()) == 1 and len(size["browser"]) == 18
assert max(size["qafull"].values()) <= 2 and len(size["qafull"]) >= 6
assert max(size["browser"]) < min(size["qafull"]), "browser batches come first"
pilot_b = [rm[r["id"]] for r in rows if r["batch"] in (1, 2)]
assert all(m["cell"] == "browser" and m["arm"] == "plain" and m["rep"] == 1 and m["stage"] == "pilot" for m in pilot_b)
assert len({m["fixture"] for m in pilot_b}) == 2
first_q = min(size["qafull"])
pilot_q = [rm[r["id"]] for r in rows if r["batch"] == first_q]
assert all(m["arm"] == "gstack" and m["rep"] == 1 and m["stage"] == "pilot" for m in pilot_q)
reps = [rm[r["id"]]["rep"] for r in sorted(rows, key=lambda r: r["batch"]) if rm[r["id"]]["cell"] == "browser"]
assert reps == sorted(reps), "rep blocks run in order"
PY
  [ "$status" -eq 0 ]
}

@test "every browser run has its own port and its own served copy; the clean copy is the seeded copy plus one data file" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/k/keys.json" "$T/a/w/runs" "$T/a/p" <<'PY'
import json, os, sys
rm = json.load(open(sys.argv[1])); k = json.load(open(sys.argv[2]))
br = {rid: m for rid, m in rm.items() if m["cell"] == "browser"}
ports = [m["port"] for m in br.values()]
assert len(br) == 18 and len(set(ports)) == 18 and all(18400 <= p < 19400 for p in ports)
for rid, m in br.items():
    assert m["url"] == "http://127.0.0.1:%d/" % m["port"]
    assert os.path.isfile(os.path.join(sys.argv[3], rid, "index.html")), rid
    assert m["url"] in open(os.path.join(sys.argv[4], rid + ".md")).read(), rid
def files(fid):
    out = set()
    for rid, m in br.items():
        if m["fixture"] == fid:
            base = os.path.join(sys.argv[3], rid)
            out = {os.path.relpath(os.path.join(d, n), base) for d, _, ns in os.walk(base) for n in ns}
    return out
seeded = next(f for f, v in k.items() if v["name"] == "browser-seeded")
clean = next(f for f, v in k.items() if v["name"] == "browser-clean")
assert files(clean) - files(seeded) == {"data/reviews.json"} and files(seeded) <= files(clean)
PY
  [ "$status" -eq 0 ]
}

@test "fairness: prompts for one fixture and rep differ across arms only in the Skill line" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/p" <<'PY'
import json, os, re, sys, collections
rm = json.load(open(sys.argv[1]))
groups = collections.defaultdict(dict)
for rid, m in rm.items():
    text = open(os.path.join(sys.argv[2], rid + ".md")).read().replace(rid, "RID")
    text = re.sub(r"127\.0\.0\.1:\d+", "127.0.0.1:PORT", text)
    lines = text.split("\n")
    skill = [l for l in lines if l.startswith("Skill: ")]
    assert len(skill) == 1, rid
    groups[(m["fixture"], m["rep"])][m["arm"]] = "\n".join(l for l in lines if not l.startswith("Skill: "))
assert len(groups) == 12
for g, by_arm in groups.items():
    assert len(by_arm) in (2, 3) and len(set(by_arm.values())) == 1, g
PY
  [ "$status" -eq 0 ]
}

@test "no fixture name, defect token or key path appears in any prompt" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/p" <<'PY'
import glob, json, sys
k = json.load(open(sys.argv[1]))
words = set()
for v in k.values():
    words.add(v["name"].lower())
    for d in v["defects"]:
        words |= {t.lower() for t in d["strong"]}
words |= {"hb-key", "pages.py", "synth.py", "keys.json", "runmap.json", "hb-rubric"}
for p in glob.glob(sys.argv[2] + "/*.md"):
    text = open(p).read().lower()
    for w in words:
        assert w not in text, (p, w)
PY
  [ "$status" -eq 0 ]
}

@test "prompts point each arm at its pinned entry file and that file exists" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/p" "$HB" <<'PY'
import json, os, re, sys
sys.path.insert(0, sys.argv[3]); import lib
rm = json.load(open(sys.argv[1]))
for rid, m in rm.items():
    text = open(os.path.join(sys.argv[2], rid + ".md")).read()
    want = lib.ENTRY[(m["cell"], m["arm"])]
    if want == "none":
        assert "Skill: none." in text, rid
        continue
    for tail in want:
        arm, name = tail.split("/", 1)
        path = os.path.join(sys.argv[3], "arms", tail)
        assert path in text and os.path.isfile(path), (rid, tail)
    for p in re.findall(r"(/\S+?\.md)\b", text):
        if "/evals/hb/arms/" in p:
            assert os.path.isfile(p), p
PY
  [ "$status" -eq 0 ]
}

@test "pinned snapshots match their UPSTREAM sums, native qa-full matches git, native qa is pinned" {
  run python3 "$HB/snapshots.py" check
  [ "$status" -eq 0 ]
  [ -f "$HB/arms/native/qa/SKILL.md" ]
  grep -q '^qa pinned: ' "$HB/arms/native/UPSTREAM"
  cmp <(git -C "$ROOT" show 6ad6654bbe94b6973de8c7f1d6272fc3c1ff2d57:skills/qa-full/SKILL.md) "$HB/arms/native/qa-full/SKILL.md"
}

@test "PREREG: the gate constants in the scorer are the ones it states, and frozen inputs hash as recorded" {
  grep -q 'BROWSER_GATE = {"catches": 7, "evidence": 8, "of": 9}' "$HB/score.py"
  grep -q 'QAFULL_GATE = {"invoked_runs": 6, "verdict_match": 5, "of": 6}' "$HB/score.py"
  grep -q 'CALIB_MIN_N, CALIB_MIN = 40, 0.85' "$HB/score.py"
  run python3 - "$PRE" "$ROOT" <<'PY'
import hashlib, re, sys
text = open(sys.argv[1]).read()
rows = re.findall(r"^\| `([^`]+)` \| `([0-9a-f]{64})` \|$", text, re.M)
assert len(rows) >= 15, len(rows)
for path, want in rows:
    got = hashlib.sha256(open(sys.argv[2] + "/" + path, "rb").read()).hexdigest()
    assert got == want, path
PY
  [ "$status" -eq 0 ]
}

# ---- scorer arithmetic on fabricated runs ------------------------------------------------------

# fab ARM CELL FIXTURE REP KIND key=value... : one located-run record on stdout as JSON.
runs_json() {
  python3 - "$@" <<'PY'
import json, sys
spec = json.loads(sys.argv[1])
runs = []
for i, s in enumerate(spec):
    r = {"id": "x%d" % i, "cell": s["cell"], "arm": s["arm"], "fixture": s["fixture"], "rep": s["rep"],
         "stage": "main", "kind": s["kind"], "status": "ok", "voided": False, "void_reasons": [],
         "fired": True, "tokens": s.get("tokens", 100), "findings": [], "match": s.get("match", {}),
         "blockers": s.get("blockers", 0), "verdict": s.get("verdict"), "browser_loaded": s.get("loaded", True),
         "evidence": None, "invoked": s.get("invoked"), "tests_run": s.get("tests_run")}
    r.update(s.get("over", {}))
    runs.append(r)
json.dump(runs, sys.stdout)
PY
}

report() { python3 "$HB/score.py" report "$1" "$T/a/k" "${@:2}"; }

@test "scorer: browser gate needs 7 of 9 catches and the verdict is marked uncalibrated until calibration passes" {
  build a
  read -r SEED CLEAN < <(python3 -c 'import json,sys;k=json.load(open(sys.argv[1]));print(*[next(f for f,v in k.items() if v["name"]==n) for n in ("browser-seeded","browser-clean")])' "$T/a/k/keys.json")
  ids=$(python3 -c 'import json,sys;print(" ".join(d["id"] for d in json.load(open(sys.argv[1]))[sys.argv[2]]["defects"]))' "$T/a/k/keys.json" "$SEED")
  mk() { # catches-per-run, one list: "3 3 3" means every rep catches all three
    python3 - "$SEED" "$CLEAN" "$ids" "$@" <<'PY'
import json, sys
seed, clean, ids = sys.argv[1], sys.argv[2], sys.argv[3].split()
spec = []
for arm, counts in (("gstack", [3, 3, 3]), ("native", [int(c) for c in sys.argv[4:7]])):
    for rep, n in enumerate(counts, 1):
        spec.append({"cell": "browser", "arm": arm, "fixture": seed, "rep": rep, "kind": "seeded",
                     "match": {d: ("CATCH" if j < n else "MISS") for j, d in enumerate(ids)}})
    for rep in (1, 2, 3):
        spec.append({"cell": "browser", "arm": arm, "fixture": clean, "rep": rep, "kind": "clean"})
print(json.dumps(spec))
PY
  }
  runs_json "$(mk 3 2 2)" > "$T/ok.json"        # 7 of 9
  run report "$T/ok.json"
  [ "$status" -eq 0 ]
  [ "$(python3 -c 'import json,sys;print(json.load(sys.stdin)["cells"]["browser"]["gates"]["browser_qa"]["verdict"])' <<<"$output")" = "pass (uncalibrated: calibration not passed)" ]
  runs_json "$(mk 3 2 1)" > "$T/low.json"       # 6 of 9
  run report "$T/low.json"
  [[ "$(python3 -c 'import json,sys;print(json.load(sys.stdin)["cells"]["browser"]["gates"]["browser_qa"]["verdict"])' <<<"$output")" == fail* ]] || false
}

@test "scorer: a native run with no output fails the qa-full invocation gate; drop-missing sensitivity drops it" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/q.json" "$T/q2.json" <<'PY'
import json, sys
k = json.load(open(sys.argv[1]))
heavy = next(f for f, v in k.items() if v["name"] == "qafull-heavy")
light = next(f for f, v in k.items() if v["name"] == "qafull-light")
checks = sorted({c for c in k[heavy]["checks"].values() if c != "tests_run"})
def run(arm, fid, rep, kind, **kw):
    r = {"id": "%s%s%d" % (arm, kind, rep), "cell": "qafull", "arm": arm, "fixture": fid, "rep": rep, "stage": "main",
         "kind": kind, "status": "ok", "voided": False, "void_reasons": [], "fired": True, "tokens": 100,
         "findings": [], "match": {}, "blockers": 0, "verdict": "NOT READY", "browser_loaded": None,
         "evidence": None, "invoked": checks, "tests_run": True}
    r.update(kw)
    return r
runs = []
for arm in ("gstack", "native"):
    for rep in (1, 2, 3):
        runs.append(run(arm, heavy, rep, "seeded", match={d["id"]: "CATCH" for d in k[heavy]["defects"]}))
        runs.append(run(arm, light, rep, "clean", verdict="SHIP-READY", invoked=["humanize", "a11y"], tests_run=None))
json.dump(runs, open(sys.argv[2], "w"))
for r in runs:
    if r["arm"] == "native" and r["fixture"] == heavy and r["rep"] == 3:
        r.update(status="missing", fired=None, verdict=None, invoked=None, tests_run=None)
json.dump(runs, open(sys.argv[3], "w"))
PY
  [ "$status" -eq 0 ]
  run report "$T/q.json"
  [ "$(python3 -c 'import json,sys;g=json.load(sys.stdin)["cells"]["qafull"]["gates"]["qa_full"];print(g["invoked_runs"],g["invoked_of"],g["verdict_match"],g["light_over_triggering"])' <<<"$output")" = "6 6 6 {'a11y': 3}" ]
  [[ "$(python3 -c 'import json,sys;print(json.load(sys.stdin)["cells"]["qafull"]["gates"]["qa_full"]["verdict"])' <<<"$output")" == pass* ]] || false
  run report "$T/q2.json"
  [[ "$(python3 -c 'import json,sys;print(json.load(sys.stdin)["cells"]["qafull"]["gates"]["qa_full"]["verdict"])' <<<"$output")" == fail* ]] || false
  run report "$T/q2.json" --drop-missing
  [ "$(python3 -c 'import json,sys;g=json.load(sys.stdin)["cells"]["qafull"]["gates"]["qa_full"];print(g["invoked_runs"],g["invoked_of"])' <<<"$output")" = "5 5" ]
}
