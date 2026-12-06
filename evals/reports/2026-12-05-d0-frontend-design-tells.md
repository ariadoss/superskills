# D-0: do frontend-design's tells appear on our pages? Results (run 2026-12-06)

Protocol: `2026-12-05-d0-frontend-design-tells-PREREG.md` (commit b26c204, before the script existed). Script: `evals/design-pack/d0_tells.py` (commit 3902a04), 16 bats tests passing. Run: all 66 SHA-256 values matched the PREREG, count 66 as planned, headless Chrome 158.0.8127.108, no timeouts. A second full run gave byte-identical output. No rule was edited after the run.

## Verdict

**The gate passes, so the slop-check "template chrome" row is adopted into plan 5's `pack'` arm.** Both conditions hold independently.

- 15 of 22 `new` pages show two or more tells (68%, bar 30%, so at least 7).
- `new` exceeds `imp` by 0.15 or more on four tells (bar: a difference of 4 pages of 22):

| Tell | `new` | `imp` | `none` | new minus imp | Passes |
|---|---|---|---|---|---|
| uppercase eyebrow | 15 | 1 | 18 | 14 pages (0.64) | yes |
| trailing arrow | 2 | 0 | 0 | 2 | no |
| middot meta | 9 | 4 | 5 | 5 (0.23) | yes |
| WORD dash fragment | 1 | 1 | 0 | 0 | no |
| small mono labels | 7 | 2 | 3 | 5 (0.23) | yes |
| near-black ground | 0 | 1 | 7 | -1 | no |
| card kit | 5 | 0 | 5 | 5 (0.23) | yes |
| one-word accent | 3 | 1 | 4 | 2 | no |

## Read before acting on it

- The gate compares `new` with `imp` and the PREREG keeps `none` out of it. But `none` (no skill at all) averages 1.91 tells a page, the same as `new` (1.91). `imp` averages 0.45. So the tells look like the model's default output that `imp` suppresses and our pack does not. On the eyebrow, `none` is 18 of 22 and `new` 15 of 22: the pack lowers it a little but not to `imp`'s level. That supports adding a row; it does not show the pack causes the tells.
- Near-black ground appears on 7 `none` pages and 0 `new` pages, so the pack already handles that one.
- The eyebrow count could be inflated if the rule's "next sibling is a heading" test matches eyebrows in nav-like headers. It was not hand-checked page by page; that is a Limit, not an edit.

## Splits (reading only; the gate uses all 22)

| Set | `new` 2+ tells | `imp` 2+ | `none` 2+ | Mean tells new / imp / none |
|---|---|---|---|---|
| B pages (16 tasks) | 12 of 16 | 1 of 16 | 12 of 16 | 2.19 / 0.50 / 2.06 |
| F pages (6 tasks) | 3 of 6 | 0 of 6 | 2 of 6 | 1.17 / 0.33 / 1.50 |
| C2 (newH, 11 tasks) | 6 of 11 | 0 of 11 | 8 of 11 | 1.64 / 0.55 / 2.18 |
| C3 (newI, 11 tasks) | 9 of 11 | 1 of 11 | 6 of 11 | 2.18 / 0.36 / 1.64 |

The later wording (`newI`, C3) shows more tells on `new` than `newH` (C2), not fewer. F pages carry fewer, as expected from fixtures, and the gate still passes on B pages alone.

## Per-page tell counts

Count, then which tells.

| task | new | imp | none |
|---|---|---|---|
| B40 | 3: eyebrow,middot,mono_label | 1: dash_label | 3: eyebrow,card_kit,headline_accent |
| B41 | 2: middot,mono_label | 1: mono_label | 3: middot,mono_label,near_black |
| B42 | 1: eyebrow | 1: headline_accent | 2: eyebrow,near_black |
| B43 | 1: eyebrow | 0: - | 2: eyebrow,card_kit |
| B44 | 3: eyebrow,middot,mono_label | 1: near_black | 1: eyebrow |
| B45 | 3: eyebrow,arrow,mono_label | 0: - | 2: eyebrow,near_black |
| B46 | 2: eyebrow,dash_label | 1: middot | 3: eyebrow,near_black,headline_accent |
| B47 | 1: eyebrow | 0: - | 1: eyebrow |
| B48 | 4: eyebrow,middot,mono_label,card_kit | 0: - | 3: eyebrow,near_black,card_kit |
| B49 | 2: middot,mono_label | 2: middot,mono_label | 4: eyebrow,mono_label,near_black,headline_accent |
| B50 | 2: eyebrow,headline_accent | 0: - | 0: - |
| B51 | 2: eyebrow,card_kit | 0: - | 2: eyebrow,card_kit |
| B52 | 2: middot,headline_accent | 1: eyebrow | 2: eyebrow,headline_accent |
| B53 | 4: eyebrow,arrow,middot,mono_label | 0: - | 1: eyebrow |
| B54 | 2: eyebrow,middot | 0: - | 2: eyebrow,middot |
| B55 | 1: card_kit | 0: - | 2: eyebrow,middot |
| F16 | 0: - | 0: - | 1: eyebrow |
| F17 | 0: - | 1: middot | 3: middot,mono_label,near_black |
| F18 | 2: eyebrow,card_kit | 0: - | 3: eyebrow,middot,card_kit |
| F19 | 2: eyebrow,card_kit | 0: - | 1: eyebrow |
| F20 | 1: middot | 1: middot | 0: - |
| F21 | 2: eyebrow,headline_accent | 0: - | 1: eyebrow |

## Limits

- Rules are computed-style heuristics written before any page was read, and never tuned. They were not validated against a hand count of the 66 pages. Known blind spots: separators drawn with `::before` or `::after`, dark inner sections under a light body, buttons built from unclassed non-link elements.
- The PREREG page set (C2 plus C3) is my resolution of the plan's "66 kept pages"; nothing in the repo names the 22 tasks. `C1` (33 more pages) was left out for lack of an arm-labelled flat copy. Results on C1 could differ.
- `new` mixes two wordings (newH, newI).
- The 15 of 22 and the four-tell margin are far from the bars (7 and 4), so small rule errors are unlikely to flip the verdict, but that is judgement, not a measurement.
- Sequencing slip: the first run started on the uncommitted script before commit 3902a04 (a failed `sed` ended the `&&` chain, not the following line). Only unused imports were removed afterwards; the run was repeated on the committed script with identical output.

## What this changes

Nothing is edited here. Plan 5's `pack'` arm includes the template-chrome row. The row's wording and the D-A measurement are plan 5's job.
