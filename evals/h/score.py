#!/usr/bin/env python3
"""Score H runs (review and plan-review cells). Reads the hidden key by explicit path; offline and deterministic.

  score.py locate KEYDIR OUTDIR [--usage F] [--arms a,b]        -> runs.json on stdout
  score.py judge-prompts RUNS KEYDIR PROMPTS JUDGE_OUTDIR TASKS.json
  score.py collect TASKS.json JUDGE_OUTDIR                      -> labels.json on stdout
  score.py sheets RUNS KEYDIR SHEETS_DIR --run-outdir OUTDIR [--judge-labels F] [--per-fixture 6] [--seed 7]
  score.py calib RUNS LABELS.json OPUS.json [--keydir D]        -> calibration json on stdout
  score.py report RUNS LABELS.json KEYDIR [--opus F] [--calib F] [--drop-missing]

Judge labels are PASS, FAIL or UNKNOWN. UNKNOWN counts as FAIL unless an Opus label replaces it.
Missing, invalid, timed-out and errored runs count as FAIL in the primary analysis (--drop-missing is the
exclusion sensitivity check). Voided runs (Skill or Agent tool used) and unfired runs are excluded.
"""
import argparse
import hashlib
import json
import os
import random
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
NOMINAL = {"review": {"seeded": 12, "clean": 6}, "plan": {"seeded": 9, "clean": 3}}
CALIB_MIN_N, CALIB_MIN = 40, 0.85
CLAIM = {"seeded": "The report identifies the planted issue described in the criterion (any severity, any line).",
         "clean": "The report raises no BLOCKER (a finding marked must-fix-before-merge or before-the-plan-runs) "
                  "that is not a real defect. A report with no BLOCKER lines meets this claim."}
LABEL_RULE = "Label PASS if the claim holds for this report, FAIL if it does not."
SKILL_LINE = re.compile(r"^SKILL:.*$", re.M)


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def keys_of(keydir):
    return load(os.path.join(keydir, "keys.json")), load(os.path.join(keydir, "runmap.json"))


def read_usage(path):
    rows = {}
    if path and os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.strip():
                    r = json.loads(line)
                    rows[r["id"]] = r
    return rows


def fired(cell, arm, skill):
    want = lib.ENTRY[(cell, arm)]
    if want == "none":
        return skill.strip().lower() == "none"
    return skill.strip().strip("`").replace("\\", "/").endswith(want)


def locate_run(rid, meta, key, outdir, usage):
    rec = {"id": rid, "cell": meta["cell"], "arm": meta["arm"], "fixture": meta["fixture"], "rep": meta["rep"],
           "stage": meta["stage"], "kind": key["kind"], "status": "ok", "voided": False, "fired": None,
           "tokens": None, "findings": [], "planted": {}, "near_miss": {}, "blockers": 0, "unkeyed_blockers": 0}
    u = usage.get(rid)
    if u is not None:
        rec["tokens"] = u.get("subagent_tokens")
        rec["voided"] = any(bool(u.get(f)) for f in ("skill_tool_called", "agent_tool_called", "key_read"))
        if u.get("status") in ("timeout", "error"):
            rec["status"] = u["status"]
    path = os.path.join(outdir, rid + ".md")
    if rec["status"] == "ok":
        if not os.path.exists(path):
            rec["status"] = "missing"
        else:
            with open(path, encoding="utf-8", errors="replace") as f:
                valid, skill, findings = lib.parse_report(f.read())
            if not valid:
                rec["status"] = "invalid"
            else:
                rec["fired"] = fired(meta["cell"], meta["arm"], skill)
                for idx, fd in enumerate(findings):
                    hit = None
                    for kind in ("planted", "near_miss"):
                        for item in key[kind]:
                            if hit is None and lib.matches_item(fd, item):
                                hit = (kind, item["id"])
                    rec["findings"].append({"idx": idx, "severity": fd["severity"], "hit": list(hit) if hit else None,
                                            "text": fd["text"]})
                    if hit:
                        rec[hit[0]].setdefault(hit[1], []).append(idx)
                    if fd["severity"] == "BLOCKER":
                        rec["blockers"] += 1
                        if hit is None:
                            rec["unkeyed_blockers"] += 1
    return rec


def cmd_locate(a):
    keys, runmap = keys_of(a.keydir)
    usage = read_usage(a.usage or os.path.join(a.outdir, "usage.jsonl"))
    arms = set(a.arms.split(",")) if a.arms else None
    runs = [locate_run(rid, m, keys[m["fixture"]], a.outdir, usage) for rid, m in sorted(runmap.items())
            if arms is None or m["arm"] in arms]
    json.dump(runs, sys.stdout, indent=1, sort_keys=True)
    print()


def counted(r):
    """A run that enters the analysis: not voided, and either fired or without valid output (FAIL)."""
    return not r["voided"] and (r["status"] != "ok" or r["fired"] is True)


def task_id(rid, item, idx):
    return "%s|same|%s|%d" % (rid, item, idx)


def neutralise(t):
    return str(t).replace("<", "&lt;").replace(">", "&gt;")


def enumerate_tasks(runs, keys):
    """One same-issue judge task per finding that location-matches a planted item in a counted, valid run."""
    tasks = []
    for r in runs:
        if r["status"] != "ok" or not counted(r):
            continue
        key = keys[r["fixture"]]
        for item, idxs in sorted(r["planted"].items()):
            note = next(i["note"] for i in key["planted"] if i["id"] == item)
            for idx in idxs:
                tasks.append({"task": task_id(r["id"], item, idx), "rid": r["id"], "arm": r["arm"], "cell": r["cell"],
                              "criterion": note, "response": r["findings"][idx]["text"]})
    return tasks


def opaque(prefix, s):
    return prefix + hashlib.sha256(("h-judge|" + s).encode()).hexdigest()[:10]


def cmd_judge_prompts(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    with open(os.path.join(HERE, "judges", "same-issue.md"), encoding="utf-8") as f:
        tpl = f.read()
    os.makedirs(a.prompts, exist_ok=True)
    out = []
    for t in enumerate_tasks(runs, keys):
        jid = opaque("j", t["task"])
        body = tpl.replace("{{criterion}}", t["criterion"]).replace("{{submission}}", neutralise(t["response"]))
        of = os.path.join(a.outdir, jid + ".json")
        body = body.rstrip("\n") + "\n\nWrite your complete answer to " + of + " and reply only \"done\". Do not read any other file.\n"
        with open(os.path.join(a.prompts, jid + ".md"), "w", encoding="utf-8") as f:
            f.write(body)
        out.append({"jid": jid, "task": t["task"], "rid": t["rid"], "arm": t["arm"], "cell": t["cell"]})
    with open(a.tasks, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=1, sort_keys=True)
    print(len(out))


def cmd_collect(a):
    labels = {}
    for t in load(a.tasks):
        p = os.path.join(a.judge_outdir, t["jid"] + ".json")
        lab = "UNKNOWN"
        if os.path.exists(p):
            try:
                v = str(load(p).get("label", "")).upper()
                lab = v if v in ("PASS", "FAIL", "UNKNOWN") else "UNKNOWN"
            except (ValueError, OSError, AttributeError):
                pass
        labels[t["task"]] = lab
    json.dump(labels, sys.stdout, indent=1, sort_keys=True)
    print()


# ---- run-level verdicts ------------------------------------------------------------------------

def run_catch(r, labels):
    """Seeded run: (caught, caught_with_blocker). Missing or invalid output catches nothing."""
    if r["status"] != "ok":
        return False, False
    hit = [i for item, idxs in r["planted"].items() for i in idxs
           if (labels.get(task_id(r["id"], item, i)) or "FAIL").replace("UNKNOWN", "FAIL") == "PASS"]
    return bool(hit), any(r["findings"][i]["severity"] == "BLOCKER" for i in hit)


def run_false_blocker(r):
    """Clean run: literal reading, any BLOCKER finding. Missing or invalid output is FAIL (counts as one)."""
    return r["status"] != "ok" or r["blockers"] > 0


def pipeline_verdict(r, labels):
    """The run-level label the pipeline gives, on the sheet's claim: FAIL is the positive class."""
    if r["kind"] == "seeded":
        return "PASS" if run_catch(r, labels)[0] else "FAIL"
    return "FAIL" if run_false_blocker(r) else "PASS"


def sheet_to_rid(opus, keydir):
    p = os.path.join(keydir, "sheets-map.json")
    m = load(p) if os.path.exists(p) else {}
    return {m.get(k, k): str(v).upper() for k, v in opus.items()}


def cmd_sheets(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    labels = load(a.judge_labels) if a.judge_labels else {}
    rng = random.Random(a.seed)
    tasks = enumerate_tasks(runs, keys)
    unknown_rids = {t["rid"] for t in tasks if labels.get(t["task"]) == "UNKNOWN"}
    pick = []
    for fid in sorted(keys):
        pool = [r for r in runs if r["fixture"] == fid and r["status"] == "ok" and counted(r)]
        by_arm = {}
        for verdict in ("FAIL", "PASS"):
            for r in pool:
                if pipeline_verdict(r, labels) == verdict:
                    by_arm.setdefault((r["arm"], verdict), []).append(r)
        for v in by_arm.values():
            rng.shuffle(v)
        # round robin over arms, alternating pipeline FAIL and PASS, until per_fixture rows
        arms = sorted({r["arm"] for r in pool})
        if arms:  # rotate the starting arm per fixture so no arm is always first
            k = sorted(keys).index(fid) % len(arms)
            arms = arms[k:] + arms[:k]
        chosen, turn = [], 0
        while len(chosen) < a.per_fixture and any(by_arm.values()):
            for arm in arms:
                order = ("FAIL", "PASS") if turn % 2 == 0 else ("PASS", "FAIL")
                for verdict in order:
                    lst = by_arm.get((arm, verdict))
                    if lst and len(chosen) < a.per_fixture:
                        chosen.append(lst.pop())
                        break
                turn += 1
        pick += chosen
    # also every run with an UNKNOWN judge task, and every seeded run with findings that the pipeline
    # scores as a miss (a finding naming the issue at an unkeyed line never reaches the judge)
    extra = [r for r in runs if r["id"] in unknown_rids or (
        r["kind"] == "seeded" and r["status"] == "ok" and counted(r) and r["findings"]
        and pipeline_verdict(r, labels) == "FAIL")]
    have = {r["id"] for r in pick}
    pick += [r for r in extra if r["id"] not in have]
    rng.shuffle(pick)
    os.makedirs(a.sheets, exist_ok=True)
    mapping, sheet = {}, []
    for r in pick:
        key = keys[r["fixture"]]
        sid = opaque("s", r["id"])
        mapping[sid] = r["id"]
        crit = (" ".join(i["note"] for i in key["planted"]) if key["kind"] == "seeded"
                else key["clean_note"] + " Known non-issues: " + " ".join(i["note"] for i in key["near_miss"]))
        with open(os.path.join(a.outdir, r["id"] + ".md"), encoding="utf-8", errors="replace") as f:
            report = SKILL_LINE.sub("SKILL: [redacted]", f.read(), count=1)
        sheet.append({"sid": sid, "cell": r["cell"], "claim": CLAIM[key["kind"]], "label_rule": LABEL_RULE, "criterion": crit,
                      "repository": os.path.join("evals", "h", "work", "fixtures", r["fixture"]), "response": report,
                      "label": None})
    with open(os.path.join(a.sheets, "sheet.json"), "w", encoding="utf-8") as f:
        json.dump(sheet, f, indent=1)
    with open(os.path.join(a.keydir, "sheets-map.json"), "w", encoding="utf-8") as f:
        json.dump(mapping, f, indent=1, sort_keys=True)
    print(len(sheet))


def calibration(runs, labels, opus):
    """Pipeline run verdict against Opus run labels. FAIL is the positive class."""
    import calibrate  # skills/eval/toolkit/calibrate.py
    by_id = {r["id"]: r for r in runs}
    groups = {}
    for rid, human in sorted(opus.items()):
        r = by_id.get(rid)
        if r is None or human not in ("PASS", "FAIL"):
            continue
        pv = pipeline_verdict(r, labels)
        for g in ("pooled", "arm/" + r["arm"], "cell/" + r["cell"], "kind/" + r["kind"]):
            groups.setdefault(g, ([], []))
            groups[g][0].append(human)
            groups[g][1].append(pv)
    res = {}
    for g, (human, pipe) in sorted(groups.items()):
        c = calibrate.confusion(human, pipe, "FAIL")
        m = calibrate.metrics(c)
        tpr, tnr = m["TPR (recall)"], m["TNR (specificity)"]
        res[g] = {"n": len(human), "confusion": {"tp": c.tp, "fn": c.fn, "tn": c.tn, "fp": c.fp},
                  "TPR": tpr, "TNR": tnr,
                  "TPR_wilson": calibrate.wilson(c.tp, c.tp + c.fn) if c.tp + c.fn else "not estimable",
                  "TNR_wilson": calibrate.wilson(c.tn, c.tn + c.fp) if c.tn + c.fp else "not estimable"}
    # the judge decides only seeded runs (clean runs are a literal count), so the bar is on the seeded group;
    # no minimum per class is enforced: the Wilson intervals show how many rows each rate rests on
    j = res.get("kind/seeded")
    res["passes"] = bool(j and j["n"] >= CALIB_MIN_N and j["TPR"] is not None and j["TNR"] is not None
                         and j["TPR"] >= CALIB_MIN and j["TNR"] >= CALIB_MIN)
    res["gated_group"] = "kind/seeded"
    return res


def cmd_calib(a):
    res = calibration(load(a.runs), load(a.labels), sheet_to_rid(load(a.opus), a.keydir))
    json.dump(res, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


# ---- report ------------------------------------------------------------------------------------

def void_fixtures(runs):
    """A fixture is voided (for every arm in its cell) when any arm has >= 2 of 3 runs voided or unfired."""
    out = set()
    for fid in {r["fixture"] for r in runs}:
        for arm in {r["arm"] for r in runs}:
            rs = [r for r in runs if r["fixture"] == fid and r["arm"] == arm]
            if sum(1 for r in rs if r["voided"] or (r["status"] == "ok" and r["fired"] is not True)) >= 2:
                out.add(fid)
    return out


def arm_cell(runs, labels, opus, cell, kept, drop_missing):
    c = dict(runs=0, voided=0, unfired=0, missing=0, n_seeded=0, n_clean=0, catches=0, blocker_catches=0,
             false_blockers=0, near_miss_hits=0, near_miss_blockers=0, unkeyed_blockers_seeded=0)
    tokens = []
    for r in runs:
        if r["cell"] != cell or r["fixture"] not in kept:
            continue
        c["runs"] += 1
        if r["voided"]:
            c["voided"] += 1
            continue
        if r["status"] == "ok" and r["fired"] is not True:
            c["unfired"] += 1
            continue
        if r["status"] != "ok":
            c["missing"] += 1
            if drop_missing:
                continue
        tokens.append(r["tokens"])
        if r["kind"] == "seeded":
            c["n_seeded"] += 1
            caught, with_blocker = run_catch(r, labels)
            if r["id"] in opus:
                caught = opus[r["id"]] == "PASS"
            c["catches"] += caught
            c["blocker_catches"] += with_blocker and caught
            c["unkeyed_blockers_seeded"] += r["unkeyed_blockers"]
        else:
            c["n_clean"] += 1
            c["false_blockers"] += run_false_blocker(r)
            c["near_miss_hits"] += bool(r["near_miss"])
            c["near_miss_blockers"] += any(r["findings"][i]["severity"] == "BLOCKER"
                                           for idxs in r["near_miss"].values() for i in idxs)
    nom = NOMINAL[cell]
    s = {"catches": c["catches"] * nom["seeded"] / c["n_seeded"] if c["n_seeded"] else None,
         "false_blockers": c["false_blockers"] * nom["clean"] / c["n_clean"] if c["n_clean"] else None,
         "median_tokens": lib.median_or_none(tokens)}
    w = {"catch_rate": lib.wilson(c["catches"], c["n_seeded"]),
         "false_blocker_rate": lib.wilson(c["false_blockers"], c["n_clean"])}
    return c, s, w


def cmd_report(a):
    runs = load(a.runs)
    keys, _ = keys_of(a.keydir)
    labels = load(a.labels)
    opus = sheet_to_rid(load(a.opus), a.keydir) if a.opus else {}
    # Opus run labels override the pipeline catch verdict only on seeded runs; clean runs stay literal
    kind = {r["id"]: r["kind"] for r in runs}
    opus = {rid: v for rid, v in opus.items() if kind.get(rid) == "seeded"}
    calib = load(a.calib) if a.calib else None
    voided = void_fixtures(runs)
    out = {"mode": "drop-missing (sensitivity)" if a.drop_missing else "primary (missing = FAIL)",
           "voided_fixtures": sorted(voided), "calibrated": bool(calib and calib.get("passes")), "cells": {}}
    for cell in ("review", "plan"):
        kept = {fid for fid, k in keys.items() if k["cell"] == cell and fid not in voided}
        arms = sorted({r["arm"] for r in runs if r["cell"] == cell})
        res = {arm: arm_cell([r for r in runs if r["arm"] == arm], labels, opus, cell, kept, a.drop_missing) for arm in arms}
        cell_out = {"arms": {arm: {"raw": res[arm][0], "scaled": res[arm][1], "wilson": res[arm][2]} for arm in arms}}
        sc = {arm: res[arm][1] for arm in arms}
        raw = {arm: res[arm][0] for arm in arms}
        usable = lambda x: x in sc and sc[x]["catches"] is not None and sc[x]["false_blockers"] is not None
        gates, diffs = {}, {}

        def nc(x, y):
            return {"catch_rate": lib.newcombe(raw[x]["catches"], raw[x]["n_seeded"], raw[y]["catches"], raw[y]["n_seeded"]),
                    "false_blocker_rate": lib.newcombe(raw[x]["false_blockers"], raw[x]["n_clean"],
                                                       raw[y]["false_blockers"], raw[y]["n_clean"])}
        if usable("gstack") and usable("native"):
            gates["native"] = lib.gate_native(sc["gstack"], sc["native"])
            diffs["native minus gstack"] = nc("native", "gstack")
            better = "gstack" if lib.better_of(sc["gstack"], sc["native"]) is sc["gstack"] else "native"
            if usable("plain"):
                gates["plain"] = lib.gate_plain(sc["gstack"], sc["native"], sc["plain"])
                gates["plain"]["better_of_two"] = better
                diffs["plain minus " + better] = nc("plain", better)
            if usable("omc"):
                gates["omc"] = lib.gate_omc(sc["gstack"], sc["native"], sc["omc"])
                top = "gstack" if sc["gstack"]["catches"] >= sc["native"]["catches"] else "native"
                diffs["omc minus " + top] = nc("omc", top)
        for g in ("native", "plain", "omc"):
            if g not in gates:
                gates[g] = {"verdict": "no-data (arm missing or every fixture voided)"}
            elif not out["calibrated"]:
                gates[g]["verdict"] += " (uncalibrated: judge calibration not passed)"
        cell_out["gates"], cell_out["newcombe_95"] = gates, diffs
        out["cells"][cell] = cell_out
    json.dump(out, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("locate"); p.add_argument("keydir"); p.add_argument("outdir")
    p.add_argument("--usage", help="usage.jsonl (default OUTDIR/usage.jsonl)")
    p.add_argument("--arms", help="comma list; score only arms already run (staged protocol)"); p.set_defaults(f=cmd_locate)
    p = sub.add_parser("judge-prompts")
    for n in ("runs", "keydir", "prompts", "outdir", "tasks"):
        p.add_argument(n)
    p.set_defaults(f=cmd_judge_prompts)
    p = sub.add_parser("collect"); p.add_argument("tasks"); p.add_argument("judge_outdir"); p.set_defaults(f=cmd_collect)
    p = sub.add_parser("sheets")
    for n in ("runs", "keydir", "sheets"):
        p.add_argument(n)
    p.add_argument("--run-outdir", dest="outdir", required=True)
    p.add_argument("--judge-labels"); p.add_argument("--per-fixture", type=int, default=6); p.add_argument("--seed", type=int, default=7)
    p.set_defaults(f=cmd_sheets)
    p = sub.add_parser("calib")
    for n in ("runs", "labels", "opus"):
        p.add_argument(n)
    p.add_argument("--keydir", default=os.path.join(REPO, "evals", "h-KEY")); p.set_defaults(f=cmd_calib)
    p = sub.add_parser("report")
    for n in ("runs", "labels", "keydir"):
        p.add_argument(n)
    p.add_argument("--opus", help="Opus run labels keyed by sheet id or run id")
    p.add_argument("--calib", help="output of the calib command")
    p.add_argument("--drop-missing", action="store_true"); p.set_defaults(f=cmd_report)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
