"""Phrase-list scanning for the flag rules.

A phrase file under ``data/`` is ``{"rule_id", "note", "phrases"}``. Each entry
of ``phrases`` is a lowercase string, or ``{"phrase", "plain"}`` when a plainer
form exists (the plain form is appended to the note). ``scanner(spec)`` returns
a function ``scan(masked) -> [(start, end, note)]`` in offsets of the text it
is given: case-insensitive, whole-word, a single space in a phrase also matches
a run of spaces or one line break, the longest match wins and no two matches
overlap.
"""
import re

EDGE_BEFORE = r"(?<![\w'’-])"
EDGE_AFTER = r"(?![\w'’-])"
GAP = r"(?:[ \t]+|[ \t]*\n[ \t]*)"   # spaces, or one line break (not a blank line)


def _pattern(phrase):
    body = GAP.join(re.escape(word) for word in phrase.split(" "))
    return re.compile(EDGE_BEFORE + body + EDGE_AFTER, re.IGNORECASE)


def _entry(item):
    return (item["phrase"], item["plain"]) if isinstance(item, dict) else (item, None)


def scanner(spec):
    base = spec["note"]
    compiled = []
    for item in spec["phrases"]:
        phrase, plain = _entry(item)
        note = base if plain is None else f'{base}: "{plain}"'
        compiled.append((_pattern(phrase), note))

    def scan(masked):
        found = [(m.start(), m.end(), note)
                 for pattern, note in compiled for m in pattern.finditer(masked)]
        found.sort(key=lambda h: (h[0] - h[1], h[0]))      # longest first, then leftmost
        kept = []
        for start, end, note in found:
            if not any(start < e and s < end for s, e, _ in kept):
                kept.append((start, end, note))
        return sorted(kept)

    return scan
