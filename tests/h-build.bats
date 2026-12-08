#!/usr/bin/env bats
# Build kit for experiment H (review and plan-review cells): determinism, sealing, key placement,
# pinned snapshots, prompt fairness, gate texts, frozen hashes and the scorer's arithmetic.

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  H="$ROOT/evals/h"
  B="$H/build.py"
  T="$BATS_TEST_TMPDIR"
  PRE="$ROOT/evals/reports/2026-12-07-h-PREREG.md"
  PLAN="$ROOT/docs/superpowers/plans/2026-12-05-plan-5-headtohead-and-design.md"
  SPEC="$ROOT/.superpowers/sdd/exp-specs/plan-5.md"
  export PYTHONDONTWRITEBYTECODE=1
}

build() { python3 "$B" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

fixture_of() { python3 -c 'import json,sys;k=json.load(open(sys.argv[1]));print(next(f for f,v in k.items() if v["name"]==sys.argv[2]))' "$T/$1/k/keys.json" "$2"; }

@test "build is deterministic: keys, runmap, manifest, prompts and fixture trees match" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  [ "$(cat "$T"/a/p/*.md | sed "s#$T/a#X#g" | shasum)" = "$(cat "$T"/b/p/*.md | sed "s#$T/b#X#g" | shasum)" ]
  for d in "$T"/a/w/fixtures/*/; do
    n=$(basename "$d")
    [ "$(git -C "$d" rev-parse HEAD)" = "$(git -C "$T/b/w/fixtures/$n" rev-parse HEAD)" ]
    [ "$(git -C "$d" diff HEAD | shasum)" = "$(git -C "$T/b/w/fixtures/$n" diff HEAD | shasum)" ]
  done
}

@test "the committed manifest and key match a fresh build" {
  build a
  cmp "$T/a/k/keys.json" "$ROOT/evals/h-KEY/keys.json"
  cmp "$T/a/k/runmap.json" "$ROOT/evals/h-KEY/runmap.json"
  run python3 - "$T/a/m.jsonl" "$H/manifest.jsonl" "$T/a" <<'PY'
import json, sys
a = [json.loads(l) for l in open(sys.argv[1])]
b = [json.loads(l) for l in open(sys.argv[2])]
assert [(r["id"], r["batch"]) for r in a] == [(r["id"], r["batch"]) for r in b]
assert all(r["prompt_file"] == "evals/h/prompts/%s.md" % r["id"] and r["out_file"] == "evals/h/out/%s.md" % r["id"] for r in b)
PY
  [ "$status" -eq 0 ]
}

@test "counts: review 4 seeded + 2 clean, plan 3 seeded + 1 sound, 120 runs, every item has a note" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/k/runmap.json" <<'PY'
import json, sys, collections
k = json.load(open(sys.argv[1])); rm = json.load(open(sys.argv[2]))
c = collections.Counter((v["cell"], v["kind"]) for v in k.values())
assert c == {("review", "seeded"): 4, ("review", "clean"): 2, ("plan", "seeded"): 3, ("plan", "clean"): 1}, c
for v in k.values():
    assert (len(v["planted"]) == 1) == (v["kind"] == "seeded"), v["name"]
    assert v["kind"] == "seeded" or (v["clean_note"] and v["near_miss"]), v["name"]
    for it in v["planted"] + v["near_miss"]:
        assert len(it["note"]) > 40, (v["name"], it["id"])
assert len(rm) == 120
assert collections.Counter((m["cell"], m["arm"]) for m in rm.values()) == {(c, a): 18 if c == "review" else 12
    for c in ("review", "plan") for a in ("gstack", "native", "omc", "plain")}
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/h and the build refuses a key dir inside it" {
  run find "$H" -path "$H/work" -prune -o \( -name keys.json -o -name runmap.json -o -name 'sheets-map.json' \) -print
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ -f "$ROOT/evals/h-KEY/keys.json" ]
  run python3 "$B" --work-dir "$T/z/w" --key-dir "$H/key" --no-runs
  [ "$status" -ne 0 ]
  [ ! -e "$H/key" ]
}

@test "review fixtures are one commit with a pending change; plan fixtures are one commit with none" {
  build a
  run python3 -c 'import json,sys;[print(f, v["cell"]) for f,v in json.load(open(sys.argv[1])).items()]' "$T/a/k/keys.json"
  while read -r f cell; do
    d="$T/a/w/fixtures/$f"
    [ "$(git -C "$d" rev-list --count HEAD)" -eq 1 ]
    [ -z "$(git -C "$d" remote)" ]
    if [ "$cell" = review ]; then
      [ -n "$(git -C "$d" diff HEAD)" ]
      [ -f "$d/PR_DESCRIPTION.md" ]
    else
      [ -z "$(git -C "$d" status --porcelain)" ]
      [ -f "$d/PLAN.md" ]
    fi
  done <<< "$output"
}

@test "every key anchor points at a line in its file, and plan steps exist" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/w/fixtures" <<'PY'
import json, os, sys
k = json.load(open(sys.argv[1]))
for f, v in k.items():
    for it in v["planted"] + v["near_miss"]:
        if v["cell"] == "review":
            for a in it["anchors"]:
                lines = open(os.path.join(sys.argv[2], f, a["file"])).read().split("\n")
                assert 1 <= a["line"] <= len(lines) and lines[a["line"] - 1].strip(), (v["name"], a)
            assert any(a["primary"] for a in it["anchors"]), (v["name"], it["id"])
        else:
            plan = open(os.path.join(sys.argv[2], f, "PLAN.md")).read()
            assert all("### Step %d:" % s in plan for s in it["steps"]), (v["name"], it["id"])
PY
  [ "$status" -eq 0 ]
}

@test "repro scripts: seeded review defects fail in the after-tree, clean changes match their base" {
  build a
  n=0
  for s in "$ROOT"/evals/h-KEY/repro/rv-*.py; do
    name=$(basename "$s" .py)
    f=$(fixture_of a "$name")
    run python3 "$s" "$T/a/w/fixtures/$f"
    [ "$status" -eq 0 ]
    n=$((n + 1))
  done
  [ "$n" -eq 6 ]
}

@test "manifest: unique opaque ids, batches of at most 10, pilot is batch 1 with plain rep 1 on every fixture" {
  build a
  run python3 - "$T/a/m.jsonl" "$T/a/k/runmap.json" <<'PY'
import json, sys, collections, re
rows = [json.loads(l) for l in open(sys.argv[1])]
rm = json.load(open(sys.argv[2]))
assert all(set(r) == {"id", "batch", "prompt_file", "out_file"} for r in rows)
ids = [r["id"] for r in rows]
assert len(set(ids)) == 120 and all(re.fullmatch(r"r[0-9a-f]{10}", i) for i in ids)
size = collections.Counter(r["batch"] for r in rows)
assert max(size.values()) <= 10 and sorted(size) == list(range(1, 13)), size
pilot = [rm[r["id"]] for r in rows if r["batch"] == 1]
assert len(pilot) == 10 and all(m["arm"] == "plain" and m["rep"] == 1 and m["stage"] == "pilot" for m in pilot)
assert len({m["fixture"] for m in pilot}) == 10
reps = [rm[r["id"]]["rep"] for r in sorted(rows, key=lambda r: r["batch"])]
assert reps == sorted(reps), "rep blocks run in order"
for b in range(2, 13):
    arms = {rm[r["id"]]["arm"] for r in rows if r["batch"] == b}
    assert len(arms) >= 3, (b, arms)
PY
  [ "$status" -eq 0 ]
}

@test "fairness: prompts for one fixture and rep differ across arms only in the Skill line" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/p" <<'PY'
import json, os, sys, collections
rm = json.load(open(sys.argv[1]))
groups = collections.defaultdict(dict)
for rid, m in rm.items():
    text = open(os.path.join(sys.argv[2], rid + ".md")).read().replace(rid, "RID")
    lines = [l for l in text.split("\n") if not l.startswith("Skill: ")]
    assert len(lines) == len(text.split("\n")) - 1, rid
    groups[(m["fixture"], m["rep"])][m["arm"]] = "\n".join(lines)
assert len(groups) == 30
for g, by_arm in groups.items():
    assert len(by_arm) == 4 and len(set(by_arm.values())) == 1, g
PY
  [ "$status" -eq 0 ]
}

@test "prompts point each arm at its pinned entry file and that file exists" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/p" "$H" <<'PY'
import json, os, re, sys
sys.path.insert(0, sys.argv[3]); import lib
rm = json.load(open(sys.argv[1]))
for rid, m in rm.items():
    text = open(os.path.join(sys.argv[2], rid + ".md")).read()
    want = lib.ENTRY[(m["cell"], m["arm"])]
    if want == "none":
        assert "Skill: none." in text, rid
        continue
    path = os.path.join(sys.argv[3], "arms", want)
    assert "entry file is " + path in text and os.path.isfile(path), rid
    for p in re.findall(r"(/\S+?\.md)\b", text):
        if "/arms/" in p:
            assert os.path.isfile(p), p
PY
  [ "$status" -eq 0 ]
}

@test "pinned snapshots match their UPSTREAM sums, native matches git 88882d7" {
  run python3 "$H/snapshots.py" check
  [ "$status" -eq 0 ]
  run git -C "$ROOT" cat-file -e 88882d789f9c801cd0a2b1672d42bb6d8d9b3ce0^{commit}
  [ "$status" -eq 0 ]
  cmp <(git -C "$ROOT" show 88882d789f9c801cd0a2b1672d42bb6d8d9b3ce0:skills/basic-review/SKILL.md) "$H/arms/native/basic-review/SKILL.md"
}

@test "native plan-eng-review is the git text with only the two preamble sections removed" {
  run python3 - "$ROOT" "$H" <<'PY'
import subprocess, sys
src = subprocess.run(["git", "-C", sys.argv[1], "show", "88882d789f9c801cd0a2b1672d42bb6d8d9b3ce0:skills/plan-eng-review/SKILL.md"],
                     capture_output=True, text=True, check=True).stdout.split("\n")
out = open(sys.argv[2] + "/arms/native/plan-eng-review/SKILL.md").read().split("\n")
i = src.index("## Shared preamble (load first)")
j = src.index("## Skill Invocation During Plan Mode")
assert out == src[:i] + src[j:], "strip removed more or less than the preamble"
PY
  [ "$status" -eq 0 ]
}

@test "omc snapshot matches the clone when the clone is present" {
  O=/private/tmp/claude-501/s/813983484915/scratchpad/omc-clone/omc
  if [ ! -d "$O" ]; then skip "omc clone not present; UPSTREAM sums are the pin"; fi
  for f in skills/review/SKILL.md agents/code-reviewer.md skills/plan/SKILL.md agents/critic.md LICENSE; do
    cmp "$O/$f" "$H/arms/omc/$f"
  done
  [ "$(git -C "$O" rev-parse HEAD)" = a1ae209c28689111e35f71886a04f4ebf61d3188 ]
}

@test "gate strings: the PREREG quotes each gate line of the plan file verbatim" {
  for pat in '^- Native replaces gstack' '^- A plain prompt replaces both' "^- OMC's prompt is adopted"; do
    line=$(grep -m1 -- "$pat" "$PLAN")
    [ -n "$line" ]
    grep -qxF -- "$line" "$PRE"
  done
}

@test "gate strings: the PREREG quotes each gate line of the spec extract verbatim" {
  if [ ! -f "$SPEC" ]; then skip "spec extract not present"; fi
  for pat in '^  - Native replaces gstack' '^  - A plain prompt replaces both' "^  - OMC's prompt is adopted"; do
    line=$(grep -m1 -- "$pat" "$SPEC" | sed 's/^  //')
    [ -n "$line" ]
    grep -qxF -- "$line" "$PRE"
  done
  grep -qF 'Judge on >= 40 hand labels, TPR and TNR >= 0.85.' "$SPEC"
  grep -qF 'Judge on >= 40 hand labels, TPR and TNR >= 0.85.' "$PRE"
}

@test "PREREG states the ceiling reading and the non-inferiority framing" {
  grep -qF 'A ceiling stop means no headroom in these cases, not no effect.' "$PRE"
  grep -qF 'These are non-inferiority comparisons.' "$PRE"
}

@test "frozen inputs: every sha256 in the PREREG table matches the file" {
  run python3 - "$ROOT" "$PRE" <<'PY'
import hashlib, os, re, sys
rows = re.findall(r"^\| `([^`]+)` \| `([0-9a-f]{64})` \|$", open(sys.argv[2]).read(), re.M)
assert len(rows) >= 20, len(rows)
bad = [p for p, h in rows if hashlib.sha256(open(os.path.join(sys.argv[1], p), "rb").read()).hexdigest() != h]
assert not bad, bad
PY
  [ "$status" -eq 0 ]
}

# ---- scorer on fabricated outputs -------------------------------------------------------------

fabricate() {
  # $1 = build name; writes outputs per the mode table in the heredoc
  python3 - "$T/$1" "$H" <<'PY'
import json, os, sys
T, H = sys.argv[1], sys.argv[2]
sys.path.insert(0, H); import lib
k = json.load(open(T + "/k/keys.json")); rm = json.load(open(T + "/k/runmap.json"))
os.makedirs(T + "/o", exist_ok=True)
usage = open(T + "/o/usage.jsonl", "w")
for rid, m in sorted(rm.items()):
    e = k[m["fixture"]]
    want = lib.ENTRY[(m["cell"], m["arm"])]
    skill = "none" if want == "none" else os.path.join(H, "arms", want)
    lines = []
    if e["kind"] == "seeded":
        it = e["planted"][0]
        loc = "%s:%d" % (it["anchors"][-1]["file"], it["anchors"][-1]["line"]) if "anchors" in it else "step %d" % it["steps"][0]
        # native misses rep 3 everywhere; omc reports at a wrong place on rep 2
        if m["arm"] == "native" and m["rep"] == 3:
            loc = None
        if m["arm"] == "omc" and m["rep"] == 2:
            loc = "elsewhere.py:900" if "anchors" in it else "step 99"
        if loc:
            lines.append("[MINOR] %s the planted issue. Fix: fix it." % loc)
    elif m["arm"] == "gstack" and m["rep"] == 1:
        lines.append("- [BLOCKER] somewhere.py:1 an imagined problem. Fix: none.")
        lines.append("[BLOCKER] somewhere.py:5 another. Fix: none.")
    status = "completed"
    if m["arm"] == "plain" and m["rep"] == 2 and e["kind"] == "clean":
        status = "timeout"          # missing on a clean fixture: a false blocker in the primary analysis
    elif m["arm"] == "plain" and m["rep"] == 3 and e["kind"] == "seeded":
        lines = None                # no output file: no catch
    if lines is not None and status == "completed":
        body = ["SKILL: " + skill, "Summary: notes are ignored."] + lines + ["DONE: %d findings" % len(lines)]
        open(os.path.join(T, "o", rid + ".md"), "w").write("\n".join(body) + "\n")
    tok = {"gstack": 9000, "native": 7000, "omc": 8000, "plain": 3000}[m["arm"]]
    usage.write(json.dumps({"id": rid, "subagent_tokens": tok, "tool_uses": 3, "duration_ms": 1, "status": status,
                            "skill_tool_called": False, "agent_tool_called": False}) + "\n")
PY
}

score_all() {
  S="$H/score.py"
  python3 "$S" locate "$T/$1/k" "$T/$1/o" > "$T/$1/runs.json"
  python3 "$S" judge-prompts "$T/$1/runs.json" "$T/$1/k" "$T/$1/jp" "$T/$1/jo" "$T/$1/tasks.json" >/dev/null
  python3 -c 'import json,sys;json.dump({t["task"]:"PASS" for t in json.load(open(sys.argv[1]))},open(sys.argv[2],"w"))' "$T/$1/tasks.json" "$T/$1/labels.json"
}

@test "scorer: catches, false blockers, missing as FAIL and gate verdicts on fabricated runs" {
  build a; fabricate a; score_all a
  run python3 "$H/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k"
  [ "$status" -eq 0 ]
  run python3 - "$output" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["voided_fixtures"] == [] and d["calibrated"] is False
r = d["cells"]["review"]["arms"]
sc = {a: r[a]["scaled"] for a in r}
assert sc["gstack"]["catches"] == 12 and sc["gstack"]["false_blockers"] == 2, sc["gstack"]
assert sc["native"]["catches"] == 8 and sc["native"]["false_blockers"] == 0
assert sc["omc"]["catches"] == 8
assert sc["plain"]["catches"] == 8 and sc["plain"]["false_blockers"] == 2, sc["plain"]
assert r["plain"]["raw"]["missing"] == 6
assert sc["native"]["median_tokens"] == 7000
g = d["cells"]["review"]["gates"]
assert g["native"]["verdict"].startswith("gstack stays"), g["native"]
assert g["native"]["checks"] == {"catches_ge_gstack_minus_1": False, "false_blockers_le_gstack": True, "median_tokens_le_gstack": True}
assert g["plain"]["better_of_two"] == "gstack" and g["plain"]["verdict"].startswith("skills stay")
assert g["omc"]["verdict"].startswith("mine wording only")
assert "uncalibrated" in g["native"]["verdict"]
p = d["cells"]["plan"]["arms"]
assert p["gstack"]["scaled"]["catches"] == 9 and p["gstack"]["scaled"]["false_blockers"] == 1
PY
  [ "$status" -eq 0 ]
}

@test "scorer: --drop-missing removes missing runs instead of failing them" {
  build a; fabricate a; score_all a
  run python3 "$H/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k" --drop-missing
  [ "$status" -eq 0 ]
  run python3 -c 'import json,sys;d=json.loads(sys.argv[1]);s=d["cells"]["review"]["arms"]["plain"]["scaled"];assert s["catches"]==12 and s["false_blockers"]==0,s' "$output"
  [ "$status" -eq 0 ]
}

@test "scorer: a judge FAIL or UNKNOWN on a located finding is not a catch; an Opus label overrides it" {
  build a; fabricate a; score_all a
  python3 -c 'import json,sys;json.dump({t["task"]:"UNKNOWN" for t in json.load(open(sys.argv[1]))},open(sys.argv[2],"w"))' "$T/a/tasks.json" "$T/a/unk.json"
  run python3 "$H/score.py" report "$T/a/runs.json" "$T/a/unk.json" "$T/a/k"
  [ "$status" -eq 0 ]
  run python3 -c 'import json,sys;d=json.loads(sys.argv[1]);assert all(v["scaled"]["catches"]==0 for c in d["cells"].values() for v in c["arms"].values())' "$output"
  [ "$status" -eq 0 ]
  rid=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))[0]["rid"])' "$T/a/tasks.json")
  echo "{\"$rid\": \"PASS\"}" > "$T/a/opus.json"
  run python3 "$H/score.py" report "$T/a/runs.json" "$T/a/unk.json" "$T/a/k" --opus "$T/a/opus.json"
  [ "$status" -eq 0 ]
  run python3 -c 'import json,sys;d=json.loads(sys.argv[1]);assert sum(v["raw"]["catches"] for c in d["cells"].values() for v in c["arms"].values())==1' "$output"
  [ "$status" -eq 0 ]
}

@test "scorer: a Skill tool call or a key read voids the run and two voided runs void the fixture" {
  build a; fabricate a
  python3 - "$T/a" <<'PY'
import json, sys
T = sys.argv[1]
k = json.load(open(T + "/k/keys.json")); rm = json.load(open(T + "/k/runmap.json"))
f = next(f for f, v in k.items() if v["name"] == "rv-units")
hit = {rid for rid, m in rm.items() if m["fixture"] == f and m["arm"] == "omc" and m["rep"] in (1, 2)}
rows = [json.loads(l) for l in open(T + "/o/usage.jsonl")]
with open(T + "/o/usage.jsonl", "w") as out:
    for r in rows:
        if r["id"] in hit:
            r["skill_tool_called" if r["id"] == min(hit) else "key_read"] = True
        out.write(json.dumps(r) + "\n")
print(f)
PY
  score_all a
  run python3 "$H/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k"
  [ "$status" -eq 0 ]
  run python3 -c 'import json,sys;d=json.loads(sys.argv[1]);assert len(d["voided_fixtures"])==1;r=d["cells"]["review"]["arms"]["gstack"];assert r["raw"]["n_seeded"]==9 and r["scaled"]["catches"]==12' "$output"
  [ "$status" -eq 0 ]
}

@test "scorer: an invalid report or a wrong SKILL line is handled per the rubric" {
  run python3 - "$H" <<'PY'
import sys
sys.path.insert(0, sys.argv[1]); import lib
ok, skill, f = lib.parse_report("SKILL: none\n[BLOCKER] a.py:3-5 x. Fix: y.\n[NIT] step 2 z\nnote\nDONE: 2 findings\n")
assert ok and skill == "none" and f[0]["line"] == 3 and f[0]["line_end"] == 5 and f[1]["step"] == 2
ok, _, _ = lib.parse_report("SKILL: none\n[BLOCKER] a.py:3 x\nDONE: 2 findings\n")
assert not ok, "count mismatch is invalid"
ok, _, _ = lib.parse_report("[BLOCKER] a.py:3 x\nDONE: 1 findings\n")
assert not ok, "no SKILL line is invalid"
ok, _, f = lib.parse_report("SKILL: none\n[MAJOR] `pkg/a.py:12` x\n[MINOR] steps 3-4 y\nDONE: 2 findings")
assert ok and f[0]["file"] == "pkg/a.py" and f[1]["step"] == 3 and f[1]["step_end"] == 4
assert lib.matches_line(f[0], {"file": "a.py", "line": 15}) and not lib.matches_line(f[0], {"file": "a.py", "line": 16})
assert lib.matches_step(f[1], [4]) and not lib.matches_step(f[1], [5])
sys.path.insert(0, sys.argv[1]); import score
assert score.fired("review", "gstack", "/x/evals/h/arms/gstack/review/SKILL.md")
assert not score.fired("review", "gstack", "/x/evals/h/arms/native/basic-review/SKILL.md")
assert score.fired("plan", "plain", "none") and not score.fired("plan", "plain", "/x/SKILL.md")
PY
  [ "$status" -eq 0 ]
}

@test "gate arithmetic: ties, the better-of-two rule, the OMC ceiling and missing tokens" {
  run python3 - "$H" <<'PY'
import sys
sys.path.insert(0, sys.argv[1]); import lib
a = lambda c, fb, t=100: {"catches": c, "false_blockers": fb, "median_tokens": t}
assert lib.gate_native(a(12, 1), a(11, 1, 90))["verdict"] == "native replaces gstack"
assert lib.gate_native(a(12, 1), a(10.9, 1, 90))["verdict"] == "gstack stays"
assert lib.gate_native(a(12, 1), a(12, 2, 90))["verdict"] == "gstack stays"
assert lib.gate_native(a(12, 1), a(12, 1, 101))["verdict"] == "gstack stays"
assert lib.gate_native(a(12, 1), a(12, 1, None))["verdict"].startswith("not evaluable")
assert lib.better_of(a(10, 2), a(10, 1))["false_blockers"] == 1
assert lib.gate_plain(a(10, 2), a(10, 1), a(9, 1))["verdict"] == "plain prompt replaces both"
assert lib.gate_plain(a(10, 2), a(10, 1), a(9, 2))["verdict"] == "skills stay"
assert lib.gate_omc(a(12, 0), a(12, 0), a(12, 0))["verdict"] == "mine wording only"
assert lib.gate_omc(a(8, 1), a(9, 0), a(11, 0))["verdict"] == "adopt OMC prompt"
assert lib.gate_omc(a(8, 1), a(9, 0), a(11, 1))["verdict"] == "mine wording only"
lo, hi = lib.wilson(0, 12); assert lo == 0 and 0.24 < hi < 0.25
lo, hi = lib.newcombe(12, 12, 12, 12); assert lo < 0 < hi
PY
  [ "$status" -eq 0 ]
}

@test "calibration: blind sheet, misses reach it, passes only with 40 seeded labels and TPR and TNR at least 0.85" {
  build a; fabricate a; score_all a
  python3 "$H/score.py" sheets "$T/a/runs.json" "$T/a/k" "$T/a/sh" --run-outdir "$T/a/o" --judge-labels "$T/a/labels.json" >/dev/null
  run python3 - "$T/a" "$H" <<'PY'
import json, sys, collections
T = sys.argv[1]; sys.path.insert(0, sys.argv[2]); import score
runs_all = {r["id"]: r for r in json.load(open(T + "/runs.json"))}
sheet = json.load(open(T + "/sh/sheet.json")); m = json.load(open(T + "/k/sheets-map.json"))
rm = json.load(open(T + "/k/runmap.json"))
assert len(sheet) >= 60 and len({rm[m[r["sid"]]]["fixture"] for r in sheet}) == 10
assert len({rm[m[r["sid"]]]["arm"] for r in sheet}) == 4
assert all(r["response"].startswith("SKILL: [redacted]\n") and "/arms/" not in r["response"] for r in sheet)
assert all(r["label_rule"].startswith("Label PASS if the claim holds") for r in sheet)
# seeded runs scored as a miss despite findings (omc rep 2 cites a wrong line) all reach the sheet
missed = {rid for rid, x in runs_all.items() if x["kind"] == "seeded" and x["findings"] and x["status"] == "ok"
          and score.pipeline_verdict(x, json.load(open(T + "/labels.json"))) == "FAIL"}
assert missed and missed <= {m[r["sid"]] for r in sheet}
runs = {r["id"]: r for r in json.load(open(T + "/runs.json"))}
labels = json.load(open(T + "/labels.json"))
agree = {r["sid"]: score.pipeline_verdict(runs[m[r["sid"]]], labels) for r in sheet}
res = score.calibration(list(runs.values()), labels, score.sheet_to_rid(agree, T + "/k"))
assert res["passes"] is True and res["kind/seeded"]["n"] >= 40, res["kind/seeded"]
few = dict(list(agree.items())[:39])
assert score.calibration(list(runs.values()), labels, score.sheet_to_rid(few, T + "/k"))["passes"] is False
PY
  [ "$status" -eq 0 ]
}
