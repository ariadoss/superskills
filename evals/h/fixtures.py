"""Parse fixture markup (see specs.py) and materialize deterministic single-commit git repos."""
import os
import re
import shutil
import subprocess

MARK = re.compile(r"(\{\{([BAN]):(\w+)\}\})+\s*$")
ONE = re.compile(r"\{\{([BAN]):(\w+)\}\}")
KINDS = {"B": "planted", "A": "anchor", "N": "near_miss"}
GIT_ENV = {
    "GIT_AUTHOR_NAME": "fixture", "GIT_AUTHOR_EMAIL": "fixture@example.invalid",
    "GIT_COMMITTER_NAME": "fixture", "GIT_COMMITTER_EMAIL": "fixture@example.invalid",
    "GIT_AUTHOR_DATE": "2026-01-01T00:00:00Z", "GIT_COMMITTER_DATE": "2026-01-01T00:00:00Z",
}


def parse(text):
    """Return (base_text, after_text, markers) where markers are (kind, id, after_line)."""
    base, after, marks, adding = [], [], [], False
    for raw in text.split("\n")[:-1] if text.endswith("\n") else text.split("\n"):
        if raw == "@@+":
            adding = True
            continue
        if raw == "@@/":
            adding = False
            continue
        if raw.startswith("@@-"):
            base.append(raw[3:])
            continue
        m = MARK.search(raw)
        line = raw[:m.start()].rstrip() if m else raw
        if m:
            for kind, ident in ONE.findall(m.group(0)):
                marks.append((KINDS[kind], ident, len(after) + 1))
        after.append(line)
        if not adding:
            base.append(line)
    return "\n".join(base) + "\n", "\n".join(after) + "\n", marks


def split_files(files):
    base, after, marks = {}, {}, []
    for path, text in sorted(files.items()):
        b, a, m = parse(text)
        base[path], after[path] = b, a
        marks += [(k, i, path, ln) for k, i, ln in m]
    return base, after, marks


def _write(root, files):
    for path, text in files.items():
        full = os.path.join(root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


def _git(root, *args):
    env = dict(os.environ, **GIT_ENV, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    subprocess.run(["git", "-C", root, *args], check=True, env=env,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def _fresh(root, files):
    if os.path.exists(root):
        shutil.rmtree(root)
    os.makedirs(root)
    _git(root, "init", "-q", "--template=", "--initial-branch=main")
    _write(root, files)
    _git(root, "add", "-A")
    _git(root, "commit", "-q", "--no-gpg-sign", "-m", "initial")


def is_new(path, base, after):
    """A file wholly inside @@+ has an empty base: it is added by the change, absent from the commit."""
    return base[path] == "\n" and after[path] != "\n"


def materialize(root, base, after, description):
    """Review fixture: one base commit, the change left uncommitted, PR_DESCRIPTION.md untracked."""
    _fresh(root, {p: t for p, t in base.items() if not is_new(p, base, after)})
    _write(root, after)
    with open(os.path.join(root, "PR_DESCRIPTION.md"), "w", encoding="utf-8") as f:
        f.write("# Pull request\n\n" + description + "\n")


def materialize_plan(root, files):
    """Plan fixture: one commit holding the codebase and PLAN.md, nothing pending."""
    _fresh(root, files)
