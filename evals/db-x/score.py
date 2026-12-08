#!/usr/bin/env python3
"""Score D-B runs. Reads the hidden key by explicit path; offline and deterministic. No judges.

  score.py run KEYDIR FIXTURE_ID DESIGN.md        -> one output scored against one fixture (hand checks)
  score.py report KEYDIR OUTDIR [--arms A ...] [--exclude F] [--drop-missing]   -> report JSON on stdout

Run status: ok, missing (no or empty DESIGN.md, including timed out), invalid (run.json absent or not
the schema), not_fired (run.json says skill_applied is not true, or evidence is empty), excluded (listed in
--exclude, e.g. the transcript called the Skill tool). missing and invalid score 0 on both metrics;
not_fired and excluded are left out and counted. --drop-missing leaves missing and invalid out too.
"""
import argparse
import json
import os
import sys
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402


# Pooled, binomial counts for Wilson and Newcombe. The gated token metric is per-run F1 (lib.token_f1),
# which is not a binomial rate, so it is pooled through its recall and precision parts instead.
POOLED = ("recall", "precision", "states")
PRECISION_FLOOR = Fraction(9, 10)  # alternative token reading (PREREG item 6): recall, or 0 below this precision


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def spec_of(entry):
    """keys.json entry -> the spec shape lib.key_tokens expects."""
    s = dict(entry)
    s["type"] = {r: tuple(v) for r, v in entry["type"].items()}
    s["shadow"] = {r: (v[0], v[1], v[2], v[3], tuple(v[4])) for r, v in entry["shadow"].items()}
    return s


def score_text(entry, text):
    spec = spec_of(entry)
    tp, n, per = lib.token_recovery(lib.key_tokens(spec), text)
    fp = lib.non_token_hits(spec["non_tokens"], text)
    sh, sn, unkeyed = lib.state_coverage(spec["components"], text)
    floor = [tp, n] if tp + fp and Fraction(tp, tp + fp) >= PRECISION_FLOOR else [0, n]
    return {"tokens": lib.token_f1(tp, n, fp), "recall": [tp, n], "recall_floor": floor, "precision": [tp, tp + fp], "non_tokens_emitted": fp,
            "states": [sh, sn], "per_class": per, "unkeyed_states": unkeyed, "colors_emitted": len(lib.colors_in(text))}


def status_of(run_dir):
    md = os.path.join(run_dir, "DESIGN.md")
    if not os.path.isfile(md) or not open(md, encoding="utf-8").read().strip():
        return "missing", ""
    text = open(md, encoding="utf-8").read()
    try:
        meta = load(os.path.join(run_dir, "run.json"))
    except (OSError, ValueError):
        return "invalid", text
    if not isinstance(meta, dict) or "skill_applied" not in meta:
        return "invalid", text
    if meta.get("skill_applied") is not True or not str(meta.get("evidence", "")).strip():
        return "not_fired", text
    return "ok", text


def score_runs(keys, runmap, outdir, arms, excluded):
    rows = []
    for rid, m in sorted(runmap.items()):
        if arms and m["arm"] not in arms:
            continue
        st, text = status_of(os.path.join(outdir, rid))
        if rid in excluded:
            st = "excluded"
        row = {"id": rid, "arm": m["arm"], "fixture": m["fixture"], "rep": m["rep"], "stage": m["stage"], "status": st}
        entry = keys[m["fixture"]]
        if st in ("ok", "not_fired", "excluded"):
            row.update(score_text(entry, text))
        else:
            zero = score_text(entry, "")
            row.update(zero)
        rows.append(row)
    return rows


def frac(pair):
    return Fraction(pair[0], pair[1]) if pair[1] else Fraction(0)


def report(keys, rows, drop_missing):
    arms = sorted({r["arm"] for r in rows})
    voided = sorted({f for a in arms for f in keys
                     if sum(1 for r in rows if r["arm"] == a and r["fixture"] == f and r["status"] in ("not_fired", "excluded")) >= 2})
    leave_out = {"not_fired", "excluded"} | ({"missing", "invalid"} if drop_missing else set())
    out = {"arms": {}, "voided_fixtures": voided, "drop_missing": drop_missing}
    means, alt_means = {}, {}
    for a in arms:
        ar = [r for r in rows if r["arm"] == a]
        counts = {s: sum(r["status"] == s for r in ar) for s in ("ok", "missing", "invalid", "not_fired", "excluded")}
        used = [r for r in ar if r["status"] not in leave_out and r["fixture"] not in voided]
        per_fix = {}
        for f in sorted(keys):
            fr = [r for r in used if r["fixture"] == f]
            per_fix[f] = None if f in voided or not fr else {m: lib.fixture_mean([frac(r[m]) for r in fr]) for m in lib.METRICS}
        means[a] = per_fix
        alt_means[a] = {f: None if v is None else {"tokens": lib.fixture_mean([frac(r["recall_floor"]) for r in used if r["fixture"] == f]),
                                                   "states": v["states"]} for f, v in per_fix.items()}
        pooled = {m: [sum(r[m][0] for r in used), sum(r[m][1] for r in used)] for m in POOLED}
        classes = {}
        for r in used:
            for c, (h, n) in r["per_class"].items():
                classes.setdefault(c, [0, 0])
                classes[c][0] += h
                classes[c][1] += n
        out["arms"][a] = {
            "counts": counts, "runs_used": len(used),
            "pooled": {m: {"hit": k, "of": n, "rate": k / n if n else None, "wilson": lib.wilson(k, n)} for m, (k, n) in pooled.items()},
            "per_class_tokens": classes,
            "per_fixture": {f: None if v is None else {m: float(v[m]) for m in lib.METRICS} for f, v in per_fix.items()},
            "ungated": {"non_tokens_emitted": sum(r["non_tokens_emitted"] for r in used),
                        "unkeyed_states": sum(r["unkeyed_states"] for r in used),
                        "colors_emitted_mean": (sum(r["colors_emitted"] for r in used) / len(used)) if used else None},
            "spread": {f: {m: [min(float(frac(r[m])) for r in used if r["fixture"] == f),
                               max(float(frac(r[m])) for r in used if r["fixture"] == f)] for m in lib.METRICS}
                       for f in sorted(keys) if any(r["fixture"] == f for r in used)},
        }
    if "db-base" in means:
        c = lib.ceiling(means["db-base"])
        out["baseline_ceiling"] = c
    if "db-base" in means and "db-cand" in means:
        g = lib.gate(means["db-base"], means["db-cand"])
        out["gate"] = {"text": lib.GATE, **g}
        out["gate_alt_recall_floor"] = lib.gate(alt_means["db-base"], alt_means["db-cand"])
        out["newcombe"] = {}
        for m in POOLED:
            b, c = out["arms"]["db-base"]["pooled"][m], out["arms"]["db-cand"]["pooled"][m]
            if b["of"] and c["of"]:
                out["newcombe"][m] = lib.newcombe(c["hit"], c["of"], b["hit"], b["of"])
    return out


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    r1 = sub.add_parser("run")
    r1.add_argument("keydir")
    r1.add_argument("fixture")
    r1.add_argument("design_md")
    r2 = sub.add_parser("report")
    r2.add_argument("keydir")
    r2.add_argument("outdir")
    r2.add_argument("--arms", nargs="*")
    r2.add_argument("--exclude", help="JSON list of run ids to exclude (Skill tool called, transcript audit)")
    r2.add_argument("--drop-missing", action="store_true")
    a = ap.parse_args()
    keys = load(os.path.join(a.keydir, "keys.json"))
    if a.cmd == "run":
        text = open(a.design_md, encoding="utf-8").read()
        json.dump(score_text(keys[a.fixture], text), sys.stdout, indent=1, sort_keys=True)
        print()
        return
    runmap = load(os.path.join(a.keydir, "runmap.json"))
    excluded = set(load(a.exclude)) if a.exclude else set()
    rows = score_runs(keys, runmap, a.outdir, set(a.arms or []), excluded)
    json.dump(report(keys, rows, a.drop_missing), sys.stdout, indent=1, sort_keys=True, default=str)
    print()


if __name__ == "__main__":
    main()
