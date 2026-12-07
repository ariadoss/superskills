"""Shared helpers for the tev kit: catalog, router prompt, blinding guard, routing outcomes, gates."""
import hashlib
import importlib.util
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "tev-2026-12-07"
REPS = (1, 2, 3)
MAX_DESC = 1024
FULL_SCALE_HELDOUT = 48
GATE_POOLED_MARGIN = 6      # "pass >= 6 more" at 48 pooled held-out queries
PER_SKILL_MAX_LOSS = 1      # "no skill loses more than 1 query against the current description"
PASS_RUNS = 2               # a query passes when at least this many of its 3 runs are correct


def _load_ra_rb_lib():
    spec = importlib.util.spec_from_file_location("ra_rb_lib", os.path.join(HERE, "..", "ra-rb", "lib.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


_RB = _load_ra_rb_lib()
wilson, newcombe = _RB.wilson, _RB.newcombe   # one implementation of the intervals, shared with R-A/R-B


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def norm(s):
    return " ".join(s.lower().split())


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def load_catalog():
    return json.loads(read("catalog", "catalog.json"))["skills"]


def catalog_text(catalog, target, description):
    """Sorted `- name: description` lines with the target's description swapped for the arm's version."""
    lines = []
    for name in sorted(catalog):
        d = description if name == target else catalog[name]["description"]
        lines.append("- %s: %s" % (name, " ".join(d.split())))
    return "\n".join(lines)


def siblings_text(catalog, target):
    return "\n".join("- %s: %s" % (n, " ".join(catalog[n]["description"].split())) for n in sorted(catalog) if n != target)


def router_prompt(catalog, target, description, query, out_file):
    return (read("templates", "router.md")
            .replace("{{CATALOG}}", catalog_text(catalog, target, description))
            .replace("{{QUERY}}", query)
            .replace("{{OUT}}", out_file))


def assert_blinded(prompt, forbidden_texts):
    """Raise if any forbidden text (held-out query) appears in the prompt after normalisation."""
    p = norm(prompt)
    for t in forbidden_texts:
        if norm(t) in p:
            raise SystemExit("blinding violated: a held-out query appears in an improver prompt: %r" % t[:60])


def verbatim_hits(description, queries):
    """Local ids of queries whose whole normalised text occurs inside the description."""
    d = norm(description)
    return sorted(i for i, text in queries.items() if norm(text) in d)


def ngram_hits(description, queries, n=8):
    """Diagnostic only: ids of queries sharing a run of n consecutive words with the description."""
    d = norm(description).split()
    grams = {" ".join(d[i:i + n]) for i in range(len(d) - n + 1)}
    out = []
    for i, text in queries.items():
        w = norm(text).split()
        if any(" ".join(w[j:j + n]) in grams for j in range(len(w) - n + 1)):
            out.append(i)
    return sorted(out)


def clean_description(s):
    return " ".join(s.split())


def valid_description(s):
    return isinstance(s, str) and 0 < len(clean_description(s)) <= MAX_DESC


# ---- routing outcomes ---------------------------------------------------------------------------

def parse_router(path, names, target):
    """'fire', 'quiet' or 'invalid' for one router output file.

    The file must hold one JSON object {"skill": X} and nothing else, with X exactly a catalog name or
    'none'. A missing, empty, unparseable or off-schema file is invalid and scores wrong for every label.
    """
    try:
        with open(path, encoding="utf-8") as f:
            obj = json.loads(f.read())
    except (OSError, ValueError):
        return "invalid"
    if not isinstance(obj, dict) or set(obj) != {"skill"} or not isinstance(obj["skill"], str):
        return "invalid"
    s = obj["skill"]
    if s != "none" and s not in names:
        return "invalid"
    return "fire" if s == target else "quiet"


def run_correct(outcome, label):
    return outcome == ("fire" if label == "pos" else "quiet")


def query_pass(outcomes, label):
    """True when at least PASS_RUNS of the runs are correct; an absent run counts as wrong."""
    return sum(run_correct(o, label) for o in outcomes) >= PASS_RUNS


def false_fires(outcomes):
    """A negative false-fires when the target fires in at least PASS_RUNS runs."""
    return sum(o == "fire" for o in outcomes) >= PASS_RUNS


def arm_summary(rows):
    """rows: {local_id: (label, [outcomes])} -> counts used by the gates."""
    passed = sum(query_pass(o, lab) for lab, o in rows.values())
    neg = [(lab, o) for lab, o in rows.values() if lab == "neg"]
    return {"n": len(rows), "passed": passed,
            "neg_false_fire": sum(false_fires(o) for _, o in neg),
            "runs_correct": sum(run_correct(x, lab) for lab, o in rows.values() for x in o),
            "runs": sum(len(o) for _, o in rows.values())}


# ---- gates --------------------------------------------------------------------------------------

GATE_E1 = ("**Gate:** across 48 pooled held-out queries, /trigger-eval descriptions pass ≥ 6 more than "
           "/skillify-guided ones; no skill loses more than 1 query against the current description; negatives "
           "false-fire no more than now; zero verbatim query strings in the new descriptions; a skill already at "
           "ceiling must not drop.")
GATE_E3 = ("**Gate:** good-help CLI beats empty-help CLI by ≥ 3/12 and agent feedback names the empty help in "
           "≥ 2/3 runs.")


def gate_e1(skills):
    """Evaluate the E.1 gate.

    skills: {skill: {"current": rows, "sk": rows, "te": rows, "te_verbatim": [ids], "sk_verbatim": [ids]}}
    with rows as in arm_summary. The pooled margin scales with the pooled held-out count (6 at 48, 2 at 16);
    every per-skill threshold is used unscaled.
    """
    n_pooled = sum(len(s["te"]) for s in skills.values())
    margin = GATE_POOLED_MARGIN * n_pooled / FULL_SCALE_HELDOUT
    summ = {k: {a: arm_summary(s[a]) for a in ("current", "sk", "te")} for k, s in skills.items()}
    te_total = sum(v["te"]["passed"] for v in summ.values())
    sk_total = sum(v["sk"]["passed"] for v in summ.values())
    cur_ff = sum(v["current"]["neg_false_fire"] for v in summ.values())
    te_ff = sum(v["te"]["neg_false_fire"] for v in summ.values())
    per_skill, ceiling = {}, {}
    for k, v in summ.items():
        per_skill[k] = v["te"]["passed"] >= v["current"]["passed"] - PER_SKILL_MAX_LOSS
        at_ceiling = v["current"]["passed"] == v["current"]["n"]
        ceiling[k] = (not at_ceiling) or v["te"]["passed"] == v["te"]["n"]
    checks = {
        "pooled_margin_over_skillify": te_total - sk_total >= margin,
        "no_skill_loses_more_than_1": all(per_skill.values()),
        "negatives_false_fire_no_more_than_now": te_ff <= cur_ff,
        "zero_verbatim_query_strings": all(not s["te_verbatim"] for s in skills.values()),
        "ceiling_skill_does_not_drop": all(ceiling.values()),
    }
    return {"verdict": "pass" if all(checks.values()) else "fail", "checks": checks,
            "pooled_heldout": n_pooled, "pooled_margin_required": margin,
            "te_passed": te_total, "sk_passed": sk_total, "te_minus_sk": te_total - sk_total,
            "negative_false_fires": {"current": cur_ff, "te": te_ff},
            "per_skill": per_skill, "ceiling": ceiling, "summary": summ,
            "sk_verbatim": {k: s["sk_verbatim"] for k, s in skills.items()}}


def pilot_stop_after_baseline(current_by_skill):
    """Ceiling stop: every pilot skill's current description already passes all its held-out queries."""
    at = {k: arm_summary(r)["passed"] == len(r) for k, r in current_by_skill.items()}
    return {"stop": all(at.values()), "reason": "ceiling (no headroom in these cases, not no effect)" if all(at.values()) else None,
            "at_ceiling": at}


def pilot_stop_after_arms(skills):
    """No-gap stop: the trigger-eval arm does not pass even one more held-out query than the skillify arm."""
    te = sum(arm_summary(s["te"])["passed"] for s in skills.values())
    sk = sum(arm_summary(s["sk"])["passed"] for s in skills.values())
    return {"stop": te - sk < 1, "reason": "no gap (te - sk < 1 pooled held-out query)" if te - sk < 1 else None,
            "te_minus_sk": te - sk}


# ---- tool-eval (E.3) ----------------------------------------------------------------------------

CLI_GATE_MARGIN = 3        # tasks, on the 12-task scale, in mean tasks correct per run
CLI_FEEDBACK_RUNS = 2      # of the 3 empty-help runs

_HELP = re.compile(r"(--help|\bhelp\b|\busage\b|\bdocumentation\b)", re.I)
_EMPTY = re.compile(r"(\bempty\b|\bblank\b|\bnothing\b|\bno output\b|\bno text\b|\bno help\b|\bsilent\b|\bmissing\b|"
                    r"\babsent\b|\bno usage\b|\bwithout help\b|\bdidn'?t (print|show|output)\b|"
                    r"\bdoes(n'?t| not) (print|show|output|work|provide|give)\b|\bprints? no\b|\breturns? no\b|"
                    r"\bno (documentation|discoverability)\b)", re.I)


def feedback_names_empty_help(text):
    """True when one sentence both mentions help/usage and says it is empty, missing or silent."""
    if not isinstance(text, str):
        return False
    for sent in re.split(r"(?<=[.!?])\s+|\n+", text):
        if _HELP.search(sent) and _EMPTY.search(sent):
            return True
    return False


def cli_gate(good_correct, empty_correct, empty_feedback_flags, n_tasks=12):
    """good_correct / empty_correct: tasks correct per run (3 runs each). Margin is on the 12-task scale."""
    mg = sum(good_correct) / len(good_correct)
    me = sum(empty_correct) / len(empty_correct)
    named = sum(bool(f) for f in empty_feedback_flags)
    checks = {"good_beats_empty_by_3_of_12": mg - me >= CLI_GATE_MARGIN,
              "feedback_names_empty_help_in_2_of_3": named >= CLI_FEEDBACK_RUNS}
    return {"verdict": "pass" if all(checks.values()) else "fail", "checks": checks,
            "mean_good": mg, "mean_empty": me, "diff": mg - me, "feedback_named": named,
            "headroom_stop": me > n_tasks - CLI_GATE_MARGIN}


# ---- paths, runmap, run creation ----------------------------------------------------------------

class Paths:
    """Where one build or stage reads and writes. Defaults are the in-repo locations."""

    def __init__(self, a):
        self.work = a.work_dir
        self.prompts = a.prompts_dir
        self.out = a.out_dir
        self.key = a.key_dir
        self.stages = os.path.join(self.work, "stages")


def add_path_args(ap):
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "tev-KEY"))


def load_json(path, default=None):
    if not os.path.exists(path):
        return default
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.write("\n")


def load_queries(paths):
    """{skill: {local_id: row dict}} from the key dir."""
    return load_json(os.path.join(paths.key, "queries.json"))


def run_id(*parts):
    return "r" + sha(SALT, "run", *parts)[:10]


def write_run(paths, runmap, rid, meta, prompt_text, rows, manifest_rel_base=REPO):
    """Write one prompt, register the run in runmap (in memory) and append a manifest row."""
    os.makedirs(paths.prompts, exist_ok=True)
    pf = os.path.join(paths.prompts, rid + ".md")
    with open(pf, "w", encoding="utf-8") as f:
        f.write(prompt_text)
    runmap[rid] = meta
    rows.append({"id": rid, "prompt_file": os.path.relpath(pf, manifest_rel_base),
                 "out_file": os.path.relpath(out_path(paths, rid), manifest_rel_base)})


def out_path(paths, rid):
    return os.path.join(paths.out, rid + ".json")


def write_manifest(path, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        for r in sorted(rows, key=lambda r: r["id"]):
            f.write(json.dumps(r, sort_keys=True) + "\n")


def add_router_runs(paths, runmap, rows, stage, arm, skill, cand, description, items, catalog):
    """One router run per (query, rep). items: [(local_id, text)]. Returns the new run ids."""
    ids = []
    for local_id, text in items:
        for rep in REPS:
            rid = run_id(stage, arm, skill, cand, local_id, str(rep))
            prompt = router_prompt(catalog, skill, description, text, out_path(paths, rid))
            write_run(paths, runmap, rid, {"stage": stage, "arm": arm, "skill": skill, "cand": cand,
                                           "query": local_id, "rep": rep, "kind": "route"}, prompt, rows)
            ids.append(rid)
    return ids


def collect(paths, runmap, catalog, stage=None):
    """{(skill, arm, cand): {local_id: [outcome by rep]}} parsed from out files for routing runs."""
    names = set(catalog)
    res = {}
    for rid, m in sorted(runmap.items()):
        if m.get("kind") != "route" or (stage and m["stage"] != stage):
            continue
        o = parse_router(out_path(paths, rid), names, m["skill"])
        res.setdefault((m["skill"], m["arm"], m["cand"]), {}).setdefault(m["query"], {})[m["rep"]] = o
    return {k: {q: [reps.get(r, "invalid") for r in REPS] for q, reps in v.items()} for k, v in res.items()}


def rows_for(results, queries, skill, arm, cand, split):
    """{local_id: (label, outcomes)} for one arm/candidate on one split; absent query -> three invalid runs."""
    got = results.get((skill, arm, cand), {})
    return {i: (q["label"], got.get(i, ["invalid"] * len(REPS)))
            for i, q in sorted(queries[skill].items()) if q["split"] == split}


def load_json_safe(path):
    """Parsed JSON, or None when the file is missing or unparseable."""
    try:
        with open(path, encoding="utf-8") as f:
            return json.loads(f.read())
    except (OSError, ValueError):
        return None
