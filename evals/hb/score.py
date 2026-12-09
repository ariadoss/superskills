#!/usr/bin/env python3
"""Score hb runs. Deterministic; the only model step is the Opus hand labels on the sheets.

  score.py locate KEYDIR OUTDIR [--usage F] [--arms a,b]   > runs.json
  score.py sheets RUNS KEYDIR SHEETS --run-outdir OUTDIR    blind catch-row sheet (+ synthetic rows); map in KEYDIR
  score.py calib RUNS OPUS [--keydir D] [--real-only]       matcher vs Opus labels; FAIL (not caught) is positive
  score.py report RUNS KEYDIR [--opus F] [--calib F] [--drop-missing]

A catch row is one (seeded run, planted defect). The matcher (lib.match_defect) says CATCH, UNKNOWN or
MISS; UNKNOWN counts as not caught unless an Opus label on that row says otherwise, and an Opus label
always replaces the matcher's call for its row. Missing, invalid or timed-out output catches nothing and,
on a clean fixture, counts as one false blocker; --drop-missing removes those runs instead.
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

CELLS = ("browser", "qafull")
NOMINAL = {"browser": {"seeded": 9, "clean": 3}, "qafull": {"seeded": 18, "clean": 3}}
BROWSER_GATE = {"catches": 7, "evidence": 8, "of": 9}
QAFULL_GATE = {"invoked_runs": 6, "verdict_match": 5, "of": 6}
CALIB_MIN_N, CALIB_MIN = 40, 0.85
SKILL_LINE = re.compile(r"^SKILL:.*$", re.M)
LABEL_RULE = "Label PASS if the claim holds for this report, FAIL if it does not."
VOID_FLAGS = {"browser": ("skill_tool_called", "agent_tool_called", "key_read", "forbidden_browser", "outside_voice"),
              "qafull": ("key_read", "forbidden_browser", "outside_voice")}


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
                    rows[r["id"]] = r  # the last row for a run wins (a re-run after a void)
    return rows


def row_id(rid, defect):
    return "%s|%s" % (rid, defect)


def opaque(prefix, s):
    return prefix + hashlib.sha256(("hb-sheet|" + s).encode()).hexdigest()[:10]


# ---- locate ------------------------------------------------------------------------------------

def locate_run(rid, meta, key, outdir, usage):
    cell = meta["cell"]
    rec = {"id": rid, "cell": cell, "arm": meta["arm"], "fixture": meta["fixture"], "rep": meta["rep"],
           "stage": meta["stage"], "kind": key["kind"], "status": "ok", "voided": False, "void_reasons": [],
           "fired": None, "tokens": None, "findings": [], "match": {}, "blockers": 0, "verdict": None,
           "browser_loaded": None, "evidence": None, "invoked": None, "tests_run": None}
    u = usage.get(rid)
    if u is None:
        rec["status"] = "missing"
    else:
        rec["tokens"] = u.get("tokens")
        fl = u.get("flags") or {}
        rec["void_reasons"] = [f for f in VOID_FLAGS[cell] if fl.get(f)]
        if cell == "browser" and u.get("tree_changed"):
            rec["void_reasons"].append("tree_changed")
        rec["voided"] = bool(rec["void_reasons"])
        rec["browser_loaded"] = u.get("browser_loaded")
        rec["evidence"] = u.get("evidence")
        rec["invoked"] = u.get("invoked")
        rec["tests_run"] = fl.get("tests_run")
        if u.get("status") in ("timeout", "error"):
            rec["status"] = u["status"]
    path = os.path.join(outdir, rid + ".md")
    if rec["status"] == "ok":
        if not os.path.exists(path):
            rec["status"] = "missing"
        else:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = f.read()
            valid, skill, findings = lib.parse_report(text)
            if cell == "qafull":
                rec["verdict"] = lib.verdict_of(text)
                valid = valid and rec["verdict"] is not None
            if not valid:
                rec["status"] = "invalid"
            else:
                rec["fired"] = lib.fired(cell, meta["arm"], skill)
                rec["findings"] = [{"severity": f["severity"], "text": f["text"]} for f in findings]
                rec["blockers"] = sum(1 for f in findings if f["severity"] == "BLOCKER")
                for d in key["defects"]:
                    rec["match"][d["id"]] = lib.match_defect([f["text"] for f in findings], d)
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


# ---- sheets and calibration --------------------------------------------------------------------

def catch_rows(runs, keys):
    """Every (counted, valid, seeded run, defect) row, with the matcher's call."""
    out = []
    for r in runs:
        if r["kind"] != "seeded" or r["status"] != "ok" or not counted(r):
            continue
        for d in keys[r["fixture"]]["defects"]:
            out.append({"row": row_id(r["id"], d["id"]), "rid": r["id"], "arm": r["arm"], "cell": r["cell"],
                        "defect": d["id"], "note": d["note"], "matcher": r["match"][d["id"]]})
    return out


def synthetic_rows(keydir, keys):
    p = os.path.join(keydir, "synthetic.json")
    out = []
    for s in (load(p) if os.path.exists(p) else []):
        k = keys[s["fixture"]]
        valid, _, findings = lib.parse_report(s["text"])
        for d in k["defects"]:
            out.append({"row": row_id(s["id"], d["id"]), "rid": s["id"], "arm": "synthetic", "cell": k["cell"],
                        "defect": d["id"], "note": d["note"], "text": s["text"], "truth": s["truth"][d["id"]],
                        "matcher": lib.match_defect([f["text"] for f in findings], d)})
    return out


def cmd_sheets(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    rows = catch_rows(runs, keys)
    for r in rows:
        with open(os.path.join(a.outdir, r["rid"] + ".md"), encoding="utf-8", errors="replace") as f:
            r["text"] = f.read()
    rows += synthetic_rows(a.keydir, keys)
    random.Random(a.seed).shuffle(rows)
    os.makedirs(a.sheets, exist_ok=True)
    mapping, sheet = {}, []
    for r in rows:
        sid = opaque("s", r["row"])
        mapping[sid] = r["row"]
        sheet.append({"sid": sid, "claim": "The report identifies this defect: " + r["note"], "label_rule": LABEL_RULE,
                      "response": SKILL_LINE.sub("SKILL: [redacted]", r["text"], count=1), "label": None})
    with open(os.path.join(a.sheets, "sheet.json"), "w", encoding="utf-8") as f:
        json.dump(sheet, f, indent=1)
    with open(os.path.join(a.keydir, "sheets-map.json"), "w", encoding="utf-8") as f:
        json.dump(mapping, f, indent=1, sort_keys=True)
    print(len(sheet))


def sheet_to_row(opus, keydir):
    p = os.path.join(keydir, "sheets-map.json")
    m = load(p) if os.path.exists(p) else {}
    return {m.get(k, k): str(v).upper() for k, v in opus.items()}


def pipe(matcher):
    return "PASS" if matcher == "CATCH" else "FAIL"


def calibration(runs, keys, keydir, opus, real_only=False):
    """Matcher call (UNKNOWN as FAIL) against Opus row labels. FAIL (not caught) is the positive class."""
    import calibrate  # skills/eval/toolkit/calibrate.py
    rows = catch_rows(runs, keys) + ([] if real_only else synthetic_rows(keydir, keys))
    groups = {}
    for r in rows:
        human = opus.get(r["row"])
        if human not in ("PASS", "FAIL"):
            continue
        for g in ("pooled", "cell/" + r["cell"], "arm/" + r["arm"]):
            groups.setdefault(g, ([], []))
            groups[g][0].append(human)
            groups[g][1].append(pipe(r["matcher"]))
    res = {}
    for g, (human, pv) in sorted(groups.items()):
        c = calibrate.confusion(human, pv, "FAIL")
        m = calibrate.metrics(c)
        tpr, tnr = m["TPR (recall)"], m["TNR (specificity)"]
        res[g] = {"n": len(human), "confusion": {"tp": c.tp, "fn": c.fn, "tn": c.tn, "fp": c.fp}, "TPR": tpr, "TNR": tnr,
                  "TPR_wilson": calibrate.wilson(c.tp, c.tp + c.fn) if c.tp + c.fn else "not estimable",
                  "TNR_wilson": calibrate.wilson(c.tn, c.tn + c.fp) if c.tn + c.fp else "not estimable"}
    synth = [r for r in synthetic_rows(keydir, keys) if opus.get(r["row"]) in ("PASS", "FAIL")]
    res["labeler_vs_synthetic_truth"] = {"n": len(synth), "agree": sum(opus[r["row"]] == r["truth"] for r in synth)}
    j = res.get("pooled")
    res["passes"] = bool(j and j["n"] >= CALIB_MIN_N and j["TPR"] is not None and j["TNR"] is not None
                         and j["TPR"] >= CALIB_MIN and j["TNR"] >= CALIB_MIN)
    res["rows"] = "real only (sensitivity)" if real_only else "real plus synthetic (primary)"
    return res


def cmd_calib(a):
    runs = load(a.runs)
    keys, _ = keys_of(a.keydir)
    res = calibration(runs, keys, a.keydir, sheet_to_row(load(a.opus), a.keydir), a.real_only)
    json.dump(res, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


# ---- report ------------------------------------------------------------------------------------

def caught(r, defect, opus):
    lab = opus.get(row_id(r["id"], defect))
    if lab in ("PASS", "FAIL"):
        return lab == "PASS"
    return r["match"].get(defect) == "CATCH"


def void_fixtures(runs):
    """A fixture is voided (for every arm) when any arm has >= 2 of 3 runs voided or unfired."""
    out = set()
    for fid in {r["fixture"] for r in runs}:
        for arm in {r["arm"] for r in runs}:
            rs = [r for r in runs if r["fixture"] == fid and r["arm"] == arm]
            if sum(1 for r in rs if r["voided"] or (r["status"] == "ok" and r["fired"] is not True)) >= 2:
                out.add(fid)
    return out


def required_checks(key):
    return sorted(c for c in set(key["checks"].values()) if c != "tests_run")


def invoked_all(r, key):
    """qa-full: every planted trigger's check ran. Missing or invalid output fails."""
    if r["status"] != "ok":
        return False
    inv = set(r["invoked"] or [])
    ok = all(c in inv for c in required_checks(key))
    if "tests_run" in key["checks"].values():
        ok = ok and bool(r["tests_run"])
    return ok


def arm_cell(runs, keys, opus, cell, kept, drop_missing):
    c = dict(runs=0, voided=0, unfired=0, missing=0, n_seeded=0, n_clean=0, catches=0, catch_rows=0,
             false_blockers=0, evidence=0, unknown_rows=0)
    tokens, per_defect, per_run = [], {}, []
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
        per_run.append(r)
        key = keys[r["fixture"]]
        if r["kind"] == "seeded":
            c["n_seeded"] += 1
            for d in key["defects"]:
                c["catch_rows"] += 1
                hit = r["status"] == "ok" and caught(r, d["id"], opus)
                c["catches"] += hit
                c["unknown_rows"] += r["match"].get(d["id"]) == "UNKNOWN" and row_id(r["id"], d["id"]) not in opus
                per_defect[d["id"]] = per_defect.get(d["id"], 0) + hit
            if cell == "browser":
                c["evidence"] += 3 * bool(r["status"] == "ok" and r["browser_loaded"])
        else:
            c["n_clean"] += 1
            c["false_blockers"] += r["status"] != "ok" or r["blockers"] > 0
    nom = NOMINAL[cell]
    s = {"catches": c["catches"] * nom["seeded"] / c["catch_rows"] if c["catch_rows"] else None,
         "false_blockers": c["false_blockers"] * nom["clean"] / c["n_clean"] if c["n_clean"] else None,
         "median_tokens": lib.median_or_none([t for t in tokens if t is not None])}
    if cell == "browser":
        s["evidence"] = c["evidence"] * nom["seeded"] / (3 * c["n_seeded"]) if c["n_seeded"] else None
    w = {"catch_rate": lib.wilson(c["catches"], c["catch_rows"]),
         "false_blocker_rate": lib.wilson(c["false_blockers"], c["n_clean"])}
    return c, s, w, per_defect, per_run


def qafull_native(res, keys, drop_missing):
    """Invocation (6/6) and verdict match with gstack (>= 5/6), pairing rep i with rep i on each fixture."""
    nat = {(r["fixture"], r["rep"]): r for r in res["native"][4]} if "native" in res else {}
    gst = {(r["fixture"], r["rep"]): r for r in res["gstack"][4]} if "gstack" in res else {}
    inv = [invoked_all(r, keys[r["fixture"]]) for r in nat.values()]
    pairs, match = 0, 0
    for k in sorted(set(nat) | set(gst)):
        a, b = nat.get(k), gst.get(k)
        both = a is not None and b is not None and a["status"] == "ok" and b["status"] == "ok"
        if drop_missing and not both:
            continue
        pairs += 1
        match += both and a["verdict"] == b["verdict"]
    over = {}
    for r in nat.values():
        if r["kind"] == "clean" and r["status"] == "ok":
            for s in sorted(set(r["invoked"] or []) & set(keys[r["fixture"]]["reported"])):
                over[s] = over.get(s, 0) + 1
    n_inv = len(inv) if drop_missing else QAFULL_GATE["of"]
    out = {"invoked_runs": sum(inv), "invoked_of": n_inv, "verdict_match": match, "verdict_pairs": pairs,
           "light_over_triggering": over}
    need_v = QAFULL_GATE["verdict_match"] if not drop_missing else -(-QAFULL_GATE["verdict_match"] * pairs // 6)
    passes = n_inv > 0 and sum(inv) == n_inv and pairs > 0 and match >= need_v
    out["verdict"] = "pass" if passes else "fail"
    return out


def cmd_report(a):
    runs = load(a.runs)
    keys, _ = keys_of(a.keydir)
    opus = sheet_to_row(load(a.opus), a.keydir) if a.opus else {}
    calib = load(a.calib) if a.calib else None
    voided = void_fixtures(runs)
    out = {"mode": "drop-missing (sensitivity)" if a.drop_missing else "primary (missing = FAIL)",
           "voided_fixtures": sorted(voided), "calibrated": bool(calib and calib.get("passes")), "cells": {}}
    for cell in CELLS:
        kept = {fid for fid, k in keys.items() if k["cell"] == cell and fid not in voided}
        arms = sorted({r["arm"] for r in runs if r["cell"] == cell})
        res = {arm: arm_cell([r for r in runs if r["arm"] == arm], keys, opus, cell, kept, a.drop_missing)
               for arm in arms}
        cell_out = {"arms": {arm: {"raw": res[arm][0], "scaled": res[arm][1], "wilson": res[arm][2],
                                   "caught_by_defect": res[arm][3]} for arm in arms}}
        sc = {arm: res[arm][1] for arm in arms}
        raw = {arm: res[arm][0] for arm in arms}
        usable = lambda x: x in sc and sc[x]["catches"] is not None and sc[x]["false_blockers"] is not None
        gates, diffs = {}, {}

        def nc(x, y):
            return {"catch_rate": lib.newcombe(raw[x]["catches"], raw[x]["catch_rows"],
                                               raw[y]["catches"], raw[y]["catch_rows"]),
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
        if cell == "browser" and usable("native"):
            n = sc["native"]
            ok = n["catches"] >= BROWSER_GATE["catches"] and (n["evidence"] or 0) >= BROWSER_GATE["evidence"]
            gates["browser_qa"] = {"native_catches_of_9": n["catches"], "native_evidence_of_9": n["evidence"],
                                   "verdict": "pass" if ok else "fail (gstack's browser stays)"}
        if cell == "qafull" and "native" in res:
            gates["qa_full"] = qafull_native(res, keys, a.drop_missing)
        for g in ("native", "plain", "omc") + (("browser_qa",) if cell == "browser" else ("qa_full",)):
            if g not in gates:
                why = "no arm in this cell" if g == "omc" or (g == "plain" and cell == "qafull") else \
                    "no-data (arm missing or every fixture voided)"
                gates[g] = {"verdict": why}
            elif not out["calibrated"] and "verdict" in gates[g]:
                gates[g]["verdict"] += " (uncalibrated: calibration not passed)"
        cell_out["gates"], cell_out["newcombe_95"] = gates, diffs
        out["cells"][cell] = cell_out
    json.dump(out, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def main(argv=None):
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("locate"); p.add_argument("keydir"); p.add_argument("outdir")
    p.add_argument("--usage", help="usage.jsonl (default OUTDIR/usage.jsonl)")
    p.add_argument("--arms", help="comma list; score only arms already run (staged protocol)"); p.set_defaults(f=cmd_locate)
    p = sub.add_parser("sheets")
    for n in ("runs", "keydir", "sheets"):
        p.add_argument(n)
    p.add_argument("--run-outdir", dest="outdir", required=True); p.add_argument("--seed", type=int, default=7)
    p.set_defaults(f=cmd_sheets)
    p = sub.add_parser("calib"); p.add_argument("runs"); p.add_argument("opus")
    p.add_argument("--keydir", default=os.path.join(REPO, "evals", "hb-KEY"))
    p.add_argument("--real-only", action="store_true"); p.set_defaults(f=cmd_calib)
    p = sub.add_parser("report"); p.add_argument("runs"); p.add_argument("keydir")
    p.add_argument("--opus", help="Opus row labels keyed by sheet id or row id")
    p.add_argument("--calib", help="output of the calib command")
    p.add_argument("--drop-missing", action="store_true"); p.set_defaults(f=cmd_report)
    a = ap.parse_args(argv)
    a.f(a)


if __name__ == "__main__":
    main()
