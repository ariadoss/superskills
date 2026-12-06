"""The copyedit ledger: one row per fix, as a markdown table that round-trips.

Each row records the rule, the ORIGINAL (1-based) line, and the original and
edited text. ``before`` and ``after`` are written as JSON strings, so leading and
trailing spaces, pipes, quotes, backslashes and newlines survive exactly and the
table stays one line per row. A pipe is written ``\\u007c`` so markdown renderers
keep the cell intact.
"""
import json
import re
from dataclasses import dataclass

_RULE_ID = re.compile(r"[A-Za-z0-9_.-]+\Z")
_STRING = r'"(?:[^"\\]|\\.)*"'
_ROW = re.compile(
    rf"\|\s*([A-Za-z0-9_.-]+)\s*\|\s*(\d+)\s*\|\s*({_STRING})\s*\|\s*({_STRING})\s*\|\s*\Z")
_COLUMNS = [("rule", "l"), ("line", "r"), ("before", "l"), ("after", "l")]


@dataclass(frozen=True)
class Row:
    rule_id: str
    line: int
    before: str
    after: str

    def __post_init__(self):
        if not _RULE_ID.match(self.rule_id):
            raise ValueError(f"rule_id must match [A-Za-z0-9_.-]+: {self.rule_id!r}")
        if not isinstance(self.line, int) or self.line < 1:
            raise ValueError(f"line must be a 1-based int: {self.line!r}")


def cell(text):
    """``text`` as a JSON string cell: one line, pipes escaped, exact round trip."""
    return json.dumps(text, ensure_ascii=False).replace("|", "\\u007c")


def table(columns, rows):
    """A markdown table, one line per row, header first. ``columns`` is
    ``[(name, "l" | "r")]``; each row is a list of already-formatted cells."""
    names = " | ".join(name for name, _ in columns)
    ruler = " | ".join("---:" if align == "r" else "---" for _, align in columns)
    lines = [f"| {names} |", f"| {ruler} |"]
    lines += [f"| {' | '.join(row)} |" for row in rows]
    return "\n".join(lines) + "\n"


def render(rows):
    """The rows as a markdown table, one line per row, header first."""
    return table(_COLUMNS, [[r.rule_id, str(r.line), cell(r.before), cell(r.after)] for r in rows])


_FRAME = tuple(table(_COLUMNS, []).split("\n")[:2])  # the header and ruler lines


def parse(text):
    """Inverse of ``render``. Blank lines are ignored; anything else that is not a
    row raises ``ValueError`` naming the line."""
    rows = []
    for number, line in enumerate(text.split("\n"), 1):
        if not line.strip() or line.strip() in _FRAME:
            continue
        m = _ROW.match(line.strip())
        if not m:
            raise ValueError(f"line {number}: not a ledger row: {line!r}")
        rows.append(Row(m.group(1), int(m.group(2)), json.loads(m.group(3)), json.loads(m.group(4))))
    return rows
