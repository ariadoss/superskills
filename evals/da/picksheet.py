#!/usr/bin/env python3
"""Owner blind-pick sheet for one comparison, on the six PICK_TASKS.

  picksheet.py KEY WORK OUT --comparison pack-vs-fd     -> KEY/sheets/da-pack-vs-fd/index.html

Seeded shuffle (specs.PICK_SEED) of the task order and of which arm is A. Screenshots are copied in under
opaque names, so neither the file names nor the page show an arm. The map from sheet item to run ids goes to
KEY/sheets-map.json under "da-<comparison>" ({item: {task, A, B, X, Y}}).
The owner picks A, B or "no clear winner" per task and ticks "metaphor takes over" per page; the sheet's
Export button fills a JSON box to save as KEY/owner-picks-<comparison>.json. A task whose page is missing on
either side is left off the sheet and reported on stderr.
"""
import argparse
import hashlib
import html
import json
import os
import random
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import score  # noqa: E402
import specs  # noqa: E402


def opaque(*parts):
    return hashlib.sha256("|".join(("da-sheet",) + parts).encode()).hexdigest()[:12]


def plan(key, work, out, cname):
    _, x, y, _ = [c for c in specs.COMPARISONS if c[0] == cname][0]
    rng = random.Random("%d|%s" % (specs.PICK_SEED, cname))
    tasks = list(specs.PICK_TASKS)
    rng.shuffle(tasks)
    dropped = score.skill_called(work)
    items, skipped = [], []
    for t in tasks:
        rx, ry = score.rid_of(key, x, t), score.rid_of(key, y, t)
        x_first = rng.random() < 0.5
        if not (score.present(rx, work, out, dropped) and score.present(ry, work, out, dropped)):
            skipped.append(t)
            continue
        a, b = (rx, ry) if x_first else (ry, rx)
        items.append({"item": "i" + opaque(cname, t), "task": t, "A": a, "B": b, "X": rx, "Y": ry})
    return items, skipped


PAGE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Blind pick</title>
<style>
body{font:16px/1.5 system-ui,sans-serif;margin:24px;color:#1d1d1f;background:#f4f4f2}
section{background:#fff;padding:16px 20px;margin:0 0 32px;border-radius:6px}
.pair{display:grid;grid-template-columns:1fr 1fr;gap:20px}
.pair img{width:100%;display:block;margin:0 0 8px;border:1px solid #ccc}
h2{margin:0 0 4px}
fieldset{border:0;padding:8px 0;margin:0}
label{margin-right:18px}
textarea{width:100%;height:160px}
</style></head><body>
<h1>Which page would you pick?</h1>
<p>Each task shows two pages built from the same brief: desktop screenshots first, then the phone page cut into
screens, read left to right. Pick one, or "no clear winner". Tick "metaphor takes over" on any page where the
subject's metaphor or colour takes over the page. When done, press Export and save the box as the file named
under it.</p>
@@items@@
<button id="exp" type="button">Export</button>
<p>Save as <code>@@save@@</code></p>
<textarea id="out" readonly></textarea>
<script>
document.getElementById("exp").onclick = function () {
  var picks = {}, metaphor = {};
  document.querySelectorAll("section[data-item]").forEach(function (s) {
    var id = s.dataset.item, c = s.querySelector("input[type=radio]:checked");
    picks[id] = c ? c.value : "unanswered";
    metaphor[id] = {A: s.querySelector("input[data-m=A]").checked, B: s.querySelector("input[data-m=B]").checked};
  });
  document.getElementById("out").value = JSON.stringify({comparison: "@@cname@@", picks: picks, metaphor: metaphor}, null, 1);
};
</script></body></html>
"""


def side(letter, imgs):
    return ("<div><h3>Page %s</h3>%s<label><input type=\"checkbox\" data-m=\"%s\"> metaphor takes over</label></div>"
            % (letter, "".join('<img src="%s" alt="">' % html.escape(i) for i in imgs), letter))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("key")
    ap.add_argument("work")
    ap.add_argument("out")
    ap.add_argument("--comparison", required=True, choices=[c[0] for c in specs.COMPARISONS])
    a = ap.parse_args(argv)
    items, skipped = plan(a.key, a.work, a.out, a.comparison)
    sheet = "da-" + a.comparison
    sdir = os.path.join(a.key, "sheets", sheet)
    os.makedirs(sdir, exist_ok=True)
    brief = {t["name"]: t["brief"] for t in specs.TASKS}
    blocks = []
    for n, it in enumerate(items, 1):
        sides = []
        for letter in ("A", "B"):
            imgs = []
            for f in score.shot_files(a.key, it[letter]):
                name = opaque(sheet, it["item"], letter, f) + ".png"
                shutil.copyfile(os.path.join(a.key, "shots", it[letter], f), os.path.join(sdir, name))
                imgs.append(name)
            sides.append(side(letter, imgs))
        radios = "".join('<label><input type="radio" name="%s" value="%s"> %s</label>' % (it["item"], v, lab)
                         for v, lab in (("A", "Page A"), ("B", "Page B"), ("none", "no clear winner")))
        blocks.append('<section data-item="%s"><h2>Task %d</h2><p>%s</p><div class="pair">%s</div><fieldset>%s</fieldset></section>'
                      % (it["item"], n, html.escape(brief[it["task"]]), "".join(sides), radios))
    with open(os.path.join(sdir, "index.html"), "w", encoding="utf-8") as f:
        f.write(PAGE.replace("@@items@@", "\n".join(blocks)).replace("@@cname@@", a.comparison)
                .replace("@@save@@", html.escape(os.path.join(a.key, "owner-picks-%s.json" % a.comparison))))
    mp = os.path.join(a.key, "sheets-map.json")
    smap = score.load(mp) if os.path.exists(mp) else {}
    smap[sheet] = {it["item"]: {k: it[k] for k in ("task", "A", "B", "X", "Y")} for it in items}
    score.dump(mp, smap)
    if skipped:
        print("left off (a page is missing): " + ", ".join(skipped), file=sys.stderr)
    print(os.path.join(sdir, "index.html"))


if __name__ == "__main__":
    main()
