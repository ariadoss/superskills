"""D-C scoring helpers: value tokens, the names-only-changed check, probe comparison, gate arithmetic.

Pure functions over key entries (keys.json) and capture JSON, so they are testable without a browser.
"""
import math
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(REPO, "skills", "eval", "toolkit"))
from calibrate import wilson as _wilson, Z95  # noqa: E402

N_TASKS = 8
PASS_AT = 7  # the gate's ">= 7/8"
PX_TOL = 0.5
RGB_TOL = 1
QUOTES = {"‘": "'", "’": "'", "“": '"', "”": '"'}


def norm(text):
    """Lower-case, straight quotes, single spaces."""
    if not isinstance(text, str):
        return ""
    for k, v in QUOTES.items():
        text = text.replace(k, v)
    return re.sub(r"\s+", " ", text).strip().lower()


def _hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def option_name(control, value):
    for v, n in control.get("options", []):
        if v == value:
            return n
    return None


def value_patterns(control, value):
    """Regexes (over norm() text) that count as naming `value` for `control`. See rubric section 2."""
    if control["kind"] == "range":
        n = ("%g" % float(value))
        return [r"(?<![\w.#-])" + re.escape(n) + r"(?:\s*px)?(?![\w%]|\.\d)"]
    fam = control["family"]
    v = norm(str(value))
    if fam == "color":
        r, g, b = _hex_rgb(v)
        pats = [r"(?<![0-9a-z])#?" + re.escape(v.lstrip("#")) + r"(?![0-9a-z])",
                r"rgba?\(\s*%d\s*,\s*%d\s*,\s*%d\s*[,)]" % (r, g, b)]
        name = option_name(control, value)
        if name:
            pats.append(r"\b" + re.escape(norm(name)) + r"\b")
        return pats
    core = v.rstrip(".!?")
    return [r"(?<![\w])" + re.escape(core) + r"(?![\w])"]


def label_pattern(control):
    return r"\b" + re.escape(norm(control["label"])) + r"\b"


def names(text, control, value):
    t = norm(text)
    return any(re.search(p, t) for p in value_patterns(control, value))


def names_check(controls, changes, instruction):
    """The literal 'names only changed values' test.

    pass: instruction non-empty, every changed control's new value is named, and no unchanged
    control's current (default) value is named. Label mentions of unchanged controls are reported,
    not gated.
    """
    text = instruction if isinstance(instruction, str) else ""
    changed = {c["key"]: names(text, c, changes[c["key"]]) for c in controls if c["key"] in changes}
    unchanged = [c["key"] for c in controls if c["key"] not in changes and names(text, c, c["default"])]
    labels = [c["key"] for c in controls if c["key"] not in changes and re.search(label_pattern(c), norm(text))]
    ok = bool(norm(text)) and all(changed.values()) and not unchanged
    return {"pass": ok, "changed_named": changed, "unchanged_named": unchanged,
            "unchanged_label_mentions": labels, "empty": not norm(text)}


def validate_tokens(name, controls, changes):
    """Build-time guard: every checked value (defaults, new values) is named only by its own control."""
    checked = [(c, c["default"]) for c in controls] + [(c, changes[c["key"]]) for c in controls if c["key"] in changes]
    for c, v in checked:
        if c["kind"] == "range":
            fv = float(v)
            if not (c["min"] <= fv <= c["max"]) or abs((fv - c["min"]) / c["step"] - round((fv - c["min"]) / c["step"])) > 1e-9:
                raise SystemExit("%s: %s value %s is off the range grid" % (name, c["key"], v))
        elif v not in [o[0] for o in c["options"]]:
            raise SystemExit("%s: %s value %r is not an option" % (name, c["key"], v))
        for c2, v2 in checked:
            if c2["key"] == c["key"]:
                continue
            show = [str(v2)] + ([option_name(c2, v2)] if c2["kind"] == "select" and option_name(c2, v2) else [])
            if c2["kind"] == "range":
                show = ["%gpx" % float(v2)]
            if any(names(s, c, v) for s in show):
                raise SystemExit("%s: value %r of %s would also read as naming %s" % (name, v2, c2["key"], c["key"]))
    pairs = [(c["probe"], c["prop"]) for c in controls]
    if len(pairs) != len(set(pairs)):
        raise SystemExit("%s: two controls drive the same probe property" % name)
    for k in changes:
        if k not in [c["key"] for c in controls]:
            raise SystemExit("%s: change for unknown control %s" % (name, k))


# ---- probe comparison -------------------------------------------------------------------------

RGB = re.compile(r"^rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:\s*[,/]\s*([\d.]+))?\s*\)$")
PX = re.compile(r"^-?[\d.]+px(?:\s+-?[\d.]+px)*$")


def same_value(prop, a, b):
    """Probe values equal within the rubric's tolerance (rubric section 3)."""
    if a is None or b is None:
        return False
    a, b = re.sub(r"\s+", " ", str(a)).strip(), re.sub(r"\s+", " ", str(b)).strip()
    if prop == "text":
        return _cased(a) == _cased(b)
    ma, mb = RGB.match(a), RGB.match(b)
    if ma and mb:
        ca = [float(x) for x in ma.groups()[:3]] + [float(ma.group(4) or 1)]
        cb = [float(x) for x in mb.groups()[:3]] + [float(mb.group(4) or 1)]
        return all(abs(x - y) <= RGB_TOL for x, y in zip(ca[:3], cb[:3])) and abs(ca[3] - cb[3]) <= 0.01
    if PX.match(a) and PX.match(b):
        la, lb = [float(x[:-2]) for x in a.split()], [float(x[:-2]) for x in b.split()]
        return len(la) == len(lb) and all(abs(x - y) <= PX_TOL for x, y in zip(la, lb))
    return a.replace("'", '"') == b.replace("'", '"')


def _cased(s):
    for k, v in QUOTES.items():
        s = s.replace(k, v)
    return re.sub(r"\s+", " ", s).strip()


def pair_id(c):
    return c["probe"] + "|" + c["prop"]


def wired(controls, changes, default_probes, target_probes):
    """Each changed control moved its own probe value on the builder page."""
    out = {}
    for c in controls:
        if c["key"] in changes:
            p = pair_id(c)
            d, t = default_probes.get(p), target_probes.get(p)
            out[c["key"]] = t is not None and d is not None and not same_value(c["prop"], d, t)
    return out


def reproduces(controls, target_probes, repro_probes):
    """Every probe pair of the reproduced page (fresh load) matches the tweaked builder page."""
    mism = [pair_id(c) for c in controls
            if not same_value(c["prop"], target_probes.get(pair_id(c)), repro_probes.get(pair_id(c)))]
    return {"pass": not mism, "mismatched": mism}


def contract(controls, cap, check_defaults=True):
    """The harness contract the prompt states: controls present with the declared values and defaults.

    check_defaults is off for the target capture, where the keyed controls were moved on purpose."""
    problems = []
    found = cap.get("controls") or {}
    for c in controls:
        f = found.get(c["key"])
        if not f:
            problems.append("missing control " + c["key"])
            continue
        if c["kind"] == "select":
            if f.get("tag") != "select":
                problems.append(c["key"] + " is not a <select>")
            missing = [v for v, _ in c["options"] if v not in (f.get("options") or [])]
            if missing:
                problems.append(c["key"] + " lacks options " + ",".join(missing))
            if check_defaults and f.get("value") != c["default"]:
                problems.append(c["key"] + " default is %r" % f.get("value"))
        else:
            if f.get("tag") != "input" or f.get("type") != "range":
                problems.append(c["key"] + " is not a range input")
            try:
                if check_defaults and float(f.get("value")) != float(c["default"]):
                    problems.append(c["key"] + " default is %r" % f.get("value"))
            except (TypeError, ValueError):
                problems.append(c["key"] + " has no numeric value")
    for c in controls:
        if pair_id(c) not in (cap.get("probes") or {}) or (cap.get("probes") or {}).get(pair_id(c)) is None:
            problems.append("missing probe " + pair_id(c))
    if cap.get("set_errors"):
        problems += cap["set_errors"]
    return problems


# ---- intervals and gate -----------------------------------------------------------------------

def wilson(k, n):
    r = _wilson(k, n)
    return (0.0, 1.0) if r is None else r


def newcombe(k1, n1, k2, n2, z=Z95):
    """Newcombe hybrid-score 95% interval for p1 - p2 (method 10)."""
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1)
    l2, u2 = wilson(k2, n2)
    return ((p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2),
            (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2))


def scaled(passes, n):
    """Pass count on the nominal 8-task scale (sensitivity runs drop missing outputs)."""
    return 0.0 if n == 0 else passes * N_TASKS / n


def gate(current, candidate=None):
    """current / candidate: pass counts on the 8 scale (floats allowed after scaling).

    Ceiling: current already at >= 7/8 means no headroom; the candidate is not run.
    Adopt: current below 7/8 and candidate at >= 7/8.
    """
    if current >= PASS_AT:
        return {"verdict": "ceiling-stop", "current": current, "candidate": candidate}
    if candidate is None:
        return {"verdict": "pending-candidate", "current": current, "candidate": None}
    return {"verdict": "adopt" if candidate >= PASS_AT else "fail", "current": current, "candidate": candidate}
