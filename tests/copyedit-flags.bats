#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/flags.py: flag-only detectors and copyedit.py --flags.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
  CLI="$TK/copyedit.py"
}

# py <script>: python with the toolkit importable.
py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
import flags, masking, copyedit, ledger
def found(text):
    return [(f.rule_id, f.line, f.text) for f in flags.find_flags(text)]
$1"; }

@test "true passives are flagged with the original span" {
  run py "
assert found('The door was opened by the guard.') == [('passive', 1, 'was opened')]
assert found('It had been forgotten.') == [('passive', 1, 'been forgotten')]
assert found('The bridge is being built.') == [('passive', 1, 'is being built')]
assert found('The gates were closed at dusk.') == [('passive', 1, 'were closed')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "irregular participles are flagged and an adverb may sit between" {
  run py "
assert found('The letter was written in haste.') == [('passive', 1, 'was written')]
assert found('The gift was quickly taken.') == [('passive', 1, 'was quickly taken')]
assert found('It is never spoken of.') == [('passive', 1, 'is never spoken')]
assert found('Rules are also broken here.') == [('passive', 1, 'are also broken')]
assert found('It was NOT given.') == [('passive', 1, 'was NOT given')]
assert found('Be seen.') == [('passive', 1, 'Be seen')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "adjectival participles and non-passives are not flagged" {
  run py "
for s in ['She was tired.', 'He is married.', 'I am excited.', 'The door was open.',
          'They were surprised at the news.', 'We are interested.', 'He was lost.',
          'She is gone.', 'I was supposed to call.', 'He is used to the cold.',
          'The house was red.', 'We need bread.', 'It was a long walk.',
          'She was happily married.']:
    assert found(s) == [], (s, found(s))
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "was used (not 'used to') is a passive" {
  run py "
assert found('The tool was used daily.') == [('passive', 1, 'was used')]
assert found('She was used to it.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "dialogue in paired quotes, code, front matter and links are not flagged" {
  run py "
text = '''---
title: It was written
---

She said \"the door was opened by him\" and left.
\`\`\`
it was written here
\`\`\`
Inline \`was opened\` stays and [it was taken](http://x.example/was-built) too.
Plain: the cup was broken.
'''
assert found(text) == [('passive', 10, 'was broken')], found(text)
# an unmatched quote masks nothing
assert found('He said \"it was done.') == [('passive', 1, 'was done')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "line numbers are original lines in a multi-line fixture, text unaffected by masking" {
  run py "
text = '''---
a: b
---
Intro line.
\`\`\`
x
y
\`\`\`
First was seen.

Second \"quoted
across\" lines. Third was taken.
'''
assert found(text) == [('passive', 9, 'was seen'), ('passive', 12, 'was taken')], found(text)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a passive wrapped across a line break is flagged on its first line" {
  run py "
got = flags.find_flags('The cup was\nbroken today.')
assert [(f.line, f.text) for f in got] == [(1, 'was\nbroken')], got
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "CRLF text gives the same flags and lines" {
  run py "
lf = 'One.\nThe cup was broken.\nTwo was seen.\n'
assert found(lf.replace('\n', '\r\n')) == found(lf) == [('passive', 2, 'was broken'), ('passive', 3, 'was seen')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "empty and passive-free text give no flags" {
  run py "
assert flags.find_flags('') == []
assert flags.find_flags('Cats sleep. Dogs bark.\n') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "no flag text ever contains a placeholder, even with masked spans next to a passive" {
  run py "
text = 'It was \"x\" taken. See [a](http://u.example) was taken \`c\` and was done \"q\"\n'
for f in flags.find_flags(text):
    assert masking.token_spans(f.text) == [], f
    assert f.text in text, f
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "find_flags does not change its input and Flag is frozen" {
  run py "
text = 'The cup was broken.\n'
before = text
flags.find_flags(text)
assert text == before
f = flags.find_flags(text)[0]
try:
    f.line = 3
except Exception:
    pass
else:
    raise SystemExit('Flag is mutable')
assert f.note
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "FLAG_RULES is an ordered registry of (rule_id, fn) and passive is in it" {
  run py "
ids = [r for r, _ in flags.FLAG_RULES]
assert 'passive' in ids and len(ids) == len(set(ids))
masked, state = masking.mask('The cup was broken.')
hits = dict(flags.FLAG_RULES)['passive'](masked, state)
assert len(hits) == 1
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "data files: sorted, lowercase, unique, disjoint lists of words" {
  run python3 -B -I -c "
import json, pathlib
d = pathlib.Path('$TK/data')
seen = {}
for name in ('irregular_participles.json', 'participle_adjectives.json'):
    words = json.loads((d / name).read_text(encoding='utf-8'))
    assert isinstance(words, list) and words, name
    assert all(isinstance(w, str) and w.isalpha() and w == w.lower() for w in words), name
    assert words == sorted(words), name + ' not sorted'
    assert len(words) == len(set(words)), name + ' has duplicates'
    seen[name] = set(words)
assert 90 <= len(seen['irregular_participles.json']) <= 170
assert not seen['irregular_participles.json'] & seen['participle_adjectives.json']
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "ledger.table is the shared table writer: render output is unchanged" {
  run py "
rows = [ledger.Row('r', 3, ' a|b ', 'c\"d')]
assert ledger.render(rows) == (
    '| rule | line | before | after |\n| --- | ---: | --- | --- |\n'
    '| r | 3 | \" a\\\\u007cb \" | \"c\\\\\"d\" |\n'), repr(ledger.render(rows))
assert ledger.table([('a', 'l'), ('n', 'r')], [['x', '1']]) == '| a | n |\n| --- | ---: |\n| x | 1 |\n'
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "flags.render is a table of rule, line, text, note with escaped cells" {
  run py "
out = flags.render(flags.find_flags('Intro.\nThe cup was broken.\n'))
lines = out.split('\n')
assert lines[0] == '| rule | line | text | note |', lines[0]
assert lines[1] == '| --- | ---: | --- | --- |'
assert lines[2].startswith('| passive | 2 | \"was broken\" | \"'), lines[2]
assert flags.render([]) == '| rule | line | text | note |\n| --- | ---: | --- | --- |\n'
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "CLI --flags prints the table, exits 0, writes nothing, leaves the source byte-identical" {
  d="$BATS_TEST_TMPDIR"
  printf 'Start.\nThe cup was broken.\n"Quoted was done."\n' > "$d/doc.md"
  cp "$d/doc.md" "$d/doc.orig"
  run python3 -B "$CLI" --flags "$d/doc.md"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  first="$output"
  [ "$(printf '%s\n' "$output" | sed -n 3p)" != "" ] || return 1
  case "$output" in *'| passive | 2 | "was broken" |'*) ;; *) echo "$output"; return 1;; esac
  cmp "$d/doc.md" "$d/doc.orig"
  [ "$(ls "$d" | sort | paste -sd' ' -)" = "doc.md doc.orig" ] || { ls "$d"; return 1; }
  run python3 -B "$CLI" --flags "$d/doc.md"
  [ "$output" = "$first" ]
}

@test "CLI --flags on a CRLF file reports the same lines; empty file gives an empty table" {
  d="$BATS_TEST_TMPDIR"
  printf 'One.\r\nThe cup was broken.\r\n' > "$d/crlf.md"
  run python3 -B "$CLI" --flags "$d/crlf.md"
  [ "$status" -eq 0 ]
  case "$output" in *'| passive | 2 | "was broken" |'*) ;; *) echo "$output"; return 1;; esac
  : > "$d/empty.md"
  run python3 -B "$CLI" --flags "$d/empty.md"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '| rule | line | text | note |\n| --- | ---: | --- | --- |')" ]
}

@test "CLI --flags combined with --stdout or --ledger-only is rejected with exit 2" {
  d="$BATS_TEST_TMPDIR"
  printf 'The cup was broken.\n' > "$d/doc.md"
  run python3 -B "$CLI" --flags --stdout "$d/doc.md"
  [ "$status" -eq 2 ]
  run python3 -B "$CLI" --flags --ledger-only "$d/doc.md"
  [ "$status" -eq 2 ]
  [ "$(ls "$d")" = "doc.md" ]
}

@test "the normal pipeline is unaffected: passives are never edited" {
  run py "
text = 'The cup was broken by the the dog.\n'
out, rows = copyedit.run(text)
assert out == 'The cup was broken by the dog.\n', repr(out)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "-ed nouns and adjectives are not passives (hundred, kindred, hatred, aged, -dred/-tred words)" {
  run py "
for s in ['It was hundred.', 'It was kindred.', 'She is hatred.', 'He was aged 40.',
          'It was shred.', 'It was sacred.']:
    assert found(s) == [], (s, found(s))
assert found('The wall was covered.') == [('passive', 1, 'was covered')]
assert found('It was hired.') == [('passive', 1, 'was hired')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "common irregular participles flag: heard, sung, sunk, drunk, lit, spun, swung, stood, felt, lain, gotten" {
  run py "
for w in ['heard', 'sung', 'sunk', 'drunk', 'lit', 'spun', 'swung', 'stood', 'felt', 'lain', 'gotten']:
    s = 'It was ' + w + ' there.'
    assert found(s) == [('passive', 1, 'was ' + w)], (w, found(s))
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "'fed up' is not a passive but 'was fed' alone is not flagged either" {
  run py "
assert found('He was fed up.') == []
assert found('He was fed.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "text of a [text][ref] reference link is not flagged" {
  run py "
text = 'See [it was taken][r] now.\n\n[r]: http://x.example/\nThe cup was broken.\n'
assert found(text) == [('passive', 4, 'was broken')], found(text)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
