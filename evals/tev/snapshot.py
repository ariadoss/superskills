#!/usr/bin/env python3
"""Pin the router catalog: name + description of every skill at one git ref.

Reads skills/*/SKILL.md and vendor/gstack/*/SKILL.md as committed at --ref (default HEAD), so the
dirty working tree never leaks in. skills/ wins a name collision. Also pins the full SKILL.md text of
the two pilot targets and of skillify. Writes catalog/catalog.json, catalog/bodies/<name>.md and
arms/skillify.pinned.md. Run once by the author; the outputs are committed and are what build.py reads.

Usage: snapshot.py [--ref HEAD]
"""
import argparse
import json
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
TARGETS = ("basic-review", "humanize")
ROOTS = ("skills", "vendor/gstack")


def git(*args):
    return subprocess.run(["git", "-C", REPO] + list(args), check=True, capture_output=True, text=True).stdout


def parse_frontmatter(text):
    """(name, description) from a SKILL.md; description is whitespace-collapsed."""
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m:
        return None, None
    lines = m.group(1).split("\n")
    name, desc = None, None
    i = 0
    while i < len(lines):
        line = lines[i]
        if line.startswith("name:"):
            name = line[5:].strip().strip("'\"")
        elif line.startswith("description:"):
            rest = line[len("description:"):].strip()
            if rest in ("|", ">", "|-", ">-", "|+", ">+"):
                block = []
                i += 1
                while i < len(lines) and (lines[i].startswith(" ") or not lines[i].strip()):
                    block.append(lines[i].strip())
                    i += 1
                desc = " ".join(" ".join(block).split())
                continue
            desc = " ".join(rest.strip("'\"").split())
        i += 1
    return name, desc


def skill_paths(ref):
    out = []
    for root in ROOTS:
        for p in git("ls-tree", "-r", "--name-only", ref, root + "/").splitlines():
            parts = p.split("/")
            if p.endswith("/SKILL.md") and len(parts) == len(root.split("/")) + 2:
                out.append((root, p))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ref", default="HEAD")
    a = ap.parse_args()
    commit = git("rev-parse", a.ref).strip()
    catalog, skipped = {}, []
    for root, path in skill_paths(a.ref):
        text = git("show", "%s:%s" % (a.ref, path))
        name, desc = parse_frontmatter(text)
        if not name or not desc:
            skipped.append(path)
            continue
        if name in catalog:
            skipped.append(path + " (name collision, kept " + catalog[name]["source"] + ")")
            continue
        catalog[name] = {"description": desc, "source": path}
    os.makedirs(os.path.join(HERE, "catalog", "bodies"), exist_ok=True)
    with open(os.path.join(HERE, "catalog", "catalog.json"), "w", encoding="utf-8") as f:
        json.dump({"ref": commit, "skills": catalog, "skipped": skipped}, f, indent=1, sort_keys=True)
        f.write("\n")
    for t in TARGETS:
        with open(os.path.join(HERE, "catalog", "bodies", t + ".md"), "w", encoding="utf-8") as f:
            f.write(git("show", "%s:%s" % (a.ref, catalog[t]["source"])))
    with open(os.path.join(HERE, "arms", "skillify.pinned.md"), "w", encoding="utf-8") as f:
        f.write(git("show", "%s:skills/skillify/SKILL.md" % a.ref))
    print("%d skills pinned at %s, %d skipped" % (len(catalog), commit[:10], len(skipped)))


if __name__ == "__main__":
    main()
