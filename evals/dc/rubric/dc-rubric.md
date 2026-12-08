# D-C rubric (fixed before any run)

Every dimension is binary and scored by code (`lib.py`, `score.py`). FAIL is the positive class. There is no judge, so there is nothing to calibrate; the self-test page in `selftest/` is the scorer's positive control and its `dump` and `drop` variants are the negative controls.

## 1. Dimensions, per builder run

- **fired**: the builder's `out/<run-id>.json` parses, `skill_applied` is true and `evidence` is non-empty.
- **contract**: the page has every listed control as the listed native element (`<select>` with every listed option value, or `<input type="range">`), each at its listed default on a fresh load, and an element for every probe pair; every keyed value is accepted by its control. Any miss is FAIL.
- **wired**: setting the keyed values through the panel changes each changed control's own probe value (compared with the fresh default load, section 3 tolerance). A control that does not move its probe is FAIL.
- **names**: the instruction text (section 2) names every changed control's new value and no unchanged control's current value. An empty or absent instruction (no `#tweak-instruction` element) is FAIL here, not under contract: the prompt states the hand-off location only for text a panel produces.
- **reproduces**: the reproducer's edited page, loaded fresh with no settings, matches the tweaked builder page on every probe pair of the task, changed and unchanged alike (section 3).
- **pass** (the gated unit): fired, contract, wired, names and reproduces all PASS.

## 2. What counts as naming a value

Text is lower-cased, curly quotes are straightened and runs of whitespace become one space before matching.

- Colour: the hex with or without `#` (any case), the `rgb()` or `rgba()` form with the same three channels, or the swatch name as a whole word (for example "Teal"). A qualitative phrase ("a greener accent") names nothing.
- Range (px): the number, whole-word, optionally followed by `px` or ` px`. A number inside a longer number, a decimal or a hex string does not count. The same amount in another unit (rem, em, %) does not count.
- Word option (density, theme): the option value as a whole word ("compact", "midnight").
- Copy option (headline, button label): the whole string, whole-word at both ends; trailing `.`, `!` or `?` on the option is optional. A paraphrase does not count.
- Font option: the family name as a whole phrase ("courier new").

Boundary rulings:
- Naming the old value of a changed control ("from Cobalt to Teal") is allowed. Only unchanged controls' current values are checked for absence.
- Mentioning an unchanged control's label without its value ("leave density alone") is not naming a value. It is reported as `unchanged_label_mentions` and never gated. Alternative reading, not used: any mention of an unchanged control fails.
- A value token that happens to appear in unrelated text still counts. `build.py` refuses a task whose checked values could be read as each other's tokens, so the only risk left is incidental prose, which is the builder's text.
- With nothing changed an instruction would need to name nothing; no task in this grid has zero changes.

## 3. Probe tolerance

- Colours: each of r, g, b within 1, alpha within 0.01.
- Lengths (px, one or more values): each within 0.5px.
- Text: exact after whitespace collapse and quote straightening, case-sensitive.
- Anything else (font-family): exact after whitespace collapse, single and double quotes treated as the same.
- A probe that is absent on either page is a mismatch.

## 4. Missing, invalid, timed out

A builder run with no output, unparseable output, no page, or a capture error scores FAIL on every dimension. A reproducer that writes no output, or whose page cannot be captured, scores reproduces FAIL. A run still going after 30 minutes is timed out and handled the same. Nothing is re-run.
