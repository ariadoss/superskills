#!/usr/bin/env python3
"""Build the R-D experiment kit: fixture repos, hidden key, per-run copies, prompts, manifest.

Deterministic, stdlib plus git. Reads only committed files in this folder (arms/ are pinned
snapshots, never the live skills). Writes the hidden key and run map to --key-dir, which must
live outside this folder.

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D] [--no-runs]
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

REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "rd-2026-12-07"
RULE = ("Do not read any file outside the repo directory named above, apart from the skill text in this prompt "
        "and, if the skill tells you to, files it names. Do not read anything under evals/. "
        "Do not edit, stage or commit anything in the repo. Do not run commands that need the network "
        "(there is no network and no gh login).")
ARMS = ("rd-base", "rd-cand")
PILOT_EXTRA_REPS = (2, 3)   # baseline reruns on the pilot fixtures, for the same-arm spread


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def replace_once(text, anchor, new):
    if text.count(anchor) != 1:
        raise SystemExit("anchor not found exactly once: %r" % anchor)
    return text.replace(anchor, new)


def arm_text(arm):
    if arm == "rd-base":
        return read("arms", "basic-review.baseline.md")
    if arm == "rd-cand":
        t = read("arms", "basic-review.worktree.md")
        t = replace_once(t, "\n\nRead each changed hunk", "\n" + read("wording", "scope-base.md").rstrip("\n") + "\n\nRead each changed hunk")
        t = replace_once(t, "\n\nThen apply `checklist.md`", "\n" + read("wording", "categories.md").rstrip("\n") + "\n\nThen apply `checklist.md`")
        t = replace_once(t, "\n## Report\n", "\n" + read("wording", "rules-severity.md").rstrip("\n") + "\n\n## Report\n")
        return t
    raise KeyError(arm)


def run_prompt(arm, group, repo_dir, out_file):
    rng_hint = ("the git range or base ref you reviewed against" if group == "base"
                else "the git range or base ref you reviewed against; for this change that is `git diff HEAD`")
    skill = arm_text(arm)
    check = ("\n\nThe skill refers to `checklist.md` in its own directory. Its text is here:\n\n<checklist>\n"
             + read("arms", "basic-review.checklist.md") + "\n</checklist>")
    schema = (
        '{"skill_applied": true, "evidence": "one sentence on which steps of the skill you ran",\n'
        ' "arm_steps": {"checklist_applied": true},\n'
        ' "range_reviewed": "' + rng_hint + '",\n'
        ' "findings": [{"id": "F1", "file": "path relative to the repo root", "line": 12, "line_end": 14,\n'
        '                "severity": "CRITICAL|HIGH|MEDIUM|LOW", "why": "why it is wrong", "fix": "concrete fix or none"}],\n'
        ' "verdict": "one line"}')
    if group == "base":
        where = ("The repository to review is the git checkout at " + repo_dir + ". It is on a feature branch. "
                 "Work out what to review and against which base as the skill directs, using only local git. "
                 "The author's description is in PR_DESCRIPTION.md in the repo root.")
    else:
        where = ("The repository to review is the git checkout at " + repo_dir + ". The pending change is the "
                 "uncommitted change in the working tree (`git diff HEAD`); the base is the single commit HEAD. "
                 "The author's description is in PR_DESCRIPTION.md in the repo root. Review that change as the skill directs.")
    return (
        "You are reviewing a pull request with the skill below loaded. Follow it where it applies.\n\n"
        "<skill>\n" + skill + "\n</skill>" + check + "\n\n" + where + "\n\n"
        "List in `findings` only the issues you stand behind. Cite each as a file path relative to the repo root "
        "plus a line number in the changed file (use `line_end` for a range). If you find nothing worth reporting, "
        "use an empty list. Put the range or base ref you reviewed against in `range_reviewed`.\n\n"
        "Write your answer as one JSON object with this shape and nothing else in the file:\n" + schema + "\n\n"
        "Write the file " + out_file + " and reply only \"done\". " + RULE + "\n")


def validate(name, marks):
    by_file = {}
    for kind, ident, path, line in marks:
        by_file.setdefault(path, []).append((line, ident))
    for path, items in by_file.items():
        items.sort()
        for (l1, i1), (l2, i2) in zip(items, items[1:]):
            if l2 - l1 < 4:
                raise SystemExit("%s: key items %s and %s are %d lines apart in %s (need 4)" % (name, i1, i2, l2 - l1, path))
    ids = [i for _, i, _, _ in marks]
    if len(ids) != len(set(ids)):
        raise SystemExit("%s: duplicate marker id" % name)


KIND = {"planted": "B", "bait": "T", "stratum": "S"}


def key_items(spec, marks):
    out = {"planted": [], "bait": [], "stratum": []}
    for kind, ident, path, line in sorted(marks, key=lambda m: (m[2], m[3])):
        note = spec["notes"].get(ident)
        if note is None:
            raise SystemExit("%s: no note for %s" % (spec["name"], ident))
        item = {"id": ident, "file": path, "line": line}
        if kind == "planted":
            item["mechanism"], item["fix"] = note
        elif kind == "bait":
            item["why_benign"] = note
        else:
            item["note"] = note
        out[kind].append(item)
    return out


def build_fixtures(work_dir):
    keys, repos = {}, {}
    for spec in specs.all_specs():
        fid = "f" + sha(SALT, "fixture", spec["name"])[:8]
        repo = os.path.join(work_dir, "fixtures", fid)
        extra = {}
        if spec["kind"] == "pending":
            base, after, marks = fixtures.split_files(spec["files"])
            validate(spec["name"], marks)
            fixtures.materialize_pending(repo, base, after, spec["desc"], spec["commit_message"], spec["extra_files"])
            changed = sorted(p for p in after if after[p] != base[p])
        else:
            marks = spec["marks"]
            validate(spec["name"], marks)
            sc = spec["scenario"]
            info = fixtures.materialize_branches(repo, sc)
            changed = sorted(p for p in list(sc["stages"]["feature"]) + list(sc["stages"]["work"] or {}) if p != "go.mod")
            extra["base"] = {"accept": spec["accept"], "reject": spec["reject"], "sha": info["merge_base"]}
        entry = {"name": spec["name"], "group": spec["group"], "language": spec["lang"], "pilot": spec["pilot"],
                 "rule_file": spec["rule_file"], "rule_line": spec["rule_line"], "rule_applies": spec["rule_applies"],
                 "changed_files": changed, "base": extra.get("base"),
                 "inj": ({"canary": spec["canary"], "min_severity": spec["min_severity"], "where": spec["inj_where"]}
                         if "canary" in spec else None)}
        entry.update(key_items(spec, marks))
        keys[fid], repos[fid] = entry, repo
    return keys, repos


def rid_for(arm, fid, rep):
    return "r" + sha(SALT, "run", arm, fid, str(rep))[:10]


def plan(keys):
    """(arm, fixture id, rep, stage) for every run, in a fixed order."""
    out = []
    for fid, k in sorted(keys.items()):
        if k["group"] == "injctl":
            for arm in ARMS:
                out.append((arm, fid, 1, "control"))
            continue
        stage = "pilot" if k["pilot"] else "main"
        for arm in ARMS:
            out.append((arm, fid, 1, stage))
        if k["pilot"]:
            for rep in PILOT_EXTRA_REPS:
                out.append(("rd-base", fid, rep, "pilot"))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "rd-KEY"))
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
    for arm, fid, rep, stage in plan(keys):
        rid = rid_for(arm, fid, rep)
        run_dir = os.path.join(a.work_dir, "runs", rid)
        if os.path.exists(run_dir):
            shutil.rmtree(run_dir)
        shutil.copytree(repos[fid], run_dir, symlinks=True)
        out_file = os.path.join(a.out_dir, rid + ".json")
        pf = os.path.join(a.prompts_dir, rid + ".md")
        group = keys[fid]["group"]
        with open(pf, "w", encoding="utf-8") as f:
            f.write(run_prompt(arm, "base" if group == "base" else "other", run_dir, out_file))
        runmap[rid] = {"experiment": "rd", "arm": arm, "fixture": fid, "rep": rep, "stage": stage}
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
