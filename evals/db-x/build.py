#!/usr/bin/env python3
"""Build the D-B experiment kit: six fictional-brand sites, hidden DESIGN.md keys, per-run copies, prompts, manifest.

Deterministic, stdlib only. Reads only committed files in this folder (arms/ is a pinned snapshot of
design-system-extract, never the live skill). Writes the hidden key and run map to --key-dir, which must
live outside this folder.

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D]
                [--no-runs]   (build fixtures and keys only, skip per-run copies and prompts)
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fixtures  # noqa: E402
import lib  # noqa: E402
import specs  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "db-x-2026-12-07"
REPS = (1, 2, 3)
ARMS = (("db-base", "base"), ("db-cand", "cand"))
STEP4 = "4. **Output**"
RULE = ("Do not use the Skill tool: the skill text above is the one to follow. Do not read any file outside the "
        "site directory named above. Do not read anything else under evals/. Do not run commands that need the "
        "network. Write only the two output files.")


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def arm_text(arm):
    base = read("arms", "design-system-extract.baseline.md")
    if arm == "db-base":
        return base
    if arm == "db-cand":
        lines = base.split("\n")
        hits = [i for i, l in enumerate(lines) if l.startswith(STEP4)]
        if len(hits) != 1:
            raise SystemExit("baseline step 4 anchor not found exactly once")
        lines[hits[0]] = read("wording", "db-candidate-step4.md").rstrip("\n")
        return "\n".join(lines)
    raise KeyError(arm)


def run_prompt(arm, site_dir, out_dir):
    return (
        "You have the skill below loaded. Follow it.\n\n<skill>\n" + arm_text(arm) + "\n</skill>\n\n"
        "The source to extract from is the production site in " + site_dir + " (index.html, index-2.html, which is "
        "the same page in a second state, and its compiled styles.css). "
        "It is the only source: there is no codebase, config, brand document or screenshot beyond those files.\n\n"
        "Write the design system file the skill produces to " + os.path.join(out_dir, "DESIGN.md") + ". Then write "
        + os.path.join(out_dir, "run.json") + " holding one JSON object and nothing else:\n"
        '{"skill_applied": true, "evidence": "one sentence on which steps of the skill you ran", '
        '"files_read": ["index.html", "index-2.html", "styles.css"]}\n\n'
        + lib.SCORING_RULES + "\n\n"
        "Reply only \"done\". " + RULE + "\n")


def build_fixtures(work_dir, key_dir):
    keys, sites = {}, {}
    os.makedirs(os.path.join(key_dir, "design"), exist_ok=True)
    for spec in specs.ALL:
        css = fixtures.render_css(spec)
        fixtures.validate(spec, css)
        fid = "f" + sha(SALT, "fixture", spec["name"])[:8]
        site = os.path.join(work_dir, "fixtures", fid)
        if os.path.exists(site):
            shutil.rmtree(site)
        os.makedirs(site)
        for name, text in (("index.html", fixtures.render_html(spec)), ("index-2.html", fixtures.render_html(spec, True)),
                           ("styles.css", css)):
            with open(os.path.join(site, name), "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
        with open(os.path.join(key_dir, "design", fid + ".DESIGN.md"), "w", encoding="utf-8", newline="\n") as f:
            f.write(fixtures.render_key(spec))
        keys[fid] = {"name": spec["name"], "pilot": spec["pilot"], "unit": spec["unit"],
                     "colors": spec["colors"], "fonts": spec["fonts"],
                     "type": {r: list(v) for r, v in spec["type"].items()}, "spacing": spec["spacing"],
                     "radius": spec["radius"],
                     "shadow": {r: [v[0], v[1], v[2], v[3], list(v[4])] for r, v in spec["shadow"].items()},
                     "components": spec["components"], "demo": spec["demo"], "distractor": spec["distractor"],
                     "non_tokens": fixtures.non_tokens(spec)}
        sites[fid] = site
    return keys, sites


def rid_for(arm, fid, rep):
    return "r" + sha(SALT, "run", arm, fid, str(rep))[:10]


def stage_of(kind, pilot):
    if kind == "cand":
        return "candidate"
    return "pilot" if pilot else "baseline"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "db-x-KEY"))
    ap.add_argument("--no-runs", action="store_true")
    a = ap.parse_args()
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    keys, sites = build_fixtures(a.work_dir, a.key_dir)
    with open(os.path.join(a.key_dir, "keys.json"), "w", encoding="utf-8") as f:
        json.dump(keys, f, indent=1, sort_keys=True)
        f.write("\n")
    if a.no_runs:
        print(len(keys))
        return
    os.makedirs(a.prompts_dir, exist_ok=True)
    runmap, rows = {}, []
    for fid in sorted(keys):
        for arm, kind in ARMS:
            for rep in REPS:
                rid = rid_for(arm, fid, rep)
                run_site = os.path.join(a.work_dir, "runs", rid, "site")
                if os.path.exists(os.path.dirname(run_site)):
                    shutil.rmtree(os.path.dirname(run_site))
                shutil.copytree(sites[fid], run_site)
                out_dir = os.path.join(a.out_dir, rid)
                pf = os.path.join(a.prompts_dir, rid + ".md")
                with open(pf, "w", encoding="utf-8") as f:
                    f.write(run_prompt(arm, run_site, out_dir))
                runmap[rid] = {"arm": arm, "fixture": fid, "rep": rep, "stage": stage_of(kind, keys[fid]["pilot"])}
                rows.append({"id": rid, "prompt_file": os.path.relpath(pf, REPO),
                             "out_dir": os.path.relpath(out_dir, REPO)})
    with open(os.path.join(a.key_dir, "runmap.json"), "w", encoding="utf-8") as f:
        json.dump(runmap, f, indent=1, sort_keys=True)
        f.write("\n")
    rows.sort(key=lambda r: r["id"])
    with open(a.manifest, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
