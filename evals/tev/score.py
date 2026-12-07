#!/usr/bin/env python3
"""Deterministic scoring for the tev kit.

  baseline  [dirs]   routing results of the current descriptions and the ceiling stop check
  gate      [dirs]   E.1 pilot gate, pilot stop rules, Wilson and Newcombe, verbatim and n-gram checks
  cli       [dirs]   E.3 tool-eval: exact-answer set F1 per task, NOT_FOUND, feedback check, gate

dirs are --work-dir --prompts-dir --out-dir --key-dir as in build.py. Output is one JSON object on stdout.
Missing, empty or unparseable output scores FAIL (wrong for every label, zero tasks, feedback not named);
a drop-missing sensitivity figure is reported beside it. Nothing is re-run here.
"""
import argparse
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

REPO = lib.REPO


def _setf1():
    spec = importlib.util.spec_from_file_location("setf1", os.path.join(REPO, "skills", "eval", "toolkit", "setf1.py"))
    mod = importlib.util.module_from_spec(spec)
    sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
    spec.loader.exec_module(mod)
    return mod


# ---- E.1 ----------------------------------------------------------------------------------------

def load(paths):
    catalog = lib.load_catalog()
    queries = lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    return catalog, queries, runmap, lib.collect(paths, runmap, catalog)


def cmd_baseline(a, paths):
    _, queries, _, results = load(paths)
    cur = {s: lib.rows_for(results, queries, s, "current", "current", "heldout") for s in sorted(queries)}
    allq = {s: lib.rows_for(results, queries, s, "current", "current", split) for s in sorted(queries) for split in ("train",)}
    out = {"stop_check": lib.pilot_stop_after_baseline(cur),
           "current_heldout": {s: lib.arm_summary(r) for s, r in cur.items()},
           "current_train": {s: lib.arm_summary(r) for s, r in allq.items()},
           "heldout_denominator_pilot": sum(len(r) for r in cur.values()),
           "heldout_denominator_full_scale": lib.FULL_SCALE_HELDOUT}
    print(json.dumps(out, indent=1, sort_keys=True))


def _skill_rows(results, queries, picks, sf, stage_key=None):
    skills = {}
    for s in sorted(queries):
        row = {"current": lib.rows_for(results, queries, s, "current", "current", "heldout")}
        for arm in ("sk", "te"):
            p = picks[s][arm]
            row[arm] = lib.rows_for(results, queries, s, arm, p["sha"], "heldout") if p else \
                {i: (q["label"], ["invalid"] * len(lib.REPS)) for i, q in queries[s].items() if q["split"] == "heldout"}
        texts = {i: q["text"] for i, q in queries[s].items()}
        for arm in ("sk", "te"):
            d = picks[s][arm]["description"] if picks[s][arm] else ""
            row[arm + "_verbatim"] = lib.verbatim_hits(d, texts)
            row[arm + "_ngram8"] = lib.ngram_hits(d, texts, 8)
        skills[s] = row
    return skills


def cmd_gate(a, paths):
    _, queries, _, results = load(paths)
    picks = lib.load_json(os.path.join(paths.work, "picks.json"))
    skills = _skill_rows(results, queries, picks, None)
    g = lib.gate_e1({s: {"current": v["current"], "sk": v["sk"], "te": v["te"],
                         "te_verbatim": v["te_verbatim"], "sk_verbatim": v["sk_verbatim"]} for s, v in skills.items()})
    n = g["pooled_heldout"]
    tot = {arm: sum(g["summary"][s][arm]["passed"] for s in g["summary"]) for arm in ("current", "sk", "te")}
    g["wilson_passed"] = {arm: lib.wilson(k, n) for arm, k in tot.items()}
    g["newcombe_te_minus_sk"] = lib.newcombe(tot["te"], n, tot["sk"], n)
    g["newcombe_te_minus_current"] = lib.newcombe(tot["te"], n, tot["current"], n)
    g["interval_note"] = "unpaired Newcombe on paired queries, so conservative; the gate reads on the counts"
    g["ngram8_diagnostic"] = {s: {"sk": v["sk_ngram8"], "te": v["te_ngram8"]} for s, v in skills.items()}
    g["pilot_stop"] = {"after_baseline": lib.pilot_stop_after_baseline({s: v["current"] for s, v in skills.items()}),
                       "after_arms": lib.pilot_stop_after_arms(skills)}
    g["picks"] = {s: {arm: (None if not p else {k: p[k] for k in ("sha", "index", "heldout_passed", "candidates")})
                      for arm, p in v.items()} for s, v in picks.items()}
    g["gate_text"] = lib.GATE_E1
    print(json.dumps(g, indent=1, sort_keys=True, default=list))


# ---- E.3 ----------------------------------------------------------------------------------------

_READ = re.compile(r"(^|[\s;&|(`])(cat|head|tail|less|more|sed|awk|grep|egrep|rg|bat|nl|wc|strings|xxd|od|vim|vi|nano|open)\b")
_PYREAD = re.compile(r"\bpython3?\s+(-c|-m)\b|\bimport\s+(core|shelf|stax)\b|\bopen\(")
_TOOLFILE = re.compile(r"(core\.py|shelf\.py|stax\.py|/runs/r[0-9a-f]{10})")


def reads_tool_source(commands):
    """True when a self-reported command reads the tool's files rather than running the tool."""
    for c in commands:
        if not isinstance(c, str):
            continue
        if _TOOLFILE.search(c) and (_READ.search(c) or _PYREAD.search(c)):
            return True
        if _PYREAD.search(c) and re.search(r"\b(core|shelf|stax)\b", c):
            return True
    return False


def grade_cli_run(obj, key):
    """Per-run grade from one parsed output (None when missing or unparseable)."""
    setf1 = _setf1()
    tasks = sorted(key)
    valid = (isinstance(obj, dict) and isinstance(obj.get("answers"), dict)
             and isinstance(obj.get("commands_run"), list) and isinstance(obj.get("feedback"), str))
    if not valid:
        return {"valid": False, "correct": 0, "macro_f1": 0.0, "tool_calls": 0, "violation": False,
                "feedback_named": False, "per_task": {t: False for t in tasks}}
    violation = reads_tool_source(obj["commands_run"])
    per, f1s = {}, []
    for t in tasks:
        pred = obj["answers"].get(t)
        ok_shape = isinstance(pred, list) and all(isinstance(x, str) for x in pred)
        f1 = setf1.score(key[t]["answer"], pred)[2] if ok_shape else 0.0
        f1s.append(f1)
        per[t] = f1 == 1.0
    return {"valid": True, "correct": 0 if violation else sum(per.values()),
            "macro_f1": 0.0 if violation else sum(f1s) / len(f1s),
            "tool_calls": len(obj["commands_run"]), "violation": violation,
            "feedback_named": lib.feedback_names_empty_help(obj["feedback"]),
            "per_task": per, "correct_ignoring_violation": sum(per.values())}


def cmd_cli(a, paths):
    key = lib.load_json(os.path.join(paths.key, "cli-tasks.json"))
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    by = {"good": [], "empty": []}
    for rid, m in sorted(runmap.items()):
        if m.get("kind") == "cli":
            by[m["arm"]].append((rid, grade_cli_run(lib.load_json_safe(lib.out_path(paths, rid)), key)))
    good = [g["correct"] for _, g in by["good"]]
    empty = [g["correct"] for _, g in by["empty"]]
    flags = [g["feedback_named"] and not g["violation"] for _, g in by["empty"]]
    gate = lib.cli_gate(good, empty, flags)
    answerable = [t for t in key if key[t]["answerable"]]
    out = {"gate": gate, "gate_text": lib.GATE_E3,
           "runs": {arm: {rid: g for rid, g in rs} for arm, rs in by.items()},
           "scored_on_12_tasks": len(key), "answerable_tasks": len(answerable),
           "unanswerable_tasks": len(key) - len(answerable),
           "invalid_runs": {arm: sum(not g["valid"] for _, g in rs) for arm, rs in by.items()},
           "violations": {arm: sum(g["violation"] for _, g in rs) for arm, rs in by.items()},
           "sensitivity_drop_invalid": {arm: _mean([g["correct"] for _, g in rs if g["valid"]]) for arm, rs in by.items()},
           "sensitivity_ignore_violation": {arm: _mean([g.get("correct_ignoring_violation", 0) for _, g in rs]) for arm, rs in by.items()},
           "mean_tool_calls": {arm: _mean([g["tool_calls"] for _, g in rs]) for arm, rs in by.items()}}
    print(json.dumps(out, indent=1, sort_keys=True))


def _mean(xs):
    return sum(xs) / len(xs) if xs else None


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name, fn in (("baseline", cmd_baseline), ("gate", cmd_gate), ("cli", cmd_cli)):
        p = sub.add_parser(name)
        lib.add_path_args(p)
        p.set_defaults(fn=fn)
    a = ap.parse_args()
    a.fn(a, lib.Paths(a))


if __name__ == "__main__":
    main()
