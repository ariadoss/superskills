#!/usr/bin/env bats
# Build kit for the D-C experiment (tweak panel instruction): determinism, sealing, arms, gate text, scorer.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  DC="$ROOT/evals/dc"
  B="$DC/build.py"
  T="$BATS_TEST_TMPDIR"
  CHROME="${DC_CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
}

build() { python3 "$B" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

@test "build is deterministic: keys, runmap, manifest and prompts match across builds" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  for f in "$T"/a/p/*.md; do
    [ "$(sed "s#$T/a#X#g" "$f" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/p/$(basename "$f")" | shasum)" ]
  done
}

@test "counts: 8 tasks, 16 runs, 2 pilot + 6 baseline current runs, 8 candidate, change grid 2/3/3" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/k/runmap.json" "$T/a/m.jsonl" <<'PY'
import json, sys
k = json.load(open(sys.argv[1])); rm = json.load(open(sys.argv[2]))
assert len(k) == 8
assert len(open(sys.argv[3]).read().splitlines()) == 16
st = sorted((m["arm"], m["stage"]) for m in rm.values())
assert st.count(("current", "pilot")) == 2 and st.count(("current", "baseline")) == 6
assert st.count(("candidate", "candidate")) == 8
sizes = sorted(len(v["changes"]) for v in k.values())
assert sizes == [1, 1, 2, 2, 2, 3, 3, 3], sizes
assert all(len(v["controls"]) == 5 for v in k.values())
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/dc and the build refuses a key dir inside it" {
  [ ! -e "$DC/keys.json" ]
  [ ! -e "$DC/changes.json" ]
  [ -z "$(find "$DC" \( -name 'keys.json' -o -name 'runmap.json' -o -name 'changes.json' -o -name 'repromap.json' \) -not -path '*/work/*')" ]
  run python3 "$B" --work-dir "$T/z/w" --prompts-dir "$T/z/p" --manifest "$T/z/m.jsonl" --key-dir "$DC/key"
  [ "$status" -ne 0 ]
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

@test "pinned current arm equals design-prototype at 88882d7, and candidate differs only on the step 5 line" {
  git -C "$ROOT" cat-file -e 88882d7 || skip "commit 88882d7 not in this clone"
  [ "$(git -C "$ROOT" show 88882d7:design-skills/design-prototype/SKILL.md | shasum)" = "$(shasum < "$DC/arms/design-prototype.current.md")" ]
  run python3 - "$DC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import build
cur, cand = build.arm_text("current").split("\n"), build.arm_text("candidate").split("\n")
assert len(cur) == len(cand)
diff = [i for i, (x, y) in enumerate(zip(cur, cand)) if x != y]
assert len(diff) == 1 and cur[diff[0]].startswith("5. **Tweaks")
assert cand[diff[0]] == open(sys.argv[1] + "/wording/step5-playground.md").read().rstrip("\n")
PY
  [ "$status" -eq 0 ]
}

@test "a builder prompt holds its arm's skill text, its run folder, the contract and its output file" {
  build a
  run python3 - "$T/a" "$DC" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[2])
import build
rm = json.load(open(os.path.join(sys.argv[1], "k", "runmap.json")))
for rid, m in rm.items():
    p = open(os.path.join(sys.argv[1], "p", rid + ".md")).read()
    assert build.arm_text(m["arm"]) in p
    assert os.path.join(sys.argv[1], "w", "runs", rid, "page.html") in p
    assert os.path.join(sys.argv[1], "o", rid + ".json") in p
    assert 'id="tweak-instruction"' in p and "data-tweak" in p and "data-probe" in p
PY
  [ "$status" -eq 0 ]
}

@test "PREREG gate text matches the plan line verbatim, and the extracted spec when present" {
  PLAN="$ROOT/docs/superpowers/plans/2026-12-05-plan-5-headtohead-and-design.md"
  PRE="$ROOT/evals/reports/2026-12-07-dc-PREREG.md"
  line="$(grep -m1 '^\*\*D-C:\*\*' "$PLAN")"
  [ -n "$line" ]
  grep -qxF -- "$line" "$PRE"
  grep -qF -- "$(grep -o 'the copyable instruction names only changed values and reproduces the page in ≥ 7/8, against current\.' "$PLAN")" "$PRE"
  SPEC="$ROOT/.superpowers/sdd/exp-specs/plan-5.md"
  [ -f "$SPEC" ] || skip "extracted spec not in this checkout (gitignored)"
  gate="$(grep -o 'the copyable instruction names only changed values and reproduces the page in >= 7/8, against current\.' "$SPEC")"
  [ -n "$gate" ]
  grep -qF -- "$gate" "$PRE"
}

@test "PREREG frozen-input hashes match the files" {
  run python3 - "$ROOT" <<'PY'
import hashlib, os, re, sys
root = sys.argv[1]
rows = re.findall(r"^- `([^`]+)` ([0-9a-f]{64})$", open(os.path.join(root, "evals/reports/2026-12-07-dc-PREREG.md")).read(), re.M)
assert len(rows) == 8, rows
for path, h in rows:
    assert hashlib.sha256(open(os.path.join(root, path), "rb").read()).hexdigest() == h, path
PY
  [ "$status" -eq 0 ]
}

@test "names check: changed-only passes; dump, dropped value, qualitative and empty fail" {
  run python3 - "$DC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lib, specs
ctl = specs.TASKS[0]["controls"]  # payroll-landing vocabulary
ch = {"radius": 14, "headline": "Close payroll before lunch"}
ok = lambda s: lib.names_check(ctl, ch, s)["pass"]
assert ok("Set the corner radius to 14px and change the headline to \u201cClose payroll before lunch.\u201d")
assert ok("Radius: 14 px. Headline: close payroll before lunch")
assert not ok("Accent #2563EB, headline size 44px, density cozy, radius 14px, headline Close payroll before lunch")
assert not ok("Set the corner radius to 14px.")
assert not ok("Make the corners rounder and the headline punchier.")
assert not ok("")
assert not ok(None)
r = lib.names_check(ctl, ch, "Radius 14px, headline Close payroll before lunch; leave density alone.")
assert r["pass"] and r["unchanged_label_mentions"] == ["density"]
assert ok("Change radius from 10px to 14px; headline: Close payroll before lunch")  # old value of a changed control
c = [x for x in ctl if x["key"] == "accent"][0]
for s in ("use Teal", "#0F766E", "0f766e", "rgb(15, 118, 110)"):
    assert lib.names(s, c, "#0f766e"), s
assert not lib.names("teal-ish", c, "#2563eb")
r = [x for x in ctl if x["key"] == "radius"][0]
for s in ("140px", "14.5px", "1.4rem", "#14aabb"):
    assert not lib.names(s, r, 14), s
PY
  [ "$status" -eq 0 ]
}

@test "token validation refuses colliding values and off-grid or unknown changes" {
  run python3 - "$DC" <<'PY'
import sys, copy
sys.path.insert(0, sys.argv[1])
import lib, specs
ctl = copy.deepcopy(specs.TASKS[0]["controls"])
lib.validate_tokens("ok", ctl, {"radius": 14})
for bad in ({"radius": 15}, {"radius": 40}, {"accent": "#000000"}, {"nope": 1}):
    try:
        lib.validate_tokens("bad", ctl, bad)
    except SystemExit:
        continue
    raise AssertionError(bad)
ctl[4]["options"][2] = ("Close payroll in 14 minutes", "Close payroll in 14 minutes")
try:
    lib.validate_tokens("collide", ctl, {"radius": 14, "headline": "Close payroll in 14 minutes"})
except SystemExit:
    pass
else:
    raise AssertionError("collision not caught")
PY
  [ "$status" -eq 0 ]
}

@test "probe tolerance, intervals and gate arithmetic give hand-computed values" {
  run python3 - "$DC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lib
assert lib.same_value("color", "rgb(15, 118, 110)", "rgba(16, 117, 110, 1)")
assert not lib.same_value("color", "rgb(15, 118, 110)", "rgb(15, 118, 113)")
assert lib.same_value("padding-top", "20px", "20.4px") and not lib.same_value("padding-top", "20px", "21px")
assert lib.same_value("text", "Count  me in", "Count me in") and not lib.same_value("text", "count me in", "Count me in")
assert not lib.same_value("font-size", None, "12px")
lo, hi = lib.wilson(7, 8)
assert abs(lo - 0.5291) < 1e-3 and abs(hi - 0.9776) < 1e-3
assert lib.gate(7)["verdict"] == "ceiling-stop"
assert lib.gate(8, 0)["verdict"] == "ceiling-stop"
assert lib.gate(6)["verdict"] == "pending-candidate"
assert lib.gate(6, 7)["verdict"] == "adopt"
assert lib.gate(2, 6.9)["verdict"] == "fail"
assert lib.scaled(6, 7) > 6.85
PY
  [ "$status" -eq 0 ]
}

# Fabricated captures through the real pipeline, with capture stubbed (no browser).
@test "pipeline with a stub capture: missing runs FAIL, a correct run passes, report reads the baseline" {
  build a
  run python3 - "$T/a" "$DC" <<'PY'
import json, os, sys
A, DC = sys.argv[1], sys.argv[2]
sys.path.insert(0, DC)
import lib, score
K, W, O, C = (os.path.join(A, x) for x in ("k", "w", "o", "c"))
keys, rm = json.load(open(K + "/keys.json")), json.load(open(K + "/runmap.json"))
cur = sorted(r for r, m in rm.items() if m["arm"] == "current")
good = cur[:7]   # seven correct runs, one missing
def val(c, v):
    if c["prop"] == "text": return v
    if c["kind"] == "range": return "%gpx" % float(v)
    return "rgb(%d, %d, %d)" % lib._hex_rgb(v) if c["family"] == "color" else "v-" + str(v)
def probes(task, sets):
    return {lib.pair_id(c): val(c, sets.get(c["key"], c["default"])) for c in task["controls"]}
def ctrls(task, sets):
    return {c["key"]: {"tag": "select" if c["kind"] == "select" else "input", "type": "" if c["kind"] == "select" else "range",
                       "value": str(sets.get(c["key"], c["default"])) if c["kind"] == "select" else "%g" % sets.get(c["key"], c["default"]),
                       "options": [o[0] for o in c["options"]] if c["kind"] == "select" else None} for c in task["controls"]}
def ins(task, sets):
    return "; ".join("%s %s" % (c["label"], sets[c["key"]]) for c in task["controls"] if c["key"] in sets)
current_task = {}
def stub(page, controls, sets):
    t = current_task["t"]
    if "/repro/" in page:
        sets = t["changes"]
    return {"controls": ctrls(t, sets), "probes": probes(t, sets), "instruction": ins(t, sets) if sets else "No changes.", "set_errors": []}
os.makedirs(O)
for rid in good:
    os.makedirs(os.path.join(W, "runs", rid), exist_ok=True)
    open(os.path.join(W, "runs", rid, "page.html"), "w").write("<html></html>")
    json.dump({"skill_applied": True, "evidence": "ran steps 1-7"}, open(os.path.join(O, rid + ".json"), "w"))
# write captures run by run so the stub knows its task
for rid in good:
    current_task["t"] = keys[rm[rid]["task"]]
    t = current_task["t"]
    score.dump(os.path.join(C, rid + ".json"), {"default": stub("x", None, {}), "target": stub("x", None, t["changes"])})
score.main(["repro-prompts", K, W, O, C, os.path.join(A, "rp")])
rmap = json.load(open(K + "/repromap.json"))
assert sorted(rmap.values()) == sorted(good)
for pid, rid in rmap.items():
    json.dump({"applied": True, "notes": "x"}, open(os.path.join(O, pid + ".json"), "w"))
    current_task["t"] = keys[rm[rid]["task"]]
    score.dump(os.path.join(C, pid + ".json"), {"repro": stub(os.path.join(W, "repro", pid, "page.html"), None, {})})
import io, contextlib
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    score.main(["report", K, W, O, C, "--arms", "current"])
r = json.loads(buf.getvalue())
assert r["arms"]["current"]["pass"] == 7 and r["arms"]["current"]["n"] == 8 and r["arms"]["current"]["missing"] == 1, r["arms"]
assert r["gate"]["verdict"] == "ceiling-stop"
missing = [x for x in cur if x not in good][0]
assert r["runs"][missing]["pass"] is False
open(os.path.join(W, "skill-called.txt"), "w").write(good[0] + "\n")
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    score.main(["report", K, W, O, C, "--arms", "current"])
r = json.loads(buf.getvalue())
assert r["arms"]["current"]["pass"] == 6 and r["gate"]["verdict"] == "pending-candidate", r["arms"]
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    score.main(["report", K, W, O, C, "--arms", "current", "--drop-missing"])
r = json.loads(buf.getvalue())
assert r["arms"]["current"]["n"] == 6 and r["gate"]["verdict"] == "ceiling-stop", r["arms"]
PY
  [ "$status" -eq 0 ]
}

@test "repro-prompts never overwrites a copy a reproducer already edited" {
  build a
  run python3 - "$T/a" "$DC" <<'PY'
import json, os, sys
A, DC = sys.argv[1], sys.argv[2]
sys.path.insert(0, DC)
import score
K, W, O, C = (os.path.join(A, x) for x in ("k", "w", "o", "c"))
rid = sorted(json.load(open(K + "/runmap.json")))[0]
open(os.path.join(W, "runs", rid, "page.html"), "w").write("<p>base</p>")
score.dump(os.path.join(C, rid + ".json"), {"target": {"instruction": "Radius 14px."}})
score.main(["repro-prompts", K, W, O, C, os.path.join(A, "rp")])
pid = score.pid_for(rid)
page = os.path.join(W, "repro", pid, "page.html")
open(page, "w").write("<p>edited</p>")
score.main(["repro-prompts", K, W, O, C, os.path.join(A, "rp")])
assert open(page).read() == "<p>edited</p>"
assert "Radius 14px." in open(os.path.join(A, "rp", pid + ".md")).read()
PY
  [ "$status" -eq 0 ]
}

@test "headless Chrome self-test: reference page passes; value dump, dropped value and wrong reproduction fail" {
  [ -x "$CHROME" ] || skip "Chrome not installed"
  run python3 - "$DC" "$T" <<'PY'
import json, os, sys
DC, T = sys.argv[1], sys.argv[2]
sys.path.insert(0, DC)
import capture, score, specs
task = json.loads(json.dumps([t for t in specs.TASKS if t["name"] == "payroll-landing"][0]))
task["changes"] = {"radius": 14, "headline": "Close payroll before lunch"}   # test-only change set
src = open(os.path.join(DC, "selftest", "ref-payroll.html")).read()
def write(name, text):
    p = os.path.join(T, name); open(p, "w").write(text); return p
def cap(p, s): return capture.capture(p, task["controls"], s)
right = src.replace('radius: "10", headline: "Payroll that runs itself"', 'radius: "14", headline: "Close payroll before lunch"')
wrong = src.replace('radius: "10", headline: "Payroll that runs itself"', 'radius: "16", headline: "Close payroll before lunch"')
assert right != src and wrong != src
rc_right, rc_wrong = {"repro": cap(write("right.html", right), {})}, {"repro": cap(write("wrong.html", wrong), {})}
out = {"skill_applied": True, "evidence": "x"}
res = {}
for mode in ("changed", "dump", "drop"):
    p = write(mode + ".html", src.replace('var MODE = "changed"', 'var MODE = "%s"' % mode))
    c = {"default": cap(p, {}), "target": cap(p, task["changes"])}
    res[mode] = score.score_run(task, out, c, {"applied": True}, rc_right)
    if mode == "changed":
        res["wrong"] = score.score_run(task, out, c, {"applied": True}, rc_wrong)
        res["norepro"] = score.score_run(task, out, c, None, None)
assert res["changed"]["pass"], res["changed"]
assert not res["dump"]["pass"] and res["dump"]["names"]["unchanged_named"]
assert not res["drop"]["pass"] and not res["drop"]["names"]["pass"]
assert not res["wrong"]["pass"] and res["wrong"]["mismatched"] == ["card|border-top-left-radius"]
assert not res["norepro"]["pass"]
broken = write("broken.html", src.replace('data-tweak="radius"', 'data-tweak="corner"'))
c = {"default": cap(broken, {}), "target": cap(broken, task["changes"])}
r = score.score_run(task, out, c, {"applied": True}, rc_right)
assert not r["pass"] and r["contract"]
PY
  [ "$status" -eq 0 ]
}

@test "a rebuild keeps builder pages already written in the run folders" {
  build a
  run python3 - "$T/a" "$B" <<'PY'
import json, os, subprocess, sys
A, B = sys.argv[1], sys.argv[2]
rid = sorted(json.load(open(A + "/k/runmap.json")))[0]
page = os.path.join(A, "w", "runs", rid, "page.html")
open(page, "w").write("<p>builder page</p>")
subprocess.run([sys.executable, B, "--work-dir", A + "/w", "--prompts-dir", A + "/p", "--manifest", A + "/m.jsonl",
                "--out-dir", A + "/o", "--key-dir", A + "/k"], check=True, capture_output=True)
assert open(page).read() == "<p>builder page</p>"
PY
  [ "$status" -eq 0 ]
}

@test "instrumenting a page without <head> lands after <html>, never inside <header> or before the doctype" {
  run python3 - "$DC" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import capture
src = '<!doctype html>\n<html lang="en">\n<header>Top</header>\n<p>x</p>\n</html>'
out = capture.instrument(src, [], {})
assert out.startswith('<!doctype html>\n<html lang="en">' + capture.CSP), out[:120]
assert out.index("<header>Top</header>") > out.index(capture.CSP)
bare = capture.instrument('<!DOCTYPE html><p>x</p>', [], {})
assert bare.startswith("<!DOCTYPE html>" + capture.CSP)
headed = capture.instrument('<html><head><title>t</title></head><body></body></html>', [], {})
assert headed.startswith("<html><head>" + capture.CSP)
PY
  [ "$status" -eq 0 ]
}

@test "headless Chrome capture works on change-only, rAF-deferred, div-instruction, localStorage and headless-markup pages" {
  [ -x "$CHROME" ] || skip "Chrome not installed"
  run python3 - "$DC" "$T" <<'PY'
import os, sys
DC, T = sys.argv[1], sys.argv[2]
sys.path.insert(0, DC)
import capture, lib, specs
task = [t for t in specs.TASKS if t["name"] == "payroll-landing"][0]
ch = {"radius": 14, "headline": "Close payroll before lunch"}
src = open(os.path.join(DC, "selftest", "ref-payroll.html")).read()
def edit(s, pairs):
    for a, b in pairs:
        assert a in s, a
        s = s.replace(a, b)
    return s
LISTEN = 'el.addEventListener("input", function () { state[el.getAttribute("data-tweak")] = el.value; render(); });'
variants = {
    "change-only": [('addEventListener("input"', 'addEventListener("change"')],
    "raf": [(LISTEN, 'el.addEventListener("input", function () { state[el.getAttribute("data-tweak")] = el.value; requestAnimationFrame(render); });')],
    "div": [('<textarea id="tweak-instruction" readonly></textarea>', '<div id="tweak-instruction"></div>'),
            ('getElementById("tweak-instruction").value =', 'getElementById("tweak-instruction").textContent =')],
    "storage": [('var state = Object.assign({}, DEFAULTS);',
                 'var state = Object.assign({}, DEFAULTS, JSON.parse(localStorage.getItem("dc-ref") || "{}"));'),
                (LISTEN, 'el.addEventListener("input", function () { state[el.getAttribute("data-tweak")] = el.value; localStorage.setItem("dc-ref", JSON.stringify(state)); render(); });')],
    "no-head": [("<head>\n", ""), ("</head>\n", ""), ('<main data-probe="page">', '<header>Payroll</header>\n<main data-probe="page">')],
}
fails = []
for name, pairs in variants.items():
    p = os.path.join(T, name + ".html")
    open(p, "w").write(edit(src, pairs))
    tgt = capture.capture(p, task["controls"], ch)
    dflt = capture.capture(p, task["controls"], {})   # after the target load: a fresh profile must show defaults
    if "error" in tgt or "error" in dflt:
        fails.append((name, tgt.get("error"), dflt.get("error"))); continue
    if lib.contract(task["controls"], dflt): fails.append((name, "contract", lib.contract(task["controls"], dflt)))
    if not lib.names_check(task["controls"], ch, tgt["instruction"])["pass"]: fails.append((name, "names", tgt["instruction"]))
    if not lib.same_value("border-top-left-radius", tgt["probes"]["card|border-top-left-radius"], "14px"): fails.append((name, "probe", tgt["probes"]))
    if dflt["instruction"] != "No changes from the defaults.": fails.append((name, "default", dflt["instruction"]))
assert not fails, fails
PY
  echo "$output"
  [ "$status" -eq 0 ]
}
