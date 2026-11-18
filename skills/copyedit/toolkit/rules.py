"""The auto-fix rules. Each is ``rule(masked, state) -> (masked_out, rows)``.

Every rule edits MASKED text through ``engine.apply_rule`` with a narrow pattern,
so protected spans (code, links, quotes, front matter) are never touched, and
every change is recorded as a ledger row with its original line number.

``RULES`` is the ordered registry the pipeline runs: ``[(rule_id, fn), ...]``.
"""
import json
import re
from pathlib import Path

from engine import apply_rule

# A word edge that also rejects apostrophes and hyphens, so "so-so so-so" and
# "rock'n roll" are never read as repeats.
_BEFORE = r"(?<![\w'’-])"
_AFTER = r"(?![\w'’-])"

_DOUBLED = re.compile(
    _BEFORE + r"([^\W\d_]{2,})(?: \1)+" + _AFTER, re.IGNORECASE
)
# Legitimate repeats in English prose.
_DOUBLED_OK = frozenset({"had", "that"})


def doubled_word(masked, state):
    """``the the`` -> ``the``: one space, a word of 2+ letters, first casing kept."""
    def repl(m):
        word = m.group(1)
        return None if word.lower() in _DOUBLED_OK else word
    return apply_rule(masked, state, "doubled-word", _DOUBLED, repl)


def _load(name):
    return json.loads((Path(__file__).parent / "data" / name).read_text(encoding="utf-8"))


_AN_WORDS = _load("a_an_words.json")
# Next word (lowercased) -> the article it takes. Only listed words are fixed;
# acronyms and unknown words stay flag-only.
_ARTICLE_FOR = {**{w: "a" for w in _AN_WORDS["a"]}, **{w: "an" for w in _AN_WORDS["an"]}}

_A_AN = re.compile(_BEFORE + r"(an?|An?) ([A-Za-z]+)(?![A-Za-z])")


def a_an(masked, state):
    """``a apple`` -> ``an apple`` and ``an user`` -> ``a user`` for listed words."""
    def repl(m):
        article, word = m.group(1), m.group(2)
        want = _ARTICLE_FOR.get(word.lower())
        if want is None or want == article.lower():
            return None
        if article[0] == "A":
            want = want.capitalize()
        return f"{want} {word}"
    return apply_rule(masked, state, "a-an", _A_AN, repl)


RULES = [
    ("doubled-word", doubled_word),
    ("a-an", a_an),
]
