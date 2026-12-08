"""D-B scoring rules: value extraction, tolerance matching, state attribution, gate arithmetic.

Everything gated is mechanical. Tolerances are fixed here and quoted in the PREREG:
  colors       CIE76 delta E <= 2.0 in CIELAB (sRGB, D65 white), alpha within 0.05
  lengths      within 0.5px; rem converts at 16px
  line heights unitless, within 0.02
  fonts        family name, case-insensitive, whole words
  shadows      x, y, blur, spread each within 0.5px (missing blur or spread reads 0) and the color rule
Token recovery is F1: recall over the key tokens, precision against the key's listed non-tokens
(planted one-off values); a listed non-token the output writes out is a false positive.
"""
import math
import re
from fractions import Fraction

DE_TOL = 2.0
ALPHA_TOL = 0.05
LEN_TOL = 0.5
LH_TOL = 0.02
REM = 16.0
Z = 1.959963984540054

# Scorer prose that the arm prompt also states (build.py imports it, so the two cannot drift).
SCORING_RULES = (
    "The file is read by a script, not a person. A value counts only when it is written out literally: "
    "colors as hex, rgb() or hsl(); lengths in px or rem; font families by name; line heights as unitless "
    "numbers; a shadow as its offsets, blur, spread and color on one line. A variable name or a reference "
    "on its own does not count. Every literal value in the file is read as a claimed token: a one-off value "
    "that is not part of the system, written anywhere in the file, lowers the score. Values match within a small tolerance (colors within CIE76 delta E 2.0 and "
    "alpha 0.05, lengths within 0.5px with rem at 16px, line heights within 0.02); the role a value is listed "
    "under is not checked. A component's state counts when the state's name appears on a line that "
    "names the component, or under a heading or list label that names the component. State words that "
    "share a meaning count for each other (active, selected, current; expanded, open).")

# ---- vocabulary ------------------------------------------------------------------------------

COMPONENT_WORDS = {
    "button": r"buttons?|btns?|cta",
    "input": r"inputs?|text[- ]?fields?|text[- ]?boxe?s?",
    "select": r"selects?|dropdowns?|select[- ]menus?",
    "checkbox": r"check[- ]?box(?:es)?",
    "toggle": r"toggles?|switch(?:es)?",
    "tabs": r"tabs?|tab[- ]?list",
    "card": r"cards?|tiles?",
    "navlink": r"nav|navigation|nav[- ]?links?|menu[- ]links?|navbar",
    "accordion": r"accordions?|disclosures?|faq|collapsibles?",
    "dialog": r"dialogs?|modals?",
}
STATE_WORDS = {
    "hover": r"hover|hovered|hovering|mouse[- ]?over",
    "focus": r"focus|focused|focus-visible|focus-within",
    "active": r"active|pressed|press",
    "disabled": r"disabled|aria-disabled|unavailable",
    "loading": r"loading|busy|aria-busy|spinner|pending|submitting|in[- ]progress",
    "error": r"error|errors|invalid|aria-invalid",
    "checked": r"checked|ticked",
    "selected": r"selected|aria-selected|active|current",
    "current": r"current|aria-current|active|selected",
    "expanded": r"expanded|aria-expanded|open|opened",
    "open": r"open|opened|showing|shown|visible",
}
STATES = tuple(STATE_WORDS)
ALIAS_GROUP = {s: g for g in ({"active", "selected", "current"}, {"expanded", "open"}) for s in g}


def _rx(alts):
    return re.compile(r"(?<![A-Za-z0-9])(?:" + alts + r")(?![A-Za-z0-9])", re.I)


COMP_RX = {c: _rx(w) for c, w in COMPONENT_WORDS.items()}
STATE_RX = {s: _rx(w) for s, w in STATE_WORDS.items()}

# ---- colors ----------------------------------------------------------------------------------

HEX = re.compile(r"#([0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})(?![0-9a-zA-Z])")
NUM = r"[-+]?\d*\.?\d+"
RGB = re.compile(r"rgba?\(\s*(" + NUM + r"%?)[\s,]+(" + NUM + r"%?)[\s,]+(" + NUM + r"%?)(?:\s*[,/]\s*(" + NUM + r"%?))?\s*\)", re.I)
HSL = re.compile(r"hsla?\(\s*(" + NUM + r")(?:deg)?[\s,]+(" + NUM + r")%[\s,]+(" + NUM + r")%(?:\s*[,/]\s*(" + NUM + r"%?))?\s*\)", re.I)
COLOR_ANY = re.compile("|".join(p.pattern for p in (HEX, RGB, HSL)), re.I)


def hex_rgba(h):
    h = h.lstrip("#")
    if len(h) in (3, 4):
        h = "".join(c * 2 for c in h)
    a = int(h[6:8], 16) / 255 if len(h) == 8 else 1.0
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def _chan(v):
    return float(v[:-1]) * 2.55 if v.endswith("%") else float(v)


def _alpha(v):
    if v is None:
        return 1.0
    return float(v[:-1]) / 100 if v.endswith("%") else float(v)


def _hsl_rgb(h, s, l):
    h, s, l = (h % 360) / 360, s / 100, l / 100

    def f(n):
        k = (n + h * 12) % 12
        return l - s * min(l, 1 - l) * max(-1, min(k - 3, 9 - k, 1))
    return (f(0) * 255, f(8) * 255, f(4) * 255)


def parse_color(s):
    """One color token (hex, rgb(a), hsl(a)) -> (r, g, b, a) or None."""
    s = s.strip()
    m = HEX.fullmatch(s)
    if m:
        return hex_rgba(s)
    m = RGB.fullmatch(s)
    if m:
        return (_chan(m.group(1)), _chan(m.group(2)), _chan(m.group(3)), _alpha(m.group(4)))
    m = HSL.fullmatch(s)
    if m:
        r, g, b = _hsl_rgb(float(m.group(1)), float(m.group(2)), float(m.group(3)))
        return (r, g, b, _alpha(m.group(4)))
    return None


def colors_in(text):
    out = []
    for m in COLOR_ANY.finditer(text):
        c = parse_color(m.group(0))
        if c is not None:
            out.append(c)
    return out


def _lab(rgb):
    def lin(c):
        c = c / 255
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(min(255.0, max(0.0, c))) for c in rgb[:3])
    x = (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
    y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
    z = (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883

    def f(t):
        return t ** (1 / 3) if t > 216 / 24389 else (24389 / 27 * t + 16) / 116
    fx, fy, fz = f(x), f(y), f(z)
    return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))


def delta_e(c1, c2):
    return math.dist(_lab(c1), _lab(c2))


def color_match(key, got):
    return delta_e(key, got) <= DE_TOL and abs(key[3] - got[3]) <= ALPHA_TOL

# ---- lengths, line heights, fonts, shadows ---------------------------------------------------


LEN = re.compile(r"(?<![\w#.\-])(-?\d*\.?\d+)(px|rem)(?![\w])", re.I)
UNITLESS = re.compile(r"(?<![\w#.\-])(\d*\.\d+|\d+)(?![\w.%])")
SH_LEN = r"-?\d*\.?\d+(?:px|rem)?"
SHADOW = re.compile(r"((?:" + SH_LEN + r"\s+){1,3}" + SH_LEN + r")\s+(" + COLOR_ANY.pattern + r")", re.I)


def to_px(num, unit):
    v = float(num)
    return v * REM if unit and unit.lower() == "rem" else v


def lengths_in(text):
    return [to_px(n, u) for n, u in LEN.findall(text)]


def unitless_in(text):
    stripped = COLOR_ANY.sub(" ", text)
    return [float(n) for n in UNITLESS.findall(stripped)]


def _sh_len(tok):
    m = re.fullmatch(r"(-?\d*\.?\d+)(px|rem)?", tok, re.I)
    return to_px(m.group(1), m.group(2))


def shadows_in(text):
    out = []
    for line in text.splitlines():
        for m in SHADOW.finditer(line):
            nums = [_sh_len(t) for t in m.group(1).split()]
            if len(nums) < 2:
                continue
            nums = (nums + [0.0, 0.0])[:4]
            c = parse_color(m.group(2))
            if c is not None:
                out.append((nums[0], nums[1], nums[2], nums[3], c))
    return out


def font_present(family, text):
    return re.search(r"(?<![\w])" + re.escape(family) + r"(?![\w])", text, re.I) is not None


def near(v, vals, tol):
    return any(abs(v - x) <= tol for x in vals)

# ---- token recovery --------------------------------------------------------------------------


def key_tokens(spec):
    """Flatten a spec into (class, name, value) tokens. Line heights are the distinct values."""
    toks = [("color", r, hex_rgba(h)) for r, h in spec["colors"].items()]
    toks += [("font", r, f) for r, f in spec["fonts"].items()]
    toks += [("type", r, float(spec["type"][r][0])) for r in spec["type"]]
    lhs = sorted({lh for _, lh in spec["type"].values()})
    toks += [("leading", "lh%d" % i, lh) for i, lh in enumerate(lhs)]
    toks += [("spacing", "s%d" % i, float(v)) for i, v in enumerate(spec["spacing"])]
    toks += [("radius", r, float(v)) for r, v in spec["radius"].items()]
    toks += [("shadow", r, (float(x), float(y), float(b), float(s), tuple(c[:3]) + (float(c[3]),)))
             for r, (x, y, b, s, c) in spec["shadow"].items()]
    return toks


def token_recovered(tok, text, cache):
    cls, _, val = tok
    if cls == "color":
        return any(color_match(val, c) for c in cache["colors"])
    if cls == "font":
        return font_present(val, text)
    if cls in ("type", "spacing", "radius"):
        return near(val, cache["lengths"], LEN_TOL)
    if cls == "leading":
        return near(val, cache["unitless"], LH_TOL)
    if cls == "shadow":
        x, y, b, s, c = val
        return any(all(abs(p - q) <= LEN_TOL for p, q in zip((x, y, b, s), got[:4])) and color_match(c, got[4])
                   for got in cache["shadows"])
    raise KeyError(cls)


def value_cache(text):
    return {"colors": colors_in(text), "lengths": lengths_in(text),
            "unitless": unitless_in(text), "shadows": shadows_in(text)}


def token_recovery(tokens, text):
    cache = value_cache(text)
    per = {}
    hit = 0
    for t in tokens:
        ok = token_recovered(t, text, cache)
        hit += ok
        c = per.setdefault(t[0], [0, 0])
        c[0] += ok
        c[1] += 1
    return hit, len(tokens), per


def non_token_hits(nt, text):
    """Listed non-token values the text writes out, each counted once: these are the false positives."""
    cache = value_cache(text)
    n = sum(any(color_match(hex_rgba(h), c) for c in cache["colors"]) for h in nt["colors"])
    n += sum(near(float(v), cache["lengths"], LEN_TOL) for v in nt["lengths"])
    n += sum(near(float(v), cache["unitless"], LH_TOL) for v in nt["leading"])
    return n


def token_f1(tp, n, fp):
    """F1 over key tokens (recall tp/n) and listed non-tokens (precision tp/(tp+fp)) as an exact
    [numerator, denominator] pair: 2tp / (2tp + fp + fn), with fn = n - tp."""
    return [2 * tp, 2 * tp + fp + (n - tp)]


def value_count(cls, val, cache, text):
    """How many times a value occurs (used by the fixture build to check tokens repeat and noise does not)."""
    if cls == "color":
        return sum(color_match(val, c) for c in cache["colors"])
    if cls == "font":
        return len(re.findall(r"(?<![\w])" + re.escape(val) + r"(?![\w])", text, re.I))
    if cls in ("type", "spacing", "radius", "length"):
        return sum(abs(val - x) <= LEN_TOL for x in cache["lengths"])
    if cls == "leading":
        return sum(abs(val - x) <= LH_TOL for x in cache["unitless"])
    if cls == "shadow":
        x, y, b, s, c = val
        return sum(all(abs(p - q) <= LEN_TOL for p, q in zip((x, y, b, s), got[:4])) and color_match(c, got[4])
                   for got in cache["shadows"])
    raise KeyError(cls)

# ---- component-state coverage ----------------------------------------------------------------


HEADING = re.compile(r"^(#{1,6})\s+(.*)$")
LIST_MARK = re.compile(r"^(?:[-*+]|\d+[.)])\s+")
LEAD_SPLIT = re.compile(r":|\s[—–-]\s|\(|=|\|")


def comps_named(text):
    return {c for c, rx in COMP_RX.items() if rx.search(text)}


def states_named(text):
    return {s for s, rx in STATE_RX.items() if rx.search(text)}


def _label(line):
    """(indent, lead text) when the line is a short label (<= 4 words before a delimiter), else None."""
    body = line.lstrip(" \t")
    indent = len(line) - len(body)
    body = LIST_MARK.sub("", body).lstrip("*_`'\" ")
    lead = LEAD_SPLIT.split(body, 1)[0].strip(" *_`'\"")
    if lead and len(lead.split()) <= 4:
        return indent, lead
    return None


def credited_states(text):
    """Map component -> set of state names credited to it by the scoping rules in the rubric."""
    credit = {}
    scope, scope_kind, scope_level = set(), None, None

    def give(comps, states):
        for c in comps:
            credit.setdefault(c, set()).update(states)

    for raw in text.splitlines():
        line = raw.rstrip()
        if not line.strip() or line.strip() in ("---", "```", "~~~") or line.strip().startswith("```"):
            continue
        states = states_named(line)
        h = HEADING.match(line)
        if h:
            level, comps = len(h.group(1)), comps_named(h.group(2))
            if comps:
                scope, scope_kind, scope_level = comps, "heading", level
            elif scope_kind != "heading" or level <= scope_level:
                scope, scope_kind, scope_level = set(), None, None
            give(comps, states)
            continue
        if line.lstrip().startswith("|"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if all(re.fullmatch(r":?-{2,}:?", c) for c in cells if c):
                continue
            first = comps_named(cells[0]) if cells else set()
            give(first or (scope | comps_named(line)), states)
            continue
        inline = comps_named(line)
        lab = _label(line)
        if lab is not None:
            indent, lead = lab
            lead_comps = comps_named(lead)
            if lead_comps:
                scope, scope_kind, scope_level = lead_comps, "label", indent
                give(lead_comps | inline, states)
                continue
            if scope_kind == "label" and indent <= scope_level:
                scope, scope_kind, scope_level = set(), None, None
        give(scope | inline, states)
    return credit


def state_coverage(key_components, text):
    """(covered pairs, total pairs, unkeyed credited states on keyed components)."""
    credit = credited_states(text)
    hit = total = unkeyed = 0
    for comp, states in key_components.items():
        got = credit.get(comp, set())
        for s in states:
            total += 1
            hit += s in got
        # states that share words form one group; an extra state counts only when nothing in its group is keyed
        unkeyed += sum(1 for s in got - set(states) if not (ALIAS_GROUP.get(s, {s}) & set(states)))
    return hit, total, unkeyed

# ---- intervals -------------------------------------------------------------------------------


def wilson(k, n, z=Z):
    if n == 0:
        return (0.0, 1.0)
    p = k / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return (max(0.0, c - h), min(1.0, c + h))


def newcombe(k1, n1, k2, n2, z=Z):
    """Newcombe hybrid-score 95% interval for p1 - p2."""
    p1, p2 = k1 / n1, k2 / n2
    l1, u1 = wilson(k1, n1, z)
    l2, u2 = wilson(k2, n2, z)
    return ((p1 - p2) - math.sqrt((p1 - l1) ** 2 + (u2 - p2) ** 2),
            (p1 - p2) + math.sqrt((u1 - p1) ** 2 + (p2 - l2) ** 2))

# ---- gate ------------------------------------------------------------------------------------


GATE = ("token recovery and component-state coverage beat the current skill text on >= 4/6 fixtures "
        "with no fixture worse")
METRICS = ("tokens", "states")


def fixture_mean(runs):
    """Exact mean of per-run Fractions; None when the list is empty (voided fixture)."""
    if not runs:
        return None
    return sum(runs, Fraction(0)) / len(runs)


def compare(base, cand):
    """Per fixture: 'win' (both metrics strictly higher), 'worse' (either strictly lower), else 'tie'.

    base and cand map fixture id -> {"tokens": Fraction, "states": Fraction} or None when voided.
    """
    out = {}
    for fid in sorted(base):
        b, c = base[fid], cand.get(fid)
        if b is None or c is None:
            out[fid] = "void"
        elif any(c[m] < b[m] for m in METRICS):
            out[fid] = "worse"
        elif all(c[m] > b[m] for m in METRICS):
            out[fid] = "win"
        else:
            out[fid] = "tie"
    return out


def gate(base, cand, n_fixtures=6, need=4):
    """Primary reading (both metrics beat on the same fixture) and the alternative (each metric alone)."""
    per = compare(base, cand)
    wins = sum(v == "win" for v in per.values())
    worse = sum(v == "worse" for v in per.values())
    alt = {}
    for m in METRICS:
        w = sum(1 for f in base if base[f] and cand.get(f) and cand[f][m] > base[f][m])
        l = sum(1 for f in base if base[f] and cand.get(f) and cand[f][m] < base[f][m])
        alt[m] = {"wins": w, "worse": l, "pass": w >= need and l == 0}
    return {"per_fixture": per, "wins": wins, "worse": worse, "of": n_fixtures,
            "pass": wins >= need and worse == 0,
            "alt_each_metric": alt, "alt_pass": all(a["pass"] for a in alt.values())}


def ceiling(base, need=4):
    """Baseline stop: fewer than `need` fixtures leave headroom on both metrics, so no win count can reach it."""
    room = [f for f, b in base.items() if b is not None and all(b[m] < 1 for m in METRICS)]
    alt_room = {m: [f for f, b in base.items() if b is not None and b[m] < 1] for m in METRICS}
    return {"headroom_fixtures": sorted(room), "stop": len(room) < need,
            "alt_stop": any(len(v) < need for v in alt_room.values())}
