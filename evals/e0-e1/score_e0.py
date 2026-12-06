#!/usr/bin/env python3
"""Score E-0 from outputs. Reads the hidden key by an explicit path argument.

Usage: score_e0.py KEY.json OUT_DIR [REC_LABELS.json]
REC_LABELS.json maps run id -> "PASS"/"FAIL" from the prose judge (optional).
Prints one JSON summary. Deterministic and offline.
"""
import json
import os
import re
import sys


def arms_of(text):
    blocks = re.findall(r"```json\s*(\{.*?\})\s*```", text, re.S)
    for b in reversed(blocks):
        try:
            arms = json.loads(b)["arms"]
            return [frozenset(a["components"]) for a in arms]
        except (ValueError, KeyError, TypeError):
            continue
    return None


def isolates(sets, comp):
    return any(a ^ b == {comp} for a in sets for b in sets)


def spurious(sets, key):
    allowed = set(key["confounding"]) | set(key["inert"])
    distinct = set(sets)
    if any(not s <= allowed for s in distinct):
        return True
    if len(distinct) > 2:
        return True
    inert = set(key["inert"])
    return any((a ^ b) and (a ^ b) <= inert for a in distinct for b in distinct)


def main():
    key = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    rec = json.load(open(sys.argv[3])) if len(sys.argv) > 3 else {}
    res = {"positive": {"n": 0, "iso": 0, "rec": 0}, "spurious": {}}
    for arm in ("old", "new"):
        res["spurious"][arm] = {"n": 0, "flagged": 0}
        res.setdefault("iso_" + arm, 0)
    for cid, k in sorted(key.items()):
        for arm in ("old", "new"):
            rid = "e0-%s-%s" % (arm, cid)
            p = os.path.join(out, rid + ".json")
            sets = arms_of(open(p).read()) if os.path.exists(p) else None
            if sets is None:
                sets = []  # unparseable counts as no isolation, and not spurious
            if k["cls"] == "positive":
                ok = all(isolates(sets, c) for c in k["confounding"]) if sets else False
                res["iso_" + arm] += ok
                if arm == "new":
                    res["positive"]["n"] += 1
                    res["positive"]["iso"] += ok
                    res["positive"]["rec"] += rec.get(rid) == "PASS"
            else:
                res["spurious"][arm]["n"] += 1
                res["spurious"][arm]["flagged"] += bool(sets) and spurious(sets, k)
    res["new_minus_old_iso"] = res["iso_new"] - res["iso_old"]
    res["spurious_rise"] = res["spurious"]["new"]["flagged"] - res["spurious"]["old"]["flagged"]
    print(json.dumps(res, sort_keys=True))


if __name__ == "__main__":
    main()
