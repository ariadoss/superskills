#!/usr/bin/env bats
# Tests for skills/copyedit/toolkit/report.py and copyedit.py --report.

load helpers/copyedit-flags

# fixture <path>: front matter and a code block first, so every line number in
# the report has to be an ORIGINAL line. Prose is lines 9 to 11.
fixture() {
  printf -- '---\ntitle: Test\n---\n\n```py\nx = 1. y. z.\n```\n\nCats sleep.\nDogs bark loudly today.\nThe cup was broken.\n' > "$1"
}

# words <n>: n copies of "word" separated by spaces, no trailing space.
words() { printf 'word %.0s' $(seq 1 "$1") | sed 's/ $//'; }

@test "metrics on a small fixture are exact and measured over masked prose" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/doc.md"
  run python3 -B "$CLI" --report "$d/doc.md"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(printf '%s\n' "$output" | sed -n 1,2p)" = "$(printf '| metric | value | threshold | note |\n| --- | ---: | ---: | --- |')" ]
  printf '%s\n' "$output" | grep -qxF '| sentences | 3 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| words | 10 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| average sentence length | 3.3 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| longest sentence (words) | 4 | 40 | line 10 |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| passive share (percent) | 33.3 | 30 | 1 of 3 sentences; above the threshold |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| sentences over the limit | 0 | 40 |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| sentences in same-length runs | 0 | 5 |  |' || { echo "$output"; return 1; }
}

@test "empty lists print none under their headings" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/doc.md"
  run python3 -B "$CLI" --report "$d/doc.md"
  tail="$(printf '%s\n' "$output" | sed -n '/^Sentences over the limit/,$p')"
  [ "$tail" = "$(printf 'Sentences over the limit\n\nnone\n\nSame-length runs\n\nnone')" ] || { echo "$tail"; return 1; }
}

@test "a sentence over the limit is listed with its original line and first eight words" {
  d="$BATS_TEST_TMPDIR"
  { printf -- '---\ntitle: T\n---\n\n```\ncode. more.\n```\n\n'; words 41; printf '.\n'; } > "$d/long.md"
  run python3 -B "$CLI" --report "$d/long.md"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qxF -- '- line 9: word word word word word word word word...' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| longest sentence (words) | 41 | 40 | line 9; over the limit |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| sentences over the limit | 1 | 40 |  |' || { echo "$output"; return 1; }
}

@test "a sentence of exactly the limit is not listed" {
  d="$BATS_TEST_TMPDIR"
  { words 40; printf '.\n'; } > "$d/edge.md"
  run python3 -B "$CLI" --report "$d/edge.md"
  printf '%s\n' "$output" | grep -qxF '| sentences over the limit | 0 | 40 |  |' || { echo "$output"; return 1; }
}

@test "five sentences within two words of each other form a run listed with its start line" {
  d="$BATS_TEST_TMPDIR"
  printf -- '---\na: b\n---\n\nIntro here today.\n\nOne two three. One two three four. One two three. One two three four five. One two three four.\n' > "$d/run.md"
  run python3 -B "$CLI" --report "$d/run.md"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qxF -- '- line 7: One two three...' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| sentences in same-length runs | 5 | 5 |  |' || { echo "$output"; return 1; }
}

@test "four similar sentences, a spread over two, or a paragraph break are not a run" {
  d="$BATS_TEST_TMPDIR"
  printf 'One two three. One two three four. One two three. One two three four.\n' > "$d/four.md"
  printf 'One two three. One two three four. One two three. One two three four five six. One two three.\n' > "$d/spread.md"
  printf 'One two three. One two three four. One two three.\n\nOne two three four. One two three.\n' > "$d/split.md"
  for f in four spread split; do
    run python3 -B "$CLI" --report "$d/$f.md"
    printf '%s\n' "$output" | grep -qxF '| sentences in same-length runs | 0 | 5 |  |' || { echo "$f: $output"; return 1; }
  done
}

@test "dialogue in paired quotes is excluded from the counts" {
  d="$BATS_TEST_TMPDIR"
  printf 'Cats sleep. "Go away, you old fool, and take the cat." Dogs bark.\n' > "$d/q.md"
  run python3 -B "$CLI" --report "$d/q.md"
  printf '%s\n' "$output" | grep -qxF '| sentences | 2 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| words | 4 | - |  |' || { echo "$output"; return 1; }
}

@test "empty text prints zeros and n/a with no division by zero" {
  d="$BATS_TEST_TMPDIR"; : > "$d/empty.md"
  run python3 -B "$CLI" --report "$d/empty.md"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| sentences | 0 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| average sentence length | 0 | - | n/a |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| longest sentence (words) | 0 | 40 | n/a |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| passive share (percent) | 0 | 30 | n/a |' || { echo "$output"; return 1; }
}

@test "CRLF input gives the same report as LF" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/lf.md"
  sed 's/$/\r/' "$d/lf.md" > "$d/crlf.md"
  run python3 -B "$CLI" --report "$d/lf.md"; lf="$output"
  run python3 -B "$CLI" --report "$d/crlf.md"
  [ "$status" -eq 0 ]
  [ "$output" = "$lf" ] || { echo "$output"; return 1; }
}

@test "the report is deterministic" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/doc.md"
  run python3 -B "$CLI" --report "$d/doc.md"; first="$output"
  run python3 -B "$CLI" --report "$d/doc.md"
  [ "$output" = "$first" ]
}

@test "--report with --stdout, --ledger-only or --flags exits 2" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/doc.md"
  for other in --stdout --ledger-only --flags; do
    run python3 -B "$CLI" --report "$other" "$d/doc.md"
    [ "$status" -eq 2 ] || { echo "$other: $status"; return 1; }
  done
}

@test "--report writes no files and leaves the source byte-identical" {
  d="$BATS_TEST_TMPDIR"; fixture "$d/doc.md"; cp "$d/doc.md" "$d/doc.orig"
  run python3 -B "$CLI" --report "$d/doc.md"
  [ "$status" -eq 0 ]
  cmp "$d/doc.md" "$d/doc.orig"
  [ "$(ls "$d" | sort | paste -sd' ' -)" = "doc.md doc.orig" ] || { ls "$d"; return 1; }
}

@test "thresholds.json holds exactly the three numeric thresholds, each with a reason" {
  run python3 -B -I -c "
import json
t = json.load(open('$TK/data/thresholds.json'))
assert sorted(t) == ['long_sentence_words', 'passive_share_percent', 'same_length_run'], sorted(t)
for key, entry in t.items():
    assert sorted(entry) == ['reason', 'value'], (key, sorted(entry))
    assert isinstance(entry['value'], int) and not isinstance(entry['value'], bool) and entry['value'] > 0, key
    assert isinstance(entry['reason'], str) and len(entry['reason'].split()) >= 5, key
assert [t[k]['value'] for k in sorted(t)] == [40, 30, 5]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "the sentence splitter is shared with the structure rules" {
  run py "
masked, state = masking.mask('Cats sleep. Dogs bark.\n')
spans = flags.sentence_spans(masked)
assert [[masked[a:b].strip() for a, b in p] for p in spans] == [['Cats sleep.', 'Dogs bark.']], spans
assert [[o[2] for o in p if o] for p in flags._openers(masked)] == [['Cats', 'Dogs']]
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "link text is excluded: inline and reference links count like the same text without them" {
  d="$BATS_TEST_TMPDIR"
  printf 'Intro.\n\nCats sleep. See [the docs here](http://x.test/a) now. Dogs bark.\n\n[text][ref] Birds sing.\n\n[ref]: http://x.test/b\n' > "$d/link.md"
  printf 'Intro.\n\nCats sleep. See now. Dogs bark.\n\nBirds sing.\n' > "$d/nolink.md"
  run python3 -B "$CLI" --report "$d/link.md"; with="$output"
  [ "$status" -eq 0 ]
  printf '%s\n' "$with" | grep -qxF '| sentences | 5 | - |  |' || { echo "$with"; return 1; }
  printf '%s\n' "$with" | grep -qxF '| words | 9 | - |  |' || { echo "$with"; return 1; }
  run python3 -B "$CLI" --report "$d/nolink.md"
  [ "$with" = "$output" ] || { echo "$with"; echo "$output"; return 1; }
}

@test "line numbers stay original when a link precedes a long sentence" {
  d="$BATS_TEST_TMPDIR"
  { printf 'See [the docs here](http://x.test/a).\n\n'; words 41; printf '.\n'; } > "$d/l.md"
  run python3 -B "$CLI" --report "$d/l.md"
  printf '%s\n' "$output" | grep -qxF '| longest sentence (words) | 41 | 40 | line 3; over the limit |' || { echo "$output"; return 1; }
}

@test "dialogue sharing a sentence with prose leaves only the prose words" {
  d="$BATS_TEST_TMPDIR"
  printf 'She said "go away now" and left.\n' > "$d/s.md"
  run python3 -B "$CLI" --report "$d/s.md"
  printf '%s\n' "$output" | grep -qxF '| sentences | 1 | - |  |' || { echo "$output"; return 1; }
  printf '%s\n' "$output" | grep -qxF '| words | 4 | - |  |' || { echo "$output"; return 1; }
}
