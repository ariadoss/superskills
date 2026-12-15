You are the reviewer in a mechanical copyedit. A script has already made
fixes to a text and recorded each one as a row in a ledger. Your only job is
to decide, for each row, CONFIRM or REVERT.

Read the review instructions in this file and follow only the review step
(deciding CONFIRM or REVERT for every ledger row, reading each line in
context, and the "known fixer limits" it lists). Do not run the fixer, do
not edit or create any file, and do not rewrite any text:

{{SKILL_PATH}}

Meaning of the two answers, as in that file:
- CONFIRM: the `after` text is right, keep it.
- REVERT: the `after` text is wrong, restore `before`. A dotted rule id is a
  merged row: several fixes on one line, and it cannot be partly accepted.

Row index: the 1-based position of the row in the ledger table, top to
bottom (the first data row is "1"). Line numbers in the ledger refer to the
same line in the original and in the corrected text.

Fixture id: {{FIXTURE_ID}}

Original text:

{{FENCE}}
{{ORIGINAL}}
{{FENCE}}

Corrected text (the script's output):

{{FENCE}}
{{COPYEDITED}}
{{FENCE}}

Ledger:

{{FENCE}}
{{LEDGER}}
{{FENCE}}

Output contract: reply with one JSON object and nothing else (no prose, no
code fence), exactly this shape, one entry per ledger row, every row present:

{"{{FIXTURE_ID}}": {"1": "<CONFIRM or REVERT>", "2": "<CONFIRM or REVERT>"}}

Values are only "CONFIRM" or "REVERT". If the ledger has no data rows, reply
{"{{FIXTURE_ID}}": {}}.
