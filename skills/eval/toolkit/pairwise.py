#!/usr/bin/env python3
"""Score a judge's blind pairwise A/B verdicts against human preferences.

Reads JSONL, one pair per line, from a file argument or stdin:
  {"pair": id, "order_ab": "A"|"B"|"TIE", "order_ba": "A"|"B"|"TIE",
   "human": "OLD"|"NEW"|"TIE", "identical": true (optional)}
order_ab is the judge's pick when OLD was shown as A and NEW as B; order_ba is
its pick when the order was swapped (NEW shown as A, OLD as B). Each pick is
mapped back to OLD, NEW or TIE.

Verdict: the shared pick when both orders agree; TIE when they disagree. A
disagreement is order-inconsistent (position bias), and it counts as TIE.

Confusion matrix, positive class "NEW wins" (stated in the output header):
a pair is positive when the human picked NEW; the judge is positive when the
verdict is NEW. Everything else, OLD, TIE and order-inconsistent alike, is the
negative class. So an order-inconsistent verdict on a human-NEW pair is a
false negative, and one on a human-OLD or human-TIE pair is a true negative.

Also reported: position-consistency (share of pairs whose two orders agree)
and the identical-pair control, pairs marked "identical": true whose two
candidates are the same text. A sound judge shows no preference there, so
"n of m" counts those that came back TIE or order-inconsistent (higher is
better); the rest picked a side between identical texts.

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
from calibrate import DataError, read_input, confusion, metrics

USAGE = __doc__

POSITIVE = "NEW wins"
PICKS = ("A", "B", "TIE")
HUMAN = ("OLD", "NEW", "TIE")
# Judge pick -> candidate, per presentation order.
AB = {"A": "OLD", "B": "NEW", "TIE": "TIE"}   # OLD shown as A
BA = {"A": "NEW", "B": "OLD", "TIE": "TIE"}   # NEW shown as A


def verdict(order_ab, order_ba):
    """(verdict, consistent): the shared pick, or TIE when the orders differ."""
    ab, ba = AB[order_ab], BA[order_ba]
    return (ab, True) if ab == ba else ("TIE", False)


def parse_pairs(text):
    """Validated pair dicts from JSONL text."""
    pairs = []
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
        for key, allowed in (("order_ab", PICKS), ("order_ba", PICKS),
                             ("human", HUMAN)):
            if key not in obj:
                raise DataError("line %d: missing key %s: %s" % (lineno, key, s))
            if obj[key] not in allowed:
                raise DataError("line %d: %s must be one of %s, got %r"
                                % (lineno, key, "/".join(allowed), obj[key]))
        if not isinstance(obj.get("identical", False), bool):
            raise DataError("line %d: identical must be true or false: %s"
                            % (lineno, s))
        pairs.append(obj)
    if not pairs:
        raise DataError("no pairs to score")
    return pairs


def main(argv=None):
    ap = argparse.ArgumentParser(
        prog="pairwise.py",
        description=USAGE,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    ap.add_argument("file", nargs="?", help="JSONL pairs (default: stdin)")
    args = ap.parse_args(argv)

    if args.file is None and sys.stdin.isatty():
        print("usage: pairwise.py [FILE] (or pipe JSONL pairs on stdin)",
              file=sys.stderr)
        return 1
    try:
        pairs = parse_pairs(read_input(args.file))
    except DataError as e:
        print("pairwise.py: %s" % e, file=sys.stderr)
        return 2

    results = [verdict(p["order_ab"], p["order_ba"]) for p in pairs]
    human = [POSITIVE if p["human"] == "NEW" else "other" for p in pairs]
    judge = [POSITIVE if v == "NEW" else "other" for v, _ in results]
    c = confusion(human, judge, positive=POSITIVE)
    m = metrics(c)
    n = len(pairs)
    consistent = sum(1 for _, ok in results if ok)

    def fmt(value):
        return "n/a" if value is None else "%.4f" % value

    print("positive class: %s (judge verdict NEW vs human NEW; OLD, TIE and "
          "order-inconsistent count as not NEW)" % POSITIVE)
    print("n=%d" % n)
    print("%s %.4f (%d/%d)"
          % ("position-consistency".ljust(18), consistent / n, consistent, n))
    print("TP=%d TN=%d FP=%d FN=%d" % (c.tp, c.tn, c.fp, c.fn))
    for name in ("TPR (recall)", "TNR (specificity)", "accuracy", "precision"):
        print("%s %s" % (name.ljust(18), fmt(m[name])))
    ctrl = [(v, ok) for p, (v, ok) in zip(pairs, results) if p.get("identical")]
    if ctrl:
        held = sum(1 for v, _ in ctrl if v == "TIE")
        print("identical-pair control: %d of %d returned TIE or order-inconsistent"
              % (held, len(ctrl)))
    else:
        print("identical-pair control: n/a (no pairs marked identical)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
