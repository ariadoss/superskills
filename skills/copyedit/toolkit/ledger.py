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
_HEADER = "| rule | line | before | after |"
_RULER = "| --- | ---: | --- | --- |"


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


def _cell(text):
    return json.dumps(text, ensure_ascii=False).replace("|", "\\u007c")


def render(rows):
    """The rows as a markdown table, one line per row, header first."""
    lines = [_HEADER, _RULER]
    lines += [f"| {r.rule_id} | {r.line} | {_cell(r.before)} | {_cell(r.after)} |" for r in rows]
    return "\n".join(lines) + "\n"


def parse(text):
    """Inverse of ``render``. Blank lines are ignored; anything else that is not a
    row raises ``ValueError`` naming the line."""
    rows = []
    for number, line in enumerate(text.split("\n"), 1):
        if not line.strip() or line.strip() in (_HEADER, _RULER):
            continue
        m = _ROW.match(line.strip())
        if not m:
            raise ValueError(f"line {number}: not a ledger row: {line!r}")
        rows.append(Row(m.group(1), int(m.group(2)), json.loads(m.group(3)), json.loads(m.group(4))))
    return rows
