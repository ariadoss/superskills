#!/usr/bin/env bats
# Build kit for D-B (design-system-extract recovers six fictional DESIGN.md files): determinism, sealing, gate, scorer.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  export K="$ROOT/evals/db-x"
  export ROOT
  T="$BATS_TEST_TMPDIR"
}

build() { python3 "$K/build.py" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --out-dir "$T/$1/o" --key-dir "$T/$1/k" --manifest "$T/$1/m.jsonl" >/dev/null; }
fid() { python3 -c "import json,sys;k=json.load(open(sys.argv[1]));print([f for f,v in k.items() if v['name']==sys.argv[2]][0])" "$1/keys.json" "$2"; }

@test "build is deterministic: keys, runmap, manifest, fixtures and prompts match" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  diff -r "$T/a/k/design" "$T/b/k/design"
  diff -r "$T/a/w/fixtures" "$T/b/w/fixtures"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  [ "$(cat "$T"/a/p/*.md | sed "s#$T/a#X#g" | shasum)" = "$(cat "$T"/b/p/*.md | sed "s#$T/b#X#g" | shasum)" ]
}

@test "counts: 6 fixtures, 36 runs, 3 reps per fixture per arm, pilot is parcelpoint baseline" {
  build a
  run python3 - "$T/a/k" "$T/a/m.jsonl" <<'PY'
import json, os, sys
from collections import Counter
k = json.load(open(os.path.join(sys.argv[1], "keys.json")))
assert len(k) == 6 and len(os.listdir(os.path.join(sys.argv[1], "design"))) == 6
rm = json.load(open(os.path.join(sys.argv[1], "runmap.json")))
assert len(rm) == 36
c = Counter((m["arm"], m["fixture"]) for m in rm.values())
assert set(c.values()) == {3} and len(c) == 12
pilot = [m for m in rm.values() if m["stage"] == "pilot"]
assert len(pilot) == 3 and {k[m["fixture"]]["name"] for m in pilot} == {"parcelpoint"}
assert {m["arm"] for m in pilot} == {"db-base"}
assert Counter(m["stage"] for m in rm.values()) == {"pilot": 3, "baseline": 15, "candidate": 18}
assert len(open(sys.argv[2]).read().splitlines()) == 36
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "keys live outside evals/db-x and the build refuses a key dir inside it" {
  [ -f "$ROOT/evals/db-x-KEY/keys.json" ]
  [ -z "$(find "$K" \( -name 'keys.json' -o -name 'runmap.json' -o -name '*.DESIGN.md' \) -not -path '*/work/*' -not -path '*/out/*')" ]
  run python3 "$K/build.py" --work-dir "$T/z/w" --key-dir "$K/key" --no-runs
  [ "$status" -ne 0 ]
}

@test "the arm-visible fixture tree holds only index.html, index-2.html and styles.css per fixture" {
  build a
  run python3 - "$T/a/w/fixtures" <<'PY'
import os, sys
d = sys.argv[1]
fs = sorted(os.listdir(d))
assert len(fs) == 6
for f in fs:
    assert sorted(os.listdir(os.path.join(d, f))) == ["index-2.html", "index.html", "styles.css"], f
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "manifest rows carry only id, prompt_file and out_dir; ids are opaque" {
  build a
  run python3 - "$T/a/m.jsonl" <<'PY'
import json, re, sys
for l in open(sys.argv[1]):
    r = json.loads(l)
    assert sorted(r) == ["id", "out_dir", "prompt_file"]
    assert re.fullmatch(r"r[0-9a-f]{10}", r["id"])
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "paired prompts differ only in the skill text and run id" {
  build a
  run python3 - "$T/a/k/runmap.json" "$T/a/p" "$K" <<'PY'
import json, os, sys
sys.path.insert(0, sys.argv[3])
import build
rm = json.load(open(sys.argv[1]))
base = open(os.path.join(sys.argv[3], "arms", "design-system-extract.baseline.md")).read()
cand = build.arm_text("db-cand")
assert base != cand and build.arm_text("db-base") == base
by = {}
for rid, m in rm.items():
    by.setdefault((m["fixture"], m["rep"]), {})[m["arm"]] = rid
assert len(by) == 18
for (f, rep), d in by.items():
    pb = open(os.path.join(sys.argv[2], d["db-base"] + ".md")).read().replace(d["db-base"], "RID")
    pc = open(os.path.join(sys.argv[2], d["db-cand"] + ".md")).read().replace(d["db-cand"], "RID")
    assert base in pb and cand in pc
    assert pb.replace(base, "SKILL") == pc.replace(cand, "SKILL"), (f, rep)
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "candidate replaces exactly the step 4 line of the pinned baseline" {
  run python3 - "$K" <<'PY'
import os, sys
sys.path.insert(0, sys.argv[1])
import build
b = open(os.path.join(sys.argv[1], "arms", "design-system-extract.baseline.md")).read().splitlines()
c = build.arm_text("db-cand").splitlines()
assert len(b) == len(c)
diff = [i for i in range(len(b)) if b[i] != c[i]]
assert len(diff) == 1 and b[diff[0]].startswith("4. **Output**")
assert c[diff[0]] == open(os.path.join(sys.argv[1], "wording", "db-candidate-step4.md")).read().strip()
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "baseline arm is byte-identical to the skill at the pinned commit" {
  run git -C "$ROOT" show 88882d7:design-skills/design-system-extract/SKILL.md
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$output" = "$(cat "$K/arms/design-system-extract.baseline.md")" ]
}

@test "gate string matches lib.GATE, the PREREG and the plan-5 spec" {
  G="token recovery and component-state coverage beat the current skill text on >= 4/6 fixtures with no fixture worse"
  run python3 -c "import sys; sys.path.insert(0, '$K'); import lib; print(lib.GATE)"
  [ "$output" = "$G" ]
  grep -qF "$G" "$ROOT/evals/reports/2026-12-07-db-x-PREREG.md"
  grep -qF "token recovery and component-state coverage beat the current skill text on ≥ 4/6 fixtures with no fixture worse" "$ROOT/docs/superpowers/plans/2026-12-05-plan-5-headtohead-and-design.md"
  if [ -f "$ROOT/.superpowers/sdd/exp-specs/plan-5.md" ]; then grep -qF "$G" "$ROOT/.superpowers/sdd/exp-specs/plan-5.md"; fi
}

@test "PREREG sha256 lines match the frozen files" {
  run python3 - "$ROOT" <<'PY'
import hashlib, os, re, sys
root = sys.argv[1]
text = open(os.path.join(root, "evals/reports/2026-12-07-db-x-PREREG.md")).read()
pins = re.findall(r"- `(evals/db-x/[^`]+)` ([0-9a-f]{64})", text)
assert len(pins) == 7, pins
for path, h in pins:
    assert hashlib.sha256(open(os.path.join(root, path), "rb").read()).hexdigest() == h, path
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "each hidden key DESIGN.md scores 1.0 on both metrics against its own fixture" {
  build a
  for f in "$T"/a/k/design/*.DESIGN.md; do
    id="$(basename "$f" .DESIGN.md)"
    run python3 "$K/score.py" run "$T/a/k" "$id" "$f"
    [ "$status" -eq 0 ]
    run python3 -c "import json,sys;d=json.loads(sys.argv[1]);assert d['tokens'][0]==d['tokens'][1] and d['states'][0]==d['states'][1],d" "$output"
    [ "$status" -eq 0 ]
  done
}

@test "fabricated baseline-style output (CSS vars plus a short list) scores its hand count" {
  build a
  cat > "$T/base.md" <<'EOF'
# Brightwell Dental design system

## Tokens
:root {
  --color-primary: #1f6fb2;
  --color-primary-hover: #185a91;
  --color-ink: #1b2a3a;
  --color-muted: #5b6b7c;
  --color-surface: #fff;
  --color-canvas: #ebf2f8;
  --color-border: #d5e0ea;
  --color-danger: rgb(179, 38, 30);
  --font-heading: "Nunito Sans";
  --font-body: "Source Sans 3";
  --text-display: 2.5rem;
  --text-h1: 30px;
  --text-body: 17px;
  --leading-body: 1.55;
  --leading-tight: 1.2;
  --space-1: 4px; --space-2: 8px; --space-3: 16px; --space-4: 24px;
  --radius-md: 10px;
  --shadow-sm: 0 1px 3px rgba(27, 42, 58, 0.12);
}

## Components
- Button: primary fill; hover darkens, focus ring, disabled grey.
- Input: 1px border; error state uses danger.
- Tabs: selected tab underlined.
- Cards lift on hover.
- Nav links
EOF
  run python3 "$K/score.py" run "$T/a/k" "$(fid "$T/a/k" brightwell-dental)" "$T/base.md"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # recall: 8 colors + 2 fonts + 3 sizes (40, 30, 17) + 2 line heights + 4 spacing + 1 radius + 1 shadow = 21 of 34
  # no listed non-token written, so F1 = 2*21 / (2*21 + 0 + 13) = 42/55
  # states: button hover, focus, disabled; input error; tabs selected; card hover = 6 of 12
  run python3 -c "import json,sys;d=json.loads(sys.argv[1]);assert d['tokens']==[42,55] and d['recall']==[21,34] and d['precision']==[21,21] and d['states']==[6,12] and d['unkeyed_states']==0,d" "$output"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "fabricated candidate-style output (YAML plus Do/Don'ts) scores its hand count, passing mentions included" {
  build a
  cat > "$T/cand.md" <<'EOF'
---
colors:
  primary: "#1f6fb2"
  primary-hover: "#185a91"
  ink: "#1b2a3a"
  muted: "#5b6b7c"
  surface: "#ffffff"
  canvas: "#ebf2f8"
  border: "#d5e0ea"
  danger: "#b3261e"
  success: "#2e7d4f"
  focus: "#8ab8e6"
typography:
  display: { family: "Nunito Sans", size: 40px, line-height: 1.1 }
  body: { family: "Source Sans 3", size: 17px, line-height: 1.55 }
spacing: [4px, 8px, 16px, 24px, 36px, 56px]
rounded: { sm: 6px, md: 10px, lg: 20px }
shadow:
  sm: "0 1px 3px 0 rgba(27, 42, 58, 0.12)"
  md: "0 5px 18px -2px rgba(27, 42, 58, 0.18)"
---
## Components
button:
  hover: "{colors.primary-hover}"
  focus: "outline {colors.focus}"
input:
  error: "{colors.danger}"
tabs: selected uses {colors.primary}
## Do and Don't
- Do keep {colors.focus} for focus rings on buttons and inputs.
- Don't put a shadow on a card except on hover.
EOF
  run python3 "$K/score.py" run "$T/a/k" "$(fid "$T/a/k" brightwell-dental)" "$T/cand.md"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  # recall: 10 colors + 2 fonts + 2 sizes (40, 17) + 2 line heights + 6 spacing + 3 radii + 2 shadows = 27 of 34
  # no listed non-token written, so F1 = 2*27 / (2*27 + 0 + 7) = 54/61
  # states: button hover, focus (label scope); input error; tabs selected; input focus and card hover (passing mentions) = 6 of 12
  run python3 -c "import json,sys;d=json.loads(sys.argv[1]);assert d['tokens']==[54,61] and d['recall']==[27,34] and d['states']==[6,12],d" "$output"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "gate arithmetic: win needs both metrics higher, worse is either lower, voids count against" {
  run python3 - "$K" <<'PY'
import sys
from fractions import Fraction as F
sys.path.insert(0, sys.argv[1])
import lib
def fx(t, s): return {"tokens": F(t), "states": F(s)}
base = {f"f{i}": fx("1/2", "1/2") for i in range(6)}
cand = {"f0": fx("3/4", "3/4"), "f1": fx("3/4", "3/4"), "f2": fx("3/4", "3/4"), "f3": fx("3/4", "3/4"),
        "f4": fx("3/4", "1/2"), "f5": fx("1/2", "1/2")}
g = lib.gate(base, cand)
assert g["wins"] == 4 and g["worse"] == 0 and g["pass"]
assert g["per_fixture"]["f4"] == "tie"
assert g["alt_pass"] and g["alt_each_metric"]["tokens"]["wins"] == 5
cand["f5"] = fx("1", "49/100")
g = lib.gate(base, cand)
assert g["per_fixture"]["f5"] == "worse" and not g["pass"]
cand["f5"] = fx("1/2", "1/2"); cand["f3"] = None
g = lib.gate(base, cand)
assert g["per_fixture"]["f3"] == "void" and g["wins"] == 3 and not g["pass"] and g["of"] == 6
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "ceiling: stop when fewer than 4 fixtures leave headroom on both metrics" {
  run python3 - "$K" <<'PY'
import sys
from fractions import Fraction as F
sys.path.insert(0, sys.argv[1])
import lib
full = {"tokens": F(1), "states": F(1)}
part = {"tokens": F(9, 10), "states": F(9, 10)}
half = {"tokens": F(9, 10), "states": F(1)}
base = {"a": part, "b": part, "c": part, "d": half, "e": full, "f": full}
c = lib.ceiling(base)
assert c["stop"] and c["headroom_fixtures"] == ["a", "b", "c"]
base["d"] = part
assert not lib.ceiling(base)["stop"]
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "report: a missing run scores 0, an excluded run is left out, two excluded void the fixture" {
  build a
  run python3 - "$T/a/k" "$T/o" "$K" <<'PY'
import json, os, shutil, subprocess, sys
kd, od, k = sys.argv[1:4]
rm = json.load(open(os.path.join(kd, "runmap.json")))
for rid, m in rm.items():
    if m["arm"] != "db-base":
        continue
    d = os.path.join(od, rid)
    os.makedirs(d)
    shutil.copy(os.path.join(kd, "design", m["fixture"] + ".DESIGN.md"), os.path.join(d, "DESIGN.md"))
    json.dump({"skill_applied": True, "evidence": "step 1", "files_read": []}, open(os.path.join(d, "run.json"), "w"))
ids = sorted(r for r, m in rm.items() if m["arm"] == "db-base")
f0 = rm[ids[0]]["fixture"]
same = sorted(r for r in ids if rm[r]["fixture"] == f0)
shutil.rmtree(os.path.join(od, same[0]))
def rep(*extra):
    out = subprocess.run([sys.executable, os.path.join(k, "score.py"), "report", kd, od, "--arms", "db-base", *extra],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)
r = rep()
a = r["arms"]["db-base"]
assert a["counts"]["missing"] == 1 and a["runs_used"] == 18
assert abs(a["per_fixture"][f0]["tokens"] - 2 / 3) < 1e-9
assert r["baseline_ceiling"]["stop"]
r = rep("--drop-missing")
assert r["arms"]["db-base"]["per_fixture"][f0]["tokens"] == 1.0
ex = os.path.join(od, "..", "ex.json")
json.dump(same[1:3], open(ex, "w"))
r = rep("--exclude", ex)
assert r["voided_fixtures"] == [f0] and r["arms"]["db-base"]["per_fixture"][f0] is None
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "report with both arms: gate, Newcombe, not-fired left out, invalid scores 0" {
  build a
  run python3 - "$T/a/k" "$T/o" "$K" <<'PY'
import json, os, shutil, subprocess, sys
sys.path.insert(0, sys.argv[3])
import lib
kd, od, k = sys.argv[1:4]
rm = json.load(open(os.path.join(kd, "runmap.json")))
for rid, m in rm.items():
    d = os.path.join(od, rid)
    os.makedirs(d)
    key = open(os.path.join(kd, "design", m["fixture"] + ".DESIGN.md")).read()
    # baseline keeps the key's first 12 lines and one state, so it is lower on both metrics
    text = key if m["arm"] == "db-cand" else "\n".join(key.splitlines()[:12]) + "\n## Components\n### button\n- states: hover\n"
    open(os.path.join(d, "DESIGN.md"), "w").write(text)
    json.dump({"skill_applied": True, "evidence": "step 1", "files_read": []}, open(os.path.join(d, "run.json"), "w"))
cand = sorted(r for r, m in rm.items() if m["arm"] == "db-cand")
json.dump({"skill_applied": False, "evidence": ""}, open(os.path.join(od, cand[0], "run.json"), "w"))
open(os.path.join(od, cand[1], "run.json"), "w").write("not json")
out = subprocess.run([sys.executable, os.path.join(k, "score.py"), "report", kd, od],
                     capture_output=True, text=True, check=True).stdout
r = json.loads(out)
c = r["arms"]["db-cand"]
assert c["counts"]["not_fired"] == 1 and c["counts"]["invalid"] == 1 and c["runs_used"] == 17
f1 = rm[cand[1]]["fixture"]
assert c["spread"][f1]["tokens"][0] == 0.0
g = r["gate"]
assert g["text"] == lib.GATE
assert set(g["per_fixture"].values()) <= {"win"}, g["per_fixture"]
assert g["wins"] == 6 and g["worse"] == 0 and g["pass"] and g["alt_pass"]
assert r["gate_alt_recall_floor"]["wins"] == 6 and r["gate_alt_recall_floor"]["pass"]
assert set(r["newcombe"]) == {"recall", "precision", "states"}
for m in ("recall", "states"):
    lo, hi = r["newcombe"][m]
    assert 0 < lo < hi
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "fixture CSS is compiled: no custom properties, stated 16px root, mixed color and unit spellings" {
  build a
  run python3 - "$T/a/w/fixtures" <<'PY'
import os, re, sys
for f in sorted(os.listdir(sys.argv[1])):
    css = open(os.path.join(sys.argv[1], f, "styles.css")).read()
    assert "var(" not in css and not re.search(r"--[\w-]+\s*:", css), f
    assert "html { font-size: 16px; }" in css
    assert re.search(r"#[0-9a-f]{6}\b", css) and re.search(r"#[0-9A-F]{3,6}\b", css) and "rgb(" in css
    assert re.search(r"\dpx\b", css) and re.search(r"\drem\b", css)
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "demo states render only in index-2.html; index.html shows none of them" {
  build a
  run python3 - "$T/a/k" "$T/a/w/fixtures" <<'PY'
import json, os, sys
k = json.load(open(os.path.join(sys.argv[1], "keys.json")))
for fid, e in k.items():
    d = os.path.join(sys.argv[2], fid)
    one, two = open(os.path.join(d, "index.html")).read(), open(os.path.join(d, "index-2.html")).read()
    assert e["demo"] and one != two, e["name"]
    for marker in ('aria-invalid="true"', " disabled>", 'aria-busy="true"'):
        assert marker not in one, (e["name"], marker)
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "non-tokens: the key lists the distractor plus near-duplicates, 8 per fixture" {
  build a
  run python3 - "$T/a/k" <<'PY'
import json, os, sys
k = json.load(open(os.path.join(sys.argv[1], "keys.json")))
for e in k.values():
    nt = e["non_tokens"]
    assert len(nt["colors"]) == 4 and len(nt["lengths"]) == 3 and len(nt["leading"]) == 1, e["name"]
    assert nt["colors"][0] == e["distractor"]["color"] and nt["lengths"][0] == e["distractor"]["length"]
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "naive baseline (every distinct declaration value, one per line) scores exactly these token F1 values" {
  build a
  run python3 - "$T/a/k" "$T/a/w/fixtures" "$K" <<'PY'
import json, os, re, sys
sys.path.insert(0, sys.argv[3])
import score
k = json.load(open(os.path.join(sys.argv[1], "keys.json")))
want = {  # [2tp, 2tp + fp + fn]: full recall, all 8 listed non-tokens written as false positives
    "brightwell-dental": [68, 76], "parcelpoint": [68, 76], "ledgerly": [68, 76],
    "millstone-bakery": [70, 78], "eastbrook-library": [68, 76], "fernside-vets": [68, 76],
}
for fid, e in k.items():
    css = open(os.path.join(sys.argv[2], fid, "styles.css")).read()
    naive = "\n".join(sorted({v.strip() for v in re.findall(r":\s*([^;{}]+?)\s*(?:;|})", css)}))
    r = score.score_text(e, naive)
    assert r["tokens"] == want[e["name"]], (e["name"], r["tokens"])
    assert r["recall"][0] == r["recall"][1] and r["non_tokens_emitted"] == 8
PY
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}
