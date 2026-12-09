#!/usr/bin/env python3
"""Controller helper for hb runs. The controller runs these; arms never do.

  ctl.py serve RID              start http.server on 127.0.0.1:<port> for a browser run, from work/runs/RID
  ctl.py stop RID               stop that server
  ctl.py qa-setup RID           build a fresh qa-full fixture repo at /private/tmp/hb-runs/RID/repo
  ctl.py usage RID TRANSCRIPT --status ok|timeout|error [--tokens N] [--tool-uses N] [--duration-ms N]
                                read the run's transcript (plus nested sub-agent transcripts beside it),
                                record flags, browser evidence, served-tree check, invoked checks and the
                                qa-full grader line; appends one row to out/usage.jsonl

Reads the run map from --key-dir (default evals/hb-KEY).
"""
import argparse
import json
import os
import signal
import subprocess
import sys
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build  # noqa: E402
import lib  # noqa: E402

REPO = build.REPO
QA_ROOT = "/private/tmp/hb-runs/"
LIBDIR = os.path.join(REPO, "evals", "_lib")


def load(key_dir, name):
    with open(os.path.join(key_dir, name), encoding="utf-8") as f:
        return json.load(f)


def run_of(key_dir, rid):
    runmap = load(key_dir, "runmap.json")
    if rid not in runmap:
        raise SystemExit("unknown run id: " + rid)
    return runmap[rid]


def pidfile(work, rid):
    return os.path.join(work, "pids", rid + ".pid")


def serve(a):
    r = run_of(a.key_dir, a.rid)
    if r["cell"] != "browser":
        raise SystemExit("serve: not a browser run")
    d = os.path.join(a.work_dir, "runs", a.rid)
    if not os.path.isdir(d):
        raise SystemExit("serve: no served copy at %s (run build.py)" % d)
    os.makedirs(os.path.dirname(pidfile(a.work_dir, a.rid)), exist_ok=True)
    p = subprocess.Popen([sys.executable, "-m", "http.server", str(r["port"]), "--bind", "127.0.0.1",
                          "--directory", d], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
    with open(pidfile(a.work_dir, a.rid), "w") as f:
        f.write(str(p.pid))
    for _ in range(50):
        try:
            urllib.request.urlopen(r["url"], timeout=1).read()
            print(r["url"])
            return
        except OSError:
            time.sleep(0.1)
    raise SystemExit("serve: server did not answer at " + r["url"])


def stop(a):
    pf = pidfile(a.work_dir, a.rid)
    if not os.path.exists(pf):
        print("no server recorded for " + a.rid)
        return
    with open(pf) as f:
        pid = int(f.read().strip())
    try:
        os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    os.remove(pf)
    print("stopped " + a.rid)


def qa_dir(rid, root=QA_ROOT):
    """The fixture dir for a qa-full run; refuses anything that would not sit under the qa root."""
    d = os.path.realpath(os.path.join(root, rid, "repo"))
    base = os.path.realpath(root) + os.sep
    if not rid.startswith("r") or "/" in rid or ".." in rid or not d.startswith(base):
        raise SystemExit("qa-setup: refusing path " + d)
    return d


def qa_setup(a):
    r = run_of(a.key_dir, a.rid)
    if r["cell"] != "qafull":
        raise SystemExit("qa-setup: not a qa-full run")
    k = load(a.key_dir, "keys.json")[r["fixture"]]
    d = qa_dir(a.rid, a.qa_root)
    if d != os.path.realpath(r["fixture_dir"]) and a.qa_root == QA_ROOT:
        raise SystemExit("qa-setup: run map names a different dir: " + r["fixture_dir"])
    os.makedirs(os.path.dirname(d), exist_ok=True)
    subprocess.run(["bash", os.path.join(LIBDIR, k["script"]), d], check=True)
    print(d)


def served_tree(d):
    files = {}
    for root, _, names in os.walk(d):
        for n in names:
            p = os.path.join(root, n)
            with open(p, encoding="utf-8", errors="replace") as f:
                files[os.path.relpath(p, d)] = f.read()
    return files


def strip_prefix(name):
    return name.split(":")[-1]


def usage(a):
    r = run_of(a.key_dir, a.rid)
    keys = load(a.key_dir, "keys.json")
    paths = lib.with_nested(a.transcript) if os.path.exists(a.transcript) else []
    main_calls = lib.tool_calls(paths[0]) if paths else []
    all_calls = [c for p in paths for c in lib.tool_calls(p)]
    row = {"id": a.rid, "status": a.status, "tokens": a.tokens, "tool_uses": a.tool_uses,
           "duration_ms": a.duration_ms, "transcripts": paths}
    if r["cell"] == "browser":
        row["flags"] = lib.flags(main_calls)
        row["browser_loaded"] = lib.browser_loaded(main_calls, r["url"])
        row["evidence"] = lib.defect_evidence(main_calls)
        d = os.path.join(a.work_dir, "runs", a.rid)
        row["tree_changed"] = (not os.path.isdir(d)) or build.tree_sha(served_tree(d)) != keys[r["fixture"]]["tree_sha256"]
    else:
        row["flags"] = lib.flags(all_calls)
        grade = ""
        if paths and os.path.isdir(r["fixture_dir"]):
            grade = subprocess.run(["bash", os.path.join(LIBDIR, "qa-full-grade.sh"), r["fixture_dir"]] + paths,
                                   capture_output=True, text=True).stdout.strip()
        row["grade"] = grade
        inv = ""
        for part in grade.split():
            if part.startswith("invoked="):
                inv = part[len("invoked="):]
        row["invoked"] = sorted(set(strip_prefix(s) for s in inv.split(",") if s))
    os.makedirs(a.out_dir, exist_ok=True)
    with open(os.path.join(a.out_dir, "usage.jsonl"), "a", encoding="utf-8") as f:
        f.write(json.dumps(row, sort_keys=True) + "\n")
    print(json.dumps(row, sort_keys=True))


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "hb-KEY"))
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--qa-root", default=QA_ROOT)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for c in ("serve", "stop", "qa-setup"):
        sub.add_parser(c).add_argument("rid")
    u = sub.add_parser("usage")
    u.add_argument("rid")
    u.add_argument("transcript")
    u.add_argument("--status", required=True, choices=("ok", "timeout", "error"))
    u.add_argument("--tokens", type=int)
    u.add_argument("--tool-uses", type=int)
    u.add_argument("--duration-ms", type=int)
    a = ap.parse_args(argv)
    {"serve": serve, "stop": stop, "qa-setup": qa_setup, "usage": usage}[a.cmd](a)


if __name__ == "__main__":
    main()
