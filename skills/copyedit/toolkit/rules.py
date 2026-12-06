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
# "rock'n roll" are never read as repeats. One definition, shared with the flags.
from phrases import EDGE_AFTER as _AFTER, EDGE_BEFORE as _BEFORE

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


def _line_of(m):
    """The text of the (masked) line holding the match start, and the start offset in it."""
    s = m.string
    start = s.rfind("\n", 0, m.start()) + 1
    end = s.find("\n", m.start())
    return s[start:end if end >= 0 else len(s)], m.start() - start


def _in_table(line):
    # Table rows align with runs of spaces; leave any line with a pipe alone.
    return "|" in line


def load_data(name):
    return json.loads((Path(__file__).parent / "data" / name).read_text(encoding="utf-8"))


_AN_WORDS = load_data("a_an_words.json")
# Next word (lowercased) -> the article it takes. Only listed words are fixed;
# acronyms and unknown words stay flag-only.
_ARTICLE_FOR = {**{w: "a" for w in _AN_WORDS["a"]}, **{w: "an" for w in _AN_WORDS["an"]}}

_SENTENCE_START = re.compile(r"(?:^|\n|[.!?] +)\Z")
_A_AN = re.compile(_BEFORE + r"(an?|An?) ([A-Za-z]+)(?![A-Za-z])")


def a_an(masked, state):
    """``a apple`` -> ``an apple`` and ``an user`` -> ``a user`` for listed words."""
    def repl(m):
        article, word = m.group(1), m.group(2)
        want = _ARTICLE_FOR.get(word.lower())
        if want is None or want == article.lower():
            return None
        if article[0] == "A":
            # A capital article mid-sentence is usually a label ("Exhibit A item").
            if not _SENTENCE_START.search(m.string[: m.start()]):
                return None
            want = want.capitalize()
        return f"{want} {word}"
    return apply_rule(masked, state, "a-an", _A_AN, repl)


# Spaces directly before , . ; : ! ? when a letter, digit or closing quote/paren/bracket
# comes before and whitespace, the end, or a closing quote/paren follows. " ..." never
# matches: the mark must not be followed by more punctuation. A placeholder before the
# spaces is not in the lookbehind set, so a masked span is never glued to a mark.
_SPACE_PUNCT = re.compile(
    r"(?<=[^\W_]|[\"'”’)\]}])( +)([,.;:!?])(?=\s|$|[\"'”’)\]}])"
)
_LIST_NUMBER = re.compile(r"\s*\d+")
_EXTRA_SPACES = re.compile(r"(?<=\S)( {2,})(?=\S)")
# Text before a run of spaces that is block syntax, not prose: "-   item", "1.  item".
_LIST_MARKER = re.compile(r"\s*(?:[-*+>]|\d+[.)])+")


def _punct_repl(m):
    line, at = _line_of(m)
    if _in_table(line):
        return None
    before = line[:at]
    # "1 . item" is a list number, "3 : 1" a ratio, ":)" / ";)" an emoticon.
    if _LIST_NUMBER.fullmatch(before):
        return None
    mark = m.group(2)
    if mark == ":" and before[-1:].isdigit():
        return None
    after = line[at + len(m.group()):]
    if mark in ":;" and after[:1] in (")", "]"):
        return None
    if mark == "." and after.lstrip(" ")[:1] == ".":  # spaced ellipsis ". . ."
        return None
    return mark


def _spaces_repl(m):
    line, at = _line_of(m)
    if _in_table(line) or _LIST_MARKER.fullmatch(line[:at]):
        return None
    return " "


def space_before_punct(masked, state):
    """Drop spaces before , . ; : ! ? and collapse runs of spaces inside a line."""
    masked, rows = apply_rule(masked, state, "space-before-punct", _SPACE_PUNCT, _punct_repl)
    masked, more = apply_rule(masked, state, "space-before-punct", _EXTRA_SPACES, _spaces_repl)
    return masked, rows + more


_NEVER_VALID = load_data("never_valid.json")
# Longest phrase first, so a phrase never loses to one of its own prefixes. "of
# course" after a modal is a valid reading ("should of course go"), so it is skipped.
_NEVER_VALID_RE = re.compile(
    _BEFORE
    + "("
    + "|".join(re.escape(k).replace(r"\ ", " ") for k in sorted(_NEVER_VALID, key=len, reverse=True))
    + ")"
    + _AFTER
    + r"(?! course\b)",
    re.IGNORECASE,
)


# "might" and "must" are also nouns ("the might of Rome", "a must of any trip"); after
# one of these cue words they are left alone.
_NOUN_MODALS = frozenset({"might of", "must of"})
_NOUN_CUE = re.compile(
    _BEFORE + r"(?:the|a|an|his|her|their|its|our|my|your|with|all|great|sheer|full|whole) +\Z",
    re.IGNORECASE,
)


def _match_case(found, fixed):
    if found.isupper():
        return fixed.upper()
    if found[0].isupper():
        return fixed[0].upper() + fixed[1:]
    return fixed


def never_valid(masked, state):
    """``could of`` -> ``could have``, ``alot`` -> ``a lot``: forms that are never right."""
    def repl(m):
        found = m.group(1).lower()
        if found in _NOUN_MODALS and _NOUN_CUE.search(m.string[: m.start()]):
            return None
        return _match_case(m.group(1), _NEVER_VALID[found])
    return apply_rule(masked, state, "never-valid", _NEVER_VALID_RE, repl)


RULES = [
    ("doubled-word", doubled_word),
    ("a-an", a_an),
    ("space-before-punct", space_before_punct),
    ("never-valid", never_valid),
]
