"""The /copyedit pipeline: mask, run every rule, run the dash pass, unmask.

    python3 copyedit.py FILE.md              # writes FILE_copyedited.md and FILE_copyedited.ledger.md
    python3 copyedit.py --stdout FILE.md     # print the corrected text, write nothing
    python3 copyedit.py --ledger-only FILE.md  # print the ledger, write nothing

``run(text) -> (new_text, rows)`` is the library entry point. One pass applies
every rule in ``rules.RULES`` in order, then the dash pass. Passes repeat until
one changes nothing (a fix can expose another, such as a doubled word left by an
article fix), capped at ``MAX_PASSES``; a text still changing at the cap raises
``PipelineError``. The source file is never written.

The dash pass is humanize's ``fix_text`` over the masked text, so front matter,
code and quoted dialogue stay byte for byte. Its rows are derived by diffing the
text line by line, so it must keep the line count; if it joins lines (a dash
ending a wrapped line) the run stops with an error rather than guess.
"""
import argparse
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

import ledger  # noqa: E402
import masking  # noqa: E402
import rules  # noqa: E402
from humanize_link import fix_text, read_prose, write_prose  # noqa: E402
from ledger import Row  # noqa: E402

MAX_PASSES = 5
DASH_RULE = "dash"


class PipelineError(Exception):
    """The pipeline cannot produce a safe result; the message says why."""


def _dash_pass(masked, state):
    """``(new_masked, rows)``: one ``dash`` row per line fix_text changed."""
    new = fix_text(masked)
    if new == masked:
        return masked, []
    before_lines, after_lines = masked.split("\n"), new.split("\n")
    if len(before_lines) != len(after_lines):
        raise PipelineError(
            "the dash pass joined or split lines (a dash ending a wrapped line?), "
            "so its fixes cannot be listed by line; fix those dashes by hand first")
    if masking.token_spans(masked) and sorted(
            new[a:b] for a, b in masking.token_spans(new)) != sorted(
            masked[a:b] for a, b in masking.token_spans(masked)):
        raise PipelineError("the dash pass altered a protected span")
    lines = masking.LineMap(masked, state)
    rows, offset = [], 0
    for before, after in zip(before_lines, after_lines):
        if before != after:
            rows.append(Row(DASH_RULE, lines.line_at(offset),
                            masking.expand(before, state), masking.expand(after, state)))
        offset += len(before) + 1
    return new, rows


def run(text):
    """Correct ``text``; return ``(new_text, rows)`` with rows sorted by
    (original line, rule order). Raises ``PipelineError`` if it does not settle."""
    masked, state = masking.mask(text)
    order = {rule_id: i for i, (rule_id, _) in enumerate(rules.RULES)}
    order[DASH_RULE] = len(order)
    steps = list(rules.RULES) + [(DASH_RULE, _dash_pass)]
    rows = []
    for _ in range(MAX_PASSES):
        changed = False
        for _, fn in steps:
            masked, found = fn(masked, state)
            rows += found
            changed = changed or bool(found)
        if not changed:
            rows.sort(key=lambda r: (r.line, order.get(r.rule_id, len(order))))
            return masking.unmask(masked, state), rows
    raise PipelineError(f"the fixes did not settle after {MAX_PASSES} passes")


def _is_crlf(path):
    """True when every newline in the file is CRLF (read_prose folds them to LF)."""
    raw = Path(path).read_bytes()
    return b"\n" in raw and raw.count(b"\r\n") == raw.count(b"\n")


def _out_paths(source):
    text = source.with_name(f"{source.stem}_copyedited{source.suffix}")
    return text, source.with_name(f"{source.stem}_copyedited.ledger.md")


def _parser():
    p = argparse.ArgumentParser(
        prog="copyedit.py",
        description="Mechanical copyedit of a markdown file; the source is never overwritten.")
    p.add_argument("file", help="markdown file to correct")
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--stdout", action="store_true",
                      help="print the corrected text instead of writing files")
    mode.add_argument("--ledger-only", action="store_true",
                      help="print the ledger and write nothing")
    return p


def _fail(message):
    print(f"copyedit.py: {message}", file=sys.stderr)
    return 1


def main(argv=None):
    args = _parser().parse_args(argv)
    source = Path(args.file)
    text = read_prose(source)
    crlf = _is_crlf(source)
    try:
        out, rows = run(text)
    except PipelineError as e:
        return _fail(str(e))
    if crlf:
        out = out.replace("\n", "\r\n")
    if args.stdout:
        sys.stdout.write(out)
        return 0
    if args.ledger_only:
        sys.stdout.write(ledger.render(rows))
        return 0
    out_path, ledger_path = _out_paths(source)
    real = os.path.realpath(source)
    if real in (os.path.realpath(out_path), os.path.realpath(ledger_path)):
        return _fail(f"refusing to overwrite the source: {out_path} resolves to {source}")
    write_prose(out_path, out)
    write_prose(ledger_path, ledger.render(rows))
    print(f"{len(rows)} fixes: {out_path} (ledger: {ledger_path})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
