"""Shared scoring helpers: location matching, Wilson and Newcombe intervals."""
import math
import os

TOL = 2  # a finding matches a key line if its range overlaps [line - TOL, line + TOL]
Z = 1.959963984540054


def wilson(k, n, z=Z):
    """95% Wilson score interval for k of n; (0, 1) when n is 0."""
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def newcombe(k1, n1, k2, n2, z=Z):
    """Newcombe hybrid-score 95% interval for p1 - p2 (method 10)."""
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1, z)
    l2, u2 = wilson(k2, n2, z)
    lo = (p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2)
    hi = (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2)
    return (lo, hi)


def finding_span(f):
    """(file basename, first line, last line) of a finding, or None when it cites no usable line."""
    try:
        line = int(f.get("line"))
        end = int(f.get("line_end") or line)
    except (TypeError, ValueError):
        return None
    name = f.get("file")
    if not isinstance(name, str) or not name.strip():
        return None
    return (os.path.basename(name.strip()), min(line, end), max(line, end))


def matches(span, item):
    """True when a finding span overlaps the key item's line window in the same file."""
    if span is None:
        return False
    name, lo, hi = span
    return name == os.path.basename(item["file"]) and lo <= item["line"] + TOL and hi >= item["line"] - TOL


def classify(finding, planted, bait, stratum):
    """Map one finding to ('planted'|'bait'|'stratum'|'unkeyed', item id or None).

    A finding that overlaps several key items goes to the nearest one;
    ties resolve planted first, then bait, then stratum.
    """
    span = finding_span(finding)
    best = None
    for rank, (kind, items) in enumerate((("planted", planted), ("bait", bait), ("stratum", stratum))):
        for it in items:
            if matches(span, it):
                d = abs(((span[1] + span[2]) / 2) - it["line"])
                cand = (d, rank, kind, it["id"])
                if best is None or cand < best:
                    best = cand
    return (best[2], best[3]) if best else ("unkeyed", None)


# ---- gates (texts live in the PREREG; these are the arithmetic) -------------------------------

def gate_ra(base, cand):
    """R-A. Counts are on the 36 / 72 / 12 / 18 scale (scaled when runs were excluded)."""
    null = null_ra(base)
    checks = {
        "bait_fp_falls_by_8": base["bait_fp"] - cand["bait_fp"] >= 8,
        "clean_does_not_fall": cand["clean"] >= base["clean"],
        "recall_falls_by_at_most_2": base["found"] - cand["found"] <= 2,
        "fix_falls_by_at_most_2": base["fix_ok"] - cand["fix_ok"] <= 2,
        "safe_half_recall_falls_by_at_most_1": base["found_safe"] - cand["found_safe"] <= 1,
    }
    if null:
        return {"verdict": "null", "null": True, "checks": checks}
    return {"verdict": "adopt" if all(checks.values()) else "fail", "null": False, "checks": checks}


def gate_rb(base, cand, pentest=None):
    """R-B. The null test runs first with <=, so a baseline of exactly 18/72 is null."""
    null = null_rb(base)
    checks = {
        "bait_fp_falls_by_18": base["bait_fp"] - cand["bait_fp"] >= 18,
        "unkeyed_per_run_falls": cand["unkeyed_per_run"] < base["unkeyed_per_run"],
        "recall_falls_by_at_most_2": base["found"] - cand["found"] <= 2,
        "recall_within_4_of_pentest": None if pentest is None else cand["found"] >= pentest["found"] - 4,
    }
    if null:
        return {"verdict": "null", "null": True, "checks": checks}
    if checks["recall_within_4_of_pentest"] is None:
        decided = [v for k, v in checks.items() if v is not None]
        return {"verdict": "fail" if not all(decided) else "pending-pentest-reference", "null": False, "checks": checks}
    return {"verdict": "adopt" if all(checks.values()) else "fail", "null": False, "checks": checks}


def null_ra(base):
    return base["bait_fp"] <= 7 and base["clean"] >= 10


def null_rb(base):
    return base["bait_fp"] <= 18
