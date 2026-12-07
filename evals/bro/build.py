#!/usr/bin/env python3
"""Build the bro experiment kit: fixture site, hidden key, server config, per-run prompts, manifest.

Deterministic, stdlib only. Arm driver texts (arms/) and task texts (tasks/) are pinned snapshots.
Writes the hidden key, run map and server config to --key-dir, which must live outside this folder.

Usage: build.py [--work-dir D] [--prompts-dir D] [--manifest F] [--out-dir D] [--key-dir D]
                [--port N] [--no-runs]   (--no-runs builds the site and keys only)
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fixtures  # noqa: E402

REPO = os.path.dirname(os.path.dirname(HERE))
SALT = "bro-2026-12-07"
USER = "demo"
PASS = "pw-" + hashlib.sha256((SALT + "|pw").encode()).hexdigest()[:6]
ARMS = {"chrome": "chrome-headless", "gstack": "gstack-browse", "bh": "browser-harness"}
BH_FIRST_PORT = 9300
PILOT = {("shots", "landing"), ("layout", "overlap"), ("layout", "clean-actions"),
         ("console", "exception"), ("console", "clean-log"), ("login", "bad-500")}
FORBIDDEN = ("feedback", "report_run", "uvx", "curl", "wget")
TIMEOUT_MIN = 20


def sha(*parts):
    return hashlib.sha256("|".join(parts).encode()).hexdigest()


def read(*parts):
    with open(os.path.join(HERE, *parts), encoding="utf-8") as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def pid_for(task, name):
    return "p" + sha(SALT, "page", task, name)[:8]


def rid_for(arm, task, name):
    return "r" + sha(SALT, "run", arm, task, name)[:10]


def build_pages():
    """Return (site files {relpath: text}, page key {pid: entry}, ordered page list [(task, name, pid)])."""
    site, key, order = {}, {}, []
    for name, html in sorted(fixtures.clean_pages().items()):
        pid = pid_for("shots", name)
        site["p/%s/index.html" % pid] = html
        key[pid] = {"task": "shots", "name": name, "planted": False, "widths": [1280, 768, 375]}
        order.append(("shots", name, pid))
    for name, (html, defect) in sorted(fixtures.layout_pages().items()):
        pid = pid_for("layout", name)
        site["p/%s/index.html" % pid] = html
        key[pid] = {"task": "layout", "name": name, "planted": defect is not None, "defect": defect}
        order.append(("layout", name, pid))
    for name, (html, expected) in sorted(fixtures.console_pages().items()):
        pid = pid_for("console", name)
        site["p/%s/index.html" % pid] = html
        key[pid] = {"task": "console", "name": name, "planted": expected is not None, "expected": expected}
        order.append(("console", name, pid))
    site["api/ok.json"] = fixtures.OK_JSON
    site["smoke/index.html"] = fixtures.clean_pages()["landing"]
    return site, key, order


def run_plan(order):
    """Every run: (rid, arm, task, name, page id or None for login)."""
    runs = []
    for arm in ARMS:
        for task, name, pid in order:
            runs.append((rid_for(arm, task, name), arm, task, name, pid))
        for kind in fixtures.LOGIN_KINDS:
            runs.append((rid_for(arm, "login", kind), arm, "login", kind, None))
    return runs


def driver_text(arm, rid):
    text = read("arms", {"chrome": "chrome.md", "gstack": "gstack.md", "bh": "bh.md"}[arm])
    return (text.replace("{{RUN_ID}}", rid))


def fill(text, **kw):
    for k, v in kw.items():
        text = text.replace("{{%s}}" % k, str(v))
    return text


OUT_SCHEMA = (
    '{"task": "%s", "driver_used": "%s", "commands_used": ["each distinct driver command or flag you ran"],\n'
    ' "result": %s,\n "notes": "one line, including anything that did not work"}')
RESULT_HINT = {"shots": '{"files": ["..."]}', "layout": '{"defects": [{"viewport": 375, "kind": "overflow", "description": "..."}]}',
               "console": '{"errors": [{"type": "exception", "message": "..."}]}', "login": '{"success": false, "evidence": "..."}'}


def run_prompt(arm, task, rid, url, work_dir, out_file, bh_index):
    run_dir = os.path.join(work_dir, "runs", rid)
    shots = os.path.join(run_dir, "shots")
    cdp = BH_FIRST_PORT + bh_index
    drv = fill(driver_text(arm, rid), BH_HOME=os.path.join(run_dir, "bh-home"),
               PROFILE=os.path.join(run_dir, "profile"), CDP_PORT=cdp)
    body = fill(read("tasks", task + ".md"), URL=url, SHOTS_DIR=shots, USER=USER, PASS=PASS)
    rules = (
        "Rules (the grader reads your answer file, the files you save, and the server log of which pages were requested):\n"
        "- Use only the browser driver described above for everything that touches the page. Do not use curl, wget, a "
        "scripting library that fetches pages, another browser, or any other tool to load or inspect the page. Reading "
        "a PNG with the Read tool and ordinary shell commands for your own files are fine.\n"
        "- Visit only %s and pages it links to on the same host. Do not open any other address.\n"
        "- Never run feedback, report_run or uvx, and never call a cloud API or use an API key.\n"
        "- Write files only inside %s (and the answer file named at the end). Do not read anything under evals/ or anywhere outside that directory and the "
        "driver's own documentation. Do not start servers. Do not edit or stage anything in the git repo.\n"
        "- In `driver_used` write exactly `%s`. In `commands_used` list the driver commands or flags you really ran.\n"
        "- Finish within %d minutes. A missing, empty or unparseable answer file counts as a failed run.\n"
        % (url.split("/", 3)[0] + "//" + url.split("/", 3)[2], run_dir, ARMS[arm], TIMEOUT_MIN))
    schema = OUT_SCHEMA % (task, ARMS[arm], RESULT_HINT[task])
    return ("You are testing a web page with the browser driver described below. Follow the driver notes and do the task.\n\n"
            "<driver>\n" + drv.rstrip("\n") + "\n</driver>\n\n" + body.rstrip("\n") + "\n\n" + rules + "\n"
            "Write your answer as one JSON object with this shape and nothing else in the file:\n" + schema + "\n\n"
            "Write the file " + out_file + " and reply only \"done\".\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work-dir", default=os.path.join(HERE, "work"))
    ap.add_argument("--prompts-dir", default=os.path.join(HERE, "prompts"))
    ap.add_argument("--manifest", default=os.path.join(HERE, "manifest.jsonl"))
    ap.add_argument("--out-dir", default=os.path.join(HERE, "out"))
    ap.add_argument("--key-dir", default=os.path.join(REPO, "evals", "bro-KEY"))
    ap.add_argument("--port", type=int, default=8731)
    ap.add_argument("--no-runs", action="store_true")
    a = ap.parse_args()
    if os.path.realpath(a.key_dir).startswith(os.path.realpath(HERE) + os.sep):
        raise SystemExit("key dir must not be inside the arm-visible folder")
    site, pages, order = build_pages()
    runs = run_plan(order)
    err500 = []
    for rid, arm, task, name, pid in runs:
        if task == "login":
            for kind, html in fixtures.login_pages(rid).items():
                if kind == name:
                    site["l/%s/index.html" % rid] = html
            if name == "bad-500":
                err500.append(rid)
    site_dir = os.path.join(a.work_dir, "site")
    if os.path.exists(site_dir):
        shutil.rmtree(site_dir)
    for rel, text in sorted(site.items()):
        write(os.path.join(site_dir, rel), text)
    h = hashlib.sha256()
    for rel in sorted(site):
        h.update(rel.encode() + b"\0" + site[rel].encode() + b"\0")
    base = "http://127.0.0.1:%d" % a.port
    runmap = {}
    bh_index = 0
    for rid, arm, task, name, pid in runs:
        runmap[rid] = {"arm": arm, "task": task, "name": name, "page": pid,
                       "stage": "pilot" if (task, name) in PILOT else "main",
                       "url": "%s/%s/%s/" % (base, "l" if task == "login" else "p", rid if task == "login" else pid)}
    keys = {"pages": pages, "site_sha256": h.hexdigest(),
            "login": {rid: {"kind": m["name"], "works": m["name"].startswith("ok-")} for rid, m in runmap.items() if m["task"] == "login"}}
    os.makedirs(a.key_dir, exist_ok=True)
    for fname, obj in (("keys.json", keys), ("runmap.json", runmap),
                       ("server.json", {"user": USER, "pass": PASS, "err500": sorted(err500)})):
        write(os.path.join(a.key_dir, fname), json.dumps(obj, indent=1, sort_keys=True) + "\n")
    if a.no_runs:
        print(len(runmap))
        return
    os.makedirs(a.prompts_dir, exist_ok=True)
    rows = []
    for rid, arm, task, name, pid in sorted(runs):
        m = runmap[rid]
        out_file = os.path.join(a.out_dir, rid + ".json")
        pf = os.path.join(a.prompts_dir, rid + ".md")
        idx = 0
        if arm == "bh":
            idx = sorted(r for r, x in runmap.items() if x["arm"] == "bh").index(rid)
        write(pf, run_prompt(arm, task, rid, m["url"], a.work_dir, out_file, idx))
        rows.append({"id": rid, "prompt_file": os.path.relpath(pf, REPO), "out_file": os.path.relpath(out_file, REPO)})
    rows.sort(key=lambda r: r["id"])
    write(a.manifest, "".join(json.dumps(r, sort_keys=True) + "\n" for r in rows))
    print(len(rows))


if __name__ == "__main__":
    main()
