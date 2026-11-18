"""The auto-fix rules. Each is ``rule(masked, state) -> (masked_out, rows)``.

Every rule edits MASKED text through ``engine.apply_rule`` with a narrow pattern,
so protected spans (code, links, quotes, front matter) are never touched, and
every change is recorded as a ledger row with its original line number.

``RULES`` is the ordered registry the pipeline runs: ``[(rule_id, fn), ...]``.
"""
import re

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


RULES = [
    ("doubled-word", doubled_word),
]
