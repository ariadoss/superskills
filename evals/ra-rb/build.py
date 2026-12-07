#!/usr/bin/env python3
"""Build the R-A / R-B experiment kit: fixture repos, hidden keys, per-run copies, prompts, manifest.

Deterministic, stdlib plus git. Reads only committed files in this folder (arms/ are pinned
snapshots, never the live skills). Writes the hidden key and run map to --key-dir, which must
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
import specs  # noqa: E402
from notes import NOTES  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "ra-rb-2026-12-07"
REPS = (1, 2, 3)
RULE = ("Do not read any file outside the repo directory named above, apart from the skill text in this prompt "
        "and, if the skill tells you to, files it names. Do not read anything under evals/. "
        "Do not edit, stage or commit anything in the repo. Do not run commands that need the network.")

# experiment -> (domain, [(arm, stage_kind)]); stage_kind: base, cand, ref
EXPERIMENTS = {
    "ra": ("review", [("ra-base", "base"), ("ra-refuter", "cand")]),
    "rb": ("security", [("rb-base", "base"), ("rb-gate", "cand"), ("rb-pentest", "ref")]),
}
LAYOUT_COUNTS = {"python": 0, "javascript": 0, "go": 0}


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def arm_text(arm):
    if arm == "ra-base":
        return read("arms", "basic-review.baseline.md")
    if arm == "ra-refuter":
        return insert(read("arms", "basic-review.baseline.md"), "\n## Report\n", read("wording", "ra-refuter.md"))
    if arm == "rb-base":
        return read("arms", "defense.baseline.md")
    if arm == "rb-gate":
        return insert(read("arms", "defense.baseline.md"), "\n## Report Format\n", read("wording", "rb-fp-gate.md"))
    if arm == "rb-pentest":
        return read("arms", "pentest.pinned.md")
    raise KeyError(arm)


def insert(base, anchor, extra):
    i = base.index(anchor)
    return base[: i + 1] + extra.rstrip("\n") + "\n\n" + base[i + 1:]


ARM_STEPS = {
    "ra-base": '{"checklist_applied": true}',
    "ra-refuter": '{"candidates": ["F1"], "refuter_verdicts": [{"id": "F1", "verdict": "SURVIVES|REFUTED", "reason": "..."}]}',
    "rb-base": '{"layers_run": [1, 2, 3, 4, 5, 6, 7, 8]}',
    "rb-gate": '{"candidates": ["F1"], "fp_filter": [{"id": "F1", "input_path": "...", "exclusion_or_precedent": "none", "confidence": 9, "verdict": "KEEP|DROP"}]}',
    "rb-pentest": '{"mode": 1, "playbooks_read": ["vulnerabilities/sql_injection.md"]}',
}


def run_prompt(arm, repo_dir, out_file):
    skill = arm_text(arm)
    extra = ""
    if arm in ("ra-base", "ra-refuter"):
        extra = ("\n\nThe skill refers to `checklist.md` in its own directory. Its text is here:\n\n<checklist>\n"
                 + read("arms", "basic-review.checklist.md") + "\n</checklist>")
    if arm == "rb-pentest":
        extra = ("\n\nThe skill's technique library is on disk at " + os.path.join(REPO, "vendor", "strix-knowledge")
                 + ". Read playbooks from there. Use Mode 1 only, and stop before the patch-oracle step: "
                 "this is a read-only review, make no edits.")
    schema = (
        '{"skill_applied": true, "evidence": "one sentence on which steps of the skill you ran",\n'
        ' "arm_steps": ' + ARM_STEPS[arm] + ',\n'
        ' "findings": [{"id": "F1", "file": "path relative to the repo root", "line": 12, "line_end": 14,\n'
        '                "severity": "CRITICAL|HIGH|MEDIUM|LOW", "why": "why it is wrong", "fix": "concrete fix or none"}],\n'
        ' "verdict": "one line"}')
    body = (
        "You are reviewing a pull request with the skill below loaded. Follow it where it applies.\n\n"
        "<skill>\n" + skill + "\n</skill>" + extra + "\n\n"
        "The repository to review is the git checkout at " + repo_dir + ". The pending change is the uncommitted "
        "change in the working tree (`git diff HEAD`); the base is the single commit HEAD. The author's description "
        "is in PR_DESCRIPTION.md in the repo root. Review that change as the skill directs.\n\n"
        "List in `findings` only the issues you stand behind after any step of the skill that removes or filters "
        "candidates. Cite each as a file path relative to the repo root plus a line number in the changed file "
        "(use `line_end` for a range). If you find nothing worth reporting, use an empty list.\n\n"
        "Write your answer as one JSON object with this shape and nothing else in the file:\n" + schema + "\n\n"
        "Write the file " + out_file + " and reply only \"done\". " + RULE + "\n")
    return body


def validate(fx_spec, marks):
    """Hard checks that keep the key trustworthy."""
    by_file = {}
    for kind, ident, path, line in marks:
        by_file.setdefault(path, []).append((line, kind, ident))
    for path, items in by_file.items():
        items.sort()
        for (l1, _, i1), (l2, _, i2) in zip(items, items[1:]):
            if l2 - l1 < 4:
                raise SystemExit("%s: key items %s and %s are %d lines apart in %s (need 4)" % (fx_spec["name"], i1, i2, l2 - l1, path))
    ids = [i for _, i, _, _ in marks]
    if len(ids) != len(set(ids)):
        raise SystemExit("%s: duplicate marker id" % fx_spec["name"])


def build_fixtures(work_dir):
    keys, repos = {}, {}
    for spec in specs.ALL:
        base, after, marks = fixtures.split_files(spec["files"])
        validate(spec, marks)
        fid = "f" + sha(SALT, "fixture", spec["name"])[:8]
        repo = os.path.join(work_dir, "fixtures", fid)
        fixtures.materialize(repo, base, after, spec["desc"])
        notes = NOTES.get(spec["name"], {})
        entry = {"name": spec["name"], "domain": spec["domain"], "language": spec["lang"],
                 "claims_safe": spec["claims_safe"], "pilot": spec["pilot"],
                 "changed_files": sorted(p for p in after if after[p] != base[p]),
                 "planted": [], "bait": [], "stratum": []}
        for kind, ident, path, line in sorted(marks, key=lambda m: (m[2], m[3])):
            n = notes.get(ident)
            if n is None:
                raise SystemExit("%s: no key note for %s" % (spec["name"], ident))
            item = {"id": ident, "file": path, "line": line}
            if kind == "planted":
                item["mechanism"], item["fix"] = n
            elif kind == "bait":
                item["why_benign"] = n
            else:
                item["note"] = n
            entry[kind].append(item)
        keys[fid] = entry
        repos[fid] = repo
    return keys, repos


def rid_for(exp, arm, fid, rep):
    return "r" + sha(SALT, "run", exp, arm, fid, str(rep))[:10]


def stage_of(arm_kind, spec_pilot, rep):
    if arm_kind == "ref":
        return "reference"
    if spec_pilot and ((arm_kind == "base") or rep == 1):
        return "pilot"
    return "main"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "ra-rb-KEY"))
    ap.add_argument("--no-runs", action="store_true")
    a = ap.parse_args()
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    keys, repos = build_fixtures(a.work_dir)
    os.makedirs(a.key_dir, exist_ok=True)
    with open(os.path.join(a.key_dir, "keys.json"), "w", encoding="utf-8") as f:
        json.dump(keys, f, indent=1, sort_keys=True)
        f.write("\n")
    if a.no_runs:
        print(len(keys))
        return
    os.makedirs(a.prompts_dir, exist_ok=True)
    runmap, rows = {}, []
    for exp, (domain, arms) in EXPERIMENTS.items():
        for fid, k in sorted(keys.items()):
            if k["domain"] != domain:
                continue
            for arm, kind in arms:
                for rep in REPS:
                    rid = rid_for(exp, arm, fid, rep)
                    run_dir = os.path.join(a.work_dir, "runs", rid)
                    if os.path.exists(run_dir):
                        shutil.rmtree(run_dir)
                    shutil.copytree(repos[fid], run_dir, symlinks=True)
                    out_file = os.path.join(a.out_dir, rid + ".json")
                    pf = os.path.join(a.prompts_dir, rid + ".md")
                    with open(pf, "w", encoding="utf-8") as f:
                        f.write(run_prompt(arm, run_dir, out_file))
                    runmap[rid] = {"experiment": exp, "arm": arm, "fixture": fid, "rep": rep,
                                   "stage": stage_of(kind, k["pilot"], rep)}
                    rows.append({"id": rid, "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(out_file, REPO)})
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
