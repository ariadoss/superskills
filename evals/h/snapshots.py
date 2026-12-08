#!/usr/bin/env python3
"""Pinned arm snapshots: write the native arm from a fixed git commit, record and check sha256 sums.

  snapshots.py native        rewrite arms/native/ from NATIVE_COMMIT (git show, never the working tree)
  snapshots.py sums ARM      rewrite the sha256 list in arms/ARM/UPSTREAM from the files on disk
  snapshots.py check         every arm's files match its UPSTREAM sums, and native matches git

The gstack and omc trees are copied once (see each UPSTREAM) and never regenerated here: the live
gstack install moves and the omc clone is a throwaway, so their sums are the pin.
"""
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ARMS = os.path.join(HERE, "arms")
NATIVE_COMMIT = "88882d789f9c801cd0a2b1672d42bb6d8d9b3ce0"
STRIP = ("## Shared preamble (load first)", "## Preamble (after scope gate)")
SUMS = "files (sha256):"


def strip_preamble(text):
    """Drop each STRIP section: from its heading line up to the next '## ' heading."""
    lines = text.split("\n")
    for head in STRIP:
        if head not in lines:
            raise SystemExit("strip_preamble: heading not found: " + head)
        i = lines.index(head)
        j = i + 1
        while j < len(lines) and not lines[j].startswith("## "):
            j += 1
        lines = lines[:i] + lines[j:]
    return "\n".join(lines)


# (path under arms/native, source path at NATIVE_COMMIT, transform or None)
NATIVE_MAP = [
    ("basic-review/SKILL.md", "skills/basic-review/SKILL.md", None),
    ("basic-review/checklist.md", "skills/basic-review/checklist.md", None),
    ("ENGINEERING_STANDARDS.md", "ENGINEERING_STANDARDS.md", None),
    ("plan-eng-review/SKILL.md", "skills/plan-eng-review/SKILL.md", strip_preamble),
    ("plan-eng-review/sections/review-sections.md", "vendor/gstack/plan-eng-review/sections/review-sections.md", None),
]


def git_show(path):
    return subprocess.run(["git", "-C", REPO, "show", NATIVE_COMMIT + ":" + path], check=True,
                          capture_output=True).stdout.decode("utf-8")


def native_expected():
    return {dest: (fn(git_show(src)) if fn else git_show(src)) for dest, src, fn in NATIVE_MAP}


def sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def arm_files(arm):
    root = os.path.join(ARMS, arm)
    out = []
    for d, _, names in os.walk(root):
        for n in names:
            rel = os.path.relpath(os.path.join(d, n), root)
            if rel != "UPSTREAM":
                out.append(rel)
    return sorted(out)


def read_upstream(arm):
    with open(os.path.join(ARMS, arm, "UPSTREAM"), encoding="utf-8") as f:
        text = f.read()
    head, _, tail = text.partition(SUMS + "\n")
    sums = {}
    for line in tail.splitlines():
        if line.strip():
            h, rel = line.split("  ", 1)
            sums[rel] = h
    return head, sums


def write_sums(arm):
    head, _ = read_upstream(arm)
    root = os.path.join(ARMS, arm)
    body = "".join("%s  %s\n" % (sha256(os.path.join(root, rel)), rel) for rel in arm_files(arm))
    with open(os.path.join(root, "UPSTREAM"), "w", encoding="utf-8") as f:
        f.write(head + SUMS + "\n" + body)


def write_native():
    for dest, text in native_expected().items():
        full = os.path.join(ARMS, "native", dest)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


def check():
    bad = []
    for arm in sorted(os.listdir(ARMS)):
        if not os.path.isdir(os.path.join(ARMS, arm)):
            continue
        _, sums = read_upstream(arm)
        files = arm_files(arm)
        if sorted(sums) != files:
            bad.append("%s: file list differs from UPSTREAM" % arm)
        for rel in files:
            if sums.get(rel) != sha256(os.path.join(ARMS, arm, rel)):
                bad.append("%s/%s: sha256 differs from UPSTREAM" % (arm, rel))
    for dest, text in native_expected().items():
        with open(os.path.join(ARMS, "native", dest), encoding="utf-8") as f:
            if f.read() != text:
                bad.append("native/%s: differs from git %s" % (dest, NATIVE_COMMIT[:10]))
    for b in bad:
        print(b)
    return 1 if bad else 0


def main(argv):
    if argv[:1] == ["native"]:
        write_native()
    elif argv[:1] == ["sums"] and len(argv) == 2:
        write_sums(argv[1])
    elif argv[:1] == ["check"]:
        sys.exit(check())
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
