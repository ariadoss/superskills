#!/usr/bin/env bats
# Tests for the general writing-quality flag rules: stock openers, scaffolding,
# brochure vocabulary, filler, source narration, and the stock constructions
# (callback tag, stiff afterthought, and-chain, corrective tag, punchline tags,
# semicolons, parentheticals, emoji and hashtags, headlines). Each rule has a
# positive and a negative case.

load helpers/copyedit-flags

@test "stock-opener: flags throat-clearing openers, not ordinary uses" {
  run py "
assert only('stock-opener', 'Truth be told, it works.') == [(1, 'Truth be told')]
assert only('stock-opener', 'Great question! Here is why.') == [(1, 'Great question')]
assert only('stock-opener', 'Picture this: a quiet street.') == [(1, 'Picture this')]
assert only('stock-opener', 'Here\u2019s the thing about rain.') == [(1, 'Here\u2019s the thing')]
assert only('stock-opener', 'She told the whole story.') == []
assert only('stock-opener', '\"Truth be told,\" she said.') == []
assert only('imagine-opener', 'Imagine a city on a hill.') == [(1, 'Imagine')]
assert only('imagine-opener', 'I cannot imagine a city on a hill.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "scaffolding: flags summary and list scaffolding, not the word inside other words" {
  run py "
assert only('scaffolding', 'In conclusion, we won.') == [(1, 'In conclusion')]
assert only('scaffolding', 'Firstly, mix it. Lastly, bake it.') == [(1, 'Firstly'), (1, 'Lastly')]
assert only('scaffolding', 'Let\'s dive in.') == [(1, 'Let\'s dive in')]
assert only('scaffolding', 'She dove in headfirst.') == []
assert only('scaffolding', 'The first step is the last one.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "brochure: flags stiff and brochure vocabulary, not plain words" {
  run py "
assert only('brochure', 'Furthermore, it is cutting-edge.') == [(1, 'Furthermore'), (1, 'cutting-edge')]
assert only('brochure', 'A plethora of options helps teams navigate the complexities.') == [(1, 'plethora'), (1, 'navigate the complexities')]
assert only('brochure', 'In today\'s fast-paced world, we empower you.') == [(1, 'In today\'s fast-paced'), (1, 'empower')]
assert only('brochure', 'It helps teams use fewer tools.') == []
assert only('brochure', 'They empowered nobody.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "filler: flags worth-noting, the-fact-that, filler transitions and hedge stacks" {
  run py "
assert only('filler', 'It\'s worth noting that rain fell.') == [(1, 'It\'s worth noting that')]
assert only('filler', 'Nobody cared about the fact that it rained.') == [(1, 'the fact that')]
assert only('filler', 'Now let\'s talk about money. Moving on to rent.') == [(1, 'Now let\'s talk about'), (1, 'Moving on to')]
assert only('filler', 'It may potentially be possible.') == [(1, 'It may potentially')]
assert only('filler', 'The rain fell.') == []
assert only('filler', 'She moved on to the next town.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "source-narration and verdict-tag" {
  run py "
assert only('source-narration', 'The article says the show returns.') == [(1, 'The article says')]
assert only('source-narration', 'Deadline reports the show returns.') == []
assert only('verdict-tag', 'HBO cut it. I think that is the right call.') == [(1, 'I think that is the right call')]
assert only('verdict-tag', 'I think that is a long road.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "callback-tag: flags a sentence ending ', like Name.', not a lowercase simile" {
  run py "
assert only('callback-tag', 'Hold your judgment until then, like Farley.') == [(1, ', like Farley.')]
assert only('callback-tag', 'He hummed, like a kettle.') == []
assert only('callback-tag', 'Like Farley, he waited.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "stiff-afterthought: ', from Name.', the-noun-itself and uncontracted openers" {
  run py "
assert only('stiff-afterthought', 'Here is the trailer itself, from HBO Max.') == [(1, 'Here is'), (1, 'the trailer itself'), (1, ', from HBO Max.')]
assert only('stiff-afterthought', 'Here\'s the trailer from HBO Max.') == []
assert only('stiff-afterthought', 'The letter came from Paris.') == []
assert only('stiff-afterthought', 'That is a fine hat. It is raining.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "and-chain: two ', and' in one sentence, but one ', and' or a serial list is fine" {
  run py "
assert only('and-chain', 'He left, and she stayed, and nobody spoke.') == [(1, ', and')]
assert only('and-chain', 'He left, and she stayed.') == []
assert only('and-chain', 'We bought milk, eggs, and bread.') == []
assert only('and-chain', 'He left, and she stayed. It rained, and nobody spoke.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "corrective-tag: ', not Y.' and it's-not-X-it's-Y, but not a plain contrast mid-sentence" {
  run py "
assert only('corrective-tag', 'They are reactions from the premiere, not reviews.') == [(1, ', not reviews.')]
assert only('corrective-tag', 'It\'s not a drama, it\'s a comedy.') == [(1, 'It\'s not a drama, it\'s')]
assert only('corrective-tag', 'Not the cheap kind, the good kind.') == []
assert only('corrective-tag', 'He is not here today.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "punchline-tag: mirrored closer and reassurance tag" {
  run py "
assert len(only('punchline-tag', 'The girl who wanted to be Hermione grew up to play Ron.')) == 1
assert only('punchline-tag', 'The girl who wanted a pony got one.') == []
assert only('punchline-tag', 'Magic Awakened Shuts Down in March, Hogwarts Legacy Is Fine.') == [(1, ', Hogwarts Legacy Is Fine.')]
assert only('punchline-tag', 'The game is fine.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "semicolon flags a plain two-clause semicolon, not a list of lists" {
  run py "
assert only('semicolon', 'He ran fast enough to win; she could not.') == [(1, ';')]
assert only('semicolon', 'We saw Paris, France; Rome, Italy; and Oslo.') == []
assert only('semicolon', 'Yes; no.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "parentheticals flags the third aside in a paragraph, not two" {
  run py "
assert only('parentheticals', 'One (a small aside here) and two (another small aside) and three (a third small aside).') == [(1, '(a third small aside)')]
assert only('parentheticals', 'One (a small aside here) and two (another small aside).') == []
assert only('parentheticals', 'One (a), two (b), three (c).') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "emoji-hashtag flags emoji and hashtags, not hex colors, headings or numbers" {
  run py "
assert only('emoji-hashtag', 'So good \U0001F600 #blessed') == [(1, '\U0001F600'), (1, '#blessed')]
assert only('emoji-hashtag', 'The color is #ff8800 and the hit was #1.') == []
assert only('emoji-hashtag', '## A Heading') == []
assert only('emoji-hashtag', 'A plain sentence.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "headline: first-level headings only, one clause and no hype label" {
  run py "
assert only('headline', '# Reactions Are In, and One Man Blinked') == [(1, ', and')]
assert only('headline', '# Why Snape Matters') == [(1, 'Why Snape Matters')]
assert only('headline', '# The Truth About Wands') == [(1, 'The Truth About')]
assert only('headline', '# For \$30, the Smithsonian Will Teach You Why Sirius Is a Star') == []
assert only('headline', '# Premiere Critics Are Sold on the New Harry Potter') == []
assert only('headline', '## Section, and More') == []
assert only('headline', 'A paragraph, and more.') == []
"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
