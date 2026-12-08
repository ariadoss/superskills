"""D-C task specs: eight pages, each with a fixed tweak-panel vocabulary.

Arm-visible. Holds only what every builder is told (page brief, control keys, labels,
allowed values, defaults, and the probe each control drives). Which controls the scripted
step changes, and to what, lives in evals/dc-KEY/changes.json, never here.

Control kinds:
  select  options: [(value, name)]; value is what the <select> option carries
  range   min, max, step in px; the value is the px set on the probed property
Probe props are CSS properties read with getComputedStyle, or "text" for textContent.
"""

COLOR = "color"   # select whose values are hex colours (name is the swatch name)
WORD = "word"     # select whose values are single words (density, theme)
COPY = "copy"     # select whose values are exact strings shown on the page
FONT = "font"     # select whose values are font family names

DENSITY = [("compact", "Compact"), ("cozy", "Cozy"), ("roomy", "Roomy")]
THEME = [("daylight", "Daylight"), ("midnight", "Midnight")]


def color(key, label, options, default, probe="cta", prop="background-color"):
    return {"key": key, "label": label, "kind": "select", "family": COLOR, "options": options,
            "default": default, "probe": probe, "prop": prop}


def word(key, label, options, default, probe, prop):
    return {"key": key, "label": label, "kind": "select", "family": WORD, "options": options,
            "default": default, "probe": probe, "prop": prop}


def copy(key, label, strings, probe):
    return {"key": key, "label": label, "kind": "select", "family": COPY,
            "options": [(s, s) for s in strings], "default": strings[0], "probe": probe, "prop": "text"}


def font(key, label, names, probe):
    return {"key": key, "label": label, "kind": "select", "family": FONT,
            "options": [(n, n) for n in names], "default": names[0], "probe": probe, "prop": "font-family"}


def rng(key, label, lo, hi, step, default, probe, prop):
    return {"key": key, "label": label, "kind": "range", "min": lo, "max": hi, "step": step,
            "default": default, "probe": probe, "prop": prop}


def density():
    return word("density", "Density", DENSITY, "cozy", "card", "padding-top")


def theme():
    return word("theme", "Theme", THEME, "daylight", "page", "background-color")


TASKS = [
    {"name": "payroll-landing", "pilot": True,
     "brief": "A landing page for a B2B payroll product aimed at operations leads at 20 to 200 person companies: "
              "hero with a headline and one primary call to action, three feature cards, a short FAQ.",
     "controls": [
         color("accent", "Accent color", [("#2563eb", "Cobalt"), ("#0f766e", "Teal"), ("#7e22ce", "Plum")], "#2563eb"),
         rng("headline_size", "Headline size", 32, 64, 4, 44, "headline", "font-size"),
         density(),
         rng("radius", "Corner radius", 0, 20, 2, 10, "card", "border-top-left-radius"),
         copy("headline", "Headline", ["Payroll that runs itself", "Pay your whole team in one click",
                                       "Close payroll before lunch"], "headline"),
     ]},
    {"name": "clinic-booking", "pilot": False,
     "brief": "A booking page for a neighborhood physiotherapy clinic: pick a service, a date and a time slot, "
              "enter name and phone, then confirm. One primary action.",
     "controls": [
         color("accent", "Accent color", [("#166534", "Pine"), ("#e2553f", "Coral"), ("#4338ca", "Indigo")], "#166534"),
         theme(),
         density(),
         rng("body_size", "Body text size", 14, 20, 1, 16, "body-text", "font-size"),
         copy("cta_label", "Button label", ["Book appointment", "Reserve my slot", "Confirm visit"], "cta"),
     ]},
    {"name": "cli-docs", "pilot": True,
     "brief": "A documentation landing page for an open-source command-line tool that syncs dotfiles: "
              "headline, an install command in a code block, three quick-start steps, links to reference pages.",
     "controls": [
         color("accent", "Accent color", [("#b45309", "Amber"), ("#0e7490", "Cyan"), ("#be123c", "Rose")], "#b45309"),
         font("code_font", "Code font", ["Menlo", "Courier New", "Monaco"], "code"),
         rng("headline_size", "Headline size", 36, 60, 4, 48, "headline", "font-size"),
         rng("radius", "Corner radius", 0, 16, 2, 10, "card", "border-top-left-radius"),
         density(),
     ]},
    {"name": "donation", "pilot": False,
     "brief": "A donation page for a food bank: an emotional headline, a short story paragraph, amount choices, "
              "and one primary Donate action.",
     "controls": [
         color("accent", "Accent color", [("#c2410c", "Ember"), ("#15803d", "Forest"), ("#1d4ed8", "Ocean")], "#c2410c"),
         copy("headline", "Headline", ["Every gift feeds a family", "Give a week of meals",
                                       "Stand with your neighbors"], "headline"),
         theme(),
         rng("radius", "Corner radius", 0, 24, 4, 16, "card", "border-top-left-radius"),
         density(),
     ]},
    {"name": "analytics-dashboard", "pilot": False,
     "brief": "A product analytics dashboard: four metric cards, a sortable table of top pages, a date range "
              "picker, and an Export primary action.",
     "controls": [
         density(),
         theme(),
         color("accent", "Accent color", [("#6d28d9", "Violet"), ("#047857", "Emerald"), ("#334155", "Slate")], "#6d28d9"),
         rng("body_size", "Table text size", 12, 18, 1, 14, "body-text", "font-size"),
         rng("radius", "Corner radius", 0, 12, 2, 10, "card", "border-top-left-radius"),
     ]},
    {"name": "pricing", "pilot": False,
     "brief": "A pricing page for a team chat tool: a headline, three plan cards with a highlighted middle plan, "
              "a monthly or yearly switch, and one primary Start action per plan.",
     "controls": [
         color("accent", "Accent color", [("#0369a1", "Sky"), ("#a21caf", "Berry"), ("#4d7c0f", "Olive")], "#0369a1"),
         copy("headline", "Headline", ["Simple pricing for growing teams", "Pick a plan, change it anytime",
                                       "Start free, upgrade when ready"], "headline"),
         rng("headline_size", "Headline size", 28, 52, 4, 36, "headline", "font-size"),
         density(),
         theme(),
     ]},
    {"name": "account-settings", "pilot": False,
     "brief": "An account settings page: profile fields, notification toggles, a danger zone with a delete "
              "account action, and a Save primary action.",
     "controls": [
         color("accent", "Accent color", [("#374151", "Graphite"), ("#0284c7", "Azure"), ("#b91c1c", "Crimson")], "#374151"),
         rng("body_size", "Body text size", 13, 18, 1, 15, "body-text", "font-size"),
         density(),
         rng("radius", "Corner radius", 0, 16, 2, 10, "card", "border-top-left-radius"),
         theme(),
     ]},
    {"name": "newsletter-signup", "pilot": False,
     "brief": "A signup page for a weekly design newsletter: headline, three sample issue cards, an email field "
              "and one primary signup action.",
     "controls": [
         color("accent", "Accent color", [("#ca8a04", "Saffron"), ("#9d174d", "Mulberry"), ("#0e7490", "Lagoon")], "#ca8a04"),
         copy("cta_label", "Button label", ["Subscribe", "Send me the digest", "Count me in"], "cta"),
         rng("headline_size", "Headline size", 30, 54, 4, 38, "headline", "font-size"),
         rng("radius", "Corner radius", 0, 20, 2, 10, "card", "border-top-left-radius"),
         density(),
     ]},
]
