"""The /copyedit pipeline: mask, run every rule, run the dash pass, unmask.

    python3 copyedit.py FILE.md              # writes FILE_copyedited.md and FILE_copyedited.ledger.md
    python3 copyedit.py --stdout FILE.md     # print the corrected text, write nothing
    python3 copyedit.py --ledger-only FILE.md  # print the ledger, write nothing
    python3 copyedit.py --flags FILE.md      # print flag-only findings (flags.py), write nothing
    python3 copyedit.py --report FILE.md     # print prose statistics (report.py), write nothing

``run(text) -> (new_text, rows)`` is the library entry point. One pass applies
every rule in ``rules.RULES`` in order, then the dash pass. Passes repeat until
one changes nothing (a fix can expose another, such as a doubled word left by an
article fix), capped at ``MAX_PASSES``; a text still changing at the cap raises
``PipelineError``. The source file is never written.

The dash pass is humanize's ``fix_text`` over the masked text, so front matter,
code and quoted dialogue stay byte for byte. Its rows are derived by diffing the
text line by line, so it must keep the line count; if it joins lines (a dash
ending a wrapped line) those lines are left unchanged and reported on stderr.

Line endings are kept exactly. The file is read without newline translation; the
fixers see LF only, and each line gets back its own ending (CRLF, LF or a lone
CR), so a file with mixed endings keeps every line's ending byte for byte. A fix
works inside a line and never changes the line count, which is what makes that
possible. A rule that breaks the masking contract (``engine.apply_rule`` raising
``ValueError``) is a clean exit 1 with a message on stderr, never a traceback.
"""
import argparse
import os
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))

try:
    import humanize_link  # noqa: E402,F401  (resolves the humanize toolkit first)
except ImportError as _e:
    if __name__ != "__main__":
        raise
    sys.exit(f"copyedit.py: {_e}")

import flags  # noqa: E402
import ledger  # noqa: E402
import masking  # noqa: E402
import report  # noqa: E402
import rules  # noqa: E402
from humanize_link import fix_text, read_prose, write_prose  # noqa: E402
from ledger import Row  # noqa: E402

MAX_PASSES = 5
DASH_RULE = "dash"


class PipelineError(Exception):
    """The pipeline cannot produce a safe result; the message says why."""


_FROZEN = "\ue030"  # stands in for a line the dash pass must leave alone


def _fix_chunk(lines):
    """fix_text over consecutive prose lines, keeping the line count. A line that
    fix_text would join with the next (a dash ending a wrapped line) is frozen, with
    that next line, behind a sentinel so neither is touched. Returns
    ``(new_lines, frozen_indexes)``."""
    frozen = set()
    while True:
        sub = [_FROZEN if i in frozen else line for i, line in enumerate(lines)]
        res = fix_text("\n".join(sub)).split("\n")
        if len(res) == len(lines):
            if any(res[i] != _FROZEN for i in frozen):
                raise PipelineError("the dash pass altered a line it was told to skip")
            return [lines[i] if i in frozen else line for i, line in enumerate(res)], frozen
        for k in range(2, len(lines) + 1):
            if len(fix_text("\n".join(sub[:k])).split("\n")) != k:
                frozen |= {k - 2, k - 1}
                break
        else:
            raise PipelineError("the dash pass changed the line count and the cause was not found")


def _fix_keeping_lines(masked):
    """``(new_masked, frozen_line_indexes)`` with the line count unchanged."""
    new = fix_text(masked)
    if new.count("\n") == masked.count("\n"):
        return new, set()
    lines = masked.split("\n")
    out, frozen, i = [], set(), 0
    while i < len(lines):
        if not lines[i].strip():
            out.append(lines[i])
            i += 1
            continue
        j = i
        while j < len(lines) and lines[j].strip():
            j += 1
        fixed, fr = _fix_chunk(lines[i:j])
        out += fixed
        frozen |= {i + f for f in fr}
        i = j
    return "\n".join(out), frozen


def _dash_pass(masked, state, skipped=None):
    """``(new_masked, rows)``: one ``dash`` row per line fix_text changed. Original
    line numbers of lines left alone because they wrap at a dash go into ``skipped``."""
    new, frozen = _fix_keeping_lines(masked)
    before_lines, after_lines = masked.split("\n"), new.split("\n")
    if sorted(masking.expand(masked[a:b], state) for a, b in masking.token_spans(masked)) != sorted(
            masking.expand(new[a:b], state) for a, b in masking.token_spans(new)):
        raise PipelineError("the dash pass altered a protected span")
    lines = masking.LineMap(masked, state)
    rows, offset = [], 0
    for i, (before, after) in enumerate(zip(before_lines, after_lines)):
        if i in frozen and skipped is not None:
            skipped.add(lines.line_at(offset))
        if before != after:
            rows.append(Row(DASH_RULE, lines.line_at(offset),
                            masking.expand(before, state), masking.expand(after, state)))
        offset += len(before) + 1
    return new, rows


# The revert search below tries every place each row's ``after`` could sit, which
# grows exponentially with the rows on one line. Past these limits the line is
# judged not revertible and gets one whole-line row, which is always correct.
_REVERT_MAX_ROWS = 40
_REVERT_BUDGET = 20000


def _revertible(group, original_line, final_line):
    """True when swapping each row's ``after`` back to its ``before`` in the final
    line, one row after another in ledger order, gives the original line. Every
    place an ``after`` could sit is tried, so independent fixes always pass. A
    later fix that rewrote an earlier fix's output fails (its ``after`` is gone),
    and the SKILL.md revert procedure could not run on those rows. A search that
    passes ``_REVERT_BUDGET`` attempts, or a line with more than
    ``_REVERT_MAX_ROWS`` rows, also fails, so the caller falls back to one row."""
    if len(group) > _REVERT_MAX_ROWS:
        return False
    budget = [_REVERT_BUDGET]
    seen = set()

    def search(k, line):
        if k == len(group):
            return line == original_line
        if (k, line) in seen or budget[0] <= 0:
            return False
        seen.add((k, line))
        row = group[k]
        start = line.find(row.after) if row.after else -1
        while start != -1:
            budget[0] -= 1
            if budget[0] <= 0:
                return False
            end = start + len(row.after)
            if search(k + 1, line[:start] + row.before + line[end:]):
                return True
            start = line.find(row.after, start + 1)
        return False

    return search(0, final_line)


def _merge_rows(rows, original, final):
    """Make every row's ``before`` text that is in the ORIGINAL source, and every
    row revertible. The rows of one line stay separate only when each ``before`` is
    in the original line and swapping every ``after`` back (``_revertible``)
    restores that line. Otherwise (a fix worked on text an earlier fix produced)
    the line gets one row: the whole original line to the whole final line, rule
    ids joined with '.' in the order they ran. A row that spans lines is judged on
    ``before`` alone."""
    orig_lines, final_lines = original.split("\n"), final.split("\n")
    out, i = [], 0
    while i < len(rows):
        j = i
        while j < len(rows) and rows[j].line == rows[i].line:
            j += 1
        group, n = rows[i:j], rows[i].line
        window = [orig_lines[n - 1] if "\n" not in r.before else "\n".join(orig_lines[n - 1:])
                  for r in group]
        single = all("\n" not in r.before for r in group)
        if all(r.before in w for r, w in zip(group, window)) and (
                not single or _revertible(group, orig_lines[n - 1], final_lines[n - 1])):
            out += group
        else:
            ids = list(dict.fromkeys(r.rule_id for r in group))
            if orig_lines[n - 1] != final_lines[n - 1]:
                out.append(Row(".".join(ids), n, orig_lines[n - 1], final_lines[n - 1]))
        i = j
    return out


_LINE_END = re.compile(r"\r\n|\r|\n")


def _split_endings(text):
    """``(text_with_LF_only, endings)``: ``endings[k]`` is the exact ending (CRLF, LF
    or lone CR) of line ``k + 1``."""
    parts = re.split(f"({_LINE_END.pattern})", text)
    return "\n".join(parts[0::2]), parts[1::2]


def _join_endings(text, endings):
    """Inverse of ``_split_endings``; the fixers never change the line count."""
    lines = text.split("\n")
    if len(lines) != len(endings) + 1:
        raise PipelineError("the line count changed while fixing")
    return "".join(a + b for a, b in zip(lines, endings + [""]))


def _run(text):
    text, endings = _split_endings(text)
    masked, state = masking.mask(text)
    order = {rule_id: i for i, (rule_id, _) in enumerate(rules.RULES)}
    order[DASH_RULE] = len(order)
    skipped = set()
    steps = list(rules.RULES) + [(DASH_RULE, lambda m, s: _dash_pass(m, s, skipped))]
    rows = []
    for _ in range(MAX_PASSES):
        changed = False
        for _, fn in steps:
            masked, found = fn(masked, state)
            rows += found
            changed = changed or bool(found)
        if not changed:
            rows.sort(key=lambda r: (r.line, order.get(r.rule_id, len(order))))
            result = masking.unmask(masked, state)
            rows = _merge_rows(rows, text, result)
            return _join_endings(result, endings), rows, sorted(skipped)
    raise PipelineError(f"the fixes did not settle after {MAX_PASSES} passes")


def run(text):
    """Correct ``text``; return ``(new_text, rows)`` with rows sorted by
    (original line, rule order). Every row's ``before`` is text from the original
    source. Raises ``PipelineError`` if it does not settle."""
    result, rows, _ = _run(text)
    return result, rows


def _read_raw(path):
    """The file's text with its line endings untouched (``read_prose`` folds them to
    LF). An unreadable or non-UTF-8 file goes to ``read_prose`` for its exit-2 message."""
    try:
        return Path(path).read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError):
        return read_prose(path)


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
    mode.add_argument("--flags", action="store_true",
                      help="print the flag-only findings (e.g. passive voice) and write nothing")
    mode.add_argument("--report", action="store_true",
                      help="print sentence and passive statistics against advisory thresholds and write nothing")
    return p


def _fail(message):
    print(f"copyedit.py: {message}", file=sys.stderr)
    return 1


def main(argv=None):
    args = _parser().parse_args(argv)
    source = Path(args.file)
    raw = _read_raw(source)
    if args.flags:
        sys.stdout.write(flags.render(flags.find_flags(_split_endings(raw)[0])))
        return 0
    if args.report:
        sys.stdout.write(report.build(_split_endings(raw)[0]))
        return 0
    try:
        out, rows, skipped = _run(raw)
    except (PipelineError, ValueError) as e:
        return _fail(str(e))
    if skipped:
        print("copyedit.py: warning: dash fix skipped on lines "
              f"{', '.join(map(str, skipped))}: line wraps at a dash", file=sys.stderr)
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
    for path in (out_path, ledger_path):
        if os.path.islink(path):
            return _fail(f"refusing to write through a symlink: {path}")
        if os.path.exists(path) and not os.path.isfile(path):
            return _fail(f"refusing to write: {path} exists and is not a regular file")
    write_prose(out_path, out)
    write_prose(ledger_path, ledger.render(rows))
    print(f"{len(rows)} fixes: {out_path} (ledger: {ledger_path})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
