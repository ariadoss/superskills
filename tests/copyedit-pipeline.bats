#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/copyedit.py: the pipeline, dash pass and CLI.

setup() {
  export PYTHONDONTWRITEBYTECODE=1
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TK="$REPO_ROOT/skills/copyedit/toolkit"
  CLI="$TK/copyedit.py"
  # Synthetic mixed fixture: front matter, doubled word, a/an, spacing,
  # never-valid, em-dash, a quoted line, a code fence and a link URL.
  cat > "$BATS_TEST_TMPDIR/doc.md" <<'DOC'
---
title: Notes the the draft — v1
---

The the cat found a apple under the tree .
This is a definately good idea.
Pack everything — tents, ropes, lanterns.
He said "we could of left the the room — maybe" and left.
```
code the the — here a apple
```
See [docs](http://example.com/a--b) now.
Clean ending.
DOC
  cp "$BATS_TEST_TMPDIR/doc.md" "$BATS_TEST_TMPDIR/doc.orig"
}

# has <text> <needle>: fail (with a message) unless text contains needle.
has() { case "$1" in *"$2"*) ;; *) echo "missing: $2"; return 1;; esac; }

# py <script>: python with the toolkit importable.
py() { python3 -B -I -c "import sys; sys.path.insert(0, '$TK')
import copyedit
$1"; }

EXPECTED_TEXT='---
title: Notes the the draft — v1
---

The cat found an apple under the tree.
This is a definitely good idea.
Pack everything: tents, ropes, lanterns.
He said "we could of left the the room — maybe" and left.
```
code the the — here a apple
```
See [docs](http://example.com/a--b) now.
Clean ending.
'

@test "end to end: exact corrected text and exact ledger rows with original line numbers" {
  export EXP="$EXPECTED_TEXT"
  run py "
text = open('$BATS_TEST_TMPDIR/doc.md', encoding='utf-8').read()
out, rows = copyedit.run(text)
import os
assert out == os.environ['EXP'], repr(out)
got = [(r.rule_id, r.line, r.before, r.after) for r in rows]
want = [
  ('doubled-word', 5, 'The the', 'The'),
  ('a-an', 5, 'a apple', 'an apple'),
  ('space-before-punct', 5, ' .', '.'),
  ('never-valid', 6, 'definately', 'definitely'),
  ('dash', 7, 'Pack everything — tents, ropes, lanterns.', 'Pack everything: tents, ropes, lanterns.'),
]
assert got == want, got
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "masked spans survive byte for byte" {
  run py "
text = open('$BATS_TEST_TMPDIR/doc.md', encoding='utf-8').read()
out, rows = copyedit.run(text)
for span in ['---\ntitle: Notes the the draft — v1\n---\n',
             '\"we could of left the the room — maybe\"',
             '\`\`\`\ncode the the — here a apple\n\`\`\`\n',
             '(http://example.com/a--b)']:
    assert span in out, span
"
  [ "$status" -eq 0 ]
}

@test "a second run over the output yields zero rows and identical text" {
  run py "
text = open('$BATS_TEST_TMPDIR/doc.md', encoding='utf-8').read()
out, rows = copyedit.run(text)
assert rows
out2, rows2 = copyedit.run(out)
assert rows2 == [] and out2 == out
"
  [ "$status" -eq 0 ]
}

@test "interacting fixes settle: a fix that creates a new doubled word is fixed in a later pass" {
  run py "
out, rows = copyedit.run('I could of have gone.')
assert out == 'I could have gone.', out
assert [r.before for r in rows] == ['I could of have gone.'], rows
assert copyedit.run(out) == (out, [])
"
  [ "$status" -eq 0 ]
}

@test "clean text gives an empty ledger and unchanged text" {
  run py "
t = 'A perfectly clean sentence.\nWith two lines.\n'
assert copyedit.run(t) == (t, [])
assert copyedit.run('') == ('', [])
"
  [ "$status" -eq 0 ]
}

@test "rows are sorted by line, then rule order" {
  run py "
out, rows = copyedit.run('b definately x x\nThe the cat .\n')
keys = [(r.line, r.rule_id) for r in rows]
assert keys == sorted(keys, key=lambda k: (k[0], ['doubled-word','a-an','space-before-punct','never-valid','dash'].index(k[1]))), keys
assert [r.line for r in rows] == sorted(r.line for r in rows)
"
  [ "$status" -eq 0 ]
}

@test "CRLF text round-trips through run()" {
  run py "
t = 'The the cat.\r\nPack all — tents, ropes, lanterns.\r\nDone.\r\n'
out, rows = copyedit.run(t)
assert out == 'The cat.\r\nPack all: tents, ropes, lanterns.\r\nDone.\r\n', repr(out)
assert [(r.rule_id, r.line) for r in rows] == [('doubled-word', 1), ('dash', 2)], rows
assert copyedit.run(out) == (out, [])
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "every row's before is original text: a dash on an already-fixed line merges into one row" {
  run py "
t = 'The the cat — tents, ropes, lanterns and a apple.\n'
out, rows = copyedit.run(t)
assert out == 'The cat: tents, ropes, lanterns and an apple.\n', repr(out)
got = [(r.rule_id, r.line, r.before, r.after) for r in rows]
assert got == [('doubled-word.a-an.dash', 1, 'The the cat — tents, ropes, lanterns and a apple.',
                'The cat: tents, ropes, lanterns and an apple.')], got
assert copyedit.run(out) == (out, [])
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "a fix made on text an earlier fix produced keeps the original before" {
  run py "
out, rows = copyedit.run('I could of have gone.')
assert out == 'I could have gone.', out
got = [(r.rule_id, r.line, r.before, r.after) for r in rows]
assert got == [('doubled-word.never-valid', 1, 'I could of have gone.', 'I could have gone.')], got
assert copyedit.run(out) == (out, [])
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "independent fixes on one line keep their own span rows" {
  run py "
out, rows = copyedit.run('The the cat found a apple.\n')
got = [(r.rule_id, r.before, r.after) for r in rows]
assert got == [('doubled-word', 'The the', 'The'), ('a-an', 'a apple', 'an apple')], got
"
  [ "$status" -eq 0 ]
}

@test "a dash ending a wrapped line is left alone, reported, and the rest is still fixed" {
  printf 'The the cat.\nWrapped sentence goes on —\nand continues here.\nPack all — tents, ropes, lanterns.\n' > "$BATS_TEST_TMPDIR/wrap.md"
  run py "
t = open('$BATS_TEST_TMPDIR/wrap.md', encoding='utf-8').read()
out, rows = copyedit.run(t)
assert out == 'The cat.\nWrapped sentence goes on —\nand continues here.\nPack all: tents, ropes, lanterns.\n', repr(out)
assert [(r.rule_id, r.line) for r in rows] == [('doubled-word', 1), ('dash', 4)], rows
assert copyedit.run(out) == (out, [])
"
  echo "$output"
  [ "$status" -eq 0 ]
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/wrap.md"
  [ "$status" -eq 0 ]
  has "$output" "dash fix skipped on lines 2, 3: line wraps at a dash"
  has "$output" "2 fixes"
  [ "$(cat "$BATS_TEST_TMPDIR/wrap_copyedited.md")" = "$(printf 'The cat.\nWrapped sentence goes on —\nand continues here.\nPack all: tents, ropes, lanterns.')" ]
  run grep -q '^| dash | [23] |' "$BATS_TEST_TMPDIR/wrap_copyedited.ledger.md"
  [ "$status" -ne 0 ]
}

@test "a file that is only a wrapped dash still succeeds unchanged" {
  printf 'Wrapped sentence goes on —\nand continues here.\n' > "$BATS_TEST_TMPDIR/only.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/only.md"
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/only.md" "$BATS_TEST_TMPDIR/only_copyedited.md"
}

@test "the pass cap: an always-changing rule raises PipelineError after 5 passes" {
  run py "
import re, rules, engine
calls = []
def flip(masked, state):
    calls.append(1)
    return engine.apply_rule(masked, state, 'flip', r'[xy]', lambda m: 'y' if m.group() == 'x' else 'x')
rules.RULES = [('flip', flip)]
try:
    copyedit.run('x')
except copyedit.PipelineError as e:
    assert 'did not settle' in str(e), e
else:
    raise SystemExit('no error')
assert len(calls) == 5, len(calls)
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "CLI writes FILE_copyedited.md and FILE_copyedited.ledger.md, source untouched" {
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc.md"
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/doc_copyedited.md")" = "${EXPECTED_TEXT%$'\n'}" ]
  cmp "$BATS_TEST_TMPDIR/doc.md" "$BATS_TEST_TMPDIR/doc.orig"
  grep -q '^| doubled-word | 5 |' "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md"
  grep -q '^| dash | 7 |' "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md"
  has "$output" "5 fixes"
  has "$output" "doc_copyedited.md"
  has "$output" "doc_copyedited.ledger.md"
}

@test "CLI output of its own output makes zero fixes" {
  python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc_copyedited.md"
  [ "$status" -eq 0 ]
  has "$output" "0 fixes"
  cmp "$BATS_TEST_TMPDIR/doc_copyedited.md" "$BATS_TEST_TMPDIR/doc_copyedited_copyedited.md"
}

@test "CLI keeps CRLF files CRLF" {
  printf 'The the cat.\r\nDone.\r\n' > "$BATS_TEST_TMPDIR/w.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/w.md"
  [ "$status" -eq 0 ]
  [ "$(printf 'The cat.\r\nDone.\r\n' | cmp - "$BATS_TEST_TMPDIR/w_copyedited.md"; echo $?)" = "0" ]
}

@test "CLI refuses when the output path would be the source (symlink)" {
  cp "$BATS_TEST_TMPDIR/doc.md" "$BATS_TEST_TMPDIR/link_src.md"
  ln -s link_src.md "$BATS_TEST_TMPDIR/link_copyedited.md"
  cp "$BATS_TEST_TMPDIR/doc.md" "$BATS_TEST_TMPDIR/link.md"
  rm "$BATS_TEST_TMPDIR/link_copyedited.md"
  ln -s link.md "$BATS_TEST_TMPDIR/link_copyedited.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/link.md"
  [ "$status" -ne 0 ]
  has "$output" "overwrite"
  cmp "$BATS_TEST_TMPDIR/link.md" "$BATS_TEST_TMPDIR/doc.orig"
}

@test "CLI --stdout prints the corrected text and writes nothing" {
  run python3 -B -I "$CLI" --stdout "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -eq 0 ]
  [ "$output" = "${EXPECTED_TEXT%$'\n'}" ]
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.md" ]
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md" ]
}

@test "CLI --ledger-only prints the ledger and writes nothing" {
  run python3 -B -I "$CLI" --ledger-only "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -eq 0 ]
  has "$output" "| rule | line | before | after |"
  has "$output" "| never-valid | 6 |"
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.md" ]
}

@test "CLI errors: missing file, directory, bad args, both modes" {
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/nope.md"
  [ "$status" -ne 0 ]
  has "$output" "nope.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR"
  [ "$status" -ne 0 ]
  run python3 -B -I "$CLI"
  [ "$status" -ne 0 ]
  run python3 -B -I "$CLI" --stdout --ledger-only "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -ne 0 ]
}

@test "CLI exits nonzero with a message when the passes do not settle" {
  run python3 -B -I -c "
import sys; sys.path.insert(0, '$TK')
import copyedit, rules, engine
def flip(masked, state):
    return engine.apply_rule(masked, state, 'flip', r'[xy]', lambda m: 'y' if m.group() == 'x' else 'x')
rules.RULES = [('flip', flip)]
printf = open('$BATS_TEST_TMPDIR/f.md', 'w'); printf.write('x\n'); printf.close()
sys.exit(copyedit.main(['$BATS_TEST_TMPDIR/f.md']))
"
  [ "$status" -ne 0 ]
  has "$output" "did not settle"
  [ ! -e "$BATS_TEST_TMPDIR/f_copyedited.md" ]
}

@test "chained fixes merge: the revert of the merged row gives back the original line" {
  run py "
t = 'They could of of gone. She saw an an user.\n'
out, rows = copyedit.run(t)
assert out == 'They could have gone. She saw a user.\n', repr(out)
assert len(rows) == 1, rows
r = rows[0]
assert r.line == 1 and r.before == 'They could of of gone. She saw an an user.', r
assert r.after == 'They could have gone. She saw a user.', r
assert r.rule_id == 'doubled-word.a-an.never-valid', r.rule_id
assert out.split('\n')[r.line - 1].replace(r.after, r.before) == t.split('\n')[0]
assert copyedit.run(out) == (out, [])
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "every unmerged row's after is in the final line and reverting all of them restores the line" {
  run py "
import itertools
texts = ['They could of of gone. She saw an an user.\n',
         'The the cat found a apple and a definately good idea .\n',
         'I could of have gone to a university and a hour later.\n']
for t in texts:
    out, rows = copyedit.run(t)
    final = out.split('\n')
    for n in {r.line for r in rows}:
        mine = [r for r in rows if r.line == n]
        line = final[n - 1]
        if len(mine) > 1:
            for r in mine:
                assert r.after in line, (r, line)
            for order in itertools.permutations(mine):
                cur = line
                for r in order:
                    cur = cur.replace(r.after, r.before, 1)
                if cur == t.split('\n')[n - 1]:
                    break
            else:
                raise AssertionError(('unrevertible', mine, line))
"
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "mixed line endings are kept byte for byte while fixes apply within lines" {
  printf 'the the cat\r\nis is here\nmixed\r' > "$BATS_TEST_TMPDIR/m.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/m.md"
  [ "$status" -eq 0 ]
  printf 'the cat\r\nis here\nmixed\r' | cmp - "$BATS_TEST_TMPDIR/m_copyedited.md"
  run python3 -B -I "$CLI" --ledger-only "$BATS_TEST_TMPDIR/m.md"
  has "$output" '| doubled-word | 1 |'
  has "$output" '| doubled-word | 2 |'
}

@test "a lone CR line ending is kept, and fixes still apply" {
  printf 'the the cat\rIs is here\r' > "$BATS_TEST_TMPDIR/cr.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/cr.md"
  [ "$status" -eq 0 ]
  printf 'the cat\rIs here\r' | cmp - "$BATS_TEST_TMPDIR/cr_copyedited.md"
}

@test "pure CRLF stays CRLF, pure LF stays LF, with a dash fix in the file" {
  printf 'The the cat.\r\nPack all — tents, ropes, lanterns.\r\nDone.' > "$BATS_TEST_TMPDIR/c.md"
  python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/c.md" >/dev/null
  printf 'The cat.\r\nPack all: tents, ropes, lanterns.\r\nDone.' | cmp - "$BATS_TEST_TMPDIR/c_copyedited.md"
  printf 'The the cat.\nPack all — tents, ropes, lanterns.\nDone.\n' > "$BATS_TEST_TMPDIR/l.md"
  python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/l.md" >/dev/null
  printf 'The cat.\nPack all: tents, ropes, lanterns.\nDone.\n' | cmp - "$BATS_TEST_TMPDIR/l_copyedited.md"
}

@test "mixed endings: --stdout keeps them and a second run makes zero fixes" {
  printf 'the the cat\r\nis is here\nmixed\r' > "$BATS_TEST_TMPDIR/m.md"
  python3 -B -I "$CLI" --stdout "$BATS_TEST_TMPDIR/m.md" > "$BATS_TEST_TMPDIR/m.out"
  printf 'the cat\r\nis here\nmixed\r' | cmp - "$BATS_TEST_TMPDIR/m.out"
  python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/m.md" >/dev/null
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/m_copyedited.md"
  has "$output" "0 fixes"
}

@test "CLI exits 1 with a message when a rule's replacement breaks the masking contract" {
  run python3 -B -I -c "
import sys; sys.path.insert(0, '$TK')
import copyedit, rules, engine
def bad(masked, state):
    return engine.apply_rule(masked, state, 'bad', r'cat', lambda m: 'a\nb')
rules.RULES = [('bad', bad)]
open('$BATS_TEST_TMPDIR/b.md', 'w').write('the cat\n')
sys.exit(copyedit.main(['$BATS_TEST_TMPDIR/b.md']))
"
  [ "$status" -eq 1 ]
  has "$output" "copyedit.py: bad: replacement changes the newline count"
  case "$output" in *Traceback*) echo "traceback leaked"; false;; esac
  [ ! -e "$BATS_TEST_TMPDIR/b_copyedited.md" ]
}

@test "a line with many fixes finishes quickly (no exponential revert search)" {
  python3 -c "print(' '.join(['I saw the the cat.']*14) + ' It was a a apple.')" > "$BATS_TEST_TMPDIR/many.md"
  python3 -c "print('One sentence here.  '*12)" >> "$BATS_TEST_TMPDIR/many.md"
  python3 -c "print('hello world . '*12)" >> "$BATS_TEST_TMPDIR/many.md"
  run timeout 20 python3 -B -I "$CLI" --stdout "$BATS_TEST_TMPDIR/many.md"
  [ "$status" -eq 0 ]
  has "$output" "I saw the cat. I saw the cat."
  run timeout 20 python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/many.md"
  [ "$status" -eq 0 ]
  ! grep -q "the the" "$BATS_TEST_TMPDIR/many_copyedited.md" || false
}

@test "CLI refuses to write through a symlinked output path" {
  ln -s "$BATS_TEST_TMPDIR/elsewhere.txt" "$BATS_TEST_TMPDIR/doc_copyedited.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -eq 1 ]
  has "$output" "symlink"
  [ ! -e "$BATS_TEST_TMPDIR/elsewhere.txt" ]
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md" ]
}

@test "CLI refuses to write through a symlinked ledger path, and writes neither file" {
  ln -s "$BATS_TEST_TMPDIR/elsewhere.txt" "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -eq 1 ]
  has "$output" "symlink"
  [ ! -e "$BATS_TEST_TMPDIR/elsewhere.txt" ]
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.md" ]
}

@test "front matter after a UTF-8 BOM is left byte for byte" {
  printf '\xef\xbb\xbf---\ntitle: the the cat\n---\nBody the the text.\n' > "$BATS_TEST_TMPDIR/bom.md"
  run python3 -B -I "$CLI" --stdout "$BATS_TEST_TMPDIR/bom.md"
  [ "$status" -eq 0 ]
  has "$output" "title: the the cat"
  has "$output" "Body the text."
}

@test "TOML front matter (+++) is left byte for byte" {
  printf "+++\nsummary = 'He saw the the cat'\n+++\nBody the the text.\n" > "$BATS_TEST_TMPDIR/toml.md"
  run python3 -B -I "$CLI" --stdout "$BATS_TEST_TMPDIR/toml.md"
  [ "$status" -eq 0 ]
  has "$output" "summary = 'He saw the the cat'"
  has "$output" "Body the text."
}

@test "CLI refuses to write when the output path is a directory, and writes neither file" {
  mkdir "$BATS_TEST_TMPDIR/doc_copyedited.md"
  run python3 -B -I "$CLI" "$BATS_TEST_TMPDIR/doc.md"
  [ "$status" -eq 1 ]
  has "$output" "is not a regular file"
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/doc_copyedited.md")" ]
  [ ! -e "$BATS_TEST_TMPDIR/doc_copyedited.ledger.md" ]
  cmp "$BATS_TEST_TMPDIR/doc.md" "$BATS_TEST_TMPDIR/doc.orig"
}

@test "a line with more than 40 fixes is logged as one whole-line row that reverts cleanly" {
  python3 -c "print(' '.join(['I saw the the cat.']*41))" > "$BATS_TEST_TMPDIR/cap.md"
  run python3 -B -I "$CLI" --ledger-only "$BATS_TEST_TMPDIR/cap.md"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c '^| doubled-word | 1 |')" -eq 1 ]
  has "$output" "| doubled-word | 1 | \"$(python3 -c "print(' '.join(['I saw the the cat.']*41))")\" | \"$(python3 -c "print(' '.join(['I saw the cat.']*41))")\" |"
}
