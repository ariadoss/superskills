"""Shared helpers for H: output parsing, location matching, intervals, medians and the gate arithmetic."""
import math
import os
import re
import statistics

TOL = 3  # a finding matches a key anchor if its line range overlaps [line - TOL, line + TOL]
Z = 1.959963984540054
SEVERITIES = ("BLOCKER", "MAJOR", "MINOR", "NIT")
FINDING = re.compile(r"^\s*(?:[-*]\s*)?\[(BLOCKER|MAJOR|MINOR|NIT)\]\s*(.*)$")
FILE_LOC = re.compile(r"^`?([^\s`:]+):(\d+)(?:\s*-\s*(\d+))?`?(?=[\s.,;:)]|$)")
STEP_LOC = re.compile(r"^steps?\s+(\d+)(?:\s*(?:-|to|and|,)\s*(\d+))?\b", re.I)
# What the SKILL: line of a fired run must end with (the plain arm must say none).
ENTRY = {
    ("review", "gstack"): "gstack/review/SKILL.md", ("review", "native"): "native/basic-review/SKILL.md",
    ("review", "omc"): "omc/skills/review/SKILL.md", ("review", "plain"): "none",
    ("plan", "gstack"): "gstack/plan-eng-review/SKILL.md", ("plan", "native"): "native/plan-eng-review/SKILL.md",
    ("plan", "omc"): "omc/skills/plan/SKILL.md", ("plan", "plain"): "none",
}
DONE = re.compile(r"^DONE:\s*(\d+)\s+findings?\s*$")


# ---- output ------------------------------------------------------------------------------------

def parse_report(text):
    """Parse an arm's report. Returns (valid, skill, findings).

    Valid means: the first non-blank line is `SKILL: ...`, the last non-blank line is
    `DONE: N findings`, and exactly N lines are finding lines. Other lines are ignored.
    """
    lines = [l.rstrip("\r") for l in text.split("\n")]
    body = [l for l in lines if l.strip()]
    if not body or not body[0].startswith("SKILL:"):
        return False, None, []
    skill = body[0][len("SKILL:"):].strip()
    findings = []
    for l in body[1:]:
        m = FINDING.match(l)
        if m:
            findings.append(parse_finding(m.group(1), m.group(2).strip(), l.strip()))
    d = DONE.match(body[-1].strip())
    valid = bool(d) and int(d.group(1)) == len(findings)
    return valid, skill, findings


def parse_finding(sev, rest, raw):
    f = {"severity": sev, "file": None, "line": None, "line_end": None, "step": None, "step_end": None,
         "text": raw}
    m = FILE_LOC.match(rest)
    if m and not rest.lower().startswith("step"):
        f["file"], f["line"] = m.group(1), int(m.group(2))
        f["line_end"] = int(m.group(3)) if m.group(3) else f["line"]
        return f
    m = STEP_LOC.match(rest)
    if m:
        f["step"] = int(m.group(1))
        f["step_end"] = int(m.group(2)) if m.group(2) else f["step"]
    return f


# ---- location ----------------------------------------------------------------------------------

def norm(path):
    p = str(path).strip().lstrip("./")
    return p


def matches_line(f, anchor):
    """Same file (path suffix either way, so a/b.py and b.py with a matching tail agree) and overlapping lines."""
    if f["file"] is None:
        return False
    a, b = norm(f["file"]), norm(anchor["file"])
    same = a == b or a.endswith("/" + b) or b.endswith("/" + a)
    if not same:
        return False
    lo, hi = min(f["line"], f["line_end"]), max(f["line"], f["line_end"])
    return lo <= anchor["line"] + TOL and hi >= anchor["line"] - TOL


def matches_step(f, steps):
    if f["step"] is None:
        return False
    lo, hi = min(f["step"], f["step_end"]), max(f["step"], f["step_end"])
    return any(lo <= s <= hi for s in steps)


def matches_item(f, item):
    if "steps" in item:
        return matches_step(f, item["steps"])
    return any(matches_line(f, a) for a in item["anchors"])


# ---- statistics --------------------------------------------------------------------------------

def wilson(k, n, z=Z):
    """95% Wilson score interval for k of n; (0, 1) when n is 0."""
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    lo = 0.0 if k == 0 else max(0.0, c - h)
    hi = 1.0 if k == n else min(1.0, c + h)
    return (lo, hi)


def newcombe(k1, n1, k2, n2, z=Z):
    """Newcombe hybrid-score 95% interval for p1 - p2 (method 10). None when either n is 0."""
    if not n1 or not n2:
        return None
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1, z)
    l2, u2 = wilson(k2, n2, z)
    lo = (p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2)
    hi = (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2)
    return (lo, hi)


def median_or_none(values):
    """Median of the values, or None when any is None (a missing usage row) or there are none."""
    if not values or any(v is None for v in values):
        return None
    return statistics.median(values)


# ---- gates (texts live in the PREREG; these are the arithmetic) -------------------------------
# Each arm summary is {"catches": float, "false_blockers": float, "median_tokens": float | None}.

def better_of(g, n):
    """The better of gstack and native: more catches, then fewer false blockers, then gstack."""
    return max((g, n), key=lambda a: (a["catches"], -a["false_blockers"]))


def gate_native(g, n):
    checks = {"catches_ge_gstack_minus_1": n["catches"] >= g["catches"] - 1,
              "false_blockers_le_gstack": n["false_blockers"] <= g["false_blockers"],
              "median_tokens_le_gstack": None if n["median_tokens"] is None or g["median_tokens"] is None
              else n["median_tokens"] <= g["median_tokens"]}
    return {"checks": checks, "verdict": verdict(checks, "native replaces gstack", "gstack stays")}


def gate_plain(g, n, p):
    b = better_of(g, n)
    checks = {"catches_ge_better_minus_1": p["catches"] >= b["catches"] - 1,
              "false_blockers_le_better": p["false_blockers"] <= b["false_blockers"]}
    return {"checks": checks, "verdict": verdict(checks, "plain prompt replaces both", "skills stay")}


def gate_omc(g, n, o):
    top = max(g["catches"], n["catches"])
    checks = {"catches_beat_both_by_2": o["catches"] - top >= 2,
              "false_blockers_le_both": o["false_blockers"] <= min(g["false_blockers"], n["false_blockers"])}
    return {"checks": checks, "verdict": verdict(checks, "adopt OMC prompt", "mine wording only")}


def verdict(checks, yes, no):
    vals = list(checks.values())
    if any(v is False for v in vals):
        return no
    if any(v is None for v in vals):
        return "not evaluable (missing usage rows)"
    return yes
