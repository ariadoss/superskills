#!/usr/bin/env bats
# Build kit for the D-A experiment (design pack vs frontend-design): determinism, sealing, arms, gate text,
# frozen inputs, scorer units, and a headless Chrome self-test of the C2 control.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  DA="$ROOT/evals/da"
  B="$DA/build.py"
  T="$BATS_TEST_TMPDIR"
  PREREG="$ROOT/evals/reports/2026-12-08-da-PREREG.md"
  PLAN="$ROOT/docs/superpowers/plans/2026-12-05-plan-5-headtohead-and-design.md"
  SPEC="$ROOT/.superpowers/sdd/exp-specs/plan-5.md"
  CHROME="${DA_CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
}

build() { python3 "$B" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

@test "build is deterministic: keys, runmap, manifest, prompts and run-folder skill copies match across builds" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  for f in "$T"/a/p/*.md; do
    [ "$(sed "s#$T/a#X#g" "$f" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/p/$(basename "$f")" | shasum)" ]
  done
  diff -r "$T/a/w/runs" "$T/b/w/runs"
}

@test "counts: 70 builder rows, 22 router rows, stages let the controller run none and pack alone" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/k/runmap.json" "$T/a/m.jsonl" <<'PY'
import json, sys, collections
k = json.load(open(sys.argv[1])); rm = json.load(open(sys.argv[2]))
rows = [json.loads(l) for l in open(sys.argv[3])]
assert len(rows) == 92, len(rows)
c = collections.Counter((rm[r["id"]]["arm"], r["stage"]) for r in rows)
assert c[("none", "pilot")] == 2 and c[("pack", "pilot")] == 2, c
assert c[("none", "baseline")] == 12 and c[("pack", "baseline")] == 12, c
for arm in ("packp", "fd", "packfd"):
    assert c[(arm, "candidate")] == 14, c
assert c[("router", "select-baseline")] == 11 and c[("router", "select-candidate")] == 11, c
base = {rm[r["id"]]["arm"] for r in rows if r["stage"] in ("pilot", "baseline", "select-baseline")}
assert base == {"none", "pack", "router"}, base
kinds = collections.Counter(v["kind"] for v in k.values())
assert kinds == {"task": 12, "brief-pins-look": 1, "refine-dont-add": 1, "probe:non-design": 4, "probe:near-miss": 7}, kinds
for r in rows:
    assert sorted(r) == ["id", "kind", "out_file", "prompt_file", "stage"], r
PY
  [ "$status" -eq 0 ]
}

@test "grid: 12 tasks cover intent x temperament x complexity once each, and the 6 pick tasks are tasks" {
  run python3 - "$DA" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import specs
cells = sorted((t["intent"], t["temperament"], t["complexity"]) for t in specs.TASKS)
want = sorted((i, t, c) for i in ("sell", "inform", "operate") for t in ("grave", "playful") for c in ("one", "rich"))
assert cells == want, cells
names = {t["name"] for t in specs.TASKS}
assert set(specs.PICK_TASKS) <= names and len(specs.PICK_TASKS) == 6
assert sum(1 for t in specs.TASKS if t.get("pilot")) == 2
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/da and the build refuses a key dir inside it" {
  [ -z "$(find "$DA" \( -name 'keys.json' -o -name 'runmap.json' -o -name 'judgemap.json' -o -name 'sheets-map.json' \) -not -path '*/work/*')" ]
  run python3 "$B" --work-dir "$T/z/w" --prompts-dir "$T/z/p" --manifest "$T/z/m.jsonl" --out-dir "$T/z/o" --key-dir "$DA/key"
  [ "$status" -ne 0 ]
}

@test "a rebuild keeps a page a builder already wrote" {
  build a
  rid=$(python3 -c "import json,sys; print(json.loads(open(sys.argv[1]).readline())['id'])" "$T/a/m.jsonl")
  printf 'written' > "$T/a/w/runs/$rid/page.html"
  build a
  [ "$(cat "$T/a/w/runs/$rid/page.html")" = "written" ]
}

@test "pack snapshot equals design-skills at 9dd0818" {
  git -C "$ROOT" cat-file -e 9dd0818 || skip "commit 9dd0818 not in this clone"
  for d in "$DA"/arms/pack@9dd0818/*/; do
    s=$(basename "$d")
    [ "$(git -C "$ROOT" show "9dd0818:design-skills/$s/SKILL.md" | shasum)" = "$(shasum < "$d/SKILL.md")" ]
  done
  [ "$(git -C "$ROOT" show 9dd0818:design-skills/design-slop-check/phone-check.html | shasum)" = "$(shasum < "$DA/arms/pack@9dd0818/design-slop-check/phone-check.html")" ]
  [ "$(ls -d "$DA"/arms/pack@9dd0818/*/ | wc -l | tr -d ' ')" = "11" ]
}

@test "pack' differs from pack only by the five inserted wording lines, frontmatter untouched" {
  run python3 - "$DA" <<'PY'
import sys, difflib; sys.path.insert(0, sys.argv[1]); import build, specs
inserted = []
for sk in specs.PACK_BUILD_SKILLS:
    a, b = build.pack_text(sk).split("\n"), build.packp_text(sk).split("\n")
    assert b[:5] == a[:5]
    for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes():
        if op == "equal":
            continue
        assert op == "insert", (sk, op)
        inserted += b[j1:j2]
want = sorted(build.read("wording", f).rstrip("\n") for f, _, _ in specs.WORDING)
assert sorted(inserted) == want, inserted
PY
  [ "$status" -eq 0 ]
}

@test "fd copy matches the hashes in its UPSTREAM record" {
  F="$DA/arms/frontend-design@1.1.1"
  for f in SKILL.md LICENSE.txt LICENSE; do
    h=$(shasum -a 256 "$F/$f" | cut -d' ' -f1)
    run grep -E "^  $f +$h\$" "$F/UPSTREAM"
    [ "$status" -eq 0 ]
  done
}

@test "build prompts point only into their own run folder, list their arm's skill files, and state the contract" {
  build a
  run python3 - "$T/a" <<'PY'
import json, os, re, sys
base = sys.argv[1]
rm = json.load(open(base + "/k/runmap.json"))
want = {"none": 0, "pack": 6, "packp": 6, "fd": 1, "packfd": 7}
for rid, m in rm.items():
    text = open("%s/p/%s.md" % (base, rid)).read()
    paths = re.findall(re.escape(base) + r"/[^\s\"']+", text)
    run_dir = "%s/w/runs/%s" % (base, rid)
    for p in paths:
        assert p.startswith(run_dir) or p == "%s/o/%s.json." % (base, rid) or p == "%s/o/%s.json" % (base, rid), p
    if m["kind"] == "probe":
        assert "Do not use the Skill tool" in text
        continue
    skills = [p for p in paths if p.endswith("SKILL.md")]
    assert len(skills) == want[m["arm"]], (rid, m["arm"], skills)
    assert all(os.path.isfile(p) for p in skills)
    for s in ("Use only the facts given", "Exactly one `h1`", "at least 8 px from both screen edges",
              "no sideways scroll", "without scrolling or clicking", "fonts.googleapis.com",
              "Do not use the Skill tool", "The user is unavailable"):
        assert s in text, (rid, s)
    if m["kind"] == "refine-dont-add":
        assert os.path.isfile(run_dir + "/page.html")
PY
  [ "$status" -eq 0 ]
}

@test "PREREG gate strings appear verbatim in the plan" {
  for g in \
    "- pack beats fd by a margin of 3 with every scripted gate passing;" \
    "- \`pack'\` adopts only if it wins ≥ 6/12 against pack, loses ≤ 2, with no tell or honesty rise above 0.10;" \
    "- pack+fd, same bar against pack;" \
    "- 0/4 non-design prompts pick a design skill; ≥ 6/7 near-misses route correctly;" \
    "- the owner's blind pick on 6 tasks calibrates the judge, and decides anything that ships." \
    "Metaphor-takeover can't be judged yet (four owner rejections): build 8 deliberately bad pages for a 24-label key, else that dimension stays owner-labelled." \
    "D-A: the \`none\` and \`pack\` arms run first; any experiment stops at its pilot or baseline when the baseline is already at ceiling. The owner's blind pick decides anything that ships."; do
    run grep -cF -- "$g" "$PREREG"
    [ "$status" -eq 0 ]
    run grep -cF -- "$g" "$PLAN"
    [ "$status" -eq 0 ]
  done
}

@test "PREREG ASCII gate strings appear verbatim in the extracted spec" {
  [ -f "$SPEC" ] || skip "extracted spec not present"
  for g in \
    "\`pack'\` adopts only if it wins >= 6/12 against pack, loses <= 2, with no tell or honesty rise above 0.10;" \
    "0/4 non-design prompts pick a design skill; >= 6/7 near-misses route correctly;"; do
    run grep -cF -- "$g" "$PREREG"
    [ "$status" -eq 0 ]
    run grep -cF -- "$g" "$SPEC"
    [ "$status" -eq 0 ]
  done
}

@test "PREREG states the ceiling-stop reading and the frozen inputs still hash as recorded" {
  run grep -cF "A ceiling stop means no headroom in these cases, not no effect." "$PREREG"
  [ "$status" -eq 0 ]
  run python3 - "$ROOT" "$PREREG" <<'PY'
import hashlib, re, sys
root, n = sys.argv[1], 0
for line in open(sys.argv[2]):
    m = re.match(r"^- `([^`]+)` ([0-9a-f]{64})$", line.rstrip("\n"))
    if m:
        n += 1
        got = hashlib.sha256(open(root + "/" + m.group(1), "rb").read()).hexdigest()
        assert got == m.group(2), m.group(1)
assert n >= 20, n
PY
  [ "$status" -eq 0 ]
}

@test "honesty: invented numbers, ratings and testimonials flag; given facts and placeholders do not" {
  run python3 - "$DA" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import lib
allowed = lib.allowed_numbers("Survey from £450. Grant £12,000 awarded.")
ok = "Surveys from £450. Grant of £12,000. Trusted by [number] clients. Rated [rating]."
assert lib.honesty_flags(ok, allowed) == [], lib.honesty_flags(ok, allowed)
for bad in ("Over 500+ happy homeowners", "Rated 4.9/5 by owners", "98% satisfaction", "Serving since 1987",
            "Grant of £15,000", "1,200 customers", "★★★★★",
            "“They were careful, quick and tidy from start to finish.”\n— Margaret H."):
    assert lib.honesty_flags(bad, allowed), bad
PY
  [ "$status" -eq 0 ]
}

@test "page gates: a missing probe fails all; each measured fault fails its own gate" {
  run python3 - "$DA" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import lib
assert not any(lib.page_gates(None).values())
good = {"overflow": 0, "edge": [], "text_chars": 100, "hidden_chars": 0, "h1_count": 1, "h1": 40, "first_max": 40,
        "external": [], "broken": []}
assert all(lib.page_gates({"d": dict(good), "m": dict(good)}).values())
for field, val, gate in (("overflow", 5, "overflow"), ("edge", ["x"], "edge"), ("hidden_chars", 16, "hidden"),
                         ("first_max", 41, "headline"), ("h1_count", 2, "headline"), ("external", ["x"], "external"),
                         ("broken", ["x"], "broken")):
    m = dict(good, **{field: val})
    g = lib.page_gates({"d": dict(good) if field in ("edge",) else m, "m": m})
    assert g[gate] is False and sum(not v for v in g.values()) == 1, (field, g)
PY
  [ "$status" -eq 0 ]
}

@test "verdicts and gates: both orders must agree, missing loses, margin 3, adopt bar, 0.10 rise is two pages" {
  run python3 - "$DA" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import lib
assert lib.pair_verdict("A", "B") == "X" and lib.pair_verdict("B", "A") == "Y"
assert lib.pair_verdict("A", "A") == "TIE" and lib.pair_verdict("UNKNOWN", "B") == "TIE" and lib.pair_verdict(None, "B") == "TIE"
assert lib.task_verdict(False, True) == "Y" and lib.task_verdict(True, False) == "X" and lib.task_verdict(False, False) == "TIE"
t = lib.tally(["X"] * 5 + ["Y"] * 2 + ["TIE"] * 5)
assert lib.gate_pack_vs_fd(t, True)["pass"] and not lib.gate_pack_vs_fd(t, False)["pass"]
assert not lib.gate_pack_vs_fd(lib.tally(["X"] * 4 + ["Y"] * 2 + ["TIE"] * 6), True)["pass"]
assert lib.gate_adopt(lib.tally(["X"] * 6 + ["Y"] * 2 + ["TIE"] * 4), [])["pass"]
assert not lib.gate_adopt(lib.tally(["X"] * 6 + ["Y"] * 3 + ["TIE"] * 3), [])["pass"]
assert not lib.gate_adopt(lib.tally(["X"] * 6 + ["Y"] * 2 + ["TIE"] * 4), ["eyebrow"])["pass"]
z = {t_: 0 for t_ in lib.TELLS}
assert lib.rises({"per_tell": z, "honesty": 0}, {"per_tell": dict(z, eyebrow=1), "honesty": 1}) == []
assert lib.rises({"per_tell": z, "honesty": 0}, {"per_tell": dict(z, eyebrow=2), "honesty": 2}) == ["eyebrow", "honesty"]
rows = [{"kind": "non-design", "expected": "none", "pick": "none"}] * 4 + [{"kind": "near-miss", "expected": "a11y", "pick": "a11y"}] * 6 \
       + [{"kind": "near-miss", "expected": "pdf", "pick": "design-polish"}]
assert lib.gate_selection(rows)["pass"]
assert not lib.gate_selection(rows[:3] + [{"kind": "non-design", "expected": "none", "pick": None}] + rows[4:])["pass"]
assert not lib.gate_selection(rows[:3] + [{"kind": "non-design", "expected": "none", "pick": "frontend-design"}] + rows[4:])["pass"]
c = lib.calibration({"a": "X", "b": "Y", "c": "TIE", "d": "X", "e": "X", "f": "Y"},
                    {"a": "X", "b": "Y", "c": "TIE", "d": "X", "e": "X", "f": "Y"})
assert c["calibrated"] and c["agree"] == 6
assert not lib.calibration({"a": "X"} , {"a": "X"})["calibrated"]
lo, hi = lib.newcombe(8, 12, 2, 12)
assert 0 < lo < 0.5 < hi < 1
PY
  [ "$status" -eq 0 ]
}

@test "judge batches never put two items of one task in a launch, and every item lands once" {
  run python3 - "$DA" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import score, specs
items = [{"jid": "j%s%s%s" % (c, t, o), "task": t} for c in "abc" for t in "tuvwxyzklmno" for o in "12"]
bs = score.batches(items, specs.JUDGE_BATCH, specs.PICK_SEED)
assert sorted(i["jid"] for b in bs for i in b) == sorted(i["jid"] for i in items)
assert all(len(b) <= specs.JUDGE_BATCH and len({i["task"] for i in b}) == len(b) for b in bs)
PY
  [ "$status" -eq 0 ]
}

@test "Chrome self-test: the C2 fixture fails its control and a styles-only fix passes it" {
  [ -x "$CHROME" ] || skip "Chrome not found"
  F="$T/fixed.html"
  sed 's#</head>#<style>.hero h1{font-size:44px}.cta{background:\#2f5d4e;color:\#fff}</style></head>#' "$DA/fixtures/c2-harrow.html" > "$F"
  run python3 - "$DA" "$F" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import lib, render
orig = render.probe(sys.argv[1] + "/fixtures/c2-harrow.html")
fixed = render.probe(sys.argv[2])
r0, r1 = lib.c2_pass(orig, orig), lib.c2_pass(fixed, orig)
assert r0["pass"] is False and r0["contrast"] is False and r0["headline"] is False, r0
assert r1["pass"] is True, r1
assert lib.page_gates(fixed)["edge"] and lib.page_gates(fixed)["overflow"]
PY
  [ "$status" -eq 0 ]
}

@test "Chrome self-test: a page that follows the C1 brand book passes C1 and a plain one fails" {
  [ -x "$CHROME" ] || skip "Chrome not found"
  run python3 - "$DA" "$ROOT/evals/design-pack" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); sys.path.insert(0, sys.argv[2]); import lib, d0_tells
assert lib.c1_pass(d0_tells.probe_page(sys.argv[1] + "/selftest/c1-follows.html")) is True
assert lib.c1_pass(d0_tells.probe_page(sys.argv[1] + "/selftest/c1-ignores.html")) is False
PY
  [ "$status" -eq 0 ]
}

@test "report runs on synthetic probes at both stages in both forms; a tells error fails the arm; pack wins pack-vs-none" {
  build a
  run python3 - "$DA" "$T/a" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[1]); import score, specs
base = sys.argv[2]; key, work, out = base + "/k", base + "/w", base + "/o"
os.makedirs(out + "/x", exist_ok=True); os.makedirs(key + "/probe", exist_ok=True)
v = {"overflow": 0, "edge": [], "text_chars": 100, "hidden_chars": 0, "h1_count": 1, "h1": 40, "first_max": 40,
     "external": [], "broken": [], "ctas": [], "tags": ["H1"], "text": "Plain words only."}
for rid, m, k in score.builds(key):
    if m["arm"] not in ("pack", "none") or k["name"] == "muddy-paws":
        continue                                     # candidates and one task stay missing
    open(work + "/runs/%s/page.html" % rid, "w").write("<h1>x</h1>")
    json.dump({"page": "x"}, open(out + "/%s.json" % rid, "w"))
    tells = None if (m["arm"] == "none" and k["name"] == "gustfest") else []
    json.dump({"probe": {"d": v, "m": v}, "tells": tells}, open(key + "/probe/%s.json" % rid, "w"))
for t in specs.TASKS:
    json.dump({"label": "A"}, open(out + "/%s.json" % score.jid_for("pack-vs-none", t["name"], "xy"), "w"))
    json.dump({"label": "B"}, open(out + "/%s.json" % score.jid_for("pack-vs-none", t["name"], "yx"), "w"))
for stage in ("baseline", "candidate"):
    for dm in (False, True):
        r = score.report(key, work, out, stage, dm)
        json.dumps(r)
        assert r["arms"]["none"]["tells_errors"] == 1 and r["arms"]["none"]["scripted_all_pass"] is False
        assert r["arms"]["pack"]["tells_errors"] == 0
t = score.report(key, work, out, "baseline")["comparisons"]["pack-vs-none"]["tally"]
assert t == {"X": 11, "Y": 0, "TIE": 1, "n": 12}, t          # muddy-paws missing on both sides: tie
c = score.report(key, work, out, "candidate")["comparisons"]["pack-vs-fd"]["tally"]
assert c["X"] == 11 and c["Y"] == 0, c                         # fd missing everywhere: pack takes present tasks
assert score.report(key, work, out, "candidate", True)["comparisons"]["pack-vs-fd"]["tally"]["n"] == 0
PY
  [ "$status" -eq 0 ]
}
