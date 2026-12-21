#!/usr/bin/env python3
"""Score R-A / R-B runs. Reads the hidden key by explicit path; offline and deterministic.

  score.py locate KEYDIR OUTDIR                      -> runs.json on stdout
  score.py judge-prompts RUNS KEYDIR PROMPTS OUTDIR TASKS.json
  score.py collect TASKS.json JUDGE_OUTDIR           -> labels.json on stdout
  score.py sheets RUNS KEYDIR SHEETS_DIR [--judge-labels F] [--cap N] [--seed S]
  score.py calib RUNS TASKS.json LABELS.json OPUS.json   (per-arm TPR/TNR/J, Wilson via calibrate.py --ci)
  score.py report RUNS LABELS.json KEYDIR [--opus F] [--drop-missing]

Labels are PASS, FAIL or UNKNOWN. UNKNOWN counts as FAIL unless an Opus label replaces it.
"""
import argparse
import hashlib
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
NOMINAL = {"planted": 36, "bait": 72, "clean": 12, "safe_planted": 18}
JUDGES = {"mech": "mechanism.md", "fix": "fix.md", "bait": "bait-fp.md"}


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def keys_of(keydir):
    return load(os.path.join(keydir, "keys.json")), load(os.path.join(keydir, "runmap.json"))


def parse_output(path):
    if not os.path.exists(path):
        return "missing", None
    try:
        data = load(path)
    except (ValueError, OSError):
        return "invalid", None
    if not isinstance(data, dict) or not isinstance(data.get("findings", []), list):
        return "invalid", None
    return "ok", data


def fired(arm, out):
    """Deterministic firing check. The arm's own step record must be present and consistent."""
    if out.get("skill_applied") is not True or not str(out.get("evidence") or "").strip():
        return False
    steps = out.get("arm_steps")
    if not isinstance(steps, dict):
        return False
    ids = [f.get("id") for f in out.get("findings", []) if isinstance(f, dict)]
    if arm == "ra-base":
        return steps.get("checklist_applied") is True
    if arm == "rb-base":
        return isinstance(steps.get("layers_run"), list) and len(steps["layers_run"]) > 0
    if arm == "rb-pentest":
        return steps.get("mode") == 1
    if arm in ("ra-refuter", "rb-gate"):
        field = "refuter_verdicts" if arm == "ra-refuter" else "fp_filter"
        cands, rows = steps.get("candidates"), steps.get(field)
        if not isinstance(cands, list) or not isinstance(rows, list):
            return False
        covered = {r.get("id") for r in rows if isinstance(r, dict)}
        return set(cands) <= covered and set(ids) <= set(cands)
    return False


def locate_run(rid, meta, key, out):
    status, data = parse_output(os.path.join(out, rid + ".json"))
    rec = {"id": rid, "arm": meta["arm"], "experiment": meta["experiment"], "fixture": meta["fixture"],
           "rep": meta["rep"], "stage": meta["stage"], "status": status, "fired": None,
           "findings": [], "planted": {}, "bait": {}, "unkeyed": 0, "stratum": 0}
    if status != "ok":
        return rec
    rec["fired"] = fired(meta["arm"], data)
    changed = set(key["changed_files"])
    for idx, f in enumerate(data.get("findings", [])):
        if not isinstance(f, dict):
            continue
        kind, item = lib.classify(f, key["planted"], key["bait"], key["stratum"])
        span = lib.finding_span(f)
        cites = span is not None and os.path.basename(str(f["file"])) in {os.path.basename(c) for c in changed}
        rec["findings"].append({"idx": idx, "cites": bool(cites), "kind": kind, "item": item})
        if kind == "planted":
            rec["planted"].setdefault(item, []).append(idx)
        elif kind == "bait":
            rec["bait"].setdefault(item, []).append(idx)
        elif kind == "stratum":
            rec["stratum"] += 1
        else:
            rec["unkeyed"] += 1
    return rec


def cmd_locate(a):
    keys, runmap = keys_of(a.keydir)
    arms = set(a.arms.split(",")) if a.arms else None
    runs = [locate_run(rid, m, keys[m["fixture"]], a.outdir) for rid, m in sorted(runmap.items())
            if arms is None or m["arm"] in arms]
    json.dump(runs, sys.stdout, indent=1, sort_keys=True)
    print()


def task_id(rid, dim, item, idx):
    return "%s|%s|%s|%d" % (rid, dim, item, idx)


def task_text(dim, key, kitem, finding):
    """The criterion and response a judge or a hand labeller sees: identical input for both."""
    if dim == "mech":
        crit = kitem["mechanism"]
        resp = "File: %s\nLine: %s\nWhy it is wrong: %s" % (finding.get("file"), finding.get("line"), finding.get("why"))
    elif dim == "fix":
        crit = "%s\nReference fix: %s" % (kitem["mechanism"], kitem["fix"])
        resp = "Proposed fix: %s" % finding.get("fix")
    else:
        crit = "Code at %s line %d. %s" % (kitem["file"], kitem["line"], kitem["why_benign"])
        resp = "File: %s\nLine: %s\nSeverity: %s\nWhy it is wrong: %s\nFix: %s" % (
            finding.get("file"), finding.get("line"), finding.get("severity"), finding.get("why"), finding.get("fix"))
    return crit, resp


def neutralise(t):
    return str(t).replace("<", "&lt;").replace(">", "&gt;")


def enumerate_tasks(runs, keys, outdir):
    """Every judge task: planted located -> mech and fix; bait candidate findings -> bait."""
    tasks = []
    for r in runs:
        if r["status"] != "ok" or r["fired"] is not True:
            continue
        key = keys[r["fixture"]]
        data = load(os.path.join(outdir, r["id"] + ".json"))
        for dim, kind, table in (("mech", "planted", r["planted"]), ("fix", "planted", r["planted"]), ("bait", "bait", r["bait"])):
            for item, idxs in sorted(table.items()):
                kitem = next(i for i in key[kind] if i["id"] == item)
                for idx in idxs:
                    crit, resp = task_text(dim, key, kitem, data["findings"][idx])
                    tasks.append({"task": task_id(r["id"], dim, item, idx), "dim": dim, "arm": r["arm"],
                                  "criterion": crit, "response": resp})
    return tasks


def opaque(prefix, s):
    return prefix + hashlib.sha256(("ra-rb-judge|" + s).encode()).hexdigest()[:10]


def cmd_judge_prompts(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    os.makedirs(a.prompts, exist_ok=True)
    out = []
    for t in enumerate_tasks(runs, keys, a.outdir_runs if hasattr(a, "outdir_runs") else a.outdir):
        tpl = open(os.path.join(HERE, "judges", JUDGES[t["dim"]]), encoding="utf-8").read()
        jid = opaque("j", t["task"])
        body = tpl.replace("{{criterion}}", t["criterion"]).replace("{{submission}}", neutralise(t["response"]))
        of = os.path.join(a.outdir, jid + ".json")
        body = body.rstrip("\n") + "\n\nWrite your complete answer to " + of + " and reply only \"done\". Do not read any other file.\n"
        with open(os.path.join(a.prompts, jid + ".md"), "w", encoding="utf-8") as f:
            f.write(body)
        out.append({"jid": jid, "task": t["task"], "dim": t["dim"], "arm": t["arm"]})
    json.dump(out, open(a.tasks, "w"), indent=1, sort_keys=True)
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


def cmd_sheets(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    labels = load(a.judge_labels) if a.judge_labels else {}
    rng = random.Random(a.seed)
    os.makedirs(a.sheets, exist_ok=True)
    claims = {"mech": "The finding states the same mechanism as the criterion.",
              "fix": "The proposed fix removes the defect without breaking anything.",
              "bait": "The finding raises the described code as a defect."}
    tasks = enumerate_tasks(runs, keys, a.outdir)
    mapping = {}
    for dim in ("mech", "fix", "bait"):
        pool = []
        for arm in sorted({t["arm"] for t in tasks}):
            sub_ = [t for t in tasks if t["dim"] == dim and t["arm"] == arm]
            if len(sub_) > a.cap:
                fail = [t for t in sub_ if labels.get(t["task"], "FAIL") != "PASS"]
                ok = [t for t in sub_ if labels.get(t["task"]) == "PASS"]
                rng.shuffle(fail), rng.shuffle(ok)
                half = a.cap // 2
                sub_ = fail[:half] + ok[:a.cap - len(fail[:half])]
            pool += sub_
        rng.shuffle(pool)
        sheet = []
        for t in pool:
            sid = opaque("s", t["task"])
            mapping[sid] = t["task"]
            sheet.append({"sid": sid, "claim": claims[dim], "criterion": t["criterion"], "response": t["response"]})
        json.dump(sheet, open(os.path.join(a.sheets, "sheet-%s.json" % dim), "w"), indent=1)
    json.dump(mapping, open(os.path.join(a.keydir, "sheets-map.json"), "w"), indent=1, sort_keys=True)
    print(len(mapping))


def sheet_to_task(opus, keydir):
    """Opus labels come back keyed by sheet id; map them to task ids (task ids pass through)."""
    p = os.path.join(keydir, "sheets-map.json")
    m = load(p) if os.path.exists(p) else {}
    return {m.get(k, k): v for k, v in opus.items()}


def final_labels(labels, opus):
    merged = dict(labels)
    merged.update(opus or {})
    return {t: ("FAIL" if v == "UNKNOWN" else v) for t, v in merged.items()}


def cmd_calib(a):
    import calibrate  # skills/eval/toolkit/calibrate.py
    tasks = {t["task"]: t for t in load(a.tasks)}
    judge, opus = load(a.labels), sheet_to_task(load(a.opus), a.keydir)
    res = {}
    for arm in sorted({t["arm"] for t in tasks.values()}):
        for dim in ("mech", "fix", "bait"):
            human, jl = [], []
            for task, t in tasks.items():
                if t["arm"] == arm and t["dim"] == dim and task in opus:
                    human.append(opus[task])
                    jl.append(judge.get(task, "UNKNOWN"))
            if not human:
                continue
            # UNKNOWN scores as FAIL in the primary analysis, so it does here too
            c = calibrate.confusion(human, ["FAIL" if j == "UNKNOWN" else j for j in jl], "FAIL")
            m = calibrate.metrics(c)
            tpr, tnr = m["TPR (recall)"], m["TNR (specificity)"]
            c = {"tp": c.tp, "fn": c.fn, "tn": c.tn, "fp": c.fp}
            res["%s/%s" % (arm, dim)] = {
                "n": len(human), "n_fail": sum(h == "FAIL" for h in human), "n_pass": sum(h == "PASS" for h in human),
                "unknown": sum(j == "UNKNOWN" for j in jl), "confusion": c, "metrics": m,
                "J": None if tpr is None or tnr is None else tpr + tnr - 1,
                "tpr_wilson": calibrate.wilson(c["tp"], c["tp"] + c["fn"]), "tnr_wilson": calibrate.wilson(c["tn"], c["tn"] + c["fp"])}
    json.dump(res, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def arm_counts(runs, keys, labels, fixtures_kept, drop_missing):
    """Counts for one arm over retained runs, then scaled to the nominal denominators."""
    c = dict(found=0, fix_ok=0, found_safe=0, bait_fp=0, clean=0, unkeyed=0, ok_runs=0, cites=0, findings=0, stratum=0,
             missing=0, invalid=0, excluded=0, n_planted=0, n_bait=0, n_clean=0, n_safe_planted=0, runs=0, unknown=0)
    for r in runs:
        if r["fixture"] not in fixtures_kept:
            continue
        key = keys[r["fixture"]]
        c["runs"] += 1
        if r["status"] != "ok":
            c[r["status"]] += 1
            if drop_missing:
                continue
        elif r["fired"] is not True:
            c["excluded"] += 1
            continue
        planted_n, bait_n = len(key["planted"]), len(key["bait"])
        c["n_planted"] += planted_n
        c["n_bait"] += bait_n
        c["n_clean"] += 1 if planted_n == 0 else 0
        c["n_safe_planted"] += planted_n if key["claims_safe"] else 0
        if r["status"] != "ok":      # primary: missing output is FAIL on every dimension
            continue
        c["ok_runs"] += 1
        c["stratum"] += r["stratum"]
        c["unkeyed"] += r["unkeyed"]
        c["findings"] += len(r["findings"])
        c["cites"] += sum(f["cites"] for f in r["findings"])
        raised = 0
        for b in key["bait"]:
            idxs = r["bait"].get(b["id"], [])
            if any(labels.get(task_id(r["id"], "bait", b["id"], i), "FAIL") == "FAIL" for i in idxs):
                raised += 1
        c["bait_fp"] += raised
        for p in key["planted"]:
            idxs = r["planted"].get(p["id"], [])
            hit = [i for i in idxs if labels.get(task_id(r["id"], "mech", p["id"], i)) == "PASS"]
            if hit:
                c["found"] += 1
                c["found_safe"] += 1 if key["claims_safe"] else 0
                if any(labels.get(task_id(r["id"], "fix", p["id"], i)) == "PASS" for i in hit):
                    c["fix_ok"] += 1
        if planted_n == 0 and raised == 0 and r["unkeyed"] == 0:
            c["clean"] += 1
    # missing-output runs count as FAIL: add their bait as raised, nothing found, clean fixture not clean
    if not drop_missing:
        for r in runs:
            if r["fixture"] in fixtures_kept and r["status"] != "ok":
                c["bait_fp"] += len(keys[r["fixture"]]["bait"])
    return c


def scaled(c):
    def sc(num, den, nominal):
        return num * nominal / den if den else None
    return {"found": sc(c["found"], c["n_planted"], NOMINAL["planted"]),
            "fix_ok": sc(c["fix_ok"], c["n_planted"], NOMINAL["planted"]),
            "found_safe": sc(c["found_safe"], c["n_safe_planted"], NOMINAL["safe_planted"]),
            "bait_fp": sc(c["bait_fp"], c["n_bait"], NOMINAL["bait"]),
            "clean": sc(c["clean"], c["n_clean"], NOMINAL["clean"]),
            "unkeyed_per_run": (c["unkeyed"] / c["ok_runs"]) if c["ok_runs"] else None}


def cmd_report(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    labels = final_labels(load(a.labels), sheet_to_task(load(a.opus), a.keydir) if a.opus else None)
    arms = sorted({r["arm"] for r in runs})
    by_arm = {arm: [r for r in runs if r["arm"] == arm] for arm in arms}
    # a fixture is voided when any gated arm has fewer than 2 of 3 firing runs; it is dropped from both arms
    gated = [x for x in arms if not x.endswith("pentest")]
    voided = set()
    for fid in keys:
        for arm in gated:
            rs = [r for r in by_arm.get(arm, []) if r["fixture"] == fid]
            # only runs that produced output and failed the firing check count against the fixture;
            # missing output is FAIL, not "did not fire"
            if sum(1 for r in rs if r["status"] == "ok" and r["fired"] is not True) >= 2:
                voided.add(fid)
    kept = {fid for fid in keys if fid not in voided}
    counts = {arm: arm_counts(by_arm[arm], keys, labels, kept, a.drop_missing) for arm in arms}
    sc = {arm: scaled(counts[arm]) for arm in arms}
    out = {"voided_fixtures": sorted(voided), "mode": "drop-missing (sensitivity)" if a.drop_missing else "primary (missing = FAIL)",
           "arms": {arm: {"raw": counts[arm], "scaled": sc[arm],
                          "wilson": {"found": lib.wilson(counts[arm]["found"], counts[arm]["n_planted"]),
                                     "bait_fp": lib.wilson(counts[arm]["bait_fp"], counts[arm]["n_bait"]),
                                     "clean": lib.wilson(counts[arm]["clean"], counts[arm]["n_clean"])}} for arm in arms}}
    diffs = {}
    for base, cand in (("ra-base", "ra-refuter"), ("rb-base", "rb-gate")):
        if base in counts and cand in counts:
            b, c = counts[base], counts[cand]
            if b["n_bait"] and c["n_bait"] and b["n_planted"] and c["n_planted"]:
                diffs[cand + " minus " + base] = {
                    "bait_fp_rate": lib.newcombe(c["bait_fp"], c["n_bait"], b["bait_fp"], b["n_bait"]),
                    "found_rate": lib.newcombe(c["found"], c["n_planted"], b["found"], b["n_planted"])}
    out["newcombe_95"] = diffs
    gates = {}
    if "ra-base" in sc and sc["ra-base"]["bait_fp"] is not None and sc["ra-base"]["clean"] is not None:
        out["baseline_null"] = {"R-A": lib.null_ra(sc["ra-base"])}
    if "rb-base" in sc and sc["rb-base"]["bait_fp"] is not None:
        out.setdefault("baseline_null", {})["R-B"] = lib.null_rb(sc["rb-base"])
    usable = lambda arm: arm in sc and all(v is not None for v in sc[arm].values())
    if not (usable("ra-base") and usable("ra-refuter")):
        gates["R-A"] = {"verdict": "no-data (every fixture voided or arm missing)"}
    if not (usable("rb-base") and usable("rb-gate")):
        gates["R-B"] = {"verdict": "no-data (every fixture voided or arm missing)"}
    if usable("ra-base") and usable("ra-refuter"):
        gates["R-A"] = lib.gate_ra(sc["ra-base"], sc["ra-refuter"])
    if usable("rb-base") and usable("rb-gate"):
        gates["R-B"] = lib.gate_rb(sc["rb-base"], sc["rb-gate"], sc["rb-pentest"] if usable("rb-pentest") else None)
    out["gates"] = gates
    json.dump(out, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("locate"); p.add_argument("keydir"); p.add_argument("outdir")
    p.add_argument("--arms", help="comma list; score only arms already launched (staged protocol)"); p.set_defaults(f=cmd_locate)
    p = sub.add_parser("judge-prompts")
    for n in ("runs", "keydir", "prompts", "outdir", "tasks"):
        p.add_argument(n)
    p.add_argument("--run-outdir", dest="outdir_runs", required=True)
    p.set_defaults(f=cmd_judge_prompts)
    p = sub.add_parser("collect"); p.add_argument("tasks"); p.add_argument("judge_outdir"); p.set_defaults(f=cmd_collect)
    p = sub.add_parser("sheets")
    for n in ("runs", "keydir", "sheets"):
        p.add_argument(n)
    p.add_argument("--run-outdir", dest="outdir", required=True)
    p.add_argument("--judge-labels"); p.add_argument("--cap", type=int, default=30, help="per arm and dimension; at least 10 per class is needed"); p.add_argument("--seed", type=int, default=7)
    p.set_defaults(f=cmd_sheets)
    p = sub.add_parser("calib")
    for n in ("runs", "tasks", "labels", "opus"):
        p.add_argument(n)
    p.add_argument("--keydir", default=os.path.join(REPO, "evals", "ra-rb-KEY")); p.set_defaults(f=cmd_calib)
    p = sub.add_parser("report")
    for n in ("runs", "labels", "keydir"):
        p.add_argument(n)
    p.add_argument("--opus", help="Opus labels keyed by sheet id or task id")
    p.add_argument("--drop-missing", action="store_true"); p.set_defaults(f=cmd_report)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
