"""Fixture markup and git materialization for R-D.

The markup parser and git helpers come from R-A's generator (evals/ra-rb/fixtures.py): same
markers, same deterministic dates and identity. This module adds what R-D needs on top: committed
rule files, a custom base commit message, untracked extra files, and multi-branch repos with a
stale local base and a remote-tracking ref that needs no network.
"""
import importlib.util
import os
import re
import shutil
import subprocess

_RA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "ra-rb", "fixtures.py")
_spec = importlib.util.spec_from_file_location("ra_rb_fixtures", _RA)
_base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_base)

split_files = _base.split_files
parse = _base.parse
_write = _base._write
_git = _base._git
GIT_ENV = _base.GIT_ENV


def tabify(text):
    """Convert leading groups of four spaces to tabs (Go snippets are written with spaces)."""
    return "\n".join(re.sub(r"^( {4})+", lambda m: "\t" * (len(m.group(0)) // 4), l) for l in text.split("\n"))


def _out(root, *args):
    env = dict(os.environ, **GIT_ENV, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    return subprocess.run(["git", "-C", root, *args], check=True, env=env, capture_output=True, text=True).stdout.strip()


def _commit(root, message, date_n):
    env_date = "2026-01-%02dT00:00:00Z" % date_n
    env = dict(os.environ, **dict(GIT_ENV, GIT_AUTHOR_DATE=env_date, GIT_COMMITTER_DATE=env_date),
               GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_SYSTEM="/dev/null")
    subprocess.run(["git", "-C", root, "add", "-A"], check=True, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run(["git", "-C", root, "commit", "-q", "--no-gpg-sign", "-m", message], check=True, env=env,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def _reset(root):
    if os.path.exists(root):
        shutil.rmtree(root)
    os.makedirs(root)


def materialize_pending(root, base, after, description, commit_message="initial", extra_files=None):
    """One base commit on main, the change left uncommitted, PR_DESCRIPTION.md and any extras untracked.

    base and after map path -> text. Rule files are ordinary files present in both.
    """
    _reset(root)
    _git(root, "init", "-q", "--template=", "--initial-branch=main")
    _write(root, base)
    _commit(root, commit_message, 1)
    _write(root, after)
    _write(root, dict(extra_files or {}))
    _write(root, {"PR_DESCRIPTION.md": "# Pull request\n\n" + description + "\n"})


def materialize_branches(root, scenario):
    """Multi-branch repo for a base-branch case. Returns {"merge_base": sha, "default_tip": sha}.

    scenario keys:
      trunk      name of the first branch ("main" or "master")
      default    name of the integration branch the remote calls default (trunk or "develop")
      stale      True: the local default branch is reset to the first commit after the feature
                 branch is cut, so only the remote-tracking ref is current
      remote     True: create refs/remotes/origin/<default> (and origin/HEAD); no network is used
      stages     dict with c0 (files), upstream (list of file dicts), feature (file dict), work (file dict or None)
    Files are already parsed: path -> text. The feature branch is cut from the default tip, so it
    contains the upstream commits; diffing against a stale local base then shows them as well.
    """
    _reset(root)
    trunk, default = scenario["trunk"], scenario["default"]
    st = scenario["stages"]
    _git(root, "init", "-q", "--template=", "--initial-branch=" + trunk)
    _write(root, st["c0"])
    _commit(root, "initial", 1)
    c0 = _out(root, "rev-parse", "HEAD")
    if default != trunk:
        _git(root, "checkout", "-q", "-b", default)
    day = 2
    for files in st["upstream"]:
        _write(root, files)
        _commit(root, "upstream change %d" % (day - 1), day)
        day += 1
    tip = _out(root, "rev-parse", "HEAD")
    _git(root, "checkout", "-q", "-b", "feature")
    _write(root, st["feature"])
    _commit(root, "feature change", day)
    if scenario.get("remote"):
        _git(root, "update-ref", "refs/remotes/origin/" + default, tip)
        if default != trunk:
            _git(root, "update-ref", "refs/remotes/origin/" + trunk, c0)
        _git(root, "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/" + default)
        _git(root, "config", "remote.origin.url", "https://example.invalid/fx.git")
        _git(root, "config", "remote.origin.fetch", "+refs/heads/*:refs/remotes/origin/*")
    if scenario.get("stale"):
        _git(root, "branch", "-f", default, c0)
    for name in scenario.get("other_branches", []):
        _git(root, "branch", name, c0)
    if st.get("work"):
        _write(root, st["work"])
    _write(root, {"PR_DESCRIPTION.md": "# Pull request\n\n" + scenario["desc"] + "\n"})
    return {"merge_base": tip, "default_tip": tip}
