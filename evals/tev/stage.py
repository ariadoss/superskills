#!/usr/bin/env python3
"""Later stages of the /trigger-eval pilot, generated from outputs already on disk.

  rewrite --arm sk|te-a|te-b   write rewriting-agent prompts (one per skill)
  ingest  --arm sk|te-a|te-b   read rewriter outputs, validate candidates, store them under work/cands/
  route   --arm sk|te-a|te --split train|heldout
                               write router prompts for every stored candidate of that arm
  pick                         choose, per skill and arm, the candidate with most held-out passes
  confirm                      write fresh router runs for the picked descriptions (sensitivity check)

Arms: sk = skillify-guided rewrite; te-a = trigger-eval round one (routed on train only); te = trigger-eval
round two (te-b candidates), picked on held-out. Every improver prompt is checked so that no held-out query
text appears in it. Run ids and the arm-to-run map follow build.py: opaque ids, map in the key dir.
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lib  # noqa: E402

N_CANDIDATES = 3
RULE_OUT = ("Do not read any file other than this prompt, run any command, or use any tool except writing the "
            "answer file.")
CAND_SOURCE = {"sk": "sk", "te-a": "te-a", "te": "te-b"}   # routing arm -> rewrite arm whose candidates it routes


def cands_path(paths, arm, skill):
    return os.path.join(paths.work, "cands", arm, skill + ".json")


def train_results_text(queries, skill, outcomes_by_query):
    lines = []
    for i, q in sorted(queries[skill].items(), key=lambda kv: kv[1]["qid"]):
        if q["split"] != "train":
            continue
        o = outcomes_by_query.get(i, ["invalid"] * len(lib.REPS))
        want = "should fire" if q["label"] == "pos" else "should stay quiet"
        lines.append('- [%s] "%s" -> fired %d/%d%s' % (
            want, q["text"], sum(x == "fire" for x in o), len(o),
            ", %d invalid" % sum(x == "invalid" for x in o) if "invalid" in o else ""))
    return "\n".join(lines)


def heldout_texts(queries, skill):
    return [q["text"] for q in queries[skill].values() if q["split"] == "heldout"]


def rewrite_prompt(arm, catalog, queries, skill, paths, cur_results, cand_results, out_file):
    body = lib.read("catalog", "bodies", skill + ".md")
    name = {"sk": "rewrite-skillify.md", "te-a": "rewrite-te-a.md", "te-b": "rewrite-te-b.md"}[arm]
    text = lib.read("templates", name)
    if arm == "sk":
        text = text.replace("{{SKILLIFY}}", lib.read("arms", "skillify.pinned.md"))
        results = ""
    elif arm == "te-a":
        results = train_results_text(queries, skill, cur_results)
    else:
        blocks = ["## Candidate 0 (the current description)\n%s\nresults:\n%s" % (
            catalog[skill]["description"], train_results_text(queries, skill, cur_results))]
        for n, (desc, res) in enumerate(cand_results, start=1):
            blocks.append("## Candidate %d\n%s\nresults:\n%s" % (n, desc, train_results_text(queries, skill, res)))
        results = "\n\n".join(blocks)
    prompt = (text.replace("{{TARGET}}", skill).replace("{{CURRENT}}", catalog[skill]["description"])
              .replace("{{BODY}}", body).replace("{{OTHERS}}", lib.siblings_text(catalog, skill))
              .replace("{{RESULTS}}", results).replace("{{N}}", str(N_CANDIDATES)).replace("{{OUT}}", out_file))
    lib.assert_blinded(prompt, heldout_texts(queries, skill))
    return prompt


def cmd_rewrite(a, paths):
    catalog, queries = lib.load_catalog(), lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    results = lib.collect(paths, runmap, catalog)
    rows = []
    for skill in sorted(queries):
        cur = results.get((skill, "current", "current"), {})
        cand_results = []
        if a.arm == "te-b":
            cs = lib.load_json(cands_path(paths, "te-a", skill), {"candidates": []})["candidates"]
            for c in cs:
                if c["valid"]:
                    cand_results.append((c["description"], results.get((skill, "te-a", c["sha"]), {})))
            if not cand_results:
                raise SystemExit("no valid te-a candidates for %s; ingest and route te-a first" % skill)
        rid = lib.run_id("rewrite", a.arm, skill, str(a.attempt))
        prompt = rewrite_prompt(a.arm, catalog, queries, skill, paths, cur, cand_results, lib.out_path(paths, rid))
        lib.write_run(paths, runmap, rid, {"stage": "rewrite", "arm": a.arm, "skill": skill, "kind": "rewrite",
                                           "attempt": a.attempt}, prompt, rows)
    lib.save_json(os.path.join(paths.key, "runmap.json"), runmap)
    lib.write_manifest(os.path.join(paths.stages, "rewrite-%s-%d.jsonl" % (a.arm, a.attempt)), rows)
    print(len(rows))


def cmd_ingest(a, paths):
    queries = lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    all_texts = {s: {i: q["text"] for i, q in qs.items()} for s, qs in queries.items()}
    for skill in sorted(queries):
        found = []
        for rid, m in sorted(runmap.items()):
            if m.get("kind") == "rewrite" and m["arm"] == a.arm and m["skill"] == skill:
                found.append((m["attempt"], rid))
        stored, seen, source = [], set(), None
        for _, rid in sorted(found):
            obj = lib.load_json_safe(lib.out_path(paths, rid))
            cands = obj.get("candidates") if isinstance(obj, dict) else None
            if not isinstance(cands, list):
                continue
            source = rid
            for c in cands:
                d = c.get("description") if isinstance(c, dict) else None
                if not lib.valid_description(d):
                    stored.append({"sha": None, "description": str(d)[:80], "valid": False, "reason": "invalid text or over %d chars" % lib.MAX_DESC})
                    continue
                d = lib.clean_description(d)
                h = lib.sha(d)[:10]
                hits = lib.verbatim_hits(d, all_texts[skill])
                if h in seen:
                    continue
                seen.add(h)
                stored.append({"sha": h, "description": d, "valid": not hits,
                               "reason": ("verbatim query string: %s" % ",".join(hits)) if hits else ""})
            break   # the first attempt with a parseable candidate list is the one used; later attempts are spare
        valid = [c for c in stored if c["valid"]][:N_CANDIDATES]
        lib.save_json(cands_path(paths, a.arm, skill), {"source_run": source, "candidates": valid, "rejected": [c for c in stored if not c["valid"]]})
        print("%s %s: %d valid, %d rejected" % (a.arm, skill, len(valid), len(stored) - len([c for c in stored if c["valid"]])))


def cmd_route(a, paths):
    catalog, queries = lib.load_catalog(), lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    rows = []
    for skill in sorted(queries):
        cs = lib.load_json(cands_path(paths, CAND_SOURCE[a.arm], skill), {"candidates": []})["candidates"]
        items = [(i, q["text"]) for i, q in sorted(queries[skill].items()) if q["split"] == a.split]
        for c in cs:
            lib.add_router_runs(paths, runmap, rows, "route-" + a.split, a.arm, skill, c["sha"], c["description"], items, catalog)
    lib.save_json(os.path.join(paths.key, "runmap.json"), runmap)
    lib.write_manifest(os.path.join(paths.stages, "route-%s-%s.jsonl" % (a.arm, a.split)), rows)
    print(len(rows))


def cmd_pick(a, paths):
    queries = lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    results = lib.collect(paths, runmap, lib.load_catalog())
    picks = {}
    for skill in sorted(queries):
        picks[skill] = {}
        for arm in ("sk", "te"):
            cs = lib.load_json(cands_path(paths, CAND_SOURCE[arm], skill), {"candidates": []})["candidates"]
            best = None
            for idx, c in enumerate(cs):
                rows = lib.rows_for(results, queries, skill, arm, c["sha"], "heldout")
                n = lib.arm_summary(rows)["passed"]
                if best is None or n > best[0]:      # strict >: a tie keeps the lower index
                    best = (n, idx, c)
            picks[skill][arm] = ({"sha": best[2]["sha"], "description": best[2]["description"], "index": best[1],
                                  "heldout_passed": best[0], "candidates": len(cs)} if best else None)
    lib.save_json(os.path.join(paths.work, "picks.json"), picks)
    print(os.path.join(paths.work, "picks.json"))


def cmd_confirm(a, paths):
    catalog, queries = lib.load_catalog(), lib.load_queries(paths)
    runmap = lib.load_json(os.path.join(paths.key, "runmap.json"))
    picks = lib.load_json(os.path.join(paths.work, "picks.json"))
    rows = []
    for skill in sorted(picks):
        items = [(i, q["text"]) for i, q in sorted(queries[skill].items()) if q["split"] == "heldout"]
        for arm, p in sorted(picks[skill].items()):
            if p:
                lib.add_router_runs(paths, runmap, rows, "confirm", arm, skill, p["sha"], p["description"], items, catalog)
    lib.save_json(os.path.join(paths.key, "runmap.json"), runmap)
    lib.write_manifest(os.path.join(paths.stages, "confirm.jsonl"), rows)
    print(len(rows))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name, fn in (("rewrite", cmd_rewrite), ("ingest", cmd_ingest), ("route", cmd_route),
                     ("pick", cmd_pick), ("confirm", cmd_confirm)):
        p = sub.add_parser(name)
        lib.add_path_args(p)
        if name in ("rewrite", "ingest"):
            p.add_argument("--arm", required=True, choices=["sk", "te-a", "te-b"])
        if name == "rewrite":
            p.add_argument("--attempt", type=int, default=1, help="1 first, 2 for the one permitted fresh retry")
        if name == "route":
            p.add_argument("--arm", required=True, choices=["sk", "te-a", "te"])
            p.add_argument("--split", required=True, choices=["train", "heldout"])
        p.set_defaults(fn=fn)
    a = ap.parse_args()
    a.fn(a, lib.Paths(a))


if __name__ == "__main__":
    main()
