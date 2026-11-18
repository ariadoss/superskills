#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/rules.py: the four auto-fix rules.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
}

# py <script>: python with the toolkit importable and fix(rule_id, text) defined.
# fix returns (fixed_text, rows) where rows are (line, before, after) tuples.
py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
import masking, rules
def fix(rule_id, text):
    fn = dict(rules.RULES)[rule_id]
    masked, st = masking.mask(text)
    out, rows = fn(masked, st)
    assert all(r.rule_id == rule_id for r in rows)
    return masking.unmask(out, st), [(r.line, r.before, r.after) for r in rows]
$1"; }

# ---- doubled-word -----------------------------------------------------------

@test "doubled-word removes the repeat and keeps the first casing" {
  run py '
assert fix("doubled-word", "It is the the end.") == ("It is the end.", [(1, "the the", "the")])
assert fix("doubled-word", "The the end.")[0] == "The end."
assert fix("doubled-word", "THE the end.")[0] == "THE end."
assert fix("doubled-word", "and and and so on")[0] == "and so on"
'
  [ "$status" -eq 0 ]
}

@test "doubled-word leaves had had, that that, digits, single letters and clean text" {
  run py '
for t in ["He had had enough.", "I know that that is true.", "That that works.",
          "Chapter 11 11 times", "go to x x axis", "a a b", "A good day.", "so-so so-so"]:
    assert fix("doubled-word", t) == (t, []), t
assert fix("doubled-word", "A perfectly clean sentence.\nWith two lines.") == ("A perfectly clean sentence.\nWith two lines.", [])
'
  [ "$status" -eq 0 ]
}

@test "doubled-word only joins words across a single space, not a newline or paragraph" {
  run py '
for t in ["the\nthe end", "the\n\nthe end", "the  the end", "the, the end", "the the" + "\n"]:
    out = fix("doubled-word", t)[0]
    assert out == t or t == "the the\n", (t, out)
assert fix("doubled-word", "the the\n")[0] == "the\n"
'
  [ "$status" -eq 0 ]
}

@test "doubled-word does not touch masked spans and reports original line numbers" {
  run py '
t = "```\nthe the\n```\n\nSee `a a` and \"say the the\" here.\n\nlast the the line\n"
out, rows = fix("doubled-word", t)
assert out == t.replace("last the the", "last the"), repr(out)
assert rows == [(7, "the the", "the")], rows
'
  [ "$status" -eq 0 ]
}

@test "doubled-word does not span a masked span between the two words" {
  run py '
t = "the `x` the and the `the` end"
assert fix("doubled-word", t) == (t, [])
'
  [ "$status" -eq 0 ]
}
