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

# ---- a-an -------------------------------------------------------------------

@test "a-an data file lists at least 30 words each way and no word twice" {
  run py '
import json, pathlib
d = json.loads((pathlib.Path(masking.__file__).parent / "data" / "a_an_words.json").read_text())
assert set(d) == {"an", "a"}, set(d)
assert len(d["an"]) >= 30 and len(d["a"]) >= 30, (len(d["an"]), len(d["a"]))
allw = d["an"] + d["a"]
assert len(set(allw)) == len(allw)
assert all(w == w.lower() and w.isalpha() for w in allw)
'
  [ "$status" -eq 0 ]
}

@test "a-an fixes both directions for listed words" {
  run py '
assert fix("a-an", "Eat a apple daily.") == ("Eat an apple daily.", [(1, "a apple", "an apple")])
assert fix("a-an", "He is an user of it.")[0] == "He is a user of it."
assert fix("a-an", "Wait a hour.")[0] == "Wait an hour."
assert fix("a-an", "It was an unique find.")[0] == "It was a unique find."
assert fix("a-an", "a honest man and an European trip")[0] == "an honest man and a European trip"
assert fix("a-an", "a one-time fee")[0] == "a one-time fee"
assert fix("a-an", "an one-time fee")[0] == "a one-time fee"
'
  [ "$status" -eq 0 ]
}

@test "a-an preserves the case of the article and ignores the next word's case" {
  run py '
assert fix("a-an", "A apple fell.")[0] == "An apple fell."
assert fix("a-an", "An user logs in.")[0] == "A user logs in."
assert fix("a-an", "Pick a Apple.")[0] == "Pick an Apple."
assert fix("a-an", "AN user")[0] == "AN user"
'
  [ "$status" -eq 0 ]
}

@test "a-an leaves correct pairs, unknown words and acronyms alone" {
  run py '
for t in ["an hour", "a unique day", "an apple", "a user", "a banana", "an MBA", "a MBA",
          "an FAQ", "a FAQ", "an xyzzy", "a zork", "a an", "an a", "a\napple", "a  apple",
          "a UNIT", "extra apple", "banana apple", "a 5 apple"]:
    assert fix("a-an", t) == (t, []), t
'
  [ "$status" -eq 0 ]
}

@test "a-an skips masked spans and reports the original line" {
  run py '
t = "```\na apple\n```\n\nSee `a apple` and \"a apple\" then:\n\nlast a apple here\n"
out, rows = fix("a-an", t)
assert out == t.replace("last a apple", "last an apple"), repr(out)
assert rows == [(7, "a apple", "an apple")], rows
'
  [ "$status" -eq 0 ]
}

# ---- space-before-punct -----------------------------------------------------

@test "space-before-punct removes spaces before , . ; : ! ?" {
  run py '
for src, want in [("word , next", "word, next"), ("end .", "end."), ("a ; b", "a; b"),
                  ("note : yes", "note: yes"), ("wow !", "wow!"), ("why  ?", "why?"),
                  ("(see this) .", "(see this)."), ("done .\nnext", "done.\nnext"),
                  ("he said \x27no\x27 .", "he said \x27no\x27.")]:
    assert fix("space-before-punct", src)[0] == want, (src, fix("space-before-punct", src))
out, rows = fix("space-before-punct", "ok\n\nWait , what ?\n")
assert out == "ok\n\nWait, what?\n" and [r[0] for r in rows] == [3, 3], (out, rows)
assert rows[0] == (3, " ,", ","), rows
'
  [ "$status" -eq 0 ]
}

@test "space-before-punct leaves ellipses, emoticons, ratios, list numbers and tables" {
  run py '
for t in ["wait ... what", "wait . . . what", "so ...", "smile :)", "wink ;)", "a :D",
          "ratio 3 : 1 here", "1 . item", "  2 . item", "| a | b , c |", "x ,y", "x .y",
          ""]:
    assert fix("space-before-punct", t) == (t, []), t
'
  [ "$status" -eq 0 ]
}

@test "space-before-punct leaves a space before a masked span and masked content" {
  run py '
for t in ["word `code` .", "word [link](http://x.y) .", "see \"quoted , text\" end", "word , `code`"]:
    out, rows = fix("space-before-punct", t)
    assert out == t.replace("word , `code`", "word, `code`"), (t, out)
assert fix("space-before-punct", "```\nx , y\n```\n")[1] == []
'
  [ "$status" -eq 0 ]
}

@test "space-before-punct collapses repeated spaces between words only" {
  run py '
assert fix("space-before-punct", "one  two   three") == ("one two three", [(1, "  ", " "), (1, "   ", " ")])
for t in ["    indented line", "  - item", "trailing break  \nnext", "trailing  ", "a | b  | c\n| x  | y |",
          "-   aligned", "1.  aligned", ">  quote", "clean text only"]:
    assert fix("space-before-punct", t) == (t, []), t
out, rows = fix("space-before-punct", "```\na  b\n```\n\nc  d\n")
assert out == "```\na  b\n```\n\nc d\n" and rows == [(5, "  ", " ")], (out, rows)
'
  [ "$status" -eq 0 ]
}

@test "space-before-punct is idempotent" {
  run py '
t = "A  messy , line ; with  spaces .\n\n| t  | u |\n\nsecond  ,\n"
once = fix("space-before-punct", t)[0]
assert once == "A messy, line; with spaces.\n\n| t  | u |\n\nsecond,\n", repr(once)
assert fix("space-before-punct", once) == (once, [])
'
  [ "$status" -eq 0 ]
}

# ---- never-valid ------------------------------------------------------------

@test "never-valid data file has at least 12 entries, lowercase keys, no self-maps" {
  run py '
import json, pathlib
d = json.loads((pathlib.Path(masking.__file__).parent / "data" / "never_valid.json").read_text())
assert len(d) >= 12, len(d)
for k, v in d.items():
    assert k == k.lower() and v == v.lower() and k != v, (k, v)
for must in ["alot", "irregardless", "could of", "would of", "should of", "might of", "must of"]:
    assert must in d, must
assert "in regards to" not in d
'
  [ "$status" -eq 0 ]
}

@test "never-valid replaces non-words and modal-of phrases" {
  run py '
for src, want in [("It was alot of fun.", "It was a lot of fun."),
                  ("Irregardless of that.", "Regardless of that."),
                  ("She could of left.", "She could have left."),
                  ("He would of won, they should of known, we might of lost, you must of seen.",
                   "He would have won, they should have known, we might have lost, you must have seen."),
                  ("That is supposably true.", "That is supposedly true."),
                  ("For all intensive purposes, done.", "For all intents and purposes, done.")]:
    assert fix("never-valid", src)[0] == want, (src, fix("never-valid", src))
out, rows = fix("never-valid", "ok\nso alot here\n")
assert (out, rows) == ("ok\nso a lot here\n", [(2, "alot", "a lot")]), (out, rows)
'
  [ "$status" -eq 0 ]
}

@test "never-valid preserves case: first-letter capital and all caps" {
  run py '
assert fix("never-valid", "Could of been.")[0] == "Could have been."
assert fix("never-valid", "Alot happened.")[0] == "A lot happened."
assert fix("never-valid", "SHOULD OF STAYED")[0] == "SHOULD HAVE STAYED"
assert fix("never-valid", "Would Of course not")[0] == "Would Of course not"
'
  [ "$status" -eq 0 ]
}

@test "never-valid is word-boundary anchored and skips legitimate look-alikes" {
  run py '
for t in ["a plot of land", "the alottment", "malot", "alots", "should of course go", "Could of course not",
          "in regards to this", "irregardlessly", "outcome of it", "clean text here", "a lot"]:
    assert fix("never-valid", t) == (t, []), t
'
  [ "$status" -eq 0 ]
}

@test "never-valid leaves the same phrase inside quotes, code and links alone" {
  run py '
for t in ["She said \"I could of won, alot\" loudly.", "Use `alot` here", "See http://x.y/alot now",
          "```\ncould of\n```\n", "He said “irregardless” twice."]:
    assert fix("never-valid", t) == (t, []), t
# Link text is prose and is fixed; the URL is not.
assert fix("never-valid", "See [alot](http://x.y/alot)")[0] == "See [a lot](http://x.y/alot)"
'
  [ "$status" -eq 0 ]
}

# ---- fix round 1 ------------------------------------------------------------

@test "a-an leaves a capital A or An mid-sentence (labels) but fixes it at a sentence start" {
  run py '
for t in ["Vitamin A apple.", "Exhibit A item", "Appendix A example", "Plan A orange", "Vitamin An user"]:
    assert fix("a-an", t) == (t, []), t
assert fix("a-an", "A apple fell.")[0] == "An apple fell."
assert fix("a-an", "He left. A apple fell.")[0] == "He left. An apple fell."
assert fix("a-an", "ok\nAn user came.")[0] == "ok\nA user came."
assert fix("a-an", "Is it? An user came.")[0] == "Is it? A user came."
assert fix("a-an", "Eat a apple, then a hour.")[0] == "Eat an apple, then an hour."
'
  [ "$status" -eq 0 ]
}

@test "never-valid leaves might of and must of used as nouns, still fixes them after a pronoun" {
  run py '
for t in ["The might of Rome.", "a must of any trip", "with all the might of the army",
          "his might of will", "Its must of course", "great might of arms", "A must of every list"]:
    assert fix("never-valid", t) == (t, []), t
assert fix("never-valid", "he might of left")[0] == "he might have left"
assert fix("never-valid", "They must of known.")[0] == "They must have known."
assert fix("never-valid", "It might of been.")[0] == "It might have been."
assert fix("never-valid", "she could of left, they would of")[0] == "she could have left, they would have"
'
  [ "$status" -eq 0 ]
}
