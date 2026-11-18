#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/ledger.py: Row, render, parse.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
}

py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
$1"; }

@test "render then parse round-trips awkward text exactly" {
  run py '
from ledger import Row, render, parse
rows = [
    Row("doubled-word", 3, "the the", "the"),
    Row("spacing", 12, "  lead", "lead  "),
    Row("pipes", 1, "a | b || c", "a \\| b"),
    Row("quotes", 2, "say \"hi\" \\ there", "say “hi”"),
    Row("newline", 40, "line\none\r\ntwo\ttab", "x"),
    Row("unicode", 7, "café — naïve   end", ""),
    Row("empty", 9, "", ""),
]
assert parse(render(rows)) == rows
'
  [ "$status" -eq 0 ]
}

@test "render is one line per row, header first, stable, and ends with a newline" {
  run py '
from ledger import Row, render
out = render([Row("r1", 1, "a\nb", "c|d"), Row("r2", 2, "x", "y")])
lines = out.split("\n")
assert lines[0] == "| rule | line | before | after |", lines[0]
assert len(lines) == 5 and lines[-1] == "" and out.endswith("\n")
assert out == render([Row("r1", 1, "a\nb", "c|d"), Row("r2", 2, "x", "y")])
assert lines[2].count("|") == 5, lines[2]
'
  [ "$status" -eq 0 ]
}

@test "an empty ledger renders the header only and parses to no rows" {
  run py '
from ledger import render, parse
out = render([])
assert out.count("\n") == 2 and parse(out) == []
assert parse("") == []
'
  [ "$status" -eq 0 ]
}

@test "parse rejects text that is not a ledger row, naming the line" {
  run py '
from ledger import parse
try:
    parse("| rule | line | before | after |\n| --- | ---: | --- | --- |\nsome prose\n")
except ValueError as e:
    assert "line 3" in str(e), e
else:
    raise SystemExit("no error")
'
  [ "$status" -eq 0 ]
}

@test "Row is frozen and validates its rule id and line" {
  run py '
from dataclasses import FrozenInstanceError
from ledger import Row
r = Row("ok", 1, "a", "b")
try:
    r.line = 2
except FrozenInstanceError:
    pass
else:
    raise SystemExit("mutable")
for bad in [("has space", 1), ("a|b", 1), ("", 1), ("ok", 0), ("ok", -3), ("ok", "1")]:
    try:
        Row(bad[0], bad[1], "a", "b")
    except ValueError:
        continue
    raise SystemExit(f"accepted {bad}")
'
  [ "$status" -eq 0 ]
}
