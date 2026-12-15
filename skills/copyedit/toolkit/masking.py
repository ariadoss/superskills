"""Mask the text a copyedit fixer must never touch, and put it back byte for byte.

``mask(text) -> (masked, state)`` swaps every protected span for an inert
placeholder; ``unmask(masked, state)`` restores them. ``unmask(*mask(t)) == t``
for every string. Layers, in order:

1. Front matter: a YAML ``---`` or TOML ``+++`` block at the very start of the
   file, after an optional UTF-8 byte order mark.
2. Code blocks: fences and indented code (humanize's ``code_lines``). humanize's
   ``mask_literals`` leaves code-block lines in place, so each run of them is held
   here, before the next layer, so a quote inside code is never paired.
3. humanize's ``mask_literals``: inline code, HTML comments, links, autolinks,
   bare URLs, e-mail addresses, reference definitions.
4. Paired double-quoted spans, straight ``"..."`` and curly ``“...”``, inside ONE
   paragraph (a blank line ends it).

Quote rules, deliberately conservative (masking too little only means fewer fixes):

* Single quotes are never masked, so apostrophes ("don't", "it's") cannot confuse
  pairing.
* A quote that spans paragraphs masks nothing.
* A paragraph with an odd number of straight ``"`` masks no straight quotes (a
  stray ``5"`` makes the pairing a guess). Curly quotes pair an opener with the
  next closer; an unclosed opener or a lone closer masks nothing.
* A quote opened inside an already-masked span cannot pair across it, because the
  masked span is one opaque token.

Known limits (documented, not fixed): an inch mark (a 5" board) can pair with
another straight quote as a quoted span, and humanize's ``code_lines`` treats an
indented line after a list item (after a blank line) as code, so it is masked.

Line numbers: a masked span may hold newlines, so masked lines are not original
lines. ``LineMap`` recovers the ORIGINAL line number of any masked position.
Placeholders hold no digits (humanize's own do; see ``token_spans``), and
fixers must not edit inside one: ``engine.apply_rule`` enforces that.

CRLF: when every newline is ``\\r\\n`` the masked text uses ``\\n`` (so fixers and
``code_lines`` see plain lines) and ``unmask`` restores ``\\r\\n``. Mixed line
endings are not handled here; ``copyedit.py`` keeps each line's own ending itself.
"""
import re
from bisect import bisect_right
from dataclasses import dataclass

from humanize_link import code_lines, mask_literals, unmask_literals

# Placeholder alphabets. humanize owns U+E000/E010/E011; these are disjoint.
# An index is written as private-use hex digits (U+F0000..U+F000F), never as
# ASCII digits, so no number or word rule can match inside one of ours.
_OWN = ("\ue020", "\ue021")      # front matter, code blocks, stray private chars
_QUOTE = ("\ue022", "\ue023")    # quoted spans
_DIGIT_BASE = 0xF0000
_OWN_RE = re.compile("\ue020([\U000F0000-\U000F000F]+)\ue021")
_QUOTE_RE = re.compile("\ue022([\U000F0000-\U000F000F]+)\ue023")
_TOKEN_RE = re.compile(
    "\ue010\\d+\ue011"
    "|\ue020[\U000F0000-\U000F000F]+\ue021"
    "|\ue022[\U000F0000-\U000F000F]+\ue023")
# Characters of our alphabets found in the input are held first, so real text
# can never be mistaken for a placeholder.
_STRAY = re.compile("[\ue020-\ue023\U000F0000-\U000F000F]")
_FRONT_MATTER = re.compile(
    r"\A\ufeff?(?:---[ \t]*\n(?:.*?\n)?---|\+\+\+[ \t]*\n(?:.*?\n)?\+\+\+)[ \t]*(?=\n|\Z)", re.S)
_PARAGRAPH_BREAK = re.compile(r"(\n[ \t]*\n)")


@dataclass(frozen=True)
class Restore:
    """Everything ``unmask`` needs: what each placeholder stands for."""
    crlf: bool
    own: tuple
    literals: tuple
    quotes: tuple


def _token(kind, index):
    digits = "".join(chr(_DIGIT_BASE + int(d, 16)) for d in f"{index:x}")
    return kind[0] + digits + kind[1]


def _index(match):
    return int("".join(f"{ord(c) - _DIGIT_BASE:x}" for c in match.group(1)), 16)


def _hold_own(held, literal):
    """Hold a span of raw text. Stray-character tokens inside it are resolved now
    so every stored span is raw and one restoring pass is enough."""
    held.append(_OWN_RE.sub(lambda m: held[_index(m)], literal))
    return _token(_OWN, len(held) - 1)


def _mask_front_matter(text, held):
    m = _FRONT_MATTER.match(text)
    return _hold_own(held, m.group()) + text[m.end():] if m else text


def _mask_code_blocks(text, held):
    lines = text.split("\n")
    out, run = [], []
    for line, is_code in zip(lines, code_lines(lines)):
        if is_code:
            run.append(line)
            continue
        if run:
            out.append(_hold_own(held, "\n".join(run)))
            run = []
        out.append(line)
    if run:
        out.append(_hold_own(held, "\n".join(run)))
    return "\n".join(out)


def _quote_spans(paragraph):
    """(start, end) of each paired double-quoted span, outermost first."""
    spans = []
    straight = [m.start() for m in re.finditer('"', paragraph)]
    if len(straight) % 2 == 0:
        spans += [(straight[i], straight[i + 1] + 1) for i in range(0, len(straight), 2)]
    opened = None
    for m in re.finditer("[“”]", paragraph):
        if m.group() == "“":
            opened = m.start()          # a second opener replaces an unclosed one
        elif opened is not None:
            spans.append((opened, m.end()))
            opened = None
    kept, end = [], 0
    for a, b in sorted(spans):
        if a >= end:                    # drop spans overlapping or nested in an earlier one
            kept.append((a, b))
            end = b
    return kept


def _mask_quotes(text, held):
    parts = _PARAGRAPH_BREAK.split(text)
    for i in range(0, len(parts), 2):   # odd entries are the blank-line separators
        out, pos = [], 0
        for a, b in _quote_spans(parts[i]):
            out.append(parts[i][pos:a])
            held.append(parts[i][a:b])
            out.append(_token(_QUOTE, len(held) - 1))
            pos = b
        out.append(parts[i][pos:])
        parts[i] = "".join(out)
    return "".join(parts)


def mask(text):
    """Return ``(masked_text, restore_state)``."""
    crlf = "\n" in text and text.count("\r\n") == text.count("\n")
    if crlf:
        text = text.replace("\r\n", "\n")
    own = []
    text = _STRAY.sub(lambda m: _hold_own(own, m.group()), text)
    text = _mask_front_matter(text, own)
    text = _mask_code_blocks(text, own)
    text, literals = mask_literals(text)
    quotes = []
    text = _mask_quotes(text, quotes)
    return text, Restore(crlf, tuple(own), tuple(literals), tuple(quotes))


def expand(text, state):
    """``text`` with every placeholder replaced by the original text (newlines as
    ``\\n``). Safe on a fragment as long as it does not cut a placeholder."""
    text = _QUOTE_RE.sub(lambda m: state.quotes[_index(m)], text)
    text = unmask_literals(text, list(state.literals))
    return _OWN_RE.sub(lambda m: state.own[_index(m)], text)


def reveal_quotes(masked, state):
    """``masked`` with only the quoted-span placeholders put back, for read-only
    detectors that must see dialogue. Everything else stays masked, and a
    ``LineMap`` built over the result gives the same original lines."""
    return _QUOTE_RE.sub(lambda m: state.quotes[_index(m)], masked)


def unmask(masked, state):
    """Inverse of ``mask``: the original text, byte for byte."""
    text = expand(masked, state)
    return text.replace("\n", "\r\n") if state.crlf else text


def token_spans(masked):
    """``[(start, end)]`` of every placeholder in ``masked``, in order. A fixer
    match that starts or ends strictly inside one is cutting a masked span."""
    return [m.span() for m in _TOKEN_RE.finditer(masked)]


class LineMap:
    """Original (1-based) line number of any position in a masked text."""

    def __init__(self, masked, state):
        self._masked, self._state = masked, state
        self._offsets, self._lines = [], []
        offset, line = 0, 1
        for piece in masked.split("\n"):
            self._offsets.append(offset)
            self._lines.append(line)
            offset += len(piece) + 1
            line += 1 + expand(piece, state).count("\n")

    def line_at(self, pos):
        i = bisect_right(self._offsets, pos) - 1
        prefix = self._masked[self._offsets[i]:pos]
        return self._lines[i] + expand(prefix, self._state).count("\n")
