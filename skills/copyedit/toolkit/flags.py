"""Flag-only detectors: they find text a person or the model should look at and
never edit it.

    flags = find_flags(text)        # [Flag(rule_id, line, text, note), ...]
    print(render(flags))            # the markdown table copyedit.py --flags prints

Detection runs on MASKED text (front matter, code, links, paired double quotes
and anything else ``masking.mask`` protects), plus the text of markdown links,
so protected text is never flagged and a flag's ``text`` is always a span of
the original with no placeholder in it. ``line`` is the ORIGINAL 1-based line
of the first character of the span.

``FLAG_RULES`` is the ordered registry ``[(rule_id, fn), ...]``. Each
``fn(masked, state)`` returns a list of ``Hit(start, end, note)`` offsets into
``masked``. ``find_flags`` drops any hit that touches a placeholder, maps the
rest to original lines and text, and sorts by (line, rule order, start).

passive: a be-verb, then any adverbs (``-ly`` words, also, not, never, always,
often, still, just) or ``being``, then a past participle: a regular ``-ed`` word
or a word in ``data/irregular_participles.json``. Words in
``data/participle_adjectives.json`` (tired, married, excited, lost, fed, ...)
are adjectives after a be-verb and never flag, and neither does ``used to``.
The detector is deliberately conservative: flags are advice, a false positive
wastes a person's attention, and a missed passive costs nothing. So each
ambiguous participle (``stuck``, ``bound``, ``hurt``) went on the adjective
list, ``-ed`` words must be four or more letters and not end in ``eed`` (need,
feed) or in consonant + ``red`` (hundred, hatred), and only be-verb plus
participle is matched (no ``get``-passives, no passives with a long gap).
Irregular entries such as set, left, cut, read, hit and shed can still flag
adjectival uses ("the door was left open"); the cost is accepted for a
flag-only rule.
"""
import re
import sys
from dataclasses import dataclass
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import ledger  # noqa: E402
import masking  # noqa: E402
from rules import load_data  # noqa: E402


@dataclass(frozen=True)
class Flag:
    rule_id: str
    line: int
    text: str
    note: str


@dataclass(frozen=True)
class Hit:
    """A detector result in masked-text offsets."""
    start: int
    end: int
    note: str


# Link text: "[text" whose "](url)" is masked, or "[text][ref]".
_LINK_TEXT = re.compile(r"\[[^\[\]]*(?=\ue010\d+\ue011)|\[[^\[\]]*\](?=\[)")
_EDGE_BEFORE = r"(?<![\w'’-])"
_EDGE_AFTER = r"(?![\w'’-])"
_GAP = r"(?:[ \t]+|[ \t]*\n[ \t]*)"   # spaces, or one line break (not a blank line)

_BE = r"(?:is|are|was|were|be|been|being|am)"
_ADVERB = r"(?:\w+ly|also|not|never|always|often|still|just|being)"
_IRREGULAR = frozenset(load_data("irregular_participles.json"))
_ADJECTIVES = frozenset(load_data("participle_adjectives.json"))
_PASSIVE = re.compile(
    _EDGE_BEFORE + _BE + _EDGE_AFTER + rf"(?:{_GAP}{_ADVERB}{_EDGE_AFTER})*{_GAP}"
    r"(?P<word>[^\W\d_]+)" + _EDGE_AFTER, re.IGNORECASE)
_RED_NOUN = re.compile(r"[^aeiour]red\Z")   # hundred, hatred, shred: not verb forms
_USED_TO = re.compile(r"[ \t]+to\b")
_PASSIVE_NOTE = "passive voice: consider naming who or what acts"


def _is_participle(word):
    w = word.lower()
    if w in _ADJECTIVES:
        return False
    if w in _IRREGULAR:
        return True
    return (w.endswith("ed") and len(w) >= 4 and not w.endswith("eed")
            and not _RED_NOUN.search(w))


def passive(masked, state):
    hits = []
    for m in _PASSIVE.finditer(masked):
        word = m.group("word")
        if not _is_participle(word):
            continue
        if word.lower() == "used" and _USED_TO.match(masked, m.end()):
            continue
        hits.append(Hit(m.start(), m.end(), _PASSIVE_NOTE))
    return hits


FLAG_RULES = [("passive", passive)]


def find_flags(text):
    """Every flag in ``text``, sorted by (original line, rule order, position)."""
    masked, state = masking.mask(text)
    spans = masking.token_spans(masked)
    spans += [m.span() for m in _LINK_TEXT.finditer(masked)]   # links are never flagged
    lines = masking.LineMap(masked, state)
    found = []
    for order, (rule_id, fn) in enumerate(FLAG_RULES):
        for hit in fn(masked, state):
            if any(a < hit.end and hit.start < b for a, b in spans):
                continue                     # never flag across or inside a masked span
            found.append((lines.line_at(hit.start), order, hit.start,
                          Flag(rule_id, lines.line_at(hit.start),
                               masking.expand(masked[hit.start:hit.end], state), hit.note)))
    return [f for *_, f in sorted(found, key=lambda t: t[:3])]


_COLUMNS = [("rule", "l"), ("line", "r"), ("text", "l"), ("note", "l")]


def render(found):
    """The flags as a markdown table, one line per flag, header first."""
    return ledger.table(_COLUMNS, [[f.rule_id, str(f.line), ledger.cell(f.text),
                                    ledger.cell(f.note)] for f in found])
