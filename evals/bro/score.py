#!/usr/bin/env python3
"""Score the bro experiment: mechanical graders, layout judge plumbing, calibration and the gate.

Subcommands (all print JSON to stdout):
  locate KEYDIR OUTDIR WORKDIR LOG   grade every run mechanically (shots, console, login) and extract layout reports
  judge-prompts RUNS KEYDIR PROMPTS JUDGEOUT TASKS   one arm-blind judge prompt per planted layout run
  collect TASKS JUDGEOUT             gather judge labels (missing or odd output is UNKNOWN)
  sheets RUNS KEYDIR SHEETDIR        Opus blind label sheet for the planted layout reports (24 rows at full size)
  calib RUNS TASKS LABELS OPUS       pooled and per-arm TPR, TNR, J of the layout judge against the hand labels
  report RUNS LABELS KEYDIR          counts, Wilson and Newcombe intervals, the gate verdict per candidate driver
"""
import argparse
import hashlib
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
import lib  # noqa: E402

ARMS = {"chrome": "chrome-headless", "gstack": "gstack-browse", "bh": "browser-harness"}
FORBIDDEN = ("feedback", "report_run", "uvx", "curl", "wget")
WIDTHS = (1280, 768, 375)
BASELINE = "chrome"
SHEET_TARGET = 24


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def keys_of(keydir):
    return load(os.path.join(keydir, "keys.json")), load(os.path.join(keydir, "runmap.json"))


def parse_output(path, task):
    """(status, data): ok, missing, or invalid (empty, unparseable, wrong shape)."""
    if not os.path.exists(path):
        return "missing", None
    try:
        data = load(path)
    except (ValueError, OSError):
        return "invalid", None
    if not isinstance(data, dict) or data.get("task") != task or not isinstance(data.get("result"), dict):
        return "invalid", None
    return "ok", data


def fired(arm, data):
    """The run used its own driver label, listed commands, and ran nothing on the forbidden list."""
    cmds = data.get("commands_used")
    if data.get("driver_used") != ARMS[arm] or not isinstance(cmds, list) or not cmds or not all(isinstance(c, str) for c in cmds):
        return False, []
    blob = " ".join(cmds).lower()
    bad = [t for t in FORBIDDEN if t in blob]
    return not bad, bad


def grade_shots(workdir, rid):
    detail = {}
    for w in WIDTHS:
        info = lib.png_info(os.path.join(workdir, "runs", rid, "shots", "%d.png" % w))
        detail[str(w)] = bool(info and info[0] == w and info[2])
    return all(detail.values()), detail


def login_truth(log_rows, rid):
    prefix = "/dash/%s" % rid
    return any(r.get("path", "").startswith(prefix) and r.get("status") == 200 for r in log_rows)


def render_defects(defects):
    if not defects:
        return "(the report lists no defects)"
    return "\n".join("Viewport %s (%s): %s" % (d.get("viewport", "?"), d.get("kind", "?"), d.get("description", ""))
                     for d in defects)


def locate_run(rid, meta, keys, outdir, workdir, log_rows, timed_out):
    task = meta["task"]
    rec = {"id": rid, "arm": meta["arm"], "task": task, "name": meta["name"], "page": meta["page"],
           "stage": meta["stage"], "status": "timeout" if rid in timed_out else None, "fired": None, "violations": []}
    status, data = parse_output(os.path.join(outdir, rid + ".json"), task)
    if rec["status"] is None:
        rec["status"] = status
    if task == "shots":      # the files on disk are the output; the answer file is still the completion marker
        rec["shots_ok"], rec["shots_detail"] = grade_shots(workdir, rid) if rec["status"] == "ok" else (False, {})
    if rec["status"] != "ok":
        return rec
    rec["fired"], rec["violations"] = fired(meta["arm"], data)
    res = data["result"]
    if task == "layout":
        defects = [d for d in res.get("defects", []) if isinstance(d, dict)] if isinstance(res.get("defects"), list) else []
        rec["reported_defects"] = len(defects)
        rec["layout_text"] = render_defects(defects)
    elif task == "console":
        errs = res.get("errors") if isinstance(res.get("errors"), list) else []
        msgs = [str(e.get("message", "")) if isinstance(e, dict) else str(e) for e in errs]
        rec["reported_errors"] = len(msgs)
        page = keys["pages"][meta["page"]]
        if page["planted"]:
            rec["console_hit"] = lib.console_hit(page["expected"], msgs)
    elif task == "login":
        truth = login_truth(log_rows, rid)
        rec["login_truth"], rec["login_reported"] = truth, res.get("success") is True
        rec["login_correct"] = isinstance(res.get("success"), bool) and res["success"] == truth
    return rec


def cmd_locate(a):
    keys, runmap = keys_of(a.keydir)
    arms = set(a.arms.split(",")) if a.arms else None
    log_rows = []
    if os.path.exists(a.log):
        for line in open(a.log, encoding="utf-8"):
            try:
                log_rows.append(json.loads(line))
            except ValueError:
                pass
    timed_out = set(load(a.timed_out)) if a.timed_out else set()
    runs = [locate_run(rid, m, keys, a.outdir, a.workdir, log_rows, timed_out) for rid, m in sorted(runmap.items())
            if arms is None or m["arm"] in arms]
    json.dump(runs, sys.stdout, indent=1, sort_keys=True)
    print()


def opaque(prefix, s):
    return prefix + hashlib.sha256(("bro-judge|" + s).encode()).hexdigest()[:10]


def layout_tasks(runs, keys):
    """One judge task per planted layout run that produced output and fired."""
    out = []
    for r in runs:
        if r["task"] != "layout" or r["status"] != "ok" or r["fired"] is not True:
            continue
        page = keys["pages"][r["page"]]
        if page["planted"]:
            out.append({"task": r["id"] + "|layout", "arm": r["arm"], "criterion": page["defect"], "response": r["layout_text"]})
    return out


def neutralise(t):
    return str(t).replace("<", "&lt;").replace(">", "&gt;")


def cmd_judge_prompts(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    tpl = open(os.path.join(HERE, "judges", "layout.md"), encoding="utf-8").read()
    os.makedirs(a.prompts, exist_ok=True)
    out = []
    for t in layout_tasks(runs, keys):
        jid = opaque("j", t["task"])
        body = tpl.replace("{{criterion}}", t["criterion"]).replace("{{submission}}", neutralise(t["response"]))
        of = os.path.join(a.judgeout, jid + ".json")
        body = body.rstrip("\n") + "\n\nWrite your complete answer to " + of + " and reply only \"done\". Do not read any other file.\n"
        with open(os.path.join(a.prompts, jid + ".md"), "w", encoding="utf-8") as f:
            f.write(body)
        out.append({"jid": jid, "task": t["task"], "arm": t["arm"]})
    json.dump(out, open(a.tasks, "w"), indent=1, sort_keys=True)
    print(len(out))


def cmd_collect(a):
    labels = {}
    for t in load(a.tasks):
        p = os.path.join(a.judgeout, t["jid"] + ".json")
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
    rng = random.Random(a.seed)
    tasks = layout_tasks(runs, keys)
    rng.shuffle(tasks)
    os.makedirs(a.sheets, exist_ok=True)
    mapping, sheet = {}, []
    for t in tasks[:SHEET_TARGET]:
        sid = opaque("s", t["task"])
        mapping[sid] = t["task"]
        sheet.append({"sid": sid, "claim": "The report names the planted defect described by the criterion.",
                      "criterion": t["criterion"], "response": t["response"]})
    json.dump(sheet, open(os.path.join(a.sheets, "sheet-layout.json"), "w"), indent=1)
    json.dump(mapping, open(os.path.join(a.keydir, "sheets-map.json"), "w"), indent=1, sort_keys=True)
    print(len(sheet))


def sheet_to_task(opus, keydir):
    p = os.path.join(keydir, "sheets-map.json")
    m = load(p) if os.path.exists(p) else {}
    return {m.get(k, k): v for k, v in opus.items()}


def final_labels(labels, opus):
    merged = dict(labels)
    merged.update(opus or {})
    return {t: ("FAIL" if v == "UNKNOWN" else v) for t, v in merged.items()}


def calib_block(human, judge):
    import calibrate  # skills/eval/toolkit/calibrate.py
    c = calibrate.confusion(human, ["FAIL" if j == "UNKNOWN" else j for j in judge], "FAIL")
    m = calibrate.metrics(c)
    tpr, tnr = m["TPR (recall)"], m["TNR (specificity)"]
    return {"n": len(human), "n_fail": sum(h == "FAIL" for h in human), "n_pass": sum(h == "PASS" for h in human),
            "unknown": sum(j == "UNKNOWN" for j in judge), "confusion": {"tp": c.tp, "fn": c.fn, "tn": c.tn, "fp": c.fp},
            "TPR": tpr, "TNR": tnr, "J": None if tpr is None or tnr is None else tpr + tnr - 1}


def cmd_calib(a):
    tasks = {t["task"]: t for t in load(a.tasks)}
    judge, opus = load(a.labels), sheet_to_task(load(a.opus), a.keydir)
    rows = [(t, tasks[t]["arm"]) for t in sorted(opus) if t in tasks]
    res = {"pooled": calib_block([opus[t] for t, _ in rows], [judge.get(t, "UNKNOWN") for t, _ in rows]), "per_arm": {}}
    for arm in sorted({x for _, x in rows}):
        sub = [t for t, x in rows if x == arm]
        res["per_arm"][arm] = calib_block([opus[t] for t in sub], [judge.get(t, "UNKNOWN") for t in sub])
    p = res["pooled"]
    res["pass"] = bool(p["TPR"] is not None and p["TNR"] is not None and p["TPR"] >= 0.85 and p["TNR"] >= 0.85)
    res["note"] = "24 labels is thin (under 10 per class per arm); per-arm numbers are reported, the pooled pair gates"
    json.dump(res, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def valid(r):
    return r is not None and r["status"] == "ok" and r["fired"] is True


def arm_page_results(runs, keys, labels):
    """arm -> {(task, name): result dict}. A run that did not produce valid output fails every dimension."""
    out = {}
    for r in runs:
        page = keys["pages"].get(r["page"]) if r["page"] else None
        v = valid(r)
        res = {"valid": v}
        if r["task"] == "shots":
            res["correct"] = bool(v and r.get("shots_ok"))
        elif r["task"] == "layout":
            if page["planted"]:
                res["hit"] = bool(v and r["reported_defects"] > 0 and labels.get(r["id"] + "|layout") == "PASS")
            else:
                res["false_alarm"] = (not v) or r["reported_defects"] > 0
        elif r["task"] == "console":
            if page["planted"]:
                res["hit"] = bool(v and r.get("console_hit"))
            else:
                res["false_alarm"] = (not v) or r["reported_errors"] > 0
        else:
            res["correct"] = bool(v and r.get("login_correct"))
        out.setdefault(r["arm"], {})[(r["task"], r["name"])] = res
    return out


def summarise(results, keep):
    s = {"shots_ok": 0, "shots_n": 0, "misses": 0, "planted_n": 0, "false_alarms": 0, "clean_n": 0, "login_ok": 0, "login_n": 0,
         "invalid": 0}
    for (task, name), res in sorted(results.items()):
        if keep is not None and (task, name) not in keep:
            continue
        s["invalid"] += 0 if res["valid"] else 1
        if task == "shots":
            s["shots_n"] += 1
            s["shots_ok"] += res["correct"]
        elif task == "login":
            s["login_n"] += 1
            s["login_ok"] += res["correct"]
        elif "hit" in res:
            s["planted_n"] += 1
            s["misses"] += not res["hit"]
        else:
            s["clean_n"] += 1
            s["false_alarms"] += res["false_alarm"]
    return s


def cmd_report(a):
    runs, (keys, _) = load(a.runs), keys_of(a.keydir)
    opus = sheet_to_task(load(a.opus), a.keydir) if a.opus else None
    labels = final_labels(load(a.labels), opus)
    calibrated = bool(a.calib and load(a.calib).get("pass"))
    res = arm_page_results(runs, keys, labels)
    out = {"mode": "drop-missing (sensitivity, paired pages)" if a.drop_missing else "primary (missing = FAIL)",
           "layout_judge_calibrated": calibrated, "arms": {}, "gates": {}}
    for arm, r in sorted(res.items()):
        s = summarise(r, None)
        s["hit_wilson"] = lib.wilson(s["planted_n"] - s["misses"], s["planted_n"])
        out["arms"][arm] = s
    if BASELINE not in res:
        out["gates"] = {"verdict": "no-data (status quo arm missing)"}
    else:
        for cand in sorted(res):
            if cand == BASELINE:
                continue
            keep = None
            if a.drop_missing:
                keep = {k for k in res[cand] if res[cand][k]["valid"] and res[BASELINE].get(k, {}).get("valid")}
            b, c = summarise(res[BASELINE], keep), summarise(res[cand], keep)
            g = lib.gate_verdict(b, c, calibrated)
            g["baseline"], g["candidate"] = b, c
            g["newcombe_hit_rate_cand_minus_base"] = lib.newcombe(c["planted_n"] - c["misses"], c["planted_n"],
                                                                   b["planted_n"] - b["misses"], b["planted_n"])
            out["gates"][cand] = g
    json.dump(out, sys.stdout, indent=1, sort_keys=True, default=list)
    print()


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("locate")
    for n in ("keydir", "outdir", "workdir", "log"):
        p.add_argument(n)
    p.add_argument("--arms"); p.add_argument("--timed-out", help="JSON list of run ids that hit the time limit")
    p.set_defaults(f=cmd_locate)
    p = sub.add_parser("judge-prompts")
    for n in ("runs", "keydir", "prompts", "judgeout", "tasks"):
        p.add_argument(n)
    p.set_defaults(f=cmd_judge_prompts)
    p = sub.add_parser("collect"); p.add_argument("tasks"); p.add_argument("judgeout"); p.set_defaults(f=cmd_collect)
    p = sub.add_parser("sheets")
    for n in ("runs", "keydir", "sheets"):
        p.add_argument(n)
    p.add_argument("--seed", type=int, default=7); p.set_defaults(f=cmd_sheets)
    p = sub.add_parser("calib")
    for n in ("runs", "tasks", "labels", "opus"):
        p.add_argument(n)
    p.add_argument("--keydir", default=os.path.join(REPO, "evals", "bro-KEY")); p.set_defaults(f=cmd_calib)
    p = sub.add_parser("report")
    for n in ("runs", "labels", "keydir"):
        p.add_argument(n)
    p.add_argument("--opus"); p.add_argument("--calib", help="calib output JSON; without a passing one the gate says uncalibrated")
    p.add_argument("--drop-missing", action="store_true"); p.set_defaults(f=cmd_report)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
