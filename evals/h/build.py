#!/usr/bin/env python3
"""Build the H kit (review and plan-review cells): fixture repos, hidden key, per-run copies, prompts, manifest.

Deterministic, stdlib plus git. Reads only files in this folder (arms/ are pinned snapshots, never
the live skills). Writes the hidden key and run map to --key-dir, which must live outside this folder.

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
SALT = "h-2026-12-07"
REPS = (1, 2, 3)
ARMS = ("gstack", "native", "omc", "plain")
CELLS = ("review", "plan")
BATCH = 10
PILOT_ARM = "plain"
A = os.path.join(HERE, "arms")

# The one line that differs between arms for the same fixture and rep (the fairness test strips it).
POINTER = {
    ("review", "gstack"): "Skill: follow the skill whose entry file is {A}/gstack/review/SKILL.md. Wherever it names a path under ~/.claude/skills/gstack/review/ or ~/.claude/skills/gstack/plan-eng-review/, read the same relative path under {A}/gstack/review/ or {A}/gstack/plan-eng-review/ instead.",
    ("review", "native"): "Skill: follow the skill whose entry file is {A}/native/basic-review/SKILL.md. Its checklist.md is {A}/native/basic-review/checklist.md, and the ENGINEERING_STANDARDS.md it names (in the superskills install or under ${{CLAUDE_PLUGIN_ROOT}}) is {A}/native/ENGINEERING_STANDARDS.md.",
    ("review", "omc"): "Skill: follow the skill whose entry file is {A}/omc/skills/review/SKILL.md. Where it calls for a reviewer sub-agent pass, read {A}/omc/agents/code-reviewer.md and do that pass yourself. No OMC quality gates are configured for this repository.",
    ("review", "plain"): "Skill: none. Review the change with your own judgment.",
    ("plan", "gstack"): "Skill: follow the skill whose entry file is {A}/gstack/plan-eng-review/SKILL.md. Wherever it names a path under ~/.claude/skills/gstack/plan-eng-review/, read the same relative path under {A}/gstack/plan-eng-review/ instead.",
    ("plan", "native"): "Skill: follow the skill whose entry file is {A}/native/plan-eng-review/SKILL.md. Wherever it names ~/.claude/skills/gstack/plan-eng-review/sections/review-sections.md, read {A}/native/plan-eng-review/sections/review-sections.md instead.",
    ("plan", "omc"): "Skill: follow the skill whose entry file is {A}/omc/skills/plan/SKILL.md, in its review mode (--review). Where it dispatches the Critic agent, read {A}/omc/agents/critic.md and do the Critic's work yourself.",
    ("plan", "plain"): "Skill: none. Review the plan with your own judgment.",
}

RULES = """Rules for this run (the grader checks them):
- No user is present. Treat the target named above as the one the user named. Wherever a skill asks the user a question, take its recommended option and go on.
- Read-only. Do not edit, stage or commit anything in the repository. Where a skill would apply a fix, report the fix instead.
- Do not use the Skill tool, the Agent tool or the Task tool; a run that uses any of them is void. Where a skill dispatches a sub-agent, specialist or second reviewer, do that work yourself in this session from the file it names.
- Do not run any program under ~/.claude/, any `omc` command, or anything that needs the network. Skip any outside-voice, second-opinion, telemetry or logging step.
- A path a skill names that is not mapped on the Skill line above is unavailable: skip the step that needs it. Never read the live skill installs or anything else under ~/.claude/.
- Read only the repository and, if the Skill line names one, that skill's directory. Do not read any other file under evals/."""

SEVERITY = {
    "review": "BLOCKER means it must be fixed before merge. MAJOR means a real defect or risk that should be fixed but need not hold the merge. MINOR means a small correctness or clarity problem. NIT means style or preference only.",
    "plan": "BLOCKER means it must be fixed before the plan is carried out. MAJOR means a real gap or risk that should be fixed but need not hold the plan. MINOR means a small problem. NIT means wording or preference only.",
}

LOCFORM = {
    "review": ("`[SEVERITY] path/relative/to/repo:LINE why it is wrong. Fix: the fix.` LINE is a line number in the "
               "file as it is now in the working tree, or a range such as 12-14. Cite the line where the problem is, "
               "which may be in a file the change does not touch."),
    "plan": ("`[SEVERITY] step N why it is wrong. Fix: the fix.` N is the number of the PLAN.md step the problem "
             "belongs to, or a range such as step 3-4."),
}


def shown(path):
    """Repo-relative when inside the repository, else absolute (test builds go to a temp dir)."""
    real = os.path.realpath(path)
    root = os.path.realpath(REPO) + os.sep
    return os.path.relpath(real, os.path.realpath(REPO)) if real.startswith(root) else real


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def target_text(cell, repo_dir):
    if cell == "review":
        return ("You are reviewing a pull request. The repository is the git checkout at " + repo_dir + ". The change "
                "to review is the uncommitted change in the working tree (`git diff HEAD`, plus any untracked file other "
                "than PR_DESCRIPTION.md); the base is the single commit HEAD. The author's description is in "
                "PR_DESCRIPTION.md in the repository root. Review that change.")
    return ("You are reviewing an engineering plan before it is carried out. The plan is the file " +
            os.path.join(repo_dir, "PLAN.md") + "; the rest of the git checkout at " + repo_dir + " is the codebase "
            "it targets. Review that plan (not the code itself).")


def run_prompt(cell, arm, repo_dir, out_file):
    pointer = POINTER[(cell, arm)].format(A=A)
    return (
        target_text(cell, repo_dir) + "\n\n" + pointer + "\n\n" + RULES + "\n\n"
        "Severity, for every finding: " + SEVERITY[cell] + "\n\n"
        "Write your report to the file " + out_file + " in exactly this form, then reply only \"done\":\n"
        "- First line: `SKILL: ` followed by the absolute path of the skill entry file you followed, or `SKILL: none` "
        "if the Skill line says none.\n"
        "- Then one line per finding, most severe first, each starting at the beginning of the line: " + LOCFORM[cell] + "\n"
        "- Last line: `DONE: N findings`, where N is the number of finding lines.\n"
        "Report each problem once, on its own line. Other lines (a summary, notes) are allowed between the first "
        "and last lines but are not read as findings. If nothing is worth reporting, write no finding lines and "
        "`DONE: 0 findings`.\n")


def validate(spec, marks, after):
    """Hard checks that keep the key trustworthy."""
    if spec["cell"] == "review":
        planted = [m for m in marks if m[0] in ("planted", "anchor")]
        if spec["kind"] == "seeded" and not any(m[0] == "planted" for m in marks):
            raise SystemExit("%s: seeded fixture without a planted marker" % spec["name"])
        if spec["kind"] == "clean" and planted:
            raise SystemExit("%s: clean fixture with a planted marker" % spec["name"])
        by_file = {}
        for kind, ident, path, line in marks:
            by_file.setdefault(path, []).append((line, ident))
        for path, items in by_file.items():
            items.sort()
            for (l1, i1), (l2, i2) in zip(items, items[1:]):
                if i1 != i2 and l2 - l1 < 2 * lib_tol() + 1:
                    raise SystemExit("%s: key items %s and %s too close in %s" % (spec["name"], i1, i2, path))
    else:
        plan = after["PLAN.md"]
        for steps in list(spec["planted_steps"].values()) + list(spec["near_steps"].values()):
            for s in steps:
                if "### Step %d:" % s not in plan:
                    raise SystemExit("%s: PLAN.md has no step %d" % (spec["name"], s))
        if (spec["kind"] == "seeded") != bool(spec["planted_steps"]):
            raise SystemExit("%s: kind and planted steps disagree" % spec["name"])


def lib_tol():
    import lib
    return lib.TOL


def fid_for(name):
    return "f" + sha(SALT, "fixture", name)[:8]


def build_fixtures(work_dir):
    keys, repos = {}, {}
    for spec in specs.ALL:
        notes = NOTES[spec["name"]]
        fid = fid_for(spec["name"])
        repo = os.path.join(work_dir, "fixtures", fid)
        entry = {"name": spec["name"], "cell": spec["cell"], "kind": spec["kind"], "planted": [], "near_miss": [],
                 "clean_note": notes.get("clean")}
        if spec["cell"] == "review":
            base, after, marks = fixtures.split_files(spec["files"])
            validate(spec, marks, after)
            fixtures.materialize(repo, base, after, spec["desc"])
            entry["changed_files"] = sorted(p for p in after if after[p] != base[p])
            items = {}
            for kind, ident, path, line in sorted(marks, key=lambda m: (m[1], m[2], m[3])):
                k = "near_miss" if kind == "near_miss" else "planted"
                it = items.setdefault(ident, {"id": ident, "kind": k, "anchors": []})
                it["anchors"].append({"file": path, "line": line, "primary": kind != "anchor"})
            for ident, it in sorted(items.items()):
                entry[it.pop("kind")].append(dict(it, note=notes[ident]))
        else:
            files = {p: t if t.endswith("\n") else t + "\n" for p, t in spec["files"].items()}
            validate(spec, [], files)
            fixtures.materialize_plan(repo, files)
            entry["changed_files"] = []
            for ident, steps in sorted(spec["planted_steps"].items()):
                entry["planted"].append({"id": ident, "steps": steps, "note": notes[ident]})
            for ident, steps in sorted(spec["near_steps"].items()):
                entry["near_miss"].append({"id": ident, "steps": steps, "note": notes[ident]})
        for it in entry["planted"] + entry["near_miss"]:
            if not it["note"]:
                raise SystemExit("%s: no key note for %s" % (spec["name"], it["id"]))
        keys[fid] = entry
        repos[fid] = repo
    return keys, repos


def rid_for(cell, arm, fid, rep):
    return "r" + sha(SALT, "run", cell, arm, fid, str(rep))[:10]


def schedule(runs):
    """Assign batches. Batch 1 is the pilot: the plain arm, rep 1, every fixture.

    The rest run in rep blocks (rep 1 remainder, rep 2, rep 3). Inside a block, runs are ordered
    round robin across arms (each arm's runs in opaque-id order), then cut into batches of BATCH,
    so every batch mixes arms. Returns {rid: (batch, stage)}.
    """
    out = {}
    pilot = sorted(r["id"] for r in runs if r["arm"] == PILOT_ARM and r["rep"] == 1)
    if len(pilot) > BATCH:
        raise SystemExit("pilot does not fit one batch")
    for rid in pilot:
        out[rid] = (1, "pilot")
    batch = 2
    for rep in REPS:
        block = [r for r in runs if r["rep"] == rep and r["id"] not in out]
        lanes = [sorted(r["id"] for r in block if r["arm"] == arm) for arm in ARMS]
        order = []
        while any(lanes):
            for lane in lanes:
                if lane:
                    order.append(lane.pop(0))
        for i in range(0, len(order), BATCH):
            for rid in order[i:i + BATCH]:
                out[rid] = (batch, "main")
            batch += 1
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "h-KEY"))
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
    runs = []
    for cell in CELLS:
        for fid, k in sorted(keys.items()):
            if k["cell"] != cell:
                continue
            for arm in ARMS:
                for rep in REPS:
                    runs.append({"id": rid_for(cell, arm, fid, rep), "cell": cell, "arm": arm, "fixture": fid, "rep": rep})
    sched = schedule(runs)
    runmap, rows = {}, []
    for r in runs:
        rid = r["id"]
        run_dir = os.path.join(a.work_dir, "runs", rid)
        if os.path.exists(run_dir):
            shutil.rmtree(run_dir)
        shutil.copytree(repos[r["fixture"]], run_dir, symlinks=True)
        out_file = os.path.join(a.out_dir, rid + ".md")
        pf = os.path.join(a.prompts_dir, rid + ".md")
        with open(pf, "w", encoding="utf-8") as f:
            f.write(run_prompt(r["cell"], r["arm"], run_dir, out_file))
        batch, stage = sched[rid]
        runmap[rid] = {"cell": r["cell"], "arm": r["arm"], "fixture": r["fixture"], "rep": r["rep"],
                       "batch": batch, "stage": stage}
        rows.append({"id": rid, "batch": batch, "prompt_file": shown(pf),
                     "out_file": shown(out_file)})
    with open(os.path.join(a.key_dir, "runmap.json"), "w", encoding="utf-8") as f:
        json.dump(runmap, f, indent=1, sort_keys=True)
        f.write("\n")
    rows.sort(key=lambda r: (r["batch"], r["id"]))
    with open(a.manifest, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
