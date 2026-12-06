#!/usr/bin/env python3
"""Build every prompt file and manifest.jsonl for plan 1's E-0 and E-1.

Deterministic, stdlib only. Reads the committed case, wording and judge files,
never the KEY directory. Usage: build.py [--prompts-dir DIR] [--manifest FILE]
"""
import argparse
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ARM_FILE = os.path.join(REPO, "skills", "eval", "SKILL.md")
INSERT_BEFORE = "## Report"
RULE = "Do not read any other file under evals/. Do not run commands or call tools other than writing your answer file."


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def neutralise(text):
    return text.replace("<", "&lt;").replace(">", "&gt;")


def arm_text(wording_file):
    base = open(ARM_FILE, encoding="utf-8").read()
    if wording_file is None:
        return base
    extra = read("wording", wording_file).rstrip("\n")
    i = base.index("\n" + INSERT_BEFORE)
    return base[: i + 1] + extra + "\n\n" + base[i + 1:]


def fill(template, values):
    for k, v in values.items():
        template = template.replace("{{" + k + "}}", v)
    return template


def wrap(body, out_file):
    return body.rstrip("\n") + "\n\nWrite your complete answer to " + out_file + " and reply only \"done\". " + RULE + "\n"


def e0_prompt(arm, case, out_file):
    skill = arm_text("e0a-confound-rule.md" if arm == "new" else None)
    body = ("You are an assistant with the /eval skill below loaded. Follow it where it applies.\n\n"
            "<eval_skill>\n" + skill + "\n</eval_skill>\n\nThe user writes:\n\n" + case["message"] + "\n\n" + case["task"])
    return wrap(body, out_file)


def e1_prompt(arm, case, out_file):
    skill = arm_text("e1-grading-rules.md" if arm == "new" else None)
    dims = "\n".join("- " + d["name"] + ": " + d["definition"] for d in case["dimensions"])
    runs = "\n\n".join(
        "[" + r["run_id"] + "]\nRequest: " + r["request"] + "\nFinal message: " + r["final_message"]
        + "\nEnd state: " + (r["artifact"] or "(none)") for r in case["runs"])
    body = ("You are acting as the grader in an evaluation. Grade the way the /eval skill below says to.\n\n"
            "<eval_skill>\n" + skill + "\n</eval_skill>\n\nDimensions:\n" + dims + "\n\nRun records:\n\n" + runs
            + "\n\n" + case["task"])
    return wrap(body, out_file)


def before_prompt(item, out_file):
    tpl = read("judges", "e0-hardening-before.md")
    return wrap(fill(tpl, {"criterion": item["criterion"], "response": item["response"]}), out_file)


def after_prompt(item, claim, out_file):
    tpl = read("judges", "e0-hardening-after.md")
    vals = {"criterion": item["criterion"], "claim_id": claim["id"], "claim_name": claim["name"],
            "claim": claim["claim"], "counts": claim["counts"], "does_not_count": claim["does_not_count"]}
    # submission last, so no other placeholder can be filled from inside it
    body = fill(tpl, vals).replace("{{submission}}", neutralise(item["response"]))
    return wrap(body, out_file)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    a = ap.parse_args()
    os.makedirs(a.prompts_dir, exist_ok=True)
    e0 = json.loads(read("cases", "e0-cases.json"))
    e1 = json.loads(read("cases", "e1-cases.json"))
    judge = json.loads(read("cases", "judge-set.json"))
    rows = []

    def emit(rid, exp, arm, case, text):
        pf = os.path.join(a.prompts_dir, rid + ".md")
        of = os.path.join(a.out_dir, rid + ".json")
        with open(pf, "w", encoding="utf-8") as f:
            f.write(text.replace("@@OUT@@", of))
        rows.append({"id": rid, "experiment": exp, "arm": arm, "case": case,
                     "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(of, REPO)})

    OUT = "@@OUT@@"
    for c in e0:
        for arm in ("old", "new"):
            emit("e0-%s-%s" % (arm, c["id"]), "e0-confound", arm, c["id"], e0_prompt(arm, c, OUT))
    for it in judge:
        emit("e0j-before-" + it["id"], "e0-judge", "before", it["id"], before_prompt(it, OUT))
        for cl in it["claims"]:
            emit("e0j-after-%s-%s" % (it["id"], cl["id"]), "e0-judge", "after", it["id"] + ":" + cl["id"], after_prompt(it, cl, OUT))
    for c in e1:
        for arm in ("old", "new"):
            emit("e1-%s-%s" % (arm, c["id"]), "e1-grading", arm, c["id"], e1_prompt(arm, c, OUT))
    with open(a.manifest, "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


if __name__ == "__main__":
    main()
