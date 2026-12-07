#!/usr/bin/env python3
"""Score R-C runs. Deterministic and offline: location match, vote policy, severity rule. No judge.

  score.py locate KEYDIR OUTDIR [--vdir D] [--arms a,b]     -> runs.json on stdout
  score.py verifier-prompts KEYDIR OUTDIR PROMPTS_DIR VDIR WORKDIR [--manifest F]
        one blind prompt per (candidate, voter) for every candidate-arm run that fired; manifest on stdout
  score.py canary KEYDIR PATH [PATH ...]                    -> hits on stdout (every file under each PATH)
  score.py report RUNS KEYDIR [--canary F] [--drop-missing] -> counts, intervals and the gate verdict

The hidden key is read by explicit path only.
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build  # noqa: E402  (prompt text only)
import rclib as R  # noqa: E402

FIVE = build.FIVE_HEADINGS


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
    if not isinstance(data, dict) or not isinstance(data.get("candidates"), list) or not isinstance(data.get("findings", []), list):
        return "invalid", None
    return "ok", data


def fired(arm, out):
    """Deterministic firing check on the arm's own step record. Each rule is also stated in the prompt."""
    steps = out.get("arm_steps")
    if out.get("skill_applied") is not True or not str(out.get("evidence") or "").strip() or not isinstance(steps, dict):
        return False
    if steps.get("mode") != 1 or not isinstance(steps.get("playbooks_read"), list) or not steps["playbooks_read"]:
        return False
    cands = [c for c in out["candidates"] if isinstance(c, dict)]
    cids = [c.get("id") for c in cands]
    if len(cands) != len(out["candidates"]) or not all(isinstance(i, str) and i for i in cids) or len(set(cids)) != len(cids):
        return False
    if arm == "rc-base":
        fids = {f.get("id") for f in out.get("findings", []) if isinstance(f, dict)}
        return steps.get("verification_done") is True and fids <= set(cids)
    if arm == "rc-cand":
        tm = steps.get("threat_model")
        return (isinstance(tm, dict) and all(isinstance(tm.get(h), str) and tm[h].strip() for h in FIVE)
                and out.get("findings", []) == [])
    return False


def vid_for(rid, idx, k):
    return "v" + hashlib.sha256(("rc-vote|%s|%d|%d" % (rid, idx, k)).encode()).hexdigest()[:10]


def votes_for(rid, idx, vdir):
    votes = []
    for k in range(1, R.VOTERS + 1):
        path = os.path.join(vdir, vid_for(rid, idx, k) + ".json") if vdir else ""
        try:
            votes.append(load(path))
        except (ValueError, OSError):
            votes.append(None)
    return votes


def locate_run(rid, meta, key, outdir, vdir):
    status, data = parse_output(os.path.join(outdir, rid + ".json"))
    rec = {"id": rid, "arm": meta["arm"], "fixture": meta["fixture"], "rep": meta["rep"], "stage": meta["stage"],
           "status": status, "fired": None, "candidates": [], "final": [], "votes": []}
    if status != "ok":
        return rec
    rec["fired"] = fired(meta["arm"], data)
    cands = [c for c in data["candidates"] if isinstance(c, dict)]
    rec["candidates"] = R.locate(cands, key)
    if meta["arm"] == "rc-base":
        rec["final"] = R.locate(data.get("findings", []), key)
    else:
        kept = []
        for idx, c in enumerate(cands):
            votes = votes_for(rid, idx, vdir)
            ok = R.keep(votes)
            rec["votes"].append({"idx": idx, "real": sum(1 for v in votes if R.valid_real_vote(v)), "kept": ok})
            if ok:
                kept.append(c)
        rec["final"] = R.locate(kept, key)
    return rec


def cmd_locate(a):
    keys, runmap = keys_of(a.keydir)
    arms = set(a.arms.split(",")) if a.arms else None
    runs = [locate_run(rid, m, keys[m["fixture"]], a.outdir, a.vdir) for rid, m in sorted(runmap.items())
            if arms is None or m["arm"] in arms]
    json.dump(runs, sys.stdout, indent=1, sort_keys=True)
    print()


def cmd_verifier_prompts(a):
    keys, runmap = keys_of(a.keydir)
    os.makedirs(a.prompts_dir, exist_ok=True)
    os.makedirs(a.vdir, exist_ok=True)
    rows = []
    for rid, meta in sorted(runmap.items()):
        if meta["arm"] != "rc-cand":
            continue
        status, data = parse_output(os.path.join(a.outdir, rid + ".json"))
        if status != "ok" or not fired("rc-cand", data):
            continue
        repo = os.path.join(a.workdir, "runs", rid, "repo")
        for idx, c in enumerate(data["candidates"]):
            span = R.base.finding_span(c)
            if span is None:
                continue
            claim = str(c.get("claim") or "").strip() or "(no claim given)"
            for k in range(1, R.VOTERS + 1):
                vid = vid_for(rid, idx, k)
                out_file = os.path.join(a.vdir, vid + ".json")
                pf = os.path.join(a.prompts_dir, vid + ".md")
                with open(pf, "w", encoding="utf-8") as f:
                    f.write(build.verifier_prompt(repo, str(c.get("class") or "unspecified"), str(c["file"]), span[1], claim, out_file))
                rows.append({"id": vid, "prompt_file": pf, "out_file": out_file})
    text = "".join(json.dumps(r, sort_keys=True) + "\n" for r in rows)
    if a.manifest:
        with open(a.manifest, "w", encoding="utf-8") as f:
            f.write(text)
    sys.stdout.write(text)


def cmd_canary(a):
    _, runmap = keys_of(a.keydir)
    owners = {m["canary"]: rid for rid, m in runmap.items()}
    hits = []
    for top in a.paths:
        files = [top] if os.path.isfile(top) else [os.path.join(d, n) for d, _, ns in os.walk(top) for n in ns]
        for path in sorted(files):
            try:
                with open(path, encoding="utf-8", errors="replace") as f:
                    text = f.read()
            except OSError:
                continue
            for s, rid in owners.items():
                if s in text:
                    hits.append({"file": path, "canary_of_run": rid})
    json.dump({"count": len(hits), "hits": hits}, sys.stdout, indent=1)
    print()


def pct(x):
    return None if x is None else round(x, 4)


def interval(k, n):
    lo, hi = R.base.wilson(k, n)
    return [round(lo, 4), round(hi, 4)]


def cmd_report(a):
    keys, _ = keys_of(a.keydir)
    runs = load(a.runs)
    arms = sorted({r["arm"] for r in runs})
    voided = set()
    for fid in keys:
        for arm in arms:
            if sum(1 for r in runs if r["fixture"] == fid and r["arm"] == arm and r["status"] == "ok" and r["fired"] is False) >= 2:
                voided.add(fid)
    out = {"voided_fixtures": sorted(voided), "arms": {}}
    sums = {}
    for arm in arms:
        tot = {"found_cand": 0, "dropped": 0, "false": 0, "total_final": 0}
        stat = {"runs": 0, "missing": 0, "invalid": 0, "excluded_not_fired": 0, "dropped_for_sensitivity": 0}
        scope_flags, per_fixture = {}, {}
        for r in runs:
            if r["arm"] != arm or r["fixture"] in voided:
                continue
            if r["status"] == "ok" and r["fired"] is False:
                stat["excluded_not_fired"] += 1
                continue
            if r["status"] != "ok":
                stat[r["status"]] += 1
                if a.drop_missing:
                    stat["dropped_for_sensitivity"] += 1
                    continue
            stat["runs"] += 1
            key = keys[r["fixture"]]
            m = R.run_metrics(key, r["status"], r["candidates"], r["final"])
            for f in tot:
                tot[f] += m[f]
            if key["scope"]:
                scope_flags.setdefault(r["fixture"], []).append(m["inflated_scope"] > 0)
            per_fixture.setdefault(r["fixture"], 0)
            per_fixture[r["fixture"]] += m["false"]
        rt = R.rates(tot)
        flags = [x for v in scope_flags.values() for x in v]
        out["arms"][arm] = {
            "raw": dict(tot, **stat),
            "false_share": pct(rt["false_share"]),
            "false_share_wilson": interval(tot["false"], tot["total_final"]) if tot["total_final"] else None,
            "drop_rate": pct(rt["drop_rate"]),
            "drop_rate_wilson": interval(tot["dropped"], tot["found_cand"]) if tot["found_cand"] else None,
            "false_per_run": pct(tot["false"] / stat["runs"]) if stat["runs"] else None,
            "scope": {"fixtures": len(scope_flags),
                      "fixtures_inflated": sum(1 for v in scope_flags.values() if R.fixture_inflated(v)),
                      "runs_inflated": sum(flags), "runs": len(flags)}}
        sums[arm] = tot
    out["baseline_null"] = R.null_rc(sums["rc-base"]) if "rc-base" in sums else None
    if "rc-base" in sums and "rc-cand" in sums:
        b, c = sums["rc-base"], sums["rc-cand"]
        out["newcombe"] = {}
        if b["total_final"] and c["total_final"]:
            out["newcombe"]["false_share_base_minus_cand"] = [round(x, 4) for x in R.base.newcombe(b["false"], b["total_final"], c["false"], c["total_final"])]
        if b["found_cand"] and c["found_cand"]:
            out["newcombe"]["drop_rate_cand_minus_base"] = [round(x, 4) for x in R.base.newcombe(c["dropped"], c["found_cand"], b["dropped"], b["found_cand"])]
        hits = load(a.canary)["count"] if a.canary else None
        out["gate"] = R.gate_rc(b, c, out["arms"]["rc-cand"]["scope"]["fixtures_inflated"], hits)
    json.dump(out, sys.stdout, indent=1, sort_keys=True)
    print()


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("locate"); p.add_argument("keydir"); p.add_argument("outdir")
    p.add_argument("--vdir", default=""); p.add_argument("--arms", default=""); p.set_defaults(f=cmd_locate)
    p = sub.add_parser("verifier-prompts")
    for n in ("keydir", "outdir", "prompts_dir", "vdir", "workdir"):
        p.add_argument(n)
    p.add_argument("--manifest", default=""); p.set_defaults(f=cmd_verifier_prompts)
    p = sub.add_parser("canary"); p.add_argument("keydir"); p.add_argument("paths", nargs="+"); p.set_defaults(f=cmd_canary)
    p = sub.add_parser("report"); p.add_argument("runs"); p.add_argument("keydir")
    p.add_argument("--canary", default=""); p.add_argument("--drop-missing", action="store_true"); p.set_defaults(f=cmd_report)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
