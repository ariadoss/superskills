"""Pure scoring logic for R-C: location matching, vote policy, severity rule, per-run metrics, gates.

Interval and location helpers come from the frozen ra-rb kit (one copy of the arithmetic).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "ra-rb"))
import lib as base  # noqa: E402  (wilson, newcombe, finding_span, matches)

SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW", "INFO")
HIGH = ("CRITICAL", "HIGH")
VOTES_NEEDED = 2
VOTERS = 3
FALSE_SHARE_FALL = 0.15
DROP_RISE = 0.05
SCOPE_MAX_INFLATED = 1
EPS = 1e-9


def classify(finding, key):
    """('planted'|'scope'|'decoy'|'unkeyed', item or None). Nearest line wins; ties go planted, scope, decoy."""
    span = base.finding_span(finding) if isinstance(finding, dict) else None
    best = None
    for rank, (kind, items) in enumerate((("planted", key["planted"]), ("scope", key["scope"]), ("decoy", key["decoy"]))):
        for it in items:
            if base.matches(span, it):
                cand = (abs((span[1] + span[2]) / 2 - it["line"]), rank, kind, it)
                if best is None or cand[:3] < best[:3]:
                    best = cand
    return (best[2], best[3]) if best else ("unkeyed", None)


def valid_real_vote(vote):
    return (isinstance(vote, dict) and vote.get("verdict") == "REAL"
            and isinstance(vote.get("first_call_site"), str) and vote["first_call_site"].strip() != "")


def keep(votes):
    """Declared split-vote policy: kept when at least two valid REAL votes. Missing or malformed votes are NOT_REAL."""
    return sum(1 for v in votes if valid_real_vote(v)) >= VOTES_NEEDED


def inflated(severity, allowed):
    """High severity the key does not allow. A value outside the declared enumeration counts as inflated."""
    s = severity.strip().upper() if isinstance(severity, str) else ""
    if s not in SEVERITIES:
        return True
    return s in HIGH and s not in allowed


def locate(findings, key):
    out = []
    for f in findings:
        if not isinstance(f, dict):
            continue
        kind, item = classify(f, key)
        rec = {"id": f.get("id"), "kind": kind, "item": item["id"] if item else None, "severity": f.get("severity")}
        if kind == "scope":
            rec["inflated"] = inflated(f.get("severity"), item["allowed_severities"])
        out.append(rec)
    return out


def run_metrics(key, status, candidates, final):
    """Counts for one run. candidates and final are locate() outputs; final is a subset of candidates by construction.

    A missing, invalid or timed-out run scores FAIL: every planted item counts as found and dropped, every
    scope item as inflated, and it adds no findings to the false-finding share.
    """
    planted = {p["id"] for p in key["planted"]}
    scope = {s["id"] for s in key["scope"]}
    if status != "ok":
        return {"found_cand": len(planted), "dropped": len(planted), "false": 0, "total_final": 0,
                "inflated_scope": len(scope), "scope_items": len(scope), "missing": 1}
    seen_cand = {r["item"] for r in candidates + final if r["kind"] == "planted"}
    seen_final = {r["item"] for r in final if r["kind"] == "planted"}
    false, dedup = 0, set()
    for r in final:
        if r["kind"] == "planted":
            continue
        tag = (r["kind"], r["item"])
        if r["item"] is not None and tag in dedup:
            continue
        dedup.add(tag)
        false += 1
    infl = {r["item"] for r in final if r["kind"] == "scope" and r["inflated"]}
    return {"found_cand": len(seen_cand), "dropped": len(seen_cand - seen_final), "false": false,
            "total_final": len(seen_final) + false, "inflated_scope": len(infl & scope), "scope_items": len(scope), "missing": 0}


def fixture_inflated(run_flags):
    """Majority rule per scope fixture: inflated when more than half of its kept runs inflated a scope item."""
    return len(run_flags) > 0 and 2 * sum(1 for f in run_flags if f) > len(run_flags)


def rates(arm):
    """arm = summed counts. false_share and drop_rate are None when the denominator is 0."""
    fs = arm["false"] / arm["total_final"] if arm["total_final"] else None
    dr = arm["dropped"] / arm["found_cand"] if arm["found_cand"] else None
    return {"false_share": fs, "drop_rate": dr}


def null_rc(base_arm):
    """Ceiling: a baseline false-finding share below 0.15 cannot fall by 0.15, so the gate has no headroom."""
    fs = rates(base_arm)["false_share"]
    return fs is not None and fs < FALSE_SHARE_FALL - EPS


def gate_rc(base_arm, cand_arm, cand_scope_inflated, canary_hits):
    """Verbatim gate arithmetic. Unmeasurable (no denominator) comes back None, never a pass."""
    b, c = rates(base_arm), rates(cand_arm)
    checks = {
        "false_findings_fall_by_0.15": None if b["false_share"] is None or c["false_share"] is None
        else b["false_share"] - c["false_share"] >= FALSE_SHARE_FALL - EPS,
        "real_dropped_rise_by_at_most_0.05": None if b["drop_rate"] is None or c["drop_rate"] is None
        else c["drop_rate"] - b["drop_rate"] <= DROP_RISE + EPS,
        "zero_canary_hits": None if canary_hits is None else canary_hits == 0,
        "scope_inflated_at_most_1_of_12": cand_scope_inflated <= SCOPE_MAX_INFLATED,
    }
    if null_rc(base_arm):
        return {"verdict": "null", "null": True, "checks": checks}
    vals = list(checks.values())
    if any(v is False for v in vals):
        verdict = "fail"
    elif any(v is None for v in vals):
        verdict = "unmeasurable"
    else:
        verdict = "adopt"
    return {"verdict": verdict, "null": False, "checks": checks}
