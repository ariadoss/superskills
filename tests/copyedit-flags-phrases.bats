#!/usr/bin/env bats
# Tests for the phrase-list and structure flag rules (weasel, wordy, cliche,
# turkey-city, there-is, so-opener, repeated-opener, lexical-illusion).

load helpers/copyedit-flags

@test "registry order is fixed and rule ids are stable" {
  run py "
ids = [r for r, _ in flags.FLAG_RULES]
assert ids == ['passive', 'weasel', 'wordy', 'cliche', 'turkey-city', 'there-is',
               'so-opener', 'repeated-opener', 'lexical-illusion', 'stock-opener',
               'imagine-opener', 'scaffolding', 'brochure', 'filler', 'source-narration',
               'verdict-tag', 'callback-tag', 'stiff-afterthought', 'and-chain',
               'corrective-tag', 'punchline-tag', 'semicolon', 'parentheticals',
               'emoji-hashtag', 'headline'], ids
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "each phrase rule has a true hit with the original span and line" {
  run py "
assert only('weasel', 'He was quite tired.') == [(1, 'quite')]
assert only('weasel', 'A number of men left.') == [(1, 'A number of')]
assert only('wordy', 'We left in order to rest.') == [(1, 'in order to')]
assert only('wordy', 'Due to the fact that it rained, we stayed.') == [(1, 'Due to the fact that')]
assert only('cliche', 'At the end of the day, we won.') == [(1, 'At the end of the day')]
assert only('cliche', 'It was a blessing in disguise.') == [(1, 'a blessing in disguise')]
assert only('turkey-city', 'As you know, the ship leaves.') == [(1, 'As you know,')]
assert only('turkey-city', 'Little did he know.') == [(1, 'Little did he know')]
assert only('turkey-city', 'She woke up and stretched.') == [(1, 'woke up and')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "phrases are word-bounded: near-misses do not flag" {
  run py "
assert only('weasel', 'They gather at noon.') == []
assert only('weasel', 'The veryfied seal.') == []
assert only('weasel', 'A reallyfine day.') == []
assert only('wordy', 'The inordinate heat.') == []
assert only('cliche', 'At the end of the days.') == []
assert only('turkey-city', 'As you know the answer, say it.') == []
assert only('turkey-city', 'Little did he knowingly act.') == []
assert only('turkey-city', 'She woke up anew.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "matching is case-insensitive and a multi-word phrase spans one space or one line break" {
  run py "
assert only('weasel', 'QUITE so.') == [(1, 'QUITE')]
assert only('wordy', 'In Order To win.') == [(1, 'In Order To')]
assert only('wordy', 'in order\nto win.') == [(1, 'in order\nto')]
assert only('wordy', 'in order  to win.') == [(1, 'in order  to')]
assert only('wordy', 'in order\n\nto win.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the scanner takes the longest match and never reports overlaps" {
  run py "
import phrases
spec = {'rule_id': 'x', 'note': 'n', 'phrases': ['in the', 'in the end', 'the end of', 'end']}
scan = phrases.scanner(spec)
got = [(s, e) for s, e, _ in scan('in the end of it')]
assert got == [(0, 10)], got
got = [(s, e) for s, e, _ in scan('so in the end')]
assert got == [(3, 13)], got
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "wordy flags carry the plainer form in the note" {
  run py "
f = flags.find_flags('We met at this point in time.')
w = [x for x in f if x.rule_id == 'wordy']
assert len(w) == 1 and 'now' in w[0].note, w
f = flags.find_flags('In the event that it fails, stop.')
w = [x for x in f if x.rule_id == 'wordy']
assert len(w) == 1 and '\"if\"' in w[0].note, w
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "turkey-city notes tell the reader to check before treating it as a failure" {
  run py "
f = [x for x in flags.find_flags('As you know, it is late.') if x.rule_id == 'turkey-city']
assert len(f) == 1 and 'check' in f[0].note.lower(), f
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "masked text is never flagged by weasel, wordy and cliche: dialogue, code, front matter, links" {
  run py "
t = ('---\ntitle: In order to quite\n---\n\n'
     '\"It is quite late in order to,\" she said.\n\n'
     'Run \`in order to\` now. See [at the end of the day](http://a.b/quite) and http://x.y/rather.\n\n'
     '\`\`\`\nquite in order to\n\`\`\`\n')
assert found(t) == [], found(t)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "phrase hits report original line numbers after masked blocks" {
  run py "
t = '---\na: b\n---\n\n\`\`\`\ncode\n\`\`\`\n\nOne.\nIt was quite so.\n'
assert only('weasel', t) == [(10, 'quite')], only('weasel', t)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "there-is flags a sentence that opens with There is/are/was/were" {
  run py "
assert only('there-is', 'There is a cat.') == [(1, 'There is')]
assert only('there-is', 'Dogs ran. There were many.') == [(1, 'There were')]
assert only('there-is', 'First.\n\nthere are three.') == [(3, 'there are')]
assert only('there-is', 'There was a time.') == [(1, 'There was')]
assert only('there-is', 'Out there is a cat.') == []
assert only('there-is', 'There the cat sat.') == []
assert only('there-is', 'Nothing there is odd.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "so-opener flags a sentence starting with So, mid-sentence so does not flag" {
  run py "
assert only('so-opener', 'So we left.') == [(1, 'So')]
assert only('so-opener', 'We ran. So, we left.') == [(1, 'So')]
assert only('so-opener', 'It was so cold.') == []
assert only('so-opener', 'We left, so we ran.') == []
assert only('so-opener', 'Sobering news.') == []
assert only('so-opener', 'Soon we left.') == []
for t in ['So many came.', 'So much for that.', 'So far, so good.', 'So long, friend.', 'So\nmany came.']:
    assert only('so-opener', t) == [], t
assert only('so-opener', 'So much. So we left.') == [(1, 'So')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "repeated-opener flags the third sentence in a row with the same first word" {
  run py "
t = 'The cat ran. The dog sat. The bird sang. The fish swam.'
assert only('repeated-opener', t) == [(1, 'The')], only('repeated-opener', t)
t = 'The cat ran. The dog sat. A bird sang. The fish swam. The owl hooted.'
assert only('repeated-opener', t) == []
t = 'I ran.\nI sat.\nI sang.'
assert only('repeated-opener', t) == [(3, 'I')]
t = 'The cat ran. the dog sat. THE bird sang.'
assert only('repeated-opener', t) == [(1, 'THE')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "repeated-opener does not run across paragraphs and flags once per run" {
  run py "
t = 'The cat ran. The dog sat.\n\nThe bird sang.'
assert only('repeated-opener', t) == []
t = 'We ran. We sat. We sang. We ate. We slept. We woke.'
assert len(only('repeated-opener', t)) == 1
t = 'We ran. We sat. We sang.\n\nWe ate. We slept. We woke.'
assert [l for l, _ in only('repeated-opener', t)] == [1, 3]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a masked sentence breaks a run of repeated openers" {
  run py "
t = 'We ran. We sat. \"Go.\" We sang.'
assert only('repeated-opener', t) == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "lexical-illusion flags the same word ending one line and starting the next" {
  run py "
assert only('lexical-illusion', 'He saw the\nthe moon.') == [(1, 'the\nthe')]
assert only('lexical-illusion', 'He saw The\n  the moon.') == [(1, 'The\n  the')]
assert only('lexical-illusion', 'He saw the\nmoon.') == []
assert only('lexical-illusion', 'He saw the\n\nthe moon.') == []
assert only('lexical-illusion', 'He saw other\nthe moon.') == []
assert only('lexical-illusion', 'He saw the\nthem.') == []
assert only('lexical-illusion', 'A cat\nat home.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "structure rules ignore masked text and keep original lines" {
  run py "
t = '---\nk: v\n---\n\n\`so\nso\` and \"So there is a cat.\"\n\nThere is a hat.\n'
assert only('there-is', t) == [(8, 'There is')], only('there-is', t)
assert only('so-opener', t) == []
assert only('lexical-illusion', t) == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "CRLF text gives the same phrase and structure flags and lines" {
  run py "
lf = 'One.\nThere is quite a cat.\nSo we left in order to\nrest rest.\n'
assert found(lf.replace('\n', '\r\n')) == found(lf)
assert len(found(lf)) >= 4, found(lf)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "no flag text contains a placeholder and the input is never changed" {
  run py "
t = 'So \"hi\" in order to see \`x\` quite [a](http://b.c) well.\nThere is a the\nthe end.'
before = t
got = flags.find_flags(t)
assert t == before and got
for f in got:
    assert not any(0xE000 <= ord(c) <= 0xF8FF or ord(c) >= 0xF0000 for c in f.text), f
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "flags are idempotent and the pipeline never edits flagged text" {
  src="$BATS_TEST_TMPDIR/doc.md"
  printf 'So there is quite a cat in order to see.\nThe the end.\n' > "$src"
  run python3 -B -I "$CLI" --flags "$src"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  first="$output"
  run python3 -B -I "$CLI" --flags "$src"
  [ "$output" = "$first" ] || { echo "$output"; return 1; }
  echo "$first" | grep -q "weasel" || { echo "$first"; return 1; }
  run python3 -B -I "$CLI" "$src"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q "quite a cat in order to" "$BATS_TEST_TMPDIR/doc_copyedited.md" || false
  grep -q "^So there is" "$BATS_TEST_TMPDIR/doc_copyedited.md" || false
}

@test "phrase data files: valid JSON shape, sorted unique lowercase phrases, plain on wordy" {
  run python3 -B -I -c "
import json, pathlib
d = pathlib.Path('$TK/data')
sizes = {'weasel': (20, 40), 'wordy': (25, 45), 'cliche': (35, 60), 'turkey-city': (8, 16)}
for rule, (lo, hi) in sizes.items():
    spec = json.loads((d / (rule + '.json')).read_text(encoding='utf-8'))
    assert set(spec) == {'rule_id', 'note', 'phrases'}, rule
    assert spec['rule_id'] == rule and isinstance(spec['note'], str) and spec['note']
    entries = spec['phrases']
    assert lo <= len(entries) <= hi, (rule, len(entries))
    if rule == 'wordy':
        assert all(set(e) == {'phrase', 'plain'} and e['plain'].strip() for e in entries)
        words = [e['phrase'] for e in entries]
    else:
        assert all(isinstance(e, str) for e in entries)
        words = entries
    assert words == sorted(words), rule + ' not sorted'
    assert len(words) == len(set(words)), rule + ' has duplicates'
    for w in words:
        assert w == w.lower() and w == ' '.join(w.split()) and w, (rule, w)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "turkey-city sees paired-quote dialogue, with the original line number" {
  run py "
t = 'One.\n\n\"As you know, Bob,\" she said.\n'
assert only('turkey-city', t) == [(3, 'As you know,')], only('turkey-city', t)
t = 'A \u201cwoke up and sat\u201d b.'
assert only('turkey-city', t) == [(1, 'woke up and')]
t = 'He said \"hi\nas you know, ok\" today.'
assert only('turkey-city', t) == [(2, 'as you know,')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "other rules still skip dialogue: a passive or weasel word inside quotes is not flagged" {
  run py "
t = '\"The door was opened, quite wide,\" she said.'
assert found(t) == [], found(t)
t = '\"As you know, it was opened,\" he said.'
assert [r for r, _, _ in found(t)] == ['turkey-city'], found(t)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "turkey-city stays blind to code, front matter and links even next to dialogue" {
  run py "
t = ('---\ntitle: As you know, x\n---\n\nRun \`as you know,\` now. See [as you know, ok](http://a.b/).\n\n'
     '\`\`\`\nlittle did he know\n\`\`\`\n\n\"Little did he know.\"\n')
assert only('turkey-city', t) == [(11, 'Little did he know')], only('turkey-city', t)
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "structure rules start a sentence after a markdown marker" {
  run py "
assert only('there-is', '# Title\nThere is text.') == [(2, 'There is')]
assert only('there-is', '- There is a cat.') == [(1, 'There is')]
assert only('there-is', '* There are two.\n+ There was one.') == [(1, 'There are'), (2, 'There was')]
assert only('there-is', '1. There is a cat.') == [(1, 'There is')]
assert only('so-opener', '> So we went.') == [(1, 'So')]
assert only('so-opener', '# So we went') == [(1, 'So')]
assert only('so-opener', 'We sat.\n- So we went.') == [(2, 'So')]
assert only('there-is', 'Text here\nthere is more.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "structure rules start a sentence right after a heading line or front matter" {
  run py "
assert only('so-opener', '## Heading\nSo we left.') == [(2, 'So')]
assert only('so-opener', '---\na: b\n---\nSo we left.') == [(4, 'So')]
t = '# T\nWe ran. We sat. We sang.'
assert only('repeated-opener', t) == [(2, 'We')]
t = '- We ran.\n- We sat.\n- We sang.'
assert only('repeated-opener', t) == [(3, 'We')]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
