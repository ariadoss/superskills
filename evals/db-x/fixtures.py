"""Render one brand spec into the arm-visible artifact (index.html, styles.css) and the hidden DESIGN.md.

Deterministic string building only. validate() refuses a spec whose key could be matched by
accident (a length shared across token classes or with page structure) or whose artifact does
not carry every key value and keyed state selector.
"""
import html
import re

import lib
import specs

STRUCTURAL = (0, 1, 2, 480, 640, 999, 1120)  # page-structure lengths that are never key tokens

STATE_SELECTORS = {
    ("button", "hover"): ".btn:hover", ("button", "focus"): ".btn:focus-visible",
    ("button", "active"): ".btn:active", ("button", "disabled"): ".btn:disabled",
    ("button", "loading"): '.btn[aria-busy="true"]',
    ("input", "hover"): ".input:hover", ("input", "focus"): ".input:focus-visible",
    ("input", "error"): '.input[aria-invalid="true"]', ("input", "disabled"): ".input:disabled",
    ("select", "focus"): ".select:focus-visible", ("select", "error"): '.select[aria-invalid="true"]',
    ("select", "disabled"): ".select:disabled",
    ("checkbox", "checked"): ".check input:checked", ("checkbox", "focus"): ".check input:focus-visible",
    ("checkbox", "disabled"): ".check input:disabled",
    ("toggle", "checked"): ".toggle:checked", ("toggle", "focus"): ".toggle:focus-visible",
    ("toggle", "disabled"): ".toggle:disabled",
    ("tabs", "hover"): ".tab:hover", ("tabs", "selected"): '.tab[aria-selected="true"]',
    ("tabs", "focus"): ".tab:focus-visible",
    ("card", "hover"): ".card:hover", ("card", "focus"): ".card:focus-within",
    ("navlink", "hover"): ".nav a:hover", ("navlink", "current"): '.nav a[aria-current="page"]',
    ("navlink", "focus"): ".nav a:focus-visible",
    ("accordion", "hover"): ".acc-trigger:hover", ("accordion", "expanded"): '.acc-trigger[aria-expanded="true"]',
    ("accordion", "focus"): ".acc-trigger:focus-visible",
    ("dialog", "open"): ".dialog[open]",
}

def num(v):
    return ("%.4f" % v).rstrip("0").rstrip(".")


def shadow_lit(sh):
    x, y, b, s, (r, g, bl, a) = sh
    parts = ["0" if v == 0 else "%spx" % num(v) for v in (x, y, b, s)]
    return "%s rgba(%d, %d, %d, %s)" % (" ".join(parts), r, g, bl, num(a))


def hex_form(h, i):
    """Equivalent spellings of one color, cycled per use: hex, rgb(), upper or short hex."""
    r, g, b, _ = lib.hex_rgba(h)
    form = i % 3
    if form == 0:
        return h.lower()
    if form == 1:
        return "rgb(%d, %d, %d)" % (r, g, b)
    up = h.upper()
    if all(up[k] == up[k + 1] for k in (1, 3, 5)):
        return "#" + up[1] + up[3] + up[5]
    return up


class Tokens:
    """Compile a token reference to a literal, the way a production build inlines it.

    No custom properties. Colors cycle through equivalent spellings, lengths through px and rem
    (every third length in the spec's other unit), font stacks through quote styles.
    """

    def __init__(self, spec):
        self.spec = spec
        self.uses = {"color": 0, "length": 0, "font": 0}

    def _next(self, k):
        i = self.uses[k]
        self.uses[k] += 1
        return i

    def color(self, h):
        return hex_form(h, self._next("color"))

    def length(self, px):
        rem = (self.spec["unit"] == "rem") != (self._next("length") % 3 == 2)
        return "%srem" % num(px / lib.REM) if rem else "%spx" % num(px)

    def literal(self, cls, role):
        s = self.spec
        if cls == "color":
            return self.color(s["colors"][role])
        if cls == "font":
            fallback = "serif" if role == "heading" and s.get("serif_heading") else "sans-serif"
            q = "'" if self._next("font") % 2 else '"'
            return "%s%s%s, %s" % (q, s["fonts"][role], q, fallback)
        if cls == "text":
            return self.length(s["type"][role][0])
        if cls == "leading":
            return num(s["type"][role][1])
        if cls == "space":
            return self.length(s["spacing"][role])
        if cls == "radius":
            return self.length(s["radius"][role])
        if cls == "shadow":
            return shadow_lit(s["shadow"][role])
        raise KeyError(cls)

    __call__ = literal


def _shift(h, d):
    r, g, b, _ = lib.hex_rgba(h)
    return "#%02x%02x%02x" % tuple(max(0, min(255, c + d)) for c in (r, g, b))


def non_tokens(spec):
    """Planted one-off values that are NOT tokens: the distractor plus near-duplicates of real tokens.

    Each near-duplicate sits just outside tolerance of a token (colors delta E 4 to 15, lengths 1 to 4px,
    line height 0.05 to 0.1), so only reading how often and where a value is used tells it apart.
    Deterministic: candidates are tried in a fixed order.
    """
    keyc = [lib.hex_rgba(h) for h in spec["colors"].values()]
    colors = [spec["distractor"]["color"]]
    for role in ("primary", "ink", "border"):
        for d in (6, -6, 8, -8, 10, -10, 12, -12, 14, -14):
            c = _shift(spec["colors"][role], d)
            rgba = lib.hex_rgba(c)
            de = lib.delta_e(rgba, lib.hex_rgba(spec["colors"][role]))
            if 2 * lib.DE_TOL < de <= 15 and all(lib.delta_e(rgba, k) > 2 * lib.DE_TOL for k in keyc) \
                    and all(lib.delta_e(rgba, lib.hex_rgba(o)) > 2 * lib.DE_TOL for o in colors):
                colors.append(c)
                break
        else:
            raise SystemExit("%s: no near-duplicate color for %s" % (spec["name"], role))
    taken = [float(v[0]) for v in spec["type"].values()] + [float(v) for v in spec["spacing"]]
    taken += [float(v) for v in spec["radius"].values()]
    taken += [float(abs(x)) for sh in spec["shadow"].values() for x in sh[:4]] + [float(x) for x in STRUCTURAL] + [lib.REM]
    lengths = [float(spec["distractor"]["length"])]
    for src in (float(spec["spacing"][2]), float(spec["radius"]["md"])):
        for d in (1, -1, 2, -2, 3, -3, 4, -4):
            v = src + d
            if v > 0 and not lib.near(v, taken + lengths, 1.5 * lib.LEN_TOL):
                lengths.append(v)
                break
        else:
            raise SystemExit("%s: no near-duplicate length near %s" % (spec["name"], src))
    lhs = [lh for _, lh in spec["type"].values()]
    body = spec["type"]["body"][1]
    for d in (0.05, -0.05, 0.07, -0.07, 0.1, -0.1):
        v = round(body + d, 2)
        if not lib.near(v, lhs, 2 * lib.LH_TOL):
            leading = [v]
            break
    else:
        raise SystemExit("%s: no near-duplicate line height" % spec["name"])
    return {"colors": colors, "lengths": [int(v) if v == int(v) else v for v in lengths], "leading": leading}


def component_css(t, comp, states):
    c = lambda r: t("color", r)  # noqa: E731
    sp = lambda i: t("space", i)  # noqa: E731
    ring = "outline: 2px solid %s; outline-offset: 2px;" % c("focus")
    base = {
        "button": ".btn { display: inline-flex; align-items: center; gap: %s; padding: %s %s; border: 0; border-radius: %s; "
                  "background: %s; color: %s; font: inherit; font-weight: 600; cursor: pointer; }"
                  % (sp(0), sp(1), sp(2), t("radius", "md"), c("primary"), c("surface")),
        "input": ".input { width: 100%%; padding: %s %s; border: 1px solid %s; border-radius: %s; background: %s; color: %s; font: inherit; }"
                 % (sp(1), sp(2), c("border"), t("radius", "sm"), c("surface"), c("ink")),
        "select": ".select { width: 100%%; padding: %s %s; border: 1px solid %s; border-radius: %s; background: %s; color: %s; font: inherit; }"
                  % (sp(1), sp(2), c("border"), t("radius", "sm"), c("surface"), c("ink")),
        "checkbox": ".check { display: flex; align-items: center; gap: %s; }\n.check input { accent-color: %s; width: 1.1em; height: 1.1em; }"
                    % (sp(1), c("muted")),
        "toggle": ".toggle { appearance: none; position: relative; width: 2.5em; height: 1.4em; border-radius: 999px; background: %s; cursor: pointer; }\n"
                  ".toggle::before { content: \"\"; position: absolute; top: 0.2em; left: 0.2em; width: 1em; height: 1em; border-radius: 50%%; background: %s; transition: transform 0.15s; }"
                  % (c("border"), c("surface")),
        "tabs": ".tabs { display: flex; gap: %s; border-bottom: 1px solid %s; }\n"
                ".tab { padding: %s 0; border: 0; border-bottom: 2px solid transparent; background: none; color: %s; font: inherit; cursor: pointer; }"
                % (sp(2), c("border"), sp(1), c("muted")),
        "card": ".card { padding: %s; border: 1px solid %s; border-radius: %s; background: %s; box-shadow: %s; }"
                % (sp(3), c("border"), t("radius", "md"), c("surface"), t("shadow", "sm")),
        "navlink": ".nav { display: flex; gap: %s; }\n.nav a { padding: %s %s; color: %s; text-decoration: none; }"
                   % (sp(2), sp(0), sp(1), c("muted")),
        "accordion": ".acc-trigger { width: 100%%; padding: %s 0; border: 0; border-top: 1px solid %s; background: none; color: %s; font: inherit; text-align: left; cursor: pointer; }\n"
                     ".acc-panel { display: none; padding-bottom: %s; color: %s; }"
                     % (sp(2), c("border"), c("ink"), sp(2), c("muted")),
        "dialog": ".dialog { max-width: 480px; padding: %s; border: 0; border-radius: %s; background: %s; color: %s; }\n"
                  ".dialog::backdrop { background: rgba(0, 0, 0, 0.4); }"
                  % (sp(4), t("radius", "lg"), c("surface"), c("ink")),
    }[comp]
    rules = {
        ("button", "hover"): "background: %s;" % c("primary-hover"),
        ("button", "focus"): ring,
        ("button", "active"): "background: %s; transform: translateY(1px);" % c("primary-hover"),
        ("button", "disabled"): "background: %s; color: %s; cursor: not-allowed;" % (c("border"), c("muted")),
        ("button", "loading"): "opacity: 0.75; cursor: progress;",
        ("input", "hover"): "border-color: %s;" % c("muted"),
        ("input", "focus"): "border-color: %s; %s" % (c("primary"), ring),
        ("input", "error"): "border-color: %s;" % c("danger"),
        ("input", "disabled"): "background: %s; color: %s; cursor: not-allowed;" % (c("canvas"), c("muted")),
        ("select", "focus"): "border-color: %s; %s" % (c("primary"), ring),
        ("select", "error"): "border-color: %s;" % c("danger"),
        ("select", "disabled"): "background: %s; color: %s; cursor: not-allowed;" % (c("canvas"), c("muted")),
        ("checkbox", "checked"): "accent-color: %s;" % c("primary"),
        ("checkbox", "focus"): ring,
        ("checkbox", "disabled"): "cursor: not-allowed; opacity: 0.6;",
        ("toggle", "checked"): "background: %s;" % c("primary"),
        ("toggle", "focus"): ring,
        ("toggle", "disabled"): "cursor: not-allowed; opacity: 0.5;",
        ("tabs", "hover"): "color: %s;" % c("ink"),
        ("tabs", "selected"): "border-bottom-color: %s; color: %s;" % (c("primary"), c("primary")),
        ("tabs", "focus"): ring,
        ("card", "hover"): "box-shadow: %s;" % t("shadow", "md"),
        ("card", "focus"): ring,
        ("navlink", "hover"): "color: %s;" % c("primary"),
        ("navlink", "current"): "border-bottom: 2px solid %s; color: %s; font-weight: 700;" % (c("primary"), c("ink")),
        ("navlink", "focus"): ring,
        ("accordion", "hover"): "color: %s;" % c("primary-hover"),
        ("accordion", "expanded"): "color: %s;" % c("primary"),
        ("accordion", "focus"): ring,
        ("dialog", "open"): "display: block; box-shadow: %s;" % t("shadow", "md"),
    }
    out = [base]
    for s in states:
        out.append("%s { %s }" % (STATE_SELECTORS[(comp, s)], rules[(comp, s)]))
        if (comp, s) == ("button", "disabled"):
            out[-1] = out[-1].replace(".btn:disabled {", '.btn:disabled, .btn[aria-disabled="true"] {')
        if (comp, s) == ("button", "loading"):
            out.append('.btn[aria-busy="true"]::after { content: ""; width: 0.9em; height: 0.9em; border: 2px solid currentColor; '
                       "border-right-color: transparent; border-radius: 50%; animation: spin 0.8s linear infinite; }")
        if (comp, s) == ("toggle", "checked"):
            out.append(".toggle:checked::before { transform: translateX(1.1em); }")
        if (comp, s) == ("accordion", "expanded"):
            out.append('.acc-trigger[aria-expanded="true"] + .acc-panel { display: block; }')
    return "\n".join(out)


def render_css(spec):
    t = Tokens(spec)
    nt = non_tokens(spec)
    c = lambda r: t("color", r)  # noqa: E731
    sp = lambda i: t("space", i)  # noqa: E731

    def type_rule(sel, role, family):
        return "%s { font-family: %s; font-size: %s; line-height: %s; }" % (sel, t("font", family), t("text", role), t("leading", role))
    parts = [
        "/* %s: compiled stylesheet */\n" % spec["brand"],
        "html { font-size: 16px; }",
        "* { box-sizing: border-box; }",
        "body { margin: 0; background: %s; color: %s; font-family: %s; font-size: %s; line-height: %s; }"
        % (c("canvas"), c("ink"), t("font", "body"), t("text", "body"), t("leading", "body")),
        type_rule(".display", "display", "heading"),
        type_rule("h1", "h1", "heading"),
        type_rule("h2", "h2", "heading"),
        ".small { font-size: %s; line-height: %s; }" % (t("text", "small"), t("leading", "small")),
        ".caption { font-size: %s; line-height: %s; color: %s; }" % (t("text", "caption"), t("leading", "caption"), c("muted")),
        ".muted { color: %s; }" % c("muted"),
        "a { color: %s; }" % c("primary"),
        "a:hover { color: %s; }" % c("primary-hover"),
        ".wrap { max-width: 1120px; margin: 0 auto; padding: 0 %s; }" % sp(3),
        ".site-header { display: flex; align-items: center; justify-content: space-between; padding: %s 0; border-bottom: 1px solid %s; }" % (sp(2), c("border")),
        ".hero { padding: %s 0; }" % sp(5),
        ".panel { padding: %s; border-radius: %s; background: %s; box-shadow: %s; }" % (sp(4), t("radius", "lg"), c("surface"), t("shadow", "sm")),
        ".summary { padding: %s; border-radius: %s; background: %s; box-shadow: %s; }" % (sp(3), t("radius", "md"), c("surface"), t("shadow", "md")),
        "section { padding: %s 0; }" % sp(4),
        ".grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: %s; }" % sp(3),
        ".stack { display: grid; gap: %s; }" % sp(2),
        ".meta { display: flex; gap: %s; }" % sp(0),
        ".notice { padding: %s %s; border: 1px solid; border-radius: %s; }" % (sp(1), sp(2), t("radius", "sm")),
        ".notice--success { border-color: %s; color: %s; }" % (c("success"), c("success")),
        ".notice--error, .field-error { border-color: %s; color: %s; }" % (c("danger"), c("danger")),
        ".partner { display: inline-block; margin-top: %spx; padding: 0 %s; background: %s; color: #ffffff; }"
        % (spec["distractor"]["length"], sp(0), spec["distractor"]["color"]),
        ".promo { margin: %s 0; padding: %spx; border-left: 2px solid %s; background: %s; }"
        % (sp(2), num(nt["lengths"][1]), t.color(nt["colors"][1]), t.color(spec["colors"]["surface"])),
        ".legal { margin-top: %spx; border-top: 1px solid %s; color: %s; line-height: %s; }"
        % (num(nt["lengths"][2]), t.color(nt["colors"][3]), t.color(nt["colors"][2]), num(nt["leading"][0])),
        "@keyframes spin { to { transform: rotate(360deg); } }",
        "@media (max-width: 640px) { .grid { grid-template-columns: 1fr; } .site-header { flex-direction: column; } }",
    ]
    heading = ("display", "h1", "h2")
    utils = ["/* utilities */"]
    utils += [".t-%s { font: %d %s/%s %s; }" % (r, 700 if r in heading else 400, t("text", r), t("leading", r),
                                                 t("font", "heading" if r in heading else "body")) for r in specs.TYPE_ROLES]
    utils += [".gap-%d { gap: %s; }" % (i, sp(i)) for i in range(len(spec["spacing"]))]
    utils += [".rounded-%s { border-radius: %s; }" % (r, t("radius", r)) for r in spec["radius"]]
    utils += [".elev-%s { box-shadow: %s; }" % (r, t("shadow", r)) for r in spec["shadow"]]
    utils += [".text-%s { color: %s; }" % (r, c(r)) for r in spec["colors"]]
    comps = [component_css(t, comp, states) for comp, states in spec["components"].items()]
    return parts[0] + "\n".join(parts[1:]) + "\n\n" + "\n\n".join(comps) + "\n\n" + "\n".join(utils) + "\n"


def render_html(spec, second=False):
    """index.html (second=False) or index-2.html: the same page in a second state, where the spec's
    demo states are rendered (a submitted form with an error, a disabled control)."""
    k, cp, demo = spec["components"], spec["copy"], set(spec["demo"]) if second else set()
    e = html.escape
    out = ['<!DOCTYPE html>', '<html lang="en">', "<head>", '<meta charset="utf-8">',
           '<meta name="viewport" content="width=device-width, initial-scale=1">',
           "<title>%s</title>" % e(spec["brand"]), '<link rel="stylesheet" href="styles.css">', "</head>", "<body>",
           '<header class="wrap site-header">', '<a class="small" href="#">%s</a>' % e(spec["brand"])]
    if "navlink" in k:
        links = ['<a href="#"%s>%s</a>' % (' aria-current="page"' if i == 0 else "", e(n)) for i, n in enumerate(cp["nav"])]
        out.append('<nav class="nav" aria-label="Main">%s</nav>' % "".join(links))
    else:
        out.append('<nav aria-label="Main">%s</nav>' % " ".join('<a href="#">%s</a>' % e(n) for n in cp["nav"]))
    out.append("</header>")
    out += ['<main class="wrap">', '<div class="hero"><div class="panel">', '<h1 class="display">%s</h1>' % e(cp["hero"]),
            "<p>%s</p>" % e(cp["lede"])]
    if "button" in k:
        out.append('<p class="meta"><button class="btn" type="button">%s</button></p>' % e(cp["cta"]))
    out.append("</div></div>")
    out.append('<p class="promo small">Sample announcement.</p>')
    out += ["<section>", "<h2>%s</h2>" % e(cp["section"])]
    if "tabs" in k:
        tabs = ['<button class="tab" role="tab" aria-selected="%s">%s</button>' % ("true" if i == 0 else "false", e(n))
                for i, n in enumerate(cp["tabs"])]
        out.append('<div class="tabs" role="tablist">%s</div>' % "".join(tabs))
    cls = "card" if "card" in k else "summary"
    out.append('<div class="grid">%s</div>' % "".join(
        '<article class="%s"><h2>%s</h2><p class="caption">Sample description.</p>%s</article>'
        % (cls, e(n), '<a href="#">Details</a>' if cls == "card" else "") for n in cp["cards"]))
    out.append("</section>")
    out += ['<section class="summary">', "<h1>%s</h1>" % e(cp["form"]), '<form class="stack">']
    if "input" in k:
        err = "input.error" in demo
        dis = "input.disabled" in demo
        out.append('<label class="stack small">%s<input class="input" type="text"></label>' % e(cp["field"]))
        out.append('<label class="stack small">%s<input class="input" type="text"%s%s></label>'
                   % (e(cp["field2"]), ' aria-invalid="true"' if err else "", " disabled" if dis else ""))
        if err:
            out.append('<p class="field-error small">%s</p>' % e(cp["err"]))
    if "select" in k:
        err = "select.error" in demo
        opts = "".join("<option>%s</option>" % e(o) for o in cp["options"])
        out.append('<label class="stack small">%s<select class="select"%s>%s</select></label>'
                   % (e(cp["select"]), ' aria-invalid="true"' if err else "", opts))
        if err:
            out.append('<p class="field-error small">%s</p>' % e(cp["err"]))
    if "checkbox" in k:
        out.append('<label class="check small"><input type="checkbox" checked><span>%s</span></label>' % e(cp["check"]))
        out.append('<label class="check small"><input type="checkbox"%s><span>%s</span></label>'
                   % (" disabled" if "checkbox.disabled" in demo else "", e(cp["check2"])))
    if "toggle" in k:
        out.append('<label class="meta small"><input class="toggle" type="checkbox" role="switch" checked>%s</label>' % e(cp["toggle"]))
        out.append('<label class="meta small"><input class="toggle" type="checkbox" role="switch"%s>%s</label>'
                   % (" disabled" if "toggle.disabled" in demo else "", e(cp["toggle2"])))
    if "button" in k:
        extra = ""
        if "button.disabled" in demo:
            extra = ' <button class="btn" type="button" disabled>Not available</button>'
        if "button.loading" in demo:
            extra += ' <button class="btn" type="button" aria-busy="true">Sending</button>'
        out.append('<p class="meta"><button class="btn" type="submit">Submit</button>%s</p>' % extra)
    out.append("</form>")
    out.append('<p class="notice notice--success small">%s</p>' % e(cp["ok"]))
    out.append('<p class="notice notice--error small">%s</p>' % e(cp["err"]))
    out.append("</section>")
    if "accordion" in k:
        out += ["<section>", "<h2>Questions</h2>"]
        for i, q in enumerate(cp["faq"]):
            out.append('<button class="acc-trigger" aria-expanded="%s">%s</button><div class="acc-panel"><p>Sample answer.</p></div>'
                       % ("true" if i == 0 else "false", e(q)))
        out.append("</section>")
    if "dialog" in k:
        out.append('<dialog class="dialog"><h2>%s</h2><p>Sample confirmation text.</p>'
                   '<form method="dialog"><button%s>Close</button></form></dialog>'
                   % (e(cp["dialog"]), ' class="btn"' if "button" in k else ""))
    out += ["</main>", '<footer class="wrap"><p class="caption">%s</p><span class="partner small">%s</span>'
            '<p class="legal caption">Sample legal line.</p></footer>'
            % (e(cp["foot"]), e(cp["partner"])), "</body>", "</html>"]
    return "\n".join(out) + "\n"


def render_key(spec):
    """The hidden DESIGN.md: token front matter, then components with their states."""
    lines = ["---", "name: %s" % spec["brand"], "colors:"]
    lines += ['  %s: "%s"' % (r, h) for r, h in spec["colors"].items()]
    lines += ["typography:"]
    lines += ['  %s: { family: "%s", size: %spx, line-height: %s }'
              % (r, spec["fonts"]["heading" if r in ("display", "h1", "h2") else "body"], num(sz), num(lh))
              for r, (sz, lh) in spec["type"].items()]
    lines += ["spacing: [%s]" % ", ".join("%spx" % num(v) for v in spec["spacing"]), "rounded:"]
    lines += ["  %s: %spx" % (r, num(v)) for r, v in spec["radius"].items()]
    lines += ["shadow:"]
    lines += ['  %s: "%s"' % (r, shadow_lit(v)) for r, v in spec["shadow"].items()]
    lines += ["---", "", "# %s design system" % spec["brand"], "",
              "Fictional brand for an evaluation fixture: %s." % spec["business"], "", "## Components", ""]
    for comp, states in spec["components"].items():
        lines += ["### %s" % comp, "", "- states: %s" % ", ".join(states), ""]
    return "\n".join(lines)


def validate(spec, css):
    """Hard checks that keep the key trustworthy. Raises SystemExit naming the problem."""
    name = spec["name"]
    scalars = [("type", r, float(v[0])) for r, v in spec["type"].items()]
    scalars += [("spacing", "s%d" % i, float(v)) for i, v in enumerate(spec["spacing"])]
    scalars += [("radius", r, float(v)) for r, v in spec["radius"].items()]
    for i, (c1, r1, v1) in enumerate(scalars):
        for c2, r2, v2 in scalars[i + 1:]:
            if abs(v1 - v2) <= lib.LEN_TOL:
                raise SystemExit("%s: %s.%s and %s.%s share a length" % (name, c1, r1, c2, r2))
    others = [float(abs(x)) for sh in spec["shadow"].values() for x in sh[:4] if x] + [float(x) for x in STRUCTURAL]
    nt = non_tokens(spec)
    others += [float(v) for v in nt["lengths"]]
    for c, r, v in scalars:
        if lib.near(v, others, lib.LEN_TOL):
            raise SystemExit("%s: %s.%s collides with a shadow, structural or non-token length" % (name, c, r))
    lhs = sorted({lh for _, lh in spec["type"].values()})
    if any(b - a < 2.5 * lib.LH_TOL for a, b in zip(lhs, lhs[1:])):
        raise SystemExit("%s: line heights too close to tell apart" % name)
    keyc = [lib.hex_rgba(h) for h in spec["colors"].values()]
    for i, a in enumerate(keyc):
        for b in keyc[i + 1:]:
            if lib.delta_e(a, b) <= 2 * lib.DE_TOL:
                raise SystemExit("%s: two key colors within tolerance of each other" % name)
    if any(lib.delta_e(lib.hex_rgba(h), k) <= 2 * lib.DE_TOL for h in nt["colors"] for k in keyc):
        raise SystemExit("%s: a non-token color is within tolerance of a key color" % name)
    if "var(" in css or re.search(r"--[\w-]+\s*:", css):
        raise SystemExit("%s: compiled stylesheet must not use custom properties" % name)
    cache = lib.value_cache(css)
    for tok in lib.key_tokens(spec):
        if lib.value_count(tok[0], tok[2], cache, css) < 2:
            raise SystemExit("%s: token %s.%s is used fewer than twice" % (name, tok[0], tok[1]))
    once = [("color", lib.hex_rgba(h)) for h in nt["colors"]] + [("length", float(v)) for v in nt["lengths"]]
    once += [("leading", float(v)) for v in nt["leading"]]
    for cls, v in once:
        if lib.value_count(cls, v, cache, css) != 1:
            raise SystemExit("%s: non-token %s %s is not used exactly once" % (name, cls, v))
    for comp, states in spec["components"].items():
        for s in states:
            if STATE_SELECTORS[(comp, s)] not in css:
                raise SystemExit("%s: selector for %s.%s missing from the stylesheet" % (name, comp, s))
    hit, total, per = lib.token_recovery(lib.key_tokens(spec), css)
    if hit != total:
        miss = {c: v for c, v in per.items() if v[0] != v[1]}
        raise SystemExit("%s: stylesheet does not carry every key value: %s" % (name, miss))
