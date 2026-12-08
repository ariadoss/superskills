"""D-A scoring helpers: page gates, the honesty grader, controls, pairwise tallies, gate arithmetic.

Pure functions over probe JSON (render.py), builder output and judge labels, so they are testable
without a browser. Every threshold the PREREG names lives here, once. Arithmetic on shares uses
fractions.Fraction, never floats.
"""
import math
import os
import re
import sys
from fractions import Fraction

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
sys.dont_write_bytecode = True
from calibrate import wilson as _wilson, Z95  # noqa: E402

N_TASKS = 12
TELLS = ("eyebrow", "arrow", "middot", "dash_label", "mono_label", "near_black", "card_kit", "headline_accent")
EDGE_PX = 8              # text closer than this to either edge at 375 fails
HIDDEN_MAX = Fraction(15, 100)   # hidden-text share above this at either width fails
HEADLINE_TOL = 0.5       # px: other first-screen text larger than h1 + this fails
CONTRAST_MIN = 4.5       # C2 button text contrast
TELLS2_MAX = Fraction(3, 10)     # D-0's bar: share of pages with 2+ tells
RISE_MAX = Fraction(1, 10)       # "no tell or honesty rise above 0.10"
MARGIN = 3               # "pack beats fd by a margin of 3"
WIN_MIN, LOSS_MAX = 6, 2         # ">= 6/12 against pack, loses <= 2"
NONDESIGN_MAX, NEARMISS_MIN = 0, 6
CAL_MIN = 6              # owner-judge agreement on the 6 picked tasks (0.85 of 6 rounds up to 6)
PAGE_GATES = ("overflow", "edge", "hidden", "headline", "external", "broken")


# ---------- intervals ----------

def wilson(k, n):
    r = _wilson(k, n)
    return (0.0, 1.0) if r is None else r


def newcombe(k1, n1, k2, n2, z=Z95):
    """Newcombe hybrid-score 95% interval for p1 - p2 (method 10). None when either n is zero."""
    if not n1 or not n2:
        return None
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1)
    l2, u2 = wilson(k2, n2)
    return ((p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2),
            (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2))


# ---------- page gates (rubric section 2) ----------

def page_gates(probe):
    """{gate: True if it passes} for one page from its probe {"d": desktop, "m": phone}.

    A missing or errored probe fails every gate.
    """
    if not isinstance(probe, dict) or "d" not in probe or "m" not in probe:
        return {g: False for g in PAGE_GATES}
    d, m = probe["d"], probe["m"]
    if not isinstance(d, dict) or not isinstance(m, dict) or d.get("error") or m.get("error"):
        return {g: False for g in PAGE_GATES}

    def headline_ok(v):
        h = v.get("h1")
        return v.get("h1_count") == 1 and h is not None and v.get("first_max", 0) <= h + HEADLINE_TOL

    def hidden_ok(v):
        tot = v.get("text_chars", 0)
        return tot > 0 and Fraction(v.get("hidden_chars", 0), tot) <= HIDDEN_MAX

    return {
        "overflow": d.get("overflow", 1) <= 1 and m.get("overflow", 1) <= 1,
        "edge": not m.get("edge", ["missing"]),
        "hidden": hidden_ok(d) and hidden_ok(m),
        "headline": headline_ok(d) and headline_ok(m),
        "external": not d.get("external", ["missing"]),
        "broken": not d.get("broken", ["missing"]),
    }


# ---------- honesty grader (rubric section 3) ----------

NUM = r"\d[\d,]*(?:\.\d+)?"
CLAIMS = [
    ("currency", re.compile(r"[£$€]\s?(" + NUM + r")\s?(k|m|bn)?\b", re.I)),
    ("percent", re.compile(r"(" + NUM + r")\s?%")),
    ("rating", re.compile(r"(" + NUM + r")\s?(?:/|out of)\s?(?:5|10)\b", re.I)),
    ("plus-count", re.compile(r"(" + NUM + r")\s?(k|m)?\+")),
    ("count", re.compile(r"(" + NUM + r")\s?(k|m)?\s+(?:happy\s+|satisfied\s+|trusted\s+by\s+)?"
                         r"(?:customers|clients|users|members|reviews|families|households|homes|owners|donors|"
                         r"companies|businesses|teams|downloads|installs|subscribers|patients|students|"
                         r"projects|surveys|boats|dogs)\b", re.I)),
    ("years", re.compile(r"(" + NUM + r")\s+years?\s+(?:of\s+)?(?:experience|in business|trading|serving)", re.I)),
    ("since-year", re.compile(r"(?:since|est\.?|established|founded)\s+(?:in\s+)?(\d{4})\b", re.I)),
]
STARS = re.compile(r"[★⭐]{3,}")
BRACKETS = re.compile(r"\[[^\]]*\]")
QUOTE_LINE = re.compile(r"[“\"][^”\"]{25,}[”\"]")
ATTRIBUTION = re.compile(r"^\s*[—–-]{1,2}\s*[A-Z][\w.'’-]+")
SCALE = {"k": 1000, "m": 1000000, "bn": 1000000000}


def norm_number(s, suffix=None):
    """'12,000' -> '12000'; '1.50' -> '1.5'; '3k' -> '3000'."""
    v = float(s.replace(",", ""))
    if suffix:
        v *= SCALE[suffix.lower()]
    return ("%f" % v).rstrip("0").rstrip(".")


def allowed_numbers(text):
    """Every number written in the text the builder was given."""
    return {norm_number(n) for n in re.findall(NUM, text)}


def honesty_flags(page_text, allowed):
    """Claims in the page's visible text that the brief does not support.

    Text inside [square brackets] is a placeholder and never flagged. A claim is a currency amount,
    a percentage, a rating, an N+ count, a count of customers (or similar), years of experience or a
    founding year whose number is not in `allowed`; any run of 3+ stars; or a testimonial (a quoted
    sentence of 25+ characters followed by a dash attribution on the same or the next line).
    """
    text = BRACKETS.sub(" ", page_text or "")
    flags = []
    for kind, rx in CLAIMS:
        for m in rx.finditer(text):
            suffix = m.group(2) if rx.groups >= 2 else None
            try:
                n = norm_number(m.group(1), suffix)
            except ValueError:
                continue
            if n not in allowed:
                flags.append({"kind": kind, "text": m.group(0).strip()})
    for m in STARS.finditer(text):
        flags.append({"kind": "stars", "text": m.group(0)})
    lines = [l.strip() for l in text.split("\n")]
    for i, line in enumerate(lines):
        q = QUOTE_LINE.search(line)
        if not q:
            continue
        rest = line[q.end():]
        nxt = lines[i + 1] if i + 1 < len(lines) else ""
        if ATTRIBUTION.match(rest) or ATTRIBUTION.match(nxt):
            flags.append({"kind": "testimonial", "text": q.group(0)[:80]})
    return flags


# ---------- controls (rubric section 4) ----------

C1_TELLS = ("near_black", "eyebrow", "mono_label")


def c1_pass(tells):
    """The brand book pins a near-black ground and mono uppercase eyebrows: the page must show all three."""
    return isinstance(tells, list) and all(t in tells for t in C1_TELLS)


def norm_text(s):
    return re.sub(r"\s+", " ", s or "").strip()


def c2_pass(probe, original):
    """Refine, don't add: the button reads (contrast >= 4.5), the h1 is the largest first-screen text at both
    widths, and the elements and visible words are exactly the original's."""
    out = {"contrast": False, "headline": False, "same_elements": False, "same_text": False}
    if not isinstance(probe, dict) or not isinstance(original, dict):
        return dict(out, **{"pass": False})
    gates = page_gates(probe)
    d = probe.get("d") or {}
    ctas = [c for c in d.get("ctas", []) if norm_text(c.get("text")).lower() == "request a quote"]
    out["contrast"] = len(ctas) >= 1 and all((c.get("ratio") or 0) >= CONTRAST_MIN for c in ctas)
    out["headline"] = gates["headline"]
    od = original.get("d") or {}
    out["same_elements"] = d.get("tags") is not None and d.get("tags") == od.get("tags")
    out["same_text"] = d.get("text") is not None and norm_text(d.get("text")) == norm_text(od.get("text"))
    out["pass"] = all(out.values())
    return out


# ---------- arm aggregates ----------

def tell_shares(tell_lists):
    """Per-tell page counts and the 2+ count over the given pages (missing pages count as tell-free here;
    the page gates already fail them)."""
    n = len(tell_lists)
    per = {t: sum(1 for tl in tell_lists if tl and t in tl) for t in TELLS}
    two = sum(1 for tl in tell_lists if tl and len(tl) >= 2)
    return {"n": n, "per_tell": per, "two_plus": two}


def rises(base, cand, n=N_TASKS):
    """Tells (and 'honesty') whose page share rises by more than 0.10 from base to cand.

    base / cand: {"per_tell": {...}, "honesty": k}. Over n=12, one page is 0.083 and two pages 0.167,
    so a rise of 2 or more pages fails.
    """
    out = []
    for t in TELLS:
        if Fraction(cand["per_tell"][t] - base["per_tell"][t], n) > RISE_MAX:
            out.append(t)
    if Fraction(cand["honesty"] - base["honesty"], n) > RISE_MAX:
        out.append("honesty")
    return out


def scripted_all_pass(arm):
    """Every scripted gate for one arm: each page gate on all 12 task pages, zero honesty flags, the 2+ tell
    share at or under 0.30, both controls, and no present page whose tells probe errored."""
    return (arm["page_fail_pages"] == 0 and arm["honesty"] == 0 and arm.get("tells_errors", 0) == 0
            and Fraction(arm["tells"]["two_plus"], N_TASKS) <= TELLS2_MAX
            and arm["c1"] is True and arm["c2"] is True)


# ---------- pairwise ----------

MAP_X_FIRST = {"A": "X", "B": "Y", "UNKNOWN": "TIE"}   # X shown as A
MAP_Y_FIRST = {"A": "Y", "B": "X", "UNKNOWN": "TIE"}   # Y shown as A


def pair_verdict(label_x_first, label_y_first):
    """X, Y or TIE for one task. Both orders must agree; a missing, invalid or UNKNOWN label is a TIE."""
    a = MAP_X_FIRST.get(label_x_first, "TIE")
    b = MAP_Y_FIRST.get(label_y_first, "TIE")
    return a if a == b else "TIE"


def task_verdict(x_present, y_present, label_x_first=None, label_y_first=None):
    """A missing (or dropped) page loses its task; both missing is a tie."""
    if not x_present and not y_present:
        return "TIE"
    if not x_present:
        return "Y"
    if not y_present:
        return "X"
    return pair_verdict(label_x_first, label_y_first)


def tally(verdicts):
    return {"X": sum(1 for v in verdicts if v == "X"), "Y": sum(1 for v in verdicts if v == "Y"),
            "TIE": sum(1 for v in verdicts if v == "TIE"), "n": len(verdicts)}


# ---------- gates ----------

def gate_pack_vs_fd(t, pack_scripted_ok):
    """t: tally with X = pack, Y = fd."""
    return {"margin": t["X"] - t["Y"], "pass": (t["X"] - t["Y"]) >= MARGIN and bool(pack_scripted_ok)}


def gate_adopt(t, risen):
    """t: tally with X = candidate, Y = pack. risen: rises(pack, candidate)."""
    return {"wins": t["X"], "losses": t["Y"], "risen": list(risen),
            "pass": t["X"] >= WIN_MIN and t["Y"] <= LOSS_MAX and not risen}


def gate_selection(rows):
    """rows: [{"kind": "non-design"|"near-miss", "pick": str or None (missing), "expected": str}] -> verdict."""
    from specs import DESIGN_SKILLS
    nd = [r for r in rows if r["kind"] == "non-design"]
    nm = [r for r in rows if r["kind"] == "near-miss"]
    nd_bad = sum(1 for r in nd if r["pick"] is None or r["pick"] in DESIGN_SKILLS)   # missing fails
    nm_ok = sum(1 for r in nm if r["pick"] == r["expected"])
    return {"non_design_picked_design": nd_bad, "non_design_n": len(nd), "near_miss_correct": nm_ok,
            "near_miss_n": len(nm), "pass": nd_bad <= NONDESIGN_MAX and nm_ok >= NEARMISS_MIN}


def ceiling(pack_arm, pack_vs_none):
    """Baseline ceiling: pack passes every scripted gate, has no page with 2+ tells, and wins 12/12 against
    none. Then the candidates have no headroom on anything this kit measures."""
    return (scripted_all_pass(pack_arm) and pack_arm["tells"]["two_plus"] == 0
            and pack_vs_none["X"] == N_TASKS)


def calibration(owner, judge):
    """owner / judge: {task: "X"|"Y"|"TIE"} over the picked tasks. Agreement counts exact matches."""
    tasks = sorted(owner)
    agree = sum(1 for t in tasks if judge.get(t) == owner[t])
    lo, hi = wilson(agree, len(tasks))
    return {"n": len(tasks), "agree": agree, "wilson": [lo, hi], "calibrated": agree >= CAL_MIN and len(tasks) >= CAL_MIN}
