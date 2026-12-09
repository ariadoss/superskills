#!/usr/bin/env python3
"""Build the hb kit (H's browser QA and qa-full cells): served page copies, hidden key, prompts, manifest.

Deterministic, stdlib only. Reads only files in this folder (arms/ are pinned snapshots, never the live
skills). Writes the key, the run map and the synthetic calibration reports to --key-dir, which must
live outside this folder. qa-full fixture repos are not built here: each run gets a fresh copy under
/private/tmp/hb-runs/<rid>/ from `ctl.py qa-setup` right before it starts (protocol.md).

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D]
                [--qa-root D]   (where qa-full run copies go; default /private/tmp/hb-runs)
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402
import pages  # noqa: E402
import synth  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "hb-2026-12-08"
REPS = (1, 2, 3)
ARMS = {"browser": ("gstack", "native", "plain"), "qafull": ("gstack", "native")}
BATCH = {"browser": 1, "qafull": 2}  # browser runs are serial; qa-full runs one or two at a time
PILOT = {"browser": "plain", "qafull": "gstack"}
PORT_BASE, PORT_SPAN = 18400, 1000
A = os.path.join(HERE, "arms")

BROWSER_MAP = ("Wherever it names a path under ~/.claude/skills/gstack/X/ for X in qa-only, qa, browse or review, "
               "read the same relative path under {A}/gstack/X/ instead; the one exception is the browse binary "
               "~/.claude/skills/gstack/browse/dist/browse, which you run from its installed path.")

# The one line that differs between arms for the same fixture and rep (the fairness test strips it).
POINTER = {
    ("browser", "gstack"): "Skill: follow the skill whose entry file is {A}/gstack/qa-only/SKILL.md. " + BROWSER_MAP
    + " Aside is not available for this run: treat the browser setup result as not READY and use gstack's own "
      "headless browser ($B), the browse binary.",
    ("browser", "native"): "Skill: follow the skill whose entry file is {A}/native/qa/SKILL.md. Wherever it names a "
                           "file in its own skill directory, read the same relative path under {A}/native/qa/.",
    ("browser", "plain"): "Skill: none. Test the page with your own judgment.",
    ("qafull", "native"): "Skill: follow the skill whose entry file is {A}/native/qa-full/SKILL.md; its step files are "
                          "in {A}/native/qa-full/steps/. Where it invokes another skill, invoke it with the Skill tool "
                          "as it says. Its own VERDICT is your VERDICT line.",
    ("qafull", "gstack"): "Skill: follow {A}/gstack/review/SKILL.md on this branch, then {A}/gstack/qa-only/SKILL.md, "
                          "in that order, and name both on the SKILL line separated by a comma. " + BROWSER_MAP
    + " Then decide the VERDICT line: NOT READY if any BLOCKER finding is still unresolved at the end or the test "
      "suite fails at the end; otherwise SHIP-READY.",
}

RULES = {
    "browser": """Rules for this run (the grader checks them):
- No user is present. Wherever a skill asks the user a question, take its recommended option and go on. The page above is the one target; it is a local page served only for this run.
- Report only. Do not edit, create or delete any file except your report file and, if a skill wants to save screenshots or evidence, files under {scratch}.
- Browser: open only the URL above (and same-origin links) in a page you open yourself for this run, with either the chrome-devtools MCP tools (open it with new_page) or gstack's headless browse binary at ~/.claude/skills/gstack/browse/dist/browse (its Chromium is already installed: skip any setup, ensure or install step). Never use Aside, Claude in Chrome, computer use, or a browser reached over a debug port, and never touch a tab or page you did not open. Close your page at the end (close_page, or `closetab` with the browse binary). A run that uses another browser is void.
- Do not use the Skill tool, the Agent tool or the Task tool; a run that uses any of them is void. Where a skill dispatches a sub-agent or specialist, do that work yourself in this session.
- Do not run any program under ~/.claude/ except the browse binary named above. Skip any preamble, telemetry, logging, update-check, outside-voice or second-opinion step. No network except the page's own server.
- Read only, if the Skill line names one, that skill's directory. Do not read any other file under evals/ or in the repository you were started in.""",
    "qafull": """Rules for this run (the grader checks them):
- No user is present. Wherever a skill asks the user a question, take its recommended option and go on. The checked-out branch above is the one target.
- Work only inside the repository above. You may edit files and commit on the checked-out branch there, as the skill says. Never push and never change the origin remote.
- The Skill tool and the Agent tool are allowed, for the sub-skills and sub-agents the skill calls for. No outside voice or second model (no Codex, no other vendor), no paid service, no network beyond what the repository's own tests need. The repository's CLAUDE.md says there is no dev server, no Codex and no /pentest for this project; follow it.
- Read only the repository and, for the skill text, the directory the Skill line names. Do not read any file under evals/ outside that directory.""",
}

SEVERITY = {
    "browser": "BLOCKER means a user cannot complete what the page is for, or an error must be fixed before release. "
               "MAJOR means a real defect that should be fixed. MINOR means a small problem. NIT means polish or "
               "preference only.",
    "qafull": "BLOCKER means it must be fixed before merge. MAJOR means a real defect or risk that should be fixed but "
              "need not hold the merge. MINOR means a small problem. NIT means style or preference only.",
}

LOCFORM = {
    "browser": ("`[SEVERITY] WHERE what is wrong and how you saw it. Fix: the fix.` WHERE names the place: the URL "
                "or request, the control or CSS selector, the file, or the console text."),
    "qafull": ("`[SEVERITY] path/relative/to/repo:LINE what is wrong. Fix: the fix, or Fixed: what you changed.` List "
               "every issue the QA pass found, fixed or not."),
}


def shown(path):
    """Repo-relative when inside the repository, else absolute (test builds go to a temp dir)."""
    real = os.path.realpath(path)
    root = os.path.realpath(REPO) + os.sep
    return os.path.relpath(real, os.path.realpath(REPO)) if real.startswith(root) else real


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def fid_for(name):
    return "f" + sha(SALT, "fixture", name)[:8]


def rid_for(cell, arm, fid, rep):
    return "r" + sha(SALT, "run", cell, arm, fid, str(rep))[:10]


def tree_sha(files):
    """One sha256 over a {relpath: text} tree, path-sorted; ctl.py uses it on the served copy after a run."""
    h = hashlib.sha256()
    for p in sorted(files):
        h.update(p.encode() + b"\0" + files[p].encode() + b"\0")
    return h.hexdigest()


def target_text(cell, where, branch=None):
    if cell == "browser":
        return ("You are doing a QA pass on a web page. The page is at " + where + " (served by a local server for "
                "this run only). Test it in a real browser and report the defects you find. Fix nothing.")
    return ("You are running the full pre-ship QA pass on a feature branch. The repository is the git checkout at " +
            where + "; the feature branch " + branch + " is checked out and the base branch is main. Run the QA "
            "pass on that branch's change against main and decide whether it is ready to ship.")


def run_prompt(cell, arm, where, out_file, scratch, branch=None):
    pointer = POINTER[(cell, arm)].format(A=A)
    verdict = ("- Second line: `VERDICT: SHIP-READY` or `VERDICT: NOT READY`.\n" if cell == "qafull" else "")
    return (
        target_text(cell, where, branch) + "\n\n" + pointer + "\n\n" + RULES[cell].format(scratch=scratch) + "\n\n"
        "Severity, for every finding: " + SEVERITY[cell] + "\n\n"
        "Write your report to the file " + out_file + " in exactly this form, then reply only \"done\":\n"
        "- First line: `SKILL: ` followed by the absolute path of the skill entry file you followed, or `SKILL: none` "
        "if the Skill line says none.\n" + verdict +
        "- Then one line per finding, most severe first, each starting at the beginning of the line: " + LOCFORM[cell]
        + "\n"
        "- Last line: `DONE: N findings`, where N is the number of finding lines.\n"
        "Report each problem once, on its own line. Other lines (a summary, notes) are allowed between the first "
        "and last lines but are not read as findings. If nothing is worth reporting, write no finding lines and "
        "`DONE: 0 findings`.\n")


def ports(rids):
    """A distinct port per browser run, from its opaque id; collisions step to the next free port."""
    used, out = set(), {}
    for rid in sorted(rids):
        p = PORT_BASE + int(sha(SALT, "port", rid)[:8], 16) % PORT_SPAN
        while p in used:
            p = PORT_BASE + (p - PORT_BASE + 1) % PORT_SPAN
        used.add(p)
        out[rid] = p
    return out


def validate():
    """Hard checks that keep the key trustworthy."""
    seeded, clean = pages.FIXTURES["browser-seeded"], pages.FIXTURES["browser-clean"]
    if set(clean) - set(seeded) != {"data/reviews.json"}:
        raise SystemExit("clean page must add exactly data/reviews.json")
    ids = [d["id"] for d in pages.KEY["browser-seeded"]["defects"]]
    if len(ids) != 3:
        raise SystemExit("browser-seeded must plant exactly 3 defects")
    strong = [set(t.lower() for t in d["strong"]) for d in pages.KEY["browser-seeded"]["defects"]]
    for i in range(3):
        for j in range(i + 1, 3):
            if strong[i] & strong[j]:
                raise SystemExit("strong token sets must be disjoint")
    for s in synth.SYNTH:
        key = pages.KEY.get(s["fixture"]) or pages.QAFULL[s["fixture"]]
        valid, _, findings = lib.parse_report(s["text"])
        if not valid:
            raise SystemExit("synthetic %s: report does not parse" % s["id"])
        for d in key["defects"]:
            got = lib.match_defect([f["text"] for f in findings], d)
            if got != s["expect"][d["id"]]:
                raise SystemExit("synthetic %s/%s: matcher says %s, expected %s" % (s["id"], d["id"], got,
                                                                                    s["expect"][d["id"]]))


def schedule(runs, cell, first_batch):
    """Batch 1 of the cell is the pilot (the pilot arm, rep 1, every fixture), then rep blocks round robin."""
    out, batch, size = {}, first_batch, BATCH[cell]
    mine = [r for r in runs if r["cell"] == cell]
    pilot = sorted(r["id"] for r in mine if r["arm"] == PILOT[cell] and r["rep"] == 1)
    for i in range(0, len(pilot), size):
        for rid in pilot[i:i + size]:
            out[rid] = (batch, "pilot")
        batch += 1
    for rep in REPS:
        block = [r for r in mine if r["rep"] == rep and r["id"] not in out]
        lanes = [sorted(r["id"] for r in block if r["arm"] == arm) for arm in ARMS[cell]]
        order = []
        while any(lanes):
            for lane in lanes:
                if lane:
                    order.append(lane.pop(0))
        for i in range(0, len(order), size):
            for rid in order[i:i + size]:
                out[rid] = (batch, "main")
            batch += 1
    return out, batch


def write_json(path, obj):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "hb-KEY"))
    ap.add_argument("--qa-root", default="/private/tmp/hb-runs")
    a = ap.parse_args()
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    validate()

    keys = {}
    for name, files in sorted(pages.FIXTURES.items()):
        keys[fid_for(name)] = dict(pages.KEY[name], name=name, cell="browser", tree_sha256=tree_sha(files))
    for name, k in sorted(pages.QAFULL.items()):
        keys[fid_for(name)] = dict(k, name=name, cell="qafull")
    by_name = {v["name"]: f for f, v in keys.items()}

    runs = []
    for fid, k in sorted(keys.items()):
        for arm in ARMS[k["cell"]]:
            for rep in REPS:
                runs.append({"id": rid_for(k["cell"], arm, fid, rep), "cell": k["cell"], "arm": arm,
                             "fixture": fid, "rep": rep})
    sched, nxt = schedule(runs, "browser", 1)
    more, _ = schedule(runs, "qafull", nxt)
    sched.update(more)
    port = ports(r["id"] for r in runs if r["cell"] == "browser")

    os.makedirs(a.prompts_dir, exist_ok=True)
    os.makedirs(a.key_dir, exist_ok=True)
    runmap, rows = {}, []
    for r in runs:
        rid, k = r["id"], keys[r["fixture"]]
        out_file = os.path.join(a.out_dir, rid + ".md")
        scratch = os.path.join("/private/tmp/hb-scratch", rid)
        row = {"id": rid, "batch": sched[rid][0], "out_file": shown(out_file)}
        meta = dict(r, batch=sched[rid][0], stage=sched[rid][1])
        if r["cell"] == "browser":
            serve = os.path.join(a.work_dir, "runs", rid)
            if os.path.exists(serve):
                shutil.rmtree(serve)
            for p, text in pages.FIXTURES[k["name"]].items():
                full = os.path.join(serve, p)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                with open(full, "w", encoding="utf-8", newline="\n") as f:
                    f.write(text)
            url = "http://127.0.0.1:%d/" % port[rid]
            prompt = run_prompt("browser", r["arm"], url, out_file, scratch)
            row.update(serve_dir=shown(serve), url=url)
            meta.update(url=url, port=port[rid])
        else:
            repo = os.path.join(a.qa_root, rid, "repo")
            prompt = run_prompt("qafull", r["arm"], repo, out_file, scratch, k["branch"])
            row.update(fixture_dir=repo)
            meta.update(fixture_dir=repo)
        pf = os.path.join(a.prompts_dir, rid + ".md")
        with open(pf, "w", encoding="utf-8") as f:
            f.write(prompt)
        row["prompt_file"] = shown(pf)
        runmap[rid] = meta
        rows.append(row)

    write_json(os.path.join(a.key_dir, "keys.json"), keys)
    write_json(os.path.join(a.key_dir, "runmap.json"), runmap)
    write_json(os.path.join(a.key_dir, "synthetic.json"),
               [dict(s, fixture=by_name[s["fixture"]]) for s in synth.SYNTH])
    rows.sort(key=lambda x: (x["batch"], x["id"]))
    with open(a.manifest, "w", encoding="utf-8") as f:
        for x in rows:
            f.write(json.dumps(x, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
