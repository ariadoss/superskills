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

Registry order (the tie-break for flags on one line, and stable): passive,
weasel, wordy, cliche, turkey-city (phrase lists in ``data/*.json``, scanned by
``phrases.py``), there-is, so-opener, repeated-opener, lexical-illusion
(structure rules, below). Phrase lists and notes are this skill's own wording.
turkey-city alone also reads paired-quote dialogue (``OPEN_QUOTE_RULES``): flags
never edit, and those failures live in speech. Code, front matter and links stay
masked for every rule.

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
import phrases  # noqa: E402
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


# Link text: "[text" whose "](url)" is masked, or all of "[text][ref]".
_LINK_TEXT = re.compile(r"\[[^\[\]]*(?=\ue010\d+\ue011)|\[[^\[\]]*\]\[[^\[\]]*\]")
_EDGE_BEFORE, _EDGE_AFTER, _GAP = phrases.EDGE_BEFORE, phrases.EDGE_AFTER, phrases.GAP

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


def phrase_rule(data_name):
    """A ``(rule_id, fn)`` registry entry for one phrase list under ``data/``."""
    spec = load_data(data_name)
    scan = phrases.scanner(spec)
    return spec["rule_id"], lambda masked, state: [Hit(*h) for h in scan(masked)]


# Sentence openers. A sentence is the text after the previous .!? (or the start
# of its paragraph); a paragraph runs to the next blank line. Abbreviations such
# as "Dr." can split a sentence early; the rules built on this are advice only.
_PARAGRAPH = re.compile(r"(?:[^\n]|\n(?![ \t]*\n))+")
_SENTENCE_END = re.compile(r"[.!?…]+[)\]]*\s+")
_OPENER = re.compile(r"[*_(\[]*(?P<word>[^\W\d_]+(?:['’-][^\W\d_]+)*)")


_MARKER = re.compile(r"[ \t]*(?:(?:#{1,6}|[-*+]|\d{1,9}[.)])[ \t]+|>[ \t]*)+")
_HEADING = re.compile(r"[ \t]*#{1,6}[ \t]")
_FRONT_MATTER_LINE = re.compile(r"\ue020[\U000F0000-\U000F000F]+\ue021[ \t]*\Z")


def _line_starts(masked, para):
    """Offsets where a sentence starts because a line does: the paragraph's first
    line, a marker line (heading, bullet, quote, number), and the line after a
    heading or front matter."""
    starts, previous, pos = [], None, para.start()
    for line in para.group().split("\n"):
        if previous is None or _MARKER.match(line) or _HEADING.match(previous) \
                or _FRONT_MATTER_LINE.match(previous.strip()):
            starts.append(pos)
        previous, pos = line, pos + len(line) + 1
    return starts


def _sentence_starts(masked):
    """Per paragraph, ``(paragraph_end, sorted sentence start offsets)``. Leading
    whitespace and markdown markers are skipped."""
    paragraphs = []
    for para in _PARAGRAPH.finditer(masked):
        starts = _line_starts(masked, para)
        starts += [para.start() + m.end() for m in _SENTENCE_END.finditer(para.group())]
        paragraphs.append((para.end(), sorted({_skip_marker(masked, pos, para.end()) for pos in starts})))
    return paragraphs


def sentence_spans(masked):
    """Per paragraph, the ``(start, end)`` of each sentence (the span may hold
    placeholders). The report measures these; the structure rules read their
    openers."""
    return [[(a, b) for a, b in zip(starts, starts[1:] + [end]) if a < b]
            for end, starts in _sentence_starts(masked)]


def _openers(masked):
    """Per paragraph, one ``(start, end, word)`` per sentence, or None when the
    sentence opens with something that is not a word (a masked span, a symbol)."""
    paragraphs = []
    for end, starts in _sentence_starts(masked):
        found = []
        for pos in starts:
            m = _OPENER.match(masked, pos, end)
            found.append((m.start("word"), m.end("word"), m.group("word")) if m else None)
        paragraphs.append(found)
    return paragraphs


def _skip_marker(masked, pos, end):
    m = _MARKER.match(masked, pos, end)
    if m:
        return m.end()
    gap = len(masked[pos:end]) - len(masked[pos:end].lstrip())
    return pos + gap


_THERE_IS = re.compile(r"there" + _GAP + r"(?:is|are|was|were)" + _EDGE_AFTER, re.IGNORECASE)


def there_is(masked, state):
    hits = []
    for paragraph in _openers(masked):
        for opener in paragraph:
            if opener and (m := _THERE_IS.match(masked, opener[0])):
                hits.append(Hit(m.start(), m.end(),
                                "expletive opener: name the real subject"))
    return hits


_SO_DEGREE = re.compile(r"so" + _GAP + r"(?:many|much|far|long)" + _EDGE_AFTER, re.IGNORECASE)


def so_opener(masked, state):
    return [Hit(o[0], o[1], 'opens with "So": check that it adds anything')
            for paragraph in _openers(masked) for o in paragraph
            if o and o[2].lower() == "so" and not _SO_DEGREE.match(masked, o[0])]


_RUN = 3


def repeated_opener(masked, state):
    hits = []
    for paragraph in _openers(masked):
        previous, run = None, 0
        for opener in paragraph:
            word = opener[2].lower() if opener else None
            run = run + 1 if word is not None and word == previous else 1
            previous = word
            if word is not None and run == _RUN:
                hits.append(Hit(opener[0], opener[1],
                                "third sentence in a row with the same opening word: vary it"))
    return hits


_LEXICAL = re.compile(_EDGE_BEFORE + r"([^\W\d_]+)[ \t]*\n[ \t]*\1" + _EDGE_AFTER, re.IGNORECASE)


def lexical_illusion(masked, state):
    return [Hit(m.start(), m.end(), "same word ends one line and starts the next: check for an accidental repeat")
            for m in _LEXICAL.finditer(masked)]


# Registry order is the tie-break for flags on the same line; ids are stable.
FLAG_RULES = [
    ("passive", passive),
    phrase_rule("weasel.json"),
    phrase_rule("wordy.json"),
    phrase_rule("cliche.json"),
    phrase_rule("turkey-city.json"),
    ("there-is", there_is),
    ("so-opener", so_opener),
    ("repeated-opener", repeated_opener),
    ("lexical-illusion", lexical_illusion),
]


# Flags never edit, so a rule listed here reads dialogue (paired double quotes)
# as well; every other rule keeps quoted spans masked. Code, front matter and
# links stay masked for all of them.
OPEN_QUOTE_RULES = frozenset({"turkey-city"})


class _View:
    """One masked view of the text: the masked string, the spans no flag may touch
    and a line map. ``find_flags`` builds the default view and, only when an
    open-quote rule exists, the one with quotes revealed."""

    def __init__(self, masked, state):
        self.masked = masked
        self.spans = masking.token_spans(masked)
        self.spans += [m.span() for m in _LINK_TEXT.finditer(masked)]   # links are never flagged
        self.lines = masking.LineMap(masked, state)

    def prose(self, start, end):
        """``masked[start:end]`` with every protected span (placeholders and link
        text) blanked to a space: the text the flag rules may see."""
        out = list(self.masked[start:end])
        for a, b in self.spans:
            for i in range(max(a, start), min(b, end)):
                out[i - start] = " "
        return "".join(out)


def prepare(text):
    """``(state, view)``: the default masked view of ``text``, for callers (the
    report) that measure the same masked prose the flag rules read."""
    masked, state = masking.mask(text)
    return state, _View(masked, state)


def surviving_hits(fn, state, view):
    """``fn``'s hits on ``view`` minus any that touch a masked span or link text."""
    return [h for h in fn(view.masked, state)
            if not any(a < h.end and h.start < b for a, b in view.spans)]


def find_flags(text):
    """Every flag in ``text``, sorted by (original line, rule order, position)."""
    state, default = prepare(text)
    views = {False: default,
             True: _View(masking.reveal_quotes(default.masked, state), state)}
    found = []
    for order, (rule_id, fn) in enumerate(FLAG_RULES):
        view = views[rule_id in OPEN_QUOTE_RULES]
        for hit in surviving_hits(fn, state, view):
            line = view.lines.line_at(hit.start)
            found.append((line, order, hit.start,
                          Flag(rule_id, line,
                               masking.expand(view.masked[hit.start:hit.end], state), hit.note)))
    return [f for *_, f in sorted(found, key=lambda t: t[:3])]


_COLUMNS = [("rule", "l"), ("line", "r"), ("text", "l"), ("note", "l")]


def render(found):
    """The flags as a markdown table, one line per flag, header first."""
    return ledger.table(_COLUMNS, [[f.rule_id, str(f.line), ledger.cell(f.text),
                                    ledger.cell(f.note)] for f in found])
