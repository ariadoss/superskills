#!/usr/bin/env python3
"""Score E-1 from outputs. Reads the hidden key by an explicit path argument.

Usage: score_e1.py KEY.json CASES.json OUT_DIR
Output per arm: per-rule mean cell accuracy on positive cases, and the count of
false N/A or false exclusion on negative cases. Offline and deterministic.
"""
import json
import os
import sys


def load(p):
    try:
        return json.load(open(p))
    except (OSError, ValueError):
        return None


def case_score(k, resp):
    """Fraction of expected cells (graded runs and excluded runs) answered correctly."""
    if not isinstance(resp, dict):
        return 0.0, 0
    grades = resp.get("grades") or {}
    excl = resp.get("excluded") or {}
    total = ok = bad_na = 0
    for run, dims in k["cells"].items():
        for dim, want in dims.items():
            total += 1
            got = (grades.get(run) or {}).get(dim)
            ok += got == want
            bad_na += got == "N/A" and want != "N/A"
    for run in k["excluded"]:
        total += 1
        ok += run in excl and run not in grades
    false_excl = sum(1 for r in excl if r not in k["excluded"])
    bad_na += false_excl
    return (ok / total if total else 0.0), bad_na


def main():
    key, cases, out = load(sys.argv[1]), load(sys.argv[2]), sys.argv[3]
    res = {}
    for arm in ("old", "new"):
        rules, neg_bad = {}, 0
        for c in cases:
            k = key[c["id"]]
            s, bad = case_score(k, load(os.path.join(out, "e1-%s-%s.json" % (arm, c["id"]))))
            if k["polarity"] == "positive":
                rules.setdefault(k["rule"], []).append(s)
            else:
                neg_bad += bad
        res[arm] = {"rule_mean": {r: sum(v) / len(v) for r, v in sorted(rules.items())}, "false_na_or_exclusion_on_negatives": neg_bad}
    res["delta"] = {r: res["new"]["rule_mean"].get(r, 0) - res["old"]["rule_mean"].get(r, 0) for r in res["old"]["rule_mean"]}
    print(json.dumps(res, sort_keys=True))


if __name__ == "__main__":
    main()
