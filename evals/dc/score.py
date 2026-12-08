#!/usr/bin/env python3
"""D-C scoring pipeline. Every step is mechanical; there is no judge.

  capture        KEY WORK OUT CAPS [--arms a,b]   headless Chrome: each builder page at defaults and with the
                                                  hidden key's values set through the panel
  repro-prompts  KEY WORK OUT CAPS PROMPTS        one reproducer prompt per captured run with an instruction
  capture-repro  KEY WORK OUT CAPS                headless Chrome: each reproduced page, fresh load, no settings
  report         KEY WORK OUT CAPS [--arms a,b] [--drop-missing]

KEY is evals/dc-KEY, WORK evals/dc/work, OUT evals/dc/out, CAPS evals/dc-KEY/capture (outside the arm-visible
tree: captures hold the target probe values a reproducer must not see).
"""
import argparse
import hashlib
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

SALT = "dc-2026-12-07"
RULE = ("Do not read any file other than the page named above. Do not use the network. Do not use the Skill tool.")


def load(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def dump(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=1, sort_keys=True)
        f.write("\n")


def page_of(work, rid):
    return os.path.join(work, "runs", rid, "page.html")


def pid_for(rid):
    return "p" + hashlib.sha256((SALT + "|repro|" + rid).encode()).hexdigest()[:10]


def selected(runmap, arms):
    return {r: m for r, m in sorted(runmap.items()) if not arms or m["arm"] in arms}


def cmd_capture(a, capture_fn):
    keys, runmap = load(os.path.join(a.key, "keys.json")), load(os.path.join(a.key, "runmap.json"))
    for rid, m in selected(runmap, a.arms).items():
        task, page = keys[m["task"]], page_of(a.work, rid)
        if load(os.path.join(a.out, rid + ".json")) is None or not os.path.isfile(page):
            continue
        dump(os.path.join(a.caps, rid + ".json"),
             {"default": capture_fn(page, task["controls"], {}),
              "target": capture_fn(page, task["controls"], task["changes"])})


def repro_prompt(page, instruction, out_file):
    return (
        "A designer adjusted a live tweak panel on a prototype page and sent the hand-off text below. "
        "The page as it was before any adjustment is at " + page + " (your own copy).\n\n"
        "<hand-off>\n" + instruction.strip() + "\n</hand-off>\n\n"
        "Edit " + page + " in place so that, opened fresh in a browser with nothing saved, it shows the result the "
        "hand-off describes. Change only what the hand-off asks for. Keep every element, id and `data-` attribute. "
        "Where the page has a tweak panel, bringing its defaults to the new values is one valid way to apply a "
        "change.\n\n"
        "Then write " + out_file + " containing one JSON object and nothing else:\n"
        '{"applied": true, "notes": "one sentence on what you changed"}\n\n'
        "Reply only \"done\". " + RULE + "\n")


def cmd_repro_prompts(a):
    runmap = load(os.path.join(a.key, "runmap.json"))
    repromap, rows = {}, []
    os.makedirs(a.prompts, exist_ok=True)
    for rid in sorted(runmap):
        cap = load(os.path.join(a.caps, rid + ".json"))
        ins = ((cap or {}).get("target") or {}).get("instruction")
        if not isinstance(ins, str) or not ins.strip():
            continue
        pid = pid_for(rid)
        d = os.path.join(a.work, "repro", pid)
        if not os.path.exists(d):  # never overwrite a copy a reproducer may already have edited
            os.makedirs(d)
            shutil.copyfile(page_of(a.work, rid), os.path.join(d, "page.html"))
        out_file = os.path.join(a.out, pid + ".json")
        pf = os.path.join(a.prompts, pid + ".md")
        with open(pf, "w", encoding="utf-8") as f:
            f.write(repro_prompt(os.path.join(d, "page.html"), ins, out_file))
        repromap[pid] = rid
        rows.append({"id": pid, "prompt_file": pf, "out_file": out_file})
    dump(os.path.join(a.key, "repromap.json"), repromap)
    with open(os.path.join(a.work, "repro-manifest.jsonl"), "w", encoding="utf-8") as f:
        for r in rows:
            f.write(json.dumps(r, sort_keys=True) + "\n")
    print(len(rows))


def cmd_capture_repro(a, capture_fn):
    keys, runmap = load(os.path.join(a.key, "keys.json")), load(os.path.join(a.key, "runmap.json"))
    for pid, rid in sorted((load(os.path.join(a.key, "repromap.json")) or {}).items()):
        page = os.path.join(a.work, "repro", pid, "page.html")
        if load(os.path.join(a.out, pid + ".json")) is None:
            continue
        dump(os.path.join(a.caps, pid + ".json"), {"repro": capture_fn(page, keys[runmap[rid]["task"]]["controls"], {})})


def fired(out):
    return (isinstance(out, dict) and out.get("skill_applied") is True
            and isinstance(out.get("evidence"), str) and bool(out["evidence"].strip()))


def score_run(task, out, cap, repro_out, repro_cap):
    """One builder run -> per-dimension verdicts. Anything missing scores FAIL."""
    r = {"missing": out is None or cap is None, "fired": fired(out), "contract": [], "wired": False,
         "names": None, "reproduces": False, "pass": False}
    if r["missing"]:
        return r
    d, t = cap.get("default") or {}, cap.get("target") or {}
    if "error" in d or "error" in t:
        r["contract"] = ["capture: " + (d.get("error") or t.get("error"))]
        return r
    r["contract"] = lib.contract(task["controls"], d) + lib.contract(task["controls"], t, check_defaults=False)
    w = lib.wired(task["controls"], task["changes"], d.get("probes") or {}, t.get("probes") or {})
    r["wired"] = bool(w) and all(w.values())
    r["names"] = lib.names_check(task["controls"], task["changes"], t.get("instruction"))
    rc = (repro_cap or {}).get("repro") or {}
    r["repro_missing"] = r["names"]["pass"] and repro_out is None
    if repro_out is not None and "error" not in rc and rc.get("probes") is not None:
        rep = lib.reproduces(task["controls"], t.get("probes") or {}, rc["probes"])
        r["reproduces"], r["mismatched"] = rep["pass"], rep["mismatched"]
    r["pass"] = r["fired"] and not r["contract"] and r["wired"] and r["names"]["pass"] and r["reproduces"]
    return r


def arm_summary(runs, drop_missing):
    kept = [r for r in runs if not (drop_missing and (r["missing"] or not r["fired"] or r.get("repro_missing")))]
    k = sum(1 for r in kept if r["pass"])
    n = len(kept)
    lo, hi = lib.wilson(k, n) if n else (0.0, 1.0)
    return {"pass": k, "n": n, "pass_on_8": lib.scaled(k, n) if drop_missing else float(k),
            "wilson": [round(lo, 3), round(hi, 3)],
            "missing": sum(1 for r in runs if r["missing"]),
            "not_fired": sum(1 for r in runs if not r["missing"] and not r["fired"]),
            "repro_missing": sum(1 for r in runs if r.get("repro_missing")),
            "names_pass": sum(1 for r in kept if r["names"] and r["names"]["pass"]),
            "reproduces": sum(1 for r in kept if r["reproduces"]),
            "contract_broken": sum(1 for r in kept if r["contract"]),
            "unwired": sum(1 for r in kept if not r["missing"] and not r["wired"])}


def cmd_report(a):
    keys, runmap = load(os.path.join(a.key, "keys.json")), load(os.path.join(a.key, "runmap.json"))
    inv = {rid: pid for pid, rid in (load(os.path.join(a.key, "repromap.json")) or {}).items()}
    skill_called = set()
    sc = os.path.join(a.work, "skill-called.txt")  # run ids whose transcript called the Skill tool
    if os.path.isfile(sc):
        with open(sc, encoding="utf-8") as f:
            skill_called = {l.strip() for l in f if l.strip()}
    per_run, by_arm = {}, {}
    for rid, m in selected(runmap, a.arms).items():
        pid = inv.get(rid)
        res = score_run(keys[m["task"]], load(os.path.join(a.out, rid + ".json")),
                        load(os.path.join(a.caps, rid + ".json")),
                        load(os.path.join(a.out, pid + ".json")) if pid else None,
                        load(os.path.join(a.caps, pid + ".json")) if pid else None)
        if rid in skill_called:
            res["fired"], res["pass"] = False, False
        res["task"] = keys[m["task"]]["name"]
        per_run[rid] = res
        by_arm.setdefault(m["arm"], []).append(res)
    arms = {arm: arm_summary(rs, a.drop_missing) for arm, rs in sorted(by_arm.items())}
    cur, cand = arms.get("current"), arms.get("candidate")
    report = {"arms": arms, "runs": per_run, "drop_missing": a.drop_missing,
              "gate": lib.gate(cur["pass_on_8"], cand["pass_on_8"] if cand else None) if cur else None}
    if cur and cand and cur["n"] and cand["n"]:
        lo, hi = lib.newcombe(cand["pass"], cand["n"], cur["pass"], cur["n"])
        report["newcombe_candidate_minus_current"] = [round(lo, 3), round(hi, 3)]
    json.dump(report, sys.stdout, indent=1, sort_keys=True)
    sys.stdout.write("\n")


def main(argv=None, capture_fn=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["capture", "repro-prompts", "capture-repro", "report"])
    ap.add_argument("key")
    ap.add_argument("work")
    ap.add_argument("out")
    ap.add_argument("caps")
    ap.add_argument("prompts", nargs="?")
    ap.add_argument("--arms", type=lambda s: [x for x in s.split(",") if x], default=None)
    ap.add_argument("--drop-missing", action="store_true")
    a = ap.parse_args(argv)
    if capture_fn is None:
        import capture
        capture_fn = capture.capture
    if a.cmd == "capture":
        cmd_capture(a, capture_fn)
    elif a.cmd == "repro-prompts":
        if not a.prompts:
            raise SystemExit("repro-prompts needs a PROMPTS dir")
        cmd_repro_prompts(a)
    elif a.cmd == "capture-repro":
        cmd_capture_repro(a, capture_fn)
    else:
        cmd_report(a)


if __name__ == "__main__":
    main()
