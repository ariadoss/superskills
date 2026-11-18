"""The ``--report`` mode: prose statistics over the MASKED text.

    print(build(text))      # a markdown table, then two lists

Front matter, code, links and paired-quote dialogue are excluded, using the same
masking and sentence splitter as the flag rules (``flags.prepare``,
``flags.sentence_spans``), and the passive count reuses the ``passive`` rule. The
thresholds are advisory defaults from ``data/thresholds.json``; nothing is edited.

A run is ``same_length_run`` or more consecutive sentences of one paragraph whose
word counts all lie within ``_SPREAD`` of each other; runs are found greedily from
the left and do not overlap.
"""
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import flags  # noqa: E402
import ledger  # noqa: E402
import masking  # noqa: E402
from rules import load_data  # noqa: E402

_WORD = re.compile(r"[^\W_]+(?:['’-][^\W_]+)*")
_SPREAD = 2
_PREVIEW_WORDS = 8
_COLUMNS = [("metric", "l"), ("value", "r"), ("threshold", "r"), ("note", "l")]


def _words(segment):
    """The words of ``segment`` with every placeholder removed."""
    for a, b in reversed(masking.token_spans(segment)):
        segment = segment[:a] + " " + segment[b:]
    return _WORD.findall(segment)


def _runs(counts, minimum):
    """``(start, length)`` of each greedy left-to-right run of ``minimum`` or more
    consecutive counts whose max and min differ by at most ``_SPREAD``."""
    runs, i = [], 0
    while i < len(counts):
        j, low, high = i + 1, counts[i], counts[i]
        while j < len(counts) and max(high, counts[j]) - min(low, counts[j]) <= _SPREAD:
            low, high = min(low, counts[j]), max(high, counts[j])
            j += 1
        if j - i >= minimum:
            runs.append((i, j - i))
            i = j
        else:
            i += 1
    return runs


def _measure(text):
    """Sentences as ``(paragraph_index, line, words)``, plus the passive count."""
    state, view = flags.prepare(text)
    passive_fn = dict(flags.FLAG_RULES)["passive"]
    passive_at = [h.start for h in flags.surviving_hits(passive_fn, state, view)]
    sentences, passive = [], 0
    for p, spans in enumerate(flags.sentence_spans(view.masked)):
        for a, b in spans:
            words = _words(view.masked[a:b])
            if not words:
                continue                  # front matter, code or dialogue only
            sentences.append((p, view.lines.line_at(a), words))
            passive += any(a <= pos < b for pos in passive_at)
    return sentences, passive


def _preview(words):
    return f"line {{}}: {' '.join(words[:_PREVIEW_WORDS])}..."


def _fmt(number):
    return f"{number:.1f}"


def build(text):
    """The report for ``text`` as markdown: the table, then the two lists."""
    limits = {k: v["value"] for k, v in load_data("thresholds.json").items()}
    long_limit, passive_limit = limits["long_sentence_words"], limits["passive_share_percent"]
    run_min = limits["same_length_run"]
    sentences, passive = _measure(text)
    counts = [len(w) for _, _, w in sentences]
    total = sum(counts)
    longest = max(sentences, key=lambda s: len(s[2]), default=None)  # first on a tie
    over = [s for s in sentences if len(s[2]) > long_limit]
    in_runs, run_lines = 0, []
    by_paragraph = {}
    for s in sentences:
        by_paragraph.setdefault(s[0], []).append(s)
    for group in by_paragraph.values():
        for start, length in _runs([len(w) for _, _, w in group], run_min):
            in_runs += length
            run_lines.append(group[start])
    share = 100 * passive / len(sentences) if sentences else 0
    longest_note = "n/a" if longest is None else f"line {longest[1]}" + (
        "; over the limit" if len(longest[2]) > long_limit else "")
    passive_note = "n/a" if not sentences else (
        f"{passive} of {len(sentences)} sentences" + ("; above the threshold" if share > passive_limit else ""))
    rows = [
        ["sentences", str(len(sentences)), "-", ""],
        ["words", str(total), "-", ""],
        ["average sentence length", _fmt(total / len(sentences)) if sentences else "0", "-",
         "" if sentences else "n/a"],
        ["longest sentence (words)", str(len(longest[2]) if longest else 0), str(long_limit), longest_note],
        ["passive share (percent)", _fmt(share) if sentences else "0", str(passive_limit), passive_note],
        ["sentences over the limit", str(len(over)), str(long_limit), ""],
        ["sentences in same-length runs", str(in_runs), str(run_min), ""],
    ]
    return "\n".join([
        ledger.table(_COLUMNS, rows).rstrip("\n"),
        "",
        "Sentences over the limit",
        "",
        _listing(over),
        "",
        "Same-length runs",
        "",
        _listing(run_lines),
    ]) + "\n"


def _listing(found):
    if not found:
        return "none"
    return "\n".join("- " + _preview(w).format(line) for _, line, w in found)
