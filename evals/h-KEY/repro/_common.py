"""Shared helper for the repro scripts: run a snippet inside a fixture tree, or inside its base commit."""
import os
import subprocess
import sys
import tempfile


def run(tree, code):
    """Run `code` with `tree` as the import root; return its stdout. Never writes bytecode into the tree."""
    p = subprocess.run([sys.executable, "-B", "-c", code], cwd=tree, capture_output=True, text=True)
    if p.returncode != 0:
        raise SystemExit("snippet failed in %s:\n%s" % (tree, p.stderr))
    return p.stdout


def base_tree(repo):
    """Extract the fixture's single commit (the base, before the change) into a temp dir."""
    d = tempfile.mkdtemp(prefix="h-base-")
    a = subprocess.run(["git", "-C", repo, "archive", "HEAD"], capture_output=True, check=True).stdout
    subprocess.run(["tar", "-x", "-C", d], input=a, check=True)
    return d


def repo_arg():
    if len(sys.argv) != 2 or not os.path.isdir(sys.argv[1]):
        raise SystemExit("usage: %s FIXTURE_REPO" % os.path.basename(sys.argv[0]))
    return sys.argv[1]


def expect(cond, msg):
    if not cond:
        raise SystemExit("repro failed: " + msg)
    print("ok: " + msg)
