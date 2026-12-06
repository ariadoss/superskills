#!/usr/bin/env python3
"""Score set-valued answers: precision, recall and F1 per case, plus macro F1.

Reads one case per line as JSONL, {"expected": [...], "predicted": [...]},
taken from a file argument or stdin. Items are strings, compared after trimming
whitespace and lowercasing; each side is a set, so duplicates collapse.

Scoring per case, with tp = |expected & predicted|:
  precision = tp / |predicted|, recall = tp / |expected|, F1 = their harmonic
  mean. A zero denominator scores 0.0, except that an empty expected set
  against an empty predicted set is a perfect answer (1.0 for all three).
Macro F1 is the mean of the per-case F1 values, unrounded, so every case
weighs the same however large its set is.

Standard library only; exits 2 with a line-numbered message on bad input.
"""

import argparse
import json
import os
import sys

# Importing the sibling module would otherwise leave a __pycache__/ in the
# toolkit directory, which the export and its idempotence checks must not see.
sys.dont_write_bytecode = True
# python3 -I drops the script directory from sys.path, so add it explicitly.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from calibrate import DataError, read_input

USAGE = __doc__


def normalize(items):
    return {t for t in (s.strip().lower() for s in items) if t}


def score(expected, predicted):
    """(precision, recall, f1) for two iterables of strings."""
    exp, pred = normalize(expected), normalize(predicted)
    if not exp and not pred:
        return 1.0, 1.0, 1.0
    tp = len(exp & pred)
    p = tp / len(pred) if pred else 0.0
    r = tp / len(exp) if exp else 0.0
    f1 = 2 * p * r / (p + r) if p + r else 0.0
    return p, r, f1


def parse_cases(text):
    """(expected, predicted) lists from JSONL text, one case per line."""
    cases = []
    for lineno, line in enumerate(text.splitlines(), start=1):
        s = line.strip()
        if not s:
            continue
        try:
            obj = json.loads(s)
        except ValueError as e:
            raise DataError("line %d: not valid JSON (%s): %s" % (lineno, e, s))
        if not isinstance(obj, dict):
            raise DataError("line %d: expected a JSON object: %s" % (lineno, s))
        sides = []
        for key in ("expected", "predicted"):
            if key not in obj:
                raise DataError("line %d: missing key %s: %s" % (lineno, key, s))
            val = obj[key]
            if not isinstance(val, list) or not all(isinstance(v, str) for v in val):
                raise DataError(
                    "line %d: %s must be a list of strings: %s" % (lineno, key, s))
            sides.append(val)
        cases.append(tuple(sides))
    if not cases:
        raise DataError("no cases to score")
    return cases


def main(argv=None):
    ap = argparse.ArgumentParser(
        prog="setf1.py",
        description=USAGE,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    ap.add_argument("file", nargs="?",
                    help="JSONL cases (default: stdin)")
    args = ap.parse_args(argv)

    if args.file is None and sys.stdin.isatty():
        print("usage: setf1.py [FILE] (or pipe JSONL cases on stdin)",
              file=sys.stderr)
        return 1
    try:
        cases = parse_cases(read_input(args.file))
    except DataError as e:
        print("setf1.py: %s" % e, file=sys.stderr)
        return 2

    f1s = []
    for i, (expected, predicted) in enumerate(cases, start=1):
        p, r, f1 = score(expected, predicted)
        f1s.append(f1)
        print("case %d P=%.4f R=%.4f F1=%.4f" % (i, p, r, f1))
    print("macro F1 %.4f (n=%d)" % (sum(f1s) / len(f1s), len(f1s)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
