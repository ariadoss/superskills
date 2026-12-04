#!/usr/bin/env python3
"""Grade copyedit review verdicts against the hand-labelled answer key.

Positive class: the fixer row is wrong and should be REVERTed. A verdict of
REVERT is a predicted positive, CONFIRM a predicted negative. A row with no
valid verdict is an error, never a CONFIRM: a wrong row counts FN, a right
row counts FP. Confusion counts come from skills/eval/toolkit/calibrate.py.

    grade.py [--key answer-key.json] [--thresholds thresholds.md]
             [--rules rules.json] VERDICTS.json [VERDICTS.json ...]

Verdict file: {"<fixture_id>": {"<row_index>": "CONFIRM"|"REVERT"}}.
Several files are pooled by summing their confusion counts. Exit 0 PASS,
1 FAIL, 2 bad input.
"""
import argparse
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "skills" / "eval" / "toolkit"))
import calibrate  # noqa: E402

POSITIVE = "REVERT"
LABELS = (POSITIVE, "CONFIRM")
METRIC_ROWS = ("TPR (recall)", "TNR (specificity)", "accuracy", "precision")


class InputError(Exception):
    pass


def load_json(path, what):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise InputError(f"{what} {path}: {e}")


def check_shape(data, what, allowed=None):
    if not isinstance(data, dict):
        raise InputError(f"{what}: top level must be an object")
    for fid, rows in data.items():
        if not isinstance(rows, dict):
            raise InputError(f"{what}: fixture {fid!r} must map row index to a value")
        if allowed is not None:
            for idx, v in rows.items():
                if v not in allowed:
                    raise InputError(f"{what}: {fid}.{idx} must be one of {allowed}, got {v!r}")
    return data


def load_thresholds(path):
    """Metric minimums and the per-run TPR floor, read from thresholds.md."""
    text = Path(path).read_text(encoding="utf-8")
    mins = {}
    for name in METRIC_ROWS:
        m = re.search(r"^\|\s*" + re.escape(name) + r"\s*\|\s*>=\s*(\d+(?:\.\d+)?)\s*\|", text, re.M)
        if not m:
            raise InputError(f"thresholds {path}: no row for {name}")
        mins[name] = float(m.group(1))
    f = re.search(r"no single run may\s+have TPR below (\d+(?:\.\d+)?)", text)
    if not f:
        raise InputError(f"thresholds {path}: no run floor sentence "
                         "('no single run may have TPR below N')")
    return mins, float(f.group(1))


def score_run(key, verdicts):
    """Return (human, judge, cells, stats): the human and judge labels in key order,
    the (fixture, row) cell of each, and counts of missing, invalid and extra verdicts."""
    human, judge, cells = [], [], []
    stats = {"missing": 0, "invalid": 0, "extra": 0}
    for fid, rows in key.items():
        got = verdicts.get(fid, {})
        for idx, label in rows.items():
            v = got.get(idx)
            if v in LABELS:
                j = v
            else:
                stats["missing" if v is None else "invalid"] += 1
                j = "CONFIRM" if label == POSITIVE else POSITIVE  # an error either way
            human.append(label)
            judge.append(j)
            cells.append((fid, idx))
    for fid, rows in verdicts.items():
        stats["extra"] += sum(1 for idx in rows if idx not in key.get(fid, {}))
    return human, judge, cells, stats


def add(a, b):
    return calibrate.Confusion(a.tp + b.tp, a.tn + b.tn, a.fp + b.fp, a.fn + b.fn)


def fmt(c):
    return f"TP={c.tp} TN={c.tn} FP={c.fp} FN={c.fn}"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--key", default=str(HERE / "answer-key.json"))
    ap.add_argument("--thresholds", default=str(HERE / "thresholds.md"))
    ap.add_argument("--rules", help="rules.json: {fixture: {row: rule id}} for the per-rule table")
    ap.add_argument("verdicts", nargs="+")
    try:
        args = ap.parse_args(argv)
    except SystemExit as e:
        return 2 if e.code else 0
    try:
        key = check_shape(load_json(args.key, "key"), "key", allowed=LABELS)
        rules = check_shape(load_json(args.rules, "rules"), "rules") if args.rules else {}
        mins, floor = load_thresholds(args.thresholds)
        runs = [check_shape(load_json(p, "verdicts"), f"verdicts {p}") for p in args.verdicts]
    except (InputError, OSError) as e:
        print(f"grade.py: {e}", file=sys.stderr)
        return 2

    pooled = calibrate.Confusion()
    per_rule = {}
    floor_fail = []
    for n, (path, verdicts) in enumerate(zip(args.verdicts, runs), 1):
        human, judge, cells, stats = score_run(key, verdicts)
        c = calibrate.confusion(human, judge, positive=POSITIVE)
        pooled = add(pooled, c)
        tpr = calibrate.metrics(c)["TPR (recall)"]
        print(f"run {n} ({Path(path).name}): {fmt(c)} TPR={'n/a' if tpr is None else tpr} "
              f"missing: {stats['missing']} invalid: {stats['invalid']} extra: {stats['extra']}")
        if floor is not None and tpr is not None and tpr < floor:
            floor_fail.append((n, tpr))
        for (fid, idx), h, j in zip(cells, human, judge):
            rc = calibrate.confusion([h], [j], positive=POSITIVE)
            rule = rules.get(fid, {}).get(idx, "unknown")
            per_rule[rule] = add(per_rule.get(rule, calibrate.Confusion()), rc)

    m = calibrate.metrics(pooled)
    print(f"\npooled over {len(runs)} run(s): {fmt(pooled)}")
    ok = True
    for name in METRIC_ROWS:
        val = m[name]
        good = val is not None and val >= mins[name]
        ok = ok and good
        print(f"{name}: {'n/a' if val is None else val} (need >= {mins[name]:.2f}) "
              f"{'ok' if good else 'FAIL'}")
    for n, tpr in floor_fail:
        ok = False
        print(f"run floor: run {n} TPR {tpr} is below the per-run floor {floor}")
    if per_rule:
        print("\nper rule (positive = REVERT):")
        for rule in sorted(per_rule):
            print(f"{rule}: {fmt(per_rule[rule])}")
    print(f"\nRESULT: {'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
