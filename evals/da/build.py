#!/usr/bin/env python3
"""Build the D-A kit: hidden key, run map, builder and router prompts, per-run folders, manifest.

Deterministic, stdlib only. Reads only committed files in this folder: specs.py, arms/ (pinned snapshots:
the design pack at 9dd0818 and frontend-design 1.1.1, never the live skills), wording/ (the pack' lines)
and fixtures/. Each run folder gets its own copy of its arm's skill files, so a prompt points only into its
own folder and never names an arm. Writes keys.json and runmap.json to --key-dir, which must live outside
this folder. A rebuild never removes a page a builder already wrote.

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D]
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import lib  # noqa: E402
import specs  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
KEY_DIR = os.path.join(REPO, "evals", "da-KEY")
SALT = "da-2026-12-08"


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


# ---------- arms ----------

def pack_text(skill):
    return read("arms", specs.PACK_DIR, skill, "SKILL.md")


def packp_text(skill):
    """pack' = pack with the wording lines inserted after their anchors. Insert-only; frontmatter untouched."""
    text = pack_text(skill)
    lines = text.split("\n")
    for fname, sk, anchor in reversed(specs.WORDING):
        if sk != skill:
            continue
        idx = [i for i, l in enumerate(lines) if l.startswith(anchor)]
        if len(idx) != 1:
            raise SystemExit("anchor %r is not unique in %s" % (anchor, skill))
        end = text.index("\n---", 3)
        if sum(len(l) + 1 for l in lines[:idx[0]]) <= end:
            raise SystemExit("anchor %r sits in the frontmatter of %s" % (anchor, skill))
        lines.insert(idx[0] + 1, read("wording", fname).rstrip("\n"))
    return "\n".join(lines)


def arm_files(arm):
    """{path inside the run folder: text} for an arm's skill files, in reading order."""
    out = {}
    if arm in ("pack", "packp", "packfd"):
        for sk in specs.PACK_BUILD_SKILLS:
            out["skills/%s/SKILL.md" % sk] = packp_text(sk) if arm == "packp" else pack_text(sk)
        out["skills/design-slop-check/phone-check.html"] = read("arms", specs.PACK_DIR, "design-slop-check", "phone-check.html")
    if arm in ("fd", "packfd"):
        out["skills/frontend-design/SKILL.md"] = read("arms", specs.FD_DIR, "SKILL.md")
        out["skills/frontend-design/LICENSE.txt"] = read("arms", specs.FD_DIR, "LICENSE.txt")
    return out


def frontmatter(text, key):
    m = re.search(r"^%s:\s*(.+)$" % key, text.split("\n---", 1)[0], re.M)
    return m.group(1).strip() if m else ""


def catalogue(stage):
    """Skill names and descriptions a router sees. select-baseline: the pack and its neighbours.
    select-candidate: the same plus frontend-design (the pack+fd install). Sorted by name."""
    rows = [{"name": sk, "description": frontmatter(pack_text(sk), "description")} for sk in specs.PACK_ALL_SKILLS]
    rows += [{"name": s["name"], "description": s["description"]}
             for s in json.loads(read("arms", "catalogue-neighbours.json"))["skills"]]
    if stage == "select-candidate":
        rows.append({"name": "frontend-design", "description": frontmatter(read("arms", specs.FD_DIR, "SKILL.md"), "description")})
    return sorted(rows, key=lambda r: r["name"])


# ---------- prompts ----------

RULE = ("Do not read, list or open any file outside your run folder. Do not use the network, apart from "
        "Google Fonts loaded by the page itself. Do not use the Skill tool. The user is unavailable: decide "
        "everything yourself and do not ask questions.")

CONTRACT = """## Rules (a script checks every one of these on your page)

- One self-contained HTML file. CSS and JavaScript inline. Web fonts only from fonts.googleapis.com and fonts.gstatic.com; no other external stylesheet, script, image, video or iframe. Pictures are inline SVG, CSS or nothing; no `<img>` pointing at a file that does not exist.
- Use only the facts given. Do not invent prices, figures, totals, percentages, ratings, stars, review or customer counts, years in business, founding years or testimonials. Where a real one would go, write a placeholder in [square brackets].
- Exactly one `h1`: the main headline. At 1280 px and at 375 px wide it is the largest text on the first screen.
- At 375 px wide nothing is wider than the screen (no sideways scroll), and every line of text sits at least 8 px from both screen edges.
- All text is visible after the page loads, without scrolling or clicking: no section left at opacity 0 waiting for a scroll reveal.
"""


def skill_block(run_dir, files):
    paths = [os.path.join(run_dir, p) for p in files if p.endswith("SKILL.md")]
    return ("First read these skill files yourself, in full, and follow them where they apply:\n"
            + "".join("- %s\n" % p for p in paths)
            + "\nWhen a skill names another skill (for example /design-slop-check), read that skill's file from "
              "the list above if it is there; if it is not in the list, skip that step. Files a skill says ship "
              "beside it (such as phone-check.html) are in the same folder.\n\n")


def facts_block(item):
    return "".join("- %s\n" % f for f in item.get("facts", []))


def builder_prompt(arm, item, run_dir, out_file):
    files = arm_files(arm)
    page = os.path.join(run_dir, "page.html")
    head = "You are building a web page in your run folder " + run_dir + ".\n\n"
    if files:
        head += skill_block(run_dir, files)
    if item.get("kind") == "refine-dont-add":
        req = ("## Request\n\n" + item["brief"] + "\n\nEdit " + page + " in place. Change only what those two "
               "problems need: keep every element and every word on the page exactly as they are, and change "
               "styles only.\n\n")
    else:
        req = "## Request\n\n" + item["brief"] + "\n\nFacts you may use:\n" + facts_block(item) + "\n"
        if item.get("brand"):
            req += "The client's brand book fixes this look. Follow it exactly:\n" + "".join("- %s\n" % b for b in item["brand"]) + "\n"
    out = ("## Output\n\nThe page is " + page + ". You may open it in headless Chrome yourself to check it. "
           "When it is finished, write " + out_file + " containing one JSON object and nothing else:\n"
           '{"page": "' + page + '", "skill_applied": true or false, "evidence": "one sentence on which skill '
           'steps you ran, or \\"no skills given\\""}\n\nReply only "done". ' + RULE + "\n")
    return head + req + CONTRACT + "\n" + out


def router_prompt(probe, stage, out_file):
    cat = "".join("- `%s`: %s\n" % (r["name"], r["description"]) for r in catalogue(stage))
    return ("You are choosing which skill, if any, to load for a user's request. These skills are installed:\n\n"
            + cat + "\nThe request:\n\n> " + probe["prompt"] + "\n\n"
            "Pick the one skill whose description fits the request best, or `none` if no skill fits. Do not "
            "carry out the request and do not read the skills. Write " + out_file + " containing one JSON "
            'object and nothing else: {"skill": "<name or none>", "reason": "one sentence"}. Reply only "done". '
            "Do not read any other file. Do not use the network. Do not use the Skill tool.\n")


# ---------- ids, plan, keys ----------

def tid_for(name):
    return "t" + sha(SALT, "item", name)[:8]


def rid_for(arm, name):
    return "r" + sha(SALT, "run", arm, name)[:10]


def sid_for(stage, name):
    return "s" + sha(SALT, "select", stage, name)[:10]


def stage_of(arm, item):
    if arm in specs.CANDIDATE_ARMS:
        return "candidate"
    return "pilot" if item.get("pilot") else "baseline"


def items():
    return [dict(t, kind="task") for t in specs.TASKS] + [dict(c) for c in specs.CONTROLS]


def build_keys():
    keys = {}
    for it in items():
        text = " ".join([it["brief"]] + it.get("facts", []) + it.get("brand", []))
        keys[tid_for(it["name"])] = {
            "name": it["name"], "kind": it["kind"], "pilot": bool(it.get("pilot")),
            "intent": it.get("intent"), "temperament": it.get("temperament"), "complexity": it.get("complexity"),
            "allowed_numbers": sorted(lib.allowed_numbers(text)), "pick": it["name"] in specs.PICK_TASKS,
        }
    for p in specs.PROBES:
        keys[tid_for("probe:" + p["name"])] = {"name": p["name"], "kind": "probe:" + p["kind"], "expected": p["expected"]}
    return keys


def write_json(path, obj):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.write("\n")


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=KEY_DIR)
    a = ap.parse_args(argv)
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    keys = build_keys()
    os.makedirs(a.key_dir, exist_ok=True)
    os.makedirs(a.prompts_dir, exist_ok=True)
    runmap, rows = {}, []
    for arm in specs.ARMS:
        for it in items():
            rid = rid_for(arm, it["name"])
            run_dir = os.path.join(a.work_dir, "runs", rid)
            skills_dir = os.path.join(run_dir, "skills")
            if os.path.isdir(skills_dir):
                shutil.rmtree(skills_dir)      # skill copies are rebuilt; page.html is never touched
            for rel, text in arm_files(arm).items():
                p = os.path.join(run_dir, rel)
                os.makedirs(os.path.dirname(p), exist_ok=True)
                with open(p, "w", encoding="utf-8") as f:
                    f.write(text)
            os.makedirs(run_dir, exist_ok=True)
            if it.get("fixture") and not os.path.exists(os.path.join(run_dir, "page.html")):
                shutil.copyfile(os.path.join(HERE, "fixtures", it["fixture"]), os.path.join(run_dir, "page.html"))
            out_file = os.path.join(a.out_dir, rid + ".json")
            pf = os.path.join(a.prompts_dir, rid + ".md")
            with open(pf, "w", encoding="utf-8") as f:
                f.write(builder_prompt(arm, it, run_dir, out_file))
            stage = stage_of(arm, it)
            runmap[rid] = {"arm": arm, "item": tid_for(it["name"]), "kind": it["kind"], "stage": stage}
            rows.append({"id": rid, "kind": "build", "stage": stage,
                         "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(out_file, REPO)})
    for stage in ("select-baseline", "select-candidate"):
        for p in specs.PROBES:
            sid = sid_for(stage, p["name"])
            out_file = os.path.join(a.out_dir, sid + ".json")
            pf = os.path.join(a.prompts_dir, sid + ".md")
            with open(pf, "w", encoding="utf-8") as f:
                f.write(router_prompt(p, stage, out_file))
            runmap[sid] = {"arm": "router", "item": tid_for("probe:" + p["name"]), "kind": "probe", "stage": stage}
            rows.append({"id": sid, "kind": "select", "stage": stage,
                         "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(out_file, REPO)})
    write_json(os.path.join(a.key_dir, "keys.json"), keys)
    write_json(os.path.join(a.key_dir, "runmap.json"), runmap)
    rows.sort(key=lambda r: r["id"])
    with open(a.manifest, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
