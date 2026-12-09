#!/usr/bin/env python3
"""Pinned arm snapshots for hb: write the native qa-full arm from a fixed git commit, pin the native /qa
draft when the controller says so, record and check sha256 sums.

  snapshots.py native          rewrite arms/native/qa-full/ from NATIVE_COMMIT (git show, never the working tree)
  snapshots.py pin-native-qa   copy evals/h/arms/native/qa/ to arms/native/qa/ and rewrite arms/native/UPSTREAM sums
                               (run once by the controller, right before the first native browser run)
  snapshots.py sums ARM        rewrite the sha256 list in arms/ARM/UPSTREAM from the files on disk
  snapshots.py check           every arm's files match its UPSTREAM sums, and native qa-full matches git

The gstack tree is copied once (see its UPSTREAM) and never regenerated here: the live install moves,
so its sums are the pin. The native /qa draft is written by someone else and is not read or hashed at
build time; pin-native-qa freezes whatever is there when the browser cell starts.
"""
import hashlib
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ARMS = os.path.join(HERE, "arms")
NATIVE_COMMIT = "6ad6654bbe94b6973de8c7f1d6272fc3c1ff2d57"
NATIVE_QA_SRC = os.path.join(REPO, "evals", "h", "arms", "native", "qa")
SUMS = "files (sha256):"


def git(*args):
    return subprocess.run(["git", "-C", REPO] + list(args), check=True, capture_output=True).stdout.decode("utf-8")


def native_map():
    """(path under arms/native, source path at NATIVE_COMMIT) for every file of skills/qa-full."""
    names = git("ls-tree", "-r", "--name-only", NATIVE_COMMIT, "skills/qa-full").split()
    return [("qa-full/" + n[len("skills/qa-full/"):], n) for n in sorted(names)]


def native_expected():
    return {dest: git("show", NATIVE_COMMIT + ":" + src) for dest, src in native_map()}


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


def write_sums(arm, head=None):
    old, _ = read_upstream(arm)
    root = os.path.join(ARMS, arm)
    body = "".join("%s  %s\n" % (sha256(os.path.join(root, rel)), rel) for rel in arm_files(arm))
    with open(os.path.join(root, "UPSTREAM"), "w", encoding="utf-8") as f:
        f.write((head if head is not None else old) + SUMS + "\n" + body)


def write_native():
    for dest, text in native_expected().items():
        full = os.path.join(ARMS, "native", dest)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


def pin_native_qa(src=NATIVE_QA_SRC):
    if not os.path.isfile(os.path.join(src, "SKILL.md")):
        raise SystemExit("pin-native-qa: no SKILL.md under " + src)
    dest = os.path.join(ARMS, "native", "qa")
    if os.path.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(src, dest, ignore=shutil.ignore_patterns("__pycache__", ".DS_Store"))
    head, _ = read_upstream("native")
    head = "\n".join(l for l in head.splitlines() if not l.startswith("qa pinned:")) + "\n"
    try:
        commit = git("rev-parse", "HEAD").strip()
        dirty = git("status", "--porcelain", "--", os.path.relpath(src, REPO)).strip()
    except subprocess.CalledProcessError:
        commit, dirty = "unknown", ""
    head += "qa pinned: copied from %s at repo HEAD %s%s\n" % (
        os.path.relpath(src, REPO), commit, " (draft had uncommitted changes)" if dirty else "")
    write_sums("native", head)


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
    elif argv[:1] == ["pin-native-qa"]:
        pin_native_qa(argv[1] if len(argv) > 1 else NATIVE_QA_SRC)
    elif argv[:1] == ["sums"] and len(argv) == 2:
        write_sums(argv[1])
    elif argv[:1] == ["check"]:
        sys.exit(check())
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
