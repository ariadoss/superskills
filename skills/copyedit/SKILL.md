---
name: copyedit
description: |
  Mechanical copyedit of markdown prose with a ledger and a model review
  of every fix: doubled words ("the the"), a/an agreement for known-safe
  words, space before punctuation, never-valid forms ("could of", "alot",
  "irregardless"), and a dash punctuation pass. Writes FILE_copyedited.md
  and a ledger, never touching the source. Use when asked to "copyedit",
  "proofread mechanically", "fix typos and doubled words", or "clean up
  grammar slips" in prose. Do not use for voice, structure, tone or other
  editorial judgment, for AI-slop cleanup (use /humanize), or for code,
  logs and prompts.
allowed-tools:
  - Bash
  - Read
  - Edit
---

# Copyedit: fix mechanical slips, review every fix

A script makes the deterministic fixes and records each one in a ledger. You
then review the ledger row by row. You never rewrite text or whole
paragraphs: every decision is CONFIRM or REVERT on one row.

`TOOLKIT` below is `<skill dir>/toolkit`, where the script is `toolkit/copyedit.py`
in this skill's own directory.
Engineering bar for any code you touch: `ENGINEERING_STANDARDS.md` at the repo
root.

## What is fixed, and what is not

Auto-fixed:

- doubled words ("the the")
- a/an, only for words on a known-safe list
- space before punctuation
- never-valid forms ("could of", "alot", "irregardless", and similar)
- dash punctuation, via the same pass /humanize uses

Not fixed: anything else. Judgment items (voice, structure, word choice,
passive voice, cliches) stay with the editor. Flag them in your reply if you
see them; do not edit them. Passive and cliche detection do not exist yet.

## Workflow

1. Run the fixer:

   ```bash
   python3 "$TOOLKIT/copyedit.py" FILE.md
   ```

   It writes `FILE_copyedited.md` and `FILE_copyedited.ledger.md`, then prints
   the fix count. Never overwrite the source. `--ledger-only` prints the
   ledger and writes nothing; `--stdout` prints the corrected text. Exit 0 is
   success, 1 a pipeline error, 2 an unreadable file or bad arguments.
2. Read the ledger. Each row has a rule id, the original line number, the
   `before` text and the `after` text. The line number is the line in the
   original file and in the `_copyedited` file (fixes never change line count).
3. Review every row and decide CONFIRM or REVERT. Read the line in context
   before deciding. You never rewrite text; you review rows only.
   - CONFIRM: the `after` text is right. Leave it.
   - REVERT: restore that row's `before` text at that line in
     `FILE_copyedited.md` with a single Edit on that span. Touch nothing else.
4. Limit the review to three review rounds. After a revert, re-read the line;
   if a row is still disputed, go again, up to round three. Stop there: still-disputed rows get
   reverted after round three and reported.
5. Deliver the path to `FILE_copyedited.md`, the count of confirmed and
   reverted rows, any reverted rows still worth the editor's attention, and any
   warnings. Always leave the source as it was; never overwrite the source.

## What the fixer protects

Left byte for byte: YAML front matter, code (fenced blocks, inline code,
indented code), links and URLs, and text inside paired double quotes (straight
or curly) within one paragraph. Fiction dialogue in paired double quotes is
untouched, and dialect and sentence fragments are kept.

Limits to remember:

- Not protected: single-quoted speech, and speech that spans paragraphs.
- Inch marks (`5" board`) can pair with a later quote and hide text between.
- An indented line after a list item is treated as code and skipped.
- An unmatched double quote protects nothing.

If dialogue shows up in the ledger anyway, REVERT the row.

## Known fixer limits: revert these rows

- Legitimate repeats: "very very", "bye bye", "had had" style, deliberate
  stutter or emphasis.
- Noun uses of "might of" and "must of" (a thing named "the Might of Rome" is
  not a verb slip).
- A capital "A" that is a label, grade or letter ("Plan A apple", "vitamin A
  intake"), not an article.
- Anything a speaker, brand or title deliberately spells that way.

## Warnings

`copyedit.py: warning: dash fix skipped on lines N: line wraps at a dash` on
stderr means a dash sits at a hard line wrap, so the dash pass left those lines
alone. Fix them by hand, then rerun if you want a clean second pass. The run
still succeeds. A second run on the corrected file changes nothing it already
fixed.
