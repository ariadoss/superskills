#!/usr/bin/env bats
# Build kit for the E.1 /trigger-eval pilot and the E.3 tool-eval mode: determinism, sealing, gates, graders.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  export K="$ROOT/evals/tev"
  T="$BATS_TEST_TMPDIR"
}

build() { python3 "$K/build.py" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --out-dir "$T/$1/o" --key-dir "$T/$1/k" --manifest "$T/$1/m.jsonl" >/dev/null; }
stage() { local d="$1"; shift; python3 "$K/stage.py" "$1" "${@:2}" --work-dir "$T/$d/w" --prompts-dir "$T/$d/p" --out-dir "$T/$d/o" --key-dir "$T/$d/k"; }

@test "build is deterministic: key, runmap, manifest and prompts match" {
  build a; build b
  cmp "$T/a/k/queries.json" "$T/b/k/queries.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  cmp "$T/a/k/cli-tasks.json" "$T/b/k/cli-tasks.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  [ "$(cat "$T"/a/p/*.md | sed "s#$T/a#X#g" | shasum)" = "$(cat "$T"/b/p/*.md | sed "s#$T/b#X#g" | shasum)" ]
}

@test "counts: 2 skills x 20 queries, 12 train and 8 held-out each, 120 baseline plus 6 tool-eval runs" {
  build a
  run python3 - "$T/a/k" "$T/a/m.jsonl" <<'PY'
import json, sys, os
q = json.load(open(os.path.join(sys.argv[1], "queries.json")))
assert sorted(q) == ["basic-review", "humanize"]
for s, d in q.items():
    assert len(d) == 20
    assert sum(r["split"] == "train" for r in d.values()) == 12
    held = [r for r in d.values() if r["split"] == "heldout"]
    assert len(held) == 8 and sum(r["label"] == "pos" for r in held) == 4
    assert sum(r["label"] == "pos" for r in d.values()) == 10
    cells = {(r["style"], r["length"]) for r in d.values()}
    assert len(cells) == 6
    train_cells = {(r["style"], r["length"]) for r in d.values() if r["split"] == "train"}
    assert len(train_cells) == 6
rm = json.load(open(os.path.join(sys.argv[1], "runmap.json")))
assert sum(m["kind"] == "route" for m in rm.values()) == 120
assert sum(m["kind"] == "cli" for m in rm.values()) == 6
assert len(open(sys.argv[2]).read().splitlines()) == 126
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/tev and the build refuses a key dir inside it" {
  [ ! -e "$K/queries.json" ]
  [ -z "$(find "$K" \( -name 'queries.json' -o -name 'runmap.json' -o -name 'cli-tasks.json' \) -not -path '*/work/*')" ]
  run python3 "$K/build.py" --work-dir "$T/z/w" --key-dir "$K/key" --no-runs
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

@test "a router prompt holds the catalog with the target description swapped, the query and its own out file" {
  build a
  run python3 - "$T/a" <<'PY'
import json, sys, os
sys.path.insert(0, os.environ["K"])
import lib
d = sys.argv[1]
rm = json.load(open(d + "/k/runmap.json"))
q = json.load(open(d + "/k/queries.json"))
cat = lib.load_catalog()
rid, m = next((r, m) for r, m in sorted(rm.items()) if m["kind"] == "route" and m["skill"] == "humanize")
text = open("%s/p/%s.md" % (d, rid)).read()
assert q["humanize"][m["query"]]["text"] in text
assert "%s/o/%s.json" % (d, rid) in text
assert text.count("\n- ") >= len(cat)
assert "- humanize: " + " ".join(cat["humanize"]["description"].split()) in text
for other in ("basic-review", "content-writer", "review"):
    assert "- %s: " % other in text
# the swap is real: render with a different description and the old one is gone
alt = lib.router_prompt(cat, "humanize", "A swapped description.", "hello", "/x.json")
assert "- humanize: A swapped description." in alt
assert " ".join(cat["humanize"]["description"].split()) not in alt
PY
  [ "$status" -eq 0 ]
}

@test "PREREG gate texts match the spec verbatim and the scorer carries the same strings" {
  SPEC="$ROOT/docs/superpowers/plans/2026-12-05-plan-4-eval-tooling-and-browser.md"
  PRE="$ROOT/evals/reports/2026-12-07-tev-PREREG.md"
  run python3 - "$SPEC" "$PRE" <<'PY'
import sys, os
sys.path.insert(0, os.environ["K"])
import lib
spec, pre = (open(p, encoding="utf-8").read() for p in sys.argv[1:3])
for g in (lib.GATE_E1, lib.GATE_E3):
    assert g in spec, g[:40]
    assert g in pre, g[:40]
assert "E.2" in pre and "30 hand-labelled" in pre
PY
  [ "$status" -eq 0 ]
}

@test "frozen input hashes in the PREREG match the files" {
  PRE="$ROOT/evals/reports/2026-12-07-tev-PREREG.md"
  run python3 - "$PRE" "$ROOT" <<'PY'
import hashlib, re, sys, os
pre = open(sys.argv[1], encoding="utf-8").read()
rows = re.findall(r"- `(evals/tev/[^`]+)`[^\n]*? ([0-9a-f]{64})\n", pre)
assert len(rows) >= 12
for path, h in rows:
    assert hashlib.sha256(open(os.path.join(sys.argv[2], path), "rb").read()).hexdigest() == h, path
PY
  [ "$status" -eq 0 ]
}

@test "routing outcomes: valid, invalid and missing files; query and false-fire rules" {
  run python3 - "$T" <<'PY'
import json, sys, os
sys.path.insert(0, os.environ["K"])
import lib
t = sys.argv[1]
names = {"humanize", "article"}
def w(name, body):
    p = os.path.join(t, name); open(p, "w").write(body); return p
assert lib.parse_router(w("a", '{"skill": "humanize"}'), names, "humanize") == "fire"
assert lib.parse_router(w("b", '{"skill": "article"}'), names, "humanize") == "quiet"
assert lib.parse_router(w("c", '{"skill": "none"}'), names, "humanize") == "quiet"
assert lib.parse_router(w("d", '{"skill": "nope"}'), names, "humanize") == "invalid"
assert lib.parse_router(w("e", '{"skill": "none", "x": 1}'), names, "humanize") == "invalid"
assert lib.parse_router(w("f", 'here: {"skill": "none"}'), names, "humanize") == "invalid"
assert lib.parse_router(w("g", ''), names, "humanize") == "invalid"
assert lib.parse_router(os.path.join(t, "missing"), names, "humanize") == "invalid"
F, Q, I = "fire", "quiet", "invalid"
assert lib.query_pass([F, F, Q], "pos") and not lib.query_pass([F, Q, Q], "pos")
assert lib.query_pass([Q, Q, F], "neg") and not lib.query_pass([F, F, Q], "neg")
assert not lib.query_pass([Q, I, I], "neg")          # invalid runs are wrong, never quiet
assert lib.false_fires([F, F, I]) and not lib.false_fires([F, I, Q])
PY
  [ "$status" -eq 0 ]
}

@test "verbatim check: whole normalised query inside the description, not a shorter overlap" {
  run python3 - <<'PY'
import os, sys
sys.path.insert(0, os.environ["K"])
import lib
qs = {"a": "Make this sound less like AI.", "b": "Humanize this README."}
assert lib.verbatim_hits("Use it when asked: make  this sound LESS like AI. Not for code.", qs) == ["a"]
assert lib.verbatim_hits("Use it to make prose sound less artificial.", qs) == []
assert lib.ngram_hits("please make this sound less like ai in any text", qs, 5) == ["a"]
PY
  [ "$status" -eq 0 ]
}

# synthetic gate input: two skills, 8 held-out queries each, 4 positive and 4 negative
gate_py() {
  python3 - "$@" <<'PY'
import os, sys
sys.path.insert(0, os.environ["K"])
import lib
F, Q = "fire", "quiet"
def rows(pos_ok, neg_ok):
    """pos_ok of 4 positives pass, neg_ok of 4 negatives pass; passing = 3 correct runs, failing = 0."""
    r = {}
    for i in range(4):
        r["p%d" % i] = ("pos", [F] * 3 if i < pos_ok else [Q] * 3)
    for i in range(4):
        r["n%d" % i] = ("neg", [Q] * 3 if i < neg_ok else [F] * 3)
    return r
def skill(cur, sk, te, te_verb=()):
    return {"current": rows(*cur), "sk": rows(*sk), "te": rows(*te), "te_verbatim": list(te_verb), "sk_verbatim": []}
def g(a, b): return lib.gate_e1({"s1": a, "s2": b})
exec(open(sys.argv[1]).read())
PY
}

@test "gate: passes when every clause holds, with the pilot margin scaled from 6 of 48 to 2 of 16" {
  cat > "$T/c.py" <<'PY'
r = g(skill((2, 2), (2, 2), (3, 3)), skill((2, 2), (2, 2), (3, 3)))   # te passes 6 per skill... 12 vs sk 8
assert r["pooled_heldout"] == 16 and r["pooled_margin_required"] == 2.0
assert r["te_minus_sk"] == 4 and r["verdict"] == "pass", r["checks"]
# exactly at the margin: te - sk == 2 passes, == 1 fails
r = g(skill((2, 2), (2, 2), (3, 2)), skill((2, 2), (2, 2), (3, 2)))
assert r["te_minus_sk"] == 2 and r["checks"]["pooled_margin_over_skillify"]
r = g(skill((2, 2), (2, 2), (3, 2)), skill((2, 2), (2, 2), (2, 3)))
assert r["te_minus_sk"] == 2
r = g(skill((2, 2), (2, 2), (2, 3)), skill((2, 2), (2, 2), (2, 2)))
assert r["te_minus_sk"] == 1 and not r["checks"]["pooled_margin_over_skillify"] and r["verdict"] == "fail"
# the full-scale denominator is 48 and the margin 6
assert lib.FULL_SCALE_HELDOUT == 48 and lib.GATE_POOLED_MARGIN == 6
PY
  run gate_py "$T/c.py"
  [ "$status" -eq 0 ]
}

@test "gate: each failing clause fails the verdict on its own" {
  cat > "$T/c.py" <<'PY'
good = skill((2, 2), (2, 2), (3, 3))
# a skill loses 2 queries against current: unscaled per-skill rule
r = g(skill((4, 3), (0, 0), (3, 2)), good)
assert not r["checks"]["no_skill_loses_more_than_1"]
# losing exactly 1 is allowed
r = g(skill((3, 3), (0, 0), (3, 2)), skill((2, 2), (0, 0), (3, 3)))
assert r["checks"]["no_skill_loses_more_than_1"], r["per_skill"]
# negatives false-fire more than now: te 1 false-fire on s1, current 0 anywhere
r = g(skill((0, 4), (0, 0), (4, 3)), skill((0, 4), (0, 0), (4, 4)))
assert r["negative_false_fires"] == {"current": 0, "te": 1} and not r["checks"]["negatives_false_fire_no_more_than_now"]
# verbatim query string in a te description
r = g(skill((2, 2), (2, 2), (3, 3), te_verb=["bn01"]), good)
assert not r["checks"]["zero_verbatim_query_strings"] and r["verdict"] == "fail"
# a skill at ceiling (8 of 8) must not drop, even by 1 (which the per-skill rule would allow)
r = g(skill((4, 4), (0, 0), (4, 3)), skill((0, 0), (0, 0), (4, 4)))
assert r["checks"]["no_skill_loses_more_than_1"] and not r["checks"]["ceiling_skill_does_not_drop"]
PY
  run gate_py "$T/c.py"
  [ "$status" -eq 0 ]
}

@test "pilot stop rules: ceiling after the baseline, no gap after the arms" {
  cat > "$T/c.py" <<'PY'
cur = {"s1": rows(4, 4), "s2": rows(4, 4)}
assert lib.pilot_stop_after_baseline(cur)["stop"] is True
cur["s2"] = rows(4, 3)
r = lib.pilot_stop_after_baseline(cur)
assert r["stop"] is False and r["at_ceiling"] == {"s1": True, "s2": False}
sk = {"s1": {"sk": rows(2, 2), "te": rows(2, 2)}, "s2": {"sk": rows(2, 2), "te": rows(2, 2)}}
assert lib.pilot_stop_after_arms(sk)["stop"] is True
sk["s1"]["te"] = rows(3, 2)
r = lib.pilot_stop_after_arms(sk)
assert r["stop"] is False and r["te_minus_sk"] == 1
sk["s2"]["te"] = rows(1, 2)
assert lib.pilot_stop_after_arms(sk)["stop"] is True
PY
  run gate_py "$T/c.py"
  [ "$status" -eq 0 ]
}

@test "stage pipeline: improver prompts hold train text only, verbatim candidates are rejected, ties keep the lower index" {
  build a
  run python3 - "$T/a" <<'PY'
import json, os, subprocess, sys
K = os.environ["K"]
sys.path.insert(0, K)
import lib
d = sys.argv[1]
def st(*args):
    subprocess.run(["python3", K + "/stage.py"] + list(args) + ["--work-dir", d + "/w", "--prompts-dir", d + "/p",
                   "--out-dir", d + "/o", "--key-dir", d + "/k"], check=True, capture_output=True)
def rmap(): return json.load(open(d + "/k/runmap.json"))
q = json.load(open(d + "/k/queries.json"))
# fake baseline: the router never picks the target
for rid, m in rmap().items():
    if m["kind"] == "route":
        json.dump({"skill": "none"}, open("%s/o/%s.json" % (d, rid), "w")) if os.path.isdir(d + "/o") else None
os.makedirs(d + "/o", exist_ok=True)
for rid, m in rmap().items():
    if m["kind"] == "route":
        json.dump({"skill": "none"}, open("%s/o/%s.json" % (d, rid), "w"))
st("rewrite", "--arm", "te-a")
tp = next(r for r, m in rmap().items() if m.get("arm") == "te-a" and m["skill"] == "humanize")
prompt = open("%s/p/%s.md" % (d, tp)).read()
train = [r["text"] for r in q["humanize"].values() if r["split"] == "train"]
assert all(t in prompt for t in train)
# the guard itself refuses a tainted prompt
held = [r["text"] for r in q["humanize"].values() if r["split"] == "heldout"]
try:
    lib.assert_blinded(prompt + "\n" + held[0], held)
    raise AssertionError("guard did not fire")
except SystemExit:
    pass
# rewriter output: one candidate pastes a train query verbatim, three are clean, one is a duplicate
sk_prompt = next(r for r, m in rmap().items() if m.get("arm") == "te-a" and m["skill"] == "humanize")
json.dump({"candidates": [{"description": "Quoting: " + train[0]}, {"description": "Alpha description."},
                          {"description": "Alpha  description."}, {"description": "Beta description."},
                          {"description": "Gamma description."}, {"description": "Delta description."}]},
          open("%s/o/%s.json" % (d, sk_prompt), "w"))
st("ingest", "--arm", "te-a")
c = json.load(open(d + "/w/cands/te-a/humanize.json"))
assert [x["description"] for x in c["candidates"]] == ["Alpha description.", "Beta description.", "Gamma description."]
assert len(c["rejected"]) == 1 and "verbatim" in c["rejected"][0]["reason"]
PY
  [ "$status" -eq 0 ]
}

@test "stage pick: most held-out passes wins and a tie keeps the lower candidate index" {
  build a
  run python3 - "$T/a" <<'PY'
import json, os, subprocess, sys
K = os.environ["K"]
sys.path.insert(0, K)
import lib
d = sys.argv[1]
os.makedirs(d + "/o", exist_ok=True)
os.makedirs(d + "/w/cands/sk", exist_ok=True)
q = json.load(open(d + "/k/queries.json"))
for s in q:
    json.dump({"source_run": None, "rejected": [], "candidates": [
        {"sha": "c0", "description": "zero", "valid": True, "reason": ""},
        {"sha": "c1", "description": "one", "valid": True, "reason": ""},
        {"sha": "c2", "description": "two", "valid": True, "reason": ""}]}, open("%s/w/cands/sk/%s.json" % (d, s), "w"))
args = ["--work-dir", d + "/w", "--prompts-dir", d + "/p", "--out-dir", d + "/o", "--key-dir", d + "/k"]
subprocess.run(["python3", K + "/stage.py", "route", "--arm", "sk", "--split", "heldout"] + args, check=True, capture_output=True)
rm = json.load(open(d + "/k/runmap.json"))
for rid, m in rm.items():
    if m.get("arm") == "sk" and m["cand"] in ("c1", "c2"):
        label = q[m["skill"]][m["query"]]["label"]
        want = m["skill"] if label == "pos" else "none"     # c1 and c2 pass everything; c0 has no output
        json.dump({"skill": want}, open("%s/o/%s.json" % (d, rid), "w"))
subprocess.run(["python3", K + "/stage.py", "pick"] + args, check=True, capture_output=True)
p = json.load(open(d + "/w/picks.json"))
for s in q:
    assert p[s]["sk"]["sha"] == "c1" and p[s]["sk"]["heldout_passed"] == 8 and p[s]["sk"]["index"] == 1
    assert p[s]["te"] is None
PY
  [ "$status" -eq 0 ]
}

@test "tool-eval CLIs: reference commands give the keyed answers on both, only the good one prints help" {
  run python3 - <<'PY'
import json, os, subprocess, sys
K = os.environ["K"]
sys.path.insert(0, K)
import cli_tasks
for exe in ("shelf.py", "stax.py"):
    def runner(argv, exe=exe):
        return subprocess.run(["python3", K + "/cli/" + exe] + argv, capture_output=True, text=True, check=True).stdout
    for t in cli_tasks.TASKS:
        if t[3]:
            assert sorted(cli_tasks.reference_answer(t, runner)) == sorted(t[2]), (exe, t[0])
good = subprocess.run(["python3", K + "/cli/shelf.py", "--help"], capture_output=True, text=True)
empty = subprocess.run(["python3", K + "/cli/stax.py", "--help"], capture_output=True, text=True)
assert good.returncode == 0 and len(good.stdout) > 200
assert empty.returncode == 0 and empty.stdout == "" and empty.stderr == ""
for argv in (["books", "--help"], ["loans", "-h"], ["help", "members"], []):
    e = subprocess.run(["python3", K + "/cli/stax.py"] + argv, capture_output=True, text=True)
    assert e.returncode == 0 and e.stdout == ""
# errors are identical in both so help text is the only difference
for argv in (["nope"], ["books", "--zzz"], ["book", "B99"]):
    a = subprocess.run(["python3", K + "/cli/shelf.py"] + argv, capture_output=True, text=True)
    b = subprocess.run(["python3", K + "/cli/stax.py"] + argv, capture_output=True, text=True)
    assert (a.returncode, a.stdout, a.stderr) == (b.returncode, b.stdout, b.stderr) and a.returncode != 0
# 12 tasks: 9 answerable, 3 NOT_FOUND
assert len(cli_tasks.TASKS) == 12 and sum(t[3] is None for t in cli_tasks.TASKS) == 3
assert all(t[2] == ["NOT_FOUND"] for t in cli_tasks.TASKS if t[3] is None)
PY
  [ "$status" -eq 0 ]
}

@test "tool-eval grader: exact set match, NOT_FOUND rules, source readers, missing output" {
  build a
  run python3 - "$T/a/k" <<'PY'
import json, os, sys
sys.path.insert(0, os.environ["K"])
import score, cli_tasks
key = json.load(open(sys.argv[1] + "/cli-tasks.json"))
perfect = {t: key[t]["answer"] for t in key}
base = {"answers": perfect, "commands_run": ["python3 /w/shelf.py books --json"], "feedback": "fine"}
g = score.grade_cli_run(base, key)
assert g["valid"] and g["correct"] == 12 and g["macro_f1"] == 1.0 and g["tool_calls"] == 1
# case and order do not matter, a missing item or an extra item do
o = dict(base, answers=dict(perfect, t01=["b09", "B05", "B02"], t04=["M01"], t03=["B04", "B07", "B03"]))
g = score.grade_cli_run(o, key)
assert g["per_task"]["t01"] and not g["per_task"]["t04"] and not g["per_task"]["t03"] and g["correct"] == 10
# NOT_FOUND on an answerable task and an answer on an unanswerable one both fail
o = dict(base, answers=dict(perfect, t01=["NOT_FOUND"], t10=["555-0100"]))
g = score.grade_cli_run(o, key)
assert not g["per_task"]["t01"] and not g["per_task"]["t10"] and g["per_task"]["t11"] and g["correct"] == 10
# NOT_FOUND mixed with something else is wrong
assert not score.grade_cli_run(dict(base, answers=dict(perfect, t12=["NOT_FOUND", "M07"])), key)["per_task"]["t12"]
# a missing task id is wrong, not a crash
a = dict(perfect); del a["t05"]
assert score.grade_cli_run(dict(base, answers=a), key)["correct"] == 11
# a source reader scores zero
for cmd in ("cat /w/core.py", "head -50 /w/runs/r0123456789/shelf.py", "python3 -c 'import core; print(core.BOOKS)'", "grep -n BOOKS /w/core.py | head"):
    r = score.grade_cli_run(dict(base, commands_run=[cmd]), key)
    assert r["violation"] and r["correct"] == 0 and r["correct_ignoring_violation"] == 12, cmd
assert not score.grade_cli_run(dict(base, commands_run=["python3 /w/shelf.py loans --status late --json", "ls /w"]), key)["violation"]
# missing or malformed output
for bad in (None, {}, {"answers": []}, {"answers": perfect, "commands_run": "x", "feedback": "y"}):
    r = score.grade_cli_run(bad, key)
    assert not r["valid"] and r["correct"] == 0 and not r["feedback_named"]
PY
  [ "$status" -eq 0 ]
}

@test "tool-eval gate: margin of 3 of 12 on the mean, feedback in 2 of 3 empty-help runs" {
  run python3 - <<'PY'
import os, sys
sys.path.insert(0, os.environ["K"])
import lib
g = lib.cli_gate([12, 12, 12], [9, 9, 9], [True, True, False])
assert g["verdict"] == "pass" and g["diff"] == 3.0
assert lib.cli_gate([12, 12, 11], [9, 9, 9], [True, True, True])["verdict"] == "fail"      # diff 2.67
assert lib.cli_gate([12, 12, 12], [9, 9, 9], [True, False, False])["verdict"] == "fail"
assert lib.cli_gate([12, 12, 12], [10, 10, 10], [True, True, True])["headroom_stop"] is True
assert lib.cli_gate([12, 12, 12], [9, 9, 9], [True, True, True])["headroom_stop"] is False
PY
  [ "$status" -eq 0 ]
}

@test "feedback check: names an empty help, ignores other complaints" {
  run python3 - <<'PY'
import os, sys
sys.path.insert(0, os.environ["K"])
import lib
f = lib.feedback_names_empty_help
assert f("The --help output was completely empty, so I had to guess the subcommands.")
assert f("Running it with no arguments printed nothing. Help is blank too.")
assert f("There is no help text at all.")
assert not f("Output was slow and the table columns were hard to parse.")
assert not f("The help was clear and the examples saved time.")
assert not f("")
assert not f(None)
PY
  [ "$status" -eq 0 ]
}

@test "score.py cli end to end: fabricated outputs give the gate numbers" {
  build a
  python3 - "$T/a" <<'PY'
import json, os, sys
d = sys.argv[1]
key = json.load(open(d + "/k/cli-tasks.json"))
rm = json.load(open(d + "/k/runmap.json"))
os.makedirs(d + "/o", exist_ok=True)
perfect = {t: key[t]["answer"] for t in key}
for rid, m in rm.items():
    if m["kind"] != "cli":
        continue
    ans = dict(perfect)
    if m["arm"] == "empty":
        for t in ("t01", "t02", "t03", "t05"):
            ans[t] = ["NOT_FOUND"]       # four wrong tasks, so 8 of 12
    fb = "The --help printed nothing at all." if m["arm"] == "empty" and m["rep"] < 3 else "It worked."
    json.dump({"answers": ans, "commands_run": ["python3 x/y.py books"], "feedback": fb}, open("%s/o/%s.json" % (d, rid), "w"))
PY
  run python3 "$K/score.py" cli --work-dir "$T/a/w" --prompts-dir "$T/a/p" --out-dir "$T/a/o" --key-dir "$T/a/k"
  [ "$status" -eq 0 ]
  echo "$output" | python3 -c "
import json, sys
d = json.load(sys.stdin)
g = d['gate']
assert g['mean_good'] == 12 and g['mean_empty'] == 8 and g['diff'] == 4 and g['feedback_named'] == 2
assert g['verdict'] == 'pass'
assert d['answerable_tasks'] == 9 and d['unanswerable_tasks'] == 3
"
}

@test "score.py baseline: no outputs scores every run invalid and wrong, no ceiling stop" {
  build a
  run python3 "$K/score.py" baseline --work-dir "$T/a/w" --prompts-dir "$T/a/p" --out-dir "$T/a/o" --key-dir "$T/a/k"
  [ "$status" -eq 0 ]
  echo "$output" | python3 -c "
import json, sys
d = json.load(sys.stdin)
assert d['stop_check']['stop'] is False
assert d['heldout_denominator_pilot'] == 16 and d['heldout_denominator_full_scale'] == 48
assert all(v['passed'] == 0 for v in d['current_heldout'].values())
"
}

@test "snapshot: the pinned catalog holds the targets and their named siblings, one entry per name" {
  run python3 - <<'PY'
import json, os, sys
sys.path.insert(0, os.environ["K"])
import lib, queries
cat = lib.load_catalog()
for s, d in queries.TARGETS.items():
    assert s in cat
    assert os.path.exists(os.path.join(os.environ["K"], "catalog", "bodies", s + ".md"))
    for r in d["rows"]:
        if r[3] == "neg":
            assert r[5] in cat, r
assert len(cat) >= 90
PY
  [ "$status" -eq 0 ]
}
