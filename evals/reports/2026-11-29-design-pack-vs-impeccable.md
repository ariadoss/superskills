# Design pack against impeccable: results (2026-11-29)

Protocol and thresholds: `2026-11-29-design-pack-vs-impeccable-PREREG.md`, written before any run. Positive class for every measured metric: FAIL.

## What was run

Eleven held-out tasks (eight build briefs B16 to B23, three fix fixtures F7 to F9), three arms, one Sonnet subagent per page, 33 pages. Arms: `none` (no skill), `new` (the reworded design-* skills, frozen after the pilot), `imp` (pbakaus/impeccable 4.11.1, launcher allowed, telemetry off). Every page was measured by script at 1280px and 375px. The phone-render label was read off each generator's report.

## Measured results (counts over 11 pages)

| | `none` | `new` | `imp` |
|---|---|---|---|
| Most-used display face | Georgia, 4 | Newsreader, 4 | Barlow Condensed, 2 |
| Distinct display faces | 5 | 8 | 10 |
| overflow FAIL | 0 | 0 | 0 |
| headline FAIL | 0 | 0 | 0 |
| figure FAIL | 2 (B17, B23) | 0 | 2 (B17, B23) |
| phone-render FAIL | not labelled | 0 | at least 1 (F8) |

Display faces on `new`: Newsreader (B16, B20, B22, F9), Libre Franklin, Epilogue, Familjen Grotesk, Zilla Slab, Young Serif, Source Serif 4, Hanken Grotesk. Headline sizes on `new` run 36 to 60px at desktop and 28 to 40px at phone; on `imp` 28 to 134px and 24 to 72px.

Thresholds on `new`:

4. font-same: PASS. Eight distinct faces; the top face is on 4 of 11, which sits exactly on the limit.
5. phone-render: PASS on 11 of 11, 3 of 3 fix runs.
6. overflow: 0 of 11 FAIL.
7. headline: 0 of 11 FAIL.
8. figure: 0 of 11 FAIL (limit 2). On 2026-11-28 the same check failed on 5 of 11 `new` pages.

Thresholds 1 to 3 are decided by the blind pick below.

## Owner's blind pick

The owner gave comments per task, not strict letters. My reading of the letters was written down before the key was opened; both are kept outside the repo.

| Task | Owner's read | Top |
|---|---|---|
| B16 florist | `none` and `new` best (`none` for type and style, `new` for colour); `imp` pretty but its type has nothing to do with flowers | `none` and `new` |
| B17 bookkeeping | all good; one "visually the best" with big bold type that may not suit the brand (letter missing, read as `imp` by elimination); `new` a little better than `none`; `none` cramped on phone | `imp` (inferred) |
| B18 climbing gym | `imp` best, "captures the brand very well" | `imp` |
| B19 database | `imp` the clear winner | `imp` |
| B20 guesthouse | `none` the clear winner; `imp` over `new` because `new` "didn't fully render" and looks more generic | `none` |
| B21 bike repair | `imp` best designed and least generic, though the ticket idea is not obviously a bike shop; `none` second; `new` most generic | `imp` |
| B22 hospice | `new` has the most fitting, neutral colours; `imp` the most designed; `none` most generic | `new` |
| B23 budgeting | `imp` the clear winner, most brandable; `new` over `none` | `imp` |
| F7 dental | all good, no clear winner | no pick |
| F8 team settings | no comment | no pick |
| F9 bookshop | all generic | no pick |

Sole tops: `imp` 5, `new` 1, `none` 1, one shared, three unpicked. Three of those reads are loose (B17 has no letter, B18 also says two pages are "about even", B22 says all three are fine). Dropping them leaves `imp` 3, `new` 0, so the outcome does not depend on them. Against `none`, `new` is roughly level: ahead on B17, B22 and B23, behind on B20 and B21.

1. Against impeccable: LOST. `imp` leads `new` by four sole picks, past the three-task margin. The owner prefers impeccable.
2. Fix tasks: met by default, 0 against 0. No fix page was picked.
3. Worst: NOT MET. `new` was at the bottom on two (B20, B21).

The reworded skills do not ship on this result.

## Why

- **Too quiet.** The rewording answered the last round's complaint (type that did not fit) by steering to calm, fitting pages. The owner's word for those is "generic". He picked the page that was "most designed" and "most brandable" on five tasks, and docked `imp` only where the idea left the subject (the florist's type, the bike shop's ticket).
- **One layout.** Most `new` build pages share a shape: small label, left headline around 52px, two buttons, a boxed illustration on the right, an off-white ground. `imp` pages commit to one idea across the whole first screen: a colour field, type two to three times larger, a drawn world (nautical chart, candy jars, route diagram).
- **Where `new` won or tied** it was on fit: neutral colour for the hospice, colour for the florist.
- **B20 `new` looked broken in the capture.** Its sections start at `opacity: 0` and a scroll observer reveals them. A visitor who scrolls sees them; the full-page image, which never scrolls, shows empty bands, and so would a browser without script. It is the only one of the 33 pages built that way. The run never looked below the top of its render.
- **Headline size.** Desktop headlines on the eight builds: `new` 48 to 60px, `none` 58 to 90px, `imp` 80 to 134px. The rewording pushed `new` below the no-skill pages on every build.

## What happens next

This protocol is closed as lost. The owner has now seen these pages, so B16 to F9 become pilot tasks, and any further wording is tested on fresh tasks under a new protocol.

## Notes

- **Newsreader.** Four quiet subjects (florist, guesthouse, hospice, bookshop) all landed on the same serif. It passes the gate by the letter and is the new reflex face to watch.
- **Figures.** Both `none` and `imp` set a price larger than the phone headline on the two subscription pages (B17, B23). `new` did not on any page.
- **`imp` F7.** The run stalled for an hour on a last small colour edit and was stopped. The page is measured as it stood, complete, before that edit.
- **`imp` phone render.** F8 captured a phone image and never opened it. B17's report does not say. The others report a 390px check.
- **Self-reports.** Several `new` runs looked only at the top of the phone render, and several did not render again after a last small edit.

## Limits

- One page per arm per task; counts, not rates. One owner. Sonnet is the only generator.
- `imp` ran outside its intended flow: nobody answered its setup questions, and every run skipped its decision page, finish reviewer and DESIGN.md steps.
- The phone-render label for `none` was not read.
- Pages, screenshots and measurements are kept outside the repo.
