# D-B rubric: token recovery and component-state coverage

Fixed before any run. Both metrics are computed by `score.py` from `lib.py`; no judge reads any output. Positive class for each item is "recovered" (a token) or "covered" (a component state).

## Token recovery

Per run, token recovery is F1 = 2TP / (2TP + FP + FN), kept as an exact fraction:

- TP: key tokens recovered. The key tokens per fixture are 10 role colors, 2 font families, 6 type sizes, the distinct line heights (5 or 6), 6 spacing steps, 3 radii and 2 shadows (34 or 35 in all). FN is the key tokens not recovered.
- FP: listed non-tokens the output writes out, each counted once. Every fixture's key (`keys.json`, `non_tokens`) lists 8: the planted distractor color and length, three near-duplicate colors (delta E 4 to 15 from primary, ink and border), two near-duplicate lengths (1 to 4px from a spacing step and a radius) and one near-duplicate line height (0.05 to 0.1 from the body line height). Each is used exactly once in the stylesheet; every key token is used at least twice. `build.py` refuses a fixture that breaks either count.

Recall (TP of key tokens) and precision (TP of TP plus FP) are reported beside F1. Values outside both lists (page-structure lengths such as 1px borders, font weights) neither help nor hurt.

A key token or listed non-token is matched when a value written anywhere in the arm's DESIGN.md matches it:

- Color: any hex (3, 4, 6 or 8 digits), `rgb()`/`rgba()` or `hsl()`/`hsla()` value whose CIE76 delta E from the key, in CIELAB from sRGB with a D65 white, is at most 2.0 and whose alpha is within 0.05.
- Font family: the family name appears as whole words, case ignored.
- Type size, spacing step, radius: any length in px or rem (rem at 16px) within 0.5px.
- Line height: any unitless number within 0.02 (numbers inside color values are ignored; a number followed by a unit or `%` is not unitless).
- Shadow: on one line, two to four lengths followed by a color, where x, y, blur and spread are each within 0.5px (a missing blur or spread reads 0) and the color passes the color rule.

Boundary rulings:

1. Role is not checked. A key value written under the wrong role name still counts, because the gate asks whether the value was recovered, and role naming differs between formats. Roles are read by hand in the spot check, never gated.
2. A variable name or `{token.reference}` alone does not count; only a literal value does. The arm prompt says so.
3. Cross-class collisions cannot help: `build.py` refuses a fixture whose type, spacing or radius lengths fall within 0.5px of each other, of a shadow length, of a page-structure length (0, 1, 2, 480, 640, 999, 1120 px) or of a listed non-token length. Key colors are more than 4.0 delta E apart, and every listed non-token color is more than 4.0 delta E from every key color, so one written value cannot count as both a token and a non-token.
4. A shadow written with a different alpha (beyond 0.05) or a px line height instead of the unitless source value does not count.
5. Values the stylesheet does not carry are never in the key; `build.py` refuses a fixture whose stylesheet does not carry every key value.
6. A listed non-token counts as a false positive wherever it is written, including in a line that calls it a one-off. The scorer reads values, not intent, and the prompt says every literal value is read as a claimed token.
7. The fixture stylesheet is compiled: no custom properties, each token inlined at every use, colors spelled as lowercase hex, `rgb()` or uppercase or short hex in turn, and every third length in the fixture's other unit (rem at the stylesheet's stated 16px root). Equivalent spellings of a key value all match it.

## Component-state coverage

Per run: covered keyed (component, state) pairs divided by keyed pairs (10 to 13 per fixture). Only non-default states are keyed, and only states the stylesheet styles with a component-specific selector (`:hover`, `:focus-visible`, `:active`, `:disabled`, `:checked`, `[aria-*]`, `[open]`). `index.html` renders no keyed non-default state beyond the page's own defaults (current nav link, selected tab, first open panel, checked box); one or two per fixture render only in `index-2.html`, the same page in a second state.

Component words and state words are the fixed regex lists `COMPONENT_WORDS` and `STATE_WORDS` in `lib.py` (for example button: button, btn, cta; navlink: nav, navigation, nav link, menu link; selected: selected, aria-selected, active, current; expanded: expanded, aria-expanded, open). Words match whole, case ignored.

A state word on a line is credited to:

- the components named on that same line (inline mention, including passing mentions in rules or prose);
- the components named by the nearest enclosing markdown heading (scope lasts until a heading of the same or higher level that names no component);
- the components named by the nearest enclosing short label: a line whose text before the first `:`, ` - `, `(`, `=` or `|` is at most four words (list markers, bold and quotes stripped). That scope lasts until another label at the same or lower indent that names no component, or any heading;
- for a table row, the components named in its first cell, else the current scope.

Boundary rulings:

8. A passing mention counts. "Don't put a shadow on a card except on hover" covers card hover. This keeps prose and Do/Don't formats scored alike.
9. States that share words (active, selected, current; expanded, open) can credit each other: an "active tab" covers tabs selected. The same rule applies to both arms.
10. Unkeyed states (states credited to a keyed component that the key does not list, after merging the shared-word groups) are counted and reported, never gated. So is the number of colors the output emits. These show whether an arm wins by listing everything.

## Per fixture and gate

- A fixture's score per arm is the exact mean (fractions, no rounding) of its runs' token F1 and state coverage.
- Win: candidate mean strictly higher than baseline on both metrics. Worse: strictly lower on either metric. Anything else is a tie. A voided fixture is neither.
- Missing and invalid outputs score 0 on both metrics in the primary analysis.

## Spot check

Before the report is final, a person reads three outputs per arm (one high, one middle, one low token score) beside their key and records any value or state the scorer got wrong. A scorer error found this way is fixed in `lib.py` for both arms, the fix is committed, and every run is rescored. No output is hand-scored.
