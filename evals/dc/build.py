#!/usr/bin/env python3
"""Build the D-C kit: hidden key, run map, builder prompts, manifest.

Deterministic, stdlib only. Reads only committed files: specs.py, arms/ (pinned snapshot of
design-prototype at git HEAD, never the live skill), wording/ (the candidate step 5) and the
hand-written change key (--changes, outside this folder). Writes keys.json and runmap.json to
--key-dir, which must live outside this folder.

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D] [--changes F]
"""
import argparse
import hashlib
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402
import specs  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
KEY_DIR = os.path.join(REPO, "evals", "dc-KEY")
SALT = "dc-2026-12-07"
ARMS = ("current", "candidate")  # current runs first (pilot, baseline); candidate only if no ceiling stop
STEP5 = "5. **Tweaks (only if asked or useful):**"
RULE = ("Do not read any file outside the run folder named above apart from the skill text in this prompt. "
        "Do not read anything else under evals/. Do not use the network. Do not use the Skill tool.")


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def arm_text(arm):
    base = read("arms", "design-prototype.current.md")
    if arm == "current":
        return base
    if arm == "candidate":
        lines = base.split("\n")
        idx = [i for i, l in enumerate(lines) if l.startswith(STEP5)]
        if len(idx) != 1:
            raise SystemExit("pinned skill has no single step 5 line")
        lines[idx[0]] = read("wording", "step5-playground.md").rstrip("\n")
        return "\n".join(lines)
    raise KeyError(arm)


def control_row(c):
    if c["kind"] == "range":
        kind = "range (px)"
        values = "%g to %g, step %g" % (c["min"], c["max"], c["step"])
        default = "%g" % c["default"]
    else:
        kind = "select"
        values = "; ".join(v if v == n else "%s (%s)" % (v, n) for v, n in c["options"])
        default = c["default"]
    drives = "text content" if c["prop"] == "text" else "`%s`" % c["prop"]
    return "| `%s` | %s | %s | %s | %s | %s of `data-probe=\"%s\"` |" % (
        c["key"], c["label"], kind, values, default, drives, c["probe"])


def builder_prompt(arm, task, run_dir, out_file):
    page = os.path.join(run_dir, "page.html")
    rows = "\n".join(control_row(c) for c in task["controls"])
    probes = sorted({c["probe"] for c in task["controls"]})
    return (
        "You are building a prototype with the skill below loaded. Follow it where it applies.\n\n"
        "<skill>\n" + arm_text(arm) + "\n</skill>\n\n"
        "Where the skill names another skill (for example /design-states), do that step yourself from its "
        "description; do not load it.\n\n"
        "## Request\n\n"
        "Build a clickable HTML prototype of this page: " + task["brief"] + " I want a tweak panel on the page so "
        "I can try variations live, then pass the settings I land on to the developer who owns the real page.\n\n"
        "## Panel controls (use exactly these five)\n\n"
        "| key | label | control | values | default | drives |\n|---|---|---|---|---|---|\n" + rows + "\n\n"
        "- A `select` control is a native `<select data-tweak=\"KEY\">` whose option values are exactly the values "
        "listed (the option text may be the name in brackets).\n"
        "- A `range` control is a native `<input type=\"range\" data-tweak=\"KEY\">` with the listed min, max and "
        "step; its value is a px amount set on the driven property.\n"
        "- Each control drives the listed property of the element carrying its `data-probe` name. Give each of "
        "these probe names to exactly one element: " + ", ".join("`%s`" % p for p in probes) + ". A text control "
        "makes that element's whole text content the chosen string.\n"
        "- Every control applies on its `input` or `change` event. With nothing saved, the page loads with every "
        "control at its default.\n"
        "- Any text the panel produces for the hand-off to the developer lives in the element with "
        "`id=\"tweak-instruction\"` (a `<textarea>`, `<input>` or any element; its value or text is read) and is "
        "kept current after every change.\n\n"
        "## Checking\n\n"
        "The page is checked in headless Chrome with a fresh profile and the network blocked, so make it one "
        "self-contained HTML file with no external fonts, scripts or images. You may open it in a headless browser "
        "yourself.\n\n"
        "## Output\n\n"
        "Write the page to " + page + ". Then write " + out_file + " containing one JSON object and nothing else:\n"
        '{"skill_applied": true, "evidence": "one sentence on which steps of the skill you ran", '
        '"page": "' + page + '", "panel": "one sentence on what the panel does"}\n\n'
        "Reply only \"done\". " + RULE + "\n")


def tid_for(name):
    return "t" + sha(SALT, "task", name)[:8]


def rid_for(arm, name):
    return "r" + sha(SALT, "run", arm, name)[:10]


def stage_of(arm, task):
    if arm == "candidate":
        return "candidate"
    return "pilot" if task["pilot"] else "baseline"


def build_keys(changes):
    names = [t["name"] for t in specs.TASKS]
    if sorted(names) != sorted(changes) or len(names) != lib.N_TASKS:
        raise SystemExit("change key and specs disagree on the task list")
    keys = {}
    for t in specs.TASKS:
        lib.validate_tokens(t["name"], t["controls"], changes[t["name"]])
        keys[tid_for(t["name"])] = {"name": t["name"], "pilot": t["pilot"], "controls": t["controls"],
                                    "changes": changes[t["name"]]}
    return keys


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=KEY_DIR)
    ap.add_argument("--changes", default=os.path.join(KEY_DIR, "changes.json"))
    a = ap.parse_args()
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    with open(a.changes, encoding="utf-8") as f:
        keys = build_keys(json.load(f))
    os.makedirs(a.key_dir, exist_ok=True)
    os.makedirs(a.prompts_dir, exist_ok=True)
    runmap, rows = {}, []
    for arm in ARMS:
        for t in specs.TASKS:
            rid = rid_for(arm, t["name"])
            run_dir = os.path.join(a.work_dir, "runs", rid)
            os.makedirs(run_dir, exist_ok=True)  # never wipe: the builder's page lives here
            out_file = os.path.join(a.out_dir, rid + ".json")
            pf = os.path.join(a.prompts_dir, rid + ".md")
            with open(pf, "w", encoding="utf-8") as f:
                f.write(builder_prompt(arm, t, run_dir, out_file))
            runmap[rid] = {"arm": arm, "task": tid_for(t["name"]), "stage": stage_of(arm, t)}
            rows.append({"id": rid, "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(out_file, REPO)})
    for name, obj in (("keys.json", keys), ("runmap.json", runmap)):
        with open(os.path.join(a.key_dir, name), "w", encoding="utf-8") as f:
            json.dump(obj, f, indent=1, sort_keys=True)
            f.write("\n")
    rows.sort(key=lambda r: r["id"])
    with open(a.manifest, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
