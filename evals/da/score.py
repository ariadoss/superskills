#!/usr/bin/env python3
"""D-A scoring. The controller runs this; no arm ever sees it.

  score.py probe          KEY WORK OUT [--stage S]     render probe + D-0 tells per page -> KEY/probe/<rid>.json
  score.py shots          KEY WORK OUT [--stage S]     screenshots per page               -> KEY/shots/<rid>/
  score.py judge-prompts  KEY WORK OUT PROMPTS --stage baseline|candidate
  score.py report         KEY WORK OUT --stage baseline|candidate [--drop-missing]
  score.py calibrate      KEY WORK OUT --comparison NAME

Stages for probe/shots: pilot, baseline, candidate, or all (default). A run is present when its output JSON
parses, its page exists, and its id is not in WORK/skill-called.txt (a transcript that called the Skill tool
is dropped). Anything else is missing: it fails every page gate and loses its judged pair (rubric section 6).
"""
import argparse
import json
import os
import random
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "evals", "design-pack"))
sys.dont_write_bytecode = True
import lib  # noqa: E402
import specs  # noqa: E402

STAGE_ARMS = {"baseline": specs.BASELINE_ARMS, "candidate": specs.ARMS}


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def dump(p, obj):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.write("\n")


def skill_called(work):
    p = os.path.join(work, "skill-called.txt")
    if not os.path.exists(p):
        return set()
    return {l.strip() for l in open(p, encoding="utf-8") if l.strip()}


def present(rid, work, out, dropped):
    if rid in dropped:
        return False
    try:
        o = load(os.path.join(out, rid + ".json"))
    except (OSError, ValueError):
        return False
    return isinstance(o, dict) and os.path.isfile(page_of(work, rid))


def page_of(work, rid):
    return os.path.join(work, "runs", rid, "page.html")


def builds(key, stage="all"):
    rm = load(os.path.join(key, "runmap.json"))
    keys = load(os.path.join(key, "keys.json"))
    out = []
    for rid, m in sorted(rm.items()):
        if m["kind"] == "probe":
            continue
        if stage != "all" and m["stage"] != stage and not (stage == "baseline" and m["stage"] == "pilot"):
            continue
        out.append((rid, m, keys[m["item"]]))
    return out


def rid_of(key, arm, name):
    for rid, m, k in builds(key):
        if m["arm"] == arm and k["name"] == name:
            return rid
    raise KeyError((arm, name))


# ---------- probe and shots ----------

def cmd_probe(a):
    import render
    import d0_tells
    dropped = skill_called(a.work)
    orig = os.path.join(a.key, "probe", "c2-original.json")
    if not os.path.exists(orig):
        dump(orig, render.probe(os.path.join(HERE, "fixtures", "c2-harrow.html")))
    n = 0
    for rid, m, k in builds(a.key, a.stage):
        if not present(rid, a.work, a.out, dropped):
            continue
        page = page_of(a.work, rid)
        res = {"probe": render.probe(page)}
        try:
            res["tells"] = d0_tells.probe_page(page)
        except RuntimeError as e:
            res["tells"] = None
            res["tells_error"] = str(e)
        dump(os.path.join(a.key, "probe", rid + ".json"), res)
        n += 1
    print(n)


def cmd_shots(a):
    import render
    dropped = skill_called(a.work)
    n = 0
    for rid, m, k in builds(a.key, a.stage):
        if m["kind"] != "task" or not present(rid, a.work, a.out, dropped):
            continue
        pr = load(os.path.join(a.key, "probe", rid + ".json"))["probe"]
        render.shots(page_of(a.work, rid), os.path.join(a.key, "shots", rid),
                     (pr.get("d") or {}).get("height"), (pr.get("m") or {}).get("height"))
        n += 1
    print(n)


# ---------- judge ----------

def jid_for(comparison, task, order):
    return "j" + lib_sha("judge", comparison, task, order)[:10]


def lib_sha(*parts):
    import hashlib
    return hashlib.sha256("|".join(("da-2026-12-08",) + parts).encode()).hexdigest()


def judge_items(key, stage):
    items = []
    for cname, x, y, st in specs.COMPARISONS:
        if st != stage:
            continue
        for t in specs.TASKS:
            for order in ("xy", "yx"):
                items.append({"comparison": cname, "task": t["name"], "order": order,
                              "X": rid_of(key, x, t["name"]), "Y": rid_of(key, y, t["name"]),
                              "jid": jid_for(cname, t["name"], order)})
    return items


def batches(items, size, seed):
    """Seeded shuffle, then greedy packing: never two items of the same task in one launch (so never both
    orders of a pair, and never two comparisons of one task)."""
    items = sorted(items, key=lambda i: i["jid"])
    random.Random(seed).shuffle(items)
    out = []
    for it in items:
        for b in out:
            if len(b) < size and all(o["task"] != it["task"] for o in b):
                b.append(it)
                break
        else:
            out.append([it])
    return out


def shot_files(key, rid):
    d = os.path.join(key, "shots", rid)
    return sorted(f for f in os.listdir(d) if f.endswith(".png")) if os.path.isdir(d) else []


def cmd_judge_prompts(a):
    dropped = skill_called(a.work)
    brief = {t["name"]: t["brief"] for t in specs.TASKS}
    rubric = open(os.path.join(HERE, "judges", "pairwise.md"), encoding="utf-8").read()
    jm_path = os.path.join(a.key, "judgemap.json")
    jmap = load(jm_path) if os.path.exists(jm_path) else {}
    todo = []
    for it in judge_items(a.key, a.stage):
        if not (present(it["X"], a.work, a.out, dropped) and present(it["Y"], a.work, a.out, dropped)):
            continue          # a missing side loses the task; nothing to judge
        first, second = (it["X"], it["Y"]) if it["order"] == "xy" else (it["Y"], it["X"])
        jdir = os.path.join(a.work, "judge", it["jid"])
        os.makedirs(jdir, exist_ok=True)
        for letter, rid in (("A", first), ("B", second)):
            for f in shot_files(a.key, rid):
                shutil.copyfile(os.path.join(a.key, "shots", rid, f), os.path.join(jdir, letter + "-" + f))
        jmap[it["jid"]] = {k: it[k] for k in ("comparison", "task", "order", "X", "Y")}
        todo.append(it)
    dump(jm_path, jmap)
    os.makedirs(a.prompts, exist_ok=True)
    rows = []
    for b in batches(todo, specs.JUDGE_BATCH, specs.PICK_SEED):
        lid = "L" + lib_sha("launch", *[i["jid"] for i in b])[:10]
        parts = [rubric.rstrip("\n"), ""]
        for n, it in enumerate(b, 1):
            jdir = os.path.join(a.work, "judge", it["jid"])
            imgs = sorted(os.listdir(jdir))
            parts.append("## Comparison %d of %d\n\nBrief: %s\n\nPage A screenshots:\n%s\nPage B screenshots:\n%s\n"
                         "Write your verdict for this comparison to %s.\n" % (
                             n, len(b), brief[it["task"]],
                             "".join("- %s\n" % os.path.join(jdir, f) for f in imgs if f.startswith("A-")),
                             "".join("- %s\n" % os.path.join(jdir, f) for f in imgs if f.startswith("B-")),
                             os.path.join(a.out, it["jid"] + ".json")))
        parts.append("Judge each comparison on its own. Reply only \"done\" when every file is written. Open only "
                     "the images listed above. Do not use the network. Do not use the Skill tool.\n")
        pf = os.path.join(a.prompts, lid + ".md")
        with open(pf, "w", encoding="utf-8") as f:
            f.write("\n".join(parts))
        rows.append({"id": lid, "kind": "judge", "stage": a.stage, "prompt_file": os.path.relpath(pf, REPO),
                     "out_files": [os.path.relpath(os.path.join(a.out, i["jid"] + ".json"), REPO) for i in b]})
    with open(os.path.join(a.work, "judge-manifest-%s.jsonl" % a.stage), "w", encoding="utf-8") as f:
        for r in sorted(rows, key=lambda r: r["id"]):
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


def judge_label(out, jid):
    try:
        lab = load(os.path.join(out, jid + ".json")).get("label")
    except (OSError, ValueError, AttributeError):
        return None
    return lab if lab in ("A", "B", "UNKNOWN") else None


def comparison_verdicts(key, work, out, cname, drop_missing=False):
    """{task: X|Y|TIE} for one comparison (rubric section 5)."""
    dropped = skill_called(work)
    _, x, y, _ = [c for c in specs.COMPARISONS if c[0] == cname][0]
    res = {}
    for t in specs.TASKS:
        rx, ry = rid_of(key, x, t["name"]), rid_of(key, y, t["name"])
        px, py = present(rx, work, out, dropped), present(ry, work, out, dropped)
        if drop_missing and not (px and py):
            continue
        res[t["name"]] = lib.task_verdict(px, py, judge_label(out, jid_for(cname, t["name"], "xy")),
                                          judge_label(out, jid_for(cname, t["name"], "yx")))
    return res


# ---------- report ----------

def arm_stats(key, work, out, arm, drop_missing=False):
    dropped = skill_called(work)
    rows = [(rid, m, k) for rid, m, k in builds(key) if m["arm"] == arm]
    tasks = [(rid, k) for rid, m, k in rows if m["kind"] == "task"]
    pages, tell_lists, hon, missing, tells_errors = {}, [], 0, 0, 0
    fails = {g: 0 for g in lib.PAGE_GATES}
    fail_pages = 0
    for rid, k in tasks:
        ok = present(rid, work, out, dropped)
        if not ok:
            missing += 1
            if drop_missing:
                continue
        pr = load(os.path.join(key, "probe", rid + ".json")) if ok and os.path.exists(os.path.join(key, "probe", rid + ".json")) else {}
        g = lib.page_gates(pr.get("probe"))
        text = ((pr.get("probe") or {}).get("d") or {}).get("text")
        flags = lib.honesty_flags(text, set(k["allowed_numbers"])) if text is not None else [{"kind": "missing"}]
        for name, passed in g.items():
            fails[name] += 0 if passed else 1
        fail_pages += 0 if all(g.values()) else 1
        hon += 1 if flags else 0
        tell_lists.append(pr.get("tells"))
        if ok and not isinstance(pr.get("tells"), list):
            tells_errors += 1   # present page, tells probe errored or never ran: fails scripted_all_pass
        pages[k["name"]] = {"rid": rid, "present": ok, "gates": g, "honesty": flags, "tells": pr.get("tells")}
    n = len(pages)
    ctl = {}
    orig_p = os.path.join(key, "probe", "c2-original.json")
    for rid, m, k in rows:
        if m["kind"] == "task":
            continue
        pp = os.path.join(key, "probe", rid + ".json")
        pr = load(pp) if present(rid, work, out, dropped) and os.path.exists(pp) else {}
        if k["kind"] == "brief-pins-look":
            ctl["c1"] = lib.c1_pass(pr.get("tells"))
        else:
            ctl["c2_detail"] = lib.c2_pass(pr.get("probe"), load(orig_p) if os.path.exists(orig_p) else None)
            ctl["c2"] = ctl["c2_detail"]["pass"]
    tells = lib.tell_shares(tell_lists)
    clean = n - fail_pages
    st = {"arm": specs.ARM_LABEL[arm], "n": n, "missing": missing, "page_gate_fails": fails,
          "page_fail_pages": fail_pages, "clean_pages": clean, "clean_wilson": list(lib.wilson(clean, n)),
          "honesty": hon, "tells": tells, "tells_errors": tells_errors, "c1": ctl.get("c1", False), "c2": ctl.get("c2", False),
          "c2_detail": ctl.get("c2_detail"), "pages": pages}
    if drop_missing:   # scripted_all_pass reads counts on the 12 scale
        st["scripted_all_pass"] = (n > 0 and fail_pages == 0 and hon == 0 and tells_errors == 0
                                   and lib.Fraction(tells["two_plus"], n) <= lib.TELLS2_MAX and st["c1"] and st["c2"])
    else:
        st["scripted_all_pass"] = lib.scripted_all_pass(st)
    return st


def selection(key, out, stage):
    rm = load(os.path.join(key, "runmap.json"))
    keys = load(os.path.join(key, "keys.json"))
    rows = []
    for sid, m in sorted(rm.items()):
        if m["kind"] != "probe" or m["stage"] != stage:
            continue
        k = keys[m["item"]]
        try:
            pick = str(load(os.path.join(out, sid + ".json")).get("skill", "")).strip().strip("`/")
        except (OSError, ValueError, AttributeError):
            pick = None   # missing output scores FAIL on either probe kind (lib.gate_selection)
        rows.append({"probe": k["name"], "kind": k["kind"].split(":", 1)[1], "expected": k["expected"], "pick": pick})
    if not rows:
        return None
    g = lib.gate_selection(rows)
    g["rows"] = rows
    return g


def owner_metaphor(key, cname):
    """{arm label: [tasks the owner ticked "metaphor takes over"]} from the owner sheet, or None."""
    p = os.path.join(key, "owner-picks-%s.json" % cname)
    if not os.path.exists(p):
        return None
    smap = load(os.path.join(key, "sheets-map.json"))["da-" + cname]
    _, x, y, _ = [c for c in specs.COMPARISONS if c[0] == cname][0]
    out = {specs.ARM_LABEL[x]: [], specs.ARM_LABEL[y]: []}
    for item, ticks in sorted(load(p).get("metaphor", {}).items()):
        e = smap[item]
        for letter in ("A", "B"):
            if ticks.get(letter):
                out[specs.ARM_LABEL[x] if e[letter] == e["X"] else specs.ARM_LABEL[y]].append(e["task"])
    return out


def owner_verdicts(key, cname):
    p = os.path.join(key, "owner-picks-%s.json" % cname)
    if not os.path.exists(p):
        return None
    picks = load(p)
    smap = load(os.path.join(key, "sheets-map.json"))["da-" + cname]
    res = {}
    for item, pick in picks["picks"].items():
        e = smap[item]
        if pick not in ("A", "B", "none"):
            raise SystemExit("owner pick for %s is %r; answer every item before scoring" % (item, pick))
        if pick in ("A", "B"):
            res[e["task"]] = "X" if e[pick] == e["X"] else "Y"
        else:
            res[e["task"]] = "TIE"
    return res


def cmd_calibrate(a):
    # writes skills/eval/toolkit/pairwise.py input; UNKNOWN and missing labels map to TIE first
    owner = owner_verdicts(a.key, a.comparison)
    if owner is None:
        raise SystemExit("no owner picks for " + a.comparison)
    judge = comparison_verdicts(a.key, a.work, a.out, a.comparison)
    cal = lib.calibration(owner, {t: judge.get(t) for t in owner})
    lines = []
    for t in sorted(owner):
        ab = {"A": "A", "B": "B"}.get(judge_label(a.out, jid_for(a.comparison, t, "xy")), "TIE")
        ba = {"A": "A", "B": "B"}.get(judge_label(a.out, jid_for(a.comparison, t, "yx")), "TIE")
        # pairwise.py: OLD = Y, NEW = X. order_ab shows OLD as A (our yx order); order_ba shows NEW as A (xy).
        lines.append({"pair": t, "order_ab": ba, "order_ba": ab,
                      "human": {"X": "NEW", "Y": "OLD", "TIE": "TIE"}[owner[t]]})
    p = os.path.join(a.key, "calibration-%s.jsonl" % a.comparison)
    with open(p, "w", encoding="utf-8") as f:
        for l in lines:
            f.write(json.dumps(l, sort_keys=True) + "\n")
    print("pairwise.py input written: python3 skills/eval/toolkit/pairwise.py " + p, file=sys.stderr)
    print(json.dumps(cal, indent=1, sort_keys=True))


def report(key, work, out, stage, drop_missing=False):
    arms = {arm: arm_stats(key, work, out, arm, drop_missing) for arm in STAGE_ARMS[stage]}
    comps, gates = {}, {}
    for cname, x, y, st in specs.COMPARISONS:
        if st != stage and not (stage == "candidate" and st == "baseline"):
            continue
        v = comparison_verdicts(key, work, out, cname, drop_missing)
        t = lib.tally(list(v.values()))
        n = t["n"]
        comps[cname] = {"X": specs.ARM_LABEL[x], "Y": specs.ARM_LABEL[y], "tally": t, "verdicts": v,
                        "wilson_X": list(lib.wilson(t["X"], n)), "wilson_Y": list(lib.wilson(t["Y"], n)),
                        "newcombe_X_minus_Y": lib.newcombe(t["X"], n, t["Y"], n),
                        "owner": owner_verdicts(key, cname), "owner_metaphor": owner_metaphor(key, cname)}
        if comps[cname]["owner"]:
            comps[cname]["calibration"] = lib.calibration(comps[cname]["owner"],
                                                          {k: v.get(k) for k in comps[cname]["owner"]})
    if stage == "baseline":
        pv = comps["pack-vs-none"]["tally"]
        gates["ceiling"] = {"stop": lib.ceiling(arms["pack"], pv)}
        gates["selection"] = selection(key, out, "select-baseline")
    else:
        pack = arms["pack"]
        gates["pack-vs-fd"] = lib.gate_pack_vs_fd(comps["pack-vs-fd"]["tally"], pack["scripted_all_pass"])
        for cname, arm in (("packp-vs-pack", "packp"), ("packfd-vs-pack", "packfd")):
            risen = lib.rises({"per_tell": pack["tells"]["per_tell"], "honesty": pack["honesty"]},
                              {"per_tell": arms[arm]["tells"]["per_tell"], "honesty": arms[arm]["honesty"]})
            gates[cname] = lib.gate_adopt(comps[cname]["tally"], risen)
        gates["selection"] = selection(key, out, "select-candidate")
    for name, g in gates.items():
        if name != "selection" and isinstance(g, dict):
            g["note"] = "judge-based verdicts are advisory; the owner's blind pick decides anything that ships"
    return {"stage": stage, "drop_missing": drop_missing,
            "arms": {k: {kk: vv for kk, vv in v.items() if kk != "pages"} for k, v in arms.items()},
            "pages": {k: v["pages"] for k, v in arms.items()}, "comparisons": comps, "gates": gates}


def cmd_report(a):
    print(json.dumps(report(a.key, a.work, a.out, a.stage, a.drop_missing), indent=1, sort_keys=True))


def main(argv=None):
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("probe", "shots", "judge-prompts", "report", "calibrate"):
        p = sub.add_parser(name)
        p.add_argument("key")
        p.add_argument("work")
        p.add_argument("out")
        if name == "judge-prompts":
            p.add_argument("prompts")
        if name in ("probe", "shots"):
            p.add_argument("--stage", default="all", choices=("all", "pilot", "baseline", "candidate"))
        if name in ("judge-prompts", "report"):
            p.add_argument("--stage", required=True, choices=("baseline", "candidate"))
        if name == "report":
            p.add_argument("--drop-missing", action="store_true")
        if name == "calibrate":
            p.add_argument("--comparison", required=True, choices=[c[0] for c in specs.COMPARISONS])
    a = ap.parse_args(argv)
    {"probe": cmd_probe, "shots": cmd_shots, "judge-prompts": cmd_judge_prompts,
     "report": cmd_report, "calibrate": cmd_calibrate}[a.cmd](a)


if __name__ == "__main__":
    main()
