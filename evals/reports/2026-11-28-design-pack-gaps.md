# Design pack gaps: results (2026-11-28)

Protocol and thresholds: `2026-11-28-design-pack-gaps-PREREG.md`, written before any run. Two gaps in the 2.56.0 wording were under test: the same display font on unrelated briefs, and the skipped phone-width render. The `impeccable` skill pack (pbakaus/impeccable 4.11.1) ran as a comparison arm.

## What was run

Eleven held-out tasks (eight build briefs B8 to B15, three fix fixtures F4 to F6), four arms, one Sonnet subagent per page, 44 pages. Arms: `none` (no skill), `cur` (2.56.0 skills), `new` (reworded skills), `imp` (impeccable, launcher allowed, telemetry off). Every page was measured by script at 1280px and 375px. The phone-render label was read off each generator's transcript.

## Measured results (counts over 11 pages, positive class FAIL)

| | `none` | `cur` | `new` | `imp` |
|---|---|---|---|---|
| Most-used display face | Georgia, 4 | Bricolage Grotesque, 6 | Big Shoulders Display, 4 | three faces on 2 each |
| Bricolage Grotesque | 0 | 6 | 1 | 2 |
| Distinct display faces | 5 | 5 | 7 | 8 |
| phone-render FAIL | not labelled | 11 | 0 | 2 |
| overflow FAIL | 1 (B15) | 1 (F5) | 0 | 1 (B15) |
| headline FAIL | 1 (F5) | 0 | 0 | 0 |

Thresholds, all on `new`:

1. font-same: PASS. No face on more than 4 of 11, Bricolage on 1, seven distinct faces, and the top face is on 4 pages against 6 for `cur`.
2. phone-render: PASS on 11 of 11, including 3 of 3 fix runs.
3. overflow: 0 of 11 FAIL.
4. headline: 0 of 11 FAIL.
5. Against impeccable: NOT MET. The owner's blind read favours `imp` (see below).

## Owner's blind pick (2026-11-29)

The owner read the shuffled A/B/C page and gave a comment per task, not a strict ranking. Mapped through the key:

| Task | Owner's read | Top |
|---|---|---|
| B8 pottery | `none` fits the subject best (type, pot image, colour); `new` pleasing but does not fit; `imp` bad colours | `none` |
| B9 freight | `imp` "definitely the best" but with spacing faults and a sports-team look; `new` the most consistently good | `imp` and `new` |
| B10 podcast | `imp` and `new` both very good; `none` generic | `imp` and `new` |
| B11 vet | all three good | no pick |
| B12 camp | all good; `new` if forced | `new` |
| B13 law | `none` most generic; `new` over `imp` on the buttons | `new` |
| B14 EV charger | all good; `imp` least generic | `imp` |
| B15 Postgres | `imp` or `none`; `new` has the worst typography | `imp` and `none` |
| F4 gym | `imp` if forced; `none` most generic | `imp` |
| F5 billing | `imp` the clear winner, it understood the brand | `imp` |
| F6 restaurant | none good; `imp` perhaps best; `none` has the best font and background; `new` worst, its font does not fit | `imp` |

Counting sole tops: `imp` 4, `new` 2, `none` 1, four shared or unpicked. Counting shared tops for each arm named: `imp` 7, `new` 4, `none` 2. `new` is not ahead of `imp` on either count, so the claim "the owner prefers `new`" fails; on the second count `imp` clears the three-task margin. `imp` took all three fix tasks. `new` was named worst on two (B15, F6).

The recurring complaint about `new` is the typeface not fitting the subject (B8, B15, F6). The owner did not see `cur`, so this read does not say whether the reworded type line caused it. (The "sports team" remark on B9 was about `imp`.)

## What the numbers do and do not show

- **Font.** The reflex face moved more than it vanished. Bricolage Grotesque fell from 6 pages to 1, but Big Shoulders Display took 4 of 11, which sits exactly on the limit, and three more `new` pages use Archivo or Barlow Condensed, so seven of the eleven headlines are heavy or condensed sans faces. `imp` spreads faces wider (top face on 2, eight faces).
- **Phone render.** Every `new` run wrote a 375px iframe wrapper, screenshotted it with headless Chrome and opened the image. That is the copy-ready command from the reworded closing step, used as written. No `cur` run rendered at any width.
- **Why `cur` rendered 0 of 11 here against 7 of 7 builds on 2026-11-27.** The 2026-11-27 build prompts named `design-principles`, which holds the mandatory render step. These prompts did not, for either arm. That is the hypothesis in the protocol: the render was required in one skill only, and an agent that does not read that skill never meets it.
- **Overflow.** `cur` F5 scrolls sideways at 375px (857px wide). `imp` B15 is 385px wide, a FAIL by the letter. `none` B15 is 459px wide.
- **`imp` phone render.** Nine of 11 runs opened a 390px capture from impeccable's own screenshot tool. B9 and F5 opened a desktop image only.
- **Self-reports.** Several `new` generators did not render again after a last small edit, and several looked only at the first screens of the phone image.

## Limits

- One page per arm per task; counts, not rates.
- Sonnet is the only generator.
- `imp` ran outside its intended flow: nobody answered its setup questions, and its decision page, finish reviewer and DESIGN.md steps were skipped by every run.
- The phone-render label for `none` was not read.
- Pages, screenshots and measurements are kept outside the repo.
