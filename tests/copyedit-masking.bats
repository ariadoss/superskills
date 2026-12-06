#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/masking.py and engine.py: protected spans
# survive byte for byte, and fixer edits record ORIGINAL line numbers.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
}

# py <script>: run python with the toolkit importable; script args come from $@.
py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
$1"; }

@test "mask then unmask is the identity for every edge-case fixture" {
  run py '
from masking import mask, unmask
fixtures = [
    "", "x", "no trailing newline", "trailing newline\n", "\n\n",
    "---\ntitle: a\n---", "---\ntitle: a\n---\nbody \"q\" text\n",
    "---\nunterminated: yes\nbody\n", "text\n---\nnot: front\n---\n",
    "unmatched \"quote here\n", "5\" tall and \"hi\" and 3\" more\n",
    "nested ``a `b` c`` and ```x``` end\n",
    "crlf line one\r\nsecond \"quoted\r\ntext\" here\r\n\r\nthird\r\n",
    "mixed\r\nendings\nhere \"a\r\nb\"\n",
    "stray \ue020 \ue021 \ue022 \ue023 \U000f0001 \ue010 3 \ue011 chars\n",
    "\ue020\U000f0001\ue021 and \"\ue022\U000f0000\ue023\"\n",
    "<!-- open comment \"x\" never closed\n\"after\"\n",
    "<!-- a\n\nb --> \"quote\" end\n",
    "```py\nprint(\"hi\")\n```\n\n    indented \"code\"\n\nprose \"q\"\n",
    "[ref]: http://e.com \"title\"\n\"quoted\" [l](http://x.y \"t\") end\n",
    "“left” and “unclosed and lone” ”\n",
    "don\x27t \"it\x27s fine\" it\x27s\n",
    "\"multi\nline quote\" ok\n\n\"open\n\nclose\"\n",
]
for t in fixtures:
    m, st = mask(t)
    assert unmask(m, st) == t, repr(t)
'
  [ "$status" -eq 0 ]
}

@test "front matter at the very start is masked; a later --- block is not" {
  run py '
from masking import mask
m, _ = mask("---\ntitle: secret\n---\nbody\n")
assert "secret" not in m and m.endswith("\nbody\n"), repr(m)
m, _ = mask("intro\n---\nlater: kept\n---\n")
assert "later: kept" in m, repr(m)
m, _ = mask("---\nunterminated: kept\n")
assert "unterminated: kept" in m, repr(m)
'
  [ "$status" -eq 0 ]
}

@test "straight and curly paired quotes are masked, content and all" {
  run py '
from masking import mask
m, _ = mask("He said \"alpha beta\" then “gamma delta” left.")
assert "alpha" not in m and "gamma" not in m, repr(m)
assert m.startswith("He said ") and m.endswith(" left."), repr(m)
'
  [ "$status" -eq 0 ]
}

@test "an unmatched or odd straight quote masks nothing and hides no other text" {
  run py '
from masking import mask
for t in ["a 5\" tall board\n", "say \"hi\" and 5\" more\n", "he said \"open\n\nclosed\" ok\n",
          "“unclosed here and more\n", "lone closer” here\n"]:
    m, _ = mask(t)
    assert m == t, (t, m)
'
  [ "$status" -eq 0 ]
}

@test "apostrophes outside quotes do not confuse pairing; single quotes are never masked" {
  run py '
from masking import mask
m, _ = mask("It\x27s a \"quoted bit\" and don\x27t forget \x27single quoted\x27 words.")
assert "quoted bit" not in m, repr(m)
assert "It\x27s a " in m and "don\x27t forget \x27single quoted\x27 words." in m, repr(m)
'
  [ "$status" -eq 0 ]
}

@test "quotes holding code-ish characters are masked whole" {
  run py '
from masking import mask
m, _ = mask("run \"a < b && c | d; $x\" now")
assert m == "run " + m[4:-4] + " now" and "&&" not in m, repr(m)
'
  [ "$status" -eq 0 ]
}

@test "fenced and indented code is masked, so a quote inside it never pairs with prose" {
  run py '
from masking import mask
m, _ = mask("lead \"one\n```\ncode \"x\n```\nend\" tail\n")
assert "code" not in m, repr(m)
m, _ = mask("para\n\n    indented \"code\n\nprose \"q\" text\n")
assert "indented" not in m and "prose " in m and "\"q\"" not in m, repr(m)
'
  [ "$status" -eq 0 ]
}

@test "inline code, links and comments are masked through humanize" {
  run py '
from masking import mask
m, _ = mask("use `foo()` or [here](http://e.com/x) <!-- note -->")
for gone in ("foo()", "e.com", "note"):
    assert gone not in m, (gone, m)
'
  [ "$status" -eq 0 ]
}

@test "placeholders contain no ASCII letters or digits of our own making and no newlines" {
  run py '
import re
from masking import mask
m, _ = mask("A \"q\" B ```\nfoo\n``` ---\n")
ours = re.findall("[\ue020-\ue023\U000f0000-\U000f000f]+", m)
assert ours, m
assert not any(re.search(r"[\w\n]", s) for s in ours), ours
'
  [ "$status" -eq 0 ]
}

@test "a multi-line masked span is one placeholder; LineMap recovers original lines" {
  run py '
from masking import mask, LineMap
t = "one\n<!-- a\nb\nc -->\nfive \"x\ny\" six seven\neight\n"
m, st = mask(t)
assert m.count("\n") < t.count("\n"), repr(m)
lm = LineMap(m, st)
assert lm.line_at(m.index("one")) == 1
assert lm.line_at(m.index("five")) == 5
assert lm.line_at(m.index("six")) == 6, lm.line_at(m.index("six"))
assert lm.line_at(m.index("eight")) == 7
'
  [ "$status" -eq 0 ]
}

@test "LineMap counts front-matter and code-block newlines" {
  run py '
from masking import mask, LineMap
t = "---\na: 1\nb: 2\n---\nfirst\n\n```\nx\ny\n```\nlast\n"
m, st = mask(t)
lm = LineMap(m, st)
assert lm.line_at(m.index("first")) == 5
assert lm.line_at(m.index("last")) == 11
'
  [ "$status" -eq 0 ]
}

@test "CRLF input masks as plain newlines and comes back as CRLF" {
  run py '
from masking import mask, unmask
t = "a \"b\r\nc\" d\r\n\r\ne\r\n"
m, st = mask(t)
assert "\r" not in m, repr(m)
assert unmask(m, st) == t
'
  [ "$status" -eq 0 ]
}

@test "token_spans finds every placeholder, humanize and ours" {
  run py '
from masking import mask, token_spans
m, _ = mask("a `c` b \"q\" d")
assert len(token_spans(m)) == 2, token_spans(m)
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a fixer regex cannot match inside a masked span" {
  run py '
from masking import mask, unmask
from engine import apply_rule
t = "the the end \"the the\" and `the the` and <!-- the the --> done the the\n"
m, st = mask(t)
new, rows = apply_rule(m, st, "doubled", r"\b(\w+) \1\b", lambda mo: mo.group(1))
assert [r.before for r in rows] == ["the the", "the the"], rows
out = unmask(new, st)
assert out == "the end \"the the\" and `the the` and <!-- the the --> done the\n", repr(out)
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a number rule cannot cut digits out of a humanize placeholder" {
  run py '
from masking import mask, unmask
from engine import apply_rule
t = "see `code` then 42 items and [l](http://x.y/7) and 9\n"
m, st = mask(t)
new, rows = apply_rule(m, st, "digits", r"\d+", lambda mo: "N")
out = unmask(new, st)
assert out == "see `code` then N items and [l](http://x.y/7) and N\n", repr(out)
assert len(rows) == 2
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: rows carry original line numbers after multi-line masked spans" {
  run py '
from masking import mask, unmask
from engine import apply_rule
t = "---\nk: v\n---\n<!-- c1\nc2\nc3 -->\nA aa a b\n```\ncode\n```\n\"q1\nq2\" then a  a\nlast ab\n"
m, st = mask(t)
new, rows = apply_rule(m, st, "dbl", r"\b(\w+)  ?\1\b", lambda mo: mo.group(1))
assert [(r.line, r.before, r.after) for r in rows] == [(12, "a  a", "a")], rows
m2, st2 = mask("p\n<!-- x\ny -->\nsee  this\n")
_, rows = apply_rule(m2, st2, "sp", r"  ", lambda mo: " ")
assert [r.line for r in rows] == [4], rows
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: before and after are original text with placeholders expanded" {
  run py '
from masking import mask, unmask
from engine import apply_rule
t = "so `x` `y` here\n"
m, st = mask(t)
new, rows = apply_rule(m, st, "keep", r"so (\S+) (\S+)", lambda mo: "so " + mo.group(2) + " " + mo.group(1))
assert [(r.before, r.after) for r in rows] == [("so `x` `y`", "so `y` `x`")], rows
assert unmask(new, st) == "so `y` `x` here\n"
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: several matches on one line, None and no-op replacements record nothing" {
  run py '
from masking import mask, unmask
from engine import apply_rule
m, st = mask("a  b  c   d\n")
new, rows = apply_rule(m, st, "sp", r" {2,}", lambda mo: " ")
assert unmask(new, st) == "a b c d\n" and [r.line for r in rows] == [1, 1, 1]
_, rows = apply_rule(m, st, "skip", r" {2,}", lambda mo: None)
assert rows == []
_, rows = apply_rule(m, st, "same", r" {2,}", lambda mo: mo.group())
assert rows == []
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a second run changes nothing" {
  run py '
from masking import mask, unmask
from engine import apply_rule
m, st = mask("the the cat  sat \"x x\"\n")
m, rows1 = apply_rule(m, st, "dbl", r"\b(\w+) \1\b", lambda mo: mo.group(1))
m, rows2 = apply_rule(m, st, "sp", r"(?<=\S)  +(?=\S)", lambda mo: " ")
before = m
m, rows3 = apply_rule(m, st, "dbl", r"\b(\w+) \1\b", lambda mo: mo.group(1))
m, rows4 = apply_rule(m, st, "sp", r"(?<=\S)  +(?=\S)", lambda mo: " ")
assert len(rows1) == 1 and len(rows2) == 1 and rows3 == [] and rows4 == [] and m == before
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a replacement that changes the newline count is refused" {
  run py '
from masking import mask
from engine import apply_rule
m, st = mask("the\nthe cat\n")
try:
    apply_rule(m, st, "dbl", r"the\nthe", lambda mo: "the")
except ValueError as e:
    assert "newline" in str(e)
else:
    raise SystemExit("no error")
'
  [ "$status" -eq 0 ]
}

@test "apply_rule accepts a compiled pattern or a string" {
  run py '
import re
from masking import mask
from engine import apply_rule
m, st = mask("a  b\n")
_, r1 = apply_rule(m, st, "sp", r"  ", lambda mo: " ")
_, r2 = apply_rule(m, st, "sp", re.compile(r"  "), lambda mo: " ")
assert r1 == r2 and len(r1) == 1
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a replacement that drops a masked span is refused" {
  run py '
from masking import mask
from engine import apply_rule
m, st = mask("keep `code` here and more\n")
try:
    apply_rule(m, st, "drop", r"\S+ \S+ here", lambda mo: "gone")
except ValueError as e:
    assert "masked" in str(e), e
else:
    raise SystemExit("span silently deleted")
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a replacement that adds or duplicates a masked span is refused" {
  run py '
from masking import mask
from engine import apply_rule
m, st = mask("keep `code` here `two` end\n")
for fn in (lambda mo: mo.group() + mo.group()[5:11], lambda mo: "x"):
    try:
        apply_rule(m, st, "dup", r"keep \S+ here", fn)
    except ValueError:
        continue
    raise SystemExit("accepted")
'
  [ "$status" -eq 0 ]
}

@test "apply_rule: a replacement that keeps every masked span, even reordered, is allowed" {
  run py '
from masking import mask, unmask
from engine import apply_rule
m, st = mask("one `a` two `b` three\n")
new, rows = apply_rule(m, st, "swap", r"(`a`|\S+) two (\S+)",
                       lambda mo: mo.group(2) + " two " + mo.group(1))
assert unmask(new, st) == "one `b` two `a` three\n", unmask(new, st)
assert len(rows) == 1
'
  [ "$status" -eq 0 ]
}
