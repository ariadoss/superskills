"""The one way a fixer edits text: a regex over MASKED text, with a ledger.

    masked, state = masking.mask(text)
    masked, rows = apply_rule(masked, state, "doubled-word", PATTERN, repl)
    text = masking.unmask(masked, state)

``repl(match) -> str | None`` returns the replacement, or None / the matched text
to leave it alone. Each real change becomes a ``Row`` holding the ORIGINAL line
and the original ``before`` / ``after`` text (placeholders expanded). Matches
that start or end inside a placeholder are skipped, so a masked span can never
be cut. A replacement must keep exactly the placeholders of the match (any order),
so a masked span is never deleted or duplicated. It may not add or remove
newlines either: line numbers of later rules (on the same masked text) stay
original-based only if line counts do not drift.
"""
import re
from bisect import bisect_right

from ledger import Row
from masking import LineMap, expand, token_spans


def _cuts(spans, starts, pos):
    i = bisect_right(starts, pos) - 1
    return i >= 0 and spans[i][0] < pos < spans[i][1]


def _tokens(text):
    return sorted(text[a:b] for a, b in token_spans(text))


def apply_rule(masked, state, rule_id, pattern, repl_fn):
    """Apply ``pattern`` over ``masked``; return ``(new_masked, rows)``."""
    pat = re.compile(pattern) if isinstance(pattern, str) else pattern
    spans = token_spans(masked)
    starts = [a for a, _ in spans]
    lines = LineMap(masked, state)
    out, rows, pos = [], [], 0
    for m in pat.finditer(masked):
        if _cuts(spans, starts, m.start()) or _cuts(spans, starts, m.end()):
            continue
        new = repl_fn(m)
        if new is None or new == m.group():
            continue
        if _tokens(m.group()) != _tokens(new):
            raise ValueError(f"{rule_id}: replacement drops, adds or duplicates a masked span")
        before, after = expand(m.group(), state), expand(new, state)
        if before == after:
            continue
        if before.count("\n") != after.count("\n"):
            raise ValueError(f"{rule_id}: replacement changes the newline count")
        rows.append(Row(rule_id, lines.line_at(m.start()), before, after))
        out += [masked[pos:m.start()], new]
        pos = m.end()
    out.append(masked[pos:])
    return "".join(out), rows
